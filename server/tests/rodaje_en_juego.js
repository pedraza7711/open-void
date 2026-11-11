/**
 * LA SESION DE RODAJE (c_rodaje) CONTRA UN SERVIDOR DE VERDAD
 *
 *     node server/tests/rodaje_en_juego.js
 *
 * El render de animaticas (client/scripts/RodajeRender.gd) es un segundo
 * proceso del juego del admin. Se comprueba que:
 *   1. con el token de una sesion de admin conectada pasa a espectador de su
 *      sistema y recibe el estado del mundo, con la nave del admin dentro;
 *   2. la sesion del admin NO se expulsa y sigue recibiendo;
 *   3. la de rodaje no aparece en el mundo de nadie;
 *   4. con el token de alguien que no es admin, o uno inventado, no vale;
 *   5. una sesion de rodaje no puede chatear, iniciar sesion ni nada.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8139;
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_rodaje_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); }
}

let servidor = null;
const espera = (ms) => new Promise((res) => setTimeout(res, ms));

function conecta() {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { playerId: '', token: '', admin: false, mensajes: [], estados: 0, ultimoEstado: null, expulsado: false, rodaje: null, chat: 0 };
        ws.on('message', (bruto) => {
            let m;
            try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
            est.mensajes.push(m.type);
            if (m.type === 's_init') est.playerId = m.playerId;
            if (m.type === 's_auth_success') { est.token = m.token; est.admin = !!m.admin; }
            if (m.type === 's_world_state') { est.estados++; est.ultimoEstado = m; }
            if (m.type === 's_expulsado') est.expulsado = true;
            if (m.type === 's_rodaje') est.rodaje = m;
            if (m.type && m.type.startsWith('s_chat')) est.chat++;
            if (m.type === 's_chat_error') est.chatError = (est.chatError || 0) + 1;
        });
        ws.on('error', reject);
        ws.on('open', () => setTimeout(() => resolve({ ws, est }), 800));
    });
}

async function main() {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_ADMINS: 'Directora' });
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'] });
    servidor.stdout.on('data', () => {});
    servidor.stderr.on('data', () => {});
    await listo(PUERTO);

    const admin = await conecta();
    admin.ws.send(JSON.stringify({ type: 'c_auth', name: 'Directora', password: 'BancoRodaje1' }));
    const comun = await conecta();
    comun.ws.send(JSON.stringify({ type: 'c_auth', name: 'Comun', password: 'BancoRodaje1' }));
    await espera(2500);
    comprueba('la admin entra como admin', admin.est.admin && admin.est.token.length >= 8);

    console.log('--- Sin token de admin no hay rodaje ---');
    let r = await conecta();
    r.ws.send(JSON.stringify({ type: 'c_rodaje', token: comun.est.token }));
    await espera(600);
    comprueba('con el token de un piloto comun, no', r.est.rodaje && r.est.rodaje.ok === false, JSON.stringify(r.est.rodaje));
    comprueba('y el piloto comun no se expulsa', !comun.est.expulsado);
    r.ws.close();
    r = await conecta();
    r.ws.send(JSON.stringify({ type: 'c_rodaje', token: 'inventado_123456' }));
    await espera(600);
    comprueba('con un token inventado, no', r.est.rodaje && r.est.rodaje.ok === false);
    r.ws.close();

    console.log('--- Rodaje de la admin ---');
    const rod = await conecta();
    const idRodaje = rod.est.playerId;
    rod.ws.send(JSON.stringify({ type: 'c_rodaje', token: admin.est.token }));
    await espera(1500);
    comprueba('pasa a rodaje y sabe cual es la nave de la admin', rod.est.rodaje && rod.est.rodaje.ok === true && rod.est.rodaje.naveId === admin.est.playerId,
        JSON.stringify(rod.est.rodaje));
    const antes = rod.est.estados;
    await espera(1500);
    comprueba('recibe el estado del mundo', rod.est.estados > antes, String(rod.est.estados - antes));
    const ids = (rod.est.ultimoEstado && rod.est.ultimoEstado.ships || []).map((s) => s.id);
    comprueba('con la nave de la admin dentro', ids.includes(admin.est.playerId));
    comprueba('y sin nave propia', !ids.includes(idRodaje));
    comprueba('la admin NO se expulsa', !admin.est.expulsado);
    const aAntes = admin.est.estados;
    await espera(1000);
    comprueba('y sigue jugando (recibe estado)', admin.est.estados > aAntes);
    const idsAdmin = (admin.est.ultimoEstado && admin.est.ultimoEstado.ships || []).map((s) => s.id);
    comprueba('la sesion de rodaje no sale en el mundo de la admin', !idsAdmin.includes(idRodaje));
    const idsComun = (comun.est.ultimoEstado && comun.est.ultimoEstado.ships || []).map((s) => s.id);
    comprueba('ni en el de otro piloto', !idsComun.includes(idRodaje));

    console.log('--- Una sesion de rodaje solo mira ---');
    rod.ws.send(JSON.stringify({ type: 'c_auth', name: 'Directora', password: 'BancoRodaje1' }));
    rod.ws.send(JSON.stringify({ type: 'c_chat', canal: 'general', texto: 'hola desde el rodaje' }));
    rod.ws.send(JSON.stringify({ type: 'c_rodaje', token: admin.est.token }));
    await espera(1200);
    comprueba('no puede iniciar sesion (la admin sigue dentro)', !admin.est.expulsado && !rod.est.token);
    // El chat ya exige sesion y contestaria con un error: que no conteste nada prueba que el
    // rodaje se corta antes de llegar a ningun modulo.
    comprueba('ni chatear: el servidor ni le contesta', !rod.est.chatError && !rod.est.mensajes.includes('s_auth_failed'),
        String(rod.est.chatError || 0));
    comprueba('el servidor sigue vivo', servidor.exitCode === null);

    rod.ws.close();
    admin.ws.close();
    comun.ws.close();
    await espera(300);
    servidor.kill();
    try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos ? 1 : 0);
}

main().catch((e) => { console.error(e); if (servidor) servidor.kill(); process.exit(1); });
