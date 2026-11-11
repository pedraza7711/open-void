/**
 * EL SUBTE CONTRA UN SERVIDOR DE VERDAD:  node server/tests/metro_en_juego.js
 *
 * Un tren por ciudad, compartido: quien lo manda avisa a todo el sistema con cuando arranca y cuanto
 * dura; con el tren en marcha la peticion queda apuntada y sale en cuanto llega (cola de uno); y quien
 * llega tarde pregunta por su estado (tambien por lo apuntado).
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8094;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_metro_'));
let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const Metro = require('../metro');

let servidor = null;
function arranca(posado) {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS });
    if (posado) env.NAVES_TEST_POSADO = '1'; else delete env.NAVES_TEST_POSADO;
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: 'ignore' });
}
const mata = () => new Promise((res) => { if (!servidor) return res(); servidor.on('exit', () => setTimeout(res, 300)); servidor.kill(); servidor = null; });

function conecta(nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { res: [], trenes: [], estados: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoDeco123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_metro_result') est.res.push(m);
            if (m.type === 's_metro_tren') est.trenes.push(m);
            if (m.type === 's_metro_estado') est.estados.push(m);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, est }), 1500);
    });
}
async function pide(c, msg, cola) {
    const l = c.est[cola];
    const n = l.length;
    c.ws.send(JSON.stringify(msg));
    for (let i = 0; i < 40 && l.length <= n; i++) await espera(50);
    return l.length > n ? l[l.length - 1] : null;
}

(async () => {
    console.log('--- Reglas (sin servidor) ---');
    Metro._reinicia();
    const t0 = 1000000;
    comprueba('el tren empieza en el Hangar', Metro.estado('c1', t0).est === 'hangar');
    comprueba('una estacion inventada se rechaza', Metro.solicita('c1', 'luna', t0).motivo === 'estacion_desconocida');
    comprueba('no se manda a donde ya esta', Metro.solicita('c1', 'hangar', t0).motivo === 'ya_esta');
    let r = Metro.solicita('c1', 'comercial', t0);
    comprueba('mandarlo a la zona comercial: dura mas de 20 s', r.ok && r.viaje.dur >= 20, r.viaje && r.viaje.dur.toFixed(1));
    comprueba('arranca tras cerrar puertas', r.viaje.t0 === t0 + Metro.ESPERA_S * 1000);
    comprueba('pedirlo adonde ya va no apunta nada', Metro.solicita('c1', 'comercial', t0 + 5000).motivo === 'ya_viene');
    const fin1 = r.viaje.t0 + r.viaje.dur * 1000;
    const rc = Metro.solicita('c1', 'hangar', t0 + 5000);
    comprueba('en marcha la peticion queda apuntada', rc.ok && rc.encolado && rc.viaje.de === 'comercial' && rc.viaje.a === 'hangar');
    comprueba('y sale tras la parada en la estacion', rc.viaje.t0 === fin1 + Metro.PARADA_S * 1000);
    comprueba('solo cabe una apuntada', Metro.solicita('c1', 'muelles', t0 + 6000).motivo === 'tren_en_marcha');
    comprueba('repetir la apuntada no la duplica', Metro.solicita('c1', 'hangar', t0 + 6000).motivo === 'ya_viene');
    comprueba('otra ciudad tiene su propio tren', Metro.estado('c2', t0).est === 'hangar' && Metro.estado('c2', t0).viaje === null);
    let e1 = Metro.paraCliente('c1', fin1 + 1);
    comprueba('al llegar queda en el destino con la apuntada como viaje', e1.est === 'comercial' && e1.viaje && e1.viaje.a === 'hangar' && e1.sig === null);
    e1 = Metro.paraCliente('c1', rc.viaje.t0 + rc.viaje.dur * 1000 + 1);
    comprueba('y al terminar esa queda parado en el Hangar', e1.est === 'hangar' && e1.viaje === null);

    console.log('--- Contra el servidor ---');
    arranca(false); await listo(PUERTO);
    let a = await conecta('Pasajera');
    let rr = await pide(a, { type: 'c_metro_tren', a: 'comercial' }, 'res');
    comprueba('sin nave posada en una ciudad no se puede', rr && !rr.ok && rr.motivo === 'no_estas_en_ciudad', rr && rr.motivo);
    a.ws.close(); await espera(300); await mata();

    arranca(true); await listo(PUERTO);
    a = await conecta('Pasajera');
    const b = await conecta('Vecino');
    rr = await pide(a, { type: 'c_metro_estado' }, 'estados');
    comprueba('el estado inicial es el Hangar, parado', rr && rr.est === 'hangar' && rr.viaje === null, JSON.stringify(rr));
    rr = await pide(a, { type: 'c_metro_tren', a: 'inventada' }, 'res');
    comprueba('una estacion inventada se rechaza', rr && !rr.ok && rr.motivo === 'estacion_desconocida');
    rr = await pide(a, { type: 'c_metro_tren', a: 'comercial' }, 'res');
    comprueba('mandar el tren a la zona comercial', rr && rr.ok, JSON.stringify(rr));
    await espera(300);
    const av = a.est.trenes[0];
    comprueba('el aviso lleva de donde, a donde, cuando y cuanto', av && av.de === 'hangar' && av.a === 'comercial' && av.dur >= 20 && av.t0 > av.ahora);
    comprueba('y lo recibe tambien el vecino (todo el sistema ve el mismo tren)', b.est.trenes.length === 1 && b.est.trenes[0].t0 === av.t0);
    rr = await pide(b, { type: 'c_metro_tren', a: 'hangar' }, 'res');
    comprueba('con el tren en marcha, el vecino lo llama y queda apuntado', rr && rr.ok, JSON.stringify(rr));
    await espera(300);
    const av2 = a.est.trenes[1];
    comprueba('y todos se enteran de cuando saldra hacia el', av2 && av2.encolado && av2.de === 'comercial' && av2.a === 'hangar'
        && av2.t0 >= av.t0 + av.dur * 1000 + Metro.PARADA_S * 1000 - 1);
    rr = await pide(b, { type: 'c_metro_tren', a: 'muelles' }, 'res');
    comprueba('una segunda peticion distinta no cabe', rr && !rr.ok && rr.motivo === 'tren_en_marcha');
    rr = await pide(b, { type: 'c_metro_estado' }, 'estados');
    comprueba('pero si puede ver donde va (llega tarde y se entera)', rr && rr.viaje && rr.viaje.a === 'comercial' && rr.viaje.t0 === av.t0 && rr.ahora > 0);
    comprueba('y lo que queda apuntado', rr && rr.sig && rr.sig.a === 'hangar');
    a.ws.close(); b.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.message); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
