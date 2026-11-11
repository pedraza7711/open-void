/**
 * RECETAS DE LOS NAUFRAGIOS (kit hn_, tools/blender_hitos_naufragios_kit.py)
 *
 * Cada una con varias maneras: donde cayo lo grande, por donde se arrastro (surco hacia el), que se
 * desprendio por el camino y que quedo alrededor. C es el colocador (hitos_colocador.js).
 */
'use strict';

const { aLo } = require('../hitos_colocador');

/** Un rumbo al azar y su perpendicular. */
function eje(C) {
    const a = C.entre(0, Math.PI * 2);
    const dx = Math.cos(a), dz = Math.sin(a);
    return { a, dx, dz, px: -dz, pz: dx };
}

/** Lo que salta alrededor de cualquier naufragio: chapas, escombros, a veces humo. */
function alrededor(C, n = 2) {
    for (let i = 0; i < n; i++) C.enAnillo(C.uno(['hn_chapas', 'hn_escombros', 'hn_chapas']), 6, 30);
    if (C.tal(0.25)) C.enAnillo('hn_fuego', 5, 18);
}

/** Surco de arrastre que acaba en (x, z) viniendo de la direccion (dx, dz). */
function surcoHasta(C, x, z, e, largo = 1) {
    for (let i = 0; i < largo; i++) {
        const d = 14 + i * 20;
        C.pon('hn_surco', x - e.dx * d, z - e.dz * d, aLo(e.dx, e.dz) + C.entre(-0.08, 0.08), C.entre(0.8, 1.1));
    }
}

module.exports = {
    capsula(C) {
        const e = eje(C);
        const cual = C.uno(['hn_capsula_a', 'hn_capsula_a', 'hn_capsula_b', 'hn_capsula_c']);
        const manera = C.uno(['paracaidas', 'impacto', 'arrastre']);
        C.ponCerca(cual, 0, 0, 3, e.a);
        if (manera === 'paracaidas') {
            C.pon(C.uno(['hn_paracaidas_a', 'hn_paracaidas_b']), e.dx * C.entre(7, 11), e.dz * C.entre(7, 11),
                aLo(-e.dx, -e.dz), C.entre(0.9, 1.2));
        } else if (manera === 'impacto') {
            C.pon('hn_crater', 0, 0, C.entre(0, 6.28), C.entre(0.8, 1.1));
        } else {
            surcoHasta(C, 0, 0, e, 1);
        }
        if (C.tal(0.4)) C.enAnillo('hn_asiento', 6, 18);
        if (C.tal(0.5)) C.enAnillo(C.uno(['hn_contenedor_a', 'hn_contenedor_b']), 8, 20);
        alrededor(C, 1 + (C.tal(0.5) ? 1 : 0));
    },

    lanzadera(C) {
        const e = eje(C);
        const manera = C.uno(['clavada', 'partida', 'cola']);
        if (manera === 'clavada') {
            C.ponCerca('hn_lanzadera_a', 0, 0, 3, e.a);
            if (C.tal(0.6)) C.enAnillo('hn_lanzadera_ala', 12, 26);
        } else if (manera === 'partida') {
            // se partio al arrastrarse: la cola aqui, la cabina mas adelante por el surco
            C.ponCerca('hn_lanzadera_b', 0, 0, 3, e.a + Math.PI);
            surcoHasta(C, e.dx * 26, e.dz * 26, e, 1);
            C.ponCerca('hn_cabina', e.dx * C.entre(28, 36), e.dz * C.entre(28, 36), 4, e.a);
            C.enAnillo('hn_lanzadera_ala', 10, 30);
        } else {
            C.ponCerca('hn_lanzadera_b', 0, 0, 3, e.a);
            surcoHasta(C, 0, 0, e, 2);
            if (C.tal(0.5)) C.enAnillo('hn_cabina', 18, 34);
        }
        for (let i = 0; i < 1 + (C.tal(0.5) ? 1 : 0); i++) C.enAnillo(C.uno(['hn_motor', 'hn_tobera', 'hn_deposito']), 10, 34);
        if (C.tal(0.5)) C.enAnillo('hn_contenedor_b', 10, 30);
        alrededor(C, 3);
    },

    caza(C) {
        const e = eje(C);
        const manera = C.uno(['clavado', 'panza', 'panza']);
        if (manera === 'clavado') {
            C.ponCerca('hn_caza_a', 0, 0, 3, e.a);
            C.enAnillo('hn_caza_ala', 8, 22);
        } else {
            C.ponCerca('hn_caza_b', 0, 0, 3, e.a);
            surcoHasta(C, 0, 0, e, 1 + (C.tal(0.4) ? 1 : 0));
        }
        if (C.tal(0.6)) C.enAnillo('hn_asiento', 10, 30);
        if (C.tal(0.6)) C.enAnillo(C.uno(['hn_motor', 'hn_tobera']), 8, 24);
        alrededor(C, 2);
    },

    satelite(C) {
        const e = eje(C);
        C.ponCerca(C.uno(['hn_satelite_a', 'hn_satelite_b']), 0, 0, 3, e.a);
        if (C.tal(0.6)) C.pon('hn_crater', e.dx * -3, e.dz * -3, C.entre(0, 6.28), C.entre(0.9, 1.3));
        const paneles = 1 + Math.floor(C.entre(0, 3));
        for (let i = 0; i < paneles; i++) C.enAnillo('hn_panel', 6, 28);
        if (C.tal(0.4)) C.enAnillo('hn_deposito', 8, 20);
        alrededor(C, 1);
    },

    sonda(C) {
        C.ponCerca(C.uno(['hn_sonda_a', 'hn_sonda_a', 'hn_sonda_b']), 0, 0, 3);
        if (C.tal(0.5)) C.enAnillo(C.uno(['hn_paracaidas_a', 'hn_paracaidas_b']), 8, 14);
        if (C.tal(0.4)) C.enAnillo('hn_panel', 6, 14);
        if (C.tal(0.3)) C.enAnillo('hn_contenedor_c', 8, 18);
        alrededor(C, 1);
    },

    suministros(C) {
        const e = eje(C);
        const n = 1 + Math.floor(C.entre(0, 3));
        for (let i = 0; i < n; i++) {
            const d = i * C.entre(7, 11);
            C.ponCerca(C.uno(['hn_contenedor_a', 'hn_contenedor_b', 'hn_contenedor_c']), e.dx * d, e.dz * d, 3);
        }
        C.enAnillo(C.uno(['hn_paracaidas_a', 'hn_paracaidas_b']), 6, 16);
        if (C.tal(0.5)) C.enAnillo(C.uno(['hn_paracaidas_a', 'hn_paracaidas_b']), 10, 22);
        if (C.tal(0.3)) C.enAnillo('hn_chapas', 6, 20);
    },
};
