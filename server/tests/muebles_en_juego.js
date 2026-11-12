/**
 * MUEBLES FABRICADOS CONTRA UN SERVIDOR DE VERDAD:  node server/tests/muebles_en_juego.js
 *
 * Una piloto con mineral en el almacén de su casa:
 *   - fabrica una lámpara en el taller (plano de muebles, eligiendo modelo);
 *   - la lámpara llega al inventario de decoración con su calidad;
 *   - colocada en casa, el taller enseña la mejora; quitada, vuelve con su calidad;
 *   - un mueble de bodega fabricado, colocado en la nave, amplía la bodega;
 *   - todo sobrevive a un reinicio.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8123;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// Las parcelas de las casas: de verdad, en el planeta del sistema de inicio (_mundo.js).
const MUNDO_CASAS = require('./_mundo');
const parcelaCasa = (k) => { const p = MUNDO_CASAS.parcela(MUNDO_CASAS.PRINCIPAL, k);
    return { systemId: MUNDO_CASAS.INICIO, planetId: MUNDO_CASAS.PRINCIPAL.id, nx: p.nx, ny: p.ny, nz: p.nz,
        platformRadius: p.platformRadius, talud: p.talud, deckRadius: p.deckRadius, baseRadius: p.baseRadius }; };
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_muebles_'));
let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let servidor = null;
function arranca() {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1' });
    delete env.NAVES_DECO_SIN_CERCANIA;
    delete env.NAVES_DECO_TODO;
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: 'ignore' });
}
const mata = () => new Promise((res) => { if (!servidor) return res(); servidor.on('exit', () => setTimeout(res, 300)); servidor.kill(); servidor = null; });

function conecta(nombre, token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { token: '', planeta: null, msgs: [], yo: null };
        ws.on('open', () => ws.send(JSON.stringify(Object.assign({ type: 'c_auth', name: nombre, password: 'BancoMuebles123' }, token ? { token } : {}))));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_auth_success') est.token = m.token;
            if (m.type === 's_world_state') {
                const p = (m.ships || []).find((s) => s.id === MUNDO_CASAS.PRINCIPAL.id); if (p) est.planeta = p;
                const yo = (m.ships || []).find((s) => s.name === nombre); if (yo) est.yo = yo;
                return;
            }
            est.msgs.push(m);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, est }), 1800);
    });
}
async function pide(c, msg, tipo) {
    const n = c.est.msgs.length;
    c.ws.send(JSON.stringify(msg));
    for (let i = 0; i < 60; i++) {
        await espera(50);
        const r = c.est.msgs.slice(n).find((m) => m.type === tipo);
        if (r) return r;
    }
    return null;
}
const lee = (f) => JSON.parse(fs.readFileSync(path.join(DATOS, f), 'utf8'));
const CASA = { id: 'casa_M', ownerName: 'Ebanista', ...parcelaCasa(0),
     seed: 1, nivel: 1, objetos: [],
    almacen: { Corindón: 300, 'Cristal Abisal': 300, Feldespato: 300 },
    lotes: { Corindón: { LBUENO: 300 }, 'Cristal Abisal': { LCRIS: 300 }, Feldespato: { LVELD: 300 } } };
const BUENO = { pur: 880, dur: 900, con: 850, ene: 400, est: 850 };
const lote = (id, clase) => ({ id, clase, sistema: MUNDO_CASAS.INICIO, nombre: id, attr: BUENO, excepcional: '',
    nace: Date.now() - 1e6, muere: Date.now() + 1e9, reservas: 9000, gastado: 0, descubridor: '' });

(async () => {
    arranca(); await listo(PUERTO);
    let c = await conecta('Ebanista'); const token = c.est.token; c.ws.close();
    await espera(400); await mata();

    fs.writeFileSync(path.join(DATOS, 'lotes.json'), JSON.stringify({ version: 1, lotes: {
        LBUENO: lote('LBUENO', 'Corindón'), LCRIS: lote('LCRIS', 'Cristal Abisal'), LVELD: lote('LVELD', 'Feldespato') } }));
    const p = lee('players.json');
    const f = p.jugadores[token];
    f.shipModel = 'scout';
    f.taller = { planos: ['deco_iluminacion', 'deco_nave_bodega'] };
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(p));
    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [Object.assign({ ownerToken: token }, CASA)] }));

    arranca(); await listo(PUERTO);
    c = await conecta('Ebanista', token);
    const P = c.est.planeta;
    const pose = (dx) => ({ x: P.x + CASA.nx * CASA.deckRadius + dx, y: P.y + CASA.ny * CASA.deckRadius, z: P.z + CASA.nz * CASA.deckRadius,
        headingX: 0, headingY: 0, headingZ: 1, upX: CASA.nx, upY: CASA.ny, upZ: CASA.nz });
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_disembark', escala: 1 }, pose(3)))); await espera(200);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_foot_pose' }, pose(6)))); await espera(200);

    console.log('--- Fabricar una lámpara ---');
    let r = await pide(c, { type: 'c_taller' }, 's_taller');
    const plano = r && r.estado.planos.find((x) => x.id === 'deco_iluminacion');
    comprueba('el taller enseña los modelos del plano', plano && plano.sabe && plano.modelos.some((m) => m.id === 'lampara'),
        plano && plano.modelos.length + ' modelos');
    r = await pide(c, { type: 'c_taller_empieza', plano: 'deco_iluminacion', elegidas: [] }, 's_taller');
    comprueba('sin modelo no empieza', r && !r.ok, r && r.motivo);
    r = await pide(c, { type: 'c_taller_empieza', plano: 'deco_iluminacion', elegidas: [], modelo: 'lampara' }, 's_taller');
    comprueba('con modelo, sí', r && r.ok && r.estado.proto && r.estado.proto.modelo === 'lampara', r && r.motivo);
    const n0 = c.est.msgs.length;
    r = await pide(c, { type: 'c_taller_termina' }, 's_taller');
    comprueba('sale la lámpara', r && r.ok && r.item.tipo === 'deco' && r.item.modelo === 'lampara', JSON.stringify(r && r.item));
    const cal = r && r.item.calidad;
    await espera(200);
    const inv = c.est.msgs.slice(n0).reverse().find((m) => m.type === 's_deco_inventory');
    comprueba('llega al inventario de decoración con su calidad', inv && inv.inventario.lampara >= 1 && inv.fabricadas.lampara[0] === cal,
        JSON.stringify(inv && inv.fabricadas));

    console.log('--- Colocarla en casa ---');
    r = await pide(c, { type: 'c_deco_place', tipo: 'lampara', x: 2, z: -1, giro: 0 }, 's_deco_result');
    comprueba('se coloca', r && r.ok, r && r.motivo);
    const id = r && r.obj && r.obj.id;
    comprueba('la pieza puesta lleva su calidad', r && r.obj && r.obj.cal === cal);
    r = await pide(c, { type: 'c_taller' }, 's_taller');
    const luz = r && r.estado.mejoras.casa.find((x) => x.id === 'precision');
    comprueba('el taller enseña la mejora de la luz', luz && luz.piezas === 1 && luz.valor > 0, luz && luz.texto);
    r = await pide(c, { type: 'c_deco_remove', id }, 's_deco_result');
    comprueba('quitarla la devuelve con su calidad', r && r.ok && r.fabricadas && r.fabricadas.lampara && r.fabricadas.lampara[0] === cal,
        JSON.stringify(r && r.fabricadas));
    r = await pide(c, { type: 'c_deco_place', tipo: 'lampara', x: 2, z: -1, giro: 0 }, 's_deco_result');
    comprueba('y se puede volver a poner', r && r.ok && r.obj.cal === cal);

    console.log('--- Un mueble de bodega en la nave ---');
    const cat = JSON.parse(fs.readFileSync(path.join(RAIZ, 'catalogo_decoracion.json'), 'utf8')).objetos;
    const caja = cat.filter((e) => e.categoria === 'nave_bodega' && (e.montaje || 'suelo') === 'suelo')
        .sort((a, b) => a.ancho * a.fondo - b.ancho * b.fondo)[0];
    r = await pide(c, { type: 'c_taller_empieza', plano: 'deco_nave_bodega', elegidas: [], modelo: caja.id }, 's_taller');
    comprueba('se fabrica ' + caja.id, r && r.ok, r && r.motivo);
    r = await pide(c, { type: 'c_taller_termina' }, 's_taller');
    const capAntes = c.est.yo && c.est.yo.cargoCapacity;
    let puesto = null;
    for (const [x, z] of [[10, 0.6], [12, -0.6], [8, 0.8], [14, 0], [6, -0.8], [16, 0.5]]) {
        puesto = await pide(c, { type: 'c_deco_nave_place', tipo: caja.id, x, y: 0.08, z, giro: 0 }, 's_deco_nave_result');
        if (puesto && puesto.ok) break;
    }
    comprueba('se coloca en la nave', puesto && puesto.ok, puesto && puesto.motivo);
    await espera(400);
    const capDespues = c.est.yo && c.est.yo.cargoCapacity;
    comprueba('la bodega crece', capAntes > 0 && capDespues > capAntes, capAntes + ' → ' + capDespues);

    console.log('--- Reinicio ---');
    await espera(500);
    c.ws.close(); await espera(400); await mata();
    arranca(); await listo(PUERTO);
    c = await conecta('Ebanista', token);
    await espera(300);
    comprueba('la bodega sigue ampliada', c.est.yo && c.est.yo.cargoCapacity === capDespues, c.est.yo && String(c.est.yo.cargoCapacity));
    const casa = lee('viviendas.json').casas[0];
    comprueba('la lámpara de casa sigue con su calidad', casa.objetos.some((o) => o.tipo === 'lampara' && o.cal === cal));
    const ficha = lee('players.json').jugadores[token];
    comprueba('el mueble de la nave también', (ficha.decoNave || []).some((o) => o.tipo === caja.id && o.cal > 0));
    c.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.stack); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
