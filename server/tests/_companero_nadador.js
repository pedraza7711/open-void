/**
 * UN COMPAÑERO QUE NADA, PARA VER LA POSE DE NADO DE OTRO JUGADOR
 *
 * Lo lanza carga_cliente_real.js con MAR=1 NADADOR=1 (y LUZ=1: con la linterna). Entra como otro piloto
 * con la nave posada en el agua (amarizada) en la direccion `dir` del planeta del inicio
 * Prime I, desembarca y manda poses (c_foot_pose) con `nado`:
 *   0-15 s  a flote, quieto (Flotar)
 *   15-30 s nadando en circulo a flor de agua (Nadar)
 *   30 s-   buceando en circulo, 3 m mas abajo y mirando algo hacia abajo
 *
 *     node _companero_nadador.js <url> <nombre> <dx,dy,dz>
 */
const WebSocket = require('ws');
const T = require('../planet_terrain.js');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const url = process.argv[2];
const nombre = process.argv[3] || 'Nadador';
const dir = process.argv[4].split(',').map(Number);
const C = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z];
const R = MUNDO.PRINCIPAL.radius;
const MAR = 0.30;
const rs = R + 18 + MAR * R * 0.045;

const l = Math.hypot(...dir);
const u = dir.map((x) => x / l);
// Base tangente: e1, e2 perpendiculares a u.
const ref = Math.abs(u[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
const cruz = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const nrm = (a) => { const k = Math.hypot(...a); return a.map((x) => x / k); };
const e1 = nrm(cruz(ref, u));
const e2 = cruz(u, e1);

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
        // Que la nave se pose sola en el agua y despues, abajo.
        setTimeout(() => {
            const p = pos(0, 0, 0);
            manda({ type: 'c_disembark', x: p[0], y: p[1], z: p[2], headingX: e1[0], headingY: e1[1], headingZ: e1[2],
                upX: u[0], upY: u[1], upZ: u[2] });
            aPie = true;
            t0 = Date.now();
        }, 9000);
    }
});

// Punto a `a` m por e1, `b` m por e2 del centro, y `h` m sobre la lamina.
function pos(a, b, h) {
    const d = nrm([u[0] * rs + e1[0] * a + e2[0] * b, u[1] * rs + e1[1] * a + e2[1] * b, u[2] * rs + e1[2] * a + e2[2] * b]);
    const r = rs + h;
    return [C[0] + d[0] * r, C[1] + d[1] * r, C[2] + d[2] * r];
}

setInterval(() => {
    if (!aPie) return;
    const s = (Date.now() - t0) / 1000;
    // A 25 m de su nave, para que no la tape.
    let a = 25;
    let b = 0;
    let h = -1.5;
    let mira = e1;
    let nado = 1;
    let cab = 0;
    if (s > 15) {
        const w = 0.35;              // ~2 m/s en un circulo de 6 m
        const ang = (s - 15) * w;
        a = 25 + Math.cos(ang) * 6;
        b = Math.sin(ang) * 6;
        const t = [-Math.sin(ang), Math.cos(ang)];
        mira = nrm([e1[0] * t[0] + e2[0] * t[1], e1[1] * t[0] + e2[1] * t[1], e1[2] * t[0] + e2[2] * t[1]]);
        if (s > 30) {
            h = -4.5;
            nado = 2;
            cab = -0.35;
        }
    }
    const p = pos(a, b, h);
    manda({ type: 'c_foot_pose', x: p[0], y: p[1], z: p[2], headingX: mira[0], headingY: mira[1], headingZ: mira[2],
        upX: u[0], upY: u[1], upZ: u[2], nado, cab, bu: nado === 2 ? 3 : 0,
        // LUZ=1: con la linterna encendida (linterna_remota.gd).
        luz: process.env.LUZ ? 1 : undefined });
}, 100);
