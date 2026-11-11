/**
 * SERVIDOR PARA LOS BANCOS QUE ANTES PEDIAN UNO LEVANTADO A MANO
 *
 * Algunos bancos (autenticacion_login, contenido_superficie, npc_ai_combat,
 * muerte, persistencia) se escribieron para hablar con un servidor ya
 * arrancado en el 8080. Con esto arrancan uno propio, con datos nuevos en una
 * carpeta temporal y en un puerto libre, y lo apagan al acabar: aunque tengas
 * el tuyo en marcha jugando, las pruebas no lo tocan (antes se conectaban a
 * el y dejaban jugadores de prueba en tu partida). Para probar contra uno
 * concreto: NAVES_URL=ws://127.0.0.1:8080 node server/tests/<banco>.js
 *
 *     require('./_servidor').prepara().then((url) => { ... })
 */
const { spawn } = require('child_process');
const net = require('net');
const path = require('path');
const fs = require('fs');
const os = require('os');

const RAIZ = path.join(__dirname, '..');

function escucha(puerto, ms) {
    return new Promise((res) => {
        const s = net.connect({ host: '127.0.0.1', port: puerto });
        const fin = (ok) => { s.destroy(); res(ok); };
        s.setTimeout(ms, () => fin(false));
        s.on('connect', () => fin(true));
        s.on('error', () => fin(false));
    });
}

function puertoLibre() {
    return new Promise((res, rej) => {
        const srv = net.createServer();
        srv.listen(0, '127.0.0.1', () => {
            const p = srv.address().port;
            srv.close(() => res(p));
        });
        srv.on('error', rej);
    });
}

async function prepara(extraEnv = {}) {
    if (process.env.NAVES_URL) return process.env.NAVES_URL;
    const puerto = await puertoLibre();
    const datos = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_banco_'));
    const hijo = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(puerto), NAVES_DATA: datos }, extraEnv),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
    process.on('exit', () => {
        try { hijo.kill(); } catch (e) { /* ya estaba */ }
        try { fs.rmSync(datos, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    });
    for (const s of ['SIGINT', 'SIGTERM']) process.on(s, () => process.exit(1));
    const t0 = Date.now();
    while (Date.now() - t0 < 15000) {
        if (await escucha(puerto, 300)) {
            // Que termine de cargar el mundo antes de conectarse: el sistema de
            // inicio tarda ~10 s y mientras no contesta al apreton de manos.
            await require('./_mundo').listo(puerto);
            console.log(`(servidor propio en el puerto ${puerto}, datos en ${datos})`);
            return 'ws://127.0.0.1:' + puerto;
        }
        await new Promise((r) => setTimeout(r, 200));
    }
    throw new Error('el servidor propio no arranco');
}

module.exports = { prepara };
