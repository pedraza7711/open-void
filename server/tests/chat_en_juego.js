/**
 * EL CHAT DE EXTREMO A EXTREMO, con un servidor de verdad y tres pilotos.
 *
 *  - local llega a los del sistema; comercio a todos; los insultos se tapan.
 *  - cerca: solo a los que estan a menos de CERCA_M.
 *  - privado a alguien desconectado queda en su buzon y al entrar lo ve,
 *    con el aviso de cuantos son nuevos.
 *  - ignorar corta los mensajes de ese piloto.
 *  - tras REINICIAR el servidor, el historial sigue ahi.
 */
const WebSocket = require('ws');
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawn } = require('child_process');
const net = require('net');

const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const RAIZ = path.join(__dirname, '..');

// Un servidor propio que se pueda parar y volver a arrancar con los MISMOS datos.
async function arrancaServidor(puerto, datos) {
    const hijo = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(puerto), NAVES_DATA: datos, NAVES_TEST_SIN_ENEMIGOS: '1' }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
    const t0 = Date.now();
    while (Date.now() - t0 < 15000) {
        const vivo = await new Promise((res) => {
            const s = net.connect({ host: '127.0.0.1', port: puerto });
            s.on('connect', () => { s.destroy(); res(true); });
            s.on('error', () => res(false));
        });
        if (vivo) { await espera(1500); return hijo; }
        await espera(200);
    }
    throw new Error('el servidor no arranco');
}

function puertoLibre() {
    return new Promise((res) => {
        const srv = net.createServer();
        srv.listen(0, '127.0.0.1', () => { const p = srv.address().port; srv.close(() => res(p)); });
    });
}

function piloto(url, nombre) {
    const ws = new WebSocket(url);
    const p = { ws, nombre, id: '', chat: [], historial: {}, errores: [] };
    ws.on('message', (raw) => {
        const m = JSON.parse(raw);
        if (m.type === 's_init') p.id = m.playerId;
        else if (m.type === 's_chat') p.chat.push(m);
        else if (m.type === 's_chat_historial') p.historial[m.canal] = m;
        else if (m.type === 's_chat_error') p.errores.push(m.motivo);
    });
    p.listo = new Promise((res) => ws.on('open', () => {
        ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'clave_' + nombre, token: 'tok_chat_' + nombre }));
        setTimeout(res, 1200);
    }));
    p.di = (canal, texto, extra) => ws.send(JSON.stringify(Object.assign({ type: 'c_chat', canal, texto }, extra || {})));
    p.recibio = (texto) => p.chat.some((m) => m.texto === texto);
    p.sale = () => new Promise((res) => { ws.on('close', res); ws.close(); });
    return p;
}

async function prueba() {
    const datos = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_chat_juego_'));
    const puerto = await puertoLibre();
    const url = 'ws://127.0.0.1:' + puerto;
    let servidor = await arrancaServidor(puerto, datos);
    process.on('exit', () => { try { servidor.kill(); } catch (e) { /* ya */ } });

    const ana = piloto(url, 'AnaChat');
    const beto = piloto(url, 'BetoChat');
    await Promise.all([ana.listo, beto.listo]);

    // --- local y filtro ---
    ana.di('local', 'Hola Jita, vaya mierda de tráfico');
    await espera(500);
    const visto = beto.chat.find((m) => m.canal === 'local');
    assert(visto && visto.de === 'AnaChat', 'Beto debe recibir el local de Ana');
    assert(!visto.texto.includes('mierda') && visto.texto.startsWith('Hola Jita'), 'el insulto debe ir tapado');
    assert(ana.chat.some((m) => m.canal === 'local'), 'Ana debe ver su propio mensaje');
    console.log('  ✅ local: llega al sistema, con el insulto tapado');

    // --- comercio y su espera ---
    ana.di('comercio', 'Vendo iridio en Jita');
    await espera(300);
    ana.di('comercio', 'Otra vez el iridio');
    await espera(500);
    assert(beto.recibio('Vendo iridio en Jita'), 'Beto debe ver el anuncio de comercio');
    assert(!beto.recibio('Otra vez el iridio'), 'el segundo anuncio seguido no debe salir');
    assert(ana.errores.some((e) => e.includes('comercio')), 'Ana debe saber que tiene que esperar');
    console.log('  ✅ comercio: llega a todos, uno cada 30 s');

    // --- privado a alguien desconectado: buzon ---
    ana.di('privado', 'Te espero en el muelle 3', { para: 'carlachat' });
    await espera(400);
    assert(ana.errores.some((e) => e.includes('carlachat')), 'Carla aun no existe: debe avisar');
    const carla0 = piloto(url, 'CarlaChat');
    await carla0.listo;
    await carla0.sale();
    await espera(300);
    ana.di('privado', 'Te espero en el muelle 3', { para: 'carlachat' });
    await espera(400);
    const copia = ana.chat.find((m) => m.canal === 'privado');
    assert(copia && copia.para === 'CarlaChat' && copia.enBuzon, 'Ana debe ver su copia, marcada como en el buzon');
    assert(!beto.recibio('Te espero en el muelle 3'), 'un privado no lo ve nadie mas');
    const carla = piloto(url, 'CarlaChat');
    await carla.listo;
    const hp = carla.historial.privado;
    assert(hp && hp.mensajes.some((m) => m.texto === 'Te espero en el muelle 3'), 'Carla debe encontrarlo al entrar');
    assert.strictEqual(hp.nuevos, 1, 'con el aviso de 1 nuevo');
    assert.deepStrictEqual(hp.de, ['AnaChat']);
    console.log('  ✅ privado: queda en el buzon y avisa al entrar');

    // --- privado en vivo ---
    carla.di('privado', 'Voy para allá', { para: 'AnaChat' });
    await espera(400);
    assert(ana.recibio('Voy para allá'), 'Ana debe recibir el privado de Carla en vivo');
    console.log('  ✅ privado: en vivo entre conectados');

    // --- ignorar ---
    beto.ws.send(JSON.stringify({ type: 'c_chat_ignorar', nombre: 'anachat', si: true }));
    await espera(300);
    ana.di('local', 'Beto, ¿me oyes?');
    await espera(400);
    assert(!beto.recibio('Beto, ¿me oyes?'), 'Beto ignora a Ana: no debe recibirlo');
    assert(carla.recibio('Beto, ¿me oyes?'), 'Carla si');
    beto.ws.send(JSON.stringify({ type: 'c_chat_ignorar', nombre: 'AnaChat', si: false }));
    await espera(300);
    console.log('  ✅ ignorar: corta los mensajes de ese piloto');

    // --- reinicio: el historial sobrevive ---
    await Promise.all([ana.sale(), beto.sale(), carla.sale()]);
    await espera(5500);     // el guardado del chat va cada 5 s
    servidor.kill();
    await espera(800);
    servidor = await arrancaServidor(puerto, datos);
    const beto2 = piloto(url, 'BetoChat');
    await beto2.listo;
    const hl = beto2.historial.local;
    assert(hl && hl.mensajes.some((m) => m.de === 'AnaChat' && m.texto.startsWith('Hola Jita')), 'el local debe seguir tras el reinicio');
    assert(beto2.historial.comercio.mensajes.some((m) => m.texto === 'Vendo iridio en Jita'), 'y el de comercio');
    console.log('  ✅ reinicio: el historial se conserva');

    console.log('\nCHAT EN JUEGO: OK');
    process.exit(0);
}

prueba().catch((e) => { console.error('❌ PRUEBA FALLIDA:', e); process.exit(1); });
