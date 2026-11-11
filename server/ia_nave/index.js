/**
 * ============================================================
 *  IA DE LA NAVE
 *
 *  La inteligencia de a bordo de cada piloto: comenta lo que le pasa
 *  -despegar, aterrizar, que le fijen, un misil, la carga- con la voz de
 *  F5-TTS y el caracter de frases.js. Cada piloto oye la suya, no hay
 *  emision comun como en la radio.
 *
 *  server.js solo tiene que:
 *
 *    IANave.inicia({envia, seguridadDe, radioLibre})   al arrancar
 *    IANave.tick(ahora, ships)            cada cuarto de segundo
 *    IANave.evento(ship, momento, datos)  lo que el servidor sabe a mano
 *                                         (entrega, criminal, muerte...)
 *    IANave.misil(atacante, objetivo)     cada misil lanzado
 *    IANave.misilAcaba(atacante, objetivo, acierta)
 *    IANave.impactoAterrizaje(ship, v)    el golpe al posarse
 *    IANave.entra(ship) / sale(ship)      al conectar y desconectar
 *    IANave.nivel(ship, nivel)            normal | callada | silenciada
 *    IANave.sirve(req, res)               GET /ia/voz/<archivo>
 *
 *  Lo demas -despegue, aterrizaje, curvatura, salto de sistema, escudo,
 *  casco, que te fijen, la calma- lo saca `tick` mirando como cambia cada
 *  nave de un cuarto de segundo al siguiente: asi no hay que sembrar
 *  server.js de avisos en cada sitio donde se aterriza.
 *
 *  LA VOZ. Solo dice frases fijas, sin cifras ni nombres: se graban de
 *  antemano en los ratos libres de F5 (despues de la radio, que tiene
 *  prioridad), y en pleno juego no se le pide nada nuevo, haya los pilotos
 *  que haya. Si una pieza no esta lista, se espera un poco (casi nada si es
 *  un aviso urgente) y, si no llega, sale solo el subtitulo: el aviso no se
 *  pierde. Una frase con huecos solo sale si su momento no tiene otra, y
 *  entonces sin voz.
 * ============================================================
 */

const fs = require('fs');
const Ajustes = require('../ajustes');
const path = require('path');
const Config = require('./config.js');
const Frases = require('./frases.js');
const { Cerebro, pilotoNuevo, CONTADORES } = require('./cerebro.js');
const { Locutor, PREGRABA } = require('../radio/locutor.js');
const Idioma = require('../idioma.js');

const TICK_MS = 250;
// Por encima de esto (m/s al tocar suelo), el aterrizaje es "brusco".
const IMPACTO_BRUSCO = 6.0;
// Cuanto se espera a la voz antes de mandar solo el subtitulo.
const ESPERA_VOZ_URGENTE_MS = 2500;
const ESPERA_VOZ_MS = 12000;
// Misiles lanzados contra el mismo piloto dentro de esta ventana: salva.
const VENTANA_SALVA_MS = 450;
// Lo que tarda en decir algo sin audio (solo subtitulo), por caracter.
const MS_POR_CARACTER = 65;
const GUARDA_MS = 30 * 1000;
const ESTADO_MS = 3 * 1000;
const PREGRABA_MS = 5 * 1000;
const ULTIMAS = 12;

let opciones = { envia: () => {}, seguridadDe: () => 1, radioLibre: () => true };
let locutor = null;
// Un locutor por idioma que no sea el español (server/idioma.js): mismas voces,
// otro motor de F5. Los bancos que traen su propio locutor no lo usan.
const locutores = {};
let cerebro = null;
let pilotos = {};          // token -> recuerdo (contadores y nivel), en disco
let sucio = false;
const naves = new Map();   // ship.id -> estado de este cuarto de segundo
const ultimas = new Map(); // token -> [{t, momento, texto}] para el panel
let pendientes = [];       // frases esperando su voz
let ultimoTick = 0;
let ultimaGuarda = 0;
let ultimoEstado = 0;
let ultimoPregrabado = 0;
let pregrabado = { hechas: 0, total: 0 };


function inicia(o) {
    opciones = Object.assign(opciones, o || {});
    Config.asegura();
    pilotos = Config.leeJson(Config.ARCHIVOS.pilotos, {}) || {};
    // Los bancos pueden traer su propio locutor y su azar.
    locutor = opciones.locutor || new Locutor(Config.DIRS.voz, Config.lee, null, '[IA NAVE]', 1);
    locutores.es = locutor;
    if (!opciones.locutor) {
        for (const id of Idioma.IDIOMAS) {
            if (id !== Idioma.BASE) locutores[id] = new Locutor(Config.DIRS.voz, Config.lee, null, '[IA NAVE ' + id + ']', 1, Idioma.MOTOR[id]);
        }
    }
    cerebro = new Cerebro(Config.leeFrases, Config.lee, opciones.azar);
    const n = Object.values(Config.leeFrases()).reduce((a, m) => a + m.datos.length + m.remates.length, 0);
    console.log('[IA NAVE] en línea: ' + n + ' frases, voz "' + Config.lee().voz + '".');
}


/** El recuerdo de un capitan (se crea la primera vez). */
function piloto(ship) {
    if (!ship || !ship.token) return null;
    let p = pilotos[ship.token];
    if (!p) {
        p = pilotoNuevo();
        pilotos[ship.token] = p;
        sucio = true;
    }
    p.nombre = ship.name || p.nombre || '';
    return p;
}


// Lo que suma cada momento a los contadores del capitan, lo comente o no.
const SUMA = {
    despegue: 'vuelos', entrega: 'entregas', muerte: 'derribado', aterrizaje_brusco: 'bruscos',
    criminal: 'criminal', caja_rota: 'cajasRotas', contrato_fallido: 'fallidos',
};


/**
 * Ha pasado `momento` a la nave `ship`. `datos`: {creditos, misiles} para
 * los huecos de la frase. Devuelve lo que se va a decir, o null.
 */
function evento(ship, momento, datos, forzar) {
    if (!ship || ship.isNPC) return null;
    // Las ayudas al novato (novato.js) oyen todos los momentos, hable o no la IA.
    if (!forzar && opciones.alMomento) {
        try { opciones.alMomento(ship, momento, datos); } catch (e) { console.log('[IA NAVE] oyente: ' + e.message); }
    }
    if (!cerebro) return null;
    const p = piloto(ship);
    if (!p) return null;
    const ahora = Date.now();
    if (SUMA[momento]) {
        p[SUMA[momento]] = (p[SUMA[momento]] || 0) + 1;
        sucio = true;
    }
    const st = naves.get(ship.id);
    if (st) st.ultimoEvento = ahora;
    const r = cerebro.decide(momento, p, ahora, datos, forzar);
    if (!r) return null;
    // Un aviso urgente pasa delante de lo que estuviera esperando su voz.
    if (r.urgente) pendientes = pendientes.filter((x) => x.shipId !== ship.id);
    // En el idioma del piloto si esta traducido; si no, en español.
    const idioma = locutores[ship.idioma] ? ship.idioma : Idioma.BASE;
    const traducidas = idioma === Idioma.BASE ? null : cerebro.traduce(r, p, idioma);
    const pend = { shipId: ship.id, token: ship.token, r, desde: ahora,
        partes: traducidas || r.partes, loc: traducidas ? locutores[idioma] : locutor };
    // Se da un plazo para calcular cuando acaba, aunque aun no haya voz.
    p._finHabla = ahora + pend.partes.join(' ').length * MS_POR_CARACTER + 500;
    pideVoces(pend);
    if (!intentaEnviar(pend, ahora)) pendientes.push(pend);
    return r;
}


/**
 * Lo dice SIEMPRE (salvo silenciada o apagada): la guia del novato. Sin
 * espera, sin probabilidad y sin esperar a que calle: el cliente lo pone en
 * cola detras de lo que este diciendo.
 */
function guia(ship, momento) {
    return evento(ship, momento, null, true);
}


/**
 * Solo se le pide voz a F5 para las piezas fijas (las de frases.js tal cual,
 * que se pregraban). Una pieza con cifras o nombres es un texto nuevo cada
 * vez: grabarla en pleno juego no escala con muchos pilotos, asi que sale
 * solo como subtitulo. El cerebro ya evita elegirlas (cerebro.js `elige`).
 */
function estadoVoz(pend, t) {
    if (!fijaDe(t)) return { estado: 'sin_voz' };
    return pend.loc.pide(t, pend.r.urgente ? 0 : 1, true);
}

function pideVoces(pend) {
    for (const t of pend.partes) estadoVoz(pend, t);
}

// Una pieza es "fija" (se guarda siempre) si sale tal cual en frases.js.
let fijasCache = { frases: null, set: new Set() };
function fijaDe(texto) {
    const f = Config.leeFrases();
    if (fijasCache.frases !== f) {
        const fijas = Frases.fijas(f);
        const set = new Set(fijas);
        for (const id of Object.keys(locutores)) {
            if (id !== Idioma.BASE) for (const t of Idioma.deClaves(fijas, id)) set.add(t);
        }
        fijasCache = { frases: f, set };
    }
    return fijasCache.set.has(texto);
}


/**
 * Manda la frase si ya tiene voz (o si se ha acabado el plazo, con lo que
 * haya). Devuelve si se ha mandado.
 */
function intentaEnviar(pend, ahora) {
    const estados = pend.partes.map((t) => estadoVoz(pend, t));
    const listas = estados.map((e) => e.estado === 'listo');
    const plazo = pend.r.urgente ? ESPERA_VOZ_URGENTE_MS : ESPERA_VOZ_MS;
    const vencido = ahora - pend.desde >= plazo || estados.every((e) => e.estado !== 'pendiente');
    if (!listas.every(Boolean) && !vencido) return false;
    // Con el plazo vencido: el dato sin voz sale como subtitulo; el remate
    // sin voz se calla (un chiste sin voz y a destiempo no aporta).
    const partes = [];
    pend.partes.forEach((texto, i) => {
        if (listas[i]) partes.push({ texto, archivo: estados[i].archivo, duracion: estados[i].duracion });
        else if (i === 0) partes.push({ texto, archivo: '', duracion: texto.length * MS_POR_CARACTER });
    });
    const p = pilotos[pend.token];
    const total = partes.reduce((a, x) => a + x.duracion, 0) + 250 * partes.length;
    if (p) p._finHabla = ahora + total;
    // `combate`: el cliente la sube de volumen para que se oiga entre disparos.
    const combate = Config.leeFrases()[pend.r.momento]?.grupo === 'Combate';
    opciones.envia(pend.shipId, {
        type: 's_ia', momento: pend.r.momento, etapa: pend.r.etapa, urgente: pend.r.urgente, combate, partes,
    });
    const lista = ultimas.get(pend.token) || [];
    lista.push({ t: ahora, momento: pend.r.momento, texto: partes.map((x) => x.texto).join(' '), voz: partes.every((x) => x.archivo) });
    while (lista.length > ULTIMAS) lista.shift();
    ultimas.set(pend.token, lista);
    return true;
}


// ------------------------------------------------------------ lo que se ve cambiar

function estadoDe(ship) {
    return {
        landed: !!ship.isLanded, warping: !!ship.isWarping, systemId: ship.systemId,
        shield: ship.shield || 0, hullNivel: nivelCasco(ship), fijadores: new Set(),
        ultimoEvento: Date.now(), misiles: null, aterriza: null, impacto: null, bienvenida: 0,
    };
}

/** 0 casco sano, 1 tocado (<60 %), 2 critico (<25 %). */
function nivelCasco(ship) {
    const f = (ship.hull || 0) / Math.max(1, ship.maxHull || 100);
    return f < 0.25 ? 2 : f < 0.6 ? 1 : 0;
}


function tick(ahora, ships) {
    if (!cerebro || ahora - ultimoTick < TICK_MS) return;
    const dt = ultimoTick ? Math.min(2000, ahora - ultimoTick) : 0;
    ultimoTick = ahora;

    // Quien fija a quien, una sola pasada.
    const fijan = new Map();
    for (const s of ships.values()) {
        if (!s.isNPC || s.isDestroyed || !s.lockedTargetId) continue;
        if (!fijan.has(s.lockedTargetId)) fijan.set(s.lockedTargetId, new Set());
        fijan.get(s.lockedTargetId).add(s.id);
    }

    for (const ship of ships.values()) {
        if (ship.isNPC || !ship.token) continue;
        let st = naves.get(ship.id);
        if (!st) { st = estadoDe(ship); naves.set(ship.id, st); continue; }
        const p = piloto(ship);
        if (ship.isDestroyed) { st.fijadores = new Set(); continue; }

        if (st.bienvenida && ahora >= st.bienvenida) {
            st.bienvenida = 0;
            evento(ship, 'bienvenida');
        }
        // Salto de sistema (y aviso si es de seguridad baja).
        if (ship.systemId !== st.systemId) {
            st.systemId = ship.systemId;
            st.fijadores = new Set();
            // En seguridad baja, el aviso importa mas que el comentario del salto.
            if (opciones.seguridadDe(ship.systemId) < 0.5) evento(ship, 'seguridad_baja');
            else evento(ship, 'salto');
        }
        // Despegue y aterrizaje. El aterrizaje se decide un poco despues:
        // el golpe (impactoAterrizaje) llega en el mismo tic o el siguiente.
        if (st.landed && !ship.isLanded && !ship.guardada) evento(ship, 'despegue');
        if (!st.landed && ship.isLanded) st.aterriza = ahora;
        st.landed = !!ship.isLanded;
        if (st.aterriza && ahora - st.aterriza >= 700) {
            const brusco = st.impacto && st.impacto.t >= st.aterriza - 1500 && st.impacto.v >= Ajustes.valor('ia_impacto_brusco');
            st.aterriza = null;
            st.impacto = null;
            evento(ship, brusco ? 'aterrizaje_brusco' : 'aterrizaje');
        }
        if (!st.warping && ship.isWarping) evento(ship, 'curvatura');
        st.warping = !!ship.isWarping;

        // Daños: al cruzar cada umbral hacia abajo, no mientras se esta debajo.
        const escudo = ship.shield || 0;
        if (st.shield > 0.5 && escudo <= 0.5 && (ship.maxShield || 0) > 0) evento(ship, 'escudo');
        st.shield = escudo;
        const nivel = nivelCasco(ship);
        if (nivel > st.hullNivel) evento(ship, nivel === 2 ? 'casco_critico' : 'casco');
        st.hullNivel = nivel;

        // Que te fijen: una nave nueva apuntandote.
        const ahoraFijan = fijan.get(ship.id) || new Set();
        let nuevo = false;
        for (const id of ahoraFijan) if (!st.fijadores.has(id)) nuevo = true;
        st.fijadores = ahoraFijan;
        // Tras avisar de una emboscada (emboscadas.js), «nos atacan» sobra.
        if (nuevo && !((ship._emboscadaAvisada || 0) > ahora)) evento(ship, 'ataque');

        // Misiles en camino: uno, o una salva si llegan juntos.
        if (st.misiles && ahora - st.misiles.t >= VENTANA_SALVA_MS) {
            const n = st.misiles.n;
            st.misiles = null;
            evento(ship, n >= 2 ? 'misiles_salva' : 'misil_entrante');
        }

        // Horas de vuelo, y un rato de calma de vez en cuando.
        if (!ship.isLanded && p) {
            p.minutosVuelo = (p.minutosVuelo || 0) + dt / 60000;
            const calma = Config.lee().calmaMin * 60000;
            if (!ship.isWarping && ahora - st.ultimoEvento > calma && ahora - (p._ultimaHabla || 0) > calma) {
                st.ultimoEvento = ahora;
                // Con muebles de ambiente fabricados a bordo, a veces de buen
                // humor en vez de la calma de siempre (deco_mejoras.js).
                const humor = require('../deco_mejoras').bono(ship, 'humor');
                if (!evento(ship, 'sinceridad')
                    && !(humor > 0 && Math.random() < humor && evento(ship, 'buen_humor'))) evento(ship, 'calma');
            }
        }
    }

    // Frases esperando su voz.
    pendientes = pendientes.filter((pend) => {
        if (!naves.has(pend.shipId)) return false;
        return !intentaEnviar(pend, ahora);
    });

    if (ahora - ultimoPregrabado > PREGRABA_MS) {
        ultimoPregrabado = ahora;
        pregraba();
        for (const id in locutores) locutores[id].salud(ahora);
    }
    if (sucio && ahora - ultimaGuarda > GUARDA_MS) guarda(ahora);
    if (ahora - ultimoEstado > ESTADO_MS) escribeEstado(ahora);
}


/** Graba la siguiente pieza fija que falte, si ni la radio ni la IA estan ocupadas. */
function pregraba() {
    const lista = Frases.fijas(Config.leeFrases());
    const faltan = lista.filter((t) => !locutor.tiene(t));
    pregrabado = { hechas: lista.length - faltan.length, total: lista.length };
    if (faltan.length && locutor.libre() && opciones.radioLibre()) locutor.pide(faltan[0], PREGRABA, true);
    // Los otros idiomas, cuando el español ya esta entero.
    if (faltan.length) return;
    for (const id in locutores) {
        if (id === Idioma.BASE) continue;
        const loc = locutores[id];
        const otras = Idioma.deClaves(lista, id);
        const faltanOtras = otras.filter((t) => !loc.tiene(t));
        pregrabado[id] = { hechas: otras.length - faltanOtras.length, total: otras.length };
        if (faltanOtras.length && loc.libre() && locutor.libre() && opciones.radioLibre()) { loc.pide(faltanOtras[0], PREGRABA, true); return; }
    }
}


function guarda(ahora) {
    ultimaGuarda = ahora;
    sucio = false;
    // Lo que empieza por _ es de esta sesion (recientes, pausas): no se guarda.
    const limpio = {};
    for (const [tok, p] of Object.entries(pilotos)) {
        limpio[tok] = {};
        for (const [k, v] of Object.entries(p)) if (!k.startsWith('_')) limpio[tok][k] = v;
    }
    try { Config.escribeJson(Config.ARCHIVOS.pilotos, limpio); } catch (e) { sucio = true; }
}


function escribeEstado(ahora) {
    ultimoEstado = ahora;
    const conectados = new Set();
    for (const [id] of naves) conectados.add(id);
    const lista = [];
    for (const [tok, p] of Object.entries(pilotos)) {
        const u = ultimas.get(tok) || [];
        lista.push({
            nombre: p.nombre || '', etapa: cerebro.etapa(p), nivel: p.nivel || 'normal',
            contadores: Object.fromEntries(CONTADORES.map((k) => [k, p[k] || 0]).concat([['horas', Math.floor((p.minutosVuelo || 0) / 60)]])),
            ultimas: u.slice().reverse(), ultimaVez: u.length ? u[u.length - 1].t : 0,
        });
    }
    lista.sort((a, b) => b.ultimaVez - a.ultimaVez);
    try {
        Config.escribeJson(Config.ARCHIVOS.estado, {
            escrito: ahora, config: Config.lee(), pregrabado, locutor: locutor.resumen(),
            pilotos: lista.slice(0, 50), conectados: conectados.size,
        });
    } catch (e) { /* el panel se queda con el anterior */ }
}


// ------------------------------------------------------------ avisos del servidor

function misil(atacante, objetivo) {
    if (objetivo && !objetivo.isNPC && objetivo.token) {
        const st = naves.get(objetivo.id);
        if (st) {
            if (!st.misiles) st.misiles = { n: 0, t: Date.now() };
            st.misiles.n++;
        }
    }
    if (atacante && !atacante.isNPC && atacante.token) {
        if (atacante.misiles === 0) evento(atacante, 'sin_misiles');
        else evento(atacante, 'misil_propio', { misiles: atacante.misiles });
    }
}

function misilAcaba(atacante, objetivo, acierta) {
    // Si el misil lo ha matado, ya habla la muerte.
    if (objetivo && !objetivo.isNPC && objetivo.token && !objetivo.isDestroyed && (objetivo.hull || 0) > 0) {
        evento(objetivo, acierta ? 'misil_impacto' : 'misil_esquivado');
    }
    if (atacante && !atacante.isNPC && atacante.token) {
        evento(atacante, acierta ? 'misil_propio_acierto' : 'misil_propio_fallo');
    }
}

function impactoAterrizaje(ship, v) {
    const st = ship && naves.get(ship.id);
    if (st && (!st.impacto || v > st.impacto.v)) st.impacto = { v: v, t: Date.now() };
}

/** Al entrar: la bienvenida, unos segundos despues (que el cliente este listo). */
function entra(ship) {
    if (!ship || ship.isNPC) return;
    const st = estadoDe(ship);
    st.bienvenida = Date.now() + 5000;
    naves.set(ship.id, st);
}

function sale(ship) {
    if (!ship) return;
    naves.delete(ship.id);
    pendientes = pendientes.filter((x) => x.shipId !== ship.id);
}

/** Lo elige el capitan en sus ajustes. Se recuerda. */
function nivel(ship, n) {
    const p = piloto(ship);
    if (!p || !['normal', 'callada', 'silenciada'].includes(n)) return false;
    if (p.nivel !== n) { p.nivel = n; sucio = true; }
    return true;
}

function nivelDe(ship) {
    const p = piloto(ship);
    return p ? p.nivel || 'normal' : 'normal';
}


// ------------------------------------------------------------ HTTP

const TIPOS = { '.mp3': 'audio/mpeg', '.wav': 'audio/wav' };

/** GET /ia/voz/<archivo>. False si la ruta no es suya. */
function sirve(req, res) {
    let url;
    try { url = decodeURIComponent((req.url || '').split('?')[0]); } catch (e) { return false; }
    const m = url.match(/^\/ia\/voz\/([^/\\]+)$/);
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


/** Para los bancos: el estado interno. */
function _interno() {
    return { pilotos, naves, pendientes, locutor, cerebro };
}


module.exports = {
    inicia, tick, evento, guia, misil, misilAcaba, impactoAterrizaje, entra, sale, nivel, nivelDe, sirve,
    guarda: () => guarda(Date.now()), _interno, IMPACTO_BRUSCO,
};
