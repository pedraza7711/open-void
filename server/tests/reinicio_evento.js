/**
 * UN REINICIO NO DEVUELVE EL MINERAL
 *
 *     node server/tests/reinicio_evento.js
 *
 * Se mina una veta de verdad, se MATA el servidor, se vuelve a levantar y
 * se comprueba que sigue faltando lo que se saco.
 *
 * Esto existe porque los otros bancos no podian verlo. server/tests/
 * npc_flota.js prueba que el evento aguanta una ida y vuelta por
 * `Eventos.valida`, y pasaba; lo que no pasaba era el paso de antes, que
 * es el que importa: el servidor solo escribia el archivo cuando APARECIA
 * O MORIA un evento, asi que todo lo que ocurre dentro de uno -la veta que
 * se vacia, las naves que caen en una batalla, la carga que llega a una
 * ciudad- no llegaba al disco hasta que por casualidad se sorteara otro.
 * Un reinicio en medio devolvia el cinturon a como estaba la ultima vez
 * que hubo suerte.
 *
 * El fallo no se vio razonando sino intentando reiniciar para probar otra
 * cosa: la veta habia vuelto a llenarse.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const WebSocket = require('ws');
const Eventos = require('../eventos.js');

const PUERTO = 8096;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
// Datos de prueba en una carpeta temporal, nunca los del servidor de verdad (server/data):
// antes este banco dejaba sus pilotos de prueba en la partida.
const DATOS_BANCO = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'naves_banco_'));
// El sistema de inicio y su planeta (_mundo.js): desde el wipe no hay Jita.
const MUNDO = require('./_mundo');
const COLA = path.join(DATOS_BANCO, 'eventos.json');
const RESPALDO = COLA + '.banco_reinicio';

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

if (fs.existsSync(COLA)) fs.renameSync(COLA, RESPALDO);
function restaura() {
    try {
        if (fs.existsSync(COLA)) fs.unlinkSync(COLA);
        if (fs.existsSync(RESPALDO)) fs.renameSync(RESPALDO, COLA);
    } catch (e) { /* da igual: es limpieza */ }
}

const ahora = Date.now();
const r = Eventos.valida({
    id: 'ev_reinicio_banco',
    tipo: 'descubrimiento',
    sistema: MUNDO.INICIO, planetaId: MUNDO.PRINCIPAL.id,
    ciudadId: 'banco_sin_ciudad', ciudadNombre: 'Ciudad del banco',
    recurso: 'Pyroxeres',
    x: 1200, y: 60, z: 900,
    cuantos: 2, mena: 40, impacto: -0.5, semilla: 8181,
    inicio: ahora - 60 * 1000,
    duracionEfectoMs: 2 * 60 * 60 * 1000,
    duracionRecuperacionMs: 60 * 60 * 1000,
    texto: 'Veta del banco de reinicio.',
}, ahora);
if (!r.ok) { console.log('no valida: ' + r.razon); restaura(); process.exit(2); }
fs.writeFileSync(COLA, JSON.stringify({ version: 1, eventos: [r.evento] }, null, 1));

const VOLUMEN = r.evento.volumen;
const idsRocas = Eventos.idsAsteroides(r.evento);
let servidor = null;

function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS_BANCO }),
        cwd: RAIZ,
        stdio: ['ignore', 'pipe', 'pipe'],
    });
    servidor.stdout.on('data', () => {});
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
    const fin = () => {
        restaura();
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    };
    mata().then(fin);
}

/**
 * Conecta, hace lo que le digan y devuelve el restante que anuncia el
 * servidor. `trabajo` recibe el socket y el estado del mundo.
 */
function visita(trabajo, limiteMs) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        let yo = '';
        let restante = null;
        const plazo = setTimeout(() => {
            try { ws.close(); } catch (e) { /* nada */ }
            reject(new Error('se agoto el tiempo'));
        }, limiteMs || 30000);
        ws.on('message', (bruto) => {
            let m;
            try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
            if (m.type === 's_init') { yo = m.playerId; return; }
            if (m.type === 's_eventos') {
                const e = (m.eventos || []).find((x) => x.id === 'ev_reinicio_banco');
                if (e) restante = e.restante;
                return;
            }
            if (m.type !== 's_world_state') return;
            if (trabajo(ws, m.ships || [], yo) && restante !== null) {
                clearTimeout(plazo);
                try { ws.close(); } catch (e) { /* nada */ }
                resolve(restante);
            }
        });
        ws.on('error', reject);
    });
}


async function main() {
    console.log('--- Se mina un poco ---');
    arranca();
    await listo(PUERTO);

    let fase = 'ir';
    let pedido = false;
    const quedaba = await visita((ws, naves, yo) => {
        const mia = naves.find((s) => s.id === yo);
        const roca = naves.find((s) => s.id === idsRocas[0]);
        if (!mia || !roca) return false;
        if (fase === 'ir') {
            if (!pedido) {
                pedido = true;
                ws.send(JSON.stringify({ type: 'c_warp_to', targetId: roca.id }));
                return false;
            }
            if (mia.isWarping) return false;
            const d = Math.hypot(mia.x - roca.x, mia.y - roca.y, mia.z - roca.z);
            // La roca esta dentro de la atmosfera: la curvatura se corta al
            // entrar y el IFCS deja la nave parada donde sea. El ultimo tramo
            // se vuela, un poco de gas hacia ella (la curvatura dejo el morro
            // apuntandola), y al llegar se suelta: el acoplado frena solo.
            if (d > 140) {
                ws.send(JSON.stringify({ type: 'c_flight_input', yaw: 0, pitch: 0, roll: 0, strafe: 0, lift: 0, boost: false, brake: false, throttle: 0.35 }));
                return false;
            }
            ws.send(JSON.stringify({ type: 'c_flight_input', yaw: 0, pitch: 0, roll: 0, strafe: 0, lift: 0, boost: false, brake: false, throttle: 0 }));
            fase = 'picar';
            ws.send(JSON.stringify({ type: 'c_mine_asteroid', targetId: roca.id }));
            setTimeout(() => { fase = 'listo'; }, 14000);
            return false;
        }
        return fase === 'listo';
    }, 45000);

    comprueba('el jugador saca mineral de la veta', quedaba < VOLUMEN,
        quedaba + ' de ' + VOLUMEN + 'u');

    console.log('');
    console.log('--- Se mata el servidor ---');
    await mata();

    // Lo primero, el disco: si ahi no esta, no hay reinicio que valga.
    const enDisco = JSON.parse(fs.readFileSync(COLA, 'utf8'));
    const guardado = (enDisco.eventos || [])[0];
    const restanteDisco = guardado
        ? guardado.vetas.reduce((a, b) => a + b, 0) : -1;
    comprueba('lo que se saco quedo escrito en el disco',
        restanteDisco === quedaba,
        restanteDisco + ' en el archivo, ' + quedaba + ' en la partida');

    console.log('');
    console.log('--- Y se vuelve a levantar ---');
    arranca();
    await listo(PUERTO);

    const despues = await visita((ws, naves) => naves.length > 0, 25000);
    comprueba('la veta sigue como la dejamos, no llena',
        despues === quedaba, despues + ' de ' + VOLUMEN + 'u');
    comprueba('y desde luego no se ha rellenado sola',
        despues < VOLUMEN, despues + ' de ' + VOLUMEN + 'u');

    acaba(fallos === 0 ? 0 : 1);
}

main().catch((e) => {
    comprueba('el banco llega al final', false, e.message);
    acaba(1);
});
