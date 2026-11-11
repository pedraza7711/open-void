#!/usr/bin/env node
// ============================================================
//  TEXTOS QUE MANDA EL SERVIDOR (ver client/scripts/Idioma.gd)
//
//  El servidor monta las frases en español con datos dentro:
//      'Le tiendes la caja a ' + c.ship.name + '.'
//      `Encargo ${c.id} publicado: ${c.garantia} cr en garantía`
//  El cliente no puede traducir eso por clave exacta. Este script saca de
//  los .js las PLANTILLAS: los trozos de texto con {{0}}, {{1}}... donde va
//  cada dato («Le tiendes la caja a {{0}}.»). El cliente las convierte en
//  patrones y, al llegar un texto, lo reconoce y lo traduce, traduciendo
//  tambien cada dato si es una clave (un nombre de mueble, un mineral...).
//
//  Los textos sin datos salen tal cual (clave exacta). Los de los catalogos
//  .json (muebles, ropa, vivienda) salen por sus campos "nombre".
//
//    node tools/i18n_servidor.js faltan [en]  -> client/i18n/_faltan_servidor_en.json
//    node tools/i18n_servidor.js estado [en]
//
//  Quedan fuera: tests, herramientas de admin y los bancos de frases con
//  voz (radio, IA de a bordo, torre, locutor, viajeros), que van con las
//  voces (fase 4).
// ============================================================
'use strict';
const fs = require('fs');
const path = require('path');

const SERVER = path.join(__dirname, '..', 'server');
const I18N = path.join(__dirname, '..', 'client', 'i18n');
const FUERA = /^(tests|node_modules|data|radio|ia_nave|torre|locutor_carreras|viajeros_voces|actualizaciones|ajustes)([\\/]|$)|^(director|editor_mapa|admins|ajustes|ajustes_tablas|viajeros|hitos_tipos|maravillas|combate_ia|buzon|cuevas)\.js$/;

// --- Tokenizador minimo de JS ---
function tokens(src) {
    const out = [];
    let i = 0;
    const n = src.length;
    const prevSignificativo = () => { for (let k = out.length - 1; k >= 0; k--) return out[k]; return null; };
    while (i < n) {
        const c = src[i];
        if (/\s/.test(c)) { i++; continue; }
        if (c === '/' && src[i + 1] === '/') { while (i < n && src[i] !== '\n') i++; continue; }
        if (c === '/' && src[i + 1] === '*') { i = src.indexOf('*/', i + 2); i = i < 0 ? n : i + 2; continue; }
        if (c === "'" || c === '"') {
            const ini = i; let s = ''; i++;
            while (i < n && src[i] !== c) {
                if (src[i] === '\\') { const e = src[i + 1]; s += { n: '\n', t: '\t', r: '\r' }[e] ?? e; i += 2; continue; }
                s += src[i++];
            }
            i++;
            out.push({ t: 'str', v: s, ini, fin: i });
            continue;
        }
        if (c === '`') {
            const ini = i; const partes = ['']; let nExpr = 0; i++;
            while (i < n && src[i] !== '`') {
                if (src[i] === '\\') { const e = src[i + 1]; partes[partes.length - 1] += { n: '\n', t: '\t' }[e] ?? e; i += 2; continue; }
                if (src[i] === '$' && src[i + 1] === '{') {
                    let prof = 1; i += 2;
                    while (i < n && prof > 0) {
                        if (src[i] === '{') prof++;
                        else if (src[i] === '}') prof--;
                        else if (src[i] === '`') { // template anidado
                            i++; while (i < n && src[i] !== '`') { if (src[i] === '\\') i++; i++; }
                        } else if (src[i] === "'" || src[i] === '"') {
                            const q = src[i]; i++; while (i < n && src[i] !== q) { if (src[i] === '\\') i++; i++; }
                        }
                        i++;
                    }
                    nExpr++; partes.push('');
                    continue;
                }
                partes[partes.length - 1] += src[i++];
            }
            i++;
            out.push({ t: 'tpl', partes, ini, fin: i });
            continue;
        }
        if (c === '/') {
            // ¿Expresion regular? Si lo de antes no es un valor, si.
            const p = prevSignificativo();
            const esValor = p && (p.t === 'id' || p.t === 'num' || p.t === 'str' || p.t === 'tpl' || (p.t === 'p' && /[)\]]/.test(p.v)));
            if (!esValor || (p.t === 'id' && /^(return|typeof|case|in|of|new|delete|void|throw)$/.test(p.v))) {
                let j = i + 1, clase = false;
                while (j < n && (src[j] !== '/' || clase) && src[j] !== '\n') {
                    if (src[j] === '\\') j++;
                    else if (src[j] === '[') clase = true;
                    else if (src[j] === ']') clase = false;
                    j++;
                }
                j++; while (/[a-z]/.test(src[j] || '')) j++;
                out.push({ t: 're', ini: i, fin: j }); i = j; continue;
            }
        }
        if (/[A-Za-z_$]/.test(c)) { const ini = i; while (/[\w$]/.test(src[i] || '')) i++; out.push({ t: 'id', v: src.slice(ini, i), ini, fin: i }); continue; }
        if (/[0-9]/.test(c)) { const ini = i; while (/[\w.]/.test(src[i] || '')) i++; out.push({ t: 'num', v: src.slice(ini, i), ini, fin: i }); continue; }
        // Operadores de 1 a 3 caracteres
        const tres = src.substr(i, 3), dos = src.substr(i, 2);
        let v = c;
        if (['===', '!==', '**=', '...', '>>>', '&&=', '||=', '??='].includes(tres)) v = tres;
        else if (['==', '!=', '<=', '>=', '&&', '||', '??', '?.', '=>', '++', '--', '+=', '-=', '*=', '/=', '%='].includes(dos)) v = dos;
        out.push({ t: 'p', v, ini: i, fin: i + v.length }); i += v.length;
    }
    return out;
}

// Un operando: valor primario con sus .x, [..], (..) y ?.x; o un ( ... ) entero.
// Devuelve el indice del token siguiente, o -1.
function operando(tk, i) {
    const cierra = { '(': ')', '[': ']', '{': '}' };
    const salta = (j) => { // j en un abridor -> indice tras su cierre
        const a = tk[j].v, z = cierra[a]; let prof = 0;
        for (; j < tk.length; j++) {
            if (tk[j].t === 'p' && tk[j].v === a) prof++;
            else if (tk[j].t === 'p' && tk[j].v === z && --prof === 0) return j + 1;
        }
        return -1;
    };
    if (i >= tk.length) return -1;
    let j;
    const t = tk[i];
    if (t.t === 'p' && (t.v === '(' || t.v === '[')) j = salta(i);
    else if (t.t === 'p' && ['-', '!', '+'].includes(t.v)) return operando(tk, i + 1);
    else if (['id', 'str', 'tpl', 'num'].includes(t.t)) j = i + 1;
    else return -1;
    if (j < 0) return -1;
    while (j < tk.length) {
        const u = tk[j];
        if (u.t === 'p' && (u.v === '.' || u.v === '?.') && tk[j + 1] && tk[j + 1].t === 'id') { j += 2; continue; }
        if (u.t === 'p' && (u.v === '(' || u.v === '[')) { const k = salta(j); if (k < 0) return -1; j = k; continue; }
        break;
    }
    return j;
}

const tieneTexto = (s) => /\p{L}{2}/u.test(s);
function esFrase(s) {
    if (!tieneTexto(s)) return false;
    if (/^[a-z0-9_.\/:-]+$/.test(s)) return false;          // claves, rutas
    if (/^[A-Z0-9_]+$/.test(s) && s.includes('_')) return false;
    if (/^[a-z][A-Za-z0-9]*$/.test(s)) return false;         // identificadores
    if (/^s_|^c_/.test(s)) return false;
    if (/\.(js|json|png|ogg|glb|gd)$/.test(s)) return false;
    if (/^\s*\[[A-ZÁÉÍÓÚÑ_ ]{3,}\]/.test(s)) return false;     // [COMERCIO] ... (registro)
    return true;
}

function plantillasDe(src) {
    const tk = tokens(src);
    const res = new Set();
    const usados = new Set();
    for (let i = 0; i < tk.length; i++) {
        const t = tk[i];
        if (t.t !== 'str' && t.t !== 'tpl') continue;
        if (usados.has(i)) continue;
        // Busca hacia atras el principio de la cadena de sumas
        let ini = i;
        for (;;) {
            const k = ini - 1;
            if (k < 0 || !(tk[k].t === 'p' && tk[k].v === '+')) break;
            // operando a la izquierda: se busca el mas largo que acabe en k
            let encontrado = -1;
            for (let a = k - 1; a >= Math.max(0, k - 60); a--) {
                if (operando(tk, a) === k) encontrado = a;
            }
            if (encontrado < 0) break;
            ini = encontrado;
        }
        // Y hacia delante
        const ops = [];
        let j = ini;
        for (;;) {
            const f = operando(tk, j);
            if (f < 0) break;
            ops.push([j, f]);
            if (tk[f] && tk[f].t === 'p' && tk[f].v === '+' && !(tk[f + 1] && tk[f + 1].t === 'p' && tk[f + 1].v === '=')) j = f + 1;
            else break;
        }
        if (!ops.length) continue;
        // Lo que va a la consola o a un error interno no lo ve el jugador
        const a1 = tk[ini - 1], a2 = tk[ini - 2], a3 = tk[ini - 3];
        if (a1 && a1.t === 'p' && a1.v === '(' && a2 && a2.t === 'id' && (
            (/^(log|warn|error|info|debug)$/.test(a2.v) && a3 && a3.v === '.') || /^(Error|TypeError|RangeError|require|traza|depura)$/.test(a2.v))) {
            for (const [a] of ops) usados.add(a);
            continue;
        }
        let texto = '', nh = 0, literal = false;
        for (const [a, b] of ops) {
            if (b === a + 1 && tk[a].t === 'str') { texto += tk[a].v; literal = true; usados.add(a); }
            else if (b === a + 1 && tk[a].t === 'tpl') {
                const p = tk[a].partes;
                p.forEach((x, k) => { texto += x; if (k < p.length - 1) texto += `{{${nh++}}}`; });
                literal = true; usados.add(a);
            } else texto += `{{${nh++}}}`;
        }
        // Huecos seguidos se juntan en uno
        texto = texto.replace(/(\{\{\d+\}\})+/g, '{{#}}');
        let k = 0; texto = texto.replace(/\{\{#\}\}/g, () => `{{${k++}}}`);
        if (literal && esFrase(texto.replace(/\{\{\d+\}\}/g, ''))) res.add(texto);
    }
    return res;
}

function archivos() {
    const out = [];
    const anda = (d, rel) => {
        for (const f of fs.readdirSync(d)) {
            const r = rel ? rel + '/' + f : f;
            if (FUERA.test(r)) continue;
            const p = path.join(d, f);
            if (fs.statSync(p).isDirectory()) anda(p, r);
            else if (f.endsWith('.js')) out.push(p);
        }
    };
    anda(SERVER, '');
    return out;
}

function catalogos() {
    const res = new Set();
    for (const f of ['catalogo_decoracion.json', 'catalogo_ropa.json', 'catalogo_vivienda.json', 'casas_estilos.json']) {
        const p = path.join(SERVER, f);
        if (!fs.existsSync(p)) continue;
        const anda = (o) => {
            if (Array.isArray(o)) return o.forEach(anda);
            if (o && typeof o === 'object') for (const k in o) {
                if (['nombre', 'categoria_nombre', 'descripcion', 'titulo', 'efecto'].includes(k) && typeof o[k] === 'string' && tieneTexto(o[k])) res.add(o[k]);
                else anda(o[k]);
            }
        };
        anda(JSON.parse(fs.readFileSync(p, 'utf8')));
    }
    return res;
}

function todo() {
    const res = new Set();
    for (const f of archivos()) for (const t of plantillasDe(fs.readFileSync(f, 'utf8'))) res.add(t);
    for (const t of catalogos()) res.add(t);
    return [...res];
}

function leeIdioma(idioma) {
    const dir = path.join(I18N, idioma);
    const out = {};
    if (fs.existsSync(dir)) for (const f of fs.readdirSync(dir)) if (f.endsWith('.json')) Object.assign(out, JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')));
    return out;
}

const [orden, idioma = 'en'] = process.argv.slice(2);
if (orden === 'faltan' || orden === 'estado') {
    const dic = leeIdioma(idioma);
    const lista = todo();
    const falta = lista.filter((t) => !(t in dic));
    if (orden === 'estado') {
        console.log(`${lista.length - falta.length}/${lista.length} textos del servidor traducidos (${lista.filter((t) => t.includes('{{')).length} plantillas)`);
    } else {
        const o = {}; for (const t of falta) o[t] = '';
        const salida = path.join(I18N, `_faltan_servidor_${idioma}.json`);
        fs.writeFileSync(salida, JSON.stringify(o, null, '\t') + '\n');
        console.log(`${falta.length} textos sin traducir -> ${path.relative(process.cwd(), salida)}`);
    }
} else if (orden === 'porarchivo') {
    const dic = leeIdioma(idioma);
    const filas = archivos().map((f) => [path.relative(SERVER, f), [...plantillasDe(fs.readFileSync(f, 'utf8'))].filter((t) => !(t in dic)).length]);
    filas.push(['(catalogos .json)', [...catalogos()].filter((t) => !(t in dic)).length]);
    filas.sort((a, b) => b[1] - a[1]).filter((x) => x[1] > 0).forEach(([f, n]) => console.log(String(n).padStart(5), f));
} else if (orden === 'de') {
    // node tools/i18n_servidor.js de <archivo.js|catalogos> [en]  -> lo que falta de ese archivo
    const dic = leeIdioma(process.argv[4] || 'en');
    const lista = process.argv[3] === 'catalogos' ? [...catalogos()] : [...plantillasDe(fs.readFileSync(path.join(SERVER, process.argv[3]), 'utf8'))];
    for (const t of lista) if (!(t in dic)) console.log(JSON.stringify(t));
} else if (orden === 'prueba') {
    // node tools/i18n_servidor.js prueba <archivo.js>
    for (const t of plantillasDe(fs.readFileSync(process.argv[3], 'utf8'))) console.log(JSON.stringify(t));
} else {
    console.log(fs.readFileSync(__filename, 'utf8').split('\n').slice(1, 25).join('\n'));
}
