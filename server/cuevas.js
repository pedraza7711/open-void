'use strict';

// ============================================================
//  LAS CUEVAS DE UN PLANETA (28/10/2026)
//
//  En todo planeta con suelo (no en los gaseosos), dos o tres cuevas en LADERAS EMPINADAS
//  (24-48°), lejos de la ciudad, los pueblos, las ruinas, las maravillas, las bases y los caminos.
//  Cada una tiene:
//
//   - LA BOCA (kit cu_, tools/blender_cuevas_kit.py): un cantil de roca con la entrada en su pared,
//     que mira cuesta abajo. Su túnel acaba en el UMBRAL, que es donde se pasa al interior. Bajo el
//     túnel el terreno se REBAJA (va en `allanados`, la misma cuenta que las casas y los pueblos:
//     Viviendas.sueloCasas / NetworkManager.nivela_casas): si no, la ladera asomaría dentro.
//   - EL INTERIOR, bajo tierra en el propio planeta: una cadena de tramos y salas del kit que encajan
//     por sus portales (todos iguales), de la semilla, que se mete cuesta arriba y acaba en la
//     GUARIDA del tolmo (blender/tolmo.py), con el cofre de la expedición perdida. Va a la hondura
//     justa para tener siempre 25 m de roca encima. Se llega a pie: el cliente lleva al piloto del
//     umbral de la boca a la entrada del interior (y al revés), y el servidor sabe que está dentro
//     por dónde están sus pies.
//   - EL ESTADO (data/cuevas.json): si el tolmo está muerto y si el cofre está abierto. Es de todos
//     (decisión del usuario): quien llega después lo encuentra así hasta que se repone, a las
//     `cueva_repone_h` horas.
//
//  Todo lo demás sale de la semilla del planeta y es puro: mismo planeta, mismas cuevas.
//
//  EL MARCO de la boca es el de las maravillas y los hitos (Basis(ex, n, ez) de Godot, origen en el
//  suelo de la boca, r0) con el giro `giro` sobre la vertical: el frente de la pieza (-Z) mira cuesta
//  abajo. El del interior es el mismo marco con `giroInt` (cuesta arriba) y bajado `prof` metros.
//  Las piezas del plano van en ese marco: { n, x, y, z, a } con `a` el giro en radianes.
// ============================================================

const fs = require('fs');
const path = require('path');
const Terrain = require('./planet_terrain');
const KIT = require('./cuevas_kit.json');
const Objetos = require('./objetos');
const CaminosMundo = require('./caminos_mundo.js');
const Ajustes = require('./ajustes');
const { marco, norm } = require('./hitos_colocador');
const { DATA } = require('./rutas.js');

const VERSION = 1;
const CANDIDATAS = 2400;
const SEPARACION = 9000;          // m entre dos cuevas del mismo planeta
const LEJOS_CIUDAD = 3000;
const LEJOS_PUEBLO = 1500;
const LEJOS_RUINA = 700;
const LEJOS_MARAVILLA = 900;
const LEJOS_BASE = 2500;
const LEJOS_CAMINO = 90;
const PASO_PENDIENTE = 18;        // m a los que se mide la pendiente
const PENDIENTE = [0.45, 1.1];    // tangente de la pendiente que vale (24-48°)
const ROCA_ENCIMA = 25;           // m de roca que quedan, como poco, sobre el techo del interior
const PROF_MIN = 60;
const MARGEN_AGUA = 0.006;
const TRAMOS = ['cu_recto', 'cu_curva_i', 'cu_curva_d', 'cu_bajada', 'cu_estrecho'];
const SALAS = ['cu_sala', 'cu_sala_lado'];
const BOCAS = ['cu_boca_a', 'cu_boca_b'];
// Botín del cofre: el raro de las estaciones, con más planos y reliquias, y más líneas.
Objetos.TABLAS_BOTIN.rara_cueva = Objetos.TABLAS_BOTIN.rara.concat([
    ['reliquia_militar', 14, 1, 2], ['nucleo_datos', 10, 2, 3], ['rifle_precision', 4, 1, 1],
    ['plano_pz_motor', 3, 1, 1], ['plano_pz_escudo', 3, 1, 1], ['plano_pz_blindaje', 3, 1, 1],
]);
const LINEAS_COFRE = [4, 6];

const NOMBRES = ['la Cueva {epiteto}', 'la Boca {epiteto}', 'la Gruta de {propio}', 'la Sima {epiteto}',
    'la Cueva de {propio}', 'el Antro {epiteto}', 'la Madriguera de {propio}'];
const EPITETOS = ['Honda', 'del Eco', 'de los Huesos', 'Negra', 'del Tolmo', 'que Respira', 'del Silencio',
    'de las Piedras', 'Sin Fondo', 'de la Expedición', 'del Último Grito', 'Fría'];
const PROPIOS = ['Arvel', 'Kestrel', 'Morrigan', 'Tasso', 'Ilsa', 'Brann', 'Odet', 'Varga', 'Sennet', 'Quill'];

// ------------------------------------------------------------
//  Utilidades
// ------------------------------------------------------------

function rng(semilla) {
    let a = (Math.floor(Math.abs(semilla)) ^ 0x2545f491) >>> 0;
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
const suma = (a, b, k = 1) => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k];

/** Los ejes de un marco con giro `g` sobre la vertical: X y Z del modelo en el planeta. */
function ejes(ex, ez, g) {
    const c = Math.cos(g), s = Math.sin(g);
    // Basis(ex, n, ez) * Basis(UP, g): (1,0,0) -> (c, 0, -s) y (0,0,1) -> (s, 0, c)
    return { X: suma(ex.map((v) => v * c), ez, -s), Z: suma(ex.map((v) => v * s), ez, c) };
}

/** La altura del terreno (m, sobre la vertical n del sitio) en la dirección `q`. */
function alturaEn(planeta, O, n, q) {
    const R = planeta.radius || 7000;
    const r = Terrain.planetSurfaceRadius(q[0], q[1], q[2], R, planeta.terrainSeed || 0, planeta.seaLevel || 0);
    return dot([q[0] * r - O[0], q[1] * r - O[1], q[2] * r - O[2]], n);
}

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

function nombre(az) {
    const uno = (l) => l[Math.floor(az() * l.length) % l.length];
    return uno(NOMBRES).replace('{epiteto}', uno(EPITETOS)).replace('{propio}', uno(PROPIOS));
}

// ------------------------------------------------------------
//  El interior: la cadena de piezas
// ------------------------------------------------------------

/** Una transformación del plano: posición (x, y, z) y giro `a` sobre la vertical (Godot). */
function componer(T, s) {
    // s = [x, y, z, rumbo°] en el marco de la pieza; Godot: Basis(UP, a) * (x, z)
    const c = Math.cos(T.a), sn = Math.sin(T.a);
    return { x: T.x + s[0] * c + s[2] * sn, y: T.y + s[1], z: T.z - s[0] * sn + s[2] * c, a: T.a + s[3] * Math.PI / 180 };
}

/** La caja de la pieza `n` puesta en T, como AABB en el marco del interior (encogida `menos`). */
function cajaDe(n, T, menos = 1.0) {
    const k = KIT.cajas[n];
    const c = Math.cos(T.a), s = Math.sin(T.a);
    let x0 = Infinity, x1 = -Infinity, z0 = Infinity, z1 = -Infinity;
    for (const x of [k[0], k[1]]) {
        for (const z of [k[4], k[5]]) {
            const wx = T.x + x * c + z * s, wz = T.z - x * s + z * c;
            x0 = Math.min(x0, wx); x1 = Math.max(x1, wx); z0 = Math.min(z0, wz); z1 = Math.max(z1, wz);
        }
    }
    return { x0: x0 + menos, x1: x1 - menos, y0: T.y + k[2], y1: T.y + k[3], z0: z0 + menos, z1: z1 - menos };
}

const cruzan = (a, b) => a.x0 < b.x1 && b.x0 < a.x1 && a.z0 < b.z1 && b.z0 < a.z1 && a.y0 < b.y1 && b.y0 < a.y1;

/** La cadena de piezas del interior, de la semilla: [{n, x, y, z, a}], o null si no cabe. */
function cadena(az) {
    for (let intento = 0; intento < 60; intento++) {
        const nTramos = 3 + Math.floor(az() * 3);
        const nSalas = 1 + (az() < 0.45 ? 1 : 0);
        const lista = [];
        for (let i = 0; i < nTramos; i++) lista.push(TRAMOS[Math.floor(az() * TRAMOS.length)]);
        for (let i = 0; i < nSalas; i++) lista.splice(1 + Math.floor(az() * (lista.length - 1)), 0, SALAS[Math.floor(az() * SALAS.length)]);
        lista.unshift('cu_recto');        // se entra siempre por un tramo recto
        lista.push('cu_guarida');
        let T = { x: 0, y: 0, z: 0, a: 0 };
        const piezas = [], cajas = [];
        let ok = true;
        for (const n of lista) {
            const caja = cajaDe(n, T);
            // no puede cruzarse con ninguna anterior salvo la que la toca
            if (cajas.slice(0, -1).some((c) => cruzan(c, caja))) { ok = false; break; }
            piezas.push({ n, x: +T.x.toFixed(3), y: +T.y.toFixed(3), z: +T.z.toFixed(3), a: +T.a.toFixed(5) });
            cajas.push(caja);
            const sal = (KIT.salidas[n] || [])[0];
            if (sal) T = componer(T, sal);
        }
        if (ok) return { piezas, cajas };
    }
    return null;
}

/** Un ancla de una pieza puesta en T, en el marco del interior: [tipo, x, y, z, ...resto]. */
function anclaEn(p, an) {
    const T = { x: p.x, y: p.y, z: p.z, a: p.a };
    const w = componer(T, [an[1], an[2], an[3], 0]);
    return [an[0], +w.x.toFixed(3), +w.y.toFixed(3), +w.z.toFixed(3)].concat(an.slice(4));
}

/** Las anclas de la guarida (tolmo, cofre, piedras, nido) en el marco del interior. */
function anclasGuarida(plano) {
    const g = plano.piezas[plano.piezas.length - 1];
    const out = { piedras: [] };
    for (const an of KIT.anclas.cu_guarida || []) {
        const w = anclaEn(g, an);
        const pos = { x: w[1], y: w[2], z: w[3] };
        if (an[0] === 'tolmo') out.tolmo = { ...pos, yaw: g.a + (an[4] || 0) * Math.PI / 180 };
        else if (an[0] === 'cofre') out.cofre = { ...pos, yaw: g.a + (an[4] || 0) * Math.PI / 180 };
        else if (an[0] === 'piedra') out.piedras.push(pos);
        else if (an[0] === 'nido') out.nido = pos;
    }
    // el centro de la sala (donde se queda guardando): el centro de su caja
    const c = plano.cajas ? plano.cajas[plano.cajas.length - 1] : cajaDe('cu_guarida', g, 0);
    out.centro = { x: (c.x0 + c.x1) / 2, y: g.y, z: (c.z0 + c.z1) / 2 };
    out.radio = Math.min(c.x1 - c.x0, c.z1 - c.z0) / 2 - 3;
    return out;
}

// ------------------------------------------------------------
//  Las cuevas de un planeta
// ------------------------------------------------------------

function evitarDe(planeta) {
    const ev = [];
    const pon = (o, m) => { if (o && isFinite(o.nx)) ev.push({ d: norm([o.nx, o.ny, o.nz]), m }); };
    for (const c of planeta.cities || []) pon(c, (c.cityRadius || 900) + LEJOS_CIUDAD);
    for (const p of (planeta.puestos || []).concat(planeta.terminales || [])) pon(p, (p.plataformaRadio || 100) + (p.talud || 0) + LEJOS_PUEBLO);
    for (const p of planeta.pois || []) pon(p, ((p.plano && p.plano.radio) || p.radius || 250) + LEJOS_RUINA);
    for (const m of planeta.maravillas || []) pon(m, (m.radio || 300) + LEJOS_MARAVILLA);
    for (const b of planeta.bases || []) pon(b, (b.radio || 400) + LEJOS_BASE);
    for (const c of planeta.houses || []) pon(c, 200);
    return ev;
}

/** Pendiente en `d`: { tan, abajo: [dx, dz] (en ex, ez), r0, m } o null si hay agua. */
function pendiente(planeta, d) {
    const R = planeta.radius || 7000;
    const seed = planeta.terrainSeed || 0, mar = planeta.seaLevel || 0;
    const m = marco(d);
    const { n, ex, ez } = m;
    const r0 = Terrain.planetSurfaceRadius(n[0], n[1], n[2], R, seed, mar);
    const O = [n[0] * r0, n[1] * r0, n[2] * r0];
    const h = (x, z) => {
        const q = norm([O[0] + ex[0] * x + ez[0] * z, O[1] + ex[1] * x + ez[1] * z, O[2] + ex[2] * x + ez[2] * z]);
        if (Terrain.planetElevation(q[0], q[1], q[2], seed, R) <= mar + MARGEN_AGUA) return NaN;
        return alturaEn(planeta, O, n, q);
    };
    const P = PASO_PENDIENTE;
    const gx = (h(P, 0) - h(-P, 0)) / (2 * P), gz = (h(0, P) - h(0, -P)) / (2 * P);
    if (!isFinite(gx) || !isFinite(gz)) return null;
    const tan = Math.hypot(gx, gz);
    return { tan, abajo: [-gx / (tan || 1), -gz / (tan || 1)], r0, m, O };
}

/**
 * Las cuevas de `planeta` (con ciudades, pueblos, ruinas, maravillas, bases y caminos ya puestos):
 * [{ id, nombre, boca, nx, ny, nz, ex, ez, r0, giro, giroInt, prof, plano: {piezas}, guarida, rebaja }]
 */
function genera(planeta) {
    if (!planeta || planeta.gaseoso || planeta.planetType === 'gas') return [];
    if (process.env.NAVES_SIN_CUEVAS === '1') return [];
    const R = planeta.radius || 7000;
    const seed = planeta.terrainSeed || 0, mar = planeta.seaLevel || 0;
    const az = rng(hash(`${planeta.id}|${seed}|cuevas`));
    const cuantas = R < 60000 ? 2 : 3;
    const evitar = evitarDe(planeta).map((e) => ({ d: e.d, c: Math.cos(e.m / R) }));
    const out = [];
    const dirs = candidatas(CANDIDATAS, az);
    for (const d of dirs) {
        if (out.length >= cuantas) break;
        if (Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + MARGEN_AGUA * 3) continue;
        if (evitar.some((e) => dot(d, e.d) > e.c)) continue;
        if (out.some((o) => Math.acos(Math.min(1, dot(d, [o.nx, o.ny, o.nz]))) * R < SEPARACION)) continue;
        const p = pendiente(planeta, d);
        if (!p || p.tan < PENDIENTE[0] || p.tan > PENDIENTE[1]) continue;
        if (CaminosMundo.cerca && CaminosMundo.cerca(planeta, d, LEJOS_CAMINO)) continue;
        const i = out.length;
        const az2 = rng(hash(`${planeta.id}|cueva|${i}`));
        const { n, ex, ez } = p.m;
        // el frente de la boca (-Z del modelo) cuesta abajo: (-sin g, -cos g) = abajo
        const giro = Math.atan2(-p.abajo[0], -p.abajo[1]);
        const giroInt = giro + Math.PI;          // el interior se mete cuesta arriba
        const cad = cadena(az2);
        if (!cad) continue;
        // la hondura: que sobre cada pieza queden ROCA_ENCIMA m de roca
        const { X, Z } = ejes(ex, ez, giroInt);
        let prof = PROF_MIN;
        let agua = false;
        for (const c of cad.cajas) {
            for (const [x, z] of [[c.x0, c.z0], [c.x1, c.z0], [c.x0, c.z1], [c.x1, c.z1], [(c.x0 + c.x1) / 2, (c.z0 + c.z1) / 2]]) {
                const q = norm([p.O[0] + X[0] * x + Z[0] * z, p.O[1] + X[1] * x + Z[1] * z, p.O[2] + X[2] * x + Z[2] * z]);
                if (Terrain.planetElevation(q[0], q[1], q[2], seed, R) <= mar + MARGEN_AGUA) agua = true;
                const h = alturaEn(planeta, p.O, n, q);
                prof = Math.max(prof, c.y1 - h + ROCA_ENCIMA);
            }
        }
        if (agua) continue;          // bajo el mar no: el agua del cliente se ve a través de la roca
        const boca = BOCAS[Math.floor(az2() * BOCAS.length)];
        const r6 = (v) => +v.toFixed(6);
        const cueva = {
            id: `${planeta.id}_c${i}`,
            nombre: nombre(az2),
            boca,
            nx: r6(n[0]), ny: r6(n[1]), nz: r6(n[2]),
            ex: ex.map(r6), ez: ez.map(r6),
            r0: +p.r0.toFixed(3),
            giro: +giro.toFixed(5),
            giroInt: +giroInt.toFixed(5),
            prof: +prof.toFixed(2),
            pendiente: +p.tan.toFixed(3),
            plano: { piezas: cad.piezas },
            radio: 30,
        };
        cueva.guarida = anclasGuarida({ piezas: cad.piezas, cajas: cad.cajas });
        cueva.rebaja = rebajaDe(planeta, cueva);
        out.push(cueva);
    }
    return out;
}

/** La zona de terreno rebajado bajo el túnel de la boca (forma de las casas: allanados). */
function rebajaDe(planeta, cv) {
    const an = (KIT.anclas[cv.boca] || []).find((a) => a[0] === 'rebaja');
    if (!an) return null;
    const [, x0, x1, z0, z1, cota] = an;
    const cx = (x0 + x1) / 2, cz = (z0 + z1) / 2;
    const { X, Z } = ejes(cv.ex, cv.ez, cv.giro);
    const n = [cv.nx, cv.ny, cv.nz];
    const O = n.map((v) => v * cv.r0);
    const d = norm([O[0] + X[0] * cx + Z[0] * cz, O[1] + X[1] * cx + Z[1] * cz, O[2] + X[2] * cx + Z[2] * cz]);
    const radio = Math.max(x1 - x0, z1 - z0) / 2;
    return { nx: +d[0].toFixed(6), ny: +d[1].toFixed(6), nz: +d[2].toFixed(6),
        deckRadius: +(cv.r0 + cota).toFixed(3), platformRadius: +(radio * 0.9).toFixed(2), talud: 5.0 };
}

/** Los allanados de las cuevas de un planeta (se suman a los de pueblos y casas). */
function allanadosDe(cuevas) {
    return (cuevas || []).map((c) => c.rebaja).filter(Boolean);
}

// ------------------------------------------------------------
//  Marcos: del planeta al interior y a la boca, y al revés
// ------------------------------------------------------------

function _marco(cv, interior) {
    const g = interior ? cv.giroInt : cv.giro;
    const { X, Z } = ejes(cv.ex, cv.ez, g);
    const n = [cv.nx, cv.ny, cv.nz];
    const r = cv.r0 - (interior ? cv.prof : 0);
    return { X, Y: n, Z, O: n.map((v) => v * r) };
}

/** Posición relativa al centro del planeta -> marco del interior (o de la boca). */
function aLocal(cv, x, y, z, interior = true) {
    const m = _marco(cv, interior);
    const v = [x - m.O[0], y - m.O[1], z - m.O[2]];
    return { x: dot(v, m.X), y: dot(v, m.Y), z: dot(v, m.Z) };
}

/** Marco del interior (o de la boca) -> posición relativa al centro del planeta. */
function aPlaneta(cv, x, y, z, interior = true) {
    const m = _marco(cv, interior);
    return { x: m.O[0] + m.X[0] * x + m.Y[0] * y + m.Z[0] * z,
        y: m.O[1] + m.X[1] * x + m.Y[1] * y + m.Z[1] * z,
        z: m.O[2] + m.X[2] * x + m.Y[2] * y + m.Z[2] * z };
}

// Las cajas de cada pieza del interior, una vez por cueva (aparte: no viajan al cliente con ella).
const _cajasDe = new WeakMap();
function cajasDe(cv) {
    if (!_cajasDe.has(cv)) _cajasDe.set(cv, cv.plano.piezas.map((p) => cajaDe(p.n, p, -1.0)));
    return _cajasDe.get(cv);
}

/** ¿Están estos pies (marco del interior) dentro de alguna pieza? */
function dentro(cv, l) {
    return cajasDe(cv).some((c) => l.x > c.x0 && l.x < c.x1 && l.z > c.z0 && l.z < c.z1 && l.y > c.y0 - 2 && l.y < c.y1 + 2);
}

/** ¿En la guarida? */
function enGuarida(cv, l) {
    const cs = cajasDe(cv);
    const c = cs[cs.length - 1];
    return l.x > c.x0 && l.x < c.x1 && l.z > c.z0 && l.z < c.z1 && l.y > c.y0 - 2 && l.y < c.y1 + 2;
}

/** La entrada del interior (donde aparece el que entra) y por dónde se sale. */
function entrada(cv) {
    return { x: 0, y: 0.2, z: -3.0, fx: 0, fz: -1 };
}

/** Delante de la boca (marco de la boca), mirando hacia fuera: donde aparece el que sale. */
function fueraDeBoca(cv) {
    return { x: 0, y: 0.3, z: -4.5, fx: 0, fz: -1 };
}

/** El umbral de la boca (marco de la boca). */
function umbral(cv) {
    const an = (KIT.anclas[cv.boca] || []).find((a) => a[0] === 'umbral');
    return an ? { x: an[1], y: an[2], z: an[3] } : { x: 0, y: 0, z: 8 };
}

// ------------------------------------------------------------
//  El estado: tolmo muerto o no, cofre abierto o no (data/cuevas.json)
// ------------------------------------------------------------

const ARCHIVO = () => path.join(DATA, 'cuevas.json');
let estado = null;
let sucio = false;

function carga() {
    if (estado) return estado;
    estado = {};
    try {
        const j = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
        if (j && j.version === VERSION && j.cuevas) estado = j.cuevas;
    } catch (e) { /* sin archivo: todas cerradas y con su tolmo */ }
    return estado;
}

function de(id) {
    carga();
    if (!estado[id]) estado[id] = { tolmoMuertoEn: 0, cofreAbiertoEn: 0, cofrePor: '' };
    return estado[id];
}

/** Repone tolmo y cofre si ya pasaron las horas. Devuelve true si cambió algo. */
function repone(id, ahora = Date.now()) {
    const e = de(id);
    const ms = Ajustes.valor('cueva_repone_h') * 3600000;
    let cambia = false;
    if (e.tolmoMuertoEn && ahora - e.tolmoMuertoEn >= ms) { e.tolmoMuertoEn = 0; cambia = true; }
    if (e.cofreAbiertoEn && ahora - e.cofreAbiertoEn >= ms) { e.cofreAbiertoEn = 0; e.cofrePor = ''; cambia = true; }
    if (cambia) sucio = true;
    return cambia;
}

function marcaTolmoMuerto(id, ahora = Date.now()) {
    de(id).tolmoMuertoEn = ahora;
    sucio = true;
}

function marcaCofre(id, por, ahora = Date.now()) {
    const e = de(id);
    e.cofreAbiertoEn = ahora;
    e.cofrePor = por || '';
    sucio = true;
}

function guarda(forzar = false) {
    if (!estado || (!sucio && !forzar)) return;
    sucio = false;
    try {
        fs.mkdirSync(DATA, { recursive: true });
        const tmp = ARCHIVO() + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify({ version: VERSION, cuevas: estado }));
        fs.renameSync(tmp, ARCHIVO());
    } catch (e) {
        console.log('[CUEVAS] no se pudo guardar: ' + e.message);
    }
}

/** Lo que hay en el cofre (de la semilla de la cueva y de cuántas veces se ha repuesto). */
function botinCofre(cv, vez = 0) {
    const az = rng(hash(`${cv.id}|cofre|${vez}`));
    const salida = [];
    const lineas = LINEAS_COFRE[0] + Math.floor(az() * (LINEAS_COFRE[1] - LINEAS_COFRE[0] + 1));
    // tiraBotin saca de 2 a 3 líneas a nivel 3: se tira hasta llegar a las del cofre
    while (salida.length < lineas) {
        for (const b of Objetos.tiraBotin('rara_cueva', 3, az)) {
            const ya = salida.find((s) => s.id === b.id);
            if (ya) ya.n += b.n; else salida.push({ id: b.id, n: b.n });
        }
        if (salida.length >= lineas) break;
    }
    return salida.slice(0, lineas);
}

/** Lo que se le cuenta al cliente de una cueva (los datos fijos van en citiesForSystem). */
function paraCliente(cv) {
    return cv;
}

module.exports = {
    genera, allanadosDe, aLocal, aPlaneta, dentro, enGuarida, entrada, fueraDeBoca, umbral,
    de, repone, marcaTolmoMuerto, marcaCofre, guarda, botinCofre, paraCliente, cadena, rng, hash,
    _carga: carga, _estado: () => estado,
};
