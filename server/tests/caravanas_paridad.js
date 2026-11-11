/**
 * PARIDAD DEL HORARIO DE LAS CARAVANAS (server/caravanas.js <-> client/scripts/CaravanasPlaneta.gd)
 *
 *     node server/tests/caravanas_paridad.js
 *
 * Las caravanas no viajan por la red: servidor y cliente hacen la misma cuenta con el reloj. Aqui
 * se generan los caminos del planeta de inicio, se calcula con caravanas.js donde va cada caravana
 * en unos cuantos instantes, y el cliente (Godot sin ventana, client/tests/caravanas_paridad.gd)
 * repite la cuenta con la red tal como le llega (s_caminos). Tienen que dar lo mismo: las mismas
 * caravanas (ruta, salida, tipo, sentido, remolques) y el mismo sitio (a menos de 1 cm).
 */
'use strict';
const { spawnSync } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const M = require('./_mundo');
const Caminos = require('../caminos');
const Caravanas = require('../caravanas');
const Cities = require('../planet_cities');
const Puestos = require('../puestos');

const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const CLIENTE = path.join(__dirname, '..', '..', 'client');

const p = Object.assign({}, M.PRINCIPAL);
p.cities = M.ciudades(p);
p.puestos = Puestos.generaPuestos(p, p.cities, Cities.generateDeposits(p));
p.pois = Cities.generatePOIs(p, p.puestos);
const red = Caminos.genera(p);
// Lo que le llega al cliente, pasado por JSON como en s_caminos.
const cli = JSON.parse(JSON.stringify(Caminos.paraCliente(red)));
const tiempos = [1.8e9, 1.8e9 + 777.7, 1792345678.25, 1.9e9 + 12345.5];
const esperado = tiempos.map((t) => Caravanas.delPlaneta(cli, p.id, p.radius, t, []).map((c) => ({
    ruta: c.ruta, j: c.salida.j, tipo: c.salida.tipo, sentido: c.salida.sentido, rem: c.salida.remolques,
    fase: c.estado.fase, recorrido: c.estado.recorrido, d: c.d,
})));
const archivo = path.join(os.tmpdir(), 'caravanas_paridad.json');
fs.writeFileSync(archivo, JSON.stringify({ red: cli, planeta: p.id, R: p.radius, tiempos }));
const r = spawnSync(GODOT, ['--headless', '--path', CLIENTE, '--script', 'tests/caravanas_paridad.gd'], {
    env: Object.assign({}, process.env, { PARIDAD_JSON: archivo }), encoding: 'utf8', timeout: 120000,
});
const linea = String(r.stdout || '').split(/\r?\n/).find((l) => l.startsWith('PARIDAD '));
let fallos = 0;
const ok = (c, txt) => { console.log((c ? 'OK ' : 'MAL ') + txt); if (!c) fallos++; };
if (!linea) {
    console.log(r.stdout, r.stderr);
    ok(false, 'el cliente responde');
    process.exit(1);
}
const cliente = JSON.parse(linea.slice(8));
let n = 0, peor = 0, distintas = 0;
for (let i = 0; i < tiempos.length; i++) {
    const a = esperado[i], b = cliente[i];
    if (a.length !== b.length) { distintas++; continue; }
    for (let k = 0; k < a.length; k++) {
        const x = a[k], y = b[k];
        if (x.ruta !== y.ruta || x.j !== y.j || x.tipo !== y.tipo || x.sentido !== y.sentido || x.rem !== y.rem || x.fase !== y.fase) distintas++;
        const dd = Math.hypot(x.d[0] - y.d[0], x.d[1] - y.d[1], x.d[2] - y.d[2]) * p.radius;
        peor = Math.max(peor, dd, Math.abs(x.recorrido - y.recorrido));
        n++;
    }
}
ok(n > 0, `${n} caravanas comparadas en ${tiempos.length} instantes`);
ok(distintas === 0, `mismas caravanas (ruta, salida, tipo, sentido, remolques, fase): ${distintas} distintas`);
ok(peor < 0.01, `mismo sitio: la peor diferencia es ${(peor * 1000).toFixed(3)} mm`);
console.log(fallos ? `${fallos} MAL` : 'Todo OK');
process.exit(fallos ? 1 : 0);
