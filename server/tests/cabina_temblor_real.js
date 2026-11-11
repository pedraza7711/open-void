/**
 * TEMBLOR DE LA CABINA EN EL JUEGO REAL
 *
 *     node server/tests/cabina_temblor_real.js            (headless)
 *     VENTANA=1 node server/tests/cabina_temblor_real.js  (con ventana: tiempos reales)
 *
 * Servidor de pruebas en el puerto 8095 con un piloto en el espacio y otro
 * sobre el planeta del inicio; lanza client/tests/cabina_temblor.gd, que vuela en vista
 * de cabina y mide cuanto tiembla la camara respecto a la cabina.
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Terrain = require('../planet_terrain.js');

const PUERTO = 8095;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = process.env.GODOT_EXE || 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_temblor_'));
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
    Object.assign(pj.jugadores[tEsp], { systemId: MUNDO.INICIO, x: Number(process.env.EX || 60000), y: Number(process.env.EY || 20000), z: Number(process.env.EZ || 60000), rotY: 0, rotX: 0 });
    const C = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z];
    const d = [-0.2756, 0.4933, 0.8251]; const l = Math.hypot(...d); for (let i = 0; i < 3; i++) d[i] /= l;
    const r = Terrain.planetSurfaceRadius(d[0], d[1], d[2], MUNDO.PRINCIPAL.radius, MUNDO.PRINCIPAL.terrainSeed, MUNDO.PRINCIPAL.seaLevel) + 400;
    Object.assign(pj.jugadores[tPla], { systemId: MUNDO.INICIO, x: C[0] + d[0] * r, y: C[1] + d[1] * r, z: C[2] + d[2] * r, rotY: 0, rotX: 0 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

    s = arranca(); await listo(PUERTO);
    const pilotos = process.env.PILOTO ? [process.env.PILOTO] : ['PilotoEspacio', 'PilotoPlaneta'];
    for (const piloto of pilotos) {
        const args = ['--path', CLIENTE, '--script', 'tests/cabina_temblor.gd'];
        if (!process.env.VENTANA) args.unshift('--headless');
        const r = spawnSync(GODOT, args, {
            env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PILOTO: piloto }),
            encoding: 'utf8', timeout: 240000,
        });
        const salida = (r.stdout || '') + (r.stderr || '');
        console.log(`===== ${piloto} =====`);
        console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO)|medida|SCRIPT ERROR|ERROR/.test(x)).join('\n'));
    }
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
})();
