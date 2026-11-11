/**
 * UN COMPAÑERO QUE USA EL MISMO HANGAR DE CIUDAD
 *
 * Lo lanza carga_cliente_real.js con CIUDAD=1 HANGAR_VECINOS=<n>. Entra como otro piloto sobre el pozo de la
 * primera ciudad de Jita Prime, pide aterrizar (y espera su turno en la cola), deja que la nave se guarde, y
 * a los `pide` segundos de quedar guardada la pide en el terminal: la nave se queda esperandole en SU bahia.
 * Para client/tests/hangar_varios_real.gd.
 *
 *     node _companero_hangar.js <url> <nombre> [pide_s]
 */
const WebSocket = require('ws');

const url = process.argv[2];
const nombre = process.argv[3] || 'Vecino_Hangar';
const pideS = Number(process.argv[4] || 20);

const ws = new WebSocket(url);
const manda = (m) => { if (ws.readyState === 1) ws.send(JSON.stringify(m)); };
let yo = '';
let guardadaEn = 0;
let pedida = false;

ws.on('open', () => manda({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' }));
ws.on('message', (b) => {
    let m;
    try { m = JSON.parse(b.toString()); } catch (e) { return; }
    if (m.type === 's_init') {
        yo = m.playerId;
        setTimeout(() => manda({ type: 'c_land' }), 1500);
    }
    if (m.type === 's_world_state') {
        const n = (m.ships || []).find((s) => s.id === yo);
        if (!n) return;
        if (n.guardada && !guardadaEn) guardadaEn = Date.now();
        if (guardadaEn && !pedida && Date.now() - guardadaEn > pideS * 1000) {
            pedida = true;
            manda({ type: 'c_hangar_pedir' });
        }
    }
});
ws.on('close', () => process.exit(0));
ws.on('error', () => process.exit(1));
