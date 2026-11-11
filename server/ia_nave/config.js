/**
 * ============================================================
 *  IA DE LA NAVE: CARPETAS Y AJUSTES
 *
 *  Todo vive en data/ia_nave, que comparten el servidor y el mando de
 *  eventos, igual que la radio:
 *
 *    voz/          lo que dice, generado con F5-TTS (cache por hash).
 *    config.json   ajustes generales (voz, pausas, etapas). Lo escribe el
 *                  admin; el servidor lo relee cuando cambia.
 *    frases.json   los momentos y sus frases, si el admin los ha tocado.
 *                  Sin el, las de fabrica (frases.js).
 *    pilotos.json  lo que la IA recuerda de cada capitan: contadores y
 *                  cuanto habla. Lo escribe el servidor.
 *    estado.json   lo ultimo que ha dicho a cada uno y como va el
 *                  pregrabado, para el panel. Tambien del servidor.
 * ============================================================
 */

const fs = require('fs');
const path = require('path');
const { DATA } = require('../rutas.js');
const Frases = require('./frases.js');

const DIR = path.join(DATA, 'ia_nave');
const DIRS = { voz: path.join(DIR, 'voz') };
const ARCHIVOS = {
    config: path.join(DIR, 'config.json'),
    frases: path.join(DIR, 'frases.json'),
    pilotos: path.join(DIR, 'pilotos.json'),
    estado: path.join(DIR, 'estado.json'),
};

const POR_DEFECTO = {
    encendida: true,
    f5Url: 'http://127.0.0.1:8000',
    // La voz que eligio el usuario para la IA.
    voz: 'CAMPO_SPA',
    velocidad: 1.0,
    pasos: 32,
    semilla: 4321,
    // Segundos minimos entre dos comentarios que no sean avisos urgentes.
    pausaSeg: 25,
    // Etapas de la relacion: a partir de cuantos despegues pasa a
    // familiar, y cuantos despegues Y entregas hacen falta para veterana.
    etapa2Vuelos: 5,
    etapa3Vuelos: 60,
    etapa3Entregas: 10,
    // Minutos de vuelo sin nada que comentar para que suelte algo de calma.
    calmaMin: 12,
};


function asegura() {
    for (const d of Object.values(DIRS)) fs.mkdirSync(d, { recursive: true });
}

function leeJson(ruta, porDefecto) {
    try {
        return JSON.parse(fs.readFileSync(ruta, 'utf8'));
    } catch (e) {
        return porDefecto;
    }
}

function escribeJson(ruta, datos) {
    _escrito++;
    fs.mkdirSync(path.dirname(ruta), { recursive: true });
    const tmp = ruta + '.' + process.pid + '.tmp';
    fs.writeFileSync(tmp, JSON.stringify(datos, null, 1));
    fs.renameSync(tmp, ruta);
}


function normaliza(bruto) {
    const b = bruto && typeof bruto === 'object' ? bruto : {};
    const num = (v, def, min, max) => {
        const n = Number(v);
        return v !== undefined && v !== null && v !== '' && isFinite(n) ? Math.min(max, Math.max(min, n)) : def;
    };
    const D = POR_DEFECTO;
    return {
        encendida: b.encendida === undefined ? D.encendida : !!b.encendida,
        f5Url: String(b.f5Url || D.f5Url).replace(/\/+$/, ''),
        voz: String(b.voz || D.voz).slice(0, 80),
        velocidad: num(b.velocidad, D.velocidad, 0.5, 1.5),
        pasos: Math.round(num(b.pasos, D.pasos, 8, 64)),
        semilla: Math.round(num(b.semilla, D.semilla, -1, 2147483647)),
        pausaSeg: num(b.pausaSeg, D.pausaSeg, 0, 3600),
        etapa2Vuelos: Math.round(num(b.etapa2Vuelos, D.etapa2Vuelos, 0, 10000)),
        etapa3Vuelos: Math.round(num(b.etapa3Vuelos, D.etapa3Vuelos, 0, 100000)),
        etapa3Entregas: Math.round(num(b.etapa3Entregas, D.etapa3Entregas, 0, 100000)),
        calmaMin: num(b.calmaMin, D.calmaMin, 1, 600),
    };
}


// Como mucho un stat por segundo: lo consultan cada frase del pregrabado y cada
// tic (antes era un statSync por llamada; tests/arbitro_rendimiento.js).
// Lo que escribe este proceso (escribeJson) se ve al momento.
let _escrito = 0;

/** Un archivo JSON releido solo si cambia, ya normalizado. */
function vigilado(ruta, norm) {
    let cache = null;
    let mtime = -1;
    let mirado = 0;
    let escrito = 0;
    return () => {
        const ahora = Date.now();
        if (cache && escrito === _escrito && ahora - mirado < 1000) return cache;
        mirado = ahora;
        escrito = _escrito;
        let m = 0;
        try { m = fs.statSync(ruta).mtimeMs; } catch (e) { /* sin archivo: por defecto */ }
        if (cache && m === mtime) return cache;
        mtime = m;
        cache = norm(m ? leeJson(ruta, {}) : {});
        return cache;
    };
}

const lee = vigilado(ARCHIVOS.config, normaliza);
const leeFrases = vigilado(ARCHIVOS.frases, Frases.normaliza);


module.exports = { DIR, DIRS, ARCHIVOS, POR_DEFECTO, asegura, lee, leeFrases, normaliza, leeJson, escribeJson };
