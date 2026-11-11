'use strict';

// ============================================================
//  LA MESA DE RULETA DE LA CANTINA (una por ciudad)
//
//  Las reglas, en ruleta.js. Aqui la mesa: quien juega, lo apostado, la
//  bola y los pagos. Todo lo decide el servidor (el numero sale de
//  crypto.randomInt; el cliente solo pinta el giro hasta el que le dicen).
//
//  Solo se juega desde la cantina (carreras_juego.enCantina). Con alguien
//  dentro, la mesa da vueltas sola:
//
//    APUESTAS   ruleta_apuestas_s: se ponen y se quitan fichas
//               (c_ruleta_apuesta, c_ruleta_retira, c_ruleta_repite).
//    GIRANDO    «no va más»: sale el numero y la bola rueda GIRO_MS.
//    RESULTADO  se paga (lo apostado vuelve con lo ganado; la partage en
//               las suertes con el cero) y se queda en el historial.
//
//  Topes: ruleta_min por ficha, ruleta_max_dentro por casilla de dentro
//  (sumando lo de todos tus fichas en esa casilla), ruleta_max_fuera por
//  casilla de fuera y ruleta_max_ronda en total por ronda y piloto.
//
//  Mensajes: c_ruleta_mesa (pide el estado), c_ruleta_apuesta {tipo,
//  numeros, cantidad} o {anunciada, cantidad, n}, c_ruleta_retira,
//  c_ruleta_repite -> s_ruleta (estado de la mesa, a todos los de esa
//  cantina) y s_ruleta_resultado (lo tuyo, al acabar cada giro).
// ============================================================

const crypto = require('crypto');
const R = require('./ruleta.js');
const Ajustes = require('./ajustes');
const CarrerasJuego = require('./carreras_juego.js');

const TICK_MS = 250;
const GIRO_MS = 9000;
const RESULTADO_MS = 6000;
const HISTORIAL = 15;

let ctx = null;
const mesas = new Map();         // ciudadId -> mesa
const ultimas = new Map();       // shipId -> apuestas de su ultima ronda (para repetir)

function nuevaMesa(ciudadId, systemId) {
    const m = { ciudadId, systemId, fase: 'espera', hasta: 0, numero: null, historial: [], apuestas: [], ronda: 0, giroT: 0 };
    mesas.set(ciudadId, m);
    return m;
}

function mesaDe(ship) {
    if (!CarrerasJuego.enCantina(ship)) return null;
    const k = ship.enCantina;
    // Las cantinas de los pueblos no tienen ruleta (solo tragaperras y la tele).
    if (k.puestoId) return null;
    return mesas.get(k.ciudadId) || nuevaMesa(k.ciudadId, k.systemId);
}

function genteEn(m) {
    const out = [];
    for (const s of ctx.ships.values()) {
        if (!s.isNPC && s.enCantina && s.enCantina.ciudadId === m.ciudadId && CarrerasJuego.enCantina(s)) out.push(s);
    }
    return out;
}

// ------------------------------------------------------------
//  El estado que se manda
// ------------------------------------------------------------

function estado(m, para, ahora = Date.now()) {
    // Las fichas de la mesa, juntas por casilla y piloto.
    const juntas = new Map();
    for (const a of m.apuestas) {
        const k = a.clave + '|' + a.shipId;
        const j = juntas.get(k) || { tipo: a.tipo, numeros: a.numeros, clave: a.clave, cantidad: 0, nombre: a.nombre, mia: a.shipId === para.id };
        j.cantidad += a.cantidad;
        juntas.set(k, j);
    }
    return {
        type: 's_ruleta', fase: m.fase, quedan: Math.max(0, m.hasta - ahora), ronda: m.ronda,
        numero: m.fase === 'girando' || m.fase === 'resultado' ? m.numero : null,
        giro: m.fase === 'girando' ? { dura: GIRO_MS, pasado: ahora - m.giroT } : null,
        historial: m.historial, apuestas: [...juntas.values()],
        puesto: m.apuestas.filter((a) => a.shipId === para.id).reduce((s, a) => s + a.cantidad, 0),
        credits: Math.floor(para.credits || 0),
        topes: { min: Ajustes.valor('ruleta_min'), dentro: Ajustes.valor('ruleta_max_dentro'), fuera: Ajustes.valor('ruleta_max_fuera'),
            ronda: Ajustes.valor('ruleta_max_ronda') },
    };
}

function difunde(m) {
    for (const s of genteEn(m)) ctx.sendToPlayer(s.id, estado(m, s));
}

function responde(ship, socket, ok, motivo, extra = {}) {
    if (socket && socket.readyState === 1) {
        socket.send(JSON.stringify(Object.assign({ type: 's_ruleta_respuesta', ok, motivo: motivo || '', credits: Math.floor(ship.credits || 0) }, extra)));
    }
}

// ------------------------------------------------------------
//  Apostar
// ------------------------------------------------------------

/** Pone una lista de apuestas sencillas ya validadas; todas o ninguna. Devuelve el motivo si no. */
function pon(m, ship, lista) {
    if (m.fase !== 'apuestas') return 'cerrada';
    const min = Ajustes.valor('ruleta_min');
    const mias = m.apuestas.filter((a) => a.shipId === ship.id);
    const total = lista.reduce((s, a) => s + a.cantidad, 0);
    if (lista.some((a) => !(a.cantidad >= min))) return 'poco';
    if (mias.reduce((s, a) => s + a.cantidad, 0) + total > Ajustes.valor('ruleta_max_ronda')) return 'tope_ronda';
    // Tope por casilla, con lo que ya habia en ella.
    const por = new Map();
    for (const a of [...mias, ...lista]) por.set(a.clave, (por.get(a.clave) || 0) + a.cantidad);
    for (const a of lista) {
        const tope = R.DENTRO.includes(a.tipo) ? Ajustes.valor('ruleta_max_dentro') : Ajustes.valor('ruleta_max_fuera');
        if (por.get(a.clave) > tope) return 'tope_casilla';
    }
    if ((ship.credits || 0) < total) return 'sin_creditos';
    ship.credits -= total;
    for (const a of lista) m.apuestas.push({ shipId: ship.id, token: ship.token, nombre: ship.name || 'Piloto', tipo: a.tipo,
        numeros: a.numeros, clave: a.clave, cantidad: a.cantidad });
    if (ctx.guardaFichaDe) ctx.guardaFichaDe(ship);
    return '';
}

function apuesta(ship, socket, data) {
    const m = mesaDe(ship);
    if (!m) return responde(ship, socket, false, 'fuera');
    const cantidad = Math.floor(Number(data.cantidad) || 0);
    let lista;
    if (data.anunciada) {
        lista = R.anunciada(String(data.anunciada), cantidad, data.n);
        if (!lista) return responde(ship, socket, false, 'no_vale');
    } else {
        const a = R.valida(data.tipo, data.numeros);
        if (!a) return responde(ship, socket, false, 'no_vale');
        lista = [Object.assign(a, { cantidad })];
    }
    const mal = pon(m, ship, lista);
    if (mal) return responde(ship, socket, false, mal);
    responde(ship, socket, true, '', { puesto: lista.reduce((s, a) => s + a.cantidad, 0) });
    difunde(m);
}

function retira(ship, socket) {
    const m = mesaDe(ship);
    if (!m) return responde(ship, socket, false, 'fuera');
    if (m.fase !== 'apuestas') return responde(ship, socket, false, 'cerrada');
    const mias = m.apuestas.filter((a) => a.shipId === ship.id);
    if (!mias.length) return responde(ship, socket, false, 'nada');
    ship.credits = (ship.credits || 0) + mias.reduce((s, a) => s + a.cantidad, 0);
    m.apuestas = m.apuestas.filter((a) => a.shipId !== ship.id);
    if (ctx.guardaFichaDe) ctx.guardaFichaDe(ship);
    responde(ship, socket, true, '', { retirado: true });
    difunde(m);
}

function repite(ship, socket) {
    const m = mesaDe(ship);
    if (!m) return responde(ship, socket, false, 'fuera');
    const antes = ultimas.get(ship.id);
    if (!antes || !antes.length) return responde(ship, socket, false, 'nada');
    const mal = pon(m, ship, antes.map((a) => Object.assign({}, a)));
    if (mal) return responde(ship, socket, false, mal);
    responde(ship, socket, true, '', { puesto: antes.reduce((s, a) => s + a.cantidad, 0) });
    difunde(m);
}

// ------------------------------------------------------------
//  La rueda
// ------------------------------------------------------------

function tick(ahora = Date.now()) {
    for (const s of ctx.ships.values()) {
        if (!s.isNPC && CarrerasJuego.enCantina(s, undefined, ahora) && !s.enCantina.puestoId && !mesas.has(s.enCantina.ciudadId)) {
            nuevaMesa(s.enCantina.ciudadId, s.enCantina.systemId);
        }
    }
    for (const m of mesas.values()) {
        const hay = genteEn(m).length > 0;
        if (m.fase === 'espera') {
            if (!hay) continue;
            m.fase = 'apuestas';
            m.ronda++;
            m.hasta = ahora + Ajustes.valor('ruleta_apuestas_s') * 1000;
            difunde(m);
        } else if (m.fase === 'apuestas' && ahora >= m.hasta) {
            // Sin nadie y sin fichas, la mesa se para.
            if (!hay && !m.apuestas.length) { m.fase = 'espera'; continue; }
            m.fase = 'girando';
            m.numero = crypto.randomInt(37);
            m.giroT = ahora;
            m.hasta = ahora + GIRO_MS;
            difunde(m);
        } else if (m.fase === 'girando' && ahora >= m.hasta) {
            paga(m);
            m.fase = 'resultado';
            m.hasta = ahora + RESULTADO_MS;
            difunde(m);
        } else if (m.fase === 'resultado' && ahora >= m.hasta) {
            m.apuestas = [];
            m.fase = hay ? 'apuestas' : 'espera';
            if (hay) {
                m.ronda++;
                m.hasta = ahora + Ajustes.valor('ruleta_apuestas_s') * 1000;
            }
            difunde(m);
        }
    }
}

function paga(m) {
    const n = m.numero;
    m.historial.unshift(n);
    if (m.historial.length > HISTORIAL) m.historial.length = HISTORIAL;
    const por = new Map();      // shipId -> {apostado, vuelve, token, nombre, apuestas}
    for (const a of m.apuestas) {
        const p = por.get(a.shipId) || { apostado: 0, vuelve: 0, token: a.token, nombre: a.nombre, apuestas: [] };
        const v = R.devuelve(a, n);
        p.apostado += a.cantidad;
        p.vuelve += v;
        p.apuestas.push({ tipo: a.tipo, numeros: a.numeros, cantidad: a.cantidad, vuelve: v });
        por.set(a.shipId, p);
    }
    for (const [shipId, p] of por) {
        ultimas.set(shipId, m.apuestas.filter((a) => a.shipId === shipId).map((a) => ({ tipo: a.tipo, numeros: a.numeros,
            clave: a.clave, cantidad: a.cantidad })));
        const s = ctx.ships.get(shipId);
        if (s) {
            s.credits = (s.credits || 0) + p.vuelve;
            if (ctx.guardaFichaDe) ctx.guardaFichaDe(s);
            ctx.sendToPlayer(shipId, { type: 's_ruleta_resultado', numero: n, color: R.color(n), apostado: p.apostado, vuelve: p.vuelve,
                neto: p.vuelve - p.apostado, apuestas: p.apuestas, credits: Math.floor(s.credits || 0) });
        } else if (p.vuelve > 0) {
            // Se ha ido del juego con fichas en la mesa: se le abona igual (comercio.js, como a los desconectados).
            require('./comercio.js').abona(p.token, p.vuelve, `🎰 La ruleta de la cantina te paga ${p.vuelve} CR (salió el ${n})`);
        }
        if (p.vuelve - p.apostado >= 2000) console.log(`[RULETA] ${p.nombre} gana ${p.vuelve - p.apostado} CR con el ${n} en ${m.ciudadId}`);
    }
}

// ------------------------------------------------------------
//  Enganche con el servidor
// ------------------------------------------------------------

function arranca(c) {
    ctx = c;
    setInterval(() => {
        try { tick(Date.now()); } catch (e) { console.log('[RULETA] tick: ' + (e.stack || e.message)); }
    }, TICK_MS);
}

/** Los mensajes de la ruleta. Devuelve true si era suyo. */
function atiende(data, ship, socket) {
    if (!ship || !ctx || !String(data.type).startsWith('c_ruleta_')) return false;
    switch (data.type) {
        case 'c_ruleta_mesa': {
            const m = mesaDe(ship);
            if (m && socket && socket.readyState === 1) socket.send(JSON.stringify(estado(m, ship)));
            else responde(ship, socket, false, 'fuera');
            return true;
        }
        case 'c_ruleta_apuesta': apuesta(ship, socket, data); return true;
        case 'c_ruleta_retira': retira(ship, socket); return true;
        case 'c_ruleta_repite': repite(ship, socket); return true;
        default: return false;
    }
}

module.exports = { arranca, atiende, tick, GIRO_MS, _mesas: mesas };
