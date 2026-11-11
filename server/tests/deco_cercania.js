/**
 * LA CERCANIA REAL: a pie y cerca de la casa se puede amueblar, lejos no.
 *
 *     node server/tests/deco_cercania.js
 *
 * Sin NAVES_DECO_SIN_CERCANIA: el servidor mide la distancia entre la pose
 * a pie que manda el cliente (coordenadas de mundo, como en el juego) y la
 * casa, usando la posicion REAL del planeta que el propio servidor difunde.
 * NAVES_TEST_POSADO=1 solo evita tener que aterrizar de verdad.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8096;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// Las parcelas de las casas: de verdad, en el planeta del sistema de inicio (_mundo.js).
const MUNDO_CASAS = require('./_mundo');
const parcelaCasa = (k) => { const p = MUNDO_CASAS.parcela(MUNDO_CASAS.PRINCIPAL, k);
    return { systemId: MUNDO_CASAS.INICIO, planetId: MUNDO_CASAS.PRINCIPAL.id, nx: p.nx, ny: p.ny, nz: p.nz,
        platformRadius: p.platformRadius, talud: p.talud, deckRadius: p.deckRadius, baseRadius: p.baseRadius }; };
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_cerca_'));
let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let servidor = null;
function arranca() {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1', NAVES_DECO_TODO: '1' });
    delete env.NAVES_DECO_SIN_CERCANIA;
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: 'ignore' });
}
const mata = () => new Promise((res) => { if (!servidor) return res(); servidor.on('exit', () => setTimeout(res, 300)); servidor.kill(); servidor = null; });

function conecta(token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { token: '', planeta: null, res: [] };
        ws.on('open', () => ws.send(JSON.stringify(Object.assign({ type: 'c_auth', name: 'Cerca', password: 'BancoDeco123' }, token ? { token } : {}))));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_auth_success') est.token = m.token;
            if (m.type === 's_world_state') {
                const p = (m.ships || []).find((s) => s.id === MUNDO_CASAS.PRINCIPAL.id);
                if (p) est.planeta = p;
            }
            if (m.type === 's_deco_result') est.res.push(m);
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

(async () => {
    arranca(); await listo(PUERTO);
    let c = await conecta(); const token = c.est.token; c.ws.close(); await mata();
    const casa = { id: 'casa_C', ownerToken: token, ownerName: 'Cerca', ...parcelaCasa(0),
        
        seed: 1, nivel: 1, objetos: [], createdAt: Date.now() };
    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [casa] }));
    arranca(); await listo(PUERTO);
    c = await conecta(token);
    const P = c.est.planeta;
    comprueba('el servidor difunde la posicion del planeta', !!P && Number.isFinite(P.x), P ? P.x + ',' + P.y + ',' + P.z : 'no');
    if (!P) return fin();
    const pose = (dx) => ({ x: P.x + casa.nx * casa.deckRadius + dx, y: P.y + casa.ny * casa.deckRadius, z: P.z + casa.nz * casa.deckRadius,
        headingX: 0, headingY: 0, headingZ: 1, upX: casa.nx, upY: casa.ny, upZ: casa.nz });

    let r = await pide(c, { type: 'c_deco_place', tipo: 'mesa', x: 2, z: 0.5, giro: 0 });
    comprueba('en la nave no se puede', r && !r.ok && r.motivo === 'no_estas_a_pie', r && r.motivo);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_disembark', escala: 1 }, pose(3)))); await espera(200);
    r = await pide(c, { type: 'c_deco_place', tipo: 'mesa', x: 2, z: 0.5, giro: 0 });
    comprueba('a pie junto a la casa si', r && r.ok, JSON.stringify(r && (r.motivo || r.obj)));
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_foot_pose' }, pose(400)))); await espera(200);
    r = await pide(c, { type: 'c_deco_place', tipo: 'sofa', x: -2, z: -1, giro: 0 });
    comprueba('a 400 m no', r && !r.ok && r.motivo === 'estas_lejos', r && r.motivo);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_foot_pose' }, pose(10)))); await espera(200);
    r = await pide(c, { type: 'c_deco_place', tipo: 'sofa', x: -2, z: -1, giro: 0 });
    comprueba('de vuelta cerca, si', r && r.ok, JSON.stringify(r && r.motivo));
    c.ws.send(JSON.stringify({ type: 'c_board' })); await espera(200);
    r = await pide(c, { type: 'c_deco_remove', id: r && r.obj ? r.obj.id : 'x' });
    comprueba('al subir a la nave no', r && !r.ok && r.motivo === 'no_estas_a_pie', r && r.motivo);
    fin();
})().catch((e) => { console.log('ERROR ' + e.message); fallos++; fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
