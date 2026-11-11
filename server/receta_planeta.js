// ============================================================
//  RECETA DE PLANETA A PARTIR DE UNA SEMILLA
//
//  Un planeta no se guarda: se describe con una RECETA -tipo, semilla
//  del relieve, nivel del mar, radio, paleta del suelo, cielo y nubes- y
//  esa receta sale entera de un numero. La misma semilla da siempre el
//  mismo planeta, asi que una galaxia de miles de sistemas no ocupa nada
//  en disco: solo se guarda lo que los jugadores cambien.
//
//  SOLO VIVE AQUI
//
//  El cliente no recalcula la receta, la recibe. Por eso se puede usar
//  un generador pseudoaleatorio entero (mulberry32) sin preocuparse de
//  que GDScript y JavaScript den lo mismo: no hay paridad que guardar.
//  La FORMA del terreno sigue saliendo de planet_terrain.js con
//  `terrainSeed`, que es lo unico que si esta replicado.
//
//  FAMILIAS, NO COLORES AL AZAR
//
//  Una paleta con cada color sorteado por separado sale de feria: pasto
//  morado junto a roca verde. Cada familia parte de una paleta coherente
//  -la de ShipController.PALETA_SUELO para las que ya existen- y la
//  receta la desplaza en bloque (tono, saturacion, brillo), de modo que
//  dos planetas templados se distinguen sin dejar de ser templados.
//
//  Los colores van en sRGB 0..1, como los `source_color` del shader.
// ============================================================

// Generador entero de 32 bits: rapido, sin estado global, y la misma
// secuencia en cualquier maquina.
function mulberry32(semilla) {
    let a = semilla >>> 0;
    return function () {
        a = (a + 0x6D2B79F5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

// --- Color: rgb <-> hsv, para mover una paleta entera sin romperla ---

function aHsv([r, g, b]) {
    const max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min;
    let h = 0;
    if (d > 1e-9) {
        if (max === r) h = ((g - b) / d) % 6;
        else if (max === g) h = (b - r) / d + 2;
        else h = (r - g) / d + 4;
        h /= 6;
        if (h < 0) h += 1;
    }
    return [h, max <= 0 ? 0 : d / max, max];
}

function aRgb([h, s, v]) {
    h = ((h % 1) + 1) % 1;
    const i = Math.floor(h * 6), f = h * 6 - i;
    const p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s);
    const c = [[v, t, p], [q, v, p], [p, v, t], [p, q, v], [t, p, v], [v, p, q]][i % 6];
    return c.map(x => Math.round(Math.min(1, Math.max(0, x)) * 1000) / 1000);
}

function mueve(rgb, dh, ks, kv) {
    const [h, s, v] = aHsv(rgb);
    return aRgb([h + dh, Math.min(1, s * ks), Math.min(1, v * kv)]);
}

const r3 = x => Math.round(x * 1000) / 1000;

// --- Paletas de partida ---
//
// Las tres primeras son copia de ShipController.PALETA_SUELO (default,
// volcanic, canyon). Las demas son nuevas.

const BASE = {
    templado: {
        shore: [0.56, 0.49, 0.34], lowland: [0.25, 0.33, 0.13], steppe: [0.52, 0.42, 0.21],
        desert: [0.55, 0.42, 0.24], rock: [0.36, 0.33, 0.30], cliff: [0.24, 0.22, 0.20],
        ice: [0.72, 0.77, 0.82], forest: [0.085, 0.13, 0.06],
        // Mar verde azulado, calibrado contra una referencia del usuario (8/10/2026):
        // a mediodia sale (~34, 95, 98) en pantalla, con la luz del cielo dentro del
        // agua (mar_luz_cielo). Antes, azul marino (28, 63, 107).
        deep: [0.04, 0.145, 0.137], shallow: [0.08, 0.33, 0.32], turquoise: [0.10, 0.52, 0.56],
        cielo: [[0.22, 0.55, 1.0], [1.0, 0.55, 0.25]],
    },
    arido: {
        shore: [0.66, 0.55, 0.38], lowland: [0.46, 0.40, 0.22], steppe: [0.62, 0.48, 0.26],
        desert: [0.72, 0.54, 0.32], rock: [0.48, 0.38, 0.30], cliff: [0.32, 0.24, 0.19],
        ice: [0.80, 0.78, 0.74], forest: [0.20, 0.22, 0.10],
        deep: [0.03, 0.12, 0.20], shallow: [0.10, 0.40, 0.42], turquoise: [0.22, 0.62, 0.58],
        cielo: [[0.48, 0.60, 0.82], [1.0, 0.62, 0.34]],
    },
    helado: {
        shore: [0.52, 0.54, 0.56], lowland: [0.36, 0.40, 0.38], steppe: [0.48, 0.48, 0.44],
        desert: [0.58, 0.58, 0.56], rock: [0.34, 0.36, 0.40], cliff: [0.20, 0.22, 0.26],
        ice: [0.82, 0.88, 0.94], forest: [0.08, 0.13, 0.12],
        deep: [0.01, 0.05, 0.12], shallow: [0.05, 0.22, 0.32], turquoise: [0.14, 0.42, 0.52],
        cielo: [[0.42, 0.66, 0.96], [0.98, 0.70, 0.52]],
    },
    volcanico: {
        shore: [0.30, 0.20, 0.15], lowland: [0.19, 0.13, 0.12], steppe: [0.28, 0.20, 0.17],
        desert: [0.34, 0.25, 0.20], rock: [0.24, 0.21, 0.20], cliff: [0.13, 0.11, 0.10],
        ice: [0.58, 0.62, 0.68], forest: [0.10, 0.08, 0.07],
        deep: [0.18, 0.03, 0.01], shallow: [0.75, 0.20, 0.03], turquoise: [0.85, 0.30, 0.05],
        cielo: [[0.52, 0.24, 0.11], [0.85, 0.45, 0.20]],
    },
    canon: {
        shore: [0.58, 0.36, 0.20], lowland: [0.52, 0.30, 0.16], steppe: [0.62, 0.38, 0.20],
        desert: [0.72, 0.42, 0.20], rock: [0.56, 0.28, 0.14], cliff: [0.34, 0.16, 0.10],
        ice: [0.85, 0.78, 0.68], forest: [0.30, 0.18, 0.10],
        deep: [0.05, 0.10, 0.14], shallow: [0.10, 0.28, 0.30], turquoise: [0.20, 0.45, 0.42],
        cielo: [[0.78, 0.56, 0.36], [1.0, 0.58, 0.32]],
    },
};

// Cuanto pesa cada familia en el sorteo. `exotico` reutiliza la paleta
// templada con el tono de la vida y del agua girado.
const FAMILIAS = [
    ['templado', 30], ['arido', 18], ['helado', 15],
    ['volcanico', 12], ['canon', 10], ['exotico', 15],
];

const TIPO_JUEGO = {
    templado: 'terrestrial', arido: 'terrestrial', helado: 'terrestrial',
    exotico: 'terrestrial', volcanico: 'volcanic', canon: 'canyon',
};

// Un seed a partir de aqui es un cañon (planet_terrain.js).
const { CANYON_SEED_BASE, HIELO_SEED_BASE, ARCHIPIELAGO_SEED_BASE, GAS_SEED_BASE } = require('./planet_terrain');

// Wipe del 15/10/2026: todos los planetas en la misma escala, de 70 a 100 km
// (las lunas, de 35 a 50, las pone galaxia.js en la entidad).
const RADIOS = [70000, 75000, 80000, 85000, 90000, 95000, 100000];
const RADIOS_LUNA = [35000, 40000, 45000, 50000];

const SILABAS = ['ka', 'ri', 'to', 'ven', 'sa', 'mor', 'lu', 'dra', 'is', 'ne',
    'tar', 'qo', 'el', 'um', 'zi', 'pha', 'ros', 'an', 'kel', 'ya'];
const ROMANOS = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII'];

function entre(rnd, a, b) { return a + (b - a) * rnd(); }

function elige(rnd, pares) {
    const total = pares.reduce((s, [, w]) => s + w, 0);
    let x = rnd() * total;
    for (const [v, w] of pares) {
        if ((x -= w) < 0) return v;
    }
    return pares[pares.length - 1][0];
}

function nombre(rnd) {
    const n = 2 + Math.floor(rnd() * 2);
    let s = '';
    for (let i = 0; i < n; i++) s += SILABAS[Math.floor(rnd() * SILABAS.length)];
    return s[0].toUpperCase() + s.slice(1) + ' ' + ROMANOS[Math.floor(rnd() * ROMANOS.length)];
}

// VARIANTES de cada familia. Sin ellas, dos planetas de la misma familia
// solo se distinguian por un tinte (la galeria lo enseño: dos cañones
// iguales, dos desiertos iguales). Cada variante mueve una parte de la
// paleta -suelo, vida, agua, hielo o cielo- con {dh, ks, kv} (tono, factor
// de saturacion, factor de brillo) y puede cambiar los rangos de mar,
// nieve, flora o lava. `azul` en el cielo lo acerca al cielo templado.
const VARIANTES = {
    templado: [
        { id: 'verde', w: 3 },
        { id: 'otonal', w: 1, vida: { dh: -0.07, ks: 1.15, kv: 1.1 } },
        { id: 'tropical', w: 1, vida: { dh: 0.04, ks: 1.25, kv: 1.1 }, agua: { dh: -0.03, ks: 1.1, kv: 1.2 },
            mar: [0.36, 0.46], nieve: [0.88, 1.0] },
        { id: 'boreal', w: 1, vida: { dh: 0.04, ks: 0.8, kv: 0.8 }, nieve: [0.66, 0.74] },
        // Mar casi total con islas pequeñas y montañosas (forma archipielago
        // de planet_terrain.js). Con mar 0,28-0,34 sale un 15-20 % de tierra.
        { id: 'archipielago', w: 1, forma: 'archipielago', vida: { dh: 0.03, ks: 1.15 },
            agua: { dh: -0.02, ks: 1.15, kv: 1.15 }, mar: [0.28, 0.34], nieve: [0.85, 1.0] },
    ],
    arido: [
        { id: 'dunas', w: 2 },
        { id: 'rojo', w: 1, suelo: { dh: -0.045, ks: 1.3, kv: 0.85 }, cielo: { dh: -0.45, ks: 0.6 } },
        { id: 'salar', w: 1, suelo: { ks: 0.4, kv: 1.3 }, agua: { dh: -0.04, kv: 1.2 } },
        { id: 'sabana', w: 1, vida: { dh: 0.02, ks: 1.1 }, flora: [0.55, 0.8], mar: [0.14, 0.24] },
    ],
    helado: [
        // Placas partidas por grietas (forma hielo). El mar va BAJO: las placas
        // estan en 0,32-0,52 y las grietas bajan a ~0,05; con el mar en
        // 0,12-0,24 solo las grietas tienen agua.
        { id: 'glaciar', w: 2, forma: 'hielo', mar: [0.12, 0.24] },
        { id: 'tundra', w: 1, nieve: [0.42, 0.56], flora: [0.3, 0.55], vida: { dh: -0.03, ks: 0.8 } },
        { id: 'azul', w: 1, forma: 'hielo', mar: [0.12, 0.24], hielo: { ks: 2.2, kv: 0.97 }, agua: { kv: 0.75 }, cielo: { dh: 0.03, ks: 1.2 } },
    ],
    volcanico: [
        { id: 'basalto', w: 2 },
        { id: 'ceniza', w: 1, suelo: { ks: 0.35, kv: 1.45 }, cielo: { ks: 0.45, kv: 1.1 }, lava: [0.3, 0.6] },
        { id: 'azufre', w: 1, suelo: { dh: 0.07, ks: 1.4, kv: 1.35 }, cielo: { dh: 0.07, ks: 0.9 } },
    ],
    canon: [
        { id: 'rojo', w: 1, suelo: { dh: -0.03, ks: 1.15, kv: 0.85 } },
        { id: 'ocre', w: 1 },
        { id: 'caliza', w: 1, suelo: { ks: 0.35, kv: 1.3 }, cielo: { azul: 0.6 } },
        { id: 'violeta', w: 1, suelo: { dh: -0.10, ks: 0.6, kv: 0.85 }, cielo: { dh: -0.12, ks: 0.6 } },
    ],
    // El tono de la vida, girado. El cielo con la saturacion a la mitad: a
    // tope, el halo verde o morado se comia el planeta en la galeria.
    exotico: [
        { id: 'purpura', w: 1, vida: { dh: 0.75, ks: 1.25 }, agua: { dh: 0.12 }, cielo: { dh: 0.18, ks: 0.5 } },
        { id: 'carmesi', w: 1, vida: { dh: 0.92, ks: 1.3 }, agua: { dh: -0.08 }, cielo: { dh: -0.55, ks: 0.45 } },
        { id: 'cian', w: 1, vida: { dh: 0.28, ks: 1.2 }, agua: { dh: 0.05 }, cielo: { dh: -0.08, ks: 0.6 } },
        // Con el agua girada hacia el verde, el turquesa salia verde: aqui va al indigo.
        { id: 'azul', w: 1, vida: { dh: 0.42, ks: 1.3, kv: 1.1 }, agua: { dh: 0.06 }, cielo: { dh: 0.12, ks: 0.55 } },
    ],
};

function rango(v, clave, defecto, rnd) {
    const [a, b] = v[clave] || defecto;
    return entre(rnd, a, b);
}

// ---------------- GIGANTES GASEOSOS ----------------
//
// Se deciden con un sorteo APARTE (otra secuencia, sacada de la semilla con
// una mezcla fija), antes que nada. Asi añadirlos no movio ningun planeta ya
// existente: la secuencia de siempre sigue siendo la misma para todo lo que
// no sale gaseoso. Meterlos como una familia mas de FAMILIAS habria cambiado
// el reparto de todas las semillas -Luuman V incluido-.
const PROB_GAS = 0.10;
const MEZCLA_GAS = 0x5bd1e995;

// Bandas de latitud (4 colores, de la zona clara al cinturon oscuro),
// tormenta, y el halo de la atmosfera.
const VARIANTES_GAS = [
    {
        id: 'joviano', w: 3,
        bandas: [[0.93, 0.88, 0.76], [0.84, 0.70, 0.52], [0.66, 0.46, 0.32], [0.48, 0.32, 0.24]],
        tormenta: [0.78, 0.34, 0.22], cielo: [[0.86, 0.72, 0.52], [1.0, 0.62, 0.34]],
    },
    {
        id: 'neptuniano', w: 2,
        bandas: [[0.62, 0.78, 0.96], [0.36, 0.56, 0.90], [0.20, 0.36, 0.76], [0.12, 0.22, 0.56]],
        tormenta: [0.08, 0.14, 0.40], cielo: [[0.36, 0.60, 1.0], [0.70, 0.62, 1.0]],
    },
    {
        id: 'saturnino', w: 2,
        bandas: [[0.96, 0.92, 0.78], [0.90, 0.82, 0.60], [0.80, 0.70, 0.48], [0.68, 0.58, 0.40]],
        tormenta: [0.94, 0.90, 0.80], cielo: [[0.92, 0.84, 0.62], [1.0, 0.74, 0.44]],
    },
    {
        id: 'toxico', w: 1,
        bandas: [[0.88, 0.92, 0.62], [0.72, 0.80, 0.36], [0.54, 0.62, 0.24], [0.36, 0.44, 0.18]],
        tormenta: [0.92, 0.70, 0.20], cielo: [[0.74, 0.86, 0.46], [1.0, 0.80, 0.30]],
    },
];

// ---------------- EL AIRE ----------------
//
// Los parametros fisicos del halo (atmosphere.gdshader): espesor optico de
// Rayleigh al cenit, de los aerosoles, y cuanto ozono. El COLOR no va aqui:
// sale de `cielo`. Tambien con su propio sorteo, por el mismo motivo que los
// gaseosos: meterlo en la secuencia de siempre habria movido todo lo que
// viene detras (nombre, radio) en todos los planetas.
const MEZCLA_AIRE = 0x27d4eb2f;

// [min, max] por familia. Mundos frios o pequeños de aire fino; volcanicos
// espesos y cargados de ceniza; desiertos y cañones con polvo.
const AIRE = {
    templado: { espesor: [0.18, 0.28], aerosoles: [0.015, 0.035], ozono: [0.8, 1.2] },
    exotico: { espesor: [0.18, 0.30], aerosoles: [0.015, 0.04], ozono: [0.4, 1.4] },
    arido: { espesor: [0.14, 0.22], aerosoles: [0.04, 0.08], ozono: [0.5, 1.0] },
    helado: { espesor: [0.10, 0.18], aerosoles: [0.005, 0.02], ozono: [0.6, 1.2] },
    volcanico: { espesor: [0.26, 0.38], aerosoles: [0.07, 0.14], ozono: [0.0, 0.3] },
    canon: { espesor: [0.10, 0.17], aerosoles: [0.05, 0.11], ozono: [0.0, 0.4] },
    gaseoso: { espesor: [0.28, 0.42], aerosoles: [0.02, 0.05], ozono: [0.0, 0.0] },
};

function recetaAire(semilla, familia) {
    const ra = mulberry32((semilla ^ MEZCLA_AIRE) >>> 0);
    const a = AIRE[familia];
    return {
        espesor: r3(entre(ra, ...a.espesor)),
        aerosoles: r3(entre(ra, ...a.aerosoles)),
        ozono: r3(entre(ra, ...a.ozono)),
    };
}

// ---------------- LAS COMARCAS ----------------
//
// Regiones de otro bioma dentro del planeta (client/scripts/BiomasExtra.gd y
// su catalogo, ComarcasCatalogo.gd: un id que no este alli no se pinta).
// Cada planeta sortea CUALES lleva y en que proporcion, de las que pegan con
// su familia, mas la comarca de los polos. Sorteo aparte, como el aire: no
// mueve nada de la receta de siempre.
//
// `prob`: cuantos planetas de la familia llevan comarcas. `cuantas`: cuantos
// tipos distintos (el shader tiene 6 huecos, uno para la polar). `pool`: las
// que pueden salir, con su peso. `polar`: probabilidad de comarca en los
// polos, y `polares` cuales.
const MEZCLA_COMARCAS = 0x165667b1;
const COMARCAS = {
    templado: {
        prob: 0.9, cuantas: [2, 4],
        pool: [['sabana', 2], ['pantano', 2], ['pradera', 3], ['setas', 1], ['otono', 2], ['taiga', 2]],
        polar: 0.5, polares: [['aurora', 1]],
    },
    exotico: {
        prob: 0.9, cuantas: [2, 4],
        pool: [['pantano', 2], ['pradera', 2], ['setas', 3], ['cristales', 3], ['luminosa', 3]],
        polar: 0.3, polares: [['aurora', 1]],
    },
    arido: {
        prob: 0.9, cuantas: [2, 4],
        pool: [['sabana', 3], ['setas', 1], ['oasis', 3], ['salar', 2], ['dunas_rojas', 3], ['pedregal', 2]],
        polar: 0, polares: [],
    },
    helado: {
        prob: 0.9, cuantas: [1, 3],
        pool: [['tundra', 3], ['hielo_azul', 3], ['geiseres', 2], ['bosque_nevado', 2]],
        polar: 1, polares: [['aurora', 2], ['hielo_azul', 1]],
    },
    canon: {
        prob: 0.8, cuantas: [1, 3],
        pool: [['bandas', 3], ['canon_verde', 2], ['sabana', 1], ['pedregal', 2]],
        polar: 0, polares: [],
    },
    volcanico: {
        prob: 0.9, cuantas: [2, 3],
        pool: [['ceniza', 3], ['azufre', 2], ['lava', 2], ['basalto', 3]],
        polar: 0, polares: [],
    },
};
// Variantes que cambian el reparto: en el tropical no hay sabana seca ni
// taiga, en la tundra el deshielo deja turberas, en el boreal la aurora es
// segura...
const COMARCAS_VARIANTE = {
    'templado/tropical': { pool: [['pantano', 3], ['pradera', 2], ['setas', 2]], polar: 0 },
    'templado/boreal': { pool: [['taiga', 4], ['pradera', 1], ['pantano', 2], ['otono', 1]], polar: 1 },
    'templado/otonal': { pool: [['otono', 4], ['pradera', 2], ['pantano', 1], ['taiga', 1]] },
    'templado/archipielago': { pool: [['pantano', 2], ['pradera', 2], ['setas', 1]] },
    'arido/sabana': { prob: 1, pool: [['sabana', 4], ['pradera', 1], ['oasis', 2]] },
    'arido/salar': { pool: [['salar', 4], ['oasis', 1], ['pedregal', 1]] },
    'arido/rojo': { pool: [['dunas_rojas', 4], ['pedregal', 2], ['oasis', 1]] },
    'helado/tundra': { prob: 1, pool: [['tundra', 4], ['pantano', 1], ['bosque_nevado', 2], ['pradera', 1]] },
    'helado/azul': { pool: [['hielo_azul', 4], ['geiseres', 2]], polares: [['hielo_azul', 1]] },
    'volcanico/ceniza': { pool: [['ceniza', 4], ['basalto', 2]] },
    'volcanico/azufre': { pool: [['azufre', 4], ['lava', 1], ['ceniza', 1]] },
};

function recetaComarcas(semilla, familia, variante) {
    const rc = mulberry32((semilla ^ MEZCLA_COMARCAS) >>> 0);
    const c = { ...COMARCAS[familia], ...(COMARCAS_VARIANTE[`${familia}/${variante.id}`] || {}) };
    const vacio = { tipos: [], polar: null, semilla: 0, libre: 0, tono: 0 };
    if (rc() >= c.prob) return vacio;
    // Sin reemplazo: cada tipo sale una vez y luego pesa 1-3 huecos de la
    // lista (la proporcion de comarcas de ese tipo).
    const pool = c.pool.slice();
    const n = Math.min(pool.length, c.cuantas[0] + Math.floor(rc() * (c.cuantas[1] - c.cuantas[0] + 1)));
    const tipos = [];
    for (let i = 0; i < n; i++) {
        const t = elige(rc, pool);
        pool.splice(pool.findIndex(([v]) => v === t), 1);
        const huecos = 1 + Math.floor(rc() * 3);
        for (let k = 0; k < huecos; k++) tipos.push(t);
    }
    // Ocho huecos de lista en el shader.
    tipos.length = Math.min(tipos.length, 8);
    const polar = c.polares.length > 0 && rc() < c.polar ? elige(rc, c.polares) : null;
    if (tipos.length === 0 && !polar) return vacio;
    // El tono de la comarca sigue al del planeta: en un exotico la pradera
    // no puede ser verde de templado sobre una vida purpura.
    const giro = (variante.vida && variante.vida.dh) || (variante.suelo && variante.suelo.dh) || 0;
    return {
        tipos,
        polar,
        // Enteros pequeños: el cliente los mezcla con aritmetica entera
        // que da lo mismo en GLSL que en GDScript.
        semilla: Math.floor(rc() * 10000),
        // Porcentaje de regiones que se quedan con el bioma de siempre.
        libre: 15 + Math.floor(rc() * 26),
        tono: r3(giro + entre(rc, -0.02, 0.02)),
    };
}

function recetaGas(semilla, rnd) {
    const variante = elige(rnd, VARIANTES_GAS.map((v) => [v, v.w]));
    const dh = entre(rnd, -0.03, 0.03);
    const ks = entre(rnd, 0.85, 1.15);
    const kv = entre(rnd, 0.92, 1.06);
    const tinte = (c) => mueve(c, dh, ks, kv);
    const s = Math.round(entre(rnd, 1, 90) * 10) / 10;
    const base = BASE.templado;
    return {
        semilla: semilla >>> 0,
        nombre: nombre(rnd),
        familia: 'gaseoso',
        variante: variante.id,
        planetType: 'gas',
        // Los mismos tamaños que los rocosos (wipe del 15/10/2026: nada pasa de 100 km).
        radius: RADIOS[Math.floor(rnd() * RADIOS.length)],
        terrainSeed: GAS_SEED_BASE + s,
        seaLevel: 0,
        biomasExtra: false,
        comarcas: { tipos: [], polar: null, semilla: 0, libre: 0, tono: 0 },
        // Sin suelo que pintar: la paleta de suelo va solo para que el perfil
        // tenga las mismas claves que el de cualquier planeta.
        colores: {
            shore_color: base.shore, lowland_color: base.lowland, steppe_color: base.steppe,
            desert_color: base.desert, rock_color: base.rock, cliff_color: base.cliff,
            ice_color: base.ice, forest_color: base.forest, deep_water_color: base.deep,
            shallow_water_color: base.shallow, turquoise_color: base.turquoise,
        },
        flora: 0,
        lavaActivity: 0,
        snowLine: 1.3,
        waterRoughness: 0.06,
        cielo: variante.cielo.map((c) => tinte(c)),
        aire: recetaAire(semilla, 'gaseoso'),
        // Sin capa de nubes aparte: el planeta ENTERO es nubes (planet_gas.gdshader).
        nubes: { cobertura: 0, color: [1, 1, 1], sombra: [0.5, 0.5, 0.5], sol: [1, 1, 1], densidad: 1, ambiente: 0.6 },
        gas: {
            bandas: variante.bandas.map((c) => tinte(c)),
            tormenta: tinte(variante.tormenta),
            // Cuantas bandas de polo a polo, cuanto se retuercen y cuantas
            // tormentas ovaladas hay.
            numBandas: Math.round(entre(rnd, 7, 15)),
            turbulencia: r3(entre(rnd, 0.35, 0.85)),
            tormentas: Math.floor(entre(rnd, 1, 5)),
            fase: r3(entre(rnd, 0, 6.28)),
        },
    };
}

/**
 * La receta completa de un planeta.
 * @param {number} semilla entero (se trunca a 32 bits sin signo)
 */
function receta(semilla) {
    const rg = mulberry32((semilla ^ MEZCLA_GAS) >>> 0);
    if (rg() < PROB_GAS) return recetaGas(semilla, rg);
    const rnd = mulberry32(semilla);
    const familia = elige(rnd, FAMILIAS);
    const variante = elige(rnd, VARIANTES[familia].map(v => [v, v.w]));
    const base = BASE[familia === 'exotico' ? 'templado' : familia];

    // Un empujon pequeño a todo, para que dos de la misma variante no
    // sean identicos.
    const dh = entre(rnd, -0.02, 0.02);
    const ks = entre(rnd, 0.9, 1.15);
    const kv = entre(rnd, 0.9, 1.1);
    const mover = (c, m = {}) => mueve(c, dh + (m.dh || 0), ks * (m.ks || 1), kv * (m.kv || 1));

    const suelo = c => mover(c, variante.suelo);
    const vida = c => mover(c, variante.vida || variante.suelo);
    const ma = variante.agua || {};
    const kAgua = entre(rnd, 0.9, 1.1);
    const agua = c => mueve(c, ma.dh || 0, ma.ks || 1, (ma.kv || 1) * kAgua);
    const mh = variante.hielo || {};

    const colores = {
        shore_color: suelo(base.shore),
        lowland_color: vida(base.lowland),
        steppe_color: familia === 'exotico' ? vida(base.steppe) : suelo(base.steppe),
        desert_color: suelo(base.desert),
        rock_color: suelo(base.rock),
        cliff_color: suelo(base.cliff),
        ice_color: mueve(base.ice, mh.dh || 0, mh.ks || 1, (mh.kv || 1) * entre(rnd, 0.97, 1.03)),
        forest_color: vida(base.forest),
        deep_water_color: agua(base.deep),
        shallow_water_color: agua(base.shallow),
        turquoise_color: agua(base.turquoise),
    };

    let terrainSeed, seaLevel, flora, lava, snowLine, cobertura, biomasExtra = false;
    switch (familia) {
        case 'templado':
        case 'exotico':
            seaLevel = rango(variante, 'mar', [0.22, 0.44], rnd);
            flora = 1.0;
            lava = 0;
            // 0,72 minimo: con 0,60 los casquetes bajaban hasta media
            // latitud y el planeta se leia como helado.
            snowLine = rango(variante, 'nieve', [0.72, 0.90], rnd);
            cobertura = entre(rnd, 0.40, 0.62);
            // Las comarcas traen su propia paleta fija (sabana, pradera...):
            // en un exotico pintaban pasto verde sobre la vida girada. El
            // sorteo se hace igual, para no mover el resto de la receta.
            biomasExtra = rnd() < 0.35 && familia !== 'exotico';
            break;
        case 'arido':
            seaLevel = rango(variante, 'mar', [0.04, 0.16], rnd);
            flora = rango(variante, 'flora', [0.15, 0.45], rnd);
            lava = 0;
            snowLine = entre(rnd, 0.85, 1.10);
            cobertura = entre(rnd, 0.15, 0.35);
            break;
        case 'helado':
            seaLevel = rango(variante, 'mar', [0.22, 0.38], rnd);
            flora = rango(variante, 'flora', [0.0, 0.25], rnd);
            lava = 0;
            snowLine = rango(variante, 'nieve', [0.15, 0.40], rnd);
            cobertura = entre(rnd, 0.50, 0.78);
            break;
        case 'volcanico':
            seaLevel = rango(variante, 'mar', [0.08, 0.18], rnd);
            flora = 0;
            lava = rango(variante, 'lava', [0.50, 1.0], rnd);
            snowLine = entre(rnd, 0.75, 0.95);
            cobertura = entre(rnd, 0.30, 0.50);
            break;
        case 'canon':
            seaLevel = 0;
            flora = 0;
            lava = 0;
            snowLine = 1.3;   // nunca nieva, igual que Kaisu
            cobertura = entre(rnd, 0.10, 0.30);
            break;
    }
    // Un decimal, como los del mundo escrito a mano. El cañon va escondido
    // en el propio seed (planet_terrain.js).
    const s = Math.round(entre(rnd, 1, 90) * 10) / 10;
    // La forma va escondida en la semilla (planet_terrain.js, forma()).
    const baseForma = familia === 'canon' ? CANYON_SEED_BASE
        : variante.forma === 'hielo' ? HIELO_SEED_BASE
            : variante.forma === 'archipielago' ? ARCHIPIELAGO_SEED_BASE : 0;
    terrainSeed = baseForma + s;

    const mc = variante.cielo || {};
    const azul = mc.azul || 0;
    const cielo = [0, 1].map(k => {
        const c = mueve(base.cielo[k], (mc.dh || 0) * (k === 0 ? 1 : 0.3), mc.ks || 1, mc.kv || 1);
        return c.map((x, n) => r3(x + (BASE.templado.cielo[k][n] - x) * azul));
    });
    const nubes = familia === 'volcanico'
        ? { color: [0.58, 0.52, 0.48], sombra: [0.20, 0.15, 0.14], sol: [1.0, 0.80, 0.62], densidad: 1.35, ambiente: 0.45 }
        : familia === 'canon' || familia === 'arido'
            ? { color: [0.98, 0.93, 0.86], sombra: [0.50, 0.44, 0.40], sol: [1.0, 0.92, 0.80], densidad: 1.0, ambiente: 0.62 }
            : { color: [1.0, 0.99, 0.97], sombra: [0.42, 0.48, 0.60], sol: [1.0, 0.95, 0.86], densidad: 1.15, ambiente: 0.62 };

    const comarcas = recetaComarcas(semilla, familia, variante);
    return {
        semilla: semilla >>> 0,
        nombre: nombre(rnd),
        familia,
        variante: variante.id,
        planetType: TIPO_JUEGO[familia],
        radius: RADIOS[Math.floor(rnd() * RADIOS.length)],
        terrainSeed,
        seaLevel: r3(seaLevel),
        // El sorteo de siempre (biomasExtra) se sigue haciendo para no mover
        // la receta, pero manda el de las comarcas.
        biomasExtra: comarcas.tipos.length > 0 || comarcas.polar !== null,
        comarcas,
        colores,
        flora: r3(flora),
        lavaActivity: r3(lava),
        snowLine: r3(snowLine),
        waterRoughness: familia === 'volcanico' ? 0.40 : familia === 'canon' ? 0.10 : 0.06,
        cielo,
        aire: recetaAire(semilla, familia),
        nubes: { cobertura: r3(cobertura), ...nubes },
    };
}

// Etiqueta del nombre visible, como las de los planetas hechos a mano
// ("🌋 Aura IV (Planeta Volcánico 7km)").
const ROTULO = {
    templado: ['🌍', 'Templado'], arido: ['🏜️', 'Árido'], helado: ['🧊', 'Helado'],
    volcanico: ['🌋', 'Volcánico'], canon: ['🏜️', 'de Cañones'], exotico: ['🪐', 'Exótico'],
    gaseoso: ['🪐', 'Gigante Gaseoso'],
};

/**
 * Lo que el CLIENTE necesita para pintar el planeta: paleta, cielo y nubes.
 * La forma (terrainSeed, seaLevel, radius) ya viaja en el estado del planeta
 * y no se repite aqui. Va en el paquete fijo de ciudades (citiesForSystem),
 * no en el tick de 10 Hz.
 */
function paraCliente(r) {
    return {
        familia: r.familia,
        variante: r.variante,
        colores: r.colores,
        flora: r.flora,
        lavaActivity: r.lavaActivity,
        snowLine: r.snowLine,
        waterRoughness: r.waterRoughness,
        cielo: r.cielo,
        aire: r.aire,
        nubes: r.nubes,
        comarcas: r.comarcas,
        // Solo los gigantes gaseosos: bandas, tormentas (planet_gas.gdshader).
        ...(r.gas ? { gas: r.gas } : {}),
    };
}

/**
 * Completa EN SITIO la definicion de un planeta de SOLAR_SYSTEMS que trae
 * `receta: <semilla>`: forma, tipo, nombre y perfil visual. Se modifica la
 * propia definicion -no una copia- porque hay quien la vuelve a leer
 * despues de arrancar (eventos.js, conexiones.js), y tiene que ver lo mismo
 * que la entidad.
 *
 * Lo que la definicion ya traiga manda sobre la receta: asi se puede fijar
 * a mano el nombre o el radio sin cambiar de semilla.
 */
function expande(ent) {
    if (ent.receta === undefined || ent.receta === null) return ent;
    const r = receta(ent.receta);
    if (ent.radius === undefined) ent.radius = r.radius;
    if (ent.terrainSeed === undefined) ent.terrainSeed = r.terrainSeed;
    if (ent.planetType === undefined) ent.planetType = r.planetType;
    if (ent.seaLevel === undefined) ent.seaLevel = r.seaLevel;
    if (ent.biomasExtra === undefined) ent.biomasExtra = r.biomasExtra;
    if (ent.name === undefined) {
        const [icono, clase] = ROTULO[r.familia];
        ent.name = ent.luna
            ? `🌑 ${r.nombre} (Luna ${clase === 'de Cañones' ? 'de Cañones' : clase} ${Math.round(ent.radius / 1000)}km)`
            : `${icono} ${r.nombre} (Planeta ${clase} ${Math.round(ent.radius / 1000)}km)`;
    }
    ent.perfil = paraCliente(r);
    return ent;
}

module.exports = { receta, expande, paraCliente, mulberry32, AIRE, COMARCAS, FAMILIAS, VARIANTES, VARIANTES_GAS, PROB_GAS, CANYON_SEED_BASE, RADIOS, RADIOS_LUNA };
