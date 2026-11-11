/**
 * EL RITUAL DEL SALTO (RUMBO, MORRO, VELOCIDAD Y PALANCA) EN EL JUEGO REAL
 *
 *     VENTANA=1 FOTOS=<dir> node server/tests/salto_palanca_cliente_real.js
 *
 * Levanta un servidor con datos propios en el 8131 y lanza
 * client/tests/salto_palanca_juego_real.gd con Main.tscn de verdad: el piloto abre
 * el mapa con F4, fija el rumbo a un sistema generado, apunta el morro a la
 * estrella, acelera y tira de la palanca [K]. Sin VENTANA no hay fotos.
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');

const PUERTO = 8131;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_salto_palanca_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const Galaxia = require('../galaxia');
const Receta = require('../receta_planeta');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

// El destino lo busca el generador, no se escribe: un sistema al alcance de
// el inicio con un gigante gaseoso (si el generador cambia, el banco sigue).
function destinoConGas() {
    const j = Galaxia.estrellaDe(MUNDO.INICIO);
    for (const e of Galaxia.estrellasCerca(j.x, j.y, Galaxia.RANGO_SALTO)) {
        if (e.nucleo) continue;
        if (Galaxia.definicion(e.id).entities.some((t) => t.type === 'planet' && Receta.receta(t.receta).planetType === 'gas')) return e.id;
    }
    return '';
}

(async () => {
    const s = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
    await listo(PUERTO);
    const args = ['--path', CLIENTE, '--script', 'tests/salto_palanca_juego_real.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PILOTO: 'PilotoPalanca',
            DESTINO: destinoConGas() }),
        encoding: 'utf8', timeout: 360000,
    });
    const salida = (r.stdout || '') + (r.stderr || '');
    // SALIDA_TODA=1: la de Godot entera, sin filtrar (para ver un cierre que revienta).
    if (process.env.SALIDA_TODA) console.log(salida);
    else console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|SCRIPT ERROR|ERROR/.test(x)).join('\n'));
    s.kill();
    await espera(800);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    if (r.status !== 0) console.log(`  (Godot salio con estado ${r.status}, señal ${r.signal}, error ${r.error ? r.error.code : '-'})`);
    process.exit(r.status === 0 ? 0 : 1);
})();
