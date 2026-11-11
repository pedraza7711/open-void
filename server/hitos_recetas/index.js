/**
 * LAS RECETAS DE MONTAJE DE LOS HITOS (hitos.js)
 *
 * Una receta coloca las piezas de un tipo de hito con el colocador (hitos_colocador.js): C.pon,
 * C.ponCerca, C.enAnillo, C.uno, C.tal, C.entre. Cada familia de kit tiene su archivo
 * (naufragios.js, antenas.js...) que exporta { <tipo>: (C, h) => {...} } y SOLO se usa cuando su
 * kit esta exportado (server/hitos_kits/<familia>.json). Mientras no, la receta PROVISIONAL de su
 * familia con el kit de las ruinas (ru_), para que haya algo que ver y probar desde el principio.
 */
'use strict';

const fs = require('fs');
const path = require('path');
const Tipos = require('../hitos_tipos');

const PROVISIONAL = {
    hn: (C) => {
        C.ponCerca(C.uno(['ru_casco_a', 'ru_casco_b', 'ru_casco_c', 'ru_proa']), 0, 0, 6);
        if (C.tal(0.6)) C.enAnillo('ru_ala', 8, 20);
        if (C.tal(0.5)) C.enAnillo('ru_motor', 8, 22);
        C.pon('ru_surco', 0, -14, C.entre(0, 6.28), 0.7);
        for (let i = 0; i < 3; i++) C.enAnillo('ru_placas', 4, 30);
    },
    ha: (C) => {
        C.ponCerca(C.uno(['ru_mastil_roto', 'ru_radomo', 'ru_torre_extraccion']), 0, 0, 4);
        if (C.tal(0.6)) C.enAnillo('ru_parabolica', 8, 18);
        if (C.tal(0.6)) C.enAnillo('ru_paneles', 10, 24);
        if (C.tal(0.7)) C.enAnillo('ru_garita', 8, 18);
        C.enAnillo('ru_baliza', 5, 16, null, 1.0);
    },
    hc: (C) => {
        C.ponCerca('ru_campamento', 0, 0, 4);
        if (C.tal(0.6)) C.enAnillo('ru_vehiculo', 8, 18);
        for (let i = 0; i < 2; i++) C.enAnillo(C.uno(['ru_bidones', 'ru_cajas']), 5, 16);
        if (C.tal(0.5)) C.enAnillo('ru_cartel', 14, 24);
    },
    hm: (C) => {
        C.ponCerca(C.uno(['ru_tolva', 'ru_silo_a', 'ru_torre_extraccion']), 0, 0, 4);
        if (C.tal(0.6)) C.enAnillo('ru_cinta', 10, 20);
        if (C.tal(0.6)) C.enAnillo('ru_tuberias', 10, 26);
        for (let i = 0; i < 2; i++) C.enAnillo(C.uno(['ru_vigas', 'ru_bidones']), 6, 22);
    },
    hx: (C) => {
        const n = 4 + Math.floor(C.entre(0, 5));
        const r = C.entre(10, 18);
        for (let i = 0; i < n; i++) {
            const a = (i / n) * Math.PI * 2;
            C.pon(C.uno(['ru_muro_a', 'ru_muro_b', 'ru_muro_c']), Math.cos(a) * r, Math.sin(a) * r, a, C.entre(0.8, 1.2));
        }
        C.ponCerca('ru_rocas_a', 0, 0, 3, null, C.entre(1.4, 2.2));
    },
    hg: (C) => {
        C.ponCerca(C.uno(['ru_rocas_a', 'ru_rocas_b']), 0, 0, 4, null, C.entre(2.5, 4.0));
        for (let i = 0; i < 4; i++) C.enAnillo(C.uno(['ru_rocas_a', 'ru_rocas_b']), 10, 40, null, C.entre(0.8, 2.0));
    },
    hv: (C) => {
        C.ponCerca(C.uno(['ru_vehiculo', 'ru_garita', 'ru_contenedor_a']), 0, 0, 4);
        for (let i = 0; i < 3; i++) C.enAnillo('ru_valla', 10, 22);
        for (let i = 0; i < 2; i++) C.enAnillo(C.uno(['ru_cajas', 'ru_escombros_a']), 5, 20);
    },
    hs: (C) => {
        C.ponCerca(C.uno(['ru_modulo_a', 'ru_modulo_b']), 0, 0, 4);
        C.enAnillo('ru_baliza', 6, 14, null, 1.0);
        if (C.tal(0.6)) C.enAnillo('ru_paneles', 8, 18);
        if (C.tal(0.5)) C.enAnillo('ru_parabolica', 8, 18);
    },
};

// Las recetas de verdad de cada familia, si su archivo existe.
const DE_FAMILIA = {};
for (const [pre, fam] of Object.entries(Tipos.KITS)) {
    const f = path.join(__dirname, fam + '.js');
    if (fs.existsSync(f)) DE_FAMILIA[pre] = require(f);
}

/** Monta el hito `h` con el colocador `C`: su receta si su kit ya existe, si no la provisional. */
function monta(h, C, kit) {
    const fam = DE_FAMILIA[h.kit];
    const receta = fam && kit.familias.has(h.kit + '_') ? fam[h.tipo] : null;
    if (receta) receta(C, h);
    else PROVISIONAL[h.kit](C, h);
    // Nunca vacio: si la ladera no dejo poner nada, al menos un monton de rocas.
    if (!C.piezas.length) C.pon('ru_rocas_a', 0, 0, 0, 1.0) || C.ponCerca('ru_rocas_b', 0, 0, 20, null, 1.0, 30);
}

module.exports = { monta, PROVISIONAL };
