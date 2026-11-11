/**
 * CAMINOS DENTRO DE LA NAVE (fase 3 de pasajeros, docs/pasajeros_fase3.md)
 *
 * Por donde anda un viajero desde el umbral de la rampa hasta el hueco de delante de su asiento.
 * Una REJILLA de PASO m sobre el suelo de las salas del interior (bodegas.json), en las
 * coordenadas del interior de deco_nave.js (origen en el umbral, +x hacia dentro, z a los lados).
 * Es obstaculo, con un margen de HOMBRO para el cuerpo:
 *   - lo que queda fuera de las salas (las paredes);
 *   - las piezas de decoracion que llegan al suelo (no un cuadro colgado ni una lampara de techo);
 *     los asientos tambien (su hueco de delante, no: es a donde se va);
 *   - las cajas de la bodega (sus plantas), la refineria de a bordo y el speeder si esta guardado.
 *
 *   alcanzables(ship, opciones) -> Set de plazas con camino (relleno desde el umbral: barato, para
 *                                  validar al colocar un mueble o estibar una caja)
 *   caminoA(ship, plaza, opciones) -> [[x, z], ...] del umbral al hueco de la plaza, suavizado
 *                                  (A* con 8 vecinos y atajos en linea recta), o null
 *
 * Modulo puro: no sabe de sockets ni de disco.
 */

const Deco = require('./decoracion');
const Bodegas = require('./bodegas');

const PASO = 0.25;
const HOMBRO = 0.28;
// Lo que se pisa: por debajo de esta altura una pieza estorba al andar (un cuadro a 1,6 m no).
const ALTO_ESTORBA = 1.5;
// De donde sale todo el mundo: justo dentro del umbral, en el centro.
const SALIDA = [0.6, 0.0];
// Donde se pone de pie, delante de la cadera de la plaza (m): los tobillos del sentado.
const FRENTE_DE_PIE = 0.42;

let DecoNave = null;
const _dn = () => (DecoNave = DecoNave || require('./deco_nave'));

/** La rejilla del suelo de `ship`: { x0, z0, nx, nz, libre: Uint8Array } o null. */
function rejilla(ship, opciones = {}) {
    const salas = Bodegas.salas(ship);
    if (!salas || !salas.length) return null;
    let x0 = Infinity, x1 = -Infinity, z0 = Infinity, z1 = -Infinity;
    for (const [a, b, c, d] of salas) { x0 = Math.min(x0, a); x1 = Math.max(x1, b); z0 = Math.min(z0, c); z1 = Math.max(z1, d); }
    const nx = Math.ceil((x1 - x0) / PASO);
    const nz = Math.ceil((z1 - z0) / PASO);
    const libre = new Uint8Array(nx * nz);
    const cx = (i) => x0 + (i + 0.5) * PASO;
    const cz = (k) => z0 + (k + 0.5) * PASO;
    // Dentro de alguna sala, con el margen del cuerpo a las paredes.
    for (let i = 0; i < nx; i++) {
        for (let k = 0; k < nz; k++) {
            const x = cx(i), z = cz(k);
            if (salas.some(([a, b, c, d]) => x >= a + HOMBRO && x <= b - HOMBRO && z >= c + HOMBRO && z <= d - HOMBRO)) libre[i * nz + k] = 1;
        }
    }
    const tapa = (r) => {
        const i0 = Math.max(0, Math.floor((r.minX - HOMBRO - x0) / PASO));
        const i1 = Math.min(nx - 1, Math.floor((r.maxX + HOMBRO - x0) / PASO));
        const k0 = Math.max(0, Math.floor((r.minZ - HOMBRO - z0) / PASO));
        const k1 = Math.min(nz - 1, Math.floor((r.maxZ + HOMBRO - z0) / PASO));
        for (let i = i0; i <= i1; i++) {
            for (let k = k0; k <= k1; k++) {
                // el centro de la celda, dentro de la planta engordada
                const x = cx(i), z = cz(k);
                if (x > r.minX - HOMBRO && x < r.maxX + HOMBRO && z > r.minZ - HOMBRO && z < r.maxZ + HOMBRO) libre[i * nz + k] = 0;
            }
        }
    };
    // Las piezas de decoracion que estorban (las del suelo; `opciones.piezas` sustituye a las puestas)
    for (const o of opciones.piezas || (Array.isArray(ship.decoNave) ? ship.decoNave : [])) {
        const e = Deco.deCatalogo(o.tipo);
        if (!e) continue;
        const c = _dn().caja(e, o.x, o.y, o.z, o.giro);
        if (c.minY < ALTO_ESTORBA) tapa(c);
    }
    for (const k of opciones.cajas || []) tapa(k);
    const ref = (Bodegas.cargaDe(ship) || {}).refineria;
    if (ref) for (const [a, b, c, d] of [ref.maquina, ref.bandeja]) tapa({ minX: a, maxX: b, minZ: c, maxZ: d });
    // El speeder, si esta guardado en la bodega (fuera, `ship.speeder` lleva su sitio)
    const sp = (Bodegas.cargaDe(ship) || {}).speeder;
    if (sp && !ship.speeder) { const [a, b, c, d] = sp.planta; tapa({ minX: a, maxX: b, minZ: c, maxZ: d }); }
    return { x0, z0, nx, nz, libre };
}

function _celda(r, x, z) {
    const i = Math.floor((x - r.x0) / PASO);
    const k = Math.floor((z - r.z0) / PASO);
    if (i < 0 || k < 0 || i >= r.nx || k >= r.nz) return -1;
    return i * r.nz + k;
}

/** La celda libre mas cercana a (x, z) (hasta ~0,75 m), o -1. */
function _cercana(r, x, z) {
    const c = _celda(r, x, z);
    if (c >= 0 && r.libre[c]) return c;
    let mejor = -1, md = Infinity;
    for (let di = -3; di <= 3; di++) {
        for (let dk = -3; dk <= 3; dk++) {
            const cc = _celda(r, x + di * PASO, z + dk * PASO);
            if (cc < 0 || !r.libre[cc]) continue;
            const d = di * di + dk * dk;
            if (d < md) { md = d; mejor = cc; }
        }
    }
    return mejor;
}

/** El punto del hueco de delante de una plaza (a donde se llega andando) y el de la plaza. */
function destinoDe(ship, plaza) {
    // De pie donde quedan sus pies sentado (ViajeroSentado.TOBILLO): al sentarse solo baja y echa la
    // cadera atras, sin arrastrar los pies. Delante de la cadera (frente -z de la pieza, girado).
    const d = FRENTE_DE_PIE;
    const s = Math.sin(plaza.giro), c = Math.cos(plaza.giro);
    return { x: plaza.x - s * d, z: plaza.z - c * d };
}

/** Las plazas de la nave a las que se llega desde el umbral (por id). */
function alcanzables(ship, opciones = {}) {
    const r = rejilla(ship, opciones);
    const plazas = opciones.plazas || _dn().plazasDe(opciones.piezas ? Object.assign({}, ship, { decoNave: opciones.piezas }) : ship);
    const out = new Set();
    if (!r) return out;
    const ini = _cercana(r, SALIDA[0], SALIDA[1]);
    if (ini < 0) return out;
    const visto = new Uint8Array(r.libre.length);
    const cola = [ini];
    visto[ini] = 1;
    while (cola.length) {
        const c = cola.pop();
        const i = Math.floor(c / r.nz), k = c % r.nz;
        for (const [di, dk] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
            const ii = i + di, kk = k + dk;
            if (ii < 0 || kk < 0 || ii >= r.nx || kk >= r.nz) continue;
            const n = ii * r.nz + kk;
            if (!visto[n] && r.libre[n]) { visto[n] = 1; cola.push(n); }
        }
    }
    for (const p of plazas) {
        const d = destinoDe(Object.assign({}, ship, opciones.piezas ? { decoNave: opciones.piezas } : {}), p);
        const c = _cercana(r, d.x, d.z);
        if (c >= 0 && visto[c]) out.add(p.id);
    }
    return out;
}

/** ¿Linea recta libre entre dos puntos? (muestreo a medio paso) */
function _recta(r, a, b) {
    const L = Math.hypot(b[0] - a[0], b[1] - a[1]);
    const n = Math.max(1, Math.ceil(L / (PASO * 0.5)));
    for (let j = 0; j <= n; j++) {
        const c = _celda(r, a[0] + (b[0] - a[0]) * j / n, a[1] + (b[1] - a[1]) * j / n);
        if (c < 0 || !r.libre[c]) return false;
    }
    return true;
}

/** El camino del umbral al hueco de `plaza`: [[x, z], ...] suavizado, o null. */
function caminoA(ship, plaza, opciones = {}) {
    const r = opciones.rejilla || rejilla(ship, opciones);
    if (!r) return null;
    const ini = _cercana(r, SALIDA[0], SALIDA[1]);
    const d = destinoDe(ship, plaza);
    const fin = _cercana(r, d.x, d.z);
    if (ini < 0 || fin < 0) return null;
    // A* con 8 vecinos (sin cortar esquinas)
    const N = r.libre.length;
    const g = new Float32Array(N).fill(Infinity);
    const de = new Int32Array(N).fill(-1);
    const cerrado = new Uint8Array(N);
    const fi = Math.floor(fin / r.nz), fk = fin % r.nz;
    const h = (c) => { const i = Math.floor(c / r.nz), k = c % r.nz; const a = Math.abs(i - fi), b = Math.abs(k - fk); return Math.max(a, b) + 0.414 * Math.min(a, b); };
    const abiertos = [ini];
    g[ini] = 0;
    while (abiertos.length) {
        let bi = 0;
        for (let j = 1; j < abiertos.length; j++) if (g[abiertos[j]] + h(abiertos[j]) < g[abiertos[bi]] + h(abiertos[bi])) bi = j;
        const c = abiertos[bi];
        abiertos[bi] = abiertos[abiertos.length - 1];
        abiertos.pop();
        if (c === fin) break;
        if (cerrado[c]) continue;
        cerrado[c] = 1;
        const i = Math.floor(c / r.nz), k = c % r.nz;
        for (let di = -1; di <= 1; di++) {
            for (let dk = -1; dk <= 1; dk++) {
                if (!di && !dk) continue;
                const ii = i + di, kk = k + dk;
                if (ii < 0 || kk < 0 || ii >= r.nx || kk >= r.nz) continue;
                const n = ii * r.nz + kk;
                if (!r.libre[n] || cerrado[n]) continue;
                if (di && dk && (!r.libre[i * r.nz + kk] || !r.libre[ii * r.nz + k])) continue;
                const ng = g[c] + (di && dk ? 1.414 : 1);
                if (ng < g[n]) { g[n] = ng; de[n] = c; abiertos.push(n); }
            }
        }
    }
    if (de[fin] < 0 && fin !== ini) return null;
    const celdas = [];
    for (let c = fin; c >= 0; c = de[c]) { celdas.push(c); if (c === ini) break; }
    celdas.reverse();
    const pt = (c) => [r.x0 + (Math.floor(c / r.nz) + 0.5) * PASO, r.z0 + (c % r.nz + 0.5) * PASO];
    const crudo = [SALIDA.slice(), ...celdas.map(pt), [d.x, d.z]];
    // Atajos: de cada punto, al mas lejano que se ve en linea recta
    const out = [crudo[0]];
    let j = 0;
    while (j < crudo.length - 1) {
        let k = crudo.length - 1;
        while (k > j + 1 && !_recta(r, crudo[j], crudo[k])) k--;
        out.push(crudo[k]);
        j = k;
    }
    return out.map(([x, z]) => [Math.round(x * 100) / 100, Math.round(z * 100) / 100]);
}

/** Largo de un camino [[x, z], ...] (m). */
function largo(c) {
    let s = 0;
    for (let j = 1; j < (c || []).length; j++) s += Math.hypot(c[j][0] - c[j - 1][0], c[j][1] - c[j - 1][1]);
    return s;
}

module.exports = { PASO, HOMBRO, SALIDA, FRENTE_DE_PIE, rejilla, alcanzables, caminoA, destinoDe, largo };
