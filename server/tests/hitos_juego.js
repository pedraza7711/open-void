/**
 * LO QUE SE HACE EN UN HITO (server/hitos_juego.js): registrar y recoger.
 *
 *     node server/tests/hitos_juego.js
 *
 * Con un planeta del inicio montado como en server.js y un piloto de mentira:
 *   - detectar/identificar: dentro de alcance si, lejos no;
 *   - registrar: en vuelo no; lejos no; a pie o posado cerca si, paga, el primero cobra la prima y queda
 *     su nombre; otra vez no; un segundo piloto cobra pero sin prima;
 *   - recoger: sin registrar no; en speeder no; lejos de la pieza principal no; junto a ella si (botin de
 *     su familia, objetos que existen); otra vez enseguida no ('vacio'); pasados los dias de rebrote, si;
 *   - el botin cambia entre pilotos y entre veces, y el de cada familia sale de su tabla.
 */
'use strict';
const path = require('path');
const os = require('os');
const fs = require('fs');
const RAIZ = path.join(__dirname, '..');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'hitos_juego_'));
const M = require('./_mundo');
const Hitos = require(path.join(RAIZ, 'hitos'));
const HJ = require(path.join(RAIZ, 'hitos_juego'));
const Objetos = require(path.join(RAIZ, 'objetos'));
const Cities = require(path.join(RAIZ, 'planet_cities'));
const Puestos = require(path.join(RAIZ, 'puestos'));
const Ruinas = require(path.join(RAIZ, 'ruinas'));

let fallos = 0;
const ok = (c, t) => { console.log((c ? 'OK ' : 'MAL ') + t); if (!c) fallos++; };

const p = Object.assign({}, M.PRINCIPAL);
p.cities = M.ciudades(p);
p.puestos = Puestos.generaPuestos(p, p.cities, Cities.generateDeposits(p));
p.pois = Cities.generatePOIs(p, p.puestos);
Ruinas.monta(p, p.pois);
p.deposits = []; p.bases = []; p.circuitos = []; p.houses = [];
const R = p.radius;

// Un hito de cada familia, a poder ser.
const porKit = {};
const N = Hitos.lado(p);
for (let c = 0; c < 6 * N * N && Object.keys(porKit).length < 8; c += 7) {
    const h = Hitos.hitoDe(p, c);
    if (h && !porKit[h.kit]) porKit[h.kit] = h;
}
ok(Object.keys(porKit).length >= 6, `hitos de ${Object.keys(porKit).length} familias para probar: ${Object.keys(porKit).join(' ')}`);
const h = porKit.hn || Object.values(porKit)[0];
Hitos.plano(p, h);

const desplaza = (d, m, ang = 0.7) => {
    const aux = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    const t = [aux[1] * d[2] - aux[2] * d[1], aux[2] * d[0] - aux[0] * d[2], aux[0] * d[1] - aux[1] * d[0]];
    const lt = Math.hypot(...t);
    const b = [d[1] * t[2] - d[2] * t[1], d[2] * t[0] - d[0] * t[2], d[0] * t[1] - d[1] * t[0]];
    const a = m / R;
    const v = [0, 1, 2].map((k) => d[k] + (t[k] / lt * Math.cos(ang) + b[k] / lt * Math.sin(ang)) * a);
    const l = Math.hypot(...v);
    return v.map((x) => x / l);
};

const nave = { id: 'n1', name: 'Prueba', credits: 1000 };
const otra = { id: 'n2', name: 'Otra', credits: 0 };
let t = 1e12;

let r = HJ.accion(p, h, nave, 'detectado', { dir: desplaza(h.d, h.alcance * 0.5) });
ok(r.ok && r.firma === h.firma, `detectado a ${Math.round(h.alcance * 0.5)} m (${h.firma})`);
r = HJ.accion(p, h, nave, 'detectado', { dir: desplaza(h.d, h.alcance * 3) });
ok(!r.ok && r.motivo === 'lejos', 'detectado desde muy lejos no');

r = HJ.accion(p, h, nave, 'registrar', { dir: desplaza(h.d, 20), aPie: false, posada: false }, t);
ok(!r.ok && r.motivo === 'en_vuelo', 'registrar volando no');
r = HJ.accion(p, h, nave, 'registrar', { dir: desplaza(h.d, 800), aPie: true }, t);
ok(!r.ok && r.motivo === 'lejos', 'registrar a 800 m no');
const antes = nave.credits;
r = HJ.accion(p, h, nave, 'registrar', { dir: desplaza(h.d, 60), aPie: false, posada: true }, t);
ok(r.ok && r.primero && r.pago === HJ.aj('hito_pago_registro') + HJ.aj('hito_pago_primero') && nave.credits === antes + r.pago,
    `registrar con la nave posada a 60 m: +${r.pago} cr, el primero`);
ok(Array.isArray(r.bitacora) && r.bitacora.length === 2, `la bitacora: «${(r.bitacora || [])[0]}»`);
ok(HJ.quienPrimero(h.id) === 'Prueba', 'queda el nombre del primero');
r = HJ.accion(p, h, nave, 'registrar', { dir: desplaza(h.d, 20), aPie: true }, t);
ok(!r.ok && r.motivo === 'ya', 'registrar dos veces no');
r = HJ.accion(p, h, otra, 'registrar', { dir: desplaza(h.d, 30), aPie: true }, t);
ok(r.ok && !r.primero && r.pago === HJ.aj('hito_pago_registro'), 'otro piloto cobra, sin prima');

const nuc = HJ.nucleoDe(p, h);
r = HJ.accion(p, h, { id: 'n3', name: 'Nadie' }, 'recoger', { dir: nuc.d, aPie: true }, t);
ok(!r.ok && r.motivo === 'sin_registrar', 'recoger sin haberlo registrado no');
r = HJ.accion(p, h, nave, 'recoger', { dir: nuc.d, aPie: true, speeder: true }, t);
ok(!r.ok && r.motivo === 'a_pie', 'recoger desde el speeder no');
r = HJ.accion(p, h, nave, 'recoger', { dir: desplaza(nuc.d, nuc.r + HJ.aj('hito_alcance_recoger') + 15), aPie: true }, t);
ok(!r.ok && r.motivo === 'lejos', 'recoger lejos de la pieza principal no');
r = HJ.accion(p, h, nave, 'recoger', { dir: desplaza(nuc.d, nuc.r * 0.5), aPie: true }, t);
ok(r.ok && r.botin.length >= 1 && r.botin.every((b) => Objetos.existe(b.id)),
    `recoger junto a la pieza principal: ${(r.botin || []).map((b) => b.n + '× ' + b.id).join(', ')}`);
r = HJ.accion(p, h, nave, 'recoger', { dir: nuc.d, aPie: true }, t + 3600e3);
ok(!r.ok && r.motivo === 'vacio', 'otra vez a la hora: vacio');
r = HJ.accion(p, h, nave, 'recoger', { dir: nuc.d, aPie: true }, t + (HJ.aj('hito_rebrote_dias') + 0.1) * 86400e3);
ok(r.ok, `pasados ${HJ.aj('hito_rebrote_dias')} dias, se repone`);

// El botin: de su familia y variado.
const salidas = new Set();
for (let i = 0; i < 30; i++) salidas.add(JSON.stringify(HJ.tiraBotin(h, 'p' + i, 1)));
ok(salidas.size >= 10, `el botin cambia entre pilotos (${salidas.size} distintos de 30)`);
let fuera = 0;
for (const [kit, hk] of Object.entries(porKit)) {
    const ids = new Set(HJ.BOTIN[kit].map((e) => e[0]));
    for (let i = 0; i < 20; i++) for (const b of HJ.tiraBotin(hk, 'x' + i, i)) if (!ids.has(b.id)) fuera++;
}
ok(fuera === 0, 'cada familia da lo de su tabla');
ok(fs.existsSync(path.join(process.env.NAVES_DATA, 'hitos.json')), 'el registro de primeros va a disco');

console.log(fallos ? `FALLOS: ${fallos}` : 'TODO OK');
process.exit(fallos ? 1 : 0);
