/**
 * ============================================================
 *  LOTES DE RECURSO
 *
 *  El mineral deja de ser todo igual. Cada sistema tiene, por clase de
 *  recurso (Feldespato, Helio-3, Sardina Estelar...), entre dos y cuatro
 *  LOTES vivos a la vez. Un lote tiene nombre propio y cinco atributos del
 *  1 al 1000:
 *
 *    pur  Pureza         calidad global; entra en casi todo
 *    dur  Dureza         casco, blindaje, patines
 *    con  Conductividad  laser, escudo, electronica
 *    ene  Energia        motor, combustible, celulas
 *    est  Estabilidad    cuanto aguanta la pieza antes de gastarse
 *
 *  Un lote vive entre 6 y 21 dias reales y tiene unas reservas: cuando se
 *  acaban o se le pasa el tiempo, desaparece para siempre y su hueco lo
 *  ocupa otro distinto. Lo decide una SEMILLA (sistema, clase, hueco,
 *  epoca), asi que los sistemas generados de la galaxia infinita no
 *  necesitan guardar nada para saber que lotes tienen: en
 *  data/lotes.json solo va lo que ya se ha tocado (lo gastado y quien lo
 *  descubrio).
 *
 *  LA BODEGA NO CAMBIA DE FORMATO. `ship.cargoHold = {clase: n}` sigue
 *  siendo la verdad de cuantas unidades hay, y todo el codigo viejo que lo
 *  lee sigue funcionando. Al lado va `ship.lotes = {clase: {loteId: n}}`,
 *  que dice de que lote es cada unidad. `reconcilia` los cuadra siempre que
 *  se miran: si alguien quito unidades sin pasar por aqui, se quitan de los
 *  peores lotes; si alguien puso unidades sin decir de donde, son del
 *  "lote comun" (todo a 300). Asi ningun camino viejo puede duplicar ni
 *  perder mineral por culpa de los lotes.
 *
 *  Funciones puras sobre datos salvo carga/guarda: se prueba con node sin
 *  levantar el juego (ver tests/lotes.js).
 * ============================================================
 */

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const { DATA } = require('./rutas');

const ARCHIVO = () => path.join(DATA, 'lotes.json');

const ATRIBUTOS = ['pur', 'dur', 'con', 'ene', 'est'];
const NOMBRES_ATRIBUTO = {
    pur: 'Pureza', dur: 'Dureza', con: 'Conductividad', ene: 'Energía', est: 'Estabilidad',
};

const DIA = 86400000;
// El origen de todas las cadenas de lotes. Antes de esto no habia lotes.
const T0 = Date.UTC(2026, 9, 1);
const DURACION_MIN_DIAS = 6;
const DURACION_MAX_DIAS = 21;
const RESERVAS_MIN = 4000;
const RESERVAS_MAX = 12000;
// Uno de cada treinta y tantos lotes trae un atributo muy por encima de su
// rango: es el que se anuncia por la radio y el que se busca.
const EXCEPCIONAL_PROB = 0.03;
const EXCEPCIONAL_EXTRA = 200;

// El lote de lo que no tiene origen: lo que ya habia en las bodegas antes de
// los lotes, y cualquier unidad que entre por un camino que no lo diga.
const COMUN = 'COMUN';
const ATTR_COMUN = { pur: 300, dur: 300, con: 300, ene: 300, est: 300 };

// Rangos por clase: lo que hace que cada recurso sirva para algo distinto.
// [min, max] de cada atributo.
const RANGOS = {
    'Feldespato':        { pur: [150, 650], dur: [300, 800], con: [50, 350], ene: [50, 300], est: [200, 700] },
    'Corindón':        { pur: [200, 700], dur: [200, 600], con: [300, 800], ene: [100, 400], est: [150, 600] },
    'Agua Pesada':     { pur: [300, 800], dur: [50, 250], con: [100, 400], ene: [400, 850], est: [200, 600] },
    'Piroxeno':       { pur: [300, 900], dur: [400, 900], con: [200, 600], ene: [200, 600], est: [300, 800] },
    'Salmuera':        { pur: [200, 600], dur: [50, 300], con: [400, 850], ene: [200, 500], est: [100, 450] },
    'Cristal Abisal':  { pur: [450, 950], dur: [100, 450], con: [500, 950], ene: [150, 500], est: [300, 750] },
    'Clatrato de Gas': { pur: [250, 700], dur: [50, 250], con: [100, 350], ene: [550, 950], est: [100, 400] },
    'Sardina Estelar': { pur: [200, 600], dur: [1, 80], con: [1, 80], ene: [250, 600], est: [50, 250] },
    'Atún de Plata':   { pur: [300, 750], dur: [1, 80], con: [1, 80], ene: [350, 700], est: [80, 300] },
    'Bacalao Polar':   { pur: [300, 800], dur: [1, 80], con: [1, 80], ene: [400, 750], est: [150, 400] },
    'Calamar Abisal':  { pur: [400, 900], dur: [1, 80], con: [50, 250], ene: [400, 850], est: [100, 350] },
    'Hidrógeno':       { pur: [300, 800], dur: [1, 50], con: [50, 200], ene: [500, 850], est: [50, 250] },
    'Helio-3':         { pur: [400, 950], dur: [1, 50], con: [150, 400], ene: [700, 1000], est: [200, 500] },
};
const RANGO_DEFECTO = { pur: [200, 700], dur: [200, 700], con: [200, 700], ene: [200, 700], est: [200, 700] };

const SILABAS = ['ka', 've', 'ru', 'na', 'tor', 'is', 'el', 'ma', 'sen', 'dra', 'li', 'o', 'ar', 'vel',
    'um', 'zan', 'qe', 'lo', 'mir', 'sa', 'ten', 'ix', 'bo', 'ra', 'nel', 'ce', 'dun', 'ya', 'gal', 'fe'];


// --- Azar con semilla ---

function hash(texto) {
    let h = 2166136261 >>> 0;
    const s = String(texto);
    for (let i = 0; i < s.length; i++) {
        h ^= s.charCodeAt(i);
        h = Math.imul(h, 16777619) >>> 0;
    }
    return h >>> 0;
}

function rng(semilla) {
    let a = hash(semilla) || 1;
    return function () {
        a = (a + 0x6D2B79F5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}


// --- Registro (lo unico que se guarda) ---

let estado = null;   // { version, lotes: { id: lote } }
let sucio = false;

function _vacio() {
    return { version: 1, lotes: {} };
}

function carga() {
    try {
        const d = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
        estado = (d && d.lotes && typeof d.lotes === 'object') ? d : _vacio();
    } catch (e) {
        estado = _vacio();
    }
    sucio = false;
    return estado;
}

function _estado() {
    if (!estado) carga();
    return estado;
}

function guarda(forzar = false) {
    if (!sucio && !forzar) return;
    const e = _estado();
    try {
        fs.mkdirSync(DATA, { recursive: true });
        const tmp = ARCHIVO() + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify(e));
        fs.renameSync(tmp, ARCHIVO());
        sucio = false;
    } catch (err) {
        console.error('[LOTES] no se pudo guardar:', err.message);
    }
}

let _intervalo = null;
function arranca() {
    _estado();
    if (_intervalo) return;
    _intervalo = setInterval(() => guarda(), 5000);
    if (_intervalo.unref) _intervalo.unref();
    process.on('exit', () => guarda());
}


// --- Generacion ---

function huecos(sistema, clase) {
    return 2 + (hash('huecos|' + sistema + '|' + clase) % 3);
}

/** La epoca de un hueco en el instante `ahora`: {i, nace, muere}. */
function epoca(sistema, clase, k, ahora) {
    const base = 'ep|' + sistema + '|' + clase + '|' + k;
    let ini = T0 - Math.floor(rng(base + '|off')() * DURACION_MAX_DIAS * DIA);
    for (let i = 0; i < 100000; i++) {
        const dur = Math.round((DURACION_MIN_DIAS + (DURACION_MAX_DIAS - DURACION_MIN_DIAS) * rng(base + '|' + i)()) * DIA);
        if (ini + dur > ahora) return { i, nace: ini, muere: ini + dur };
        ini += dur;
    }
    return { i: 0, nace: ini, muere: ini + DIA };
}

function idDe(sistema, clase, k, i) {
    const n = hash('id|' + sistema + '|' + clase + '|' + k + '|' + i).toString(36).toUpperCase();
    return 'L' + ('000000' + n).slice(-6);
}

function nombreDe(semilla) {
    const r = rng('nombre|' + semilla);
    const n = 2 + Math.floor(r() * 2);
    let s = '';
    for (let j = 0; j < n; j++) s += SILABAS[Math.floor(r() * SILABAS.length)];
    return s.charAt(0).toUpperCase() + s.slice(1);
}

/** Genera (sin registrar) el lote de ese hueco y esa epoca. */
function genera(sistema, clase, k, ep) {
    const id = idDe(sistema, clase, k, ep.i);
    const r = rng('attr|' + id + '|' + sistema + '|' + clase);
    const rangos = RANGOS[clase] || RANGO_DEFECTO;
    const attr = {};
    for (const a of ATRIBUTOS) {
        const [lo, hi] = rangos[a];
        attr[a] = Math.round(lo + (hi - lo) * r());
    }
    let excepcional = '';
    if (r() < EXCEPCIONAL_PROB) {
        excepcional = ATRIBUTOS[Math.floor(r() * ATRIBUTOS.length)];
        attr[excepcional] = Math.min(1000, attr[excepcional] + EXCEPCIONAL_EXTRA);
    }
    return {
        id, clase, sistema: String(sistema), k, i: ep.i,
        nombre: nombreDe(id),
        attr,
        excepcional,
        nace: ep.nace,
        muere: ep.muere,
        reservas: Math.round(RESERVAS_MIN + (RESERVAS_MAX - RESERVAS_MIN) * r()),
        gastado: 0,
        descubridor: '',
        descubridorToken: '',
        descubierto: 0,
    };
}

/** El lote registrado (o lo registra). */
function registra(l) {
    const e = _estado();
    if (!e.lotes[l.id]) {
        e.lotes[l.id] = l;
        sucio = true;
    }
    return e.lotes[l.id];
}

/** Los lotes vivos de esa clase en ese sistema, ahora. */
function vivos(sistema, clase, ahora = Date.now()) {
    const out = [];
    const n = huecos(sistema, clase);
    for (let k = 0; k < n; k++) {
        const ep = epoca(sistema, clase, k, ahora);
        const id = idDe(sistema, clase, k, ep.i);
        const l = _estado().lotes[id] || genera(sistema, clase, k, ep);
        if (l.gastado < l.reservas) out.push(l);
    }
    return out;
}

/**
 * El lote que da una fuente concreta (un yacimiento, una roca, un banco de
 * peces, una nube). La misma fuente da el mismo lote mientras este viva.
 * null si no queda ningun lote vivo de esa clase (se usa el comun).
 */
function loteParaFuente(sistema, clase, fuente, ahora = Date.now(), ambito = '') {
    if (sistema === undefined || sistema === null || !clase) return null;
    // Cada AMBITO tiene sus lotes: cada planeta los suyos y el espacio (los
    // cinturones) otros. Asi prospectar en un sitio u otro cambia lo que sale.
    const v = vivos(ambito ? sistema + '@' + ambito : sistema, clase, ahora);
    if (!v.length) return null;
    const l = v[hash('fuente|' + fuente) % v.length];
    return registra(l);
}

/** Info de un lote por id (o null). El comun es un lote como otro. */
function info(id) {
    if (!id || id === COMUN) {
        return { id: COMUN, clase: '', nombre: 'Común', attr: Object.assign({}, ATTR_COMUN), excepcional: '',
            nace: 0, muere: 0, reservas: 0, gastado: 0, descubridor: '' };
    }
    return _estado().lotes[id] || null;
}

function attrDe(id) {
    const l = info(id);
    return l ? l.attr : ATTR_COMUN;
}

/** Apunta lo extraido de un lote. Devuelve true si se acaba de agotar. */
function gasta(id, n) {
    const l = _estado().lotes[id];
    if (!l || !(n > 0)) return false;
    const antes = l.gastado;
    l.gastado = Math.min(l.reservas, l.gastado + n);
    sucio = true;
    return antes < l.reservas && l.gastado >= l.reservas;
}

/** Pone nombre al descubridor la primera vez. Devuelve true si es nuevo. */
function descubre(id, nombre, token, ahora = Date.now()) {
    const l = _estado().lotes[id];
    if (!l || l.descubridor) return false;
    l.descubridor = String(nombre || '').slice(0, 32);
    l.descubridorToken = token || '';
    l.descubierto = ahora;
    sucio = true;
    return true;
}

function vivo(l, ahora = Date.now()) {
    return !!l && l.id !== COMUN && l.muere > ahora && l.gastado < l.reservas;
}


// --- Contenedores de unidades con lote ---
//
// Un "mapa de lotes" es {clase: {loteId: n}}. Va al lado de un mapa de
// cantidades {clase: n} (la bodega, el almacen, la parrilla del speeder,
// un contenedor de botin) y `reconcilia` los mantiene cuadrados.

/** Media de pureza, para ordenar de peor a mejor. */
function _pur(id) {
    return (attrDe(id).pur) || 0;
}

function _limpia(lotes, clase) {
    const m = lotes[clase];
    if (!m) return;
    for (const id of Object.keys(m)) if (!(m[id] > 0)) delete m[id];
    if (!Object.keys(m).length) delete lotes[clase];
}

/** Suma de unidades de esa clase en el mapa de lotes. */
function suma(lotes, clase) {
    let t = 0;
    for (const v of Object.values((lotes && lotes[clase]) || {})) t += v || 0;
    return t;
}

/**
 * Quita `n` unidades de esa clase del mapa de lotes. `orden`: 'peor' (por
 * defecto) o 'mejor' por pureza, o un id de lote para sacar primero de ese.
 * Devuelve las partes quitadas [{id, n}]. NO toca las cantidades.
 */
function quita(lotes, clase, n, orden = 'peor') {
    const partes = [];
    let falta = Math.max(0, Math.floor(n));
    const m = lotes && lotes[clase];
    if (!m || !falta) return partes;
    let ids = Object.keys(m).sort((a, b) => _pur(a) - _pur(b));
    if (orden === 'proporcional') {
        // De cada lote en proporcion a lo que hay: lo justo para un trato
        // en el que no se ha dicho de que lote.
        const total = suma(lotes, clase);
        falta = Math.min(falta, total);
        const cuotas = ids.map((id) => ({ id, q: falta * (m[id] || 0) / total }));
        let dado = 0;
        for (const c of cuotas) { c.n = Math.floor(c.q); dado += c.n; }
        cuotas.sort((a, b) => (b.q - b.n) - (a.q - a.n));
        for (const c of cuotas) { if (dado >= falta) break; if (c.n < m[c.id]) { c.n++; dado++; } }
        for (const c of cuotas) {
            if (c.n <= 0) continue;
            m[c.id] -= c.n;
            partes.push({ id: c.id, n: c.n });
        }
        _limpia(lotes, clase);
        return partes;
    }
    if (orden === 'mejor') ids.reverse();
    else if (orden && orden !== 'peor' && m[orden]) ids = [orden].concat(ids.filter((x) => x !== orden));
    for (const id of ids) {
        if (!falta) break;
        const t = Math.min(falta, Math.floor(m[id] || 0));
        if (t <= 0) continue;
        m[id] -= t;
        falta -= t;
        partes.push({ id, n: t });
    }
    _limpia(lotes, clase);
    return partes;
}

/** Añade partes [{id, n}] de esa clase al mapa de lotes. */
function pon(lotes, clase, partes) {
    if (!partes || !partes.length) return;
    if (!lotes[clase]) lotes[clase] = {};
    for (const p of partes) {
        if (!(p.n > 0)) continue;
        const id = p.id || COMUN;
        lotes[clase][id] = (lotes[clase][id] || 0) + Math.floor(p.n);
    }
    _limpia(lotes, clase);
}

/**
 * Cuadra el mapa de lotes con las cantidades: lo que sobra se quita de los
 * peores lotes y lo que falta es del comun. Muta `lotes`.
 */
function reconcilia(lotes, cantidades) {
    const clases = new Set([...Object.keys(lotes || {}), ...Object.keys(cantidades || {})]);
    for (const c of clases) {
        const quiero = Math.max(0, Math.floor(Number((cantidades || {})[c]) || 0));
        const tengo = suma(lotes, c);
        if (tengo > quiero) quita(lotes, c, tengo - quiero, 'peor');
        else if (tengo < quiero) pon(lotes, c, [{ id: COMUN, n: quiero - tengo }]);
        _limpia(lotes, c);
    }
    return lotes;
}

/** Media ponderada de atributos de unas partes [{id, n}] (o de attr sueltos {attr, n}). */
function mezcla(partes) {
    const out = { pur: 0, dur: 0, con: 0, ene: 0, est: 0 };
    let total = 0;
    for (const p of partes || []) {
        const n = p.n || 0;
        if (!(n > 0)) continue;
        const a = p.attr || attrDe(p.id);
        for (const k of ATRIBUTOS) out[k] += (a[k] || 0) * n;
        total += n;
    }
    if (!total) return Object.assign({}, ATTR_COMUN);
    for (const k of ATRIBUTOS) out[k] = Math.round(out[k] / total);
    return out;
}

/** Factor de precio por pureza: 0,7 a 1,3 sobre el precio de la clase. */
const PRECIO_MIN = 0.7;
const PRECIO_RANGO = 0.6;
function factorPrecio(attr) {
    return Ajustes.valor('lote_precio_min') + Ajustes.valor('lote_precio_rango') * ((attr && attr.pur) || 0) / 1000;
}


// --- La nave ---

/** Asegura y cuadra los lotes de la bodega. Devuelve ship.lotes. */
function deNave(ship) {
    if (!ship) return {};
    if (!ship.lotes || typeof ship.lotes !== 'object') ship.lotes = {};
    if (!ship.cargoHold) ship.cargoHold = {};
    return reconcilia(ship.lotes, ship.cargoHold);
}

/**
 * Acaban de entrar `n` unidades de `clase` en la bodega (el que llama YA
 * subio cargoHold): se apuntan al lote `id`.
 */
function entra(ship, clase, n, id) {
    if (!ship || !(n > 0)) return;
    if (!ship.lotes || typeof ship.lotes !== 'object') ship.lotes = {};
    const sin = Object.assign({}, ship.cargoHold || {});
    sin[clase] = Math.max(0, (sin[clase] || 0) - n);
    reconcilia(ship.lotes, sin);
    pon(ship.lotes, clase, [{ id: id || COMUN, n }]);
}

/**
 * Lo mismo pero eligiendo el lote de la fuente y apuntando el gasto.
 * Devuelve {lote, nuevo}: `lote` null si fue al comun; `nuevo` si la
 * bodega no llevaba nada de ese lote (para avisar al piloto de que esta
 * cargando un lote distinto).
 */
function extrae(ship, sistema, clase, n, fuente, ahora = Date.now(), ambito = '') {
    const l = loteParaFuente(sistema, clase, fuente, ahora, ambito);
    const id = l ? l.id : COMUN;
    const antes = (ship && ship.lotes && ship.lotes[clase] && ship.lotes[clase][id]) || 0;
    entra(ship, clase, n, id);
    if (l) gasta(l.id, n);
    return { lote: l, nuevo: !!l && !(antes > 0) };
}

/** Pureza media y factor de precio de lo que hay en la bodega, por clase. */
function purezas(ship) {
    const out = {};
    for (const [clase, m] of Object.entries(deNave(ship))) {
        const a = mezcla(Object.entries(m).map(([id, n]) => ({ id, n })));
        out[clase] = { pur: a.pur, factor: Math.round(factorPrecio(a) * 100) / 100 };
    }
    return out;
}

/** Saca `n` de la bodega (cargoHold incluido). Devuelve las partes. */
function sacaDeNave(ship, clase, n, orden = 'peor') {
    deNave(ship);
    const tiene = Math.floor(ship.cargoHold[clase] || 0);
    const k = Math.min(tiene, Math.max(0, Math.floor(n)));
    const partes = quita(ship.lotes, clase, k, orden);
    ship.cargoHold[clase] = tiene - k;
    return partes;
}

/** Mete partes en la bodega (cargoHold incluido). */
function poneEnNave(ship, clase, partes) {
    deNave(ship);
    let t = 0;
    for (const p of partes || []) t += p.n || 0;
    ship.cargoHold[clase] = Math.floor(ship.cargoHold[clase] || 0) + t;
    pon(ship.lotes, clase, partes);
}


// --- Lo que ve el cliente ---

function resumen(l, ahora = Date.now()) {
    if (!l) return null;
    return {
        id: l.id,
        clase: l.clase,
        nombre: l.nombre,
        attr: Object.assign({}, l.attr),
        excepcional: l.excepcional || '',
        diasRestantes: l.id === COMUN ? -1 : Math.max(0, Math.round((l.muere - ahora) / DIA * 10) / 10),
        reservas: l.reservas || 0,
        quedan: Math.max(0, (l.reservas || 0) - (l.gastado || 0)),
        vivo: l.id === COMUN ? true : vivo(l, ahora),
        descubridor: l.descubridor || '',
    };
}

/** Desglose de un mapa de lotes para el cliente: {clase: [{...lote, n}]}. */
function paraCliente(lotes, ahora = Date.now()) {
    const out = {};
    for (const [clase, m] of Object.entries(lotes || {})) {
        const lista = [];
        for (const [id, n] of Object.entries(m || {})) {
            if (!(n > 0)) continue;
            const r = resumen(info(id), ahora) || resumen(info(COMUN), ahora);
            r.n = n;
            lista.push(r);
        }
        lista.sort((a, b) => b.attr.pur - a.attr.pur);
        if (lista.length) out[clase] = lista;
    }
    return out;
}

/** Limpia un mapa de lotes que viene del disco. */
function limpia(lotes) {
    const out = {};
    if (!lotes || typeof lotes !== 'object') return out;
    for (const [clase, m] of Object.entries(lotes)) {
        if (!m || typeof m !== 'object') continue;
        for (const [id, n] of Object.entries(m)) {
            const v = Math.floor(Number(n));
            if (Number.isFinite(v) && v > 0) {
                if (!out[clase]) out[clase] = {};
                out[clase][String(id)] = v;
            }
        }
    }
    return out;
}

/** Los lotes excepcionales vivos ya registrados (para la radio y el admin). */
function excepcionales(ahora = Date.now()) {
    return Object.values(_estado().lotes).filter((l) => l.excepcional && vivo(l, ahora));
}

function _reinicia() {
    estado = _vacio();
    sucio = false;
}


module.exports = {
    ATRIBUTOS, NOMBRES_ATRIBUTO, COMUN, ATTR_COMUN, RANGOS, DIA, T0,
    carga, guarda, arranca,
    hash, rng, huecos, epoca, idDe, genera, vivos, loteParaFuente, info, attrDe, gasta, descubre, vivo,
    suma, quita, pon, reconcilia, mezcla, factorPrecio, PRECIO_MIN, PRECIO_RANGO,
    deNave, entra, extrae, purezas, sacaDeNave, poneEnNave,
    resumen, paraCliente, limpia, excepcionales,
    _reinicia,
};
