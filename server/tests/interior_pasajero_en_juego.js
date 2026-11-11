/**
 * DE VISITA EN EL INTERIOR DE UNA NAVE AJENA (dos clientes de verdad)
 *
 *     node server/tests/interior_pasajero_en_juego.js
 *
 * server/tests/naves.js prueba el catalogo de clases; esto prueba el
 * CABLEADO en vivo de entrar/salir de la nave de OTRO jugador -lo que
 * hace posible pasear varios a la vez por dentro de una nave, la pieza
 * que faltaba de client/scripts/NaveInterior.gd-.
 *
 * Aterrizar de verdad por WebSocket es una maniobra de vuelo atmosferico
 * completa que ningun banco de este proyecto simula todavia (el mismo
 * limite documentado en piloto_a_pie_en_juego.js), asi que aqui se usa
 * NAVES_TEST_POSADO=1 -el mismo interruptor que ya usan otros bancos- para
 * que el servidor trate al piloto anfitrion como aterrizado. La clase de
 * nave (la Freelancer, CON interior) se preescribe en la ficha de disco antes de
 * conectar, igual que hacen los bancos de modulos con una ficha "vieja".
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8098;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_pasajero_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, {
            PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1',
        }),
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
    mata().then(() => {
        try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    });
}
const espera = (ms) => new Promise((res) => setTimeout(res, ms));

function conecta(nombre, password) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const estado = { naves: [], yo: '', ultimoResultado: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password })));
        ws.on('message', (bruto) => {
            let m;
            try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
            if (m.type === 's_init') estado.yo = m.playerId;
            if (m.type === 's_world_state') estado.naves = m.ships || [];
            if (m.type === 's_entra_interior_result') estado.ultimoResultado = m;
            if (m.type === 's_sale_interior') estado.ultimoSaleInterior = m;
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
    // El anfitrion ya tiene su Freelancer, escrito directo en su
    // ficha de disco -igual que "Banco_Antiguo" en modulos_en_juego.js-,
    // asi que no hace falta simular la compra en el astillero para este
    // banco: lo que se prueba aqui es entrar/salir, no comprar.
    // El formato en disco va envuelto en {version, jugadores: {token: ficha}}
    // (ver persistence.js: carga()/guardaEnDisco()); la clave del mapa es
    // un id interno cualquiera, autenticaJugador busca por `f.name`.
    fs.mkdirSync(DATOS, { recursive: true });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify({
        version: 1,
        jugadores: {
            tok_anfitrion_pas: {
                name: 'Anfitrion_Pas', password: 'ClavePasajero123',
                shipModel: 'scout', modulos: {}, credits: 0,
            },
        },
    }));

    arranca();
    await listo(PUERTO);

    const { ws: wsA, estado: a } = await conecta('Anfitrion_Pas', 'ClavePasajero123');
    const { ws: wsB, estado: b } = await conecta('Visitante_Pas', 'ClaveVisita123');
    await hasta(() => a.yo !== '' && b.yo !== '', 8000);
    const naveA = () => a.naves.find((s) => s.id === a.yo);
    const enB = (id) => b.naves.find((s) => s.id === id);

    await hasta(() => !!naveA() && naveA().shipModel === 'scout', 4000);
    comprueba('el anfitrion pilota la Freelancer, con interior (ficha precargada)',
        !!naveA() && naveA().shipModel === 'scout', JSON.stringify(naveA() && naveA().shipModel));

    console.log('');
    console.log('--- Guardas: no se puede entrar a una nave que no existe, ni a la propia ---');
    wsB.send(JSON.stringify({ type: 'c_entra_interior', shipId: 'no_existe' }));
    await hasta(() => !!b.ultimoResultado, 1500);
    comprueba('rechaza una nave inexistente', b.ultimoResultado && b.ultimoResultado.ok === false, JSON.stringify(b.ultimoResultado));

    b.ultimoResultado = null;
    wsB.send(JSON.stringify({ type: 'c_entra_interior', shipId: b.yo }));
    await hasta(() => !!b.ultimoResultado, 1500);
    comprueba('rechaza entrar a la nave propia (esa va local, sin pasajero)',
        b.ultimoResultado && b.ultimoResultado.ok === false, JSON.stringify(b.ultimoResultado));

    console.log('');
    console.log('--- Entrar de verdad a la nave del anfitrion ---');
    b.ultimoResultado = null;
    wsB.send(JSON.stringify({ type: 'c_entra_interior', shipId: a.yo }));
    await hasta(() => !!b.ultimoResultado, 1500);
    comprueba('la entrada se acepta', b.ultimoResultado && b.ultimoResultado.ok === true, JSON.stringify(b.ultimoResultado));
    const pid = b.ultimoResultado && b.ultimoResultado.pasajeroId;
    comprueba('trae el id del pasajero y la clase de interior', !!pid && b.ultimoResultado.clase === 'scout');

    await hasta(() => !!enB(pid), 3000);
    comprueba('el pasajero aparece en el mundo con entityType pasajero',
        !!enB(pid) && enB(pid).entityType === 'pasajero', JSON.stringify(enB(pid)));
    comprueba('el pasajero apunta a la nave del anfitrion como insideShipId',
        !!enB(pid) && enB(pid).insideShipId === a.yo);

    console.log('');
    console.log('--- No se puede entrar dos veces a la vez ---');
    b.ultimoResultado = null;
    wsB.send(JSON.stringify({ type: 'c_entra_interior', shipId: a.yo }));
    await hasta(() => !!b.ultimoResultado, 1500);
    comprueba('rechaza una segunda entrada mientras ya esta de visita',
        b.ultimoResultado && b.ultimoResultado.ok === false, JSON.stringify(b.ultimoResultado));

    console.log('');
    console.log('--- c_foot_pose mueve al PASAJERO, no a la nave del visitante ---');
    wsB.send(JSON.stringify({
        type: 'c_foot_pose', x: 13.5, y: 0.08, z: -2.2,
        headingX: 1, headingY: 0, headingZ: 0, upX: 0, upY: 1, upZ: 0,
    }));
    await hasta(() => !!enB(pid) && enB(pid).footX === 13.5, 1500);
    comprueba('la posicion local del pasajero llega (x=13.5, dentro de la sala comun)',
        !!enB(pid) && enB(pid).footX === 13.5 && enB(pid).footZ === -2.2,
        JSON.stringify({ x: enB(pid) && enB(pid).footX, z: enB(pid) && enB(pid).footZ }));
    const propioB = () => b.naves.find((s) => s.id === b.yo);
    comprueba('la nave del propio visitante NO se movio (footX sigue en 0)',
        propioB().footX === 0, propioB().footX);

    console.log('');
    console.log('--- Salir por su cuenta (c_sale_interior) ---');
    wsB.send(JSON.stringify({ type: 'c_sale_interior' }));
    await hasta(() => !enB(pid), 3000);
    comprueba('el pasajero desaparece del mundo al salir', !enB(pid));

    console.log('');
    console.log('--- Desconectarse de visita tambien limpia al pasajero ---');
    b.ultimoResultado = null;
    wsB.send(JSON.stringify({ type: 'c_entra_interior', shipId: a.yo }));
    await hasta(() => !!b.ultimoResultado && b.ultimoResultado.ok, 1500);
    const pid2 = b.ultimoResultado.pasajeroId;
    await hasta(() => !!enB(pid2), 3000);
    comprueba('el segundo pasajero tambien aparece', !!enB(pid2));
    wsB.close();
    await hasta(() => !enB(pid2) || a.naves.length === 0, 3000);
    // Verificado desde la vista de A: si B se fue sin avisar, su pasajero
    // no puede seguir ocupando la nave de A para siempre.
    await hasta(() => !a.naves.find((s) => s.id === pid2), 3000);
    comprueba('al desconectarse de visita, el pasajero tambien desaparece para el anfitrion',
        !a.naves.find((s) => s.id === pid2));

    wsA.close();
    acaba(fallos === 0 ? 0 : 1);
}

main().catch((e) => { console.log('ERROR: ' + e.message); acaba(1); });
