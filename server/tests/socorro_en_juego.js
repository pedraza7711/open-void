/**
 * UNA SEÑAL DE SOCORRO, CABLEADA AL JUEGO DE VERDAD
 *
 *     node server/tests/socorro_en_juego.js
 *
 * server/tests/eventos.js ya prueba que un socorro valida como una sola
 * pieza y sale por el mismo camino que un descubrimiento
 * (`Eventos.asteroidesDe`). Esto comprueba lo que solo se ve con el
 * servidor de verdad: que la nave a la deriva aparece en el mundo, que se
 * puede minar como cualquier roca, y que al vaciarla del todo el evento
 * deja de ser un sitio al que ir.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const WebSocket = require('ws');
const Eventos = require('../eventos.js');
// Este banco arranca el servidor con los datos de verdad (server/data): con los
// sistemas de la galaxia ya visitados cargarlos lleva unos 20 s, y antes de eso
// no acepta conexiones. Con 1,5-2 s fallaba siempre.
const ESPERA_ARRANQUE_MS = 30000;

const PUERTO = 8099;
const RAIZ = path.join(__dirname, '..');
// Datos de prueba en una carpeta temporal, nunca los del servidor de verdad (server/data):
// antes este banco dejaba sus pilotos de prueba en la partida.
const DATOS_BANCO = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'naves_banco_'));
// El sistema de inicio y su planeta (_mundo.js): desde el wipe no hay Jita.
const MUNDO = require('./_mundo');
const COLA = path.join(DATOS_BANCO, 'eventos.json');
const RESPALDO = COLA + '.banco_socorro';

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
    id: 'ev_socorro_banco',
    tipo: 'socorro',
    sistema: MUNDO.INICIO,
    planetaId: MUNDO.PRINCIPAL.id,
    ciudadId: 'banco_sin_ciudad',
    ciudadNombre: 'Ciudad del banco',
    recurso: 'Pyroxeres',
    // Lejos del planeta: la curvatura en linea recta desde el spawn no
    // puede rozar la atmosfera, o la nave nunca llega (visto y corregido
    // ya en el banco de restos de batalla).
    x: 20000, y: 0, z: 0,
    mena: 12, impacto: 0, semilla: 4242,
    inicio: ahora - 1000,
    duracionEfectoMs: 20 * 60 * 1000,
    duracionRecuperacionMs: 5 * 60 * 1000,
    texto: 'Señal de socorro del banco cerca de la Ciudad del banco.',
}, ahora);
if (!r.ok) { console.log('el socorro no valida: ' + r.razon); restaura(); process.exit(2); }
fs.writeFileSync(COLA, JSON.stringify({ version: 1, eventos: [r.evento] }, null, 1));

const idResto = 'ev_socorro_banco_ast0';

const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS_BANCO }),
    cwd: RAIZ,
    stdio: ['ignore', 'pipe', 'pipe'],
});
let salida = '';
servidor.stdout.on('data', (d) => { salida += d.toString(); });
servidor.stderr.on('data', (d) => { salida += d.toString(); });

function termina(codigo) {
    const fin = () => {
        restaura();
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    };
    const plazoMuerte = setTimeout(fin, 4000);
    servidor.on('exit', () => { clearTimeout(plazoMuerte); setTimeout(fin, 250); });
    servidor.kill();
}

const espera = (ms) => new Promise((res) => setTimeout(res, ms));
async function hasta(cond, ms, paso) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(paso || 250);
    }
    return cond();
}

setTimeout(async () => {
    const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
    const estado = { naves: [], yo: '', eventos: [] };
    ws.on('message', (bruto) => {
        let m;
        try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
        if (m.type === 's_init') estado.yo = m.playerId;
        if (m.type === 's_world_state') estado.naves = m.ships || [];
        if (m.type === 's_eventos') estado.eventos = m.eventos || [];
    });
    ws.on('error', (e) => {
        comprueba('el servidor acepta conexiones', false, e.message + '\n' + salida.slice(0, 400));
        termina(1);
    });

    await hasta(() => estado.yo !== '', 8000);
    console.log('--- Al entrar ---');
    comprueba('el jugador se conecta', estado.yo !== '');

    console.log('');
    console.log('--- La nave a la deriva ---');
    const llego = await hasta(() => estado.naves.some((s) => s.id === idResto), 8000);
    comprueba('aparece en el mundo', llego,
        llego ? '' : estado.naves.map((s) => s.id).join(', '));
    if (!llego) { ws.close(); return termina(1); }
    const resto = estado.naves.find((s) => s.id === idResto);
    comprueba('con su propio nombre, no el de una veta cualquiera',
        resto.name.includes('deriva'), resto.name);
    comprueba('es minable y lleva la carga completa', resto.entityType === 'asteroid'
        && resto.oreType === 'Pyroxeres' && resto.oreAmount === 12,
        resto.oreType + ' ' + resto.oreAmount);

    console.log('');
    console.log('--- Se vuela hasta ella y se vacia entera ---');
    const yo = () => estado.naves.find((s) => s.id === estado.yo);
    let picando = false;
    let ultimaPeticion = 0;
    const llegoADestino = await hasta(() => {
        const r0 = estado.naves.find((s) => s.id === idResto);
        const mia = yo();
        if (!r0 || !mia) return false;
        const d = Math.hypot(mia.x - r0.x, mia.y - r0.y, mia.z - r0.z);
        if (mia.isWarping) return false;
        if (d > 140) {
            if (Date.now() - ultimaPeticion > 3000) {
                ultimaPeticion = Date.now();
                ws.send(JSON.stringify({ type: 'c_warp_to', targetId: idResto }));
            }
            return false;
        }
        if (!picando) { picando = true; ws.send(JSON.stringify({ type: 'c_mine_asteroid', targetId: idResto })); }
        return true;
    }, 100000);
    comprueba('se llega y se empieza a picar', llegoADestino);

    // Doce unidades a un pulso por MINERIA_PULSO_S (4s de fabrica): 48s
    // como minimo, con margen de sobra por si el primer pulso llega tarde.
    // Con el jugador plantado encima no tiene por que desaparecer del
    // mundo -"nada se esfuma delante de nadie" es la regla de
    // npc_flota.js/server.js-, asi que lo que se comprueba es que se quede
    // sin nada que sacar, este o no en la lista.
    const vacia = await hasta(() => {
        const rr = estado.naves.find((s) => s.id === idResto);
        return !rr || rr.oreAmount <= 0;
    }, 65000);
    comprueba('la nave a la deriva se agota del todo', vacia);

    console.log('');
    console.log('--- Y deja de ser un sitio al que ir ---');
    await espera(4500);   // un ciclo de s_eventos (cada 4 s)
    const sigue = estado.eventos.find((e) => e.id === 'ev_socorro_banco');
    comprueba('sale de la lista de destinos en cuanto se vacia', !sigue,
        sigue ? JSON.stringify(sigue) : 'fuera');

    const miaAhora = yo();
    if (miaAhora) {
        comprueba('y lo minado es Pyroxeres de verdad, no NaN',
            Number.isFinite(miaAhora.cargoHold.Pyroxeres) && miaAhora.cargoHold.Pyroxeres > 0,
            JSON.stringify(miaAhora.cargoHold));
    }

    ws.close();
    termina(fallos === 0 ? 0 : 1);
}, ESPERA_ARRANQUE_MS);
