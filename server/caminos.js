'use strict';

// ============================================================
//  CAMINOS ENTRE ASENTAMIENTOS (24/10/2026)
//
//  Pistas de tierra, grava o nieve pisada que unen la ciudad, los pueblos,
//  los muelles frente a los puestos flotantes y algunas ruinas. Todo sale de
//  la semilla del planeta (no se guarda nada) y es puro: mismo planeta y
//  mismos asentamientos, mismos caminos.
//
//  LA RED crece desde la ciudad como crecen los caminos de verdad: cada vez
//  se conecta el asentamiento suelto que quede mas cerca de la red (de un
//  asentamiento o de CUALQUIER punto de una pista ya trazada). Si el punto
//  es de una pista, alli nace un CRUCE en T. Asi salen troncos y ramales, no
//  una estrella de pistas paralelas que salen todas de la ciudad.
//
//  EL TRAZADO de cada tramo es un A* en dos pasadas sobre una banda
//  alrededor del circulo maximo entre los dos extremos: una gruesa (celdas
//  de PASO_GRUESO, banda ancha) que decide por que valle ir y que puerto de
//  montaña cruzar, y una fina (PASO_FINO) en un pasillo alrededor de la
//  gruesa que ajusta la pista al relieve. El coste castiga la pendiente al
//  cuadrado (prohibida por encima de PENDIENTE_MAX) y el agua (vados
//  cortos, que el cliente pinta como pasarela). Luego se suaviza (Chaikin)
//  y se simplifica (Douglas-Peucker) a puntos cada pocas decenas de metros.
//
//  RUTAS: las caravanas (caravanas.js) van de asentamiento a asentamiento
//  por la red; una ruta es una lista de tramos con su sentido, y sus puntos
//  se juntan con `puntosRuta` (la misma cuenta en el cliente).
// ============================================================

const Terrain = require('./planet_terrain');
const Comarcas = require('./comarcas.js');

const VERSION = 1;
// El A*: tamaño de celda (m) y media anchura de la banda.
const PASO_GRUESO = 320;
const PASO_FINO = 55;
const BANDA_MIN = 3000;
const BANDA_MAX = 14000;
const PASILLO_FINO = 650;      // m a cada lado de la pasada gruesa
// Pendiente: hasta PENDIENTE_SUAVE casi gratis, castigo al cuadrado, prohibida desde PENDIENTE_MAX.
const PENDIENTE_SUAVE = 0.06;
const PENDIENTE_MAX = 0.45;      // un escalon de verdad; por debajo solo castiga
const PENDIENTE_MAX_GRUESA = 0.30; // la gruesa promedia 320 m
const CASTIGO_PENDIENTE = 9.0;
const CASTIGO_AGUA = 40.0;
const AGUA_MAX = 450;          // m de vado como mucho en un tramo
// Fraccion de elevacion sobre el mar para que no cuente como agua (como carreras_mundo).
const MARGEN_AGUA = 0.006;
// Hasta donde se conecta un asentamiento por tierra (m). Mas lejos, solo el carguero.
const LARGO_MAX = 95000;
const RUINA_LEJOS = 16000;     // ruinas: solo si la red pasa a menos de esto
// Pista: semiancho (m) segun el firme (en el agua, el cliente pone pasarela), y lo que se
// separa de los asentamientos.
const ANCHO = { tierra: 3.2, grava: 3.6, nieve: 3.0, roca: 3.4 };
const PASO_SALIDA = 22;        // m entre puntos de la pista antes de simplificar
const TOLERANCIA = 2.2;        // m de desvio permitido al simplificar
const TRAMO_MAX = 180;         // m como mucho entre dos puntos que viajan
const LEJOS_OTRO = 140;        // m que se aparta de los asentamientos que no son sus extremos
const LEJOS_BASE = 500;        // m de las bases enemigas
const POSTES_CADA = 3;         // uno de cada N tramos lleva tendido de postes

// ------------------------------------------------------------
//  Vectores (direcciones unitarias del planeta)
// ------------------------------------------------------------

const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const norm = (a) => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const angulo = (a, b) => Math.acos(Math.max(-1, Math.min(1, dot(a, b))));
const r6 = (v) => Math.round(v * 1e7) / 1e7;

function hash(txt) {
    let h = 2166136261;
    for (let i = 0; i < txt.length; i++) {
        h ^= txt.charCodeAt(i);
        h = Math.imul(h, 16777619);
    }
    return h >>> 0;
}

/** El punto a `m` metros de `a` hacia `b` por el circulo maximo. */
function haciaDe(a, b, m, R) {
    const th = angulo(a, b);
    if (th < 1e-9) return a.slice();
    const t = Math.min(1, (m / R) / th);
    return slerp(a, b, t);
}

function slerp(a, b, t) {
    const th = angulo(a, b);
    if (th < 1e-9) return a.slice();
    const s = Math.sin(th);
    const ka = Math.sin((1 - t) * th) / s, kb = Math.sin(t * th) / s;
    return norm([a[0] * ka + b[0] * kb, a[1] * ka + b[1] * kb, a[2] * ka + b[2] * kb]);
}

// ------------------------------------------------------------
//  El relieve
// ------------------------------------------------------------

function relieve(planeta) {
    const R = planeta.radius || 7000;
    const seed = planeta.terrainSeed || 0;
    const mar = planeta.seaLevel || 0;
    return {
        R,
        // El suelo de verdad (sin la lamina del mar) en metros desde el centro.
        suelo: (d) => Terrain.planetSurfaceRadius(d[0], d[1], d[2], R, seed, -1e9),
        agua: (d) => Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + MARGEN_AGUA,
        // Agua de verdad (bajo la lamina), sin el margen de la orilla: pasarelas y muelles.
        mojado: (d) => Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar,
    };
}

// ------------------------------------------------------------
//  A* sobre una banda
// ------------------------------------------------------------

/**
 * Una banda de celdas de `paso` m entre las direcciones `a` y `b`: i a lo
 * largo del circulo maximo (0..ni-1, a en 0 y b en ni-1), j de lado
 * (0..nj-1, el eje en jc). `dirDe(i, j)` da la direccion de una celda.
 */
function banda(a, b, paso, media, R) {
    const th = angulo(a, b);
    // Eje U: perpendicular a `a` en el plano a-b; lado L: a x U.
    let u = [b[0] - a[0] * Math.cos(th), b[1] - a[1] * Math.cos(th), b[2] - a[2] * Math.cos(th)];
    u = norm(u);
    const l = norm(cross(a, u));
    const ni = Math.max(2, Math.ceil(th * R / paso) + 1);
    const jc = Math.max(1, Math.ceil(media / paso));
    const nj = jc * 2 + 1;
    const ds = th / (ni - 1);
    const dirDe = (i, j) => {
        const s = i * ds, w = (j - jc) * paso / R;
        const cs = Math.cos(s), sn = Math.sin(s), tw = Math.tan(w);
        return norm([a[0] * cs + u[0] * sn + l[0] * tw, a[1] * cs + u[1] * sn + l[1] * tw, a[2] * cs + u[2] * sn + l[2] * tw]);
    };
    // La celda mas cercana a una direccion (para el pasillo de la fina).
    const celdaDe = (d) => {
        const x = dot(d, a), y = dot(d, u), z = dot(d, l);
        const s = Math.atan2(y, x);
        const w = Math.atan2(z, Math.hypot(x, y));
        return [Math.round(s / ds), Math.round(w * R / paso) + jc];
    };
    return { ni, nj, jc, ds, paso, dirDe, celdaDe, largo: th * R };
}

// Montículo binario de minimos (indice, prioridad) con arrays planos.
class Monticulo {
    constructor() { this.k = []; this.p = []; }
    get size() { return this.k.length; }
    push(k, p) {
        const K = this.k, P = this.p;
        let i = K.length;
        K.push(k); P.push(p);
        while (i > 0) {
            const q = (i - 1) >> 1;
            if (P[q] <= p) break;
            K[i] = K[q]; P[i] = P[q];
            i = q;
        }
        K[i] = k; P[i] = p;
    }
    pop() {
        const K = this.k, P = this.p;
        const top = K[0];
        const lk = K.pop(), lp = P.pop();
        const n = K.length;
        if (n > 0) {
            let i = 0;
            while (true) {
                let c = 2 * i + 1;
                if (c >= n) break;
                if (c + 1 < n && P[c + 1] < P[c]) c++;
                if (P[c] >= lp) break;
                K[i] = K[c]; P[i] = P[c];
                i = c;
            }
            K[i] = lk; P[i] = lp;
        }
        return top;
    }
}

// Vecinos de 16 direcciones: giros suaves sin la escalera de 8.
const VECINOS = [];
for (const [di, dj] of [[1, 0], [0, 1], [1, 1], [1, 2], [2, 1]]) {
    for (const si of [1, -1]) for (const sj of [1, -1]) {
        const v = [di * si, dj * sj];
        if (!VECINOS.some((w) => w[0] === v[0] && w[1] === v[1])) VECINOS.push(v);
    }
}

/**
 * A* de la celda (i0, j0) a (i1, j1) de la banda `B`. `vale(i, j)` dice si
 * una celda se puede pisar (pasillo, obstaculos); `rel` da suelo y agua. Los
 * extremos se pisan siempre (estan en un pueblo allanado o en una pista) y
 * cerca de ellos la pendiente se perdona: el talud del allanado.
 * Devuelve la lista de [i, j] o null.
 */
function aEstrella(B, rel, i0, j0, i1, j1, vale, pendMax) {
    const { ni, nj, paso } = B;
    const N = ni * nj;
    const alto = new Float64Array(N).fill(NaN);
    const mojado = new Uint8Array(N); // 0 sin medir, 1 seco, 2 agua
    const g = new Float64Array(N).fill(Infinity);
    const de = new Int32Array(N).fill(-1);
    const cerrado = new Uint8Array(N);
    const mide = (k) => {
        if (mojado[k]) return;
        const d = B.dirDe((k / nj) | 0, k % nj);
        alto[k] = rel.suelo(d);
        mojado[k] = rel.agua(d) ? 2 : 1;
    };
    const h = (i, j) => Math.hypot(i - i1, j - j1) * paso;
    const ini = i0 * nj + j0, fin = i1 * nj + j1;
    const perdon = 260 / paso; // celdas cerca de los extremos con la pendiente perdonada
    g[ini] = 0;
    const abiertos = new Monticulo();
    abiertos.push(ini, h(i0, j0));
    let vueltas = 0;
    while (abiertos.size) {
        const k = abiertos.pop();
        if (cerrado[k]) continue;
        if (k === fin) break;
        cerrado[k] = 1;
        if (++vueltas > 900000) return null;
        const i = (k / nj) | 0, j = k % nj;
        mide(k);
        for (const [di, dj] of VECINOS) {
            const a = i + di, b = j + dj;
            if (a < 0 || b < 0 || a >= ni || b >= nj) continue;
            const q = a * nj + b;
            if (cerrado[q]) continue;
            const extremo = q === fin;
            if (!extremo && !vale(a, b)) continue;
            mide(q);
            const largo = Math.hypot(di, dj) * paso;
            const pend = Math.abs(alto[q] - alto[k]) / largo;
            const cerca = Math.min(Math.hypot(a - i0, b - j0), Math.hypot(a - i1, b - j1)) < perdon;
            if (pend > pendMax && !extremo && !cerca) continue;
            let c = largo * (1 + CASTIGO_PENDIENTE * Math.max(0, pend - PENDIENTE_SUAVE) ** 2 / (PENDIENTE_SUAVE * PENDIENTE_SUAVE) * 0.25);
            if (mojado[q] === 2 && !extremo) c += largo * CASTIGO_AGUA;
            const ng = g[k] + c;
            if (ng < g[q]) {
                g[q] = ng;
                de[q] = k;
                abiertos.push(q, ng + h(a, b));
            }
        }
    }
    if (de[fin] < 0 && fin !== ini) return null;
    const camino = [];
    for (let k = fin; k >= 0; k = de[k]) {
        camino.push([(k / nj) | 0, k % nj]);
        if (k === ini) break;
    }
    camino.reverse();
    return camino;
}

/**
 * Traza una pista de `a` a `b` (direcciones). `prohibido(d)` veta zonas
 * (otros asentamientos, bases). Devuelve los puntos (direcciones, cada
 * PASO_SALIDA m aprox.) o null si no hay paso.
 */
function traza(rel, a, b, prohibido) {
    const R = rel.R;
    const largo = angulo(a, b) * R;
    const media = Math.max(BANDA_MIN, Math.min(BANDA_MAX, largo * 0.42));
    // 1. Gruesa
    const G = banda(a, b, PASO_GRUESO, media, R);
    const gr = aEstrella(G, rel, 0, G.jc, G.ni - 1, G.jc, (i, j) => !prohibido(G.dirDe(i, j)), PENDIENTE_MAX_GRUESA);
    if (!gr) return null;
    // 2. Fina, en un pasillo alrededor de la gruesa
    const F = banda(a, b, PASO_FINO, media, R);
    const pasillo = new Uint8Array(F.ni * F.nj);
    const rad = Math.ceil(PASILLO_FINO / PASO_FINO);
    const pinta = (ci, cj) => {
        for (let di = -rad; di <= rad; di++) {
            for (let dj = -rad; dj <= rad; dj++) {
                if (di * di + dj * dj > rad * rad) continue;
                const x = ci + di, y = cj + dj;
                if (x >= 0 && y >= 0 && x < F.ni && y < F.nj) pasillo[x * F.nj + y] = 1;
            }
        }
    };
    let prev = null;
    for (const [i, j] of gr) {
        const c = F.celdaDe(G.dirDe(i, j));
        if (prev) {
            // Rellena entre dos celdas gruesas (estan a ~6 finas).
            const pasos = Math.ceil(Math.hypot(c[0] - prev[0], c[1] - prev[1]) / Math.max(1, rad * 0.8));
            for (let t = 1; t <= pasos; t++) {
                pinta(Math.round(prev[0] + (c[0] - prev[0]) * t / pasos), Math.round(prev[1] + (c[1] - prev[1]) * t / pasos));
            }
        } else pinta(c[0], c[1]);
        prev = c;
    }
    const veto = new Map();
    const vale = (i, j) => {
        const k = i * F.nj + j;
        if (!pasillo[k]) return false;
        let v = veto.get(k);
        if (v === undefined) { v = !prohibido(F.dirDe(i, j)); veto.set(k, v); }
        return v;
    };
    let fn = aEstrella(F, rel, 0, F.jc, F.ni - 1, F.jc, vale, PENDIENTE_MAX);
    // Sin paso por el pasillo (un escalon): sin tope de pendiente, solo el castigo.
    if (!fn) fn = aEstrella(F, rel, 0, F.jc, F.ni - 1, F.jc, vale, 10);
    if (process.env.CAMINOS_TRAZA) console.log("[caminos] traza", Math.round(largo), "m gruesa", gr.length, "fina", fn ? fn.length : null);
    // Sin paso con la fina (el pasillo era estrecho): la gruesa, tal cual.
    const celdas = fn ? fn.map(([i, j]) => F.dirDe(i, j)) : gr.map(([i, j]) => G.dirDe(i, j));
    return suaviza(celdas, R);
}

/** Chaikin dos veces, remuestreo cada PASO_SALIDA m (los extremos se quedan). */
function suaviza(pts, R) {
    let p = pts;
    for (let v = 0; v < 2; v++) {
        if (p.length < 3) break;
        const q = [p[0]];
        for (let i = 0; i < p.length - 1; i++) {
            const a = p[i], b = p[i + 1];
            q.push(norm([a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25, a[2] * 0.75 + b[2] * 0.25]));
            q.push(norm([a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75, a[2] * 0.25 + b[2] * 0.75]));
        }
        q.push(p[p.length - 1]);
        p = q;
    }
    return remuestrea(p, PASO_SALIDA, R);
}

function remuestrea(p, paso, R) {
    if (p.length < 2) return p.slice();
    const out = [p[0]];
    let resto = paso;
    for (let i = 0; i < p.length - 1; i++) {
        const a = p[i], b = p[i + 1];
        const L = angulo(a, b) * R;
        let s = 0;
        while (L - s >= resto) {
            s += resto;
            out.push(slerp(a, b, s / L));
            resto = paso;
        }
        resto -= (L - s);
    }
    const ult = p[p.length - 1];
    if (angulo(out[out.length - 1], ult) * R > paso * 0.3) out.push(ult);
    else out[out.length - 1] = ult;
    return out;
}

/** Douglas-Peucker sobre la esfera (distancia en m), con un tope de largo por tramo. */
function simplifica(p, R) {
    const n = p.length;
    if (n <= 2) return p.slice();
    const keep = new Uint8Array(n);
    keep[0] = keep[n - 1] = 1;
    const pila = [[0, n - 1]];
    while (pila.length) {
        const [a, b] = pila.pop();
        if (b - a < 2) continue;
        const pa = p[a], pb = p[b];
        const nrm = norm(cross(pa, pb));
        let peor = -1, dm = 0;
        for (let i = a + 1; i < b; i++) {
            const d = Math.abs(dot(p[i], nrm)) * R;
            if (d > dm) { dm = d; peor = i; }
        }
        if (dm > TOLERANCIA || angulo(pa, pb) * R > TRAMO_MAX) {
            const k = peor > 0 ? peor : (a + b) >> 1;
            keep[k] = 1;
            pila.push([a, k], [k, b]);
        }
    }
    const out = [];
    for (let i = 0; i < n; i++) if (keep[i]) out.push(p[i]);
    return out;
}

// ------------------------------------------------------------
//  Asentamientos
// ------------------------------------------------------------

/** Un punto de costa frente a un puesto flotante (a unos metros tierra adentro), o null. */
function costaDe(rel, d) {
    const R = rel.R;
    const t0 = norm(cross(Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0], d));
    const t1 = cross(d, t0);
    for (let r = 300; r <= 9000; r += 150) {
        let mejor = null;
        for (let k = 0; k < 48; k++) {
            const a = k / 48 * Math.PI * 2;
            const w = r / R;
            const q = norm([d[0] + (t0[0] * Math.cos(a) + t1[0] * Math.sin(a)) * w,
                d[1] + (t0[1] * Math.cos(a) + t1[1] * Math.sin(a)) * w,
                d[2] + (t0[2] * Math.cos(a) + t1[2] * Math.sin(a)) * w]);
            if (!rel.agua(q)) { mejor = q; break; }
        }
        if (mejor) {
            // La orilla de verdad: entre el anillo anterior (agua) y este (tierra), por biseccion
            // en la linea del puesto a la tierra. El camino acaba 35 m tierra adentro.
            let a = haciaDe(d, mejor, r - 150, R), b = mejor;
            for (let k = 0; k < 14; k++) {
                const m = slerp(a, b, 0.5);
                if (rel.mojado(m)) a = m; else b = m;
            }
            const orilla = b;
            const fin = haciaDe(orilla, norm([2 * orilla[0] - d[0], 2 * orilla[1] - d[1], 2 * orilla[2] - d[2]]), 35, R);
            return { tierra: rel.agua(fin) ? orilla : fin, orilla };
        }
    }
    return null;
}

/**
 * Los nodos que se quieren unir: [{id, nombre, tipo, d, radio, puesto?}].
 * `radio`: a cuantos metros del centro empieza la pista.
 */
function nodosDe(planeta, rel) {
    const nodos = [];
    for (const c of planeta.cities || []) {
        if (!isFinite(c.nx)) continue;
        nodos.push({ id: c.id, nombre: c.name || 'Ciudad', tipo: 'ciudad', d: norm([c.nx, c.ny, c.nz]), radio: (c.cityRadius || 900) + 40 });
    }
    for (const p of planeta.puestos || []) {
        if (!isFinite(p.nx)) continue;
        const d = norm([p.nx, p.ny, p.nz]);
        // Las cabeceras de los cumulos (sectores.js) estan por todo el planeta: solo se unen a la red
        // de la ciudad las que quedan a su alcance. Encadenar las demas daba ~950 km de pistas, 5 s de
        // generacion y un s_caminos de 450 KB; su red propia (cabecera-satelites) es otra fase.
        if (p.cumulo && nodos.length && angulo(d, nodos[0].d) * (planeta.radius || 7000) > LARGO_MAX) continue;
        if (p.estilo === 'mar') {
            const c = costaDe(rel, d);
            if (!c) continue;
            nodos.push({ id: p.id + '_muelle', nombre: p.nombre, tipo: 'muelle', d: c.tierra, radio: 0,
                puesto: p.id, orilla: c.orilla, mar: d });
        } else {
            nodos.push({ id: p.id, nombre: p.nombre, tipo: 'pueblo', d, radio: (p.plataformaRadio || 100) + 6, puesto: p.id });
        }
    }
    // Una de cada tres ruinas (por hash), como ramal sin salida.
    for (const r of planeta.pois || []) {
        if (!isFinite(r.nx) || hash(String(r.id)) % 3 !== 0) continue;
        nodos.push({ id: r.id, nombre: String(r.name || 'Ruinas').replace(/^[^\p{L}]+/u, ''), tipo: 'ruina',
            d: norm([r.nx, r.ny, r.nz]), radio: (r.radius || 250) + 20 });
    }
    return nodos;
}

/** ¿Hay que apartarse de `d`? (asentamientos que no son extremos, bases). */
function vetador(planeta, nodos, R, extremos) {
    const zonas = [];
    for (const n of nodos) {
        if (extremos.includes(n) || n.tipo === 'muelle') continue;
        zonas.push({ d: n.d, m: n.radio + LEJOS_OTRO });
    }
    for (const b of planeta.bases || []) {
        if (isFinite(b.nx)) zonas.push({ d: [b.nx, b.ny, b.nz], m: (b.plataformaRadio || 150) + (b.talud || 0) + LEJOS_BASE });
    }
    // Cosenos minimos para descartar rapido.
    const z2 = zonas.map((z) => ({ d: z.d, c: Math.cos(z.m / R) }));
    return (d) => {
        for (const z of z2) if (dot(d, z.d) > z.c) return true;
        return false;
    };
}

/** El firme de la pista en `d`: segun la comarca y el estilo del planeta. */
function firmeDe(planeta, d, estilos) {
    const com = Comarcas.en(planeta, d);
    if (com && /aurora|hielo|geiser|nevado|tundra/.test(com)) return 'nieve';
    if (com && /salar|dunas|pedregal|bandas|sabana/.test(com)) return 'grava';
    if (com && /ceniza|azufre|lava|basalto/.test(com)) return 'roca';
    const fam = (planeta.perfil && planeta.perfil.familia) || '';
    if (fam === 'helado') return 'nieve';
    if (fam === 'arido' || fam === 'canon') return 'grava';
    if (fam === 'volcanico') return 'roca';
    // El estilo del pueblo del que sale (la nieve de una base polar, el pantano del exotico).
    if (estilos.includes('nieve')) return 'nieve';
    if (estilos.includes('desierto')) return 'grava';
    return 'tierra';
}

// ------------------------------------------------------------
//  La red
// ------------------------------------------------------------

/**
 * Genera los caminos de `planeta` (con cities, puestos, pois y bases ya
 * puestos). Devuelve { version, nodos, tramos, cruces, rutas, aereas }.
 *   nodos:  [{id, nombre, tipo, d, radio, puesto?, orilla?, mar?}]
 *   tramos: [{a, b (indices de nodo), pts: [[x,y,z]...], firme, medio, agua: [[i0,i1]...], postes}]
 *   rutas:  [{a, b (nodos), tramos: [[k, sentido]...], largo}]  (caravanas.js)
 *   aereas: [{a, b}] de la ciudad a cada asentamiento (el carguero)
 */
function genera(planeta) {
    if (!planeta || planeta.gaseoso || planeta.planetType === 'gas') return vacio();
    const rel = relieve(planeta);
    const R = rel.R;
    const nodos = nodosDe(planeta, rel);
    if (nodos.length < 2) return Object.assign(vacio(), { nodos });
    const estilo = {};
    for (const p of planeta.puestos || []) estilo[p.id] = p.estilo || '';
    const tramos = [];
    const conectado = nodos.map(() => 0);
    // La raiz: la primera ciudad, o el primer nodo.
    const raiz = Math.max(0, nodos.findIndex((n) => n.tipo === 'ciudad'));
    conectado[raiz] = 1;

    // El punto de la red mas cercano a `d`: {tipo:'nodo', k} o {tipo:'tramo', t, i}.
    const masCerca = (d) => {
        let mejor = null, dm = Infinity;
        for (let k = 0; k < nodos.length; k++) {
            if (!conectado[k]) continue;
            const m = Math.max(0, angulo(d, nodos[k].d) * R - nodos[k].radio);
            if (m < dm) { dm = m; mejor = { tipo: 'nodo', k }; }
        }
        for (let t = 0; t < tramos.length; t++) {
            const pts = tramos[t].pts;
            // Ni el primer ni el ultimo punto (son los nodos, ya contados).
            for (let i = 2; i < pts.length - 2; i++) {
                const m = angulo(d, pts[i]) * R;
                if (m < dm) { dm = m; mejor = { tipo: 'tramo', t, i }; }
            }
        }
        return mejor ? Object.assign(mejor, { m: dm }) : null;
    };

    // Las ruinas, al final: son ramales.
    const orden = () => {
        let mejor = -1, dm = Infinity, dest = null;
        for (let k = 0; k < nodos.length; k++) {
            if (conectado[k] || nodos[k]._descartado || nodos[k].tipo === 'cruce') continue;
            const c = masCerca(nodos[k].d);
            if (!c) continue;
            const peso = c.m + (nodos[k].tipo === 'ruina' ? 1e7 : 0);
            if (peso < dm) { dm = peso; mejor = k; dest = c; }
        }
        return mejor < 0 ? null : { k: mejor, dest };
    };

    for (let vuelta = 0; vuelta < nodos.length * 2; vuelta++) {
        const sig = orden();
        if (!sig) break;
        const n = nodos[sig.k];
        const dest = sig.dest;
        const limite = n.tipo === 'ruina' ? RUINA_LEJOS : LARGO_MAX;
        if (dest.m > limite) { n._descartado = true; continue; }
        // Los extremos: el borde del asentamiento hacia el otro lado.
        const otroD = dest.tipo === 'nodo' ? nodos[dest.k].d : tramos[dest.t].pts[dest.i];
        const a = haciaDe(n.d, otroD, n.radio, R);
        const b = dest.tipo === 'nodo' ? haciaDe(nodos[dest.k].d, n.d, nodos[dest.k].radio, R) : otroD;
        const ext = [n];
        if (dest.tipo === 'nodo') ext.push(nodos[dest.k]);
        const pts = traza(rel, a, b, vetador(planeta, nodos, R, ext));
        if (!pts || pts.length < 2) { if (process.env.CAMINOS_TRAZA) console.log('[caminos] sin paso', n.nombre); n._descartado = true; continue; }
        // Demasiada agua: no es un camino.
        const agua = tramosDeAgua(pts, rel);
        let mojado = 0;
        for (const [i0, i1] of agua) mojado += (i1 - i0) * PASO_SALIDA;
        if (mojado > AGUA_MAX) { if (process.env.CAMINOS_TRAZA) console.log('[caminos] agua', n.nombre, mojado); n._descartado = true; continue; }
        let kb;
        if (dest.tipo === 'nodo') kb = dest.k;
        else { kb = parte(tramos, nodos, dest.t, dest.i, R); conectado[kb] = 1; }
        // El tramo nuevo, del asentamiento al punto de la red.
        tramos.push(hazTramo(planeta, rel, sig.k, kb, pts, [estilo[n.puesto] || '']));
        conectado[sig.k] = 1;
    }
    for (const n of nodos) delete n._descartado;
    for (let t = 0; t < tramos.length; t++) tramos[t].postes = hash(planeta.id + ':p' + t) % POSTES_CADA === 0;
    const rutas = hazRutas(planeta, nodos, tramos, R);
    const cruces = hazCruces(nodos, tramos, R);
    const aereas = [];
    const ci = nodos.findIndex((n) => n.tipo === 'ciudad');
    if (ci >= 0) {
        for (let k = 0; k < nodos.length; k++) {
            if (k === ci || nodos[k].tipo === 'cruce' || nodos[k].tipo === 'ruina') continue;
            aereas.push({ a: ci, b: k });
        }
    }
    return { version: VERSION, nodos, tramos, rutas, cruces, aereas };
}

function vacio() { return { version: VERSION, nodos: [], tramos: [], rutas: [], cruces: [], aereas: [] }; }

/** Los trozos (indices de punto) de una pista que pisan agua. */
function tramosDeAgua(pts, rel) {
    const out = [];
    let ini = -1;
    for (let i = 0; i < pts.length; i++) {
        const w = rel.mojado(pts[i]);
        if (w && ini < 0) ini = i;
        if (!w && ini >= 0) { out.push([Math.max(0, ini - 1), i]); ini = -1; }
    }
    if (ini >= 0) out.push([Math.max(0, ini - 1), pts.length - 1]);
    return out;
}

/** Parte el tramo `t` en su punto `i`: nace un nodo de cruce. Devuelve su indice. */
function parte(tramos, nodos, t, i, R) {
    const T = tramos[t];
    const k = nodos.length;
    nodos.push({ id: `cruce_${k}`, nombre: 'Cruce', tipo: 'cruce', d: T.pts[i], radio: 0 });
    const resto = Object.assign({}, T, { a: k, b: T.b, pts: T.pts.slice(i) });
    T.pts = T.pts.slice(0, i + 1);
    T.b = k;
    const corta = (lista, desde, hasta) => lista
        .map(([x, y]) => [Math.max(x, desde) - desde, Math.min(y, hasta) - desde])
        .filter(([x, y]) => y > x);
    const agua = T.agua;
    T.agua = corta(agua, 0, i);
    resto.agua = corta(agua, i, Infinity);
    tramos.push(resto);
    return k;
}

function hazTramo(planeta, rel, a, b, pts, estilos) {
    // El firme: el del punto medio (una pista no cambia de firme a cada paso).
    const firme = firmeDe(planeta, pts[pts.length >> 1], estilos);
    const sim = simplifica(pts, rel.R);
    return {
        a, b,
        pts: sim.map((p) => [r6(p[0]), r6(p[1]), r6(p[2])]),
        firme,
        medio: ANCHO[firme] || 3.2,
        agua: tramosDeAgua(sim, rel),
    };
}

/** Largo (m) de una polilinea de direcciones. */
function largoDe(pts, R) {
    let L = 0;
    for (let i = 1; i < pts.length; i++) L += angulo(pts[i - 1], pts[i]) * R;
    return L;
}

/** Dijkstra por la red desde el nodo `k0`: {dist, de: [tramo, nodo previo]}. */
function dijkstra(nodos, tramos, k0, R) {
    const largos = tramos.map((t) => t.largo || (t.largo = largoDe(t.pts, R)));
    const dist = new Array(nodos.length).fill(Infinity);
    const de = new Array(nodos.length).fill(null);
    dist[k0] = 0;
    const hecho = new Uint8Array(nodos.length);
    for (let v = 0; v < nodos.length; v++) {
        let k = -1, dm = Infinity;
        for (let q = 0; q < nodos.length; q++) if (!hecho[q] && dist[q] < dm) { dm = dist[q]; k = q; }
        if (k < 0) break;
        hecho[k] = 1;
        for (let t = 0; t < tramos.length; t++) {
            const T = tramos[t];
            const otro = T.a === k ? T.b : T.b === k ? T.a : -1;
            if (otro < 0) continue;
            if (dist[k] + largos[t] < dist[otro]) { dist[otro] = dist[k] + largos[t]; de[otro] = [t, k]; }
        }
    }
    return { dist, de };
}

/**
 * Las rutas de las caravanas: de la ciudad a cada pueblo/muelle, y de cada
 * pueblo al pueblo mas cercano por la red (sin repetir pares).
 */
function hazRutas(planeta, nodos, tramos, R) {
    const destinos = nodos.map((n, k) => k).filter((k) => ['ciudad', 'pueblo', 'muelle'].includes(nodos[k].tipo));
    const pares = new Set();
    const rutas = [];
    const camino = (D, k1) => {
        const lista = [];
        for (let k = k1; D.de[k]; k = D.de[k][1]) {
            const [t, prev] = D.de[k];
            lista.push([t, tramos[t].a === prev ? 1 : -1]);
        }
        return lista.reverse();
    };
    const pon = (k0, k1, D) => {
        const clave = Math.min(k0, k1) + ':' + Math.max(k0, k1);
        if (pares.has(clave) || !isFinite(D.dist[k1]) || k0 === k1) return;
        pares.add(clave);
        rutas.push({ a: k0, b: k1, tramos: camino(D, k1), largo: Math.round(D.dist[k1]) });
    };
    const ci = destinos.find((k) => nodos[k].tipo === 'ciudad');
    const Dc = ci !== undefined ? dijkstra(nodos, tramos, ci, R) : null;
    for (const k of destinos) {
        if (Dc && k !== ci) pon(ci, k, Dc);
    }
    for (const k of destinos) {
        if (nodos[k].tipo === 'ciudad') continue;
        const D = dijkstra(nodos, tramos, k, R);
        let mejor = -1;
        for (const q of destinos) {
            if (q === k || nodos[q].tipo === 'ciudad' || !isFinite(D.dist[q])) continue;
            if (mejor < 0 || D.dist[q] < D.dist[mejor]) mejor = q;
        }
        if (mejor >= 0) pon(k, mejor, D);
    }
    return rutas;
}

/**
 * Los postes de los cruces y de la salida de cada asentamiento: hacia cada
 * pista que sale, el asentamiento mas cercano por ella y a cuantos km.
 *   [{nodo, d, rotulos: [{tramo, sentido, a (nombre), km}]}]
 */
function hazCruces(nodos, tramos, R) {
    const out = [];
    for (let k = 0; k < nodos.length; k++) {
        const n = nodos[k];
        const salen = [];
        for (let t = 0; t < tramos.length; t++) if (tramos[t].a === k || tramos[t].b === k) salen.push(t);
        // Cruces siempre; asentamientos, en su salida si sale alguna pista.
        if (!salen.length || n.tipo === 'ruina') continue;
        if (n.tipo !== 'cruce' && salen.length < 1) continue;
        const D = dijkstra(nodos, tramos, k, R);
        const rotulos = [];
        for (const t of salen) {
            const T = tramos[t];
            const primero = T.a === k ? T.b : T.a;
            // El destino con nombre mas cercano que se alcanza saliendo por ese tramo.
            let mejor = -1;
            for (let q = 0; q < nodos.length; q++) {
                if (q === k || nodos[q].tipo === 'cruce' || !isFinite(D.dist[q])) continue;
                // ¿Su camino sale por `t`? Se sube por `de` hasta el primer paso.
                let x = q, sale = -1;
                while (D.de[x]) { if (D.de[x][1] === k) { sale = D.de[x][0]; break; } x = D.de[x][1]; }
                if (sale !== t) continue;
                if (mejor < 0 || D.dist[q] < D.dist[mejor]) mejor = q;
            }
            if (mejor < 0) continue;
            rotulos.push({ tramo: t, sentido: T.a === k ? 1 : -1, a: nodos[mejor].nombre, km: Math.round(D.dist[mejor] / 100) / 10, primero });
        }
        if (!rotulos.length) continue;
        // El poste de un asentamiento se pone en el arranque de su primera pista.
        const t0 = tramos[rotulos[0].tramo];
        const d = n.tipo === 'cruce' ? n.d : (t0.a === k ? t0.pts[0] : t0.pts[t0.pts.length - 1]);
        out.push({ nodo: k, d, rotulos });
    }
    return out;
}

/** Los puntos de una ruta (direcciones), juntando sus tramos. Igual en el cliente. */
function puntosRuta(red, ruta) {
    const out = [];
    for (const [t, s] of ruta.tramos) {
        const pts = red.tramos[t].pts;
        const lista = s > 0 ? pts : pts.slice().reverse();
        for (let i = out.length ? 1 : 0; i < lista.length; i++) out.push(lista[i]);
    }
    return out;
}

/** La distancia (m) de `d` a la pista mas cercana de la red, y cual. */
function distancia(red, d, R) {
    let dm = Infinity, tm = -1;
    for (let t = 0; t < red.tramos.length; t++) {
        const pts = red.tramos[t].pts;
        for (let i = 1; i < pts.length; i++) {
            const a = pts[i - 1], b = pts[i];
            // Proyeccion sobre la cuerda a-b (de sobra a esta escala).
            const ab = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
            const l2 = dot(ab, ab);
            const t0 = l2 > 0 ? Math.max(0, Math.min(1, ((d[0] - a[0]) * ab[0] + (d[1] - a[1]) * ab[1] + (d[2] - a[2]) * ab[2]) / l2)) : 0;
            const q = [a[0] + ab[0] * t0 - d[0], a[1] + ab[1] * t0 - d[1], a[2] + ab[2] * t0 - d[2]];
            const m = Math.hypot(q[0], q[1], q[2]) * R;
            if (m < dm) { dm = m; tm = t; }
        }
    }
    return { m: dm, tramo: tm };
}

/** Lo que viaja al cliente (s_caminos). */
function paraCliente(red) {
    return {
        version: red.version,
        nodos: red.nodos.map((n) => {
            const o = { id: n.id, nombre: n.nombre, tipo: n.tipo, d: n.d.map(r6), radio: n.radio };
            if (n.puesto) o.puesto = n.puesto;
            if (n.orilla) { o.orilla = n.orilla.map(r6); o.mar = n.mar.map(r6); }
            return o;
        }),
        tramos: red.tramos.map((t) => ({ a: t.a, b: t.b, pts: t.pts, firme: t.firme, medio: t.medio, agua: t.agua, postes: !!t.postes })),
        rutas: red.rutas.map((r) => ({ a: r.a, b: r.b, tramos: r.tramos })),
        cruces: red.cruces.map((c) => ({ nodo: c.nodo, d: c.d.map(r6), rotulos: c.rotulos.map((q) => ({ tramo: q.tramo, sentido: q.sentido, a: q.a, km: q.km })) })),
        aereas: red.aereas,
    };
}

module.exports = {
    genera, paraCliente, puntosRuta, distancia, largoDe, traza, relieve, nodosDe,
    VERSION, PENDIENTE_MAX, PASO_SALIDA, ANCHO,
};
