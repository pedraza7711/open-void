/**
 * ============================================================
 *  IDIOMA DEL LADO DEL SERVIDOR (para las voces)
 *
 *  La IA de a bordo, la torre y la radio hablan: lo que dicen se monta en
 *  español y aqui se pasa al idioma del piloto (ship.idioma, que manda el
 *  cliente con c_idioma) para grabarlo con el motor de F5 de ese idioma
 *  (radio/locutor.js, `motor`).
 *
 *  Mismo criterio que el cliente (client/scripts/Idioma.gd): el español es
 *  la clave. Diccionarios {"texto en español": "translation"}:
 *    server/i18n/<idioma>/*.json      las frases de las voces (IA, torre, radio)
 *    client/i18n/<idioma>/*.json      lo que ya traduce el cliente (si esta a
 *                                     mano: en el VPS solo va el servidor)
 *  Una clave con {{0}}, {{1}}... es una PLANTILLA: el texto se reconoce por
 *  ella y cada dato se traduce a su vez (un nombre de mineral, una cifra en
 *  palabras: «cuatro mil» -> «four thousand»).
 *
 *  Si algo no esta traducido, `traduce` devuelve null: quien llama decide
 *  (la IA y la torre lo dicen entonces en español).
 * ============================================================
 */
'use strict';
const fs = require('fs');
const path = require('path');

const IDIOMAS = ['es', 'en'];
const BASE = 'es';
// El motor de F5 de cada idioma (D:\FASE8 VOICE\server.py).
const MOTOR = { es: 'f5-spanish', en: 'f5-english' };

const CARPETAS = [path.join(__dirname, 'i18n'), path.join(__dirname, '..', 'client', 'i18n')];

function valido(c) {
    return IDIOMAS.includes(c) ? c : BASE;
}

// ------------------------------------------------------------ cifras

const UNIDADES_ES = { cero: 0, un: 1, uno: 1, una: 1, dos: 2, tres: 3, cuatro: 4, cinco: 5, seis: 6, siete: 7, ocho: 8, nueve: 9,
    diez: 10, once: 11, doce: 12, trece: 13, catorce: 14, quince: 15, dieciséis: 16, diecisiete: 17, dieciocho: 18, diecinueve: 19,
    veinte: 20, veintiún: 21, veintiuno: 21, veintiuna: 21, veintidós: 22, veintitrés: 23, veinticuatro: 24, veinticinco: 25,
    veintiséis: 26, veintisiete: 27, veintiocho: 28, veintinueve: 29,
    treinta: 30, cuarenta: 40, cincuenta: 50, sesenta: 60, setenta: 70, ochenta: 80, noventa: 90,
    cien: 100, ciento: 100, doscientos: 200, doscientas: 200, trescientos: 300, trescientas: 300, cuatrocientos: 400,
    cuatrocientas: 400, quinientos: 500, quinientas: 500, seiscientos: 600, seiscientas: 600, setecientos: 700,
    setecientas: 700, ochocientos: 800, ochocientas: 800, novecientos: 900, novecientas: 900 };

/** «cuatro mil doscientos treinta y uno» -> 4231; null si no es una cifra en palabras. */
function cifraEs(t) {
    const p = String(t).toLowerCase().trim().split(/\s+/).filter((x) => x !== 'y');
    if (!p.length) return null;
    let total = 0, actual = 0;
    for (const w of p) {
        if (w === 'mil') { total += (actual || 1) * 1000; actual = 0; continue; }
        if (!(w in UNIDADES_ES)) return null;
        actual += UNIDADES_ES[w];
    }
    return total + actual;
}

const EN_1 = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve',
    'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen'];
const EN_10 = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];
function menosDeMilEn(n) {
    const c = Math.floor(n / 100), r = n % 100;
    const partes = [];
    if (c) partes.push(EN_1[c] + ' hundred');
    if (r) partes.push(r < 20 ? EN_1[r] : EN_10[Math.floor(r / 10)] + (r % 10 ? '-' + EN_1[r % 10] : ''));
    return partes.join(' and ');
}
/** Una cifra en palabras inglesas, redondeada como guiones.js `cifra`. */
function cifraEn(n) {
    n = Math.max(0, Math.round(Number(n) || 0));
    if (n >= 1000) {
        const mag = Math.pow(10, Math.floor(Math.log10(n)) - 1);
        n = Math.round(n / mag) * mag;
    }
    if (n === 0) return 'zero';
    if (n >= 1000000) return 'over a million';
    const miles = Math.floor(n / 1000), resto = n % 1000;
    return [miles ? menosDeMilEn(miles) + ' thousand' : '', resto ? menosDeMilEn(resto) : ''].filter(Boolean).join(' ');
}
const CIFRA = { es: null, en: cifraEn };

// La hora en palabras de la radio (guiones.js horaEnPalabras): «las catorce y
// veinte», «la una en punto», «las tres y media».
const HORA_ES = /^(la una|las ([a-záéíóúñ]+))( en punto| y media| y cuarto| y ([a-záéíóúñ ]+))$/i;
function horaEn(t) {
    const m = HORA_ES.exec(String(t).trim());
    if (!m) return null;
    const h = m[2] ? cifraEs(m[2]) : 1;
    if (h === null) return null;
    let min;
    if (m[3] === ' en punto') return cifraEn(h) + " o'clock";
    if (m[3] === ' y media') min = 30;
    else if (m[3] === ' y cuarto') min = 15;
    else min = cifraEs(m[4]);
    if (min === null) return null;
    return cifraEn(h) + ' ' + (min < 10 ? 'oh ' : '') + cifraEn(min);
}
const HORA = { es: null, en: horaEn };
// «unos instantes», «veinte minutos» (guiones.js minutosHablados).
function minutosEn(t) {
    const m = /^(.+) minutos$/.exec(String(t).trim());
    if (!m) return null;
    const n = cifraEs(m[1]);
    return n === null ? null : cifraEn(n) + ' minutes';
}
const MINUTOS = { es: null, en: minutosEn };

// ------------------------------------------------------------ diccionarios

const cargados = {};    // idioma -> {exacto: Map, plantillas: [[RegExp, valor, letras]]}

function escapa(s) { return s.replace(/[\\^$.|?*+()[\]{}]/g, '\\$&'); }

function carga(idioma) {
    if (cargados[idioma]) return cargados[idioma];
    const d = { exacto: new Map(), plantillas: [] };
    for (const raiz of CARPETAS) {
        const dir = path.join(raiz, idioma);
        let lista = [];
        try { lista = fs.readdirSync(dir).filter((f) => f.endsWith('.json') && !f.startsWith('_')); } catch (e) { continue; }
        for (const f of lista) {
            let o;
            try { o = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')); } catch (e) { console.log('[IDIOMA] ' + f + ': ' + e.message); continue; }
            for (const k in o) {
                const v = String(o[k] || '');
                if (!v) continue;
                // El servidor manda: sus diccionarios (los primeros) no se pisan.
                if (k.includes('{{')) {
                    const letras = (k.replace(/\{\{\d+\}\}/g, '').match(/\p{L}/gu) || []).length;
                    if (letras < 6) continue;
                    // La primera letra, sin mirar mayusculas: en la radio una pieza
                    // va a veces detras de otra («Tras la batalla, los piratas...»).
                    let patron = k.split(/\{\{\d+\}\}/).map(escapa).join('(.+?)');
                    const c0 = patron.charAt(0);
                    if (c0.toLowerCase() !== c0.toUpperCase()) patron = '[' + c0.toLowerCase() + c0.toUpperCase() + ']' + patron.slice(1);
                    patron = '^' + patron + '$';
                    d.plantillas.push([new RegExp(patron, 's'), v, letras]);
                } else if (!d.exacto.has(k.replace(/\r\n/g, '\n'))) {
                    d.exacto.set(k.replace(/\r\n/g, '\n'), v);
                }
            }
        }
    }
    d.plantillas.sort((a, b) => b[2] - a[2]);
    cargados[idioma] = d;
    return d;
}

/** Vuelve a leer los diccionarios (los edita el admin o se añaden frases). */
function recarga() { for (const k in cargados) delete cargados[k]; }

/**
 * El texto en ese idioma, o null si no se sabe. Un dato de una plantilla que
 * no se sabe traducir se deja tal cual (un nombre propio, un numero).
 */
function traduce(texto, idioma, prof, estricto) {
    const t = String(texto || '').trim();
    if (!t || idioma === BASE) return t;
    const d = carga(idioma);
    // Si la traduccion empieza por texto fijo (y no por un dato, un nombre): compuesto() la
    // pone en minuscula detras de una coma.
    if (!prof) traduce.empiezaFijo = true;
    const e = d.exacto.get(t) || d.exacto.get(t.charAt(0).toUpperCase() + t.slice(1)) || d.exacto.get(t.charAt(0).toLowerCase() + t.slice(1));
    if (e) return e;
    const n = cifraEs(t);
    if (n !== null && CIFRA[idioma]) return CIFRA[idioma](n);
    const h = HORA[idioma] && HORA[idioma](t);
    if (h) return h;
    const mi = MINUTOS[idioma] && MINUTOS[idioma](t);
    if (mi) return mi;
    if ((prof || 0) > 2) return null;
    for (const [re, v] of d.plantillas) {
        const m = re.exec(t);
        if (!m) continue;
        let malo = false;
        // Si empieza por un dato: es texto fijo si ese dato se ha traducido (una
        // fuente, «los piratas»), y un nombre si se ha dejado tal cual.
        const ini = /^\{\{(\d+)\}\}/.exec(v);
        let fijo = !ini;
        const r = v.replace(/\{\{(\d+)\}\}/g, (x, i) => {
            const g = m[Number(i) + 1] || '';
            const tg = traduce(g, idioma, (prof || 0) + 1, estricto);
            if (tg !== null) { if (ini && ini[1] === i) fijo = true; return tg; }
            // Un dato que no se sabe traducir se deja tal cual (un nombre). En
            // estricto, un trozo largo o con frases no es un nombre: la plantilla
            // ha casado mal, o es texto libre (un comunicado, una dedicatoria).
            if (estricto && (g.length > 40 || /[.:;?!]\s/.test(g))) malo = true;
            return listaEn(g, idioma);
        });
        if (malo) continue;
        if (!prof) traduce.empiezaFijo = fijo;
        return r;
    }
    return null;
}

/** «Ana, Luis y Marta» -> «Ana, Luis and Marta» (nombres sueltos). */
function listaEn(g, idioma) {
    if (idioma !== 'en') return g;
    // «Puerto Sal de Brumal Magna» (ciudad de planeta) -> «Puerto Sal, Brumal Magna».
    const dp = /^(\p{Lu}.*) de (\p{Lu}[^,]*)$/u.exec(g);
    if (dp && g.length <= 60) return dp[1] + ', ' + dp[2];
    if (!/ y /.test(g) || g.length > 80) return g;
    const partes = g.split(/, | y /);
    return partes.length > 1 ? partes.slice(0, -1).join(', ') + ' and ' + partes[partes.length - 1] : g;
}

/**
 * Un texto MONTADO con varias piezas (la radio: entradilla + noticia +
 * remate; el director: enlace + nucleo + gancho). Se parte por donde puede
 * acabar una pieza (tras . ? ! : o una coma) y se traduce cada tramo, con
 * vuelta atras si un corte no lleva a nada. null si no se sabe entero.
 */
function compuesto(texto, idioma) {
    const t = String(texto || '').trim();
    if (!t || idioma === BASE) return t;
    const cortes = [];
    const re = /[.?!:,»](?=\s)/g;
    let m;
    while ((m = re.exec(t))) cortes.push(m.index + 1);
    cortes.push(t.length);
    const memo = new Map();
    function desde(i) {
        if (i >= t.length) return [];
        if (memo.has(i)) return memo.get(i);
        memo.set(i, null);
        for (const c of cortes) {
            if (c <= i) continue;
            const trozo = t.slice(i, c).trim();
            if (!trozo) continue;
            // Un enlace del director acaba en coma y espacio: la clave lo lleva.
            let tr = null;
            if (t.charAt(c) === ' ' && t.charAt(c - 1) === ',') tr = carga(idioma).exacto.get(t.slice(i, c + 1).replace(/^\s+/, ''));
            if (tr === null || tr === undefined) tr = traduce(trozo, idioma, 0, true);
            if (tr === null) continue;
            const fijo = traduce.empiezaFijo !== false;
            const resto = desde(c);
            if (resto === null) continue;
            const r = [[tr.trim(), fijo]].concat(resto);
            memo.set(i, r);
            return r;
        }
        return null;
    }
    const piezas = desde(0);
    if (!piezas) return null;
    // Las piezas se juntan; tras una coma o dos puntos sigue en minuscula (si la
    // pieza no empieza por un nombre: entonces la clave ya lo traia asi).
    let out = '';
    for (const [p, fijo] of piezas) {
        if (!out) out = p;
        else if (/[,:]$/.test(out)) out += ' ' + (fijo ? p.charAt(0).toLowerCase() + p.slice(1) : p);
        else out += ' ' + p.charAt(0).toUpperCase() + p.slice(1);
    }
    out = out.replace(/([.?!]\s+)(\p{Ll})/gu, (x, a, l) => a + l.toUpperCase());
    return out.charAt(0).toUpperCase() + out.slice(1);
}

/** Solo por clave exacta (las frases de la IA con sus {huecos} sin rellenar). */
function exacto(texto, idioma) {
    if (idioma === BASE) return texto;
    return carga(idioma).exacto.get(String(texto || '').trim()) || null;
}

/** Todas las traducciones (para pregrabarlas): las de esas claves. */
function deClaves(claves, idioma) {
    const out = [];
    for (const k of claves) {
        const v = exacto(k, idioma);
        if (v) out.push(v);
    }
    return out;
}

module.exports = { IDIOMAS, BASE, MOTOR, valido, traduce, compuesto, exacto, deClaves, cifraEn, cifraEs, horaEn, recarga };
