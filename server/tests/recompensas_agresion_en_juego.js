/**
 * RECOMPENSAS POR NPC Y CONSECUENCIAS POR AGREDIR EN ALTA SEGURIDAD
 *
 *     node server/tests/recompensas_agresion_en_juego.js
 *
 * Item 8 del ROADMAP, contra el servidor de verdad:
 *
 *   - matar un pirata paga su recompensa en creditos y deja un resto
 *     saqueable con el mineral que traiga encima (el sistema de inicio no
 *     tiene piratas: el cazador salta con la palanca al mas cercano que los
 *     tenga, y vuelve);
 *   - matar a un pirata NO marca criminal a nadie, en ningun sistema;
 *   - disparar a OTRO PILOTO en el sistema de inicio (Seguridad 1.0) si
 *     marca criminal, y su patrulla le hace caso: le fija como objetivo y le
 *     dispara.
 */

const { spawn } = require('child_process');
const path = require('path');
const WebSocket = require('ws');

const PUERTO = 8102;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const M = require('./_mundo');
const { listo } = M;
// El pirata: un dron (el crucero aguanta mucho mas) en el sistema mas cercano.
const CAZA = M.buscaSistema((e) => e.faccion === 'pirata' && /Drone/.test(e.name || ''), M.Galaxia.RANGO_SALTO);
const PIRATA = CAZA.entidad;
const GUARDIA = M.buscaSistema((e) => e.faccion === 'guardia', 0).entidad;  // la del inicio
const RAIZ = path.join(__dirname, '..');
// Datos de prueba en una carpeta temporal, nunca los del servidor de verdad (server/data):
// antes este banco dejaba sus pilotos de prueba en la partida.
const DATOS_BANCO = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'naves_banco_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS_BANCO,
        NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }),
    cwd: RAIZ,
    stdio: ['ignore', 'pipe', 'pipe'],
});
let salida = '';
servidor.stdout.on('data', (d) => { salida += d.toString(); });
servidor.stderr.on('data', (d) => { salida += d.toString(); });

function termina(codigo) {
    const fin = () => {
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    };
    const plazoMuerte = setTimeout(fin, 4000);
    servidor.on('exit', () => { clearTimeout(plazoMuerte); setTimeout(fin, 250); });
    servidor.kill();
}

const espera = (ms) => new Promise((res) => setTimeout(res, ms));
async function hasta(cond, ms, paso) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(paso || 200);
    }
    return cond();
}

function conecta(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const c = { ws, id: '', naves: [], mensajes: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'x' })));
        ws.on('message', (raw) => {
            let m;
            try { m = JSON.parse(raw.toString()); } catch (e) { return; }
            // Con las armas armadas (c_armamento), o el cazador no dispara.
            if (m.type === 's_init') { c.id = m.playerId; ws.send(JSON.stringify({ type: 'c_armamento', on: true })); }
            if (m.type === 's_world_state') c.naves = m.ships || [];
            if (m.type === 's_system_changed') c.sistema = m.systemId;
            // Cargado el motor de salto: se tira de la palanca enseguida.
            if (m.type === 's_salto' && m.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
            // Por que no salta, si no salta (para el detalle del banco).
            if (m.type === 's_salto' && m.estado !== 'listo') c.salto = m.estado + (m.motivo ? ':' + m.motivo : '');
            if (m.type === 's_criminal' || m.type === 's_bounty') c.mensajes.push(m);
            // Quien le pega (si un salto se cancela por daño, de donde vino).
            if ((m.type === 's_disparo_impacto' || m.type === 's_missile_hit' || m.type === 's_weapon_fired') && m.targetId === c.id) {
                c.golpes = (c.golpes || []).concat(m.type + ':' + m.attackerId).slice(-6);
            }
        });
        ws.on('open', () => setTimeout(() => resolve(c), 300));
    });
}

function yo(c) { return c.naves.find((s) => s.id === c.id); }
async function salta(c, destino) {
    // Un salto que se carga se cancela si la nave recibe daño (el pirata de la
    // zona rebrota y vuelve a la carga): como haria un piloto, se reintenta.
    let ok = false;
    for (let intento = 0; intento < 4 && !ok; intento++) {
        c.salto = '';
        c.ws.send(JSON.stringify({ type: 'c_salto', destino }));
        ok = await hasta(() => c.sistema === destino || /^cancelado/.test(c.salto || ''), 40000) && c.sistema === destino;
    }
    await espera(1500);
    return ok;
}

async function volarA(c, idDestino, cerca) {
    let ultimaPeticion = 0;
    return hasta(() => {
        const mia = yo(c);
        const dest = c.naves.find((s) => s.id === idDestino);
        if (!mia || !dest) return false;
        const d = Math.hypot(mia.x - dest.x, mia.y - dest.y, mia.z - dest.z);
        if (mia.isWarping) return false;
        if (d > (cerca || 150)) {
            if (Date.now() - ultimaPeticion > 3000) {
                ultimaPeticion = Date.now();
                c.ws.send(JSON.stringify({ type: 'c_warp_to', targetId: idDestino }));
            }
            return false;
        }
        return true;
    }, 60000);
}

(async () => {
    await listo(PUERTO);

    console.log('--- Recompensa y botín por matar un pirata ---');
    const cazador = await conecta('Cazador_' + Date.now());
    await hasta(() => cazador.id !== '', 8000);
    comprueba('salta al sistema del pirata', await salta(cazador, CAZA.sistema), CAZA.sistema + ', ' + PIRATA.name);
    await hasta(() => cazador.naves.some((s) => s.id === PIRATA.id), 8000);

    const creditosAntes = (yo(cazador) || {}).credits || 0;
    const llego = await volarA(cazador, PIRATA.id, 180);
    comprueba('el cazador llega hasta el pirata', llego);

    // `c_approach` ademas de disparar: el pirata maniobra -orbita, se
    // aleja- y sin volver a acercarse el combate se estanca en cuanto se
    // sale de los 200m de alcance del laser del jugador.
    cazador.ws.send(JSON.stringify({ type: 'c_approach', targetId: PIRATA.id }));
    cazador.ws.send(JSON.stringify({ type: 'c_lock_target', targetId: PIRATA.id }));
    cazador.ws.send(JSON.stringify({ type: 'c_fire_weapon' }));

    const idResto = await hasta(() => cazador.mensajes.some((m) => m.type === 's_bounty'), 90000);
    comprueba('llega el aviso de recompensa', idResto,
        idResto ? '' : 'nunca se recibio s_bounty en 90s');
    const bounty = cazador.mensajes.find((m) => m.type === 's_bounty');
    comprueba('la recompensa es la del pirata (' + PIRATA.bounty + ' créditos)',
        bounty && bounty.creditos === PIRATA.bounty, bounty ? JSON.stringify(bounty) : '-');

    await hasta(() => (yo(cazador) || {}).credits > creditosAntes, 3000);
    comprueba('los créditos del cazador suben de verdad',
        (yo(cazador) || {}).credits === creditosAntes + PIRATA.bounty,
        creditosAntes + ' -> ' + ((yo(cazador) || {}).credits));

    const resto = await hasta(() =>
        cazador.naves.some((s) => String(s.id).includes(PIRATA.id + '_restos_')), 5000);
    comprueba('deja un resto saqueable', resto);
    if (resto) {
        const r = cazador.naves.find((s) => String(s.id).includes(PIRATA.id + '_restos_'));
        comprueba('con el mineral que traía encima (' + PIRATA.lootOre + ')',
            r.oreType === PIRATA.lootOre && r.oreAmount === PIRATA.lootAmount, JSON.stringify({ o: r.oreType, c: r.oreAmount }));
    }

    cazador.ws.send(JSON.stringify({ type: 'c_unlock_target' }));

    console.log('');
    console.log('--- Matar un pirata no marca criminal a nadie ---');
    comprueba('el cazador sigue sin marca de criminal', !(yo(cazador) || {}).criminal,
        JSON.stringify((yo(cazador) || {}).criminal));

    console.log('');
    console.log('--- Agredir a otro piloto en el sistema de inicio SÍ marca criminal ---');
    comprueba('el cazador vuelve al inicio', await salta(cazador, M.INICIO),
        'salto ' + (cazador.salto || '-') + ', golpes ' + (cazador.golpes || []).join(' ') + ', nave ' + JSON.stringify((({ isInAtmosphere, isDestroyed, hull, combustible }) => ({ isInAtmosphere, isDestroyed, hull, combustible }))(yo(cazador) || {})));
    const victima = await conecta('Victima_' + Date.now());
    await hasta(() => victima.id !== '', 8000);
    await hasta(() => cazador.naves.some((s) => s.id === victima.id), 8000);

    const llegoAVictima = await volarA(cazador, victima.id, 150);
    comprueba('el cazador llega hasta la víctima', llegoAVictima);

    cazador.ws.send(JSON.stringify({ type: 'c_lock_target', targetId: victima.id }));
    cazador.ws.send(JSON.stringify({ type: 'c_fire_weapon' }));

    const avisado = await hasta(() => cazador.mensajes.some((m) => m.type === 's_criminal'), 5000);
    comprueba('llega el aviso de criminal', avisado);
    comprueba('y la nave del cazador queda marcada',
        await hasta(() => !!(yo(cazador) || {}).criminal, 2000));

    console.log('');
    console.log('--- Y la patrulla del inicio le hace caso ---');
    cazador.ws.send(JSON.stringify({ type: 'c_unlock_target' }));
    // La guardia solo reacciona a quien tenga a tiro de su radar: se
    // vuela hacia ella para comprobar la reaccion sin depender de que la
    // marca cayera ya dentro de su radio.
    await volarA(cazador, GUARDIA.id, 300);
    const perseguido = await hasta(() => {
        const guardia = cazador.naves.find((s) => s.id === GUARDIA.id);
        return guardia && (guardia.lockedTargetId === cazador.id || guardia.isFiringWeapon);
    }, 20000);
    comprueba('la patrulla de seguridad fija al criminal como objetivo', perseguido,
        perseguido ? '' : JSON.stringify(cazador.naves.find((s) => s.id === GUARDIA.id)));

    cazador.ws.send(JSON.stringify({ type: 'c_unlock_target' }));
    victima.ws.close();
    cazador.ws.close();
    termina(fallos === 0 ? 0 : 1);
})().catch((e) => {
    comprueba('el banco llega al final', false, e.stack || e.message);
    termina(1);
});
