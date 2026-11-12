/**
 * PROSPECCION CON EL SPEEDER (prospeccion.js), sin el juego.
 *
 *     node tests/prospeccion.js
 */
const P = require('../prospeccion');
const Y = require('../yacimientos');
const Cities = require('../planet_cities');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK  ' : 'MAL '} ${nombre}   ${detalle}`);
}
function azarCon(semilla) {
    let s = semilla >>> 0 || 1;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}
const jita = { id: 'planet_jita_1', name: 'Jita Prime I', radius: 7000, terrainSeed: 3.7, seaLevel: 0.30, planetType: 'terrestrial' };
jita.cities = Cities.generateCities ? Cities.generateCities(jita) : [];
const dir = (o) => [o.nx, o.ny, o.nz];
// Un punto a `m` metros de `d` (por un eje tangente cualquiera).
function aMetros(d, m) {
    const sem = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    const u = [sem[1] * d[2] - sem[2] * d[1], sem[2] * d[0] - sem[0] * d[2], sem[0] * d[1] - sem[1] * d[0]];
    const l = Math.hypot(...u);
    const p = [d[0] + u[0] / l * m / jita.radius, d[1] + u[1] / l * m / jita.radius, d[2] + u[2] / l * m / jita.radius];
    const lp = Math.hypot(...p);
    return p.map((x) => x / lp);
}

console.log('--- Afloramientos');
const y = Y.nace(jita, [], [], azarCon(42), 0, 'tierra');
comprueba('nace un yacimiento de tierra con sus cristales', !!y && Array.isArray(y.afl) && y.afl.length >= 4,
    y ? `${y.name}, ${y.afl.length} cristales` : '');
const distancias = y.afl.map((a) => P.arco(dir(y), dir(a), jita.radius));
comprueba('alrededor, entre 120 y 750 m del centro', distancias.every((d) => d >= P.DIST_MIN - 1 && d <= P.DIST_MAX + 1),
    distancias.map(Math.round).join(', '));
comprueba('en tierra firme', y.afl.every((a) => !!Y.biomaEn(jita, dir(a))));
const otra = JSON.parse(JSON.stringify(y));
delete otra.afl;
P.prepara(jita, otra, (p) => !!Y.biomaEn(jita, p));
comprueba('siempre los mismos para el mismo yacimiento', JSON.stringify(otra.afl) === JSON.stringify(y.afl));
const mar = Y.nace(jita, [], [], azarCon(7), 1, 'mar');
comprueba('los del mar no tienen', !mar || !mar.afl);
comprueba('van al cliente', Y.paraCliente(y).afloramientos.length === y.afl.length);

console.log('--- Recoger');
const ship = { credits: 0, cargoHold: {}, cargoCapacity: 100 };
const a0 = y.afl[0];
comprueba('lejos, no', P.recoge(jita, y, 0, ship, aMetros(dir(a0), 20), 1000).motivo === 'lejos');
const T0 = Date.now();
const r = P.recoge(jita, y, 0, ship, aMetros(dir(a0), 5), T0);
comprueba('a 5 m, si', r.ok && r.n === a0.n && ship.speederCarga[y.oreType] === a0.n, JSON.stringify(r));
comprueba('dos veces, no', P.recoge(jita, y, 0, ship, dir(a0), T0 + 1).motivo === 'ya_tomado');
comprueba('el cliente ya no lo ve', !Y.paraCliente(y).afloramientos.some((a) => a.i === 0));
comprueba('rebrota pasado su plazo', P.rebrota(y, T0 + P.REBROTA_MS) && P.vivo(a0, T0 + P.REBROTA_MS));
ship.speederCarga[y.oreType] = P.CARGA_SPEEDER;
comprueba('con la parrilla llena, no', P.recoge(jita, y, 1, ship, dir(y.afl[1]), 2000).motivo === 'lleno');

console.log('--- Sondeo');
const s1 = P.sondea(jita, y, ship, aMetros(dir(y), 400), 0);
comprueba('fuera de la zona, no', !s1.ok && s1.motivo === 'fuera');
comprueba('deprisa, no', P.sondea(jita, y, ship, dir(y), 20).motivo === 'deprisa');
const s2 = P.sondea(jita, y, ship, aMetros(dir(y), 100), 3);
comprueba('dentro y despacio: paga y deja baliza', s2.ok && s2.nuevo && s2.pago > 0 && ship.credits === s2.pago
    && !!ship.sondeos[y.id], JSON.stringify(s2));
const s3 = P.sondea(jita, y, ship, dir(y), 0);
comprueba('la segunda vez no vuelve a pagar', s3.ok && !s3.nuevo && ship.credits === s2.pago);
P.limpiaSondeos(ship, () => false);
comprueba('las balizas de los agotados se quitan', Object.keys(ship.sondeos).length === 0);

console.log('--- Descarga en la bodega');
const nave = { cargoHold: { Feldespato: 0 }, cargoCapacity: 500, speederCarga: { Corindón: 25, Feldespato: 10 } };
const d = P.descarga(nave);
const metido = Object.values(d.movido).reduce((s, n) => s + n, 0);
comprueba('mete lo que cabe (25 m3 por unidad: 20)', metido === 20, JSON.stringify(d));
comprueba('y lo que no, se queda en la parrilla', d.queda === 35 - metido && P.cargaTotal(nave) === d.queda);

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
