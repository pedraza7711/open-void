'use strict';
/**
 * Las comarcas en el servidor (comarcas.js): cuanta tierra cubren, que las
 * de roca dan su mineral a los yacimientos y que el decorado de un circuito
 * sigue a la suya. La paridad con el cliente, en comarcas_paridad.js.
 *
 *   node server/tests/comarcas.js
 */
const Comarcas = require('../comarcas');
const { receta } = require('../receta_planeta');
const Terrain = require('../planet_terrain');
const Yacimientos = require('../yacimientos');

let fallos = 0;
function ok(cond, nombre, detalle = '') {
    console.log(`  ${cond ? 'OK ' : 'MAL'}  ${nombre}   ${detalle}`);
    if (!cond) fallos++;
}

// Un planeta "de mentira" como lo ve el bucle: lo que copia server.js.
function planeta(r) {
    return { id: 'p' + r.semilla, radius: r.radius, terrainSeed: r.terrainSeed, seaLevel: r.seaLevel,
        planetType: r.planetType, biomasExtra: r.biomasExtra, perfil: { familia: r.familia, comarcas: r.comarcas },
        cities: [] };
}

function dirs(n) {
    const out = [];
    for (let i = 0; i < n; i++) {
        const z = 1 - 2 * (i + 0.5) / n;
        const s = Math.sqrt(1 - z * z);
        out.push([s * Math.cos(i * 2.399963), z, s * Math.sin(i * 2.399963)]);
    }
    return out;
}

console.log('--- Catalogo ---');
ok(Comarcas.CLAVES.every((k) => Comarcas.INFO[k] && Comarcas.INFO[k].nombre), 'cada comarca tiene nombre', `${Comarcas.NT}`);
const Economy = require('../economy');
const conOre = Comarcas.CLAVES.filter((k) => Comarcas.INFO[k].ore);
ok(conOre.every((k) => Economy.ORE_BASE_PRICE ? Economy.ORE_BASE_PRICE[Comarcas.INFO[k].ore] > 0 : true),
    'los minerales de las comarcas existen', conOre.map((k) => `${k}:${Comarcas.INFO[k].ore}`).join(' '));
const { COMARCAS } = require('../receta_planeta');
const enPools = new Set();
for (const f in COMARCAS) for (const [id] of [...COMARCAS[f].pool, ...COMARCAS[f].polares]) enPools.add(id);
ok([...enPools].every((id) => Comarcas.CLAVES.includes(id)), 'el sorteo solo usa comarcas del catalogo', `${enPools.size} en los pools`);

console.log('--- Cuanta tierra cubren (500 direcciones por planeta) ---');
const vistas = {};
for (let s = 1; s < 3000 && Object.keys(vistas).length < 6; s++) {
    const r = receta(s * 7919 + 3);
    if (!r.biomasExtra || vistas[r.familia]) continue;
    const p = planeta(r);
    let tierra = 0, con = 0;
    const cuantas = {};
    for (const d of dirs(500)) {
        if (Terrain.planetElevation(d[0], d[1], d[2], p.terrainSeed, p.radius) <= p.seaLevel + 0.005) continue;
        tierra++;
        const c = Comarcas.en(p, d);
        if (c) {
            con++;
            cuantas[c] = (cuantas[c] || 0) + 1;
        }
    }
    vistas[r.familia] = true;
    const frac = tierra ? con / tierra : 0;
    ok(frac > 0.2 && frac < 0.95, `${r.familia}/${r.variante}: comarcas en parte de la tierra`,
        `${Math.round(frac * 100)} % de ${tierra} puntos: ${JSON.stringify(cuantas)}`);
}

console.log('--- Yacimientos de comarca ---');
let probados = 0;
for (let s = 1; s < 6000 && probados < 3; s++) {
    const r = receta(s * 7919 + 3);
    const roca = [...new Set(r.comarcas.tipos)].filter((t) => Comarcas.INFO[t].ore);
    if (!roca.length) continue;
    const p = planeta(r);
    // Un punto de tierra en una comarca de roca.
    const d = dirs(4000).find((v) => Terrain.planetElevation(v[0], v[1], v[2], p.terrainSeed, p.radius) > p.seaLevel + 0.01
        && Comarcas.INFO[Comarcas.en(p, v)] && Comarcas.INFO[Comarcas.en(p, v)].ore);
    if (!d) continue;
    probados++;
    const com = Comarcas.en(p, d);
    const t = Yacimientos.tipoEnTierra(p, d);
    ok(t.ore === Comarcas.INFO[com].ore && Comarcas.INFO[com].nombres.includes(t.nombres[0]),
        `${r.familia}: un yacimiento en ${com} da ${Comarcas.INFO[com].ore}`, `${t.biome}`);
}
ok(probados === 3, 'se encontraron planetas con comarcas de roca', `${probados}`);
// Fuera de las comarcas, el bioma de siempre.
{
    const r = receta(7919 * 1 + 3);
    const p = planeta({ ...r, biomasExtra: false, comarcas: { tipos: [], polar: null } });
    const d = dirs(4000).find((v) => Terrain.planetElevation(v[0], v[1], v[2], p.terrainSeed, p.radius) > p.seaLevel + 0.01
        && Math.abs(v[1]) < 0.6);
    const t = Yacimientos.tipoEnTierra(p, d);
    ok(t && ['Feldespato', 'Corindón', 'Piroxeno', 'Agua Pesada'].includes(t.ore), 'sin comarcas, el mineral del bioma de roca', t && t.ore);
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
