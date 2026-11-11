// El suelo bajo una vivienda es el TERRENO ALLANADO a su cota:
//
//     node server/tests/viviendas_suelo.js
//
// Este es el banco que importa de todos los de vivienda. Si el servidor
// y el cliente no coinciden en donde esta el piso, el piloto camina
// hundido o flotando -que es exactamente el fallo que ya se pago dos
// veces: con las plataformas de ciudad y con la losa del desembarco.
//
// Aqui se comprueba el lado del servidor: que getGroundRadius devuelve
// la cota DENTRO de la zona plana, que en el talud se funde sin saltos con
// el relieve y que fuera del talud es el terreno tal cual.
//
// La regla espejo del cliente vive en NetworkManager.nivela_casas (la usa
// PilotFPSController._suelo_bajo) y en PlanetSurface (la malla).

const Viviendas = require('../viviendas');
const Ciudades = require('../planet_cities');
const Terreno = require('../planet_terrain');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); }
}

// La MISMA funcion que usa el servidor. Se copia aqui a proposito en vez
// de exportarla: si algun dia se cambia alli y no aqui, este banco falla
// y avisa, que es justo lo que se quiere de una regla duplicada.
function sueloDelServidor(planetEnt, nx, ny, nz) {
    const r = planetEnt.radius || 7000.0;
    const city = Ciudades.cityAtDirection(planetEnt.cities, nx, ny, nz, r);
    if (city) return city.deckRadius;
    const terreno = Terreno.planetSurfaceRadius(nx, ny, nz, r,
        planetEnt.terrainSeed || 0.0, planetEnt.seaLevel || 0.0);
    return Viviendas.sueloCasas(planetEnt.houses, nx, ny, nz, r, terreno);
}

const planeta = {
    id: 'planet_jita_1',
    radius: 7000,
    terrainSeed: 3.7,
    seaLevel: 0.30,
};
planeta.cities = Ciudades.generateCities(planeta);
planeta.deposits = Ciudades.generateDeposits(planeta);
planeta.houses = [];

// Se busca una parcela valida de verdad, no una inventada.
let dir = null;
let val = null;
for (let i = 0; i < 6000 && !dir; i++) {
    const y = 1.0 - (2.0 * i + 1.0) / 6000;
    const rr = Math.sqrt(Math.max(0, 1 - y * y));
    const th = 2.399963 * i + 0.7;
    const d = [Math.cos(th) * rr, y, Math.sin(th) * rr];
    const res = Viviendas.validaParcela(planeta, d[0], d[1], d[2], []);
    if (res.ok) { dir = d; val = res; }
}

if (!dir) {
    console.log('  MAL  no se encontro ninguna parcela valida');
    process.exit(1);
}

planeta.houses = [{
    id: 'casa_banco', ownerToken: 'x', ownerName: 'Banco',
    planetId: planeta.id,
    nx: val.nx, ny: val.ny, nz: val.nz,
    platformRadius: val.platformRadius,
    talud: val.talud,
    deckRadius: val.deckRadius,
    baseRadius: val.baseRadius,
}];

// Base tangente para movernos por la superficie desde el centro.
const a = Math.abs(dir[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
let t = [
    dir[1] * a[2] - dir[2] * a[1],
    dir[2] * a[0] - dir[0] * a[2],
    dir[0] * a[1] - dir[1] * a[0],
];
const tl = Math.hypot(t[0], t[1], t[2]);
t = [t[0] / tl, t[1] / tl, t[2] / tl];

function aDistancia(metros) {
    const u = metros / planeta.radius;
    const p = [
        dir[0] + t[0] * u,
        dir[1] + t[1] * u,
        dir[2] + t[2] * u,
    ];
    const l = Math.hypot(p[0], p[1], p[2]);
    return [p[0] / l, p[1] / l, p[2] / l];
}

console.log('=== Dentro de la zona plana manda la cota ===');

const R = Viviendas.PLATFORM_RADIUS;
for (const m of [0, R * 0.25, R * 0.5, R * 0.9]) {
    const p = aDistancia(m);
    const suelo = sueloDelServidor(planeta, p[0], p[1], p[2]);
    comprueba(`a ${m.toFixed(1)} del centro el suelo es la cota`,
        Math.abs(suelo - val.deckRadius) < 0.001, suelo.toFixed(3));
}

console.log('');
console.log('=== Fuera del talud manda el terreno ===');

const R1 = R + Viviendas.TALUD;
for (const m of [R1 + 0.5, R1 * 2, R * 10]) {
    const p = aDistancia(m);
    const suelo = sueloDelServidor(planeta, p[0], p[1], p[2]);
    const terreno = Terreno.planetSurfaceRadius(p[0], p[1], p[2],
        planeta.radius, planeta.terrainSeed, planeta.seaLevel);
    comprueba(`a ${m.toFixed(1)} del centro el suelo es el terreno`,
        Math.abs(suelo - terreno) < 0.001, suelo.toFixed(3));
}

console.log('');
console.log('=== El talud no tiene saltos ===');

// Se barre de dentro afuera con paso fino: el suelo no puede saltar en
// ningun sitio (ni en el borde de la zona plana ni al final del talud), y
// en el talud queda entre la cota y el terreno.
let peorSalto = 0, fueraDeRango = 0;
let previo = sueloDelServidor(planeta, ...aDistancia(R * 0.8));
for (let m = R * 0.8; m < R1 + 3; m += 0.05) {
    const p = aDistancia(m);
    const s = sueloDelServidor(planeta, p[0], p[1], p[2]);
    const terr = Terreno.planetSurfaceRadius(p[0], p[1], p[2], planeta.radius, planeta.terrainSeed, planeta.seaLevel);
    if (m > R && m < R1 && (s < Math.min(val.deckRadius, terr) - 1e-6 || s > Math.max(val.deckRadius, terr) + 1e-6)) fueraDeRango++;
    peorSalto = Math.max(peorSalto, Math.abs(s - previo));
    previo = s;
}
comprueba('ningun salto de mas de 10 cm entre pasos de 5 cm', peorSalto < 0.1, `peor ${peorSalto.toFixed(4)} m`);
comprueba('en el talud el suelo queda entre la cota y el terreno', fueraDeRango === 0, `${fueraDeRango} puntos fuera`);
const mitad = aDistancia(R + Viviendas.TALUD / 2);
const tMitad = Terreno.planetSurfaceRadius(mitad[0], mitad[1], mitad[2], planeta.radius, planeta.terrainSeed, planeta.seaLevel);
comprueba('a mitad del talud, a mitad de camino',
    Math.abs(sueloDelServidor(planeta, ...mitad) - (val.deckRadius + tMitad) / 2) < 0.001);

console.log('');
console.log('=== Una ciudad sigue mandando sobre una casa ===');

// No puede pasar -la validacion rechaza dentro de ciudad-, pero si
// pasara, el orden de getGroundRadius tiene que dar la ciudad.
const c0 = planeta.cities[0];
const conIntrusa = {
    id: 'casa_intrusa', nx: c0.nx, ny: c0.ny, nz: c0.nz,
    platformRadius: R, deckRadius: c0.deckRadius + 500,
};
const antes = planeta.houses;
planeta.houses = [conIntrusa];
const suelo = sueloDelServidor(planeta, c0.nx, c0.ny, c0.nz);
comprueba('sobre la plataforma de una ciudad manda la ciudad',
    Math.abs(suelo - c0.deckRadius) < 0.001, suelo.toFixed(3));
planeta.houses = antes;

console.log('');
if (fallos === 0) console.log('TODO CORRECTO');
else console.log(`${fallos} COMPROBACIONES FALLIDAS`);
process.exit(fallos === 0 ? 0 : 1);
