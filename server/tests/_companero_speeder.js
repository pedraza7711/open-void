/**
 * UN COMPAÑERO EN SPEEDER, PARA VER EL SPEEDER DE OTRO JUGADOR
 *
 * Lo lanza carga_cliente_real.js con DESIERTO=1 JINETE=1. Entra como otro
 * piloto con la nave en tierra firme del planeta del inicio, desembarca y manda el
 * estado de su speeder (c_speeder) como lo haria GarajeSpeeder.gd:
 *   0-8 s   aparcado en sus patines, sin nadie (m=0)
 *   8 s-    montado, dando vueltas a 15 m/s en un circulo de 20 m
 * Junto a la pose a pie en el sitio del speeder, como el cliente de verdad.
 *
 *     node _companero_speeder.js <url> <nombre> <cx,cy,cz direccion del centro del circulo>
 */
const WebSocket = require('ws');
const T = require('../planet_terrain.js');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const url = process.argv[2];
const nombre = process.argv[3] || 'Jinete';
const dir = process.argv[4].split(',').map(Number);
const C = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z];

const nrm = (a) => { const k = Math.hypot(...a); return a.map((x) => x / k); };
const cruz = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const u = nrm(dir);
const ref = Math.abs(u[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
const e1 = nrm(cruz(ref, u));
const e2 = cruz(u, e1);

// Punto a `a` m por e1 y `b` m por e2 del centro, `h` m sobre el suelo.
function punto(a, b, h) {
    const d = nrm([u[0] * MUNDO.PRINCIPAL.radius + e1[0] * a + e2[0] * b, u[1] * MUNDO.PRINCIPAL.radius + e1[1] * a + e2[1] * b, u[2] * MUNDO.PRINCIPAL.radius + e1[2] * a + e2[2] * b]);
    const r = T.planetSurfaceRadius(d[0], d[1], d[2], MUNDO.PRINCIPAL.radius, MUNDO.PRINCIPAL.terrainSeed, MUNDO.PRINCIPAL.seaLevel) + h;
    return { p: [C[0] + d[0] * r, C[1] + d[1] * r, C[2] + d[2] * r], up: d };
}

const ws = new WebSocket(url);
const manda = (m) => { if (ws.readyState === 1) ws.send(JSON.stringify(m)); };
let aPie = false;
let t0 = 0;

ws.on('open', () => manda({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' }));
ws.on('message', (b) => {
    let m;
    try { m = JSON.parse(b.toString()); } catch (e) { return; }
    if (m.type === 's_init') {
        manda({ type: 'c_atuendo', atuendo: 'Pirata_Espacial' });
        setTimeout(() => {
            const q = punto(20, 0, 0.1);
            manda({ type: 'c_disembark', x: q.p[0], y: q.p[1], z: q.p[2], headingX: e1[0], headingY: e1[1], headingZ: e1[2],
                upX: q.up[0], upY: q.up[1], upZ: q.up[2] });
            aPie = true;
            t0 = Date.now();
        }, 9000);
    }
});

const R = 20;
const W = 15 / R;
setInterval(() => {
    if (!aPie) return;
    const s = (Date.now() - t0) / 1000;
    const montado = s > 8;
    const ang = montado ? (s - 8) * W : 0;
    const a = Math.cos(ang) * R;
    const b = Math.sin(ang) * R;
    const q = punto(a, b, montado ? 0.45 : 0.0);
    // Tangente al circulo (sentido antihorario visto desde arriba: gira a la izquierda).
    const t = [-Math.sin(ang), Math.cos(ang)];
    let f = [e1[0] * t[0] + e2[0] * t[1], e1[1] * t[0] + e2[1] * t[1], e1[2] * t[0] + e2[2] * t[1]];
    const k = f[0] * q.up[0] + f[1] * q.up[1] + f[2] * q.up[2];
    f = nrm([f[0] - q.up[0] * k, f[1] - q.up[1] * k, f[2] - q.up[2] * k]);
    manda({ type: 'c_speeder', fuera: true, x: q.p[0], y: q.p[1], z: q.p[2], fx: f[0], fy: f[1], fz: f[2],
        ux: q.up[0], uy: q.up[1], uz: q.up[2], m: montado ? 1 : 0, v: montado ? 15 : 0, g: montado ? 0.6 : 0,
        f: 0, a: montado ? -0.11 : 0, c: 0, p: montado ? 0 : 1 });
    if (montado) {
        manda({ type: 'c_foot_pose', x: q.p[0] + q.up[0] * 0.9, y: q.p[1] + q.up[1] * 0.9, z: q.p[2] + q.up[2] * 0.9,
            headingX: f[0], headingY: f[1], headingZ: f[2], upX: q.up[0], upY: q.up[1], upZ: q.up[2] });
    }
}, 100);
