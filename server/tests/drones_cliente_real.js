/**
 * DRONES DE MINERIA EN EL JUEGO REAL
 *
 *     node server/tests/drones_cliente_real.js          (sin ventana)
 *     VENTANA=1 FOTOS=<dir> node server/tests/drones_cliente_real.js
 *
 * Dos escenas con Main.tscn de verdad (client/tests/drones_juego_real.gd):
 *   - asteroide: el piloto quieto a 70 m de un asteroide (del vecino con cinturon), minandolo;
 *   - planeta: posado en un yacimiento del planeta del inicio, minando el suelo.
 * Datos temporales: no toca server/data.
 *
 * Con MEDIO=mar el yacimiento es submarino: se amariza encima y el detector
 * se prueba desde el agua.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8109;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_drones_'));
process.env.NAVES_DATA = DATOS;
const Yac = require('../yacimientos');
const Cities = require('../planet_cities');
const Puestos = require('../puestos');
const Terrain = require('../planet_terrain');
const Mar = require('../mar');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const MEDIO = process.env.MEDIO === 'mar' ? 'mar' : 'tierra';
const CENTRO = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z]; // el planeta del inicio

const espera = (ms) => new Promise((r) => setTimeout(r, ms));
let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
        cwd: RAIZ, stdio: ['ignore', process.env.LOG_SERVIDOR ? fs.openSync(process.env.LOG_SERVIDOR, 'a') : 'ignore', 'ignore'],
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
        let token = '';
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoDrones', password: 'BancoDrones123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_auth_success') token = m.token;
            if (m.type === 's_world_state' && token) {
                ws.close();
                resolve({ token, naves: m.ships || [] });
            }
        });
    });
}
function cliente(escena, objetivo) {
    return new Promise((resolve) => {
        const args = (process.env.VENTANA ? [] : ['--headless']).concat(['--path', CLIENTE, '--script', 'tests/drones_juego_real.gd']);
        const g = spawn(GODOT, args, { env: Object.assign({}, process.env, {
            NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, ESCENA: escena, OBJETIVO: objetivo,
            FOTOS: process.env.FOTOS ? path.join(process.env.FOTOS) : '' }) });
        let salida = '';
        g.stdout.on('data', (d) => { salida += d; });
        g.stderr.on('data', (d) => { salida += d; });
        g.on('exit', (c) => {
            console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLOS|\[visor)|SCRIPT ERROR|SHADER ERROR|^\s*at: .*res:\/\//.test(x)).join('\n'));
            // Godot a veces sale con error AL CERRAR, despues de dar el
            // veredicto (le pasa igual a los otros *_cliente_real): manda el
            // veredicto del banco, y el codigo se enseña por si acaso.
            if (c !== 0) console.log('       (Godot salio con codigo ' + c + ')');
            resolve(/TODO CORRECTO/.test(salida) && !/^\s*MAL/m.test(salida));
        });
    });
}
function siembra(token, pos, sistema = MUNDO.INICIO) {
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[token], { systemId: sistema, x: pos[0], y: pos[1], z: pos[2], rotY: 0, rotX: 0 });
    // COMBUSTIBLE=n: el deposito con eso, para ver como reposta en el mar.
    if (process.env.COMBUSTIBLE) pj.jugadores[token].combustible = Number(process.env.COMBUSTIBLE);
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
}

(async () => {
    let bien = true;
    // Un yacimiento conocido en el planeta del inicio para la escena del planeta.
    const pl = Object.assign({}, MUNDO.PRINCIPAL, { houses: [] });
    pl.cities = MUNDO.ciudades(pl);
    pl.pois = Cities.generatePOIs(pl);
    pl.puestos = Puestos.generaPuestos(pl, pl.cities, Cities.generateDeposits(pl), pl.pois);
    let s = 11;
    const y = Yac.nace(pl, [], [], () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; }, 0, MEDIO);
    fs.writeFileSync(path.join(DATOS, 'yacimientos.json'), JSON.stringify({ version: 1,
        planetas: { [MUNDO.PRINCIPAL.id]: { yacimientos: [y], pendientes: [], seq: 1 } } }));

    arranca(); await listo(PUERTO);
    const { token, naves } = await sonda();
    await mata();
    void naves;
    // El inicio no tiene cinturon: el asteroide, en el sistema mas cercano que lo tenga.
    const MINA = MUNDO.buscaSistema((e) => e.type === 'asteroid');
    const roca = MINA.entidad;
    MUNDO.visita(DATOS, MINA.sistema);

    console.log('--- Escena: asteroide ' + roca.id);
    siembra(token, [roca.x + 70, roca.y + 12, roca.z + 20], MINA.sistema);
    arranca(); await listo(PUERTO);
    bien = (await cliente('asteroide', roca.id)) && bien;
    await mata();

    console.log('--- Escena: planeta, posado en ' + y.name);
    const suelo = Terrain.planetSurfaceRadius(y.nx, y.ny, y.nz, pl.radius, pl.terrainSeed, pl.seaLevel) + 4;
    siembra(token, [CENTRO[0] + y.nx * suelo, CENTRO[1] + y.ny * suelo, CENTRO[2] + y.nz * suelo]);
    arranca(); await listo(PUERTO);
    bien = (await cliente('planeta', MUNDO.PRINCIPAL.id)) && bien;
    await mata();

    // El detector: posada a 800 m del centro del yacimiento, en tierra.
    const n0 = [y.nx, y.ny, y.nz];
    const t1 = (() => { const a = Math.abs(n0[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
        const c = [a[1] * n0[2] - a[2] * n0[1], a[2] * n0[0] - a[0] * n0[2], a[0] * n0[1] - a[1] * n0[0]];
        const l = Math.hypot(...c); return c.map((v) => v / l); })();
    const t2 = [n0[1] * t1[2] - n0[2] * t1[1], n0[2] * t1[0] - n0[0] * t1[2], n0[0] * t1[1] - n0[1] * t1[0]];
    let sitio = null;
    for (let i = 0; i < 16 && !sitio; i++) {
        const a = i / 16 * Math.PI * 2, k = 800 / pl.radius;
        const d = n0.map((v, j) => v + (t1[j] * Math.cos(a) + t2[j] * Math.sin(a)) * k);
        const l = Math.hypot(...d);
        const u = d.map((v) => v / l);
        if (MEDIO === 'mar' ? Mar.esMar(pl, u) : Yac.biomaEn(pl, u)) sitio = u;
    }
    console.log('--- Escena: detector, posada a 800 m del centro de ' + y.name + (MEDIO === 'mar' ? ', en el agua' : ''));
    const suelo2 = Terrain.planetSurfaceRadius(sitio[0], sitio[1], sitio[2], pl.radius, pl.terrainSeed, pl.seaLevel) + 4;
    siembra(token, [CENTRO[0] + sitio[0] * suelo2, CENTRO[1] + sitio[1] * suelo2, CENTRO[2] + sitio[2] * suelo2]);
    arranca(); await listo(PUERTO);
    bien = (await cliente('detector', MUNDO.PRINCIPAL.id)) && bien;
    await mata();

    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(bien ? '\nTODO CORRECTO' : '\nFALLOS');
    process.exit(bien ? 0 : 1);
})().catch(async (e) => { console.log(e); await mata(); process.exit(1); });
