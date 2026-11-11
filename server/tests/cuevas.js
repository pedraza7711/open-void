'use strict';
// Las cuevas de los planetas (server/cuevas.js): sin servidor, con el mundo de _mundo.js.
//     node server/tests/cuevas.js
// Que salgan 2-3 por planeta con suelo, en ladera, separadas y lejos de todo; que el interior no se
// cruce consigo mismo y quede bajo tierra; que los marcos vayan y vuelvan; que sea determinista; que
// el estado se reponga y que el cofre dé botín.

process.env.NAVES_DATA = require('path').join(require('os').tmpdir(), 'naves_cuevas_' + process.pid);
const Cuevas = require('../cuevas');
const Terrain = require('../planet_terrain');
const KIT = require('../cuevas_kit.json');
const Mundo = require('./_mundo.js');

let fallos = 0;
const ok = (txt, c) => { if (!c) fallos++; console.log((c ? 'OK ' : 'MAL ') + txt); };

// Los del sistema de inicio y los de uno vecino que tienen suelo, con su ciudad (que se esquiva).
const planetas = Mundo.planetas().concat(Mundo.planetas(Mundo.otroSistema()))
    .filter((p) => Terrain.forma(p.terrainSeed || 0) !== 'gas')
    .map((p) => Object.assign(p, { cities: Mundo.ciudades(p) }));
if (!planetas.length) {
    console.log('MAL _mundo.js no da planetas con suelo');
    process.exit(1);
}
let total = 0;
for (const pl of planetas) {
    const t0 = Date.now();
    const cs = Cuevas.genera(pl);
    const ms = Date.now() - t0;
    total += cs.length;
    console.log(`  ${pl.id} (R ${Math.round(pl.radius / 1000)} km): ${cs.length} cuevas en ${ms} ms`);
    ok(`${pl.id}: 2 o 3 cuevas (${cs.length})`, cs.length >= 2 && cs.length <= 3);
    ok(`${pl.id}: se generan en menos de 3 s`, ms < 3000);
    const otra = Cuevas.genera(pl);
    ok(`${pl.id}: determinista`, JSON.stringify(otra) === JSON.stringify(cs));
    for (let i = 0; i < cs.length; i++) {
        const c = cs[i];
        for (let j = i + 1; j < cs.length; j++) {
            const d = Math.acos(Math.min(1, c.nx * cs[j].nx + c.ny * cs[j].ny + c.nz * cs[j].nz)) * pl.radius;
            ok(`${c.id}: a ${Math.round(d)} m de ${cs[j].id} (> 9 km)`, d > 8999);
        }
        ok(`${c.id}: en ladera (${c.pendiente})`, c.pendiente >= 0.45 && c.pendiente <= 1.1);
        ok(`${c.id}: lleva boca, plano y guarida`, !!KIT.salidas && c.plano.piezas.length >= 5 && !!c.guarida.tolmo && !!c.guarida.cofre);
        ok(`${c.id}: acaba en la guarida`, c.plano.piezas[c.plano.piezas.length - 1].n === 'cu_guarida');
        ok(`${c.id}: hondura ${c.prof} m`, c.prof >= 60 && c.prof < 400);
        // marcos de ida y vuelta
        const w = Cuevas.aPlaneta(c, 3, 1, -7);
        const l = Cuevas.aLocal(c, w.x, w.y, w.z);
        ok(`${c.id}: el marco del interior va y vuelve`, Math.hypot(l.x - 3, l.y - 1, l.z + 7) < 1e-3);
        const wb = Cuevas.aPlaneta(c, 0, 0, 0, false);
        const r = Math.hypot(wb.x, wb.y, wb.z);
        ok(`${c.id}: la boca está en el suelo (${(r - c.r0).toFixed(3)} m; normales con 6 decimales: ~7 cm a 70 km)`, Math.abs(r - c.r0) < 0.1);
        // el interior, bajo tierra: el techo de la guarida por debajo del terreno
        const g = c.guarida.centro;
        const wg = Cuevas.aPlaneta(c, g.x, g.y + 20, g.z);
        const dg = [wg.x, wg.y, wg.z].map((v) => v / Math.hypot(wg.x, wg.y, wg.z));
        const suelo = Terrain.planetSurfaceRadius(dg[0], dg[1], dg[2], pl.radius, pl.terrainSeed || 0, pl.seaLevel || 0);
        ok(`${c.id}: el techo de la guarida queda ${Math.round(suelo - Math.hypot(wg.x, wg.y, wg.z))} m bajo tierra`,
            suelo - Math.hypot(wg.x, wg.y, wg.z) > 10);
        ok(`${c.id}: la entrada y la guarida están dentro`, Cuevas.dentro(c, Cuevas.entrada(c)) && Cuevas.dentro(c, c.guarida.tolmo));
        ok(`${c.id}: el tolmo está en la guarida`, Cuevas.enGuarida(c, c.guarida.tolmo) && !Cuevas.enGuarida(c, Cuevas.entrada(c)));
        ok(`${c.id}: lleva su rebaja del terreno`, !!c.rebaja && c.rebaja.deckRadius < c.r0);
    }
}
ok(`hay cuevas (${total})`, total > 0);

// estado y botín
const una = Cuevas.genera(planetas[0])[0];
const e = Cuevas.de(una.id);
ok('al empezar, tolmo vivo y cofre cerrado', !e.tolmoMuertoEn && !e.cofreAbiertoEn);
Cuevas.marcaTolmoMuerto(una.id, 1000);
Cuevas.marcaCofre(una.id, 'Banco', 1000);
ok('no se repone antes de tiempo', !Cuevas.repone(una.id, 1000 + 3600000) && Cuevas.de(una.id).tolmoMuertoEn === 1000);
ok('se repone a las 6 h', Cuevas.repone(una.id, 1000 + 6 * 3600000 + 1) && !Cuevas.de(una.id).tolmoMuertoEn && !Cuevas.de(una.id).cofreAbiertoEn);
const b = Cuevas.botinCofre(una, 0);
ok(`el cofre trae de 4 a 6 cosas (${b.map((x) => x.n + ' ' + x.id).join(', ')})`, b.length >= 4 && b.length <= 6);
ok('el botín es el mismo para la misma vez', JSON.stringify(Cuevas.botinCofre(una, 0)) === JSON.stringify(b));

console.log(`FIN cuevas: ${fallos} fallos`);
process.exit(fallos ? 1 : 0);
