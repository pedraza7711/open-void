/**
 * ITEM 14.3 DEL ROADMAP: LA PENDIENTE ESTRECHA EL MARGEN DE POSADO
 *
 *     node server/tests/pendiente_aterrizaje.js
 *
 * `Terrain.terrainSlope` es la funcion pura que decide cuanto se
 * endurece el aterrizaje sobre terreno crudo. No hace falta un servidor
 * para probarla -es geometria sobre la misma superficie posable que ya
 * usa `planetSurfaceRadius`-, asi que este banco es de los rapidos.
 */

const Terrain = require('../planet_terrain.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const SEED = 3.7;
const SEA = 0.30;
const R = 7000;

function normaliza(x, y, z) {
    const l = Math.sqrt(x * x + y * y + z * z) || 1;
    return [x / l, y / l, z / l];
}

// Busca un punto oceanico de verdad -bien dentro de la cuenca, no en la
// costa- y uno de tierra alta, muestreando el mismo campo que usa el
// juego.
let oceano = null;
let tierraAlta = null;
for (let i = 0; i < 200000 && (!oceano || !tierraAlta); i++) {
    const [x, y, z] = normaliza(Math.random() * 2 - 1, Math.random() * 2 - 1, Math.random() * 2 - 1);
    const h = Terrain.planetElevation(x, y, z, SEED);
    if (!oceano && h <= SEA - 0.02) oceano = [x, y, z];
    if (!tierraAlta && h > SEA + 0.3) tierraAlta = [x, y, z];
}

console.log('--- Llano en el mar, empinado en tierra alta ---');
comprueba('se encontro un punto oceanico de sobra', !!oceano);
comprueba('se encontro un punto de tierra alta', !!tierraAlta);
if (oceano) {
    const s = Terrain.terrainSlope(oceano[0], oceano[1], oceano[2], R, SEED, SEA);
    comprueba('la lamina de agua es plana -pendiente 0-', s === 0, s);
}
if (tierraAlta) {
    const s = Terrain.terrainSlope(tierraAlta[0], tierraAlta[1], tierraAlta[2], R, SEED, SEA);
    comprueba('tierra alta tiene pendiente real, no cero', s > 0.05, s);
}

console.log('');
console.log('--- Nunca da un numero roto ---');
{
    let rotos = 0;
    for (let i = 0; i < 2000; i++) {
        const [x, y, z] = normaliza(Math.random() * 2 - 1, Math.random() * 2 - 1, Math.random() * 2 - 1);
        const s = Terrain.terrainSlope(x, y, z, R, SEED, SEA);
        if (!Number.isFinite(s) || s < 0) rotos++;
    }
    comprueba('siempre un numero finito y no negativo, en 2000 puntos', rotos === 0, rotos + ' rotos');
}

console.log('');
console.log('--- El estrechamiento del margen de posado, tal como lo aplica server.js ---');
{
    const TOUCHDOWN_ALTITUDE = 14.0;
    const LANDING_SPEED_LIMIT = 14.0;
    const PENDIENTE_REF = 0.7;
    const PESO_ALT = 0.5;
    const PESO_VEL = 0.5;

    function margenes(pendiente) {
        const empinado = Math.min(1, pendiente / PENDIENTE_REF);
        return {
            alt: TOUCHDOWN_ALTITUDE * (1 - PESO_ALT * empinado),
            vel: LANDING_SPEED_LIMIT * (1 - PESO_VEL * empinado),
        };
    }

    const llano = margenes(0);
    comprueba('llano no estrecha nada', llano.alt === TOUCHDOWN_ALTITUDE && llano.vel === LANDING_SPEED_LIMIT,
        JSON.stringify(llano));

    const saturado = margenes(PENDIENTE_REF * 3);
    comprueba('mas alla de la referencia, satura -no sigue creciendo-',
        saturado.alt === TOUCHDOWN_ALTITUDE * 0.5 && saturado.vel === LANDING_SPEED_LIMIT * 0.5,
        JSON.stringify(saturado));

    comprueba('nunca llega a cero -siempre queda un margen real-', saturado.alt > 0 && saturado.vel > 0);

    const medio = margenes(PENDIENTE_REF / 2);
    comprueba('a media pendiente, estrechamiento a mitad de camino',
        Math.abs(medio.alt - TOUCHDOWN_ALTITUDE * 0.75) < 0.001, medio.alt);
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
