/**
 * EL IFCS CON UN SERVIDOR DE VERDAD
 *
 *     node server/tests/ifcs_en_juego.js
 *
 * Una nave de jugador, sembrada en el espacio y luego sobre el planeta del inicio, vuela
 * con c_flight_input y recibe ordenes c_ifcs como las mandaria la cabina. Se
 * lee lo que manda el servidor en cada world_state:
 *   - en el espacio: acelera hacia el morro hasta el tope, frena sola al
 *     soltar, se desliza de lado, cambia de modo, limitador y desacoplado, y
 *     el [Detener] del panel la para;
 *   - sobre el planeta: flota quieta sin mandos (compensa la gravedad),
 *     en desacoplado y soltando todo tambien, baja al pedirlo y se posa, y
 *     despega dando empuje hacia arriba.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Terrain = require('../planet_terrain.js');

const PUERTO = 8093;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_ifcs_'));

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

function conecta() {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { yo: '', token: '', nave: null, n: 0 };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoIFCS', password: 'BancoIFCS123' })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yo = m.playerId;
            if (m.type === 's_world_state' && st.yo) {
                const n = (m.ships || []).find((x) => x.id === st.yo);
                if (n) { st.nave = n; st.n++; }
            }
        });
        ws.on('error', reject);
        const t0 = Date.now();
        const mira = setInterval(() => {
            if (st.nave) { clearInterval(mira); resolve({ ws, st }); }
            else if (Date.now() - t0 > 6000) { clearInterval(mira); reject(new Error('sin estado')); }
        }, 50);
    });
}

// Manda los mandos a 30 Hz durante `ms`, como el cliente.
async function vuela(c, mandos, ms) {
    const fin = Date.now() + ms;
    let seq = 0;
    while (Date.now() < fin) {
        c.ws.send(JSON.stringify(Object.assign({ type: 'c_flight_input', yaw: 0, pitch: 0, roll: 0, throttle: 0, lift: 0, strafe: 0, boost: false, brake: false, seq: ++seq }, mandos)));
        await espera(33);
    }
}
const orden = (c, o, v) => c.ws.send(JSON.stringify({ type: 'c_ifcs', orden: o, valor: v }));
const vel = (n) => Math.hypot(n.vx, n.vy, n.vz);
const siguiente = async (c) => { const k = c.st.n; while (c.st.n === k) await espera(10); return c.st.nave; };

function siembra(token, pos, heading) {
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const f = pj.jugadores[token];
    f.systemId = MUNDO.INICIO;
    f.x = pos[0]; f.y = pos[1]; f.z = pos[2];
    f.rotY = heading; f.rotX = 0;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
}

(async () => {
    let s = arranca(); await listo(PUERTO);
    let c = await conecta();
    const token = c.st.token;
    c.ws.close(); await mata(s);

    // ================= EN EL ESPACIO =================
    siembra(token, [60000, 20000, 60000], 0);
    s = arranca(); await listo(PUERTO);
    c = await conecta();
    await vuela(c, {}, 500);
    let n = await siguiente(c);
    console.log('--- Espacio ---');
    comprueba('llega el estado del IFCS', n.ifcs && n.ifcs.modo === 'scm' && n.ifcs.gsafe === true && n.ifcs.desacoplado === false, JSON.stringify(n.ifcs && { modo: n.ifcs.modo, tope: n.ifcs.tope }));
    comprueba('quieta al empezar, en vuelo manual', vel(n) < 0.5 && n.manualFlight, vel(n).toFixed(2));
    comprueba('de serie, vuelo realista (sin asistencia)', n.ifcs.asistido === false, String(n.ifcs.asistido));
    // En el espacio se prueba el IFCS de siempre, con cuentas exactas: con la
    // asistencia puesta (la carguera: 1,8 g y giros lentos, 20/10/2026).
    orden(c, 'asistido'); await espera(250);
    n = await siguiente(c);
    comprueba('orden asistido: se enciende', n.ifcs.asistido === true, String(n.ifcs.asistido));

    await vuela(c, { throttle: 1 }, 1000);
    n = await siguiente(c);
    const v1 = vel(n);
    comprueba('W: acelera (Laborer ~18 m/s² => ~18 m/s en 1 s)', v1 > 12 && v1 < 24, v1.toFixed(1));
    const cosmorro = (n.vx * n.headingX + n.vy * n.headingY + n.vz * n.headingZ) / v1;
    comprueba('hacia el morro', cosmorro > 0.99, cosmorro.toFixed(3));
    await vuela(c, { throttle: 1 }, 9000);
    n = await siguiente(c);
    comprueba('y se queda en el tope SCM', Math.abs(vel(n) - n.ifcs.tope) < 3, `${vel(n).toFixed(1)} de ${n.ifcs.tope}`);
    await vuela(c, {}, 17000);
    n = await siguiente(c);
    comprueba('al soltar frena sola hasta parar', vel(n) < 1, vel(n).toFixed(2));

    await vuela(c, { strafe: 1 }, 3500);
    n = await siguiente(c);
    const lat = Math.hypot(n.vx, n.vy, n.vz);
    const alMorro = Math.abs(n.vx * n.headingX + n.vy * n.headingY + n.vz * n.headingZ);
    comprueba('empuje lateral: se desliza de lado sin girar', lat > 20 && alMorro < 2, `${lat.toFixed(1)} m/s de lado, ${alMorro.toFixed(2)} hacia el morro`);
    await vuela(c, {}, 5000);

    orden(c, 'modo', 'precision'); await espera(250);
    n = await siguiente(c);
    comprueba('orden de cabina: modo precision', n.ifcs.modo === 'precision' && n.ifcs.tope < 40, `${n.ifcs.modo} tope ${n.ifcs.tope}`);
    orden(c, 'modo', 'siguiente'); await espera(250);
    n = await siguiente(c);
    comprueba('modo siguiente: scm', n.ifcs.modo === 'scm', n.ifcs.modo);
    orden(c, 'limitador', 50); await espera(250);
    n = await siguiente(c);
    comprueba('limitador a 50 m/s', n.ifcs.tope === 50, String(n.ifcs.tope));
    orden(c, 'limitador', 'mas'); await espera(250);
    n = await siguiente(c);
    comprueba('limitador +10', n.ifcs.tope === 60, String(n.ifcs.tope));
    await vuela(c, { throttle: 1 }, 5000);
    n = await siguiente(c);
    comprueba('volando con el limitador no pasa de 60', Math.abs(vel(n) - 60) < 2, vel(n).toFixed(1));
    // El servidor mantiene el ULTIMO mando recibido (el cliente real manda a
    // 30 Hz sin parar): se suelta el gas en el mismo paquete que la orden.
    orden(c, 'desacoplado');
    await vuela(c, {}, 300);
    orden(c, 'limitador', 0);
    n = await siguiente(c);
    const vD = vel(n);
    await vuela(c, {}, 2000);
    n = await siguiente(c);
    comprueba('desacoplado: al soltar CONSERVA la velocidad (sin limitador ya)', n.ifcs.desacoplado && Math.abs(vel(n) - vD) < 0.5, `${vD.toFixed(1)} -> ${vel(n).toFixed(1)}`);
    await vuela(c, { yaw: 1 }, 3500);
    await vuela(c, {}, 300);
    n = await siguiente(c);
    const cos2 = (n.vx * n.headingX + n.vy * n.headingY + n.vz * n.headingZ) / vel(n);
    comprueba('y girar el morro no tuerce la trayectoria', cos2 < 0.7 && Math.abs(vel(n) - vD) < 0.5, `${(Math.acos(cos2) * 57.3).toFixed(0)}° entre morro y velocidad`);
    c.ws.send(JSON.stringify({ type: 'c_stop' }));
    await vuela(c, {}, 8000);
    n = await siguiente(c);
    comprueba('[Detener] del panel la para', vel(n) < 0.5, vel(n).toFixed(2));
    orden(c, 'desacoplado', false);
    c.ws.close(); await mata(s);

    // ================= SOBRE JITA PRIME =================
    const C = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z];
    const d = [-0.2756, 0.4933, 0.8251]; const l = Math.hypot(...d); for (let i = 0; i < 3; i++) d[i] /= l;
    const suelo = Terrain.planetSurfaceRadius(d[0], d[1], d[2], MUNDO.PRINCIPAL.radius, MUNDO.PRINCIPAL.terrainSeed, MUNDO.PRINCIPAL.seaLevel);
    siembra(token, [C[0] + d[0] * (suelo + 120), C[1] + d[1] * (suelo + 120), C[2] + d[2] * (suelo + 120)], 0);
    s = arranca(); await listo(PUERTO);
    c = await conecta();
    await vuela(c, {}, 3000);
    const a0 = (await siguiente(c)).altitude;
    await vuela(c, {}, 4000);
    n = await siguiente(c);
    console.log('--- Sobre el planeta ---');
    comprueba('sin mandos flota quieta: el IFCS compensa la gravedad', Math.abs(n.altitude - a0) <= 1 && vel(n) < 0.5, `alt ${a0} -> ${n.altitude}, ${vel(n).toFixed(2)} m/s`);
    comprueba('en atmosfera', n.isInAtmosphere === true);
    orden(c, 'desacoplado', true); await espera(250);
    await vuela(c, {}, 3000);
    n = await siguiente(c);
    comprueba('desacoplado y sin mandos tampoco cae', Math.abs(n.altitude - a0) <= 2, `alt ${n.altitude}`);
    orden(c, 'desacoplado', false);
    // La nave sembrada no esta a nivel con el sitio: se nivela antes de bajar.
    orden(c, 'nivelar', true);
    await vuela(c, {}, 3000);
    n = await siguiente(c);
    comprueba('orden nivelar', n.ifcs.nivelar === true);
    orden(c, 'modo', 'precision'); await espera(250);
    let posada = false;
    for (let i = 0; i < 40 && !posada; i++) {
        await vuela(c, { lift: -0.8 }, 500);
        n = await siguiente(c);
        posada = !!n.isLanded;
    }
    comprueba('bajando en precision se posa', posada, `alt ${n.altitude}, ${vel(n).toFixed(1)} m/s`);
    await vuela(c, {}, 1500);
    n = await siguiente(c);
    comprueba('y posada se queda quieta', n.isLanded && vel(n) < 0.1);
    await vuela(c, { lift: 1 }, 2500);
    n = await siguiente(c);
    comprueba('empuje arriba: despega y sube', !n.isLanded && n.altitude > 15, `alt ${n.altitude}`);
    c.ws.close(); await mata(s);

    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})().catch((e) => { console.log('ERROR', e); process.exit(1); });
