/**
 * AJUSTES DEL JUEGO
 *
 * Los numeros que se tocan a menudo para afinar el juego -volumenes, la estatica de la radio,
 * el realce de la torre...- sacados del codigo a un catalogo con nombre, explicacion, rango y
 * valor de fabrica. El mando de eventos (admin/, pestaña "Ajustes del juego") los enseña y los
 * cambia; aqui solo se guardan los que el admin ha tocado, en `data/ajustes.json`:
 *
 *     { "valores": { "radio_estatica": 0.5 } }
 *
 * El servidor relee ese archivo cuando cambia (se mira su fecha cada pocos segundos) y manda a
 * todos los pilotos conectados los valores nuevos (`s_ajustes`); los que entran despues los
 * reciben en `s_init`. Asi un cambio se oye en el juego al momento, sin reiniciar nada.
 *
 * AÑADIR UN AJUSTE: una entrada mas en server/ajustes/<area>.js y, en el codigo que lo use,
 *     cliente:   Ajustes.f("id", <de fabrica>)  /  Ajustes.i(...)  (client/scripts/Ajustes.gd)
 *     servidor:  Ajustes.valor('id')     (const Ajustes = require('./ajustes'))
 * `lado` dice quien lo usa: el mando lo enseña para que se sepa donde mirar.
 */
const fs = require('fs');
const path = require('path');
const { DATA } = require('./rutas.js');

const ARCHIVO = path.join(DATA, 'ajustes.json');

// CADA AJUSTE (en server/ajustes/<area>.js):
//   id        nombre unico, el que usa el codigo
//   grupo     titulo bajo el que sale en el mando
//   nombre    lo que se lee en el mando
//   explica   para quien no ha leido el codigo: que se nota distinto al subirlo o bajarlo
//   tipo      'numero' (deslizador con min/max/paso; por defecto) o 'si_no' (casilla)
//   unidad    lo que se pinta detras del numero ('dB', '×', 's', 'm/s'...)
//   defecto   el valor de fabrica, en la unidad del mando
//   lado      'servidor', 'cliente' o 'ambos': quien lo usa
//   archivo, c   (opcional) donde estaba la constante: tools/ajustes_cablea.js cambia sus usos
//                por la llamada a Ajustes. Con `mult`, el codigo usa valor*mult (p. ej. el mando
//                en segundos y el codigo en milisegundos).
//   tambien   (opcional) [{archivo, c, mult}] la misma constante repetida en el otro lado.
//   env       (opcional) variable de entorno de los bancos que, si esta puesta, manda sobre el mando.
// El catalogo esta repartido por areas en server/ajustes/*.js (cada archivo exporta una lista).
// El orden de los archivos es el de ORDEN_AREAS; los que no esten ahi van detras, por nombre.
const ORDEN_AREAS = ['vuelo', 'combate', 'mineria', 'economia', 'contratos', 'eventos', 'speeder', 'carreras', 'a_pie',
    'planetas', 'ciudades', 'bases', 'estaciones', 'npc', 'multijugador', 'mundo', 'radio', 'sonido', 'visual', 'rendimiento'];
const CATALOGO = (() => {
    const dir = path.join(__dirname, 'ajustes');
    const archivos = fs.readdirSync(dir).filter((f) => f.endsWith('.js'))
        .sort((a, b) => {
            const ia = ORDEN_AREAS.indexOf(a.slice(0, -3)), ib = ORDEN_AREAS.indexOf(b.slice(0, -3));
            return (ia < 0 ? 999 : ia) - (ib < 0 ? 999 : ib) || a.localeCompare(b);
        });
    const todos = [];
    const vistos = new Set();
    for (const f of archivos) {
        for (const a of require(path.join(dir, f))) {
            if (vistos.has(a.id)) throw new Error('[AJUSTES] id repetido: ' + a.id + ' (' + f + ')');
            vistos.add(a.id);
            todos.push(Object.assign({ tipo: 'numero', unidad: '', area: f.slice(0, -3) }, a));
        }
    }
    return todos;
})();

const POR_ID = new Map(CATALOGO.map((a) => [a.id, a]));

let _tocados = {};
let _mtime = -1;
let _mirado = 0;


/** El valor limpio para ese ajuste, o undefined si no vale. */
function limpia(id, v) {
    const a = POR_ID.get(id);
    if (!a) return undefined;
    if (a.tipo === 'si_no') return typeof v === 'boolean' ? v : undefined;
    const n = Number(v);
    if (v === null || v === '' || !isFinite(n)) return undefined;
    // Al paso mas cercano, para no guardar 0.30000000000000004.
    const redondo = Math.round((Math.min(a.max, Math.max(a.min, n)) - a.min) / a.paso) * a.paso + a.min;
    return Number(redondo.toFixed(6));
}


function leeArchivo() {
    try {
        const d = JSON.parse(fs.readFileSync(ARCHIVO, 'utf8'));
        const r = {};
        for (const [id, v] of Object.entries((d && d.valores) || {})) {
            const l = limpia(id, v);
            if (l !== undefined) r[id] = l;
        }
        return r;
    } catch (e) {
        if (e.code !== 'ENOENT') console.log('[AJUSTES] ajustes.json no se entiende: ' + e.message);
        return {};
    }
}


/** Relee si el archivo cambio. true si cambio algo. Como mucho una vez por segundo. */
function relee(forzar) {
    const ahora = Date.now();
    if (!forzar && ahora - _mirado < 1000) return false;
    _mirado = ahora;
    let mtime = 0;
    try { mtime = fs.statSync(ARCHIVO).mtimeMs; } catch (e) { mtime = 0; }
    if (mtime === _mtime) return false;
    _mtime = mtime;
    const antes = JSON.stringify(_tocados);
    _tocados = leeArchivo();
    return JSON.stringify(_tocados) !== antes;
}


function valor(id) {
    const a = POR_ID.get(id);
    // Los bancos de prueba aceleran tiempos con variables de entorno (NAVES_...): mandan sobre el
    // mando. Vienen en la unidad del codigo, asi que se pasan a la del mando dividiendo por `mult`.
    if (a && a.env && process.env[a.env] !== undefined && process.env[a.env] !== '') {
        const n = Number(process.env[a.env]);
        if (isFinite(n)) return n / (a.mult || 1);
    }
    relee();
    if (Object.prototype.hasOwnProperty.call(_tocados, id)) return _tocados[id];
    return a ? a.defecto : undefined;
}


/** Todos los valores en vigor: {id: valor}. Es lo que se manda al cliente. */
function valores() {
    relee();
    const r = {};
    for (const a of CATALOGO) r[a.id] = valor(a.id);
    return r;
}


/** Lo que el admin ha cambiado, tal cual (para marcar "editado" en el mando). */
function tocados() {
    relee(true);
    return Object.assign({}, _tocados);
}


/** Guarda un valor (o lo devuelve al de fabrica si `valor` es undefined). Lo usa el mando. */
function guarda(id, v) {
    if (!POR_ID.has(id)) return { ok: false, razon: 'Ese ajuste no existe.' };
    const todo = leeArchivo();
    if (v === undefined) {
        delete todo[id];
    } else {
        const l = limpia(id, v);
        if (l === undefined) return { ok: false, razon: 'Valor no válido.' };
        todo[id] = l;
    }
    fs.mkdirSync(path.dirname(ARCHIVO), { recursive: true });
    fs.writeFileSync(ARCHIVO + '.tmp', JSON.stringify({ valores: todo }, null, 2) + '\n');
    fs.renameSync(ARCHIVO + '.tmp', ARCHIVO);
    relee(true);
    return { ok: true, valor: Object.prototype.hasOwnProperty.call(todo, id) ? todo[id] : POR_ID.get(id).defecto };
}


/**
 * Mira el archivo cada `cadaMs` y, si cambio, llama a `alCambiar(valores())`. El servidor lo usa
 * para mandar `s_ajustes` a todos.
 */
function vigila(alCambiar, cadaMs) {
    relee(true);
    // Se compara con lo ultimo que se mando, no con "si cambio el archivo": el bucle del juego
    // pregunta por los ajustes a todas horas y puede releer el archivo antes que este vigilante.
    let ultimo = JSON.stringify(valores());
    const t = setInterval(() => {
        relee(true);
        const ahora = valores();
        const firma = JSON.stringify(ahora);
        if (firma === ultimo) return;
        ultimo = firma;
        alCambiar(ahora);
    }, cadaMs || 2000);
    if (t.unref) t.unref();
    return t;
}


module.exports = { CATALOGO, ARCHIVO, valor, valores, tocados, guarda, vigila, limpia };
