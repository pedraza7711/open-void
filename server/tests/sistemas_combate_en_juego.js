/**
 * LOS SISTEMAS DE A BORDO EN COMBATE, EN EL JUEGO REAL (fase 2)
 *
 *     node server/tests/sistemas_combate_en_juego.js
 *
 * Un servidor de verdad, con datos temporales:
 *   - con los motores reventados en la ficha, el IFCS recibe los daños y la
 *     nave acelera mucho menos que sana;
 *   - sin impulsor de curvatura no hay viaje rapido, sin impulsor de salto no
 *     hay salto y sin transceptor la torre no contesta;
 *   - un pirata (del sistema mas cercano que lo tenga) dispara al piloto hasta pasarle escudo y blindaje, y
 *     cada golpe al casco rompe algo concreto (pieza con su sintoma o linea).
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_sistemas_combate_'));
const PUERTO = 8241;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// El dron pirata del sistema mas cercano al inicio (el inicio no tiene piratas).
const MUNDO = require('./_mundo');
const CAZA = MUNDO.buscaSistema((e) => e.faccion === 'pirata' && /Drone/.test(e.name || ''));
const PIRATA = CAZA.entidad.id;

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle !== '' ? '   ' + detalle : ''}`);
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) { if (cond()) return true; await espera(100); }
    return cond();
}

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS,
            // El salto pide morro y velocidad hacia la estrella (salto.js): aqui no se vuela.
            NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }),
        cwd: RAIZ, stdio: ['ignore', process.env.DEPURA ? 'pipe' : 'ignore', 'pipe'],
    });
    if (process.env.DEPURA) servidor.stdout.on('data', (d) => { if (/WARP|SISTEMAS|Error/i.test(String(d))) process.stdout.write('       [srv] ' + d); });
    servidor.stderr.on('data', (d) => process.stdout.write('       [srv!] ' + d));
}
function mata() {
    return new Promise((res) => {
        if (!servidor) return res();
        const plazo = setTimeout(res, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        servidor.kill();
    });
}
function conecta() {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO, { maxPayload: 64 * 1024 * 1024 });
        const est = { token: '', yo: '', nave: null, pirata: null, averias: [], niega: [], saltos: [], torre: 0, mapa: null, golpes: 0 };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoAverias', password: 'BancoAverias1' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_init') est.yo = m.playerId;
            if (m.type === 's_auth_success') { est.token = m.token; resolve({ ws, est }); }
            if (m.type === 's_world_state') {
                for (const s of m.ships || []) {
                    if (s.id === est.yo) est.nave = s;
                    if (s.id === PIRATA) est.pirata = s;
                }
            }
            if (m.type === 's_sistema_averia') est.averias.push(m);
            if (m.type === 's_sistemas_niega') est.niega.push(m.que);
            if (m.type === 's_salto') {
                est.saltos.push(m);
                // Cargado, el motor espera la palanca: se tira enseguida.
                if (m.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
            }
            if (m.type === 's_mapa_galaxia') est.mapa = m;
            if ((m.type === 's_disparo_impacto' || m.type === 's_missile_hit' || m.type === 's_weapon_fired') && m.targetId === est.yo) { est.golpes++; est.ultimo = m; }
            if (m.type && m.type.startsWith('s_torre')) est.torre++;
        });
    });
}
function ficha(token, cambios) {
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[token], cambios);
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
}
const vel = (n) => Math.hypot(n.vx || 0, n.vy || 0, n.vz || 0);

async function acelera(c) {
    const manda = (o) => c.ws.send(JSON.stringify(o));
    await hasta(() => c.est.nave, 5000);
    for (let i = 0; i < 30; i++) { manda({ type: 'c_flight_input', throttle: 1, seq: i + 1 }); await espera(100); }
    const v = vel(c.est.nave);
    manda({ type: 'c_flight_input', throttle: 0, freno: true, seq: 99 });
    return v;
}

(async () => {
    console.log('--- Sana, de referencia');
    arranca(); await listo(PUERTO);
    let c = await conecta();
    const token = c.est.token;
    await hasta(() => c.est.nave, 5000);
    comprueba('una nave sana no manda daños al IFCS', c.est.nave && c.est.nave.ifcs && !c.est.nave.ifcs.danos);
    const vSana = await acelera(c);
    comprueba('tres segundos de gas', vSana > 20, vSana.toFixed(1) + ' m/s');
    c.ws.close(); await espera(1500); await mata();

    console.log('--- Sin motores ni impulsores ni radio');
    ficha(token, { sistemas: { salud: { motor_1: 0, motor_2: 0, motor_3: 0, motor_4: 0, curvatura: 0, salto: 0, comunicaciones: 0 }, lineas: {} },
        x: 20030, y: 0, z: 100 });
    arranca(); await listo(PUERTO);
    c = await conecta();
    await hasta(() => c.est.nave && c.est.nave.ifcs, 5000);
    const d = c.est.nave.ifcs && c.est.nave.ifcs.danos;
    comprueba('el IFCS recibe los daños', d && d.ade < 0.1 && d.post === 0, JSON.stringify(d));
    const vRota = await acelera(c);
    comprueba('y la nave acelera mucho menos', vRota < vSana * 0.25, `${vRota.toFixed(1)} frente a ${vSana.toFixed(1)} m/s`);
    c.ws.send(JSON.stringify({ type: 'c_warp_to', targetId: PIRATA }));
    comprueba('sin impulsor de curvatura no hay viaje rapido', await hasta(() => c.est.niega.includes('curvatura'), 3000));
    c.ws.send(JSON.stringify({ type: 'c_mapa_galaxia' }));
    await hasta(() => c.est.mapa, 5000);
    const destino = ((c.est.mapa && c.est.mapa.estrellas) || []).find((e) => !e.nucleo && e.distancia <= c.est.mapa.rango);
    c.ws.send(JSON.stringify({ type: 'c_salto', destino: destino && destino.id }));
    await hasta(() => c.est.saltos.length > 0, 3000);
    const s = c.est.saltos[0] || {};
    comprueba('sin impulsor de salto no hay salto', s.estado === 'rechazado' && s.motivo === 'impulsor_averiado', JSON.stringify(s));
    c.ws.send(JSON.stringify({ type: 'c_torre' }));
    comprueba('sin transceptor la torre no le oye', await hasta(() => c.est.niega.includes('comunicaciones'), 3000));
    c.ws.close(); await espera(1500); await mata();

    console.log('--- El pirata dispara hasta el casco');
    // Junto al pirata (en su sistema, apuntado como visitado), sin depender del viaje rapido.
    MUNDO.visita(DATOS, CAZA.sistema);
    // Con el generador de escudo roto el escudo no recarga y los cañones del
    // pirata llegan al casco enseguida.
    ficha(token, { sistemas: { salud: { escudo_gen: 0 }, lineas: {} }, shield: 0, armor: 10, hull: 100, systemId: CAZA.sistema,
        x: CAZA.entidad.x + 24, y: CAZA.entidad.y - 2, z: CAZA.entidad.z + 120 });
    arranca(); await listo(PUERTO);
    c = await conecta();
    c.ws.send(JSON.stringify({ type: 'c_armamento', on: true }));
    await hasta(() => c.est.nave && c.est.pirata, 6000);
    c.ws.send(JSON.stringify({ type: 'c_approach', targetId: PIRATA }));
    const llego = await hasta(() => c.est.averias.length >= 2 || (c.est.nave && c.est.nave.hull <= 15), 90000);
    const dP = c.est.pirata && c.est.nave ? Math.hypot(c.est.pirata.x - c.est.nave.x, c.est.pirata.y - c.est.nave.y, c.est.pirata.z - c.est.nave.z) : -1;
    console.log(`       (niega ${JSON.stringify(c.est.niega)}; curvatura ${c.est.nave && c.est.nave.ifcs && JSON.stringify(c.est.nave.ifcs.danos)})`);
    console.log(`       (pirata a ${dP.toFixed(0)} m, sistema ${c.est.nave && c.est.nave.systemId}, pirata ${c.est.pirata && c.est.pirata.systemId}, warp ${c.est.nave && c.est.nave.isWarping})`);
    console.log(`       (golpes recibidos ${c.est.golpes}; escudo ${c.est.nave && c.est.nave.shield}, blindaje ${c.est.nave && c.est.nave.armor}, casco ${c.est.nave && c.est.nave.hull})`);
    if (process.env.DEPURA) console.log('       (ultimo golpe ' + JSON.stringify(c.est.ultimo) + ')');
    const a = c.est.averias;
    comprueba('los golpes al casco rompen cosas concretas', llego && a.length > 0,
        a.map((x) => x.tipo === 'linea' ? `linea ${x.nombre} (${x.estado})` : `${x.nombre}: ${x.fallo && x.fallo.nombre}`).join(' | '));
    comprueba('cada averia de pieza trae su sintoma', a.filter((x) => x.tipo === 'pieza').every((x) => x.fallo && x.fallo.sintoma));
    comprueba('y el estado nuevo de los sistemas', a.every((x) => x.sistemas && x.sistemas.piezas));
    c.ws.close(); await espera(1500); await mata();
    const f = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8')).jugadores[token].sistemas || {};
    comprueba('lo roto queda en la ficha', Object.keys(f.salud || {}).filter((k) => k !== 'escudo_gen').length + Object.keys(f.lineas || {}).length > 0, JSON.stringify(f).slice(0, 200));

    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch(async (e) => { console.log(e); await mata(); process.exit(1); });
