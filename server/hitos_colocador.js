/**
 * EL COLOCADOR DE PIEZAS DE LOS HITOS (23/10/2026)
 *
 * La misma cuenta que server/ruinas.js (pon, ponCerca, enAnillo), sacada aparte para los miles de
 * hitos pequeños de cada planeta (hitos.js): cada pieza se posa en la cota mas baja de su huella (las
 * grandes llevan raiz enterrada), sin pisar a otra y sin ladera de mas bajo las grandes. El marco es el
 * de las ruinas: n arriba, ex y ez tangentes (Basis(ex, n, ez) en Godot), origen en el suelo del centro.
 *
 *   const C = colocador(planeta, marco, kit, azar, radioMax)
 *   C.pon('hn_capsula_a', x, z, a, s)  ->  pieza o null
 *   C.plano(tipo)                      ->  { tipo, radio, piezas: [{ n, x, y, z, a, s? }] }
 *
 * `kit` es { huellas: {nombre: [ancho, fondo]}, suelo: Set de piezas que se pisan con las demas }.
 */
'use strict';

const Terrain = require('./planet_terrain');

const HUNDE = 0.15;
const MAX_DESNIVEL = 5.0;

const norm = (v) => { const l = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0] / l, v[1] / l, v[2] / l]; };
const cruz = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const punto = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];

/** El marco local en la direccion `d`: n arriba, ex y ez tangentes, con ex x n = ez. */
function marco(d) {
    const n = norm(d);
    const aux = Math.abs(n[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    const ex = norm(cruz(aux, n));
    const ez = norm(cruz(ex, n));
    return { n, ex, ez };
}

/** (x, z) girado `a` (la cuenta de transform_pieza del cliente). */
function gira(x, z, a) {
    const c = Math.cos(a), s = Math.sin(a);
    return [x * c - z * s, x * s + z * c];
}
const aLo = (dx, dz) => Math.atan2(-dx, dz);
const aFrente = (dx, dz) => Math.atan2(dx, -dz);

function colocador(planeta, m, kit, az, radioMax) {
    const R = planeta.radius || 7000;
    const semilla = planeta.terrainSeed || 0;
    const mar = planeta.seaLevel || 0;
    const { n, ex, ez } = m;
    const r0 = Terrain.planetSurfaceRadius(n[0], n[1], n[2], R, semilla, mar);
    const O = [n[0] * r0, n[1] * r0, n[2] * r0];
    const suelo = (x, z) => {
        const d = norm([O[0] + ex[0] * x + ez[0] * z, O[1] + ex[1] * x + ez[1] * z, O[2] + ex[2] * x + ez[2] * z]);
        const r = Terrain.planetSurfaceRadius(d[0], d[1], d[2], R, semilla, mar);
        return punto([d[0] * r - O[0], d[1] * r - O[1], d[2] * r - O[2]], n);
    };
    const huella = (nom) => kit.huellas[nom] || null;
    const piezas = [];
    const ocupa = [];
    const entre = (a, b) => a + (b - a) * az();

    const pon = (nom, x, z, a, s = 1.0, holgura = 0.8) => {
        const hu = huella(nom);
        if (!hu) return null;
        const [w, d] = hu;
        const rr = Math.hypot(w, d) * 0.5 * s;
        if (Math.hypot(x, z) + rr * 0.5 > radioMax) return null;
        const suelta = kit.suelo.has(nom);
        const f = (o) => (o.r > 4 && rr > 4 ? 0.88 : 0.72);
        if (!suelta && ocupa.some((o) => Math.hypot(o.x - x, o.z - z) < (o.r + rr) * f(o) + holgura)) return null;
        let lo = Infinity, hi = -Infinity, suma = 0;
        for (const [u, v] of [[0, 0], [-w / 2, -d / 2], [w / 2, -d / 2], [w / 2, d / 2], [-w / 2, d / 2], [0, -d / 2], [0, d / 2], [-w / 2, 0], [w / 2, 0]]) {
            const [gx, gz] = gira(u * s * 0.9, v * s * 0.9, a);
            const h = suelo(x + gx, z + gz);
            lo = Math.min(lo, h);
            hi = Math.max(hi, h);
            suma += h;
        }
        if (!suelta && rr > 3 && hi - lo > MAX_DESNIVEL * Math.max(1, rr / 8)) return null;
        const y = suelta ? suma / 9 - 0.08 : lo - HUNDE;
        const p = { n: nom, x: +x.toFixed(2), y: +y.toFixed(2), z: +z.toFixed(2), a: +a.toFixed(3) };
        if (Math.abs(s - 1) > 0.005) p.s = +s.toFixed(3);
        piezas.push(p);
        if (!suelta) ocupa.push({ x, z, r: rr });
        return p;
    };
    const ponCerca = (nom, x, z, disp, a = null, s = null, intentos = 12) => {
        for (let i = 0; i < intentos; i++) {
            const ang = az() * Math.PI * 2;
            const dd = i === 0 ? 0 : disp * Math.sqrt(az());
            const p = pon(nom, x + Math.cos(ang) * dd, z + Math.sin(ang) * dd, a === null ? az() * Math.PI * 2 : a,
                s === null ? entre(0.9, 1.1) : s);
            if (p) return p;
        }
        return null;
    };
    const enAnillo = (nom, r0a, r1a, a = null, s = null) => {
        for (let i = 0; i < 14; i++) {
            const ang = az() * Math.PI * 2;
            const r = entre(r0a, r1a);
            const p = pon(nom, Math.cos(ang) * r, Math.sin(ang) * r, a === null ? az() * Math.PI * 2 : a, s === null ? entre(0.9, 1.1) : s);
            if (p) return p;
        }
        return null;
    };
    const plano = (tipo) => {
        let radio = 0;
        for (const p of piezas) radio = Math.max(radio, Math.hypot(p.x, p.z) + Math.hypot(...(huella(p.n) || [2, 2])) * 0.5 * (p.s || 1));
        return { tipo, radio: Math.round(radio), piezas };
    };
    return { pon, ponCerca, enAnillo, plano, suelo, piezas, r0, entre, uno: (l) => l[Math.floor(az() * l.length) % l.length], tal: (p) => az() < p };
}

module.exports = { colocador, marco, gira, aLo, aFrente, norm };
