/**
 * ÁRBITRO DE LOS VIAJES LARGOS DE VIAJEROS (fase 5, docs/pasajeros_fase5.md)
 *
 *     node server/tests/arbitro_viajeros_largos.js
 *
 * Con el módulo de verdad (viajeros.js) y un mundo de mentira: un planeta de 80 km con pueblos, una
 * luna a 180 km (como las del sistema de inicio, 171-195 km) y otro sistema a 1 o 2 saltos.
 *
 * REPARTO: de 2.000 encargos, ~70 % locales, ~22 % a otro planeta y ~8 % a otro sistema; los
 * tranquilos, siempre locales; los largos con reputación mínima y, a otro sistema, licencia.
 *
 * ECONOMÍA, créditos por minuto real con el modelo de tiempos del árbitro de viajeros (90 s de
 * terminal, 30 s de posarse; local con curvatura: 60 s de subir y bajar y el tramo a 5,4 km/s;
 * a otro planeta: 120 s de subir, 150 de bajar y entrar, el tramo a 5,4 km/s; a otro sistema:
 * además, por salto, 6 s de carga, 60 de túnel y 180 de llegar al planeta). Falla si un viaje a otro
 * planeta rinde menos del 90 % o más del 160 % que uno local de 60 km con curvatura; si uno a otro
 * sistema rinde menos que uno a otro planeta o más del doble del local; o si aceptar y abandonar
 * uno largo sale a cuenta.
 *
 * Y lo que cambia en el viaje: el salto cuesta por tipo (el apurado, nada), la aduana apunta su tasa
 * y sale en el recibo, y sin licencia los de otro sistema se quedan retenidos (sin fianza).
 */
const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_arbitro_largos_'));
const V = require('../viajeros');
const Ajustes = require('../ajustes');

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`); };
let semilla = 4242;
const rnd = () => { semilla = (semilla * 1664525 + 1013904223) >>> 0; return semilla / 4294967296; };
Math.random = rnd;

const R = 80000;
function dir(km, az) {
    const a = km * 1000 / R; const b = az * Math.PI / 180;
    return { nx: Math.sin(a) * Math.cos(b), ny: Math.cos(a), nz: Math.sin(a) * Math.sin(b) };
}
const planeta = { id: 'p1', name: 'Planeta', systemId: 'S1', radius: R, x: 0, y: 0, z: 0, maravillas: [] };
const luna = { id: 'l1', name: 'Luna', systemId: 'S1', radius: 40000, x: 180000, y: 0, z: 0, maravillas: [] };
const lejano = { id: 'q1', name: 'Lejano', systemId: 'S2', radius: R, x: 0, y: 0, z: 0, maravillas: [] };
const pueblo = (id, km, az, pl) => ({ puesto: Object.assign({ id, nombre: 'Pueblo ' + id, empresaId: '' }, dir(km, az)), planeta: pl });
const mundo = {
    puestos: [pueblo('A', 0, 0, planeta), pueblo('B', 60, 0, planeta), pueblo('C', 45, 120, planeta), pueblo('D', 90, 250, planeta),
        pueblo('L1', 0, 0, luna), pueblo('L2', 30, 90, luna), pueblo('X1', 0, 0, lejano)],
    saltos: (a, b) => (a === b ? 0 : 1),
};
const piloto = (extra = {}) => Object.assign({ token: 'tok', name: 'P', credits: 1e6, reputacion: undefined }, extra);

console.log('--- El reparto ---');
const cuenta = { local: 0, interplanetario: 0, intersistema: 0 };
let tranquilasLejos = 0, sinRep = 0, sinLic = 0;
const ejemplos = {};
for (let k = 0; k < 2000; k++) {
    V._reinicia();
    const tranquila = k % 5 === 0;
    const o = V._nuevaOferta(mundo, mundo.puestos[0], rnd, 5e6 + k * 1e6, tranquila);
    if (!o) continue;
    cuenta[o.alcance]++;
    if (tranquila && o.alcance !== 'local') tranquilasLejos++;
    if (o.alcance !== 'local' && !(o.repMin > 0)) sinRep++;
    if (o.alcance === 'intersistema' && o.licencia !== 'pasaje') sinLic++;
    if (!tranquila) ejemplos[o.alcance] = o;
}
const tot = cuenta.local + cuenta.interplanetario + cuenta.intersistema;
const pct = (x) => Math.round(cuenta[x] / tot * 100);
console.log(`    ${pct('local')} % locales, ${pct('interplanetario')} % a otro planeta, ${pct('intersistema')} % a otro sistema`);
comprueba('a otro planeta, ~22 % (de los que no son tranquilos)', Math.abs(cuenta.interplanetario / (tot * 0.8) - 0.22) < 0.04);
comprueba('a otro sistema, ~8 %', Math.abs(cuenta.intersistema / (tot * 0.8) - 0.08) < 0.03);
comprueba('los tranquilos, siempre locales', tranquilasLejos === 0, `${tranquilasLejos}`);
comprueba('los largos piden reputación, y a otro sistema la licencia de pasaje', sinRep === 0 && sinLic === 0);

console.log('--- Créditos por minuto ---');
const vel = 5400;
const local = { pago: V.pagoDe(60), t: 90 + 60 + 60000 / vel + 30 };
const ip = ejemplos.interplanetario;
const is = ejemplos.intersistema;
const pagoDe = (o) => o.viajeros.find((v) => v.tipo !== 'tolerante').pago;
const tIp = 90 + 120 + ip.km * 1000 / vel + 150 + 30;
const tIs = 90 + 120 + is.saltos * (6 + 60 + 180) + 150 + 30;
const crm = (pago, t) => pago / t * 60;
const cLocal = crm(local.pago, local.t), cIp = crm(pagoDe(ip), tIp), cIs = crm(pagoDe(is), tIs);
console.log(`    local 60 km: ${local.pago} cr en ${Math.round(local.t)} s = ${Math.round(cLocal)} cr/min por viajero`);
console.log(`    a la luna (${ip.km} km): ${pagoDe(ip)} cr en ${Math.round(tIp)} s = ${Math.round(cIp)} cr/min`);
console.log(`    a otro sistema (${is.saltos} salto): ${pagoDe(is)} cr en ${Math.round(tIs)} s = ${Math.round(cIs)} cr/min`);
comprueba('a otro planeta rinde como un local (90-160 %)', cIp >= cLocal * 0.9 && cIp <= cLocal * 1.6, `${Math.round(cIp / cLocal * 100)} %`);
comprueba('a otro sistema rinde más que a otro planeta, sin pasar del doble del local', cIs >= cIp && cIs <= cLocal * 2, `${Math.round(cIs / cLocal * 100)} %`);
comprueba('el plazo de los largos da para el viaje con margen', ip.plazoS > tIp * 1.5 && is.plazoS > tIs * 1.5, `${ip.plazoS} s, ${is.plazoS} s`);

console.log('--- Aceptar ---');
V._reinicia();
V._ponOferta('A', JSON.parse(JSON.stringify(is)));
let p = piloto();
let r = V.acepta(is.id, p, { plazas: 8 });
comprueba('a otro sistema sin licencia, no', !r.ok && r.motivo === 'sin_licencia', r.motivo);
p = piloto({ licencias: ['pasaje'] });
r = V.acepta(is.id, p, { plazas: 8 });
comprueba('sin reputación con la empresa, tampoco', !r.ok && r.motivo === 'sin_reputacion', r.motivo);
p.reputacion = { general: 50, empresas: { '': 50 } };
const credAntes = p.credits;
r = V.acepta(is.id, p, { plazas: 8 });
comprueba('con licencia y reputación, sí', r.ok, r.motivo || '');
const perdido = credAntes - p.credits;
V.abandona(is.id, p);
comprueba('aceptar y abandonar uno largo no sale a cuenta', p.credits < credAntes, `pierde ${perdido} cr`);

console.log('--- El salto y la aduana ---');
V._reinicia();
const o2 = JSON.parse(JSON.stringify(is));
o2.viajeros = ['miedoso', 'turista', 'apurado', 'tolerante'].map((t, i) => Object.assign({}, o2.viajeros[0], { tipo: t, nombre: 'V' + i }));
V._ponOferta('A', o2);
p = piloto({ licencias: ['pasaje'], reputacion: { general: 50, empresas: { '': 50 } } });
V.acepta(o2.id, p, { plazas: 8 });
V.embarca('tok', 'A');
const c = V.activo(o2.id);
const ev = V.salto('tok');
const [mie, tur, apu, tol] = c.viajeros;
comprueba('el salto: al miedoso le cuesta mucho, al apurado nada', mie.confort < tol.confort && tol.confort <= tur.confort && apu.confort === 100,
    `miedoso ${mie.confort}, turista ${tur.confort}, apurado ${apu.confort}, tranquilo ${tol.confort}`);
comprueba('y alguien lo dice', ev.some((e) => e.tipo === 'salto' && e.texto));
let a = V.aduanaPasaje('tok', p, true);
comprueba('la aduana apunta su tasa por viajero', a.n === 4 && c.aduana === 4 * Ajustes.valor('viajeros_aduana_tasa'), `${a.tasa} cr`);
const liq = V.desembarca('tok', 'X1', p, Date.now()).liquidados[0];
comprueba('y sale en el recibo', liq && liq.recibo.lineas.some((l) => l.concepto === 'Aduana de pasaje' && l.importe === -c.aduana));
V._reinicia();
const o3 = JSON.parse(JSON.stringify(is));
V._ponOferta('A', o3);
V.acepta(o3.id, p, { plazas: 8 });
V.embarca('tok', 'A');
a = V.aduanaPasaje('tok', p, false);
comprueba('sin licencia, los de otro sistema se quedan retenidos y se pierde la fianza', a.retenidos.length === 1
    && a.retenidos[0].recibo.motivo === 'retenido' && a.retenidos[0].recibo.lineas.some((l) => l.fianza < 0));

console.log('');
console.log(fallos ? `${fallos} FALLOS` : 'TODO CORRECTO');
process.exit(fallos ? 1 : 0);
