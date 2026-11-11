/**
 * COMPAÑEROS PARA PROBAR EL VUELO EN FORMACION
 *
 * Los lanza carga_cliente_real.js con FORMACION=1, cada uno en su proceso:
 *
 *   - guia: "Escolta" vuela un circuito sin fin, con el limitador a 60 m/s
 *     para que se la pueda alcanzar: recta, viraje alabeando, recta, subida,
 *     recta, viraje al otro lado. Para ponerte en formacion con ella.
 *   - ala: "Ala" pide formacion con PilotoCarga (y la vuelve a pedir si se
 *     rompe y el piloto esta en vuelo). Para ver como te imita.
 *
 *     node _companero_formacion.js <url> <nombre> <guia|ala>
 */
const WebSocket = require('ws');

const url = process.argv[2];
const nombre = process.argv[3] || 'Escolta';
const papel = process.argv[4] || 'guia';
const ws = new WebSocket(url);
const manda = (m) => { if (ws.readyState === 1) ws.send(JSON.stringify(m)); };
let yo = '';
let lider = null;
let yoNave = null;
let seq = 0;
let t0 = 0;

// El circuito de la guia: [segundos, mandos].
const CIRCUITO = [
    [8, { throttle: 1 }],
    [6, { throttle: 1, yaw: 0.35, roll: 0.35 }],
    [3, { throttle: 1, roll: -0.35 }],
    [6, { throttle: 1 }],
    [4, { throttle: 1, pitch: 0.4 }],
    [4, { throttle: 1, pitch: -0.4 }],
    [6, { throttle: 1 }],
    [6, { throttle: 1, yaw: -0.35, roll: -0.35 }],
    [3, { throttle: 1, roll: 0.35 }],
];
const VUELTA = CIRCUITO.reduce((s, c) => s + c[0], 0);

ws.on('open', () => manda({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' }));
ws.on('message', (b) => {
    let m;
    try { m = JSON.parse(b.toString()); } catch (e) { return; }
    if (m.type === 's_init') {
        yo = m.playerId;
        if (papel === 'guia') {
            setTimeout(() => {
                manda({ type: 'c_ifcs', orden: 'limitador', valor: 60 });
                t0 = Date.now();
            }, 12000);
        }
    }
    if (m.type === 's_world_state') {
        for (const n of m.ships || []) {
            if (n.name === 'PilotoCarga') lider = n;
            if (n.id === yo) yoNave = n;
        }
    }
});

if (papel === 'guia') {
    // A 30 Hz, como el cliente. Los 12 s primeros, quieta: para que te de
    // tiempo a verla antes de que arranque.
    setInterval(() => {
        let m = {};
        if (t0) {
            let t = ((Date.now() - t0) / 1000) % VUELTA;
            for (const [dur, mm] of CIRCUITO) {
                if (t < dur) { m = mm; break; }
                t -= dur;
            }
        }
        manda(Object.assign({ type: 'c_flight_input', yaw: 0, pitch: 0, roll: 0, throttle: 0, lift: 0,
            strafe: 0, boost: false, brake: false, seq: ++seq }, m));
    }, 33);
} else {
    // Pide formacion con el piloto, y la vuelve a pedir si se rompe.
    setInterval(() => {
        if (!lider || !yoNave || yoNave.formacionId) return;
        if (lider.isLanded || lider.isOnFoot) return;
        manda({ type: 'c_formacion', targetId: lider.id, distance: 50 });
    }, 3000);
}
