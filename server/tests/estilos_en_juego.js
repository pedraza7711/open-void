/**
 * ESTILOS DE CASA CONTRA UN SERVIDOR DE VERDAD:  node server/tests/estilos_en_juego.js
 *
 * Cambiar el estilo de la casa por la red: solo el dueño, a pie y cerca; se cobra; se avisa a
 * todo el sistema (es publico, como la casa); sobrevive a un reinicio; y la vista previa de
 * comprar trae el precio de cada estilo.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8092;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// Las parcelas de las casas: de verdad, en el planeta del sistema de inicio (_mundo.js).
const MUNDO_CASAS = require('./_mundo');
const parcelaCasa = (k) => { const p = MUNDO_CASAS.parcela(MUNDO_CASAS.PRINCIPAL, k);
    return { systemId: MUNDO_CASAS.INICIO, planetId: MUNDO_CASAS.PRINCIPAL.id, nx: p.nx, ny: p.ny, nz: p.nz,
        platformRadius: p.platformRadius, talud: p.talud, deckRadius: p.deckRadius, baseRadius: p.baseRadius }; };
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_estilos_'));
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
        const est = { token: '', planeta: null, res: [], avisos: [], previews: [], casas: [] };
        ws.on('open', () => ws.send(JSON.stringify(Object.assign({ type: 'c_auth', name: nombre, password: 'BancoDeco123' }, token ? { token } : {}))));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_auth_success') est.token = m.token;
            if (m.type === 's_world_state') { const p = (m.ships || []).find((s) => s.id === MUNDO_CASAS.PRINCIPAL.id); if (p) est.planeta = p; }
            if (m.type === 's_housing_style_result') est.res.push(m);
            if (m.type === 's_housing_style') est.avisos.push(m);
            if (m.type === 's_housing_preview') est.previews.push(m);
            if (m.type === 's_housing_list') est.casas = Object.values(m.planetCities || {}).flatMap((p) => p.houses || []);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, est }), 1800);
    });
}
async function pide(c, msg, cola) {
    const l = cola === 'previews' ? c.est.previews : c.est.res;
    const n = l.length;
    c.ws.send(JSON.stringify(msg));
    for (let i = 0; i < 40 && l.length <= n; i++) await espera(50);
    return l.length > n ? l[l.length - 1] : null;
}
const lee = (f) => JSON.parse(fs.readFileSync(path.join(DATOS, f), 'utf8'));
const CASA = { id: 'casa_E', ownerName: 'Estilista', ...parcelaCasa(0),
     seed: 1, nivel: 1, objetos: [], almacen: {} };
const Viv = require('../viviendas');

(async () => {
    arranca(); await listo(PUERTO);
    let c = await conecta('Estilista'); const token = c.est.token; c.ws.close();
    let ext = await conecta('Vecino'); const tokE = ext.est.token; ext.ws.close();
    await espera(400); await mata();
    const p = lee('players.json');
    p.jugadores[token].credits = 1500;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(p));
    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [Object.assign({ ownerToken: token }, CASA)] }));

    arranca(); await listo(PUERTO);
    c = await conecta('Estilista', token);
    ext = await conecta('Vecino', tokE);
    const P = c.est.planeta;
    const pose = (dx) => ({ x: P.x + CASA.nx * CASA.deckRadius + dx, y: P.y + CASA.ny * CASA.deckRadius, z: P.z + CASA.nz * CASA.deckRadius,
        headingX: 0, headingY: 0, headingZ: 1, upX: CASA.nx, upY: CASA.ny, upZ: CASA.nz });

    console.log('--- La lista y la vista previa ---');
    comprueba('la casa llega con su estilo', (c.est.casas.find((h) => h.id === 'casa_E') || {}).estilo === 'basica');
    let pv = await pide(c, { type: 'c_housing_preview', estilo: 'marmol' }, 'previews');
    comprueba('la vista previa trae el precio del estilo elegido', pv && pv.coste === Viv.precioDe('marmol'), pv && String(pv.coste));
    comprueba('y la lista de estilos con nombre, descripcion y precios', pv && Array.isArray(pv.estilos) && pv.estilos.length === 32 && pv.estilos.every((e) => e.nombre && e.precio > 0));
    pv = await pide(c, { type: 'c_housing_preview', estilo: 'inventado' }, 'previews');
    comprueba('un estilo inventado en la vista previa cuenta como el basico', pv && pv.coste === Viv.PRECIO);

    console.log('--- Cambiar el estilo ---');
    let r = await pide(c, { type: 'c_home_style', estilo: 'marmol' });
    comprueba('desde la nave no', r && !r.ok && r.motivo === 'no_estas_a_pie', r && r.motivo);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_disembark', escala: 1 }, pose(300)))); await espera(250);
    r = await pide(c, { type: 'c_home_style', estilo: 'marmol' });
    comprueba('lejos de la casa no', r && !r.ok && r.motivo === 'estas_lejos', r && r.motivo);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_foot_pose' }, pose(6)))); await espera(250);
    r = await pide(c, { type: 'c_home_style', estilo: 'inventado' });
    comprueba('un estilo inventado se rechaza', r && !r.ok && r.motivo === 'estilo_desconocido');
    r = await pide(c, { type: 'c_home_style', estilo: 'basica' });
    comprueba('el que ya tiene, tambien', r && !r.ok && r.motivo === 'ya_tiene_ese_estilo' && r.credits === 1500);
    r = await pide(c, { type: 'c_home_style', estilo: 'basalto' });
    const coste = Viv.ESTILOS.basalto.extra + Viv.PRECIO_OBRAS;
    comprueba('cambiar a Basalto: se cobra el extra y las obras', r && r.ok && r.estilo === 'basalto' && r.coste === coste && r.credits === 1500 - coste, JSON.stringify(r));
    await espera(300);
    comprueba('el vecino ve el cambio al momento (es publico)', ext.est.avisos.some((a) => a.casaId === 'casa_E' && a.estilo === 'basalto'));
    comprueba('y el aviso no lleva ningun token', !JSON.stringify(ext.est.avisos).includes(token));
    const disco = lee('viviendas.json').casas[0];
    comprueba('queda en disco', disco.estilo === 'basalto');
    comprueba('los muebles y el resto de la casa no se tocan', Array.isArray(disco.objetos) && disco.almacen && disco.id === 'casa_E');
    r = await pide(c, { type: 'c_home_style', estilo: 'marmol' });
    comprueba('sin creditos para el siguiente: sin_creditos, y no cambia', r && !r.ok && r.motivo === 'sin_creditos' && lee('viviendas.json').casas[0].estilo === 'basalto', r && r.motivo);
    r = await pide(ext, { type: 'c_home_style', estilo: 'marmol' });
    comprueba('el vecino, sin casa, no puede cambiar la de otro', r && !r.ok && r.motivo === 'no_tienes_casa');
    const fichaC = lee('players.json');
    c.ws.close(); ext.ws.close(); await espera(400); await mata();

    console.log('--- Reinicio ---');
    arranca(); await listo(PUERTO);
    c = await conecta('Estilista', token);
    ext = await conecta('Vecino', tokE);
    comprueba('el dueño lo ve tras reiniciar', (c.est.casas.find((h) => h.id === 'casa_E') || {}).estilo === 'basalto');
    comprueba('un desconocido tambien', (ext.est.casas.find((h) => h.id === 'casa_E') || {}).estilo === 'basalto');
    comprueba('y los creditos cobrados siguen cobrados', lee('players.json').jugadores[token].credits === 1500 - coste, String(lee('players.json').jugadores[token].credits));
    c.ws.close(); ext.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.message); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
