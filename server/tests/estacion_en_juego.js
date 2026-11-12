/**
 * UNA ESTACION ABANDONADA, CON EL SERVIDOR DE VERDAD Y DOS PILOTOS
 *
 *     node server/tests/estacion_en_juego.js
 *
 * estaciones.js ya se prueba solo (tests/estaciones.js). Aqui, lo que solo
 * se ve con el servidor en marcha: que el evento `derelicto` pone la
 * estacion en el mundo, que dos pilotos acoplados entran en LA MISMA
 * (cooperativo), que se ven entre si por s_estacion_estado y no por el
 * world_state del sistema, que una caja da su botin una sola vez y a la
 * mochila de quien la abre, que no se sale desde el fondo sino desde la
 * esclusa, y que la estacion no desaparece al caducar mientras haya
 * alguien dentro.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Eventos = require('../eventos.js');
const Estaciones = require('../estaciones.js');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const PUERTO = 8093;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_estacion_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_SIN_ENEMIGOS: '1' }),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});

function token(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoEstacion1' })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}

/** Un piloto conectado, con lo ultimo que ha oido de cada tipo. */
function piloto(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, nombre, yo: '', naves: [], ultimo: {}, cajas: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoEstacion1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_world_state') p.naves = m.ships || [];
            if (m.type === 's_estacion_caja') p.cajas.push(m);
            p.ultimo[m.type] = m;
        });
        const listo = setInterval(() => {
            if (p.yo && p.naves.length > 0) { clearInterval(listo); resolve(p); }
        }, 100);
    });
}
const manda = (p, m) => p.ws.send(JSON.stringify(m));
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(100);
    }
    return cond();
}

(async () => {
    // --- Sembrar: dos pilotos parados a 100 m de la estacion, en el vacio,
    //     lejos de cualquier planeta. El evento caduca a los ~50 s. ---
    let s = arranca(); await listo(PUERTO);
    const tA = await token('Explorador_A');
    const tB = await token('Explorador_B');
    await mata(s);
    const EST = [20000, 0, 0];
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[tA], { systemId: MUNDO.INICIO, x: EST[0], y: EST[1], z: EST[2] + 100, rotY: 0, rotX: 0 });
    Object.assign(pj.jugadores[tB], { systemId: MUNDO.INICIO, x: EST[0] + 40, y: EST[1], z: EST[2] + 100, rotY: 0, rotX: 0 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

    const ahora = Date.now();
    const r = Eventos.valida({
        id: 'ev_estacion_banco', tipo: 'derelicto', sistema: MUNDO.INICIO, recurso: 'Feldespato',
        x: EST[0], y: EST[1], z: EST[2], nivel: 2, semilla: 777, impacto: 0,
        inicio: ahora - 10 * 1000,
        duracionEfectoMs: 60 * 1000, duracionRecuperacionMs: 0,
        texto: 'Estación del banco.', anunciado: true,
    }, ahora);
    comprueba('el evento derelicto valida', r.ok, r.ok ? 'nivel ' + r.evento.nivel : r.razon);
    fs.writeFileSync(path.join(DATOS, 'eventos.json'), JSON.stringify({ version: 1, eventos: [r.evento] }));
    const finEfecto = r.evento.finEfecto;
    s = arranca(); await listo(PUERTO);

    const A = await piloto('Explorador_A');
    const B = await piloto('Explorador_B');

    console.log('--- La estacion en el mundo ---');
    const idEnt = 'ev_estacion_banco_est';
    const est = A.naves.find((n) => n.id === idEnt);
    comprueba('aparece como estacion_abandonada', est && est.entityType === 'estacion_abandonada',
        est ? est.name : 'no esta');
    comprueba('con su nivel', est && est.nivelEstacion === 2);

    console.log('');
    console.log('--- Entrar ---');
    manda(A, { type: 'c_estacion_entra', evId: 'nada' });
    await hasta(() => A.ultimo.s_estacion_denegada, 3000);
    comprueba('una estacion que no existe se niega', !!A.ultimo.s_estacion_denegada,
        A.ultimo.s_estacion_denegada && A.ultimo.s_estacion_denegada.razon);
    manda(A, { type: 'c_estacion_entra', evId: 'ev_estacion_banco' });
    manda(B, { type: 'c_estacion_entra', evId: 'ev_estacion_banco' });
    await hasta(() => A.ultimo.s_estacion && B.ultimo.s_estacion, 4000);
    const dA = A.ultimo.s_estacion;
    comprueba('A recibe el plano', dA && dA.desc && dA.desc.celdas.length > 10,
        dA ? dA.desc.celdas.length + ' celdas, tema ' + dA.desc.tema.id : '');
    comprueba('B recibe EL MISMO plano', B.ultimo.s_estacion
        && JSON.stringify(B.ultimo.s_estacion.desc) === JSON.stringify(dA.desc));
    comprueba('el plano es el del generador', JSON.stringify(dA.desc) === JSON.stringify(Estaciones.genera(777, 2)));
    comprueba('y la mochila llega', A.ultimo.s_inventario && A.ultimo.s_inventario.inv.huecos.length === 20);

    // Cada uno camina a un sitio distinto de la esclusa.
    const e = dA.desc.entrada;
    manda(A, { type: 'c_foot_pose', x: e.px + 1, y: 0, z: e.pz + 1, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 });
    manda(B, { type: 'c_foot_pose', x: e.px - 1, y: 0, z: e.pz + 2, headingX: 1, headingY: 0, headingZ: 0, upX: 0, upY: 1, upZ: 0 });
    const seVen = await hasta(() => {
        const ee = A.ultimo.s_estacion_estado;
        if (!ee) return false;
        const b = ee.jugadores.find((j) => j.name === 'Explorador_B');
        return b && Math.abs(b.x - (e.px - 1)) < 0.01;
    }, 3000);
    comprueba('A ve a B dentro, donde esta', seVen);
    await espera(300);
    const yoEnMundo = B.naves.find((n) => n.id === A.yo);
    comprueba('y fuera nadie lo ve caminar por el vacio', yoEnMundo && yoEnMundo.isOnFoot === false
        && yoEnMundo.enEstacion === 'ev_estacion_banco', yoEnMundo ? 'isOnFoot ' + yoEnMundo.isOnFoot : '');
    comprueba('su nave queda aparcada en la esclusa', yoEnMundo && yoEnMundo.isParked);

    console.log('');
    console.log('--- Una caja ---');
    const caja = dA.desc.cajas[0];
    manda(A, { type: 'c_estacion_caja', cajaId: caja.id });
    await hasta(() => A.ultimo.s_estacion_caja_denegada, 3000);
    comprueba('de lejos no se abre', !!A.ultimo.s_estacion_caja_denegada,
        A.ultimo.s_estacion_caja_denegada && A.ultimo.s_estacion_caja_denegada.razon);
    manda(A, { type: 'c_foot_pose', x: caja.px + 1, y: 0, z: caja.pz, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 });
    await espera(200);
    manda(A, { type: 'c_estacion_caja', cajaId: caja.id });
    await hasta(() => A.cajas.length > 0 && B.cajas.length > 0, 3000);
    comprueba('de cerca se abre y lo saben los dos', A.cajas.length === 1 && B.cajas.length === 1,
        A.cajas[0] ? JSON.stringify(A.cajas[0].botin) : '');
    const botin = A.cajas[0] ? A.cajas[0].botin : [];
    // Lo de dentro se queda en la caja (una bolsa "Caja") para elegir.
    const bolsaCaja = A.cajas[0] ? A.cajas[0].bolsaId : '';
    comprueba('el botin queda en la caja para elegir', !!bolsaCaja, bolsaCaja);
    A.ultimo.s_bolsa = null;
    manda(A, { type: 'c_bolsa_mira', bolsaId: bolsaCaja });
    await hasta(() => A.ultimo.s_bolsa, 2000);
    comprueba('  y se ve al abrirla', A.ultimo.s_bolsa && A.ultimo.s_bolsa.ok && A.ultimo.s_bolsa.dueno === 'Caja'
        && A.ultimo.s_bolsa.cosas.length > 0, JSON.stringify(A.ultimo.s_bolsa && A.ultimo.s_bolsa.cosas));
    manda(A, { type: 'c_estacion_bolsa', bolsaId: bolsaCaja });
    await hasta(() => A.ultimo.s_bolsa && A.ultimo.s_bolsa.cosas.length === 0, 2000);
    const invA = A.ultimo.s_inventario.inv;
    comprueba('al cogerlo todo esta en la mochila de A', botin.length > 0 && botin.every((b) =>
        invA.huecos.some((h) => h && h.id === b.id)), JSON.stringify(invA.huecos.filter(Boolean)));
    manda(B, { type: 'c_foot_pose', x: caja.px - 1, y: 0, z: caja.pz, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 });
    await espera(200);
    B.ultimo.s_estacion_caja_denegada = null;
    manda(B, { type: 'c_estacion_caja', cajaId: caja.id });
    await hasta(() => B.ultimo.s_estacion_caja_denegada, 3000);
    comprueba('B ya la encuentra vacia', !!B.ultimo.s_estacion_caja_denegada && B.cajas.length === 1);

    console.log('');
    console.log('--- Caduca con gente dentro ---');
    await hasta(() => Date.now() > finEfecto + 6000, 70000);
    await espera(500);
    comprueba('el evento ya caduco, pero la estacion sigue ahi',
        A.naves.some((n) => n.id === idEnt), 'caduco hace ' + Math.round((Date.now() - finEfecto) / 1000) + ' s');

    console.log('');
    console.log('--- Salir ---');
    A.ultimo.s_estacion_denegada = null;
    manda(A, { type: 'c_estacion_sale' });
    await hasta(() => A.ultimo.s_estacion_denegada, 3000);
    comprueba('desde el fondo no se sale', !!A.ultimo.s_estacion_denegada && !A.ultimo.s_estacion_fuera);
    for (const P of [A, B]) {
        manda(P, { type: 'c_foot_pose', x: e.salida.px, y: 0, z: e.salida.pz + 0.5, headingX: 0, headingY: 0, headingZ: -1, upX: 0, upY: 1, upZ: 0 });
    }
    await espera(200);
    manda(A, { type: 'c_estacion_sale' });
    manda(B, { type: 'c_estacion_sale' });
    await hasta(() => A.ultimo.s_estacion_fuera && B.ultimo.s_estacion_fuera, 3000);
    comprueba('desde la esclusa se sale', A.ultimo.s_estacion_fuera && B.ultimo.s_estacion_fuera);
    await espera(300);
    const miNave = A.naves.find((n) => n.id === A.yo);
    comprueba('y la nave vuelve a volar', miNave && !miNave.isParked && miNave.enEstacion === '');
    // Vacia y caducada, el siguiente repaso de eventos (cada 5 s) la quita.
    // Pero con los dos plantados al lado no: "nada se esfuma delante de
    // nadie" (Flota.alguienMira). Se van, y un tercero que entra lejos ya
    // no la encuentra.
    A.ws.close(); B.ws.close();
    await espera(6500);
    const C = await piloto('Observador_Lejano');
    const idaDelMundo = !C.naves.some((n) => n.id === idEnt);
    comprueba('vacia, caducada y sin nadie mirando, se va del mundo', idaDelMundo);
    C.ws.close();

    console.log('');
    console.log('--- La mochila sobrevive a un reinicio ---');
    await espera(800);
    await mata(s);
    const pj2 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const guardada = pj2.jugadores[tA].inventario;
    comprueba('el botin de A esta en players.json', guardada && botin.every((b) =>
        guardada.huecos.some((h) => h && h.id === b.id)));

    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e2) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
