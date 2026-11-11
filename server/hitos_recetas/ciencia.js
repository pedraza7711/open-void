/**
 * RECETAS DE CIENCIA Y SOCORRO (kit hs_, tools/blender_hitos_ciencia_kit.py)
 *
 * Campamentos de la agencia: ordenados, con estacas de topografo y sensores repartidos lejos del
 * modulo; y socorros: una baliza que pide ayuda y lo poco que quedo alrededor.
 */
'use strict';

module.exports = {
    socorro(C) {
        C.ponCerca(C.uno(['hs_baliza_a', 'hs_baliza_b']), 0, 0, 3);
        const que = C.uno(['capsula', 'dron', 'nada']);
        if (que === 'capsula') C.enAnillo(C.uno(['hn_capsula_a', 'hn_capsula_b']), 8, 16);
        else if (que === 'dron') C.enAnillo(C.uno(['hs_dron_c', 'hs_dron_b']), 8, 16);
        if (C.tal(0.6)) C.enAnillo('hs_maletas', 4, 10);
        if (C.tal(0.4)) C.enAnillo('hn_paracaidas_b', 8, 16);
        if (C.tal(0.3)) C.enAnillo('hc_tienda_rota', 6, 12);
    },

    dron(C) {
        C.ponCerca(C.uno(['hs_dron_a', 'hs_dron_b', 'hs_dron_c']), 0, 0, 3);
        if (C.tal(0.5)) C.enAnillo('hs_dron_a', 8, 22);
        if (C.tal(0.4)) C.enAnillo('hs_maletas', 6, 14);
        if (C.tal(0.4)) C.enAnillo('hn_chapas', 4, 12);
    },

    muestreo(C) {
        C.ponCerca('hs_muestreo_a', 0, 0, 3);
        C.enAnillo('hs_testigos', 5, 10);
        C.pon('hs_estacas', C.entre(-8, 8), C.entre(-8, 8), C.entre(0, 6.28), C.entre(0.8, 1.2));
        if (C.tal(0.7)) C.enAnillo('hs_sensor_a', 14, 26);
        if (C.tal(0.5)) C.enAnillo('hs_maletas', 5, 12);
        if (C.tal(0.4)) C.enAnillo('hs_sensor_b', 10, 20);
    },

    laboratorio(C) {
        C.ponCerca(C.uno(['hs_lab_cupula', 'hs_lab_contenedor', 'hs_lab_tienda']), 0, 0, 3);
        if (C.tal(0.6)) C.enAnillo(C.uno(['hs_lab_tienda', 'hs_lab_contenedor']), 10, 18);
        C.enAnillo('hs_neveras', 7, 14);
        C.enAnillo(C.uno(['hs_antena_sat', 'hs_sensor_b']), 8, 16);
        if (C.tal(0.5)) C.enAnillo('hs_globo', 14, 24);
        if (C.tal(0.6)) C.enAnillo('hs_terminal', 6, 12);
        if (C.tal(0.5)) C.enAnillo('ha_generador_a', 12, 20);
        if (C.tal(0.4)) C.enAnillo('hs_sensor_a', 18, 30);
    },
};
