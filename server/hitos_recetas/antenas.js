/**
 * RECETAS DE ANTENAS Y TECNICA (kit ha_, tools/blender_hitos_antenas_kit.py)
 *
 * Lo alto en medio (torre, mastil, faro, aerogenerador) y alrededor lo que lo alimentaba y lo
 * mantenia: caseta, baterias, paneles, generador, postes, bobinas y bidones.
 */
'use strict';

/** Algo de intendencia alrededor. */
function trastos(C, n = 1) {
    for (let i = 0; i < n; i++) C.enAnillo(C.uno(['ha_bidones', 'ha_bobinas', 'ha_bidones']), 8, 26);
}

/** Una linea de postes que se va (hacia ningun sitio ya). */
function postes(C, n) {
    const a = C.entre(0, Math.PI * 2);
    for (let i = 1; i <= n; i++) {
        const d = 12 + i * 14;
        C.ponCerca('ha_poste', Math.cos(a) * d, Math.sin(a) * d, 2, a + Math.PI / 2);
    }
}

module.exports = {
    torre_com(C) {
        const cual = C.uno(['ha_torre_a', 'ha_torre_a', 'ha_torre_b', 'ha_torre_caida']);
        C.ponCerca(cual, 0, 0, 3);
        C.enAnillo('ha_caseta', 9, 16);
        if (C.tal(0.5)) C.enAnillo(C.uno(['ha_parabolica_a', 'ha_parabolica_b']), 12, 24);
        if (C.tal(0.5)) C.enAnillo(C.uno(['ha_generador_a', 'ha_baterias']), 8, 18);
        if (C.tal(0.4)) postes(C, 2 + Math.floor(C.entre(0, 3)));
        trastos(C, 1);
    },

    repetidor(C) {
        C.ponCerca(C.uno(['ha_repetidor_a', 'ha_repetidor_a', 'ha_repetidor_b']), 0, 0, 3);
        if (C.tal(0.6)) C.enAnillo(C.uno(['ha_baterias', 'ha_paneles_a']), 7, 14);
        if (C.tal(0.3)) C.enAnillo('ha_parabolica_b', 10, 20);
        if (C.tal(0.5)) trastos(C, 1);
    },

    faro(C) {
        C.ponCerca(C.uno(['ha_faro_a', 'ha_faro_a', 'ha_faro_b']), 0, 0, 3);
        if (C.tal(0.6)) {
            const a = C.entre(0, Math.PI * 2);
            C.pon('ha_balizas_suelo', Math.cos(a) * 18, Math.sin(a) * 18, a, 1.0);
        }
        if (C.tal(0.6)) C.enAnillo('ha_caseta', 9, 18);
        if (C.tal(0.4)) C.enAnillo('ha_generador_a', 10, 20);
        trastos(C, 1);
    },

    meteo(C) {
        C.ponCerca('ha_meteo_mastil', 0, 0, 3);
        C.enAnillo('ha_meteo_garita', 5, 10);
        if (C.tal(0.6)) C.enAnillo('ha_meteo_globos', 8, 16);
        if (C.tal(0.5)) C.enAnillo(C.uno(['ha_paneles_a', 'ha_baterias']), 8, 16);
        if (C.tal(0.3)) C.enAnillo('ha_meteo_garita', 6, 14);
    },

    huerto_solar(C) {
        // Filas paralelas de paneles, alguna arrancada por el viento.
        const a = C.entre(0, Math.PI * 2);
        const px = -Math.sin(a), pz = Math.cos(a);
        const filas = 2 + Math.floor(C.entre(0, 3));
        for (let i = 0; i < filas; i++) {
            const d = (i - (filas - 1) / 2) * 5.0;
            C.pon(C.tal(0.35) ? 'ha_paneles_b' : 'ha_paneles_a', px * d, pz * d, a, 1.0, 0.0);
        }
        C.enAnillo('ha_baterias', 12, 20);
        if (C.tal(0.5)) C.enAnillo('ha_caseta', 14, 24);
        if (C.tal(0.4)) postes(C, 2);
    },

    generador(C) {
        if (C.tal(0.5)) {
            C.ponCerca('ha_generador_a', 0, 0, 3);
            if (C.tal(0.5)) C.enAnillo('ha_aerogenerador_b', 12, 22);
        } else {
            C.ponCerca(C.uno(['ha_aerogenerador_a', 'ha_aerogenerador_b']), 0, 0, 3);
            if (C.tal(0.6)) C.enAnillo(C.uno(['ha_aerogenerador_a', 'ha_aerogenerador_b']), 14, 26);
            C.enAnillo('ha_baterias', 8, 14);
        }
        if (C.tal(0.5)) postes(C, 2 + Math.floor(C.entre(0, 2)));
        trastos(C, 2);
    },
};
