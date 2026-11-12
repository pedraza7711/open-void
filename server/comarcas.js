'use strict';
/**
 * LAS COMARCAS, EN EL SERVIDOR
 *
 * La misma cuenta que client/scripts/BiomasExtra.gd (y su shader,
 * biomas_extra.gdshaderinc): que comarca hay en cada direccion de un planeta.
 * Hasta el 16/10/2026 era solo visual; ahora decide el nombre del bioma que
 * ve el piloto, el mineral de los yacimientos y de la mineria a pie de
 * comarca, el estilo de los pueblos y el decorado de las carreras.
 *
 * Que comarcas lleva cada planeta lo sortea receta_planeta.js
 * (`perfil.comarcas`). Los planetas hechos a mano con `biomasExtra` y sin
 * perfil llevan el reparto de siempre: las cinco viejas, 48 regiones.
 *
 * PARIDAD: el tipo de cada region sale de aritmetica entera (mezcla) y la
 * forma de las regiones de sin/cos/sqrt/exp en doble precision, igual que en
 * GDScript. Cambiar algo aqui sin cambiarlo alli separa lo que ve el piloto
 * de lo que decide el servidor. Lo comprueba tests/comarcas_paridad.js.
 */

// En el orden de BiomasExtra.CLAVES y ComarcasCatalogo.C.
const CLAVES = ['sabana', 'pantano', 'pradera', 'setas', 'aurora',
    'otono', 'taiga', 'oasis', 'salar', 'dunas_rojas', 'pedregal',
    'tundra', 'hielo_azul', 'geiseres', 'bosque_nevado',
    'ceniza', 'azufre', 'lava', 'basalto', 'bandas', 'canon_verde',
    'cristales', 'luminosa'];
const NT = CLAVES.length;
const AURORA = 4;

const ESPACIADO = 20000.0;
const TRANSICION = 1500.0;
const N_MIN = 32;
const N_MAX = 320;
const LISTA_MAX = 8;
const HUECOS_MAX = 6;
const THETA_48 = 0.511663;
const POLAR = 0.62;

// Lo que el piloto ve (currentBiome) y, en las comarcas de roca, el mineral
// que dan sus yacimientos y la mineria a pie. Las de vegetacion no tienen
// mineral propio: alli manda el bioma de roca de siempre (altura y latitud).
// `nieve`: comarca de nieve (los pueblos que caen en ella son de la nieve).
const INFO = {
    sabana: { nombre: 'Sabana' },
    pantano: { nombre: 'Pantano' },
    pradera: { nombre: 'Pradera' },
    setas: { nombre: 'Bosque de Setas' },
    aurora: { nombre: 'Dunas de la Aurora', nieve: true },
    otono: { nombre: 'Bosque Otoñal' },
    taiga: { nombre: 'Taiga' },
    oasis: { nombre: 'Oasis' },
    salar: { nombre: 'Salar', ore: 'Salmuera',
        nombres: ['Costra de Salmuera', 'Salar de Litio', 'Laguna de Salmuera'] },
    dunas_rojas: { nombre: 'Dunas Rojas', ore: 'Corindón',
        nombres: ['Duna Roja de Corindón', 'Hondonada de Corindón Rojo'] },
    pedregal: { nombre: 'Pedregal', ore: 'Feldespato',
        nombres: ['Pedregal de Feldespato', 'Canchal de Feldespato'] },
    tundra: { nombre: 'Tundra' },
    hielo_azul: { nombre: 'Hielo Azul', ore: 'Agua Pesada', nieve: true,
        nombres: ['Lente de Hielo Azul', 'Glaciar Azul de Agua Pesada'] },
    geiseres: { nombre: 'Campo de Géiseres', ore: 'Agua Pesada', nieve: true,
        nombres: ['Géiser de Agua Pesada', 'Poza Termal Pesada'] },
    bosque_nevado: { nombre: 'Bosque Nevado', nieve: true },
    ceniza: { nombre: 'Llanura de Ceniza', ore: 'Corindón',
        nombres: ['Lecho de Ceniza con Corindón', 'Ceniza de Corindón'] },
    azufre: { nombre: 'Campo de Azufre', ore: 'Piroxeno',
        nombres: ['Chimenea Sulfurosa de Piroxeno', 'Costra de Azufre y Piroxeno'] },
    lava: { nombre: 'Campo de Lava', ore: 'Piroxeno',
        nombres: ['Colada de Piroxeno', 'Tubo de Lava de Piroxeno'] },
    basalto: { nombre: 'Coladas de Basalto', ore: 'Feldespato',
        nombres: ['Columnata de Feldespato', 'Colada Basáltica de Feldespato'] },
    bandas: { nombre: 'Estratos', ore: 'Corindón',
        nombres: ['Estrato de Corindón', 'Bandas de Corindón'] },
    canon_verde: { nombre: 'Cañón Verde' },
    cristales: { nombre: 'Campo de Cristales', ore: 'Cristal Abisal',
        nombres: ['Geoda de Cristal Abisal', 'Campo de Cristales Abisales'] },
    luminosa: { nombre: 'Selva Luminosa' },
};

function alcance(n, k) {
    const theta = Math.sqrt(4.0 * Math.PI / n);
    return Math.sqrt(Math.pow(0.7 * theta, 2.0) + 24.0 / k);
}

function defecto() {
    return { n: 48, k: 180.0, f: 1.0, huecos: [0, 1, 2, 3, 4], lista: [0, 1, 2, 3], polar: 4,
        s: 0, libre: 20, alcance: alcance(48, 180.0) };
}

// roundi de GDScript: la mitad, lejos del cero.
const roundi = (x) => (x < 0 ? -Math.round(-x) : Math.round(x));

/** BiomasExtra.registra: la config de un planeta a partir de `perfil.comarcas`. */
function config(radio, comarcas) {
    const n = Math.min(N_MAX, Math.max(N_MIN, roundi(4.0 * Math.PI * Math.pow(Math.max(radio, 1.0) / ESPACIADO, 2.0))));
    const theta = Math.sqrt(4.0 * Math.PI / n);
    const k = 2.0 * radio / (TRANSICION * theta);
    const c = { n, k, f: THETA_48 / theta, alcance: alcance(n, k), huecos: [], lista: [], polar: -1,
        s: Math.trunc(Number(comarcas.semilla) || 0), libre: Math.trunc(comarcas.libre == null ? 20 : Number(comarcas.libre)) };
    const hueco = (t) => {
        let h = c.huecos.indexOf(t);
        if (h < 0 && c.huecos.length < HUECOS_MAX) {
            c.huecos.push(t);
            h = c.huecos.length - 1;
        }
        return h;
    };
    const polar = comarcas.polar;
    const tieneP = polar !== undefined && polar !== null;
    if (tieneP && CLAVES.indexOf(String(polar)) >= 0) c.polar = hueco(CLAVES.indexOf(String(polar)));
    for (const id of Array.isArray(comarcas.tipos) ? comarcas.tipos : []) {
        const t = CLAVES.indexOf(String(id));
        if (t < 0) continue;
        if (t === AURORA && !tieneP) {
            if (c.polar < 0) c.polar = hueco(t);
            continue;
        }
        const h = hueco(t);
        if (h >= 0 && c.lista.length < LISTA_MAX) c.lista.push(h);
    }
    return c;
}

function mezcla(i, s) {
    let h = (i * 7919 + s * 104729 + 12345) % 46337;
    h = (h * h + 7) % 46337;
    return (h * 31 + i) % 46337;
}

function centro(i, semilla, n) {
    const z = 1.0 - 2.0 * (i + 0.5) / n;
    const r = Math.sqrt(Math.max(1.0 - z * z, 0.0));
    const a = i * 2.399963 + semilla * 1.7;
    return [r * Math.cos(a), z, r * Math.sin(a)];
}

/** El tipo (indice de CLAVES) de la region i, o -1. */
function tipo(i, cen, c) {
    const h = mezcla(i, c.s);
    if (h % 100 < c.libre) return -1;
    const h2 = Math.floor(h / 100);
    let hu;
    if (Math.abs(cen[1]) > POLAR) hu = c.polar >= 0 && h2 % 2 === 0 ? c.polar : -1;
    else hu = c.lista.length === 0 ? -1 : c.lista[h2 % c.lista.length];
    return hu >= 0 ? c.huecos[hu] : -1;
}

function alabeo(n, semilla, f) {
    const a = 0.06 / f, b = 0.018 / f;
    const q = [
        n[0] + Math.sin(n[1] * 9.0 * f + semilla) * a + Math.sin(n[2] * 31.0 * f + semilla * 2.1) * b,
        n[1] + Math.sin(n[2] * 11.0 * f + semilla * 1.3) * a + Math.sin(n[0] * 29.0 * f + semilla * 0.4) * b,
        n[2] + Math.sin(n[0] * 10.0 * f + semilla * 0.7) * a + Math.sin(n[1] * 33.0 * f + semilla * 1.9) * b,
    ];
    const l = Math.sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2]) || 1;
    return [q[0] / l, q[1] / l, q[2] / l];
}

// Centros y tipos por planeta (las regiones no cambian nunca).
const cache = new Map();

function preparada(semilla, c) {
    const clave = `${semilla}|${c.n}|${c.s}|${c.libre}|${c.huecos.join(',')}|${c.lista.join(',')}|${c.polar}`;
    let p = cache.get(clave);
    if (!p) {
        const cen = [], tip = [];
        for (let i = 0; i < c.n; i++) {
            cen.push(centro(i, semilla, c.n));
            tip.push(tipo(i, cen[i], c));
        }
        p = { cen, tip };
        if (cache.size > 256) cache.clear();
        cache.set(clave, p);
    }
    return p;
}

/** BiomasExtra.pesos: el peso de cada tipo (NT) en la direccion unitaria `d`. */
function pesosCon(d, semilla, c) {
    const { cen, tip } = preparada(semilla, c);
    const q = alabeo(d, semilla, c.f);
    const w = new Array(NT).fill(0);
    let tot = 0.0;
    let dmax = -2.0;
    const fn = c.n;
    const zAlto = Math.min(q[1] + c.alcance, 1.0);
    const zBajo = Math.max(q[1] - c.alcance, -1.0);
    const i0 = Math.max(Math.floor((fn * (1.0 - zAlto) - 1.0) * 0.5), 0);
    const i1 = Math.min(Math.ceil((fn * (1.0 - zBajo) - 1.0) * 0.5), c.n - 1);
    for (let i = i0; i <= i1; i++) {
        const v = cen[i];
        const dd = q[0] * v[0] + q[1] * v[1] + q[2] * v[2];
        if (dd > dmax) {
            const esc = Math.exp((dmax - dd) * c.k);
            tot *= esc;
            for (const t of c.huecos) w[t] *= esc;
            dmax = dd;
        }
        const e = Math.exp((dd - dmax) * c.k);
        tot += e;
        if (tip[i] >= 0) w[tip[i]] += e;
    }
    if (tot > 0.0) for (const t of c.huecos) w[t] /= tot;
    return w;
}

/** La config del planeta, o null si no tiene comarcas. */
function configDe(planeta) {
    if (!planeta || planeta.gaseoso) return null;
    const pc = planeta.perfil && planeta.perfil.comarcas;
    if (pc && ((pc.tipos && pc.tipos.length) || pc.polar)) {
        if (!planeta._comarcasCfg || planeta._comarcasCfgDe !== pc) {
            Object.defineProperty(planeta, '_comarcasCfg', { value: config(planeta.radius || 7000.0, pc), writable: true, configurable: true, enumerable: false });
            Object.defineProperty(planeta, '_comarcasCfgDe', { value: pc, writable: true, configurable: true, enumerable: false });
        }
        return planeta._comarcasCfg;
    }
    return planeta.biomasExtra ? defecto() : null;
}

/** Los pesos de cada comarca (NT) en la direccion `d` del planeta, o null. */
function pesos(planeta, d) {
    const c = configDe(planeta);
    if (!c) return null;
    return pesosCon(d, planeta.terrainSeed || 0.0, c);
}

/** La comarca que manda en `d` (su id), o null: la misma regla que la flora (> 0,5). */
function en(planeta, d) {
    const w = pesos(planeta, d);
    if (!w) return null;
    let mejor = -1, wm = 0.5;
    for (let t = 0; t < NT; t++) {
        if (w[t] > wm) {
            wm = w[t];
            mejor = t;
        }
    }
    return mejor >= 0 ? CLAVES[mejor] : null;
}

/** Los centros y tipos de las regiones del planeta ({cen, tip}), o null si no tiene comarcas. */
function regiones(planeta) {
    const c = configDe(planeta);
    return c ? preparada(planeta.terrainSeed || 0.0, c) : null;
}

function info(id) {
    return INFO[id] || null;
}

module.exports = { CLAVES, NT, INFO, config, defecto, pesos, pesosCon, en, info, mezcla, centro, tipo, regiones };
