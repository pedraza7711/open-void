/**
 * LA IA DE LA NAVE EN EL JUEGO REAL
 *
 *     node server/tests/ia_nave_en_juego.js
 *
 * El servidor de verdad con un F5 de mentira (cualquier frase "suena" como
 * un MP3 fijo) y el cliente de Godot de verdad
 * (client/tests/ia_nave_juego_real.gd). Datos temporales: no toca
 * server/data. VENTANA=1 para verlo; CAPTURA=ruta.png guarda como se ve.
 */
const { spawn } = require('child_process');
const http = require('http');
const path = require('path');
const fs = require('fs');
const os = require('os');

const PUERTO = 8096;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_ia_real_'));
const MUSICA = path.join(CLIENTE, 'assets', 'musica');
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
    const voz = fs.readFileSync(path.join(MUSICA, 'atmosfera.mp3'));
    const pedidas = [];
    const f5 = http.createServer((req, res) => {
        if (req.url === '/health') { res.writeHead(200, { 'Content-Type': 'application/json' }); res.end('{"status":"ready"}'); return; }
        let cuerpo = '';
        req.on('data', (d) => { cuerpo += d; });
        req.on('end', () => {
            try { const j = JSON.parse(cuerpo); pedidas.push(j.voice + ': ' + j.input); } catch (e) { /* */ }
            setTimeout(() => { res.writeHead(200, { 'Content-Type': 'audio/mpeg' }); res.end(voz); }, 300);
        });
    });
    await new Promise((r) => f5.listen(0, '127.0.0.1', r));
    const url = 'http://127.0.0.1:' + f5.address().port;

    fs.mkdirSync(path.join(DATOS, 'radio', 'musica'), { recursive: true });
    fs.copyFileSync(path.join(MUSICA, 'espacio_retro_80.mp3'), path.join(DATOS, 'radio', 'musica', 'tema.mp3'));
    fs.writeFileSync(path.join(DATOS, 'radio', 'config.json'), JSON.stringify({ f5Url: url, relleno: 0 }));
    fs.mkdirSync(path.join(DATOS, 'ia_nave'), { recursive: true });
    // Sin pausas y comentando siempre la curvatura: el banco no puede esperar al azar.
    fs.writeFileSync(path.join(DATOS, 'ia_nave', 'config.json'), JSON.stringify({ f5Url: url, pausaSeg: 0 }));
    fs.writeFileSync(path.join(DATOS, 'ia_nave', 'frases.json'), JSON.stringify({ curvatura: { prob: 1 } }));

    const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_DIRECTOR: '0', NAVES_F5: '1' }),
        cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'],
    });
    let logServidor = '';
    servidor.stdout.on('data', (d) => { logServidor += d; });
    servidor.stderr.on('data', (d) => { logServidor += d; });
    await listo(PUERTO);

    const args = (process.env.VENTANA ? [] : ['--headless']).concat(['--path', CLIENTE, '--script', 'tests/ia_nave_juego_real.gd']);
    const godot = spawn(GODOT, args, { env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO }) });
    let salida = '';
    godot.stdout.on('data', (d) => { salida += d; });
    godot.stderr.on('data', (d) => { salida += d; });
    const codigo = await new Promise((r) => godot.on('exit', r));

    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|SCRIPT ERROR|ERROR/.test(x)).join('\n'));
    // La voz que tenga configurada la IA (ia_nave/config.js), sea cual sea.
    const VOZ = require('../ia_nave/config.js').POR_DEFECTO.voz;
    const conSuVoz = pedidas.filter((p) => p.startsWith(VOZ + ': '));
    console.log((conSuVoz.length ? '  OK   ' : '  MAL  ') + 'la IA pide su voz a F5 con la voz "' + VOZ + '"   ' + conSuVoz.length + ' frases');
    if (codigo !== 0 || !conSuVoz.length) {
        console.log('--- log del servidor (IA) ---');
        console.log(logServidor.split('\n').filter((x) => /IA NAVE|rror/.test(x)).slice(-30).join('\n'));
    }
    servidor.kill();
    f5.close();
    await espera(500);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(codigo === 0 && conSuVoz.length ? 0 : 1);
})();
