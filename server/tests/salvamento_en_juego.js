/**
 * EL SALVAMENTO EN EL JUEGO REAL (salvamento.js + c_salvamento_accion)
 *
 *     node server/tests/salvamento_en_juego.js
 *
 * Un servidor de verdad, con datos temporales y los ganchos de banco
 * (NAVES_TEST_CAJAS para crear incidentes y teletransportar, NAVES_TEST_POSADO
 * para bajarse donde sea):
 *   - un naufragio en el planeta del inicio llega en s_salvamento;
 *   - de lejos no se rescata a nadie; nadando al lado si;
 *   - desde la nave amarizada al lado, con un cabo;
 *   - al posarse en una ciudad se cobran (s_salvamento_pago) y los creditos suben;
 *   - un pecio registrado mete su botin en la mochila.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_salvamento_'));
process.env.NAVES_DATA = DATOS;
const Terrain = require('../planet_terrain');
const S = require('../salvamento');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const PUERTO = 8215;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const CENTRO = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z]; // el planeta del inicio en el mundo
const PL = Object.assign({}, MUNDO.PRINCIPAL);

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle !== '' ? '   ' + detalle : ''}`);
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
            NAVES_TEST_CAJAS: '1', NAVES_TEST_POSADO: '1', NAVES_SALVAMENTO_PROBABILIDAD: '0.000001' }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'pipe'],
    });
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
function conecta() {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO, { maxPayload: 64 * 1024 * 1024 });
        const est = { token: '', yo: '', nave: null, listas: [], creado: null, res: [], pagos: [], ciudades: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoSalvamento', password: 'BancoSalva123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_init') est.yo = m.playerId;
            if (m.planetCities && m.planetCities[PL.id]) est.ciudades = m.planetCities[PL.id].cities;
            if (m.type === 's_auth_success') { est.token = m.token; resolve({ ws, est }); }
            if (m.type === 's_world_state') est.nave = (m.ships || []).find((n) => n.id === est.yo) || est.nave;
            if (m.type === 's_salvamento') est.listas.push(m.incidentes);
            if (m.type === 's_prueba_salvamento') est.creado = m.incidente;
            if (m.type === 's_salvamento_resultado') est.res.push(m);
            if (m.type === 's_salvamento_pago') est.pagos.push(m);
        });
    });
}
const enMundo = (d, alto) => {
    const r = Terrain.planetSurfaceRadius(d[0], d[1], d[2], PL.radius, PL.terrainSeed, PL.seaLevel) + alto;
    return { x: CENTRO[0] + d[0] * r, y: CENTRO[1] + d[1] * r, z: CENTRO[2] + d[2] * r };
};
const dirDe = (e) => [e.nx, e.ny, e.nz];

(async () => {
    arranca(); await listo(PUERTO);
    const c = await conecta();
    const manda = (o) => c.ws.send(JSON.stringify(o));
    await hasta(() => c.est.nave, 6000);
    const accion = async (id, idx) => {
        const n = c.est.res.length;
        manda({ type: 'c_salvamento_accion', id, idx });
        await hasta(() => c.est.res.length > n, 3000);
        return c.est.res[c.est.res.length - 1] || {};
    };

    console.log('--- Un naufragio');
    manda({ type: 'c_prueba_salvamento', planetId: PL.id, tipo: 'naufragio' });
    await hasta(() => c.est.creado, 4000);
    const inc = c.est.creado;
    comprueba('se crea', !!inc, inc && inc.texto);
    comprueba('y llega en la lista del sistema', await hasta(() => c.est.listas.some((l) => l.some((x) => x.id === inc.id)), 4000));
    const e0 = inc.elementos[0], e1 = inc.elementos[1];

    // Bajarse (el banco puede, sin posarse) lejos del naufrago.
    const lejos = enMundo(dirDe(inc.elementos[2]).map((v, i) => v + (i === 1 ? 0.02 : 0)), 0.5);
    manda(Object.assign({ type: 'c_disembark' }, lejos));
    await espera(500);
    let r = await accion(inc.id, 0);
    comprueba('de lejos no se rescata', r.ok === false && r.motivo === 'lejos', r.motivo);
    manda(Object.assign({ type: 'c_foot_pose' }, enMundo(dirDe(e0), 0.4)));
    await espera(400);
    r = await accion(inc.id, 0);
    comprueba('nadando al lado, si', r.ok === true && r.rescatados === 1, JSON.stringify(r));

    console.log('--- Con la nave amarizada al lado');
    manda({ type: 'c_board' });
    await hasta(() => c.est.nave && !c.est.nave.isOnFoot, 4000);
    manda(Object.assign({ type: 'c_prueba_tp' }, enMundo(dirDe(e1), 4)));
    comprueba('amariza', await hasta(() => c.est.nave && c.est.nave.isLanded && c.est.nave.amarizada, 8000),
        c.est.nave && `${c.est.nave.isLanded} ${c.est.nave.amarizada}`);
    r = await accion(inc.id, 1);
    comprueba('le lanza un cabo', r.ok === true && r.rescatados === 2, JSON.stringify(r));
    comprueba('el estado lo cuenta', await hasta(() => c.est.nave.rescatados === 2, 2000), c.est.nave.rescatados);

    console.log('--- Se cobra en una ciudad');
    const ciudad = (c.est.ciudades || [])[0];
    const creditos0 = c.est.nave.credits;
    const dc = [ciudad.nx, ciudad.ny, ciudad.nz];
    const rd = (ciudad.deckRadius || PL.radius) + 4;
    manda({ type: 'c_prueba_tp', x: CENTRO[0] + dc[0] * rd, y: CENTRO[1] + dc[1] * rd, z: CENTRO[2] + dc[2] * rd });
    comprueba('al posarse en la ciudad, paga', await hasta(() => c.est.pagos.length > 0, 10000), ciudad.name);
    if (!c.est.pagos.length) console.log('       (estado: ' + JSON.stringify({ l: c.est.nave.isLanded, city: c.est.nave.landedCity,
        alt: c.est.nave.altitude, bio: c.est.nave.currentBiome, lm: c.est.nave.landingMode, cm: c.est.nave.climbMode }) + ')');
    const pago = c.est.pagos[0] || {};
    comprueba('por los dos', pago.n === 2 && pago.total === 2 * S.RECOMPENSA_NAUFRAGO, JSON.stringify(pago));
    comprueba('y los creditos suben', await hasta(() => c.est.nave.credits === creditos0 + pago.total, 3000),
        `${creditos0} -> ${c.est.nave.credits}`);
    comprueba('ya no lleva a nadie', await hasta(() => !c.est.nave.rescatados, 2000));

    console.log('--- Un pecio');
    c.est.creado = null;
    manda({ type: 'c_prueba_salvamento', planetId: PL.id, tipo: 'pecio' });
    await hasta(() => c.est.creado, 4000);
    const pe = c.est.creado;
    manda(Object.assign({ type: 'c_disembark' }, enMundo(dirDe(pe.elementos[0]), 0.3)));
    await espera(500);
    r = await accion(pe.id, 0);
    comprueba('registrar da botin', r.ok === true && Array.isArray(r.botin) && r.botin.length > 0, JSON.stringify(r.botin));
    for (const i of [1, 2]) {
        manda(Object.assign({ type: 'c_foot_pose' }, enMundo(dirDe(pe.elementos[i]), 0.3)));
        await espera(300);
        r = await accion(pe.id, i);
    }
    comprueba('registrado entero, se termina', r.ok && r.terminado === true);
    comprueba('y desaparece de la lista', await hasta(() => {
        const l = c.est.listas[c.est.listas.length - 1] || [];
        return !l.some((x) => x.id === pe.id);
    }, 4000));

    c.ws.close(); await mata();
    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch(async (e) => { console.log(e); await mata(); process.exit(1); });
