/**
 * LA CANTINA CON EL SERVIDOR Y EL JUEGO DE VERDAD
 *
 *     node server/tests/cantina_cliente_real.js            (sin ventana)
 *     VENTANA=1 FOTOS=<dir> node server/tests/cantina_cliente_real.js
 *     SCRIPT=ruleta_red_real node server/tests/cantina_cliente_real.js   (la ruleta)
 *     SCRIPT=tragaperras_red_real node server/tests/cantina_cliente_real.js   (las tragaperras)
 *
 * Servidor propio (puerto 8095, datos temporales, NAVES_TEST_POSADO para "estar en una ciudad" sin
 * aterrizar, carreras cortas) y el cliente con Main.tscn: client/tests/cantina_red_real.gd entra en la
 * cantina por la red, monta la tele con el planeta de verdad, apuesta en la carrera que abre la casa y
 * cobra (o no) al acabar.
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8095;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_cantina_real_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1',
        NAVES_CARRERA_VUELTAS: '1', NAVES_CARRERA_EXHIBICION_S: '0', NAVES_CANTINA_EXHIBICION_S: '10',
        NAVES_CANTINA_INSCRIPCION_S: '25', NAVES_RULETA_APUESTAS_S: '10' }),
    cwd: RAIZ, stdio: ['ignore', process.env.LOG_SERVIDOR ? fs.openSync(process.env.LOG_SERVIDOR, 'a') : 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});
function token(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}

(async () => {
    let s = arranca();
    // Los circuitos nacen al arrancar (tarda): se espera a que esten escritos.
    for (let i = 0; i < 120 && !fs.existsSync(path.join(DATOS, 'circuitos.json')); i++) await espera(500);
    const t = await token('Cantinero');
    await espera(500);
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[t], { credits: 3000 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    s = arranca();
    await listo(PUERTO);
    const args = ['--path', CLIENTE, '--script', 'tests/' + (process.env.SCRIPT || 'cantina_red_real') + '.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PILOTO: 'Cantinero' }),
        encoding: 'utf8', timeout: 360000,
    });
    const salida = (r.stdout || '') + (r.stderr || '');
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|  )|SCRIPT ERROR/.test(x)).join('\n'));
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(r.status === 0 ? 0 : 1);
})();
