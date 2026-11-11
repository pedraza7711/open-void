/**
 * TODAS LAS PRUEBAS DE UNA VEZ
 *
 *     node server/tests/todas.js            (servidor + cliente sin ventana)
 *     node server/tests/todas.js servidor   (solo las del servidor)
 *     node server/tests/todas.js cliente    (solo las del cliente)
 *
 * Cada banco se lanza en su propio proceso, uno detras de otro (varios
 * levantan servidores en sus propios puertos), con un plazo. Pasa si acaba
 * con codigo 0. Al final, la lista de los que fallaron con sus ultimas
 * lineas. Los bancos que necesitaban un servidor levantado a mano arrancan
 * uno propio si no hay ninguno en el 8080 (ver _servidor.js).
 *
 * Fuera quedan los ayudantes que empiezan por "_" y las herramientas que no son pruebas (matame.js, un atacante
 * para probar la muerte jugando) y los bancos del cliente que necesitan
 * ventana (los de fotos).
 */
const { spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');

const AQUI = __dirname;
const CLIENTE = path.join(AQUI, '..', '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';

const NO_SON_PRUEBAS = new Set(['todas', 'matame', '_servidor', '_companero_estacion', '_companero_lejos']);
// Del cliente: las que miden y dicen OK/MAL sin ventana.
const CLIENTE_SIN_VENTANA = [
    'freelancer_en_juego', 'freelancer_por_fuera', 'freelancer_asiento', 'interior_freelancer',
    'interior_visita_ajena', 'interior_salida_escotilla', 'interior_e2e_caminata',
    'interior_desembarco_en_vuelo', 'desembarco_estacion_lejos', 'tren_posicion', 'sonido',
    'personaje_femenino', 'carga_alinea', 'carga_ajena', 'salto_en_marcha', 'hangar_juego',
    'pie_juego', 'pie_desembarco', 'estacion_generada', 'perfil_planeta', 'chat_cliente',
    'escuadron_cliente', 'intercambio_cliente', 'misiones_cliente', 'sistemas_interior',
    'juntos_en_la_nave', 'interior_visita_viaje', 'metro_red', 'pintura_casco',
];

const que = process.argv[2] || 'todo';
const trabajos = [];
if (que !== 'cliente') {
    for (const f of fs.readdirSync(AQUI).sort()) {
        if (!f.endsWith('.js')) continue;
        const n = f.slice(0, -3);
        // Lo que empieza por "_" son ayudantes que lanzan otros bancos
        // (_servidor, los _companero_*): sin sus argumentos fallan.
        if (NO_SON_PRUEBAS.has(n) || n.startsWith('_')) continue;
        trabajos.push({ nombre: 'servidor/' + n, cmd: process.execPath, args: [path.join(AQUI, f)], plazo: 900 });
    }
}
if (que !== 'servidor') {
    for (const n of CLIENTE_SIN_VENTANA) {
        trabajos.push({ nombre: 'cliente/' + n, cmd: GODOT,
            args: ['--headless', '--path', CLIENTE, '--script', 'tests/' + n + '.gd'], plazo: 600 });
    }
}

const fallos = [];
const t0 = Date.now();
for (const t of trabajos) {
    const ini = Date.now();
    const r = spawnSync(t.cmd, t.args, { encoding: 'utf8', timeout: t.plazo * 1000, cwd: path.join(AQUI, '..'),
        maxBuffer: 64 * 1024 * 1024 });
    const s = ((Date.now() - ini) / 1000).toFixed(0);
    const ok = r.status === 0;
    console.log(`${ok ? 'OK ' : 'MAL'}  ${t.nombre}  (${s} s)${r.error ? '  ' + r.error.code : ''}`);
    if (!ok) {
        const salida = ((r.stdout || '') + (r.stderr || '')).split('\n')
            .filter((x) => /MAL|FALL|Error|ERROR|❌/.test(x) && !/Leaked|RID allocations|resources still/.test(x));
        // Sin ninguna linea reconocible (un proceso que se cae al salir), las
        // ultimas que escribio, para que el fallo no quede mudo.
        const lineas = salida.length ? salida.slice(-6)
            : ((r.stdout || '') + (r.stderr || '')).split('\n').filter((x) => x.trim()).slice(-6)
                .concat([`(codigo de salida ${r.status}${r.signal ? ', señal ' + r.signal : ''})`]);
        fallos.push({ nombre: t.nombre, lineas });
    }
}
console.log('');
console.log(`${trabajos.length - fallos.length}/${trabajos.length} bien, en ${((Date.now() - t0) / 60000).toFixed(1)} min`);
for (const f of fallos) {
    console.log(`\n--- ${f.nombre}`);
    for (const l of f.lineas) console.log('   ' + l.trim());
}
process.exit(fallos.length ? 1 : 0);
