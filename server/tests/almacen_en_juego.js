/**
 * ALMACEN CONTRA UN SERVIDOR DE VERDAD:  node server/tests/almacen_en_juego.js
 *
 * Cercania real (NAVES_TEST_POSADO solo evita aterrizar), un mineral
 * sembrado en la ficha del piloto, y comprueba:
 *   - guardar / sacar por la red, con la bodega y el almacen coherentes;
 *   - lejos de la casa, o desde la nave, se rechaza;
 *   - el almacen es PRIVADO: un extrano no lo ve ni recibe ningun token;
 *   - todo sobrevive a un reinicio del servidor, y la ficha del piloto y la
 *     casa suman siempre lo mismo (nada se duplica ni se pierde).
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8095;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_almacen_'));
let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let servidor = null;
function arranca() {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1' });
    delete env.NAVES_DECO_SIN_CERCANIA;
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: 'ignore' });
}
const mata = () => new Promise((res) => { if (!servidor) return res(); servidor.on('exit', () => setTimeout(res, 300)); servidor.kill(); servidor = null; });

function conecta(nombre, token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { token: '', planeta: null, res: [], crudos: [], casas: [], yo: null };
        ws.on('open', () => ws.send(JSON.stringify(Object.assign({ type: 'c_auth', name: nombre, password: 'BancoDeco123' }, token ? { token } : {}))));
        ws.on('message', (b) => {
            const t = b.toString(); const m = JSON.parse(t);
            est.crudos.push(t);
            if (m.type === 's_auth_success') est.token = m.token;
            if (m.type === 's_world_state') {
                const p = (m.ships || []).find((s) => s.id === M.PRINCIPAL.id); if (p) est.planeta = p;
                const yo = (m.ships || []).find((s) => s.name === nombre); if (yo) est.yo = yo;
            }
            if (m.type === 's_housing_list') est.casas = Object.values(m.planetCities || {}).flatMap((p) => p.houses || []);
            if (m.type === 's_home_result') est.res.push(m);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, est }), 1800);
    });
}
async function pide(c, msg) {
    const n = c.est.res.length;
    c.ws.send(JSON.stringify(msg));
    for (let i = 0; i < 40; i++) { await espera(50); if (c.est.res.length > n) return c.est.res[c.est.res.length - 1]; }
    return null;
}
const lee = (f) => JSON.parse(fs.readFileSync(path.join(DATOS, f), 'utf8'));
// Una parcela de verdad en el planeta del sistema de inicio (_mundo.js).
const M = require('./_mundo');
const PARCELA = M.parcela();
const CASA = { id: 'casa_A', ownerName: 'Almacenista', systemId: M.INICIO, planetId: M.PRINCIPAL.id,
    nx: PARCELA.nx, ny: PARCELA.ny, nz: PARCELA.nz, platformRadius: PARCELA.platformRadius, talud: PARCELA.talud,
    deckRadius: PARCELA.deckRadius, baseRadius: PARCELA.baseRadius, seed: 1, nivel: 1, objetos: [], almacen: {} };

(async () => {
    arranca(); await listo(PUERTO);
    let c = await conecta('Almacenista'); const token = c.est.token; c.ws.close();
    let ext = await conecta('Extrano'); const tokE = ext.est.token; ext.ws.close();
    await espera(400); await mata();

    const p = lee('players.json');
    p.jugadores[token].cargoHold = { Feldespato: 15, Corindón: 4, 'Agua Pesada': 0, Piroxeno: 0 };
    p.jugadores[token].cargoCapacity = 5000;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(p));
    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [Object.assign({ ownerToken: token }, CASA)] }));

    arranca(); await listo(PUERTO);
    c = await conecta('Almacenista', token);
    const P = c.est.planeta;
    const pose = (dx) => ({ x: P.x + CASA.nx * CASA.deckRadius + dx, y: P.y + CASA.ny * CASA.deckRadius, z: P.z + CASA.nz * CASA.deckRadius,
        headingX: 0, headingY: 0, headingZ: 1, upX: CASA.nx, upY: CASA.ny, upZ: CASA.nz });
    const suma = (r) => Object.values(r.cargoHold).reduce((a, b) => a + b, 0) + Object.values(r.almacen).reduce((a, b) => a + b, 0);

    console.log('--- Permisos ---');
    let r = await pide(c, { type: 'c_home_store', item: 'Feldespato', cantidad: 5 });
    comprueba('desde la nave no', r && !r.ok && r.motivo === 'no_estas_a_pie', r && r.motivo);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_disembark', escala: 1 }, pose(3)))); await espera(200);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_foot_pose' }, pose(300)))); await espera(200);
    r = await pide(c, { type: 'c_home_store', item: 'Feldespato', cantidad: 5 });
    comprueba('a 300 m no', r && !r.ok && r.motivo === 'estas_lejos', r && r.motivo);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_foot_pose' }, pose(6)))); await espera(200);

    console.log('--- Guardar y sacar por la red ---');
    r = await pide(c, { type: 'c_home_store', item: 'Feldespato', cantidad: 10 });
    comprueba('guarda 10', r && r.ok && r.movido === 10 && r.almacen.Feldespato === 10 && r.cargoHold.Feldespato === 5, JSON.stringify(r && r.almacen));
    r = await pide(c, { type: 'c_home_store', item: 'Corindón', cantidad: 1e9 });
    comprueba('"todo" de Corindón', r && r.ok && r.movido === 4 && r.almacen.Corindón === 4 && r.cargoHold.Corindón === 0);
    r = await pide(c, { type: 'c_home_store', item: 'Oro', cantidad: 1 });
    comprueba('un mineral inventado se rechaza', r && !r.ok && r.motivo === 'objeto_desconocido');
    r = await pide(c, { type: 'c_home_take', item: 'Feldespato', cantidad: 4 });
    comprueba('saca 4', r && r.ok && r.movido === 4 && r.almacen.Feldespato === 6 && r.cargoHold.Feldespato === 9);
    comprueba('total conservado (19)', r && suma(r) === 19, String(r && suma(r)));
    const disco = lee('viviendas.json').casas[0].almacen;
    comprueba('la casa lo tiene en disco', disco.Feldespato === 6 && disco.Corindón === 4, JSON.stringify(disco));
    const ficha = lee('players.json').jugadores[token].cargoHold;
    comprueba('y la ficha del piloto tambien', ficha.Feldespato === 9 && ficha.Corindón === 0, JSON.stringify(ficha));

    console.log('--- Privacidad ---');
    ext = await conecta('Extrano', tokE);
    const casaVista = ext.est.casas.find((h) => h.id === 'casa_A');
    comprueba('un extrano ve la casa', !!casaVista);
    comprueba('pero no su almacen', casaVista && !('almacen' in casaVista));
    comprueba('ni ningun token', !ext.est.crudos.some((t) => t.includes(token)));
    ext.ws.send(JSON.stringify({ type: 'c_home_take', item: 'Feldespato', cantidad: 6 })); await espera(300);
    const rx = ext.est.res[ext.est.res.length - 1];
    comprueba('y no puede sacar nada', rx && !rx.ok && (rx.motivo === 'no_es_tuya' || rx.motivo === 'no_tienes_casa'), rx && rx.motivo);
    ext.ws.close();

    console.log('--- Reinicio del servidor ---');
    c.ws.close(); await espera(400); await mata();
    arranca(); await listo(PUERTO);
    c = await conecta('Almacenista', token);
    const mia = c.est.casas.find((h) => h.id === 'casa_A');
    comprueba('el almacen sigue ahi al reconectar', mia && mia.mio && mia.almacen && mia.almacen.Feldespato === 6 && mia.almacen.Corindón === 4, JSON.stringify(mia && mia.almacen));
    comprueba('y la bodega tambien', c.est.yo && c.est.yo.cargoHold.Feldespato === 9, JSON.stringify(c.est.yo && c.est.yo.cargoHold));
    c.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.message); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
