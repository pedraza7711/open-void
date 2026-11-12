/**
 * SIEMPRE HAY UNA ESTACION ABANDONADA, CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/derelicto_fijo_en_juego.js
 *
 * El sorteo normal casi nunca saca una (una cada trece horas), asi que el
 * servidor repone una fija (server.js, reponeDerelicto). Aqui, con los
 * plazos acortados: sin ninguna, aparece la primera y su estacion esta en
 * el mundo; si caduca, llega otra distinta; y con NAVES_DERELICTO_FIJO=0,
 * ninguna.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const Eventos = require('../eventos.js');

const PUERTO = 8105;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const arranca = (datos, extra) => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: datos,
        NAVES_DERELICTO_PRIMERO_MS: '3000', NAVES_DERELICTO_REPOSICION_MS: '3000' }, extra || {}),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});
function derelictos(datos) {
    try {
        const d = JSON.parse(fs.readFileSync(path.join(datos, 'eventos.json'), 'utf8'));
        return d.eventos.filter((ev) => ev.tipo === 'derelicto');
    } catch (e) {
        return [];
    }
}
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(250);
    }
    return cond();
}

(async () => {
    // 1. Un mundo sin ninguna: llega la primera.
    const d1 = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_der_'));
    let s = arranca(d1);
    const llega = await hasta(() => derelictos(d1).length > 0, 20000);
    const ev = derelictos(d1)[0];
    comprueba('sin ninguna, aparece una estacion abandonada', llega,
        ev ? ev.id + ' en ' + ev.sistema + ', nivel ' + ev.nivel : '');
    comprueba('  en orbita de un planeta, con su semilla y su nivel', !!ev && ev.semilla > 0 && ev.nivel >= 1 && ev.nivel <= 3
        && Math.hypot(ev.x, ev.y, ev.z) > 0);
    await espera(6000);
    comprueba('  y no se repone mientras sigue en curso', derelictos(d1).length === 1, derelictos(d1).length + ' en el archivo');
    await mata(s);

    // 2. Una que esta a punto de caducar: cuando caduca, llega otra.
    const d2 = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_der_'));
    const ahora = Date.now();
    const r = Eventos.valida({ id: 'ev_vieja', tipo: 'derelicto', sistema: MUNDO.INICIO, recurso: 'Feldespato',
        x: 20000, y: 0, z: 0, nivel: 1, semilla: 5, impacto: 0,
        inicio: ahora - Eventos.DERELICTO_EFECTO_MS + 5000,
        duracionEfectoMs: Eventos.DERELICTO_EFECTO_MS, duracionRecuperacionMs: 0, texto: 'x', anunciado: true }, ahora);
    fs.writeFileSync(path.join(d2, 'eventos.json'), JSON.stringify({ version: 1, eventos: [r.evento] }));
    s = arranca(d2);
    await listo(PUERTO);
    comprueba('con una en curso, no se crea otra', derelictos(d2).every((e) => e.id === 'ev_vieja'));
    const otra = await hasta(() => derelictos(d2).some((e) => e.id !== 'ev_vieja'), 25000);
    const nueva = derelictos(d2).find((e) => e.id !== 'ev_vieja');
    comprueba('cuando caduca, llega otra', otra, nueva ? nueva.id + ' en ' + nueva.sistema : '');
    await mata(s);

    // 3. Apagado: ninguna.
    const d3 = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_der_'));
    s = arranca(d3, { NAVES_DERELICTO_FIJO: '0' });
    await listo(PUERTO);
    comprueba('con NAVES_DERELICTO_FIJO=0 no se repone', derelictos(d3).length === 0);
    await mata(s);

    for (const d of [d1, d2, d3]) {
        try { fs.rmSync(d, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
