/**
 * EL PILOTO SENTADO SE VE DESDE FUERA
 *
 *     node server/tests/piloto_visible.js
 *
 * Levanta un servidor propio y conecta dos pilotos. A manda lo que hace en
 * la cabina: mandos de vuelo (las palancas), el asiento acomodado con las
 * flechas (c_asiento), hacia donde mira (c_mirada) y un boton de la placa
 * (c_pulsa). B tiene que verlo en el estado del mundo (campo `cabina`, ver
 * server/piloto_visible.js), que es lo que usa ShipController._cabina_ajena
 * para mover al piloto ajeno. Y lo que se sale de tope, o un boton que no
 * existe, no pasa.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8163;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_piloto_visible_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});

function conecta(nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { yo: '', token: '', naves: {}, n: 0, avisos: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoPiloto123' })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yo = m.playerId;
                        if (m.type === 's_world_state' && st.yo) {
                for (const n of m.ships || []) st.naves[n.id] = n;
                if (st.naves[st.yo]) st.n++;
            }
        });
        ws.on('error', reject);
        const t0 = Date.now();
        const mira = setInterval(() => {
            if (st.naves[st.yo]) { clearInterval(mira); resolve({ ws, st }); }
            else if (Date.now() - t0 > 6000) { clearInterval(mira); reject(new Error('sin estado')); }
        }, 50);
    });
}

let seq = 0;
const manda = (c, o) => c.ws.send(JSON.stringify(o));
const mandos = (c, m) => manda(c, Object.assign({ type: 'c_flight_input', yaw: 0, pitch: 0, roll: 0,
    throttle: 0, lift: 0, strafe: 0, boost: false, brake: false, seq: ++seq }, m));
const cabinaDe = (a, b) => (b.st.naves[a.st.yo] || {}).cabina;

(async () => {
    const srv = arranca();
    await listo(PUERTO);
    let a, b;
    try {
        a = await conecta('PilotoVisA');
        b = await conecta('PilotoVisB');
    } catch (e) {
        comprueba('los dos pilotos entran', false, String(e));
        await mata(srv);
        process.exit(1);
    }
    await espera(800);
    comprueba('B ve la nave de A', !!b.st.naves[a.st.yo]);
    comprueba('sin hacer nada no viaja nada', cabinaDe(a, b) === undefined, JSON.stringify(cabinaDe(a, b)));

    manda(a, { type: 'c_asiento', y: 0.12, z: -0.2 });
    manda(a, { type: 'c_mirada', g: 0.8, c: -0.3 });
    manda(a, { type: 'c_pulsa', id: 'luces_cabina' });
    for (let i = 0; i < 15; i++) {
        mandos(a, { pitch: 0.5, roll: -1, throttle: 0.25 });
        await espera(40);
    }
    await espera(300);
    let c = cabinaDe(a, b) || {};
    comprueba('B ve el asiento de A', c.a && c.a[0] === 0.12 && c.a[1] === -0.2, JSON.stringify(c.a));
    comprueba('B ve hacia donde mira A', c.m && c.m[0] === 0.8 && c.m[1] === -0.3, JSON.stringify(c.m));
    comprueba('B ve el boton que pulsa A', c.b && c.b[0] === 'luces_cabina', JSON.stringify(c.b));
    comprueba('B ve las palancas de A (cabeceo, alabeo, gas)',
        c.p && c.p[0] === 0.5 && c.p[2] === -1 && c.p[3] === 0.25, JSON.stringify(c.p));
    const n1 = c.b ? c.b[1] : -1;

    manda(a, { type: 'c_pulsa', id: 'luces_cabina' });
    await espera(500);
    c = cabinaDe(a, b) || {};
    comprueba('el mismo boton otra vez cuenta otra vez', c.b && c.b[1] !== n1, `${n1} -> ${JSON.stringify(c.b)}`);

    manda(a, { type: 'c_asiento', y: 9, z: -9 });
    manda(a, { type: 'c_mirada', g: 'nada', c: 99 });
    manda(a, { type: 'c_pulsa', id: 'autodestruccion' });
    await espera(500);
    c = cabinaDe(a, b) || {};
    comprueba('el asiento no sale de sus topes', c.a && c.a[0] === 0.3 && c.a[1] === -0.45, JSON.stringify(c.a));
    comprueba('la mirada tampoco, y la basura cuenta como cero', c.m && c.m[0] === 0 && c.m[1] === 1.3,
        JSON.stringify(c.m));
    comprueba('un boton que no existe no se publica', c.b && c.b[0] === 'luces_cabina', JSON.stringify(c.b));

    a.ws.close();
    b.ws.close();
    await mata(srv);
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
