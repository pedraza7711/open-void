'use strict';

// ============================================================
//  CARRERAS DE SPEEDERS: LO QUE PASA EN EL CIRCUITO
//
//  Los circuitos los genera carreras.js y los coloca carreras_mundo.js;
//  aqui se corre en ellos. Todo lo que decide quien gana y quien cobra es
//  del servidor:
//
//   INSCRIPCION. Montado en el speeder junto a la linea de salida
//     (c_carrera_inscribe): se paga la cuota y se abre una carrera, o uno se
//     apunta a la que este abierta. Con alguien cerca del circuito y el
//     circuito parado un rato, la casa abre una sola (exhibicion): los de la
//     casa corren aunque nadie se apunte, y se puede apostar.
//   APUESTAS (c_carrera_apuesta). Mientras esta abierta, quien este en el
//     sistema cerca del circuito apuesta a cualquier piloto, a la cuota que
//     se le da en ese momento (de lo que se espera de cada uno).
//   SALIDA. Semaforo de SALIDA_S segundos; quien cruza la linea antes del
//     verde, penalizacion.
//   LOS DE LA CASA corren aqui, en una dimension: distancia recorrida,
//     velocidad y lado de la pista. Su velocidad sale del perfil del S-03 en
//     cada punto (carreras.perfil) por su habilidad, con errores en las
//     curvas cerradas (mas cuanto mas arriesgan). Rodean los obstaculos y se
//     adelantan entre ellos. Los clientes los pintan con lo que se manda.
//   LOS JUGADORES corren en su cliente (el speeder es suyo); aqui se sigue
//     lo que manda (c_speeder): se proyecta sobre la pista, se cuenta lo
//     recorrido y se comprueba cada puerta. Un salto imposible (mas de lo que
//     da el speeder entre dos avisos) descalifica; atajar fuera de la pista o
//     saltarse puertas, penaliza.
//   FIN. Premios de la bolsa (cuotas de todos mas el patrocinio), apuestas,
//     records del circuito y la noticia al sistema.
//
//  LA CANTINA (nivel -3 de la galeria del subte, CantinaCarreras.gd): quien
//  esta dentro ve las carreras del sistema por las pantallas y apuesta desde
//  las maquinas sin estar cerca del circuito. Con alguien en la cantina, la
//  casa va abriendo carreras en los circuitos del sistema, por turnos, aunque
//  no haya nadie en el planeta (c_cantina_entra / c_cantina_sale).
//
//  Tambien hay VUELTA CRONOMETRADA (modo 'crono'): sin rivales ni cuota, el
//  reloj arranca al cruzar la linea y para al volver a cruzarla; cuenta para
//  el record de vuelta.
//
//  Mensajes: c_carrera_inscribe {circuitoId, modo}, c_carrera_apuesta
//  {circuitoId, piloto, cantidad}, c_carrera_retira, c_carrera_info
//  {circuitoId} -> s_carrera {accion, ...}; a todo el sistema, mientras hay
//  algo: s_carrera_estado (5 por segundo), s_carrera_evento y s_carrera_fin.
// ============================================================

const Carreras = require('./carreras.js');
const Mundo = require('./carreras_mundo.js');
const Puestos = require('./puestos.js');
const Ajustes = require('./ajustes');
const LocalesPueblo = require('./locales_pueblo.js');

const TICK_MS = 100;
const DIFUNDE_MS = 200;
const SALIDA_S = 5;
// Lejos de la linea para inscribirse, y del centro para seguir en carrera.
const ALCANCE_LINEA = 220;
const ALCANCE_APUESTA = 4000;
// Lo que el S-03 puede hacer de verdad entre dos avisos (con margen de red).
const VEL_IMPOSIBLE = 90;
const HUECO_PUERTA = 9;       // m por fuera del borde que aun cuenta como pasar
const PENAL_PUERTA = 5;       // s
const PENAL_SALIDA = 5;       // s
const TRAS_GANADOR_S = 40;    // los que quedan, a lo sumo esto despues del primero
const FUERA_S = 8;            // sin speeder o lejos tanto rato: abandona

let ctx = null;
// circuitoId -> sesion (una a la vez por circuito)
const sesiones = new Map();
// circuitoId -> ms en que acabo la ultima (para la de exhibicion)
const ultimaVez = new Map();
// systemId -> { t: ms en que acabo la ultima carrera del sistema, turno: indice del circuito siguiente }
const cantinaSis = new Map();
// Quien esta en la cantina manda c_cantina_entra cada ~30 s; sin eso, se da por ido.
const CANTINA_VIVO_MS = 90000;
let seq = 0;

function envia(socket, datos) {
    if (socket && socket.readyState === 1) socket.send(JSON.stringify(datos));
}

/** El planeta (entidad) y el circuito de un id, o nulls. */
function circuitoPorId(id) {
    const c = Mundo.busca(String(id || ''));
    if (!c || !ctx) return { c: null, planeta: null };
    return { c, planeta: ctx.ships.get(c.planetId) || null };
}

/** El speeder montado de un piloto, en el marco del circuito: {x, y, z, v} o null. */
function speederEn(ship, c, planeta) {
    const sp = ship && ship.speeder;
    if (!ship || !ship.isOnFoot || !sp || sp.m !== 1 || !planeta || ship.systemId !== planeta.systemId) return null;
    const l = Puestos.aLocal(c, sp.x - planeta.x, sp.y - planeta.y, sp.z - planeta.z);
    return { x: l.x, y: l.y, z: l.z, v: Number(sp.v) || 0, t: sp.t || Date.now() };
}

// ------------------------------------------------------------
//  La pista como linea: proyectar un punto
// ------------------------------------------------------------

/**
 * La muestra mas cercana a (x, z) cerca de `i0` (o en toda la pista si
 * i0 < 0 o se ha ido lejos) y lo que queda a la derecha (lat). Devuelve
 * {i, s, lat, dist} con s en metros desde la linea (0..L).
 */
function proyecta(plano, x, z, i0 = -1) {
    const pista = plano.pista;
    const n = pista.length;
    const busca = (desde, hasta) => {
        let mejor = -1, md = Infinity;
        for (let j = desde; j <= hasta; j++) {
            const i = ((j % n) + n) % n;
            const dx = x - pista[i][0], dz = z - pista[i][2];
            const d = dx * dx + dz * dz;
            if (d < md) { md = d; mejor = i; }
        }
        return [mejor, Math.sqrt(md)];
    };
    let [i, d] = i0 >= 0 ? busca(i0 - 40, i0 + 40) : [-1, Infinity];
    if (i < 0 || d > plano.ancho * 2.5) [i, d] = busca(0, n - 1);
    const t = plano._t[i];
    const dx = x - pista[i][0], dz = z - pista[i][2];
    const a = dx * t[0] + dz * t[1];
    const lat = dx * -t[1] + dz * t[0];
    const L = n * plano.paso;
    const s = (((i * plano.paso + a) % L) + L) % L;
    return { i, s, lat, dist: d };
}

// ------------------------------------------------------------
//  Sesiones
// ------------------------------------------------------------

function nuevaSesion(c, planeta, modo, ahora, inscripcionS = 0) {
    const plano = Mundo.plano(c);
    const L = plano.pista.length * plano.paso;
    const ses = {
        id: 'carrera_' + (++seq),
        circuitoId: c.id, planetId: c.planetId, systemId: planeta.systemId,
        modo,                         // 'carrera' | 'crono'
        estado: modo === 'crono' ? 'crono' : 'inscripcion',
        desde: ahora,
        plazo: modo === 'crono' ? 0 : ahora + (inscripcionS || Ajustes.valor('carrera_inscripcion_s')) * 1000,
        verde: 0,
        // NAVES_CARRERA_VUELTAS: los bancos corren menos vueltas.
        vueltas: modo === 'crono' ? 1 : Number(process.env.NAVES_CARRERA_VUELTAS) || plano.vueltas,
        L,
        cuota: modo === 'crono' ? 0 : Math.round(plano.cuota * Ajustes.valor('carrera_cuota_mult')),
        pilotos: [],
        apuestas: [],
        primeroEn: 0,
        cerrada: false,
    };
    if (modo === 'carrera') {
        plano.rivales.forEach((r, k) => {
            ses.pilotos.push({
                tipo: 'npc', id: r.id, nombre: r.nombre, mote: r.mote, rival: r,
                slot: k, d: 0, v: 0, lat: 0, vuelta: 0, vueltas: [], inicioVuelta: 0,
                penal: 0, estado: 'parrilla', fin: 0, error: 0, pierde: 0, puerta: 1,
            });
        });
        colocaParrilla(ses, plano);
    }
    sesiones.set(c.id, ses);
    return ses;
}

/** Cada piloto, en su hueco de la parrilla (los jugadores, detras de los de la casa). */
function colocaParrilla(ses, plano) {
    const slots = plano.parrilla;
    ses.pilotos.forEach((p, k) => {
        const g = slots[Math.min(k, slots.length - 1)];
        const extra = k >= slots.length ? (k - slots.length + 1) * 9 : 0;
        p.slot = k;
        const sG = g.i * plano.paso;
        p.d = (sG > ses.L / 2 ? sG - ses.L : sG) - extra;
        if (p.tipo === 'npc') p.lat = g.lat;
    });
}

function pilotoDe(ses, shipId) {
    return ses.pilotos.find((p) => p.tipo === 'jugador' && p.shipId === shipId) || null;
}

/** La sesion en la que corre (o espera) un piloto, si la hay. */
function sesionDe(shipId) {
    for (const ses of sesiones.values()) if (pilotoDe(ses, shipId)) return ses;
    return null;
}

// ------------------------------------------------------------
//  Cuotas de apuesta
// ------------------------------------------------------------

/** Tiempo de carrera que se espera de cada piloto (s). */
function esperado(ses, plano, p) {
    const c = Mundo.busca(ses.circuitoId);
    if (p.tipo === 'npc') return (plano.vueltaIdeal / p.rival.habilidad) * (1 + 0.035 * p.rival.riesgo) * ses.vueltas;
    const mejor = c && c.mejores && c.mejores[p.token];
    return (mejor ? mejor * 1.02 : plano.vueltaIdeal / 0.92) * ses.vueltas;
}

/** Cuota de cada piloto: 0,92 / su probabilidad de ganar. */
function cuotas(ses) {
    const c = Mundo.busca(ses.circuitoId);
    if (!c) return {};
    const plano = Mundo.plano(c);
    const ts = ses.pilotos.map((p) => esperado(ses, plano, p));
    const tmin = Math.min(...ts);
    const sigma = tmin * 0.03;
    const w = ts.map((t) => Math.exp(-(t - tmin) / sigma));
    const suma = w.reduce((a, b) => a + b, 0) || 1;
    const out = {};
    ses.pilotos.forEach((p, k) => {
        const prob = w[k] / suma;
        out[p.id] = Math.round(Math.max(1.1, Math.min(30, 0.92 / Math.max(prob, 0.001))) * 10) / 10;
    });
    return out;
}

// ------------------------------------------------------------
//  Lo que piden los jugadores
// ------------------------------------------------------------

function respuesta(ship, accion, extra) {
    return Object.assign({ type: 's_carrera', accion, credits: Math.floor(ship.credits || 0) }, extra);
}

function inscribe(ship, socket, data, ahora = Date.now()) {
    const { c, planeta } = circuitoPorId(data.circuitoId);
    const modo = data.modo === 'crono' ? 'crono' : 'carrera';
    const mal = (motivo) => envia(socket, respuesta(ship, 'inscribe', { ok: false, motivo, circuitoId: data.circuitoId }));
    if (!c || !planeta) return mal('no_existe');
    const pos = speederEn(ship, c, planeta);
    if (!pos) return mal('sin_speeder');
    const plano = Mundo.plano(c);
    const pr = proyecta(plano, pos.x, pos.z);
    const sLinea = Math.min(pr.s, ses_L(plano) - pr.s);
    if (modo === 'carrera' && (sLinea > ALCANCE_LINEA || pr.dist > plano.ancho * 2)) return mal('lejos');
    if (modo === 'crono' && pr.dist > plano.ancho * 3) return mal('lejos');
    if (sesionDe(ship.id)) return mal('ya_inscrito');
    // Quien ha apostado en la que esta abierta no se apunta a correrla.
    const abierta = sesiones.get(c.id);
    if (abierta && abierta.apuestas.some((a) => a.shipId === ship.id)) return mal('apostaste');
    let ses = sesiones.get(c.id);
    if (ses && (ses.modo !== modo || ses.estado !== 'inscripcion') && modo === 'carrera') return mal('en_curso');
    if (ses && modo === 'crono') return mal('ocupado');
    const cuota = ses ? ses.cuota : Math.round(plano.cuota * Ajustes.valor('carrera_cuota_mult'));
    if (modo === 'carrera' && (ship.credits || 0) < cuota) return mal('sin_creditos');
    if (!ses) ses = nuevaSesion(c, planeta, modo, ahora);
    if (modo === 'carrera' && ses.pilotos.length >= plano.parrilla.length + 4) return mal('llena');
    if (modo === 'carrera') ship.credits -= cuota;
    const p = {
        tipo: 'jugador', id: 'j' + ship.id, shipId: ship.id, token: ship.token, nombre: ship.name || 'Piloto',
        d: 0, v: 0, lat: pr.lat, vuelta: 0, vueltas: [], inicioVuelta: 0, penal: 0,
        estado: modo === 'crono' ? 'lanzado' : 'parrilla', fin: 0, i: pr.i, ultimoT: pos.t, ultimoD: 0,
        puerta: 1, fuera: 0, pagado: cuota * (modo === 'carrera' ? 1 : 0),
    };
    ses.pilotos.push(p);
    if (modo === 'carrera') {
        colocaParrilla(ses, plano);
        // Lo recorrido se mide desde donde esta ahora (detras de la linea: negativo).
        p.d = pr.s > ses.L / 2 ? pr.s - ses.L : pr.s;
        // Si la abrio la casa y faltaba poco, se da tiempo a llegar a la parrilla.
        ses.plazo = Math.max(ses.plazo, ahora + Math.min(15000, Ajustes.valor('carrera_inscripcion_s') * 1000));
    } else {
        p.d = pr.s > ses.L / 2 ? pr.s - ses.L : pr.s;
        p.ultimoD = p.d;
    }
    p.ultimoD = p.d;
    if (ctx.guardaFichaDe) ctx.guardaFichaDe(ship);
    console.log(`[CARRERAS] ${ship.name} se inscribe en ${c.nombre} (${modo}${cuota ? ', ' + cuota + ' CR' : ''})`);
    envia(socket, respuesta(ship, 'inscribe', { ok: true, circuitoId: c.id, carreraId: ses.id, modo, cuota: p.pagado,
        hueco: p.slot !== undefined ? p.slot : -1 }));
    difunde(ses, true);
}

function ses_L(plano) {
    return plano.pista.length * plano.paso;
}

function apuesta(ship, socket, data) {
    const { c, planeta } = circuitoPorId(data.circuitoId);
    const mal = (motivo) => envia(socket, respuesta(ship, 'apuesta', { ok: false, motivo }));
    if (!c || !planeta) return mal('no_existe');
    const ses = sesiones.get(c.id);
    if (!ses || ses.modo !== 'carrera' || ses.estado !== 'inscripcion') return mal('cerrada');
    if (ship.systemId !== planeta.systemId) return mal('lejos');
    // Cerca del circuito (a pie, montado o en la nave) o en la cantina del sistema.
    if (!enCantina(ship, planeta.systemId)) {
        const xs = ship.isOnFoot && ship.footX !== undefined ? [ship.footX, ship.footY, ship.footZ] : [ship.x, ship.y, ship.z];
        const l = Puestos.aLocal(c, xs[0] - planeta.x, xs[1] - planeta.y, xs[2] - planeta.z);
        if (Math.hypot(l.x, l.z) > c.radio + ALCANCE_APUESTA || Math.abs(l.y) > 3000) return mal('lejos');
    }
    const quien = ses.pilotos.find((p) => p.id === String(data.piloto || ''));
    if (!quien) return mal('no_corre');
    // Quien corre no apuesta (ni a si mismo ni contra nadie): como en el deporte de verdad.
    if (pilotoDe(ses, ship.id)) return mal('corres');
    const cantidad = Math.floor(Number(data.cantidad) || 0);
    if (cantidad < 10) return mal('poco');
    const yaPuesto = ses.apuestas.filter((a) => a.shipId === ship.id).reduce((s, a) => s + a.cantidad, 0);
    if (yaPuesto + cantidad > Ajustes.valor('carrera_apuesta_max')) return mal('tope');
    if ((ship.credits || 0) < cantidad) return mal('sin_creditos');
    const cuota = cuotas(ses)[quien.id] || 2;
    ship.credits -= cantidad;
    ses.apuestas.push({ shipId: ship.id, token: ship.token, nombre: ship.name, piloto: quien.id, pilotoNombre: quien.nombre,
        cantidad, cuota });
    if (ctx.guardaFichaDe) ctx.guardaFichaDe(ship);
    console.log(`[CARRERAS] ${ship.name} apuesta ${cantidad} CR a ${quien.nombre} (x${cuota})`);
    envia(socket, respuesta(ship, 'apuesta', { ok: true, piloto: quien.id, nombrePiloto: quien.nombre, cantidad, cuota }));
}

function retira(ship, socket) {
    const ses = sesionDe(ship.id);
    if (!ses) return envia(socket, respuesta(ship, 'retira', { ok: false, motivo: 'no_inscrito' }));
    const p = pilotoDe(ses, ship.id);
    // Antes de la salida se devuelve la cuota; despues, abandona.
    if (ses.estado === 'inscripcion' || ses.estado === 'crono') {
        ship.credits = (ship.credits || 0) + (p.pagado || 0);
        ses.pilotos.splice(ses.pilotos.indexOf(p), 1);
        if (ses.modo === 'crono') cierra(ses, Date.now(), true);
    } else if (p.estado !== 'fin') {
        p.estado = 'fuera';
    }
    envia(socket, respuesta(ship, 'retira', { ok: true }));
    difunde(ses, true);
}

function info(ship, socket, data) {
    const c = Mundo.busca(String(data.circuitoId || ''));
    if (!c) return envia(socket, respuesta(ship, 'info', { ok: false, motivo: 'no_existe' }));
    const ses = sesiones.get(c.id);
    envia(socket, respuesta(ship, 'info', {
        ok: true, circuitoId: c.id, nombre: c.nombre, records: c.records, carreras: c.carreras || 0,
        mejorMia: (c.mejores && c.mejores[ship.token]) || 0,
        cuota: Math.round(Mundo.plano(c).cuota * Ajustes.valor('carrera_cuota_mult')),
        patrocinio: patrocinio(c),
        sesion: ses ? resumen(ses) : null,
        cuotas: ses && ses.modo === 'carrera' ? cuotas(ses) : {},
        misApuestas: ses ? ses.apuestas.filter((a) => a.shipId === ship.id) : [],
    }));
}

function patrocinio(c) {
    return Math.round([0, 400, 2000, 8000][c.categoria || 1] * Ajustes.valor('carrera_patrocinio_mult'));
}

/** Lo que se manda de una sesion (estado y pilotos). */
function resumen(ses, ahora = Date.now()) {
    const orden = clasificacion(ses);
    return {
        carreraId: ses.id, circuitoId: ses.circuitoId, modo: ses.modo, estado: ses.estado,
        quedan: ses.estado === 'inscripcion' ? Math.max(0, ses.plazo - ahora) : ses.estado === 'salida' ? Math.max(0, ses.verde - ahora) : 0,
        reloj: ses.verde && ahora > ses.verde ? ahora - ses.verde : 0,
        vueltas: ses.vueltas, cuota: ses.cuota, largo: ses.L,
        bolsa: bolsa(ses),
        // [id, nombre, tipo, d, lat, v, vuelta, pos, estado, tiempo]
        pilotos: ses.pilotos.map((p) => [p.id, p.nombre, p.tipo === 'npc' ? 0 : 1, Math.round(p.d * 10) / 10,
            Math.round(p.lat * 100) / 100, Math.round(p.v * 10) / 10, p.vuelta, orden.indexOf(p) + 1, p.estado,
            p.fin ? Math.round((p.fin - ses.verde) / 10) / 100 + p.penal : 0]),
    };
}

function bolsa(ses) {
    const c = Mundo.busca(ses.circuitoId);
    if (ses.modo !== 'carrera' || !c) return 0;
    return Math.round(ses.cuota * ses.pilotos.length + patrocinio(c));
}

/** Por orden: los que han llegado (por tiempo) y luego por lo recorrido. */
function clasificacion(ses) {
    const tiempo = (p) => (p.fin - ses.verde) / 1000 + p.penal;
    return ses.pilotos.slice().sort((a, b) => {
        const fa = a.estado === 'fin', fb = b.estado === 'fin';
        if (fa && fb) return tiempo(a) - tiempo(b);
        if (fa !== fb) return fa ? -1 : 1;
        const oa = a.estado === 'fuera' || a.estado === 'descalificado', ob = b.estado === 'fuera' || b.estado === 'descalificado';
        if (oa !== ob) return oa ? 1 : -1;
        return b.d - a.d;
    });
}

// ------------------------------------------------------------
//  El tick
// ------------------------------------------------------------

function tick(ahora = Date.now()) {
    abreExhibiciones(ahora);
    for (const ses of [...sesiones.values()]) {
        const c = Mundo.busca(ses.circuitoId);
        const planeta = c && ctx.ships.get(c.planetId);
        if (!c || !planeta) { sesiones.delete(ses.circuitoId); continue; }
        const plano = Mundo.plano(c);
        // El intervalo real (en Windows un setInterval de 100 ms dura ~109).
        const dt = Math.min(0.3, ses.tickT ? (ahora - ses.tickT) / 1000 : TICK_MS / 1000);
        ses.tickT = ahora;
        if (ses.estado === 'inscripcion') {
            sigueJugadores(ses, c, planeta, plano, ahora, false);
            if (ahora >= ses.plazo) {
                ses.estado = 'salida';
                ses.verde = ahora + SALIDA_S * 1000;
                evento(ses, 'salida', `Pilotos a la parrilla: salida en ${SALIDA_S} segundos`);
            }
        } else if (ses.estado === 'salida') {
            sigueJugadores(ses, c, planeta, plano, ahora, false);
            if (ahora >= ses.verde) {
                ses.estado = 'corriendo';
                for (const p of ses.pilotos) {
                    if (p.estado === 'parrilla') p.estado = 'corre';
                    p.inicioVuelta = ses.verde;
                    // Lo que hubiera dado vueltas antes de la salida no cuenta:
                    // se mide desde la linea, por el lado corto.
                    if (p.tipo === 'jugador') {
                        const s = ((p.d % ses.L) + ses.L) % ses.L;
                        p.d = s > ses.L / 2 ? s - ses.L : s;
                    }
                }
                evento(ses, 'verde', '¡Verde! ¡Arrancan!');
            }
        } else if (ses.estado === 'corriendo' || ses.estado === 'crono') {
            for (const p of ses.pilotos) if (p.tipo === 'npc' && p.estado === 'corre') mueveNpc(ses, plano, p, dt, ahora);
            sigueJugadores(ses, c, planeta, plano, ahora, true);
            const vivos = ses.pilotos.filter((p) => p.estado === 'corre' || p.estado === 'lanzado');
            const plazoFin = ses.primeroEn && ahora - ses.primeroEn > TRAS_GANADOR_S * 1000;
            const sinJugadores = ses.modo === 'carrera' && !ses.pilotos.some((p) => p.tipo === 'jugador' && (p.estado === 'corre'))
                && ses.pilotos.some((p) => p.tipo === 'jugador');
            if (!vivos.length || plazoFin || (ses.modo === 'crono' && !ses.pilotos.length)
                || (sinJugadores && (ses.jugadoresFuera = ses.jugadoresFuera || ahora) && ahora - ses.jugadoresFuera > 3000)) {
                cierra(ses, ahora);
            }
        } else if (ses.estado === 'fin' && ahora - ses.desde > 15000) {
            sesiones.delete(ses.circuitoId);
        }
        if (!ses._difundido || ahora - ses._difundido >= DIFUNDE_MS) difunde(ses);
    }
}

/** El de la casa avanza: su velocidad tope aqui, sus errores, su lado de la pista. */
function mueveNpc(ses, plano, p, dt, ahora) {
    const n = plano.pista.length;
    const r = p.rival;
    const s = ((p.d % ses.L) + ses.L) % ses.L;
    const i = Math.floor(s / plano.paso) % n;
    // Lo que da el S-03 aqui por su habilidad; mira un poco por delante
    // para frenar a tiempo (el perfil ya trae las frenadas).
    let quiere = plano._v[i] * r.habilidad * Ajustes.valor('carrera_npc_ritmo');
    // Un error: se abre en una curva cerrada y pierde un rato.
    if (p.pierde > 0) {
        p.pierde -= dt;
        quiere *= 0.55;
    } else if (Math.abs(plano._k[i]) > 1 / 70 && p.error !== i) {
        p.error = i;
        const prob = 0.012 + 0.03 * r.riesgo * (1.05 - r.habilidad) * 10 * Ajustes.valor('carrera_npc_errores');
        if (Math.random() < prob) p.pierde = 0.8 + Math.random() * 1.2;
    }
    // Rebufo y tapones: alguien justo delante en el mismo carril.
    for (const o of ses.pilotos) {
        if (o === p || (o.estado !== 'corre' && o.estado !== 'lanzado')) continue;
        const dd = o.d - p.d;
        if (dd > 0 && dd < 9 && Math.abs(o.lat - p.lat) < 2.6) {
            quiere = Math.min(quiere, Math.max(o.v - 0.5, 0));
            // Se abre para adelantar, hacia donde haya mas sitio.
            p.adelanta = (o.lat > 0 ? -1 : 1) * 3.2;
        }
    }
    const a = quiere > p.v ? Carreras.EMPUJE * 0.95 : Carreras.FRENO;
    p.v += Math.sign(quiere - p.v) * Math.min(Math.abs(quiere - p.v), a * dt);
    // Lado: su carril, por dentro en las curvas, rodeando lo que haya delante.
    const medio = plano.ancho / 2 - 2.2;
    let lado = r.carril * plano.ancho * 0.2;
    const kk = plano._k[(i + 4) % n];
    lado += Math.sign(kk) * Math.min(1, Math.abs(kk) * 45) * plano.ancho * 0.28;
    if (p.adelanta) {
        lado += p.adelanta;
        p.adelanta *= Math.exp(-dt * 0.8);
        if (Math.abs(p.adelanta) < 0.2) p.adelanta = 0;
    }
    for (const o of plano.obst) {
        const ds = ((o.i * plano.paso - s) % ses.L + ses.L) % ses.L;
        if (ds > 60) continue;
        if (Math.abs(o.lat) > plano.ancho / 2 + o.r) continue;
        const holgura = o.r + 2.4;
        if (Math.abs(lado - o.lat) < holgura) {
            const izq = o.lat - holgura, der = o.lat + holgura;
            const vaIzq = izq > -medio, vaDer = der < medio;
            if (vaIzq && (!vaDer || Math.abs(lado - izq) < Math.abs(lado - der))) lado = izq;
            else if (vaDer) lado = der;
        }
    }
    lado = Math.max(-medio, Math.min(medio, lado));
    p.lat += Math.sign(lado - p.lat) * Math.min(Math.abs(lado - p.lat), 7 * dt);
    const antes = p.d;
    p.d += p.v * dt;
    cuentaVueltas(ses, p, antes, p.d, ahora - dt * 1000, ahora);
}

/**
 * Lo recorrido pasa de d0 a d1 (entre los instantes t0 y t1): vueltas y
 * llegada. Las vueltas se cuentan desde `p.base` (0 en carrera: la linea;
 * en un crono, donde cruzo la linea lanzado y arranco el reloj).
 */
function cuentaVueltas(ses, p, d0, d1, t0, t1) {
    const cruce = (marca) => t0 + ((marca - d0) / Math.max(d1 - d0, 1e-6)) * (t1 - t0);
    if (p.estado === 'lanzado') {
        const linea = (Math.floor(d0 / ses.L) + 1) * ses.L;
        if (d1 < linea) return;
        const t = cruce(linea);
        p.base = linea;
        p.inicioVuelta = t;
        p.estado = 'corre';
        ses.verde = t;
        evento(ses, 'crono', `${p.nombre}: vuelta cronometrada en marcha`);
    }
    const base = p.base || 0;
    while (p.estado === 'corre' && d1 >= base + (p.vuelta + 1) * ses.L && d0 < base + (p.vuelta + 1) * ses.L + 1e-9) {
        const t = cruce(base + (p.vuelta + 1) * ses.L);
        p.vueltas.push((t - (p.inicioVuelta || ses.verde)) / 1000);
        p.inicioVuelta = t;
        p.vuelta++;
        if (p.vuelta >= ses.vueltas) {
            p.fin = t;
            p.estado = 'fin';
            if (!ses.primeroEn) ses.primeroEn = t1;
            const total = (t - ses.verde) / 1000 + p.penal;
            evento(ses, 'meta', `${p.nombre} cruza la meta: ${formatea(total)}`);
        }
    }
}

/** Sigue a los jugadores inscritos por lo que manda su speeder. */
function sigueJugadores(ses, c, planeta, plano, ahora, enCarrera) {
    for (const p of ses.pilotos) {
        if (p.tipo !== 'jugador' || p.estado === 'fin' || p.estado === 'fuera' || p.estado === 'descalificado') continue;
        const ship = ctx.ships.get(p.shipId);
        const pos = ship ? speederEn(ship, c, planeta) : null;
        if (!pos) {
            p.fuera += TICK_MS / 1000;
            if (p.fuera > FUERA_S && (enCarrera || ses.estado === 'salida')) {
                p.estado = 'fuera';
                aviso(p, '🏁 Abandonas la carrera: sin speeder o lejos del circuito');
            }
            continue;
        }
        if (pos.t === p.ultimoT) continue;           // nada nuevo de su cliente
        const dtRed = Math.max((pos.t - p.ultimoT) / 1000, 0.05);
        p.ultimoT = pos.t;
        const pr = proyecta(plano, pos.x, pos.z, p.i);
        if (process.env.NAVES_CARRERA_TRAZA) console.log(`[CARRERAS] ${p.nombre} local ${pos.x.toFixed(1)},${pos.y.toFixed(1)},${pos.z.toFixed(1)} s=${pr.s.toFixed(1)} lat=${pr.lat.toFixed(1)} dist=${pr.dist.toFixed(1)} d=${p.d.toFixed(1)} dt=${dtRed.toFixed(2)}`);
        p.i = pr.i;
        p.lat = pr.lat;
        p.v = pos.v;
        p.fuera = pr.dist > plano.ancho * 4 ? p.fuera + dtRed : 0;
        if (p.fuera > FUERA_S && enCarrera) {
            p.estado = 'fuera';
            aviso(p, '🏁 Te has ido demasiado lejos de la pista: abandonas');
            continue;
        }
        // Lo recorrido: lo que avanza la proyeccion (por el lado corto).
        const sAntes = ((p.d % ses.L) + ses.L) % ses.L;
        let ds = pr.s - sAntes;
        if (ds > ses.L / 2) ds -= ses.L;
        if (ds < -ses.L / 2) ds += ses.L;
        // Imposible para un S-03: o salto de red muy largo o trampa.
        if (Math.abs(ds) > VEL_IMPOSIBLE * dtRed + 25 && enCarrera) {
            const directo = Math.hypot(pos.x - (p.px || pos.x), pos.z - (p.pz || pos.z));
            if (directo > VEL_IMPOSIBLE * dtRed + 25) {
                p.estado = 'descalificado';
                aviso(p, '🏁 Descalificado: el cronometraje te ha visto saltar por el circuito');
                console.log(`[CARRERAS] ${p.nombre} descalificado: ${directo.toFixed(0)} m en ${dtRed.toFixed(2)} s`);
                continue;
            }
            // Ha atajado por dentro del lazo: cuenta lo recorrido, pero las
            // puertas del camino se dan por falladas (abajo).
        }
        p.px = pos.x; p.pz = pos.z;
        const d0 = p.d, d1 = p.d + ds;
        // Salida en falso: cruzar la linea antes del verde.
        if (!enCarrera && ses.modo === 'carrera' && d1 >= 0 && d0 < 0 && !p.enFalso) {
            p.enFalso = true;
            p.penal += PENAL_SALIDA;
            aviso(p, `🏁 ¡Salida en falso! +${PENAL_SALIDA} s`);
        }
        if (enCarrera) {
            // Puertas: al cruzar su punto, hay que ir por dentro de los conos.
            for (const g of plano.puertas) {
                if (g === 0) continue;
                const sg = g * plano.paso;
                const vuelta = Math.floor(d0 / ses.L);
                for (const base of [vuelta * ses.L, (vuelta + 1) * ses.L]) {
                    const marca = base + sg;
                    if (d0 < marca && d1 >= marca && p.estado === 'corre') {
                        const dentro = Math.abs(pr.lat) <= plano.ancho / 2 + HUECO_PUERTA && Math.abs(ds) < VEL_IMPOSIBLE * dtRed + 25;
                        if (!dentro) {
                            p.penal += PENAL_PUERTA;
                            aviso(p, `🏁 Puerta fallada: +${PENAL_PUERTA} s`);
                        }
                    }
                }
            }
            cuentaVueltas(ses, p, d0, d1, ahora - dtRed * 1000, ahora);
        }
        p.d = d1;
    }
}

// ------------------------------------------------------------
//  Abrir y cerrar
// ------------------------------------------------------------

/** La casa abre una carrera de exhibicion si hay alguien cerca y el circuito lleva rato parado. */
function abreExhibiciones(ahora) {
    abreCantinas(ahora);
    if (!(Ajustes.valor('carrera_exhibicion_s') > 0)) return;
    for (const planeta of ctx.ships.values()) {
        if (planeta.entityType !== 'planet' || !planeta.circuitos || !planeta.circuitos.length) continue;
        let gente = null;
        for (const s of ctx.ships.values()) {
            if (s.isNPC || !s.token || s.systemId !== planeta.systemId) continue;
            if (s.entityType && s.entityType !== 'ship') continue;
            (gente || (gente = [])).push(s);
        }
        if (!gente) continue;
        for (const c of planeta.circuitos) {
            if (sesiones.has(c.id)) continue;
            const ult = ultimaVez.get(c.id) || 0;
            if (ahora - ult < Ajustes.valor('carrera_exhibicion_s') * 1000) continue;
            const cerca = gente.some((s) => {
                const xs = s.isOnFoot && s.footX !== undefined ? [s.footX, s.footY, s.footZ] : [s.x, s.y, s.z];
                const l = Puestos.aLocal(c, xs[0] - planeta.x, xs[1] - planeta.y, xs[2] - planeta.z);
                return Math.hypot(l.x, l.z) < c.radio + 1500 && Math.abs(l.y) < 1500;
            });
            if (!cerca) {
                // Nadie: se cuenta desde ahora, para no abrir nada mas llegar.
                if (!ult) ultimaVez.set(c.id, ahora);
                continue;
            }
            if (!ult) { ultimaVez.set(c.id, ahora); continue; }
            const ses = nuevaSesion(c, planeta, 'carrera', ahora);
            ses.exhibicion = true;
            evento(ses, 'abre', `Se abre la inscripción en ${c.nombre}: ${ses.cuota} CR, salida en ${Math.round((ses.plazo - ahora) / 1000)} s. ¡Hagan sus apuestas!`);
        }
    }
}

// ------------------------------------------------------------
//  La cantina
// ------------------------------------------------------------

/** Si el piloto esta en la cantina de una ciudad del sistema (y sigue dando señales). */
function enCantina(ship, systemId, ahora = Date.now()) {
    const k = ship && ship.enCantina;
    if (!k || ahora - k.t > CANTINA_VIVO_MS) return false;
    if (systemId !== undefined && k.systemId !== systemId) return false;
    if (ship.systemId !== k.systemId) return false;
    // La cantina de un pueblo del desierto: sigue dentro, a pie.
    if (k.puestoId) return !!LocalesPueblo.donde(ctx.ships, ship, 'cantina', k.puestoId);
    // Sigue en esa ciudad, con la nave posada (como para el subte).
    if (process.env.NAVES_TEST_POSADO !== '1' && (!ship.isLanded || String(ship.landedCityId || '') !== k.ciudadId)) return false;
    return true;
}

/** Los circuitos de un sistema, en un orden fijo (para los turnos de la cantina). */
function circuitosDelSistema(systemId) {
    const out = [];
    for (const planeta of ctx.ships.values()) {
        if (planeta.entityType !== 'planet' || planeta.systemId !== systemId || !planeta.circuitos) continue;
        for (const c of planeta.circuitos) out.push({ c, planeta });
    }
    out.sort((a, b) => (a.c.id < b.c.id ? -1 : a.c.id > b.c.id ? 1 : 0));
    return out;
}

/** Con alguien en la cantina y nada corriendose en el sistema, la casa abre la siguiente. */
function abreCantinas(ahora) {
    const cada = Ajustes.valor('cantina_exhibicion_s');
    if (!(cada > 0)) return;
    const sistemas = new Set();
    for (const s of ctx.ships.values()) if (!s.isNPC && s.token && enCantina(s, undefined, ahora)) sistemas.add(s.enCantina.systemId);
    for (const systemId of sistemas) {
        // Ya hay una carrera (abierta o en marcha) en el sistema: esa es la que se ve.
        if ([...sesiones.values()].some((ses) => ses.systemId === systemId && ses.modo === 'carrera' && ses.estado !== 'fin')) continue;
        const lista = circuitosDelSistema(systemId);
        if (!lista.length) continue;
        let k = cantinaSis.get(systemId);
        if (!k) { k = { t: 0, turno: 0 }; cantinaSis.set(systemId, k); }
        if (k.t && ahora - k.t < cada * 1000) continue;
        for (let n = 0; n < lista.length; n++) {
            const { c, planeta } = lista[(k.turno + n) % lista.length];
            if (sesiones.has(c.id)) continue;           // un crono, o la que acaba de terminar
            k.turno = (k.turno + n + 1) % lista.length;
            const ses = nuevaSesion(c, planeta, 'carrera', ahora, Ajustes.valor('cantina_inscripcion_s'));
            ses.exhibicion = true;
            ses.cantina = true;
            evento(ses, 'abre', `Se abre la inscripción en ${c.nombre}: ${ses.cuota} CR, salida en ${Math.round((ses.plazo - ahora) / 1000)} s. ¡Hagan sus apuestas!`);
            console.log(`[CANTINA] la casa abre ${c.nombre} para la cantina del sistema ${systemId}`);
            break;
        }
    }
}

function entraCantina(ship, socket, data = {}) {
    let ciudadId = ship.isLanded ? String(ship.landedCityId || '') : '';
    let puestoId = '';
    // La cantina de un pueblo del desierto (LocalPueblo.gd): se entra a pie.
    if (data.puestoId) {
        const l = LocalesPueblo.donde(ctx.ships, ship, 'cantina', String(data.puestoId));
        if (!l) return envia(socket, { type: 's_cantina', accion: 'entra', ok: false, motivo: 'no_estas_en_la_cantina' });
        ciudadId = l.id;
        puestoId = l.puesto.id;
    }
    // NAVES_TEST_POSADO: solo para los bancos, que no pueden aterrizar de verdad (como el subte).
    if (ciudadId === '' && process.env.NAVES_TEST_POSADO === '1') ciudadId = 'prueba_' + ship.systemId;
    if (ciudadId === '') return envia(socket, { type: 's_cantina', accion: 'entra', ok: false, motivo: 'no_estas_en_ciudad' });
    const ya = ship.enCantina && ship.enCantina.ciudadId === ciudadId;
    ship.enCantina = { systemId: ship.systemId, ciudadId, t: Date.now() };
    if (puestoId) ship.enCantina.puestoId = puestoId;
    if (ya) return;                                     // la señal de que sigue dentro
    console.log(`[CANTINA] ${ship.name} entra en la cantina de ${ciudadId}`);
    const cuotasDe = {};
    for (const s of sesiones.values()) if (s.systemId === ship.systemId && s.modo === 'carrera') cuotasDe[s.circuitoId] = cuotas(s);
    envia(socket, { type: 's_cantina', accion: 'entra', ok: true, ciudadId, credits: Math.floor(ship.credits || 0),
        circuitos: circuitosDelSistema(ship.systemId).map(({ c, planeta }) => ({ id: c.id, nombre: c.nombre, planetId: planeta.id,
            planeta: planeta.name || planeta.id, categoria: c.categoria || 1, records: c.records || {}, carreras: c.carreras || 0 })),
        sesiones: delSistema(ship.systemId), cuotas: cuotasDe });
}

function saleCantina(ship, socket) {
    if (ship.enCantina) console.log(`[CANTINA] ${ship.name} sale de la cantina`);
    ship.enCantina = null;
    envia(socket, { type: 's_cantina', accion: 'sale', ok: true });
}

/** Lo que se ha cobrado en una carrera, en voz alta en las cantinas del sistema. */
function cantaPremios(ses, c, apuestas, ganadorNombre) {
    const cobran = apuestas.filter((a) => a.cobra > 0).map((a) => {
        const s = ctx.ships.get(a.shipId);
        return { nombre: (s && s.name) || 'Alguien', cantidad: a.cobra };
    });
    const msg = { type: 's_cantina_premio', circuitoId: c.id, nombre: c.nombre, ganador: ganadorNombre || '', cobran };
    for (const s of ctx.ships.values()) {
        if (s.isNPC || !enCantina(s, ses.systemId)) continue;
        ctx.sendToPlayer(s.id, msg);
    }
}

/** Fin: premios, apuestas, records y la noticia. */
function cierra(ses, ahora, sinNada = false) {
    if (ses.cerrada) return;
    ses.cerrada = true;
    ses.estado = 'fin';
    ses.desde = ahora;
    ultimaVez.set(ses.circuitoId, ahora);
    // El turno de la cantina cuenta desde que acaba cualquier carrera del sistema.
    if (!cantinaSis.has(ses.systemId)) cantinaSis.set(ses.systemId, { t: 0, turno: 0 });
    cantinaSis.get(ses.systemId).t = ahora;
    const c = Mundo.busca(ses.circuitoId);
    if (!c || sinNada) { sesiones.delete(ses.circuitoId); return; }
    // Los de la casa que siguen en pista: llegan cuando les tocaria a su
    // ritmo medio (asi todos quedan clasificados aunque se cierre antes).
    if (ses.verde && ahora > ses.verde) {
        for (const p of ses.pilotos) {
            if (p.tipo !== 'npc' || p.estado !== 'corre' || p.d <= 0) continue;
            const medio = p.d / ((ahora - ses.verde) / 1000);
            const falta = ses.vueltas * ses.L - p.d;
            p.fin = ahora + (falta / Math.max(medio, 5)) * 1000;
            p.estado = 'fin';
            p.estimado = true;
            while (p.vueltas.length < ses.vueltas) p.vueltas.push(0);
        }
    }
    const orden = clasificacion(ses);
    const premio = bolsa(ses);
    const resultados = [];
    const pagos = new Map();       // shipId -> creditos ganados
    const suma = (shipId, cr) => pagos.set(shipId, (pagos.get(shipId) || 0) + cr);
    orden.forEach((p, k) => {
        const llego = p.estado === 'fin';
        const tiempo = llego ? (p.fin - ses.verde) / 1000 + p.penal : 0;
        const hechas = p.vueltas.filter((v) => v > 0);
        const mejor = hechas.length ? Math.min(...hechas) : 0;
        let gana = 0;
        if (ses.modo === 'carrera' && llego && k < 3) gana = Math.round(premio * Mundo.plano(c).reparto[k]);
        if (p.tipo === 'jugador' && gana) suma(p.shipId, gana);
        resultados.push({ pos: k + 1, id: p.id, nombre: p.nombre, tipo: p.tipo, estado: p.estado,
            tiempo: Number(tiempo.toFixed(3)), mejorVuelta: Number(mejor.toFixed(3)), penal: p.penal, premio: gana,
            estimado: !!p.estimado });
        // Records: la vuelta de cualquiera (de la casa tambien), la carrera solo completa.
        if (mejor > 0 && Mundo.anotaRecord(c, 'vuelta', mejor, p.nombre)) {
            noticia(ses, `🏁 Récord de vuelta en ${c.nombre}: ${p.nombre}, ${formatea(mejor)}`);
        }
        if (p.tipo === 'jugador' && mejor > 0) {
            c.mejores = c.mejores || {};
            if (!c.mejores[p.token] || mejor < c.mejores[p.token]) c.mejores[p.token] = Number(mejor.toFixed(3));
        }
        if (ses.modo === 'carrera' && llego && !p.estimado && Mundo.anotaRecord(c, 'carrera' + ses.vueltas, tiempo, p.nombre)) {
            if (p.tipo === 'jugador') noticia(ses, `🏁 ${p.nombre} bate el récord de carrera de ${c.nombre}: ${formatea(tiempo)}`);
        }
    });
    // Apuestas: a quien gano.
    const ganador = orden[0] && orden[0].estado === 'fin' ? orden[0].id : null;
    const apuestas = [];
    for (const a of ses.apuestas) {
        const cobra = a.piloto === ganador ? Math.round(a.cantidad * a.cuota) : 0;
        if (cobra) suma(a.shipId, cobra);
        apuestas.push({ shipId: a.shipId, piloto: a.piloto, cantidad: a.cantidad, cuota: a.cuota, cobra });
    }
    for (const [shipId, cr] of pagos) {
        const s = ctx.ships.get(shipId);
        if (!s) continue;
        s.credits = (s.credits || 0) + cr;
        if (ctx.guardaFichaDe) ctx.guardaFichaDe(s);
    }
    if (ses.modo === 'carrera') Mundo.cuentaCarrera(c);
    Mundo.guarda();
    const fin = { type: 's_carrera_fin', circuitoId: c.id, carreraId: ses.id, modo: ses.modo, nombre: c.nombre,
        vueltas: ses.vueltas, bolsa: premio, resultados };
    ctx.broadcastEventToSystem(ses.systemId, fin);
    // A cada uno lo suyo: puesto, premio y apuestas.
    const tocados = new Set([...ses.pilotos.filter((p) => p.tipo === 'jugador').map((p) => p.shipId), ...ses.apuestas.map((a) => a.shipId)]);
    for (const shipId of tocados) {
        const s = ctx.ships.get(shipId);
        if (!s) continue;
        const mio = resultados.find((r) => r.id === 'j' + shipId) || null;
        const misAp = apuestas.filter((a) => a.shipId === shipId);
        ctx.sendToPlayer(shipId, { type: 's_carrera', accion: 'resultado', circuitoId: c.id, modo: ses.modo,
            mio, apuestas: misAp, ganado: pagos.get(shipId) || 0, credits: Math.floor(s.credits || 0) });
        if (ctx.IANave && mio && ses.modo === 'carrera') {
            ctx.IANave.evento(s, mio.pos === 1 && mio.estado === 'fin' ? 'carrera_gana' : 'carrera_pierde',
                { creditos: pagos.get(shipId) || 0 });
        }
    }
    if (ses.modo === 'carrera') cantaPremios(ses, c, apuestas, ganador ? resultados[0].nombre : '');
    if (ses.modo === 'carrera' && orden[0] && orden[0].estado === 'fin') {
        const g = resultados[0];
        noticia(ses, `🏁 ${g.nombre} gana ${c.nombre} en ${formatea(g.tiempo)}${g.premio ? ` y se lleva ${g.premio} CR` : ''}`);
    }
    console.log(`[CARRERAS] fin de ${c.nombre}: ` + resultados.slice(0, 3).map((r) => `${r.pos}. ${r.nombre} ${formatea(r.tiempo)}`).join(' · '));
}

function formatea(s) {
    if (!(s > 0)) return '--';
    const m = Math.floor(s / 60);
    const r = s - m * 60;
    return (m ? m + ':' + (r < 10 ? '0' : '') : '') + r.toFixed(2) + (m ? '' : ' s');
}

function difunde(ses, ya = false) {
    ses._difundido = Date.now();
    ctx.broadcastEventToSystem(ses.systemId, Object.assign({ type: 's_carrera_estado' }, resumen(ses)));
}

function evento(ses, tipo, texto) {
    // `cantina`: la abrio la casa para la cantina; el cliente no la pregona a todo el sistema (CarreraHUD).
    ctx.broadcastEventToSystem(ses.systemId, { type: 's_carrera_evento', circuitoId: ses.circuitoId, carreraId: ses.id,
        tipo, texto, cuotas: ses.modo === 'carrera' && tipo === 'abre' ? cuotas(ses) : undefined, cantina: !!ses.cantina });
}

function noticia(ses, texto) {
    ctx.broadcastEventToSystem(ses.systemId, { type: 's_carrera_evento', circuitoId: ses.circuitoId, carreraId: ses.id,
        tipo: 'noticia', texto, cantina: !!ses.cantina && !ses.pilotos.some((p) => p.tipo === 'jugador') });
}

function aviso(p, texto) {
    if (p.shipId) ctx.sendToPlayer(p.shipId, { type: 's_carrera', accion: 'aviso', texto });
}

// ------------------------------------------------------------
//  Enganche con el servidor
// ------------------------------------------------------------

function arranca(c) {
    ctx = c;
    setInterval(() => {
        try { tick(Date.now()); } catch (e) { console.log('[CARRERAS] tick: ' + (e.stack || e.message)); }
    }, TICK_MS);
}

/** Los mensajes de las carreras. Devuelve true si era suyo. */
function atiende(data, ship, socket) {
    if (!ship || !ctx) return false;
    if (data.type === 'c_cantina_entra') { entraCantina(ship, socket, data); return true; }
    if (data.type === 'c_cantina_sale') { saleCantina(ship, socket); return true; }
    if (!String(data.type).startsWith('c_carrera_')) return false;
    switch (data.type) {
        case 'c_carrera_inscribe': inscribe(ship, socket, data); return true;
        case 'c_carrera_apuesta': apuesta(ship, socket, data); return true;
        case 'c_carrera_retira': retira(ship, socket); return true;
        case 'c_carrera_info': info(ship, socket, data); return true;
        default: return false;
    }
}

/** Lo activo de un sistema, para quien acaba de llegar. */
function delSistema(systemId) {
    const out = [];
    for (const ses of sesiones.values()) if (ses.systemId === systemId) out.push(resumen(ses));
    return out;
}

module.exports = { arranca, atiende, tick, proyecta, cuotas, delSistema, formatea, enCantina,
    _sesiones: sesiones, _ultimaVez: ultimaVez, _cantinaSis: cantinaSis };
