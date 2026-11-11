/**
 * EL MAPA GALACTICO Y EL SALTO EN EL JUEGO REAL
 *
 *     VENTANA=1 FOTOS=<dir> node server/tests/galaxia_cliente_real.js
 *
 * Levanta un servidor con datos propios en el 8098 y lanza
 * client/tests/galaxia_juego_real.gd con Main.tscn de verdad: el piloto abre
 * el mapa con F4, elige un sistema generado al alcance (uno con gigante
 * gaseoso) y salta. Sin VENTANA corre sin ventana (sin fotos).
 * GIGANTE=1: al sistema con planeta gigante mas cercano (fotos desde la
 * llegada y desde la orbita, y la llegada fuera de su atmosfera).
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');

const PUERTO = 8098;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_galaxia_real_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const Galaxia = require('../galaxia');
const Receta = require('../receta_planeta');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

// El servidor del banco tiene su carpeta de datos vacia: para el todo sistema
// generado es de la generacion de ahora (en el juego, G-3_-1 es de la 1).
// El destino lo busca el generador, no se escribe: un sistema al alcance de
// el inicio con un gigante gaseoso (si el generador cambia, el banco sigue).
function destinoConGas() {
    const j = Galaxia.estrellaDe(MUNDO.INICIO);
    for (const e of Galaxia.estrellasCerca(j.x, j.y, Galaxia.RANGO_SALTO)) {
        if (e.nucleo) continue;
        if (Galaxia.definicion(e.id, Galaxia.GENERACION).entities.some((t) => t.type === 'planet' && Receta.receta(t.receta).planetType === 'gas')) return e.id;
    }
    return '';
}

// GIGANTE=1: el destino es el sistema con planeta gigante (generacion 2) mas
// cercano al inicio, y el alcance del salto se sube en los datos del banco para
// llegar (ajustes.json de la carpeta temporal; el del juego no se toca).
function destinoGigante() {
    const j = Galaxia.estrellaDe(MUNDO.INICIO);
    let mejor = null;
    for (const e of Galaxia.estrellasCerca(j.x, j.y, Galaxia.RADIO_MAPA - 1)) {
        if (e.nucleo) continue;
        const p = Galaxia.definicion(e.id, Galaxia.GENERACION).entities.find((t) => t.type === 'planet' && t.radius);
        const d = Galaxia.distancia(MUNDO.INICIO, e.id);
        if (p && (!mejor || d < mejor.d)) mejor = { id: e.id, d, radio: p.radius, pid: p.id };
    }
    return mejor;
}
const GIGANTE = process.env.GIGANTE ? destinoGigante() : null;
if (GIGANTE) {
    fs.writeFileSync(path.join(DATOS, 'ajustes.json'), JSON.stringify({ valores: { salto_alcance: Math.ceil(GIGANTE.d) + 1 } }));
    console.log(`  destino ${GIGANTE.id} a ${GIGANTE.d.toFixed(2)} años luz, gigante ${GIGANTE.pid} de ${GIGANTE.radio / 1000} km`);
}

(async () => {
    const s = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS,
            // Aqui no se vuela: sin cono ni velocidad minima para la palanca.
            NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
    await listo(PUERTO);
    const args = ['--path', CLIENTE, '--script', 'tests/galaxia_juego_real.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PILOTO: 'PilotoMapa',
            DESTINO: GIGANTE ? GIGANTE.id : destinoConGas(),
            GIGANTE_ID: GIGANTE ? GIGANTE.pid : '', GIGANTE_RADIO: GIGANTE ? String(GIGANTE.radio) : '',
            GIGANTE_CONCHA: GIGANTE ? String(Galaxia.concha(GIGANTE.radio)) : '' }),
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
