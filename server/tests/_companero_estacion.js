/**
 * UN COMPAÑERO PARA LOS BANCOS DE ESTACIONES
 *
 * Lo lanza carga_cliente_real.js con ESTACION=1 COMPANERO=1, en su propio
 * proceso (el banco espera al cliente con spawnSync y no podria moverlo).
 * Entra como otro piloto en la estacion ev_banco_estacion vestido de pirata.
 *
 *   - Normal: camina de un lado a otro delante de la esclusa.
 *   - Con DISPARA=1 (y el servidor con NAVES_TEST_PVP=1): se planta delante
 *     de la esclusa y dispara al otro piloto hasta tumbarlo UNA vez; luego
 *     se queda quieto, para que el otro pueda volver a por su mochila.
 *
 *     node _companero_estacion.js <url> <nombre>
 */
const WebSocket = require('ws');

const url = process.argv[2];
const nombre = process.argv[3] || 'Companero';
const dispara = process.env.DISPARA === '1';
const ws = new WebSocket(url);
let dentro = null;
let yo = '';
let blanco = null;
let yaTumbo = false;
let lleva = 0;
// Cuando aparecio el otro: se le dan unos segundos antes de empezar a tirar.
let desde = 0;
const TREGUA_MS = 7000;
let t = 0;

const manda = (m) => { if (ws.readyState === 1) ws.send(JSON.stringify(m)); };

ws.on('open', () => manda({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' }));
ws.on('message', (b) => {
    let m;
    try { m = JSON.parse(b.toString()); } catch (e) { return; }
    if (m.type === 's_init') {
        yo = m.playerId;
        manda({ type: 'c_atuendo', atuendo: 'Pirata_Espacial' });
        setTimeout(() => manda({ type: 'c_estacion_entra', evId: 'ev_banco_estacion' }), 500);
    }
    if (m.type === 's_estacion') {
        dentro = m.desc.entrada;
        if (dispara) manda({ type: 'c_mano_recarga' });
    }
    if (m.type === 's_mano_estado') {
        lleva = m.cargador;
        if (dispara && lleva === 0 && m.recargando === 0 && !yaTumbo) manda({ type: 'c_mano_recarga' });
    }
    if (m.type === 's_estacion_estado') {
        const otro = m.jugadores.find((j) => j.id !== yo);
        // El que estaba y ya no esta: se fue (o cayo). No se le vuelve a tirar.
        if (!otro && blanco) yaTumbo = true;
        if (otro && !blanco) desde = Date.now();
        blanco = otro || null;
    }
});

setInterval(() => {
    if (!dentro) return;
    t += 0.1;
    if (dispara) {
        const x = 0;
        const z = dentro.pz + 5.0;
        const mira = blanco ? { x: blanco.x - x, z: blanco.z - z } : { x: 0, z: -1 };
        manda({ type: 'c_foot_pose', x, y: 0, z, headingX: mira.x, headingY: 0, headingZ: mira.z, upX: 0, upY: 1, upZ: 0 });
        // Cada medio segundo, al pecho del otro.
        if (blanco && !yaTumbo && lleva > 0 && Date.now() - desde > TREGUA_MS && Math.round(t * 10) % 5 === 0) {
            const o = { x, y: 1.6, z };
            manda({ type: 'c_mano_dispara', ox: o.x, oy: o.y, oz: o.z,
                dx: blanco.x - o.x, dy: (blanco.y + 1.1) - o.y, dz: blanco.z - o.z });
        }
        return;
    }
    // Ida y vuelta de lado a lado, a 3 m de la esclusa, mirando hacia donde va.
    const x = Math.sin(t * 0.6) * 2.2;
    const vx = Math.cos(t * 0.6);
    manda({ type: 'c_foot_pose', x, y: 0, z: dentro.pz + 3.0, headingX: vx, headingY: 0, headingZ: 0.15, upX: 0, upY: 1, upZ: 0 });
}, 100);
