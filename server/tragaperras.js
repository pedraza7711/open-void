'use strict';

// ============================================================
//  LAS TRAGAPERRAS DE LA CANTINA: LAS REGLAS (sin red ni estado)
//
//  Cinco rodillos de tres filas («ORBITAL 5»). Cada rodillo es una tira
//  circular de simbolos (TIRAS); en cada tirada cada rodillo se para en una
//  posicion al azar (todas igual de probables) y se ven tres simbolos
//  seguidos de su tira.
//
//  SIMBOLOS (de menos a mas):
//    chatarra · cristal · asteroide · planeta · cometa · nave · estrella
//    agujero   COMODIN (agujero de gusano): vale por cualquiera menos la
//              nebulosa (y cinco solos son el premio mayor de la tabla).
//    nebulosa  SCATTER: paga donde caiga (3, 4 o 5 en la pantalla, por la
//              apuesta total) y da TIRADAS GRATIS (10, 15 o 25) con los
//              premios por GRATIS_MULT; dentro de las gratis puede volver a dar.
//
//  LINEAS: hasta 20 (LINEAS; se juegan las N primeras). Paga la racha de
//  iguales desde el rodillo de la izquierda (3, 4 o 5), con los comodines;
//  por linea solo el premio mayor. Premio = apuesta por linea x PAGOS.
//
//  RTP (lo que devuelve, a la larga, de cada credito apostado): con estas
//  tiras y estos pagos sale RTP_BASE, CALCULADO EXACTO aqui abajo (rtp()):
//    - cada linea es una fila por rodillo y la fila de un rodillo es un
//      simbolo de su tira con la probabilidad de su frecuencia, y los
//      rodillos son independientes: se recorren los 9^5 casos;
//    - las nebulosas estan separadas al menos 3 en cada tira: en la ventana
//      cae como mucho una, con probabilidad 3·n/largo;
//    - una tirada gratis vale F = GRATIS_MULT·(L + S) + Σ p(k)·gratis(k)·F.
//  El servidor escala todos los premios por factor() = (rtp objetivo − lo
//  que devuelve el bote) / RTP_BASE, con el ajuste tragaperras_rtp (95 % de
//  serie): asi lo que vuelve al jugador, contando el bote, es el objetivo.
//  Lo comprueba por simulacion server/tests/tragaperras_reglas.js.
//
//  EL BOTE (progresivo, uno por cantina): cada tirada pagada echa en el
//  tragaperras_bote_pct de lo apostado, y se lo lleva entero la tirada que
//  gana el sorteo misterioso: probabilidad apuesta total / bote_cada (mas
//  apuesta, mas probable; a la larga sale cada bote_cada creditos jugados).
//  Al llevarselo vuelve a la semilla (bote_base, la pone la casa). A la
//  larga devuelve pct + base / cada de cada credito: parteBote().
// ============================================================

const SIMBOLOS = ['chatarra', 'cristal', 'asteroide', 'planeta', 'cometa', 'nave', 'estrella', 'agujero', 'nebulosa'];
const COMODIN = 'agujero';
const SCATTER = 'nebulosa';
const NOMBRES = {
    chatarra: 'Chatarra', cristal: 'Cristal', asteroide: 'Asteroide', planeta: 'Planeta', cometa: 'Cometa',
    nave: 'Nave', estrella: 'Estrella', agujero: 'Agujero de gusano', nebulosa: 'Nebulosa',
};

// Por 3, 4 y 5 iguales en una linea, veces la apuesta por linea.
const PAGOS = {
    chatarra: [5, 15, 50],
    cristal: [5, 20, 80],
    asteroide: [10, 25, 100],
    planeta: [10, 40, 150],
    cometa: [15, 60, 250],
    nave: [20, 100, 500],
    estrella: [30, 150, 1000],
    agujero: [50, 300, 2500],
};
// La nebulosa, por 3, 4 y 5 en cualquier sitio: veces la apuesta TOTAL, y las tiradas gratis.
const SCATTER_PAGA = [2, 10, 50];
const SCATTER_GRATIS = [10, 15, 25];
const GRATIS_MULT = 2;

// Las 20 lineas: la fila (0 arriba, 2 abajo) en cada rodillo.
const LINEAS = [
    [1, 1, 1, 1, 1], [0, 0, 0, 0, 0], [2, 2, 2, 2, 2], [0, 1, 2, 1, 0], [2, 1, 0, 1, 2],
    [0, 0, 1, 2, 2], [2, 2, 1, 0, 0], [1, 0, 0, 0, 1], [1, 2, 2, 2, 1], [1, 0, 1, 2, 1],
    [1, 2, 1, 0, 1], [0, 1, 1, 1, 0], [2, 1, 1, 1, 2], [0, 1, 0, 1, 0], [2, 1, 2, 1, 2],
    [1, 1, 0, 1, 1], [1, 1, 2, 1, 1], [0, 2, 0, 2, 0], [2, 0, 2, 0, 2], [0, 2, 2, 2, 0],
];
const LINEAS_VALEN = [1, 5, 10, 15, 20];
const FILAS = 3;

// Cuantos de cada simbolo lleva cada rodillo (en el orden de SIMBOLOS).
const CUENTAS = [
    // chat cris aste plan come nave estr aguj nebu
    [8, 8, 7, 5, 4, 3, 2, 2, 1],
    [8, 7, 7, 5, 4, 3, 2, 2, 2],
    [8, 8, 7, 5, 4, 3, 2, 2, 1],
    [8, 8, 7, 5, 4, 3, 2, 1, 2],
    [8, 8, 7, 5, 4, 3, 2, 1, 1],
];

/** Las tiras: los simbolos de cada rodillo repartidos con una semilla fija; las nebulosas, separadas. */
function haceTiras(cuentas) {
    let semilla = 20261013;
    const azar = () => { semilla = (semilla * 1103515245 + 12345) & 0x7fffffff; return semilla / 0x7fffffff; };
    return cuentas.map((c) => {
        for (let intento = 0; intento < 5000; intento++) {
            const tira = [];
            c.forEach((n, i) => { for (let k = 0; k < n; k++) tira.push(SIMBOLOS[i]); });
            for (let i = tira.length - 1; i > 0; i--) {
                const j = Math.floor(azar() * (i + 1));
                [tira[i], tira[j]] = [tira[j], tira[i]];
            }
            if (separadas(tira, SCATTER, FILAS) && separadas(tira, COMODIN, 2)) return tira;
        }
        throw new Error('tragaperras: no salen las tiras');
    });
}

/** Si entre dos `s` de la tira circular hay al menos `d` posiciones. */
function separadas(tira, s, d) {
    const pos = [];
    tira.forEach((x, i) => { if (x === s) pos.push(i); });
    for (let i = 0; i < pos.length; i++) {
        const sig = i + 1 < pos.length ? pos[i + 1] : pos[0] + tira.length;
        if (pos.length > 1 && sig - pos[i] < d) return false;
    }
    return true;
}

const TIRAS = haceTiras(CUENTAS);

/** Lo que se ve con los rodillos parados en `paradas`: rodillos[r][fila]. */
function ventana(paradas) {
    return paradas.map((p, r) => {
        const t = TIRAS[r];
        return [0, 1, 2].map((f) => t[(p + f) % t.length]);
    });
}

/** El premio de una linea: {simbolo, n, veces} (veces la apuesta por linea), o null. */
function pagaLinea(simbolos) {
    // Racha de comodines del principio (por si pagan mas solos).
    let nc = 0;
    while (nc < simbolos.length && simbolos[nc] === COMODIN) nc++;
    let mejor = null;
    if (nc >= 3) mejor = { simbolo: COMODIN, n: nc, veces: PAGOS[COMODIN][nc - 3] };
    const base = simbolos.find((s) => s !== COMODIN);
    if (base && base !== SCATTER) {
        let n = 0;
        while (n < simbolos.length && (simbolos[n] === base || simbolos[n] === COMODIN)) n++;
        if (n >= 3 && (!mejor || PAGOS[base][n - 3] > mejor.veces)) mejor = { simbolo: base, n, veces: PAGOS[base][n - 3] };
    }
    return mejor;
}

/**
 * Evalua una tirada. `apuesta` por linea, `lineas` jugadas; `mult` (1, o GRATIS_MULT en las gratis) y
 * `factor` (el del RTP) escalan los premios. Devuelve el premio total y el detalle.
 */
function evalua(paradas, apuesta, lineas, mult = 1, factor = 1) {
    const rod = ventana(paradas);
    const ganadoras = [];
    let premio = 0;
    for (let i = 0; i < lineas; i++) {
        const fila = LINEAS[i];
        const sims = fila.map((f, r) => rod[r][f]);
        const g = pagaLinea(sims);
        if (!g) continue;
        const p = Math.round(apuesta * g.veces * mult * factor);
        premio += p;
        ganadoras.push({ linea: i + 1, simbolo: g.simbolo, n: g.n, premio: p, celdas: fila.slice(0, g.n) });
    }
    // Las nebulosas, donde caigan.
    const celdasS = [];
    rod.forEach((col, r) => col.forEach((s, f) => { if (s === SCATTER) celdasS.push([r, f]); }));
    const ns = celdasS.length;
    let scatter = null;
    if (ns >= 3) {
        const k = Math.min(ns, 5) - 3;
        const p = Math.round(apuesta * lineas * SCATTER_PAGA[k] * mult * factor);
        premio += p;
        scatter = { n: ns, premio: p, gratis: SCATTER_GRATIS[k], celdas: celdasS };
    }
    return { rodillos: rod, ganadoras, scatter, premio };
}

/** Paradas al azar, con la funcion `azar(n)` que da un entero en [0, n). */
function tira(azar) {
    return TIRAS.map((t) => azar(t.length));
}

// ------------------------------------------------------------
//  El RTP, exacto
// ------------------------------------------------------------

function rtp() {
    const probs = TIRAS.map((t) => {
        const p = {};
        for (const s of t) p[s] = (p[s] || 0) + 1 / t.length;
        return p;
    });
    // L: lo que paga, de media, una linea (veces la apuesta por linea).
    let L = 0;
    let acierto = 0;
    const casos = (r, sims, p) => {
        if (r === 5) {
            const g = pagaLinea(sims);
            if (g) { L += p * g.veces; acierto += p; }
            return;
        }
        for (const s of SIMBOLOS) {
            const q = probs[r][s] || 0;
            if (q > 0) casos(r + 1, sims.concat(s), p * q);
        }
    };
    casos(0, [], 1);
    // Las nebulosas: cuantas caen (cada rodillo, como mucho una).
    const ps = TIRAS.map((t) => Math.min(1, FILAS * t.filter((s) => s === SCATTER).length / t.length));
    let dist = [1];
    for (const q of ps) {
        const nueva = new Array(dist.length + 1).fill(0);
        dist.forEach((v, k) => { nueva[k] += v * (1 - q); nueva[k + 1] += v * q; });
        dist = nueva;
    }
    let S = 0;
    let gratisMedia = 0;
    let pGratis = 0;
    for (let k = 3; k <= 5; k++) {
        S += dist[k] * SCATTER_PAGA[k - 3];
        gratisMedia += dist[k] * SCATTER_GRATIS[k - 3];
        pGratis += dist[k];
    }
    // Una tirada gratis: F = mult·(L + S) + gratisMedia·F.
    const F = GRATIS_MULT * (L + S) / (1 - gratisMedia);
    const total = L + S + gratisMedia * F;
    return { total, lineas: L, scatter: S, gratis: gratisMedia * F, pGratis, aciertoLinea: acierto,
        largos: TIRAS.map((t) => t.length) };
}

const RTP_BASE = rtp().total;

/** Lo que devuelve el bote a la larga de cada credito: lo que se echa (pct, 0..1) y la semilla de la casa. */
function parteBote(pct, base, cada) {
    return cada > 0 ? pct + base / cada : 0;
}

/** Por cuanto se multiplican los premios para que el jugador reciba `objetivo` (0..1) contando lo del bote. */
function factor(objetivo, deBote = 0) {
    return Math.max(0, objetivo - deBote) / RTP_BASE;
}

/** Valida lo que pide el cliente: {apuesta, lineas} o null. */
function valida(apuesta, lineas) {
    const a = Number(apuesta);
    const l = Number(lineas);
    if (!Number.isInteger(a) || a < 1) return null;
    if (!LINEAS_VALEN.includes(l)) return null;
    return { apuesta: a, lineas: l };
}

module.exports = {
    SIMBOLOS, COMODIN, SCATTER, NOMBRES, PAGOS, SCATTER_PAGA, SCATTER_GRATIS, GRATIS_MULT, LINEAS, LINEAS_VALEN, CUENTAS,
    TIRAS, RTP_BASE, ventana, pagaLinea, evalua, tira, rtp, factor, parteBote, valida, separadas,
};
