/**
 * LOS SISTEMAS DE A BORDO EN EL JUEGO REAL (server/sistemas_nave/)
 *
 *     node server/tests/sistemas_nave_en_juego.js
 *
 * Un servidor de verdad, con datos temporales:
 *   - un piloto nuevo pide el plano y el estado y recibe una nave sana;
 *   - una ficha de antes de los sistemas entra sana y no guarda nada;
 *   - lo roto se guarda en la ficha, vuelve al reconectar y se ve en el
 *     estado (un motor reventado, una linea cortada), y lo inventado se tira.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_sistemas_'));
const PUERTO = 8237;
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
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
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
function conecta() {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO, { maxPayload: 64 * 1024 * 1024 });
        const est = { token: '', sistemas: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoSistemas', password: 'BancoSistemas1' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_auth_success') { est.token = m.token; resolve({ ws, est }); }
            if (m.type === 's_sistemas') est.sistemas.push(m);
        });
    });
}
const leeFicha = (token) => JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8')).jugadores[token];
function ficha(token, cambios) {
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    for (const [k, v] of Object.entries(cambios)) {
        if (v === undefined) delete pj.jugadores[token][k];
        else pj.jugadores[token][k] = v;
    }
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
}
async function pide(c, plano) {
    const n = c.est.sistemas.length;
    c.ws.send(JSON.stringify({ type: 'c_sistemas_pide', plano }));
    await hasta(() => c.est.sistemas.length > n, 4000);
    return c.est.sistemas[n] || null;
}

(async () => {
    console.log('--- Un piloto nuevo');
    arranca(); await listo(PUERTO);
    let c = await conecta();
    const token = c.est.token;
    let m = await pide(c, true);
    comprueba('responde con el plano y el estado', m && m.plano && m.estado);
    comprueba('el plano trae fichas, piezas y recorridos', m && m.plano.piezas.length > 50 && m.plano.lineas.length > 100
        && m.plano.tipos.reactor && m.plano.tipos.reactor.fallos.length > 0 && m.plano.lineas[0].recorrido.length >= 2,
        m && `${m.plano.piezas.length} piezas, ${m.plano.lineas.length} lineas`);
    comprueba('la nave esta sana', m && Object.values(m.estado.piezas).every((e) => e.op === 1 && e.rend === 1));
    comprueba('control de vuelo con los dos canales', m && m.estado.fx.control.canales === 2 && m.estado.fx.control.acoplado);
    m = await pide(c, false);
    comprueba('sin pedirlo, el plano no se repite', m && !m.plano && m.estado);
    c.ws.close(); await mata();
    comprueba('una nave sana no guarda nada roto', (() => {
        const f = leeFicha(token).sistemas;
        return !f || (!Object.keys(f.salud || {}).length && !Object.keys(f.lineas || {}).length);
    })(), JSON.stringify(leeFicha(token).sistemas));

    console.log('--- Una ficha de antes de los sistemas');
    ficha(token, { sistemas: undefined });
    arranca(); await listo(PUERTO);
    c = await conecta();
    m = await pide(c, false);
    comprueba('entra sana', m && Object.values(m.estado.piezas).every((e) => e.op === 1));
    c.ws.close(); await mata();

    console.log('--- Lo roto se guarda y vuelve');
    ficha(token, { sistemas: {
        salud: { motor_1: 0, reactor: 0.5, pieza_inventada: 0.2 },
        lineas: { 'nodo_proa.datos~nodo_ge.datos': 'cortada', 'linea~inventada': 'cortada' },
    } });
    arranca(); await listo(PUERTO);
    c = await conecta();
    m = await pide(c, false);
    const e = m && m.estado;
    comprueba('el motor 1 sigue reventado', e && e.piezas.motor_1.op === 0 && e.piezas.motor_1.salud === 0);
    comprueba('el reactor a media salud sigue entero', e && e.piezas.reactor.op === 1 && e.piezas.reactor.salud === 0.5);
    comprueba('sin datos a la gondola de estribor, sus motores no van', e && e.piezas.motor_3.op === 0 && e.piezas.motor_4.op === 0
        && e.lineas['nodo_proa.datos~nodo_ge.datos'] === 'cortada');
    comprueba('y solo empuja el motor 2', e && e.fx.ejes.avance < 0.35 && e.fx.postcombustion === 0.25,
        e && `avance ${e.fx.ejes.avance}, postcombustion ${e.fx.postcombustion}`);
    // Al desconectar se anota la ficha; se le da un momento para escribirla.
    c.ws.close(); await espera(1500); await mata();
    const f = leeFicha(token).sistemas;
    comprueba('la ficha guarda lo roto y tira lo inventado', f
        && JSON.stringify(f) === JSON.stringify({ salud: { motor_1: 0, reactor: 0.5 }, lineas: { 'nodo_proa.datos~nodo_ge.datos': 'cortada' } }),
        JSON.stringify(f));

    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch(async (e) => { console.log(e); await mata(); process.exit(1); });
