/**
 * LOS SISTEMAS NUEVOS SE PREPARAN FUERA DEL HILO DEL JUEGO
 *
 * Cargar un sistema que nadie habia visitado (cargaSistema en server.js)
 * paraba el servidor ENTERO de 2 a 4,5 s: lo mas caro son las ciudades y los
 * puestos/pueblos de cada planeta (Puestos.generaPuestos mide el relieve en
 * miles de sitios). Todos los pilotos, en cualquier sistema, se quedaban
 * congelados mientras tanto (tests/arbitro_rendimiento.js, fase SALTOS).
 *
 * Eso es puro y determinista (solo depende de la semilla del sistema), asi
 * que se calcula en hilos aparte (worker_threads) en cuanto alguien pide el
 * salto: los segundos de carga del motor de salto sobran. Tambien las bases
 * (nacen al azar, alli igual que aqui) y los circuitos de carreras, que las
 * esquivan. Al llegar, initSistema toma lo ya calculado (toma, y
 * BasesMundo/CarrerasMundo.adopta) en vez de calcularlo; si no esta (no se
 * pidio, fallo el hilo, NAVES_SIN_GENERADOR=1), se calcula como siempre.
 * Mismo codigo y mismas entradas: el mismo resultado (tests/generador_sistemas.js
 * lo compara con el de siempre). La nave espera en el tunel de salto
 * mientras su sistema este a medias (juego/salto.js).
 *
 *     Generador.pide(sysId)            empieza a prepararlo (si hace falta)
 *     Generador.pendiente(sysId)       true mientras un hilo trabaja en el
 *     Generador.toma(sysId, planetId)  {cities, puestos, bases, carreras} ya hechos, o null
 */
const { Worker, isMainThread, parentPort } = require('worker_threads');

/**
 * El planeta tal como lo ve generaPuestos: los campos que initSistema le pone
 * a la entidad antes de llamarlo (server.js). Lo usan el hilo y el banco.
 */
function planetaDe(ent, sysId) {
    return {
        id: ent.id, name: ent.name, systemId: sysId, x: ent.x, y: ent.y, z: ent.z,
        isNPC: true, entityType: ent.type,
        radius: ent.radius || 350.0,
        terrainSeed: ent.terrainSeed !== undefined ? ent.terrainSeed : 0.0,
        planetType: ent.planetType || 'terrestrial',
        seaLevel: ent.seaLevel !== undefined ? ent.seaLevel : 0.0,
        biomasExtra: !!ent.biomasExtra,
        luna: !!ent.luna,
        orbita: ent.orbita || null,
        perfil: ent.perfil || null,
    };
}

/** Lo caro de un sistema: {planetId: {cities, puestos}} de sus planetas con suelo. */
function calcula(sysId) {
    const Galaxia = require('./galaxia');
    const Receta = require('./receta_planeta');
    const Cities = require('./planet_cities');
    const Puestos = require('./puestos');
    const Terrain = require('./planet_terrain');
    const CarrerasMundo = require('./carreras_mundo');
    const BasesMundo = require('./bases_mundo');
    const out = {};
    const def = Galaxia.definicion(sysId);
    for (const ent of def ? def.entities : []) {
        if (ent.type !== 'planet') continue;
        Receta.expande(ent);
        const p = planetaDe(ent, sysId);
        if (Terrain.forma(p.terrainSeed) === 'gas') continue;
        p.cities = Cities.generateCities({ id: ent.id, radius: p.radius, terrainSeed: p.terrainSeed,
            seaLevel: p.seaLevel, planetType: p.planetType, luna: p.luna });
        const puestos = Puestos.generaPuestos(p, p.cities, Cities.generateDeposits(p));
        // El relieve (no enumerable) y el plano de cada pueblo no viajan solos (Puestos.adopta).
        out[ent.id] = { cities: p.cities, puestos, ocultos: puestos.map((q) => Puestos.oculto(q)) };
        // Las bases (solo en los aridos; nacen al azar, aqui igual que alli) y
        // despues los circuitos de carreras, que las esquivan. Sin casas: en
        // un sistema que nadie ha visitado no hay. Al llegar, BasesMundo.adopta
        // y CarrerasMundo.adopta (initSistema).
        p.puestos = puestos;
        // Los caminos (caminos.js): con las ruinas, como en initSistema. CaminosMundo.prepara los adopta.
        p.pois = Cities.generatePOIs(p, puestos);
        out[ent.id].caminos = require('./caminos_mundo').prepara(p);
        // Las maravillas (maravillas.js), tras los caminos y antes de las bases, como en initSistema.
        p.maravillas = require('./maravillas').genera(p);
        out[ent.id].maravillas = p.maravillas;
        // Las terminales de viajeros, como en initSistema (y lo que nace despues las esquiva).
        p.terminales = Puestos.generaTerminales(p, p.cities, puestos, p.pois, p.maravillas);
        out[ent.id].terminales = p.terminales;
        out[ent.id].ocultosTerminales = p.terminales.map((q) => Puestos.oculto(q));
        p.houses = [];
        p.bases = BasesMundo.prepara(p);
        out[ent.id].bases = { bases: p.bases, seq: (BasesMundo._estado()[ent.id] || {}).seq || 0,
            planos: p.bases.map((b) => BasesMundo.plano(b)) };
        const circuitos = CarrerasMundo.prepara(p);
        out[ent.id].carreras = { circuitos, seq: CarrerasMundo._estado()[ent.id].seq,
            planos: circuitos.map((c) => CarrerasMundo.plano(c)) };
    }
    return out;
}

if (!isMainThread && parentPort) {
    parentPort.on('message', ({ sysId }) => {
        const t0 = Date.now();
        try {
            parentPort.postMessage({ sysId, out: calcula(sysId), ms: Date.now() - t0 });
        } catch (e) {
            parentPort.postMessage({ sysId, error: String(e && e.stack || e) });
        }
    });
}

// ------------------------------------------------------------ hilo del juego

const apagado = () => process.env.NAVES_SIN_GENERADOR === '1';
// Unos cuantos hilos: si saltan varios a la vez a sistemas distintos, cada uno
// se prepara a la par (dejando un nucleo para el juego). NAVES_GENERADOR_HILOS cambia cuantos.
const N_HILOS = Math.max(1, Number(process.env.NAVES_GENERADOR_HILOS)
    || Math.min(3, (require('os').cpus() || []).length - 1));
const hilos = [];              // [{w, cuantos}]
const listos = new Map();      // sysId -> {t, out: {planetId: {cities, puestos, ocultos, bases, carreras}}}
// Lo preparado para un salto que no se hizo (cancelado, sin palanca) no se
// guarda para siempre: son varios MB por sistema, y pedir saltos y cancelarlos
// en bucle llenaria la memoria. Caduca, y nunca hay mas de LISTOS_MAX.
const LISTOS_MS = 3 * 60 * 1000;
const LISTOS_MAX = 8;

function poda(ahora = Date.now()) {
    for (const [id, l] of listos) if (ahora - l.t > LISTOS_MS) listos.delete(id);
    while (listos.size > LISTOS_MAX) listos.delete(listos.keys().next().value);
}
const pendientes = new Map();  // sysId -> el hilo que lo prepara

function arrancaHilo() {
    const h = { w: new Worker(__filename), cuantos: 0 };
    h.w.unref();
    h.w.on('message', (m) => {
        pendientes.delete(m.sysId);
        h.cuantos--;
        if (m.error) { console.log(`[GALAXIA] el generador fallo con ${m.sysId}: se hara en el hilo del juego
${m.error}`); return; }
        listos.set(m.sysId, { t: Date.now(), out: m.out });
        poda();
        console.log(`[GALAXIA] ${m.sysId} preparado fuera del hilo del juego en ${m.ms} ms`);
    });
    const muere = (e) => {
        if (e) console.log('[GALAXIA] un hilo del generador se ha caido: ' + (e.message || e));
        const i = hilos.indexOf(h);
        if (i >= 0) hilos.splice(i, 1);
        // Lo que tenia a medias se hara en el hilo del juego al llegar.
        for (const [id, quien] of pendientes) if (quien === h) pendientes.delete(id);
    };
    h.w.on('error', muere);
    h.w.on('exit', () => muere());
    hilos.push(h);
    return h;
}

function pide(sysId) {
    if (!isMainThread || apagado() || typeof sysId !== 'string') return;
    poda();
    if (listos.has(sysId) || pendientes.has(sysId)) return;
    let h = hilos.find((x) => x.cuantos === 0);
    if (!h) h = hilos.length < N_HILOS ? arrancaHilo() : hilos.reduce((a, b) => (b.cuantos < a.cuantos ? b : a));
    h.cuantos++;
    pendientes.set(sysId, h);
    h.w.postMessage({ sysId });
}

function pendiente(sysId) {
    return pendientes.has(sysId);
}

function toma(sysId, planetId) {
    const l = listos.get(sysId);
    const s = l && l.out;
    if (!s || !s[planetId]) return null;
    const r = s[planetId];
    const Puestos = require('./puestos');
    (r.puestos || []).forEach((q, i) => Puestos.adopta(q, r.ocultos && r.ocultos[i]));
    (r.terminales || []).forEach((q, i) => Puestos.adopta(q, r.ocultosTerminales && r.ocultosTerminales[i]));
    delete s[planetId];
    if (!Object.keys(s).length) listos.delete(sysId);
    return r;
}

/** Lo ya preparado de un sistema que al final se cargo (o no hara falta): fuera. */
function olvida(sysId) {
    listos.delete(sysId);
}

module.exports = { pide, pendiente, toma, olvida, calcula, planetaDe };
