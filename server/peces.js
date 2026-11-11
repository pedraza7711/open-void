/**
 * LOS PECES: que especies hay y donde vive cada una.
 *
 * Se pescan en los cardumenes (cardumenes.js) y se venden como el mineral:
 * su precio y la ciudad que mejor los paga estan en economy.js
 * (ORE_BASE_PRICE y CITY_ROLES), con el resto de la mercancia. Lo de aqui
 * es solo DONDE vive cada una, que decide que banco nace en cada sitio: el
 * fondo relativo (Mar.fondoRelativo: 0 en la orilla, 1 en el abismo) y la
 * latitud (|ny|: 0 en el ecuador, 1 en el polo).
 *
 * Que el sitio decida la especie es lo que convierte la pesca en buscar: la
 * sardina esta en cualquier bajio, el calamar hay que ir a buscarlo a la fosa
 * y el bacalao a los mares frios.
 */

const ESPECIES = {
    'Sardina Estelar': {
        // Bancos grandes y baratos, cerca de la costa.
        fondo: [0.0, 0.6], latitud: [0.0, 0.7], cantidad: [60, 100], vel: [2.0, 3.2], peso: 3,
    },
    'Atún de Plata': {
        fondo: [0.4, 0.9], latitud: [0.0, 0.55], cantidad: [30, 60], vel: [2.5, 3.5], peso: 2,
    },
    'Bacalao Polar': {
        fondo: [0.0, 1.0], latitud: [0.5, 1.0], cantidad: [30, 50], vel: [1.5, 2.5], peso: 2,
    },
    'Calamar Abisal': {
        // Pocos, lentos y lejos: es el caro.
        fondo: [0.75, 1.0], latitud: [0.0, 1.0], cantidad: [15, 30], vel: [1.0, 2.0], peso: 1,
    },
};

const NOMBRES = Object.keys(ESPECIES);

const dentro = (v, [a, b]) => v >= a && v <= b;

/** Las especies que pueden vivir con ese fondo relativo y esa latitud. */
function posibles(fondo, latitud) {
    return NOMBRES.filter((n) => dentro(fondo, ESPECIES[n].fondo) && dentro(latitud, ESPECIES[n].latitud));
}

/** Una especie para ese sitio, al azar con su peso; '' si no vive ninguna. */
function elige(fondo, latitud, azar = Math.random) {
    const lista = posibles(fondo, latitud);
    if (!lista.length) return '';
    let total = 0;
    for (const n of lista) total += ESPECIES[n].peso;
    let r = azar() * total;
    for (const n of lista) {
        r -= ESPECIES[n].peso;
        if (r <= 0) return n;
    }
    return lista[lista.length - 1];
}

module.exports = { ESPECIES, NOMBRES, posibles, elige };
