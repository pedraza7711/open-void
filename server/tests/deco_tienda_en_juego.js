/**
 * TIENDA DE DECORACION CONTRA UN SERVIDOR DE VERDAD:  node server/tests/deco_tienda_en_juego.js
 *
 * Cercania real (NAVES_TEST_POSADO solo evita aterrizar). Comprueba por la red:
 *   - que sin estar en una ciudad no se compra;
 *   - el kit de mudanza: una vez, y solo a quien tiene casa;
 *   - comprar, colocar (gasta), quitar (devuelve), y que un rechazo no gasta;
 *   - que sin la pieza no se coloca, y que sin creditos no se compra;
 *   - que todo sobrevive a un reinicio, y que no se duplica ni se pierde nada.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8093;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// Las parcelas de las casas: de verdad, en el planeta del sistema de inicio (_mundo.js).
const MUNDO_CASAS = require('./_mundo');
const parcelaCasa = (k) => { const p = MUNDO_CASAS.parcela(MUNDO_CASAS.PRINCIPAL, k);
    return { systemId: MUNDO_CASAS.INICIO, planetId: MUNDO_CASAS.PRINCIPAL.id, nx: p.nx, ny: p.ny, nz: p.nz,
        platformRadius: p.platformRadius, talud: p.talud, deckRadius: p.deckRadius, baseRadius: p.baseRadius }; };
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_tienda_'));
let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let servidor = null;
function arranca(enCiudad) {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1' });
    delete env.NAVES_DECO_TODO;
    delete env.NAVES_DECO_SIN_CERCANIA;
    if (enCiudad) env.NAVES_TEST_TIENDA = '1'; else delete env.NAVES_TEST_TIENDA;
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: 'ignore' });
}
const mata = () => new Promise((res) => { if (!servidor) return res(); servidor.on('exit', () => setTimeout(res, 300)); servidor.kill(); servidor = null; });

function conecta(nombre, token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { token: '', planeta: null, res: [], compras: [], inventarios: [], crudos: [] };
        ws.on('open', () => ws.send(JSON.stringify(Object.assign({ type: 'c_auth', name: nombre, password: 'BancoDeco123' }, token ? { token } : {}))));
        ws.on('message', (b) => {
            const t = b.toString(); const m = JSON.parse(t);
            est.crudos.push(t);
            if (m.type === 's_auth_success') est.token = m.token;
            if (m.type === 's_world_state') { const p = (m.ships || []).find((s) => s.id === MUNDO_CASAS.PRINCIPAL.id); if (p) est.planeta = p; }
            if (m.type === 's_deco_result') est.res.push(m);
            if (m.type === 's_deco_buy_result') est.compras.push(m);
            if (m.type === 's_deco_inventory') est.inventarios.push(m);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, est }), 1800);
    });
}
async function esperaLista(lista, n) { for (let i = 0; i < 40 && lista.length <= n; i++) await espera(50); }
async function pide(c, msg, lista) {
    const cola = lista === 'compras' ? c.est.compras : c.est.res;
    const n = cola.length;
    c.ws.send(JSON.stringify(msg));
    await esperaLista(cola, n);
    return cola.length > n ? cola[cola.length - 1] : null;
}
const compra = (c, tipo, cantidad) => pide(c, { type: 'c_deco_buy', tipo, cantidad }, 'compras');
const coloca = (c, tipo, x, z) => pide(c, { type: 'c_deco_place', tipo, x, z, giro: 0 });
const lee = (f) => JSON.parse(fs.readFileSync(path.join(DATOS, f), 'utf8'));
const CASA = { id: 'casa_T', ownerName: 'Tendero', ...parcelaCasa(0),
     seed: 1, nivel: 1, objetos: [], almacen: {} };
const PRECIO = { mesa: 290, plato: 25 };

(async () => {
    arranca(false); await listo(PUERTO);
    let c = await conecta('Tendero'); const token = c.est.token; c.ws.close();
    let ext = await conecta('Sincasa'); const tokE = ext.est.token; ext.ws.close();
    await espera(400); await mata();
    const p = lee('players.json');
    p.jugadores[token].credits = 1000;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(p));
    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [Object.assign({ ownerToken: token }, CASA)] }));

    console.log('--- Fuera de una ciudad no se compra ---');
    arranca(false); await listo(PUERTO);
    c = await conecta('Tendero', token);
    let r = await compra(c, 'mesa', 1);
    comprueba('sin estar posado en una ciudad: no_estas_en_ciudad', r && !r.ok && r.motivo === 'no_estas_en_ciudad', r && r.motivo);
    comprueba('y no se cobra', r && r.credits === 1000);

    console.log('--- Kit de mudanza ---');
    comprueba('al entrar con casa llega el inventario con el kit', c.est.inventarios.length >= 1 && c.est.inventarios[0].inventario.cama === 1
        && c.est.inventarios[0].inventario.silla === 2 && c.est.inventarios[0].todo === false, JSON.stringify(c.est.inventarios[0]));
    ext = await conecta('Sincasa', tokE);
    comprueba('quien no tiene casa no recibe kit', ext.est.inventarios.length >= 1 && Object.keys(ext.est.inventarios[0].inventario).length === 0);
    ext.ws.close();
    c.ws.close(); await espera(300);
    c = await conecta('Tendero', token);
    comprueba('al volver a entrar no se repite', c.est.inventarios[0].inventario.cama === 1 && c.est.inventarios[0].inventario.silla === 2);
    const pf = (id) => lee('players.json').jugadores[token].decoInv[id];
    comprueba('y esta guardado en la ficha', pf('cama') === 1 && lee('players.json').jugadores[token].decoKit === true);
    c.ws.close(); await espera(300); await mata();

    console.log('--- Comprar en una ciudad ---');
    arranca(true); await listo(PUERTO);
    c = await conecta('Tendero', token);
    r = await compra(c, 'mesa', 2);
    comprueba('comprar 2 mesas', r && r.ok && r.cantidad === 2 && r.coste === 2 * PRECIO.mesa && r.credits === 1000 - 2 * PRECIO.mesa && r.inventario.mesa === 3, JSON.stringify(r));
    r = await compra(c, 'mesa', 99);
    comprueba('una cantidad absurda se rechaza sin cobrar', r && !r.ok && r.motivo === 'cantidad_invalida' && r.credits === 1000 - 2 * PRECIO.mesa);
    r = await compra(c, 'holo_persona', 20);
    comprueba('sin creditos suficientes: sin_creditos', r && !r.ok && r.motivo === 'sin_creditos', r && r.motivo);
    r = await compra(c, 'inventada', 1);
    comprueba('una pieza que no existe se rechaza', r && !r.ok && r.motivo === 'objeto_desconocido');
    const disco = lee('players.json').jugadores[token];
    comprueba('lo comprado esta en disco al momento', disco.decoInv.mesa === 3 && disco.credits === 1000 - 2 * PRECIO.mesa, JSON.stringify(disco.decoInv) + ' ' + disco.credits);

    console.log('--- Colocar gasta, quitar devuelve ---');
    const pose = (dx) => ({ x: c.est.planeta.x + CASA.nx * CASA.deckRadius + dx, y: c.est.planeta.y + CASA.ny * CASA.deckRadius, z: c.est.planeta.z + CASA.nz * CASA.deckRadius,
        headingX: 0, headingY: 0, headingZ: 1, upX: CASA.nx, upY: CASA.ny, upZ: CASA.nz });
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_disembark', escala: 1 }, pose(3)))); await espera(250);
    r = await coloca(c, 'mesa', -2, -1);
    comprueba('colocar una mesa', r && r.ok && r.inventario.mesa === 2, JSON.stringify(r && r.inventario));
    const mesa1 = r && r.obj;
    r = await coloca(c, 'mesa', -2.9, -1);
    comprueba('un rechazo (pisar a medias) NO gasta la pieza', r && !r.ok && r.motivo === 'ocupado' && r.inventario.mesa === 2, JSON.stringify(r && [r.motivo, r.inventario]));
    r = await coloca(c, 'mesa', 2, -1); await coloca(c, 'mesa', 3.0, 1.0);
    comprueba('y las demas si se colocan', r && r.ok);
    r = await coloca(c, 'mesa', 0, -2.5);
    comprueba('sin unidades: no_tienes_pieza', r && !r.ok && r.motivo === 'no_tienes_pieza' && !('mesa' in r.inventario), JSON.stringify(r && [r.motivo, r.inventario]));
    r = await coloca(c, 'vaso', -2, -1);
    comprueba('una pieza que nunca compro tampoco', r && !r.ok && r.motivo === 'no_tienes_pieza');
    r = await coloca(c, 'inventada', 0, 0);
    comprueba('y una inexistente da su propio motivo', r && !r.ok && r.motivo === 'objeto_desconocido');
    r = await pide(c, { type: 'c_deco_remove', id: mesa1.id });
    comprueba('quitar la mesa la devuelve al inventario', r && r.ok && r.inventario.mesa === 1, JSON.stringify(r && r.inventario));
    r = await pide(c, { type: 'c_deco_remove', id: mesa1.id });
    comprueba('quitarla otra vez no da otra', r && !r.ok && r.motivo === 'no_existe' && r.inventario.mesa === 1);
    const antes = lee('players.json').jugadores[token].decoInv.mesa;
    comprueba('el inventario en disco cuadra con lo que dice la red', antes === 1, String(antes));
    // Conservacion: mesas compradas (3) = en la casa + en el inventario.
    const casaDisco = lee('viviendas.json').casas[0];
    const enCasa = casaDisco.objetos.filter((o) => o.tipo === 'mesa').length;
    comprueba('conservacion: 3 mesas = las de la casa + las del inventario', enCasa + (lee('players.json').jugadores[token].decoInv.mesa || 0) === 3, enCasa + ' en casa');
    c.ws.close(); await espera(300); await mata();

    console.log('--- Reinicio ---');
    arranca(true); await listo(PUERTO);
    c = await conecta('Tendero', token);
    comprueba('el inventario sigue tras reiniciar', c.est.inventarios[0].inventario.mesa === 1 && c.est.inventarios[0].inventario.cama === 1, JSON.stringify(c.est.inventarios[0].inventario));
    const cred = lee('players.json').jugadores[token].credits;
    comprueba('y los creditos', cred === 1000 - 2 * PRECIO.mesa, String(cred));
    const fuga = c.est.crudos.some((t) => t.indexOf(token) !== -1 && t.indexOf('s_auth_success') === -1 && t.indexOf('s_housing') === -1 && t.indexOf('"type":"s_init"') === -1);
    comprueba('ningun mensaje de la tienda lleva el token', !fuga);
    c.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.message); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
