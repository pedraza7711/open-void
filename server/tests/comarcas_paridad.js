'use strict';
/**
 * Paridad de las comarcas: server/comarcas.js contra client/scripts/BiomasExtra.gd
 * (que es la misma cuenta que pinta el shader). Lanza Godot sin ventana con
 * client/tests/comarcas_paridad.gd sobre las mismas direcciones y compara los
 * pesos, y que la comarca dominante sea la misma.
 *
 *   node server/tests/comarcas_paridad.js
 */
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');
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

// Un planeta de cada familia con comarcas, mas el reparto de siempre.
const casos = [{ semilla: 19.4, radio: 21000, comarcas: null, dirs: dirs(600, 0.37) }];
const vistas = new Set();
for (let s = 1; s < 4000 && vistas.size < 6; s++) {
    const r = receta(s * 7919 + 3);
    if (!r.biomasExtra || vistas.has(r.familia)) continue;
    vistas.add(r.familia);
    casos.push({ semilla: r.terrainSeed, radio: r.radius, comarcas: r.comarcas, dirs: dirs(600, s * 0.11) });
}

const tmp = path.join(os.tmpdir(), `comarcas_paridad_${process.pid}.json`);
fs.writeFileSync(tmp, JSON.stringify(casos));
const salida = execFileSync(GODOT, ['--headless', '--path', CLIENTE, '--script', 'tests/comarcas_paridad.gd'],
    { env: { ...process.env, CASOS: tmp }, encoding: 'utf8', maxBuffer: 256 * 1024 * 1024 });
fs.unlinkSync(tmp);
const linea = salida.split(/\r?\n/).find((l) => l.startsWith('PARIDAD '));
if (!linea) {
    console.log(salida.slice(-2000));
    throw new Error('Godot no dio resultado');
}
const godot = JSON.parse(linea.slice(8));

console.log('--- Pesos de BiomasExtra.gd contra comarcas.js ---');
casos.forEach((caso, ic) => {
    const c = caso.comarcas ? Comarcas.config(caso.radio, caso.comarcas) : Comarcas.defecto();
    let peor = 0, distintas = 0, con = 0;
    caso.dirs.forEach((d, j) => {
        const w = Comarcas.pesosCon(d, caso.semilla, c);
        const g = godot[ic][j];
        let mj = -1, mg = -1, wj = 0.5, wg = 0.5;
        for (let t = 0; t < Comarcas.NT; t++) {
            peor = Math.max(peor, Math.abs(w[t] - g[t]));
            if (w[t] > wj) { wj = w[t]; mj = t; }
            if (g[t] > wg) { wg = g[t]; mg = t; }
        }
        if (mj >= 0) con++;
        if (mj !== mg) distintas++;
    });
    const nombre = caso.comarcas ? `semilla ${caso.semilla} (${[...new Set(caso.comarcas.tipos)].join(', ')}${caso.comarcas.polar ? ', polos: ' + caso.comarcas.polar : ''})` : 'reparto de siempre';
    // Pesos de 32 bits en el lado de Godot (PackedFloat32Array): ~1e-7.
    ok(peor < 1e-5, `${nombre}: mismos pesos`, `error max ${peor.toExponential(2)}`);
    ok(distintas === 0, `${nombre}: misma comarca dominante`, `${con} de ${caso.dirs.length} con comarca, ${distintas} distintas`);
});

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
