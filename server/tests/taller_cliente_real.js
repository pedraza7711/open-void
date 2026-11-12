/**
 * EL TALLER EN EL JUEGO REAL
 *
 *     VENTANA=1 FOTOS=<dir> node server/tests/taller_cliente_real.js
 *
 * Siembra a "Forjadora" con la nave posada junto a su casa (NAVES_TEST_POSADO),
 * mineral de dos lotes en el almacen, unas cajas refinadas en casa, los
 * planos del blindaje y el laser, y lanza client/tests/taller_juego_real.gd
 * con Main.tscn de verdad: baja a pie, abre el taller con [N], fabrica,
 * experimenta, hace una pieza, la monta y saca capturas.
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8090;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// Las parcelas de las casas: de verdad, en el planeta del sistema de inicio (_mundo.js).
const MUNDO_CASAS = require('./_mundo');
const parcelaCasa = (k) => { const p = MUNDO_CASAS.parcela(MUNDO_CASAS.PRINCIPAL, k);
    return { systemId: MUNDO_CASAS.INICIO, planetId: MUNDO_CASAS.PRINCIPAL.id, nx: p.nx, ny: p.ny, nz: p.nz,
        platformRadius: p.platformRadius, talud: p.talud, deckRadius: p.deckRadius, baseRadius: p.baseRadius }; };
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_taller_real_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1', NAVES_TALLER_SERIE_S: '4' }),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});

(async () => {
    let s = arranca(); await listo(PUERTO);
    const token = await new Promise((res) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'Forjadora', password: 'BancoTaller123' })));
        ws.on('message', (b) => { const m = JSON.parse(b); if (m.type === 's_auth_success') { ws.close(); res(m.token); } });
    });
    await mata(s);
    const ahora = Date.now();
    const lote = (id, clase, nombre, attr, excepcional = '') => ({ id, clase, sistema: MUNDO_CASAS.INICIO, nombre, attr, excepcional,
        nace: ahora - 3 * 864e5, muere: ahora + 9 * 864e5, reservas: 9000, gastado: 1200, descubridor: 'Forjadora' });
    fs.writeFileSync(path.join(DATOS, 'lotes.json'), JSON.stringify({ version: 1, lotes: {
        LORVANE: lote('LORVANE', 'Feldespato', 'Orvane', { pur: 820, dur: 910, con: 260, ene: 180, est: 760 }, 'dur'),
        LKESSA: lote('LKESSA', 'Feldespato', 'Kessamir', { pur: 340, dur: 420, con: 120, ene: 90, est: 380 }),
        LSALIR: lote('LSALIR', 'Corindón', 'Salir', { pur: 610, dur: 330, con: 780, ene: 240, est: 520 }),
        LCRIS: lote('LCRIS', 'Cristal Abisal', 'Tenvel', { pur: 900, dur: 260, con: 850, ene: 300, est: 640 }),
    } }));
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[token], {
        credits: 40000,
        cargoHold: { Feldespato: 14, Corindón: 6, 'Agua Pesada': 0, Piroxeno: 0 },
        lotes: { Feldespato: { LORVANE: 8 }, Corindón: { LSALIR: 6 } },
        taller: { planos: ['comp_placa', 'comp_bobina', 'comp_inyector', 'comp_celda', 'comp_filtro', 'cons_botiquin', 'pz_blindaje', 'pz_laser'] },
    });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [{
        id: 'casa_real', ownerToken: token, ownerName: 'Forjadora', ...parcelaCasa(0),
        
        seed: 1, nivel: 1, seqDeco: 1, createdAt: ahora, objetos: [],
        almacen: { Feldespato: 80, Corindón: 40, 'Cristal Abisal': 30 },
        lotes: { Feldespato: { LORVANE: 50, LKESSA: 30 }, Corindón: { LSALIR: 40 }, 'Cristal Abisal': { LCRIS: 30 } },
    }] }));
    s = arranca(); await listo(PUERTO);
    const args = ['--path', CLIENTE, '--script', 'tests/taller_juego_real.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, SALIDA: process.env.FOTOS || '' }),
        encoding: 'utf8', timeout: 360000,
    });
    const salida = (r.stdout || '') + (r.stderr || '');
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|===|TODO|FALLO|DEBUG)|SCRIPT ERROR|ERROR/.test(x)).join('\n'));
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(r.status === 0 ? 0 : 1);
})();
