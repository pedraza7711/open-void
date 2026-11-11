// LOS CARDUMENES (server/cardumenes.js y peces.js)
//
//     node server/tests/cardumenes.js
//
//   - nacen POR_PLANETA en los planetas con agua y ninguno en los demas;
//   - en mar abierto, separados, y con una especie que vive en ese sitio;
//   - nadando diez minutos ninguno pisa tierra, y se mueven de verdad;
//   - pescando se gastan; agotado, se repone pasado el plazo y lejos de los pilotos.
const Cities = require('../planet_cities');
const Mar = require('../mar');
const Peces = require('../peces');
const Car = require('../cardumenes');
const Economy = require('../economy');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle !== '' ? '   ' + detalle : ''}`);
}
function azarCon(semilla) {
    let s = semilla >>> 0;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}
const dir = (o) => [o.nx, o.ny, o.nz];

const BASE = [
    { id: 'planet_jita_1', name: 'Jita Prime I', radius: 7000, terrainSeed: 3.7, seaLevel: 0.30, planetType: 'terrestrial' },
    { id: 'planet_jita_2', name: 'Kaisu', radius: 7000, terrainSeed: 1005.4, seaLevel: 0.0, planetType: 'canyon' },
    { id: 'planet_aura_1', name: 'Aura IV', radius: 7000, terrainSeed: 11.9, seaLevel: 0.14, planetType: 'volcanic' },
    { id: 'planet_rens_1', name: 'Rens VI', radius: 7000, terrainSeed: 19.4, seaLevel: 0.35, planetType: 'terrestrial' },
];

console.log('--- Los peces se venden y no se refinan');
for (const n of Peces.NOMBRES) {
    comprueba(`${n}: tiene precio`, Economy.ORE_BASE_PRICE[n] > 0, Economy.ORE_BASE_PRICE[n]);
    comprueba(`${n}: no se refina`, !Economy.REFINABLES.includes(n));
    comprueba(`${n}: no sale de la roca`, !Economy.ROCA.includes(n));
}

const especies = new Set();
for (const p of BASE) {
    const pl = Object.assign({}, p);
    pl.cities = Cities.generateCities(pl);
    console.log('--- ' + pl.name);
    const bancos = Car.prepara(pl, azarCon(pl.terrainSeed * 100 + 3));
    const cuota = Mar.tieneMar(pl) ? Car.POR_PLANETA : 0;
    comprueba(`nacen ${cuota}`, bancos.length === cuota, bancos.length);
    if (!cuota) continue;
    for (const b of bancos) {
        especies.add(b.especie);
        comprueba(`${b.id}: en mar abierto`, Mar.discoEnMar(pl, dir(b), Car.RADIO));
        comprueba(`${b.id}: la especie vive ahi`, Peces.posibles(Mar.fondoRelativo(pl, dir(b)), Math.abs(b.ny)).includes(b.especie),
            `${b.especie}, fondo ${Mar.fondoRelativo(pl, dir(b)).toFixed(2)}, lat ${Math.abs(b.ny).toFixed(2)}`);
        const otro = Math.min(...bancos.filter((o) => o !== b).map((o) => Car.arco(dir(b), dir(o), pl.radius)));
        comprueba(`${b.id}: separado de los otros`, otro >= Car.ENTRE_BANCOS, Math.round(otro) + ' m');
    }
    // Diez minutos nadando, a pasos de un segundo.
    const antes = bancos.map(dir);
    let enTierra = 0;
    const az = azarCon(9);
    for (let t = 0; t < 600; t++) {
        Car.mueve(pl, 1.0, az);
        for (const b of bancos) if (!Mar.esMar(pl, dir(b))) enTierra++;
    }
    comprueba('diez minutos nadando sin pisar tierra', enTierra === 0, enTierra + ' pasos en tierra');
    const movido = Math.min(...bancos.map((b, i) => Car.arco(dir(b), antes[i], pl.radius)));
    comprueba('y todos se han movido', movido > 100, Math.round(movido) + ' m el que menos');
    comprueba('el rumbo sigue tangente', bancos.every((b) => Math.abs(b.hx * b.nx + b.hy * b.ny + b.hz * b.nz) < 1e-6));
    const b0 = bancos[0];
    comprueba('se le encuentra en su centro', Car.bancoEn(pl, dir(b0)) === b0);
}
comprueba('salen al menos tres especies entre Jita y Rens', especies.size >= 3, [...especies].join(', '));

console.log('--- Se agotan y se reponen');
{
    const pl = Object.assign({}, BASE[0]);
    pl.cities = Cities.generateCities(pl);
    const bancos = Car.prepara(pl);
    const b = bancos[0];
    const t0 = 1000000;
    comprueba('pescar gasta', Car.pesca(pl, b, 3, t0) === false && b.restante === b.cantidad - 3);
    comprueba('a cero se agota y desaparece', Car.pesca(pl, b, 9999, t0) === true && !Car.bancosDe(pl).includes(b));
    comprueba('no nace antes de tiempo', Car.repone([pl], () => [], t0 + Car.REPOSICION_MS - 1).length === 0);
    const pilotos = Car.bancosDe(pl).map(dir);
    comprueba('a su tiempo nace otro', Car.repone([pl], () => pilotos, t0 + Car.REPOSICION_MS).length === 1
        && Car.bancosDe(pl).length === Car.POR_PLANETA);
    const nuevo = Car.bancosDe(pl)[Car.bancosDe(pl).length - 1];
    const cerca = Math.min(...pilotos.map((p) => Car.arco(dir(nuevo), p, pl.radius)));
    comprueba('lejos de todo piloto', cerca >= Car.LEJOS_DE_PILOTOS, Math.round(cerca) + ' m');
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
