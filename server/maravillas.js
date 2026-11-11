'use strict';

// ============================================================
//  MARAVILLAS POR PLANETA (24/10/2026)
//
//  De una a tres formaciones unicas por planeta que se ven desde muy lejos
//  y sirven para orientarse: arcos de roca gigantes en los desiertos y
//  cañones, geodas de cristales gigantes en los exoticos y en las comarcas
//  de cristales, arboles colosales en los templados (y en algunas comarcas),
//  geiseres gigantes en los helados y en los campos de geiseres (con su
//  erupcion periodica, la misma para todos: CICLO) y volcanes activos en los
//  volcanicos y sus comarcas (humo y lava viva). Mas tipos vendran por
//  tandas, siempre con la aprobacion del modelo por el usuario.
//
//  Todo sale de la semilla del planeta (no se guarda nada) y es puro: mismo
//  planeta, mismos asentamientos y mismos caminos, mismas maravillas.
//
//  LOS MODELOS son pocos y de calidad (blender/maravillas.py, horneados al
//  juego con blender/maravillas_juego.py): cada uno trae su ficha en
//  maravillas_kit/<tipo>_<semilla>.json con sus medidas y sus PIES (los
//  puntos donde toca el suelo, en ejes de Godot). Cada planeta elige
//  variante, escala, giro y nombre, asi que no se ven dos iguales.
//
//  EL SITIO: tierra firme sin agua bajo los pies, lejos de la ciudad y de
//  los pueblos (LEJOS_*), fuera de los caminos y sobre el suelo mas llano
//  que se encuentre para sus pies: solo si el desnivel entre ellos es pequeño
//  para su altura. La base va HUNDE m bajo el suelo del centro, y el cliente
//  pega la parte de abajo del modelo al relieve de alrededor
//  (MaravillasPlaneta._adapta): ni flota ni se entierra de mas.
//
//  Va en los datos del planeta (citiesForSystem, como los circuitos): son
//  1-3 por planeta y el cliente las monta por cercania
//  (client/scripts/MaravillasPlaneta.gd).
// ============================================================

const fs = require('fs');
const path = require('path');
const Terrain = require('./planet_terrain');
const Cities = require('./planet_cities');
const Comarcas = require('./comarcas.js');
const Puestos = require('./puestos.js');
const CaminosMundo = require('./caminos_mundo.js');
const { marco, norm } = require('./hitos_colocador');

const VERSION = 1;
const LEJOS_CIUDAD = 8000;       // m del borde de la ciudad
const LEJOS_PUEBLO = 6000;       // m del borde de cada pueblo
const LEJOS_RUINA = 2500;
const LEJOS_CAMINO = 250;        // m entre el camino y el borde de la maravilla
const SEPARACION = 20000;        // m entre dos maravillas del mismo planeta
const CANDIDATAS = 1600;         // direcciones que se prueban por maravilla
const FINAS = 36;                // las mas llanas de la pasada gruesa que se miden pie a pie
const GIROS = 6;                 // giros que se prueban en cada sitio fino
const HUNDE = 1.0;               // m bajo el suelo del centro (el cliente pega los pies al relieve)
const MARGEN_AGUA = 0.006;
// La erupcion del geiser: cada cuanto (s) y cuanto dura. Lo bastante a menudo para verla al pasar.
const CICLO = { periodo: [240, 480], dura: [45, 75] };       // elevacion sobre el mar que aun cuenta como agua (como caminos)

// Lo que pide cada tipo: en que planetas o comarcas sale, la escala y el desnivel que aguanta entre
// sus pies (fraccion de su altura), y sus nombres ({apellido}, {epiteto}, {propio}).
const TIPOS = {
    arco: {
        familias: ['arido', 'canon'],
        comarcas: ['dunas_rojas', 'bandas', 'pedregal', 'canon_verde'],
        escala: [0.85, 1.2],
        desnivel: 0.11,
        firma: 'geologica',
        nombres: [
            'el Arco de {apellido}', 'el Arco {epiteto}', 'el Puente de {propio}', 'la Ventana de {apellido}',
            'el Ojo de {propio}', 'la Puerta {epiteto}', 'el Arco de {propio}', 'el Puente {epiteto}',
            'la Ventana {epiteto}', 'el Umbral de {apellido}', 'el Ojo {epiteto}', 'la Arcada de {propio}',
            'el Arco de {propio} {epiteto}', 'la Puerta de {apellido} {epiteto}'
        ],
    },
    arbol: {
        familias: ['templado'],
        comarcas: ['pradera', 'otono', 'taiga', 'setas', 'luminosa', 'pantano'],
        escala: [0.85, 1.15],
        desnivel: 0.12,
        firma: 'vida',
        nombres: [
            'el Gran Árbol de {propio}', 'el Abuelo {epiteto}', 'la Ceiba de {apellido}', 'el Árbol {epiteto}',
            'el Patriarca de {propio}', 'la Higuera de {apellido}', 'el Viejo de {propio}',
            'el Árbol de {apellido}', 'la Madre {epiteto}', 'el Gigante de {propio}', 'la Ceiba {epiteto}',
            'el Guardián de {apellido}', 'el Árbol de {propio} {epiteto}',
            'la Higuera de {apellido} {epiteto}'
        ],
    },
    geiser: {
        familias: ['helado'],
        comarcas: ['geiseres', 'hielo_azul', 'tundra', 'bosque_nevado'],
        escala: [0.9, 1.15],
        desnivel: 0.35,
        firma: 'termal',
        nombres: [
            'el Géiser de {apellido}', 'el Viejo Fiel de {propio}', 'la Fuente {epiteto}',
            'el Surtidor de {propio}', 'el Aliento de {apellido}', 'la Caldera {epiteto}',
            'el Vigía de {propio}', 'el Géiser {epiteto}', 'el Surtidor {epiteto}', 'la Fuente de {apellido}',
            'el Resoplido de {propio}', 'el Aliento {epiteto}', 'el Géiser de {propio} {epiteto}',
            'la Fuente de {apellido} {epiteto}'
        ],
    },
    volcan: {
        familias: ['volcanico'],
        comarcas: ['ceniza', 'azufre', 'lava', 'basalto'],
        escala: [0.85, 1.1],
        // Mide kilometros: su pie se adapta al relieve en mas altura (MaravillasPlaneta.ADAPTA_ALTO).
        desnivel: 0.3,
        firma: 'termal',
        nombres: [
            'el Volcán {epiteto}', 'el Monte {propio}', 'la Caldera de {apellido}', 'la Fragua de {propio}',
            'el Pico {epiteto}', 'el Cono de {apellido}', 'la Boca {epiteto}', 'el Monte de {apellido}',
            'la Fragua {epiteto}', 'el Cono {epiteto}', 'la Caldera {epiteto}', 'el Volcán de {propio}',
            'el Monte {propio} {epiteto}', 'la Caldera de {apellido} {epiteto}'
        ],
    },
    cristales: {
        familias: ['exotico'],
        comarcas: ['cristales'],
        escala: [0.85, 1.15],
        desnivel: 0.16,
        firma: 'cristal',
        nombres: [
            'la Geoda {epiteto}', 'las Agujas de {apellido}', 'la Corona de {propio}',
            'los Cristales de {propio}', 'el Jardín de Cristal de {apellido}', 'la Catedral {epiteto}',
            'las Lanzas de {propio}', 'la Geoda de {apellido}', 'las Agujas {epiteto}', 'la Corona {epiteto}',
            'el Jardín {epiteto}', 'la Catedral de {propio}', 'la Geoda de {propio} {epiteto}',
            'las Lanzas de {apellido} {epiteto}'
        ],
    },
};

const APELLIDOS = [
    'Kestrel', 'Tycho', 'Varga', 'Halloran', 'Osei', 'Lindqvist', 'Moreau', 'Abara', 'Duarte', 'Novak',
    'Ibsen', 'Quispe', 'Sorensen', 'Zubiri', 'Okafor', 'Brandt', 'Aranda', 'Nakamura', 'Saavedra', 'Adeyemi',
    'Ishikawa', 'Benavides', 'Corvino', 'Iturbe', 'Mendaro', 'Achterberg', 'Lund', 'Montero', 'Arriaga',
    'Belmonte', 'Cárdenas', 'Dalgaard', 'Esquivel', 'Ferraro', 'Galván', 'Hallström', 'Iriarte', 'Jaramillo',
    'Kowalczyk', 'Larrea', 'Mbeki', 'Nordahl', 'Oyarzun', 'Pellegrini', 'Quintana', 'Rasmussen', 'Salgado',
    'Takeda', 'Urquiza', 'Vásquez', 'Wieland', 'Yáñez', 'Zamora', 'Arévalo', 'Bergström', 'Castellanos',
    'Dumont', 'Echeverría', 'Forsberg', 'Garmendia', 'Hidalgo', 'Ilunga', 'Juárez', 'Kaminski', 'Lobo',
    'Marchetti', 'Nyberg', 'Olabarría', 'Prado', 'Ribeiro', 'Sandoval', 'Toledo', 'Ulloa', 'Villalba'];
const PROPIOS = [
    'Kestrel', 'Tycho', 'Ardán', 'Velmira', 'Orisca', 'Halvar', 'Senna', 'Corvan', 'Ilse', 'Brann', 'Teodora',
    'Maelis', 'Odrán', 'Yaret', 'Suvi', 'Calder', 'Nerea', 'Aldric', 'Imara', 'Ostrava', 'Belén', 'Tamsin',
    'Ruvo', 'Zahir', 'Elowen', 'Grisel', 'Anouk', 'Ciro', 'Aurelia', 'Bastián', 'Dalia', 'Emeric', 'Fiora',
    'Gael', 'Hesper', 'Iria', 'Kael', 'Lirio', 'Mirena', 'Nadir', 'Orla', 'Pelayo', 'Quila', 'Rhea', 'Sabela',
    'Tiziano', 'Uxía', 'Valen', 'Xela', 'Yago', 'Zoela', 'Ainhoa', 'Brisa', 'Cirilo', 'Eira', 'Fabián',
    'Greta', 'Inés', 'Jonás', 'Kira', 'Leandro', 'Maura', 'Nilo', 'Olvido', 'Rocío', 'Tobías', 'Úrsula',
    'Vera', 'Yara', 'Zenón'];
const EPITETOS = [
    'del Último Sol', 'de los Siete Ecos', 'del Viento Sordo', 'de la Marea Quieta', 'de las Mil Voces',
    'del Silencio Largo', 'de la Luz Doblada', 'del Eco Roto', 'de las Dos Sombras', 'del Primer Frío',
    'de la Espera', 'del Hueso Blanco', 'de la Brasa Fría', 'del Agua Vieja', 'de los Que Esperan',
    'del Paso Lento', 'de la Sed', 'del Alba Rota', 'de la Sal Antigua', 'del Fuego Dormido',
    'de las Tres Lunas', 'del Viento Negro', 'de la Ceniza Blanca', 'del Último Faro', 'de los Ecos Lentos',
    'de la Niebla Alta', 'del Sol Cansado', 'de la Luz Partida', 'del Agua Dulce', 'de las Horas Largas',
    'del Norte Perdido', 'de la Piedra Viva', 'de los Mil Pasos', 'del Cielo Bajo', 'de la Noche Clara',
    'del Hierro Viejo', 'de la Hondonada', 'de los Peregrinos', 'del Primer Vuelo', 'de la Última Caravana',
    'del Silbo', 'de la Memoria', 'de los Náufragos', 'del Polvo Rojo', 'de la Sombra Larga', 'del Juramento',
    'de la Tregua', 'de los Olvidados', 'del Eco Hondo', 'de la Espiga', 'del Lucero', 'de la Brecha',
    'de la Calma Chicha', 'del Granizo', 'de la Llama Azul', 'de los Dos Ríos', 'de la Cumbre Muda',
    'del Reloj Parado', 'de la Vigilia', 'del Mal Paso'];

// ------------------------------------------------------------
//  El kit: las fichas de los modelos (maravillas_juego.py)
// ------------------------------------------------------------

let _kit = null;
/** { arco: [ficha, ...], cristales: [...] } ordenadas por semilla. */
function kit() {
    if (_kit) return _kit;
    _kit = {};
    const dir = path.join(__dirname, 'maravillas_kit');
    if (fs.existsSync(dir)) {
        for (const f of fs.readdirSync(dir).sort()) {
            if (!f.endsWith('.json')) continue;
            const k = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'));
            if (!TIPOS[k.tipo]) continue;
            (_kit[k.tipo] = _kit[k.tipo] || []).push(k);
        }
        for (const t in _kit) _kit[t].sort((a, b) => a.semilla - b.semilla);
    }
    return _kit;
}

// ------------------------------------------------------------
//  Azar y vectores
// ------------------------------------------------------------

function rng(n) {
    let a = n >>> 0;
    return () => {
        a = (a + 0x6d2b79f5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}
function hash(txt) {
    let h = 2166136261;
    for (let i = 0; i < txt.length; i++) {
        h ^= txt.charCodeAt(i);
        h = Math.imul(h, 16777619);
    }
    return h >>> 0;
}
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const angulo = (a, b) => Math.acos(Math.max(-1, Math.min(1, dot(a, b))));

function familiaDe(planeta) {
    const f = planeta.perfil && planeta.perfil.familia;
    if (f) return f;
    return { desert: 'arido', ice: 'helado', volcanic: 'volcanico', canyon: 'canon' }[planeta.planetType] || 'templado';
}

// ------------------------------------------------------------
//  El sitio
// ------------------------------------------------------------

/** ¿Puede salir una maravilla de tipo `t` en la direccion `d`? (familia, comarca, sin nieve). */
function cabe(planeta, t, d, familia) {
    const T = TIPOS[t];
    const com = Comarcas.en(planeta, d);
    if (!T.familias.includes(familia) && !(com && T.comarcas.includes(com))) return false;
    // En la nieve no sale nada salvo el geiser (que es de alli).
    if (t !== 'geiser' && Puestos.estiloDe(planeta, d) === 'nieve') return false;
    if (t === 'arbol' && (com === 'sabana' || !verdeEn(planeta, d, com))) return false;
    // El geiser, solo sobre nieve: sus bordes nevados (horneados) sobre suelo pardo eran una losa blanca.
    if (t === 'geiser' && Puestos.estiloDe(planeta, d) !== 'nieve') return false;
    return true;
}

/**
 * ¿Pinta el cliente hierba en `d`? La cuenta de planet_biomes.gdshader: la franja arida de latitudes
 * medias, la tundra hacia los polos, la estepa de las alturas y la playa junto al mar. El arbol colosal,
 * en la hierba (sobre la arena desentonaba).
 */
function verdeEn(planeta, d, com) {
    const R = planeta.radius || 7000;
    const lat = Math.abs(d[1]);
    const elev = Terrain.planetElevation(d[0], d[1], d[2], planeta.terrainSeed || 0, R);
    const alt = (elev - (planeta.seaLevel || 0)) * 7000.0 * Terrain.AMPLITUDE_RATIO;
    const sm = (a, b, x) => { const t = Math.max(0, Math.min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
    // El cliente rompe la franja arida con ruido (hasta +-0,25) y dora la estepa desde 40-95 m: solo
    // donde ni con ese ruido sale arena, y por debajo de la estepa.
    const arid = Math.min(1, sm(0.16, 0.38, lat) * (1 - sm(0.40, 0.62, lat)) * 1.35);
    const tundra = sm(0.58, 0.82, lat);
    const comVerde = ['pradera', 'otono', 'taiga', 'setas', 'luminosa', 'pantano'].includes(com);
    return arid < (comVerde ? 0.1 : 0.01) && tundra < 0.05 && alt > 20 && alt < 40;
}

/**
 * La cota de los pies de la ficha `f` puesta en `d` con giro `a` y escala `s`: { lo, hi, agua }, en
 * metros a lo largo de la vertical del sitio, desde el suelo del centro (r0).
 */
function pisada(planeta, d, f, a, s, pies = f.pies) {
    const R = planeta.radius || 7000;
    const seed = planeta.terrainSeed || 0;
    const mar = planeta.seaLevel || 0;
    const m = marco(d);
    const { n, ex, ez } = m;
    const r0 = Terrain.planetSurfaceRadius(n[0], n[1], n[2], R, seed, mar);
    const O = [n[0] * r0, n[1] * r0, n[2] * r0];
    const c = Math.cos(a), sn = Math.sin(a);
    let lo = Infinity, hi = -Infinity, agua = false;
    for (const [px, pz] of pies) {
        // El giro de Godot sobre la vertical (Basis(Vector3.UP, a)): x' = x c + z s, z' = -x s + z c.
        const x = (px * c + pz * sn) * s, z = (-px * sn + pz * c) * s;
        const q = norm([O[0] + ex[0] * x + ez[0] * z, O[1] + ex[1] * x + ez[1] * z, O[2] + ex[2] * x + ez[2] * z]);
        if (Terrain.planetElevation(q[0], q[1], q[2], seed, R) <= mar + MARGEN_AGUA) agua = true;
        const r = Terrain.planetSurfaceRadius(q[0], q[1], q[2], R, seed, mar);
        const h = dot([q[0] * r - O[0], q[1] * r - O[1], q[2] * r - O[2]], n);
        if (h < lo) lo = h;
        if (h > hi) hi = h;
    }
    return { lo, hi, agua, r0, m };
}

/** Ocho puntos en un anillo (la pasada gruesa: si ahi ya hay desnivel, no merece mirar los pies). */
function anillo(f) {
    const r = f.radio * 0.6;
    const out = [[0, 0]];
    for (let k = 0; k < 8; k++) out.push([Math.cos(k * Math.PI / 4) * r, Math.sin(k * Math.PI / 4) * r]);
    return out;
}

/** Lo que hay que esquivar (fijo: ciudad, pueblos, ruinas) como [{d, m}]. */
function evitarDe(planeta) {
    const ev = [];
    for (const c of planeta.cities || []) if (isFinite(c.nx)) ev.push({ d: norm([c.nx, c.ny, c.nz]), m: (c.cityRadius || 900) + LEJOS_CIUDAD });
    for (const p of planeta.puestos || []) if (isFinite(p.nx)) ev.push({ d: norm([p.nx, p.ny, p.nz]), m: (p.plataformaRadio || 100) + (p.talud || 0) + LEJOS_PUEBLO });
    for (const p of planeta.pois || []) if (isFinite(p.nx)) ev.push({ d: norm([p.nx, p.ny, p.nz]), m: ((p.plano && p.plano.radio) || p.radius || 250) + LEJOS_RUINA });
    return ev;
}

/**
 * El nombre de una maravilla de tipo `t`. Con listas cortas (7 plantillas, 17-28 piezas: ~160 nombres
 * por tipo) dos planetas acababan con «la Boca de los Que Esperan». Ahora hay mas plantillas y piezas,
 * y 7 de cada 10 llevan dos piezas (a la que no tiene epiteto se le añade uno, «el Arco de Kestrel del
 * Alba Rota»; a la de solo epiteto, un nombre, «el Volcán de Kael del Último Sol»): decenas de miles por
 * tipo. `genera` no repite nombre dentro del mismo planeta (`usados`).
 */
function nombre(t, az, usados = []) {
    const uno = (l) => l[Math.floor(az() * l.length) % l.length];
    let n = '';
    for (let k = 0; k < 8; k++) {
        let pl = uno(TIPOS[t].nombres);
        const extra = az() < 0.7;
        if (extra && !pl.includes('{epiteto}')) pl += ' {epiteto}';
        else if (extra && !pl.includes('{propio}') && !pl.includes('{apellido}')) pl = pl.replace('{epiteto}', 'de {propio} {epiteto}');
        n = pl.replace('{apellido}', uno(APELLIDOS))
            .replace('{propio}', uno(PROPIOS))
            .replace('{epiteto}', uno(EPITETOS));
        if (!usados.includes(n)) break;
    }
    return n;
}

/** Direcciones casi uniformes (espiral de Fibonacci) giradas al azar: no se amontonan. */
function candidatas(n, az) {
    const out = [];
    const off = az() * n;
    const giro = az() * Math.PI * 2;
    for (let i = 0; i < n; i++) {
        const k = (i + off) % n;
        const z = 1 - 2 * (k + 0.5) / n;
        const r = Math.sqrt(Math.max(0, 1 - z * z));
        const a = k * 2.399963229728653 + giro;
        out.push([r * Math.cos(a), z, r * Math.sin(a)]);
    }
    return out;
}

// ------------------------------------------------------------
//  Las maravillas de un planeta
// ------------------------------------------------------------

/**
 * Las maravillas de `planeta` (con cities, puestos, pois y caminos ya puestos):
 * [{ id, tipo, modelo, nombre, nx, ny, nz, ex, ez, r0, y, giro, escala, radio, alto, firma, color? }]
 * El marco es el de los hitos (Basis(ex, n, ez) en Godot, origen en el suelo del centro, r0); `y` es
 * la cota de la base en ese marco y `giro` el giro sobre la vertical.
 */
function genera(planeta) {
    if (!planeta || planeta.gaseoso || planeta.planetType === 'gas') return [];
    if (process.env.NAVES_SIN_MARAVILLAS === '1') return [];
    const K = kit();
    const familia = familiaDe(planeta);
    const tipos = Object.keys(TIPOS).filter((t) => (K[t] || []).length);
    if (!tipos.length) return [];
    const R = planeta.radius || 7000;
    const seed = planeta.terrainSeed || 0;
    const mar = planeta.seaLevel || 0;
    const az = rng(hash(`${planeta.id}|${seed}|maravillas`));
    const cuantas = Math.min(3, (R < 60000 ? 1 : 2) + (az() < 0.35 ? 1 : 0));
    const evitar = evitarDe(planeta).map((e) => ({ d: e.d, c: Math.cos(e.m / R) }));
    const lejosDeTodo = (d, extra) => !evitar.some((e) => dot(d, e.d) > Math.cos(Math.acos(e.c) + extra / R));
    const out = [];
    // Las direcciones que valen para cada tipo (familia, comarca, tierra): una vez por planeta.
    const dirs = candidatas(CANDIDATAS, az);
    const valen = {};
    for (const t of tipos) valen[t] = [];
    for (const d of dirs) {
        if (Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + MARGEN_AGUA * 2) continue;
        for (const t of tipos) if (cabe(planeta, t, d, familia)) valen[t].push(d);
    }
    const posibles = tipos.filter((t) => valen[t].length);
    for (let i = 0; i < cuantas && posibles.length; i++) {
        // El tipo: al azar entre los que caben, sin repetir mientras queden otros.
        const usados = out.map((o) => o.tipo);
        let libres = posibles.filter((t) => !usados.includes(t));
        // La primera, la propia de la familia del planeta (arco en los aridos, geoda en los exoticos,
        // arbol en los templados); las demas pueden venir de sus comarcas.
        const propias = libres.filter((t) => TIPOS[t].familias.includes(familia));
        if (!out.length && propias.length) libres = propias;
        const t = (libres.length ? libres : posibles)[Math.floor(az() * (libres.length || posibles.length))];
        const fichas = K[t];
        const usadasF = out.filter((o) => o.tipo === t).map((o) => o.modelo);
        let f = fichas[Math.floor(az() * fichas.length)];
        if (usadasF.includes(f.nombre) && fichas.length > 1) f = fichas.find((x) => !usadasF.includes(x.nombre)) || f;
        const T = TIPOS[t];
        const s = T.escala[0] + (T.escala[1] - T.escala[0]) * az();
        const radio = f.radio * s;
        // Pasada gruesa: lejos de todo y de las otras maravillas, sin camino cerca; el desnivel de un anillo.
        const gruesas = [];
        const anill = anillo(f);
        for (const d of valen[t]) {
            if (!lejosDeTodo(d, radio)) continue;
            if (out.some((o) => angulo(d, [o.nx, o.ny, o.nz]) * R < SEPARACION)) continue;
            const p = pisada(planeta, d, f, 0, s, anill);
            if (p.agua) continue;
            gruesas.push({ d, rel: p.hi - p.lo });
        }
        gruesas.sort((a, b) => a.rel - b.rel);
        // Fina: las mas llanas, pie a pie y con varios giros.
        let mejor = null;
        for (const g of gruesas.slice(0, FINAS)) {
            if (CaminosMundo.cerca(planeta, g.d, radio + LEJOS_CAMINO)) continue;
            const a0 = az() * Math.PI * 2;
            for (let k = 0; k < GIROS; k++) {
                const a = a0 + k * Math.PI * 2 / GIROS;
                const p = pisada(planeta, g.d, f, a, s);
                if (p.agua) continue;
                const rel = (p.hi - p.lo) / (f.alto * s);
                if (rel > T.desnivel) continue;
                // Un poco de azar en el orden: no siempre el llano mas perfecto.
                const nota = rel * (0.8 + 0.4 * az());
                if (!mejor || nota < mejor.nota) mejor = { d: g.d, a, p, nota };
            }
        }
        if (!mejor) continue;
        const { n, ex, ez } = mejor.p.m;
        const r6 = (v) => +v.toFixed(6);
        const az2 = rng(hash(`${planeta.id}|maravilla|${i}`));
        const o = {
            id: `${planeta.id}_m${i}`,
            tipo: t,
            modelo: f.nombre,
            nombre: nombre(t, az2, out.map((x) => x.nombre)),
            nx: r6(n[0]), ny: r6(n[1]), nz: r6(n[2]),
            ex: ex.map(r6), ez: ez.map(r6),
            r0: +mejor.p.r0.toFixed(3),
            y: -HUNDE,
            giro: +mejor.a.toFixed(4),
            escala: +s.toFixed(3),
            radio: Math.round(radio),
            alto: Math.round(f.alto * s),
            firma: T.firma,
        };
        if (f.color) o.color = f.color;
        if (t === 'volcan') {
            // El humo (base, radio, altura y densidad), las luces de la lava y el vapor de las coladas.
            o.boca = f.boca;
            o.humo = f.humo;
            o.luces = f.luces;
            o.vapores = f.vapores;
            o.viento = f.viento;
        }
        if (t === 'geiser') {
            // Lo que el cliente necesita para el vapor y la erupcion, y el ciclo (segundos, sobre el reloj
            // del servidor): la erupcion empieza cuando (t + fase) % periodo pasa por 0 y dura `dura`.
            o.boca = f.boca;
            o.chorro = f.chorro;
            o.vapores = f.vapores;
            o.viento = f.viento;
            const periodo = Math.round(CICLO.periodo[0] + (CICLO.periodo[1] - CICLO.periodo[0]) * az2());
            o.ciclo = { periodo, dura: Math.round(CICLO.dura[0] + (CICLO.dura[1] - CICLO.dura[0]) * az2()),
                fase: Math.floor(az2() * periodo) };
        }
        out.push(o);
    }
    return out;
}

/** La maravilla que hay a menos de `m` m (de su borde) de la direccion `d`, o null. */
function cerca(planeta, d, m) {
    const R = (planeta && planeta.radius) || 7000;
    for (const o of (planeta && planeta.maravillas) || []) {
        if (angulo(norm(d), [o.nx, o.ny, o.nz]) * R < (o.radio || 300) + m) return o;
    }
    return null;
}

/** ¿Esta en erupcion el geiser `o` en el instante `ms` (reloj del servidor)? Y cuanto lleva (s). */
function erupcion(o, ms = Date.now()) {
    if (!o || !o.ciclo) return null;
    const t = ((ms / 1000 + o.ciclo.fase) % o.ciclo.periodo + o.ciclo.periodo) % o.ciclo.periodo;
    return { activa: t < o.ciclo.dura, lleva: t, falta: t < o.ciclo.dura ? 0 : o.ciclo.periodo - t };
}

module.exports = { VERSION, TIPOS, CICLO, kit, genera, cerca, pisada, familiaDe, erupcion, nombre };
