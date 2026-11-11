/**
 * DECORAR EL INTERIOR DE LA PROPIA NAVE, CON UN SERVIDOR DE VERDAD
 *
 *     node server/tests/deco_nave_en_juego.js
 *
 * Un piloto con su Freelancer se baja (c_disembark) y coloca, mueve y quita piezas
 * de nave. Se comprueba lo que el servidor NO debe dejar pasar -una pieza de
 * casa en la nave, una de nave en la casa, fuera del casco, una dentro de
 * otra, sin tenerla en el inventario, desde la nave de otro- y que lo puesto
 * sigue ahi al reiniciar el servidor.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8097;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_deco_nave_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

function arranca(extra) {
    return spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1' }, extra || {}),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
}
function mata(s) {
    return new Promise((res) => {
        const plazo = setTimeout(res, 4000);
        s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        s.kill();
    });
}

function conecta(nombre, clave) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { yo: '', token: '', cola: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: clave })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yo = m.playerId;
            if (m.type !== 's_world_state') st.cola.push(m);
        });
        ws.on('error', reject);
        const t0 = Date.now();
        const mira = setInterval(() => {
            if (st.yo) { clearInterval(mira); resolve({ ws, st }); }
            else if (Date.now() - t0 > 5000) { clearInterval(mira); reject(new Error('sin s_init')); }
        }, 50);
    });
}

async function pide(c, msg, tipo, ms = 3000) {
    c.st.cola = c.st.cola.filter((m) => m.type !== tipo);
    c.ws.send(JSON.stringify(msg));
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        const m = c.st.cola.find((x) => x.type === tipo);
        if (m) { c.st.cola.splice(c.st.cola.indexOf(m), 1); return m; }
        await espera(30);
    }
    return null;
}

const coloca = (c, tipo, x, y, z, giro = 0) =>
    pide(c, { type: 'c_deco_nave_place', tipo, x, y, z, giro }, 's_deco_nave_result');

(async () => {
    // 1. Cuentas. Las dos vuelan la Freelancer (la nave de todos), con su
    // interior: una sola sala de x 0,2 a 21 y techo a 3,2 (bodegas.json).
    let s = arranca({ NAVES_DECO_TODO: '1' }); await listo(PUERTO);
    let a = await conecta('Decoranave', 'BancoNave123');
    let b = await conecta('Visitante', 'BancoNave123');
    a.ws.close(); b.ws.close();
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    pj.jugadores[a.st.token].shipModel = 'scout';
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

    s = arranca({ NAVES_DECO_TODO: '1' }); await listo(PUERTO);
    a = await conecta('Decoranave', 'BancoNave123');
    b = await conecta('Visitante', 'BancoNave123');

    console.log('--- Sin bajarse no se decora ---');
    let r = await coloca(a, 'nv_bitacora', 5, 0.08, 0);
    comprueba('a bordo, a los mandos: rechazado', r && !r.ok && r.motivo === 'no_estas_a_pie', r && r.motivo);

    a.ws.send(JSON.stringify({ type: 'c_disembark', x: 0, y: 0, z: 0, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0, escala: 1 }));
    await espera(300);

    console.log('--- Colocar ---');
    r = await coloca(a, 'nv_baul_viaje', 12.0, 0.08, 1.0, 0.3);
    comprueba('un baul en la sala comun', r && r.ok, r && r.motivo);
    const baul = r && r.obj;
    r = await coloca(a, 'nv_bitacora', 12.0, 0.08 + 0.42, 1.0, 0.0);
    comprueba('una bitacora ENCIMA del baul (se tocan, no se solapan)', r && r.ok, r && r.motivo);
    const bitacora = r && r.obj;
    r = await coloca(a, 'nv_caja_herramientas', 12.05, 0.08, 1.02);
    comprueba('otra pieza metida dentro del baul: ocupado', r && !r.ok && r.motivo === 'ocupado', r && r.motivo);
    r = await coloca(a, 'nv_extintor', 4.0, 1.2, -1.2, Math.PI);
    comprueba('un extintor en la pared del pasillo', r && r.ok, r && r.motivo);
    r = await coloca(a, 'nv_lampara_colgante', 13.0, 3.2 - 0.8, -1.0);
    comprueba('una lampara colgando del techo de la sala', r && r.ok, r && r.motivo);
    r = await coloca(a, 'nv_lampara_colgante', 13.0, 2.8, 1.5);
    comprueba('...pero atravesando el techo, no', r && !r.ok && r.motivo === 'fuera_de_la_nave', r && r.motivo);
    r = await coloca(a, 'nv_bitacora', -3.0, 0.08, 0.0);
    comprueba('fuera del casco (tras la escotilla): rechazado', r && !r.ok && r.motivo === 'fuera_de_la_nave', r && r.motivo);
    r = await coloca(a, 'nv_bitacora', 22.5, 0.08, 0.0);
    comprueba('pasado el fondo de la sala (x=22,5, el pasillo alto): rechazado', r && !r.ok && r.motivo === 'fuera_de_la_nave', r && r.motivo);
    r = await coloca(a, 'cama', 12.0, 0.08, -2.0);
    comprueba('una pieza de CASA en la nave: rechazada', r && !r.ok && r.motivo === 'no_es_de_nave', r && r.motivo);
    r = await coloca(a, 'nv_bitacora', NaN, 0.08, 0);
    comprueba('posicion rota: rechazada', r && !r.ok, r && r.motivo);

    console.log('--- La nave de otro ---');
    r = await coloca(b, 'nv_bitacora', 12.0, 0.08, -1.0);
    // El explorador tiene interior desde que tiene bodega: lo que frena al
    // visitante, a los mandos del suyo, es no estar a pie (y nunca toca el ajeno).
    comprueba('el visitante, a los mandos de su explorador: rechazado', r && !r.ok && r.motivo === 'no_estas_a_pie', r && r.motivo);
    const lista = await pide(b, { type: 'c_deco_nave_pide', shipId: a.st.yo }, 's_deco_nave');
    comprueba('pero ve lo que hay puesto en la del otro', lista && lista.objetos.length === 4, lista && lista.objetos.length);

    console.log('--- Mover y quitar ---');
    if (baul) {
        r = await pide(a, { type: 'c_deco_nave_move', id: baul.id, x: 14.0, y: 0.08, z: -1.5, giro: 1.0 }, 's_deco_nave_result');
        comprueba('mover el baul', r && r.ok && Math.abs(r.obj.x - 14.0) < 1e-6, r && r.motivo);
    }
    if (bitacora) {
        r = await pide(a, { type: 'c_deco_nave_remove', id: bitacora.id }, 's_deco_nave_result');
        comprueba('quitar la bitacora', r && r.ok, r && r.motivo);
    }
    a.ws.close(); b.ws.close();
    await mata(s);

    console.log('--- Persistencia y la casa ---');
    s = arranca({ NAVES_DECO_TODO: '1' }); await listo(PUERTO);
    a = await conecta('Decoranave', 'BancoNave123');
    const tras = await pide(a, { type: 'c_deco_nave_pide', shipId: a.st.yo }, 's_deco_nave');
    const ids = tras ? tras.objetos.map((o) => o.tipo).sort() : [];
    comprueba('tras reiniciar sigue lo puesto (baul movido, extintor, lampara)',
        ids.join(',') === 'nv_baul_viaje,nv_extintor,nv_lampara_colgante', ids.join(','));
    const baulTras = tras && tras.objetos.find((o) => o.tipo === 'nv_baul_viaje');
    comprueba('...en su sitio nuevo', baulTras && Math.abs(baulTras.x - 14.0) < 1e-6 && Math.abs(baulTras.giro - 1.0) < 1e-3,
        baulTras && JSON.stringify(baulTras));
    // Sin casa en este banco: la regla se mira directamente en decoracion.js.
    const Decoracion = require('../decoracion.js');
    const enCasa = Decoracion.valida({ objetos: [] }, 'nv_bitacora', 0, 0, 0);
    comprueba('una pieza de nave no se puede poner en una casa', !enCasa.ok && enCasa.motivo === 'solo_nave', enCasa.motivo);
    a.ws.close();
    await mata(s);

    console.log('--- Sin el catalogo abierto hace falta tenerla ---');
    s = arranca(); await listo(PUERTO);
    a = await conecta('Decoranave', 'BancoNave123');
    a.ws.send(JSON.stringify({ type: 'c_disembark', x: 0, y: 0, z: 0, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0, escala: 1 }));
    await espera(300);
    r = await coloca(a, 'nv_droide_raton', 12.0, 0.08, 2.0);
    comprueba('sin comprarla: no_tienes_pieza', r && !r.ok && r.motivo === 'no_tienes_pieza', r && r.motivo);
    // El extintor que se quite vuelve al inventario y se puede volver a poner.
    const l2 = await pide(a, { type: 'c_deco_nave_pide', shipId: a.st.yo }, 's_deco_nave');
    const ext = l2 && l2.objetos.find((o) => o.tipo === 'nv_extintor');
    r = ext && await pide(a, { type: 'c_deco_nave_remove', id: ext.id }, 's_deco_nave_result');
    comprueba('quitar el extintor lo devuelve al inventario', r && r.ok && Number(r.inventario.nv_extintor) === 1,
        r && JSON.stringify(r.inventario));
    r = await coloca(a, 'nv_extintor', 4.0, 1.2, 1.2, 0);
    comprueba('y se puede volver a colocar', r && r.ok && !r.inventario.nv_extintor, r && r.motivo);
    a.ws.close();
    await mata(s);

    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})().catch((e) => { console.log('ERROR', e); process.exit(1); });
