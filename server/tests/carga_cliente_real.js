/**
 * CARGAR CAJAS EN EL JUEGO REAL
 *
 *     VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
 *
 * Siembra un piloto (con el explorador, que tiene bodega) 40 m sobre la pista
 * de un puesto del planeta del sistema de inicio (o, con CIUDAD=1, sobre el hangar de su ciudad), con NAVES_TEST_CAJAS para poder sembrar cajas en
 * el muelle, y lanza client/tests/carga_juego_real.gd con Main.tscn de verdad.
 *
 * Desde el wipe del 15/10/2026 no hay Jita ni planetas de 7 km: todo sale
 * de _mundo.js (el sistema de inicio, G0_0, y los que se buscan por la
 * galaxia). Al cliente le llegan PLANETA_ID, PLANETA_SISTEMA, PLANETA_RADIO,
 * PLANETA_CENTRO, PLANETA_SEMILLA, PLANETA_MAR y PLANETA_NOMBRE del planeta
 * donde se le deja, para que no copie numeros a mano.
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');
const M = require('./_mundo');

// PUERTO_BANCO=8097: otro puerto, para medir con una partida de prueba abierta en el 8096.
const PUERTO = Number(process.env.PUERTO_BANCO || 8096);
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_carga_real_'));
// AJUSTES='{"arboles_densidad":0.78}': ajustes del juego para este banco (data/ajustes.json).
// OBRA=1 agranda el almacen de casa para que quepa el material de la obra (ver mas abajo).
if (process.env.OBRA) process.env.AJUSTES = JSON.stringify(Object.assign({ almacen_capacidad: 100000 },
    process.env.AJUSTES ? JSON.parse(process.env.AJUSTES) : {}));
if (process.env.AJUSTES) fs.writeFileSync(path.join(DATOS, 'ajustes.json'), JSON.stringify({ valores: JSON.parse(process.env.AJUSTES) }));
// VOCES=1: las voces ya grabadas de la IA de la nave y de la torre (server/data),
// para jugar oyendolas sin volver a grabarlas (con NAVES_F5=1, lo que falte se graba).
if (process.env.VOCES) {
    for (const quien of ['ia_nave', 'torre']) {
        const de = path.join(RAIZ, 'data', quien, 'voz');
        if (fs.existsSync(de)) fs.cpSync(de, path.join(DATOS, quien, 'voz'), { recursive: true });
    }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_CAJAS: '1' },
        // pueblo_real baja un piloto a pie sin aterrizar para entrar en la cantina y la tienda
        process.env.SCRIPT === 'pueblo_real' ? { NAVES_TEST_POSADO: '1' } : {},
        // SALTO=1: el salto con palanca sin alinearse ni acelerar (salto_cabina.gd no vuela).
        process.env.SALTO ? { NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' } : {}),
    // LOG_SERVIDOR=<archivo>: lo que escribe el servidor, a ese archivo.
    cwd: RAIZ, stdio: ['ignore', process.env.LOG_SERVIDOR ? fs.openSync(process.env.LOG_SERVIDOR, 'a') : 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});
// Las cuevas de un planeta del sistema de inicio, del s_init que recibe el piloto al entrar.
function cuevasDe(nombre, planetaId) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type !== 's_init') return;
            ws.close();
            resolve(((m.planetCities || {})[planetaId] || {}).cuevas || []);
        });
    });
}
function token(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}

(async () => {
    // El planeta principal del sistema de inicio (el de la ciudad y los puestos).
    const planeta = M.PRINCIPAL;
    const C = [planeta.x, planeta.y, planeta.z];
    const INICIO = M.INICIO;
    // Lo que se le cuenta al cliente del planeta donde lo dejamos (cada modo lo cambia si va a otro).
    const enPlaneta = (p) => Object.assign(process.env, { PLANETA_ID: p.id, PLANETA_SISTEMA: p.systemId || INICIO,
        PLANETA_RADIO: String(p.radius), PLANETA_CENTRO: [p.x, p.y, p.z].join(','), PLANETA_NOMBRE: p.name || p.id,
        PLANETA_SEMILLA: String(p.terrainSeed), PLANETA_MAR: String(p.seaLevel || 0) });
    enPlaneta(planeta);
    const ps = Puestos.generaPuestos(planeta, M.ciudades(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    const puesto = ps.find((p) => p.tipo === (process.env.TIPO || 'puerto_industrial'));
    const pista = Puestos.pista(puesto);
    const n = [puesto.nx, puesto.ny, puesto.nz];
    const alto = Number(process.env.ALTO || 40);
    let pos = [C[0] + pista.x + n[0] * alto, C[1] + pista.y + n[1] * alto, C[2] + pista.z + n[2] * alto];
    // CIUDAD=1: sobre la cubierta del hangar de la primera ciudad, en vez del puesto.
    if (process.env.CIUDAD) {
        const ci = M.ciudad(planeta);
        const r = ci.deckRadius + alto;
        pos = [C[0] + ci.nx * r, C[1] + ci.ny * r, C[2] + ci.nz * r];
    }

    let s = arranca(); await listo(PUERTO);
    const t = await token('PilotoCarga');
    // CUEVA=1 (o CUEVA=<n>): las cuevas del planeta del inicio tal como las monta el servidor
    // (server.js las genera con todo lo que apartan: bases, maravillas, caminos...), leidas del s_init.
    const cuevasInicio = process.env.CUEVA ? await cuevasDe('PilotoCarga', planeta.id) : null;
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    // Mirando hacia el muelle: el eje +ez del puesto apunta al frente, asi que
    // la nave mira a -ez... basta con que el test no dependa del rumbo.
    Object.assign(pj.jugadores[t], { systemId: INICIO, x: pos[0], y: pos[1], z: pos[2], rotY: 0, rotX: 0 });
    // NAVE=crucero|carguero: la clase del piloto (por defecto, el explorador).
    if (process.env.NAVE) pj.jugadores[t].shipModel = process.env.NAVE;
    // MOCHILA='{"huecos":[...],"equipado":{...},"kit":true}': con que entra.
    if (process.env.MOCHILA) pj.jugadores[t].inventario = JSON.parse(process.env.MOCHILA);
    // CREDITOS=50000: con dinero, para probar a comprar (la galeria del subte, por ejemplo).
    if (process.env.CREDITOS) pj.jugadores[t].credits = Number(process.env.CREDITOS);
    // MODULOS='{"sifon":1}': niveles de modulo con los que entra (modulos.js).
    if (process.env.MODULOS) pj.jugadores[t].modulos = JSON.parse(process.env.MODULOS);
    // BODEGA='{"Feldespato":12,"Piroxeno":6}': mineral en la bodega, para la
    // refineria de a bordo (con NAVES_REFINADO_S=3 no hay que esperar 12 s por caja).
    if (process.env.BODEGA) pj.jugadores[t].cargoHold = Object.assign({ Feldespato: 0, Corindón: 0, 'Agua Pesada': 0, Piroxeno: 0 },
        JSON.parse(process.env.BODEGA));
    // COMBATE=1: a 400 m de un Crucero Pirata -el que lanza misiles- en el
    // sistema mas cercano que lo tenga (el de inicio es de alta seguridad: sin
    // piratas), para client/tests/combate_juego_real.gd (le llega PIRATA_ID).
    // COMBATE_A=180: a cuantos metros (por defecto 400: fuera del laser,
    // dentro del misil).
    // COMBATE_SIS=<sistema>: en ese sistema, junto a su primer pirata.
    // COMBATE_DOS=1: un sistema con otro pirata ademas del crucero y con guardia
    // (para client/tests/f3_juego_real.gd: le llegan PIRATA2_ID y GUARDIA_ID).
    if (process.env.COMBATE) {
        let b = null;
        // COMBATE_SIS=G0_11: el primer pirata de ese sistema, sea crucero o drone.
        if (process.env.COMBATE_SIS) {
            const ents = M.Galaxia.definicion(process.env.COMBATE_SIS).entities;
            const pir = ents.filter((e) => e.faccion === 'pirata');
            b = { sistema: process.env.COMBATE_SIS, entidad: pir[0] };
            if (pir[1]) process.env.PIRATA2_ID = pir[1].id;
        }
        for (const sis of (b ? [] : M.sistemas(20))) {
            const ents = M.Galaxia.definicion(sis).entities;
            const cru = ents.find((e) => e.faccion === 'pirata' && /Crucero/.test(e.name || ''));
            if (!cru) continue;
            const otro = ents.find((e) => e.faccion === 'pirata' && e !== cru);
            const guardia = ents.find((e) => e.faccion === 'guardia');
            if (process.env.COMBATE_DOS && !(otro && guardia)) continue;
            b = { sistema: sis, entidad: cru };
            if (otro) process.env.PIRATA2_ID = otro.id;
            if (guardia) process.env.GUARDIA_ID = guardia.id;
            break;
        }
        M.visita(DATOS, b.sistema);
        // ATMO=<m> (con COMBATE_SIS; ver tambien ATMO_LEJOS y ATMO_SIN_PIRATAS): a esa altura sobre tierra firme del primer
        // planeta (no luna) del sistema, y sus piratas llevados a 380 m de alli (un drone ve a 450)
        // por el servidor (NAVES_TEST_PIRATAS_EN). Para pelear dentro del aire.
        if (process.env.ATMO) {
            const pl = M.planetas(b.sistema).find((p) => !/luna/i.test(p.planetType || '') && !/gas/i.test(p.planetType || ''));
            // ATMO_LEJOS=1: tierra adentro y a mas de 12 km de la ciudad (fuera de
            // la zona segura: ahi si hay emboscadas, emboscadas.js), de dia.
            const Salv = require('../salvamento.js');
            const plS = Object.assign({}, pl, { cities: M.ciudades(pl), puestos: [] });
            const ciu = M.ciudad(pl);
            const lejos = (dd) => !ciu || Math.acos(Math.min(1, dd[0] * ciu.nx + dd[1] * ciu.ny + dd[2] * ciu.nz)) * pl.radius > 12000;
            const d = process.env.ATMO_LEJOS
                ? M.buscaDir(pl, (dd, suelo, fondo) => fondo === 0 && lejos(dd) && Salv.esTierra(plS, dd), null, 0.3)
                : M.buscaDir(pl, (dd, suelo, fondo) => fondo === 0, null, 0.4);
            const alto = Number(process.env.ATMO) || 1500;
            const yo = M.pose(pl, d, alto);
            // Los piratas, 380 m mas alla sobre el mismo suelo.
            const e = [d[2], 0, -d[0]];
            const el = Math.hypot(...e) || 1;
            const d2 = d.map((x, i) => x + e[i] / el * (380 / pl.radius));
            const ellos = M.pose(pl, d2, alto + 60);
            Object.assign(pj.jugadores[t], { systemId: b.sistema, x: yo.x, y: yo.y, z: yo.z, rotY: 0, rotX: 0 });
            // ATMO_SIN_PIRATAS=1: los del espacio se quedan alli (para ver solo las emboscadas).
            if (!process.env.ATMO_SIN_PIRATAS) {
                process.env.NAVES_TEST_PIRATAS_EN = b.sistema + ':' + [ellos.x, ellos.y, ellos.z].map((v) => v.toFixed(1)).join(',');
            }
            enPlaneta(pl);
            console.log(`[ATMO] ${pl.name} a ${alto} m; piratas en ${process.env.NAVES_TEST_PIRATAS_EN}`);
        }
        process.env.PIRATA_ID = b.entidad.id;
        process.env.COMBATE_SISTEMA = b.sistema;
        if (!process.env.ATMO) Object.assign(pj.jugadores[t], { systemId: b.sistema, x: b.entidad.x, y: b.entidad.y,
            z: b.entidad.z - Number(process.env.COMBATE_A || 400), rotY: 0, rotX: 0 });
        console.log(`[COMBATE] ${b.entidad.id} en ${b.sistema}`);
    }
    // GENERADO=1: ALTO (200 por defecto) sobre la ciudad del planeta del
    // inicio. Para client/tests/planeta_generado_real.gd.
    // DESIERTO=1: ALTO (25 por defecto) sobre TIERRA firme y llana del planeta
    // del inicio, de dia, a mas de 3 km de la ciudad (antes, un desierto de
    // Jita Prime I; el nombre se queda). Para los bancos del speeder y
    // giro_nubes_real.gd. Al cliente le llega DESIERTO_DIR_USADA.
    const T0 = require('../planet_terrain.js');
    const ciu = M.ciudad(planeta);
    const dirSeca = () => M.buscaDir(planeta, (d, suelo, fondo) => fondo === 0
        && T0.terrainSlope(d[0], d[1], d[2], planeta.radius, planeta.terrainSeed, planeta.seaLevel) < 0.12
        && Math.acos(Math.min(1, d[0] * ciu.nx + d[1] * ciu.ny + d[2] * ciu.nz)) * planeta.radius > 3000, null, 0.4);
    // CASA=1: una parcela valida del planeta del inicio (CASA_DIR, para
    // client/tests/casa_colocar_real.gd) y la nave a 45 m de ella (DESIERTO_DIR).
    // OBRA=1: como CASA=1, y la parcela ya es de PilotoCarga, vacia (estilo obra, para
    // construir a mano con [J]) y con OBRA_N (3000) unidades de cada material del
    // catalogo de la obra en el almacen: biocompuesto, piedra, metal y vidrio.
    if (process.env.OBRA) {
        process.env.CASA = '1';
        const pc = M.parcela(planeta);
        const cat = require('../catalogo_vivienda.json');
        const clases = new Set([...Object.values(cat.acabados).flatMap((a) => a.clases), ...cat.vidrio]);
        const N = Number(process.env.OBRA_N || 3000);
        const almacen = {};
        for (const c of clases) almacen[c] = N;
        // OBRA=losas: ademas, 7 x 7 losas ya puestas en el piso 0 (para client/tests/obra_losas_real.gd).
        const piezas = [];
        if (process.env.OBRA === 'losas') {
            for (let i = -3; i <= 3; i++) for (let j = -3; j <= 3; j++) {
                piezas.push({ id: 'o' + (piezas.length + 1).toString(36), tipo: 'suelo', acabado: 'piedra', r: 'c', i, j, p: 0, giro: 0, mat: [] });
            }
        }
        fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [{
            id: 'casa_obra_banco', ownerToken: t, ownerName: 'PilotoCarga', systemId: INICIO, planetId: planeta.id,
            nx: pc.nx, ny: pc.ny, nz: pc.nz, platformRadius: pc.platformRadius, talud: pc.talud,
            deckRadius: pc.deckRadius, baseRadius: pc.baseRadius, seed: 1, nivel: 1, estilo: 'obra',
            objetos: [], piezas, seqObra: piezas.length, llaves: [], almacen, createdAt: Date.now(),
        }] }));
        console.log(`[OBRA] parcela vacia de PilotoCarga con ${N} u de: ${[...clases].join(', ')}`);
    }
    if (process.env.CASA && !process.env.CASA_DIR) {
        const pc = M.parcela(planeta);
        const n = [pc.nx, pc.ny, pc.nz];
        const e = [n[2], 0, -n[0]].map((x, i, a) => x / Math.hypot(...a));
        const d = n.map((x, i) => x + e[i] * (45 / planeta.radius));
        process.env.CASA_DIR = n.join(',');
        process.env.DESIERTO_DIR = d.join(',');
        process.env.DESIERTO = '1';
    }
    if (process.env.DESIERTO) {
        // DESIERTO_DIR=x,y,z: otro punto.
        const d = process.env.DESIERTO_DIR ? process.env.DESIERTO_DIR.split(',').map(Number) : dirSeca();
        const l = Math.hypot(...d); const u = d.map((x) => x / l);
        process.env.DESIERTO_DIR_USADA = u.join(',');
        const r = M.sueloEn(planeta, u) + Number(process.env.ALTO || 25);
        Object.assign(pj.jugadores[t], { systemId: INICIO, x: C[0] + u[0] * r, y: C[1] + u[1] * r, z: C[2] + u[2] * r, rotY: 0, rotX: 0 });
    }
    // CIRCUITO=1: ALTO (6) sobre el suelo DENTRO del lazo del circuito de
    // carreras del planeta del inicio, junto a la recta de salida (el circuito lo deja el
    // servidor en data/circuitos.json al arrancar). Para client/tests/circuito_juego_real.gd.
    if (process.env.CIRCUITO) {
        // CIRCUITO=1 (el planeta del inicio) o CIRCUITO=<planeta>[:n] (planet_G0_0_l1:1 = el segundo de esa luna).
        const [pid, num] = process.env.CIRCUITO === '1' ? [planeta.id, 0] : process.env.CIRCUITO.split(':').map((v, k) => (k ? Number(v) : v));
        const Pp = M.planeta(pid);
        M.visita(DATOS, Pp.systemId);
        enPlaneta(Pp);
        const P = { radius: Pp.radius, seed: Pp.terrainSeed, mar: Pp.seaLevel, x: Pp.x, y: Pp.y, z: Pp.z };
        const T = require('../planet_terrain.js');
        const Pu = require('../puestos.js');
        const circ = JSON.parse(fs.readFileSync(path.join(DATOS, 'circuitos.json'), 'utf8'));
        const c = circ.planetas[pid].circuitos[num || 0];
        const CM = require('../carreras_mundo.js');
        const pl = CM.plano(c);
        const i = Math.round(150 / pl.paso);
        const tg = pl._t[i];
        const lat = pl.interior * Number(process.env.CIRCUITO_LAT || 75);
        const q = Pu.aPlaneta(c, pl.pista[i][0] - tg[1] * lat, 0, pl.pista[i][2] + tg[0] * lat);
        const l = Math.hypot(q.x, q.y, q.z); const u = [q.x / l, q.y / l, q.z / l];
        const r = T.planetSurfaceRadius(u[0], u[1], u[2], P.radius, P.seed, P.mar) + Number(process.env.ALTO || 6);
        Object.assign(pj.jugadores[t], { systemId: Pp.systemId, x: P.x + u[0] * r, y: P.y + u[1] * r, z: P.z + u[2] * r, rotY: 0, rotX: 0 });
        process.env.CIRCUITO_ID = c.id;
        // ESCENA=carrera (client/tests/trailer.gd): una carrera de los de la casa, simulada, como guion.
        if (process.env.SCRIPT === 'trailer' && process.env.ESCENA === 'carrera') {
            const r = require('./_guion_carrera').simula(c, { id: Pp.id, systemId: Pp.systemId, x: Pp.x, y: Pp.y, z: Pp.z, radius: Pp.radius,
                terrainSeed: Pp.terrainSeed, seaLevel: Pp.seaLevel, name: Pp.name }, { tras_verde: Number(process.env.TRAS_VERDE || 45) });
            const f = path.join(DATOS, 'guion_carrera.json');
            fs.writeFileSync(f, JSON.stringify(Object.assign({ circuito: c.id }, r)));
            process.env.GUION_CARRERA = f;
            // Sin carreras de verdad en el circuito: pisarian la del guion (mismo circuitoId).
            process.env.NAVES_CARRERA_EXHIBICION_S = '0';
            console.log(`[CIRCUITO] carrera simulada: verde a ${r.verde.toFixed(1)} s, ${r.guion.length} mensajes, ${r.pilotos.length ? r.pilotos[0][1].length : 0} pilotos`);
        }
        console.log(`[CIRCUITO] ${c.nombre} (categoría ${c.categoria}, ${pl.largo} m, kit ${c.kit})`);
    }
    // MAR=1: ALTO (25 por defecto) sobre mar abierto del planeta del inicio, de
    // dia, cerca de la ciudad y con 50-120 m de fondo. Con ALTO=4 la nave se posa
    // sola y queda amarizada (flotando con las olas: ShipController._flota).
    // MAR_DIR=x,y,z: otro punto del mar. Al cliente le llega MAR_DIR_USADA.
    const dirMar = () => (process.env.MAR_DIR ? process.env.MAR_DIR.split(',').map(Number)
        : M.buscaDir(planeta, (d, suelo, fondo) => fondo > 50 && fondo < 120)).map((x, i, a) => x / Math.hypot(...a));
    if (process.env.MAR) {
        const u = dirMar();
        process.env.MAR_DIR_USADA = u.join(',');
        const r = M.sueloEn(planeta, u) + Number(process.env.ALTO || 25);
        Object.assign(pj.jugadores[t], { systemId: INICIO, x: C[0] + u[0] * r, y: C[1] + u[1] * r, z: C[2] + u[2] * r, rotY: 0, rotX: 0 });
    }
    // SITIO=<sistema>:<planeta>:<nx>,<ny>,<nz>: ALTO (25) sobre ese punto de un
    // planeta, tambien de un sistema GENERADO, visitado o no (se apunta en el
    // galaxia.json del banco para que el servidor lo cargue al arrancar). Para
    // client/tests/giro_nubes_real.gd y planeta_grande_real.gd.
    if (process.env.SITIO) {
        const [sis, pid, dir] = process.env.SITIO.split(':');
        const G = require('../galaxia.js');
        const T = require('../planet_terrain.js');
        const Rc = require('../receta_planeta.js');
        let e = G.definicion(sis).entities.find((x) => x.id === pid);
        if (e.receta !== undefined) e = Rc.expande(e);
        // En la copia solo va ESE sistema (recargar los treinta y tantos
        // visitados lleva mas de un minuto y el cliente se cansa de esperar),
        // con su generacion: la guardada si ya estaba visitado, la de ahora si no.
        if (G.estrellaDe(sis) && !G.NUCLEO[sis]) M.visita(DATOS, sis);
        // Para client/tests/planeta_grande_real.gd: el planeta del sitio.
        enPlaneta(Object.assign({ systemId: sis }, e));
        const d = dir.split(',').map(Number); const l = Math.hypot(...d); const u = d.map((x) => x / l);
        const r = T.planetSurfaceRadius(u[0], u[1], u[2], e.radius, e.terrainSeed, e.seaLevel) + Number(process.env.ALTO || 25);
        Object.assign(pj.jugadores[t], { systemId: sis, x: e.x + u[0] * r, y: e.y + u[1] * r, z: e.z + u[2] * r, rotY: 0, rotX: 0 });
    }
    // MARAVILLA=<arco|cristales|arbol|geiser> (y MARAVILLA_MODELO=geiser_2...): la primera maravilla de ese tipo (server/maravillas.js, montada
    // como en server.js) del planeta mas cercano al inicio que la tenga, con la nave ALTO (900) m
    // sobre el suelo a MARAVILLA_A (7000) m de ella. Para client/tests/maravilla_real.gd (le llegan
    // MARAVILLA_ID y el planeta).
    if (process.env.MARAVILLA) {
        const Mv = require('../maravillas.js');
        const CM = require('../caminos_mundo.js');
        const T = require('../planet_terrain.js');
        const tipo = process.env.MARAVILLA;
        const Tm = Mv.TIPOS[tipo];
        let pl = null, mv = null;
        for (const s of M.sistemas(12)) {
            for (const p of M.planetas(s)) {
                const tipos = (((p.perfil || {}).comarcas || {}).tipos) || [];
                if (p.gaseoso || T.forma(p.terrainSeed) === 'gas') continue;
                if (!Tm.familias.includes(Mv.familiaDe(p)) && !tipos.some((c) => Tm.comarcas.includes(c))) continue;
                const q = Object.assign({}, p);
                q.cities = M.ciudades(p);
                q.puestos = Puestos.generaPuestos(q, q.cities, Cities.generateDeposits(q));
                q.pois = Cities.generatePOIs(q, q.puestos);
                CM.prepara(q);
                const o = Mv.genera(q).find((x) => x.tipo === tipo && (!process.env.MARAVILLA_MODELO || x.modelo === process.env.MARAVILLA_MODELO));
                if (o) { pl = p; mv = o; break; }
            }
            if (pl) break;
        }
        if (!pl) throw new Error('ninguna maravilla de tipo ' + tipo + ' cerca del inicio');
        M.visita(DATOS, pl.systemId);
        enPlaneta(pl);
        const A = Number(process.env.MARAVILLA_A || 7000) / pl.radius;
        const d = [mv.nx + mv.ex[0] * A, mv.ny + mv.ex[1] * A, mv.nz + mv.ex[2] * A];
        const l = Math.hypot(...d); const u = d.map((x) => x / l);
        const r = T.planetSurfaceRadius(u[0], u[1], u[2], pl.radius, pl.terrainSeed, pl.seaLevel) + Number(process.env.ALTO || 900);
        Object.assign(pj.jugadores[t], { systemId: pl.systemId, x: pl.x + u[0] * r, y: pl.y + u[1] * r, z: pl.z + u[2] * r, rotY: 0, rotX: 0 });
        process.env.MARAVILLA_ID = mv.id;
        console.log(`[MARAVILLA] ${mv.nombre} (${mv.modelo}, x${mv.escala}, ${mv.alto} m) en ${pl.id}`);
    }
    // CUEVA=1: la cueva del planeta del inicio con la boca mas al sol (CUEVA=<n>: esa), con la
    // nave ALTO (8) m sobre la ladera, CUEVA_A (40) m delante de la boca. Para client/tests/cueva_real.gd
    // (le llega CUEVA_ID).
    if (process.env.CUEVA) {
        const T = require('../planet_terrain.js');
        const Cuevas = require('../cuevas.js');
        if (!cuevasInicio || !cuevasInicio.length) throw new Error('el planeta del inicio no tiene cuevas');
        const tscn = fs.readFileSync(path.join(CLIENTE, 'scenes', 'Main.tscn'), 'utf8');
        const tl = /\[node name="StarLight"[^\]]*\]\s*transform = Transform3D\(([^)]*)\)/.exec(tscn)[1].split(',').map(Number);
        const lz = Math.hypot(tl[2], tl[5], tl[8]);
        const alSol = [tl[2] / lz, tl[5] / lz, tl[8] / lz];
        const luz = (c) => c.nx * alSol[0] + c.ny * alSol[1] + c.nz * alSol[2];
        const n = Number(process.env.CUEVA);
        const cv = process.env.CUEVA !== '1' && cuevasInicio[n] ? cuevasInicio[n] : cuevasInicio.reduce((m, c) => (luz(c) > luz(m) ? c : m));
        const q = Cuevas.aPlaneta(cv, 0, 0, -Number(process.env.CUEVA_A || 40), false);
        const l = Math.hypot(q.x, q.y, q.z); const u = [q.x / l, q.y / l, q.z / l];
        const r = T.planetSurfaceRadius(u[0], u[1], u[2], planeta.radius, planeta.terrainSeed, planeta.seaLevel) + Number(process.env.ALTO || 8);
        Object.assign(pj.jugadores[t], { systemId: INICIO, x: C[0] + u[0] * r, y: C[1] + u[1] * r, z: C[2] + u[2] * r, rotY: 0, rotX: 0 });
        process.env.CUEVA_ID = cv.id;
        // ESCENA=cueva (client/tests/trailer.gd): la pelea del tolmo, simulada con su IA, como guion.
        if (process.env.SCRIPT === 'trailer' && process.env.ESCENA === 'cueva') {
            const r = require('./_guion_tolmo').simula(cv);
            const f = path.join(DATOS, 'guion_tolmo.json');
            fs.writeFileSync(f, JSON.stringify(Object.assign({ cueva: cv.id, centro: cv.guarida.centro }, r)));
            process.env.GUION_TOLMO = f;
            console.log(`[CUEVA] pelea de ${r.duracion.toFixed(1)} s: ${JSON.stringify(r.marcas)}`);
        }
        console.log(`[CUEVA] ${cv.id} «${cv.nombre}» (${cv.boca}, ${cv.plano.piezas.length} piezas, ${cv.prof} m bajo tierra, sol ${luz(cv).toFixed(2)})`);
    }
    // GRANDE=1: ALTO (300) sobre la ciudad del planeta del inicio (70-100 km;
    // antes, Brumal Magna de 200 km, que se fue con el wipe). GRANDE=luna: lo
    // mismo sobre la ciudad de su primera luna, para comparar. GRANDE_DIR=x,y,z: otro punto.
    if (process.env.GRANDE) {
        const e = process.env.GRANDE === 'luna' || process.env.GRANDE === 'rens' ? (M.LUNAS[0] || planeta) : planeta;
        enPlaneta(e);
        const ci = M.ciudad(e);
        const d = process.env.GRANDE_DIR ? process.env.GRANDE_DIR.split(',').map(Number) : [ci.nx, ci.ny, ci.nz];
        const l = Math.hypot(...d); const u = d.map((x) => x / l);
        const r = M.sueloEn(e, u) + Number(process.env.ALTO || 300);
        Object.assign(pj.jugadores[t], { systemId: INICIO, x: e.x + u[0] * r, y: e.y + u[1] * r, z: e.z + u[2] * r, rotY: 0, rotX: 0 });
    }
    // BASE=1: una base del desierto en el planeta de cañon mas cercano al
    // inicio (antes Kaisu, planet_jita_2) escrita de antemano en
    // data/bases.json, y la nave ALTO (25) sobre el suelo a BASE_A (2000) m de
    // ella. BASE_SEMILLA=<n> fija el azar (arquetipo y sitio).
    // Para client/tests/base_desierto_real.gd (le llega PLANETA_ID y BASE_ID).
    let baseBanco = null;
    if (process.env.BASE) {
        const T = require('../planet_terrain.js');
        const Cities = require('../planet_cities.js');
        const Puestos = require('../puestos.js');
        const kaisu = Object.assign({}, M.buscaPlaneta((p) => M.familia(p) === 'canon'));
        M.visita(DATOS, kaisu.systemId);
        enPlaneta(kaisu);
        kaisu.cities = M.ciudades(kaisu);
        kaisu.pois = Cities.generatePOIs(kaisu);
        kaisu.puestos = Puestos.generaPuestos(kaisu, kaisu.cities, Cities.generateDeposits(kaisu), kaisu.pois);
        let s = Number(process.env.BASE_SEMILLA || 7) >>> 0;
        const azar = () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
        const BM = require('../bases_mundo.js');
        // De dia (con el sol a mas de ~25 grados), salvo BASE_NOCHE=1: se tira el
        // azar hasta que cae en el lado bueno. El sol es el +Z de la StarLight.
        const tscn = fs.readFileSync(path.join(CLIENTE, 'scenes', 'Main.tscn'), 'utf8');
        const tl = /\[node name="StarLight"[^\]]*\]\s*transform = Transform3D\(([^)]*)\)/.exec(tscn)[1].split(',').map(Number);
        // En el .tscn la base va por FILAS: el eje +Z (hacia el sol) es la tercera columna.
        const lz = Math.hypot(tl[2], tl[5], tl[8]);
        const alSol = [tl[2] / lz, tl[5] / lz, tl[8] / lz];
        let b = null;
        for (let i = 0; i < 80; i++) {
            b = BM.nace(kaisu, [], azar, 0);
            if (!b) continue;
            const luz = b.nx * alSol[0] + b.ny * alSol[1] + b.nz * alSol[2];
            if (process.env.BASE_NOCHE ? luz < -0.3 : luz > 0.42) break;
        }
        fs.writeFileSync(path.join(DATOS, 'bases.json'), JSON.stringify({ version: 1,
            planetas: { [kaisu.id]: { bases: [b], pendientes: [], seq: 1 } } }));
        process.env.BASE_ID = b.id;
        process.env.BASE_DIR = [b.nx, b.ny, b.nz].join(',');
        console.log('[BASE] ' + b.id + ' ' + b.arquetipo + ' en ' + [b.nx, b.ny, b.nz].map((v) => v.toFixed(4)).join(','));
        baseBanco = b;
        // A BASE_A metros por el eje ex de la base
        const A = Number(process.env.BASE_A || 2000) / kaisu.radius;
        const d = [b.nx + b.ex[0] * A, b.ny + b.ex[1] * A, b.nz + b.ex[2] * A];
        const l = Math.hypot(...d); const u = d.map((x) => x / l);
        const r = T.planetSurfaceRadius(u[0], u[1], u[2], kaisu.radius, kaisu.terrainSeed, kaisu.seaLevel) + Number(process.env.ALTO || 25);
        Object.assign(pj.jugadores[t], { systemId: kaisu.systemId, x: kaisu.x + u[0] * r, y: kaisu.y + u[1] * r, z: kaisu.z + u[2] * r,
            rotY: 0, rotX: 0 });
        baseBanco.planeta = { id: kaisu.id, systemId: kaisu.systemId, x: kaisu.x, y: kaisu.y, z: kaisu.z,
            radius: kaisu.radius, terrainSeed: kaisu.terrainSeed, seaLevel: kaisu.seaLevel };
        // ESCENA=fps_base (client/tests/trailer.gd): el tiroteo, simulado con la IA de los guardias,
        // como guion. Se prueban ocho llegadas y se queda la de mas accion (tiros, bajas, alarma pronto).
        if (process.env.SCRIPT === 'trailer' && process.env.ESCENA === 'fps_base') {
            const GB = require('./_guion_base');
            let mejor = null;
            const Bs = require('../bases.js');
            const sol = Bs.solidosDe(BM.plano(b));
            const choca = (x, z) => sol.some((q) => (q[6] !== undefined ? q[6] : q[1] - q[4] / 2) <= 1.8
                && Math.abs(x - q[0]) < q[3] / 2 + 0.9 && Math.abs(z - q[2]) < q[5] / 2 + 0.9);
            for (let k = 0; k < 48; k++) {
                const a = k * Math.PI / 24;
                const dir = { x: Math.cos(a), z: Math.sin(a) };
                // el tramo libre mas largo hacia el centro (de 95 a 18 m): por ahi se anda
                let mejorRun = null, ini = null;
                for (let dd = 95; dd >= 18; dd -= 1) {
                    const libre = !choca(dir.x * dd, dir.z * dd);
                    if (libre && ini === null) ini = dd;
                    if ((!libre || dd === 18) && ini !== null) {
                        const fin = libre ? dd : dd + 1;
                        if (!mejorRun || ini - fin > mejorRun.ini - mejorRun.fin) mejorRun = { ini, fin };
                        ini = null;
                    }
                }
                if (!mejorRun || mejorRun.ini - mejorRun.fin < 18) continue;
                const desde = mejorRun.ini, hasta = Math.max(mejorRun.fin + 2, mejorRun.ini - 30);
                const r = GB.simula(b, { dir, desde, hasta });
                const tiros = r.guion.filter((g) => g.senal === 'mano_disparo').length;
                const nota = tiros + 4 * r.marcas.bajas.length - (r.marcas.alarma < 0 ? 100 : Math.max(0, r.marcas.alarma - 6) * 3);
                if (!mejor || nota > mejor.nota) mejor = { nota, dir, r, tiros, desde, hasta };
            }
            if (!mejor) throw new Error('ninguna llegada libre a la base');
            const f = path.join(DATOS, 'guion_base.json');
            fs.writeFileSync(f, JSON.stringify(Object.assign({ base: b.id, dir: mejor.dir }, mejor.r)));
            process.env.GUION_BASE = f;
            console.log(`[BASE] tiroteo: llegada ${JSON.stringify(mejor.dir)} de ${mejor.desde} a ${mejor.hasta} m, ${mejor.tiros} tiros de los guardias, ${JSON.stringify(mejor.r.marcas)}`);
        }
    }
    // PUEBLO=<tipo|dia>: un pueblo del planeta del inicio (desde el wipe, todos
    // sus puestos de carga son pueblos, server/pueblos.js), con la nave ALTO (40)
    // sobre su pista. PUEBLO=dia elige el que este de dia. Para
    // client/tests/pueblo_real.gd (le pasa PUEBLO_ID y PUEBLO_PLANETA).
    // NIEVE=1 o NIEVE=gen (con PUEBLO): un pueblo de la nieve (server/pueblos_nieve.js)
    // del planeta helado mas cercano al inicio.
    if (process.env.PUEBLO) {
        const Cities = require('../planet_cities.js');
        const Puestos = require('../puestos.js');
        const nieve = !!process.env.NIEVE;
        // TEMPLADO=1|bosque|costa|ladera (con PUEBLO): un pueblo templado (server/pueblos_templado.js),
        // de esa manera, del planeta templado mas cercano que lo tenga.
        const templado = process.env.TEMPLADO || '';
        // EXOTICO=1|claro|pantano (con PUEBLO): un pueblo exotico (server/pueblos_exotico.js).
        const exotico = process.env.EXOTICO || '';
        const esDeExotico = (q) => q.estilo === 'exotico' && (exotico === '1' || Puestos.planoDe(q).manera === exotico);
        // FLOTANTE=1|mercado|puerto (con PUEBLO): un asentamiento del mar (server/pueblos_mar.js).
        const flotante = process.env.FLOTANTE || '';
        const esDeMar = (q) => q.estilo === 'mar' && (flotante === '1' || Puestos.planoDe(q).manera === flotante);
        // DESIERTO=1 (con PUEBLO): un pueblo del desierto (server/pueblos.js).
        const desierto = !!process.env.DESIERTO;
        const puestosDe = (p) => Puestos.generaPuestos(p, M.ciudades(p), Cities.generateDeposits(p), Cities.generatePOIs(p));
        const esDeTemplado = (q) => q.estilo === 'templado' && (templado === '1' || Puestos.planoDe(q).manera === templado);
        const kaisu = nieve ? M.buscaPlaneta((p) => M.familia(p) === 'helado' && puestosDe(p).some((q) => q.estilo === 'nieve'))
            : templado ? M.buscaPlaneta((p) => M.familia(p) === 'templado' && puestosDe(p).some(esDeTemplado))
                : exotico ? M.buscaPlaneta((p) => M.familia(p) === 'exotico' && puestosDe(p).some(esDeExotico))
                    : flotante ? M.buscaPlaneta((p) => puestosDe(p).some(esDeMar))
                        : desierto ? M.buscaPlaneta((p) => puestosDe(p).some((q) => q.estilo === 'desierto')) : planeta;
        const sistema = kaisu.systemId;
        M.visita(DATOS, sistema);
        enPlaneta(kaisu);
        process.env.PUEBLO_PLANETA = kaisu.id;
        let ps = puestosDe(kaisu);
        if (nieve) ps = ps.filter((p) => p.estilo === 'nieve');
        if (templado) ps = ps.filter(esDeTemplado);
        if (exotico) ps = ps.filter(esDeExotico);
        if (flotante) ps = ps.filter(esDeMar);
        if (desierto) ps = ps.filter((p) => p.estilo === 'desierto');
        const tscn = fs.readFileSync(path.join(CLIENTE, 'scenes', 'Main.tscn'), 'utf8');
        const tl = /\[node name="StarLight"[^\]]*\]\s*transform = Transform3D\(([^)]*)\)/.exec(tscn)[1].split(',').map(Number);
        const lz = Math.hypot(tl[2], tl[5], tl[8]);
        const luz = (p) => (p.nx * tl[2] + p.ny * tl[5] + p.nz * tl[8]) / lz;
        for (const p of ps) console.log(`[PUEBLO] ${p.id} ${p.tipo} «${p.nombre}» sol ${luz(p).toFixed(2)} radio ${p.plataformaRadio}`);
        const pu = process.env.PUEBLO === 'dia' ? ps.slice().sort((a, b) => luz(b) - luz(a))[0]
            : process.env.PUEBLO === 'noche' ? ps.slice().sort((a, b) => luz(a) - luz(b))[0]
                : ps.find((p) => p.tipo === process.env.PUEBLO) || ps[0];
        process.env.PUEBLO_ID = pu.id;
        process.env.PUEBLO_NOMBRE = pu.nombre || '';
        const pi = Puestos.pista(pu);
        const n = [pu.nx, pu.ny, pu.nz];
        const alto = Number(process.env.ALTO || 40);
        Object.assign(pj.jugadores[t], { systemId: sistema, x: kaisu.x + pi.x + n[0] * alto, y: kaisu.y + pi.y + n[1] * alto,
            z: kaisu.z + pi.z + n[2] * alto, rotY: 0, rotX: 0 });
        console.log(`[PUEBLO] banco en ${pu.id} (${pu.tipo}, ${pu.estilo})`);
    }
    // RUINA=outpost|wreck|station_ruin|0|1|2: una de las ruinas del planeta del inicio (server/ruinas.js),
    // con la nave ALTO (60) sobre su centro. Para client/tests/ruina_real.gd (le pasa RUINA_ID).
    if (process.env.RUINA) {
        const Ruinas = require('../ruinas.js');
        const pl = Object.assign({}, planeta, { cities: M.ciudades(planeta) });
        const pois = Ruinas.monta(pl, Cities.generatePOIs(pl));
        const q = pois.find((x) => x.type === process.env.RUINA) || pois[Number(process.env.RUINA) || 0];
        process.env.RUINA_ID = q.id;
        const alto = Number(process.env.ALTO || 60);
        const r = q.r0 + alto;
        Object.assign(pj.jugadores[t], { systemId: INICIO, x: C[0] + q.nx * r, y: C[1] + q.ny * r, z: C[2] + q.nz * r, rotY: 0, rotX: 0 });
        console.log(`[RUINA] banco en ${q.id} (${q.type}): ${q.plano.piezas.length} piezas, radio ${q.plano.radio} m`);
    }
    if (process.env.GENERADO) {
        // GENERADO=luna: lo mismo sobre la primera luna del inicio, para comparar.
        const gen = process.env.GENERADO === 'luna' ? (M.LUNAS[0] || planeta) : planeta;
        enPlaneta(gen);
        // Hacia el sol DEL JUEGO: el +Z de la StarLight de Main.tscn. El que
        // habia aqui (rotacion -35, 28, 0) es el del banco de fotos, no el del
        // juego, y dejaba la ciudad a contraluz. Se lee del propio archivo.
        const tscn = fs.readFileSync(path.join(CLIENTE, 'scenes', 'Main.tscn'), 'utf8');
        const tl = /\[node name="StarLight"[^\]]*\]\s*transform = Transform3D\(([^)]*)\)/.exec(tscn)[1].split(',').map(Number);
        const lz = Math.hypot(tl[6], tl[7], tl[8]);
        const alSol = [tl[6] / lz, tl[7] / lz, tl[8] / lz];
        const cs = M.ciudades(gen);
        const ci = cs.reduce((m, c) => {
            const luz = c.nx * alSol[0] + c.ny * alSol[1] + c.nz * alSol[2];
            const lm = m.nx * alSol[0] + m.ny * alSol[1] + m.nz * alSol[2];
            return Math.abs(luz - 0.7) < Math.abs(lm - 0.7) ? c : m;
        });
        const r = ci.deckRadius + Number(process.env.ALTO || 200);
        Object.assign(pj.jugadores[t], { systemId: INICIO, x: gen.x + ci.nx * r, y: gen.y + ci.ny * r, z: gen.z + ci.nz * r, rotY: 0, rotX: 0 });
    }
    // SALTO=1: parado junto a la estacion del inicio (ya no hay puertas: el
    // salto es con la palanca, hacia una estrella del mapa).
    if (process.env.SALTO) {
        Object.assign(pj.jugadores[t], { systemId: INICIO, x: 220, y: 15, z: 150 });
        // A donde salta el cliente: el vecino mas cercano del inicio.
        process.env.SALTO_DESTINO = M.otroSistema();
    }
    // ASTEROIDES=1 (o =<sistema>): en el vacio, a 1,5 km del primer yacimiento de asteroides del
    // sistema vecino que los tenga (el del inicio no tiene). Para client/tests/trailer.gd (ESCENA=espacio).
    if (process.env.ASTEROIDES) {
        const G = require('../galaxia.js');
        const sis = process.env.ASTEROIDES !== '1' ? process.env.ASTEROIDES
            : M.sistemas(12).find((x) => G.definicion(x).entities.some((e) => e.type === 'asteroid'));
        const a = G.definicion(sis).entities.find((e) => e.type === 'asteroid');
        if (G.estrellaDe(sis) && !G.NUCLEO[sis]) M.visita(DATOS, sis);
        Object.assign(pj.jugadores[t], { systemId: sis, x: a.x + 1500, y: a.y + 200, z: a.z, rotY: 0, rotX: 0 });
        console.log(`[ASTEROIDES] ${a.id} en ${sis}`);
    }
    // ESTACION=1: en el vacio, parado a 100 m de una estacion abandonada
    // (evento derelicto ev_banco_estacion; NIVEL y SEMILLA la eligen).
    if (process.env.ESTACION) {
        Object.assign(pj.jugadores[t], { x: 20000, y: 0, z: 100 });
        const Eventos = require('../eventos.js');
        const ahora = Date.now();
        const r = Eventos.valida({
            id: 'ev_banco_estacion', tipo: 'derelicto', sistema: INICIO, recurso: 'Feldespato',
            x: 20000, y: 0, z: 0, nivel: Number(process.env.NIVEL || 2),
            semilla: Number(process.env.SEMILLA || 777), impacto: 0, inicio: ahora - 5000,
            duracionEfectoMs: 60 * 60 * 1000, duracionRecuperacionMs: 0,
            texto: 'Estación del banco.', anunciado: true,
        }, ahora);
        fs.writeFileSync(path.join(DATOS, 'eventos.json'), JSON.stringify({ version: 1, eventos: [r.evento] }));
    }
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

    // COMPANERO=1 (con ESTACION=1): otro piloto entra en la misma estacion
    // y camina delante de la esclusa. Va en su proceso: spawnSync bloquea este.
    let companero = null;
    if (process.env.ESTACION && process.env.COMPANERO) {
        s = arranca(); await listo(PUERTO);
        const tc = await token('Companero');
        await mata(s);
        const pj2 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
        Object.assign(pj2.jugadores[tc], { systemId: INICIO, x: 20030, y: 0, z: 100, rotY: 0, rotX: 0 });
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj2));
    }
    // NADADOR=1 (con MAR=1): otro piloto amariza a ~35 m, desembarca y nada
    // (_companero_nadador.js): para ver la pose de nado de OTRO jugador.
    let dirNadador = null;
    if (process.env.MAR && process.env.NADADOR) {
        const u = dirMar();
        const e = [u[2], 0, -u[0]].map((x, i, a) => x / Math.hypot(...a));
        const d = u.map((x, i) => x + e[i] * (35 / planeta.radius)).map((x, i, a) => x / Math.hypot(...a));
        dirNadador = d;
        s = arranca(); await listo(PUERTO);
        const tn = await token('Nadador');
        await mata(s);
        const pj3 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
        const r = M.sueloEn(planeta, d) + 4;
        Object.assign(pj3.jugadores[tn], { systemId: INICIO, x: C[0] + d[0] * r, y: C[1] + d[1] * r, z: C[2] + d[2] * r, rotY: 0, rotX: 0 });
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj3));
    }
    // TIRADOR=1 (con BASE=1): otro piloto se baja junto a la base, a
    // TIRADOR_XZ (-6,80) de su marco local, y dispara con la pistola en la
    // mano (_companero_tirador.js): para ver el arma de OTRO jugador.
    let tirador = null;
    if (baseBanco && process.env.TIRADOR) {
        const T = require('../planet_terrain.js');
        const Puestos = require('../puestos.js');
        const xz = (process.env.TIRADOR_XZ || '-6,80').split(',').map(Number);
        // Su nave, posada 30 m mas afuera.
        const q = Puestos.aPlaneta(baseBanco, xz[0] - 30, 0, xz[1] + 10);
        const l = Math.hypot(q.x, q.y, q.z);
        const u = [q.x / l, q.y / l, q.z / l];
        s = arranca(); await listo(PUERTO);
        const tt = await token('Tirador');
        await mata(s);
        const pj7 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
        const K = baseBanco.planeta;
        const r = T.planetSurfaceRadius(u[0], u[1], u[2], K.radius, K.terrainSeed, K.seaLevel) + 4;
        Object.assign(pj7.jugadores[tt], { systemId: K.systemId, x: K.x + u[0] * r, y: K.y + u[1] * r, z: K.z + u[2] * r,
            rotY: 0, rotX: 0 });
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj7));
        tirador = xz;
    }
    // JINETE=1 (con DESIERTO=1): otro piloto aparca a ~60 m, desembarca y da
    // vueltas en speeder alrededor de un punto a 40 m (_companero_speeder.js):
    // para ver el speeder de OTRO jugador.
    let dirJinete = null;
    if (process.env.DESIERTO && process.env.JINETE) {
        const u = process.env.DESIERTO_DIR_USADA.split(',').map(Number);
        const e = [u[2], 0, -u[0]].map((x, i, a) => x / Math.hypot(...a));
        const dn = u.map((x, i) => x + e[i] * (60 / planeta.radius)).map((x, i, a) => x / Math.hypot(...a));
        dirJinete = u.map((x, i) => x + e[i] * (40 / planeta.radius)).map((x, i, a) => x / Math.hypot(...a));
        s = arranca(); await listo(PUERTO);
        const tj = await token('Jinete');
        await mata(s);
        const pj5 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
        const r = M.sueloEn(planeta, dn) + 25;
        Object.assign(pj5.jugadores[tj], { systemId: INICIO, x: C[0] + dn[0] * r, y: C[1] + dn[1] * r, z: C[2] + dn[2] * r, rotY: 0, rotX: 0 });
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj5));
    }
    // FORMACION=1: en el espacio abierto del inicio, con dos pilotos al lado
    // (_companero_formacion.js): "Escolta" vuela un circuito para ponerte en
    // formacion con ella, y "Ala" se pone en formacion contigo.
    const FORM_POS = [30000, 5000, 30000];
    if (process.env.FORMACION) {
        Object.assign(pj.jugadores[t], { systemId: INICIO, x: FORM_POS[0], y: FORM_POS[1], z: FORM_POS[2], rotY: 0, rotX: 0 });
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
        s = arranca(); await listo(PUERTO);
        const te = await token('Escolta');
        const ta = await token('Ala');
        await mata(s);
        const pj4 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
        Object.assign(pj4.jugadores[te], { systemId: INICIO, x: FORM_POS[0] + 120, y: FORM_POS[1], z: FORM_POS[2] + 200, rotY: 0, rotX: 0 });
        Object.assign(pj4.jugadores[ta], { systemId: INICIO, x: FORM_POS[0] - 150, y: FORM_POS[1] + 20, z: FORM_POS[2] - 60, rotY: 0, rotX: 0 });
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj4));
    }
    // VECINO=1: en el espacio abierto del inicio, con otra Freelancer flotando a
    // 45 m (_companero_cabina.js): su piloto mira, mueve palancas, sube el
    // asiento y pulsa botones. Para ver al piloto de OTRO jugador.
    if (process.env.VECINO) {
        Object.assign(pj.jugadores[t], { systemId: INICIO, x: FORM_POS[0], y: FORM_POS[1], z: FORM_POS[2], rotY: 0, rotX: 0 });
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
        s = arranca(); await listo(PUERTO);
        const tv = await token('Vecino');
        await mata(s);
        const pj5 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
        // COMERCIO=1: mas cerca (34 m: se comercia a menos de 50), y con algo
        // que intercambiar los dos: creditos, mineral, un botiquin y una caja
        // en cada bodega (client/tests/comercio_fotos.gd).
        const [dx, dz] = (process.env.COMERCIO || process.env.MISIONES) ? [30, 15] : [45, 25];
        Object.assign(pj5.jugadores[tv], { systemId: INICIO, x: FORM_POS[0] + dx, y: FORM_POS[1], z: FORM_POS[2] + dz,
            rotY: 0, rotX: 0 });
        if (process.env.COMERCIO) {
            Object.assign(pj5.jugadores[tv], { credits: 5200, cargoHold: { Feldespato: 0, Corindón: 8, 'Agua Pesada': 0, Piroxeno: 0 } });
            Object.assign(pj5.jugadores[t], { credits: 9400, cargoHold: { Feldespato: 14, Corindón: 0, 'Agua Pesada': 0, Piroxeno: 0 },
                inventario: { huecos: [{ id: 'botiquin', n: 3 }, { id: 'celula_energia', n: 36 }], equipado: { arma: 'pistola_ligera', cargador: 0 }, kit: true } });
            // Una caja en cada bodega, en su sitio de estiba (como c_caja_estiba).
            const siembra = `
                const Cajas = require('./cajas.js'); const Bodegas = require('./bodegas.js');
                for (const [tok, prod, talla] of [[process.argv[1], 'ref_feldespato', 'M'], [process.argv[2], 'componentes', 'M']]) {
                    const caja = { id: '_', talla, kg: 100, categoria: 'normal' };
                    const h = Bodegas.buscaHueco({ shipModel: 'scout' }, Cajas.enBodega(tok), caja);
                    Cajas.crea({ producto: prod, talla, token: tok, origen: process.argv[3] }, { tipo: 'bodega', token: tok,
                        x: h.x, y: h.y, z: h.z, giro: h.giro, zona: h.zona, amarrada: false, anclaje: null });
                }`;
            spawnSync(process.execPath, ['-e', siembra, tv, t, INICIO], { cwd: RAIZ, env: Object.assign({}, process.env, { NAVES_DATA: DATOS }) });
        }
        // MISIONES=1 (fase 4): un contenedor de Vecino flotando delante del
        // piloto, otro del piloto a 900 m (su GPS), y mineral para los dos
        // (Vecino pide escolta: _companero_cabina.js). client/tests/misiones_fotos.gd.
        if (process.env.MISIONES) {
            Object.assign(pj5.jugadores[tv], { credits: 6000, cargoHold: { Feldespato: 60, Corindón: 0, 'Agua Pesada': 0, Piroxeno: 12 } });
            Object.assign(pj5.jugadores[t], { credits: 9400 });
            const siembra = `
                const C = require('./contenedores.js'); const Cajas = require('./cajas.js');
                const [tv, t, x, y, z] = process.argv.slice(1);
                const caja = Cajas.crea({ producto: 'ref_piroxeno', token: tv }, { tipo: 'bodega', token: tv, x: 0, y: 0, z: 0 });
                C.deposito.creaAlMorir({ token: tv, name: 'Vecino', cargoHold: { Feldespato: 45, Corindón: 18 } }, [caja],
                    { systemId: process.argv[6], x: Number(x) - 8, y: Number(y) + 6, z: Number(z) + 55 });
                C.deposito.creaAlMorir({ token: t, name: 'PilotoCarga', cargoHold: { 'Agua Pesada': 22, Feldespato: 9 } }, [],
                    { systemId: process.argv[6], x: Number(x) + 700, y: Number(y) - 150, z: Number(z) + 560 });`;
            spawnSync(process.execPath, ['-e', siembra, tv, t, ...FORM_POS.map(String), INICIO], { cwd: RAIZ,
                env: Object.assign({}, process.env, { NAVES_DATA: DATOS }) });
        }
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj5));
    }
    // ESCUADRON=1 (con VECINO=1): "Kira", compañera de escuadron en el sistema
    // vecino del inicio (_companero_lejos.js); el vecino monta el escuadron (_companero_cabina.js).
    if (process.env.ESCUADRON) {
        process.env.ESCUADRON_SISTEMA = M.otroSistema();
        M.visita(DATOS, process.env.ESCUADRON_SISTEMA);
        s = arranca(); await listo(PUERTO);
        const tk = await token('Kira');
        await mata(s);
        const pj6 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
        Object.assign(pj6.jugadores[tk], { systemId: process.env.ESCUADRON_SISTEMA, x: 0, y: 20, z: 300, rotY: 0, rotX: 0 });
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj6));
    }
    // HANGAR_VECINOS=<n> (con CIUDAD=1): otros n pilotos llegan a la vez sobre el mismo pozo (a 60, 80... m), piden
    // aterrizar, guardan la nave y la sacan (_companero_hangar.js). Para client/tests/hangar_varios_real.gd.
    const vecinosHangar = [];
    if (process.env.CIUDAD && process.env.HANGAR_VECINOS) {
        const ci = M.ciudad(planeta);
        s = arranca(); await listo(PUERTO);
        for (let i = 0; i < Number(process.env.HANGAR_VECINOS); i++) vecinosHangar.push(await token('Vecino_Hangar_' + (i + 1)));
        await mata(s);
        const pjh = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
        vecinosHangar.forEach((tv, i) => {
            const r = ci.deckRadius + 60 + 20 * i;
            Object.assign(pjh.jugadores[tv], { systemId: INICIO, x: C[0] + ci.nx * r, y: C[1] + ci.ny * r, z: C[2] + ci.nz * r,
                rotY: 0, rotX: 0 });
        });
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pjh));
    }
    s = arranca(); await listo(PUERTO);
    const companeros = [];
    vecinosHangar.forEach((tv, i) => {
        companeros.push(spawn(process.execPath, [path.join(__dirname, '_companero_hangar.js'),
            'ws://127.0.0.1:' + PUERTO, 'Vecino_Hangar_' + (i + 1), String(15 + 5 * i)], { stdio: 'ignore' }));
    });
    if (process.env.ESCUADRON) {
        companeros.push(spawn(process.execPath, [path.join(__dirname, '_companero_lejos.js'),
            'ws://127.0.0.1:' + PUERTO, 'Kira'], { stdio: 'ignore' }));
    }
    if (process.env.VECINO) {
        companeros.push(spawn(process.execPath, [path.join(__dirname, '_companero_cabina.js'),
            'ws://127.0.0.1:' + PUERTO, 'Vecino'], { stdio: 'ignore' }));
    }
    if (process.env.FORMACION) {
        for (const [nom, papel] of [['Escolta', 'guia'], ['Ala', 'ala']]) {
            companeros.push(spawn(process.execPath, [path.join(__dirname, '_companero_formacion.js'),
                'ws://127.0.0.1:' + PUERTO, nom, papel], { stdio: 'ignore' }));
        }
    }
    if (dirJinete) {
        companero = spawn(process.execPath, [path.join(__dirname, '_companero_speeder.js'),
            'ws://127.0.0.1:' + PUERTO, 'Jinete', dirJinete.join(',')], { stdio: 'ignore' });
    }
    if (tirador) {
        companero = spawn(process.execPath, [path.join(__dirname, '_companero_tirador.js'),
            'ws://127.0.0.1:' + PUERTO, 'Tirador', JSON.stringify(baseBanco), tirador.join(',')],
            { stdio: ['ignore', 'inherit', 'inherit'] });
    }
    if (dirNadador) {
        companero = spawn(process.execPath, [path.join(__dirname, '_companero_nadador.js'),
            'ws://127.0.0.1:' + PUERTO, 'Nadador', dirNadador.join(',')], { stdio: 'ignore' });
    }
    if (process.env.ESTACION && process.env.COMPANERO) {
        companero = spawn(process.execPath, [path.join(__dirname, '_companero_estacion.js'),
            'ws://127.0.0.1:' + PUERTO, 'Companero'], { stdio: 'ignore' });
    }
    const args = ['--path', CLIENTE, '--script', 'tests/' + (process.env.SCRIPT || 'carga_juego_real') + '.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, {
            NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, PILOTO: 'PilotoCarga', PUESTO_ID: puesto.id,
        }),
        // JUGAR=1: para jugarla a mano (SCRIPT=estacion_jugar), hasta 3 horas.
        encoding: 'utf8', timeout: process.env.JUGAR ? 3 * 3600 * 1000 : 360000,
    });
    const salida = (r.stdout || '') + (r.stderr || '');
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|medida|SCRIPT ERROR|ERROR/.test(x)).join('\n'));
    if (companero) companero.kill();
    for (const c of companeros) c.kill();
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    process.exit(r.status === 0 ? 0 : 1);
})();
