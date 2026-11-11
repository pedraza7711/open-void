'use strict';
/**
 * EL VIENTO QUE SIENTE LA NAVE (servidor)
 *
 * El viento de cada planeta es el MISMO que levanta el oleaje: la cuenta de
 * client/scripts/OlasMar.gd (viento y ejes), por ventanas del reloj y con
 * sus temporales, sin un mensaje de red. Aqui se le da forma para el vuelo:
 *
 *   - direccion: el eje de viento del planeta llevado al plano del sitio;
 *   - fuerza: menos pegado al suelo y algo mas arriba; mas en un gaseoso y
 *     en las tormentas de las comarcas (clima.js);
 *   - rafagas (desviacion tipica, m/s): mas cerca del suelo, con mas viento
 *     y con tormenta. El dibujo de las rafagas lo pone ifcs.js (rafaga()).
 *
 * La MISMA cuenta en client/scripts/PrediccionVuelo.gd (_viento): si no
 * coinciden, la prediccion corrige contra el servidor a cada paquete.
 */
const Ajustes = require('./ajustes');

const VENTANA_MAR = 1200;
const PROB_TEMPORAL = 0.08;
const VIENTO_MIN = 3.0;
const VIENTO_MAX = 26.0;

function fposmod(a, b) {
    const r = a % b;
    return r < 0 ? r + b : r;
}

function hash(x) {
    return fposmod(Math.sin(x * 12.9898) * 43758.5453, 1.0);
}

function lerp(a, b, t) {
    return a + (b - a) * t;
}

function suave(a, b, x) {
    const t = Math.min(Math.max((x - a) / (b - a), 0), 1);
    return t * t * (3 - 2 * t);
}

function _ventana(w, semilla, base) {
    if (hash(w * 0.71 + semilla * 0.29 + 5.3) < Ajustes.valor('mar_prob_temporal')) {
        return lerp(17.0, 25.0, hash(w * 2.13 + semilla * 0.07 + 3.9));
    }
    return base * lerp(0.55, 1.45, hash(w * 1.37 + semilla * 0.113 + 0.9));
}

/** Viento sobre el mar (m/s) de un planeta en un instante: OlasMar.viento. */
function vientoMar(semilla, tUnix) {
    const forzado = Number(process.env.MAR_VIENTO);
    if (process.env.MAR_VIENTO && Number.isFinite(forzado)) return Math.min(Math.max(forzado, 0.5), 40);
    const base = lerp(5.5, 12.0, hash(semilla * 0.731 + 0.17));
    const v = Ajustes.valor('mar_ventana_s');
    const w = Math.floor(tUnix / v);
    const fase = suave(0, 1, fposmod(tUnix, v) / v);
    const u = lerp(_ventana(w, semilla, base), _ventana(w + 1, semilla, base), fase);
    return Math.min(Math.max(u, Ajustes.valor('mar_viento_min')), Ajustes.valor('mar_viento_max'));
}

/** Eje del viento del planeta (unitario, espacio del planeta): OlasMar.ejes()[0]. */
function eje(semilla) {
    const a = hash(semilla * 0.519 + 3.3) * Math.PI * 2;
    const b = (hash(semilla * 0.871 + 1.7) - 0.5) * 1.0;
    const x = Math.cos(a) * Math.cos(b), y = Math.sin(b), z = Math.sin(a) * Math.cos(b);
    const l = Math.sqrt(x * x + y * y + z * z) || 1;
    return [x / l, y / l, z / l];
}

/**
 * El viento en un sitio: {x, y, z} (m/s, mundo) y `rafaga` (m/s).
 *
 *   semilla    la del terreno del planeta
 *   n          direccion unitaria del sitio desde el centro [x, y, z]
 *   alt        metros sobre el suelo
 *   tUnix      reloj del servidor (s)
 *   gas        true en un gaseoso
 *   tormenta   0..1: lo fuerte del episodio de la comarca (clima.js)
 */
function en(semilla, n, alt, tUnix, gas, tormenta) {
    const U = vientoMar(semilla, tUnix);
    const w = eje(semilla);
    const d = w[0] * n[0] + w[1] * n[1] + w[2] * n[2];
    let tx = w[0] - n[0] * d, ty = w[1] - n[1] * d, tz = w[2] - n[2] * d;
    const tl = Math.sqrt(tx * tx + ty * ty + tz * tz);
    // Donde el eje queda vertical (sus dos "polos") el viento se calma: sin
    // eso daria la vuelta de golpe al cruzarlos.
    if (tl > 1e-6) {
        tx /= tl; ty /= tl; tz /= tl;
    } else {
        tx = 0; ty = 0; tz = 0;
    }
    const a = Math.max(0, alt);
    const tor = Math.min(Math.max(tormenta || 0, 0), 1);
    const perfil = (0.55 + 0.45 * suave(0, 250, a)) * (1 + a / 2500);
    const fuerza = U * perfil * suave(0, 0.25, tl) * (gas ? 1.6 : 1) * (1 + 0.8 * tor) * Ajustes.valor('aire_viento');
    const rafaga = Ajustes.valor('aire_turbulencia') * 1.6 * (0.35 + 0.65 * Math.exp(-a / 350))
        * (0.5 + U / 16) * (1 + 1.6 * tor) * (gas ? 1.5 : 1);
    return { x: tx * fuerza, y: ty * fuerza, z: tz * fuerza, rafaga, U };
}

module.exports = { hash, vientoMar, eje, en, VENTANA_MAR, PROB_TEMPORAL, VIENTO_MIN, VIENTO_MAX };
