/**
 * LAS TERMINALES DE VIAJEROS EN EL JUEGO REAL
 *
 *     VENTANA=1 FOTOS=<dir> node server/tests/terminal_cliente_real.js
 *
 * Arranca el servidor con datos temporales y el teletransporte de los bancos (NAVES_TEST_CAJAS)
 * y lanza client/tests/terminal_real.gd con Main.tscn de verdad: visita las terminales del planeta
 * del inicio, se posa en una, abre su tablon y mira sus pantallas. Sin VENTANA no hay fotos.
 *
 * PARA VERLAS A MANO: JUGAR=1 deja la nave 60 m sobre la primera terminal de tierra con 20.000 cr
 * y solo la butaca de serie en el inventario (sin asientos puestos), y te da los mandos (tests/estacion_jugar.gd).
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const M = require('./_mundo');

const PUERTO = 8137;
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_terminal_real_'));
const ASIENTOS = { decoNaveSeq: 3, regaloAsientos: true, decoNave: [
    { id: 'n1', tipo: 'ps_banco_pasaje', x: 8.5, y: 0.08, z: -3.0, giro: Math.PI },
    { id: 'n2', tipo: 'ps_butaca', x: 6.0, y: 0.08, z: -3.0, giro: Math.PI },
    { id: 'n3', tipo: 'ps_butaca_acolchada', x: 4.0, y: 0.08, z: -3.0, giro: Math.PI },
] };
let servidor = null;
const arranca = () => { servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_CAJAS: '1' }), cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'] }); };
const mata = () => new Promise((res) => {
    if (!servidor) return res();
    const plazo = setTimeout(res, 4000);
    servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    servidor.kill(); servidor = null;
});
const lee = (f) => JSON.parse(fs.readFileSync(path.join(DATOS, f), 'utf8'));
const escribe = (f, d) => fs.writeFileSync(path.join(DATOS, f), JSON.stringify(d));
function token(nombre, clave) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: clave })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}

(async () => {
    arranca();
    await M.listo(PUERTO);
    const t = await token('PilotoTerminal', 'BancoTerminal123');
    await mata();
    const pj = lee('players.json');
    // Jugando: sin asientos puestos, con la butaca de serie del inventario (la de todo piloto)
    Object.assign(pj.jugadores[t], { credits: 20000 }, process.env.JUGAR ? {} : ASIENTOS);
    escribe('players.json', pj);
    arranca();
    await M.listo(PUERTO);
    if (process.env.JUGAR) {
        // La primera terminal de tierra del planeta del inicio (la misma cuenta que el servidor)
        const Puestos = require('../puestos');
        console.log('Abriendo el juego: busca las terminales con el radar (DESTINOS) o el mapa. Cierra la ventana para terminar.');
        spawnSync(GODOT, ['--path', CLIENTE, '--script', 'tests/estacion_jugar.gd'], {
            env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, BANCO_NOMBRE: 'PilotoTerminal', BANCO_CLAVE: 'BancoTerminal123' }),
            stdio: 'ignore', timeout: 3 * 3600 * 1000,
        });
        void Puestos;
        await mata();
        fs.rmSync(DATOS, { recursive: true, force: true });
        process.exit(0);
    }
    const args = ['--path', CLIENTE, '--script', 'tests/terminal_real.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO }),
        encoding: 'utf8', timeout: 460000,
    });
    const salida = (r.stdout || '') + (r.stderr || '');
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|SCRIPT ERROR|ERROR|fps/.test(x)).join('\n'));
    await mata();
    fs.rmSync(DATOS, { recursive: true, force: true });
    process.exit(r.status === 0 ? 0 : 1);
})();
