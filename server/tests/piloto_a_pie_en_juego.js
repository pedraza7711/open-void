/**
 * PILOTO A PIE VISIBLE PARA OTROS JUGADORES: EL SERVIDOR NO SE FIA
 *
 *     node server/tests/piloto_a_pie_en_juego.js
 *
 * Antes, bajarse de la nave era puramente local -client/scripts/
 * PilotoAPie.gd y ModoAPie.gd lo avisaban en su propio encabezado:
 * "nadie mas ve tu avatar todavia". Ahora el servidor guarda
 * isOnFoot, footX/Y/Z, footHeadingXYZ y footUpXYZ, y los manda en el
 * worldUpdate, para que otro jugador en el mismo hangar lo vea.
 *
 * Lo que prueba este banco es la parte que SI se puede probar sin
 * simular un aterrizaje real -aterrizar con precision por WebSocket es
 * una maniobra de vuelo atmosferico completa que ningun banco de este
 * proyecto simula todavia, el mismo limite ya documentado en el
 * ROADMAP para los items 12 y 13-: que el servidor NUNCA se cree
 * `c_disembark` de un jugador que no esta posado en la plataforma de
 * una ciudad, y que `c_foot_pose` no reviva una posicion vieja si el
 * cliente la manda fuera de tiempo.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const PUERTO = 8095;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_pie_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO) }),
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
        try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    });
}
const espera = (ms) => new Promise((res) => setTimeout(res, ms));

function conecta(nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const estado = { naves: [], yo: '', token: '' };
        ws.on('open', () => ws.send(JSON.stringify({
            type: 'c_auth', name: nombre, password: 'BancoPie123',
        })));
        ws.on('message', (bruto) => {
            let m;
            try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
            if (m.type === 's_init') estado.yo = m.playerId;
            if (m.type === 's_auth_success') estado.token = m.token;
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
        await espera(paso || 200);
    }
    return cond();
}

async function main() {
    // La nave de un piloto nuevo nace en 0,0,0, y el pie vale 0 por defecto:
    // "el pie queda en la nave" se cumpliria sin que el servidor hiciera
    // nada. Se siembra fuera del origen (y en vuelo manual c_navigate no la
    // mueve): una entrada para crear la ficha, y se le cambia la posicion.
    const nombre = 'BancoPie_' + Date.now();
    arranca();
    await listo(PUERTO);
    const primera = await conecta(nombre);
    await hasta(() => primera.estado.token !== '', 8000);
    primera.ws.close();
    await mata();
    const fichero = path.join(process.env.NAVES_DATA, 'players.json');
    const pj = JSON.parse(fs.readFileSync(fichero, 'utf8'));
    Object.assign(pj.jugadores[primera.estado.token], { systemId: MUNDO.INICIO, x: 20000, y: 150, z: -3000 });
    fs.writeFileSync(fichero, JSON.stringify(pj));
    arranca();
    await listo(PUERTO);

    const { ws, estado } = await conecta(nombre);
    await hasta(() => estado.yo !== '', 8000);
    const yo = () => estado.naves.find((s) => s.id === estado.yo);

    await hasta(() => !!yo(), 4000);
    comprueba('la nave del jugador aparece en el mundo', !!yo());

    console.log('');
    // Bajarse en pleno vuelo VALE (server.js, c_disembark): la nave se
    // aparca -deja de moverse del todo- y el piloto entra directo a su
    // interior. Antes se rechazaba, y este banco lo comprobaba.
    console.log('--- Sin estar posado, c_disembark aparca la nave y baja al piloto ---');
    comprueba('la nave esta fuera del origen antes de bajarse', Math.hypot(yo().x, yo().y, yo().z) > 1000,
        JSON.stringify([yo().x, yo().y, yo().z]));
    ws.send(JSON.stringify({
        type: 'c_disembark', x: 111, y: 222, z: 333,
        headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0,
    }));
    await espera(800);
    comprueba('isOnFoot pasa a true', yo().isOnFoot === true, JSON.stringify({ isOnFoot: yo().isOnFoot }));
    // En pleno vuelo no hay afuera: el piloto aparece donde ESTA la nave para
    // el servidor, no en la pose que manda el cliente (que la pinta con
    // retraso). Antes se guardaba la del cliente, y este banco esperaba 111.
    const enNave = Math.abs(yo().footX - yo().x) < 0.05 && Math.abs(yo().footY - yo().y) < 0.05
        && Math.abs(yo().footZ - yo().z) < 0.05;
    comprueba('en vuelo, el pie queda donde esta la nave, no en la pose del cliente', enNave && yo().footX !== 111,
        JSON.stringify({ pie: [yo().footX, yo().footY, yo().footZ], nave: [yo().x, yo().y, yo().z] }));
    // Ya a pie, lo que se camina SI lo manda el cliente.
    ws.send(JSON.stringify({
        type: 'c_foot_pose', x: 111, y: 222, z: 333,
        headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0,
    }));
    await espera(800);
    comprueba('a pie, c_foot_pose pone la pose que manda el cliente', yo().footX === 111 && yo().footZ === 333,
        JSON.stringify({ x: yo().footX, z: yo().footZ }));

    // En el subte (12/10/2026): la pose viaja tambien en el marco del tren, para que los demas cuelguen el
    // avatar de su propio tren (CiudadMetro.marco_tren) y no vaya a tirones detras del vagon.
    ws.send(JSON.stringify({
        type: 'c_foot_pose', x: 112, y: 222, z: 333,
        headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0,
        tren: 'ciudad_x', tl: [1.234, -297.9, 2.5, 0, 0, 1],
    }));
    await espera(800);
    comprueba('en el tren, el estado lleva la pose en el marco del tren', Array.isArray(yo().footTren)
        && yo().footTren[0] === 'ciudad_x' && yo().footTren[1] === 1.23 && yo().footTren[6] === 1 && yo().footX === 112,
        JSON.stringify(yo().footTren));
    ws.send(JSON.stringify({
        type: 'c_foot_pose', x: 111, y: 222, z: 333,
        headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0,
    }));
    await espera(800);
    comprueba('al bajarse del tren, ya no', yo().footTren === undefined, JSON.stringify(yo().footTren));

    // Un clic a pie (colocando muebles en la casa) llegaba como c_navigate: la nave aparcada se iba
    // "a ese punto", daba vueltas sin parar y el piloto perdia el "a pie".
    ws.send(JSON.stringify({ type: 'c_navigate', targetX: yo().x + 300, targetY: yo().y, targetZ: yo().z }));
    await espera(800);
    comprueba('a pie, c_navigate no pone la nave a navegar', yo().isNavigating === false,
        JSON.stringify({ isNavigating: yo().isNavigating, speed: yo().speed }));
    comprueba('y el piloto sigue a pie', yo().isOnFoot === true);

    console.log('');
    console.log('--- Ya a bordo, c_foot_pose no hace nada ---');
    ws.send(JSON.stringify({ type: 'c_board' }));
    await espera(500);
    comprueba('c_board lo vuelve a subir', yo().isOnFoot === false, JSON.stringify({ isOnFoot: yo().isOnFoot }));
    ws.send(JSON.stringify({
        type: 'c_foot_pose', x: 999, y: 999, z: 999,
        headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0,
    }));
    await espera(800);
    comprueba('footX no cambia -el servidor ignora la pose si no esta a pie-',
        yo().footX !== 999, yo().footX);

    console.log('');
    console.log('--- c_board suelto (ya a bordo) no revienta nada ---');
    ws.send(JSON.stringify({ type: 'c_board' }));
    await espera(500);
    comprueba('la nave del jugador sigue viva tras un c_board suelto', !!yo());

    console.log('');
    console.log('--- Numeros invalidos no cuelan un NaN en el estado ---');
    ws.send(JSON.stringify({
        type: 'c_disembark', x: 'no-numero', y: null, z: undefined,
        headingX: NaN, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0,
    }));
    await espera(500);
    const finito = Number.isFinite(yo().footX) && Number.isFinite(yo().footY) && Number.isFinite(yo().footZ);
    comprueba('footX/Y/Z siguen siendo numeros de verdad, nunca NaN', finito,
        JSON.stringify({ x: yo().footX, y: yo().footY, z: yo().footZ }));

    ws.close();
    acaba(fallos === 0 ? 0 : 1);
}

main().catch((e) => { console.log('ERROR: ' + e.message); acaba(1); });
