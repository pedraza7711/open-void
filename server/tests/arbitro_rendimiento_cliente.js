/**
 * LANZADOR DEL ARBITRO DEL RENDIMIENTO DEL CLIENTE
 *
 *     node server/tests/arbitro_rendimiento_cliente.js            (30 pilotos)
 *     node server/tests/arbitro_rendimiento_cliente.js --rapido   (12 y menos fotogramas)
 *
 * Servidor propio y client/tests/arbitro_rendimiento_cliente.gd sin ventana
 * (lo que se mide es la CPU del juego, no los graficos). Cuando el cliente
 * dice "[ARBITRO] trae_bots", este proceso mete pilotos-bot de verdad
 * (WebSocket, c_auth, c_flight_input 20 veces por segundo) volando y
 * maniobrando a su alrededor; con "quita_bots" se van. Se corre dos veces:
 * con el estado por diferencias (lo de serie) y con la foto completa de los
 * clientes viejos, y se comprueba que lo nuevo cuesta menos al cliente (la
 * pasada vieja solo es la referencia: sus MAL no cuentan). Cada medida tiene
 * un limite (MAL) y una meta (META: lo pendiente, sin fallar).
 *     DESGLOSE_NAVE=1  ademas, el coste de una nave ajena paso a paso.
 */
const { spawn } = require('child_process');
const path = require('path');
const WebSocket = require('ws');

const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const CLIENTE = path.join(__dirname, '..', '..', 'client');
const RAPIDO = process.argv.includes('--rapido');
const N = Number(process.env.BOTS) || (RAPIDO ? 12 : 30);

let fallos = 0;
let metas = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  [cliente] ' + nombre + (detalle ? '   ' + detalle : ''));
}

/** Pilotos-bot alrededor de `centro` (coordenadas del sistema), maniobrando sin parar. */
function traeBots(url, centro, n) {
    const bots = [];
    for (let i = 0; i < n; i++) {
        const ws = new WebSocket(url);
        const b = { ws, t: null };
        bots.push(b);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'ArbCli' + i, password: 'ArbitroCli123', delta: 1 })));
        ws.on('message', (raw) => {
            if (!String(raw).startsWith('{"type":"s_init"')) return;
            // En un anillo de 150 a 900 m alrededor del jugador.
            const a = i * 2.399, r = 150 + ((i * 0.618) % 1) * 750;
            ws.send(JSON.stringify({ type: 'c_prueba_tp', x: centro[0] + Math.cos(a) * r, y: centro[1] + ((i % 5) - 2) * 40, z: centro[2] + Math.sin(a) * r }));
            const pal = { yaw: 0, pitch: 0, roll: 0, throttle: 0.6 };
            let seq = 0;
            b.t = setInterval(() => {
                if (ws.readyState !== 1) return;
                for (const k of ['yaw', 'pitch', 'roll']) pal[k] = Math.max(-1, Math.min(1, pal[k] + (Math.random() - 0.5) * 0.3)) * 0.97;
                ws.send(JSON.stringify({ type: 'c_flight_input', seq: seq++, yaw: pal.yaw, pitch: pal.pitch * 0.3, roll: pal.roll,
                    throttle: pal.throttle, lift: 0, strafe: 0 }));
            }, 50);
        });
        ws.on('error', () => {});
    }
    return () => bots.forEach((b) => { clearInterval(b.t); try { b.ws.close(); } catch (e) { /* ya */ } });
}

function corre(url, delta) {
    return new Promise((res) => {
        const env = Object.assign({}, process.env, { NAVES_SERVIDOR: url, DELTA: delta ? '1' : '0', BOTS: String(N),
            PILOTO: 'ArbitroCliente' + (delta ? 'D' : 'F'), RAPIDO: RAPIDO ? '1' : '' });
        const g = spawn(GODOT, ['--headless', '--path', CLIENTE, '--script', 'tests/arbitro_rendimiento_cliente.gd'], { env, stdio: ['ignore', 'pipe', 'pipe'] });
        let quita = null, resultado = null, resto = '';
        g.stdout.on('data', (b) => {
            resto += String(b);
            let i;
            while ((i = resto.indexOf('\n')) >= 0) {
                const l = resto.slice(0, i).replace(/\r$/, ''); resto = resto.slice(i + 1);
                if (l.startsWith('[ARBITRO] trae_bots ')) {
                    const [, pos, n] = /trae_bots (\[.*\]) (\d+)/.exec(l);
                    quita = traeBots(url, JSON.parse(pos), Number(n));
                } else if (l.startsWith('[ARBITRO] quita_bots')) {
                    if (quita) quita();
                } else if (l.startsWith('[ARBITRO] resultado ')) {
                    resultado = JSON.parse(l.slice('[ARBITRO] resultado '.length));
                } else if (/^\s+(OK|MAL|META)\s|^\s+·|^ {8}\S/.test(l)) {
                    console.log(l);
                    // La pasada del cliente viejo es la referencia de la comparacion: no cuenta.
                    if (/^\s+MAL/.test(l) && delta) fallos++;
                    if (/^\s+META/.test(l) && delta) metas++;
                }
            }
        });
        g.stderr.on('data', (b) => { const s = String(b); if (/SCRIPT ERROR|Parse Error/.test(s)) console.log(s.trim().slice(0, 400)); });
        g.on('exit', () => { if (quita) quita(); res(resultado); });
    });
}

require('./_servidor').prepara({ NAVES_TEST_CAJAS: '1' }).then(async (url) => {
    console.log('\n== Cliente con el estado por diferencias (de serie) ==');
    const conDelta = await corre(url, true);
    console.log('\n== Cliente viejo (foto completa en cada tick) ==');
    const viejo = await corre(url, false);
    console.log('\n== Comparacion ==');
    if (conDelta && viejo) {
        const a = conDelta.lleno.red_media, b = viejo.lleno.red_media;
        comprueba('las diferencias le cuestan al cliente menos que la foto completa', a < b,
            `red media ${a.toFixed(2)} ms frente a ${b.toFixed(2)} ms por fotograma (-${Math.round((1 - a / Math.max(1e-6, b)) * 100)} %)`);
    } else {
        comprueba('las dos pasadas terminan', false);
    }
    console.log('\n== Veredicto ==');
    console.log('  ' + (fallos === 0 ? 'APROBADO: 0 fallos' : fallos + ' MAL') + (metas ? ' (' + metas + ' META pendientes)' : ''));
    process.exit(fallos ? 1 : 0);
});
