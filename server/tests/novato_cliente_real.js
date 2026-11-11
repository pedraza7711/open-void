/**
 * LAS AYUDAS AL PILOTO NUEVO EN EL JUEGO REAL
 *
 *     node server/tests/novato_cliente_real.js
 *
 * El servidor de verdad con las ayudas encendidas (NAVES_NOVATO=1) y el
 * cliente de Godot de verdad (client/tests/novato_juego_real.gd): recuadro
 * del primer dia, avisos, chat en el canal Ayuda, F12 segun el sitio, hitos
 * y el rumbo de «Buscar el más cercano». Datos temporales: no toca
 * server/data. VENTANA=1 para verlo; FOTOS=<dir> guarda capturas.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');

const PUERTO = 8132;
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_novato_real_'));
// COPIA_DATOS=1: ensayo general con una COPIA del mundo de verdad (server/data):
// sus sistemas, pilotos y casas. El original no se toca.
if (process.env.COPIA_DATOS === '1') fs.cpSync(path.join(RAIZ, 'data'), DATOS, { recursive: true });
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
    const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_NOVATO: '1',
            NAVES_TEST_MUERTE: '1', NAVES_TEST_CAJAS: '1', NAVES_DIRECTOR: '0' }),
        cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'],
    });
    let log = '';
    servidor.stdout.on('data', (d) => { log += d; });
    servidor.stderr.on('data', (d) => { log += d; });
    // Con el mundo de verdad, cargar los sistemas visitados lleva unos 20 s.
    await espera(process.env.COPIA_DATOS === '1' ? 30000 : 3000);

    const args = (process.env.VENTANA ? ['--resolution', '1600x900'] : ['--headless'])
        .concat(['--path', CLIENTE, '--script', 'tests/novato_juego_real.gd']);
    const godot = spawn(GODOT, args, { env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO }) });
    let salida = '';
    godot.stdout.on('data', (d) => { salida += d; });
    godot.stderr.on('data', (d) => { salida += d; });
    const codigo = await new Promise((r) => godot.on('exit', r));
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|FOTO|\d+ FALLOS)|SCRIPT ERROR/.test(x)).join('\n'));
    if (codigo !== 0) {
        console.log('--- log del servidor (novato) ---');
        console.log(log.split('\n').filter((l) => /NOVATO|ERROR|Error|novato/.test(l)).slice(-30).join('\n'));
    }
    servidor.kill();
    process.exit(codigo === 0 ? 0 : 1);
})();
