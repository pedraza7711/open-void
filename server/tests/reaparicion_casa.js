/**
 * REAPARECER EN CASA:  node server/tests/reaparicion_casa.js
 *
 * Servidor propio con NAVES_TEST_MUERTE=1 (deja matarse a uno mismo sin
 * pelear). Comprueba que:
 *   - por defecto se reaparece junto a la estacion, como siempre;
 *   - con la opcion activada se reaparece POSADO a unos 15 m de la casa;
 *   - solo el dueño puede elegirlo, y es privado (no lo ve un extraño);
 *   - sobrevive a un reinicio del servidor;
 *   - tras reaparecer en casa la nave sigue viva y obedece.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8094;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// Las parcelas de las casas: de verdad, en el planeta del sistema de inicio (_mundo.js).
const MUNDO_CASAS = require('./_mundo');
const parcelaCasa = (k) => { const p = MUNDO_CASAS.parcela(MUNDO_CASAS.PRINCIPAL, k);
    return { systemId: MUNDO_CASAS.INICIO, planetId: MUNDO_CASAS.PRINCIPAL.id, nx: p.nx, ny: p.ny, nz: p.nz,
        platformRadius: p.platformRadius, talud: p.talud, deckRadius: p.deckRadius, baseRadius: p.baseRadius }; };
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_reap_'));
let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let servidor = null;
function arranca() {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_MUERTE: '1' });
    delete env.NAVES_TEST_POSADO;
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: 'ignore' });
}
const mata = () => new Promise((res) => { if (!servidor) return res(); servidor.on('exit', () => setTimeout(res, 300)); servidor.kill(); servidor = null; });

function conecta(nombre, token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { token: '', planeta: null, yo: null, casas: [], respawns: [], sets: [], crudos: [] };
        ws.on('open', () => ws.send(JSON.stringify(Object.assign({ type: 'c_auth', name: nombre, password: 'BancoDeco123' }, token ? { token } : {}))));
        ws.on('message', (b) => {
            const t = b.toString(); const m = JSON.parse(t);
            est.crudos.push(t);
            if (m.type === 's_auth_success') est.token = m.token;
            if (m.type === 's_world_state') {
                const p = (m.ships || []).find((s) => s.id === MUNDO_CASAS.PRINCIPAL.id); if (p) est.planeta = p;
                const yo = (m.ships || []).find((s) => s.name === nombre); if (yo) est.yo = yo;
            }
            if (m.type === 's_housing_list') est.casas = Object.values(m.planetCities || {}).flatMap((p) => p.houses || []);
            if (m.type === 's_respawn') est.respawns.push(m);
            if (m.type === 's_home_respawn') est.sets.push(m);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, est }), 1800);
    });
}
async function espera_(cond, ms) { const t0 = Date.now(); while (Date.now() - t0 < ms) { if (cond()) return true; await espera(100); } return cond(); }
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z);
const CASA = { id: 'casa_R', ownerName: 'Reaparece', ...parcelaCasa(0),
     seed: 1, nivel: 1, objetos: [], almacen: {} };

async function muere(c) {
    const n = c.est.respawns.length;
    c.ws.send(JSON.stringify({ type: 'c_test_kill' }));
    return espera_(() => c.est.respawns.length > n, 15000);
}

(async () => {
    arranca(); await listo(PUERTO);
    let c = await conecta('Reaparece'); const token = c.est.token; c.ws.close();
    let ext = await conecta('Extrano'); const tokE = ext.est.token; ext.ws.close();
    await espera(400); await mata();
    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [Object.assign({ ownerToken: token }, CASA)] }));

    arranca(); await listo(PUERTO);
    c = await conecta('Reaparece', token);
    const P = c.est.planeta;
    // La cota de la cubierta, la que manda el servidor: al arrancar reasienta
    // la casa sobre el terreno de ahora (viviendas.reasienta), y la sembrada
    // es de un terreno anterior.
    const casaSrv = c.est.casas.find((h) => h.id === 'casa_R') || CASA;
    const deck = casaSrv.deckRadius || CASA.deckRadius;
    const casaPos = { x: P.x + CASA.nx * deck, y: P.y + CASA.ny * deck, z: P.z + CASA.nz * deck };
    comprueba('la opcion viene desactivada', (c.est.casas.find((h) => h.id === 'casa_R') || {}).reaparecer === false);

    console.log('--- Por defecto: junto a la estacion ---');
    comprueba('muere y reaparece', await muere(c));
    let rr = c.est.respawns[c.est.respawns.length - 1];
    await espera(500);
    comprueba('en la estacion', rr && rr.enCasa === false && rr.stationName !== '', JSON.stringify(rr && [rr.enCasa, rr.stationName]));
    comprueba('lejos de la casa', c.est.yo && dist(c.est.yo, casaPos) > 500, String(c.est.yo && Math.round(dist(c.est.yo, casaPos))));

    console.log('--- Elegir reaparecer en casa ---');
    c.ws.send(JSON.stringify({ type: 'c_home_respawn', valor: true })); await espera(400);
    comprueba('el servidor acepta', c.est.sets.length === 1 && c.est.sets[0].ok && c.est.sets[0].valor === true);
    ext = await conecta('Extrano', tokE);
    ext.ws.send(JSON.stringify({ type: 'c_home_respawn', valor: true })); await espera(400);
    comprueba('un extraño no puede (no tiene casa)', ext.est.sets.length === 1 && !ext.est.sets[0].ok && ext.est.sets[0].motivo === 'no_tienes_casa');
    const vista = ext.est.casas.find((h) => h.id === 'casa_R');
    comprueba('y no ve la opcion de tu casa', vista && !('reaparecer' in vista));
    ext.ws.close();
    comprueba('queda en disco', JSON.parse(fs.readFileSync(path.join(DATOS, 'viviendas.json'), 'utf8')).casas[0].reaparecer === true);

    console.log('--- Ahora reaparece en casa ---');
    comprueba('muere y reaparece', await muere(c));
    rr = c.est.respawns[c.est.respawns.length - 1];
    await espera(700);
    comprueba('el aviso dice que es en casa', rr && rr.enCasa === true);
    comprueba('a unos 15 m de la casa', c.est.yo && Math.abs(dist(c.est.yo, casaPos) - 15) < 3, String(c.est.yo && dist(c.est.yo, casaPos).toFixed(1)));
    comprueba('posado', c.est.yo && c.est.yo.isLanded === true);
    comprueba('con vida', c.est.yo && c.est.yo.hull > 0);

    console.log('--- Sobrevive a un reinicio ---');
    c.ws.close(); await espera(400); await mata();
    arranca(); await listo(PUERTO);
    c = await conecta('Reaparece', token);
    comprueba('sigue activada', (c.est.casas.find((h) => h.id === 'casa_R') || {}).reaparecer === true);
    comprueba('y se puede volver a desactivar', await (async () => {
        c.ws.send(JSON.stringify({ type: 'c_home_respawn', valor: false })); await espera(400);
        return c.est.sets.length === 1 && c.est.sets[0].valor === false;
    })());
    comprueba('muere y vuelve a la estacion', await muere(c) && c.est.respawns[c.est.respawns.length - 1].enCasa === false);
    c.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.message); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
