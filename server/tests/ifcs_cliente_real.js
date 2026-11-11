/**
 * EL IFCS EN EL JUEGO REAL: servidor de pruebas + cliente de Godot entero
 *
 *     node server/tests/ifcs_cliente_real.js            (headless)
 *     VENTANA=1 node server/tests/ifcs_cliente_real.js  (con ventana y fotos)
 *
 * Siembra un piloto en el espacio (y otro sobre el planeta del inicio), arranca un
 * servidor en el puerto 8094 y lanza client/tests/ifcs_juego_real.gd con la
 * escena Main.tscn de verdad: teclas y raton sinteticos, prediccion, red y
 * correcciones reales. El veredicto lo da el banco de Godot.
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Terrain = require('../planet_terrain.js');

const PUERTO = 8094;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_ifcs_real_'));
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
    let s = arranca(); await listo(PUERTO);
    const tEsp = await token('PilotoEspacio');
    const tPla = await token('PilotoPlaneta');
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[tEsp], { systemId: MUNDO.INICIO, x: 60000, y: 20000, z: 60000, rotY: 0, rotX: 0 });
    const C = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z];
    // DIR_PLANETA=x,y,z pone al piloto del planeta en otro sitio (p. ej. de dia
    // para las fotos: hacia el sol es -0.302,0.822,-0.483).
    const d = process.env.DIR_PLANETA ? process.env.DIR_PLANETA.split(',').map(Number) : [-0.2756, 0.4933, 0.8251];
    const l = Math.hypot(...d); for (let i = 0; i < 3; i++) d[i] /= l;
    const r = Terrain.planetSurfaceRadius(d[0], d[1], d[2], MUNDO.PRINCIPAL.radius, MUNDO.PRINCIPAL.terrainSeed, MUNDO.PRINCIPAL.seaLevel) + 150;
    Object.assign(pj.jugadores[tPla], { systemId: MUNDO.INICIO, x: C[0] + d[0] * r, y: C[1] + d[1] * r, z: C[2] + d[2] * r, rotY: 0, rotX: 0 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

    s = arranca(); await listo(PUERTO);
    let codigo = 1;
    // SOLO=PilotoPlaneta (o PilotoEspacio) corre uno solo.
    for (const piloto of ['PilotoEspacio', 'PilotoPlaneta'].filter((p) => !process.env.SOLO || p === process.env.SOLO)) {
        const args = ['--path', CLIENTE, '--script', 'tests/ifcs_juego_real.gd'];
        if (!process.env.VENTANA) args.unshift('--headless');
        const r = spawnSync(GODOT, args, {
            env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PILOTO: piloto }),
            encoding: 'utf8', timeout: 360000,
        });
        const salida = (r.stdout || '') + (r.stderr || '');
        console.log(`===== ${piloto} =====`);
        console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|medida|SCRIPT ERROR|ERROR/.test(x)).join('\n'));
        codigo = r.status === 0 ? (codigo === 1 && piloto === 'PilotoEspacio' ? 0 : codigo) : 1;
        if (r.status !== 0) codigo = 1;
    }
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(codigo);
})();
