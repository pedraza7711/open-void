/**
 * TALLER CONTRA UN SERVIDOR DE VERDAD:  node server/tests/taller_en_juego.js
 *
 * Un piloto con mineral de un lote en la bodega y una casa:
 *   - c_lotes enseña de que lote es cada unidad;
 *   - guardar en el almacen conserva el lote;
 *   - fabricar en el taller exige estar a pie en casa;
 *   - componentes, experimentacion, una pieza, montarla y que la nave mejore;
 *   - todo sobrevive a un reinicio.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8121;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// Las parcelas de las casas: de verdad, en el planeta del sistema de inicio (_mundo.js).
const MUNDO_CASAS = require('./_mundo');
const parcelaCasa = (k) => { const p = MUNDO_CASAS.parcela(MUNDO_CASAS.PRINCIPAL, k);
    return { systemId: MUNDO_CASAS.INICIO, planetId: MUNDO_CASAS.PRINCIPAL.id, nx: p.nx, ny: p.ny, nz: p.nz,
        platformRadius: p.platformRadius, talud: p.talud, deckRadius: p.deckRadius, baseRadius: p.baseRadius }; };
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_taller_'));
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
        const est = { token: '', planeta: null, msgs: [], yo: null };
        ws.on('open', () => ws.send(JSON.stringify(Object.assign({ type: 'c_auth', name: nombre, password: 'BancoTaller123' }, token ? { token } : {}))));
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
const CASA = { id: 'casa_T', ownerName: 'Forjadora', ...parcelaCasa(0),
     seed: 1, nivel: 1, objetos: [], almacen: {} };
const BUENO = { pur: 880, dur: 900, con: 700, ene: 400, est: 850 };

(async () => {
    arranca(); await listo(PUERTO);
    let c = await conecta('Forjadora'); const token = c.est.token; c.ws.close();
    await espera(400); await mata();

    // Un lote bueno registrado, mineral suyo en la bodega y una casa.
    fs.writeFileSync(path.join(DATOS, 'lotes.json'), JSON.stringify({ version: 1, lotes: {
        LBUENO: { id: 'LBUENO', clase: 'Feldespato', sistema: MUNDO_CASAS.INICIO, nombre: 'Orvane', attr: BUENO, excepcional: '',
            nace: Date.now() - 1e6, muere: Date.now() + 1e9, reservas: 9000, gastado: 0, descubridor: '' } } }));
    const p = lee('players.json');
    const f = p.jugadores[token];
    f.cargoHold = { Feldespato: 40, Corindón: 0, 'Agua Pesada': 0, Piroxeno: 0 };
    f.lotes = { Feldespato: { LBUENO: 30 } };
    f.cargoCapacity = 5000;
    f.taller = { planos: ['comp_placa', 'pz_blindaje'] };
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(p));
    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [Object.assign({ ownerToken: token }, CASA)] }));

    arranca(); await listo(PUERTO);
    c = await conecta('Forjadora', token);
    const P = c.est.planeta;
    const pose = (dx) => ({ x: P.x + CASA.nx * CASA.deckRadius + dx, y: P.y + CASA.ny * CASA.deckRadius, z: P.z + CASA.nz * CASA.deckRadius,
        headingX: 0, headingY: 0, headingZ: 1, upX: CASA.nx, upY: CASA.ny, upZ: CASA.nz });

    console.log('--- Lotes ---');
    let r = await pide(c, { type: 'c_lotes' }, 's_lotes');
    const v = r && r.bodega.Feldespato;
    comprueba('la bodega dice de qué lote es', v && v.length === 2 && v[0].nombre === 'Orvane' && v[0].n === 30 && v[1].id === 'COMUN' && v[1].n === 10,
        JSON.stringify(v && v.map((x) => x.nombre + ' ' + x.n)));

    console.log('--- Taller ---');
    r = await pide(c, { type: 'c_taller_empieza', plano: 'comp_placa', elegidas: [] }, 's_taller');
    comprueba('desde la nave no se fabrica', r && !r.ok, r && r.motivo);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_disembark', escala: 1 }, pose(3)))); await espera(200);
    c.ws.send(JSON.stringify(Object.assign({ type: 'c_foot_pose' }, pose(6)))); await espera(200);
    r = await pide(c, { type: 'c_home_store', item: 'Feldespato', cantidad: 40, lote: 'LBUENO' }, 's_home_result');
    comprueba('guardar en el almacén conserva el lote', r && r.ok && r.almacenLotes.Feldespato.find((x) => x.id === 'LBUENO').n === 30,
        JSON.stringify(r && r.almacenLotes));
    for (let i = 0; i < 3; i++) {
        r = await pide(c, { type: 'c_taller_empieza', plano: 'comp_placa', elegidas: ['alm|Feldespato|LBUENO'] }, 's_taller');
        if (i === 0) {
            comprueba('a pie en casa sí', r && r.ok && r.estado.proto, r && r.motivo);
            comprueba('calidad del lote', r && r.estado.proto.stats.dur.base === 0.894, JSON.stringify(r && r.estado.proto.stats));
            const e = await pide(c, { type: 'c_taller_experimenta', stat: 'dur' }, 's_taller');
            comprueba('experimentar responde', e && e.ok && ['exito', 'critico', 'nada', 'fallo', 'roto'].includes(e.resultado), e && e.resultado);
            if (e && e.resultado === 'roto') { i--; continue; }
        }
        r = await pide(c, { type: 'c_taller_termina' }, 's_taller');
    }
    const placas = r && r.estado.inv.filter((x) => x.plano === 'comp_placa');
    comprueba('tres placas en el taller', placas && placas.length === 3, placas && placas.map((x) => x.calidad).join(', '));
    r = await pide(c, { type: 'c_taller_empieza', plano: 'pz_blindaje' }, 's_taller');
    comprueba('pieza con las placas', r && r.ok, r && r.motivo);
    r = await pide(c, { type: 'c_taller_termina' }, 's_taller');
    const pieza = r && r.item;
    comprueba('sale el blindaje', pieza && pieza.tipo === 'pieza' && pieza.mejoraModulo > 0, pieza && ('+' + pieza.mejoraModulo + ' ' + pieza.unidad));
    r = await pide(c, { type: 'c_taller_monta', pieza: pieza.id }, 's_taller');
    comprueba('se monta', r && r.ok && r.estado.inv.find((x) => x.id === pieza.id).montada);
    await espera(300);
    const ficha = lee('players.json').jugadores[token];
    comprueba('la ficha guarda el taller', ficha.taller && ficha.taller.inv.some((x) => x.id === pieza.id && x.montada));

    console.log('--- Reinicio ---');
    c.ws.close(); await espera(400); await mata();
    arranca(); await listo(PUERTO);
    c = await conecta('Forjadora', token);
    r = await pide(c, { type: 'c_taller' }, 's_taller');
    comprueba('la pieza sigue montada', r && r.estado.inv.some((x) => x.id === pieza.id && x.montada));
    const casa = lee('viviendas.json').casas[0];
    comprueba('el almacén guarda sus lotes', casa.lotes && casa.lotes.Feldespato && casa.lotes.Feldespato.COMUN === 10 && !casa.lotes.Feldespato.LBUENO,
        JSON.stringify(casa.lotes));
    const lotes = lee('lotes.json');
    comprueba('el registro de lotes sigue', !!lotes.lotes.LBUENO);
    c.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.stack); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
