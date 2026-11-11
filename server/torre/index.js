/**
 * ============================================================
 *  TORRE DE CONTROL
 *
 *  Cada ciudad tiene su espacio controlado y una torre que habla con quien
 *  entra en el, con la voz de Cintia (F5-TTS, voz "cintia"). Como la IA de
 *  la nave, cada piloto oye lo suyo: no es una emision comun.
 *
 *  server.js solo tiene que:
 *
 *    Torre.inicia({envia, radioLibre})   al arrancar
 *    Torre.tick(ahora, ships)            cada cuarto de segundo
 *    Torre.solicita(ship)                el piloto pide pista (o despegar)
 *    Torre.aterrizajeAuto(ship, city, ok) c_land: el aterrizaje automatico
 *                                        tambien pasa por la torre
 *    Torre.sale(ship)                    al desconectar
 *    Torre.sirve(req, res)               GET /torre/voz/<archivo>
 *
 *  QUE MIRA `tick`, por nave de jugador:
 *
 *    - En que ciudad esta (la mas cercana del planeta) y a que distancia
 *      sobre la superficie y a que altura de la cubierta.
 *    - Entrar en el espacio controlado: "contacto". Salir: "salida".
 *    - Con autorizacion: si caduca sin aterrizar, "caducada"; si hay otra
 *      nave de jugador en la zona, una vez, "trafico".
 *    - En espera: en cuanto la plataforma se libera, se le reserva y
 *      "autorizado_espera".
 *    - Bajar sobre la plataforma sin permiso: "intrusion" (con pausa).
 *    - Posarse: "posado" o "posado_sin_permiso". Despegar sin haberlo
 *      pedido: "despegue_sin_permiso".
 *
 *  LA AUTORIZACION ES LA RESERVA DEL HANGAR (hangar_ciudad.js): pedir pista
 *  reserva la plataforma de verdad, asi que la torre nunca autoriza a dos a
 *  la vez. Al cliente se le manda el estado (s_torre_estado) para que pinte
 *  el pasillo de aproximacion y las luces de la plataforma.
 * ============================================================
 */

const fs = require('fs');
const Ajustes = require('../ajustes');
const path = require('path');
const crypto = require('crypto');
const Config = require('./config.js');
const Frases = require('./frases.js');
const HangarC = require('../hangar_ciudad');
const { Locutor, PREGRABA } = require('../radio/locutor.js');
const Idioma = require('../idioma.js');

const TICK_MS = 250;
// Lo que se espera a la voz antes de mandar solo el subtitulo. La torre no
// puede contestar a los quince segundos: si no esta grabado, sale escrito.
// Un aviso no espera casi nada; una respuesta a lo que se pide, un poco; lo
// que no tiene prisa (el contacto, la salida), mas. Casi todo esta
// pregrabado al poco de arrancar: esto solo cuenta con la cache vacia.
const ESPERA_VOZ_MS = { intrusion: 3000, trafico: 3000, autorizado: 5000, autorizado_espera: 5000,
    espera: 5000, ya_autorizado: 5000, despegue: 5000, sin_torre: 3000 };
const ESPERA_VOZ_DEF_MS = 9000;
const MS_POR_CARACTER = 60;
const PREGRABA_MS = 4000;
const ESTADO_MS = 3000;
const PAUSA_INTRUSION_MS = 25000;
const ULTIMAS = 40;

let opciones = { envia: () => {}, radioLibre: () => true };
let locutor = null;
// Un locutor por idioma (el de cada uno con su motor de F5); `locutor` es el español.
const locutores = {};
const naves = new Map();      // ship.id -> estado de la torre para esa nave
let pendientes = [];
let ultimas = [];             // lo ultimo dicho, para el panel
let ultimoTick = 0;
let ultimoPregrabado = 0;
let ultimoEstado = 0;
let azar = Math.random;


function inicia(o) {
    opciones = Object.assign(opciones, o || {});
    if (opciones.azar) azar = opciones.azar;
    Config.asegura();
    locutor = opciones.locutor || new Locutor(Config.DIRS.voz, Config.lee, null, '[TORRE]', 0);
    locutores.es = locutor;
    if (!opciones.locutor) {
        for (const id of Idioma.IDIOMAS) {
            if (id !== Idioma.BASE) locutores[id] = new Locutor(Config.DIRS.voz, Config.lee, null, '[TORRE ' + id + ']', 0, Idioma.MOTOR[id]);
        }
    }
    console.log('[TORRE] en línea: voz "' + Config.lee().voz + '".');
}


// ------------------------------------------------------------ donde esta cada nave

/** Los planetas de cada sistema, una pasada por tic. */
function planetasPorSistema(ships) {
    const m = new Map();
    for (const e of ships.values()) {
        if (e.entityType !== 'planet' || !e.cities || !e.cities.length) continue;
        if (!m.has(e.systemId)) m.set(e.systemId, []);
        m.get(e.systemId).push(e);
    }
    return m;
}

/**
 * La ciudad mas cercana a la nave: {ciudad, planeta, horiz, alt}, o null.
 * `horiz`: metros sobre la superficie hasta el centro de la cubierta.
 * `alt`: metros sobre la cubierta.
 */
function ciudadCerca(ship, planetas) {
    const lista = planetas.get(ship.systemId);
    if (!lista) return null;
    let mejor = null;
    for (const pl of lista) {
        const dx = ship.x - pl.x, dy = ship.y - pl.y, dz = ship.z - pl.z;
        const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
        if (d < 1) continue;
        const nx = dx / d, ny = dy / d, nz = dz / d;
        for (const c of pl.cities) {
            const dot = Math.max(-1, Math.min(1, nx * c.nx + ny * c.ny + nz * c.nz));
            const horiz = Math.acos(dot) * c.deckRadius;
            if (!mejor || horiz < mejor.horiz) mejor = { ciudad: c, planeta: pl, horiz, alt: d - c.deckRadius };
        }
    }
    return mejor;
}


function estadoNuevo() {
    return {
        ciudadId: '', ciudad: '', enZona: false, autorizado: false, espera: false,
        landed: null, despegueOk: false, traficoDicho: false, ultimaIntrusion: 0,
        saliendo: false, enPlataforma: false,
        mandado: '',
    };
}


// ------------------------------------------------------------ hablar

/** El parte de viento de una ciudad: el mismo durante una hora. */
function vientoDe(ciudadId, ahora, tiene) {
    const h = crypto.createHash('sha1').update(ciudadId + '|' + Math.floor(ahora / 3600000)).digest();
    // Mientras se pregraban, solo los partes que ya tienen voz.
    tiene = tiene || ((t) => locutor.tiene(t));
    const grabados = locutor ? Frases.VIENTOS.filter(tiene) : [];
    const lista = grabados.length ? grabados : Frases.VIENTOS;
    return lista[h[0] % lista.length];
}

/** La pieza con el indicativo: nombre y ciudad juntos (ver frases.js). */
function cabecera(tipo, ship, st, idioma) {
    const nombre = ship.name || 'Nave';
    if (idioma === 'en') {
        if (tipo === 'contacto') return [nombre + ', this is ' + st.ciudad + ' tower.'];
        if (tipo === 'nombre') return [nombre + ', ' + st.ciudad + ' tower.'];
        return [];
    }
    if (tipo === 'contacto') return [nombre + ', aquí torre de ' + st.ciudad + '.'];
    if (tipo === 'nombre') return [nombre + ', torre de ' + st.ciudad + '.'];
    return [];
}

/** El idioma en que se le habla a esa nave (uno con locutor). */
function idiomaDe(ship) {
    return ship && locutores[ship.idioma] ? ship.idioma : Idioma.BASE;
}

/** ¿Tiene ya voz esta frase (en español) en ese idioma? */
function tieneEn(idioma) {
    if (idioma === Idioma.BASE) return (t) => locutor.tiene(t);
    const loc = locutores[idioma];
    return (t) => { const tr = Idioma.exacto(t, idioma); return !!tr && loc.tiene(tr); };
}

// Las ultimas variantes dichas de cada momento, para no repetirlas pronto.
const recientes = new Map();

/**
 * Una variante del momento. Primero las que ya tienen voz (asi no se pide
 * nada a F5 mientras se juega) y, de esas, las que no se han dicho hace
 * poco: se recuerda la mitad de la lista.
 */
function eligeFrase(momento, frases, tiene) {
    const usadas = recientes.get(momento) || [];
    const grabadas = frases.filter(tiene || ((t) => locutor.tiene(t)));
    const base = grabadas.length ? grabadas : frases;
    const nuevas = base.filter((t) => !usadas.includes(t));
    const lista = nuevas.length ? nuevas : base;
    const t = lista[Math.floor(azar() * lista.length)];
    usadas.push(t);
    while (usadas.length > Math.floor(frases.length / 2)) usadas.shift();
    recientes.set(momento, usadas);
    return t;
}

function dice(ship, momento, ahora) {
    const cfg = Config.lee();
    if (!cfg.encendida || !locutor || !ship) return null;
    const m = Frases.MOMENTOS[momento];
    if (!m) return null;
    const st = naves.get(ship.id) || estadoNuevo();
    let idioma = idiomaDe(ship);
    const tiene = tieneEn(idioma);
    const frase = eligeFrase(momento, m.frases, tiene);
    const viento = m.viento && st.ciudadId ? vientoDe(st.ciudadId, ahora, tiene) : null;
    let partes = null;
    if (idioma !== Idioma.BASE) {
        // En otro idioma: la frase y el viento por su traduccion; si falta, en español.
        const f = Idioma.exacto(frase, idioma), v = viento ? Idioma.exacto(viento, idioma) : null;
        if (f && (!viento || v)) partes = cabecera(m.cabecera, ship, st, idioma).concat([f], v ? [v] : []);
        else idioma = Idioma.BASE;
    }
    if (!partes) partes = cabecera(m.cabecera, ship, st).concat([frase], viento ? [viento] : []);
    const loc = locutores[idioma] || locutor;
    // La cabecera (piloto y ciudad) es un texto distinto para cada piloto en
    // cada ciudad: grabarla en pleno juego no escala con muchos pilotos. Va
    // solo en el subtitulo, delante de la primera frase, y la voz dice las
    // frases fijas, que estan pregrabadas.
    const prefijo = partes.length > 1 && m.cabecera ? partes.shift() : '';
    const pend = { shipId: ship.id, nombre: ship.name || '', momento, partes, prefijo, desde: ahora, ciudad: st.ciudad, loc };
    // Lo de antes que aun esperaba su voz ya no viene a cuento.
    pendientes = pendientes.filter((x) => x.shipId !== ship.id);
    for (const t of partes) loc.pide(t, 0, true);
    if (!intentaEnviar(pend, ahora)) pendientes.push(pend);
    return pend;
}

function intentaEnviar(pend, ahora) {
    const loc = pend.loc || locutor;
    const estados = pend.partes.map((t) => loc.pide(t, 0, true));
    const listas = estados.map((e) => e.estado === 'listo');
    const plazo = ESPERA_VOZ_MS[pend.momento] || ESPERA_VOZ_DEF_MS;
    const vencido = ahora - pend.desde >= plazo || estados.every((e) => e.estado !== 'pendiente');
    if (!listas.every(Boolean) && !vencido) return false;
    const partes = pend.partes.map((texto, i) => listas[i]
        ? { texto, archivo: estados[i].archivo, duracion: estados[i].duracion }
        : { texto, archivo: '', duracion: texto.length * MS_POR_CARACTER });
    if (pend.prefijo && partes.length) partes[0].texto = pend.prefijo + ' ' + partes[0].texto;
    const st = naves.get(pend.shipId);
    opciones.envia(pend.shipId, {
        type: 's_torre', momento: pend.momento, ciudad: pend.ciudad, partes,
        estado: st ? estadoCliente(st) : null,
    });
    ultimas.push({ t: ahora, piloto: pend.nombre, ciudad: pend.ciudad, momento: pend.momento,
        texto: partes.map((x) => x.texto).join(' '), voz: partes.every((x) => x.archivo) });
    while (ultimas.length > ULTIMAS) ultimas.shift();
    return true;
}

/** Lo que el cliente necesita para el pasillo y las luces. */
function estadoCliente(st) {
    return { ciudadId: st.ciudadId, ciudad: st.ciudad, enZona: st.enZona, autorizado: st.autorizado,
        espera: st.espera, puesto: st.espera ? (st.puesto || 0) : 0, despegueOk: st.despegueOk };
}

/** Manda el estado si ha cambiado (sin voz). */
function mandaEstado(ship, st) {
    const e = estadoCliente(st);
    const clave = JSON.stringify(e);
    if (clave === st.mandado) return;
    st.mandado = clave;
    opciones.envia(ship.id, { type: 's_torre_estado', estado: e });
}




// ------------------------------------------------------------ autorizar

function autoriza(ship, st, ahora, tras_espera) {
    const r = HangarC.reserva(st.ciudadId, ship, ahora);
    if (!r.ok) {
        const yaEsperaba = st.espera;
        st.espera = true;
        st.autorizado = false;
        st.puesto = r.puesto || 0;
        if (!yaEsperaba) dice(ship, 'espera', ahora);
        return false;
    }
    st.espera = false;
    st.autorizado = true;
    st.traficoDicho = false;
    dice(ship, tras_espera ? 'autorizado_espera' : 'autorizado', ahora);
    return true;
}

/** El piloto pide: pista si vuela, despegue si esta posado. */
function solicita(ship) {
    if (!ship || ship.isNPC) return;
    const ahora = Date.now();
    const st = naves.get(ship.id);
    if (!st || !st.ciudadId || (!st.enZona && !ship.isLanded)) {
        dice(ship, 'sin_torre', ahora);
        return;
    }
    if (ship.isLanded && !ship.landedCityId) {
        // Posada en el campo: no hay pista que pedir.
        dice(ship, 'sin_torre', ahora);
        return;
    }
    if (ship.isLanded) {
        st.despegueOk = true;
        dice(ship, 'despegue', ahora);
    } else if (st.autorizado) {
        dice(ship, 'ya_autorizado', ahora);
    } else {
        autoriza(ship, st, ahora, false);
    }
    mandaEstado(ship, st);
}

/**
 * El aterrizaje automatico (c_land) sobre una ciudad. `ok`: si el hangar le
 * ha dado la plataforma. Si ya estaba autorizado no se repite nada.
 */
function aterrizajeAuto(ship, city, ok) {
    if (!ship || ship.isNPC || !city) return;
    const ahora = Date.now();
    let st = naves.get(ship.id);
    if (!st) { st = estadoNuevo(); naves.set(ship.id, st); }
    st.ciudadId = city.id;
    st.ciudad = city.name;
    st.enZona = true;
    if (ok && !st.autorizado) {
        st.autorizado = true;
        st.espera = false;
        st.traficoDicho = false;
        dice(ship, 'autorizado', ahora);
    } else if (!ok && !st.espera) {
        st.espera = true;
        dice(ship, 'espera', ahora);
    }
    mandaEstado(ship, st);
}


// ------------------------------------------------------------ cada tic

function tick(ahora, ships) {
    if (!locutor || ahora - ultimoTick < TICK_MS) return;
    ultimoTick = ahora;
    const cfg = Config.lee();
    const planetas = planetasPorSistema(ships);

    // Quien esta en el espacio de cada ciudad (para el trafico).
    const enCiudad = new Map();

    for (const ship of ships.values()) {
        if (ship.isNPC || !ship.token || ship.entityType === 'planet') continue;
        let st = naves.get(ship.id);
        if (!st) { st = estadoNuevo(); naves.set(ship.id, st); }
        if (ship.isDestroyed) {
            Object.assign(st, estadoNuevo());
            continue;
        }
        // Guardada en el hangar: ni entra ni sale de ningun sitio.
        if (ship.guardada) { st.landed = true; continue; }

        const cerca = ciudadCerca(ship, planetas);
        const c = cerca ? cerca.ciudad : null;

        // --- Posarse y despegar ---
        const posada = !!ship.isLanded;
        if (st.landed === null) st.landed = posada;
        if (!st.landed && posada && ship.landedCityId) {
            if (ship.landedCityId !== st.ciudadId && c) { st.ciudadId = c.id; st.ciudad = c.name; }
            dice(ship, st.autorizado ? 'posado' : 'posado_sin_permiso', ahora);
            st.autorizado = false;
            st.espera = false;
            st.despegueOk = false;
            st.saliendo = false;
        } else if (st.landed && !posada && st.ciudadId && st.enZona && st.enPlataforma) {
            // Solo desde la plataforma: posada en la superficie, aunque sea
            // cerca de la ciudad, despega cuando quiere y la torre calla.
            if (!st.despegueOk) dice(ship, 'despegue_sin_permiso', ahora);
            st.despegueOk = false;
            // Acaba de despegar: sube desde la plataforma sin autorizacion de
            // aterrizaje, y eso no es una intrusion.
            st.saliendo = true;
        }
        st.landed = posada;
        // Al despegar el servidor ya ha borrado landedCityId: se recuerda aqui.
        st.enPlataforma = posada && !!ship.landedCityId;

        if (!c) { mandaEstado(ship, st); continue; }

        // --- Entrar y salir del espacio controlado ---
        const dentro = cerca.horiz < cfg.zonaM && cerca.alt < cfg.techoM;
        const fuera = cerca.horiz > cfg.salidaM || cerca.alt > cfg.techoM * 1.15;
        if (!st.enZona && dentro && !posada) {
            st.enZona = true;
            st.ciudadId = c.id;
            st.ciudad = c.name;
            st.autorizado = false;
            st.espera = false;
            dice(ship, 'contacto', ahora);
        } else if (st.enZona && fuera) {
            st.enZona = false;
            st.autorizado = false;
            st.espera = false;
            st.despegueOk = false;
            st.saliendo = false;
            // Si esperaba turno para la boca del hangar, lo deja.
            HangarC.retira(ship);
            // Con emboscadas recientes o una guarida en la region, avisa (emboscadas.js).
            const piratas = opciones.piratasCerca ? opciones.piratasCerca(ship) : false;
            dice(ship, piratas ? 'salida_piratas' : 'salida', ahora);
        } else if (posada && !st.enZona && dentro) {
            // Aparece ya posado (al conectar o al sacar la nave del hangar).
            // Solo si esta dentro: posada en el campo, lejos, la meteria aqui y
            // al tic siguiente la sacaria con 'salida', una y otra vez.
            st.enZona = true;
            st.ciudadId = c.id;
            st.ciudad = c.name;
        }

        if (st.enZona && st.ciudadId === c.id) {
            if (!enCiudad.has(c.id)) enCiudad.set(c.id, []);
            enCiudad.get(c.id).push({ ship, st, alt: cerca.alt });

            // --- La autorizacion caduca con la reserva ---
            // Vale mientras la plataforma sea de esta nave, en la fase que sea:
            // si ya la tenia (la saco del almacen y no la ha soltado), el hangar
            // le deja aterrizar sin reserva nueva. Pedir 'reservada' cancelaba
            // la autorizacion en el mismo tic en que se daba.
            if (st.autorizado && !posada) {
                if (!HangarC.tieneTurno(c.id, ship, ahora)) {
                    st.autorizado = false;
                    dice(ship, 'caducada', ahora);
                }
            }
            // --- En espera: la cola avanza ---
            // Se vuelve a pedir turno cada tic: asi sigue en la cola (quien deja de pedirlo sale de ella) y en
            // cuanto es el primero, queda autorizado.
            if (st.espera && !posada) {
                autoriza(ship, st, ahora, true);
            }
            // --- Sobre la plataforma sin permiso ---
            // Quien despega no cuenta hasta que se aleja de ella; si luego
            // vuelve a bajar sin pedir pista, entonces si.
            const sobrePlataforma = cerca.horiz < cfg.plataformaM && cerca.alt < cfg.plataformaAltoM;
            if (st.saliendo && !sobrePlataforma) st.saliendo = false;
            if (!posada && !st.autorizado && !st.saliendo && sobrePlataforma
                    && ahora - st.ultimaIntrusion > (Ajustes.valor('torre_pausa_intrusion_s') * 1000)) {
                st.ultimaIntrusion = ahora;
                dice(ship, 'intrusion', ahora);
            }
        }
        mandaEstado(ship, st);
    }

    // --- Trafico: otra nave en el mismo espacio mientras se aproxima ---
    for (const lista of enCiudad.values()) {
        if (lista.length < 2) continue;
        for (const x of lista) {
            if (x.st.autorizado && !x.st.traficoDicho && !x.ship.isLanded) {
                x.st.traficoDicho = true;
                dice(x.ship, 'trafico', ahora);
            }
        }
    }

    pendientes = pendientes.filter((pend) => naves.has(pend.shipId) && !intentaEnviar(pend, ahora));

    if (ahora - ultimoPregrabado > PREGRABA_MS) {
        ultimoPregrabado = ahora;
        pregraba();
        for (const id in locutores) locutores[id].salud(ahora);
    }
    if (ahora - ultimoEstado > ESTADO_MS) escribeEstado(ahora);
}


function pregraba() {
    const lista = Frases.fijas();
    const faltan = lista.filter((t) => !locutor.tiene(t));
    if (faltan.length && locutor.libre() && opciones.radioLibre()) locutor.pide(faltan[0], PREGRABA, true);
    pregraba.hechas = lista.length - faltan.length;
    pregraba.total = lista.length;
    // Los otros idiomas, cuando el español ya esta entero.
    if (faltan.length) return;
    for (const id in locutores) {
        if (id === Idioma.BASE) continue;
        const loc = locutores[id];
        const otras = Idioma.deClaves(lista, id);
        const faltanOtras = otras.filter((t) => !loc.tiene(t));
        pregraba[id] = { hechas: otras.length - faltanOtras.length, total: otras.length };
        if (faltanOtras.length && loc.libre() && locutor.libre() && opciones.radioLibre()) { loc.pide(faltanOtras[0], PREGRABA, true); return; }
    }
}


function escribeEstado(ahora) {
    ultimoEstado = ahora;
    try {
        Config.escribeJson(Config.ARCHIVOS.estado, {
            escrito: ahora, config: Config.lee(), locutor: locutor.resumen(),
            pregrabado: { hechas: pregraba.hechas || 0, total: pregraba.total || 0 },
            ultimas: ultimas.slice().reverse(),
        });
    } catch (e) { /* el panel se queda con el anterior */ }
}


function sale(ship) {
    if (!ship) return;
    naves.delete(ship.id);
    pendientes = pendientes.filter((x) => x.shipId !== ship.id);
}


// ------------------------------------------------------------ HTTP

const TIPOS = { '.mp3': 'audio/mpeg', '.wav': 'audio/wav' };

/** GET /torre/voz/<archivo>. False si la ruta no es suya. */
function sirve(req, res) {
    let url;
    try { url = decodeURIComponent((req.url || '').split('?')[0]); } catch (e) { return false; }
    const m = url.match(/^\/torre\/voz\/([^/\\]+)$/);
    if (!m) return false;
    const nombre = m[1];
    const ext = path.extname(nombre).toLowerCase();
    if (!TIPOS[ext] || nombre.startsWith('.') || (req.method !== 'GET' && req.method !== 'HEAD')) {
        res.writeHead(404); res.end(); return true;
    }
    const ruta = path.join(Config.DIRS.voz, nombre);
    let st;
    try { st = fs.statSync(ruta); } catch (e) { res.writeHead(404); res.end(); return true; }
    res.writeHead(200, {
        'Content-Type': TIPOS[ext], 'Content-Length': st.size,
        'Cache-Control': 'public, max-age=86400', 'Access-Control-Allow-Origin': '*',
    });
    if (req.method === 'HEAD') { res.end(); return true; }
    fs.createReadStream(ruta).pipe(res);
    return true;
}


function _interno() {
    return { naves, pendientes, locutor, ultimas };
}


module.exports = { inicia, tick, solicita, aterrizajeAuto, sale, sirve, ciudadCerca, _interno };
