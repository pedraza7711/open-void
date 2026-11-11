/**
 * VUELO EN FORMACION CON UN SERVIDOR DE VERDAD
 *
 *     node server/tests/formacion_en_juego.js
 *
 * Dos pilotos en el espacio, a unos cientos de metros. El seguidor pide
 * c_formacion con la guia; la guia acelera, vira y alabea con el IFCS. Se
 * comprueba con lo que manda el servidor que el seguidor se pone en V
 * (detras y a un lado, con la guia a la vista delante del morro), va a su
 * velocidad, con su morro y su alabeo, que un tercero ocupa el otro brazo de
 * la V, y que en cuanto toca un mando la formacion se rompe.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Formacion = require('../formacion.js');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const PUERTO = 8117;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_formacion_'));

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
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoForm123' })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yo = m.playerId;
            if (m.type === 's_formacion') st.avisos.push(m);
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
const mando = (c, m) => c.ws.send(JSON.stringify(Object.assign({ type: 'c_flight_input', yaw: 0, pitch: 0,
    roll: 0, throttle: 0, lift: 0, strafe: 0, boost: false, brake: false, seq: ++seq }, m)));
// La guia vuela a 30 Hz con `m`; el seguidor manda mandos en cero, como el
// cliente de verdad (no deben romper la formacion). `cada` mira el estado.
async function vuela(guia, seg, m, ms, cada) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        mando(guia, m);
        mando(seg, {});
        if (cada) cada();
        await espera(33);
    }
}

function siembra(token, pos) {
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const f = pj.jugadores[token];
    f.systemId = MUNDO.INICIO;
    f.x = pos[0]; f.y = pos[1]; f.z = pos[2];
    f.rotY = 0; f.rotX = 0;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
}

function mide(c, idGuia) {
    const s = c.st.naves[c.st.yo], g = c.st.naves[idGuia];
    const B = Formacion.base(g), Bs = Formacion.base(s);
    const dx = s.x - g.x, dy = s.y - g.y, dz = s.z - g.z;
    const d = Math.hypot(dx, dy, dz);
    return {
        d,
        lat: Math.abs(dx * B.r.x + dy * B.r.y + dz * B.r.z),
        lado: Math.sign(dx * B.r.x + dy * B.r.y + dz * B.r.z),
        atras: -(dx * B.f.x + dy * B.f.y + dz * B.f.z),
        // Angulo entre el morro del seguidor y la guia: si se ve delante.
        vista: Math.acos(Math.max(-1, Math.min(1, -(dx * Bs.f.x + dy * Bs.f.y + dz * Bs.f.z) / (d || 1)))) * 180 / Math.PI,
        morro: Bs.f.x * B.f.x + Bs.f.y * B.f.y + Bs.f.z * B.f.z,
        arriba: Bs.u.x * B.u.x + Bs.u.y * B.u.y + Bs.u.z * B.u.z,
        vg: Math.hypot(g.vx, g.vy, g.vz), vs: Math.hypot(s.vx, s.vy, s.vz),
        alabeoGuia: Math.acos(Math.max(-1, Math.min(1, B.u.y))) * 180 / Math.PI,
        s, g,
    };
}

(async () => {
    let srv = arranca(); await listo(PUERTO);
    let g = await conecta('GuiaForm');
    let s = await conecta('SegForm');
    let t = await conecta('TerceroForm');
    const tg = g.st.token, ts = s.st.token, tt = t.st.token;
    g.ws.close(); s.ws.close(); t.ws.close(); await espera(300); await mata(srv);

    siembra(tg, [60000, 20000, 60000]);
    siembra(ts, [60400, 20100, 59400]);
    siembra(tt, [60300, 19900, 59600]);
    srv = arranca(); await listo(PUERTO);
    g = await conecta('GuiaForm');
    s = await conecta('SegForm');
    t = await conecta('TerceroForm');
    const idG = g.st.yo;
    await vuela(g, s, {}, 600);

    console.log('--- Pedir formacion ---');
    s.ws.send(JSON.stringify({ type: 'c_formacion', targetId: 'no_existe', distance: 40 }));
    await espera(300);
    comprueba('con una nave que no existe: rechazada', s.st.avisos.some((a) => a.estado === 'rechazada' && a.motivo === 'sin_objetivo'),
        JSON.stringify(s.st.avisos));
    s.ws.send(JSON.stringify({ type: 'c_formacion', targetId: idG, distance: 50 }));
    await espera(300);
    comprueba('con la guia: aceptada', s.st.avisos.some((a) => a.estado === 'uniendose' && a.targetId === idG),
        JSON.stringify(s.st.avisos[s.st.avisos.length - 1]));
    t.ws.send(JSON.stringify({ type: 'c_formacion', targetId: idG, distance: 50 }));

    await vuela(g, s, {}, 9000);
    let m = mide(s, idG);
    // 50 m en diagonal a 30 grados de la cola: 43,3 m detras y 25 a un lado.
    comprueba('se coloca en V: ~43 m detras y ~25 a un lado (guia quieta)',
        Math.abs(m.atras - 43.3) < 3 && Math.abs(m.lat - 25) < 3,
        `${m.atras.toFixed(1)} m detras, ${m.lat.toFixed(1)} de lado, ${m.s.formacionEstado}`);
    comprueba('y tiene a la guia delante, a la vista', m.vista < 35, `${m.vista.toFixed(0)} grados del morro`);
    comprueba('en formacion (estado y id en el world_state)', m.s.formacionId === idG && m.s.formacionEstado === 'en_formacion',
        `${m.s.formacionId} ${m.s.formacionEstado}`);
    const m3 = mide(t, idG);
    comprueba('el tercero ocupa el otro brazo de la V', m3.lado === -m.lado && Math.abs(m3.atras - 43.3) < 3 && Math.abs(m3.lat - 25) < 3,
        `lado ${m3.lado} frente a ${m.lado}, ${m3.atras.toFixed(1)} detras, ${m3.lat.toFixed(1)} de lado`);

    console.log('--- La guia acelera ---');
    await vuela(g, s, { throttle: 1 }, 4000);
    // La media de un segundo mas con gas, no una sola muestra: el seguidor
    // corrige su hueco y su velocidad oscila un poco alrededor de la de la
    // guia; con la maquina cargada una muestra suelta caia en un pico.
    const vel = [];
    await vuela(g, s, { throttle: 1 }, 1000, () => { const x = mide(s, idG); vel.push([x.vg, x.vs]); });
    m = mide(s, idG);
    const vg = vel.reduce((a, x) => a + x[0], 0) / vel.length, vs = vel.reduce((a, x) => a + x[1], 0) / vel.length;
    comprueba('va a su velocidad', vg > 40 && Math.abs(vs - vg) < 0.1 * vg + 3, `guia ${vg.toFixed(1)}, seguidor ${vs.toFixed(1)} m/s (media de ${vel.length})`);
    comprueba('y sigue en su hueco de la V', Math.abs(m.d - 50) < 8 && m.vista < 40, `${m.d.toFixed(1)} m, guia a ${m.vista.toFixed(0)} grados`);

    console.log('--- La guia vira y alabea ---');
    let peor = 0, minMorro = 1, minArriba = 1, maxAlabeo = 0, peorVista = 0;
    await vuela(g, s, { throttle: 1, yaw: 0.6, roll: 0.5 }, 3000, () => {
        if (!s.st.naves[idG] || !s.st.naves[s.st.yo]) return;
        const k = mide(s, idG);
        peor = Math.max(peor, Math.abs(k.d - 50));
        peorVista = Math.max(peorVista, k.vista);
        minMorro = Math.min(minMorro, k.morro);
        minArriba = Math.min(minArriba, k.arriba);
        maxAlabeo = Math.max(maxAlabeo, k.alabeoGuia);
    });
    comprueba('la guia de verdad ha alabeado', maxAlabeo > 15, `${maxAlabeo.toFixed(0)} grados`);
    comprueba('el hueco no se abre mas de 10 m', peor < 10, `${peor.toFixed(1)} m de error maximo`);
    comprueba('la guia no sale de la vista', peorVista < 50, `${peorVista.toFixed(0)} grados del morro como mucho`);
    comprueba('copia el morro', minMorro > 0.97, minMorro.toFixed(3));
    comprueba('copia el alabeo', minArriba > 0.95, minArriba.toFixed(3));
    m = mide(s, idG);
    comprueba('sigue en formacion tras la maniobra', m.s.formacionId === idG, m.s.formacionEstado);

    console.log('--- Un mando la rompe ---');
    for (let i = 0; i < 5; i++) { mando(s, { throttle: 1 }); await espera(33); }
    await espera(300);
    m = mide(s, idG);
    comprueba('el seguidor da gas: fuera de formacion y en vuelo manual', m.s.formacionId === '' && m.s.manualFlight,
        `${JSON.stringify(m.s.formacionId)} manual=${m.s.manualFlight}`);

    g.ws.close(); s.ws.close(); t.ws.close();
    await mata(srv);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO OK');
    process.exit(fallos ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(2); });
