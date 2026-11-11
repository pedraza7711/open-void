/**
 * BANCO: la proteccion de la puerta (proteccion.js), con un servidor de verdad.
 *
 *   node server/tests/proteccion_red.js
 *
 * Comprueba que:
 *   1. desde la propia maquina y sin CF-Connecting-IP (bancos, el piloto de
 *      casa) no hay limite de conexiones,
 *   2. con CF-Connecting-IP (lo que manda cloudflared) cuenta esa IP: la
 *      conexion de mas se rechaza y otra IP sigue entrando,
 *   3. un mensaje mas grande que NAVES_MAX_MENSAJE cierra la conexion (1009),
 *   4. quien inunda de mensajes acaba echado (4008),
 *   5. el servidor manda pings (el latido para Cloudflare).
 */
const path = require('path');
const fs = require('fs');
const os = require('os');
const { spawn } = require('child_process');
const WebSocket = require(path.join(__dirname, '..', 'node_modules', 'ws'));
const { listo } = require('./_mundo');

const PUERTO = 18931;
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_proteccion_'));
const URL = `ws://127.0.0.1:${PUERTO}`;

let fallos = 0;
const ok = (c, m) => { console.log(`${c ? 'OK   ' : 'FALLO'} ${m}`); if (!c) fallos++; };

/** Abre una conexion; resuelve {ws, abierta, codigo} cuando abre o falla. */
function abre(cabeceras = {}) {
    return new Promise((res) => {
        const ws = new WebSocket(URL, { headers: cabeceras });
        ws.on('open', () => res({ ws, abierta: true }));
        ws.on('unexpected-response', (_req, r) => res({ ws, abierta: false, codigo: r.statusCode }));
        ws.on('error', () => res({ ws, abierta: false }));
    });
}
const cierre = (ws, ms = 5000) => new Promise((res) => {
    const t = setTimeout(() => res(null), ms);
    ws.on('close', (c) => { clearTimeout(t); res(c); });
});

(async () => {
    const srv = spawn(process.execPath, ['server.js'], {
        cwd: path.join(__dirname, '..'),
        env: Object.assign({}, process.env, {
            PORT: String(PUERTO), NAVES_DATA: DATOS,
            NAVES_CONEX_POR_IP: '3', NAVES_MAX_MENSAJE: String(64 * 1024),
            NAVES_MSG_POR_S: '50', NAVES_MSG_RAFAGA: '100', NAVES_TIRADOS_PARA_ECHAR: '500',
            NAVES_LATIDO_S: '2',
        }),
        stdio: ['ignore', 'pipe', 'pipe'],
    });
    let log = '';
    srv.stdout.on('data', (d) => { log += d; });
    srv.stderr.on('data', (d) => { log += d; });
    try {
        await listo(PUERTO);

        // 1. Local sin cabecera: sin limite.
        const locales = [];
        for (let i = 0; i < 5; i++) locales.push(await abre());
        ok(locales.every((c) => c.abierta), 'local sin CF-Connecting-IP: 5 conexiones con tope 3, todas dentro');
        for (const c of locales) c.ws.close();

        // 2. Con la IP de Cloudflare: tope 3 por IP.
        const ipA = { 'CF-Connecting-IP': '203.0.113.7' };
        const deA = [];
        for (let i = 0; i < 3; i++) deA.push(await abre(ipA));
        ok(deA.every((c) => c.abierta), 'IP A: las 3 primeras entran');
        const cuarta = await abre(ipA);
        ok(!cuarta.abierta && cuarta.codigo === 429, `IP A: la cuarta se rechaza (${cuarta.codigo})`);
        const deB = await abre({ 'CF-Connecting-IP': '198.51.100.9' });
        ok(deB.abierta, 'IP B sigue entrando');
        ok(/desde 203\.0\.113\.7/.test(log), 'el log apunta la IP real');
        deA[0].ws.close();
        await cierre(deA[0].ws);
        await new Promise((r) => setTimeout(r, 200));
        const otraVez = await abre(ipA);
        ok(otraVez.abierta, 'IP A: al cerrar una, entra otra');

        // 5. El latido: llega un ping en ~2 s.
        const ping = await new Promise((res) => {
            const t = setTimeout(() => res(false), 5000);
            deB.ws.once('ping', () => { clearTimeout(t); res(true); });
        });
        ok(ping, 'el servidor manda pings');

        // 3. Mensaje gigante.
        const grande = await abre({ 'CF-Connecting-IP': '192.0.2.1' });
        grande.ws.send('x'.repeat(200 * 1024));
        const cg = await cierre(grande.ws);
        ok(cg === 1009, `mensaje de 200 KB con tope 64 KB: cerrada con ${cg}`);

        // 4. Inundacion.
        const inunda = await abre({ 'CF-Connecting-IP': '192.0.2.2' });
        const ci = cierre(inunda.ws, 8000);
        for (let i = 0; i < 2000 && inunda.ws.readyState === 1; i++) inunda.ws.send('{"type":"c_nada"}');
        const c4 = await ci;
        ok(c4 === 4008, `inundacion: echado con ${c4}`);
        // El mensaje gigante tumbaba el servidor (error sin oyente): sigue vivo.
        ok(srv.exitCode === null && (await abre()).abierta, 'el servidor sigue en pie');

        for (const c of [...deA, deB, otraVez]) try { c.ws.close(); } catch (e) { /* */ }
    } catch (e) {
        ok(false, 'excepcion: ' + e.message);
    } finally {
        srv.kill('SIGINT');
        await new Promise((r) => srv.on('exit', r));
        fs.rmSync(DATOS, { recursive: true, force: true });
    }
    console.log(fallos ? `\n${fallos} fallo(s)` : '\nTodo bien');
    process.exit(fallos ? 1 : 0);
})();
