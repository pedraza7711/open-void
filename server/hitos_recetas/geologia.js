/**
 * RECETAS DE GEOLOGIA (kit hg_, tools/blender_hitos_geologia_kit.py)
 *
 * La naturaleza no hace corros perfectos: grupos irregulares, una pieza dominante y sus hermanas
 * menores, derrubios. El tamaño varia mucho entre hitos del mismo tipo (escala 0,7-1,4).
 */
'use strict';

const { aLo } = require('../hitos_colocador');

/** Unas rocas sueltas alrededor. */
function derrubios(C, n, lejos = 30) {
    for (let i = 0; i < n; i++) C.enAnillo(C.uno(['hg_penasco_a', 'hg_penasco_b']), 10, lejos, null, C.entre(0.4, 0.9));
}

module.exports = {
    arco_natural(C) {
        C.ponCerca(C.uno(['hg_arco_a', 'hg_arco_a', 'hg_arco_b']), 0, 0, 3, null, C.entre(0.8, 1.3));
        if (C.tal(0.4)) C.enAnillo('hg_arco_b', 16, 30, null, C.entre(0.6, 0.9));
        if (C.tal(0.5)) C.enAnillo(C.uno(['hg_chimenea_b', 'hg_seta_roca', 'hg_estratos']), 14, 28);
        derrubios(C, 2);
    },

    chimeneas(C) {
        const n = 3 + Math.floor(C.entre(0, 5));
        for (let i = 0; i < n; i++) {
            const t = C.uno(['hg_chimenea_a', 'hg_chimenea_b', 'hg_chimenea_c']);
            if (i === 0) C.ponCerca(t, 0, 0, 3, null, C.entre(1.0, 1.4));
            else C.enAnillo(t, 6, 26, null, C.entre(0.6, 1.2));
        }
        if (C.tal(0.5)) C.enAnillo('hg_seta_roca', 8, 24);
        if (C.tal(0.3)) C.enAnillo('hg_equilibrio_b', 8, 22);
    },

    geiser(C) {
        C.ponCerca('hg_geiser', 0, 0, 3, null, C.entre(0.8, 1.2));
        const a = C.entre(0, Math.PI * 2);
        if (C.tal(0.7)) C.pon('hg_terrazas', Math.cos(a) * 12, Math.sin(a) * 12, aLo(Math.cos(a), Math.sin(a)), C.entre(0.9, 1.3));
        if (C.tal(0.5)) C.enAnillo('hg_geiser', 20, 34, null, C.entre(0.5, 0.7));
        if (C.tal(0.5)) C.enAnillo('hg_fumarola_b', 10, 24);
    },

    cristales(C) {
        const cual = C.uno(['hg_cristales_a', 'hg_cristales_b', 'hg_cristales_c', 'hg_cristales_d']);
        C.ponCerca(cual, 0, 0, 3, null, C.entre(0.9, 1.5));
        const n = 2 + Math.floor(C.entre(0, 4));
        // Las hermanas, casi siempre del mismo color (a veces una de otro).
        for (let i = 0; i < n; i++) {
            const t = C.tal(0.8) ? cual : C.uno(['hg_cristales_a', 'hg_cristales_b', 'hg_cristales_c', 'hg_cristales_d']);
            C.enAnillo(t, 6, 22, null, C.entre(0.4, 0.9));
        }
        if (C.tal(0.4)) C.enAnillo('hg_basalto', 10, 24, null, C.entre(0.6, 1.0));
    },

    roca_equilibrio(C) {
        C.ponCerca(C.uno(['hg_equilibrio_a', 'hg_equilibrio_a', 'hg_equilibrio_b']), 0, 0, 3, null, C.entre(0.8, 1.4));
        if (C.tal(0.5)) C.enAnillo('hg_equilibrio_b', 8, 20, null, C.entre(0.6, 1.0));
        derrubios(C, 3, 26);
    },

    crater(C) {
        C.pon('hg_crater', 0, 0, C.entre(0, 6.28), C.entre(0.8, 1.5));
        C.ponCerca('hg_meteorito', 0, 0, 3, null, C.entre(0.7, 1.3));
        if (C.tal(0.5)) C.enAnillo('hg_cristales_c', 4, 10, null, C.entre(0.4, 0.7));
        for (let i = 0; i < 2; i++) C.enAnillo('hg_penasco_a', 26, 40, null, C.entre(0.3, 0.6));
    },

    fumarolas(C) {
        C.ponCerca('hg_fumarola_a', 0, 0, 3, null, C.entre(0.7, 1.3));
        const n = 2 + Math.floor(C.entre(0, 3));
        for (let i = 0; i < n; i++) C.enAnillo(C.uno(['hg_fumarola_b', 'hg_fumarola_a']), 10, 28, null, C.entre(0.5, 1.0));
        if (C.tal(0.4)) C.enAnillo('hg_grieta', 8, 20);
        if (C.tal(0.4)) C.enAnillo('hg_basalto', 14, 28, null, C.entre(0.6, 1.0));
    },

    cueva(C) {
        C.ponCerca('hg_cueva', 0, 0, 3, null, C.entre(0.9, 1.3));
        derrubios(C, 2, 24);
        if (C.tal(0.4)) C.enAnillo('hg_huesos', 8, 16, null, C.entre(0.3, 0.5));
        if (C.tal(0.3)) C.enAnillo('hg_cristales_c', 6, 14, null, C.entre(0.4, 0.6));
    },

    esqueleto(C) {
        // La bestia entera (costillas, columna, craneo en orden) o desperdigada.
        const a = C.entre(0, Math.PI * 2);
        const dx = Math.cos(a), dz = Math.sin(a);
        const g = aLo(dx, dz);
        if (C.tal(0.6)) {
            C.pon('hg_costillas', 0, 0, g, C.entre(0.9, 1.3)) || C.ponCerca('hg_costillas', 0, 0, 6);
            C.ponCerca('hg_vertebras', -dx * 18, -dz * 18, 4, g);
            C.ponCerca('hg_craneo', dx * 16, dz * 16, 4, g + C.entre(-0.6, 0.6));
        } else {
            C.ponCerca(C.uno(['hg_craneo', 'hg_costillas']), 0, 0, 4);
            C.enAnillo('hg_vertebras', 12, 26);
        }
        for (let i = 0; i < 2; i++) C.enAnillo('hg_huesos', 8, 30, null, C.entre(0.6, 1.0));
    },
};
