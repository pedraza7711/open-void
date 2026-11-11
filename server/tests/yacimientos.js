// YACIMIENTOS AL AZAR, CON FONDO Y QUE SE REPONEN (server/yacimientos.js)
//
//     node server/tests/yacimientos.js
//
// En los cinco planetas del juego:
//   - nacen cuatro, en tierra firme en todo su disco, con el mineral del bioma
//     donde caen, y lejos de ciudades, puestos, ruinas y entre si;
//   - dos arranques distintos los ponen en sitios distintos (son al azar);
//   - minar gasta; a cero desaparece y queda un reemplazo en espera;
//   - el reemplazo no nace antes de tiempo ni cerca de un piloto;
//   - lo guardado se vuelve a cargar igual (un reinicio no los mueve).
const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_yac_'));
const Yac = require('../yacimientos');
const Ciudades = require('../planet_cities');
const Puestos = require('../puestos');
const Mar = require('../mar');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}

// Azar repetible para que un fallo se pueda reproducir.
function azarCon(semilla) {
    let s = semilla >>> 0;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}

const BASE = [
    { id: 'planet_jita_1', name: 'Jita Prime I', radius: 7000, terrainSeed: 3.7, seaLevel: 0.30, planetType: 'terrestrial' },
    { id: 'planet_jita_2', name: 'Kaisu', radius: 7000, terrainSeed: 1005.4, seaLevel: 0.0, planetType: 'canyon' },
    { id: 'planet_aura_1', name: 'Aura IV', radius: 7000, terrainSeed: 11.9, seaLevel: 0.14, planetType: 'volcanic' },
    { id: 'planet_amamake_1', name: 'Amamake II', radius: 7000, terrainSeed: 7.2, seaLevel: 0.10, planetType: 'volcanic' },
    { id: 'planet_rens_1', name: 'Rens VI', radius: 7000, terrainSeed: 19.4, seaLevel: 0.35, planetType: 'terrestrial' },
];
function monta(p) {
    const pl = Object.assign({ systemId: 'Jita', houses: [] }, p);
    pl.cities = Ciudades.generateCities(pl);
    pl.pois = Ciudades.generatePOIs(pl);
    pl.puestos = Puestos.generaPuestos(pl, pl.cities, Ciudades.generateDeposits(pl), pl.pois);
    return pl;
}
const dir = (o) => [o.nx, o.ny, o.nz];

Yac.carga();
const planetas = BASE.map(monta);
for (const pl of planetas) {
    console.log('--- ' + pl.name);
    pl.deposits = Yac.prepara(pl, azarCon(pl.terrainSeed * 1000 + 1));
    const tierra = pl.deposits.filter((y) => !y.marino);
    const marinos = pl.deposits.filter((y) => y.marino);
    comprueba('nacen ' + Yac.POR_PLANETA + ' en tierra', tierra.length === Yac.POR_PLANETA, tierra.length + '');
    const conMar = Mar.tieneMar(pl);
    comprueba(conMar ? 'y ' + Yac.POR_PLANETA_MAR + ' en el mar' : 'y ninguno en el mar (no tiene agua)',
        marinos.length === (conMar ? Yac.POR_PLANETA_MAR : 0), marinos.length + '');
    const r = pl.radius;
    for (const y of marinos) {
        comprueba(`${y.name}: agua en todo su disco`, Mar.discoEnMar(pl, dir(y), Yac.RADIO * 0.9));
        const tipo = Yac.tipoPorProfundidad(Mar.fondoRelativo(pl, dir(y)));
        comprueba(`${y.name}: la mena cuadra con el fondo`, tipo.ore === y.oreType, `${y.profundidad} m / ${y.oreType}`);
        const ciudad = Math.min(...pl.cities.map((c) => Yac.arco(dir(y), dir(c), r) - c.cityRadius));
        comprueba(`${y.name}: fuera del casco de toda ciudad`, ciudad > Yac.RADIO, Math.round(ciudad) + ' m al borde');
        comprueba(`${y.name}: la mineria lo encuentra en su centro`,
            Ciudades.depositAtDirection(pl.deposits, y.nx, y.ny, y.nz, r) === y);
    }
    for (const y of tierra) {
        const b = Yac.biomaEn(pl, dir(y));
        comprueba(`${y.name}: en tierra y con el mineral de su bioma`, b !== null && y.biome.toLowerCase().startsWith(
            { glacial: 'glacial', montanoso: 'montañoso', volcanico: 'volcánico', desertico: 'desértico' }[b]), `${b} / ${y.oreType}`);
        comprueba(`${y.name}: cantidad y riqueza en su rango`, y.restante === y.cantidad
            && y.cantidad >= Yac.CANTIDAD_MIN && y.cantidad <= Yac.CANTIDAD_MAX && y.richness >= 1.6 && y.richness <= 2.5);
        const ciudad = Math.min(...pl.cities.map((c) => Yac.arco(dir(y), dir(c), r) - c.cityRadius));
        comprueba(`${y.name}: fuera del casco de toda ciudad`, ciudad > Yac.RADIO, Math.round(ciudad) + ' m al borde');
        const puesto = Math.min(...pl.puestos.map((p) => Yac.arco(dir(y), dir(p), r)));
        comprueba(`${y.name}: lejos de los puestos`, puesto > Yac.RADIO + 100, Math.round(puesto) + ' m');
        const otro = Math.min(...pl.deposits.filter((o) => o !== y).map((o) => Yac.arco(dir(y), dir(o), r)));
        comprueba(`${y.name}: separado de los otros`, otro >= Yac.ENTRE_YACIMIENTOS, Math.round(otro) + ' m');
        comprueba(`${y.name}: la mineria lo encuentra en su centro`,
            Ciudades.depositAtDirection(pl.deposits, y.nx, y.ny, y.nz, r) === y);
    }
}

console.log('--- Son al azar');
{
    const a = Yac.nace(planetas[0], [], [], azarCon(1), 0);
    const b = Yac.nace(planetas[0], [], [], azarCon(2), 0);
    comprueba('dos azares distintos, dos sitios distintos', a && b && Yac.arco(dir(a), dir(b), 7000) > 100);
}

console.log('--- Se agotan y se reponen');
{
    const pl = planetas[0];
    const y = pl.deposits.find((o) => !o.marino);
    const total = pl.deposits.length;
    const t0 = 1000000;
    comprueba('minar gasta', Yac.gasta(pl, y, 5, t0) === false && y.restante === y.cantidad - 5);
    comprueba('a cero se agota', Yac.gasta(pl, y, 9999, t0) === true && y.restante === 0);
    comprueba('y ya no esta en el planeta', !pl.deposits.includes(y) && pl.deposits.length === total - 1);
    comprueba('prepara no lo rellena mientras espera su turno',
        Yac.prepara(pl, azarCon(5)).length === total - 1);
    comprueba('no nace antes de tiempo',
        Yac.repone([pl], () => [], t0 + Yac.REPOSICION_MS - 1, azarCon(3)).length === 0);
    // Un piloto en cada yacimiento vivo y en un monton de sitios: el nuevo
    // tiene que nacer lejos de todos ellos.
    const pilotos = pl.deposits.map(dir);
    const az = azarCon(77);
    for (let i = 0; i < 12; i++) {
        const z = az() * 2 - 1, t = az() * Math.PI * 2, s = Math.sqrt(1 - z * z);
        pilotos.push([s * Math.cos(t), z, s * Math.sin(t)]);
    }
    const cambio = Yac.repone([pl], () => pilotos, t0 + Yac.REPOSICION_MS, azarCon(4));
    comprueba('a su tiempo nace otro', cambio.length === 1 && pl.deposits.length === total);
    const nuevo = pl.deposits[pl.deposits.length - 1];
    comprueba('y en tierra, como el que se agoto', !nuevo.marino);
    const cerca = Math.min(...pilotos.map((p) => Yac.arco(dir(nuevo), p, 7000)));
    comprueba('lejos de todo piloto', cerca >= Yac.LEJOS_DE_PILOTOS, Math.round(cerca) + ' m');
    comprueba('con un id nuevo', nuevo.id !== y.id, nuevo.id);
}

console.log('--- Un marino agotado se repone en el mar');
{
    const pl = planetas[0];
    const y = pl.deposits.find((o) => o.marino);
    const t0 = 2000000;
    comprueba('se agota', Yac.gasta(pl, y, 9999, t0) === true);
    Yac.repone([pl], () => [], t0 + Yac.REPOSICION_MS, azarCon(8));
    const nuevo = pl.deposits[pl.deposits.length - 1];
    comprueba('y el que nace es marino', nuevo && nuevo.marino && Mar.esMar(pl, dir(nuevo)), nuevo && nuevo.id);
}

console.log('--- Un archivo de antes (pendientes sin medio) sigue cargando');
{
    comprueba('una pendiente sin medio cuenta como de tierra', Yac.medioDe({ cuando: 1 }) === 'tierra');
}

console.log('--- Un reinicio no los mueve');
{
    Yac.guarda(true);
    const antes = JSON.stringify(planetas.map((p) => p.deposits));
    Yac.carga();
    const despues = JSON.stringify(BASE.map(monta).map((p) => Yac.prepara(p, azarCon(999))));
    comprueba('se cargan los mismos, con lo que les quedaba', antes === despues);
}

fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true });
console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
