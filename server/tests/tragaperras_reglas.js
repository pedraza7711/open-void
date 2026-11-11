/**
 * LAS REGLAS DE LAS TRAGAPERRAS (server/tragaperras.js) Y SU RTP
 *
 *     node server/tests/tragaperras_reglas.js          (TIRADAS=4000000 por defecto)
 *
 * Las tiras (cuentas, nebulosas separadas), como paga una linea (comodines, nebulosa que corta,
 * comodines solos), el scatter y las tiradas gratis, y el RTP: el calculo exacto contra una
 * simulacion de millones de tiradas (con gratis encadenadas y el bote misterioso, con los ajustes
 * de serie: 95 %, 1 % al bote, semilla 2000, cada 300.000).
 */
const T = require('../tragaperras.js');

let fallos = 0;
function comprueba(n, c, d = '') {
    if (c) console.log('  OK   ' + n + '   ' + d);
    else { fallos++; console.log('  MAL  ' + n + '   ' + d); }
}
const pct = (x) => (x * 100).toFixed(2) + ' %';

// ---- Las tiras
comprueba('5 rodillos con las cuentas de cada simbolo', T.TIRAS.length === 5 && T.TIRAS.every((t, r) =>
    T.SIMBOLOS.every((s, i) => t.filter((x) => x === s).length === T.CUENTAS[r][i])), T.TIRAS.map((t) => t.length).join(','));
comprueba('las nebulosas, separadas 3 o mas en cada tira (como mucho una en pantalla)', T.TIRAS.every((t) => T.separadas(t, T.SCATTER, 3)));
comprueba('20 lineas distintas de 5 filas', T.LINEAS.length === 20 && new Set(T.LINEAS.map(String)).size === 20
    && T.LINEAS.every((l) => l.length === 5 && l.every((f) => f >= 0 && f <= 2)));

// ---- Una linea
const A = 'agujero';
const casos = [
    [['nave', 'nave', 'nave', 'chatarra', 'nave'], 'nave', 3],
    [['nave', A, 'nave', 'nave', 'nave'], 'nave', 5],
    [[A, A, 'estrella', 'estrella', 'cristal'], 'estrella', 4],
    [[A, A, A, 'chatarra', 'chatarra'], A, 3],          // 3 comodines (50) pagan mas que 5 chatarras (50)? igual: se queda el primero
    [[A, A, A, A, 'chatarra'], A, 4],                   // 4 comodines (300) > 5 chatarras (50)
    [[A, A, A, A, A], A, 5],
    [[A, A, 'nebulosa', 'nave', 'nave'], null, 0],      // la nebulosa corta
    [['nebulosa', 'nave', 'nave', 'nave', 'nave'], null, 0],
    [['nave', 'nave', 'cometa', 'nave', 'nave'], null, 0],
    [['cometa', 'cometa', A, 'cometa', 'planeta'], 'cometa', 4],
];
const mal = [];
for (const [sims, s, n] of casos) {
    const g = T.pagaLinea(sims);
    if (s === null ? g !== null : !(g && g.simbolo === s && g.n === n)) mal.push(sims.join(',') + ' -> ' + JSON.stringify(g));
}
comprueba('cada linea paga lo que toca (' + casos.length + ' casos)', mal.length === 0, mal.join(' ; '));
comprueba('3 comodines seguidos de chatarras pagan lo mayor', T.pagaLinea([A, A, A, 'chatarra', 'chatarra']).veces === 50);

// ---- Una tirada: buscar paradas con 3 nebulosas, y comprobar el premio
let p3 = null;
const lens = T.TIRAS.map((t) => t.length);
for (let i = 0; i < 200000 && !p3; i++) {
    const p = lens.map((n) => Math.floor(Math.random() * n));
    const r = T.evalua(p, 1, 20);
    if (r.scatter && r.scatter.n === 3) p3 = { p, r };
}
comprueba('3 nebulosas: pagan 2 veces la apuesta total y dan 10 gratis', p3 && p3.r.scatter.premio === 2 * 20 && p3.r.scatter.gratis === 10,
    p3 ? JSON.stringify(p3.r.scatter) : 'no salio');
if (p3) {
    const r5 = T.evalua(p3.p, 5, 20);
    comprueba('  y escala con la apuesta por linea', r5.scatter.premio === 2 * 100);
    const rg = T.evalua(p3.p, 5, 20, T.GRATIS_MULT);
    comprueba('  y en las gratis paga doble', rg.premio === 2 * r5.premio, `${r5.premio} -> ${rg.premio}`);
}
// La suma de las lineas ganadoras es el premio
let cuadra = true;
for (let i = 0; i < 20000; i++) {
    const r = T.evalua(lens.map((n) => Math.floor(Math.random() * n)), 3, 20);
    const s = r.ganadoras.reduce((a, g) => a + g.premio, 0) + (r.scatter ? r.scatter.premio : 0);
    if (s !== r.premio || r.ganadoras.some((g) => g.premio !== 3 * T.PAGOS[g.simbolo][g.n - 3])) { cuadra = false; break; }
}
comprueba('el premio es la suma de lo de cada linea (y cada una, su pago de la tabla)', cuadra);
comprueba('las lineas no jugadas no pagan', (() => {
    for (let i = 0; i < 20000; i++) {
        const r = T.evalua(lens.map((n) => Math.floor(Math.random() * n)), 1, 5);
        if (r.ganadoras.some((g) => g.linea > 5)) return false;
    }
    return true;
})());
comprueba('validar: 1, 5, 10, 15 o 20 lineas, apuesta entera', T.valida(3, 20) && T.valida(1, 1) && !T.valida(3, 7) && !T.valida(0, 5)
    && !T.valida(2.5, 5) && !T.valida('x', 5) && !T.valida(5, 21));

// ---- El RTP exacto
const ex = T.rtp();
console.log(`\n  RTP de la tabla, exacto: ${pct(ex.total)}  (lineas ${pct(ex.lineas)}, nebulosas ${pct(ex.scatter)}, gratis ${pct(ex.gratis)};` +
    ` gratis 1 de cada ${Math.round(1 / ex.pGratis)} tiradas; acierto por linea ${pct(ex.aciertoLinea)})`);
const BOTE = { pct: 0.01, base: 2000, cada: 300000 };
const deBote = T.parteBote(BOTE.pct, BOTE.base, BOTE.cada);
const factor = T.factor(0.95, deBote);
console.log(`  Ajustes de serie: 95 %, ${pct(deBote)} lo devuelve el bote -> factor de premios ${factor.toFixed(4)}\n`);
comprueba('la tabla de serie, entre 90 y 97 % por si sola', ex.total > 0.9 && ex.total < 0.97, pct(ex.total));

// ---- Simulacion (azar propio rapido, con semilla)
let sx = 0x9e3779b9;
const azar = (n) => {
    sx ^= sx << 13; sx >>>= 0; sx ^= sx >>> 17; sx ^= sx << 5; sx >>>= 0;
    return Math.floor((sx / 4294967296) * n);
};
const N = Number(process.env.TIRADAS) || 4000000;
const t0 = Date.now();
function simula(lineas, apuesta, conBote, fac) {
    let apostado = 0;
    let vuelto = 0;
    let soloLineas = 0;
    let tiradas = 0;
    let aciertos = 0;
    let bote = BOTE.base;
    let botes = 0;
    let gratis = 0;
    let pagadas = 0;
    while (pagadas < N) {
        const enGratis = gratis > 0;
        if (enGratis) gratis--;
        else {
            pagadas++;
            apostado += apuesta * lineas;
            if (conBote) {
                bote += apuesta * lineas * BOTE.pct;
                if (azar(1e9) < (apuesta * lineas / BOTE.cada) * 1e9) { vuelto += bote; bote = BOTE.base; botes++; }
            }
        }
        const r = T.evalua(T.tira(azar), apuesta, lineas, enGratis ? T.GRATIS_MULT : 1, fac);
        vuelto += r.premio;
        if (!enGratis) {
            soloLineas += r.ganadoras.reduce((a, g) => a + g.premio, 0);
            if (r.premio > 0) aciertos++;
        }
        if (r.scatter) gratis += r.scatter.gratis;
        tiradas++;
    }
    return { rtp: vuelto / apostado, lineas: soloLineas / apostado, acierto: aciertos / N, botes, tiradas };
}
const s1 = simula(20, 1, false, 1);
console.log(`  Simulacion, ${N} tiradas pagadas de 20 lineas (tabla sola): RTP ${pct(s1.rtp)}, lineas ${pct(s1.lineas)},` +
    ` acierto ${pct(s1.acierto)} de las tiradas`);
comprueba('la simulacion da el RTP exacto de la tabla (±0,8 puntos)', Math.abs(s1.rtp - ex.total) < 0.008, `${pct(s1.rtp)} vs ${pct(ex.total)}`);
comprueba('  y las lineas, lo suyo (±0,4 puntos)', Math.abs(s1.lineas - ex.lineas) < 0.004, `${pct(s1.lineas)} vs ${pct(ex.lineas)}`);
const s2 = simula(20, 10, true, factor);
console.log(`  Simulacion con los ajustes de serie (10 CR x 20 lineas, bote): RTP ${pct(s2.rtp)}, ${s2.botes} botes`);
comprueba('con los ajustes de serie el jugador recibe el 95 % (±1 punto)', Math.abs(s2.rtp - 0.95) < 0.01, pct(s2.rtp));
const s3 = simula(1, 1, false, 1);
comprueba('con una sola linea el RTP es el mismo (±2 puntos)', Math.abs(s3.rtp - ex.total) < 0.02, pct(s3.rtp));
comprueba('un RTP del 90 % baja todos los premios en proporcion', Math.abs(T.factor(0.90, 0) / T.factor(0.95, 0) - 0.90 / 0.95) < 1e-12);
console.log(`  (${((Date.now() - t0) / 1000).toFixed(1)} s)`);

console.log('\n' + (fallos === 0 ? 'Todo bien' : fallos + ' fallo(s)'));
process.exit(fallos ? 1 : 0);
