/**
 * LAS TORRETAS DE LA IA, LOS PIRATAS CON FISICA Y EL MODO COMBATE, EN EL JUEGO
 *
 *     node server/tests/torretas_en_juego.js
 *
 * server/tests/torretas.js y npc_fisica.js miden las cuentas sin red. Esto
 * levanta el servidor, salta al sistema de un pirata y comprueba el cableado:
 *
 *   - con el seguro puesto la IA no dispara, pero lo dice (consejo «seguro»),
 *   - quitado el seguro las torretas disparan (s_disparo con `torreta`) y
 *     pegan (s_disparo_impacto con `torreta`),
 *   - el estado llega al piloto (torretas: modo, consejo, blanco) y a todos
 *     (tor: seis numeros), y el IFCS entra en modo combate,
 *   - «alto el fuego» (c_torretas) las calla,
 *   - y el pirata vuela con morro propio: a ratos no mira hacia donde va.
 */
const WebSocket = require('ws');

let WS_URL = 'ws://localhost:8080';
const MUNDO = require('./_mundo');
const CAZA = MUNDO.buscaSistema((e) => e.faccion === 'pirata' && /Drone/.test(e.name || ''), MUNDO.Galaxia.RANGO_SALTO);
const PIRATA = CAZA.entidad.id;

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = async (cond, ms) => {
    const t0 = Date.now();
    while (!cond() && Date.now() - t0 < ms) await new Promise((r) => setTimeout(r, 50));
    return cond();
};

async function run() {
    const ws = new WebSocket(WS_URL);
    await new Promise((r) => ws.on('open', r));
    const envia = (o) => ws.send(JSON.stringify(o));

    let yo = null, miNave = null, pirata = null, sistema = null;
    let tirosTorreta = 0, pegaTorreta = 0, ultimoTiro = 0;
    const torretasUsadas = new Set();
    const consejos = new Set();
    let combateVisto = false, derrapeMax = 0;
    let pirataMuerto = false;

    ws.on('message', (raw) => {
        const m = JSON.parse(raw);
        if (m.type === 's_init') yo = m.playerId;
        else if (m.type === 's_system_changed') sistema = m.systemId;
        else if (m.type === 's_salto' && m.estado === 'listo') envia({ type: 'c_salto_palanca' });
        else if (m.type === 's_disparo') {
            if (m.attackerId === yo && m.torreta) { tirosTorreta++; ultimoTiro = Date.now(); torretasUsadas.add(m.torreta); }
        } else if (m.type === 's_disparo_impacto') {
            if (m.attackerId === yo && m.torreta && m.targetId === PIRATA) pegaTorreta++;
        } else if (m.type === 's_ship_destroyed') {
            if (m.shipId === PIRATA) pirataMuerto = true;
        } else if (m.type === 's_world_state') {
            for (const s of m.ships) {
                if (s.id === yo) {
                    miNave = s;
                    if (s.torretas && s.torretas.consejo) consejos.add(s.torretas.consejo.c);
                    if (s.ifcs && s.ifcs.combate) combateVisto = true;
                }
                if (s.id === PIRATA) {
                    pirata = s;
                    // El morro (de sus angulos) contra hacia donde va.
                    const v = Math.hypot(s.vx || 0, s.vy || 0, s.vz || 0);
                    if (v > 10) {
                        const yr = s.rotY * Math.PI / 180, pr = s.rotX * Math.PI / 180;
                        const f = { x: Math.sin(yr) * Math.cos(pr), y: Math.sin(pr), z: Math.cos(yr) * Math.cos(pr) };
                        const c = (f.x * s.vx + f.y * s.vy + f.z * s.vz) / v;
                        derrapeMax = Math.max(derrapeMax, Math.acos(Math.max(-1, Math.min(1, c))) * 180 / Math.PI);
                    }
                }
            }
        }
    });

    envia({ type: 'c_auth', name: 'Piloto_Test_Torreta_' + Date.now(), password: 'PassTorreta123' });
    await espera(() => yo && miNave, 5000);
    comprueba('las torretas van en el estado de todos (tor)', Array.isArray(miNave.tor) && miNave.tor.length === 6, JSON.stringify(miNave.tor));
    envia({ type: 'c_salto', destino: CAZA.sistema });
    comprueba('salta al sistema del pirata', await espera(() => sistema === CAZA.sistema, 40000), CAZA.sistema);
    await espera(() => pirata, 5000);
    envia({ type: 'c_warp_to', targetId: PIRATA });
    await espera(() => miNave && miNave.isWarping, 3000);
    await espera(() => miNave && !miNave.isWarping, 15000);
    envia({ type: 'c_approach', targetId: PIRATA });

    console.log('[1] Con el seguro puesto');
    await espera(() => consejos.has('seguro'), 25000);
    comprueba('la IA pide quitar el seguro', consejos.has('seguro'), [...consejos].join(', '));
    comprueba('y no dispara', tirosTorreta === 0, String(tirosTorreta));
    comprueba('modo combate con el pirata encima', await espera(() => combateVisto, 5000));

    console.log('[2] Seguro quitado: la IA dispara');
    envia({ type: 'c_armamento', on: true });
    await espera(() => pegaTorreta >= 3 || pirataMuerto, 30000);
    comprueba('las torretas disparan', tirosTorreta > 0, tirosTorreta + ' tiros (' + [...torretasUsadas].join(' y ') + ')');
    comprueba('y pegan', pegaTorreta > 0 || pirataMuerto, pegaTorreta + ' impactos' + (pirataMuerto ? ', pirata derribado' : ''));
    comprueba('el piloto recibe consejo y blanco', miNave.torretas && (miNave.torretas.blanco || pirataMuerto) && consejos.size >= 2,
        [...consejos].join(', '));

    console.log('[3] Alto el fuego');
    envia({ type: 'c_torretas', modo: 'alto' });
    await new Promise((r) => setTimeout(r, 700));
    const antes = tirosTorreta;
    await new Promise((r) => setTimeout(r, 2500));
    comprueba('el modo llega al piloto', miNave.torretas && miNave.torretas.modo === 'alto', miNave.torretas && miNave.torretas.modo);
    comprueba('y las torretas callan', tirosTorreta === antes, (tirosTorreta - antes) + ' tiros despues');

    console.log('[4] El pirata vuela con morro propio');
    comprueba('a ratos no mira hacia donde va (derrapa)', derrapeMax > 8, derrapeMax.toFixed(0) + '° como mucho');

    ws.close();
    console.log(fallos ? '\n' + fallos + ' FALLOS' : '\nTODO BIEN');
    process.exit(fallos ? 1 : 0);
}

require('./_servidor').prepara({ NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }).then((u) => { WS_URL = u; return run(); }).catch((e) => {
    console.error('PRUEBA FALLIDA:', e);
    process.exit(1);
});
