/**
 * ============================================================
 *  RADIO: CARPETAS Y AJUSTES
 *
 *  Todo vive en data/radio, la carpeta que comparten el servidor y el
 *  mando de eventos:
 *
 *    musica/        los temas (.mp3). El admin los sube; tambien se
 *                   pueden soltar a mano. El servidor la vuelve a mirar
 *                   cada minuto.
 *    cortinillas/   sintonias cortas que suenan antes de una noticia.
 *    voz/           lo que dice el locutor, generado con F5-TTS. Es una
 *                   cache: el nombre es un hash del texto y la voz.
 *    avisos/        comunicados que el admin quiere emitir YA (un JSON por
 *                   aviso, mismo patron que el buzon de eventos).
 *    config.json    los ajustes. Lo escribe el admin; el servidor lo
 *                   relee cuando cambia.
 *    biblioteca.json  indice de temas con su duracion. Lo escribe el
 *                   servidor, que es el unico que lo escribe.
 *    estado.json    que suena ahora, para el panel del admin. Tambien lo
 *                   escribe el servidor.
 * ============================================================
 */

const fs = require('fs');
const path = require('path');
const { DATA } = require('../rutas.js');

const DIR = path.join(DATA, 'radio');
const DIRS = {
    musica: path.join(DIR, 'musica'),
    cortinillas: path.join(DIR, 'cortinillas'),
    voz: path.join(DIR, 'voz'),
    avisos: path.join(DIR, 'avisos'),
};
const ARCHIVOS = {
    config: path.join(DIR, 'config.json'),
    biblioteca: path.join(DIR, 'biblioteca.json'),
    estado: path.join(DIR, 'estado.json'),
};

const POR_DEFECTO = {
    encendida: true,
    emisora: 'Radio Red Estelar',
    f5Url: 'http://127.0.0.1:8000',
    // La voz "radio" del usuario, recortada a 15 s y transcrita: la
    // original son 23 minutos sin texto, y F5 los recortaba y transcribia
    // en CADA frase (30 s por frase en vez de 5-10).
    voz: 'radio_locutor',
    // Pausado y siempre con la misma semilla: el mismo locutor todos los
    // dias, no uno distinto en cada frase.
    velocidad: 0.95,
    pasos: 32,
    semilla: 1234,
    // Cada cuanto, como poco, se recuerda el mismo evento activo.
    recordatorioMin: 10,
    // Probabilidad de que el locutor diga algo entre dos temas cuando no
    // hay nada que recordar.
    relleno: 0.35,
    // Temas que el admin ha apagado (por nombre de archivo).
    desactivados: [],
    // El orden de la lista del admin (por nombre de archivo). Los temas
    // que no estan aqui van detras, por titulo.
    orden: [],
    // true: al azar sin repetirse; false: en el orden de la lista.
    aleatorio: false,
    // Lo que hacen los pilotos -recompensas, agresiones, derribos, bodegas
    // perdidas- contado entre dos temas.
    sucesos: true,
    // Si los pilotos pueden mandar dedicatorias para que las lea el locutor.
    dedicatorias: true,
    // Cada cuantos minutos se da el boletin del mercado (0: nunca).
    boletinMin: 30,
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


/** Escritura atomica: temporal y renombrar, como el buzon. */
function escribeJson(ruta, datos) {
    fs.mkdirSync(path.dirname(ruta), { recursive: true });
    const tmp = ruta + '.' + process.pid + '.tmp';
    fs.writeFileSync(tmp, JSON.stringify(datos, null, 1));
    fs.renameSync(tmp, ruta);
    mirado = 0;
}


let cache = null;
let cacheMtime = -1;

// Como mucho un stat por segundo: lo consultan cada frase del pregrabado y cada
// tic (antes era un statSync por llamada; tests/arbitro_rendimiento.js).
// Lo que escribe este proceso (escribeJson) se ve al momento.
let mirado = 0;

/** Los ajustes, releidos solo si el archivo ha cambiado. */
function lee() {
    const ahora = Date.now();
    if (cache && ahora - mirado < 1000) return cache;
    mirado = ahora;
    let mtime = 0;
    try { mtime = fs.statSync(ARCHIVOS.config).mtimeMs; } catch (e) { /* sin archivo: por defecto */ }
    if (cache && mtime === cacheMtime) return cache;
    cacheMtime = mtime;
    cache = normaliza(leeJson(ARCHIVOS.config, {}));
    return cache;
}


/** Acota lo que venga del archivo: lo escribe una persona desde un formulario. */
function normaliza(bruto) {
    const b = bruto && typeof bruto === 'object' ? bruto : {};
    const num = (v, def, min, max) => {
        const n = Number(v);
        return v !== undefined && v !== null && v !== '' && isFinite(n) ? Math.min(max, Math.max(min, n)) : def;
    };
    const D = POR_DEFECTO;
    return {
        encendida: b.encendida === undefined ? D.encendida : !!b.encendida,
        emisora: String(b.emisora || D.emisora).slice(0, 60),
        f5Url: String(b.f5Url || D.f5Url).replace(/\/+$/, ''),
        voz: String(b.voz || D.voz).slice(0, 80),
        velocidad: num(b.velocidad, D.velocidad, 0.5, 1.5),
        pasos: Math.round(num(b.pasos, D.pasos, 8, 64)),
        semilla: Math.round(num(b.semilla, D.semilla, -1, 2147483647)),
        recordatorioMin: num(b.recordatorioMin, D.recordatorioMin, 3, 120),
        relleno: num(b.relleno, D.relleno, 0, 1),
        desactivados: Array.isArray(b.desactivados) ? b.desactivados.map(String).slice(0, 5000) : [],
        orden: Array.isArray(b.orden) ? b.orden.map(String).slice(0, 5000) : [],
        aleatorio: b.aleatorio === undefined ? D.aleatorio : !!b.aleatorio,
        sucesos: b.sucesos === undefined ? D.sucesos : !!b.sucesos,
        dedicatorias: b.dedicatorias === undefined ? D.dedicatorias : !!b.dedicatorias,
        boletinMin: num(b.boletinMin, D.boletinMin, 0, 240),
    };
}


module.exports = { DIR, DIRS, ARCHIVOS, POR_DEFECTO, asegura, lee, normaliza, leeJson, escribeJson };
