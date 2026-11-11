'use strict';
/**
 * Paridad del clima: server/clima.js contra client/scripts/AmbientePlaneta.gd
 * (evento_en, clima_en, merma_radar). Lanza Godot sin ventana con
 * client/tests/clima_paridad.gd sobre los mismos instantes y direcciones y
 * compara el episodio de cada tipo y la fuerza de cada clima en cada sitio.
 *
 *   node server/tests/clima_paridad.js
 */
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_clima_par_'));
const Clima = require('../clima');
const Comarcas = require('../comarcas');
const { receta } = require('../receta_planeta');

const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const CLIENTE = path.join(__dirname, '..', '..', 'client');

let fallos = 0;
function ok(cond, nombre, detalle = '') {
    console.log(`  ${cond ? 'OK ' : 'MAL'}  ${nombre}   ${detalle}`);
    if (!cond) fallos++;
}

function dirs(n, fase) {
    const out = [];
    for (let i = 0; i < n; i++) {
        const z = 1 - 2 * (i + 0.5) / n;
        const r = Math.sqrt(1 - z * z);
        const a = i * 2.399963 + fase;
        out.push([r * Math.cos(a), z, r * Math.sin(a)]);
    }
    return out;
}

// Instantes: dos dias de ahora en pasos raros (todas las fases de muchas
// ventanas), mas los bordes exactos de algunas ventanas.
const T0 = 1792368000.25;   // 2026-10-19 aprox.
const tiempos = [];
for (let i = 0; i < 3000; i++) tiempos.push(T0 + i * 57.73);
for (let w = 0; w < 40; w++) {
    const b = (Math.floor(T0 / 600) + w) * 600;
    tiempos.push(b, b + 0.001, b + 299.999, b + 599.999);
}

// Por planeta, unos instantes con episodio de cada tipo (si no, todo da 0).
const conEpisodio = [];
for (const tipo of [0, 1, 2]) {
    let n = 0;
    for (const t of tiempos) if (Clima.eventoEn(tipo, t) > 0.3 && n < 4) { conEpisodio.push(t); n++; }
}

const planetas = [{ semilla: 19.4, radio: 21000, comarcas: null, dirs: dirs(150, 0.37), t: conEpisodio }];
const vistas = new Set();
for (let s = 1; s < 4000 && vistas.size < 6; s++) {
    const r = receta(s * 7919 + 3);
    if (!r.biomasExtra || vistas.has(r.familia)) continue;
    vistas.add(r.familia);
    planetas.push({ semilla: r.terrainSeed, radio: r.radius, comarcas: r.comarcas, dirs: dirs(150, s * 0.11), t: conEpisodio });
}
// Y los que heredan clima de otra comarca (cañón verde -> sabana, selva luminosa -> pantano), y la sabana.
for (const quiero of ['canon_verde', 'luminosa', 'sabana']) {
    for (let s = 1; s < 20000; s++) {
        const r = receta(s * 7919 + 3);
        if (!r.biomasExtra || !r.comarcas || !(r.comarcas.tipos || []).includes(quiero)) continue;
        planetas.push({ semilla: r.terrainSeed, radio: r.radius, comarcas: r.comarcas, dirs: dirs(150, s * 0.13), t: conEpisodio });
        break;
    }
}
const mermas = [0, 0.1, 0.25, 0.5, 0.75, 0.9, 1, 1.5, -1];

const tmp = path.join(os.tmpdir(), `clima_paridad_${process.pid}.json`);
fs.writeFileSync(tmp, JSON.stringify({ tiempos, mermas, planetas }));
const salida = execFileSync(GODOT, ['--headless', '--path', CLIENTE, '--script', 'tests/clima_paridad.gd'],
    { env: { ...process.env, CASOS: tmp }, encoding: 'utf8', maxBuffer: 256 * 1024 * 1024 });
fs.unlinkSync(tmp);
const linea = salida.split(/\r?\n/).find((l) => l.startsWith('PARIDAD '));
if (!linea) {
    console.log(salida.slice(-2000));
    throw new Error('Godot no dio resultado');
}
const g = JSON.parse(linea.slice(8));

console.log('--- Episodios por tipo (evento_en) ---');
let peor = 0, distintos = 0, conEp = [0, 0, 0];
tiempos.forEach((t, i) => {
    for (let k = 0; k < 3; k++) {
        const s = Clima.eventoEn(k, t);
        peor = Math.max(peor, Math.abs(s - g.eventos[i][k]));
        if ((s > 0) !== (g.eventos[i][k] > 0)) distintos++;
        if (s > 0) conEp[k]++;
    }
});
ok(peor < 1e-9, 'misma fuerza de episodio', `error max ${peor.toExponential(2)} en ${tiempos.length} instantes`);
ok(distintos === 0, 'mismos episodios (hay o no hay)', `${distintos} distintos; con episodio: tormenta ${conEp[0]}, llovizna ${conEp[1]}, ventisca ${conEp[2]}`);
ok(conEp.every((n) => n > tiempos.length * 0.15), 'hay de los tres climas', '');

console.log('--- Merma del radar con ventisca ---');
ok(mermas.every((v, i) => Math.abs(Clima.mermaRadar(v) - g.mermas[i]) < 1e-9), 'misma merma', mermas.map((v) => Clima.mermaRadar(v).toFixed(3)).join(' '));

console.log('--- Clima en cada sitio (clima_en) ---');
planetas.forEach((caso, ic) => {
    const c = caso.comarcas ? Comarcas.config(caso.radio, caso.comarcas) : Comarcas.defecto();
    let peor2 = 0, con = 0, j = 0;
    for (const d of caso.dirs) {
        for (const t of caso.t) {
            const s = Clima.enCon(d, caso.semilla, c, t);
            const gg = g.planetas[ic][j++];
            peor2 = Math.max(peor2, Math.abs(s.tormenta - gg[0]), Math.abs(s.llovizna - gg[1]), Math.abs(s.ventisca - gg[2]));
            if (s.fuerza > 0.05) con++;
        }
    }
    const nombre = caso.comarcas ? `semilla ${caso.semilla} (${[...new Set(caso.comarcas.tipos)].join(', ')}${caso.comarcas.polar ? ', polos: ' + caso.comarcas.polar : ''})` : 'reparto de siempre';
    // Pesos de 32 bits en Godot (PackedFloat32Array): ~1e-7.
    ok(peor2 < 1e-5, `${nombre}: mismo clima`, `error max ${peor2.toExponential(2)}, ${con} de ${j} con mal tiempo`);
});

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
