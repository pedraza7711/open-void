/**
 * UN MODULO SE NOTA VOLANDO
 *
 *     node server/tests/modulos_en_juego.js
 *
 * De extremo a extremo, con un servidor de verdad y un cliente de verdad.
 * server/tests/modulos.js prueba las REGLAS; esto prueba el cableado, que
 * es donde se rompen: una tabla de modulos impecable conectada a nada
 * funciona igual de bien en sus propias pruebas.
 *
 * Lo que mide, y por que cada cosa necesita el juego entero para verse:
 *
 *   - Que los niveles del disco se convierten en NUMEROS DE LA NAVE al
 *     entrar. Es el unico sitio donde se deriva; si algun dia se cae esa
 *     llamada, el banco de unidades sigue en verde y el piloto entra con
 *     la nave de fabrica.
 *   - Que un laser mejor MINA MAS RAPIDO de verdad. El modulo escribe
 *     `miningPulsoS`, pero quien decide el ritmo es el bucle de
 *     simulacion, y durante años ese bucle leia una constante. Esto es lo
 *     que distingue "el campo vale 2.5" de "la veta se pela antes".
 *   - Que un reinicio no devuelve la nave de fabrica.
 *   - Que el servidor no se fia del cliente: comprar sin estar posado se
 *     rechaza aunque el mensaje llegue perfectamente formado.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const WebSocket = require('ws');
const Modulos = require('../modulos.js');

const PUERTO = 8097;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
// Datos de prueba en una carpeta temporal, nunca los del servidor de verdad (server/data):
// antes este banco dejaba sus pilotos de prueba en la partida.
const DATOS_BANCO = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'naves_banco_'));
// El sistema de inicio y su planeta (_mundo.js): desde el wipe no hay Jita.
const MUNDO = require('./_mundo');
const FICHAS = path.join(DATOS_BANCO, 'players.json');
const RESPALDO = FICHAS + '.banco_modulos';

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

// Las partidas de verdad se apartan y se reponen al acabar. Un banco que
// se lleva por delante la progresion del piloto no es un banco.
if (fs.existsSync(FICHAS)) fs.renameSync(FICHAS, RESPALDO);
function restaura() {
    try {
        if (fs.existsSync(FICHAS)) fs.unlinkSync(FICHAS);
        if (fs.existsSync(RESPALDO)) fs.renameSync(RESPALDO, FICHAS);
    } catch (e) { /* da igual: es limpieza */ }
}

// Dos pilotos: uno con la nave de fabrica y otro equipado al maximo. La
// comparacion entre los dos es la medida; un solo numero no dice nada.
const NOVATO = 'Banco_Novato';
const VETERANO = 'Banco_Veterano';
// Y un tercero con la ficha VIEJA, tal cual esta hoy en el disco: sin
// `modulos` y con el `cargoUpgrades` que ya no existe.
const ANTIGUO = 'Banco_Antiguo';
const CLAVE = 'ClaveDeBanco123';

const CINTURON = MUNDO.buscaSistema((e) => e.type === 'asteroid').sistema;
function siembra() {
    MUNDO.visita(DATOS_BANCO, CINTURON);
    const base = (nombre, extra) => Object.assign({
        name: nombre,
        password: CLAVE,
        // El sistema mas cercano con cinturon (el de inicio no tiene): la
        // prueba del laser necesita una roca. Se apunta como visitado.
        systemId: CINTURON,
        x: 0, y: 0, z: 0,
        rotY: 0, rotX: 0,
        shield: 100, armor: 100, hull: 100, capacitor: 100,
        credits: 50000,
        cargoHold: {},
        cargoCapacity: 500,
        visto: Date.now(),
    }, extra);
    fs.writeFileSync(FICHAS, JSON.stringify({
        version: 1,
        guardado: Date.now(),
        jugadores: {
            tok_banco_novato: base(NOVATO, { modulos: {} }),
            tok_banco_veterano: base(VETERANO, {
                modulos: { laser: 3, bodega: 3, motor: 3, blindaje: 3, escudo: 3 },
            }),
            // Sin `modulos` y con el campo jubilado: es exactamente la
            // forma que tiene una partida guardada antes de este cambio.
            tok_banco_antiguo: base(ANTIGUO, {
                cargoUpgrades: 3, cargoCapacity: 800,
            }),
        },
    }, null, 1));
}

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
        // Se espera al `exit` DE VERDAD antes de seguir. Un banco de este
        // repositorio restauro el archivo en la misma sentencia en la que
        // mataba el servidor, y el servidor moribundo volvio a escribirlo
        // encima: se perdieron los eventos de la partida del piloto.
        const plazo = setTimeout(resolve, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(resolve, 300); });
        servidor.kill();
        servidor = null;
    });
}

function acaba(codigo) {
    mata().then(() => {
        restaura();
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    });
}


/**
 * Entra con ese piloto y deja que `trabajo(ws, mia, todas)` decida cuando
 * ha terminado. Devuelve lo que devuelva `trabajo` al acabar.
 */
function visita(nombre, trabajo, limiteMs) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        let yo = '';
        const plazo = setTimeout(() => {
            try { ws.close(); } catch (e) { /* nada */ }
            reject(new Error(nombre + ': se agoto el tiempo'));
        }, limiteMs || 30000);
        ws.on('open', () => ws.send(JSON.stringify({
            type: 'c_auth', name: nombre, password: CLAVE,
        })));
        ws.on('message', (bruto) => {
            let m;
            try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
            if (m.type === 's_init') { yo = m.playerId; return; }
            if (m.type !== 's_world_state') return;
            const mia = (m.ships || []).find((s) => s.id === yo);
            if (!mia) return;
            const fin = trabajo(ws, mia, m.ships || [], m);
            if (fin !== undefined && fin !== null && fin !== false) {
                clearTimeout(plazo);
                try { ws.close(); } catch (e) { /* nada */ }
                resolve(fin);
            }
        });
        ws.on('error', reject);
    });
}


/** Cuantas unidades saca de una roca en `segundos`. */
async function mina(nombre, segundos) {
    let fase = 'ir';
    let pedido = false;
    let rocaId = '';
    let desde = -1;
    let listo = false;
    return visita(nombre, (ws, mia, todas) => {
        if (fase === 'ir') {
            if (!rocaId) {
                // La mas cercana: da igual cual, lo que se compara es el
                // ritmo de los dos pilotos en las mismas condiciones.
                let mejor = null;
                let d0 = Infinity;
                for (const s of todas) {
                    if ((s.entityType || '') !== 'asteroid') continue;
                    if ((s.oreAmount || 0) < 30) continue;
                    const d = Math.hypot(s.x - mia.x, s.y - mia.y, s.z - mia.z);
                    if (d < d0) { d0 = d; mejor = s; }
                }
                if (!mejor) return false;
                rocaId = mejor.id;
            }
            if (!pedido) {
                pedido = true;
                ws.send(JSON.stringify({ type: 'c_warp_to', targetId: rocaId }));
                return false;
            }
            if (mia.isWarping) return false;
            const roca = todas.find((s) => s.id === rocaId);
            if (!roca) return false;
            const d = Math.hypot(mia.x - roca.x, mia.y - roca.y, mia.z - roca.z);
            if (d > 140) return false;
            fase = 'picar';
            desde = total(mia.cargoHold);
            ws.send(JSON.stringify({ type: 'c_mine_asteroid', targetId: rocaId }));
            setTimeout(() => { listo = true; }, segundos * 1000);
            return false;
        }
        if (!listo) return false;
        return { sacado: total(mia.cargoHold) - desde, nave: mia };
    }, 60000);
}

function total(bodega) {
    let t = 0;
    for (const v of Object.values(bodega || {})) t += (v || 0);
    return t;
}


async function main() {
    siembra();
    arranca();
    await listo(PUERTO);

    console.log('--- Los niveles del disco son numeros de la nave ---');
    const novato = await visita(NOVATO, (ws, mia) => ({ mia }), 20000);
    const veterano = await visita(VETERANO, (ws, mia) => ({ mia }), 20000);

    comprueba('el novato entra con la nave de fabrica',
        novato.mia.cargoCapacity === 500,
        novato.mia.cargoCapacity + ' m³');
    comprueba('el veterano, con lo que tiene comprado',
        veterano.mia.cargoCapacity === Modulos.valor('bodega', 3),
        veterano.mia.cargoCapacity + ' m³');
    comprueba('y no solo la bodega: el escudo tambien',
        veterano.mia.maxShield === Modulos.valor('escudo', 3),
        veterano.mia.maxShield + ' frente a ' + novato.mia.maxShield);

    const antiguo = await visita(ANTIGUO, (ws, mia) => ({ mia }), 20000);
    comprueba('una partida GUARDADA ANTES no pierde lo que pago',
        antiguo.mia.cargoCapacity === 800, antiguo.mia.cargoCapacity + ' m³');

    console.log('');
    console.log('--- Y el laser mina mas rapido de verdad ---');
    // Veinte segundos: a 4,0 s por unidad salen unas cinco; a 2,5 s, unas
    // ocho. La diferencia es lo bastante grande para que no la decida un
    // tic de mas o de menos.
    const SEGUNDOS = 20;
    const a = await mina(NOVATO, SEGUNDOS);
    const b = await mina(VETERANO, SEGUNDOS);
    console.log('       novato   ' + a.sacado + 'u en ' + SEGUNDOS + ' s');
    console.log('       veterano ' + b.sacado + 'u en ' + SEGUNDOS + ' s');

    comprueba('el novato saca lo que marca el laser de fabrica',
        a.sacado >= 3 && a.sacado <= 6, a.sacado + 'u');
    comprueba('el veterano saca bastante mas',
        b.sacado > a.sacado, b.sacado + ' frente a ' + a.sacado);
    // Esto es lo que de verdad se esta probando: que el BUCLE lee el
    // campo de la nave. Si volviera a leer la constante, los dos sacarian
    // lo mismo y todo lo demas seguiria pareciendo correcto.
    comprueba('y la diferencia es la del modulo, no ruido',
        b.sacado >= Math.ceil(a.sacado * 1.35),
        (b.sacado / Math.max(1, a.sacado)).toFixed(2) + ' veces');

    console.log('');
    console.log('--- El servidor no se fia del cliente ---');
    // Se escucha `s_trade_result`, que no es un estado del mundo y por eso
    // no cabe en `visita`. Y se comprueba la RESPUESTA, no que no pase
    // nada: "no ha explotado" lo cumple tambien un servidor que ignore el
    // mensaje.
    const respuesta = await new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const plazo = setTimeout(() => reject(new Error('sin respuesta')), 20000);
        ws.on('open', () => ws.send(JSON.stringify({
            type: 'c_auth', name: NOVATO, password: CLAVE,
        })));
        let pedido = false;
        ws.on('message', (bruto) => {
            let m;
            try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
            if (m.type === 's_init' && !pedido) {
                pedido = true;
                setTimeout(() => ws.send(JSON.stringify({
                    type: 'c_buy_module', modulo: 'motor',
                })), 500);
                return;
            }
            if (m.type === 's_trade_result') {
                clearTimeout(plazo);
                try { ws.close(); } catch (e) { /* nada */ }
                resolve(m);
            }
        });
        ws.on('error', reject);
    });
    comprueba('sin estar posado, el servidor dice que no',
        respuesta.ok === false, str(respuesta.reason));
    comprueba('y no le cobra nada', int(respuesta.credits) === 50000,
        int(respuesta.credits) + ' CR');

    console.log('');
    console.log('--- Un reinicio no devuelve la nave de fabrica ---');
    await mata();
    arranca();
    await listo(PUERTO);
    const despues = await visita(VETERANO, (ws, mia) => ({ mia }), 20000);
    comprueba('el veterano sigue equipado',
        despues.mia.cargoCapacity === Modulos.valor('bodega', 3)
        && despues.mia.maxSpeed === Modulos.valor('motor', 3),
        despues.mia.cargoCapacity + ' m³, ' + despues.mia.maxSpeed + ' u/s');
    const antiguo2 = await visita(ANTIGUO, (ws, mia) => ({ mia }), 20000);
    comprueba('y la ficha migrada se quedo migrada',
        antiguo2.mia.cargoCapacity === 800,
        antiguo2.mia.cargoCapacity + ' m³');

    acaba(fallos === 0 ? 0 : 1);
}

function str(v) { return v === undefined || v === null ? '' : String(v); }
function int(v) { return Math.floor(Number(v) || 0); }

main().catch((e) => {
    comprueba('el banco llega al final', false, e.message);
    acaba(1);
});
