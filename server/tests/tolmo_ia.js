'use strict';
// La IA del tolmo (server/tolmo_ia.js), sin servidor: una cueva de verdad y jugadores de mentira.
//     node server/tests/tolmo_ia.js
// Duerme, se despierta al acercarse alguien o con un tiro, brama y remata con el puñetazo, da
// zarpazos de cerca, lanza piedras que caen donde va a estar el blanco, se tambalea, brama a media
// vida, muere, no sale de la guarida y, solo, vuelve al nido a dormir.

process.env.NAVES_DATA = require('path').join(require('os').tmpdir(), 'naves_tolmo_' + process.pid);
const Cuevas = require('../cuevas');
const IA = require('../tolmo_ia');
const Terrain = require('../planet_terrain');
const Mundo = require('./_mundo.js');

let fallos = 0;
const ok = (txt, c) => { if (!c) fallos++; console.log((c ? 'OK ' : 'MAL ') + txt); };

const pl = Mundo.planetas().find((p) => Terrain.forma(p.terrainSeed || 0) !== 'gas');
const cv = Cuevas.genera(Object.assign(pl, { cities: Mundo.ciudades(pl) }))[0];
const g = cv.guarida;
ok('hay cueva con guarida', !!cv && !!g.tolmo);
const DT = 0.1;
let ahora = 1e9;

function corre(inst, segundos, jugadores, cada = null) {
    const todos = [];
    for (let k = 0; k < segundos / DT; k++) {
        ahora += DT * 1000;
        if (cada) cada(k);
        const r = IA.tick(inst, jugadores(), DT, ahora);
        todos.push(...r.sucesos);
    }
    return todos;
}
const jug = (x, z, extra = {}) => Object.assign({ id: 'p1', x, y: g.centro.y, z, enGuarida: true }, extra);

// --- dormido y despertar
let t = IA.crea(cv);
ok('empieza dormido', t.estado === 'dormido' && t.anim === 'dormido');
corre(t, 3, () => [jug(g.tolmo.x + 30, g.tolmo.z)]);
ok('lejos (30 m) sigue dormido', t.estado === 'dormido');
corre(t, 0.5, () => [jug(g.tolmo.x + 10, g.tolmo.z)]);
ok('a 10 m se despierta', t.estado === 'despierta' && t.anim === 'despertar');
let s = corre(t, IA.dura('despertar') + IA.dura('bramido') + 0.5, () => [jug(g.tolmo.x + 5, g.tolmo.z)]);
ok('al despertar brama y da el puñetazo al suelo', s.some((x) => x.que === 'puno'));
ok('el puñetazo daña al que está cerca', s.some((x) => x.que === 'dano' && x.dano > 0));

// --- tiro despierta
t = IA.crea(cv);
IA.ruido(t, ahora);
ok('un tiro en la guarida lo despierta', t.estado === 'despierta');

// --- zarpazo de cerca
t = IA.crea(cv);
t.estado = 'alerta'; t.bramoMitad = true;
s = corre(t, 4, () => [jug(t.x + Math.sin(t.yaw) * 5, t.z + Math.cos(t.yaw) * 5)]);
ok('de cerca da zarpazos', s.some((x) => x.que === 'zarpazo'));
ok('el zarpazo daña', s.some((x) => x.que === 'dano' && x.dano >= 50));

// --- lanzar a media distancia: la piedra cae donde está el blanco
t = IA.crea(cv);
t.estado = 'alerta'; t.bramoMitad = true;
const lejos = Math.min(22, g.radio * 1.6);
const pj = { x: t.x + Math.sin(t.yaw) * lejos, z: t.z + Math.cos(t.yaw) * lejos };
s = corre(t, 7, () => [jug(pj.x, pj.z)]);
const piedra = s.find((x) => x.que === 'piedra');
ok(`a ${lejos.toFixed(0)} m lanza una piedra`, !!piedra);
const imp = s.find((x) => x.que === 'impacto');
ok('la piedra llega', !!imp);
if (imp) {
    const d = Math.hypot(imp.p.x - pj.x, imp.p.z - pj.z);
    ok(`cae a ${d.toFixed(2)} m del blanco (< 2,5)`, d < 2.5);
    ok('le da', s.some((x) => x.que === 'dano' && x.id === 'p1'));
}
// el que corre: apunta adonde va a estar
t = IA.crea(cv);
t.estado = 'alerta'; t.bramoMitad = true;
let px = t.x + Math.sin(t.yaw) * lejos, pz = t.z + Math.cos(t.yaw) * lejos;
const vx = Math.cos(t.yaw) * 4, vz = -Math.sin(t.yaw) * 4;    // de lado, a 4 m/s
let imp2 = null, dImp = Infinity;
for (let k = 0; k < 70 && !imp2; k++) {
    ahora += DT * 1000;
    px += vx * DT; pz += vz * DT;
    const r = IA.tick(t, [jug(px, pz, { vx, vz })], DT, ahora);
    imp2 = r.sucesos.find((x) => x.que === 'impacto') || null;
    if (imp2) dImp = Math.hypot(imp2.p.x - px, imp2.p.z - pz);
}
ok(`a uno que corre de lado a 4 m/s también le cae cerca (${dImp.toFixed(2)} m; apunta delante)`, !!imp2 && dImp < 3.0);

// --- disparos: cápsulas, cabeza, tambaleo, media vida, muerte
t = IA.crea(cv);
t.estado = 'alerta'; t.anim = 'reposo';
const o = { x: t.x + Math.sin(t.yaw) * 20, y: t.y + 3.5, z: t.z + Math.cos(t.yaw) * 20 };
const d = { x: -Math.sin(t.yaw), y: 0, z: -Math.cos(t.yaw) };
ok('un tiro de frente al pecho le da', !!IA.impacto(t, o, d, 50));
ok('uno que pasa por encima no', !IA.impacto(t, { ...o, y: t.y + 14 }, d, 50));
const oc = { x: t.x + Math.sin(t.yaw) * 20, y: t.y + 6.1, z: t.z + Math.cos(t.yaw) * 20 };
const imc = IA.impacto(t, oc, d, 50);
ok('a la altura de la cabeza, cabeza', !!imc && imc.cabeza);
IA.dana(t, 460, ahora);
ok('con 450 de daño se tambalea', t.estado === 'herido' && t.anim === 'golpe');
t.estado = 'alerta';
IA.dana(t, t.max * 0.5, ahora);
corre(t, IA.dura('golpe') + 0.3, () => [jug(t.x + 20, t.z)]);
ok('a media vida, tras tambalearse, brama', t.estado === 'brama');
const r = IA.dana(t, 1e6, ahora);
ok('muere', r.muerto && t.estado === 'muerto' && t.anim === 'muerte');
ok('muerto no le dan', !IA.impacto(t, o, d, 50));

// --- no sale de la guarida
t = IA.crea(cv);
t.estado = 'alerta'; t.bramoMitad = true; t.listoLanza = Infinity;
const fuera = { x: g.centro.x + 200, z: g.centro.z };
corre(t, 30, () => [jug(fuera.x, fuera.z)]);
const dc = Math.hypot(t.x - g.centro.x, t.z - g.centro.z);
ok(`persiguiendo a uno de lejos no sale de la guarida (${dc.toFixed(1)} m del centro, radio ${g.radio.toFixed(1)})`, dc <= g.radio + 0.01);

// --- solo vuelve al nido y se duerme
s = corre(t, 60, () => []);
ok('solo vuelve al nido y se duerme', t.estado === 'dormido' && Math.hypot(t.x - g.tolmo.x, t.z - g.tolmo.z) < 1.5);

// --- el tiro parabólico llega
const v = IA.tiro({ x: 0, y: 7, z: 0 }, { x: 25, y: 1, z: 0 }, 26);
let q = { x: 0, y: 7, z: 0 }, w = { ...v };
for (let k = 0; k < 400 && !(q.y < 1 && w.y < 0); k++) { w.y -= 9.8 * 0.01; q.x += w.x * 0.01; q.y += w.y * 0.01; q.z += w.z * 0.01; }
ok(`el tiro de 25 m cae a ${Math.abs(q.x - 25).toFixed(2)} m`, Math.abs(q.x - 25) < 0.6);

console.log(`FIN tolmo_ia: ${fallos} fallos`);
process.exit(fallos ? 1 : 0);
