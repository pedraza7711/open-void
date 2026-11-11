/**
 * YACIMIENTOS EN EL JUEGO REAL
 *
 *     node server/tests/yacimientos_en_juego.js
 *
 * Un servidor de verdad, con datos temporales. Se siembra en el planeta del inicio un
 * yacimiento casi vacio (CANTIDAD unidades) y un piloto posado en su centro:
 *   - minando, cada pulso dice el yacimiento, su riqueza y lo que le queda;
 *   - al agotarse, s_yacimientos lo quita y la mineria sigue sin el (x1);
 *   - pasado el plazo de reposicion nace otro, lejos del piloto;
 *   - lo que queda de cada uno esta en disco.
 *
 * Con MEDIO=mar se siembra uno MARINO y el piloto amariza encima: da la mena
 * del fondo, y agotado ya no hay nada que picar en el agua.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8108;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_yac_juego_'));
process.env.NAVES_DATA = DATOS;
const Yac = require('../yacimientos');
const Cities = require('../planet_cities');
const Puestos = require('../puestos');
const Terrain = require('../planet_terrain');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const CANTIDAD = 4;
const REPOSICION_MS = 3000;
const CENTRO = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z]; // el planeta del inicio en el mundo
const MEDIO = process.env.MEDIO === 'mar' ? 'mar' : 'tierra';
const DEL_MEDIO = (d) => (MEDIO === 'mar') === !!d.marino;
const CUOTA = MEDIO === 'mar' ? Yac.POR_PLANETA_MAR : Yac.POR_PLANETA;

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) { if (cond()) return true; await espera(100); }
    return cond();
}

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS,
            NAVES_YACIMIENTO_REPOSICION_MS: String(REPOSICION_MS) }),
        cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'],
    });
    servidor.stdout.on('data', (d) => { if (/YACIMIENTO|MINERIA PLAN/.test(d)) process.stdout.write('       [srv] ' + d); });
    servidor.stderr.on('data', (d) => process.stdout.write('       [srv!] ' + d));
}
function mata() {
    return new Promise((res) => {
        if (!servidor) return res();
        const plazo = setTimeout(res, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        servidor.kill();
    });
}
function conecta(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { token: '', yo: '', naves: [], pulsos: [], yacs: [], avisos: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoYac123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_init') est.yo = m.playerId;
            if (m.type === 's_auth_success') { est.token = m.token; resolve({ ws, est }); }
            if (m.type === 's_world_state') est.naves = m.ships || [];
            if (m.type === 's_planet_mining_pulse' && m.minerId === est.yo) est.pulsos.push(m);
            if (m.type === 's_yacimientos') est.yacs.push(m);
            if (m.type === 's_mining_halted') est.avisos.push(m.motivo);
        });
    });
}

(async () => {
    // El planeta como lo monta el servidor, y un yacimiento casi vacio.
    const pl = Object.assign({}, MUNDO.PRINCIPAL, { houses: [] });
    pl.cities = MUNDO.ciudades(pl);
    pl.pois = Cities.generatePOIs(pl);
    pl.puestos = Puestos.generaPuestos(pl, pl.cities, Cities.generateDeposits(pl), pl.pois);
    let s = 7;
    const azar = () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
    const y = Yac.nace(pl, [], [], azar, 0, MEDIO);
    y.cantidad = y.restante = CANTIDAD;
    fs.writeFileSync(path.join(DATOS, 'yacimientos.json'), JSON.stringify({ version: 1,
        planetas: { [MUNDO.PRINCIPAL.id]: { yacimientos: [y], pendientes: [], seq: 1 } } }));
    console.log(`--- Sembrado: ${y.name} (${y.oreType}, x${y.richness}), ${CANTIDAD} unidades`);

    // El piloto, quieto a 4 m del suelo en el centro del yacimiento: se posa solo.
    arranca(); await listo(PUERTO);
    let c = await conecta('BancoYacimiento');
    const token = c.est.token;
    c.ws.close(); await mata();
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const suelo = Terrain.planetSurfaceRadius(y.nx, y.ny, y.nz, pl.radius, pl.terrainSeed, pl.seaLevel) + 4;
    Object.assign(pj.jugadores[token], { systemId: MUNDO.INICIO,
        x: CENTRO[0] + y.nx * suelo, y: CENTRO[1] + y.ny * suelo, z: CENTRO[2] + y.nz * suelo, rotY: 0, rotX: 0 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

    arranca(); await listo(PUERTO);
    c = await conecta('BancoYacimiento');
    const yo = () => c.est.naves.find((n) => n.id === c.est.yo) || {};
    comprueba('se posa en el yacimiento', await hasta(() => yo().isLanded, 8000), 'altitud ' + yo().altitude);

    c.ws.send(JSON.stringify({ type: 'c_mine_asteroid', targetId: MUNDO.PRINCIPAL.id }));
    comprueba('empieza a minar', await hasta(() => c.est.pulsos.length > 0, 15000), c.est.avisos.join(','));
    const p0 = c.est.pulsos[0] || {};
    comprueba('el pulso dice el yacimiento y su riqueza', p0.depositId === y.id && p0.richness === y.richness,
        `${p0.depositName} x${p0.richness}`);
    comprueba('y lo que le queda', p0.restante === CANTIDAD - p0.extracted && p0.cantidad === CANTIDAD,
        `${p0.restante}/${p0.cantidad}`);
    comprueba('da el mineral del yacimiento', p0.oreType === y.oreType, p0.oreType);

    comprueba('se agota y se cuenta al sistema', await hasta(() => c.est.yacs.some((m) =>
        m.planetId === MUNDO.PRINCIPAL.id && !m.deposits.some((d) => d.id === y.id)), 30000));
    const agotado = c.est.pulsos.find((p) => p.depositId === y.id && p.restante === 0);
    comprueba('el ultimo pulso dice 0', !!agotado);
    const total = c.est.pulsos.filter((p) => p.depositId === y.id).reduce((a, p) => a + p.extracted, 0);
    comprueba('no da mas de lo que tenia', total === CANTIDAD, total + ' unidades');
    if (MEDIO === 'mar') {
        // En el agua no hay bioma de roca: sin yacimiento, nada que picar.
        comprueba('agotado, en el mar ya no hay nada que picar',
            await hasta(() => c.est.avisos.includes('sin_yacimiento'), 10000), c.est.avisos.join(','));
    } else {
        const n0 = c.est.pulsos.length;
        await hasta(() => c.est.pulsos.length > n0, 10000);
        const despues = c.est.pulsos[c.est.pulsos.length - 1] || {};
        comprueba('se sigue minando el suelo, ya sin yacimiento', despues.depositId === '' && despues.richness === 1,
            `${despues.oreType} x${despues.richness}`);
    }

    const nace = await hasta(() => c.est.yacs.some((m) => m.deposits.filter(DEL_MEDIO).length === CUOTA), REPOSICION_MS + 12000);
    comprueba('pasado el plazo nace otro', nace);
    const ultimo = c.est.yacs[c.est.yacs.length - 1];
    const nuevos = ultimo.deposits.filter((d) => d.id !== y.id && DEL_MEDIO(d));
    const dir = [yo().x - CENTRO[0], yo().y - CENTRO[1], yo().z - CENTRO[2]];
    const l = Math.hypot(...dir);
    const cerca = Math.min(...nuevos.map((d) => Yac.arco([d.nx, d.ny, d.nz], dir.map((v) => v / l), MUNDO.PRINCIPAL.radius)));
    comprueba('ninguno a la vista del piloto', cerca >= Yac.LEJOS_DE_PILOTOS, Math.round(cerca) + ' m');

    c.ws.close(); await mata();
    const disco = JSON.parse(fs.readFileSync(path.join(DATOS, 'yacimientos.json'), 'utf8')).planetas[MUNDO.PRINCIPAL.id];
    comprueba('en disco: los cuatro vivos, sin el agotado', disco.yacimientos.filter(DEL_MEDIO).length === CUOTA
        && !disco.yacimientos.some((d) => d.id === y.id));

    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch(async (e) => { console.log(e); await mata(); process.exit(1); });
