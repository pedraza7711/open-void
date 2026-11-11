/**
 * LANZADOR DE client/tests/estado_delta_cliente.gd
 *
 *     node server/tests/estado_delta_cliente.js
 *
 * Servidor propio y unos pilotos volando alrededor (para que haya cambios en
 * cada tick), y el banco de Godot sin ventana con el NetworkManager de verdad.
 */
const { spawn } = require('child_process');
const path = require('path');
const WebSocket = require('ws');
const M = require('./_mundo');

const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const CLIENTE = path.join(__dirname, '..', '..', 'client');

require('./_servidor').prepara({ NAVES_TEST_CAJAS: '1' }).then(async (url) => {
    const c = M.ciudad(M.PRINCIPAL);
    const otros = [];
    for (let k = 0; k < 5; k++) {
        const ws = new WebSocket(url);
        otros.push(ws);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'DeltaVuela' + k, password: 'Delta12345' })));
        ws.on('message', (raw) => {
            if (!String(raw).startsWith('{"type":"s_init"')) return;
            const s = M.pose(M.PRINCIPAL, [c.nx + k * 0.002, c.ny, c.nz], 60 + k * 30);
            ws.send(JSON.stringify({ type: 'c_prueba_tp', x: s.x, y: s.y, z: s.z }));
        });
    }
    let seq = 0;
    const vuelo = setInterval(() => {
        for (const ws of otros) {
            if (ws.readyState !== 1) continue;
            ws.send(JSON.stringify({ type: 'c_flight_input', seq: seq++, yaw: Math.sin(seq / 25), pitch: 0.1, roll: Math.cos(seq / 40), throttle: 0.8 }));
        }
    }, 50);
    // A media prueba uno se va (cambia la lista de ids).
    setTimeout(() => otros[4].close(), 9000);
    const g = spawn(GODOT, ['--headless', '--path', CLIENTE, '--script', 'tests/estado_delta_cliente.gd'], {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: url }), stdio: ['ignore', 'pipe', 'pipe'],
    });
    g.stdout.on('data', (b) => {
        for (const l of String(b).split(/\r?\n/)) if (/^\s+(OK|MAL)|TODO|\d+ MAL|SCRIPT ERROR|ERROR/.test(l)) console.log(l);
    });
    g.stderr.on('data', (b) => { const s = String(b); if (/SCRIPT ERROR|Parse Error/.test(s)) console.log(s.trim()); });
    g.on('exit', (code) => { clearInterval(vuelo); process.exit(code || 0); });
});
