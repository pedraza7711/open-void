// ============================================================
//  LA GALAXIA
//
//  Una rejilla infinita de celdas de un año luz. En cada celda hay o no hay
//  una estrella, y eso -y todo lo que la estrella tiene: nombre, seguridad,
//  estacion, planetas, cinturon, piratas- sale de un numero: la semilla de la
//  galaxia mezclada con las coordenadas. Nada se guarda; se calcula cuando
//  alguien lo mira (el mapa) o va (el salto).
//
//  Desde el wipe del 15/10/2026 no hay nucleo hecho a mano: TODO sistema sale
//  de aqui. La celda (0, 0) siempre tiene estrella: es el sistema de INICIO,
//  donde nace todo piloto (SISTEMA_INICIO).
//
//  Este modulo es PURO: no conoce las naves ni el bucle. server.js le pide
//  la definicion de un sistema (con el mismo formato que SOLAR_SYSTEMS) y
//  la carga. Asi se puede probar todo aqui sin levantar nada.
// ============================================================

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const { DATA } = require('./rutas');
const Receta = require('./receta_planeta');
const Terrain = require('./planet_terrain');

const SEMILLA_GALAXIA = 20261003;
// Probabilidad de que una celda tenga estrella.
const DENSIDAD = 0.18;
// Alcance del motor de salto, en años luz.
const RANGO_SALTO = 4.0;
// Radio del mapa que se manda al cliente.
const RADIO_MAPA = 14.0;

// Sin nucleo desde el wipe del 15/10/2026 (se queda vacio para quien lo
// recorra). El sistema de inicio es el generado de la celda (0, 0).
const NUCLEO = {};
const CELDA_NUCLEO = {};
const SISTEMA_INICIO = 'G0_0';

// --- Azar determinista ---

// Mezcla en SECUENCIA: cada entrada entra y se revuelve antes de la
// siguiente, asi que el orden y el signo cuentan. La primera version hacia
// XOR de x*A con y*B y daba el MISMO sistema en celdas opuestas -G-1_3 y
// G1_-3, mismo nombre y mismos planetas-; lo cazo el listado de destinos.
function revuelve(h) {
    h = Math.imul(h ^ (h >>> 16), 0x85ebca6b) >>> 0;
    h = Math.imul(h ^ (h >>> 13), 0xc2b2ae35) >>> 0;
    return (h ^ (h >>> 16)) >>> 0;
}

function mezcla(x, y, extra) {
    let h = revuelve(SEMILLA_GALAXIA >>> 0);
    h = revuelve((h ^ (x | 0)) >>> 0);
    h = revuelve((h + 0x9e3779b9 ^ (y | 0)) >>> 0);
    h = revuelve((h + 0x7f4a7c15 ^ (extra | 0)) >>> 0);
    return h;
}

const azar = (semilla) => Receta.mulberry32(semilla);

// --- Identificadores ---
// Un sistema generado se llama G<x>_<y>: el id dice donde esta, y con el id
// basta para volver a generarlo igual (tras un reinicio, desde un contrato
// guardado, desde la ficha de un piloto).

function idDe(x, y) {
    return CELDA_NUCLEO[x + ',' + y] || `G${x}_${y}`;
}

function celdaDe(id) {
    if (NUCLEO[id]) return { x: NUCLEO[id].x, y: NUCLEO[id].y };
    const m = /^G(-?\d+)_(-?\d+)$/.exec(String(id || ''));
    if (!m) return null;
    const x = Number(m[1]), y = Number(m[2]);
    if (!Number.isSafeInteger(x) || !Number.isSafeInteger(y) || Math.abs(x) > 1e6 || Math.abs(y) > 1e6) return null;
    return { x, y };
}

// --- Estrellas ---

const TIPOS_ESTRELLA = [['amarilla', 5], ['naranja', 4], ['roja', 4], ['blanca', 2], ['azul', 1]];

const SILABAS = ['al', 'be', 'cor', 'den', 'es', 'far', 'gal', 'hel', 'ix', 'jor',
    'ka', 'lun', 'mer', 'nor', 'os', 'pra', 'quin', 'ras', 'sol', 'tal', 'ur', 'vex', 'yor', 'zen'];
const SUFIJOS = ['', '', '', ' Prime', ' Menor', ' Mayor', ' Lejana'];

function nombreSistema(rnd) {
    const n = 2 + Math.floor(rnd() * 2);
    let s = '';
    for (let i = 0; i < n; i++) s += SILABAS[Math.floor(rnd() * SILABAS.length)];
    s = s[0].toUpperCase() + s.slice(1);
    return s + SUFIJOS[Math.floor(rnd() * SUFIJOS.length)];
}

function elige(rnd, pares) {
    const total = pares.reduce((a, [, w]) => a + w, 0);
    let t = rnd() * total;
    for (const [v, w] of pares) { if ((t -= w) < 0) return v; }
    return pares[pares.length - 1][0];
}

/**
 * La estrella de una celda, o null si esta vacia. `x`, `y` son la posicion en
 * el mapa (la celda mas un desplazamiento dentro de ella).
 */
function estrella(cx, cy) {
    const nucleo = CELDA_NUCLEO[cx + ',' + cy];
    const inicio = cx === 0 && cy === 0;
    const rnd = azar(mezcla(cx, cy, 1));
    const hay = rnd() < DENSIDAD;
    if (!nucleo && !hay && !inicio) return null;
    // La de inicio, en el centro de su celda.
    const fx = nucleo || inicio ? 0.5 : 0.15 + 0.7 * rnd();
    const fy = nucleo || inicio ? 0.5 : 0.15 + 0.7 * rnd();
    const dist = Math.hypot(cx, cy);
    // La seguridad cae con la distancia al nucleo: 1,0 hasta 3 años luz, 0
    // a partir de 23. Con algo de azar para que no sea un anillo perfecto.
    let seguridad = 1 - (dist - 3) / 20 + (rnd() - 0.5) * 0.2;
    seguridad = Math.round(Math.max(0, Math.min(1, seguridad)) * 10) / 10;
    return {
        id: idDe(cx, cy),
        nombre: nucleo ? null : nombreSistema(rnd),
        nucleo: !!nucleo,
        x: cx + fx,
        y: cy + fy,
        celda: { x: cx, y: cy },
        seguridad,
        tipo: elige(rnd, TIPOS_ESTRELLA),
    };
}

/** Las estrellas a menos de `radio` años luz de (x, y). */
function estrellasCerca(x, y, radio) {
    const out = [];
    const r = Math.ceil(radio) + 1;
    for (let cx = Math.floor(x) - r; cx <= Math.floor(x) + r; cx++) {
        for (let cy = Math.floor(y) - r; cy <= Math.floor(y) + r; cy++) {
            const e = estrella(cx, cy);
            if (e && Math.hypot(e.x - x, e.y - y) <= radio) out.push(e);
        }
    }
    return out;
}

/** Estrella de un id de sistema (del nucleo o generado), o null si no existe. */
function estrellaDe(id) {
    const c = celdaDe(id);
    if (!c) return null;
    const e = estrella(c.x, c.y);
    return e && e.id === id ? e : null;
}

function distancia(idA, idB) {
    const a = estrellaDe(idA), b = estrellaDe(idB);
    if (!a || !b) return Infinity;
    return Math.hypot(a.x - b.x, a.y - b.y);
}

// LA ESTRELLA DE DESTINO EN EL CIELO. El mapa es plano, pero el salto se hace
// apuntando el morro hacia la estrella (salto.js): cada estrella tiene una
// altura sobre el plano de la galaxia (+-ALTURA_MAX años luz, por su celda)
// para que no esten todas en el horizonte. Del mapa al mundo: +x del mapa es
// +x del mundo, +y del mapa es -z del mundo (el "norte" del mapa) y la
// altura es +y. De A a B sale lo contrario que de B a A.
const ALTURA_MAX = 0.5;

function alturaDe(e) {
    const c = e.celda || { x: Math.floor(e.x), y: Math.floor(e.y) };
    return ((mezcla(c.x, c.y, 7) / 4294967296) * 2 - 1) * ALTURA_MAX;
}

/** Hacia donde queda la estrella `idB` vista desde el sistema `idA` (unitario), o null. */
function direccion(idA, idB) {
    const a = estrellaDe(idA), b = estrellaDe(idB);
    if (!a || !b) return null;
    const v = { x: b.x - a.x, y: alturaDe(b) - alturaDe(a), z: -(b.y - a.y) };
    const n = Math.hypot(v.x, v.y, v.z);
    if (!(n > 1e-9)) return null;
    return { x: v.x / n, y: v.y / n, z: v.z / n };
}

// --- Colocacion de los planetas ---
//
// Tres reglas, todas sacadas de algo que ya se pago en este juego:
//   - PRECISION: toda la superficie -y la atmosfera por la que se vuela-
//     por debajo de 64 km del origen. El cliente no tiene origen flotante, y
//     por encima de 65,5 km un float de 32 bits pasa a pasos de 7,8 mm.
//   - LA ESTACION Y LA LLEGADA, FUERA: el origen (estacion, punto de
//     llegada) queda fuera del techo de vuelo atmosferico de todo planeta.
//   - EL CIELO: desde la superficie de un planeta, ningun otro ocupa mas de
//     20 grados de radio. A 60 km, Rens VI tapaba 40 grados del cielo de
//     Luuman V y lo dominaba entero.
const LIMITE_ORIGEN = 64000;
const CONCHA = 1.14;           // atmosfera visible: 7950 / 7000
const TECHO_ATMOSFERA = 3200;  // server.js, ATMO_CEILING
const HOLGURA_ORIGEN = 3000;
const SENO_CIELO = Math.sin(20 * Math.PI / 180);

// La concha de la atmosfera (la visible, la que hay que dejar fuera). Hasta
// 21 km es R * CONCHA, lo de siempre (y con la MISMA cuenta, para no mover ni
// un metro un sistema ya generado). Por encima tiene tope, como las capas del
// cliente (ShipController.capa): la de Rens VI, 2,94 km sobre el radio.
const RELIEVE_RADIO = 21000;
function concha(R) {
    return R <= RELIEVE_RADIO ? R * CONCHA : R + (CONCHA - 1) * RELIEVE_RADIO;
}

// Sistemas con PLANETA GIGANTE (generacion 2). El gigante va el primero, con
// la superficie entre ~9 y ~39 km por debajo de la estacion (como Brumal
// Magna): se llega en un momento y llena medio cielo. Los demas planetas solo
// si caben con su cara lejana a menos de LIMITE_LEJANO del origen, que es el
// alcance de la camara (CameraOrbit.far = 150 km): con el Godot de doble
// precision ya no hay limite de 64 km, pero un planeta mas alla no se veria
// desde la estacion. Y la regla del cielo sigue: desde un planeta pequeño el
// gigante no pasa de 20 grados, asi que con gigantes de mas de ~60 km casi
// nunca cabe otro.
const GIGANTE_HOLGURA = 30000;
const LIMITE_LEJANO = 150000;

// --- Planeta principal y lunas (wipe del 15/10/2026) ---
//
// Cada sistema: UN planeta de 70-100 km (receta_planeta.RADIOS) con su
// superficie entre ~9 y ~39 km por debajo de la estacion (como Brumal Magna:
// se llega en un momento y llena medio cielo), y de 0 a 2 LUNAS de 35-50 km
// alrededor. Una luna se ve desde la superficie del planeta con un radio de
// entre LUNA_CIELO[0] y [1] grados: grande en el cielo, pero sin taparlo.
// Nada de limite de 64 km: el cliente es de doble precision y las camaras
// llegan lejos (CameraOrbit.far).
const LUNA_CIELO = [12, 25];
const PROB_LUNAS = [0.4, 0.4, 0.2];      // 0, 1 o 2 lunas
const GIGANTE_MIN = 70000, GIGANTE_MAX = 100000;

// El planeta principal: superficie entre 9 y 39 km bajo la estacion.
function colocaPrincipal(R, rnd) {
    const z = rnd() * 2 - 1, a = rnd() * Math.PI * 2, rr = Math.sqrt(1 - z * z);
    const d = concha(R) + TECHO_ATMOSFERA + HOLGURA_ORIGEN + GIGANTE_HOLGURA * rnd();
    return [Math.round(rr * Math.cos(a) * d / 100) * 100, Math.round(z * d / 100) * 100,
        Math.round(rr * Math.sin(a) * d / 100) * 100];
}

// Una luna de radio Rm alrededor del planeta (centro P, radio R). null si no cabe.
function colocaLuna(P, R, Rm, puestas, rnd) {
    for (let intento = 0; intento < 200; intento++) {
        const ang = (LUNA_CIELO[0] + (LUNA_CIELO[1] - LUNA_CIELO[0]) * rnd()) * Math.PI / 180;
        const D = R + Rm / Math.sin(ang);
        const z = rnd() * 2 - 1, a = rnd() * Math.PI * 2, rr = Math.sqrt(1 - z * z);
        const c = [Math.round((P[0] + rr * Math.cos(a) * D) / 100) * 100, Math.round((P[1] + z * D) / 100) * 100,
            Math.round((P[2] + rr * Math.sin(a) * D) / 100) * 100];
        // La estacion (el origen) fuera de su atmosfera y de su techo de vuelo.
        if (Math.hypot(c[0], c[1], c[2]) - concha(Rm) - TECHO_ATMOSFERA < HOLGURA_ORIGEN) continue;
        // Ni pegada ni encima de otra luna, y sin taparse una a otra el cielo.
        let vale = true;
        for (const o of puestas) {
            const sep = Math.hypot(c[0] - o.c[0], c[1] - o.c[1], c[2] - o.c[2]);
            if (sep < concha(Rm) + concha(o.R) + 2 * TECHO_ATMOSFERA
                || o.R / (sep - Rm) > Math.sin(LUNA_CIELO[1] * Math.PI / 180)
                || Rm / (sep - o.R) > Math.sin(LUNA_CIELO[1] * Math.PI / 180)) { vale = false; break; }
        }
        if (vale) return c;
    }
    return null;
}

// --- Contenido ---

const MENAS_ALTA = [['Veldspar', 5], ['Scordite', 4], ['Pyroxeres', 1]];
const MENAS_BAJA = [['Pyroxeres', 4], ['Agua Pesada', 3], ['Scordite', 2]];

/**
 * La definicion de un sistema generado, con el MISMO formato que las de
 * SOLAR_SYSTEMS (server.js): nombre, seguridad y entidades. Los planetas van
 * con `receta`, que Receta.expande completa al cargarse. null si el id no es
 * de una estrella que exista (o es del nucleo, que ya esta escrito a mano).
 */
function definicion(id) {
    const e = estrellaDe(id);
    if (!e || e.nucleo) return null;
    const rnd = azar(mezcla(e.celda.x, e.celda.y, 2));
    const sec = e.seguridad;
    const nombre = e.nombre;
    const entidades = [];

    entidades.push({ id: `station_${id}`, name: `🛰️ Estación ${nombre}`, type: 'station',
        x: 0, y: 30, z: -120, maxShield: 1000 + Math.round(sec * 500) });

    // El planeta principal: su receta manda (tambien el radio, 70-100 km).
    // Puede ser un gigante gaseoso: entonces sus lunas son las que se pisan.
    const rp = Receta.receta(mezcla(e.celda.x, e.celda.y, 100));
    const R = rp.radius;
    const P = colocaPrincipal(R, rnd);
    entidades.push({ id: `planet_${id}_1`, type: 'planet', receta: rp.semilla, x: P[0], y: P[1], z: P[2] });

    // Las lunas: rocosas (nunca gaseosas), de 35 a 50 km.
    let t = rnd(), nLunas = 0;
    while (nLunas < PROB_LUNAS.length - 1 && t >= PROB_LUNAS[nLunas]) { t -= PROB_LUNAS[nLunas]; nLunas++; }
    const puestas = [];
    for (let k = 0; k < nLunas; k++) {
        let rl = null;
        for (let v = 0; v < 8; v++) {
            const r = Receta.receta(mezcla(e.celda.x, e.celda.y, 200 + k * 10 + v));
            if (r.familia !== 'gaseoso') { rl = r; break; }
        }
        if (!rl) continue;
        const Rm = Receta.RADIOS_LUNA[Math.floor(rnd() * Receta.RADIOS_LUNA.length)];
        const c = colocaLuna(P, R, Rm, puestas, rnd);
        if (!c) continue;
        puestas.push({ c, R: Rm });
        entidades.push({ id: `planet_${id}_l${k + 1}`, type: 'planet', receta: rl.semilla, radius: Rm,
            luna: true, orbita: `planet_${id}_1`, x: c[0], y: c[1], z: c[2] });
    }

    // Cinturon de asteroides cerca de la estacion, mas rico cuanto mas lejos
    // del nucleo: la recompensa de ir a donde hay piratas.
    if (rnd() < 0.7) {
        const nAst = 3 + Math.floor(rnd() * 4);
        const tabla = sec >= 0.5 ? MENAS_ALTA : MENAS_BAJA;
        for (let k = 0; k < nAst; k++) {
            const mena = elige(rnd, tabla);
            const cant = Math.round((250 + rnd() * 250) * (1.6 - sec * 0.6) / 10) * 10;
            const a = rnd() * Math.PI * 2, d = 60 + rnd() * 110;
            entidades.push({ id: `ast_${id}_${k + 1}`, name: `🪨 Asteroide de ${mena}`, type: 'asteroid',
                oreType: mena, oreAmount: cant, maxOre: cant,
                x: Math.round(Math.cos(a) * d), y: Math.round((rnd() - 0.5) * 40), z: Math.round(Math.sin(a) * d) + 200 });
        }
    }

    // Piratas: mas cuanto menos seguro. Guardia solo donde la ley llega.
    const piratas = Math.round((1 - sec) * 3 + rnd() * 0.6);
    for (let k = 0; k < piratas; k++) {
        const fuerte = rnd() < 0.3 + (1 - sec) * 0.3;
        const mena = elige(rnd, MENAS_BAJA);
        const a = rnd() * Math.PI * 2, d = 900 + rnd() * 900;
        entidades.push({ id: `npc_${id}_p${k + 1}`, name: fuerte ? '☠️ Crucero Pirata' : '🏴‍☠️ Drone Pirata',
            type: 'npc', faccion: 'pirata', bounty: fuerte ? 450 : 180, lootOre: mena, lootAmount: fuerte ? 18 : 10,
            maxShield: fuerte ? 350 : 120,
            x: Math.round(Math.cos(a) * d), y: Math.round((rnd() - 0.5) * 200), z: Math.round(Math.sin(a) * d) });
    }
    if (sec >= 0.5) {
        entidades.push({ id: `npc_${id}_g1`, name: `🛡️ Patrulla de ${nombre}`, type: 'npc', faccion: 'guardia',
            maxShield: 300, x: 250, y: 20, z: -350 });
    }

    return {
        name: `${nombre} (Seguridad ${sec.toFixed(1)})`,
        security: sec,
        generado: true,
        galaxia: { x: e.x, y: e.y },
        // Donde aparece quien llega de un salto: junto a la estacion, fuera de
        // toda atmosfera (colocaPrincipal y colocaLuna lo garantizan).
        llegada: { x: 0, y: 20, z: 160 },
        entities: entidades,
    };
}

// --- Los visitados ---
//
// Un sistema generado, una vez cargado, no se descarga: hay cosas guardadas
// que apuntan a el (la ficha de un piloto, un contrato, una caja, una casa,
// los yacimientos). Se apunta aqui y al arrancar se vuelve a cargar, antes
// de que nadie pregunte por el.

const ARCHIVO = path.join(DATA, 'galaxia.json');

// Generacion con la que se crean los sistemas que nadie ha visitado todavia.
// 1: la de siempre. 2: algunos sistemas con planeta gigante (sorteoGigante).
// 3: todos los que puedan llevarlo (un rocoso de forma normal, sin gaseoso).
// Cada visitado guarda la suya en `generacion` del archivo; los apuntados
// antes de que existiera el campo son de la 1, y se regeneran igual que
// cuando se visitaron (tienen casas, contratos y cajas apuntando a ellos).
// 4: el wipe del 15/10/2026 (planeta principal de 70-100 km y lunas). Los
// visitados de antes se borraron con el wipe; generacionDe queda por los
// bancos y los que guardan el numero.
const GENERACION = 4;

let _archivo = null;
function leeArchivo() {
    if (_archivo) return _archivo;
    let d = {};
    try { d = JSON.parse(fs.readFileSync(ARCHIVO, 'utf8')); } catch (e) { d = {}; }
    const lista = Array.isArray(d.visitados) ? d.visitados.filter((id) => estrellaDe(id) && !NUCLEO[id]) : [];
    const gen = {};
    for (const id of lista) gen[id] = (d.generacion && Number.isInteger(d.generacion[id])) ? d.generacion[id] : 1;
    _archivo = { lista, gen };
    return _archivo;
}

function visitados() {
    return leeArchivo().lista.slice();
}

/** La generacion de un sistema: la guardada si se visito, la actual si no. */
function generacionDe(id) {
    const a = leeArchivo();
    return Object.prototype.hasOwnProperty.call(a.gen, id) ? a.gen[id] : GENERACION;
}

function anotaVisitado(id) {
    const a = leeArchivo();
    if (a.lista.includes(id)) return;
    a.lista.push(id);
    a.gen[id] = GENERACION;
    fs.mkdirSync(path.dirname(ARCHIVO), { recursive: true });
    fs.writeFileSync(ARCHIVO, JSON.stringify({ version: 2, visitados: a.lista, generacion: a.gen }, null, 1));
}

/** Para los bancos: olvida lo leido del archivo. */
function releeVisitados() { _archivo = null; _conGas.clear(); }

/**
 * ¿Tiene ese sistema un gigante gaseoso? Es la "gasolinera" del mapa: alli
 * hay refinerias flotantes y Helio-3 para alargar el salto (gas.js). Se
 * cachea: la definicion es pura, siempre da lo mismo.
 */
const _conGas = new Map();
function conGaseoso(def) {
    return !!def && def.entities.some((e) => e.type === 'planet' && e.receta !== undefined && !e.luna
        && Receta.receta(e.receta).familia === 'gaseoso');
}
function tieneGaseoso(id) {
    if (_conGas.has(id)) return _conGas.get(id);
    const si = conGaseoso(definicion(id));
    _conGas.set(id, si);
    return si;
}

/** Lo que se manda al cliente para pintar el mapa alrededor de un sistema. */
/** Una estrella tal como la pinta el mapa F4, vista desde `c`. */
function entradaMapa(e, c, nombres) {
    return {
        id: e.id,
        nombre: e.nucleo ? (nombres[e.id] || e.id) : e.nombre,
        x: Math.round(e.x * 1000) / 1000,
        y: Math.round(e.y * 1000) / 1000,
        seguridad: e.seguridad,
        tipo: e.tipo,
        nucleo: e.nucleo,
        distancia: Math.round(Math.hypot(e.x - c.x, e.y - c.y) * 100) / 100,
        gas: e.nucleo ? undefined : (tieneGaseoso(e.id) || undefined),
    };
}

function mapaDesde(id, nombres) {
    const c = estrellaDe(id);
    if (!c) return null;
    const estrellas = estrellasCerca(c.x, c.y, RADIO_MAPA).map((e) => entradaMapa(e, c, nombres));
    return { centro: id, x: c.x, y: c.y, rango: Ajustes.valor('salto_alcance'), radio: RADIO_MAPA, estrellas };
}

module.exports = {
    SEMILLA_GALAXIA, DENSIDAD, RANGO_SALTO, RADIO_MAPA, NUCLEO, SISTEMA_INICIO, LIMITE_ORIGEN, SENO_CIELO, CONCHA,
    TECHO_ATMOSFERA, HOLGURA_ORIGEN, GENERACION, GIGANTE_MIN, GIGANTE_MAX, LIMITE_LEJANO, LUNA_CIELO,
    concha, generacionDe, releeVisitados,
    idDe, celdaDe, estrella, estrellasCerca, estrellaDe, distancia, direccion, definicion,
    visitados, anotaVisitado, mapaDesde, entradaMapa, tieneGaseoso,
};
