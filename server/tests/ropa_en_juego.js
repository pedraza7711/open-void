/**
 * LA ROPA, CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/ropa_en_juego.js
 *
 * ropa.js se prueba solo (tests/ropa.js). Aqui: un piloto nuevo llega con el
 * traje de Piloto y el catalogo; no puede ponerse lo que no tiene; compra un
 * casco (en ciudad; aqui NAVES_TEST_TIENDA=1) y se viste mezclando; el look
 * sale en su estado; lo antiguo (un conjunto entero por su nombre) sigue
 * valiendo si es suyo; y todo sobrevive a un reinicio.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const CAT = require('../catalogo_ropa.json');

const PUERTO = 8106;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_ropa_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_TIENDA: '1',
        NAVES_DERELICTO_FIJO: '0' }),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});
function piloto(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, ultimo: {}, yo: '' };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoRopa1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_auth_success') p.token = m.token;
            p.ultimo[m.type] = m;
        });
        const listo = setInterval(() => { if (p.ultimo.s_ropa_inventario) { clearInterval(listo); resolve(p); } }, 100);
    });
}
const manda = (p, m) => p.ws.send(JSON.stringify(m));
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(50);
    }
    return cond();
}
function miEstado(p) {
    const ws = p.ultimo.s_world_state || p.ultimo.world_state;
    const lista = ws ? (ws.ships || ws.entities || []) : [];
    return lista.find((e) => e.id === p.yo) || null;
}

(async () => {
    let s = arranca(); await listo(PUERTO);
    let P = await piloto('Modista');
    const inv = P.ultimo.s_ropa_inventario;
    comprueba('llega el catalogo de ropa', P.ultimo.s_ropa_catalogo
        && Object.keys(P.ultimo.s_ropa_catalogo.catalogo.piezas).length === Object.keys(CAT.piezas).length);
    comprueba('el piloto nuevo tiene el traje de Piloto', CAT.conjuntos.Piloto.piezas.every((id) => inv.inventario.includes(id)),
        inv.inventario.length + ' prendas');
    comprueba('  y lo lleva puesto', inv.look.startsWith('Masculino|') && inv.look.includes('Piloto_Casco'), inv.look);

    // Con dinero para comprar: se le da en su ficha, con el servidor parado.
    await hasta(() => P.token, 3000);
    const token = P.token;
    P.ws.close();
    await espera(800);
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    pj.jugadores[token].credits = 5000;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    s = arranca(); await listo(PUERTO);
    P = await piloto('Modista');

    const casco = Object.keys(CAT.piezas).find((id) => CAT.piezas[id].slot === 'Cabeza' && CAT.piezas[id].conjunto !== 'Piloto');
    const mezcla = 'Femenino|' + [casco, 'Piloto_Mono', 'Piloto_Pantalon', 'Piloto_Botas'].join(',');
    P.ultimo.s_look_result = null;
    manda(P, { type: 'c_look', look: mezcla });
    await hasta(() => P.ultimo.s_look_result, 3000);
    comprueba('no se puede poner lo que no se tiene', P.ultimo.s_look_result && !P.ultimo.s_look_result.ok
        && P.ultimo.s_look_result.motivo === 'no_es_tuya', JSON.stringify(P.ultimo.s_look_result));

    P.ultimo.s_ropa_compra_result = null;
    manda(P, { type: 'c_ropa_compra', id: casco });
    await hasta(() => P.ultimo.s_ropa_compra_result, 3000);
    const r = P.ultimo.s_ropa_compra_result;
    comprueba('comprar el casco', r && r.ok && r.coste === CAT.piezas[casco].precio, r ? casco + ' por ' + r.coste + ', quedan ' + r.credits : '');
    await hasta(() => P.ultimo.s_ropa_inventario.inventario.includes(casco), 2000);
    comprueba('  y ya es suyo', P.ultimo.s_ropa_inventario.inventario.includes(casco));

    P.ultimo.s_look_result = null;
    manda(P, { type: 'c_look', look: mezcla });
    await hasta(() => P.ultimo.s_look_result, 3000);
    comprueba('ahora si se viste mezclando (y en el otro cuerpo)', P.ultimo.s_look_result && P.ultimo.s_look_result.ok);
    await hasta(() => miEstado(P) && miEstado(P).footLook === mezcla, 3000);
    const yo = miEstado(P);
    comprueba('  el look sale en su estado', yo && yo.footLook === mezcla, yo ? yo.footLook : 'sin estado');
    comprueba('  con el atuendo de siempre derivado', yo && yo.footAtuendo === 'Femenino_Piloto', yo ? yo.footAtuendo : '');

    const ajeno = Object.keys(CAT.conjuntos).find((n) => n !== 'Piloto' && n !== CAT.piezas[casco].conjunto);
    manda(P, { type: 'c_atuendo', atuendo: ajeno });
    await espera(600);
    comprueba('un conjunto entero que no es suyo no se pone', miEstado(P).footLook === mezcla, ajeno);

    // Reinicio: la ropa y lo puesto siguen.
    P.ws.close();
    await espera(800);
    await mata(s);
    s = arranca(); await listo(PUERTO);
    P = await piloto('Modista');
    comprueba('tras reiniciar sigue siendo suyo', P.ultimo.s_ropa_inventario.inventario.includes(casco));
    comprueba('  y lo lleva puesto', P.ultimo.s_ropa_inventario.look === mezcla, P.ultimo.s_ropa_inventario.look);

    P.ws.close();
    await espera(800);
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
