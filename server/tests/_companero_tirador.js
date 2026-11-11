/**
 * UN COMPAÑERO QUE DISPARA JUNTO A UNA BASE, PARA VER EL ARMA DE OTRO JUGADOR
 *
 * Lo lanza carga_cliente_real.js con BASE=1 TIRADOR=1. Entra como otro
 * piloto con la nave posada junto a la base del desierto, desembarca a
 * (X, Z) del marco local de la base y se queda de pie mirando al centro, con
 * la pistola del kit en la mano (c_foot_pose con `arma`), apuntando algo
 * hacia arriba (`cab`), y dispara (c_mano_dispara) cada 1,5 s.
 *
 *     node _companero_tirador.js <url> <nombre> <base en JSON> <x,z>
 */
const WebSocket = require('ws');
const T = require('../planet_terrain.js');
const Puestos = require('../puestos.js');

const url = process.argv[2];
const nombre = process.argv[3] || 'Tirador';
const base = JSON.parse(process.argv[4]);
const [lx, lz] = process.argv[5].split(',').map(Number);
// Kaisu (planet_jita_2), como en carga_cliente_real.js.
const C = [-30000, -6800, -20000];
const CAB = 0.12;

// Los pies en el suelo, en el marco local de la base y en el del sistema.
const q = Puestos.aPlaneta(base, lx, 0, lz);
const l = Math.hypot(q.x, q.y, q.z);
const u = [q.x / l, q.y / l, q.z / l];
const r = T.planetSurfaceRadius(u[0], u[1], u[2], 7000, 1005.4, 0.0) + 0.05;
const pies = [C[0] + u[0] * r, C[1] + u[1] * r, C[2] + u[2] * r];
const yLocal = Puestos.aLocal(base, u[0] * r, u[1] * r, u[2] * r).y;
// Mirando al centro de la base: en el marco local, (-lx, -lz).
const dl = Math.hypot(lx, lz);
const mx = -lx / dl, mz = -lz / dl;
const mira = [0, 1, 2].map((i) => base.ex[i] * mx + base.ez[i] * mz);

const ws = new WebSocket(url);
const manda = (m) => { if (ws.readyState === 1) ws.send(JSON.stringify(m)); };
let aPie = false;
let tiros = 0;

ws.on('error', (e) => console.log('  [tirador] error ' + e.message));
ws.on('open', () => manda({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' }));
ws.on('message', (b) => {
    let m;
    try { m = JSON.parse(b.toString()); } catch (e) { return; }
    if (m.type === 's_init') {
        console.log('  [tirador] dentro, se baja en 9 s');
        manda({ type: 'c_atuendo', atuendo: 'Pirata_Espacial' });
        setTimeout(() => {
            manda({ type: 'c_disembark', x: pies[0], y: pies[1], z: pies[2], headingX: mira[0], headingY: mira[1], headingZ: mira[2],
                upX: u[0], upY: u[1], upZ: u[2] });
            aPie = true;
            console.log('  [tirador] a pie');
        }, 9000);
    }
});

setInterval(() => {
    if (!aPie) return;
    manda({ type: 'c_foot_pose', x: pies[0], y: pies[1], z: pies[2], headingX: mira[0], headingY: mira[1], headingZ: mira[2],
        upX: u[0], upY: u[1], upZ: u[2], arma: 'Pistola', cab: CAB });
}, 100);

// Dispara hacia donde mira (en el marco de la base), y recarga a menudo.
setInterval(() => {
    if (!aPie) return;
    const d = { x: mx * Math.cos(CAB), y: Math.sin(CAB), z: mz * Math.cos(CAB) };
    manda({ type: 'c_mano_dispara', ox: lx, oy: yLocal + 1.6, oz: lz, dx: d.x, dy: d.y, dz: d.z, apunta: true });
    if (++tiros % 6 === 0) manda({ type: 'c_mano_recarga' });
}, 1500);
