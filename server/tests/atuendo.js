/**
 * EL ATUENDO DEL PERSONAJE A PIE SE VE DESDE FUERA
 *
 *     node server/tests/atuendo.js
 *
 * Levanta un servidor propio en otro puerto y conecta dos clientes. El
 * primero se baja de la nave con un atuendo (c_disembark) y luego se
 * cambia en el probador (c_atuendo); el segundo tiene que verlo en el
 * estado del mundo (footAtuendo), que es lo que usa ShipController.gd
 * para vestir al avatar. Y un nombre con basura no pasa. Y una mezcla de
 * prendas (c_look) tambien se ve (footLook).
 *
 * La ropa se compra (ropa.js): aqui, con NAVES_ROPA_TODO=1, todo es suyo, que
 * lo que se prueba es que se VEA. Lo de comprar esta en ropa_en_juego.js.
 */

const { spawn } = require('child_process');
const path = require('path');
const WebSocket = require('ws');

const PUERTO = 8098;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    // Con datos propios: con los de la partida de verdad el servidor tarda
    // segundos en cargar la galaxia visitada y la conexion de abajo llegaba
    // antes de que atendiera (ECONNRESET). Y asi no deja pilotos en ella.
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_TEST_POSADO: '1', NAVES_ROPA_TODO: '1',
        NAVES_DATA: require('fs').mkdtempSync(path.join(require('os').tmpdir(), 'naves_atuendo_')) }),
    cwd: RAIZ,
    stdio: ['ignore', 'pipe', 'pipe'],
});
let salida = '';
servidor.stdout.on('data', (d) => { salida += d.toString(); });
servidor.stderr.on('data', (d) => { salida += d.toString(); });

function termina() {
    const fin = () => {
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(fallos === 0 ? 0 : 1);
    };
    const plazo = setTimeout(fin, 4000);
    servidor.on('exit', () => { clearTimeout(plazo); setTimeout(fin, 250); });
    servidor.kill();
}

function cliente() {
    const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
    ws.estado = [];
    ws.id = null;
    ws.on('message', (bruto) => {
        let m;
        try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
        if (m.type === 's_init') ws.id = m.playerId || (m.ship && m.ship.id) || null;
        if (m.type === 's_world_state') ws.estado = m.ships || [];
    });
    ws.manda = (o) => ws.send(JSON.stringify(o));
    return ws;
}

// Lo que el cliente B ve de la nave de A.
function vistoDesdeB(a, b) {
    return (b.estado || []).find((s) => s.id === a.id) || null;
}

function espera(ms) { return new Promise((r) => setTimeout(r, ms)); }

setTimeout(async () => {
    await listo(PUERTO);
    const a = cliente();
    const b = cliente();
    await espera(1500);
    comprueba('los dos clientes entran', a.id && b.id, `${a.id} / ${b.id}\n${salida.slice(0, 300)}`);
    if (!a.id || !b.id) return termina();

    a.manda({ type: 'c_disembark', x: 1, y: 2, z: 3, headingX: 0, headingY: 0, headingZ: -1,
        upX: 0, upY: 1, upZ: 0, escala: 1, atuendo: 'Noble' });
    await espera(800);
    let v = vistoDesdeB(a, b);
    comprueba('B ve a A a pie', v && v.isOnFoot, JSON.stringify(v && { isOnFoot: v.isOnFoot }));
    comprueba('con el atuendo con el que bajo', v && v.footAtuendo === 'Noble', v && v.footAtuendo);

    a.manda({ type: 'c_atuendo', atuendo: 'Pistolero' });
    await espera(800);
    v = vistoDesdeB(a, b);
    comprueba('el cambio del probador llega', v && v.footAtuendo === 'Pistolero', v && v.footAtuendo);

    a.manda({ type: 'c_atuendo', atuendo: '../../<script>' });
    await espera(800);
    v = vistoDesdeB(a, b);
    comprueba('un nombre con basura se descarta', v && /^[A-Za-z_]+$/.test(v.footAtuendo), JSON.stringify(v && v.footAtuendo));

    const CAT = require('../catalogo_ropa.json');
    const capa = Object.keys(CAT.piezas).find((id) => CAT.piezas[id].slot === 'Capa' && CAT.piezas[id].cuerpos.includes('Masculino'));
    const mezcla = 'Masculino|' + capa + ',Piloto_Mono,Piloto_Pantalon,Piloto_Botas';
    a.manda({ type: 'c_look', look: mezcla });
    await espera(800);
    v = vistoDesdeB(a, b);
    comprueba('una mezcla de prendas llega entera', v && v.footLook === mezcla, v && v.footLook);

    a.close();
    b.close();
    termina();
}, 1500);
