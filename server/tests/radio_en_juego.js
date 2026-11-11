/**
 * RADIO EN EL JUEGO REAL
 *
 *     node server/tests/radio_en_juego.js
 *
 * El servidor de verdad con dos temas en data/radio/musica y un F5 de
 * mentira (contesta a /v1/audio/speech con un MP3 fijo), y el cliente de
 * Godot de verdad (client/tests/radio_juego_real.gd). Cuando el cliente
 * lo pide, se deja un comunicado en data/radio/avisos, como haria el
 * mando de eventos.
 */
const { spawn } = require('child_process');
const http = require('http');
const path = require('path');
const fs = require('fs');
const os = require('os');

const PUERTO = 8097;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_radio_real_'));
const MUSICA = path.join(CLIENTE, 'assets', 'musica');
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
    // F5 de mentira: cualquier frase "dura" lo que el MP3 de atmosfera.
    const voz = fs.readFileSync(path.join(MUSICA, 'atmosfera.mp3'));
    const f5 = http.createServer((req, res) => {
        if (req.url === '/health') { res.writeHead(200, { 'Content-Type': 'application/json' }); res.end('{"status":"ready"}'); return; }
        let cuerpo = '';
        req.on('data', (d) => { cuerpo += d; });
        req.on('end', () => setTimeout(() => { res.writeHead(200, { 'Content-Type': 'audio/mpeg' }); res.end(voz); }, 1500));
    });
    await new Promise((r) => f5.listen(0, '127.0.0.1', r));

    fs.mkdirSync(path.join(DATOS, 'radio', 'musica'), { recursive: true });
    fs.copyFileSync(path.join(MUSICA, 'espacio_retro_80.mp3'), path.join(DATOS, 'radio', 'musica', 'espacio_retro_80.mp3'));
    fs.copyFileSync(path.join(MUSICA, 'thruster_espacio.mp3'), path.join(DATOS, 'radio', 'musica', 'otro_tema.mp3'));
    fs.writeFileSync(path.join(DATOS, 'radio', 'config.json'), JSON.stringify({
        f5Url: 'http://127.0.0.1:' + f5.address().port, relleno: 0,
    }));

    const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_DIRECTOR: '0', NAVES_F5: '1' }),
        cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'],
    });
    let logServidor = '';
    servidor.stdout.on('data', (d) => { logServidor += d; });
    servidor.stderr.on('data', (d) => { logServidor += d; });
    await listo(PUERTO);

    // VENTANA=1: con ventana, para poder sacar capturas (CAPTURA=ruta.png).
    const args = (process.env.VENTANA ? [] : ['--headless']).concat(['--path', CLIENTE, '--script', 'tests/radio_juego_real.gd']);
    const godot = spawn(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO }),
    });
    let salida = '';
    let estadoOk = false;
    const lee = (d) => {
        salida += d;
        if (d.toString().includes('PIDE_ESTADO')) {
            // estado.json se reescribe cada tres segundos.
            setTimeout(() => {
                let e = {};
                try { e = JSON.parse(fs.readFileSync(path.join(DATOS, 'radio', 'estado.json'), 'utf8')); } catch (err) { /* sin estado */ }
                const enCola = (e.sucesos || []).some((x) => x.tipo === 'dedicatoria' && x.texto.includes('Un saludo a todos'));
                const pedida = !!(e.charla && e.charla.clase === 'dedicatoria');
                const dicha = (e.historial || []).some((h) => h.clase === 'dedicatoria');
                estadoOk = enCola || pedida || dicha;
            }, 3500);
        }
        if (d.toString().includes('PIDE_AVISO')) {
            const dir = path.join(DATOS, 'radio', 'avisos');
            fs.mkdirSync(dir, { recursive: true });
            fs.writeFileSync(path.join(dir, Date.now() + '_banco.json'),
                JSON.stringify({ texto: 'Esta noche habrá mantenimiento en la red estelar.' }));
        }
    };
    godot.stdout.on('data', lee);
    godot.stderr.on('data', lee);
    const codigo = await new Promise((r) => godot.on('exit', r));

    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|SCRIPT ERROR|ERROR/.test(x)).join('\n'));
    console.log((estadoOk ? '  OK   ' : '  MAL  ') + 'la dedicatoria espera turno en la emisora (estado.json)');
    if (codigo !== 0) {
        console.log(`  MAL  Godot salio con el codigo ${codigo}`);
        console.log(salida.split('\n').slice(-40).join('\n'));
    }
    if (codigo !== 0 || !estadoOk) {
        console.log('--- log del servidor (radio) ---');
        console.log(logServidor.split('\n').filter((x) => /RADIO|rror/.test(x)).join('\n'));
    }
    servidor.kill();
    f5.close();
    await espera(500);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(codigo === 0 && estadoOk ? 0 : 1);
})();
