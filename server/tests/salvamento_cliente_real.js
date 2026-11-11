/**
 * EL SALVAMENTO EN EL JUEGO REAL, CON EL CLIENTE (client/tests/salvamento_juego_real.gd)
 *
 *     node server/tests/salvamento_cliente_real.js          (sin ventana)
 *     VENTANA=1 FOTOS=<dir> node server/tests/salvamento_cliente_real.js
 *
 * Un piloto en el sistema de inicio; el cliente de verdad pide un naufragio y un pecio al
 * servidor de pruebas, los ve, amariza junto a los naufragos y recoge uno.
 * Datos temporales: no toca server/data.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8216;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_salva_cliente_'));

const espera = (ms) => new Promise((r) => setTimeout(r, ms));
let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS,
            NAVES_TEST_CAJAS: '1', NAVES_SALVAMENTO_PROBABILIDAD: '0.000001' }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
}
function mata() {
    return new Promise((res) => {
        if (!servidor) return res();
        const plazo = setTimeout(res, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        servidor.kill();
    });
}
function sonda() {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoSalvamento', password: 'BancoSalva123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_auth_success') { ws.close(); resolve(m.token); }
        });
    });
}

(async () => {
    arranca(); await listo(PUERTO);
    const token = await sonda();
    await mata();
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    // Sobre el planeta del inicio, a unos 650 m del radio: el planeta y sus bancos se cargan al entrar.
    Object.assign(pj.jugadores[token], { systemId: MUNDO.INICIO, x: MUNDO.PRINCIPAL.x, y: MUNDO.PRINCIPAL.y + MUNDO.PRINCIPAL.radius + 650, z: MUNDO.PRINCIPAL.z, rotY: 0, rotX: 0,
        modulos: {} });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    arranca(); await listo(PUERTO);

    const args = (process.env.VENTANA ? [] : ['--headless']).concat(['--path', CLIENTE, '--script', 'tests/salvamento_juego_real.gd']);
    const bien = await new Promise((resolve) => {
        const g = spawn(GODOT, args, { env: Object.assign({}, process.env, {
            NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, FOTOS: process.env.FOTOS || '' }) });
        let salida = '';
        g.stdout.on('data', (d) => { salida += d; });
        g.stderr.on('data', (d) => { salida += d; });
        g.on('exit', (c) => {
            console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLOS)|SCRIPT ERROR|SHADER ERROR/.test(x)).join('\n'));
            if (c !== 0) console.log('       (Godot salio con codigo ' + c + ')');
            resolve(/TODO CORRECTO/.test(salida) && !/^\s*MAL/m.test(salida));
        });
    });
    await mata();
    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(bien ? '\nTODO CORRECTO' : '\nFALLOS');
    process.exit(bien ? 0 : 1);
})();
