/**
 * RECETAS MILITARES (kit hv_, tools/blender_hitos_militar_kit.py)
 *
 * Posiciones que miran a un frente: la trinchera y los sacos de cara a un rumbo, los erizos y la
 * alambrada delante, lo pesado detras. Y restos de combate: crateres, la torreta volada lejos de su
 * tanque, un andador caido.
 */
'use strict';

const { aLo } = require('../hitos_colocador');

/** Rumbo del frente y su perpendicular. */
function frente(C) {
    const a = C.entre(0, Math.PI * 2);
    return { a, dx: Math.cos(a), dz: Math.sin(a), px: -Math.sin(a), pz: Math.cos(a) };
}

/** Linea defensiva a `d` m hacia el frente: alambrada o erizos, a lo ancho. */
function linea(C, f, d) {
    const cual = C.tal(0.5) ? 'hv_alambrada' : 'hv_erizos';
    for (const l of [-1, 0, 1]) {
        if (C.tal(0.25)) continue;
        C.pon(cual, f.dx * d + f.px * l * 13, f.dz * d + f.pz * l * 13, aLo(f.px, f.pz) + Math.PI / 2, 1.0, 0.0);
    }
}

module.exports = {
    tanque(C) {
        const f = frente(C);
        const volado = C.tal(0.45);
        C.ponCerca(volado ? 'hv_tanque_b' : 'hv_tanque_a', 0, 0, 3, f.a);
        if (volado) C.enAnillo('hv_torreta_suelta', 7, 14);
        C.pon('hv_crateres', -f.dx * 12, -f.dz * 12, C.entre(0, 6.28), C.entre(0.8, 1.2));
        if (C.tal(0.5)) C.enAnillo(C.uno(['hv_tanque_a', 'hv_tanque_b', 'hv_blindado']), 16, 30);
        if (C.tal(0.4)) linea(C, f, 22);
    },

    bunker(C) {
        const f = frente(C);
        C.ponCerca(C.uno(['hv_bunker_a', 'hv_bunker_b']), 0, 0, 3, f.a + Math.PI);
        C.pon('hv_trinchera', -f.dx * 7, -f.dz * 7, aLo(f.px, f.pz) + Math.PI / 2, 1.0);
        linea(C, f, 16);
        if (C.tal(0.6)) C.enAnillo('hv_municion', 6, 12);
        if (C.tal(0.4)) C.enAnillo('hv_bandera', 8, 14);
    },

    trinchera(C) {
        const f = frente(C);
        const g = aLo(f.px, f.pz) + Math.PI / 2;
        for (const l of [-1, 0, 1]) C.pon('hv_trinchera', f.px * l * 15, f.pz * l * 15, g + C.entre(-0.1, 0.1), 1.0);
        for (let i = 0; i < 2; i++) C.ponCerca('hv_sacos', f.dx * 4 + f.px * C.entre(-14, 14), f.dz * 4 + f.pz * C.entre(-14, 14), 3, f.a + Math.PI / 2);
        linea(C, f, 14);
        C.pon('hv_crateres', f.dx * 26, f.dz * 26, C.entre(0, 6.28), C.entre(0.9, 1.3));
        if (C.tal(0.5)) C.enAnillo('hv_canon', 10, 18);
        if (C.tal(0.5)) C.enAnillo('hv_municion', 6, 14);
    },

    torreta(C) {
        C.ponCerca(C.uno(['hv_antiaerea', 'hv_canon', 'hv_antiaerea']), 0, 0, 3);
        C.enAnillo('hv_sacos', 4, 7, null, 1.0);
        if (C.tal(0.6)) C.enAnillo('hv_municion', 6, 12);
        if (C.tal(0.5)) C.enAnillo('hv_crateres', 12, 24);
        if (C.tal(0.4)) C.enAnillo('hv_tienda_mando', 12, 22);
    },

    control(C) {
        const f = frente(C);
        C.ponCerca('hv_caseta_control', 0, 0, 3, f.a);
        if (C.tal(0.7)) C.enAnillo('hv_torre_vigia', 8, 14);
        C.enAnillo('hv_sacos', 5, 10);
        if (C.tal(0.5)) C.enAnillo('hv_tienda_mando', 12, 20);
        if (C.tal(0.5)) C.enAnillo('hv_blindado', 10, 18);
        if (C.tal(0.5)) linea(C, f, 18);
        if (C.tal(0.4)) C.enAnillo('hv_bandera', 6, 12);
    },

    mech(C) {
        C.ponCerca(C.uno(['hv_mech_a', 'hv_mech_b', 'hv_mech_b']), 0, 0, 3);
        if (C.tal(0.6)) C.enAnillo('hv_mech_pierna', 10, 22);
        C.enAnillo('hv_crateres', 10, 24, null, C.entre(0.8, 1.2));
        if (C.tal(0.5)) C.enAnillo(C.uno(['hv_tanque_b', 'hv_torreta_suelta']), 14, 28);
    },
};
