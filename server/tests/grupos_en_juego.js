/**
 * ESCUADRON, FICHA Y AMIGOS CON UN SERVIDOR DE VERDAD Y TRES PILOTOS.
 *
 *     node server/tests/grupos_en_juego.js
 *
 *  - invitar por nombre, aceptar, y que cada uno reciba donde esta el otro;
 *  - el canal "grupo" del chat solo llega al escuadron;
 *  - la ficha del piloto (por id de nave) sin creditos ni bodega;
 *  - la formacion del escuadron engancha sola, tocar los mandos suelta, y
 *    /formar vuelve a enganchar;
 *  - amigos: sin reciprocidad no se ve nada; con ella, conectado y sistema,
 *    aviso al conectarse, y el mapa F4 trae a compañeros y amigos;
 *  - expulsar, rechazar, y que todo siga tras REINICIAR el servidor.
 */
const WebSocket = require('ws');
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawn } = require('child_process');
const net = require('net');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const RAIZ = path.join(__dirname, '..');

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
    const p = { ws, nombre, id: '', grupo: undefined, invitaciones: [], avisos: [], fichas: [], amigos: null,
        chat: [], formacion: [], mapa: null, naves: {}, crudo: [] };
    ws.on('message', (raw) => {
        const m = JSON.parse(raw);
        if (m.type === 's_init') p.id = m.playerId;
        else if (m.type === 's_grupo') p.grupo = m.grupo;
        else if (m.type === 's_grupo_invitacion') p.invitaciones.push(m);
        else if (m.type === 's_social_aviso') p.avisos.push(m.texto);
        else if (m.type === 's_ficha') { p.fichas.push(m); p.crudo.push(String(raw)); }
        else if (m.type === 's_amigos') p.amigos = m;
        else if (m.type === 's_chat') p.chat.push(m);
        else if (m.type === 's_formacion') p.formacion.push(m);
        else if (m.type === 's_mapa_galaxia') p.mapa = m;
        else if (m.type === 's_world_state') for (const n of m.ships || []) p.naves[n.id] = n;
    });
    p.listo = new Promise((res) => ws.on('open', () => {
        ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'clave_' + nombre }));
        setTimeout(res, 1200);
    }));
    p.manda = (type, extra) => ws.send(JSON.stringify(Object.assign({ type }, extra || {})));
    p.oyo = (trozo) => p.avisos.some((a) => a.includes(trozo));
    p.yo = () => p.naves[p.id];
    p.sale = () => new Promise((res) => { ws.on('close', res); ws.close(); });
    return p;
}

async function hasta(cond, ms = 4000) {
    const t0 = Date.now();
    while (Date.now() - t0 < ms) { if (cond()) return true; await espera(50); }
    return cond();
}

async function prueba() {
    const datos = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_grupos_juego_'));
    const puerto = await puertoLibre();
    const url = 'ws://127.0.0.1:' + puerto;
    let servidor = await arrancaServidor(puerto, datos);
    process.on('exit', () => { try { servidor.kill(); } catch (e) { /* ya */ } });

    const ana = piloto(url, 'AnaGrupo');
    const beto = piloto(url, 'BetoGrupo');
    const carla = piloto(url, 'CarlaGrupo');
    await Promise.all([ana.listo, beto.listo, carla.listo]);

    // --- invitar por nombre y aceptar ---
    ana.manda('c_grupo_invitar', { nombre: 'betogrupo' });
    assert(await hasta(() => beto.invitaciones.length === 1), 'Beto debe recibir la invitacion');
    assert.strictEqual(beto.invitaciones[0].de, 'AnaGrupo');
    beto.manda('c_grupo_responder', { si: true });
    assert(await hasta(() => ana.grupo && ana.grupo.miembros.length === 2 && beto.grupo), 'los dos deben ver el escuadron');
    assert.strictEqual(beto.grupo.lider, 'AnaGrupo');
    const anaVista = beto.grupo.miembros.find((m) => m.nombre === 'AnaGrupo');
    assert(anaVista.conectado && anaVista.id === ana.id && anaVista.sistema === MUNDO.INICIO
        && Number.isFinite(anaVista.x), 'Beto debe saber donde esta Ana: ' + JSON.stringify(anaVista));
    assert(ana.oyo('BetoGrupo se une'), 'Ana debe enterarse de que Beto entra');
    console.log('  ✅ invitar y aceptar: escuadron con lider y posiciones');

    // --- rechazar ---
    ana.manda('c_grupo_invitar', { nombre: 'CarlaGrupo' });
    assert(await hasta(() => carla.invitaciones.length === 1));
    carla.manda('c_grupo_responder', { si: false });
    assert(await hasta(() => ana.oyo('CarlaGrupo rechaza')), 'Ana debe saber que Carla rechazo');
    assert(!carla.grupo, 'Carla no debe estar en ningun escuadron');
    beto.manda('c_grupo_invitar', { nombre: 'CarlaGrupo' });
    assert(await hasta(() => beto.oyo('Solo el líder')), 'un miembro no puede invitar');
    console.log('  ✅ rechazar, y solo invita el lider');

    // --- canal de grupo ---
    beto.manda('c_chat', { canal: 'grupo', texto: 'Cubro tu cola, jefa' });
    assert(await hasta(() => ana.chat.some((m) => m.canal === 'grupo' && m.texto === 'Cubro tu cola, jefa')),
        'Ana debe recibir el mensaje de grupo');
    await espera(300);
    assert(!carla.chat.some((m) => m.canal === 'grupo'), 'Carla no es del escuadron: no debe oirlo');
    carla.manda('c_chat', { canal: 'grupo', texto: 'hola?' });
    await espera(300);
    console.log('  ✅ canal "grupo": solo el escuadron');

    // --- ficha ---
    carla.manda('c_ficha', { id: ana.id });
    assert(await hasta(() => carla.fichas.length === 1), 'Carla debe recibir la ficha de Ana');
    const f = carla.fichas[0];
    assert.strictEqual(f.nombre, 'AnaGrupo');
    assert(f.nave && f.naveNombre && Number.isFinite(f.reputacion) && f.rango, JSON.stringify(f));
    assert(f.conectado && f.escuadron && f.escuadron.lider === 'AnaGrupo' && f.escuadron.miembros === 2);
    assert(!/credit|cargo|bodega|deuda/i.test(carla.crudo[0]), 'la ficha no lleva creditos ni bodega: ' + carla.crudo[0]);
    carla.manda('c_ficha', { nombre: 'nadie_existe' });
    assert(await hasta(() => carla.oyo('No hay ningún piloto')));
    console.log('  ✅ ficha: nave, reputacion, escuadron; ni creditos ni bodega');

    // --- formacion del escuadron ---
    ana.manda('c_grupo_formacion', { si: true });
    assert(await hasta(() => beto.formacion.some((m) => m.estado === 'uniendose' && m.grupo), 3000),
        'Beto debe engancharse solo a la V de Ana');
    assert(await hasta(() => beto.yo() && beto.yo().formacionId === ana.id), 'el estado del mundo debe decirlo');
    // Tocar los mandos suelta, y no vuelve a enganchar solo.
    for (let i = 0; i < 5; i++) {
        beto.manda('c_flight_input', { yaw: 0, pitch: 0, roll: 0, throttle: 1, lift: 0, strafe: 0, seq: 100 + i });
        await espera(40);
    }
    assert(await hasta(() => beto.oyo('Te sueltas de la formación')), 'Beto debe saber que se ha soltado');
    await espera(2500);
    assert(!beto.yo().formacionId, 'suelto, no se le vuelve a enganchar');
    beto.manda('c_grupo_formacion', {});
    assert(await hasta(() => beto.yo() && beto.yo().formacionId === ana.id, 3000), '/formar debe volver a engancharlo');
    ana.manda('c_grupo_formacion', { si: false });
    assert(await hasta(() => beto.yo() && !beto.yo().formacionId), 'romper la formacion la suelta');
    console.log('  ✅ formacion del escuadron: engancha, se suelta con los mandos, /formar vuelve');

    // --- amigos ---
    ana.manda('c_amigo', { nombre: 'CarlaGrupo', si: true });
    assert(await hasta(() => carla.oyo('quiere ser tu amigo')), 'Carla debe recibir la solicitud');
    assert(await hasta(() => ana.amigos && ana.amigos.lista.length === 1));
    let c = ana.amigos.lista[0];
    assert(c.nombre === 'CarlaGrupo' && !c.mutuo && c.sistema === undefined, 'sin reciprocidad no se ve donde esta');
    assert.deepStrictEqual(carla.amigos.solicitudes, ['AnaGrupo']);
    carla.manda('c_amigo', { nombre: 'AnaGrupo', si: true });
    assert(await hasta(() => ana.amigos.lista[0].mutuo && ana.amigos.lista[0].conectado), 'ahora son amigos');
    c = ana.amigos.lista[0];
    assert.strictEqual(c.sistema, MUNDO.INICIO);
    assert(ana.oyo('acepta tu amistad'));
    await carla.sale();
    assert(await hasta(() => ana.amigos.lista[0].conectado === false && ana.amigos.lista[0].visto > 0),
        'Ana debe ver a Carla desconectada, con su ultima vez');
    const carla2 = piloto(url, 'CarlaGrupo');
    await carla2.listo;
    assert(await hasta(() => ana.oyo('CarlaGrupo se ha conectado')), 'aviso al conectarse un amigo');
    assert(await hasta(() => carla2.amigos && carla2.amigos.lista[0].conectado), 'Carla ve a Ana conectada al entrar');
    console.log('  ✅ amigos: mutuo, estado y sistema, aviso al conectarse');

    // --- el mapa F4 trae compañeros y amigos ---
    ana.manda('c_mapa_galaxia');
    assert(await hasta(() => ana.mapa), 'Ana debe recibir el mapa');
    const comp = ana.mapa.companeros || [];
    assert(comp.some((x) => x.nombre === 'BetoGrupo' && x.tipo === 'grupo' && x.sistema === MUNDO.INICIO), JSON.stringify(comp));
    assert(comp.some((x) => x.nombre === 'CarlaGrupo' && x.tipo === 'amigo'), JSON.stringify(comp));
    assert(ana.mapa.estrellas.some((e) => e.id === MUNDO.INICIO), 'la estrella de los compañeros va en el mapa');
    console.log('  ✅ mapa F4: compañeros y amigos con su sistema');

    // --- expulsar ---
    ana.manda('c_grupo_invitar', { nombre: 'CarlaGrupo' });
    assert(await hasta(() => carla2.invitaciones.length === 1));
    carla2.manda('c_grupo_responder', { si: true });
    assert(await hasta(() => ana.grupo.miembros.length === 3));
    ana.manda('c_grupo_expulsar', { nombre: 'CarlaGrupo' });
    assert(await hasta(() => carla2.grupo === null && carla2.oyo('te expulsa')), 'Carla debe quedar fuera');
    assert(await hasta(() => ana.grupo.miembros.length === 2));
    console.log('  ✅ expulsar');

    // --- reinicio ---
    await Promise.all([ana.sale(), beto.sale(), carla2.sale()]);
    await espera(5500);
    servidor.kill();
    await espera(800);
    // Beto amanece en otro sistema (el vecino del inicio): el escuadron tiene que seguir viendole.
    const LEJOS = MUNDO.otroSistema();
    const pj = JSON.parse(fs.readFileSync(path.join(datos, 'players.json'), 'utf8'));
    for (const fi of Object.values(pj.jugadores)) {
        if (fi.name === 'BetoGrupo') { fi.systemId = LEJOS; fi.x = 0; fi.y = 20; fi.z = 300; }
    }
    MUNDO.visita(datos, LEJOS);
    fs.writeFileSync(path.join(datos, 'players.json'), JSON.stringify(pj));
    servidor = await arrancaServidor(puerto, datos);
    const beto2 = piloto(url, 'BetoGrupo');
    const ana2 = piloto(url, 'AnaGrupo');
    await Promise.all([beto2.listo, ana2.listo]);
    assert(await hasta(() => beto2.grupo && beto2.grupo.lider === 'AnaGrupo' && beto2.grupo.miembros.length === 2),
        'el escuadron sigue tras el reinicio');
    assert(ana2.amigos && ana2.amigos.lista.some((a) => a.nombre === 'CarlaGrupo' && a.mutuo), 'y los amigos');
    const betoLejos = ana2.grupo.miembros.find((m) => m.nombre === 'BetoGrupo');
    assert(betoLejos.conectado && betoLejos.sistema === LEJOS && betoLejos.sistemaNombre,
        'Ana ve a Beto en otro sistema: ' + JSON.stringify(betoLejos));
    ana2.manda('c_mapa_galaxia');
    assert(await hasta(() => ana2.mapa && ana2.mapa.companeros.some((x) => x.sistema === LEJOS)
        && ana2.mapa.estrellas.some((e) => e.id === LEJOS)), 'y en el mapa, con su estrella');
    beto2.manda('c_chat_historial', { canal: 'grupo' });
    await espera(300);
    // Ana se va: Beto queda solo y el escuadron se disuelve.
    ana2.manda('c_grupo_salir');
    assert(await hasta(() => beto2.grupo === null && ana2.grupo === null), 'con uno solo se disuelve');
    console.log('  ✅ reinicio: escuadron y amigos se conservan, compañero en otro sistema; salir disuelve');

    console.log('\nGRUPOS EN JUEGO: OK');
    process.exit(0);
}

prueba().catch((e) => { console.error('❌ PRUEBA FALLIDA:', e); process.exit(1); });
