/**
 * LOS PUESTOS DE CARGA EN EL JUEGO REAL
 *
 *     VENTANA=1 FOTOS=<dir> node server/tests/puestos_cliente_real.js
 *
 * Siembra un piloto 40 m sobre la pista del Puerto Industrial del planeta del inicio,
 * arranca un servidor en el puerto 8095 y lanza client/tests/puestos_juego_real.gd
 * con Main.tscn de verdad: el puesto se dibuja, la nave aterriza en su pista
 * con el IFCS, el piloto se baja y camina sin hundirse. Desde el wipe del 15/10/2026 todo
 * puesto es un pueblo: sin losa, el suelo es el relieve allanado a la cota del pueblo.
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');

const PUERTO = 8095;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_puestos_real_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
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
    const planeta = Object.assign({}, MUNDO.PRINCIPAL);
    const C = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z];
    const ps = Puestos.generaPuestos(planeta, Cities.generateCities(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    const puesto = ps.find((p) => p.tipo === (process.env.TIPO || 'puerto_industrial'));
    const pista = Puestos.pista(puesto);
    const n = [puesto.nx, puesto.ny, puesto.nz];
    const alto = Number(process.env.ALTO || 40);
    const pos = [C[0] + pista.x + n[0] * alto, C[1] + pista.y + n[1] * alto, C[2] + pista.z + n[2] * alto];

    let s = arranca(); await listo(PUERTO);
    const t = await token('PilotoPuesto');
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    // Mirando hacia el muelle: el eje +ez del puesto apunta al frente, asi que
    // la nave mira a -ez... basta con que el test no dependa del rumbo.
    Object.assign(pj.jugadores[t], { systemId: MUNDO.INICIO, x: pos[0], y: pos[1], z: pos[2], rotY: 0, rotX: 0 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

    s = arranca(); await listo(PUERTO);
    const args = ['--path', CLIENTE, '--script', 'tests/puestos_juego_real.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, {
            NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PILOTO: 'PilotoPuesto', PUESTO_ID: puesto.id,
        }),
        encoding: 'utf8', timeout: 240000,
    });
    const salida = (r.stdout || '') + (r.stderr || '');
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|medida|SCRIPT ERROR|ERROR/.test(x)).join('\n'));
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(r.status === 0 ? 0 : 1);
})();
