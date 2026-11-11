/**
 * LOS GIGANTES GASEOSOS EN EL JUEGO REAL (server/gas.js)
 *
 *     node server/tests/gas_en_juego.js
 *
 * Un servidor de verdad, con datos temporales, sobre el gaseoso de G-3_-1:
 *   - posada en la cubierta de una refineria flotante: es una ciudad para el
 *     mercado (vende sifon, reposta barato, compra el gas);
 *   - fuera de la plataforma, la nave baja por las nubes (ya no se queda en
 *     la capa como sobre un suelo) y no se posa en ellas;
 *   - con el sifon recoge; sin el, nada;
 *   - el mapa marca el helio y el salto largo lo pide y lo cobra.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_gas_'));
process.env.NAVES_DATA = DATOS;
const Galaxia = require('../galaxia');
const Receta = require('../receta_planeta');
const Cities = require('../planet_cities');
const Gas = require('../gas');
const Salto = require('../juego/salto');
const PUERTO = 8213;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const SISTEMA = 'G-3_-1';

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
        const est = { token: '', yo: '', nave: null, saltos: [], mapa: null, tratos: [], ciudades: {} };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoGas', password: 'BancoGas123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_init') { est.yo = m.playerId; Object.assign(est.ciudades, m.planetCities || {}); }
            if (m.type === 's_system_changed') Object.assign(est.ciudades, m.planetCities || {});
            if (m.type === 's_auth_success') { est.token = m.token; resolve({ ws, est }); }
            if (m.type === 's_world_state') est.nave = (m.ships || []).find((n) => n.id === est.yo) || est.nave;
            if (m.type === 's_salto') {
                est.saltos.push(m);
                // Cargado, el motor espera la palanca: se tira enseguida.
                if (m.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
            }
            if (m.type === 's_mapa_galaxia') est.mapa = m;
            if (m.type === 's_trade_result') est.tratos.push(m);
        });
    });
}
function ficha(token, cambios) {
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[token], cambios);
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
}

(async () => {
    const ent = Galaxia.definicion(SISTEMA).entities.find((e) => e.type === 'planet'
        && Receta.receta(e.receta).familia === 'gaseoso');
    const pl = Receta.expande(ent);
    const gaseras = Cities.generateGaseras({ id: pl.id, radius: pl.radius, terrainSeed: pl.terrainSeed });
    const g = gaseras[0];
    const sobre = (dir, r) => ({ x: pl.x + dir[0] * r, y: pl.y + dir[1] * r, z: pl.z + dir[2] * r });
    const dirG = [g.nx, g.ny, g.nz];
    fs.writeFileSync(path.join(DATOS, 'galaxia.json'), JSON.stringify({ version: 1, visitados: [SISTEMA] }));

    arranca(); await listo(PUERTO);
    let c = await conecta();
    const token = c.est.token;
    c.ws.close(); await mata();

    console.log('--- Posada en una refineria flotante');
    ficha(token, Object.assign({ systemId: SISTEMA, credits: 20000, combustible: 10,
        cargoHold: { 'Hidrógeno': 6, 'Helio-3': 4 } }, sobre(dirG, g.deckRadius + 6)));
    arranca(); await listo(PUERTO);
    c = await conecta();
    const manda = (o) => c.ws.send(JSON.stringify(o));
    comprueba('el servidor manda sus refinerias', await hasta(() => (c.est.ciudades[pl.id] || {}).cities, 5000)
        && c.est.ciudades[pl.id].cities.every((ci) => ci.flotante), (c.est.ciudades[pl.id] || { cities: [] }).cities.length);
    comprueba('se posa en la cubierta', await hasta(() => c.est.nave && c.est.nave.isLanded, 10000));
    const trato = async (o) => {
        const n = c.est.tratos.length;
        manda(o);
        await hasta(() => c.est.tratos.length > n, 4000);
        return c.est.tratos[c.est.tratos.length - 1] || {};
    };
    let r = await trato({ type: 'c_repostar' });
    // A la mitad que en una refineria de tierra (factor 0,7): aqui es 0,35.
    comprueba('reposta, y barato', r.ok && r.total <= Math.ceil(r.unidades * 3 * 0.36), `${r.unidades} u por ${r.total}`);
    r = await trato({ type: 'c_buy_module', modulo: 'sifon' });
    comprueba('vende el sifon', r.ok && r.modulo === 'sifon', r.reason || r.total);
    r = await trato({ type: 'c_buy_module', modulo: 'motor' });
    comprueba('pero no motores', !r.ok, r.reason);
    r = await trato({ type: 'c_sell_cargo', ore: 'Hidrógeno' });
    comprueba('compra el hidrogeno', r.ok && r.total > 0, r.total);
    comprueba('y deja el helio en la bodega', await hasta(() => (c.est.nave.cargoHold || {})['Helio-3'] === 4, 2000));
    c.ws.close(); await mata();

    console.log('--- Fuera de la plataforma: a las nubes');
    const lejos = [Math.cos(0.12) * g.nx - Math.sin(0.12) * g.nz, g.ny, Math.sin(0.12) * g.nx + Math.cos(0.12) * g.nz];
    const ll = Math.hypot(...lejos);
    const dirN = lejos.map((v) => v / ll);
    // Con el sifon puesto en la ficha: el servidor guarda la compra a su ritmo, y
    // el banco lo mata antes.
    ficha(token, Object.assign({ modulos: { sifon: 1 } }, sobre(dirN, Gas.radioNubes(pl) - 250)));
    arranca(); await listo(PUERTO);
    c = await conecta();
    comprueba('dentro de las nubes, sin posarse', await hasta(() => c.est.nave && c.est.nave.gasProf > 100, 8000)
        && !c.est.nave.isLanded, c.est.nave && c.est.nave.gasProf);
    comprueba('el sifon recoge', await hasta(() => c.est.nave.gasEstado === 'recogiendo', 4000), c.est.nave.gasEstado);
    const h0 = (c.est.nave.cargoHold || {})['Hidrógeno'] || 0;
    comprueba('entra hidrogeno', await hasta(() => ((c.est.nave.cargoHold || {})['Hidrógeno'] || 0) > h0, 9000));
    comprueba('el bioma dice que esta dentro', /Dentro de las nubes/.test(c.est.nave.currentBiome || ''), c.est.nave.currentBiome);
    comprueba('la altitud que se publica es cero, no la del fondo', c.est.nave.altitude === 0, c.est.nave.altitude);

    console.log('--- El salto largo');
    // A la estacion: fuera de toda atmosfera.
    c.ws.close(); await mata();
    ficha(token, { x: 0, y: 20, z: 160, combustible: 100, cargoHold: { 'Helio-3': 3 } });
    arranca(); await listo(PUERTO);
    c = await conecta();
    const manda2 = (o) => c.ws.send(JSON.stringify(o));
    await hasta(() => c.est.nave, 5000);
    manda2({ type: 'c_mapa_galaxia' });
    await hasta(() => c.est.mapa, 5000);
    const m = c.est.mapa || {};
    comprueba('el mapa trae el alcance con helio', m.rangoHelio > m.rango && m.helio === 3 && m.helioPorAl > 0,
        `${m.rango} / ${m.rangoHelio}, ${m.helio} de helio`);
    const largo = (m.estrellas || []).filter((e) => e.distancia > m.rango + 0.2 && e.distancia <= m.rangoHelio)
        .sort((a, b) => a.distancia - b.distancia);
    const caro = largo.find((e) => Salto.helioPara(e.distancia) > 3);
    manda2({ type: 'c_salto', destino: caro.id });
    await hasta(() => c.est.saltos.length > 0, 3000);
    let s = c.est.saltos[0] || {};
    comprueba('sin bastante helio, rechazado', s.estado === 'rechazado' && s.motivo === 'sin_helio',
        `${caro.id} a ${caro.distancia} pide ${s.necesita}`);
    const barato = largo.find((e) => Salto.helioPara(e.distancia) <= 3);
    c.est.saltos = [];
    manda2({ type: 'c_salto', destino: barato.id });
    await hasta(() => c.est.saltos.length > 0, 3000);
    s = c.est.saltos[0] || {};
    comprueba('con helio de sobra, se carga', s.estado === 'cargando' && s.helio === Salto.helioPara(barato.distancia),
        `${barato.id} a ${barato.distancia}, ${s.helio} de helio`);
    // Cargar el sistema de destino (planeta de 70-100 km) lleva ~10 s.
    comprueba('y salta', await hasta(() => c.est.saltos.some((x) => x.estado === 'hecho'), 45000));
    comprueba('quemando el helio', await hasta(() => c.est.nave && ((c.est.nave.cargoHold || {})['Helio-3'] || 0)
        === 3 - Salto.helioPara(barato.distancia), 4000), (c.est.nave.cargoHold || {})['Helio-3']);
    c.ws.close(); await mata();

    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})();
