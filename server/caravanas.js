'use strict';

// ============================================================
//  CARAVANAS POR LOS CAMINOS (24/10/2026)
//
//  Un horario, no una simulacion: cada ruta de caminos.js tiene salidas cada
//  `periodo` segundos (de su semilla), en un sentido o en el otro, y una
//  caravana que salio en `t0` esta, en el instante t, donde la deja su
//  perfil de velocidad. Es una funcion pura del reloj: el cliente
//  (CaravanasPlaneta.gd) hace la misma cuenta con el reloj del servidor
//  (NetworkManager.reloj_servidor_ms) y todos los pilotos ven la misma
//  caravana en el mismo sitio sin que viaje nada por la red.
//
//  PERFIL: velocidad de crucero de la caravana por un factor de cada tramo
//  entre dos puntos, que baja en las curvas (el angulo entre un tramo y el
//  siguiente). Espera ESPERA s en la salida (parada en el pueblo) y otro
//  tanto al llegar, y desaparece.
//
//  OJO PARIDAD: cualquier cambio aqui va tambien en CaravanasPlaneta.gd
//  (horario, perfil, hash) y lo comprueba server/tests/caravanas.js.
// ============================================================

const Caminos = require('./caminos.js');

const ESPERA = 40;               // s parada en la salida y en la llegada
const PERIODO = [900, 1700];     // s entre salidas de una ruta
const VEL = [11, 18];            // m/s de crucero
const FACTOR_CURVA_MIN = 0.4;

// Los vehiculos por firme (el cliente los monta del kit cm_).
const TIPOS = {
    tierra: ['tren', 'tren', 'rover', 'colono'],
    grava: ['tren', 'rover', 'rover', 'colono'],
    nieve: ['trineo', 'trineo', 'rover'],
    roca: ['rover', 'rover', 'tren'],
};

function hash(txt) {
    let h = 2166136261;
    for (let i = 0; i < txt.length; i++) {
        h ^= txt.charCodeAt(i);
        h = Math.imul(h, 16777619);
    }
    return h >>> 0;
}

const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const ang = (a, b) => Math.acos(Math.max(-1, Math.min(1, dot(a, b))));

/**
 * Lo fijo de una ruta: sus puntos, largos y tiempos acumulados a velocidad 1
 * (segundos por m/s), su periodo y su semilla.
 */
function prepara(red, k, planetaId, R) {
    const ruta = red.rutas[k];
    const pts = Caminos.puntosRuta(red, ruta);
    const n = pts.length;
    const s = new Array(n).fill(0);     // m acumulados
    const tu = new Array(n).fill(0);    // "tiempo unitario" acumulado (m / factor)
    const f = new Array(Math.max(0, n - 1)).fill(1);
    for (let i = 0; i < n - 1; i++) {
        // El factor del tramo i: el peor de sus dos giros (en i y en i+1).
        let peor = 1;
        for (const j of [i, i + 1]) {
            if (j < 1 || j > n - 2) continue;
            const a = [pts[j][0] - pts[j - 1][0], pts[j][1] - pts[j - 1][1], pts[j][2] - pts[j - 1][2]];
            const b = [pts[j + 1][0] - pts[j][0], pts[j + 1][1] - pts[j][1], pts[j + 1][2] - pts[j][2]];
            const la = Math.hypot(a[0], a[1], a[2]), lb = Math.hypot(b[0], b[1], b[2]);
            if (la <= 0 || lb <= 0) continue;
            const c = dot(a, b) / (la * lb);
            const x = Math.max(0, Math.min(1, (c - 0.82) / 0.18));
            peor = Math.min(peor, FACTOR_CURVA_MIN + (1 - FACTOR_CURVA_MIN) * x * x);
        }
        f[i] = peor;
        const L = ang(pts[i], pts[i + 1]) * R;
        s[i + 1] = s[i] + L;
        tu[i + 1] = tu[i] + L / peor;
    }
    const h = hash(planetaId + ':ruta:' + red.nodos[ruta.a].id + '>' + red.nodos[ruta.b].id);
    const periodo = PERIODO[0] + (h % 1000) / 1000 * (PERIODO[1] - PERIODO[0]);
    const firme = red.tramos[ruta.tramos[0][0]].firme;
    return { k, pts, s, tu, f, largo: s[n - 1], tuTotal: tu[n - 1], h, periodo, firme };
}

/** La salida numero `j` de una ruta preparada `P`: {t0, sentido, vel, tipo, remolques, dur}. */
function salida(P, j) {
    const h = hash(P.h + ':' + j);
    const t0 = j * P.periodo + (h % 1000) / 1000 * 0.35 * P.periodo;
    const vel = VEL[0] + ((h >>> 10) % 1000) / 1000 * (VEL[1] - VEL[0]);
    const tipos = TIPOS[P.firme] || TIPOS.tierra;
    const tipo = tipos[(h >>> 4) % tipos.length];
    return {
        j, t0, vel, tipo,
        sentido: (h >>> 3) & 1 ? 1 : -1,
        remolques: tipo === 'tren' ? 2 + ((h >>> 20) % 2) : tipo === 'trineo' ? 1 + ((h >>> 20) % 2) : 0,
        dur: ESPERA * 2 + P.tuTotal / vel,
    };
}

/**
 * Donde va, en el instante `t` (s), la caravana `c` de la ruta `P`: metros
 * recorridos por la ruta EN SU SENTIDO (0 = salida), el indice del tramo y
 * la fraccion, y la fase ('sale' | 'marcha' | 'llega'). null si no esta.
 */
function estado(P, c, t) {
    const dt = t - c.t0;
    if (dt < 0 || dt > c.dur) return null;
    let fase = 'marcha';
    let u; // tiempo unitario recorrido
    if (dt < ESPERA) { u = 0; fase = 'sale'; }
    else if (dt > c.dur - ESPERA) { u = P.tuTotal; fase = 'llega'; }
    else u = (dt - ESPERA) * c.vel;
    // La que va al reves recorre la ruta desde el final: su avance cuenta hacia atras.
    if (c.sentido < 0) u = P.tuTotal - u;
    // Busqueda binaria en tu
    const tu = P.tu;
    let lo = 0, hi = tu.length - 1;
    while (hi - lo > 1) {
        const m = (lo + hi) >> 1;
        if (tu[m] <= u) lo = m; else hi = m;
    }
    const seg = tu[hi] - tu[lo];
    const a = seg > 0 ? Math.min(1, Math.max(0, (u - tu[lo]) / seg)) : 0;
    const s = P.s[lo] + (P.s[hi] - P.s[lo]) * a;
    // Lo recorrido en su sentido (0 al salir, el largo al llegar).
    const recorrido = c.sentido > 0 ? s : P.largo - s;
    const v = fase === 'marcha' ? c.vel * P.f[Math.min(lo, P.f.length - 1)] : 0;
    return { s, recorrido, i: lo, a, fase, v };
}

/** Las caravanas de la ruta `P` en el instante `t`: [{salida, estado}]. */
function activas(P, t) {
    const out = [];
    const durMax = ESPERA * 2 + P.tuTotal / VEL[0];
    const j1 = Math.floor(t / P.periodo);
    const j0 = Math.floor((t - durMax) / P.periodo) - 1;
    for (let j = j0; j <= j1; j++) {
        const c = salida(P, j);
        const e = estado(P, c, t);
        if (e) out.push({ salida: c, estado: e });
    }
    return out;
}

/** La direccion (unitaria) de la ruta a `s` m de su comienzo (sin sentido). */
function dirEn(P, e) {
    const a = P.pts[e.i], b = P.pts[Math.min(e.i + 1, P.pts.length - 1)];
    const q = [a[0] + (b[0] - a[0]) * e.a, a[1] + (b[1] - a[1]) * e.a, a[2] + (b[2] - a[2]) * e.a];
    const l = Math.hypot(q[0], q[1], q[2]);
    return [q[0] / l, q[1] / l, q[2] / l];
}

/** Todas las caravanas de un planeta en el instante `t` (s): [{ruta, salida, estado, d}]. */
function delPlaneta(red, planetaId, R, t, cache) {
    const out = [];
    for (let k = 0; k < red.rutas.length; k++) {
        const P = cache && cache[k] ? cache[k] : prepara(red, k, planetaId, R);
        if (cache) cache[k] = P;
        for (const c of activas(P, t)) out.push({ ruta: k, salida: c.salida, estado: c.estado, d: dirEn(P, c.estado) });
    }
    return out;
}

module.exports = { prepara, salida, estado, activas, dirEn, delPlaneta, hash, ESPERA, PERIODO, VEL, TIPOS };
