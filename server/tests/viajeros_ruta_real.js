/**
 * LO QUE PASA EN RUTA, EN EL JUEGO REAL (fase 4 de pasajeros)
 *
 *     VENTANA=1 FOTOS=<dir> node server/tests/viajeros_ruta_real.js
 *
 * Siembra un piloto con asientos de pasaje 300 m sobre un pueblo del planeta del inicio y lanza
 * client/tests/viajeros_ruta_real.gd con Main.tscn de verdad. El servidor corre con
 * NAVES_TEST_CAJAS=1, que permite c_viajeros_prueba: embarcar un encargo en el aire (dos turistas y
 * un miedoso) y abrir cada cosa sin esperar a su ocasion (pronostico, ventanilla, urgencia, rumor).
 * Datos temporales: no toca server/data. Sin VENTANA no hay fotos.
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');
const M = require('./_mundo');

const PUERTO = 8141;
const ASIENTOS = { decoNaveSeq: 3, regaloAsientos: true, decoNave: [
    { id: 'n1', tipo: 'ps_banco_pasaje', x: 8.5, y: 0.08, z: -3.0, giro: Math.PI },
    { id: 'n2', tipo: 'ps_butaca', x: 6.0, y: 0.08, z: -3.0, giro: Math.PI },
    { id: 'n3', tipo: 'ps_butaca_acolchada', x: 4.0, y: 0.08, z: -3.0, giro: Math.PI },
] };
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_viajeros_ruta_'));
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
    const planeta = Object.assign({}, M.PRINCIPAL);
    const C = [planeta.x, planeta.y, planeta.z];
    const ps = Puestos.generaPuestos(planeta, M.ciudades(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    const origen = ps[0];
    const p = Puestos.pista(origen);
    const sobre = { x: C[0] + p.x + origen.nx * 300, y: C[1] + p.y + origen.ny * 300, z: C[2] + p.z + origen.nz * 300 };
    console.log(`(sobre ${origen.nombre})`);
    arranca(); await M.listo(PUERTO);
    const t = await token('PilotoRuta', 'BancoRuta123');
    await mata();
    const pj = lee('players.json');
    Object.assign(pj.jugadores[t], Object.assign({ systemId: M.INICIO, rotY: 0, rotX: 0, credits: 20000, isLanded: false, isOnFoot: false }, ASIENTOS, sobre));
    escribe('players.json', pj);
    arranca(); await M.listo(PUERTO);
    const args = ['--path', CLIENTE, '--script', 'tests/viajeros_ruta_real.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PUESTO_ID: origen.id }),
        encoding: 'utf8', timeout: 320000,
    });
    const salida = (r.stdout || '') + (r.stderr || '');
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|SCRIPT ERROR|ERROR/.test(x)).join('\n'));
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(r.status === 0 ? 0 : 1);
})();
