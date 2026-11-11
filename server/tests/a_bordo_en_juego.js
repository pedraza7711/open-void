/**
 * JUNTOS EN LA MISMA NAVE (dos clientes de verdad)
 *
 *     node server/tests/a_bordo_en_juego.js
 *
 * Lo que cambio el 11/10/2026 para que dos jugadores se sientan en el mismo
 * sitio (ver juego/a_bordo.js):
 *   - subir a los mandos (c_board) ya no echa a quien va de visita: viaja
 *   - el dueño caminando por SU nave manda su pose en el marco del interior
 *     (c_foot_pose con `int`): viaja aparte (footInt) y footX sigue siendo la nave
 *   - los gestos a pie (c_gesto) llegan a los demas, del piloto y del pasajero
 *   - bajarse (c_sale_interior) contesta, y deja volver a entrar
 * Como interior_pasajero_en_juego.js, con NAVES_TEST_POSADO=1 (aterrizar de
 * verdad por WebSocket es un vuelo entero). Lo de mover la nave del pasajero
 * al bajarse lejos, en a_bordo.js.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8099;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_abordo_'));

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1' }),
        cwd: RAIZ, stdio: 'ignore',
    });
}
function mata() {
    return new Promise((resolve) => {
        if (!servidor) return resolve();
        const plazo = setTimeout(resolve, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(resolve, 300); });
        servidor.kill();
    });
}
async function acaba() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}

function conecta(nombre, password) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const e = { naves: [], yo: '', entra: null, sale: [], saleRes: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (err) { return; }
            if (m.type === 's_init') e.yo = m.playerId;
            if (m.type === 's_world_state') e.naves = m.ships || [];
            if (m.type === 's_entra_interior_result') e.entra = m;
            if (m.type === 's_sale_interior') e.sale.push(m);
            if (m.type === 's_sale_interior_result') e.saleRes = m;
        });
        ws.on('error', reject);
        ws.on('open', () => setTimeout(() => resolve({ ws, e }), 300));
    });
}
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) { if (cond()) return true; await espera(100); }
    return cond();
}
const manda = (ws, m) => ws.send(JSON.stringify(m));

(async () => {
    fs.mkdirSync(DATOS, { recursive: true });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify({
        version: 1,
        jugadores: { tok_host_ab: { name: 'Anfitrion_AB', password: 'ClaveAbordo123', shipModel: 'scout', modulos: {}, credits: 0 } },
    }));
    arranca();
    await listo(PUERTO);
    const A = await conecta('Anfitrion_AB', 'ClaveAbordo123');
    const B = await conecta('Visitante_AB', 'ClaveVisita123');
    await hasta(() => A.e.yo && B.e.yo, 8000);
    const enA = (id) => A.e.naves.find((s) => s.id === id);
    const enB = (id) => B.e.naves.find((s) => s.id === id);

    console.log('--- De visita, y la nave despega con el dentro ---');
    manda(B.ws, { type: 'c_entra_interior', shipId: A.e.yo });
    await hasta(() => B.e.entra, 3000);
    const pid = B.e.entra && B.e.entra.pasajeroId;
    comprueba('entra de visita', B.e.entra && B.e.entra.ok, JSON.stringify(B.e.entra));
    await hasta(() => enA(pid), 3000);
    comprueba('el pasajero dice de quien es (su cliente no se pinta a si mismo)', enA(pid) && enA(pid).dueno === B.e.yo, JSON.stringify(enA(pid) && enA(pid).dueno));
    manda(A.ws, { type: 'c_board' });
    await espera(1200);
    comprueba('subir a los mandos ya no le echa', B.e.sale.length === 0 && !!enA(pid), JSON.stringify(B.e.sale));

    console.log('--- El dueño camina por dentro de su nave ---');
    manda(A.ws, { type: 'c_disembark', x: 1, y: 2, z: 3, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0, escala: 1 });
    await espera(400);
    const footAntes = enB(A.e.yo) && enB(A.e.yo).footX;
    manda(A.ws, { type: 'c_foot_pose', int: 1, x: 12.5, y: 0.8, z: -1.25, headingX: 1, headingY: 0, headingZ: 0, upX: 0, upY: 1, upZ: 0 });
    await hasta(() => enB(A.e.yo) && enB(A.e.yo).footInt, 3000);
    const fi = enB(A.e.yo) && enB(A.e.yo).footInt;
    comprueba('el pasajero ve su pose en el marco del interior', Array.isArray(fi) && fi[0] === 12.5 && fi[2] === -1.25 && fi[3] === 1, JSON.stringify(fi));
    comprueba('y footX sigue siendo la nave, no el pasillo', enB(A.e.yo).footX === footAntes, footAntes + ' -> ' + enB(A.e.yo).footX);
    manda(A.ws, { type: 'c_foot_pose', x: 7, y: 2, z: 3, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 });
    await hasta(() => enB(A.e.yo) && enB(A.e.yo).footInt === undefined, 3000);
    comprueba('fuera de la nave la pose vuelve a ser la de siempre', enB(A.e.yo).footInt === undefined && enB(A.e.yo).footX === 7);

    console.log('--- Gestos a pie ---');
    manda(B.ws, { type: 'c_gesto', g: 'interactuar' });
    await hasta(() => enA(pid) && enA(pid).gesto, 3000);
    comprueba('el gesto del pasajero lo ve el piloto', enA(pid).gesto && enA(pid).gesto[0] === 'interactuar' && enA(pid).gesto[1] === 1, JSON.stringify(enA(pid).gesto));
    manda(A.ws, { type: 'c_gesto', g: 'saludar' });
    await hasta(() => enB(A.e.yo) && enB(A.e.yo).gesto, 3000);
    comprueba('y el del piloto, el pasajero', enB(A.e.yo).gesto && enB(A.e.yo).gesto[0] === 'saludar', JSON.stringify(enB(A.e.yo).gesto));
    manda(A.ws, { type: 'c_gesto', g: 'bailar_claque' });
    await espera(500);
    comprueba('un gesto inventado no entra', enB(A.e.yo).gesto[0] === 'saludar' && enB(A.e.yo).gesto[1] === 1);

    console.log('--- Bajarse ---');
    manda(B.ws, { type: 'c_sale_interior', lejos: true });
    await hasta(() => B.e.saleRes, 3000);
    comprueba('contesta; sin haberse movido la nave, la propia no se toca', B.e.saleRes && B.e.saleRes.movida === false, JSON.stringify(B.e.saleRes));
    await hasta(() => !enA(pid), 3000);
    comprueba('el pasajero desaparece', !enA(pid));
    B.e.entra = null;
    manda(B.ws, { type: 'c_entra_interior', shipId: A.e.yo });
    await hasta(() => B.e.entra, 3000);
    comprueba('y puede volver a entrar', B.e.entra && B.e.entra.ok, JSON.stringify(B.e.entra));

    A.ws.close(); B.ws.close();
    await acaba();
})().catch(async (err) => { console.log('ERROR ' + err.stack); fallos++; await acaba(); });
