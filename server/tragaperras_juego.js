'use strict';

// ============================================================
//  LAS TRAGAPERRAS DE LA CANTINA (el juego)
//
//  Las reglas, en tragaperras.js. Aqui quien tira, lo que cuesta, lo que
//  cobra, las tiradas gratis y el bote. Todo lo decide el servidor: las
//  paradas de los rodillos salen de crypto.randomInt; el cliente solo pinta
//  los rodillos girando hasta lo que le dicen.
//
//  Solo se juega desde la cantina (carreras_juego.enCantina). Hay
//  MAQUINAS maquinas por cantina; una que otro piloto ha usado hace menos de
//  OCUPADA_MS esta ocupada.
//
//  Mensajes:
//    c_tragaperras_info {maquina}   -> s_tragaperras_info (tabla de premios
//        ya con el RTP, lineas, topes, bote, tus tiradas gratis, saldo).
//    c_tragaperras_tira {maquina, apuesta, lineas}  (apuesta por linea)
//        -> s_tragaperras_resultado {maquina, rodillos[5][3], ganadoras,
//           scatter, premio, apostado, neto, gratis, enGratis, bote,
//           boteGanado, credits}
//        o s_tragaperras_respuesta {ok:false, motivo}.
//        Con tiradas gratis pendientes, la tirada es gratis y va con la
//        apuesta y las lineas con que salieron (da igual lo que se pida).
//    s_tragaperras_vista {maquina, rodillos, premio, nombre, bote}: a los
//        demas de la cantina, para que vean girar esa maquina.
//
//  El bote de cada cantina se guarda en data/tragaperras.json.
// ============================================================

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const T = require('./tragaperras.js');
const Ajustes = require('./ajustes');
const CarrerasJuego = require('./carreras_juego.js');
const { DATA } = require('./rutas.js');

const MAQUINAS = 5;
const OCUPADA_MS = 20000;
const ENTRE_TIRADAS_MS = 700;
const ARCHIVO = path.join(DATA, 'tragaperras.json');

let ctx = null;
const botes = new Map();          // ciudadId -> CR
const gratis = new Map();         // shipId -> {quedan, total, apuesta, lineas, ganado}
const usos = new Map();           // ciudadId|maquina -> {shipId, t}
const ultima = new Map();         // shipId -> t de su ultima tirada
let _guardaT = null;

function carga() {
    try {
        const d = JSON.parse(fs.readFileSync(ARCHIVO, 'utf8'));
        for (const [k, v] of Object.entries(d.botes || {})) if (Number.isFinite(v)) botes.set(k, v);
    } catch (e) { /* sin archivo: botes nuevos */ }
}

function guarda() {
    if (_guardaT) return;
    _guardaT = setTimeout(() => {
        _guardaT = null;
        try {
            fs.mkdirSync(DATA, { recursive: true });
            fs.writeFileSync(ARCHIVO, JSON.stringify({ botes: Object.fromEntries(botes) }));
        } catch (e) { console.log('[TRAGAPERRAS] no se guarda el bote: ' + e.message); }
    }, 2000);
}

function boteDe(ciudadId) {
    if (!botes.has(ciudadId)) botes.set(ciudadId, Ajustes.valor('tragaperras_bote_base'));
    return botes.get(ciudadId);
}

/** El factor de los premios y lo que devuelve el bote, con los ajustes en vigor. */
function cuentas() {
    const pct = Ajustes.valor('tragaperras_bote_pct') / 100;
    const deBote = T.parteBote(pct, Ajustes.valor('tragaperras_bote_base'), Ajustes.valor('tragaperras_bote_cada'));
    return { pct, deBote, factor: T.factor(Ajustes.valor('tragaperras_rtp') / 100, deBote) };
}

function genteEn(ciudadId) {
    const out = [];
    for (const s of ctx.ships.values()) {
        if (!s.isNPC && s.enCantina && s.enCantina.ciudadId === ciudadId && CarrerasJuego.enCantina(s)) out.push(s);
    }
    return out;
}

function manda(socket, m) {
    if (socket && socket.readyState === 1) socket.send(JSON.stringify(m));
}

function responde(ship, socket, motivo, extra = {}) {
    manda(socket, Object.assign({ type: 's_tragaperras_respuesta', ok: !motivo, motivo: motivo || '',
        credits: Math.floor(ship.credits || 0) }, extra));
}

function info(ship, socket, data) {
    if (!CarrerasJuego.enCantina(ship)) return responde(ship, socket, 'fuera');
    const { factor } = cuentas();
    const tabla = {};
    for (const [s, v] of Object.entries(T.PAGOS)) tabla[s] = v.map((x) => Math.round(x * factor * 10) / 10);
    const g = gratis.get(ship.id);
    manda(socket, {
        type: 's_tragaperras_info', maquina: Number(data.maquina) || 0, tabla,
        scatterPaga: T.SCATTER_PAGA.map((x) => Math.round(x * factor * 10) / 10), scatterGratis: T.SCATTER_GRATIS,
        gratisMult: T.GRATIS_MULT, lineas: T.LINEAS, lineasValen: T.LINEAS_VALEN, nombres: T.NOMBRES,
        topes: { min: Ajustes.valor('tragaperras_min_linea'), max: Ajustes.valor('tragaperras_max_linea') },
        rtp: Ajustes.valor('tragaperras_rtp'), bote: Math.floor(boteDe(ship.enCantina.ciudadId)),
        gratis: g ? { quedan: g.quedan, total: g.total, apuesta: g.apuesta, lineas: g.lineas, ganado: g.ganado } : null,
        credits: Math.floor(ship.credits || 0),
    });
}

function tirada(ship, socket, data, ahora = Date.now()) {
    if (!CarrerasJuego.enCantina(ship)) return responde(ship, socket, 'fuera');
    const ciudadId = ship.enCantina.ciudadId;
    const maquina = Number(data.maquina);
    if (!Number.isInteger(maquina) || maquina < 0 || maquina >= MAQUINAS) return responde(ship, socket, 'no_vale');
    if (ahora - (ultima.get(ship.id) || 0) < ENTRE_TIRADAS_MS) return responde(ship, socket, 'deprisa');
    const uso = usos.get(ciudadId + '|' + maquina);
    if (uso && uso.shipId !== ship.id && ahora - uso.t < OCUPADA_MS && ctx.ships.has(uso.shipId)) {
        return responde(ship, socket, 'ocupada', { maquina });
    }
    const g = gratis.get(ship.id);
    let apuesta;
    let lineas;
    let coste = 0;
    if (g) {
        apuesta = g.apuesta;
        lineas = g.lineas;
    } else {
        const v = T.valida(data.apuesta, data.lineas);
        if (!v) return responde(ship, socket, 'no_vale');
        apuesta = v.apuesta;
        lineas = v.lineas;
        if (apuesta < Ajustes.valor('tragaperras_min_linea')) return responde(ship, socket, 'poco');
        if (apuesta > Ajustes.valor('tragaperras_max_linea')) return responde(ship, socket, 'tope');
        coste = apuesta * lineas;
        if ((ship.credits || 0) < coste) return responde(ship, socket, 'sin_creditos');
    }
    ultima.set(ship.id, ahora);
    usos.set(ciudadId + '|' + maquina, { shipId: ship.id, t: ahora });
    const { pct, factor } = cuentas();
    let paradas = T.tira((n) => crypto.randomInt(n));
    // Los bancos pueden elegir donde paran (para probar las gratis sin esperar a que salgan).
    if (process.env.NAVES_TEST_TRAGAPERRAS && Array.isArray(data.paradas) && data.paradas.length === 5) {
        paradas = data.paradas.map((p, i) => Math.abs(Math.floor(Number(p) || 0)) % T.TIRAS[i].length);
    }
    const r = T.evalua(paradas, apuesta, lineas, g ? T.GRATIS_MULT : 1, factor);
    ship.credits = (ship.credits || 0) - coste + r.premio;
    // El bote: lo que se echa y el sorteo (solo en las pagadas).
    let boteGanado = 0;
    if (coste > 0) {
        botes.set(ciudadId, boteDe(ciudadId) + coste * pct);
        const cada = Ajustes.valor('tragaperras_bote_cada');
        if (cada > 0 && crypto.randomInt(1000000000) < Math.min(1, coste / cada) * 1000000000) {
            boteGanado = Math.floor(boteDe(ciudadId));
            ship.credits += boteGanado;
            botes.set(ciudadId, Ajustes.valor('tragaperras_bote_base'));
            console.log(`[TRAGAPERRAS] ${ship.name} se lleva el bote de ${boteGanado} CR en ${ciudadId}`);
        }
        guarda();
    }
    // Las tiradas gratis: las que quedan y las que se ganan.
    let gEstado = null;
    if (g) {
        g.quedan--;
        g.ganado += r.premio;
    }
    if (r.scatter) {
        if (g) {
            g.quedan += r.scatter.gratis;
            g.total += r.scatter.gratis;
        } else {
            gratis.set(ship.id, { quedan: r.scatter.gratis, total: r.scatter.gratis, apuesta, lineas, ganado: 0 });
        }
    }
    const ga = gratis.get(ship.id);
    if (ga) {
        gEstado = { ganadas: r.scatter ? r.scatter.gratis : 0, quedan: ga.quedan, total: ga.total, mult: T.GRATIS_MULT,
            apuesta: ga.apuesta, lineas: ga.lineas, ganado: ga.ganado };
        if (ga.quedan <= 0) gratis.delete(ship.id);
    }
    if (ctx.guardaFichaDe) ctx.guardaFichaDe(ship);
    const premio = r.premio + boteGanado;
    const bote = Math.floor(boteDe(ciudadId));
    manda(socket, {
        type: 's_tragaperras_resultado', maquina, rodillos: r.rodillos, paradas, ganadoras: r.ganadoras, scatter: r.scatter,
        premio, apostado: coste, neto: premio - coste, apuesta, lineas, enGratis: !!g, gratis: gEstado, bote, boteGanado,
        credits: Math.floor(ship.credits || 0),
    });
    for (const s of genteEn(ciudadId)) {
        if (s.id === ship.id) continue;
        ctx.sendToPlayer(s.id, { type: 's_tragaperras_vista', maquina, rodillos: r.rodillos, premio, nombre: ship.name || 'Piloto',
            bote, boteGanado });
    }
    if (premio - coste >= 2000) console.log(`[TRAGAPERRAS] ${ship.name} gana ${premio - coste} CR en ${ciudadId}`);
}

// ------------------------------------------------------------
//  Enganche con el servidor
// ------------------------------------------------------------

function arranca(c) {
    ctx = c;
    carga();
}

/** Los mensajes de las tragaperras. Devuelve true si era suyo. */
function atiende(data, ship, socket) {
    if (!ship || !ctx || !String(data.type).startsWith('c_tragaperras_')) return false;
    switch (data.type) {
        case 'c_tragaperras_info': info(ship, socket, data); return true;
        case 'c_tragaperras_tira': tirada(ship, socket, data); return true;
        default: return false;
    }
}

module.exports = { arranca, atiende, MAQUINAS, cuentas, _botes: botes, _gratis: gratis };
