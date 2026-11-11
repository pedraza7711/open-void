/**
 * EL MAR DE UN PLANETA: donde hay agua y cuanta.
 *
 * El agua no es una capa aparte: el terreno corta por abajo en `seaLevel`
 * (planet_terrain.js, planetSurfaceRadius) y la lamina que queda es el mar.
 * Aqui se responde a lo que el juego necesita saber de ella -si un punto es
 * mar, a que radio esta la lamina y que fondo tiene debajo- con el MISMO
 * umbral que el bucle usa para llamar "Océano" al bioma (juego/bucle.js), para
 * que lo que nace en el mar y lo que el piloto ve en el HUD no discrepen.
 *
 * Funciones puras sobre la entidad del planeta: se prueban sin el juego.
 */
const Terrain = require('./planet_terrain');
const Cities = require('./planet_cities');

// El mismo margen que bucle.js y yacimientos.js: por debajo es agua.
const UMBRAL = 0.005;
// Mas cerca del polo que esto el mar esta HELADO: el shader funde la banquisa
// entre |latitud| 0,80 y 0,90 (planet_biomes.gdshader, sea_ice), y a 0,85 ya
// es mas hielo que agua. Ahi no hay olas, ni peces, ni se nada: es hielo, se
// pisa. Con 0,78 habia una franja de mar que se VEIA liquido y era suelo.
const BANQUISA = 0.85;

/** ¿Tiene agua este planeta? Ni los gaseosos ni los volcanicos (su mar es lava). */
function tieneMar(planeta) {
    if (!planeta || planeta.gaseoso) return false;
    if (planeta.planetType === 'volcanic') return false;
    return (planeta.seaLevel || 0) > 0;
}

/** ¿Es agua el punto `d` (direccion unitaria)? Una ciudad encima no cuenta. */
function esMar(planeta, d) {
    if (!tieneMar(planeta)) return false;
    if (Math.abs(d[1]) > BANQUISA) return false;
    const r = planeta.radius || 7000.0;
    const bruta = Terrain.planetElevation(d[0], d[1], d[2], planeta.terrainSeed || 0.0, planeta.radius);
    if (bruta > planeta.seaLevel + UMBRAL) return false;
    return !Cities.townAtDirection(planeta.cities, d[0], d[1], d[2], r);
}

/** Radio de la lamina de agua, en metros desde el centro. */
function radioMar(planeta) {
    const r = planeta.radius || 7000.0;
    return r + Terrain.MIN_HEIGHT + (planeta.seaLevel || 0) * Terrain.amplitud(r);
}

/** Metros de agua bajo la lamina en `d` (0 o negativo: no es mar). */
function profundidad(planeta, d) {
    const r = planeta.radius || 7000.0;
    const bruta = Terrain.planetElevation(d[0], d[1], d[2], planeta.terrainSeed || 0.0, planeta.radius);
    return ((planeta.seaLevel || 0) - bruta) * Terrain.amplitud(r);
}

/**
 * El fondo en `d` relativo al mas hondo posible del planeta: 0 en la orilla,
 * 1 donde el terreno toca su minimo. No depende del tamaño del planeta ni de
 * lo alto que este su mar, que es lo que lo hace util para repartir cosas.
 */
function fondoRelativo(planeta, d) {
    const mar = planeta.seaLevel || 0;
    if (mar <= 0) return 0;
    const bruta = Terrain.planetElevation(d[0], d[1], d[2], planeta.terrainSeed || 0.0, planeta.radius);
    return Math.max(0, Math.min(1, (mar - bruta) / mar));
}

function cruz(a, b) {
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
}

function norm(v) {
    const l = Math.hypot(v[0], v[1], v[2]) || 1;
    return [v[0] / l, v[1] / l, v[2] / l];
}

/** Los ocho puntos del borde de un disco de `radio` m centrado en `d`. */
function bordeDisco(planeta, d, radio) {
    const r = planeta.radius || 7000.0;
    const semilla = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    const u = norm(cruz(semilla, d));
    const v = cruz(d, u);
    const ang = radio / r;
    const out = [];
    for (let i = 0; i < 8; i++) {
        const a = i / 8 * Math.PI * 2;
        out.push(norm([
            d[0] + (u[0] * Math.cos(a) + v[0] * Math.sin(a)) * ang,
            d[1] + (u[1] * Math.cos(a) + v[1] * Math.sin(a)) * ang,
            d[2] + (u[2] * Math.cos(a) + v[2] * Math.sin(a)) * ang,
        ]));
    }
    return out;
}

/**
 * Agua en todo el disco (el centro y ocho puntos del borde), con al menos
 * `profMin` m de fondo en el centro. Sin islotes dentro: un yacimiento
 * marino que asoma a tierra se minaria con los pies secos.
 */
function discoEnMar(planeta, d, radio, profMin = 0) {
    if (!esMar(planeta, d)) return false;
    if (profundidad(planeta, d) < profMin) return false;
    for (const p of bordeDisco(planeta, d, radio)) {
        if (!esMar(planeta, p)) return false;
    }
    return true;
}

module.exports = { UMBRAL, BANQUISA, tieneMar, esMar, radioMar, profundidad, fondoRelativo, discoEnMar, bordeDisco, cruz, norm };
