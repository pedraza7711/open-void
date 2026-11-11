/**
 * RECETAS DE MINERIA Y OBRA (kit hm_, tools/blender_hitos_mineria_kit.py)
 *
 * La boca o el pozo en medio y la explotacion alrededor: via con vagonetas que sale de la bocamina,
 * escombrera al lado, maquinaria aparcada (o abandonada a medio trabajo), oleoductos que cruzan.
 */
'use strict';

const { aLo } = require('../hitos_colocador');

/** Maquinas de obra al azar alrededor. */
function maquinas(C, n) {
    for (let i = 0; i < n; i++) C.enAnillo(C.uno(['hm_excavadora_a', 'hm_excavadora_b', 'hm_volquete', 'hm_bulldozer']), 12, 30);
}

module.exports = {
    bocamina(C) {
        const a = C.entre(0, Math.PI * 2);
        const fx = Math.sin(a), fz = -Math.cos(a);      // el frente (-Z de la pieza) girado a
        C.ponCerca(C.uno(['hm_bocamina_a', 'hm_bocamina_a', 'hm_bocamina_b']), 0, 0, 3, a);
        // la via sale de la boca y sigue por delante
        C.pon('hm_railes', fx * 12, fz * 12, aLo(fx, fz), 1.0, 0.0);
        if (C.tal(0.6)) C.pon('hm_railes', fx * 22, fz * 22, aLo(fx, fz) + C.entre(-0.1, 0.1), 1.0, 0.0);
        C.ponCerca(C.uno(['hm_vagoneta_a', 'hm_vagoneta_b']), fx * 15, fz * 15, 3);
        if (C.tal(0.5)) C.ponCerca('hm_vagoneta_a', fx * 20, fz * 20, 3);
        C.enAnillo('hm_escombrera', 18, 32, null, C.entre(0.6, 1.0));
        if (C.tal(0.5)) C.enAnillo('hm_caseta_obra', 12, 22);
        if (C.tal(0.3)) maquinas(C, 1);
    },

    pozo(C) {
        C.ponCerca('hm_castillete', 0, 0, 3);
        C.enAnillo('hm_torno', 12, 18);
        C.enAnillo('hm_escombrera', 18, 32, null, C.entre(0.5, 0.9));
        if (C.tal(0.6)) C.enAnillo('hm_tolva', 12, 24);
        if (C.tal(0.5)) C.enAnillo(C.uno(['hm_vagoneta_a', 'hm_vagoneta_b']), 6, 14);
        if (C.tal(0.4)) C.enAnillo('hm_depositos', 18, 30);
    },

    excavadora(C) {
        C.ponCerca(C.uno(['hm_excavadora_a', 'hm_excavadora_b']), 0, 0, 3);
        C.enAnillo('hm_escombrera', 10, 22, null, C.entre(0.4, 0.8));
        if (C.tal(0.6)) C.enAnillo(C.uno(['hm_volquete', 'hm_bulldozer']), 10, 22);
        if (C.tal(0.5)) C.enAnillo('hm_caseta_obra', 12, 22);
        if (C.tal(0.5)) C.enAnillo('hm_vallas', 8, 18);
    },

    grua(C) {
        const torre = C.tal(0.6);
        C.ponCerca(torre ? 'hm_grua_torre' : 'hm_grua_movil', 0, 0, 3);
        C.enAnillo('hm_estructura', 10, 20);
        if (C.tal(0.6)) C.enAnillo('hm_tuberias', 12, 24);
        C.enAnillo('hm_caseta_obra', 14, 26);
        C.enAnillo('hm_vallas', 8, 22);
        if (C.tal(0.5)) maquinas(C, 1);
    },

    oleoducto(C) {
        // El tubo cruza el sitio en linea recta; un tramo reventado en medio.
        const a = C.entre(0, Math.PI * 2);
        const dx = Math.cos(a), dz = Math.sin(a);
        const g = aLo(dx, dz);
        const roto = Math.floor(C.entre(-1, 2));
        for (let i = -3; i <= 3; i++) {
            const t = i * 12.2;
            C.pon(i === roto ? 'hm_oleoducto_roto' : 'hm_oleoducto_a', dx * t, dz * t, g, 1.0, 0.0);
        }
        if (C.tal(0.6)) C.enAnillo('hm_valvulas', 8, 16);
        if (C.tal(0.5)) C.enAnillo(C.uno(['hm_balancin', 'hm_depositos']), 14, 26);
        if (C.tal(0.4)) C.enAnillo('hm_balancin', 18, 30);
    },
};
