/**
 * REFINERIA DE A BORDO CONTRA UN SERVIDOR DE VERDAD
 *
 *     node server/tests/refineria_en_juego.js
 *
 * Un piloto con la bodega de mineral llena pulsa "Refinar" y comprueba:
 *   - el mineral sale del cargoHold en el acto (de cinco en cinco) y lo que
 *     no cabria de peso en la bodega se queda en bruto;
 *   - las cajas salen DE UNA EN UNA a la bandeja: con la bandeja ocupada la
 *     siguiente espera dentro de la maquina;
 *   - la de la bandeja se levanta aunque vaya sujeta, en la bandeja no se
 *     coloca nada a mano y se estiba como cualquier otra;
 *   - la caja sale al rojo: no se levanta hasta que se enfria;
 *   - si la caja hecha espera demasiado, la maquina se recalienta, se para
 *     aunque se vacie la bandeja y vuelve con la purga, sin perder nada;
 *   - la cola sobrevive a un reinicio del servidor;
 *   - una caja se guarda en casa y se vuelve a sacar;
 *   - soltarla en una bahia de entrega de un puesto la vende, con el plus de
 *     llevarla a mano.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');
const Economy = require('../economy.js');
// Las parcelas de las casas: de verdad, en el planeta del sistema de inicio (_mundo.js).
const MUNDO_CASAS = require('./_mundo');
const parcelaCasa = (k) => { const p = MUNDO_CASAS.parcela(MUNDO_CASAS.PRINCIPAL, k);
    return { systemId: MUNDO_CASAS.INICIO, planetId: MUNDO_CASAS.PRINCIPAL.id, nx: p.nx, ny: p.ny, nz: p.nz,
        platformRadius: p.platformRadius, talud: p.talud, deckRadius: p.deckRadius, baseRadius: p.baseRadius }; };

const PUERTO = 8117;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_refineria_'));
const REFINADO_S = 0.6;
const ENFRIADO_S = 1;
const RECALENTAR_S = 3;
const PURGA_S = 0.5;

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const lee = (f) => JSON.parse(fs.readFileSync(path.join(DATOS, f), 'utf8'));

let servidor = null;
function arranca() {
    const env = Object.assign({}, process.env, {
        PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1', NAVES_TEST_CAJAS: '1',
        NAVES_REFINADO_S: String(REFINADO_S), NAVES_ENFRIADO_S: String(ENFRIADO_S),
        NAVES_RECALENTAR_S: String(RECALENTAR_S), NAVES_PURGA_S: String(PURGA_S),
    });
    delete env.NAVES_DECO_SIN_CERCANIA;
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: 'ignore' });
}
const mata = () => new Promise((res) => {
    if (!servidor) return res();
    const plazo = setTimeout(res, 4000);
    servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    servidor.kill(); servidor = null;
});

function conecta(nombre, token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { token: '', yoId: '', yo: null, planeta: null, cajas: {}, cola: [], refineria: null };
        ws.on('open', () => ws.send(JSON.stringify(Object.assign({ type: 'c_auth', name: nombre, password: 'Refineria123' }, token ? { token } : {}))));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yoId = m.playerId;
            if (m.type === 's_world_state') {
                const p = (m.ships || []).find((s) => s.id === MUNDO_CASAS.PRINCIPAL.id); if (p) st.planeta = p;
                const yo = (m.ships || []).find((s) => s.id === st.yoId); if (yo) st.yo = yo;
                return;
            }
            if (m.type === 's_cajas') { st.cajas = {}; for (const c of m.cajas) st.cajas[c.id] = c; }
            if (m.type === 's_caja_cambio') st.cajas[m.caja.id] = m.caja;
            if (m.type === 's_refineria') st.refineria = m;
            st.cola.push(m);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, st }), 1800);
    });
}
async function pide(c, msg, tipo, ms = 3000) {
    c.st.cola = c.st.cola.filter((m) => m.type !== tipo);
    c.ws.send(JSON.stringify(msg));
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        const m = c.st.cola.find((x) => x.type === tipo);
        if (m) { c.st.cola.splice(c.st.cola.indexOf(m), 1); return m; }
        await espera(30);
    }
    return null;
}
const enBandeja = (c) => Object.values(c.st.cajas).filter((k) => k.ubicacion.tipo === 'bodega' && k.ubicacion.zona === 'salida_refineria');
const enBodega = (c) => Object.values(c.st.cajas).filter((k) => k.ubicacion.tipo === 'bodega');

const CASA = { id: 'casa_R', ownerName: 'Refinador', ...parcelaCasa(0),
     seed: 1, nivel: 1, objetos: [], almacen: {} };

(async () => {
    arranca(); await listo(PUERTO);
    let c = await conecta('Refinador'); const token = c.st.token; c.ws.close();
    await espera(400); await mata();

    // Mineral para 21 cajas de Feldespato y una de Piroxeno: mas de lo que
    // aguanta de peso la bodega de la Freelancer (1500 kg, 96 por caja).
    const p = lee('players.json');
    p.jugadores[token].cargoHold = { Feldespato: 107, Corindón: 3, 'Agua Pesada': 0, Piroxeno: 5 };
    p.jugadores[token].cargoCapacity = 5000;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(p));
    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [Object.assign({ ownerToken: token }, CASA)] }));

    arranca(); await listo(PUERTO);
    c = await conecta('Refinador', token);
    const P = c.st.planeta;
    const poseCasa = (dx) => ({ x: P.x + CASA.nx * CASA.deckRadius + dx, y: P.y + CASA.ny * CASA.deckRadius, z: P.z + CASA.nz * CASA.deckRadius,
        headingX: 0, headingY: 0, headingZ: 1, upX: CASA.nx, upY: CASA.ny, upZ: CASA.nz });
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_disembark', escala: 1 }, poseCasa(4)))); await espera(300);

    console.log('--- Refinar ---');
    let r = await pide(c, { type: 'c_refineria_purga' }, 's_refineria');
    comprueba('purgar sin hacer falta, no', r && r.purga === false && r.motivo === 'no_hace_falta_purgar', r && r.motivo);
    r = await pide(c, { type: 'c_refinar' }, 's_refineria');
    comprueba('arranca el horno en frio y dice que mineral entra', r && r.arranca === true && r.entra && r.entra.Feldespato === 75,
        r && JSON.stringify(r.entra));
    comprueba('refina 15 cajas (las que caben de peso) y avisa del resto', r && r.ok && r.hechas === 15 && r.motivo === 'bodega_sin_peso',
        r && JSON.stringify({ ok: r.ok, hechas: r.hechas, motivo: r.motivo }));
    await espera(250);
    comprueba('el mineral sale de la bodega en el acto', c.st.yo && c.st.yo.cargoHold.Feldespato === 32 && c.st.yo.cargoHold.Piroxeno === 5
        && c.st.yo.cargoHold.Corindón === 3, JSON.stringify(c.st.yo && c.st.yo.cargoHold));
    r = await pide(c, { type: 'c_refinar' }, 's_refineria');
    comprueba('volver a refinar con la cola llena de peso, no', r && !r.ok && r.motivo === 'bodega_sin_peso', r && r.motivo);

    console.log('--- La bandeja ---');
    await espera(REFINADO_S * 1000 + 600);
    comprueba('sale una caja a la bandeja', enBandeja(c).length === 1, String(enBandeja(c).length));
    const primera = enBandeja(c)[0];
    r = await pide(c, { type: 'c_caja_coge', id: primera.id }, 's_caja_result');
    comprueba('recien salida esta al rojo: no se levanta', r && !r.ok && r.motivo === 'caliente', r && r.motivo);
    comprueba('y la maquina dice cuanto le queda', c.st.refineria && c.st.refineria.caliente > 0 && c.st.refineria.enfriadoS === ENFRIADO_S,
        c.st.refineria && String(c.st.refineria.caliente));
    comprueba('es mineral refinado: 5 u de Feldespato, sin valor fijo', primera && primera.mineral === 'Feldespato' && primera.unidades === 5
        && primera.producto === 'ref_feldespato' && primera.mia, primera && JSON.stringify([primera.nombre, primera.unidades, primera.kg]));
    await espera(REFINADO_S * 2000 + 400);
    comprueba('con la bandeja ocupada no sale otra', enBandeja(c).length === 1 && enBodega(c).length === 1, String(enBodega(c).length));
    comprueba('y la maquina dice que espera', c.st.refineria && c.st.refineria.esperando && c.st.refineria.cola === 14,
        c.st.refineria && JSON.stringify({ cola: c.st.refineria.cola, esperando: c.st.refineria.esperando }));

    console.log('--- Recalentamiento y purga ---');
    const plazo = Date.now() + (RECALENTAR_S + 2) * 1000;
    while (Date.now() < plazo && !(c.st.refineria && c.st.refineria.recalentada)) await espera(50);
    comprueba('con la caja hecha esperando, se recalienta', c.st.refineria && c.st.refineria.recalentada && c.st.refineria.recalento,
        c.st.refineria && JSON.stringify({ r: c.st.refineria.recalentada, e: c.st.refineria.esperaS }));
    r = await pide(c, { type: 'c_caja_coge', id: primera.id }, 's_caja_result');
    comprueba('ya fria, la de la bandeja se levanta aunque vaya sujeta', r && r.ok, r && r.motivo);
    await espera(REFINADO_S * 1000 + 500);
    comprueba('recalentada no suelta la siguiente aunque la bandeja este libre', enBandeja(c).length === 0);
    r = await pide(c, { type: 'c_refineria_purga' }, 's_refineria');
    comprueba('la purga', r && r.purga === true && !r.recalentada && r.purgaS > 0, r && JSON.stringify({ p: r.purga, m: r.motivo, s: r.purgaS }));
    comprueba('sin perder nada de la cola', r && r.cola === 14, r && String(r.cola));
    await espera(PURGA_S * 1000 + 700);
    comprueba('y al acabar la purga sale la siguiente', enBandeja(c).length === 1 && enBandeja(c)[0].id !== primera.id);
    r = await pide(c, { type: 'c_caja_coloca', x: 3.08, z: 2.15, giro: 0 }, 's_caja_result');
    comprueba('en la bandeja no se coloca nada a mano', r && !r.ok && r.motivo === 'fuera_de_la_bodega', r && r.motivo);
    r = await pide(c, { type: 'c_caja_coloca', x: 3.5, z: 2.15, giro: 0 }, 's_caja_result');
    comprueba('ni encima de la maquina', r && !r.ok, r && r.motivo);
    r = await pide(c, { type: 'c_caja_estiba' }, 's_caja_result');
    comprueba('[Y] la estiba en la bodega', r && r.ok && r.caja.ubicacion.zona === 'bodega', r && (r.ok ? JSON.stringify([r.caja.ubicacion.x, r.caja.ubicacion.z]) : r.motivo));

    console.log('--- Reinicio con la cola a medias ---');
    const colaAntes = c.st.refineria.cola;
    c.ws.close(); await espera(400); await mata();
    const disco = lee('players.json').jugadores[token].refineria;
    comprueba('la cola esta en la ficha', disco && disco.cola.length === colaAntes, String(disco && disco.cola.length));
    arranca(); await listo(PUERTO);
    c = await conecta('Refinador', token);
    comprueba('y vuelve al reconectar', c.st.refineria && c.st.refineria.cola === colaAntes, String(c.st.refineria && c.st.refineria.cola));
    comprueba('con la caja de la bandeja y la estibada en su sitio', enBandeja(c).length === 1 && enBodega(c).length === 2, String(enBodega(c).length));
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_disembark', escala: 1 }, poseCasa(4)))); await espera(300);

    console.log('--- Guardar en casa ---');
    const otra = enBandeja(c)[0];
    r = await pide(c, { type: 'c_caja_coge', id: otra.id }, 's_caja_result');
    comprueba('coge la de la bandeja', r && r.ok, r && r.motivo);
    let h = await pide(c, { type: 'c_caja_a_casa' }, 's_casa_cajas');
    comprueba('la guarda en casa', h && h.ok && h.cajas.length === 1 && h.cajas[0].id === otra.id, h && h.motivo);
    comprueba('en disco, en la casa', lee('cajas.json').cajas[otra.id].ubicacion.tipo === 'casa');
    h = await pide(c, { type: 'c_caja_a_casa' }, 's_casa_cajas');
    comprueba('sin nada en brazos, no', h && !h.ok && h.motivo === 'nada_en_mano', h && h.motivo);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_foot_pose' }, poseCasa(300)))); await espera(250);
    h = await pide(c, { type: 'c_caja_de_casa', id: otra.id }, 's_casa_cajas');
    comprueba('lejos de casa no se saca', h && !h.ok && h.motivo === 'estas_lejos', h && h.motivo);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_foot_pose' }, poseCasa(4)))); await espera(250);
    h = await pide(c, { type: 'c_caja_de_casa', id: otra.id }, 's_casa_cajas');
    comprueba('cerca, si: vuelve a los brazos', h && h.ok && h.cajas.length === 0 && c.st.cajas[otra.id].ubicacion.tipo === 'mano', h && h.motivo);

    console.log('--- Venderla a mano en un puesto ---');
    const planeta = MUNDO_CASAS.PRINCIPAL;
    const ps = Puestos.generaPuestos(planeta, MUNDO_CASAS.ciudades(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    const puesto = ps.find((q) => q.tipo === 'puerto_industrial');
    const m = Puestos.modelo(puesto);
    const mundo = (x, y, z) => { const q = Puestos.aPlaneta(puesto, x, y, z); return { x: P.x + q.x, y: P.y + q.y, z: P.z + q.z }; };
    const b = m.bahias[0].centro;
    const pie = mundo(b[0], 0, b[2] + 1.0);
    c.ws.send(JSON.stringify({ type: 'c_foot_pose', x: pie.x, y: pie.y, z: pie.z, headingX: 0, headingY: 0, headingZ: 1, upX: puesto.nx, upY: puesto.ny, upZ: puesto.nz }));
    await espera(250);
    const antes = c.st.yo.credits;
    const suelo = mundo(b[0], 0, b[2]);
    r = await pide(c, { type: 'c_caja_suelta', x: suelo.x, y: suelo.y, z: suelo.z }, 's_caja_result');
    // puerto_industrial paga como una refineria; sin ventas previas, sin oferta local.
    // La caja sale del lote comun (pureza 300) y la refineria la deja en 330
    // (lotes.js, cajas.js): se paga por esa pureza.
    const esperado = Economy.valorRefinado({ mineral: 'Feldespato', unidades: 5, estado: 100, attr: { pur: 330 } },
        Economy.priceTable('refineria'), Economy.ENTREGA_A_MANO);
    comprueba('se vende en la bahia', r && r.ok && r.caja.ubicacion.tipo === 'vendida' && r.venta && r.venta.total === esperado,
        r && (r.ok ? `${r.venta && r.venta.total} cr (esperado ${esperado})` : r.motivo));
    await espera(250);
    comprueba('y cobra', c.st.yo.credits === antes + esperado, `${antes} -> ${c.st.yo.credits}`);
    comprueba('la caja vendida ya no esta viva', !Object.values(lee('cajas.json').cajas).some((k) => k.id === otra.id && k.ubicacion.tipo !== 'vendida'));

    c.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.stack); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
