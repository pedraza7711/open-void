/**
 * RECETAS DE LOS CAMPAMENTOS (kit hc_, tools/blender_hitos_campamentos_kit.py)
 *
 * Cada gente monta distinto: los nomadas en corro alrededor del fuego y el mastil de banderas; los
 * prospectores en fila junto a su torre de sondeo; los chatarreros alrededor de su monton de desguace;
 * los cazadores al pie de la atalaya, con pieles y trampas. A veces el campamento esta abandonado: sin
 * fuego, con la tienda hundida.
 */
'use strict';

const { aFrente } = require('../hitos_colocador');

/** Tiendas en corro mirando al centro (radio r). */
function corro(C, tiendas, r0, r1) {
    const a0 = C.entre(0, Math.PI * 2);
    tiendas.forEach((t, i) => {
        const a = a0 + (i / tiendas.length) * Math.PI * 2 + C.entre(-0.3, 0.3);
        const r = C.entre(r0, r1);
        const x = Math.cos(a) * r, z = Math.sin(a) * r;
        C.pon(t, x, z, aFrente(-x, -z), C.entre(0.9, 1.1)) || C.enAnillo(t, r0, r1 + 6);
    });
}

const abandonado = (C) => C.tal(0.3);

module.exports = {
    nomadas(C) {
        const vacio = abandonado(C);
        if (!vacio) C.pon('hc_hoguera_a', 0, 0, C.entre(0, 6.28));
        const n = 2 + Math.floor(C.entre(0, 3));
        const tiendas = [];
        for (let i = 0; i < n; i++) tiendas.push(vacio && i === 0 ? 'hc_tienda_rota' : C.uno(['hc_yurta', 'hc_tienda_piel', 'hc_yurta', 'hc_tienda_b']));
        corro(C, tiendas, 9, 15);
        C.enAnillo('hc_mastil_banderas', 4, 8);
        if (C.tal(0.7)) C.enAnillo('hc_toldo_a', 6, 14);
        if (C.tal(0.5)) C.enAnillo('hc_horno', 6, 16);
        if (C.tal(0.5)) C.enAnillo('hc_carro', 14, 22);
        if (C.tal(0.6)) C.enAnillo(C.uno(['hc_tendedero', 'hc_cajas']), 10, 20);
    },

    prospectores(C) {
        C.ponCerca('hc_perforadora', 0, 0, 3);
        const a = C.entre(0, Math.PI * 2);
        const dx = Math.cos(a), dz = Math.sin(a);
        // las tiendas en fila a un lado
        const n = 1 + Math.floor(C.entre(0, 3));
        for (let i = 0; i < n; i++) {
            const t = 10 + i * 5;
            C.ponCerca(C.uno(['hc_cupula', 'hc_tienda_a', 'hc_cupula']), dx * t - dz * 8, dz * t + dx * 8, 2, a);
        }
        C.enAnillo('hc_toldo_b', 6, 12);
        if (C.tal(0.6)) C.enAnillo('hc_mesa', 5, 10);
        if (C.tal(0.6)) C.enAnillo('hc_antena_casera', 10, 18);
        if (C.tal(0.6)) C.enAnillo(C.uno(['hc_speeder', 'hc_carro']), 8, 18);
        if (!abandonado(C)) C.enAnillo('hc_hoguera_b', 6, 12);
        C.enAnillo('hc_cajas', 5, 14);
        if (C.tal(0.4)) C.enAnillo('hc_deposito_agua', 8, 16);
    },

    chatarreros(C) {
        C.ponCerca('hc_desguace', 0, 0, 3);
        if (C.tal(0.7)) C.enAnillo('hc_grua_casera', 8, 14);
        C.enAnillo('hc_banco_trabajo', 7, 13);
        C.enAnillo(C.uno(['hc_tienda_b', 'hc_tienda_a', 'hc_cupula']), 12, 18);
        if (C.tal(0.6)) C.enAnillo('hc_speeder', 8, 16);
        if (!abandonado(C)) C.enAnillo('hc_hoguera_b', 8, 14);
        if (C.tal(0.5)) C.enAnillo('hc_antena_casera', 12, 20);
        if (C.tal(0.6)) C.enAnillo('hc_desguace', 16, 26, null, C.entre(0.6, 0.8));
        if (C.tal(0.4)) C.enAnillo('hc_cajas', 6, 16);
    },

    cazadores(C) {
        C.ponCerca('hc_atalaya', 0, 0, 3);
        const vacio = abandonado(C);
        C.enAnillo(vacio ? 'hc_tienda_rota' : C.uno(['hc_tienda_piel', 'hc_tienda_a']), 8, 14);
        if (!vacio) C.enAnillo('hc_hoguera_a', 6, 12);
        C.enAnillo('hc_pieles', 8, 16);
        if (C.tal(0.7)) C.enAnillo('hc_trampas', 10, 20);
        C.enAnillo('hc_trofeo', 14, 22);
        if (C.tal(0.4)) C.enAnillo('hc_tendedero', 8, 14);
    },
};
