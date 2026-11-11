// LOS CAMINOS DENTRO DE LA NAVE (camino_nave.js, fase 3 de pasajeros)
//
//     node server/tests/camino_nave.js
//
// Con una Laborer de mentira (clase scout, como en asientos_pasaje.js):
//   - con la bodega vacia de muebles se llega a cada asiento, y el camino empieza en el umbral,
//     acaba delante de la plaza y no pisa nada;
//   - encerrar un asiento con baules: los dos primeros se ponen, el que cierra el paso no
//     (asiento_sin_camino); ni una caja estibada que corte el paso (corta_el_paso);
//   - es rapido: menos de 2 ms por asiento.

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_camino_'));
const DecoNave = require('../deco_nave');
const CN = require('../camino_nave');
const Bodegas = require('../bodegas');

let fallos = 0;
function comprueba(n, c, d = '') {
    if (!c) fallos++;
    console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`);
}
const PI = Math.PI;
const S = 0.08;
const nave = () => ({ token: 't', name: 'P', shipModel: 'scout', credits: 50000, decoNave: [], modulos: {} });

console.log('--- Los asientos de siempre ---');
const s = nave();
for (const [t, x, z, g] of [['ps_banco_pasaje', 8.5, -3.0, PI], ['ps_butaca', 6.0, -3.0, PI], ['ps_butaca_acolchada', 4.0, -3.0, PI],
    ['ps_butaca', 6.0, 3.0, 0], ['ps_banco_pasaje', 9.0, 3.0, 0]]) {
    const r = DecoNave.coloca(s, t, x, S, z, g);
    if (!r.ok) console.log('    (no se pudo poner', t, r.motivo, ')');
}
const plazas = DecoNave.plazasDe(s);
const alc = CN.alcanzables(s);
comprueba('se llega a todas las plazas', plazas.every((p) => alc.has(p.id)), `${alc.size} de ${plazas.length}`);
const r = CN.rejilla(s);
const t0 = process.hrtime.bigint();
const caminos = plazas.map((p) => CN.caminoA(s, p, { rejilla: r }));
const ms = Number(process.hrtime.bigint() - t0) / 1e6;
comprueba('un camino para cada una', caminos.every((c) => c && c.length >= 2), caminos.map((c) => c ? c.length : 0).join(','));
comprueba('empiezan en el umbral', caminos.every((c) => Math.hypot(c[0][0] - CN.SALIDA[0], c[0][1] - CN.SALIDA[1]) < 0.01));
comprueba('y acaban delante de su plaza', caminos.every((c, k) => {
    const d = CN.destinoDe(s, plazas[k]);
    const f = c[c.length - 1];
    return Math.hypot(f[0] - d.x, f[1] - d.z) < 0.01;
}));
// Ningun tramo pisa un mueble (se muestrea cada 5 cm contra las cajas de las piezas)
let pisa = 0;
for (const c of caminos) {
    for (let j = 1; j < c.length - 1; j++) {
        const [a, b] = [c[j - 1], c[j]];
        const n = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / 0.05);
        for (let k = 0; k <= n; k++) {
            const x = a[0] + (b[0] - a[0]) * k / n, z = a[1] + (b[1] - a[1]) * k / n;
            for (const o of s.decoNave) {
                const q = DecoNave.caja(require('../decoracion').deCatalogo(o.tipo), o.x, o.y, o.z, o.giro);
                if (x > q.minX && x < q.maxX && z > q.minZ && z < q.maxZ) pisa++;
            }
        }
    }
}
comprueba('ningún tramo atraviesa un asiento', pisa === 0, `${pisa}`);
// ni el speeder guardado en la bodega (bodegas.json carga.speeder)
const sp = Bodegas.cargaDe(s).speeder.planta;
let pisaSp = 0;
for (const c of caminos) {
    for (let j = 1; j < c.length; j++) {
        const [a, b] = [c[j - 1], c[j]];
        for (let k = 0; k <= 40; k++) {
            const x = a[0] + (b[0] - a[0]) * k / 40, z = a[1] + (b[1] - a[1]) * k / 40;
            if (x > sp[0] && x < sp[1] && z > sp[2] && z < sp[3]) pisaSp++;
        }
    }
}
comprueba('ni el speeder guardado en el pasillo', pisaSp === 0, `${pisaSp}`);
comprueba('rápido: menos de 2 ms por asiento', ms / plazas.length < 2, `${(ms / plazas.length).toFixed(2)} ms`);
console.log('    camino al banco del fondo:', JSON.stringify(caminos[0]), `${CN.largo(caminos[0]).toFixed(1)} m`);

console.log('--- Encerrar un asiento ---');
const e = nave();
DecoNave.coloca(e, 'ps_butaca', 6.0, S, -3.0, PI);
const a1 = DecoNave.coloca(e, 'nv_baul_viaje', 5.0, S, -2.6, PI / 2);
const a2 = DecoNave.coloca(e, 'nv_baul_viaje', 7.0, S, -2.6, PI / 2);
comprueba('los baúles de los lados se ponen (aún se llega)', a1.ok && a2.ok, `${a1.motivo || 'ok'} ${a2.motivo || 'ok'}`);
const a3 = DecoNave.coloca(e, 'nv_baul_viaje', 6.0, S, -1.55, 0);
comprueba('el que cierra el paso, no', !a3.ok && a3.motivo === 'asiento_sin_camino', a3.motivo || 'se puso');
// Las cajas tambien estorban: una pared de cajas de lado a lado de la bodega de babor (rejilla)
const e2 = nave();
DecoNave.coloca(e2, 'ps_butaca', 6.0, S, -3.0, PI);
const pared = [{ minX: 0.2, maxX: 21, minZ: -2.0, maxZ: -0.8 }];
comprueba('una pared de cajas deja al asiento sin camino', CN.alcanzables(e2).size === 1 && CN.alcanzables(e2, { cajas: pared }).size === 0);
// y la estiba no deja poner la caja que lo cierra (validaCaja: corta_el_paso), con las demas ya puestas
const k = { talla: 'M', kg: 20, categoria: 'normal' };
const enB = [];
const motivos = {};
for (let x = 1.0; x <= 11.0; x += 1.0) {
    const v = Bodegas.validaCaja(e2, enB, Object.assign({}, k, { id: 'c' + x }), x, -1.3, 0, { sinPeso: true });
    motivos[v.ok ? 'ok' : v.motivo] = (motivos[v.ok ? 'ok' : v.motivo] || 0) + 1;
    if (v.ok) enB.push(Object.assign({}, k, { id: 'c' + x, ubicacion: { x: v.x, y: v.y, z: v.z, giro: v.giro } }));
}
const plantas = enB.map((o) => Bodegas.aabb(o.talla, o.ubicacion.x, o.ubicacion.y, o.ubicacion.z, 0));
comprueba('una fila de cajas nunca encierra el asiento', CN.alcanzables(e2, { cajas: plantas }).size === 1, JSON.stringify(motivos));

console.log('');
console.log(fallos ? `${fallos} FALLOS` : 'TODO CORRECTO');
process.exit(fallos ? 1 : 0);
