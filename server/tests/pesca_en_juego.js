/**
 * LA PESCA EN EL JUEGO REAL (cardumenes.js y el bloque 1c del bucle)
 *
 *     node server/tests/pesca_en_juego.js
 *
 * Un servidor de verdad, con datos temporales:
 *   - los bancos del planeta del inicio llegan con el sistema y despues se mueven
 *     (s_cardumenes);
 *   - sin red, sobre un banco y a ras de agua no se pesca nada;
 *   - con la red, cada pulso mete peces de la especie del banco en la bodega
 *     y le quita al banco lo mismo;
 *   - con la bodega llena se para y avisa.
 *
 * Para no tener que pilotar en rasante a 20 m/s, el banco pone la velocidad
 * minima a 0 (NAVES_PESCA_VEL_MIN) y deja la nave suspendida a 3 m sobre el
 * banco, moviendo un poco el mando para que no se pose sola.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_pesca_'));
process.env.NAVES_DATA = DATOS;
const Terrain = require('../planet_terrain');
const Economy = require('../economy');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const PUERTO = 8213;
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
            NAVES_TEST_CAJAS: '1', NAVES_PESCA_VEL_MIN: '0' }),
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
        const est = { token: '', yo: '', nave: null, bancos: null, difusiones: [], pulsos: [], avisos: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoPesca', password: 'BancoPesca123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_init') est.yo = m.playerId;
            if (m.type === 's_auth_success') { est.token = m.token; resolve({ ws, est }); }
            if (m.type === 's_world_state') est.nave = (m.ships || []).find((n) => n.id === est.yo) || est.nave;
            if (m.planetCities && m.planetCities[PL.id]) {
                est.bancos = m.planetCities[PL.id].cardumenes;
            }
            if (m.type === 's_cardumenes' && m.planetId === PL.id) est.difusiones.push(m.bancos);
            if (m.type === 's_pesca_pulso' && m.pescadorId === est.yo) est.pulsos.push(m);
            if (m.type === 's_mining_halted') est.avisos.push(m.motivo);
        });
    });
}
function ficha(token, cambios) {
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[token], cambios);
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
}
const sobre = (b, alto) => {
    const r = Terrain.planetSurfaceRadius(b.nx, b.ny, b.nz, PL.radius, PL.terrainSeed, PL.seaLevel) + alto;
    return { x: CENTRO[0] + b.nx * r, y: CENTRO[1] + b.ny * r, z: CENTRO[2] + b.nz * r };
};
// Mantiene la nave suspendida: un poco de mando lateral, a un lado y al otro,
// para que no cuente como "quieta" y se pose.
function suspende(c, segundos) {
    return (async () => {
        for (let i = 0; i < segundos * 10; i++) {
            c.ws.send(JSON.stringify({ type: 'c_flight_input', strafe: (Math.floor(i / 10) % 2 ? 0.06 : -0.06), seq: i + 1 }));
            await espera(100);
        }
    })();
}

(async () => {
    arranca(); await listo(PUERTO);
    let c = await conecta();
    const token = c.est.token;
    c.ws.close(); await mata();
    ficha(token, { systemId: MUNDO.INICIO, x: 20030, y: 0, z: 100, modulos: {} });

    console.log('--- Los bancos llegan y nadan');
    arranca(); await listo(PUERTO);
    c = await conecta();
    await hasta(() => c.est.bancos, 8000);
    const bancos = c.est.bancos || [];
    comprueba('llegan con el sistema', bancos.length > 0, bancos.map((b) => b.especie).join(', '));
    await hasta(() => c.est.difusiones.length >= 2, 14000);
    const ultimo = c.est.difusiones[c.est.difusiones.length - 1] || [];
    const mismo = ultimo.find((b) => b.id === bancos[0].id);
    const movido = mismo ? Math.acos(Math.min(1, mismo.nx * bancos[0].nx + mismo.ny * bancos[0].ny
        + mismo.nz * bancos[0].nz)) * PL.radius : 0;
    comprueba('y se cuentan moviendose', movido > 2, movido.toFixed(1) + ' m');

    console.log('--- Sin red no se pesca');
    // El banco mas grande, para que no se agote en mitad de la prueba.
    // (Cada arranque los pone en otro sitio: siempre los de la conexion de ahora.)
    const objetivo = () => (c.est.difusiones[c.est.difusiones.length - 1] || c.est.bancos)
        .slice().sort((a, b) => b.restante - a.restante)[0];
    let b = objetivo();
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_prueba_tp' }, sobre(b, 3))));
    await suspende(c, 5);
    comprueba('sobre el banco, a ras de agua', c.est.nave && c.est.nave.altitude <= 8 && !c.est.nave.isLanded,
        c.est.nave && c.est.nave.altitude + ' m, ' + c.est.nave.currentBiome);
    comprueba('pero sin red, nada', c.est.pulsos.length === 0, c.est.pulsos.length);
    c.ws.close(); await mata();

    console.log('--- Con la red');
    ficha(token, { modulos: { red: 1 }, cargoHold: {} });
    arranca(); await listo(PUERTO);
    c = await conecta();
    await hasta(() => c.est.bancos, 8000);
    b = objetivo();
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_prueba_tp' }, sobre(b, 3))));
    await suspende(c, 8);
    const pulsos = c.est.pulsos;
    comprueba('entran peces', pulsos.length >= 3, pulsos.length + ' pulsos');
    const p0 = pulsos[0] || {};
    comprueba('de la especie del banco', p0.especie === b.especie && p0.bancoId === b.id, p0.especie);
    const total = pulsos.reduce((a, p) => a + p.extraida, 0);
    comprueba('y estan en la bodega', c.est.nave && (c.est.nave.cargoHold || {})[b.especie] === total,
        JSON.stringify(c.est.nave && c.est.nave.cargoHold));
    const ultimoPulso = pulsos[pulsos.length - 1] || {};
    comprueba('al banco le quedan menos', ultimoPulso.restante === b.restante - total, `${b.restante} -> ${ultimoPulso.restante}`);
    comprueba('el sonar dice que pesca', c.est.nave && c.est.nave.pesca === 'pescando', c.est.nave && c.est.nave.pesca);

    console.log('--- Con el cable: a 20 m tambien');
    b = objetivo();
    c.est.pulsos = [];
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_prueba_tp' }, sobre(b, 20))));
    await suspende(c, 6);
    comprueba('a 20 m del agua entran peces', c.est.pulsos.length >= 2,
        c.est.pulsos.length + ' pulsos a ' + (c.est.nave && Math.round(c.est.nave.altitude)) + ' m');
    c.est.pulsos = [];
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_prueba_tp' }, sobre(b, 60))));
    await suspende(c, 4);
    comprueba('a 60 m, no', c.est.pulsos.length === 0 && c.est.nave && c.est.nave.pesca === 'alto',
        c.est.pulsos.length + ' pulsos, sonar ' + (c.est.nave && c.est.nave.pesca));

    console.log('--- Al pairo');
    b = objetivo();
    c.est.pulsos = [];
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_prueba_tp' }, sobre(b, 30))));
    // Soltar los mandos: el ultimo empujon lateral de suspende() la despegaria.
    c.ws.send(JSON.stringify({ type: 'c_flight_release' }));
    await espera(600);
    c.ws.send(JSON.stringify({ type: 'c_land' }));
    await hasta(() => c.est.nave && c.est.nave.amarizada, 15000);
    comprueba('amarizada sobre el banco', !!(c.est.nave && c.est.nave.amarizada), c.est.nave && c.est.nave.currentBiome);
    c.est.pulsos = [];
    await espera(9000);
    comprueba('al pairo entran peces, mas despacio', c.est.pulsos.length >= 1 && c.est.pulsos.length <= 3,
        c.est.pulsos.length + ' pulsos en 9 s');
    comprueba('y el sonar lo dice', c.est.nave && c.est.nave.pesca === 'pairo', c.est.nave && c.est.nave.pesca);

    console.log('--- Bodega llena');
    // Se llena la bodega con lo que haya hueco, de Feldespato, y se sigue pescando.
    const hueco = Economy.unitsThatFit(c.est.nave.cargoHold, c.est.nave.cargoCapacity);
    c.ws.close(); await mata();
    const dentro = Object.values(c.est.nave.cargoHold || {}).reduce((a, n) => a + n, 0);
    ficha(token, { cargoHold: { Feldespato: hueco + dentro } });
    arranca(); await listo(PUERTO);
    c = await conecta();
    await hasta(() => c.est.bancos, 8000);
    b = objetivo();
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_prueba_tp' }, sobre(b, 3))));
    await suspende(c, 5);
    comprueba('con la bodega llena no entra nada', c.est.pulsos.length === 0, c.est.pulsos.length);
    comprueba('y avisa', c.est.avisos.includes('bodega_llena'), c.est.avisos.join(','));
    c.ws.close(); await mata();

    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch(async (e) => { console.log(e); await mata(); process.exit(1); });
