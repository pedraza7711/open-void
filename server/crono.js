/**
 * EL CRONOMETRO DEL SERVIDOR (para el arbitro de rendimiento)
 *
 *     NAVES_CRONO=1 node server.js
 *
 * Apagado (lo normal) no hace nada: `activo` es false y cada llamada sale en
 * la primera linea. Encendido, mide:
 *   - el tick de simulacion entero (juego/bucle.js) y sus tramos (marca());
 *   - cada mensaje de un cliente, por tipo (envuelveMensaje, conexiones.js);
 *   - el retraso del bucle de eventos de Node (lo que tarda en atender algo
 *     que ya tocaba: si sube, el servidor va tarde en TODO);
 *   - memoria, naves y clientes.
 * Cada NAVES_CRONO_MS (2000) escribe una linea "[CRONO] {json}" por la
 * salida estandar y vacia los contadores. La lee tests/arbitro_rendimiento.js.
 * Con un canal IPC (fork/spawn con 'ipc'), el mensaje 'salir' cierra el
 * proceso limpio: asi --cpu-prof llega a escribir su perfil.
 */
const activo = process.env.NAVES_CRONO === '1';

const ahoraMs = () => Number(process.hrtime.bigint()) / 1e6;

let tick = [];             // duracion de cada tick, ms
let tramos = new Map();    // nombre -> {ms, n, max}
let mensajes = new Map();  // tipo -> {ms, n, max}
let _t0 = 0;               // inicio del tick en curso
let _tm = 0;               // ultima marca del tick en curso
let _lag = null;
let _ctx = null;

function suma(mapa, k, ms) {
    let e = mapa.get(k);
    if (!e) { e = { ms: 0, n: 0, max: 0 }; mapa.set(k, e); }
    e.ms += ms; e.n++; if (ms > e.max) e.max = ms;
}

/** Abre un tick. */
function empiezaTick() {
    if (!activo) return;
    _t0 = _tm = ahoraMs();
}

/** Cierra el tramo que va desde la marca anterior con este nombre. */
function marca(nombre) {
    if (!activo || !_t0) return;
    const t = ahoraMs();
    suma(tramos, nombre, t - _tm);
    _tm = t;
}

/** Cierra el tick (lo que quede sin marcar va a 'resto'). */
function acabaTick() {
    if (!activo || !_t0) return;
    marca('resto');
    tick.push(ahoraMs() - _t0);
    _t0 = 0;
}

/** Envuelve el oyente 'message' de un socket para medir cada mensaje por tipo. */
function envuelveMensaje(fn) {
    if (!activo) return fn;
    return function (raw) {
        const t = ahoraMs();
        try {
            return fn.apply(this, arguments);
        } finally {
            const m = /"type"\s*:\s*"([A-Za-z0-9_]+)"/.exec(String(raw).slice(0, 200));
            suma(mensajes, m ? m[1] : '?', ahoraMs() - t);
        }
    };
}

const pct = (a, p) => (a.length ? a[Math.min(a.length - 1, Math.floor(p * (a.length - 1) + 0.5))] : 0);
const r2 = (v) => Math.round(v * 100) / 100;
const lista = (mapa) => [...mapa.entries()].map(([k, e]) => ({ k, ms: r2(e.ms), n: e.n, max: r2(e.max) }))
    .sort((a, b) => b.ms - a.ms);

function vuelca() {
    const t = tick.slice().sort((a, b) => a - b);
    const mem = process.memoryUsage();
    const fila = {
        t: Date.now(),
        ticks: t.length,
        tick: { media: r2(t.reduce((s, v) => s + v, 0) / Math.max(1, t.length)), p50: r2(pct(t, 0.5)),
            p95: r2(pct(t, 0.95)), max: r2(t.length ? t[t.length - 1] : 0) },
        lag: _lag ? { p50: r2(_lag.percentile(50) / 1e6), p99: r2(_lag.percentile(99) / 1e6), max: r2(_lag.max / 1e6) } : null,
        tramos: lista(tramos),
        mensajes: lista(mensajes),
        heapMB: r2(mem.heapUsed / 1048576),
        rssMB: r2(mem.rss / 1048576),
        naves: _ctx && _ctx.ships ? _ctx.ships.size : 0,
        clientes: _ctx && _ctx.wss ? _ctx.wss.clients.size : 0,
        cpu: process.cpuUsage(),
    };
    tick = []; tramos = new Map(); mensajes = new Map();
    if (_lag) _lag.reset();
    process.stdout.write('[CRONO] ' + JSON.stringify(fila) + '\n');
}

/** Arranca el volcado periodico; `ctx` da ships y wss para contarlos. */
function arranca(ctx) {
    if (!activo) return;
    _ctx = ctx;
    const { monitorEventLoopDelay } = require('perf_hooks');
    _lag = monitorEventLoopDelay({ resolution: 5 });
    _lag.enable();
    setInterval(vuelca, Number(process.env.NAVES_CRONO_MS) || 2000).unref();
    // 'gc' (con --expose-gc) recoge la basura antes de mirar si hay fugas.
    if (process.send) process.on('message', (m) => {
        if (m === 'salir') process.exit(0);
        if (m === 'gc' && global.gc) global.gc();
    });
}

module.exports = { activo, empiezaTick, marca, acabaTick, envuelveMensaje, arranca };
