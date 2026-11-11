/**
 * SECTORES Y CUMULOS: QUE HAYA DONDE IR EN TODO EL PLANETA (10/11/2026, docs/plan_planetas_ricos.md)
 *
 * Hasta ahora los 10 pueblos de un planeta nacian a menos de 60 km de la ciudad (puestos.js,
 * ZONA_PUESTOS): el 6-21 % de la tierra. El resto solo tenia hitos sueltos. Esto reparte el planeta
 * en SECTORES de ~55 km y pone en cada uno con tierra un CUMULO:
 *
 *     una CABECERA  un pueblo de verdad (con tablon, pista, cantina y tienda), cuya FUNCION sale
 *                   del sitio: minero donde hay mineral, costero junto al mar, cientifico en los
 *                   polos y las comarcas raras, agricola en lo verde...
 *     3-5 SATELITES a 1,5-6 km de ella: grupos de instalaciones de su misma funcion (bocaminas y
 *                   cribas junto al pueblo minero, antenas y laboratorios junto al cientifico...).
 *
 * Aqui solo se decide DONDE y QUE (puro, de la semilla; no guarda nada). Quien lo monta:
 *   - puestos.js añade las cabeceras detras de los pueblos de siempre (ids `_puesto_N` que siguen);
 *     cada una lleva `cumulo: { sector, funcion, sat: [[x, y, z]...] }`.
 *   - hitos.js monta cada satelite como un grupo de 3-4 hitos de los tipos de su funcion
 *     (ids `<planeta>_hs<n>`): llegan, se ven, se detectan y se registran como cualquier hito.
 *
 * El sector de la ciudad no lleva cumulo: ya tiene los pueblos de siempre.
 */
'use strict';

const Terrain = require('./planet_terrain');
const Cities = require('./planet_cities');
const Comarcas = require('./comarcas');
const Mar = require('./mar');

const SEPARACION = 55000;            // lado aproximado de un sector, en metros
const ZONA_CIUDAD = 60000;           // los sectores con el centro mas cerca de la ciudad no llevan cumulo
const BUSCA = 0.38;                  // la cabecera se busca hasta esta fraccion de SEPARACION del centro
const INTENTOS = 44;                 // sitios que se prueban por sector
const FINAS = 6;                     // los mas llanos, que se miden con la huella entera
const RADIO_FINO = 115.0;            // huella de un pueblo + talud
const RELIEVE_MAX = 34.0;            // desnivel maximo bajo la huella de una cabecera
const LATITUD_MAX = 0.92;
const LEJOS_CABECERA = 2500.0;       // de otro pueblo o cabecera
const SATELITES = [3, 5];
const SATELITE_M = [1500, 6000];     // a que distancia de la cabecera
const SATELITE_RUMBOS = 8;           // rumbos que se prueban por satelite
const LEJOS_SATELITE = 900.0;        // de cualquier otra cosa
const PENDIENTE_SATELITE = 0.26;

/**
 * Las funciones: a que tipo de puesto corresponde (su modelo, su tablon y lo que produce y consume
 * salen del tipo) y como se llama el pueblo.
 */
const FUNCIONES = {
    minero: { tipo: 'deposito', nombres: ['Mina', 'Cantera', 'Apeadero Minero', 'Pozo'] },
    agricola: { tipo: 'colonia', nombres: ['Cooperativa', 'Granja', 'Vega', 'Huertas de'] },
    costero: { tipo: 'puerto_industrial', nombres: ['Embarcadero', 'Cala', 'Varadero', 'Lonja de'] },
    cientifico: { tipo: 'investigacion', nombres: ['Observatorio', 'Estación', 'Instituto', 'Laboratorio'] },
    logistico: { tipo: 'puerto_industrial', nombres: ['Depósito', 'Cruce de', 'Apartadero', 'Almacenes'] },
    colono: { tipo: 'colonia', nombres: ['Aldea', 'Caserío', 'Poblado', 'Villa'] },
    frontera: { tipo: 'avanzado', nombres: ['Fortín', 'Puesto', 'Atalaya', 'Refugio'] },
};
const APELLIDOS = ['Varga', 'Osei', 'Lindqvist', 'Moreau', 'Kessel', 'Abara', 'Tanaka', 'Duarte', 'Novak', 'Ferreira',
    'Halloran', 'Ibsen', 'Quispe', 'Raskin', 'Sorensen', 'Vela', 'Zubiri', 'Okafor', 'Brandt', 'Castellví', 'Mbeki',
    'Aranda', 'Petrov', 'Nakamura', 'Ollanta', 'Saavedra', 'Keller', 'Adeyemi', 'Lund', 'Ishikawa', 'Montero',
    'Achterberg', 'Benavides', 'Corvino', 'Harmsen', 'Iturbe', 'Kowal', 'Mendaro', 'Arriaga', 'Bellver', 'Cisneros',
    'Dalmau', 'Echeverri', 'Fonseca', 'Garay', 'Herrán', 'Ilarraza', 'Jaramillo', 'Lezama', 'Maturana'];
const VERDES = ['sabana', 'pradera', 'otono', 'taiga', 'bosque_nevado', 'canon_verde', 'oasis'];
const RARAS = ['geiseres', 'cristales', 'luminosa', 'hielo_azul', 'lava', 'azufre'];

// ---------------------------------------------------------------- cuentas

const norma = (d) => { const l = Math.hypot(d[0], d[1], d[2]) || 1; return [d[0] / l, d[1] / l, d[2] / l]; };
const angulo = (a, b) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));
const AUREO = Math.PI * (3 - Math.sqrt(5));

function hash(txt) {
    let h = 2166136261;
    for (let i = 0; i < txt.length; i++) { h ^= txt.charCodeAt(i); h = Math.imul(h, 16777619); }
    return h >>> 0;
}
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
function marco(d) {
    const e1 = norma(Math.abs(d[1]) < 0.9 ? [d[2], 0, -d[0]] : [1, 0, 0]);
    const e2 = norma([d[1] * e1[2] - d[2] * e1[1], d[2] * e1[0] - d[0] * e1[2], d[0] * e1[1] - d[1] * e1[0]]);
    return [e1, e2];
}
/** El punto a `m` metros de `d` con rumbo `a`, sobre una esfera de radio R. */
function desplaza(d, m, a, R) {
    const [e1, e2] = marco(d);
    const t = m / R, c = Math.cos(t), s = Math.sin(t), ca = Math.cos(a), sa = Math.sin(a);
    return norma([d[0] * c + (e1[0] * ca + e2[0] * sa) * s, d[1] * c + (e1[1] * ca + e2[1] * sa) * s,
        d[2] * c + (e1[2] * ca + e2[2] * sa) * s]);
}

/** Los centros de los sectores de un planeta (espiral de Fibonacci: casi equidistantes). */
function centros(planet) {
    const R = planet.radius || 7000;
    const n = Math.max(4, Math.round(4 * Math.PI * R * R / (SEPARACION * SEPARACION)));
    const out = [];
    for (let i = 0; i < n; i++) {
        const y = 1 - (i + 0.5) * 2 / n, r = Math.sqrt(1 - y * y), a = i * AUREO;
        out.push([Math.cos(a) * r, y, Math.sin(a) * r]);
    }
    return out;
}

/** El sector (indice) al que pertenece la direccion `d`: el de centro mas cercano. */
function sectorDe(planet, d) {
    const cs = centros(planet);
    let mejor = 0, m = -2;
    for (let i = 0; i < cs.length; i++) {
        const c = cs[i][0] * d[0] + cs[i][1] * d[1] + cs[i][2] * d[2];
        if (c > m) { m = c; mejor = i; }
    }
    return mejor;
}

// ---------------------------------------------------------------- la funcion, por el sitio

/** ¿Hay mar a menos de `m` metros de `d`? */
function marCerca(planet, d, m) {
    if (!Mar.tieneMar(planet)) return false;
    const R = planet.radius;
    for (const r of [m * 0.5, m]) {
        for (let k = 0; k < 12; k++) if (Mar.esMar(planet, desplaza(d, r, k * Math.PI / 6, R))) return true;
    }
    return false;
}

/**
 * Que funcion le toca a la cabecera que cae en `d`. No es un turno: cada funcion pesa segun lo que
 * hay alli (mineral, mar, latitud, comarca, distancia a la ciudad) y se sortea entre las que caben.
 */
function funcionDe(planet, d, ctx, az) {
    const R = planet.radius;
    const familia = (planet.perfil && planet.perfil.familia) || 'templado';
    const comarca = Comarcas.en(planet, d);
    const info = Comarcas.INFO[comarca] || {};
    const yac = Math.min(Infinity, ...(ctx.yacimientos || []).map((y) => angulo(d, [y.nx, y.ny, y.nz]) * R));
    const aCiudad = ctx.ciudad ? angulo(d, ctx.ciudad) * R : 0;
    const pesos = {
        minero: (info.ore ? 3.0 : 0) + (yac < 12000 ? 3.0 : (yac < 25000 ? 1.0 : 0))
            + (['arido', 'canon', 'volcanico'].includes(familia) ? 0.7 : 0.2),
        costero: familia !== 'helado' && marCerca(planet, d, 3000) ? 3.2 : 0,
        cientifico: (Math.abs(d[1]) > 0.62 ? 2.2 : 0) + (RARAS.includes(comarca) ? 2.6 : 0) + (familia === 'exotico' ? 0.8 : 0.3),
        agricola: (VERDES.includes(comarca) ? 2.4 : 0) + (familia === 'templado' || familia === 'exotico' ? 1.0 : 0),
        logistico: 0.7,
        colono: 1.0,
        frontera: 0.5 + (aCiudad > 130000 ? 1.6 : 0),
    };
    // Que no salgan todos iguales: lo que ya abunda en el planeta pesa menos.
    for (const f of Object.keys(pesos)) pesos[f] /= 1 + (ctx.cuenta[f] || 0) * 0.45;
    const total = Object.values(pesos).reduce((a, b) => a + b, 0);
    let x = az() * total, elegida = 'colono';
    for (const f of Object.keys(pesos)) { x -= pesos[f]; if (x <= 0) { elegida = f; break; } }
    return { funcion: elegida, comarca };
}

// ---------------------------------------------------------------- los sitios

function enTierra(planet, d) {
    return Terrain.planetElevation(d[0], d[1], d[2], planet.terrainSeed || 0, planet.radius) > (planet.seaLevel || 0) + Cities.LAND_MARGIN;
}

/** El sitio mas llano para una cabecera en torno a `centro`, o null. */
function sitioCabecera(planet, centro, az, ocupados) {
    const R = planet.radius, seed = planet.terrainSeed || 0, mar = planet.seaLevel || 0;
    const gruesas = [];
    for (let k = 0; k < INTENTOS; k++) {
        const d = k === 0 ? centro : desplaza(centro, SEPARACION * BUSCA * Math.sqrt(az()), az() * Math.PI * 2, R);
        if (Math.abs(d[1]) > LATITUD_MAX || !enTierra(planet, d)) continue;
        if (ocupados.some((o) => angulo(d, o.d) * R < o.m + LEJOS_CABECERA)) continue;
        const ext = Cities.surfaceExtremes(d, 70.0, R, seed, mar, 7);
        if (ext.anyWater) continue;
        gruesas.push({ d, relieve: ext.hi - ext.lo });
    }
    gruesas.sort((a, b) => a.relieve - b.relieve);
    let mejor = null;
    for (const c of gruesas.slice(0, FINAS)) {
        const ext = Cities.surfaceExtremes(c.d, RADIO_FINO, R, seed, mar, Cities.gridSamples(RADIO_FINO, 12.0));
        if (ext.anyWater) continue;
        const relieve = ext.hi - ext.lo;
        if (relieve <= RELIEVE_MAX && (!mejor || relieve < mejor.relieve)) mejor = { d: c.d, relieve };
    }
    return mejor;
}

/** Los satelites de una cabecera: sitios en tierra, sin ladera fuerte ni agua, lejos de todo. */
function sitiosSatelites(planet, cab, az, ocupados) {
    const R = planet.radius, seed = planet.terrainSeed || 0, mar = planet.seaLevel || 0;
    const quiere = SATELITES[0] + Math.floor(az() * (SATELITES[1] - SATELITES[0] + 1));
    const out = [];
    for (let k = 0; k < quiere; k++) {
        for (let v = 0; v < SATELITE_RUMBOS; v++) {
            const m = SATELITE_M[0] + az() * (SATELITE_M[1] - SATELITE_M[0]);
            const d = desplaza(cab, m, az() * Math.PI * 2, R);
            if (!enTierra(planet, d)) continue;
            if (ocupados.some((o) => angulo(d, o.d) * R < o.m + LEJOS_SATELITE)) continue;
            if (out.some((o) => angulo(d, o) * R < LEJOS_SATELITE)) continue;
            if (Terrain.terrainSlope(d[0], d[1], d[2], R, seed, mar) > PENDIENTE_SATELITE) continue;
            if (Cities.surfaceExtremes(d, 230.0, R, seed, mar, 7).anyWater) continue;
            out.push(d.map((x) => +x.toFixed(6)));
            break;
        }
    }
    return out;
}

function nombre(funcion, az, usados) {
    const F = FUNCIONES[funcion];
    for (let k = 0; k < 60; k++) {
        const n = `${F.nombres[Math.floor(az() * F.nombres.length)]} ${APELLIDOS[Math.floor(az() * APELLIDOS.length)]}`;
        if (!usados.has(n)) { usados.add(n); return n; }
    }
    const n = `${F.nombres[0]} ${usados.size + 1}`;
    usados.add(n);
    return n;
}

/**
 * Los cumulos de un planeta: [{ sector, d, funcion, tipo, nombre, comarca, sat: [[x, y, z]...] }].
 *   ciudades     las del planeta (la primera marca el sector que no lleva cumulo)
 *   ocupados     [{ d, m }] lo que ya hay y se esquiva (ciudades, pueblos de siempre, yacimientos)
 *   yacimientos  los de semilla (Cities.generateDeposits): tiran de los pueblos mineros
 *   usados       Set de nombres ya dados en el planeta
 */
function genera(planet, ciudades, ocupados, yacimientos, usados = new Set()) {
    if (!planet || planet.gaseoso || process.env.NAVES_SIN_SECTORES) return [];
    const R = planet.radius || 7000;
    const ciudad = ciudades && ciudades.length ? [ciudades[0].nx, ciudades[0].ny, ciudades[0].nz] : null;
    const ocup = (ocupados || []).slice();
    const ctx = { ciudad, yacimientos, cuenta: {} };
    const out = [];
    centros(planet).forEach((c, k) => {
        if (ciudad && angulo(c, ciudad) * R < ZONA_CIUDAD) return;
        const az = rng(hash(`${planet.id}:sector:${k}`));
        const cab = sitioCabecera(planet, c, az, ocup);
        if (!cab) return;
        const { funcion, comarca } = funcionDe(planet, cab.d, ctx, az);
        ctx.cuenta[funcion] = (ctx.cuenta[funcion] || 0) + 1;
        ocup.push({ d: cab.d, m: 120 });
        const sat = sitiosSatelites(planet, cab.d, az, ocup);
        for (const s of sat) ocup.push({ d: s, m: 230 });
        out.push({ sector: k, d: cab.d, funcion, tipo: FUNCIONES[funcion].tipo, nombre: nombre(funcion, az, usados), comarca, sat });
    });
    return out;
}

module.exports = { SEPARACION, ZONA_CIUDAD, FUNCIONES, centros, sectorDe, genera, desplaza, funcionDe };
