/**
 * LOS AJUSTES DEL MANDO LLEGAN AL JUEGO EN VIVO, CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/ajustes_en_juego.js
 *
 * El mando de eventos escribe data/ajustes.json (numeros sueltos) y data/tablas.json (tablas);
 * el servidor los vigila. Aqui se hace lo mismo que el mando, con un piloto conectado:
 *   - al entrar, s_init trae todos los ajustes con su valor de fabrica;
 *   - al cambiar uno en ajustes.json, llega s_ajustes con el valor nuevo, sin reiniciar;
 *   - al cambiar el perfil de vuelo en tablas.json, llega s_ifcs_perfil con el numero nuevo;
 *   - y al quitar los cambios, todo vuelve a fabrica.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8121;
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_ajustes_'));
process.env.NAVES_DATA = DATOS;
const Ajustes = require('../ajustes.js');
const Ifcs = require('../ifcs.js');

const espera = (ms) => new Promise((r) => setTimeout(r, ms));
let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(100);
    }
    return cond();
}
const escribe = (nombre, datos) => fs.writeFileSync(path.join(DATOS, nombre), JSON.stringify(datos, null, 2));

const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
});

(async () => {
    let init = null;
    let ultimosAjustes = null;
    let ultimoPerfil = null;
    let ws = null;
    const conecta = await hasta(() => {
        if (!ws || ws.readyState > 1) {
            ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
            ws.on('error', () => {});
            ws.on('message', (bruto) => {
                const m = JSON.parse(bruto.toString());
                if (m.type === 's_init') init = m;
                if (m.type === 's_ajustes') ultimosAjustes = m.valores;
                if (m.type === 's_ifcs_perfil') ultimoPerfil = m.perfil;
            });
        }
        return !!init;
    }, 30000);
    comprueba('conecta y llega s_init', conecta);
    if (!conecta) return fin();

    console.log('--- Al entrar ---');
    const a = init.ajustes || {};
    comprueba('s_init trae todos los ajustes', Object.keys(a).length === Ajustes.CATALOGO.length,
        Object.keys(a).length + ' de ' + Ajustes.CATALOGO.length);
    comprueba('  con su valor de fabrica', a.radio_estatica === 0.5 && a.torre_realce_db === 3.5);

    console.log('--- Un numero suelto ---');
    escribe('ajustes.json', { valores: { torre_realce_db: 6, pie_caminar: 5.5 } });
    const llega = await hasta(() => ultimosAjustes && ultimosAjustes.torre_realce_db === 6, 8000);
    comprueba('al cambiarlo, llega s_ajustes con el valor nuevo', llega, JSON.stringify(ultimosAjustes && {
        torre_realce_db: ultimosAjustes.torre_realce_db, pie_caminar: ultimosAjustes.pie_caminar }));
    comprueba('  y el resto sigue de fabrica', !!ultimosAjustes && ultimosAjustes.radio_estatica === 0.5);
    escribe('ajustes.json', { valores: { torre_realce_db: 'mucho', inventado: 3 } });
    const limpia = await hasta(() => ultimosAjustes && ultimosAjustes.torre_realce_db === 3.5, 8000);
    comprueba('un valor que no vale se ignora (vuelve a fabrica)', limpia && !('inventado' in ultimosAjustes));

    console.log('--- Una tabla ---');
    const scm = Ifcs.PERFIL_BASE.vmax.scm;
    escribe('tablas.json', { perfil_vuelo: { 'vmax/scm': 222 } });
    const perfil = await hasta(() => ultimoPerfil && ultimoPerfil.vmax && ultimoPerfil.vmax.scm === 222, 8000);
    comprueba('al cambiar el perfil de vuelo, llega s_ifcs_perfil con el numero nuevo', perfil,
        ultimoPerfil ? 'vmax.scm = ' + ultimoPerfil.vmax.scm : '');
    fs.unlinkSync(path.join(DATOS, 'tablas.json'));
    const vuelve = await hasta(() => ultimoPerfil && ultimoPerfil.vmax.scm === scm, 8000);
    comprueba('al quitar el cambio, vuelve al de fabrica', vuelve, ultimoPerfil ? 'vmax.scm = ' + ultimoPerfil.vmax.scm : '');

    fin();

    function fin() {
        try { ws.close(); } catch (e) { /* */ }
        const plazo = setTimeout(acaba, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(acaba, 200); });
        servidor.kill();
    }
    function acaba() {
        try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* */ }
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(fallos === 0 ? 0 : 1);
    }
})();
