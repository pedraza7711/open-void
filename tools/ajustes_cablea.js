/**
 * CABLEA LOS AJUSTES DEL MANDO EN EL CODIGO
 *
 *     node tools/ajustes_cablea.js            -> dice lo que haria (no toca nada)
 *     node tools/ajustes_cablea.js --escribe  -> lo hace
 *
 * Para cada ajuste del catalogo (server/ajustes/*.js) que diga `archivo` y `c` (la constante de
 * siempre), cambia los USOS de esa constante por la llamada que lee el ajuste:
 *
 *     servidor (.js):  FLY_SPACE_SPEED  ->  Ajustes.valor('npc_velocidad')
 *     cliente  (.gd):  ESTATICA         ->  Ajustes.f("radio_estatica", ESTATICA)
 *
 * La declaracion se queda: en el cliente es el valor de fabrica si no hay servidor, y en el
 * servidor sirve de recordatorio (y la herramienta comprueba que coincide con `defecto`).
 *
 * Donde cambia:
 *  - en el archivo que la declara;
 *  - servidor: en los trozos de juego/ que la reciben por `ctx` (la tienen en una lista de
 *    nombres) y en los que la leen como `Modulo.CONST` o `ctx.Modulo.CONST`;
 *  - cliente: en los scripts que la leen como `Clase.CONST` (class_name o nombre del archivo).
 *
 * Lo que NO toca, y avisa para mirarlo a mano:
 *  - otra constante calculada con esta (`const B = A * 2`): se quedaria con el valor viejo;
 *  - valores por defecto de parametros, `@export`, `match`: tienen que ser constantes.
 * Tampoco toca comentarios, textos entre comillas ni las listas de module.exports.
 *
 * Avisa tambien de los ajustes que no salen en ningun sitio del codigo (no harian nada).
 * Es idempotente: lo ya cableado no se vuelve a tocar.
 */
'use strict';
const fs = require('fs');
const path = require('path');

const RAIZ = path.join(__dirname, '..');
const ESCRIBE = process.argv.includes('--escribe');
const CATALOGO = require(path.join(RAIZ, 'server/ajustes.js')).CATALOGO;

const avisos = [];
const cambios = {};   // archivo -> texto nuevo
const cuentas = [];
const usosPorId = {};

function lee(rel) {
    if (cambios[rel] !== undefined) return cambios[rel];
    return fs.readFileSync(path.join(RAIZ, rel), 'utf8');
}

function archivosServidor() {
    const r = [];
    const anda = (dir) => {
        for (const f of fs.readdirSync(path.join(RAIZ, dir), { withFileTypes: true })) {
            const rel = dir + '/' + f.name;
            if (f.isDirectory()) {
                if (['node_modules', 'tests', 'data', 'ajustes'].includes(f.name)) continue;
                anda(rel);
            } else if (f.name.endsWith('.js') && rel !== 'server/ajustes.js') r.push(rel);
        }
    };
    anda('server');
    return r;
}
const SERVIDOR = archivosServidor();
const CLIENTE = fs.readdirSync(path.join(RAIZ, 'client/scripts')).filter((f) => f.endsWith('.gd')).map((f) => 'client/scripts/' + f);

const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// Los archivos del servidor que declaran una constante con ese nombre.
const _declaran = {};
function declaran(c) {
    if (!_declaran[c]) {
        const re = new RegExp('^(?:const|let)\\s+' + esc(c) + '\\s*=', 'm');
        _declaran[c] = SERVIDOR.filter((f) => re.test(lee(f)));
    }
    return _declaran[c];
}

// Una linea que solo es una lista de nombres (los `let A, B;` y `({ A, B } = ctx)` de los trozos).
function esListaDeNombres(l) {
    const t = l.replace(/^\s*(let\s+|const\s+|\(\{\s*)/, '').replace(/(\}\s*=\s*ctx\)?;?|;)\s*$/, '').trim();
    return t !== '' && /^[A-Za-z_$][\w$]*(\s*,\s*[A-Za-z_$][\w$]*)*\s*,?$/.test(t);
}

// ¿Cae la posicion `i` de la linea dentro de un comentario o de un texto entre comillas?
// `bloque`: la linea empieza dentro de un comentario /* ... */ (ver bloquesDe).
function enComentarioOTexto(l, i, gd, bloque) {
    let comilla = null;
    let enBloque = !!bloque;
    for (let k = 0; k < i; k++) {
        const ch = l[k];
        if (enBloque) {
            if (ch === '*' && l[k + 1] === '/') { enBloque = false; k++; }
            continue;
        }
        if (comilla) {
            if (ch === '\\') { k++; continue; }
            if (ch === comilla) comilla = null;
            continue;
        }
        if (ch === '"' || ch === "'" || (!gd && ch === '`')) { comilla = ch; continue; }
        if (gd && ch === '#') return true;
        if (!gd && ch === '/' && l[k + 1] === '/') return true;
        if (!gd && ch === '/' && l[k + 1] === '*') { enBloque = true; k++; }
    }
    return enBloque || !!comilla;
}

// Para cada linea de un .js, si EMPIEZA dentro de un comentario /* ... */.
function bloquesDe(lineas) {
    const r = [];
    let dentro = false;
    for (const l of lineas) {
        r.push(dentro);
        let comilla = null;
        for (let k = 0; k < l.length; k++) {
            const ch = l[k];
            if (dentro) {
                if (ch === '*' && l[k + 1] === '/') { dentro = false; k++; }
                continue;
            }
            if (comilla) {
                if (ch === '\\') { k++; continue; }
                if (ch === comilla) comilla = null;
                continue;
            }
            if (ch === '"' || ch === "'" || ch === '`') { comilla = ch; continue; }
            if (ch === '/' && l[k + 1] === '/') break;
            if (ch === '/' && l[k + 1] === '*') { dentro = true; k++; }
        }
    }
    return r;
}

// La llave o parentesis sin cerrar mas cercano antes de (k0, i0): {ch, k, i}. Aproximado: ignora
// textos y comentarios de linea, que es lo que hace falta para saber si un nombre suelto esta en
// una lista de propiedades `{ A, B }` o en los argumentos de una llamada `f(A, B)`.
const RE_TEXTOS = /'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|`(?:\\.|[^`\\])*`/g;
function apertura(lineas, k0, i0) {
    let prof = 0;
    for (let k = k0; k >= 0 && k > k0 - 400; k--) {
        let l = lineas[k];
        if (k === k0) l = l.slice(0, i0);
        l = l.replace(/\/\/.*$/, '').replace(RE_TEXTOS, (x) => ' '.repeat(x.length));
        for (let i = l.length - 1; i >= 0; i--) {
            const ch = l[i];
            if (ch === '}' || ch === ')' || ch === ']') prof++;
            else if (ch === '{' || ch === '(' || ch === '[') {
                if (prof === 0) return { ch, k, i };
                prof--;
            }
        }
    }
    return null;
}

function valorDeclarado(texto, c, gd) {
    const re = gd
        ? new RegExp('^const\\s+' + esc(c) + '\\s*(?::\\s*\\w+\\s*)?:?=\\s*(.+?)\\s*(#.*)?$', 'm')
        : new RegExp('^(?:const|let)\\s+' + esc(c) + '\\s*=\\s*(.+?);?\\s*(//.*)?$', 'm');
    const m = texto.match(re);
    if (!m) return { hay: false };
    const expr = m[1].replace(/;$/, '').trim();
    if (/^[-+*/().\d\s_eE]+$/.test(expr)) {
        try { return { hay: true, expr, num: Function('return (' + expr.replace(/_/g, '') + ')')() }; } catch (e) { /* */ }
    }
    if (expr === 'true' || expr === 'false') return { hay: true, expr, num: expr === 'true' };
    return { hay: true, expr };
}

function llamada(a, fallback, gd, mult) {
    if (gd) {
        if (mult && mult !== 1) {
            // `/ 1000.0` para que la division sea decimal; un mult que ya es decimal va tal cual.
            const m = Number.isInteger(mult) ? mult + '.0' : String(mult);
            const e = 'Ajustes.f("' + a.id + '", ' + fallback + ' / ' + m + ') * ' + mult;
            return a._entero ? 'int(' + e + ')' : '(' + e + ')';
        }
        const fn = a.tipo === 'si_no' ? 'b' : (a._entero ? 'i' : 'f');
        return 'Ajustes.' + fn + '("' + a.id + '", ' + fallback + ')';
    }
    return mult && mult !== 1 ? '(Ajustes.valor(\'' + a.id + '\') * ' + mult + ')' : 'Ajustes.valor(\'' + a.id + '\')';
}

function cablea(a, rel, c, mult) {
    const gd = rel.endsWith('.gd');
    if (!fs.existsSync(path.join(RAIZ, rel))) { avisos.push(a.id + ': no existe ' + rel); return; }
    const texto = lee(rel);
    const dec = valorDeclarado(texto, c, gd);
    if (!dec.hay) { avisos.push(a.id + ': no encuentro "const ' + c + '" en ' + rel); return; }
    if (typeof dec.num === 'number' || typeof dec.num === 'boolean') {
        const esperado = a.tipo === 'si_no' ? a.defecto : a.defecto * (mult || 1);
        const igual = typeof dec.num === 'boolean' ? dec.num === esperado
            : Math.abs(dec.num - esperado) <= 1e-6 * Math.max(1, Math.abs(esperado));
        if (!igual) {
            avisos.push(a.id + ': en ' + rel + ' ' + c + ' = ' + dec.num + ' pero el catalogo dice ' + a.defecto
                + (mult ? ' (×' + mult + ')' : ''));
        }
        a._entero = gd && typeof dec.num === 'number' && !/[.eE]/.test(dec.expr) && (Number.isInteger(a.paso || 1) || (mult && mult !== 1));
    } else {
        if (!a.env) avisos.push(a.id + ': ' + c + ' en ' + rel + ' es una expresion (' + dec.expr + '); comprueba el defecto a mano');
        a._entero = false;
    }
    // Donde se cambia (pre = lo que va delante del nombre: '' o 'Modulo.').
    const donde = [{ f: rel, pre: '' }];
    if (!gd) {
        const unica = declaran(c).length === 1;
        const base = path.basename(rel, '.js').replace(/_/g, '').toLowerCase();
        for (const f of SERVIDOR) {
            if (f === rel) continue;
            const t = lee(f);
            if (!new RegExp('\\b' + esc(c) + '\\b').test(t)) continue;
            const declara = valorDeclarado(t, c, false).hay;
            const recibe = t.split('\n').some((l) => esListaDeNombres(l) && new RegExp('\\b' + esc(c) + '\\b').test(l));
            if (recibe && !declara) donde.push({ f: f, pre: '' });
            // `Modulo.CONST`: Modulo = el require de ese archivo, o un nombre que se parece al del
            // archivo (Almacen <- almacen.js, EstacionPeligros <- estacion_peligros.js: el modulo
            // puede llegar por ctx), o cualquiera si nadie mas declara una constante con ese nombre.
            const prefijos = new Set();
            const reReq = /\b(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*require\(\s*['"]([^'"]+)['"]\s*\)/g;
            let mr;
            while ((mr = reReq.exec(t))) {
                const destino = path.relative(RAIZ, path.resolve(path.dirname(path.join(RAIZ, f)), mr[2])).split(path.sep).join('/');
                if (destino === rel || destino + '.js' === rel) prefijos.add(mr[1]);
            }
            const reAlgo = new RegExp('(?<![\\w$])([A-Z][\\w$]*)\\.' + esc(c) + '\\b', 'g');
            while ((mr = reAlgo.exec(t))) {
                if (unica || mr[1].toLowerCase() === base) prefijos.add(mr[1]);
            }
            for (const p of prefijos) donde.push({ f: f, pre: p + '.' });
        }
    } else {
        const nombres = [path.basename(rel, '.gd')];
        const cn = (texto.match(/^class_name\s+(\w+)/m) || [])[1];
        if (cn && cn !== nombres[0]) nombres.push(cn);
        for (const f of CLIENTE) {
            if (f === rel) continue;
            const t = lee(f);
            for (const n of nombres) {
                if (new RegExp('\\b' + esc(n) + '\\.' + esc(c) + '\\b').test(t)) donde.push({ f: f, pre: n + '.' });
            }
        }
    }
    const yaCableado = /Ajustes\.[fib]\("[^"]*",\s*$/;
    for (const { f, pre } of donde) {
        // Con prefijo, tambien `ctx.Modulo.CONST`.
        const reNombre = pre
            ? new RegExp('(?<![\\w$.])(?:ctx\\.)?' + esc(pre + c) + '\\b', 'g')
            : new RegExp('(?<![\\w$.])' + esc(c) + '\\b', 'g');
        const lineas = lee(f).split('\n');
        const bloques = gd ? [] : bloquesDe(lineas);
        let n = 0;
        for (let k = 0; k < lineas.length; k++) {
            const l = lineas[k];
            reNombre.lastIndex = 0;
            if (!reNombre.test(l)) continue;
            reNombre.lastIndex = 0;
            const t = l.trim();
            if (!pre && (gd ? new RegExp('^const\\s+' + esc(c) + '\\b').test(t)
                : new RegExp('^(const|let)\\s+' + esc(c) + '\\b').test(t))) continue;
            if (!pre && esListaDeNombres(l)) continue;
            if (/module\.exports/.test(l)) continue;
            const usos = [];
            let m;
            while ((m = reNombre.exec(l))) {
                if (enComentarioOTexto(l, m.index, gd, bloques[k])) continue;
                if (gd && yaCableado.test(l.slice(0, m.index))) continue;
                // `get NOMBRE() {...}` (un getter del module.exports): es el nombre, no un uso.
                if (!gd && /\b[gs]et\s+$/.test(l.slice(0, m.index))) continue;
                // `CLAVE: valor` dentro de un objeto JS: es una clave, no un uso.
                if (!gd && /^\s*$/.test(l.slice(0, m.index)) && /^\s*:/.test(l.slice(m.index + m[0].length))) continue;
                usos.push([m.index, m[0].length]);
            }
            reNombre.lastIndex = 0;
            if (!usos.length) continue;
            // En GDScript tampoco dentro de una constante de varias lineas (`const D := {` ... `}`).
            let dentroDeConst = false;
            if (gd) {
                const abre = apertura(lineas.map((x) => x.replace(/#.*$/, '')), k, usos[0][0]);
                dentroDeConst = !!abre && /^const\s/.test(lineas[abre.k]);
            }
            const prohibida = gd
                ? /^(const\s|@export|enum\s)/.test(t) || (/^(static\s+)?func\s/.test(t) && /=/.test(t.split(')')[0]))
                    || /^[A-Za-z_0-9.]+\s*(,\s*[A-Za-z_0-9.]+\s*)*:$/.test(t) || dentroDeConst
                : /^const\s/.test(t) && !l.startsWith(' ');
            if (prohibida) {
                avisos.push(a.id + ': ' + f + ':' + (k + 1) + ' hay que cablearlo a mano: ' + t.slice(0, 110));
                continue;
            }
            let nueva = l;
            let hechos = 0;
            for (let u = usos.length - 1; u >= 0; u--) {
                const [i, largo] = usos[u];
                const antes = nueva.slice(0, i), despues = nueva.slice(i + largo);
                // Suelto entre comas dentro de unas llaves: es un atajo de propiedad `{ A, C, B }`.
                // Se escribe `C: llamada`; en el module.exports se deja (exporta la de fabrica).
                let atajo = false;
                if (!pre && !gd && /(^|[{,])\s*$/.test(antes) && /^\s*([,}]|$)/.test(despues)) {
                    const abre = apertura(lineas, k, i);
                    if (abre && abre.ch === '{') {
                        if (/module\.exports\s*=\s*$/.test(lineas[abre.k].slice(0, abre.i))) continue;
                        atajo = true;
                    }
                }
                nueva = antes + (atajo ? c + ': ' : '') + llamada(a, pre + c, gd, mult) + despues;
                hechos++;
            }
            if (!hechos) continue;
            lineas[k] = nueva;
            n += hechos;
            usosPorId[a.id] = (usosPorId[a.id] || 0) + hechos;
        }
        if (n) {
            let t = lineas.join('\n');
            if (!gd && !/\bconst Ajustes = require\(/.test(t)) t = ponRequire(f, t);
            cambios[f] = t;
            cuentas.push(a.id + ': ' + n + ' uso(s) en ' + f + (pre ? ' (' + pre + c + ')' : ''));
        }
    }
}

function ponRequire(f, t) {
    let rel = path.relative(path.dirname(path.join(RAIZ, f)), path.join(RAIZ, 'server/ajustes')).split(path.sep).join('/');
    if (!rel.startsWith('.')) rel = './' + rel;
    const linea = "const Ajustes = require('" + rel + "');";
    const ls = t.split('\n');
    // Detras del primer require de nivel superior; si no hay, detras del comentario de cabecera.
    let k = ls.findIndex((l) => /^(const|let|var)\s.*require\(/.test(l));
    if (k < 0) {
        k = 0;
        if (ls[0].startsWith('/**') || ls[0].startsWith('/*')) k = ls.findIndex((l) => l.includes('*/'));
        if (ls[k + 1] === "'use strict';") k++;
    }
    ls.splice(k + 1, 0, linea);
    return ls.join('\n');
}


for (const a of CATALOGO) {
    if (a.archivo && a.c) cablea(a, a.archivo, a.c, a.mult);
    for (const t of a.tambien || []) cablea(a, t.archivo, t.c, t.mult === undefined ? a.mult : t.mult);
}

// Un ajuste del catalogo que no sale en ningun sitio del codigo (ni cableado ya ni por cablear) no
// hace nada: mejor saberlo que tener un deslizador muerto en el mando.
for (const a of CATALOGO) {
    const reId = new RegExp('Ajustes\\.(?:valor|[fib])\\(\\s*[\'"]' + esc(a.id) + '[\'"]');
    const yaUsado = [...SERVIDOR, ...CLIENTE].some((f) => reId.test(lee(f)));
    if (!yaUsado && !usosPorId[a.id]) avisos.push(a.id + ': NO SE USA en ningun sitio' + (a.archivo ? ' (' + a.archivo + ')' : ''));
}

console.log(cuentas.join('\n') || '(nada que cablear)');
if (avisos.length) console.log('\nAVISOS:\n  ' + avisos.join('\n  '));
if (ESCRIBE) {
    for (const [f, t] of Object.entries(cambios)) fs.writeFileSync(path.join(RAIZ, f), t);
    console.log('\nEscritos ' + Object.keys(cambios).length + ' archivo(s).');
} else if (Object.keys(cambios).length) {
    console.log('\n(prueba: añade --escribe para cambiar ' + Object.keys(cambios).length + ' archivo(s))');
}
