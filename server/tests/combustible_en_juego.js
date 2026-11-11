/**
 * EL COMBUSTIBLE EN EL JUEGO REAL (server/combustible.js)
 *
 *     node server/tests/combustible_en_juego.js
 *
 * Un servidor de verdad, con datos temporales:
 *   - una ficha de antes del combustible entra con el deposito lleno;
 *   - amarizada en el mar del planeta del inicio con el deposito casi seco, se llena
 *     sola (y el estado dice que reposta del mar);
 *   - en el espacio, sin combustible el salto se rechaza;
 *   - el boost gasta, y seco no empuja;
 *   - con combustible, el salto se cobra.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_combustible_'));
process.env.NAVES_DATA = DATOS;
const Cities = require('../planet_cities');
const Terrain = require('../planet_terrain');
const Mar = require('../mar');
const C = require('../combustible');
const PUERTO = 8211;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const M = require('./_mundo');
const { listo } = M;
const CENTRO = [M.PRINCIPAL.x, M.PRINCIPAL.y, M.PRINCIPAL.z]; // el planeta del inicio en el mundo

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
            // El salto pide morro y velocidad hacia la estrella (salto.js): aqui no se vuela.
            NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }),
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
        const est = { token: '', yo: '', nave: null, saltos: [], mapa: null, sistema: '' };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoDeposito', password: 'BancoDeposito1' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_init') est.yo = m.playerId;
            if (m.type === 's_auth_success') { est.token = m.token; resolve({ ws, est }); }
            if (m.type === 's_world_state') {
                est.sistema = m.systemId;
                est.nave = (m.ships || []).find((n) => n.id === est.yo) || est.nave;
            }
            if (m.type === 's_salto') {
                est.saltos.push(m);
                // Cargado, el motor espera la palanca: se tira enseguida.
                if (m.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
            }
            if (m.type === 's_mapa_galaxia') est.mapa = m;
        });
    });
}
function ficha(token, cambios) {
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    for (const [k, v] of Object.entries(cambios)) {
        if (v === undefined) delete pj.jugadores[token][k];
        else pj.jugadores[token][k] = v;
    }
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
}
const vel = (n) => Math.hypot(n.vx || 0, n.vy || 0, n.vz || 0);

(async () => {
    // Un punto de mar abierto en el planeta del inicio.
    const pl = Object.assign({}, M.PRINCIPAL);
    pl.cities = M.ciudades(pl);
    let mar = null;
    for (let i = 0; i < 4000 && !mar; i++) {
        const z = (i / 4000) * 2 - 1, t = i * 2.399963, s = Math.sqrt(1 - z * z);
        const d = [s * Math.cos(t), z, s * Math.sin(t)];
        if (Mar.discoEnMar(pl, d, 300, 10)) mar = d;
    }
    const rMar = Terrain.planetSurfaceRadius(mar[0], mar[1], mar[2], pl.radius, pl.terrainSeed, pl.seaLevel) + 4;

    console.log('--- Una ficha de antes del combustible');
    arranca(); await listo(PUERTO);
    let c = await conecta();
    const token = c.est.token;
    c.ws.close(); await mata();
    ficha(token, { combustible: undefined, systemId: M.INICIO,
        x: CENTRO[0] + mar[0] * rMar, y: CENTRO[1] + mar[1] * rMar, z: CENTRO[2] + mar[2] * rMar });
    arranca(); await listo(PUERTO);
    c = await conecta();
    await hasta(() => c.est.nave, 5000);
    comprueba('entra con el deposito lleno', c.est.nave && c.est.nave.combustible === 100
        && c.est.nave.combustibleMax === 100, c.est.nave && c.est.nave.combustible);
    c.ws.close(); await mata();

    console.log('--- Amarizada con el deposito casi seco');
    ficha(token, { combustible: 5 });
    arranca(); await listo(PUERTO);
    c = await conecta();
    comprueba('se posa en el agua', await hasta(() => c.est.nave && c.est.nave.isLanded, 8000));
    comprueba('el estado dice que reposta del mar', await hasta(() => c.est.nave.repostando === 'mar', 5000),
        c.est.nave && c.est.nave.repostando);
    const a = c.est.nave.combustible;
    await espera(3000);
    const b = c.est.nave.combustible;
    comprueba('y el deposito sube (unas 2 u/s)', b - a > 4 && b - a < 8, `${a} -> ${b}`);
    comprueba('en un minuto se llena', await hasta(() => c.est.nave.combustible >= 100, 60000), c.est.nave.combustible);
    comprueba('y deja de repostar', await hasta(() => !c.est.nave.repostando, 2000));
    c.ws.close(); await mata();

    console.log('--- En el espacio, sin combustible para saltar');
    // 3 u: menos de lo que gasta una barra de boost (8 s), para vaciarlo
    // sin tener que soltar el boton a recargarla.
    ficha(token, { combustible: 3, x: 20030, y: 0, z: 100 });
    arranca(); await listo(PUERTO);
    c = await conecta();
    const manda = (o) => c.ws.send(JSON.stringify(o));
    await hasta(() => c.est.nave, 5000);
    manda({ type: 'c_mapa_galaxia' });
    await hasta(() => c.est.mapa, 5000);
    const destino = (c.est.mapa.estrellas || []).find((e) => !e.nucleo && e.distancia <= c.est.mapa.rango);
    manda({ type: 'c_salto', destino: destino.id });
    await hasta(() => c.est.saltos.length > 0, 3000);
    const r = c.est.saltos[0] || {};
    comprueba('el salto se rechaza por combustible', r.estado === 'rechazado' && r.motivo === 'sin_combustible'
        && r.necesita === C.COSTE_SALTO, JSON.stringify(r));

    console.log('--- El boost gasta, y seco no empuja');
    for (let i = 0; i < 40; i++) { manda({ type: 'c_flight_input', throttle: 1, boost: true, seq: i + 1 }); await espera(100); }
    const tras4 = c.est.nave.combustible;
    comprueba('cuatro segundos de boost gastan', tras4 < 3 - 4 * C.CONSUMO_BOOST * 0.6, `3 -> ${tras4}`);
    // Adelante y atras a ratos: a velocidad maxima el IFCS deja de empujar y
    // la postcombustion, con razon, deja de gastar.
    for (let i = 40; i < 100; i++) {
        manda({ type: 'c_flight_input', throttle: Math.floor(i / 20) % 2 ? -1 : 1, boost: true, seq: i + 1 });
        await espera(100);
    }
    comprueba('hasta vaciarlo', c.est.nave.combustible < 0.5, c.est.nave.combustible);
    comprueba('y seco el IFCS no da boost', !(c.est.nave.ifcs && c.est.nave.ifcs.boosting));
    const v1 = vel(c.est.nave);
    comprueba('pero se sigue volando', v1 > 5, Math.round(v1) + ' m/s');
    manda({ type: 'c_flight_input', throttle: 0, boost: false, seq: 999 });
    c.ws.close(); await mata();

    console.log('--- Con combustible, el salto se cobra');
    ficha(token, { combustible: 50, x: 20030, y: 0, z: 100 });
    arranca(); await listo(PUERTO);
    c = await conecta();
    await hasta(() => c.est.nave, 5000);
    c.ws.send(JSON.stringify({ type: 'c_salto', destino: destino.id }));
    comprueba('salta', await hasta(() => c.est.saltos.some((s) => s.estado === 'hecho')
        && c.est.sistema === destino.id, 20000), c.est.sistema);
    await hasta(() => c.est.nave && c.est.nave.combustible < 50, 3000);
    comprueba('y cobra lo que cuesta un salto', c.est.nave && Math.abs(c.est.nave.combustible - (50 - C.COSTE_SALTO)) < 0.5,
        c.est.nave && c.est.nave.combustible);
    c.ws.close(); await mata();

    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch(async (e) => { console.log(e); await mata(); process.exit(1); });
