'use strict';

// ============================================================
//  EL ARBITRO DEL RENDIMIENTO DEL SERVIDOR
//
//      node server/tests/arbitro_rendimiento.js            (30 pilotos)
//      node server/tests/arbitro_rendimiento.js --rapido   (12 pilotos, fases cortas)
//      BOTS=60 node server/tests/arbitro_rendimiento.js    (los que quieras)
//      PERFIL=1 ...   ademas, las funciones que mas CPU se comen (--cpu-prof)
//
//  Un banco ADVERSARIAL: en vez de medir el servidor tranquilo, le echa
//  encima lo que haria una noche mala de un MMO y busca lo que un jugador
//  notaria como "el servidor va a tirones" o "me teletransporta":
//
//    REPOSO      sin nadie, el tick de simulacion apenas cuesta.
//    MULTITUD    N pilotos de verdad (WebSocket, c_auth, c_flight_input a
//                20 por segundo como el cliente) volando bajo y juntos sobre
//                la ciudad del planeta de inicio, donde mas caro es todo: el
//                relieve, la atmosfera y verse unos a otros. El tick tiene
//                presupuesto de sobra, el bucle de eventos no se atasca, el
//                latido vuelve rapido y cada vecino que maniobra cuesta poco
//                caudal (los bots piden el estado por diferencias, como el
//                cliente). Y quietos en el espacio, casi no viaja nada.
//    ESCALA      el coste por piloto no crece con el numero de pilotos:
//                la mitad de pilotos cuesta la mitad, no la cuarta parte
//                (eso es un bucle cuadratico).
//    PETICIONES  los mismos pilotos aporrean los paneles que mas trabajo
//                piden (mapa de la galaxia, contratos, inventario...): cada
//                mensaje se atiende en poco y el tick no lo nota.
//    SALTOS      varios pilotos saltan a la vez a sistemas sin visitar
//                (generarlos es lo mas pesado que hace el servidor; ahora en
//                otros hilos, generador_sistemas.js): los saltos llegan y el
//                bucle no se para de golpe mientras tanto.
//    ENTRA/SALE  tandas de pilotos que entran y se van: la memoria y la
//                lista de naves vuelven a donde estaban (sin fugas).
//
//  El servidor es uno propio (datos en una carpeta temporal, puerto libre)
//  con NAVES_CRONO=1 (server/crono.js), que mide el tick, sus tramos y cada
//  mensaje por tipo. Cada prueba dice OK o MAL con su numero (las de tiempo
//  tienen un limite, MAL, y una meta, META sin fallar); al final un
//  veredicto, los tramos del tick que mas pesan y (PERFIL=1) las funciones
//  con mas tiempo propio, de donde las llaman y sus lineas mas calientes
//  (ojo: el perfil incluye el arranque, que genera el sistema de inicio).
//  El del cliente (la CPU del juego con 30 naves alrededor) es
//  tests/arbitro_rendimiento_cliente.js.
//  Sale con 1 si hay algun MAL.
//
//  Los umbrales llevan margen: la nube gratuita (servidor-nube) es 2-3 veces
//  mas lenta que este PC, y el tick tiene 100 ms (10 por segundo).
// ============================================================

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const net = require('net');
const WebSocket = require('ws');
const M = require('./_mundo');
const Galaxia = require('../galaxia');

const RAPIDO = process.argv.includes('--rapido');
const N = Number(process.env.BOTS) || (RAPIDO ? 12 : 30);
const FASE_S = RAPIDO ? 8 : 15;
const PERFIL = process.env.PERFIL === '1';

// Los umbrales (ms salvo donde se dice).
const U = {
    reposoP95: 5,          // tick sin nadie (un 5 % del presupuesto)
    tickP95: 25,           // tick con la multitud: un cuarto del presupuesto
    tickMax: 80,           // y ningun tick se come casi todo el presupuesto
    lagP99: 30,            // retraso del bucle de eventos de Node
    latidoP95: 60,         // ida y vuelta del latido en local
    kbPorVecino: 6,        // KB/s que cuesta cada vecino que maniobra a la vista (30 juntos: <180 KB/s)
    quietosFraccion: 0.1,  // quietos en el espacio: menos del 10 % de lo que cuesta la multitud maniobrando
    escala: 2.6,           // coste por tick con N / con N/2 (lineal = 2, cuadratico = 4)
    msgMedia: 2,           // ms de media por mensaje de cualquier tipo
    msgMax: 25,            // y el peor
    saltoLagMax: 250,      // el peor parón del bucle mientras se generan sistemas
    fugaMB: 12,            // memoria que puede quedar tras las tandas de entrar y salir
};

let fallos = 0, metas = 0;
function comprueba(grupo, nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  [' + grupo + '] ' + nombre + (detalle ? '   ' + detalle : ''));
}
/**
 * Un LIMITE (pasarlo es MAL: algo se ha estropeado) y una META (lo que se
 * quiere; no llegar sale META, el aviso de lo pendiente, sin fallar). Las
 * metas son las de este PC; el ruido de otros programas las mueve un poco.
 */
function compruebaMeta(grupo, nombre, v, limite, meta, detalle) {
    if (v > limite) return comprueba(grupo, nombre, false, `${detalle} (limite ${limite})`);
    if (v > meta) { metas++; console.log(`  META [${grupo}] ${nombre}   ${detalle} (meta ${meta}, limite ${limite})`); return; }
    comprueba(grupo, nombre, true, `${detalle} (meta ${meta})`);
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(cond, ms) {
    const t0 = Date.now();
    while (!cond() && Date.now() - t0 < ms) await espera(50);
    return cond();
}
const pct = (l, p) => { const a = l.slice().sort((x, y) => x - y); return a.length ? a[Math.min(a.length - 1, Math.floor(p * (a.length - 1) + 0.5))] : 0; };
const f1 = (v) => (Math.round(v * 10) / 10).toFixed(1);

function puertoLibre() {
    return new Promise((res, rej) => {
        const srv = net.createServer();
        srv.listen(0, '127.0.0.1', () => { const p = srv.address().port; srv.close(() => res(p)); });
        srv.on('error', rej);
    });
}

// ------------------------------------------------------------
//  El servidor, con el cronometro encendido
// ------------------------------------------------------------
const filas = [];               // las lineas [CRONO] tal cual llegan
let hijo = null;
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_arbitro_rend_'));
const PERFILES = path.join(DATOS, '_perfil');

async function arrancaServidor(puerto) {
    const args = ['--expose-gc'];
    if (PERFIL) args.push('--cpu-prof', '--cpu-prof-dir=' + PERFILES);
    hijo = spawn(process.execPath, [...args, path.join(__dirname, '..', 'server.js')], {
        cwd: path.join(__dirname, '..'),
        env: Object.assign({}, process.env, {
            PORT: String(puerto), NAVES_DATA: DATOS, NAVES_CRONO: '1', NAVES_CRONO_MS: '1000',
            NAVES_TEST_CAJAS: '1', NAVES_SALTO_ALINEA: '180',
            // Sin pedir velocidad hacia la estrella (una nave parada deriva milimetros hacia atras).
            NAVES_SALTO_VEL_MIN: '-100000',
        }),
        stdio: ['ignore', 'pipe', 'pipe', 'ipc'],
    });
    let resto = '';
    hijo.stdout.on('data', (b) => {
        resto += b.toString();
        let i;
        while ((i = resto.indexOf('\n')) >= 0) {
            const l = resto.slice(0, i); resto = resto.slice(i + 1);
            if (l.startsWith('[CRONO] ')) { try { filas.push(JSON.parse(l.slice(8))); } catch (e) { /* linea rota */ } }
        }
    });
    hijo.stderr.on('data', () => {});
    process.on('exit', () => { try { hijo.kill(); } catch (e) { /* ya */ } });
    await M.listo(puerto);
}

/** Las filas del cronometro entre dos instantes, juntas. */
function resumen(t0, t1) {
    const fs_ = filas.filter((f) => f.t > t0 && f.t <= t1 + 50);
    const ticks = [], maxs = [], lagP99 = [], lagMax = [];
    const tramos = new Map(), mensajes = new Map();
    for (const f of fs_) {
        for (let k = 0; k < f.ticks; k++) ticks.push(f.tick.media);
        maxs.push(f.tick.max, f.tick.p95);
        if (f.lag) { lagP99.push(f.lag.p99); lagMax.push(f.lag.max); }
        for (const e of f.tramos) { const a = tramos.get(e.k) || { ms: 0, n: 0, max: 0 }; a.ms += e.ms; a.n += e.n; a.max = Math.max(a.max, e.max); tramos.set(e.k, a); }
        for (const e of f.mensajes) { const a = mensajes.get(e.k) || { ms: 0, n: 0, max: 0 }; a.ms += e.ms; a.n += e.n; a.max = Math.max(a.max, e.max); mensajes.set(e.k, a); }
    }
    const nTicks = fs_.reduce((s, f) => s + f.ticks, 0);
    return {
        filas: fs_,
        nTicks,
        media: ticks.length ? ticks.reduce((s, v) => s + v, 0) / ticks.length : 0,
        p95: fs_.length ? Math.max(...fs_.map((f) => f.tick.p95)) : 0,
        max: maxs.length ? Math.max(...maxs) : 0,
        lagP99: lagP99.length ? Math.max(...lagP99) : 0,
        lagMax: lagMax.length ? Math.max(...lagMax) : 0,
        tramos: [...tramos.entries()].map(([k, e]) => ({ k, porTick: e.ms / Math.max(1, nTicks), max: e.max })).sort((a, b) => b.porTick - a.porTick),
        mensajes: [...mensajes.entries()].map(([k, e]) => ({ k, media: e.ms / e.n, n: e.n, max: e.max })).sort((a, b) => b.max - a.max),
        heap: fs_.length ? fs_[fs_.length - 1].heapMB : 0,
        naves: fs_.length ? fs_[fs_.length - 1].naves : 0,
    };
}

// ------------------------------------------------------------
//  Los pilotos
// ------------------------------------------------------------
class Piloto {
    constructor(url, nombre) {
        this.url = url; this.nombre = nombre;
        this.id = null; this.yo = null; this.sistema = null;
        this.bytes = 0; this.rtt = []; this.tVuelo = null; this.seq = 0;
    }
    abre() {
        return new Promise((res, rej) => {
            this.ws = new WebSocket(this.url);
            this.ws.on('open', res);
            this.ws.on('error', rej);
            this.ws.on('message', (raw) => {
                this.bytes += raw.length;
                // Solo se parsea lo que hace falta: parsear 10 world_state por
                // segundo por piloto en este mismo proceso falsearia la medida.
                const cab = raw.toString('utf8', 0, Math.min(raw.length, 60));
                if (cab.includes('"s_world_state"')) {
                    if (!this.yo) this._buscaYo(raw);
                    return;
                }
                if (cab.includes('"s_world_delta"')) return;
                let m; try { m = JSON.parse(raw); } catch (e) { return; }
                if (m.type === 's_init') this.id = m.playerId;
                else if (m.type === 's_latido') this.rtt.push(Date.now() - m.t);
                else if (m.type === 's_system_changed') this.sistema = m.systemId;
                else if (m.type === 's_salto') {
                    this.estadoSalto = m.estado + (m.motivo ? ' (' + m.motivo + (m.vel !== undefined ? ' ' + m.vel + ' m/s' : '') + ')' : '');
                    if (m.estado === 'listo') this.envia({ type: 'c_salto_palanca' });
                }
            });
        });
    }
    _buscaYo(raw) {
        if (!this.id) return;
        const m = JSON.parse(raw);
        this.yo = m.ships.find((s) => s.id === this.id) || null;
        if (this.yo && !this.sistema) this.sistema = m.systemId;
    }
    envia(o) { if (this.ws && this.ws.readyState === 1) this.ws.send(JSON.stringify(o)); }
    async entra() {
        await this.abre();
        this.envia({ type: 'c_auth', name: this.nombre, password: 'ArbitroRend123', delta: 1 });
        return hasta(() => this.yo, 20000);
    }
    vuela(on) {
        clearInterval(this.tVuelo);
        // Al soltar, los mandos a cero como hace el cliente (un c_flight_input
        // con todo a 0; el IFCS sigue con el ultimo mando que le llego).
        if (!on) {
            this.envia({ type: 'c_flight_input', seq: this.seq++, yaw: 0, pitch: 0, roll: 0, throttle: 0, lift: 0, strafe: 0, boost: false, brake: false });
            return;
        }
        // Como la mano de un piloto: mandos que cambian poco a poco, 20 por segundo.
        let pal = { yaw: 0, pitch: 0, roll: 0, throttle: 0.6 };
        this.tVuelo = setInterval(() => {
            for (const k of ['yaw', 'pitch', 'roll']) pal[k] = Math.max(-1, Math.min(1, pal[k] + (Math.random() - 0.5) * 0.3)) * 0.97;
            pal.throttle = Math.max(0.2, Math.min(1, pal.throttle + (Math.random() - 0.5) * 0.1));
            this.envia({ type: 'c_flight_input', seq: this.seq++, yaw: pal.yaw, pitch: pal.pitch * 0.3, roll: pal.roll, throttle: pal.throttle,
                lift: 0, strafe: 0, boost: false, brake: false });
        }, 50);
    }
    cierra() { this.vuela(false); try { this.ws.close(); } catch (e) { /* ya */ } }
}

async function entranVarios(url, n, prefijo) {
    const ps = [];
    for (let i = 0; i < n; i++) ps.push(new Piloto(url, prefijo + i));
    // De cinco en cinco, como una oleada de gente entrando, no todos en el mismo milisegundo.
    for (let i = 0; i < ps.length; i += 5) await Promise.all(ps.slice(i, i + 5).map((p) => p.entra()));
    return ps;
}

/** Deja a los pilotos volando bajo y juntos sobre la ciudad del planeta de inicio. */
function juntaSobreLaCiudad(ps) {
    const p = M.PRINCIPAL;
    const c = M.ciudad(p);
    const base = c ? [c.nx, c.ny, c.nz] : [0, 1, 0];
    ps.forEach((pi, i) => {
        // Hasta ~2 km alrededor de la ciudad, entre 40 y 400 m sobre el suelo.
        const a = (i * 2.399) % (Math.PI * 2), r = (0.004 + 0.02 * ((i * 0.618) % 1));
        const t = Math.abs(base[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
        const u = [base[1] * t[2] - base[2] * t[1], base[2] * t[0] - base[0] * t[2], base[0] * t[1] - base[1] * t[0]];
        const v = [base[1] * u[2] - base[2] * u[1], base[2] * u[0] - base[0] * u[2], base[0] * u[1] - base[1] * u[0]];
        const d = [0, 1, 2].map((k) => base[k] + (u[k] * Math.cos(a) + v[k] * Math.sin(a)) * r);
        const pos = M.pose(p, d, 40 + (i * 37) % 360);
        pi.envia({ type: 'c_prueba_tp', x: pos.x, y: pos.y, z: pos.z });
    });
}

/** La memoria tras recoger la basura: la primera fila del cronometro que llega despues. */
async function heapTrasGc() {
    hijo.send('gc');
    const t = Date.now();
    await hasta(() => filas.some((f) => f.t > t + 200), 4000);
    const f = filas.find((x) => x.t > t + 200);
    return f ? { heap: f.heapMB, naves: f.naves } : { heap: 0, naves: 0 };
}

async function fase(nombre, seg, cuerpo) {
    const t0 = Date.now();
    const parar = cuerpo ? await cuerpo() : null;
    await espera(seg * 1000);
    if (parar) parar();
    const t1 = Date.now();
    await espera(1100);   // la ultima fila del cronometro
    const r = resumen(t0 + 1000, t1);   // sin el primer segundo de arranque
    console.log(`   · ${nombre}: tick media ${f1(r.media)} ms, p95 ${f1(r.p95)}, peor ${f1(r.max)} | bucle p99 ${f1(r.lagP99)} peor ${f1(r.lagMax)} | heap ${f1(r.heap)} MB, ${r.naves} entidades`);
    return r;
}

function latidos(ps) {
    for (const p of ps) p.rtt = [];
    const t = setInterval(() => { for (const p of ps) p.envia({ type: 'c_latido', t: Date.now() }); }, 500);
    return () => clearInterval(t);
}

function verTramos(r, cuantos = 8) {
    for (const t of r.tramos.slice(0, cuantos)) console.log(`        ${t.k.padEnd(18)} ${f1(t.porTick).padStart(6)} ms/tick   peor ${f1(t.max)}`);
}

// ------------------------------------------------------------
async function main() {
    const puerto = await puertoLibre();
    const url = 'ws://127.0.0.1:' + puerto;
    console.log(`(servidor propio en ${puerto}, datos en ${DATOS}; ${N} pilotos)`);
    await arrancaServidor(puerto);
    await espera(2000);

    console.log('\n== Reposo ==');
    const r0 = await fase('sin nadie', RAPIDO ? 4 : 6);
    compruebaMeta('reposo', 'sin pilotos el tick apenas cuesta', r0.p95, U.reposoP95 * 2, U.reposoP95, `p95 ${f1(r0.p95)} ms`);
    verTramos(r0, 4);
    const heap0 = (await heapTrasGc()).heap;

    // ---------------------------------------------------- multitud y escala
    console.log('\n== Multitud ==');
    const mitad = await entranVarios(url, Math.floor(N / 2), 'ArbRendA');
    juntaSobreLaCiudad(mitad);
    await espera(1500);
    const rMitad = await fase(`${mitad.length} pilotos volando`, FASE_S, () => { mitad.forEach((p) => p.vuela(true)); return latidos(mitad); });
    const otros = await entranVarios(url, N - mitad.length, 'ArbRendB');
    const todos = mitad.concat(otros);
    juntaSobreLaCiudad(todos);
    await espera(1500);
    for (const p of todos) p.bytes = 0;
    const tB = Date.now();
    const rTodos = await fase(`${N} pilotos volando`, FASE_S, () => { otros.forEach((p) => p.vuela(true)); return latidos(todos); });
    const segB = (Date.now() - tB) / 1000;
    const rtt = todos.flatMap((p) => p.rtt);
    const kb = todos.map((p) => p.bytes / 1024 / segB);
    compruebaMeta('multitud', `con ${N} pilotos el tick va sobrado`, rTodos.p95, U.tickP95 * 2, U.tickP95, `p95 ${f1(rTodos.p95)} ms`);
    comprueba('multitud', 'ningun tick se come el presupuesto', rTodos.max <= U.tickMax, `peor ${f1(rTodos.max)} ms (max ${U.tickMax})`);
    compruebaMeta('multitud', 'el bucle de eventos no se atasca', rTodos.lagP99, U.lagP99 * 2, U.lagP99, `p99 ${f1(rTodos.lagP99)} ms`);
    comprueba('multitud', 'el latido vuelve rapido', rtt.length > 0 && pct(rtt, 0.95) <= U.latidoP95,
        `p95 ${f1(pct(rtt, 0.95))} ms con ${rtt.length} latidos (max ${U.latidoP95})`);
    comprueba('multitud', 'cada vecino que maniobra cuesta poco caudal', Math.max(...kb) / (N - 1) <= U.kbPorVecino,
        `${f1(Math.max(...kb) / (N - 1))} KB/s por vecino; ${f1(Math.max(...kb))} KB/s por piloto con ${N - 1} vecinos (max ${U.kbPorVecino} por vecino)`);
    verTramos(rTodos);

    // La misma multitud, quieta en el espacio (en la atmosfera el viento las
    // mueve de verdad): solo deberia viajar lo que cambia, que es casi nada.
    for (const p of todos) p.vuela(false);
    todos.forEach((p, i) => p.envia({ type: 'c_prueba_tp', x: (i % 6) * 60, y: 20 + Math.floor(i / 6) * 60, z: 700 }));
    await espera(3000);
    for (const p of todos) p.bytes = 0;
    const tQ = Date.now();
    await espera(FASE_S * 500);
    const kbQ = todos.map((p) => p.bytes / 1024 / ((Date.now() - tQ) / 1000));
    comprueba('multitud', 'quietos, casi no viaja nada', Math.max(...kbQ) <= Math.max(...kb) * U.quietosFraccion,
        `peor ${f1(Math.max(...kbQ))} KB/s por piloto, ${Math.round(Math.max(...kbQ) / Math.max(...kb) * 100)} % de maniobrando (max ${U.quietosFraccion * 100} %)`);
    juntaSobreLaCiudad(todos);
    for (const p of todos) p.vuela(true);

    console.log('\n== Escala ==');
    // Lo que cuesta de mas cada tick por tener pilotos (sin el reposo).
    const extraMitad = Math.max(0.05, rMitad.media - r0.media);
    const extraTodos = Math.max(0.05, rTodos.media - r0.media);
    const razon = extraTodos / extraMitad * (mitad.length / (N / 2)) ;
    comprueba('escala', `el doble de pilotos cuesta el doble, no el cuadruple`, razon <= U.escala,
        `${mitad.length}: +${f1(extraMitad)} ms/tick, ${N}: +${f1(extraTodos)} ms/tick -> x${f1(razon)} (max x${U.escala})`);

    // ---------------------------------------------------- peticiones
    console.log('\n== Peticiones ==');
    const PIDE = [
        { type: 'c_mapa_galaxia' }, { type: 'c_contratos_pide' }, { type: 'c_inventario' }, { type: 'c_sistemas_pide' },
        { type: 'c_rutas_pide' }, { type: 'c_metro_estado' }, { type: 'c_cajas_pide' }, { type: 'c_prospeccion_estado' },
        { type: 'c_armeria' }, { type: 'c_chatarrero' }, { type: 'c_deco_nave_pide' }, { type: 'c_ifcs_perfil' },
        { type: 'c_casa_cajas_pide' }, { type: 'c_metro_estado' },
    ];
    const rPet = await fase('aporreando paneles', FASE_S, () => {
        let k = 0;
        const t = setInterval(() => {
            for (const p of todos) p.envia(PIDE[(k++) % PIDE.length]);
        }, 250);
        const l = latidos(todos);
        return () => { clearInterval(t); l(); };
    });
    const rttP = todos.flatMap((p) => p.rtt);
    const peorMsg = rPet.mensajes[0];
    const mediaMal = rPet.mensajes.filter((m) => m.media > U.msgMedia);
    comprueba('peticiones', 'ningun mensaje tarda en atenderse', !peorMsg || peorMsg.max <= U.msgMax,
        peorMsg ? `peor ${peorMsg.k} ${f1(peorMsg.max)} ms (max ${U.msgMax})` : 'sin mensajes');
    comprueba('peticiones', 'de media todos son baratos', mediaMal.length === 0,
        mediaMal.length ? mediaMal.map((m) => `${m.k} ${f1(m.media)} ms`).join(', ') : `todos <= ${U.msgMedia} ms`);
    compruebaMeta('peticiones', 'el tick no lo nota', rPet.p95, U.tickP95 * 2, U.tickP95, `p95 ${f1(rPet.p95)} ms`);
    comprueba('peticiones', 'el latido sigue rapido', rttP.length > 0 && pct(rttP, 0.95) <= U.latidoP95, `p95 ${f1(pct(rttP, 0.95))} ms`);
    console.log('        los mensajes mas caros:');
    for (const m of rPet.mensajes.slice(0, 8)) console.log(`        ${m.k.padEnd(22)} media ${f1(m.media).padStart(5)} ms  peor ${f1(m.max).padStart(6)}  (${m.n})`);
    for (const p of todos) p.vuela(false);

    // ---------------------------------------------------- saltos
    console.log('\n== Saltos ==');
    // Los sistemas al alcance sin helio, ninguno visitado: generarlos es lo caro.
    const ini = Galaxia.estrellaDe(M.INICIO);
    const destinos = Galaxia.estrellasCerca(ini.x, ini.y, Galaxia.RANGO_SALTO).filter((e) => e.id !== M.INICIO).map((e) => e.id);
    const saltan = todos.slice(0, Math.min(todos.length, RAPIDO ? 6 : 12));
    const destinoDe = (i) => destinos[i % destinos.length];
    const rSal = await fase(`${saltan.length} pilotos a ${Math.min(saltan.length, destinos.length)} sistemas sin visitar`, RAPIDO ? 14 : 22, async () => {
        // Desde el espacio, junto a la llegada al sistema (en la atmosfera no se salta).
        saltan.forEach((p, i) => { p.envia({ type: 'c_prueba_tp', x: (i % 4) * 80, y: 20, z: 160 + Math.floor(i / 4) * 80 }); });
        await espera(800);
        saltan.forEach((p, i) => { p.sistema = null; p.envia({ type: 'c_salto', destino: destinoDe(i) }); });
        return null;
    });
    const llegan = saltan.filter((p, i) => p.sistema === destinoDe(i)).length;
    comprueba('saltos', 'los saltos llegan', llegan >= Math.ceil(saltan.length * 0.8), `${llegan}/${saltan.length}`
        + (llegan < saltan.length ? ' (' + [...new Set(saltan.map((p) => p.estadoSalto))].join(', ') + ')' : ''));
    comprueba('saltos', 'generar sistemas no para el servidor', rSal.lagMax <= U.saltoLagMax,
        `peor paron del bucle ${f1(rSal.lagMax)} ms, peor tick ${f1(rSal.max)} ms (max ${U.saltoLagMax})`);
    verTramos(rSal, 5);
    for (const p of todos) p.cierra();
    await espera(2500);

    // ---------------------------------------------------- entra y sale
    console.log('\n== Entra y sale ==');
    const heapAntes = await heapTrasGc();
    for (let ronda = 0; ronda < (RAPIDO ? 2 : 4); ronda++) {
        const ps = await entranVarios(url, N, 'ArbRendC');
        juntaSobreLaCiudad(ps);
        ps.forEach((p) => p.vuela(true));
        await espera(2000);
        ps.forEach((p) => p.cierra());
        await espera(1500);
    }
    await espera(1000);
    const heapDespues = await heapTrasGc();
    comprueba('fugas', 'la memoria vuelve a donde estaba', heapDespues.heap - heapAntes.heap <= U.fugaMB,
        `heap ${f1(heapAntes.heap)} -> ${f1(heapDespues.heap)} MB (max +${U.fugaMB}); al empezar ${f1(heap0)} MB`);
    comprueba('fugas', 'las naves de los que se van desaparecen', heapDespues.naves <= heapAntes.naves + 2,
        `${heapAntes.naves} -> ${heapDespues.naves} entidades`);

    // ---------------------------------------------------- final
    if (PERFIL) {
        hijo.send('salir');
        await new Promise((r) => hijo.on('exit', r));
        perfilTop();
    } else {
        hijo.kill();
    }
    console.log('\n== Veredicto ==');
    console.log('  ' + (fallos === 0 ? 'APROBADO: 0 fallos' : fallos + ' MAL') + (metas ? ` (${metas} META pendientes)` : ''));
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(fallos ? 1 : 0);
}

/** Las funciones con mas tiempo propio en el perfil de CPU (--cpu-prof). */
function perfilTop() {
    const f = fs.existsSync(PERFILES) ? fs.readdirSync(PERFILES).find((x) => x.endsWith('.cpuprofile')) : null;
    if (!f) { console.log('  (no hay perfil de CPU)'); return; }
    const p = JSON.parse(fs.readFileSync(path.join(PERFILES, f), 'utf8'));
    const dt = new Map();
    for (let i = 0; i < p.samples.length; i++) dt.set(p.samples[i], (dt.get(p.samples[i]) || 0) + (p.timeDeltas[i] || 0));
    const porFn = new Map();
    let total = 0;
    for (const n of p.nodes) {
        const us = dt.get(n.id) || 0; total += us;
        const c = n.callFrame;
        if (['(idle)', '(program)', '(garbage collector)', '(root)'].includes(c.functionName) && c.url === '') {
            const k = c.functionName; porFn.set(k, (porFn.get(k) || 0) + us); continue;
        }
        const k = `${c.functionName || '(anonima)'}  ${path.basename(c.url || '')}:${c.lineNumber + 1}`;
        porFn.set(k, (porFn.get(k) || 0) + us);
    }
    const ocupado = total - (porFn.get('(idle)') || 0);
    console.log(`\n== Perfil de CPU (tiempo propio, de ${f1(ocupado / 1e6)} s ocupados) ==`);
    const nodos = new Map(p.nodes.map((n) => [n.id, n]));
    const padre = new Map();
    for (const n of p.nodes) for (const c of n.children || []) padre.set(c, n.id);
    const nom = (n) => `${n.callFrame.functionName || '(anonima)'} ${path.basename(n.callFrame.url || '')}:${n.callFrame.lineNumber + 1}`;
    const top = [...porFn.entries()].filter(([k]) => k !== '(idle)').sort((a, b) => b[1] - a[1]).slice(0, 18);
    for (const [k, us] of top) {
        console.log(`  ${f1(us / ocupado * 100).padStart(5)} %  ${k}`);
        // De donde viene (las 2 cadenas de llamadas que mas pesan, 4 niveles).
        if (us / ocupado < 0.02 || ['(program)', '(garbage collector)', '(idle)', '(root)'].includes(k)) continue;
        const cadenas = new Map();
        for (const n of p.nodes) {
            if (`${n.callFrame.functionName || '(anonima)'}  ${path.basename(n.callFrame.url || '')}:${n.callFrame.lineNumber + 1}` !== k) continue;
            const c = []; let q = padre.get(n.id);
            while (q && c.length < 4) { const m = nodos.get(q); if (m.callFrame.functionName === '(root)') break; c.push(nom(m)); q = padre.get(q); }
            const ck = c.join(' <- ');
            cadenas.set(ck, (cadenas.get(ck) || 0) + (dt.get(n.id) || 0));
        }
        [...cadenas.entries()].sort((a, b) => b[1] - a[1]).slice(0, 2)
            .forEach(([c, u]) => console.log(`            ${f1(u / ocupado * 100)} %  <- ${c}`));
        // Y sus lineas mas calientes (muestras por linea del perfil).
        const lineas = new Map();
        for (const n of p.nodes) {
            if (`${n.callFrame.functionName || '(anonima)'}  ${path.basename(n.callFrame.url || '')}:${n.callFrame.lineNumber + 1}` !== k) continue;
            for (const t of n.positionTicks || []) lineas.set(t.line, (lineas.get(t.line) || 0) + t.ticks);
        }
        const tot = [...lineas.values()].reduce((a, b) => a + b, 0);
        if (tot > 50) {
            console.log('            lineas: ' + [...lineas.entries()].sort((a, b) => b[1] - a[1]).slice(0, 8)
                .map(([l, t]) => `${l} (${Math.round(t / tot * 100)} %)`).join(', '));
        }
    }
}

main().catch((e) => { console.error(e); try { hijo.kill(); } catch (x) { /* ya */ } process.exit(1); });
