/**
 * RECETAS DE LO ANTIGUO (kit hx_, tools/blender_hitos_antiguos_kit.py)
 *
 * Geometria deliberada: corros, ejes, simetrias. Lo que lo distingue de las ruinas de chatarra es el
 * ORDEN: los menhires en circulo exacto, las columnas en avenida, la estatua mirando por un eje con su
 * losa delante. El tiempo lo ha desordenado un poco (piezas caidas, huecos).
 */
'use strict';

const { aFrente, aLo } = require('../hitos_colocador');

/** Un eje (a), su direccion de frente y la perpendicular. */
function eje(C) {
    const a = C.entre(0, Math.PI * 2);
    return { a, fx: Math.sin(a), fz: -Math.cos(a), px: Math.cos(a), pz: Math.sin(a) };
}

/** Avenida de columnas a los dos lados del eje, de d0 a d1 por delante. */
function avenida(C, e, d0, d1, ancho) {
    for (let d = d0; d <= d1; d += C.entre(6, 8)) {
        for (const l of [-1, 1]) {
            const x = e.fx * d + e.px * ancho * l, z = e.fz * d + e.pz * ancho * l;
            const t = C.entre(0, 1);
            C.pon(t < 0.55 ? 'hx_columna_a' : (t < 0.85 ? 'hx_columna_b' : 'hx_columna_caida'), x, z,
                t < 0.85 ? 0 : e.a + C.entre(-0.6, 0.6), 1.0, 0.0);
        }
    }
}

module.exports = {
    monolito(C) {
        const e = eje(C);
        C.ponCerca(C.uno(['hx_monolito_a', 'hx_monolito_a', 'hx_monolito_b', 'hx_monolito_c']), 0, 0, 2, e.a);
        if (C.tal(0.6)) C.pon('hx_losa_glifos', e.fx * 7, e.fz * 7, e.a, 1.0);
        if (C.tal(0.5)) {
            for (const l of [-1, 1]) C.ponCerca('hx_brasero', e.fx * 6 + e.px * 5 * l, e.fz * 6 + e.pz * 5 * l, 1, e.a, 1.0);
        }
        if (C.tal(0.4)) C.enAnillo(C.uno(['hx_menhir_a', 'hx_menhir_b']), 10, 18);
    },

    obelisco(C) {
        const e = eje(C);
        const caido = C.tal(0.35);
        C.ponCerca(caido ? 'hx_obelisco_b' : 'hx_obelisco_a', 0, 0, 2, e.a);
        if (C.tal(0.6)) C.pon('hx_losas', e.fx * 9, e.fz * 9, e.a, C.entre(0.8, 1.2));
        if (C.tal(0.5)) avenida(C, e, 10, 26, 6);
        if (C.tal(0.4)) C.enAnillo('hx_esfera', 8, 14);
    },

    circulo(C) {
        // Corro exacto de menhires (algunos caidos o que faltan) y algo en el centro.
        const n = 7 + Math.floor(C.entre(0, 6));
        const r = C.entre(11, 17);
        const a0 = C.entre(0, Math.PI * 2);
        const cual = C.uno(['hx_menhir_a', 'hx_menhir_b', 'hx_menhir_c']);
        const trilitos = C.tal(0.35);
        for (let i = 0; i < n; i++) {
            if (C.tal(0.15)) continue;
            const a = a0 + (i / n) * Math.PI * 2;
            const x = Math.cos(a) * r, z = Math.sin(a) * r;
            C.pon(trilitos && i % 2 === 0 ? 'hx_trilito' : (C.tal(0.75) ? cual : C.uno(['hx_menhir_a', 'hx_menhir_b'])),
                x, z, aFrente(-x, -z) + Math.PI / 2, C.entre(0.9, 1.15), 0.0);
        }
        C.ponCerca(C.uno(['hx_altar', 'hx_losa_glifos', 'hx_esfera', 'hx_altar']), 0, 0, 2);
    },

    arco_tallado(C) {
        const e = eje(C);
        C.ponCerca(C.tal(0.7) ? 'hx_arco_tallado' : 'hx_arco_roto', 0, 0, 2, e.a);
        C.pon('hx_losas', e.fx * -6, e.fz * -6, e.a, C.entre(0.8, 1.1));
        if (C.tal(0.5)) avenida(C, e, 8, 22, 5);
        if (C.tal(0.5)) C.enAnillo(C.uno(['hx_brasero', 'hx_columna_caida']), 8, 16);
    },

    estatua(C) {
        const e = eje(C);
        const cual = C.uno(['hx_estatua_sentada', 'hx_estatua_sentada', 'hx_cabeza', 'hx_mano']);
        C.ponCerca(cual, 0, 0, 2, e.a);
        if (cual === 'hx_estatua_sentada') {
            C.pon('hx_losas', e.fx * 9, e.fz * 9, e.a, 1.0);
            if (C.tal(0.6)) avenida(C, e, 12, 28, 6);
        } else {
            for (let i = 0; i < 2; i++) C.enAnillo(C.uno(['hx_columna_caida', 'hx_columna_b', 'hx_menhir_b']), 10, 22);
        }
        if (C.tal(0.4)) C.enAnillo('hx_brasero', 6, 12);
    },

    piramide(C) {
        const e = eje(C);
        C.ponCerca(C.tal(0.7) ? 'hx_piramide' : 'hx_escalinata', 0, 0, 2, e.a);
        avenida(C, e, 14, 30, 6);
        if (C.tal(0.6)) C.pon('hx_altar', e.fx * 34, e.fz * 34, e.a, 1.0);
        if (C.tal(0.5)) C.enAnillo('hx_sarcofago', 14, 26);
    },

    columnata(C) {
        const e = eje(C);
        avenida(C, e, -14, 14, C.entre(4, 6));
        C.ponCerca(C.uno(['hx_altar', 'hx_sarcofago', 'hx_escalinata']), e.fx * 22, e.fz * 22, 3, e.a + Math.PI);
        if (C.tal(0.6)) C.pon('hx_losas', 0, 0, aLo(e.fx, e.fz), C.entre(1.0, 1.3));
    },
};
