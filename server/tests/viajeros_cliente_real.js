/**
 * VIAJEROS DE PRINCIPIO A FIN EN EL JUEGO REAL
 *
 *     VENTANA=1 FOTOS=<dir> node server/tests/viajeros_cliente_real.js
 *
 * Siembra un piloto 40 m sobre la pista de un pueblo del planeta del inicio
 * que tiene otro pueblo a 15-150 km, y lanza client/tests/viajeros_juego_real.gd
 * con Main.tscn de verdad (FASE 1: terminal, aceptar, embarcar, volar, anunciar).
 * Luego apaga el servidor, lleva la nave 40 m sobre el pueblo de destino del
 * encargo y la posa con un bot (c_land): bajan y se liquida. FASE 2: el
 * cliente abre el parte de vuelo de ese recibo. Sin VENTANA no hay fotos.
 *
 * PARA JUGARLO A MANO (la prueba de fuego): JUGAR=1 deja la nave 40 m sobre
 * ese pueblo con 20.000 cr y te da los mandos, sin probar nada (como PilotoCarga,
 * con tests/estacion_jugar.gd). Datos temporales: no toca server/data.
 *
 *     JUGAR=1 node server/tests/viajeros_cliente_real.js
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');
const Viajeros = require('../viajeros.js');
const M = require('./_mundo');

const PUERTO = 8133;
// Asientos de pasaje (fase 2) en la bodega de babor de la Laborer, mirando al
// pasillo: sin asientos no hay plazas (server/deco_nave.js plazasDe).
const ASIENTOS = { decoNaveSeq: 3, regaloAsientos: true, decoNave: [
    { id: 'n1', tipo: 'ps_banco_pasaje', x: 8.5, y: 0.08, z: -3.0, giro: Math.PI },
    { id: 'n2', tipo: 'ps_butaca', x: 6.0, y: 0.08, z: -3.0, giro: Math.PI },
    { id: 'n3', tipo: 'ps_butaca_acolchada', x: 4.0, y: 0.08, z: -3.0, giro: Math.PI },
] };

const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_viajeros_real_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
let servidor = null;
const arranca = () => { servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }), cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'] }); };
const mata = () => new Promise((res) => {
    if (!servidor) return res();
    const plazo = setTimeout(res, 4000);
    servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    servidor.kill(); servidor = null;
});
const lee = (f) => JSON.parse(fs.readFileSync(path.join(DATOS, f), 'utf8'));
const escribe = (f, d) => fs.writeFileSync(path.join(DATOS, f), JSON.stringify(d));
function token(nombre, clave = 'BancoViajeros123') {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: clave })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}
function godot(fase, puestoId) {
    const args = ['--path', CLIENTE, '--script', 'tests/viajeros_juego_real.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PUESTO_ID: puestoId, FASE: String(fase) }),
        encoding: "utf8", timeout: 380000,
    });
    const salida = (r.stdout || '') + (r.stderr || '');
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|SCRIPT ERROR|ERROR/.test(x)).join('\n'));
    return r.status === 0;
}

(async () => {
    const planeta = Object.assign({}, M.PRINCIPAL);
    const C = [planeta.x, planeta.y, planeta.z];
    const ps = Puestos.generaPuestos(planeta, M.ciudades(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    const origen = ps.find((a) => ps.some((b) => b.id !== a.id && Viajeros.km(a, b, planeta) >= 15 && Viajeros.km(a, b, planeta) <= 150));
    const sobre = (puesto, alto) => {
        const p = Puestos.pista(puesto);
        return { x: C[0] + p.x + puesto.nx * alto, y: C[1] + p.y + puesto.ny * alto, z: C[2] + p.z + puesto.nz * alto };
    };
    console.log(`(pueblo de origen: ${origen.nombre})`);
    if (process.env.JUGAR) {
        arranca(); await M.listo(PUERTO);
        const tj = await token('PilotoCarga', 'BancoIFCS123');
        await mata();
        const pjj = lee('players.json');
        Object.assign(pjj.jugadores[tj], Object.assign({ systemId: M.INICIO, rotY: 0, rotX: 0, credits: 20000 }, ASIENTOS, sobre(origen, 40)));
        escribe('players.json', pjj);
        arranca(); await M.listo(PUERTO);
        console.log(`Listo: 40 m sobre ${origen.nombre}. Pósate, baja, ve a la terminal [E] y abre la pestaña Viajeros. Cierra la ventana para terminar.`);
        spawnSync(GODOT, ['--path', CLIENTE, '--script', 'tests/estacion_jugar.gd'], {
            env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO }), stdio: 'ignore', timeout: 3 * 3600 * 1000,
        });
        await mata();
        try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
        process.exit(0);
    }
    arranca(); await M.listo(PUERTO);
    const t = await token('PilotoViajero');
    await mata();
    let pj = lee('players.json');
    Object.assign(pj.jugadores[t], Object.assign({ systemId: M.INICIO, rotY: 0, rotX: 0, credits: 20000 }, ASIENTOS, sobre(origen, 40)));
    escribe('players.json', pj);

    arranca(); await M.listo(PUERTO);
    let ok = godot(1, origen.id);
    await espera(500); await mata();

    const activos = Object.values(lee('viajeros.json').activos || {});
    if (!activos.length) { console.log('  MAL  no quedó ningún encargo activo tras la fase 1'); ok = false; }
    else {
        const destino = ps.find((x) => x.id === activos[0].destino);
        console.log(`--- El lanzador lleva la nave a ${destino.nombre} (${activos[0].km} km) y la posa ---`);
        pj = lee('players.json');
        Object.assign(pj.jugadores[t], Object.assign({ isLanded: false, isOnFoot: false, isParked: false, landedOnId: null }, sobre(destino, 40)));
        escribe('players.json', pj);
        arranca(); await M.listo(PUERTO);
        const liquidado = await new Promise((resolve) => {
            const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
            const fin = setTimeout(() => { ws.close(); resolve(null); }, 60000);
            ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoViajero', password: 'BancoViajeros123', token: t })));
            ws.on('message', (b) => {
                const m = JSON.parse(b.toString());
                if (m.type === 's_init') setTimeout(() => ws.send(JSON.stringify({ type: 'c_land' })), 1500);
                if (m.type === 's_viajeros_evento') {
                    const e = m.eventos.find((x) => x.tipo === 'liquidado');
                    if (e) { clearTimeout(fin); ws.close(); resolve(e.recibo); }
                }
            });
        });
        console.log(liquidado ? `  OK   se posa en el destino y se liquida   ${liquidado.total} cr, ${liquidado.estrellas}★, ${liquidado.parte.puntos.length} puntos`
            : '  MAL  no se liquidó en el destino');
        ok = ok && !!liquidado;
        await espera(800);
        ok = godot(2, destino.id) && ok;
    }
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(ok ? '\nTODO CORRECTO' : '\nFALLOS');
    process.exit(ok ? 0 : 1);
})();
