#!/usr/bin/env node
// ============================================================
//  TRADUCCION DEL CLIENTE (ver client/scripts/Idioma.gd)
//
//  El español es la clave: client/i18n/<idioma>/*.json son diccionarios
//  {"texto en español": "translation"}. Este script busca en los .gd los
//  textos que se ven en pantalla y dice cuales faltan.
//
//    node tools/i18n.js estado [en]            cuanto falta, script a script
//    node tools/i18n.js faltan <archivos...>   escribe client/i18n/_faltan_<idioma>.json
//                                              con lo que falta de esos scripts
//                                              (idioma con IDIOMA=, de serie en)
//    node tools/i18n.js envuelve <archivos...> mete en tr() los textos con datos:
//                                              "Hay %d" % n  ->  tr("Hay %d") % n
//                                              "Hola " + x   ->  tr("Hola ") + x
//    node tools/i18n.js sobran [en]            claves que ya no salen en ningun .gd
//
//  Los <archivos> son rutas a .gd o nombres sueltos (MenuPausa) que se buscan
//  en client/scripts.
//
//  Lo que cuenta como texto de pantalla es una suposicion (ver `esTexto`):
//  sobra algo (un nombre de nodo que parece una palabra) pero no estorba,
//  porque solo se traduce lo que coincide entero.
// ============================================================
'use strict';
const fs = require('fs');
const path = require('path');

const RAIZ = path.join(__dirname, '..', 'client');
const SCRIPTS = path.join(RAIZ, 'scripts');
const I18N = path.join(RAIZ, 'i18n');

// --- Leer los textos de un .gd ---

/** Los literales de un .gd: [{s, linea, crudo, ini, fin, conFormato, estatica}] */
function literales(src) {
    const out = [];
    let i = 0, linea = 1;
    let estatica = false;               // dentro de una static func
    let iniLinea = 0;
    const n = src.length;
    while (i < n) {
        const c = src[i];
        if (c === '\n') { linea++; i++; iniLinea = i; continue; }
        if (c === '#') { while (i < n && src[i] !== '\n') i++; continue; }
        // Cabeceras de funcion: se mira al empezar la linea
        if (i === iniLinea) {
            const resto = src.slice(i, i + 40);
            if (/^static func\b/.test(resto)) estatica = true;
            else if (/^func\b/.test(resto)) estatica = false;
        }
        if (c === '"' || c === "'") {
            const triple = src.startsWith(c.repeat(3), i);
            const q = triple ? c.repeat(3) : c;
            const ini = i;
            // Prefijos &"" (StringName), ^"" (NodePath) y r"" (crudo)
            const prev = src[i - 1];
            const prefijo = prev === '&' || prev === '^' ? prev : (prev === 'r' && !/\w/.test(src[i - 2] || '') ? 'r' : '');
            i += q.length;
            let s = '';
            const l0 = linea;
            while (i < n && !src.startsWith(q, i)) {
                if (src[i] === '\\' && prefijo !== 'r') {
                    const e = src[i + 1];
                    const mapa = { n: '\n', t: '\t', '"': '"', "'": "'", '\\': '\\', r: '\r' };
                    if (e in mapa) { s += mapa[e]; i += 2; continue; }
                    if (e === 'u') { s += String.fromCharCode(parseInt(src.substr(i + 2, 4), 16)); i += 6; continue; }
                    if (e === 'U') { s += String.fromCodePoint(parseInt(src.substr(i + 2, 6), 16)); i += 8; continue; }
                    if (e === '\n') { i += 2; linea++; continue; }
                    s += e; i += 2; continue;
                }
                if (src[i] === '\n') linea++;
                s += src[i++];
            }
            i += q.length;
            const fin = i;
            // Lo que sigue y lo que va antes, para decidir si es texto
            const despues = src.slice(fin, fin + 3);
            const antes = src.slice(Math.max(iniLinea, ini - 60), ini);
            const lineaAntes = src.slice(iniLinea, ini);
            out.push({
                s, linea: l0, ini: prefijo ? ini - 1 : ini, fin, prefijo, triple,
                conFormato: /^\s*%(?!=)/.test(despues),
                // Trozo de una suma de textos: "Hola " + nombre
                enSuma: /^\s*\+(?!=)/.test(despues) || /\+\s*$/.test(antes),
                // Ahi no se puede llamar a tr()
                enConst: /^\s*(?:const|@export)\b/.test(lineaAntes),
                estatica, antes, despues: src.slice(fin, fin + 20),
            });
            continue;
        }
        i++;
    }
    return out;
}

// Llamadas cuyo argumento nunca se ve en pantalla
const NO_PANTALLA = /(?:\bprint|prints|printerr|print_debug|push_warning|push_error|preload|load|get_node|get_node_or_null|has_node|find_child|has_method|call|call_deferred|callv|connect|is_connected|disconnect|emit_signal|add_to_group|is_in_group|remove_from_group|call_group|get_nodes_in_group|get_first_node_in_group|get_environment|has_environment|get_setting|set_meta|get_meta|has_meta|remove_meta|get_value|set_value|has_section_key|has_section|get_theme_\w+|add_theme_\w+_override|has_theme_\w+|set_shader_parameter|get_shader_parameter|get_animation|has_animation|play|travel|set_deferred|set|get|has|erase|find|begins_with|ends_with|contains|split|replace|rsplit|trim_prefix|trim_suffix|match|search|sub|create_from_string|compile|to_lower|open|file_exists|dir_exists|Callable|StringName|NodePath|ClassDB\.\w+|is_action_\w+|InputMap\.\w+|send_\w+|_send|enviar|send|Ajustes\.\w+|_ajuste|ajuste|metodo|property_list_changed|get_or_add)\s*\(\s*(?:[^()]*,\s*)?$/;

function esTexto(L) {
    const s = L.s;
    if (L.prefijo === '&' || L.prefijo === '^') return false;
    if (!/\p{L}/u.test(s)) return false;
    if (/:\/\/|^\/root\/|^res:|^user:|\.(gd|tscn|tres|png|jpg|ogg|wav|glb|json|cfg|gdshader|svg|ttf|otf)\b/.test(s)) return false;
    if (/^[a-z0-9_.\/:-]+$/.test(s)) return false;          // claves, rutas, ids
    if (/^[A-Z0-9_]+$/.test(s) && s.includes('_')) return false; // CONSTANTES
    if (/^[A-Za-z][A-Za-z0-9]*[A-Z][A-Za-z0-9]*$/.test(s) && !/\s/.test(s) && /[a-z]/.test(s[0])) return false; // camelCase
    if (/^(?:[A-Z][a-z0-9]+){2,}[0-9]*$/.test(s) && !/[áéíóúñ]/.test(s)) return false;   // PascalCase (nodos, clases)
    if (/^#[0-9a-fA-F]{3,8}$/.test(s)) return false;
    if (/^\[\/?[a-z_]+(=[^\]]*)?\]$/.test(s)) return false;  // una etiqueta BBCode sola
    // Clave de diccionario {"clave": ...}
    if (/^\s*:/.test(L.despues) && !/\s/.test(s)) return false;
    // Comparaciones y casos: == "x", match "x":
    if (/(==|!=|\bin)\s*$/.test(L.antes) && !/\s/.test(s)) return false;
    if (NO_PANTALLA.test(L.antes)) return false;
    // Una sola palabra en minusculas sin acentos: casi siempre una clave
    if (/^[a-z]+$/.test(s)) return false;
    // Nombres de nodo y claves con datos: "Caja_" + id, "Celda%d", "%s|%s"
    if (!/\s/.test(s) && !/[áéíóúñÁÉÍÓÚÑ]/.test(s) && (/[_|;]/.test(s) || /^[A-Za-z]+%/.test(s) || /^[a-z]%/.test(s))) return false;
    if (/^[%sd.0-9:,|_ -]*$/.test(s.replace(/%[-+0-9.]*[sdfx]/g, ''))) return false;  // solo huecos y signos
    return true;
}

// --- Diccionarios ---

function leeIdioma(idioma) {
    const dir = path.join(I18N, idioma);
    const out = {};
    if (!fs.existsSync(dir)) return out;
    for (const f of fs.readdirSync(dir)) {
        if (!f.endsWith('.json')) continue;
        const d = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'));
        for (const k in d) if (d[k] !== '') out[k] = d[k];
    }
    return out;
}

function archivos(args) {
    if (!args.length) {
        const todos = [];
        const anda = (d) => {
            for (const f of fs.readdirSync(d)) {
                const p = path.join(d, f);
                if (fs.statSync(p).isDirectory()) anda(p);
                else if (f.endsWith('.gd')) todos.push(p);
            }
        };
        anda(SCRIPTS);
        return todos;
    }
    return args.map((a) => {
        if (fs.existsSync(a)) return a;
        const p = path.join(SCRIPTS, a.endsWith('.gd') ? a : a + '.gd');
        if (!fs.existsSync(p)) throw new Error('No existe: ' + a);
        return p;
    });
}

function textosDe(f) {
    return literales(fs.readFileSync(f, 'utf8')).filter(esTexto);
}

// --- Ordenes ---

const [orden, ...resto] = process.argv.slice(2);
const IDIOMA = process.env.IDIOMA || 'en';

if (orden === 'estado') {
    const dic = leeIdioma(resto[0] || IDIOMA);
    let total = 0, hechos = 0;
    const filas = [];
    for (const f of archivos([])) {
        const ts = [...new Set(textosDe(f).map((l) => l.s))];
        if (!ts.length) continue;
        const h = ts.filter((s) => s in dic).length;
        total += ts.length; hechos += h;
        filas.push([path.relative(SCRIPTS, f), h, ts.length]);
    }
    filas.sort((a, b) => (b[2] - b[1]) - (a[2] - a[1]));
    for (const [f, h, t] of filas) console.log(`${String(t - h).padStart(5)} faltan  ${String(h).padStart(4)}/${String(t).padEnd(5)} ${f}`);
    console.log(`\nTOTAL: ${hechos}/${total} (${(100 * hechos / Math.max(1, total)).toFixed(1)} %)  diccionario: ${Object.keys(dic).length} claves`);
} else if (orden === 'faltan') {
    const dic = leeIdioma(IDIOMA);
    const falta = {};
    for (const f of archivos(resto)) {
        for (const l of textosDe(f)) if (!(l.s in dic)) falta[l.s] = '';
    }
    const salida = path.join(I18N, `_faltan_${IDIOMA}.json`);
    fs.mkdirSync(I18N, { recursive: true });
    fs.writeFileSync(salida, JSON.stringify(falta, null, '\t') + '\n');
    console.log(`${Object.keys(falta).length} textos sin traducir -> ${path.relative(process.cwd(), salida)}`);
} else if (orden === 'envuelve') {
    for (const f of archivos(resto)) {
        let src = fs.readFileSync(f, 'utf8');
        // Una variable o parametro llamado tr tapa a tr(): ahi se usa Idioma.t()
        const tapado = /\b(?:var|for)\s+tr\b|[(,]\s*tr\s*[:,)]/.test(src);
        const cambios = literales(src).filter((l) => (l.conFormato || l.enSuma) && !l.enConst && esTexto(l)
            && !/\.name\s*=\s*\(?\s*$/.test(l.antes)
            && !/\btr\(\s*$|translate\(\s*$|Idioma\.t\(\s*$/.test(l.antes));
        // De atras adelante para no mover las posiciones
        for (const l of cambios.reverse()) {
            const fn = l.estatica || tapado ? 'Idioma.t(' : 'tr(';
            src = src.slice(0, l.ini) + fn + src.slice(l.ini, l.fin) + ')' + src.slice(l.fin);
        }
        if (cambios.length) fs.writeFileSync(f, src);
        console.log(`${String(cambios.length).padStart(4)} envueltos  ${path.relative(SCRIPTS, f)}`);
    }
} else if (orden === 'sobran') {
    const dic = leeIdioma(resto[0] || IDIOMA);
    const vistos = new Set();
    for (const f of archivos([])) for (const l of literales(fs.readFileSync(f, 'utf8'))) vistos.add(l.s);
    const sobran = Object.keys(dic).filter((k) => !vistos.has(k));
    console.log(sobran.join('\n'));
    console.log(`\n${sobran.length} claves sin uso`);
} else {
    console.log(fs.readFileSync(__filename, 'utf8').split('\n').slice(1, 22).join('\n'));
}
