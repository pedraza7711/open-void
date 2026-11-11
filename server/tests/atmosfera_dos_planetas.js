/**
 * EN ATMOSFERA SOBRE EL PRIMER PLANETA DE UN SISTEMA CON DOS
 *
 *     node server/tests/atmosfera_dos_planetas.js
 *
 * Reportado jugando: a 45 m del suelo de Jita Prime el HUD decia "ORBITA
 * BAJA" y el radar atmosferico no salia. El bucle de terreno recorre todos
 * los planetas del sistema y asignaba `isInAtmosphere` en cada uno: Kaisu,
 * el ultimo, a 40 km, la dejaba en falso en cada tick.
 *
 * Se siembra una partida guardada con la nave quieta a 45 m sobre cada uno
 * de los cuerpos del sistema de inicio (el planeta y sus lunas, junto a su
 * ciudad) y se lee lo que manda el servidor.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Terrain = require('../planet_terrain.js');

const PUERTO = 8096;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const M = require('./_mundo');
const { listo } = M;
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_atmo_'));
const NOMBRE = 'BancoAtmo';
const CLAVE = 'BancoAtmo123';

const PLANETAS = M.planetas().map((p) => {
    const c = M.ciudad(p);
    return { id: p.id, x: p.x, y: p.y, z: p.z, radius: p.radius, seed: p.terrainSeed, sea: p.seaLevel, dir: [c.nx, c.ny, c.nz] };
});

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

function arranca() {
    const s = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
    return s;
}
function mata(s) {
    return new Promise((res) => {
        const plazo = setTimeout(res, 4000);
        s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        s.kill();
    });
}

// Conecta y devuelve el primer estado propio que llegue, o null.
function entra(ms) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        let yo = '', token = '', vistos = 0;
        const fin = setTimeout(() => { ws.close(); resolve({ token, nave: null }); }, ms);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: NOMBRE, password: CLAVE })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') token = m.token;
            if (m.type === 's_init') yo = m.playerId;
            if (m.type === 's_world_state' && yo) {
                const n = (m.ships || []).find((s) => s.id === yo);
                // Unos cuantos ticks: que el bucle de terreno haya pasado.
                if (n && ++vistos >= 5) { clearTimeout(fin); ws.close(); resolve({ token, nave: n }); }
            }
        });
        ws.on('error', () => {});
    });
}

(async () => {
    let s = arranca(); await listo(PUERTO);
    const { token } = await entra(4000);
    // Al desconectar guarda la ficha: que le de tiempo antes de matarlo.
    await espera(800);
    await mata(s);
    comprueba('cuenta creada', !!token);

    for (const p of PLANETAS) {
        const l = Math.hypot(...p.dir);
        const d = p.dir.map((v) => v / l);
        const suelo = Terrain.planetSurfaceRadius(d[0], d[1], d[2], p.radius, p.seed, p.sea);
        const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
        const f = pj.jugadores[token];
        f.systemId = M.INICIO;
        f.x = p.x + d[0] * (suelo + 45); f.y = p.y + d[1] * (suelo + 45); f.z = p.z + d[2] * (suelo + 45);
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

        s = arranca(); await listo(PUERTO);
        const { nave } = await entra(6000);
        await mata(s);
        console.log(p.id + ':');
        comprueba('llega el estado de la nave', !!nave);
        if (nave) {
            comprueba('a menos de 600 m del suelo', nave.altitude > 0 && nave.altitude < 600, 'alt ' + nave.altitude);
            comprueba('en atmosfera', nave.isInAtmosphere === true, 'isInAtmosphere=' + nave.isInAtmosphere);
            comprueba('con bioma de ESTE planeta', !!nave.currentBiome, '"' + nave.currentBiome + '"');
        }
    }
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
