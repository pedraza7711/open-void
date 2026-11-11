/**
 * MINAR UN RESTO NO ROMPE NADA
 *
 *     node server/tests/restos_mineria_en_juego.js
 *
 * Reproduce EXACTAMENTE el fallo que rompio una partida de verdad:
 *
 *   1. Un resto de batalla lleva `deEvento` -apunta a la batalla-, pero
 *      nunca tuvo `indiceVeta`: el libro de una batalla son cascos de
 *      nave en pie, no mineral, y no le corresponde ningun indice.
 *   2. El codigo de mineria trataba cualquier roca con `deEvento` como
 *      una veta normal y llamaba a `Eventos.extraeDeVeta(batalla,
 *      undefined, cantidad)`. La guarda de limites no atrapaba
 *      `undefined` -las comparaciones con el dan siempre false-, asi que
 *      el calculo seguia y daba NaN.
 *   3. Ese NaN se sumaba a la bodega del jugador y de ahi al guardado en
 *      disco: JSON.stringify(NaN) se escribe como `null`, asi que quedaba
 *      roto para siempre. El cliente reventaba con "Invalid call.
 *      Nonexistent 'int' constructor" al intentar mostrar ese `null`.
 *
 * Se seed una batalla con UN bando a 5 puntos de casco -muere en el
 * primer disparo, unos segundos- para tener un resto real sin esperar
 * los cinco minutos de un combate parejo. A partir de ahi todo es real:
 * servidor de verdad, resto de verdad, laser de verdad.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Eventos = require('../eventos.js');

const PUERTO = 8093;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const RAIZ = path.join(__dirname, '..');

process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_restos_'));
const DATA = process.env.NAVES_DATA;
const COLA = path.join(DATA, 'eventos.json');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const ahora = Date.now();
const r = Eventos.valida({
    id: 'ev_restos_banco',
    tipo: 'batalla', sistema: MUNDO.INICIO, planetaId: MUNDO.PRINCIPAL.id,
    ciudadId: 'banco_sin_ciudad', ciudadNombre: 'Ciudad del banco',
    recurso: 'Pyroxeres',
    // Lejos de verdad del planeta (radio del planeta + atmosfera): la primera
    // version de este banco lo ponia a ~7700 del origen -apenas por
    // encima de la superficie-, y la ruta de curvatura en linea recta
    // desde el spawn rozaba la atmosfera. "Entrar en atmosfera cancela
    // la curvatura" es una regla real del juego, y aqui se disparaba una
    // y otra vez: cada `c_warp_to` arrancaba y se cortaba enseguida, y la
    // nave nunca llegaba. A 20000 no hay planeta que rozar.
    x: 20000, y: 0, z: 0,
    cuantos: 2, bandoA: 1, faccionA: 'guardia', faccionB: 'pirata',
    // El bando A muere del primer impacto -8 de daño por disparo, 5 de
    // casco-, asi que su resto aparece a los pocos segundos.
    vetas: [5, 700],
    impacto: 0, semilla: 4242,
    inicio: ahora - 5000,
    duracionEfectoMs: 20 * 60 * 1000,
    duracionRecuperacionMs: 60 * 1000,
    texto: 'Banco: escaramuza para dejar un resto rapido.',
}, ahora);
if (!r.ok) { console.log('no valida: ' + r.razon); process.exit(2); }
fs.mkdirSync(DATA, { recursive: true });
fs.writeFileSync(COLA, JSON.stringify({ version: 1, eventos: [r.evento] }, null, 1));

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO) }),
        cwd: RAIZ,
        stdio: ['ignore', 'pipe', 'pipe'],
    });
    servidor.stdout.on('data', (d) => { const s=d.toString(); if(/WARP|MINERIA|BATALLA|Combate|destruida/.test(s)) process.stdout.write('       [srv] '+s); });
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
        try { fs.rmSync(DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    });
}
const espera = (ms) => new Promise((res) => setTimeout(res, ms));

function conecta() {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const estado = { naves: [], yo: '' };
        ws.on('open', () => ws.send(JSON.stringify({
            type: 'c_auth', name: 'Banco_Restos_' + Date.now(), password: 'BancoRestos123',
        })));
        ws.on('message', (bruto) => {
            let m;
            try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
            if (m.type === 's_init') estado.yo = m.playerId;
            if (m.type === 's_world_state') estado.naves = m.ships || [];
        });
        ws.on('error', reject);
        ws.on('open', () => setTimeout(() => resolve({ ws, estado }), 300));
    });
}

async function hasta(cond, ms, paso) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(paso || 250);
    }
    return cond();
}


async function main() {
    arranca();
    await listo(PUERTO);

    const { ws, estado } = await conecta();
    await hasta(() => estado.yo !== '', 8000);

    console.log('--- Esperando el resto ---');
    const idResto = 'ev_restos_banco_n0_restos';
    const llego = await hasta(() => estado.naves.some((s) => s.id === idResto), 180000);
    comprueba('el bando A cae y deja un resto real', llego,
        llego ? '' : estado.naves.map((s) => s.id).join(', '));
    if (!llego) { ws.close(); return acaba(1); }

    const resto = estado.naves.find((s) => s.id === idResto);
    comprueba('el resto es un asteroide minable', resto.entityType === 'asteroid');

    console.log('');
    console.log('--- Se vuela hasta el y se mina ---');
    let pedido = false;
    let picando = false;
    const yo = () => estado.naves.find((s) => s.id === estado.yo);
    // El resto es estatico -maxSpeed 0-, pero un warp puede dejarnos lejos
    // si el objetivo cambio entre que se pidio y se proceso. Como haria
    // un piloto de verdad, se vuelve a pedir el warp con la posicion mas
    // fresca cada vez que no se este ya en curso ni cerca.
    let ultimoAviso = 0;
    let ultimaPeticion = 0;
    const llegoADestino = await hasta(() => {
        const r0 = estado.naves.find((s) => s.id === idResto);
        const mia = yo();
        if (!r0 || !mia) return false;
        const d = Math.hypot(mia.x - r0.x, mia.y - r0.y, mia.z - r0.z);
        if (Date.now() - ultimoAviso > 2000) { ultimoAviso = Date.now(); console.log('       [dbg] d=' + d.toFixed(0) + ' isWarping=' + mia.isWarping); }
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
    comprueba('se llega al resto y se empieza a picar', llegoADestino);

    // Un pulso cada MINERIA_PULSO_S (4s de fabrica); con margen, tres
    // pulsos bastan para vaciar el resto entero (8 unidades, 1 por pulso).
    await espera(4 * 4000 + 2000);
    ws.send(JSON.stringify({ type: 'c_auth_ping' })); // no-op, solo para forzar un tick de lectura si hiciera falta

    console.log('');
    console.log('--- Lo que tiene que seguir siendo un numero ---');
    const miaAhora = yo();
    comprueba('la nave del jugador sigue en la lista', !!miaAhora);
    if (miaAhora) {
        let corrupto = [];
        for (const [mineral, cantidad] of Object.entries(miaAhora.cargoHold || {})) {
            if (!Number.isFinite(cantidad)) corrupto.push(mineral + '=' + cantidad);
        }
        comprueba('la bodega no tiene ningun valor no numerico', corrupto.length === 0, corrupto.join(', '));
        comprueba('y se ve algo de Pyroxeres de verdad extraido',
            Number(miaAhora.cargoHold && miaAhora.cargoHold.Pyroxeres) > 0,
            JSON.stringify(miaAhora.cargoHold));
    }

    const restoAhora = estado.naves.find((s) => s.id === idResto);
    if (restoAhora) {
        comprueba('el resto tiene un oreAmount valido, no NaN',
            Number.isFinite(restoAhora.oreAmount), String(restoAhora.oreAmount));
    } else {
        comprueba('el resto se agoto y desaparecio -tambien vale, si no quedo con NaN-', true);
    }

    // Y lo mas importante: el libro de la BATALLA no se ha tocado. Minar
    // el resto no puede haber cambiado cuanto casco le queda al bando B.
    const colaAhora = JSON.parse(fs.readFileSync(COLA, 'utf8'));
    const batallaAhora = (colaAhora.eventos || []).find((e) => e.id === 'ev_restos_banco');
    comprueba('el libro de la batalla sigue con el casco del bando B intacto',
        batallaAhora && Number.isFinite(batallaAhora.vetas[1]) && batallaAhora.vetas[1] <= 700 && batallaAhora.vetas[1] > 0,
        batallaAhora ? JSON.stringify(batallaAhora.vetas) : 'sin evento');

    console.log('');
    console.log('--- Y sobrevive a un reinicio ---');
    ws.close();
    await mata();
    arranca();
    await listo(PUERTO);
    const { ws: ws2, estado: estado2 } = await conecta();
    // Se vuelve a autenticar con el MISMO nombre para recuperar la ficha.
    ws2.close();
    // La comprobacion de verdad es sobre el archivo de jugadores: no debe
    // haber quedado ni un solo valor no finito en ninguna bodega.
    const fichas = JSON.parse(fs.readFileSync(path.join(DATA, 'players.json'), 'utf8'));
    let algunoRoto = [];
    for (const [tok, p] of Object.entries(fichas.jugadores || {})) {
        for (const [mineral, cantidad] of Object.entries(p.cargoHold || {})) {
            if (!Number.isFinite(cantidad)) algunoRoto.push(p.name + '.' + mineral);
        }
    }
    comprueba('nada quedo guardado en disco como null', algunoRoto.length === 0, algunoRoto.join(', '));

    acaba(fallos === 0 ? 0 : 1);
}

main().catch((e) => {
    comprueba('el banco llega al final', false, e.stack || e.message);
    acaba(1);
});
