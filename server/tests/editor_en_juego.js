/**
 * EL EDITOR DE MAPA, CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/editor_en_juego.js
 *
 * editor_mapa.js se prueba solo (tests/editor_mapa.js). Aqui, dos pilotos a la vez: una admin
 * (NAVES_ADMINS) y otro que no. El login dice quien es admin; el que no lo es no puede editar; lo que
 * hace la admin le llega al otro al momento y lo ve al pedir su marco; deshacer tambien se difunde;
 * los puntos de guardado se listan; y todo sobrevive a un reinicio.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8107;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_editor_juego_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_ADMINS: 'Arquitecta',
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
        const p = { ws, ultimo: {}, cambios: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoEditor1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            p.ultimo[m.type] = m;
            if (m.type === 's_editor_cambio') p.cambios.push(m);
        });
        const listo = setInterval(() => { if (p.ultimo.s_editor_disenos) { clearInterval(listo); resolve(p); } }, 100);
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
// La ciudad del planeta del sistema de inicio (_mundo.js).
const CIUDAD = require('./_mundo').PRINCIPAL.id + '_city_0';
const MARCO = { tipo: 'ciudad', ref: CIUDAD };
async function pideMarco(p) {
    p.ultimo.s_editor_marco = null;
    manda(p, { type: 'c_editor_pide', marco: MARCO });
    await hasta(() => p.ultimo.s_editor_marco, 3000);
    return p.ultimo.s_editor_marco || { objetos: [], fijas: {} };
}

(async () => {
    let s = arranca(); await listo(PUERTO);
    let A = await piloto('Arquitecta');
    let B = await piloto('Mirona');
    comprueba('el login dice quien es admin', A.ultimo.s_auth_success.admin === true && B.ultimo.s_auth_success.admin === false);
    comprueba('  y a todos les llega la biblioteca de diseños', !!A.ultimo.s_editor_disenos && !!B.ultimo.s_editor_disenos);

    const obj = { fuente: { tipo: 'deco', ref: 'caja' }, marco: MARCO, pos: [10, 0, -4], escala: [1, 2, 1],
        colores: { 'Caja#0': { color: [0.1, 0.8, 0.2] } } };
    manda(B, { type: 'c_editor_op', op: 'crea', obj });
    await hasta(() => B.ultimo.s_editor_result, 3000);
    comprueba('el que no es admin no puede editar', B.ultimo.s_editor_result && B.ultimo.s_editor_result.motivo === 'no_eres_admin');

    manda(A, { type: 'c_editor_op', op: 'crea', obj });
    await hasta(() => A.ultimo.s_editor_result, 3000);
    const id = A.ultimo.s_editor_result.id;
    comprueba('la admin coloca un objeto', A.ultimo.s_editor_result.ok && id, JSON.stringify(A.ultimo.s_editor_result));
    await hasta(() => B.cambios.length > 0, 3000);
    const c = B.cambios[0];
    comprueba('  y al otro le llega al momento', c && c.cambios && c.cambios[0].clave === id && c.cambios[0].valor.escala[1] === 2);
    let m = await pideMarco(B);
    comprueba('  y lo ve al pedir su ciudad', m.objetos.some((o) => o.id === id && o.colores['Caja#0'].color[1] === 0.8));

    manda(A, { type: 'c_editor_op', op: 'fija', clave: 'ciudad:' + CIUDAD + '/Edificio_3', valor: { oculto: true } });
    await hasta(() => B.cambios.length > 1, 3000);
    m = await pideMarco(B);
    comprueba('oculta una pieza fija de la ciudad', m.fijas['ciudad:' + CIUDAD + '/Edificio_3'] && m.fijas['ciudad:' + CIUDAD + '/Edificio_3'].oculto);

    manda(A, { type: 'c_editor_deshacer' });
    await hasta(() => B.cambios.length > 2, 3000);
    m = await pideMarco(B);
    comprueba('deshacer tambien le llega al otro', !m.fijas['ciudad:' + CIUDAD + '/Edificio_3']);

    A.ultimo.s_editor_puntos = null;
    manda(A, { type: 'c_editor_punto_crea', nombre: 'Primera prueba' });
    await hasta(() => A.ultimo.s_editor_puntos, 3000);
    comprueba('crea un punto de guardado y lo lista', A.ultimo.s_editor_puntos && A.ultimo.s_editor_puntos.puntos.some((p) => p.nombre === 'Primera prueba'));
    const punto = A.ultimo.s_editor_puntos.puntos[0].id;

    manda(A, { type: 'c_editor_op', op: 'borra', id });
    await hasta(() => B.cambios.length > 3, 3000);
    manda(A, { type: 'c_editor_punto_restaura', id: punto });
    await hasta(() => B.cambios.some((x) => x.recarga), 3000);
    comprueba('restaurar un punto avisa a todos de que recarguen', B.cambios.some((x) => x.recarga));
    m = await pideMarco(B);
    comprueba('  y el objeto vuelve', m.objetos.some((o) => o.id === id));

    // El rol en caliente: la app del mando edita admins.json con el juego en marcha.
    B.ultimo.s_editor_admin = null;
    manda(B, { type: 'c_editor_soy_admin' });
    await hasta(() => B.ultimo.s_editor_admin, 3000);
    comprueba('F10 pregunta: Mirona todavia no es admin', B.ultimo.s_editor_admin && B.ultimo.s_editor_admin.admin === false);
    fs.writeFileSync(path.join(DATOS, 'admins.json'), JSON.stringify({ pilotos: ['Mirona'] }));
    await espera(1200);
    B.ultimo.s_editor_admin = null;
    manda(B, { type: 'c_editor_soy_admin' });
    await hasta(() => B.ultimo.s_editor_admin, 3000);
    comprueba('  al añadirla a admins.json lo es, sin reiniciar ni volver a entrar', B.ultimo.s_editor_admin && B.ultimo.s_editor_admin.admin === true);
    B.ultimo.s_editor_result = null;
    manda(B, { type: 'c_editor_op', op: 'crea', obj });
    await hasta(() => B.ultimo.s_editor_result, 3000);
    comprueba('  y ya puede editar', B.ultimo.s_editor_result && B.ultimo.s_editor_result.ok);
    fs.writeFileSync(path.join(DATOS, 'admins.json'), JSON.stringify({ pilotos: [] }));
    await espera(1200);
    B.ultimo.s_editor_result = null;
    manda(B, { type: 'c_editor_op', op: 'borra', id: 'm1' });
    await hasta(() => B.ultimo.s_editor_result, 3000);
    comprueba('al quitarla, deja de poder', B.ultimo.s_editor_result && B.ultimo.s_editor_result.motivo === 'no_eres_admin');

    // Reinicio.
    A.ws.close(); B.ws.close();
    await espera(600);
    await mata(s);
    s = arranca(); await listo(PUERTO);
    B = await piloto('Mirona');
    m = await pideMarco(B);
    comprueba('tras reiniciar sigue en su sitio', m.objetos.some((o) => o.id === id && o.pos[0] === 10));
    comprueba('  y el historial esta en disco', fs.existsSync(path.join(DATOS, 'editor', 'historial.jsonl')));

    B.ws.close();
    await espera(600);
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
