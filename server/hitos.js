/**
 * LOS HITOS: LO QUE HAY ENTRE PUNTO Y PUNTO DE UN PLANETA (23/10/2026)
 *
 * Los planetas miden 70-100 km de radio y entre ciudad, pueblos y ruinas habia decenas de km vacios.
 * Esto reparte HITOS pequeños por todo el planeta, uno por celda de ~3 km como mucho: restos de naves,
 * antenas, campamentos, minas, piedras antiguas, geologia rara, chatarra militar, balizas de socorro...
 * (hitos_tipos.js). Cada uno trae su nombre, dos frases de bitacora, la SEÑAL que capta el radar y su
 * plano de piezas (el de las ruinas: { tipo, radio, piezas: [{ n, x, y, z, a, s? }] }).
 *
 * LA REJILLA: un cubo proyectado en la esfera (con la deformacion de la tangente, celdas casi iguales),
 * N celdas por lado de cara (~CELDA m). La clave de una celda es un entero (cara, i, j) y el id del hito
 * `<planeta>_h<clave>`. Todo sale de la semilla del planeta y la clave: puro y determinista, no se guarda
 * nada. Se calcula al pedirlo (cerca()) y queda en una cache por planeta.
 *
 * QUE NO PISA: ciudades, pueblos, ruinas (fijos: la celda queda vacia), y en el momento de pedirlo
 * yacimientos, bases, circuitos y casas, que nacen o se mudan (el hito queda TAPADO mientras tanto, no se
 * mueve). Ni mar, ni costa, ni pendientes fuertes.
 *
 * LLEGAN AL CLIENTE BAJO DEMANDA: c_hitos_pide { planeta, nx, ny, nz } -> s_hitos (juego/conexiones.js),
 * los que hay a menos de RADIO_ENVIO del punto.
 */
'use strict';

const fs = require('fs');
const path = require('path');
const Terrain = require('./planet_terrain');
const Cities = require('./planet_cities');
const Mar = require('./mar');
const Comarcas = require('./comarcas');
const Puestos = require('./puestos');
const Tipos = require('./hitos_tipos');
const CaminosMundo = require('./caminos_mundo');
const { colocador, marco, norm } = require('./hitos_colocador');
const Sectores = require('./sectores');

const CELDA = 3000.0;            // lado de celda, en metros (aprox.)
const PROB_CELDA = 0.62;         // celdas que intentan tener hito (luego se caen las de mar, ladera...)
const MARGEN_CELDA = 0.18;       // el hito no se acerca al borde de su celda (dos vecinos no se tocan)
const PENDIENTE_MAX = 0.32;
const RADIO_HITO = 70.0;         // lo mas lejos del centro que se pone una pieza
const RADIO_SITIO = 95.0;         // lo mismo en las instalaciones grandes de los satelites (kit hf_)
const RADIO_ENVIO = 12000.0;
const LEJOS_CIUDAD = 2000.0;
const LEJOS_PUEBLO = 600.0;
const LEJOS_RUINA = 500.0;
const LEJOS_YACIMIENTO = 150.0;
const LEJOS_BASE = 700.0;
const LEJOS_CIRCUITO = 250.0;
const LEJOS_CASA = 150.0;
const CACHE_MAX = 40000;

// ---------------------------------------------------------------- kits

const RUINAS_KIT = require('./ruinas_kit.json');
let _kit = null;
/** Huellas de todas las piezas de hitos (server/hitos_kits/*.json) y de las ruinas (ru_, provisional). */
function kit() {
    if (_kit) return _kit;
    const huellas = Object.assign({}, RUINAS_KIT.huellas);
    const suelo = new Set(['ru_losa_a', 'ru_losa_b', 'ru_surco', 'ru_placas']);
    const dir = path.join(__dirname, 'hitos_kits');
    const familias = new Set();
    if (fs.existsSync(dir)) {
        for (const f of fs.readdirSync(dir)) {
            if (!f.endsWith('.json')) continue;
            const k = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'));
            Object.assign(huellas, k.huellas || {});
            for (const s of k.suelo || []) suelo.add(s);
            if (k.prefijo) familias.add(k.prefijo);
        }
    }
    _kit = { huellas, suelo, familias };
    return _kit;
}

// ---------------------------------------------------------------- azar

function hash32(a, b) {
    let h = (Math.imul(a | 0, 0x9e3779b1) ^ Math.imul(b | 0, 0x85ebca6b)) >>> 0;
    h = Math.imul(h ^ (h >>> 16), 0x7feb352d) >>> 0;
    h = Math.imul(h ^ (h >>> 15), 0x846ca68b) >>> 0;
    return (h ^ (h >>> 16)) >>> 0;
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
const semillaDe = (planeta) => Math.floor(Math.abs(planeta.terrainSeed || 0) * 100003) | 0;

// ---------------------------------------------------------------- rejilla

/** Celdas por lado de cara del cubo. */
function lado(planeta) {
    const R = planeta.radius || 7000;
    return Math.max(4, Math.round((Math.PI / 2) * R / CELDA));
}

/** Direccion del punto (fu, fv) en [0, 1] de la cara f, con u, v en [-1, 1] deformados por la tangente. */
function dirCara(f, u, v) {
    const a = Math.tan(u * Math.PI / 4), b = Math.tan(v * Math.PI / 4);
    let p;
    switch (f) {
        case 0: p = [1, b, -a]; break;
        case 1: p = [-1, b, a]; break;
        case 2: p = [a, 1, -b]; break;
        case 3: p = [a, -1, b]; break;
        case 4: p = [a, b, 1]; break;
        default: p = [-a, b, -1]; break;
    }
    return norm(p);
}

/** (cara, u, v) de una direccion: la inversa de dirCara. */
function caraDe(d) {
    const [x, y, z] = d;
    const ax = Math.abs(x), ay = Math.abs(y), az = Math.abs(z);
    let f, a, b;
    if (ax >= ay && ax >= az) {
        if (x > 0) { f = 0; a = -z / x; b = y / x; } else { f = 1; a = -z / x; b = -y / x; }
    } else if (ay >= az) {
        if (y > 0) { f = 2; a = x / y; b = -z / y; } else { f = 3; a = -x / y; b = -z / y; }
    } else if (z > 0) { f = 4; a = x / z; b = y / z; } else { f = 5; a = x / z; b = -y / z; }
    return [f, Math.atan(a) * 4 / Math.PI, Math.atan(b) * 4 / Math.PI];
}

function claveDe(planeta, d) {
    const N = lado(planeta);
    const [f, u, v] = caraDe(d);
    const i = Math.min(N - 1, Math.max(0, Math.floor((u + 1) * 0.5 * N)));
    const j = Math.min(N - 1, Math.max(0, Math.floor((v + 1) * 0.5 * N)));
    return (f * N + i) * N + j;
}

// ---------------------------------------------------------------- planeta

const FAMILIA_TIPO = { canyon: 'canon', ice: 'helado', volcanic: 'volcanico', desert: 'arido', lava: 'volcanico' };
function familiaDe(planeta) {
    const f = planeta.perfil && planeta.perfil.familia;
    if (f === 'gaseoso' || planeta.forma === 'gas') return 'gaseoso';
    if (f && Tipos.FAM[f]) return f;
    return FAMILIA_TIPO[planeta.planetType] || 'templado';
}

/** Cache y lo fijo que se esquiva, por planeta (propiedades no enumerables: no van a disco). */
function estado(planeta) {
    if (!planeta._hitos) {
        const evitar = [];
        for (const c of planeta.cities || []) evitar.push({ d: [c.nx, c.ny, c.nz], m: (c.cityRadius || Cities.CITY_RADIUS || 1500) + LEJOS_CIUDAD });
        for (const p of planeta.puestos || []) evitar.push({ d: [p.nx, p.ny, p.nz], m: (p.plataformaRadio || 80) + (p.talud || 0) + LEJOS_PUEBLO });
        for (const p of planeta.pois || []) evitar.push({ d: [p.nx, p.ny, p.nz], m: ((p.plano && p.plano.radio) || p.radius || 250) + LEJOS_RUINA });
        Object.defineProperty(planeta, '_hitos', {
            value: { celdas: new Map(), evitar, familia: familiaDe(planeta) },
            writable: true, configurable: true, enumerable: false,
        });
    }
    return planeta._hitos;
}

const angulo = (a, b) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));

/**
 * El hito de la celda `clave`, o null. Sin plano (eso es plano(), que cuesta: se hace al enviarlo).
 * { id, clave, tipo, kit, nombre, bitacora, firma, alcance, d, familia, estilo, comarca }
 */
function hitoDe(planeta, clave) {
    if (!planeta || planeta.gaseoso) return null;
    const st = estado(planeta);
    if (st.familia === 'gaseoso') return null;
    if (st.celdas.has(clave)) {
        const h = st.celdas.get(clave);
        st.celdas.delete(clave);
        st.celdas.set(clave, h);       // al final: el mas reciente
        return h;
    }
    const h = _calcula(planeta, st, clave);
    st.celdas.set(clave, h);
    if (st.celdas.size > CACHE_MAX) st.celdas.delete(st.celdas.keys().next().value);
    return h;
}

function _calcula(planeta, st, clave) {
    const N = lado(planeta);
    const f = Math.floor(clave / (N * N));
    const i = Math.floor(clave / N) % N;
    const j = clave % N;
    if (f < 0 || f > 5) return null;
    const az = rng(hash32(semillaDe(planeta), clave + 7919));
    if (az() > PROB_CELDA) return null;
    const fu = MARGEN_CELDA + (1 - 2 * MARGEN_CELDA) * az();
    const fv = MARGEN_CELDA + (1 - 2 * MARGEN_CELDA) * az();
    const d = dirCara(f, -1 + (i + fu) * 2 / N, -1 + (j + fv) * 2 / N);
    const R = planeta.radius || 7000;
    const seed = planeta.terrainSeed || 0;
    const mar = planeta.seaLevel || 0;
    // Tierra firme, lejos de lo fijo, sin agua alrededor y sin ladera fuerte.
    const elev = Terrain.planetElevation(d[0], d[1], d[2], seed, R);
    if (elev <= mar + 0.01) return null;
    if (st.evitar.some((e) => angulo(d, e.d) * R < e.m + RADIO_HITO)) return null;
    if (Mar.esMar(planeta, d)) return null;
    if (Terrain.terrainSlope(d[0], d[1], d[2], R, seed, mar) > PENDIENTE_MAX) return null;
    if (Cities.surfaceExtremes(d, RADIO_HITO, R, seed, mar, 7).anyWater) return null;
    // Que tipo: por la familia del planeta y lo que hay alli.
    const comarca = Comarcas.en(planeta, d);
    let estilo = Puestos.estiloDe(planeta, d) || 'desierto';
    // El desgaste del cliente (HitosPlaneta.material_estilo): en los volcanicos, ceniza.
    if (estilo !== 'nieve' && (st.familia === 'volcanico' || ['ceniza', 'azufre', 'lava', 'basalto'].includes(comarca))) estilo = 'ceniza';
    const ctx = { familia: st.familia, comarca, estilo };
    const ids = Object.keys(Tipos.TIPOS);
    let total = 0;
    const pesos = ids.map((t) => { const w = Math.max(0, Tipos.peso(t, ctx)); total += w; return w; });
    if (total <= 0) return null;
    let x = az() * total, tipo = ids[ids.length - 1];
    for (let k = 0; k < ids.length; k++) {
        x -= pesos[k];
        if (x <= 0) { tipo = ids[k]; break; }
    }
    const T = Tipos.TIPOS[tipo];
    const semilla = Math.floor(az() * 2147483647);
    const nazar = rng(semilla ^ 0x5bd1e995);
    return {
        id: `${planeta.id}_h${clave}`,
        clave,
        tipo,
        kit: T.kit,
        nombre: Tipos.nombre(tipo, nazar),
        bitacora: Tipos.bitacora(tipo, nazar),
        firma: T.firma,
        alcance: T.alcance,
        d: d.map((v) => +v.toFixed(6)),
        semilla,
        estilo,
        comarca,
        familia: st.familia,
    };
}

/** Las claves de las celdas a menos de `radio` m de `d` (por muestreo: vale en las aristas del cubo). */
function clavesCerca(planeta, d, radio) {
    const R = planeta.radius || 7000;
    const n = norm(d);
    const aux = Math.abs(n[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    const t = norm([aux[1] * n[2] - aux[2] * n[1], aux[2] * n[0] - aux[0] * n[2], aux[0] * n[1] - aux[1] * n[0]]);
    const b = [n[1] * t[2] - n[2] * t[1], n[2] * t[0] - n[0] * t[2], n[0] * t[1] - n[1] * t[0]];
    const paso = CELDA * 0.45;
    const k = Math.ceil((radio + CELDA) / paso);
    const claves = new Set();
    for (let a = -k; a <= k; a++) {
        for (let c = -k; c <= k; c++) {
            const u = a * paso, v = c * paso;
            if (Math.hypot(u, v) > radio + CELDA) continue;
            const p = norm([n[0] * R + t[0] * u + b[0] * v, n[1] * R + t[1] * u + b[1] * v, n[2] * R + t[2] * u + b[2] * v]);
            claves.add(claveDe(planeta, p));
        }
    }
    return [...claves];
}

// ---------------------------------------------------------------- satelites de los cumulos

// Que hay en los satelites de un pueblo, segun su funcion (sectores.js). `centro`: la instalacion
// grande (kit hf_, hitos_recetas/funcional.js), una por satelite. `corro`: lo pequeño que la rodea.
const SATELITE_TIPOS = {
    minero: { centro: ['planta_mineral', 'cargadero'], corro: ['bocamina', 'pozo', 'excavadora', 'grua', 'oleoducto', 'prospectores'] },
    agricola: { centro: ['granja', 'invernaderos'], corro: ['huerto_solar', 'meteo', 'generador', 'cazadores', 'repetidor'] },
    costero: { centro: ['terminal_portuaria', 'parque_tanques'], corro: ['faro', 'suministros', 'chatarreros', 'grua', 'repetidor'] },
    cientifico: { centro: ['observatorio', 'radiotelescopio'], corro: ['laboratorio', 'muestreo', 'meteo', 'torre_com', 'dron', 'sonda'] },
    logistico: { centro: ['centro_logistico', 'estacion_servicio'], corro: ['repetidor', 'torre_com', 'grua', 'chatarreros', 'generador', 'suministros'] },
    colono: { centro: ['caserio', 'parque_eolico', 'granja'], corro: ['prospectores', 'huerto_solar', 'cazadores', 'generador', 'nomadas'] },
    frontera: { centro: ['fortin', 'puesto_radar'], corro: ['control', 'bunker', 'torreta', 'trinchera', 'repetidor'] },
};
const SATELITE_PASO = [140, 180];      // m del centro del satelite a lo pequeño del corro (la instalacion ocupa ~95 m)

function hashTxt(txt) {
    let h = 2166136261;
    for (let i = 0; i < txt.length; i++) { h ^= txt.charCodeAt(i); h = Math.imul(h, 16777619); }
    return h >>> 0;
}

/**
 * Los SATELITES de los cumulos (10/11/2026, sectores.js): alrededor de cada cabecera, 3-5 grupos con
 * una instalacion grande de su funcion en el centro (kit hf_) y 3-5 hitos pequeños en corro a 140-180 m (bocaminas junto al pueblo minero, antenas junto al cientifico...). Son
 * hitos como los demas -mismo plano, misma señal, se registran igual-, pero no salen de la rejilla
 * sino de `puesto.cumulo.sat`. Ids `<planeta>_hs<n>`. Se calculan una vez por planeta.
 */
function satelites(planeta) {
    const st = estado(planeta);
    if (st.sat) return st.sat;
    st.sat = [];
    if (st.familia === 'gaseoso') return st.sat;
    const R = planeta.radius || 7000, seed = planeta.terrainSeed || 0, mar = planeta.seaLevel || 0;
    for (const p of planeta.puestos || []) {
        const cu = p.cumulo;
        if (!cu || !Array.isArray(cu.sat)) continue;
        const lista = SATELITE_TIPOS[cu.funcion] || SATELITE_TIPOS.colono;
        cu.sat.forEach((c, j) => {
            const az = rng(hash32(semillaDe(planeta), hashTxt(p.id + ':sat:' + j)));
            const n = 4 + Math.floor(az() * 3);
            const giro = az() * Math.PI * 2;
            for (let k = 0; k < n; k++) {
                const d = k === 0 ? norm(c)
                    : Sectores.desplaza(norm(c), SATELITE_PASO[0] + az() * (SATELITE_PASO[1] - SATELITE_PASO[0]),
                        giro + (k - 1) * 2 * Math.PI / (n - 1) + (az() - 0.5) * 0.5, R);
                // Dos satelites seguidos del mismo pueblo no repiten instalacion.
                const tipo = k === 0 ? lista.centro[(j + Math.floor(az() * lista.centro.length)) % lista.centro.length]
                    : lista.corro[Math.floor(az() * lista.corro.length)];
                const hueco = k === 0 ? RADIO_SITIO : RADIO_HITO;
                const semilla = Math.floor(az() * 2147483647);
                if (Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + 0.01) continue;
                if (Terrain.terrainSlope(d[0], d[1], d[2], R, seed, mar) > PENDIENTE_MAX) continue;
                if (Cities.surfaceExtremes(d, hueco, R, seed, mar, 7).anyWater) continue;
                if (st.evitar.some((e) => angulo(d, e.d) * R < e.m + hueco)) continue;
                const T = Tipos.TIPOS[tipo];
                let estilo = Puestos.estiloDe(planeta, d) || 'desierto';
                const comarca = Comarcas.en(planeta, d);
                if (estilo !== 'nieve' && (st.familia === 'volcanico' || ['ceniza', 'azufre', 'lava', 'basalto'].includes(comarca))) estilo = 'ceniza';
                const nazar = rng(semilla ^ 0x5bd1e995);
                st.sat.push({
                    id: `${planeta.id}_hs${st.sat.length}`,
                    clave: -1,
                    tipo,
                    kit: T.kit,
                    nombre: Tipos.nombre(tipo, nazar),
                    bitacora: Tipos.bitacora(tipo, nazar),
                    firma: T.firma,
                    alcance: T.alcance,
                    d: d.map((v) => +v.toFixed(6)),
                    semilla,
                    estilo,
                    comarca,
                    familia: st.familia,
                    cumulo: p.id,
                    satelite: j,
                });
            }
        });
    }
    return st.sat;
}

/** ¿Lo tapa algo que nace o se muda (yacimiento, base, circuito, casa)? */
function tapado(planeta, h) {
    const R = planeta.radius || 7000;
    const lejos = (o, m) => o && isFinite(o.nx) && angulo(h.d, [o.nx, o.ny, o.nz]) * R < m + RADIO_HITO;
    for (const y of planeta.deposits || []) if (lejos(y, (y.radius || 350) + LEJOS_YACIMIENTO)) return true;
    for (const b of planeta.bases || []) if (lejos(b, (b.plataformaRadio || 150) + (b.talud || 0) + LEJOS_BASE)) return true;
    for (const c of planeta.circuitos || []) if (lejos(c, (c.radio || 1500) + LEJOS_CIRCUITO)) return true;
    for (const c of planeta.houses || []) if (lejos(c, (c.deckRadius || 25) + LEJOS_CASA)) return true;
    // Ni junto a una maravilla (maravillas.js): es fija, pero va despues de los hitos en el codigo.
    for (const o of planeta.maravillas || []) if (lejos(o, (o.radio || 300) + 400)) return true;
    // Ni encima de un camino (caminos_mundo.js): por el pasan las caravanas.
    if (CaminosMundo.cerca(planeta, h.d, RADIO_HITO + 12)) return true;
    // Ni un hito de la rejilla encima de un satelite de un cumulo (que manda: es de la semilla y tiene sentido alli).
    if (h.clave >= 0) for (const s of satelites(planeta)) if (angulo(h.d, s.d) * R < (s.kit === 'hf' ? RADIO_SITIO : RADIO_HITO) + RADIO_HITO + 20) return true;
    return false;
}

/** Los hitos a menos de `radio` m de la direccion `d` (no tapados), mas cercanos primero. */
function cerca(planeta, d, radio = RADIO_ENVIO) {
    if (!planeta || planeta.gaseoso) return [];
    const R = planeta.radius || 7000;
    const n = norm(d);
    const out = [];
    for (const c of clavesCerca(planeta, n, radio)) {
        const h = hitoDe(planeta, c);
        if (!h) continue;
        const dist = angulo(n, h.d) * R;
        if (dist > radio || tapado(planeta, h)) continue;
        out.push([dist, h]);
    }
    for (const h of satelites(planeta)) {
        const dist = angulo(n, h.d) * R;
        if (dist > radio || tapado(planeta, h)) continue;
        out.push([dist, h]);
    }
    out.sort((a, b) => a[0] - b[0]);
    return out.map((x) => x[1]);
}

/** El hito con ese id en ese planeta, o null. */
function porId(planeta, id) {
    const ms = /_hs([0-9]+)$/.exec(String(id || ''));
    if (ms) return planeta && String(id).startsWith(planeta.id + '_hs') ? satelites(planeta)[Number(ms[1])] || null : null;
    const m = /_h(\d+)$/.exec(String(id || ''));
    if (!m || !planeta || !String(id).startsWith(planeta.id + '_h')) return null;
    return hitoDe(planeta, Number(m[1]));
}

// ---------------------------------------------------------------- planos

const RECETAS = require('./hitos_recetas');

/** El plano del hito (se calcula una vez y se queda con el). */
function plano(planeta, h) {
    if (h.plano) return h.plano;
    const m = marco(h.d);
    const az = rng(h.semilla);
    const C = colocador(planeta, m, kit(), az, h.kit === 'hf' ? RADIO_SITIO : RADIO_HITO);
    RECETAS.monta(h, C, kit());
    const pl = C.plano(h.tipo);
    h.plano = pl;
    h.ex = m.ex.map((v) => +v.toFixed(6));
    h.ez = m.ez.map((v) => +v.toFixed(6));
    h.r0 = +C.r0.toFixed(3);
    return pl;
}

/** Lo que va al cliente de un hito, con lo que ESE piloto sabe de el (`est`: {r, b} de ship.hitos). */
function paraCliente(planeta, h, est) {
    plano(planeta, h);
    const o = {
        id: h.id, t: h.tipo, k: h.kit, nm: h.nombre, f: h.firma, al: h.alcance,
        nx: h.d[0], ny: h.d[1], nz: h.d[2], ex: h.ex, ez: h.ez, r0: h.r0, es: h.estilo, pl: h.plano,
    };
    if (est) {
        if (est.r) { o.r = 1; o.bit = h.bitacora; }
        if (est.b) o.b = est.b;
    }
    return o;
}

module.exports = {
    CELDA, RADIO_ENVIO, RADIO_HITO, lado, dirCara, caraDe, claveDe, clavesCerca, hitoDe, cerca, porId,
    plano, paraCliente, tapado, kit, familiaDe, satelites, SATELITE_TIPOS,
};
