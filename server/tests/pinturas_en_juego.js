/**
 * LAS LIBREAS, CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/pinturas_en_juego.js
 *
 * pinturas.js se prueba solo (tests/pinturas.js). Aqui: al entrar llegan el
 * catalogo y lo tuyo; fuera de un astillero no se compra ni se cambia; en el
 * astillero (NAVES_TEST_TIENDA=1) se compra, se pone y LOS DEMAS la ven en
 * el estado de la nave; cambiar en bucle no guarda en disco y gana la ultima;
 * y todo sobrevive a un reinicio (con una librea borrada, vuelve a la de serie).
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Pinturas = require('../pinturas');

const PUERTO = 8117;
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_pintura_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const arranca = (tienda) => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_TIENDA: tienda ? '1' : '0',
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
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoPintura1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_auth_success') p.token = m.token;
            p.ultimo[m.type] = m;
        });
        const t = setInterval(() => { if (p.ultimo.s_pintura_inventario && p.yo) { clearInterval(t); resolve(p); } }, 100);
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
function estadoDe(p, id) {
    const ws = p.ultimo.s_world_state;
    return ws ? (ws.ships || []).find((e) => e.id === id) || null : null;
}
async function orden(p, m) {
    p.ultimo.s_pintura_result = null;
    manda(p, m);
    await hasta(() => p.ultimo.s_pintura_result, 3000);
    return p.ultimo.s_pintura_result || {};
}

(async () => {
    const [A_ID, B_ID] = Object.keys(Pinturas.LIBREAS);
    let s = arranca(false); await listo(PUERTO);
    let P = await piloto('Pintor');
    comprueba('llega el catalogo de libreas', P.ultimo.s_pintura_catalogo
        && Object.keys(P.ultimo.s_pintura_catalogo.libreas).length === Object.keys(Pinturas.LIBREAS).length);
    comprueba('  y el piloto nuevo no tiene ninguna, va de serie',
        P.ultimo.s_pintura_inventario.inventario.length === 0 && P.ultimo.s_pintura_inventario.puesta === '');
    let r = await orden(P, { type: 'c_pintura_compra', id: A_ID });
    comprueba('fuera de un astillero no se compra', !r.ok && r.motivo === 'no_estas_en_astillero', JSON.stringify(r.motivo));
    r = await orden(P, { type: 'c_pintura_pon', id: '' });
    comprueba('  ni se cambia', !r.ok && r.motivo === 'no_estas_en_astillero');

    // Con dinero, en "un astillero".
    await hasta(() => P.token, 3000);
    const token = P.token;
    P.ws.close(); await espera(800); await mata(s);
    const archivo = path.join(DATOS, 'players.json');
    const pj = JSON.parse(fs.readFileSync(archivo, 'utf8'));
    pj.jugadores[token].credits = 50000;
    fs.writeFileSync(archivo, JSON.stringify(pj));
    s = arranca(true); await listo(PUERTO);
    P = await piloto('Pintor');
    const V = await piloto('Vecino');

    r = await orden(P, { type: 'c_pintura_pon', id: A_ID });
    comprueba('no se pone una que no es suya', !r.ok && r.motivo === 'no_es_tuya');
    let raros = 0;
    for (const raro of ['__proto__', 'constructor', 'x'.repeat(10000)]) {
        r = await orden(P, { type: 'c_pintura_compra', id: raro });
        if (!r.ok && r.motivo === 'librea_desconocida') raros++;
    }
    comprueba('ids raros rechazados (__proto__, constructor, 10 KB)', raros === 3);
    r = await orden(P, { type: 'c_pintura_compra', id: A_ID });
    comprueba('comprar una librea', r.ok && r.coste === Pinturas.LIBREAS[A_ID].precio && r.credits === 50000 - r.coste,
        r.coste + ' cr, quedan ' + r.credits);
    comprueba('  y ya es suya', r.inventario && r.inventario.includes(A_ID));
    r = await orden(P, { type: 'c_pintura_pon', id: A_ID });
    comprueba('ponerla', r.ok && r.puesta === A_ID);
    await hasta(() => estadoDe(V, P.yo) && estadoDe(V, P.yo).pintura === A_ID, 4000);
    comprueba('el vecino la ve en el estado de su nave', estadoDe(V, P.yo) && estadoDe(V, P.yo).pintura === A_ID);
    comprueba('  y la nave del vecino, de serie, no lleva el campo', estadoDe(P, V.yo) && estadoDe(P, V.yo).pintura === undefined);

    // Cambiar en bucle: sin guardar en disco al momento, y gana la ultima.
    await orden(P, { type: 'c_pintura_compra', id: B_ID });
    const antes = fs.statSync(archivo).mtimeMs;
    for (let i = 0; i < 100; i++) manda(P, { type: 'c_pintura_pon', id: i % 2 ? A_ID : B_ID });
    manda(P, { type: 'c_pintura_pon', id: '' });
    manda(P, { type: 'c_pintura_pon', id: B_ID });
    await espera(1500);
    comprueba('102 cambios seguidos: gana el ultimo', estadoDe(P, P.yo) && estadoDe(P, P.yo).pintura === B_ID);
    const despues = fs.statSync(archivo).mtimeMs;
    console.log('       disco durante los cambios: ' + (despues === antes ? 'sin escrituras' : 'una escritura (el autoguardado de 20 s)'));

    // Reinicio, con la librea puesta borrada del catalogo: vuelve a la de serie.
    P.ws.close(); V.ws.close(); await espera(800); await mata(s);
    const pj2 = JSON.parse(fs.readFileSync(archivo, 'utf8'));
    const f = pj2.jugadores[token];
    comprueba('se guardaron las suyas y la puesta', f.pinturasInv.includes(A_ID) && f.pinturasInv.includes(B_ID) && f.pintura === B_ID,
        JSON.stringify([f.pinturasInv, f.pintura]));
    f.pinturasInv.push('retirada');
    f.pintura = 'retirada';
    fs.writeFileSync(archivo, JSON.stringify(pj2));
    s = arranca(true); await listo(PUERTO);
    P = await piloto('Pintor');
    const inv = P.ultimo.s_pintura_inventario;
    comprueba('tras reiniciar siguen siendo suyas', inv.inventario.includes(A_ID) && inv.inventario.includes(B_ID));
    comprueba('  y una que ya no existe se quita (va de serie)', !inv.inventario.includes('retirada') && inv.puesta === '', JSON.stringify(inv));

    P.ws.close(); await espera(800); await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
