/**
 * ============================================================
 *  TORRE DE CONTROL: CARPETAS Y AJUSTES
 *
 *  Como la IA de la nave (ia_nave/config.js), todo en data/torre:
 *
 *    voz/          lo que dice la torre, generado con F5-TTS (cache por hash).
 *    config.json   ajustes (voz, radios de la zona...). Lo puede escribir el
 *                  admin; el servidor lo relee cuando cambia.
 *    estado.json   lo ultimo que ha dicho y a quien, para el panel.
 * ============================================================
 */

const fs = require('fs');
const path = require('path');
const { DATA } = require('../rutas.js');

const DIR = path.join(DATA, 'torre');
const DIRS = { voz: path.join(DIR, 'voz') };
const ARCHIVOS = {
    config: path.join(DIR, 'config.json'),
    estado: path.join(DIR, 'estado.json'),
};

const POR_DEFECTO = {
    encendida: true,
    f5Url: 'http://127.0.0.1:8000',
    // La voz que eligio el usuario para el control de trafico.
    voz: 'cintia',
    velocidad: 1.0,
    pasos: 32,
    semilla: 2718,
    // Espacio controlado de cada ciudad: distancia sobre la superficie desde
    // el centro de la cubierta y altura sobre ella.
    zonaM: 8000,
    techoM: 5000,
    // Salir del espacio controlado: un poco mas lejos que entrar, para que
    // quien vuela por el borde no oiga contacto-salida-contacto.
    salidaM: 9500,
    // Zona de la plataforma: quien baja aqui sin permiso recibe un aviso.
    plataformaM: 450,
    plataformaAltoM: 300,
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
    fs.mkdirSync(path.dirname(ruta), { recursive: true });
    const tmp = ruta + '.' + process.pid + '.tmp';
    fs.writeFileSync(tmp, JSON.stringify(datos, null, 1));
    fs.renameSync(tmp, ruta);
    mirado = 0;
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
        zonaM: num(b.zonaM, D.zonaM, 1000, 50000),
        techoM: num(b.techoM, D.techoM, 500, 30000),
        salidaM: num(b.salidaM, D.salidaM, 1000, 60000),
        plataformaM: num(b.plataformaM, D.plataformaM, 100, 3000),
        plataformaAltoM: num(b.plataformaAltoM, D.plataformaAltoM, 50, 3000),
    };
}

// Como mucho un stat por segundo: lo consultan cada frase del pregrabado y cada
// tic (antes era un statSync por llamada; tests/arbitro_rendimiento.js).
// Lo que escribe este proceso (escribeJson) se ve al momento.
let cache = null;
let mtime = -1;
let mirado = 0;
function lee() {
    const ahora = Date.now();
    if (cache && ahora - mirado < 1000) return cache;
    mirado = ahora;
    let m = 0;
    try { m = fs.statSync(ARCHIVOS.config).mtimeMs; } catch (e) { /* sin archivo: por defecto */ }
    if (cache && m === mtime) return cache;
    mtime = m;
    cache = normaliza(m ? leeJson(ARCHIVOS.config, {}) : {});
    return cache;
}


module.exports = { DIR, DIRS, ARCHIVOS, POR_DEFECTO, asegura, lee, normaliza, leeJson, escribeJson };
