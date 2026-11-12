/**
 * ITEM 14.2 DEL ROADMAP: EL LASER MINERO GASTA CONDENSADOR
 *
 *     node server/tests/condensador_mineria_en_juego.js
 *
 * Contra un servidor de verdad: se mina un asteroide real de Feldespato (el
 * sistema de inicio no tiene: se salta al mas cercano que lo tenga) hasta
 * que el condensador se hunde, se comprueba que la mineria NUNCA lo baja
 * de la reserva (MINING_CAP_RESERVE), que el aviso `s_mining_halted` con
 * motivo 'sin_condensador' llega cuando toca, y que el mineral extraido
 * de verdad aparece en la bodega mientras tanto.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8094;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const M = require('./_mundo');
const { listo } = M;
// El asteroide de Feldespato mas cercano al inicio, a un salto.
const MINA = M.buscaSistema((e) => e.type === 'asteroid' && e.oreType === 'Feldespato', M.Galaxia.RANGO_SALTO);
const ROCA = MINA.entidad.id;
const RAIZ = path.join(__dirname, '..');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_condensador_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }),
        cwd: RAIZ,
        stdio: ['ignore', 'pipe', 'pipe'],
    });
    servidor.stdout.on('data', (d) => {
        const s = d.toString();
        if (/MINERIA/.test(s)) process.stdout.write('       [srv] ' + s);
    });
    servidor.stderr.on('data', () => {});
}
function mata() {
    return new Promise((resolve) => {
        if (!servidor) return resolve();
        const plazo = setTimeout(resolve, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(resolve, 300); });
        servidor.kill();
    });
}
function acaba(codigo) {
    mata().then(() => {
        try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    });
}
const espera = (ms) => new Promise((res) => setTimeout(res, ms));

function conecta() {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const estado = { naves: [], yo: '', avisos: [] };
        ws.on('open', () => ws.send(JSON.stringify({
            type: 'c_auth', name: 'Banco_Condensador_' + Date.now(), password: 'BancoCap123',
        })));
        ws.on('message', (bruto) => {
            let m;
            try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
            if (m.type === 's_init') estado.yo = m.playerId;
            if (m.type === 's_world_state') estado.naves = m.ships || [];
            if (m.type === 's_mining_halted') estado.avisos.push(m.motivo);
            if (m.type === 's_system_changed') estado.sistema = m.systemId;
            // Cargado el motor de salto: se tira de la palanca enseguida.
            if (m.type === 's_salto' && m.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
        });
        ws.on('error', reject);
        ws.on('open', () => setTimeout(() => resolve({ ws, estado }), 300));
    });
}

async function hasta(cond, ms, paso) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(paso || 200);
    }
    return cond();
}

async function main() {
    arranca();
    await listo(PUERTO);

    const { ws, estado } = await conecta();
    await hasta(() => estado.yo !== '', 8000);
    const yo = () => estado.naves.find((s) => s.id === estado.yo);

    console.log('--- Saltar al sistema del asteroide y acercarse ---');
    ws.send(JSON.stringify({ type: 'c_salto', destino: MINA.sistema }));
    comprueba('salta a ' + MINA.sistema, await hasta(() => estado.sistema === MINA.sistema, 40000));
    await espera(1500);
    // Los asteroides estan cerca de la estacion: no hace falta cruzar medio sistema.
    const llegoAlAsteroide = await hasta(() => {
        const asteroide = estado.naves.find((s) => s.id === ROCA);
        const mia = yo();
        if (!asteroide || !mia) return false;
        const d = Math.hypot(mia.x - asteroide.x, mia.y - asteroide.y, mia.z - asteroide.z);
        if (mia.isWarping) return false;
        if (d > 140) {
            ws.send(JSON.stringify({ type: 'c_warp_to', targetId: ROCA }));
            return false;
        }
        return true;
    }, 20000, 400);
    comprueba('se llega al asteroide', llegoAlAsteroide, ROCA);
    if (!llegoAlAsteroide) { ws.close(); return acaba(1); }

    const capacitorInicial = yo().capacitor;
    comprueba('el condensador arranca a tope', capacitorInicial === 100, capacitorInicial);

    ws.send(JSON.stringify({ type: 'c_mine_asteroid', targetId: ROCA }));

    console.log('');
    console.log('--- Picar hasta que el condensador toque la reserva ---');
    let capMinimoVisto = 100;
    let feldespatoInicial = (yo().cargoHold && yo().cargoHold.Feldespato) || 0;
    const tocoLaReserva = await hasta(() => {
        const mia = yo();
        if (!mia) return false;
        if (mia.capacitor < capMinimoVisto) capMinimoVisto = mia.capacitor;
        return estado.avisos.includes('sin_condensador');
    }, 70000, 300);
    comprueba('el aviso "sin_condensador" llega en algun momento', tocoLaReserva,
        estado.avisos.join(','));

    const feldespatoFinal = (yo().cargoHold && yo().cargoHold.Feldespato) || 0;
    comprueba('se extrajo Feldespato de verdad mientras tanto',
        feldespatoFinal > feldespatoInicial, feldespatoInicial + ' -> ' + feldespatoFinal);

    // 20 de reserva, con tolerancia de un tic (el mundo se actualiza a
    // 10/s y la lectura puede caer justo entre dos tics).
    comprueba('el condensador nunca baja de la reserva (20)',
        capMinimoVisto >= 20 - 1, 'minimo visto: ' + capMinimoVisto.toFixed(1));

    console.log('');
    console.log('--- Con el condensador exhausto, la mineria sigue viva a ritmo lento ---');
    const antesDeEsperar = feldespatoFinal;
    await espera(12000);
    const feldespatoTrasEspera = (yo().cargoHold && yo().cargoHold.Feldespato) || 0;
    comprueba('la regeneracion permite seguir extrayendo, mas despacio',
        feldespatoTrasEspera > antesDeEsperar,
        antesDeEsperar + ' -> ' + feldespatoTrasEspera);

    ws.close();
    acaba(fallos === 0 ? 0 : 1);
}

main().catch((e) => { console.log('ERROR: ' + e.message); acaba(1); });
