/**
 * RECETAS DE LAS INSTALACIONES EN USO (kit hf_, tools/blender_hitos_funcional_kit.py)  ·  10/11/2026
 *
 * Los satelites de los cumulos (sectores.js): lo que rodea a un pueblo segun su funcion. Son sitios
 * GRANDES (hasta ~95 m del centro, hitos.js RADIO_SITIO) y ordenados: el edificio principal en medio,
 * lo que le da servicio alrededor y, donde toca, piezas en fila (invernaderos, aerogeneradores) o en
 * corro (el muro del fortin). Se completan con maquinaria del kit de mineria (hm_).
 */
'use strict';

const { gira } = require('../hitos_colocador');

const TAU = Math.PI * 2;
const MAQUINAS = ['hm_volquete', 'hm_excavadora_a', 'hm_bulldozer', 'hm_grua_movil'];

/** `n` piezas en fila, separadas `paso`, con la fila girada `a` y desplazada (ox, oz). */
function fila(C, nom, n, paso, a, ox = 0, oz = 0, giro = a) {
    let hechas = 0;
    for (let i = 0; i < n; i++) {
        const [x, z] = gira((i - (n - 1) / 2) * paso, 0, a);
        if (C.pon(nom, ox + x, oz + z, giro, 1.0)) hechas++;
    }
    return hechas;
}

/**
 * Campos de cultivo en el anillo de fuera. Son piezas de suelo (se pisan con las demas: el colocador no
 * comprueba que choquen), asi que aqui se mira a mano que no caigan sobre un edificio ni sobre otro campo.
 */
function campos(C, n, h, r0 = 66, r1 = 80) {
    // En la nieve no se cultiva al aire: en su sitio, un invernadero mas.
    if (h && h.estilo === 'nieve') return C.enAnillo('hf_invernadero', 50, 72) ? 1 : 0;
    let hechos = 0;
    for (let i = 0; i < n * 12 && hechos < n; i++) {
        const t = C.entre(0, TAU), r = C.entre(r0, r1);
        const x = Math.cos(t) * r, z = Math.sin(t) * r;
        const choca = C.piezas.some((p) => Math.hypot(p.x - x, p.z - z) < (p.n === 'hf_campo' ? 32 : 27));
        if (!choca && C.pon('hf_campo', x, z, C.uno([0, Math.PI / 2]) + C.entre(-0.15, 0.15), 1.0)) hechos++;
    }
    return hechos;
}

/** Varias veces la misma pieza en un anillo. */
function varias(C, nom, n, r0, r1) {
    for (let i = 0; i < n; i++) C.enAnillo(nom, r0, r1);
}

module.exports = {
    // ------------------------------------------------------------ mineria
    planta_mineral(C) {
        const a = C.entre(0, TAU);
        C.ponCerca('hf_planta_mineral', 0, 0, 5, a, 1.0);
        C.enAnillo('hf_cinta', 26, 44);
        C.enAnillo('hf_tolva_carga', 24, 48);
        varias(C, 'hf_acopio', 2, 34, 70);
        C.enAnillo('hm_depositos', 22, 50);
        varias(C, 'hm_caseta_obra', 2, 20, 60);
        for (let i = 0; i < 3; i++) C.enAnillo(C.uno(MAQUINAS), 20, 75);
        C.enAnillo('hf_contenedores', 30, 70);
    },

    cargadero(C) {
        C.ponCerca('hf_tolva_carga', 0, 0, 4);
        C.enAnillo('hf_cinta', 16, 30);
        varias(C, 'hf_acopio', 3, 26, 68);
        C.enAnillo('hf_pista', 34, 70);
        varias(C, 'hf_contenedores', 2, 22, 60);
        for (let i = 0; i < 3; i++) C.enAnillo(C.uno(MAQUINAS), 14, 60);
        C.enAnillo('hm_caseta_obra', 16, 40);
    },

    // ------------------------------------------------------------ agricola
    granja(C, h) {
        const a = C.entre(0, TAU);
        C.ponCerca('hf_granero', 0, 0, 4, a, 1.0);
        C.enAnillo('hf_silos_grano', 20, 36);
        C.enAnillo('hf_casa', 24, 44);
        C.enAnillo('hf_cobertizo', 20, 44);
        C.enAnillo('hf_deposito_agua', 26, 44);
        campos(C, 4, h);
        if (C.tal(0.6)) C.enAnillo('hf_aerogenerador', 30, 46);
    },

    invernaderos(C, h) {
        const a = C.entre(0, TAU);
        // (la huella se mide como un circulo: a menos de 25 m el colocador no deja poner el siguiente)
        const n = 3 + Math.floor(C.entre(0, 1.99));
        fila(C, 'hf_invernadero', n, 25, a);
        C.enAnillo('hf_deposito_agua', 22, 44);
        C.enAnillo('hf_casa', 24, 46);
        C.enAnillo('hf_cobertizo', 24, 46);
        campos(C, 4, h);
    },

    // ------------------------------------------------------------ costa
    terminal_portuaria(C) {
        const a = C.entre(0, TAU);
        C.ponCerca('hf_grua_puerto', 0, 0, 4, a, 1.0);
        C.enAnillo('hf_almacen', 30, 55);
        varias(C, 'hf_contenedores', 4, 18, 70);
        C.enAnillo('hf_pista', 38, 72);
        C.enAnillo('hf_secadero', 34, 70);
        if (C.tal(0.6)) C.enAnillo('hf_tanques', 44, 72);
    },

    parque_tanques(C) {
        C.ponCerca('hf_tanques', 0, 0, 4);
        C.enAnillo('hf_tanques', 36, 56);
        C.enAnillo('hf_deposito_comb', 30, 60);
        C.enAnillo('hf_secadero', 34, 68);
        varias(C, 'hf_contenedores', 2, 24, 66);
        C.enAnillo('hf_casa', 40, 70);
        C.enAnillo('hm_tuberias', 18, 40);
    },

    // ------------------------------------------------------------ ciencia
    observatorio(C) {
        const a = C.entre(0, TAU);
        C.ponCerca('hf_cupula', 0, 0, 4, a, 1.0);
        C.enAnillo('hf_modulos_lab', 22, 42);
        C.enAnillo('hf_mastil_sensores', 30, 60);
        C.enAnillo('hf_pista', 38, 70);
        if (C.tal(0.6)) C.enAnillo('hf_cupula', 34, 62, null, 0.7);
        if (C.tal(0.6)) C.enAnillo('hf_radiotelescopio', 40, 72, null, 0.8);
        C.enAnillo('hf_contenedores', 26, 60);
    },

    radiotelescopio(C) {
        C.ponCerca('hf_radiotelescopio', 0, 0, 4);
        const a = C.entre(0, TAU);
        for (let i = 0; i < 3; i++) {
            const t = a + i * TAU / 3;
            C.pon('hf_radiotelescopio', Math.cos(t) * 46, Math.sin(t) * 46, C.entre(0, TAU), C.entre(0.6, 0.85));
        }
        C.enAnillo('hf_modulos_lab', 22, 36);
        C.enAnillo('hf_mastil_sensores', 60, 80);
        C.enAnillo('hf_pista', 62, 80);
    },

    // ------------------------------------------------------------ logistica
    centro_logistico(C) {
        const a = C.entre(0, TAU);
        C.ponCerca('hf_almacen', 0, 0, 4, a, 1.0);
        const [x, z] = gira(26, 0, a);
        C.pon('hf_almacen', x, z, a, 1.0) || C.enAnillo('hf_almacen', 30, 50);
        varias(C, 'hf_contenedores', 4, 26, 72);
        C.enAnillo('hf_pista', 44, 76);
        C.enAnillo('hf_deposito_comb', 36, 70);
        C.enAnillo('hf_torre_vigia', 30, 70);
    },

    estacion_servicio(C) {
        const a = C.entre(0, TAU);
        C.ponCerca('hf_deposito_comb', 0, 0, 4, a, 1.0);
        const [x, z] = gira(0, -30, a);
        C.pon('hf_pista', x, z, a, 1.0) || C.enAnillo('hf_pista', 26, 50);
        C.enAnillo('hf_tanques', 30, 56);
        C.enAnillo('hf_almacen', 36, 66);
        varias(C, 'hf_contenedores', 2, 22, 60);
        C.enAnillo('hf_casa', 30, 60);
    },

    // ------------------------------------------------------------ colonos
    caserio(C, h) {
        C.ponCerca('hf_casa', 0, 0, 4);
        varias(C, 'hf_casa', 2 + Math.floor(C.entre(0, 2.99)), 18, 48);
        C.enAnillo('hf_cobertizo', 18, 46);
        C.enAnillo('hf_deposito_agua', 24, 46);
        C.enAnillo('hf_aerogenerador', 30, 46);
        campos(C, 3, h);
        if (C.tal(0.5)) C.enAnillo('hf_granero', 26, 46);
    },

    parque_eolico(C) {
        const a = C.entre(0, TAU);
        fila(C, 'hf_aerogenerador', 5, 34, a);
        const [x, z] = gira(0, 34, a);
        fila(C, 'hf_aerogenerador', 4, 34, a, x, z);
        C.enAnillo('hf_casa', 20, 50);
        C.enAnillo('hf_cobertizo', 22, 54);
        C.enAnillo('hf_contenedores', 24, 60);
    },

    // ------------------------------------------------------------ frontera
    fortin(C) {
        C.ponCerca('hf_torre_vigia', 0, 0, 3);
        varias(C, 'hf_barracon', 2, 16, 36);
        C.enAnillo('hf_radar', 20, 42);
        C.enAnillo('hf_pista', 24, 44);
        C.enAnillo('hf_contenedores', 18, 44);
        // El muro: un corro de tramos a 62 m, con una puerta (dos huecos).
        const n = 24, r = 62, puerta = Math.floor(C.entre(0, n));
        for (let i = 0; i < n; i++) {
            if (i === puerta || i === (puerta + 1) % n) continue;
            const t = i * TAU / n;
            C.pon('hf_muro', Math.cos(t) * r, Math.sin(t) * r, t + Math.PI / 2, 1.0, 0.0);
        }
        const t = (puerta + 0.5) * TAU / n;
        C.pon('hf_torre_vigia', Math.cos(t - 0.22) * (r - 6), Math.sin(t - 0.22) * (r - 6), 0, 0.8);
    },

    puesto_radar(C) {
        C.ponCerca('hf_radar', 0, 0, 3);
        C.enAnillo('hf_radar', 26, 46, null, 0.8);
        C.enAnillo('hf_barracon', 18, 40);
        C.enAnillo('hf_torre_vigia', 24, 50);
        C.enAnillo('hf_mastil_sensores', 30, 60);
        varias(C, 'hf_contenedores', 2, 16, 50);
        const a = C.entre(0, TAU);
        fila(C, 'hf_muro', 5, 14.4, a, ...gira(0, 56, a));
        fila(C, 'hf_muro', 5, 14.4, a, ...gira(0, -56, a));
    },
};
