// La RECETA de un planeta sacada de una semilla (server/receta_planeta.js).
//
//     node server/tests/receta_planeta.js
//
// Comprueba:
//   - la misma semilla da la misma receta, y semillas vecinas dan otras;
//   - todos los colores en 0..1 y todos los campos dentro de su rango;
//   - el cañon lleva su semilla escondida (>= CANYON_SEED_BASE) y mar 0,
//     y ningun otro tipo cae ahi por accidente;
//   - salen todas las familias, en proporciones parecidas a las pedidas, y
//     todas las variantes de cada una;
//   - el aire (halo fisico) de cada receta cae en el rango de su familia, y
//     cada familia barre su rango entero, y viaja al cliente;
//   - el relieve de cada receta tiene tierra firme (no hay mundos que sean
//     solo mar, que no tendrian donde posarse).

const { receta, paraCliente, AIRE, FAMILIAS, VARIANTES, VARIANTES_GAS, PROB_GAS, CANYON_SEED_BASE, RADIOS } = require('../receta_planeta');
const R = { RADIOS };
const Terreno = require('../planet_terrain');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}

console.log('--- Determinismo ---');
const a = JSON.stringify(receta(12345));
comprueba('misma semilla, misma receta', a === JSON.stringify(receta(12345)));
comprueba('semilla vecina, otra receta', a !== JSON.stringify(receta(12346)));

console.log('--- Rangos en 5000 semillas ---');
const N = 5000;
const cuenta = {};
let malColor = 0, malCanon = 0, malForma = 0, malGas = 0, malRango = 0, primeroMal = '';
for (let i = 0; i < N; i++) {
    const r = receta(i * 7919 + 1);
    cuenta[r.familia] = (cuenta[r.familia] || 0) + 1;
    const todos = [...Object.values(r.colores), ...r.cielo, r.nubes.color, r.nubes.sombra, r.nubes.sol,
        ...(r.gas ? [...r.gas.bandas, r.gas.tormenta] : [])];
    if (!todos.every(c => c.length === 3 && c.every(x => Number.isFinite(x) && x >= 0 && x <= 1))) {
        malColor++;
        primeroMal = primeroMal || JSON.stringify(r);
    }
    // Por forma(), nunca por "seed >= 1000": con tres bases eso tomaba el
    // hielo y el archipielago por cañones (lo cazo este mismo banco).
    const f = Terreno.forma(r.terrainSeed);
    const esCanon = f === 'canon';
    if (esCanon !== (r.planetType === 'canyon') || (esCanon && r.seaLevel !== 0)) malCanon++;
    const quiere = ({ glaciar: 'hielo', azul: 'hielo', archipielago: 'archipielago' })[r.variante];
    const esperada = r.familia === 'gaseoso' ? 'gas'
        : r.familia === 'helado' || r.familia === 'templado' ? (quiere || 'normal') : 'normal';
    if (r.familia !== 'canon' && f !== esperada) malForma++;
    // Un gaseoso: tipo 'gas', sin mar, sin capa de nubes aparte (el entero
    // es nubes), grande, y con sus bandas.
    if (r.familia === 'gaseoso' && (r.planetType !== 'gas' || r.seaLevel !== 0 || r.nubes.cobertura !== 0
        || !R.RADIOS.includes(r.radius) || !r.gas || r.gas.bandas.length !== 4)) malGas++;
    if (r.familia !== 'gaseoso' && (r.planetType === 'gas' || r.gas)) malGas++;
    const nubesOk = r.familia === 'gaseoso' ? r.nubes.cobertura === 0 : r.nubes.cobertura > 0 && r.nubes.cobertura < 1;
    if (!(r.seaLevel >= 0 && r.seaLevel < 0.5) || !(r.flora >= 0 && r.flora <= 1)
        || !(r.lavaActivity >= 0 && r.lavaActivity <= 1) || !nubesOk
        || !R.RADIOS.includes(r.radius) || !r.nombre) malRango++;
}
comprueba('todos los colores en 0..1', malColor === 0, malColor ? `${malColor} mal, p. ej. ${primeroMal.slice(0, 200)}` : '');
comprueba('el cañon y solo el cañon lleva la semilla de cañon, con mar 0', malCanon === 0, `${malCanon}`);
comprueba('glaciar y azul son de hielo, archipielago de islas, gaseoso de gas, el resto de continentes', malForma === 0, `${malForma}`);
comprueba('los gaseosos y solo ellos son tipo gas, sin mar, sin nubes aparte, grandes y con bandas', malGas === 0, `${malGas}`);
comprueba('mar, flora, lava, nubes, radio y nombre en rango', malRango === 0, `${malRango}`);

// Los gaseosos salen de un sorteo aparte: el reparto de las familias de
// siempre se mide entre los que NO son gaseosos.
const gas = (cuenta.gaseoso || 0) / N;
comprueba('gigantes gaseosos', Math.abs(gas - PROB_GAS) < 0.02,
    `pedidos ${(PROB_GAS * 100).toFixed(0)} %, salen ${(gas * 100).toFixed(1)} %`);
const total = FAMILIAS.reduce((s, [, w]) => s + w, 0);
const noGas = N - (cuenta.gaseoso || 0);
for (const [f, w] of FAMILIAS) {
    const pedida = w / total, sale = (cuenta[f] || 0) / noGas;
    comprueba(`familia ${f}`, Math.abs(pedida - sale) < 0.03,
        `pedida ${(pedida * 100).toFixed(0)} %, sale ${(sale * 100).toFixed(1)} %`);
}

console.log('--- Variantes ---');
const vistas = {};
for (let i = 0; i < N; i++) {
    const r = receta(i * 7919 + 1);
    vistas[r.familia + '/' + r.variante] = (vistas[r.familia + '/' + r.variante] || 0) + 1;
}
const faltan = [];
for (const [f, lista] of Object.entries({ ...VARIANTES, gaseoso: VARIANTES_GAS })) {
    for (const v of lista) if (!vistas[f + '/' + v.id]) faltan.push(f + '/' + v.id);
}
comprueba('salen todas las variantes', faltan.length === 0, faltan.join(', ') || `${Object.keys(vistas).length} distintas`);

console.log('--- Tierra firme ---');
// Fibonacci sobre la esfera: 400 direcciones bien repartidas.
const dirs = [];
for (let i = 0; i < 400; i++) {
    const z = 1 - 2 * (i + 0.5) / 400, rr = Math.sqrt(1 - z * z), ang = i * 2.399963;
    dirs.push([rr * Math.cos(ang), z, rr * Math.sin(ang)]);
}
// Un archipielago es casi todo mar a proposito: su rango es otro.
const RANGO = { normal: [0.15, 1], canon: [0.15, 1], hielo: [0.15, 1], archipielago: [0.08, 0.30], gas: [1, 1] };
const extremos = {};
for (let i = 0; i < 600; i++) {
    const s = i * 104729 + 3;
    const r = receta(s);
    let tierra = 0;
    for (const [x, y, z] of dirs) {
        if (Terreno.planetElevation(x, y, z, r.terrainSeed) > r.seaLevel) tierra++;
    }
    const f = Terreno.forma(r.terrainSeed), t = tierra / dirs.length;
    const e = extremos[f] || (extremos[f] = { min: 1, max: 0, sMin: 0, sMax: 0 });
    if (t < e.min) { e.min = t; e.sMin = s; }
    if (t > e.max) { e.max = t; e.sMax = s; }
}
for (const [f, [lo, hi]] of Object.entries(RANGO)) {
    const e = extremos[f];
    comprueba(`tierra de la forma ${f} entre ${lo * 100} y ${hi * 100} %`, !!e && e.min >= lo && e.max <= hi,
        e ? `de ${(e.min * 100).toFixed(1)} % (semilla ${e.sMin}) a ${(e.max * 100).toFixed(1)} % (semilla ${e.sMax})` : 'no salio ninguna');
}

console.log('--- Aire ---');
{
    let fuera = null;
    const vistos = {};
    let sinCliente = 0;
    for (let s = 0; s < 5000; s++) {
        const r = receta(s * 2654435761 >>> 0);
        const a = AIRE[r.familia];
        if (!r.aire || !a) { fuera = fuera || `${r.familia}: sin aire`; continue; }
        for (const k of ['espesor', 'aerosoles', 'ozono']) {
            const [lo, hi] = a[k];
            if (!(r.aire[k] >= lo - 1e-9 && r.aire[k] <= hi + 1e-9)) fuera = fuera || `${r.nombre} ${k}=${r.aire[k]}`;
            const v = vistos[r.familia + k] || (vistos[r.familia + k] = [Infinity, -Infinity, lo, hi]);
            v[0] = Math.min(v[0], r.aire[k]); v[1] = Math.max(v[1], r.aire[k]);
        }
        if (JSON.stringify(paraCliente(r).aire) !== JSON.stringify(r.aire)) sinCliente++;
    }
    comprueba('el aire de cada receta, dentro del rango de su familia', !fuera, fuera || '');
    // Que el sorteo barra el rango: un generador mal sembrado da siempre lo mismo.
    const estrechos = Object.entries(vistos).filter(([, [mn, mx, lo, hi]]) => hi > lo && (mx - mn) < (hi - lo) * 0.8);
    comprueba('el aire barre el rango de cada familia', estrechos.length === 0, estrechos.map(([k]) => k).join(', '));
    comprueba('el aire viaja al cliente (paraCliente)', sinCliente === 0, sinCliente ? `${sinCliente} sin el` : '');
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
