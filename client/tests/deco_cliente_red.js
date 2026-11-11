// DECORAR DESDE EL CLIENTE DE GODOT CONTRA UN SERVIDOR DE VERDAD
//
//     node client/tests/deco_cliente_red.js
//
// Levanta un servidor propio con una casa sembrada, lanza el cliente de
// Godot en modo headless apuntando a el, deja que el banco tests/
// deco_cliente_red.gd coloque, mueva y quite muebles como lo haria un
// jugador, y al final comprueba que lo que quedo ESCRITO EN DISCO por el
// servidor coincide con lo que el cliente ve.

const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('../../server/node_modules/ws');

const GODOT = process.env.GODOT || 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const PUERTO = 8099;
const RAIZ_SERVIDOR = path.join(__dirname, '..', '..', 'server');
const CLIENTE = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_deco_cli_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ_SERVIDOR, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_DECO_SIN_CERCANIA: '1', NAVES_DECO_TODO: '1' }),
        cwd: RAIZ_SERVIDOR, stdio: ['ignore', 'pipe', 'pipe'],
    });
    servidor.stdout.on('data', () => {});
    servidor.stderr.on('data', () => {});
}
function mata() {
    return new Promise((resolve) => {
        if (!servidor) return resolve();
        const plazo = setTimeout(resolve, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(resolve, 400); });
        servidor.kill();
        servidor = null;
    });
}

function registra(nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoDeco123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_auth_success') { ws.close(); resolve(m.token); }
        });
        ws.on('error', reject);
        setTimeout(() => reject(new Error('sin token')), 8000);
    });
}

async function main() {
    arranca();
    await espera(2500);
    const nombre = 'DecoCliente';
    const token = await registra(nombre);
    await mata();

    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [{
        id: 'casa_red', ownerToken: token, ownerName: nombre, systemId: 'Jita', planetId: 'planet_jita_1',
        nx: 0.029, ny: 0.999, nz: -0.029, platformRadius: 26, deckRadius: 7234.671, baseRadius: 7208.246,
        seed: 1, nivel: 1, seqDeco: 1, createdAt: Date.now(),
        objetos: [{ id: 'd1', tipo: 'sofa', x: -2.0, z: -1.0, giro: 0.5 }],
    }] }));

    arranca();
    await espera(2500);

    console.log('--- Cliente de Godot contra el servidor ---');
    const res = spawnSync(GODOT, ['--headless', '--path', CLIENTE, '--script', 'tests/deco_cliente_red.gd'], {
        env: Object.assign({}, process.env, {
            NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, NAVES_TOKEN: token, NAVES_NOMBRE: nombre }),
        encoding: 'utf8', timeout: 240000,
    });
    const salida = (res.stdout || '') + (res.stderr || '');
    let final = null;
    for (const l of salida.split('\n')) {
        if (/^\s*(OK|MAL)\s/.test(l) || /^===/.test(l) || /TODO CORRECTO|FALLOS|SCRIPT ERROR|Invalid |   at: /.test(l)) console.log(l.replace(/\r$/, ''));
        if (l.startsWith('FINAL ')) final = JSON.parse(l.slice(6));
    }
    comprueba('el banco del cliente termina bien', res.status === 0 && /TODO CORRECTO/.test(salida), 'codigo ' + res.status);
    comprueba('imprime el estado final que ve el cliente', Array.isArray(final));

    // El servidor guarda a disco en cada operacion; se le da un instante.
    await espera(500);
    const enDisco = JSON.parse(fs.readFileSync(path.join(DATOS, 'viviendas.json'), 'utf8')).casas[0].objetos;
    console.log('');
    console.log('--- Lo que quedo en disco ---');
    comprueba('el servidor guardo los mismos muebles que ve el cliente', final && enDisco.length === final.length,
        enDisco.length + ' vs ' + (final ? final.length : '?'));
    const iguales = final && final.every((o) => {
        const d = enDisco.find((x) => x.id === o.id);
        return d && d.tipo === o.tipo && Math.abs(d.x - o.x) < 1e-6 && Math.abs(d.z - o.z) < 1e-6 && Math.abs(d.giro - o.giro) < 1e-6;
    });
    comprueba('identicos en tipo, posicion y giro', !!iguales);
    comprueba('el sofa del principio sigue', enDisco.some((o) => o.id === 'd1' && o.tipo === 'sofa'));
    comprueba('la mesa esta donde se movio', enDisco.some((o) => o.tipo === 'mesa' && Math.abs(o.x + 2.0) < 0.01));
    comprueba('el tapiz que se quito no esta', !enDisco.some((o) => o.tipo === 'tapiz_desierto'));
    comprueba('la silla girada esta', enDisco.some((o) => o.tipo === 'silla' && Math.abs(Math.abs(o.giro) - Math.PI / 2) < 1e-3));
    comprueba('no se colaron piezas rechazadas', !enDisco.some((o) => o.tipo === 'fuente'));

    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}

main().catch(async (e) => { console.log('ERROR: ' + e.message); await mata(); process.exit(1); });
