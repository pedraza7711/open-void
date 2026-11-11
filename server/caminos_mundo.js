'use strict';

// ============================================================
//  CAMINOS: DE QUE PLANETA SON
//
//  caminos.js dice COMO son los caminos de un planeta (de su semilla, sus
//  ciudades, sus pueblos y sus ruinas); esto los guarda en memoria por
//  planeta y los da hechos para el cliente (s_caminos). No hay disco: se
//  regeneran igual en cada arranque. En los sistemas nuevos los calcula el
//  otro hilo (generador_sistemas.js) y aqui solo se adoptan.
//
//  Los caminos NO dependen de lo que nace al azar (bases, circuitos, casas):
//  asi no se mueven nunca. Son las bases nuevas las que se apartan de ellos.
// ============================================================

const Caminos = require('./caminos.js');

const redes = new Map();        // planetId -> red
const paraCli = new Map();      // planetId -> objeto para el cliente

const apagado = () => process.env.NAVES_SIN_CAMINOS === '1';

/** Los caminos de `planeta` (con cities, puestos y pois ya puestos). `pre`: los del otro hilo. */
function prepara(planeta, pre = null) {
    if (!planeta || apagado()) return null;
    const ya = redes.get(planeta.id);
    if (ya && ya.version === Caminos.VERSION) return ya;
    const t0 = Date.now();
    const red = pre && pre.version === Caminos.VERSION ? pre : Caminos.genera(planeta);
    redes.set(planeta.id, red);
    paraCli.delete(planeta.id);
    if (!pre && red.tramos.length) {
        let km = 0;
        for (const t of red.tramos) km += Caminos.largoDe(t.pts, planeta.radius || 7000) / 1000;
        console.log(`[CAMINOS] ${planeta.name || planeta.id}: ${red.tramos.length} tramos, ${km.toFixed(0)} km, ${red.rutas.length} rutas (${Date.now() - t0} ms)`);
    }
    return red;
}

function de(planeta) {
    return planeta ? redes.get(planeta.id) || null : null;
}

function paraCliente(planeta) {
    const red = de(planeta);
    if (!red) return null;
    let c = paraCli.get(planeta.id);
    if (!c) { c = Caminos.paraCliente(red); paraCli.set(planeta.id, c); }
    return c;
}

/** ¿Hay un camino a menos de `m` metros de la direccion `d`? */
function cerca(planeta, d, m) {
    const red = de(planeta);
    if (!red || !red.tramos.length) return false;
    return Caminos.distancia(red, d, planeta.radius || 7000).m < m;
}

module.exports = { prepara, de, paraCliente, cerca, _redes: redes };
