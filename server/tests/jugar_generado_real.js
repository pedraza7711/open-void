/**
 * JUGAR EN UN PLANETA GENERADO (el juego real, de punta a punta)
 *
 *     VENTANA=1 FOTOS=<dir> node server/tests/jugar_generado_real.js
 *
 * Siembra al piloto 80 m sobre campo abierto del planeta del sistema de
 * inicio (generado, como todos desde el wipe; _mundo.js): tierra firme, llana, lejos
 * de ciudades y puestos y con el sol a media altura. El sitio lo busca este
 * lanzador con las MISMAS funciones del servidor (terreno, ciudades,
 * puestos), no se escribe a mano. Luego lanza client/tests/jugar_generado_real.gd
 * con Main.tscn de verdad: sentarse, [L] aterrizar, salir por la escotilla, caminar.
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Terreno = require('../planet_terrain');
const Cities = require('../planet_cities');
const Puestos = require('../puestos');

const PUERTO = 8099;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_jugar_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
// El planeta del sistema de inicio; GRANDE=luna, su primera luna (para comparar).
// Al cliente le llegan PLANETA_ID, PLANETA_SISTEMA y PLANETA_NOMBRE.
const MUNDO = require('./_mundo');
const P = process.env.GRANDE === 'luna' && MUNDO.LUNAS[0] ? MUNDO.LUNAS[0] : MUNDO.PRINCIPAL;
const SISTEMA = MUNDO.INICIO;
Object.assign(process.env, { PLANETA_ID: P.id, PLANETA_SISTEMA: SISTEMA, PLANETA_NOMBRE: P.name.replace(/^\S+\s/, '').split(' (')[0] });
const ALTO = 80;

// Hacia el sol DEL JUEGO: el +Z de la StarLight de Main.tscn, leido del propio
// archivo. Copiado a mano valia el del banco de fotos (planet_shots.gd), que no
// es el mismo: el sitio "con el sol a media altura" caia de noche.
function haciaElSol() {
    const tscn = fs.readFileSync(path.join(CLIENTE, 'scenes', 'Main.tscn'), 'utf8');
    const m = /\[node name="StarLight"[^\]]*\]\s*transform = Transform3D\(([^)]*)\)/.exec(tscn);
    if (!m) throw new Error('no encuentro la StarLight en Main.tscn');
    const v = m[1].split(',').map(Number);
    // En el .tscn la base va POR FILAS: Transform3D(x.x, y.x, z.x, x.y, y.y,
    // z.y, x.z, y.z, z.z, origen). El eje Z son los valores 3, 6 y 9 (con
    // 7, 8 y 9 se tomaba una fila y el sitio "de dia" caia de noche).
    const z = [v[2], v[5], v[8]];
    const l = Math.hypot(...z);
    return z.map((c) => c / l);
}

function sitio() {
    const p = P;
    const plan = { id: p.id, radius: p.radius, terrainSeed: p.terrainSeed, seaLevel: p.seaLevel, planetType: p.planetType, luna: p.luna };
    const ciudades = MUNDO.ciudades(p);
    const puestos = Puestos.generaPuestos(plan, ciudades, Cities.generateDeposits(plan), Cities.generatePOIs(plan));
    const alSol = haciaElSol();
    const ang = (a, b) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));
    let mejor = null, mejorP = -Infinity;
    const N = 20000;
    for (let i = 0; i < N; i++) {
        const z = 1 - 2 * (i + 0.5) / N, r = Math.sqrt(1 - z * z), a = i * 2.399963;
        const n = [r * Math.cos(a), z, r * Math.sin(a)];
        const luz = n[0] * alSol[0] + n[1] * alSol[1] + n[2] * alSol[2];
        // De dia (sol a mas de ~17 grados) y lejos de los polos: el sol del
        // juego esta alto sobre el norte, y sin limitar la latitud el sitio
        // iluminado caia en el casquete de nieve de Luuman V.
        if (luz < 0.3 || luz > 0.85 || Math.abs(n[1]) > 0.5) continue;
        if (Terreno.planetElevation(n[0], n[1], n[2], plan.terrainSeed, plan.radius) < plan.seaLevel + 0.06) continue;
        if (Terreno.terrainSlope(n[0], n[1], n[2], plan.radius, plan.terrainSeed, plan.seaLevel) > 0.12) continue;
        // Lejos de ciudades y puestos: 1750 y 560 m de arco.
        const lejos = (m) => m / plan.radius;
        if (ciudades.some((c) => ang(n, [c.nx, c.ny, c.nz]) < lejos(1750))) continue;
        if (puestos.some((q) => ang(n, [q.nx, q.ny, q.nz]) < lejos(560))) continue;
        const pnt = -Math.abs(luz - 0.6);
        if (pnt > mejorP) { mejorP = pnt; mejor = n; }
    }
    if (!mejor) throw new Error('no hay sitio llano y despejado en ' + p.id);
    const suelo = Terreno.planetSurfaceRadius(mejor[0], mejor[1], mejor[2], plan.radius, plan.terrainSeed, plan.seaLevel);
    const R = suelo + ALTO;
    return { x: p.x + mejor[0] * R, y: p.y + mejor[1] * R, z: p.z + mejor[2] * R };
}

function token(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});

(async () => {
    const pos = sitio();
    let s = arranca(); await listo(PUERTO);
    const t = await token('PilotoJuega');
    await espera(500);
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[t], { systemId: SISTEMA, x: pos.x, y: pos.y, z: pos.z, rotY: 0, rotX: 0 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    s = arranca(); await listo(PUERTO);
    const args = ['--path', CLIENTE, '--script', 'tests/jugar_generado_real.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PILOTO: 'PilotoJuega' }),
        encoding: 'utf8', timeout: 420000,
    });
    const salida = (r.stdout || '') + (r.stderr || '');
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|SCRIPT ERROR/.test(x)).join('\n'));
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(r.status === 0 ? 0 : 1);
})();
