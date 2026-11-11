/**
 * BANCO: el juego de verdad vuelve a entrar solo cuando se cae el servidor.
 *
 *     node server/tests/reconexion_cliente_real.js       (VENTANA=1 para verlo)
 *
 * Lanza client/tests/reconexion_real.gd con Main.tscn. Cuando el cliente dice
 * "CORTA AHORA", apaga el servidor (como un reinicio, o Cloudflare cortando) y
 * lo vuelve a encender con los mismos datos.
 *
 * De paso mide si el juego se acerca a los limites de proteccion.js: el
 * servidor corre con NAVES_LIMITA_LOCAL=1, y si tira algun mensaje del piloto
 * de verdad, el limite es demasiado justo.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const { listo } = require('./_mundo');

const PUERTO = 18932;
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_reconexion_'));
const PILOTO = 'PilotoRecon', CLAVE = 'BancoRecon123';
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let log = '';
const arranca = () => {
    const s = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_LIMITA_LOCAL: '1' }),
        cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'],
    });
    s.stdout.on('data', (d) => { log += d; });
    s.stderr.on('data', (d) => { log += d; });
    return s;
};
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(() => { s.kill('SIGKILL'); res(); }, 15000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill('SIGINT');
});
const registra = () => new Promise((resolve) => {
    const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
    ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: PILOTO, password: CLAVE })));
    ws.on('message', (b) => { if (JSON.parse(b.toString()).type === 's_auth_success') { ws.close(); resolve(); } });
});

(async () => {
    let s = arranca();
    await listo(PUERTO);
    await registra();

    const args = ['--path', CLIENTE, '--script', 'tests/reconexion_real.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const g = spawn(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PILOTO, CLAVE }),
    });
    let salida = '';
    let cortado = false;
    const alSalir = new Promise((res) => g.on('exit', res));
    const mira = async (d) => {
        salida += d;
        if (!cortado && /CORTA AHORA/.test(salida)) {
            cortado = true;
            const tirados = /manda demasiado/.test(log);
            console.log(`${tirados ? 'MAL ' : 'OK  '}  jugando, el piloto no llega al limite de mensajes`);
            if (tirados) process.exitCode = 1;
            await mata(s);
            await espera(3000);
            s = arranca();
        }
    };
    g.stdout.on('data', mira);
    g.stderr.on('data', mira);
    const codigo = await alSalir;
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|TODO|FALLO)|\d+ FALLOS|SCRIPT ERROR|Reconectando/.test(x)).join('\n'));
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(codigo === 0 && !process.exitCode ? 0 : 1);
})();
