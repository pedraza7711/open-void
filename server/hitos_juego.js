/**
 * LO QUE SE HACE EN UN HITO (23/10/2026): registrarlo y recoger lo que haya.
 *
 * server/hitos.js dice donde esta cada hito y que tiene; esto es el juego:
 *   - DETECTADO / IDENTIFICADO: el cliente lo avisa cuando el radar capta la señal de un hito o el
 *     escaner [R] la identifica; aqui solo habla la IA de la nave (sus esperas evitan la cotorra).
 *   - REGISTRAR: llegar al hito (a pie, en speeder o con la nave posada a menos de hito_alcance_registro m).
 *     Paga hito_pago_registro creditos de exploracion la primera vez que ESE piloto lo registra, y
 *     hito_pago_primero mas si nadie en el servidor lo habia registrado antes (queda su nombre en
 *     data/hitos.json). Desbloquea la bitacora del hito (las dos frases).
 *   - RECOGER: a pie junto a la pieza principal (hito_alcance_recoger m de su borde): botin de la tabla de
 *     su familia (hn_ chatarra y piezas, hg_ minerales y cristales, hx_ reliquias y datos...), una
 *     vez cada hito_rebrote_dias por piloto.
 *
 * Lo que sabe cada piloto va en ship.hitos = { id: { r: t_registro, b: t_botin } } (persistence.js).
 * El servidor decide siempre desde donde esta el piloto (pie: footX/Y/Z; si no, la nave).
 */
'use strict';

const fs = require('fs');
const path = require('path');
const Hitos = require('./hitos');
const Ajustes = require('./ajustes');

// Los numeros, del catalogo de ajustes (server/ajustes/mundo.js, grupo Hitos); estos, por si faltan.
const DEFECTO = { hito_pago_registro: 120, hito_pago_primero: 400, hito_rebrote_dias: 3, hito_alcance_registro: 150,
    hito_alcance_recoger: 10 };
function aj(id) {
    try {
        const v = Ajustes.valor(id);
        return typeof v === 'number' && isFinite(v) ? v : DEFECTO[id];
    } catch (e) {
        return DEFECTO[id];
    }
}

const RUTA = path.join(process.env.NAVES_DATA || path.join(__dirname, 'data'), 'hitos.json');
let _primeros = null;
function primeros() {
    if (_primeros) return _primeros;
    try { _primeros = JSON.parse(fs.readFileSync(RUTA, 'utf8')); } catch (e) { _primeros = {}; }
    return _primeros;
}
function guardaPrimeros() {
    try {
        fs.mkdirSync(path.dirname(RUTA), { recursive: true });
        fs.writeFileSync(RUTA, JSON.stringify(_primeros));
    } catch (e) { /* sin disco no se pierde la partida */ }
}

// Lo que da cada familia al recoger: [id del objeto (objetos.js), peso, min, max].
const BOTIN = {
    hn: [['chatarra_placa', 30, 2, 6], ['cable_superconductor', 16, 1, 3], ['modulo_navegacion', 8, 1, 1],
        ['celula_combustible', 12, 1, 2], ['botiquin', 8, 1, 2], ['nucleo_datos', 5, 1, 1], ['plano_pz_motor', 1, 1, 1]],
    ha: [['cable_superconductor', 30, 2, 5], ['celula_energia', 26, 10, 30], ['modulo_navegacion', 8, 1, 1],
        ['nucleo_datos', 6, 1, 1], ['plano_cons_celula', 2, 1, 1]],
    hc: [['botiquin', 22, 1, 2], ['celula_combustible', 18, 1, 2], ['parche_traje', 16, 1, 2], ['chatarra_placa', 16, 1, 4],
        ['pistola_ligera', 4, 1, 1], ['celula_energia', 12, 10, 20]],
    hm: [['chatarra_placa', 26, 2, 6], ['celula_energia', 18, 10, 30], ['cable_superconductor', 14, 1, 3],
        ['celula_combustible', 10, 1, 2], ['plano_pz_blindaje', 1, 1, 1]],
    hx: [['reliquia_militar', 10, 1, 1], ['nucleo_datos', 24, 1, 2], ['modulo_navegacion', 8, 1, 1],
        ['celula_energia', 14, 20, 40], ['plano_pz_escudo', 2, 1, 1]],
    hg: [['celula_energia', 20, 10, 30], ['nucleo_datos', 6, 1, 1], ['chatarra_placa', 8, 1, 3], ['botiquin', 6, 1, 1]],
    hv: [['chatarra_placa', 24, 2, 5], ['pistola_ligera', 8, 1, 1], ['blaster', 5, 1, 1], ['reliquia_militar', 8, 1, 1],
        ['celula_energia', 16, 10, 30], ['plano_cons_municion', 2, 1, 1], ['rifle_pulsos', 2, 1, 1]],
    // En una instalacion en uso no se saquea: lo que te dan los de alli.
    hf: [['botiquin', 20, 1, 2], ['celula_combustible', 20, 1, 2], ['celula_energia', 22, 10, 25], ['parche_traje', 12, 1, 2],
        ['chatarra_placa', 10, 1, 3]],
    hs: [['nucleo_datos', 22, 1, 2], ['botiquin', 18, 1, 3], ['modulo_navegacion', 10, 1, 1], ['celula_energia', 16, 10, 30],
        ['parche_traje', 10, 1, 2], ['plano_cons_parche', 2, 1, 1]],
};

function rng(n) {
    let a = n >>> 0;
    return () => {
        a = (a + 0x6d2b79f5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}
function hashTexto(s) {
    let h = 2166136261;
    for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
    return h >>> 0;
}

/** Botin de un hito para un piloto: de su familia, con azar del hito, del piloto y de las veces. */
function tiraBotin(h, piloto, veces) {
    const tabla = BOTIN[h.kit] || BOTIN.hn;
    const az = rng(h.semilla ^ hashTexto(piloto) ^ Math.imul(veces + 1, 0x9e3779b1));
    const lineas = 1 + Math.floor(az() * 2);
    const total = tabla.reduce((s, e) => s + e[1], 0);
    const out = [];
    for (let k = 0; k < lineas; k++) {
        let t = az() * total;
        let e = tabla[tabla.length - 1];
        for (const x of tabla) { t -= x[1]; if (t <= 0) { e = x; break; } }
        const n = e[2] + Math.floor(az() * (e[3] - e[2] + 1));
        const ya = out.find((o) => o.id === e[0]);
        if (ya) ya.n += n; else out.push({ id: e[0], n });
    }
    return out;
}

const angulo = (a, b) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));

/** El centro (direccion) de la pieza principal del hito y su radio (la primera del plano). */
function nucleoDe(planeta, h) {
    const pl = Hitos.plano(planeta, h);
    const p = pl.piezas[0];
    if (!p) return { d: h.d, r: 3 };
    const R = planeta.radius || 7000;
    const O = h.d.map((v) => v * h.r0);
    const q = [0, 1, 2].map((k) => O[k] + h.ex[k] * p.x + h.ez[k] * p.z);
    const l = Math.hypot(q[0], q[1], q[2]);
    const hu = (Hitos.kit().huellas[p.n] || [3, 3]);
    return { d: q.map((v) => v / l), r: Math.hypot(hu[0], hu[1]) * 0.5 * (p.s || 1), R };
}

/**
 * La accion de un piloto sobre un hito. `donde` = { dir, aPie, speeder, posada, altura }.
 * Devuelve { ok, motivo?, accion, pago?, primero?, bitacora?, botin? }.
 */
function accion(planeta, h, ship, accion, donde, ahora = Date.now()) {
    if (!h) return { ok: false, motivo: 'no_existe' };
    if (Hitos.tapado(planeta, h)) return { ok: false, motivo: 'no_existe' };
    const R = planeta.radius || 7000;
    const est = (ship.hitos = ship.hitos || {});
    const mio = est[h.id] || {};
    const arco = angulo(donde.dir, h.d) * R;
    if (accion === 'detectado' || accion === 'identificado') {
        return arco < (h.alcance || 6000) * 1.3 ? { ok: true, accion, nombre: h.nombre, firma: h.firma, km: arco / 1000 }
            : { ok: false, motivo: 'lejos' };
    }
    const ALCANCE_REGISTRO = aj('hito_alcance_registro'), ALCANCE_RECOGER = aj('hito_alcance_recoger');
    const REBROTE_DIAS = aj('hito_rebrote_dias');
    if (accion === 'registrar') {
        if (mio.r) return { ok: false, motivo: 'ya' };
        if (!(donde.aPie || donde.posada)) return { ok: false, motivo: 'en_vuelo' };
        if (arco > ALCANCE_REGISTRO + Hitos.RADIO_HITO * 0.5) return { ok: false, motivo: 'lejos' };
        est[h.id] = Object.assign(mio, { r: ahora });
        const p = primeros();
        const primero = !p[h.id];
        if (primero) {
            p[h.id] = { n: ship.name || '', t: ahora };
            guardaPrimeros();
        }
        const pago = aj('hito_pago_registro') + (primero ? aj('hito_pago_primero') : 0);
        ship.credits = (ship.credits || 0) + pago;
        return { ok: true, accion, pago, primero, nombre: h.nombre, bitacora: h.bitacora };
    }
    if (accion === 'recoger') {
        if (!donde.aPie || donde.speeder) return { ok: false, motivo: 'a_pie' };
        if (!mio.r) return { ok: false, motivo: 'sin_registrar' };
        if (mio.b && ahora - mio.b < REBROTE_DIAS * 86400000) return { ok: false, motivo: 'vacio', vuelve: mio.b + REBROTE_DIAS * 86400000 };
        const nuc = nucleoDe(planeta, h);
        if (angulo(donde.dir, nuc.d) * R > nuc.r + ALCANCE_RECOGER) return { ok: false, motivo: 'lejos' };
        mio.n = (mio.n || 0) + 1;
        mio.b = ahora;
        est[h.id] = mio;
        return { ok: true, accion, nombre: h.nombre, botin: tiraBotin(h, ship.name || ship.id || '', mio.n) };
    }
    return { ok: false, motivo: 'accion' };
}

/** Lo que el cliente necesita de ship.hitos para un hito (paraCliente de hitos.js). */
function estado(ship, id) {
    return (ship.hitos || {})[id] || null;
}

/** Los hitos registrados de un piloto, para el Cuaderno (los nombres los guarda el cliente). */
function cuaderno(ship) {
    return Object.entries(ship.hitos || {}).filter(([, v]) => v.r).map(([id, v]) => ({ id, r: v.r, b: v.b || 0 }));
}

function quienPrimero(id) {
    return (primeros()[id] || {}).n || '';
}

module.exports = { accion, estado, cuaderno, tiraBotin, nucleoDe, quienPrimero, BOTIN, aj };
