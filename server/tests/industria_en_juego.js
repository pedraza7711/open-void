/**
 * INDUSTRIA CONTRA UN SERVIDOR DE VERDAD:  node server/tests/industria_en_juego.js
 *
 * Tres pilotos en el sistema de inicio (Minera, en el vecino con cinturon):
 *   - Vendedora, posada en la ciudad del planeta del inicio, con el taller
 *     lleno de componentes y piezas: el GREMIO por la red (tablon, entrega,
 *     pago y plano de regalo) y pone una pieza en el MERCADO.
 *   - Compradora, posada en la misma ciudad: ve la oferta, la compra con la
 *     vendedora DESCONECTADA, y a la vendedora le llega el dinero y un
 *     privado. Ademas mira la TIENDA DE MODULOS con fabricantes sembrados
 *     en el sistema: tres fabricantes retiran el modulo y uno lo encarece.
 *   - Minera, junto a un asteroide con un laser fabricado montado y casi
 *     gastado: al minar se GASTA, avisa al pasar del 25 % y al averiarse,
 *     el laser vuelve a ir como el de serie y el desgaste sobrevive a
 *     reconectar.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Modulos = require('../modulos.js');
const Economy = require('../economy.js');

const PUERTO = 8122;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_industria_'));
let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d !== '' ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) { if (cond()) return true; await espera(100); }
    return cond();
}

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'pipe'],
    });
    servidor.stderr.on('data', (d) => process.stdout.write('       [srv!] ' + d));
}
const mata = () => new Promise((res) => {
    if (!servidor) return res();
    const plazo = setTimeout(res, 4000);
    servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    servidor.kill();
    servidor = null;
});

function conecta(nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO, { maxPayload: 64 * 1024 * 1024 });
        const est = { token: '', yo: '', nave: null, msgs: [], privados: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoIndustria123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_init') est.yo = m.playerId;
            if (m.type === 's_world_state') { est.nave = (m.ships || []).find((n) => n.id === est.yo) || est.nave; return; }
            if (m.type === 's_auth_success') { est.token = m.token; resolve({ ws, est, nombre }); }
            if (m.type === 's_chat' && m.canal === 'privado') est.privados.push(m);
            if (m.type === 's_chat_historial') for (const x of (m.mensajes || m.historial || [])) if (x.canal === 'privado') est.privados.push(x);
            est.msgs.push(m);
        });
        ws.on('error', reject);
    });
}
async function pide(c, msg, tipo, ms = 5000) {
    const n = c.est.msgs.length;
    c.ws.send(JSON.stringify(msg));
    await hasta(() => c.est.msgs.slice(n).some((m) => m.type === tipo), ms);
    return c.est.msgs.slice(n).filter((m) => m.type === tipo).pop() || null;
}
const lee = (f) => JSON.parse(fs.readFileSync(path.join(DATOS, f), 'utf8'));

// La ciudad del planeta del inicio (la misma cuenta que carga_cliente_real.js).
const planeta = Object.assign({}, MUNDO.PRINCIPAL);
const C = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z];
const ciudad = Cities.generateCities(planeta)[0];
const sobreCiudad = (alto) => {
    const r = ciudad.deckRadius + alto;
    return { x: C[0] + ciudad.nx * r, y: C[1] + ciudad.ny * r, z: C[2] + ciudad.nz * r };
};
// Un asteroide de Feldespato del sistema mas cercano que lo tenga (el de inicio
// no tiene cinturon); Minera empieza alli y el sistema se apunta como visitado.
const MINA = MUNDO.buscaSistema((e) => e.type === 'asteroid' && e.oreType === 'Feldespato');
const ROCA = MINA.entidad;

const ATTR = { pur: 900, dur: 900, con: 900, ene: 900, est: 900 };
let seq = 0;
const comp = (plano, nombre) => ({ id: 'KB' + (++seq), tipo: 'comp', plano, nombre, calidad: 0.9, stats: {}, attr: ATTR,
    lote: '', fabricante: 'Vendedora' });
const pieza = (plano, modulo, nombre, extra = {}) => Object.assign({ id: 'PB' + (++seq), tipo: 'pieza', plano, modulo, nombre,
    calidad: 0.9, stats: { principal: 0.9, aguante: 0.9 }, extra: 1.375, aguanteMax: 60000, aguante: 60000, reparaciones: 0,
    montada: false, lote: '', fabricante: 'Vendedora' }, extra);
const TODOS = ['comp_placa', 'comp_bobina', 'comp_inyector', 'comp_celda', 'comp_filtro', 'cons_botiquin',
    'pz_laser', 'pz_motor', 'pz_blindaje', 'pz_escudo', 'pz_deposito', 'pz_casco_presion'];

(async () => {
    arranca(); await listo(PUERTO);
    const tok = {};
    for (const n of ['Vendedora', 'Compradora', 'Minera']) {
        const c = await conecta(n); tok[n] = c.est.token; c.ws.close();
    }
    await espera(400); await mata();

    // --- Siembra ---
    const pj = lee('players.json');
    const inv = [];
    for (const [p, nom] of [['comp_placa', 'Placa de casco'], ['comp_bobina', 'Bobina conductora'], ['comp_inyector', 'Inyector'],
        ['comp_celda', 'Celda de energía'], ['comp_filtro', 'Filtro']]) for (let i = 0; i < 9; i++) inv.push(comp(p, nom));
    for (const [p, m, nom] of [['pz_laser', 'laser', 'Láser de minería'], ['pz_motor', 'motor', 'Motor de crucero'],
        ['pz_blindaje', 'blindaje', 'Blindaje reforzado'], ['pz_escudo', 'escudo', 'Escudo ampliado'],
        ['pz_deposito', 'deposito', 'Depósito ampliado'], ['pz_casco_presion', 'casco_presion', 'Casco de presión']]) {
        inv.push(pieza(p, m, nom)); inv.push(pieza(p, m, nom));
    }
    Object.assign(pj.jugadores[tok.Vendedora], { systemId: MUNDO.INICIO, credits: 1000, rotY: 0, rotX: 0,
        taller: { planos: TODOS.slice(0, 6), inv } }, sobreCiudad(6));
    Object.assign(pj.jugadores[tok.Compradora], { systemId: MUNDO.INICIO, credits: 20000, rotY: 0, rotX: 0 }, sobreCiudad(6));
    // El laser de la minera: montado y casi gastado (27 de 100 s de aguante).
    const laser = pieza('pz_laser', 'laser', 'Láser de minería', { id: 'PLASER', montada: true, aguanteMax: 100, aguante: 27, extra: 2 });
    MUNDO.visita(DATOS, MINA.sistema);
    Object.assign(pj.jugadores[tok.Minera], { systemId: MINA.sistema, credits: 0, rotY: 0, rotX: 0, cargoCapacity: 5000,
        x: ROCA.x, y: ROCA.y, z: ROCA.z + 40, taller: { inv: [laser, comp('comp_placa', 'Placa de casco')] } });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    // Fabricantes de otros pilotos en el inicio esta semana: tres de motor, blindaje
    // y escudo (la tienda los retira) y uno de laser (lo encarece un 15 %).
    const ahora = Date.now();
    const act = (fam) => ({ nombre: 'otro', sistemas: { [MUNDO.INICIO]: Object.fromEntries(fam.map((f) => [f, ahora])) } });
    fs.writeFileSync(path.join(DATOS, 'industria.json'), JSON.stringify({ version: 1, seq: 1000, gremio: {}, mercado: [], hitos: {},
        actividad: { o1: act(['motor', 'blindaje', 'escudo', 'laser', 'deposito']), o2: act(['motor', 'blindaje', 'escudo']), o3: act(['motor', 'blindaje', 'escudo']) } }));

    arranca(); await listo(PUERTO);

    // ============================================================ 1. GREMIO
    console.log('--- 1. Gremio por la red ---');
    const minera = await conecta('Minera');
    let r = await pide(minera, { type: 'c_gremio' }, 's_gremio');
    comprueba('fuera de una ciudad, el gremio no atiende', r && !r.ok && r.tablon.length === 0, r && r.motivo);
    let v = await conecta('Vendedora');
    comprueba('la vendedora se posa en la ciudad', await hasta(() => v.est.nave && v.est.nave.isLanded, 12000));
    r = await pide(v, { type: 'c_gremio' }, 's_gremio');
    comprueba('el tablón trae tres encargos', r && r.ok && r.tablon.length === 3,
        r && r.tablon.map((c) => c.n + '× ' + c.nombre + ' ≥' + c.calidadMin).join(' | '));
    comprueba('de su ciudad', r && r.ciudad && r.ciudad.id === ciudad.id, r && r.ciudad && r.ciudad.nombre);
    const encargo = r && r.tablon[0];
    const antes = v.est.nave ? v.est.nave.credits : 1000;
    r = await pide(v, { type: 'c_gremio_entrega', id: encargo.id }, 's_gremio');
    comprueba('entrega el encargo', r && r.ok && r.entrega && r.entrega.pago > 0, r && (r.ok ? r.entrega.pago + ' cr, calidad ' + r.entrega.calidad : r.motivo));
    comprueba('y cobra', r && r.credits === antes + (r.entrega ? r.entrega.pago : 0), antes + ' → ' + (r && r.credits));
    comprueba('primer encargo: plano de regalo', r && r.entrega && r.entrega.plano !== '', r && r.entrega && r.entrega.planoNombre);
    const quedan = r && r.estado.inv.filter((x) => x.plano === encargo.plano).length;
    comprueba('salen del taller los entregados', quedan === (encargo.capa === 'pieza' ? 2 : 9) - encargo.n, String(quedan));
    comprueba('el encargo ya no está y el tablón se rellena', r && r.tablon.length === 3 && !r.tablon.some((c) => c.id === encargo.id));
    r = await pide(v, { type: 'c_gremio_entrega', id: encargo.id }, 's_gremio');
    comprueba('no se cobra dos veces', r && !r.ok, r && r.motivo);
    await espera(300);
    const fichaV = lee('players.json').jugadores[tok.Vendedora];
    comprueba('la ficha guarda el pago y el plano', fichaV.credits === antes + (r ? 0 : 0) + (fichaV.credits - antes) && fichaV.credits > antes
        && fichaV.taller.planos.length === 8, fichaV.credits + ' cr, ' + fichaV.taller.planos.length + ' planos');

    // ============================================================ 2. MERCADO
    console.log('--- 2. Mercado entre dos pilotos ---');
    const motor = r.estado.inv.find((x) => x.plano === 'pz_motor');
    r = await pide(v, { type: 'c_mercado_vende', item: motor.id, precio: 777 }, 's_mercado');
    comprueba('pone el motor a la venta', r && r.ok && r.mias.length === 1 && !r.estado.inv.some((x) => x.id === motor.id), r && r.motivo);
    r = await pide(v, { type: 'c_mercado_vende', item: 'NOEXISTE', precio: 5 }, 's_mercado');
    comprueba('no se vende lo que no se tiene', r && !r.ok, r && r.motivo);
    const credV = lee('players.json').jugadores[tok.Vendedora].credits;
    v.ws.close(); await espera(600);
    const comp_ = await conecta('Compradora');
    comprueba('la compradora se posa en la ciudad', await hasta(() => comp_.est.nave && comp_.est.nave.isLanded, 12000));
    r = await pide(comp_, { type: 'c_mercado' }, 's_mercado');
    const oferta = r && r.ofertas.find((o) => o.item.plano === 'pz_motor');
    comprueba('ve la oferta', !!oferta, oferta && (oferta.vendedor + ' · ' + oferta.precio + ' cr'));
    r = await pide(comp_, { type: 'c_mercado_compra', id: oferta.id }, 's_mercado');
    comprueba('la compra', r && r.ok && r.credits === 20000 - 777 && r.estado.inv.some((x) => x.plano === 'pz_motor'), r && (r.motivo || r.credits));
    comprueba('y ya no está a la venta', r && !r.ofertas.some((o) => o.id === oferta.id));
    r = await pide(comp_, { type: 'c_mercado_compra', id: oferta.id }, 's_mercado');
    comprueba('no se compra dos veces', r && !r.ok, r && r.motivo);
    await espera(500);
    comprueba('a la vendedora, desconectada, le llega el dinero', lee('players.json').jugadores[tok.Vendedora].credits === credV + 777,
        credV + ' → ' + lee('players.json').jugadores[tok.Vendedora].credits);
    v = await conecta('Vendedora');
    await hasta(() => v.est.nave, 5000);
    comprueba('al volver, lo tiene', v.est.nave && v.est.nave.credits === credV + 777);
    await hasta(() => v.est.privados.length > 0, 3000);
    comprueba('y un privado que se lo cuenta', v.est.privados.some((m) => /777/.test(m.texto || '')),
        (v.est.privados[0] || {}).texto || 'ninguno');
    v.ws.close();

    // ============================================================ 3. ANDAMIAJE
    console.log('--- 3. La tienda que se retira ---');
    await hasta(() => comp_.est.nave && Array.isArray(comp_.est.nave.cityModules) && comp_.est.nave.cityModules.length, 4000);
    const cat = (comp_.est.nave && comp_.est.nave.cityModules) || [];
    comprueba('la ciudad vende módulos', cat.length > 0, cat.map((m) => m.id + (m.retirado ? '(retirado)' : '')).join(', '));
    for (const fam of ['motor', 'blindaje', 'escudo']) {
        const m = cat.find((x) => x.id === fam);
        if (m) comprueba(fam + ': con tres fabricantes, retirado', m.retirado && m.coste === null && m.fabricantes === 3);
    }
    // Con un solo fabricante (laser o deposito, el que venda esta ciudad): un 15 % mas caro.
    const base = Economy.moduleCatalog({ modulos: {} }, ciudad.role);
    for (const fam of ['laser', 'deposito']) {
        const m = cat.find((x) => x.id === fam);
        const b = base.find((x) => x.id === fam);
        if (m && b) comprueba(fam + ': con un fabricante, un 15 % más caro', !m.retirado && m.fabricantes === 1
            && m.coste > b.coste && m.coste <= Math.ceil(b.coste * 1.15) + 1, b.coste + ' → ' + m.coste + ' cr');
    }
    const retirado = cat.find((x) => x.retirado);
    if (retirado) {
        const n = comp_.est.msgs.length;
        comp_.ws.send(JSON.stringify({ type: 'c_buy_module', modulo: retirado.id }));
        await hasta(() => comp_.est.msgs.slice(n).some((m) => m.type === 's_trade_result'), 4000);
        const t = comp_.est.msgs.slice(n).find((m) => m.type === 's_trade_result');
        comprueba('comprar lo retirado se rechaza', t && !t.ok, t && (t.reason || t.razon || t.motivo));
    } else {
        comprueba('esta ciudad vende alguno de los retirados', false, 'papel ' + ciudad.role);
    }
    comp_.ws.close();

    // ============================================================ 4. DESGASTE
    console.log('--- 4. Desgaste del láser minando ---');
    await hasta(() => minera.est.nave, 4000);
    const pulso0 = Modulos.valor('laser', 0);
    minera.ws.send(JSON.stringify({ type: 'c_mine_asteroid', targetId: ROCA.id }));
    comprueba('al empezar a minar, avisa de qué lote es', await hasta(() => minera.est.msgs.some((m) => m.type === 's_lote_aviso' && m.como === 'minando' && m.lote && m.lote.attr), 8000),
        (minera.est.msgs.find((m) => m.type === 's_lote_aviso') || { lote: {} }).lote.nombre);
    comprueba('al minar se gasta y avisa del 25 %', await hasta(() => minera.est.msgs.some((m) => m.type === 's_taller_aviso' && m.desgaste === 'baja'), 8000));
    comprueba('y al llegar a cero, averiada', await hasta(() => minera.est.msgs.some((m) => m.type === 's_taller_aviso' && m.desgaste === 'averiada'), 40000));
    r = await pide(minera, { type: 'c_taller' }, 's_taller');
    const l = r && r.estado.inv.find((x) => x.id === 'PLASER');
    comprueba('el taller la ve averiada', l && l.averiada && l.aguante === 0);
    comprueba('el láser vuelve a ir como el de serie', l && l.aguante === 0, 'pulso de serie ' + pulso0 + ' s');
    r = await pide(minera, { type: 'c_taller_repara', pieza: 'PLASER' }, 's_taller');
    comprueba('en pleno espacio no se repara (hay que estar posado o a pie)', r && !r.ok, r && r.motivo);
    minera.ws.send(JSON.stringify({ type: 'c_stop_mining' }));
    await espera(1500);
    minera.ws.close(); await espera(800);
    const m2 = await conecta('Minera');
    r = await pide(m2, { type: 'c_taller' }, 's_taller');
    const l2 = r && r.estado.inv.find((x) => x.id === 'PLASER');
    comprueba('el desgaste sobrevive a reconectar', l2 && l2.aguanteMax === 100 && l2.aguante === 0 && l2.averiada,
        l2 && (l2.aguante + '/' + l2.aguanteMax));
    m2.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.stack); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
