/**
 * REPARAR A PIE Y EL CUADRO, EN EL JUEGO REAL (fases 3 y 4 de los sistemas)
 *
 *     node server/tests/sistemas_reparar_en_juego.js
 *
 * Un servidor de verdad, con datos temporales y reparaciones rapidas
 * (NAVES_REPARA_S_POR_MIN=0.5):
 *   - desde los mandos no se repara; a pie (la nave se aparca sola) si;
 *   - sin componentes en el taller dice cuales faltan;
 *   - con ellos, el bucle termina la reparacion, gasta los componentes y
 *     avisa con el estado nuevo; todo queda en la ficha;
 *   - un disyuntor abierto desde la cabina apaga el escudo y se guarda.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_sistemas_reparar_'));
const PUERTO = 8243;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle !== '' ? '   ' + detalle : ''}`);
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) { if (cond()) return true; await espera(100); }
    return cond();
}

let servidor = null;
function arranca(extra = {}) {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_REPARA_S_POR_MIN: '0.5' }, extra),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'pipe'],
    });
    servidor.stderr.on('data', (d) => process.stdout.write('       [srv!] ' + d));
}
function mata() {
    return new Promise((res) => {
        if (!servidor) return res();
        const plazo = setTimeout(res, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        servidor.kill();
    });
}
function conecta(nombre = 'PilotaMecanica') {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO, { maxPayload: 64 * 1024 * 1024 });
        const est = { token: '', yo: '', nave: null, reparando: [], reparado: [], sistemas: [], niega: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoReparar1' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_init') est.yo = m.playerId;
            if (m.type === 's_auth_success') { est.token = m.token; resolve({ ws, est }); }
            if (m.type === 's_world_state') for (const s of m.ships || []) if (s.id === est.yo) est.nave = s;
            if (m.type === 's_sistema_reparando') est.reparando.push(m);
            if (m.type === 's_sistema_reparado') est.reparado.push(m);
            if (m.type === 's_sistemas') est.sistemas.push(m);
            if (m.type === 's_sistemas_niega') est.niega.push(m.que);
        });
    });
}
function ficha(token, cambios) {
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[token], typeof cambios === 'function' ? cambios(pj.jugadores[token]) : cambios);
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
}
const leeFicha = (token) => JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8')).jugadores[token];
const celda = (i) => ({ id: 'KT' + i, tipo: 'comp', plano: 'comp_celda', nombre: 'Celda de energía', calidad: 0.4 + i * 0.1,
    stats: {}, attr: {}, lote: '', fabricante: '' });

(async () => {
    arranca(); await listo(PUERTO);
    let c = await conecta();
    const token = c.est.token;
    await hasta(() => c.est.nave, 5000);
    c.ws.close(); await espera(1500); await mata();

    console.log('--- Baterias rotas y el taller vacio');
    ficha(token, (f) => ({ sistemas: { salud: { bateria: 0.2 }, lineas: {} }, taller: Object.assign({}, f.taller || {}, { inv: [] }) }));
    arranca(); await listo(PUERTO);
    c = await conecta();
    await hasta(() => c.est.nave, 5000);
    const manda = (o) => c.ws.send(JSON.stringify(o));
    manda({ type: 'c_sistema_repara', pieza: 'bateria' });
    await hasta(() => c.est.reparando.length > 0, 3000);
    comprueba('desde los mandos no se repara', c.est.reparando[0] && c.est.reparando[0].motivo === 'no_a_pie', JSON.stringify(c.est.reparando[0]));
    const n = c.est.nave;
    manda({ type: 'c_disembark', escala: 1, x: n.x + 2, y: n.y, z: n.z, hx: 0, hy: 0, hz: 1, ux: 0, uy: 1, uz: 0 });
    await espera(600);
    manda({ type: 'c_sistema_repara', pieza: 'bateria' });
    await hasta(() => c.est.reparando.length > 1, 3000);
    const r1 = c.est.reparando[1] || {};
    comprueba('a pie, sin componentes dice cuales faltan', r1.motivo === 'faltan_componentes' && r1.faltan && r1.faltan.comp_celda === 2, JSON.stringify(r1));
    c.ws.close(); await espera(1500); await mata();

    console.log('--- Con dos celdas en el taller');
    ficha(token, (f) => ({ taller: Object.assign({}, f.taller, { inv: [celda(1), celda(2), celda(3)] }) }));
    arranca(); await listo(PUERTO);
    c = await conecta();
    await hasta(() => c.est.nave, 5000);
    const m2 = (o) => c.ws.send(JSON.stringify(o));
    const n2 = c.est.nave;
    m2({ type: 'c_disembark', escala: 1, x: n2.x + 2, y: n2.y, z: n2.z, hx: 0, hy: 0, hz: 1, ux: 0, uy: 1, uz: 0 });
    await espera(600);
    m2({ type: 'c_sistema_repara', pieza: 'bateria' });
    await hasta(() => c.est.reparando.length > 0, 3000);
    const r2 = c.est.reparando[0] || {};
    comprueba('empieza y dice cuanto tarda', r2.ok && r2.segundos >= 3 && r2.trabajo.herramienta === 'llave', JSON.stringify(r2));
    const hecho = await hasta(() => c.est.reparado.length > 0, 12000);
    const rr = c.est.reparado[0] || {};
    comprueba('el bucle la termina', hecho && rr.trabajo && rr.trabajo.id === 'bateria', JSON.stringify(rr).slice(0, 160));
    comprueba('gasta dos celdas', rr.gastados && rr.gastados.length === 2);
    comprueba('y manda el estado nuevo, con las baterias sanas', rr.estado && rr.estado.piezas.bateria && rr.estado.piezas.bateria.salud === undefined);

    console.log('--- El cuadro desde la cabina');
    m2({ type: 'c_cuadro', disyuntor: 'cuadro.barras~escudo_gen.pot', abierto: true });
    await hasta(() => c.est.sistemas.some((s) => s.estado && s.estado.cuadro), 3000);
    const e = (c.est.sistemas.find((s) => s.estado && s.estado.cuadro) || {}).estado || {};
    comprueba('abrir el disyuntor del escudo lo apaga', e.piezas && e.piezas.escudo_gen.op === 0 && e.cuadro.abiertos.includes('cuadro.barras~escudo_gen.pot'));
    m2({ type: 'c_cuadro', prioridad: 'reactor', valor: 3 });
    await hasta(() => c.est.niega.length > 0, 3000);
    comprueba('lo vital no se toca', c.est.niega.includes('vital'), JSON.stringify(c.est.niega));
    c.ws.close(); await espera(1500); await mata();

    const f = leeFicha(token);
    comprueba('en la ficha: baterias sanas', !(f.sistemas.salud || {}).bateria, JSON.stringify(f.sistemas));
    comprueba('...la celda que sobro, la mejor', f.taller.inv.length === 1 && f.taller.inv[0].id === 'KT3', JSON.stringify(f.taller.inv.map((x) => x.id)));
    comprueba('...y el disyuntor abierto', f.sistemas.cuadro && f.sistemas.cuadro.abiertos.includes('cuadro.barras~escudo_gen.pot'));

    console.log('--- Un compañero de escuadron repara la nave');
    arranca(); await listo(PUERTO);
    let a = await conecta('MecanicoAmigo');
    const tokenA = a.est.token;
    a.ws.close(); await espera(1500); await mata();
    ficha(token, { sistemas: { salud: { imu: 0.1 }, lineas: {} } });
    ficha(tokenA, (f) => ({ taller: Object.assign({}, f.taller || {}, { inv: [{ id: 'KF1', tipo: 'comp', plano: 'comp_filtro', nombre: 'Filtro', calidad: 0.5, stats: {}, attr: {}, lote: '', fabricante: '' }] }) }));
    arranca({ NAVES_TEST_POSADO: '1' }); await listo(PUERTO);
    c = await conecta();
    a = await conecta('MecanicoAmigo');
    await hasta(() => c.est.nave && a.est.nave, 5000);
    const mA = (o) => a.ws.send(JSON.stringify(o));
    mA({ type: 'c_disembark', escala: 1, x: a.est.nave.x + 2, y: a.est.nave.y, z: a.est.nave.z });
    await espera(500);
    mA({ type: 'c_entra_interior', shipId: c.est.yo });
    await espera(600);
    mA({ type: 'c_sistema_repara', pieza: 'imu', nave: c.est.yo });
    await hasta(() => a.est.reparando.length > 0, 3000);
    comprueba('sin ser de su escuadron no se toca la nave ajena', (a.est.reparando[0] || {}).motivo === 'no_es_companero', JSON.stringify(a.est.reparando[0]));
    c.ws.send(JSON.stringify({ type: 'c_grupo_invitar', nombre: 'MecanicoAmigo' }));
    await espera(800);
    mA({ type: 'c_grupo_responder', si: true });
    await espera(800);
    mA({ type: 'c_sistemas_pide', nave: c.est.yo });
    await hasta(() => a.est.sistemas.some((x) => x.nave === c.est.yo), 3000);
    const vista = a.est.sistemas.find((x) => x.nave === c.est.yo);
    comprueba('ya en el escuadron, ve el estado de la nave del compañero', vista && vista.estado.piezas.imu.salud === 0.1);
    mA({ type: 'c_sistema_repara', pieza: 'imu', nave: c.est.yo });
    await hasta(() => a.est.reparando.length > 1, 3000);
    comprueba('y empieza a reparar', (a.est.reparando[1] || {}).ok === true && a.est.reparando[1].nave === c.est.yo, JSON.stringify(a.est.reparando[1]));
    await hasta(() => a.est.reparado.length > 0 && c.est.reparado.length > 0, 12000);
    comprueba('al terminar se entera quien repara', (a.est.reparado[0] || {}).nave === c.est.yo);
    comprueba('y la dueña, con su nombre y su estado nuevo', (c.est.reparado[0] || {}).por === 'MecanicoAmigo'
        && c.est.reparado[0].estado.piezas.imu.salud === undefined, JSON.stringify(c.est.reparado[0] || {}).slice(0, 160));
    a.ws.close(); c.ws.close(); await espera(1500); await mata();
    comprueba('el filtro lo puso el compañero', !leeFicha(tokenA).taller.inv.some((x) => x.id === 'KF1'));
    comprueba('y la nave de ella queda sana en su ficha', !(leeFicha(token).sistemas.salud || {}).imu);

    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch(async (e) => { console.log(e); await mata(); process.exit(1); });
