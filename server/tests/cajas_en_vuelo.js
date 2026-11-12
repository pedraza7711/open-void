/**
 * ESTIBAR CON LA NAVE APARCADA EN PLENO VUELO
 *
 *     node server/tests/cajas_en_vuelo.js
 *
 * Levantarse de los mandos en pleno vuelo (despues de minar en el espacio,
 * por ejemplo) aparca la nave y mete al piloto en su interior. El cliente
 * manda en el c_disembark la posicion de la nave TAL COMO LA PINTA, que a
 * cierta velocidad va decenas de metros por detras de la del servidor, y
 * dentro de la propia nave no vuelve a mandar pose. Antes eso dejaba la pose
 * a pie "lejos de la nave" para siempre y no se podia colocar ninguna caja.
 * Sin NAVES_TEST_POSADO: la nave esta de verdad en vuelo.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8119;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_cajas_vuelo_'));
let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const lee = (f) => JSON.parse(fs.readFileSync(path.join(DATOS, f), 'utf8'));

let servidor = null;
function arranca() {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_REFINADO_S: '0.5',
        // Aqui no se prueba el enfriado (refineria_en_juego.js): la caja sale fria.
        NAVES_ENFRIADO_S: '0' });
    delete env.NAVES_TEST_POSADO;
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: 'ignore' });
}
const mata = () => new Promise((res) => {
    if (!servidor) return res();
    const plazo = setTimeout(res, 4000);
    servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    servidor.kill(); servidor = null;
});

function conecta(nombre, token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { token: '', yoId: '', yo: null, cajas: {}, cola: [] };
        ws.on('open', () => ws.send(JSON.stringify(Object.assign({ type: 'c_auth', name: nombre, password: 'Vuelo12345' }, token ? { token } : {}))));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yoId = m.playerId;
            if (m.type === 's_world_state') { const yo = (m.ships || []).find((s) => s.id === st.yoId); if (yo) st.yo = yo; return; }
            if (m.type === 's_cajas') { st.cajas = {}; for (const c of m.cajas) st.cajas[c.id] = c; }
            if (m.type === 's_caja_cambio') st.cajas[m.caja.id] = m.caja;
            st.cola.push(m);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, st }), 1800);
    });
}
async function pide(c, msg, tipo, ms = 3000) {
    c.st.cola = c.st.cola.filter((m) => m.type !== tipo);
    c.ws.send(JSON.stringify(msg));
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        const m = c.st.cola.find((x) => x.type === tipo);
        if (m) { c.st.cola.splice(c.st.cola.indexOf(m), 1); return m; }
        await espera(30);
    }
    return null;
}

(async () => {
    arranca(); await listo(PUERTO);
    let c = await conecta('Minero'); const token = c.st.token; c.ws.close();
    await espera(400); await mata();
    const p = lee('players.json');
    // En el espacio del sistema de inicio, lejos de todo planeta.
    Object.assign(p.jugadores[token], { systemId: require('./_mundo').INICIO, x: 9000, y: 300, z: -9000,
        cargoHold: { Feldespato: 10, Corindón: 0, 'Agua Pesada': 0, Piroxeno: 0 } });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(p));

    arranca(); await listo(PUERTO);
    c = await conecta('Minero', token);
    const n = c.st.yo;
    comprueba('la nave esta en vuelo (ni posada ni aparcada)', n && !n.isLanded, n && JSON.stringify([n.x, n.y, n.z]));
    // Se levanta: el cliente manda la nave donde la pinta, 80 m por detras.
    c.ws.send(JSON.stringify({ type: 'c_disembark', x: n.x - 80, y: n.y, z: n.z, headingX: 0, headingY: 0, headingZ: 1,
        upX: 0, upY: 1, upZ: 0, escala: 1 }));
    await espera(300);
    let r = await pide(c, { type: 'c_refinar' }, 's_refineria');
    comprueba('refina en vuelo', r && r.ok && r.hechas === 2, r && JSON.stringify({ ok: r.ok, motivo: r.motivo }));
    await espera(1500);
    const bandeja = Object.values(c.st.cajas).find((k) => k.ubicacion.tipo === 'bodega' && k.ubicacion.zona === 'salida_refineria');
    comprueba('sale la caja a la bandeja', !!bandeja);
    r = await pide(c, { type: 'c_caja_coge', id: bandeja && bandeja.id }, 's_caja_result');
    comprueba('se levanta', r && r.ok, r && r.motivo);
    r = await pide(c, { type: 'c_caja_coloca', x: 6.0, z: 2.2, giro: 0 }, 's_caja_result');
    comprueba('se coloca a mano aunque la pose fuera la de una nave desfasada', r && r.ok, r && r.motivo);
    await espera(1200);
    const otra = Object.values(c.st.cajas).find((k) => k.ubicacion.tipo === 'bodega' && k.ubicacion.zona === 'salida_refineria');
    r = await pide(c, { type: 'c_caja_coge', id: otra && otra.id }, 's_caja_result');
    r = await pide(c, { type: 'c_caja_estiba' }, 's_caja_result');
    comprueba('y se estiba con [Y]', r && r.ok, r && r.motivo);
    c.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.stack); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
