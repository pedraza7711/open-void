/**
 * LAS RUINAS: DONDE ESTAN Y QUE HAY EN ELLAS (19/10/2026)
 *
 *     node server/tests/ruinas.js
 *
 * Cities.generatePOIs pone las tres ruinas de cada planeta en tierra firme, fuera de los polos y a
 * un paseo de la ciudad, sin mover los pueblos (generaPuestos ya no esquiva las ruinas: son ellas
 * las que esquivan a los pueblos). server/ruinas.js las monta con el kit ru_: aqui se comprueba que
 * cada ruina sale distinta, con las piezas de su tipo, del kit, dentro de su radio, sin pisarse y
 * a ras del suelo, y siempre igual para la misma semilla.
 *
 * En el juego de verdad: RUINA=wreck SCRIPT=ruina_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
 */
const M = require('./_mundo');
const Cities = require('../planet_cities');
const Puestos = require('../puestos');
const Ruinas = require('../ruinas');
const Salvamento = require('../salvamento');
const Terrain = require('../planet_terrain');
const KIT = require('../ruinas_kit.json');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}

const PROPIAS = {
    outpost: ['ru_silo_a', 'ru_silo_b', 'ru_silo_c'],
    wreck: ['ru_proa'],
    station_ruin: ['ru_radomo', 'ru_mastil_roto'],
};
const arco = (a, b, R) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2]))) * R;

console.log('--- En los planetas del mundo (G0_0, G-3_-1, G-3_-4)');
const firmas = new Set();
let planetas = 0;
for (const s of ['G0_0', 'G-3_-1', 'G-3_-4']) {
    for (const p of M.planetas(s)) {
        if (Terrain.forma(p.terrainSeed) === 'gas') continue;
        planetas++;
        const pl = Object.assign({}, p, { cities: M.ciudades(p) });
        pl.puestos = Puestos.generaPuestos(pl, pl.cities, Cities.generateDeposits(pl));
        const pois = Ruinas.monta(pl, Cities.generatePOIs(pl, pl.puestos));
        const c = pl.cities[0];
        const enTierra = pois.every((q) => Math.abs(q.ny) <= 0.75 && Salvamento.esTierra(pl, [q.nx, q.ny, q.nz]));
        const dist = pois.map((q) => arco([q.nx, q.ny, q.nz], [c.nx, c.ny, c.nz], pl.radius));
        const lejosPueblos = pois.every((q) => pl.puestos.every((u) => arco([q.nx, q.ny, q.nz], [u.nx, u.ny, u.nz], pl.radius) > (u.plataformaRadio || 80) + 1500));
        comprueba(`${p.id}: las 3 ruinas en tierra, fuera de los polos y lejos de los pueblos`, pois.length === 3 && enTierra && lejosPueblos,
            dist.map((d) => (d / 1000).toFixed(1) + ' km').join(', '));
        for (const q of pois) {
            const pz = q.plano.piezas;
            const nombres = pz.map((x) => x.n);
            const malas = nombres.filter((n) => !KIT.huellas[n]);
            const fuera = pz.filter((x) => Math.hypot(x.x, x.z) > Ruinas.RADIO + 1);
            const suyas = PROPIAS[q.type].some((n) => nombres.includes(n));
            const ajenas = Object.entries(PROPIAS).filter(([t]) => t !== q.type).some(([, l]) => l.some((n) => nombres.includes(n)));
            comprueba(`  ${q.type}: ${pz.length} piezas del kit, las de su tipo, dentro de su radio`,
                pz.length >= 15 && !malas.length && !fuera.length && suyas && !ajenas,
                malas.concat(fuera.map((x) => x.n)).join(' '));
            firmas.add(q.type + ':' + [...new Set(nombres)].sort().join(','));
        }
    }
}
comprueba('cada ruina sale distinta (ninguna repite piezas exactas)', firmas.size === planetas * 3, `${firmas.size} de ${planetas * 3}`);

console.log('--- Siempre igual, a ras del suelo y sin pisarse');
{
    const p = M.PRINCIPAL;
    const pl = Object.assign({}, p, { cities: M.ciudades(p) });
    const a = Ruinas.monta(pl, Cities.generatePOIs(pl));
    const b = Ruinas.monta(Object.assign({}, pl), Cities.generatePOIs(pl));
    comprueba('determinista', JSON.stringify(a) === JSON.stringify(b));
    let peor = 0, choques = 0;
    for (const q of a) {
        const { n, ex, ez } = Ruinas.marco(q);
        const O = n.map((v) => v * q.r0);
        for (const x of q.plano.piezas) {
            let d = [O[0] + ex[0] * x.x + ez[0] * x.z, O[1] + ex[1] * x.x + ez[1] * x.z, O[2] + ex[2] * x.x + ez[2] * x.z];
            const l = Math.hypot(...d);
            d = d.map((v) => v / l);
            const r = Terrain.planetSurfaceRadius(d[0], d[1], d[2], pl.radius, pl.terrainSeed, pl.seaLevel);
            const alto = (d[0] * r - O[0]) * n[0] + (d[1] * r - O[1]) * n[1] + (d[2] * r - O[2]) * n[2];
            // y de la pieza contra el suelo en su centro: nunca por encima (flotaria)
            if (!['ru_losa_a', 'ru_losa_b', 'ru_surco', 'ru_placas'].includes(x.n)) peor = Math.max(peor, x.y - alto);
        }
        const grandes = q.plano.piezas.filter((x) => !['ru_losa_a', 'ru_losa_b', 'ru_surco', 'ru_placas'].includes(x.n))
            .map((x) => ({ x: x.x, z: x.z, r: Math.hypot(...KIT.huellas[x.n]) * 0.5 * (x.s || 1) }));
        for (let i = 0; i < grandes.length; i++) {
            for (let j = i + 1; j < grandes.length; j++) {
                const u = grandes[i], v = grandes[j];
                if (Math.hypot(u.x - v.x, u.z - v.z) < (u.r + v.r) * 0.5) choques++;
            }
        }
    }
    comprueba('ninguna pieza flota sobre el suelo', peor <= 0.01, peor.toFixed(2) + ' m');
    comprueba('las piezas no se meten unas en otras', choques === 0, choques + ' choques');
    const bytes = JSON.stringify(a.map((q) => q.plano)).length;
    comprueba('el plano de las tres pesa poco', bytes < 15000, (bytes / 1024).toFixed(1) + ' KB');
}

console.log('--- Cien planetas de semilla al azar: siempre hay donde ponerlas');
{
    let sinTierra = 0, total = 0;
    for (let i = 0; i < 100; i++) {
        const pl = { id: 'planet_r_' + i, radius: 70000 + (i * 397) % 30000, terrainSeed: 3.7 + i * 11.13, seaLevel: (i % 4) * 0.1, planetType: 'terrestrial' };
        if (Terrain.forma(pl.terrainSeed) === 'gas') continue;
        pl.cities = Cities.generateCities(pl);
        if (!pl.cities.length) continue;
        for (const q of Cities.generatePOIs(pl, [])) {
            total++;
            if (!Salvamento.esTierra(pl, [q.nx, q.ny, q.nz]) || Math.abs(q.ny) > 0.75) sinTierra++;
        }
    }
    comprueba('casi todas en tierra util', sinTierra <= total * 0.05, `${total - sinTierra} de ${total}`);
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
