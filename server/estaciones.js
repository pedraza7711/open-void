'use strict';

// ============================================================
//  ESTACIONES ABANDONADAS
//
//  Dos mitades:
//
//   1. EL GENERADOR (`genera`): de una semilla y un nivel sale el plano
//      de la estacion -que celda es un pasillo, cual una sala, donde hay
//      cajas y por donde se entra-. Es puro y determinista: la misma
//      semilla da la misma estacion en cada arranque. Lo corre SOLO el
//      servidor, y el cliente recibe el plano ya hecho (s_estacion) y lo
//      construye, igual que las ciudades: dos generadores, uno en JS y
//      otro en GDScript, acabarian discrepando en una celda.
//
//   2. LAS INSTANCIAS: una por evento `derelicto`, compartida por todos
//      los que entran (cooperativo). Llevan quien esta dentro y que cajas
//      se han abierto ya; lo segundo se apunta tambien en el evento para
//      que un reinicio no rellene la estacion.
//
//  LA REJILLA. Celdas de CELDA metros; la celda (x, z) tiene su centro en
//  (x*CELDA, 0, z*CELDA) de la estacion. Lados: 0 N (-Z), 1 E (+X),
//  2 S (+Z), 3 O (-X). Un modulo con `rot` r es el modulo canonico girado
//  r cuartos de vuelta en el sentido N->E (horario visto desde arriba):
//  el lado canonico s acaba en (s + r) % 4. En Godot eso es girar -r*90
//  grados sobre Y.
// ============================================================

const Objetos = require('./objetos.js');
const Ajustes = require('./ajustes');
const Armas = require('./armas_mano.js');

// Las cajas de colision de cada pieza del kit (las escribe
// tools/blender_estacion_kit.py, igual que la copia del cliente).
// El de las bases (bi_*) lo escribe tools/blender_base_interior_kit.py.
const KITS = { estacion: { archivo: './estacion_colisiones.json', prefijo: 'est_' },
    base: { archivo: './base_interior_colisiones.json', prefijo: 'bi_' } };
function kitDe(desc) {
    return KITS[(desc && desc.kit) || 'estacion'] || KITS.estacion;
}
function colisionesKit(desc) {
    return require(kitDe(desc).archivo).piezas;
}
// Que lados canonicos de cada pieza de sala tienen hueco (si no esta, los cuatro).
function huecosKit(desc) {
    return require(kitDe(desc).archivo).huecos || {};
}
// Lo que mide una caja de botin, por tamaño (los .glb de assets/cajas).
const MEDIDA_CAJA = { S: { x: 0.62, y: 0.5, z: 0.62 }, M: { x: 1.02, y: 0.8, z: 1.02 }, L: { x: 1.4, y: 1.1, z: 1.4 } };

const CELDA = 8;
const ALTO = 4;
// El paso de la rampa de la esclusa a la nave: ahi hay que estar para
// volver, y a esta distancia de una caja para abrirla.
const ALCANCE_SALIDA = 3.0;
const ALCANCE_CAJA = 2.6;
// Como mucho esta gente en la misma estacion.
const MAX_DENTRO = 6;

const MAX_CELDAS = { 1: 14, 2: 22, 3: 32 };
// Enemigos: cuantos como mucho, y cuantos en el primer tramo (a DIST_CERCA
// pasos de la esclusa o menos). Ver el paso 7 de genera().
const MAX_ENEMIGOS = { 1: 4, 2: 6, 3: 8 };
const DIST_CERCA = 4;
const ENEMIGOS_CERCA = { 1: 1, 2: 1, 3: 2 };
const BUCLES = { 1: 0, 2: 1, 3: 3 };
// Con que probabilidad una caja es de la tabla rara, por nivel.
const PROB_RARA = { 1: 0.12, 2: 0.25, 3: 0.42 };

const DX = [0, 1, 0, -1];
const DZ = [-1, 0, 1, 0];

// Mascara de lados abiertos del modulo CANONICO de cada pasillo (bit s =
// lado s). Los demas giros salen de rotar esta.
const PASILLOS = {
    pasillo_recto: 0b0101,   // N y S
    pasillo_esquina: 0b0011, // N y E
    pasillo_t: 0b0111,       // N, E y S
    pasillo_cruz: 0b1111,
};
const SALAS = ['almacen', 'enfermeria', 'camarotes', 'bodega', 'reactor', 'puente', 'esclusa',
    'laboratorio', 'servidores', 'comedor', 'oficinas', 'maquinas', 'armeria'];
// Las salas grandes: ocupan 2 x 2 celdas (16 x 16 m) y su techo esta a ALTO_GRANDE.
const GRANDES = ['hangar', 'nave_carga', 'atrio_reactor', 'laboratorio_central'];
const ALTO_GRANDE = 6;
// Con que probabilidad una sala nueva intenta ser grande, y cuantas como mucho.
const PROB_GRANDE = { 1: 0.22, 2: 0.3, 3: 0.4 };
const MAX_GRANDES = { 1: 1, 2: 2, 3: 2 };

// EL INTERIOR DE LAS BASES DEL DESIERTO (genera con opciones.tema
// 'base_desierto'): la misma rejilla, con su propio kit (bi_*, de
// tools/blender_base_interior_kit.py: hormigon y acentos naranja), mas celdas,
// mas enemigos, y en vez de salas de 2 x 2, SALAS COLOSALES de 3 x 3 celdas
// (24 x 24 m, techo a ALTO_COLOSAL). La mas honda es el centro de mando, con
// un comandante que guarda botin raro. Los de dentro son de la faccion de la
// base (opciones.faccion: {id, nombre, atuendos, armas}).
const COLOSALES = ['mando_central', 'garaje', 'barracones', 'hidroponia', 'nucleo_geotermico'];
const ALTO_COLOSAL = 8;
const TEMA_BASE = { id: 'base_desierto', luz: [1.0, 0.8, 0.55], decadencia: 0.12, densidad: 0.65,
    salas: { almacen: 3, armeria: 3, camarotes: 2, comedor: 2, oficinas: 2, servidores: 2, maquinas: 2, enfermeria: 1, bodega: 1 },
    colosales: { garaje: 3, barracones: 3, hidroponia: 2, nucleo_geotermico: 2 } };
// Cuantas celdas (aprox.), cuantos enemigos como mucho y cuantas colosales.
const BASE_INTERIOR = { celdas: 50, enemigos: 13, colosales: 3, probColosal: 0.55, porColosal: 4 };

// Lo que hace que dos estaciones no se parezcan: la luz, lo destrozada
// que esta, cuantas cajas quedan y que tipo de salas abundan. `faccion`
// es de quien son los enemigos (Fase 3) y el atuendo que llevan.
const TEMAS = [
    { id: 'naufragio', luz: [0.55, 0.75, 1.0], decadencia: 0.55, densidad: 0.55,
        salas: { almacen: 3, camarotes: 3, bodega: 2, enfermeria: 1, comedor: 2, oficinas: 1, maquinas: 2 },
        grandes: { hangar: 2, nave_carga: 2, atrio_reactor: 1 }, faccion: 'carronero' },
    { id: 'laboratorio', luz: [0.75, 1.0, 0.85], decadencia: 0.3, densidad: 0.45,
        salas: { enfermeria: 3, almacen: 1, camarotes: 1, bodega: 1, laboratorio: 4, servidores: 2, oficinas: 2 },
        grandes: { laboratorio_central: 3, atrio_reactor: 1 }, faccion: 'cyborg' },
    { id: 'militar', luz: [1.0, 0.45, 0.35], decadencia: 0.25, densidad: 0.7,
        salas: { almacen: 2, bodega: 2, camarotes: 2, enfermeria: 1, armeria: 4, servidores: 2, comedor: 1 },
        grandes: { hangar: 3, nave_carga: 1 }, faccion: 'mercenario' },
    { id: 'minera', luz: [1.0, 0.72, 0.38], decadencia: 0.6, densidad: 0.6,
        salas: { bodega: 3, almacen: 2, camarotes: 1, enfermeria: 1, maquinas: 3, comedor: 2, armeria: 1 },
        grandes: { nave_carga: 3, atrio_reactor: 2, hangar: 1 }, faccion: 'merodeador' },
    { id: 'saqueada', luz: [0.8, 0.8, 0.72], decadencia: 0.85, densidad: 0.3,
        salas: { camarotes: 2, almacen: 2, bodega: 1, enfermeria: 1, oficinas: 2, comedor: 2, servidores: 1, laboratorio: 1 },
        grandes: { hangar: 1, nave_carga: 2, atrio_reactor: 1 }, faccion: 'pirata' },
];


// Quien vive en una estacion segun su tema (TEMAS[].faccion): nombre para
// los avisos, los atuendos que llevan (client/personaje/godot/conjuntos) y
// con que disparan. Mas armas pesadas en las estaciones de mas nivel.
const FACCIONES = {
    carronero: { nombre: 'Carroñero', atuendos: ['Carronero', 'Buscador_Reliquias', 'Prisionero'],
        armas: ['pistola_ligera', 'pistola_ligera', 'blaster'] },
    cyborg: { nombre: 'Cyborg', atuendos: ['Cyborg_Mercenario', 'Ingeniero_Droides', 'Tecnico'],
        armas: ['blaster', 'rifle_pulsos', 'pistola_ligera'] },
    mercenario: { nombre: 'Mercenario', atuendos: ['Comando_Pesado', 'Soldado_Imperial', 'Francotirador', 'Mercenario_Clan'],
        armas: ['rifle_pulsos', 'blaster', 'rifle_pulsos'] },
    merodeador: { nombre: 'Merodeador', atuendos: ['Merodeador', 'Minero_Asteroides', 'Bandido_Swoop'],
        armas: ['pistola_ligera', 'blaster', 'blaster'] },
    pirata: { nombre: 'Pirata', atuendos: ['Pirata_Espacial', 'Capitan_Corsario', 'Contrabandista'],
        armas: ['pistola_ligera', 'blaster', 'rifle_pulsos'] },
};


// ------------------------------------------------------------
//  Azar sembrado
// ------------------------------------------------------------

/** mulberry32: el mismo que contratos.js. Nunca Math.random aqui. */
function rng(semilla) {
    let a = (Math.floor(Number(semilla)) >>> 0) || 0x9e3779b9;
    return function () {
        a = (a + 0x6D2B79F5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

function hash(txt) {
    let h = 2166136261;
    for (let i = 0; i < txt.length; i++) {
        h ^= txt.charCodeAt(i);
        h = Math.imul(h, 16777619);
    }
    return h >>> 0;
}

function elige(azar, lista) {
    return lista[Math.floor(azar() * lista.length)];
}

function eligePeso(azar, pesos) {
    const claves = Object.keys(pesos);
    const total = claves.reduce((s, k) => s + pesos[k], 0);
    let t = azar() * total;
    for (const k of claves) {
        t -= pesos[k];
        if (t <= 0) return k;
    }
    return claves[claves.length - 1];
}


// ------------------------------------------------------------
//  Rejilla
// ------------------------------------------------------------

function clave(x, z) {
    return x + ',' + z;
}

function rota(mascara, r) {
    let m = 0;
    for (let s = 0; s < 4; s++) {
        if (mascara & (1 << s)) m |= 1 << ((s + r) % 4);
    }
    return m;
}

/** El pasillo y el giro que dejan abiertos exactamente esos lados. */
function pasilloPara(mascara) {
    for (const mod of Object.keys(PASILLOS)) {
        for (let r = 0; r < 4; r++) {
            if (rota(PASILLOS[mod], r) === mascara) return { mod, rot: r };
        }
    }
    return null;
}

function mascaraDe(puertas) {
    let m = 0;
    for (let s = 0; s < 4; s++) if (puertas[s]) m |= 1 << s;
    return m;
}

function cuentaAbiertos(puertas) {
    return puertas.reduce((n, p) => n + (p ? 1 : 0), 0);
}


// ------------------------------------------------------------
//  El generador
// ------------------------------------------------------------

/**
 * El plano de una estacion. Puro: de (semilla, nivel) sale siempre lo
 * mismo, byte a byte. `opciones.tema === 'base_desierto'`: el interior de una
 * base (ver EL INTERIOR DE LAS BASES, arriba).
 */
function genera(semilla, nivel, opciones = {}) {
    const esBase = opciones.tema === 'base_desierto';
    nivel = Math.max(1, Math.min(3, Math.floor(Number(nivel)) || 1));
    const azar = rng(semilla);
    const tema = esBase ? TEMA_BASE : elige(azar, TEMAS);
    const objetivo = (esBase ? BASE_INTERIOR.celdas : MAX_CELDAS[nivel]) - Math.floor(azar() * 4);

    // --- 1. El arbol. Empieza en la esclusa, que solo se abre por su
    //     lado S: el N es la compuerta por la que se vuelve a la nave. ---
    const celdas = [];
    const porClave = new Map();
    const nueva = (x, z, tipo) => {
        const c = { i: celdas.length, x, z, tipo, puertas: [0, 0, 0, 0] };
        celdas.push(c);
        porClave.set(clave(x, z), c);
        return c;
    };
    const conecta = (a, b, lado) => {
        a.puertas[lado] = 1;
        b.puertas[(lado + 2) % 4] = 1;
    };
    const esclusa = nueva(0, 0, 'sala');
    esclusa.sala = 'esclusa';

    const primero = nueva(0, 1, 'pasillo');
    conecta(esclusa, primero, 2);

    // Las salas grandes: cada una, sus cuatro celdas y su esquina de menor
    // x y menor z (x0, z0).
    const grupos = [];
    const ponGrande = (nx, nz, desde, lado) => {
        const giros = [[1, 1], [1, -1], [-1, 1], [-1, -1]];
        const j0 = Math.floor(azar() * 4);
        for (let k = 0; k < 4; k++) {
            const [ox, oz] = giros[(j0 + k) % 4];
            const bloque = [[nx, nz], [nx + ox, nz], [nx, nz + oz], [nx + ox, nz + oz]];
            if (bloque.some(([x, z]) => z < 1 || porClave.has(clave(x, z)))) continue;
            const g = { id: grupos.length, x0: Math.min(nx, nx + ox), z0: Math.min(nz, nz + oz), celdas: [] };
            for (const [x, z] of bloque) {
                const c = nueva(x, z, 'sala');
                c.grande = g.id;
                g.celdas.push(c);
            }
            // Por dentro, todo abierto.
            for (const a of g.celdas) {
                for (let s2 = 0; s2 < 4; s2++) {
                    const v = porClave.get(clave(a.x + DX[s2], a.z + DZ[s2]));
                    if (v && v.grande === g.id) a.puertas[s2] = 1;
                }
            }
            conecta(desde, g.celdas[0], lado);
            grupos.push(g);
            return g;
        }
        return null;
    };

    // Las colosales (bases): un bloque de 3 x 3 celdas libres que contiene a
    // (nx, nz), que es la que se une a `desde`.
    const ponColosal = (nx, nz, desde, lado) => {
        const n = 3;
        const sitios = [];
        for (let a = 0; a < n; a++) for (let b = 0; b < n; b++) sitios.push([nx - a, nz - b]);
        for (let k = sitios.length - 1; k > 0; k--) {
            const j = Math.floor(azar() * (k + 1));
            [sitios[k], sitios[j]] = [sitios[j], sitios[k]];
        }
        for (const [x0, z0] of sitios) {
            const bloque = [];
            for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) bloque.push([x0 + i, z0 + j]);
            if (bloque.some(([x, z]) => z < 1 || porClave.has(clave(x, z)))) continue;
            const g = { id: grupos.length, x0, z0, n, celdas: [] };
            for (const [x, z] of bloque) {
                const c = nueva(x, z, 'sala');
                c.grande = g.id;
                g.celdas.push(c);
            }
            for (const a of g.celdas) {
                for (let s2 = 0; s2 < 4; s2++) {
                    const v = porClave.get(clave(a.x + DX[s2], a.z + DZ[s2]));
                    if (v && v.grande === g.id) a.puertas[s2] = 1;
                }
            }
            conecta(desde, porClave.get(clave(nx, nz)), lado);
            grupos.push(g);
            return g;
        }
        return null;
    };

    let intentos = 0;
    while (celdas.length < objetivo && intentos < 4000) {
        intentos++;
        // Crecer desde el borde, con preferencia por las celdas nuevas:
        // sale una estacion con pasillos que se alejan, no una mancha.
        const idx = celdas.length - 1 - Math.floor(Math.pow(azar(), 2.2) * (celdas.length - 1));
        const desde = celdas[idx];
        if (desde.sala === 'esclusa') continue;
        // Una sala abre a lo sumo tres puertas; un pasillo, las cuatro.
        if (desde.tipo === 'sala' && cuentaAbiertos(desde.puertas) >= 3) continue;
        const lado = Math.floor(azar() * 4);
        if (desde.puertas[lado]) continue;
        const nx = desde.x + DX[lado];
        const nz = desde.z + DZ[lado];
        // Nada detras de la compuerta de la esclusa: ahi esta la nave.
        if (nz < 0 || porClave.has(clave(nx, nz))) continue;
        // De un pasillo sale mas pasillo o una sala; de una sala, casi
        // siempre pasillo: dos salas pegadas de cada tres acaban siendo un
        // solo cuarto enorme y la estacion pierde los pasillos.
        const pSala = desde.tipo === 'pasillo' ? 0.42 : 0.18;
        const tipo = azar() < pSala ? 'sala' : 'pasillo';
        // Una sala grande: un bloque de 2 x 2 celdas libres que empieza en
        // (nx, nz), unido por dentro (sin puertas entre sus cuatro celdas).
        if (esBase) {
            if (tipo === 'sala' && desde.tipo === 'pasillo' && grupos.length < BASE_INTERIOR.colosales
                    && celdas.length + 9 <= objetivo && azar() < BASE_INTERIOR.probColosal) {
                if (ponColosal(nx, nz, desde, lado)) continue;
            }
        } else if (tipo === 'sala' && desde.tipo === 'pasillo' && grupos.length < MAX_GRANDES[nivel]
                && celdas.length + 4 <= objetivo && azar() < PROB_GRANDE[nivel]) {
            if (ponGrande(nx, nz, desde, lado)) continue;
        }
        const c = nueva(nx, nz, tipo);
        conecta(desde, c, lado);
    }

    if (esBase && grupos.length === 0) return genera((Math.imul(Math.floor(Number(semilla)) >>> 0, 31) + 7919) >>> 0, nivel, opciones);

    // --- 2. Bucles: unas cuantas puertas de mas entre vecinos, para que
    //     no todo sea un callejon y se pueda rodear. ---
    const candidatos = [];
    for (const c of celdas) {
        if (c.sala === 'esclusa') continue;
        for (const lado of [1, 2]) {
            if (c.puertas[lado]) continue;
            const v = porClave.get(clave(c.x + DX[lado], c.z + DZ[lado]));
            if (!v || v.sala === 'esclusa') continue;
            if (c.tipo === 'sala' && cuentaAbiertos(c.puertas) >= 3) continue;
            if (v.tipo === 'sala' && cuentaAbiertos(v.puertas) >= 3) continue;
            candidatos.push([c, v, lado]);
        }
    }
    for (let k = 0; k < BUCLES[nivel] && candidatos.length > 0; k++) {
        const j = Math.floor(azar() * candidatos.length);
        const [a, b, lado] = candidatos.splice(j, 1)[0];
        if (a.tipo === 'sala' && cuentaAbiertos(a.puertas) >= 3) continue;
        if (b.tipo === 'sala' && cuentaAbiertos(b.puertas) >= 3) continue;
        conecta(a, b, lado);
    }

    // --- 3. Un pasillo sin salida no es un pasillo: es un trastero. ---
    for (const c of celdas) {
        if (c.tipo === 'pasillo' && cuentaAbiertos(c.puertas) === 1) c.tipo = 'sala';
    }

    // --- 3b. La sala final necesita una sala con UNA sola puerta. Si no
    //     queda ninguna (las grandes se comen las hojas), se pone una al
    //     final del pasillo mas alejado que tenga un lado libre. ---
    const esHoja = (c) => c.tipo === 'sala' && c.sala !== 'esclusa' && c.grande === undefined
        && cuentaAbiertos(c.puertas) === 1;
    if (!celdas.some(esHoja)) {
        const d0 = distancias(celdas, porClave, 0);
        const pasillos = celdas.filter((c) => c.tipo === 'pasillo').sort((a, b) => d0[b.i] - d0[a.i]);
        let hecho = false;
        for (const p of pasillos) {
            for (let s = 0; s < 4 && !hecho; s++) {
                const nx = p.x + DX[s];
                const nz = p.z + DZ[s];
                if (p.puertas[s] || nz < 1 || porClave.has(clave(nx, nz))) continue;
                conecta(p, nueva(nx, nz, 'sala'), s);
                hecho = true;
            }
            if (hecho) break;
        }
    }

    // --- 4. Que es cada sala. El puente, la mas lejana de la esclusa;
    //     el reactor, otra cualquiera; el resto segun el tema. ---
    const dist = distancias(celdas, porClave, 0);
    const salas = celdas.filter((c) => c.tipo === 'sala' && c.sala !== 'esclusa' && c.grande === undefined);
    // En una base, la colosal mas honda es el centro de mando.
    let mando = null;
    if (esBase) {
        for (const g of grupos) {
            const d = Math.min(...g.celdas.map((c) => dist[c.i]));
            if (!mando || d > mando.d) mando = { g, d };
        }
    }
    for (const g of grupos) {
        const tipo = esBase ? (g === mando.g ? 'mando_central' : eligePeso(azar, tema.colosales))
            : eligePeso(azar, tema.grandes || { nave_carga: 1 });
        for (const c of g.celdas) c.sala = tipo;
    }
    // El puente es la sala final: la mas lejana de las que tienen UNA sola
    // puerta. Asi la cierra su propia puerta con tarjeta (una sala con dos
    // entradas no se puede cerrar) y tiene paredes libres para la compuerta
    // de evacuacion. Si no hubiera ninguna asi, la mas lejana.
    let puente = null;
    for (const s of salas) {
        if (cuentaAbiertos(s.puertas) !== 1) continue;
        if (!puente || dist[s.i] > dist[puente.i]) puente = s;
    }
    for (const s of salas) {
        if (puente && cuentaAbiertos(puente.puertas) === 1) break;
        if (!puente || dist[s.i] > dist[puente.i]) puente = s;
    }
    if (puente) puente.sala = 'puente';
    const libres = salas.filter((s) => !s.sala);
    if (libres.length > 0) elige(azar, libres).sala = 'reactor';
    for (const s of salas) {
        if (!s.sala) s.sala = eligePeso(azar, tema.salas);
    }

    // --- 5. Modulos y giros. ---
    const salida = [];
    for (const c of celdas) {
        const mascara = mascaraDe(c.puertas);
        let mod;
        let rot;
        if (c.tipo === 'pasillo') {
            const p = pasilloPara(mascara);
            mod = p.mod;
            rot = p.rot;
        } else {
            mod = c.sala;
            // Una sala es simetrica -cuatro huecos, tapados los que no se
            // usan- asi que el giro solo varia el mobiliario. Menos la
            // esclusa: su compuerta a la nave es la pared N del modelo.
            rot = Math.floor(azar() * 4);
            if (mod === 'esclusa') rot = 0;
            // El puente se modela con su puerta al S y la escotilla de
            // evacuacion al N: se gira para que su unica puerta caiga ahi.
            if (mod === 'puente' && cuentaAbiertos(c.puertas) === 1) rot = (c.puertas.indexOf(1) + 2) % 4;
            // Las grandes no giran: la pieza es una para las cuatro celdas.
            if (c.grande !== undefined) rot = 0;
        }
        // Lo destrozada que esta cada celda: la decadencia del tema, con
        // ruido, para que no este todo igual de roto.
        const d = tema.decadencia + (azar() - 0.5) * 0.5;
        const variante = d < 0.4 ? 0 : (d < 0.75 ? 1 : 2);
        const fila = { i: c.i, x: c.x, z: c.z, mod, rot, puertas: c.puertas.slice(), variante };
        if (c.grande !== undefined) {
            const g = grupos[c.grande];
            const n = g.n || 2;
            // Toda la sala igual de rota: como su primera celda.
            const primera = salida.find((o) => o.grande === c.grande);
            if (primera) fila.variante = primera.variante;
            fila.grande = c.grande;
            fila.parte = (c.x - g.x0) + n * (c.z - g.z0);
            fila.alto = n === 3 ? ALTO_COLOSAL : ALTO_GRANDE;
            if (n !== 2) fila.tam = n;
        }
        salida.push(fila);
    }

    // --- 6. Cajas. Solo en salas (un pasillo es estrecho y estorbarian),
    //     pegadas a las esquinas, que nunca tapan una puerta. ---
    const cajas = [];
    const ESQ = CELDA / 2 - 1.3;
    for (const c of salida) {
        if (c.mod === 'esclusa' || PASILLOS[c.mod] !== undefined) continue;
        let n = 0;
        const base = c.mod === 'almacen' || c.mod === 'bodega' || c.mod === 'armeria' ? 2.2
            : (c.mod === 'puente' ? 2.0 : (c.grande !== undefined ? 1.6 : 0.9));
        const media = base * (0.4 + tema.densidad);
        n = Math.floor(media + azar());
        n = Math.min(n, 4);
        const esquinas = esquinasDeCajas(c);
        if (c.grande !== undefined) n = Math.min(n, 1);
        for (let k = 0; k < n && esquinas.length > 0; k++) {
            const j = Math.floor(azar() * esquinas.length);
            const [ex, ez] = esquinas.splice(j, 1)[0];
            // El puente guarda lo bueno: su primera caja siempre es rara.
            // Una armeria y las salas grandes guardan mejores cosas.
            const extraRara = c.mod === 'armeria' ? 0.25 : (c.grande !== undefined ? 0.12 : 0);
            const rara = (c.mod === 'puente' && k === 0) || azar() < PROB_RARA[nivel] + extraRara;
            cajas.push({
                id: 'c' + c.i + '_' + k,
                celda: c.i,
                px: c.x * CELDA + ex,
                pz: c.z * CELDA + ez,
                rot: Math.floor(azar() * 4),
                tabla: rara ? 'rara' : 'comun',
                modelo: rara ? elige(azar, ['caja_M_valiosa', 'caja_S_valiosa'])
                    : elige(azar, ['caja_M_normal', 'caja_S_normal', 'caja_M_fragil', 'caja_S_peligrosa']),
            });
        }
    }

    // --- 7. Quien vive aqui. Despues de las cajas a proposito: asi el
    //     reparto de enemigos no cambia ni una caja de las estaciones que
    //     ya existian. En las salas, nunca junto a la esclusa (quien entra
    //     tiene que poder ubicarse antes del primer tiro), y sobre la cruz
    //     de pasos que une las puertas, que el kit deja libre de muebles. ---
    const faccion = esBase ? (opciones.faccion || FACCIONES.mercenario) : (FACCIONES[tema.faccion] || FACCIONES.pirata);
    const idFaccion = esBase ? ((opciones.faccion && opciones.faccion.id) || 'mercenario') : tema.faccion;
    //     EL REPARTO ES PROGRESIVO: nadie en las dos primeras celdas, pocos
    //     en el primer tramo (ENEMIGOS_CERCA, a DIST_CERCA pasos o menos, y
    //     solos), y mas cuanto mas hondo: el peso de cada sala crece con su
    //     distancia a la esclusa. Una sala grande, como mucho dos (es un solo
    //     espacio abierto: tres ahi dentro era una trampa sin salida). ---
    const refugios = salida.filter((c) => PASILLOS[c.mod] === undefined && c.mod !== 'esclusa' && dist[c.i] >= 3);
    const cuantos = refugios.length === 0 ? 0
        : (esBase ? Math.min(BASE_INTERIOR.enemigos, nivel * 2 + Math.floor(refugios.length / 3))
            : Math.min(MAX_ENEMIGOS[nivel], nivel * 2 + Math.floor(refugios.length / 4)));
    const peso = (c) => Math.min(4, dist[c.i] - 2);
    const pesoTotal = refugios.reduce((t, c) => t + peso(c), 0);
    const enemigos = [];
    const porCelda = {};
    const porSala = {};
    let cerca = 0;
    for (let intento = 0; enemigos.length < cuantos && intento < cuantos * 8; intento++) {
        let t = azar() * pesoTotal;
        let c = refugios[refugios.length - 1];
        for (const r of refugios) {
            t -= peso(r);
            if (t <= 0) { c = r; break; }
        }
        const sala = c.grande !== undefined ? 'g' + c.grande : 'c' + c.i;
        const esCerca = dist[c.i] <= DIST_CERCA;
        if ((porCelda[c.i] || 0) >= (esCerca ? 1 : 2)) continue;
        if ((porSala[sala] || 0) >= (c.tam === 3 ? BASE_INTERIOR.porColosal : 2)) continue;
        if (esCerca && cerca >= ENEMIGOS_CERCA[nivel]) continue;
        porCelda[c.i] = (porCelda[c.i] || 0) + 1;
        porSala[sala] = (porSala[sala] || 0) + 1;
        if (esCerca) cerca++;
        const lado = Math.floor(azar() * 4);
        enemigos.push({
            id: 'e' + c.i + '_' + porCelda[c.i],
            celda: c.i,
            px: c.x * CELDA + DX[lado] * 2.2,
            pz: c.z * CELDA + DZ[lado] * 2.2,
            faccion: idFaccion,
            nombre: faccion.nombre,
            atuendo: elige(azar, faccion.atuendos),
            arma: elige(azar, faccion.armas),
        });
    }

    // El comandante: en el centro de mando, junto a la mesa, con mas vida y
    // botin raro. Despues de los demas, con lo que quede de azar.
    if (esBase) {
        const centro = salida.find((c) => c.mod === 'mando_central' && c.parte === 4);
        if (centro) {
            enemigos.push({
                id: 'comandante', celda: centro.i, px: centro.x * CELDA, pz: centro.z * CELDA + 2.6,
                faccion: idFaccion, nombre: 'Comandante',
                atuendo: elige(azar, faccion.atuendos), arma: 'rifle_pulsos',
                vida: 3, botin: 'rara', jefe: true,
            });
        }
    }

    // --- 8 y 9. Puertas con tarjeta y peligros (Fase 4). Con su propio
    //     azar, sembrado aparte: lo de arriba sale igual que antes. ---
    const azar4 = rng((Math.floor(Number(semilla)) ^ 0x51ED27) >>> 0);
    const cerraduras = ponCerraduras(azar4, nivel, salida, porClave, dist, cajas);
    // En una base: sin vacio (hay atmosfera) ni salas radiactivas (salvo su
    // reactor), y menos: es una instalacion en uso, no un pecio.
    const peligros = ponPeligros(azar4, nivel, salida, dist, cajas, esBase ? ['vacio', 'radiacion'] : [], esBase ? 0.16 : undefined);
    const evacuacion = botinDelPuente(azar4, nivel, salida, cajas);

    // La esclusa: se aparece junto a la compuerta (lado N), mirando hacia
    // dentro, y para volver hay que acercarse a ella.
    const entrada = {
        celda: 0,
        px: 0, pz: -CELDA / 2 + 2.0,
        rumbo: 2,
        salida: { px: 0, pz: -CELDA / 2 + 0.6 },
    };

    const desc = {
        v: 1,
        semilla: Math.floor(Number(semilla)) >>> 0,
        nivel,
        celda: CELDA,
        alto: ALTO,
        tema: { id: tema.id, luz: tema.luz, decadencia: tema.decadencia,
            densidad: tema.densidad, faccion: idFaccion },
        celdas: salida,
        cajas,
        enemigos,
        cerraduras,
        peligros,
        evacuacion,
        entrada,
    };
    // El kit con que se monta (el de las bases lleva otras piezas).
    if (esBase) desc.kit = 'base';
    return desc;
}


// ------------------------------------------------------------
//  Fase 4: puertas con tarjeta y peligros
// ------------------------------------------------------------

// Cuantas puertas cerradas con tarjeta, y que parte de las celdas lleva un
// peligro, segun el nivel.
const CERRADURAS = { 1: 1, 2: 1, 3: 2 };
const DENSIDAD_PELIGROS = { 1: 0.1, 2: 0.25, 3: 0.4 };
// Que peligros hay a partir de que nivel.
const PELIGROS_DESDE = { arco: 1, radiacion: 1, vacio: 1, mina: 2, torreta: 2 };

/** La celda vecina de `c` por su lado `s`, o null. */
function vecina(porClave, c, s) {
    return porClave.get(clave(c.x + DX[s], c.z + DZ[s])) || null;
}

/** Celdas a las que se llega desde la esclusa sin cruzar las puertas `cortes`. */
function alcanzables(celdas, porClave, cortes) {
    const corta = new Set(cortes.map((k) => k.a + '_' + k.b).concat(cortes.map((k) => k.b + '_' + k.a)));
    const visto = new Set([0]);
    const cola = [celdas[0]];
    while (cola.length > 0) {
        const c = cola.shift();
        for (let s = 0; s < 4; s++) {
            if (!c.puertas[s]) continue;
            const v = vecina(porClave, c, s);
            if (!v || visto.has(v.i) || corta.has(c.i + '_' + v.i)) continue;
            visto.add(v.i);
            cola.push(v);
        }
    }
    return visto;
}

/**
 * Las puertas cerradas con tarjeta. Solo en el camino al puente y solo en
 * puertas que no se puedan rodear (si hay un bucle, la cerradura no cierra
 * nada). Su tarjeta va en una caja de una sala a la que se llega SIN pasar
 * por esa puerta: la estacion siempre se puede terminar.
 */
function ponCerraduras(azar, nivel, salida, porClaveBruto, dist, cajas) {
    // Por clave, pero las celdas del plano (con su modulo), no las del arbol.
    const porClave = new Map();
    for (const [k, c] of porClaveBruto) porClave.set(k, salida[c.i]);
    const puente = salida.find((c) => c.mod === 'puente');
    if (!puente) return [];
    const esSala = (c) => PASILLOS[c.mod] === undefined;
    // El camino esclusa -> puente, bajando por las distancias.
    const camino = [puente];
    while (camino[0].i !== 0) {
        const c = camino[0];
        let previa = null;
        for (let s = 0; s < 4 && !previa; s++) {
            const v = c.puertas[s] ? vecina(porClave, c, s) : null;
            if (v && dist[v.i] === dist[c.i] - 1) previa = v;
        }
        if (!previa) return [];
        camino.unshift(previa);
    }
    const candidatas = [];
    for (let k = 0; k + 1 < camino.length; k++) {
        const a = camino[k];
        const b = camino[k + 1];
        // Ni la de la esclusa ni la de su primer pasillo: al entrar hay que
        // poder dar unos pasos. Y solo donde hay hoja de puerta (una sala a
        // un lado): entre dos pasillos no hay puerta que cerrar.
        // (La del propio puente vale aunque este cerca: la sala final siempre
        // se cierra.)
        if ((dist[a.i] < 2 && b.i !== puente.i) || dist[a.i] < 1 || !(esSala(a) || esSala(b))) continue;
        const corte = { a: a.i, b: b.i };
        if (alcanzables(salida, porClave, [corte]).has(puente.i)) continue;
        let lado = 0;
        while (lado < 4 && !(a.x + DX[lado] === b.x && a.z + DZ[lado] === b.z)) lado++;
        candidatas.push({ a: a.i, b: b.i, lado });
    }
    // Barajadas, y se cogen las que tengan una sala con caja antes. La puerta
    // del propio puente, la primera: la sala final siempre se abre con tarjeta.
    for (let k = candidatas.length - 1; k > 0; k--) {
        const j = Math.floor(azar() * (k + 1));
        [candidatas[k], candidatas[j]] = [candidatas[j], candidatas[k]];
    }
    const delPuente = candidatas.findIndex((c) => c.b === puente.i);
    if (delPuente > 0) candidatas.unshift(candidatas.splice(delPuente, 1)[0]);
    const elegidas = [];
    for (const cand of candidatas) {
        if (elegidas.length >= CERRADURAS[nivel]) break;
        const prueba = elegidas.concat([cand]).sort((p, q) => dist[p.a] - dist[q.a]);
        if (!llavesColocables(salida, porClave, dist, cajas, prueba, false)) continue;
        elegidas.length = 0;
        elegidas.push(...prueba);
    }
    const llave = 'llave_nivel_' + nivel;
    const out = elegidas.map((c) => ({
        id: 'p' + c.a + '_' + c.b, a: c.a, b: c.b, lado: c.lado, llave,
        px: salida[c.a].x * CELDA + DX[c.lado] * CELDA / 2,
        pz: salida[c.a].z * CELDA + DZ[c.lado] * CELDA / 2,
    }));
    llavesColocables(salida, porClave, dist, cajas, out, true, azar);
    return out;
}

/**
 * La sala final (el puente) guarda lo mejor: todas sus cajas son de la tabla
 * rara, hay al menos tres, y cada nivel añade algo seguro. Devuelve donde va
 * la compuerta de evacuacion: en una pared sin puerta, la de enfrente de la
 * entrada si se puede. Por ella se vuelve a la nave sin deshacer el camino.
 */
function botinDelPuente(azar, nivel, salida, cajas) {
    const p = salida.find((c) => c.mod === 'puente');
    if (!p) return null;
    const ESQ = CELDA / 2 - 1.3;
    const suyas = cajas.filter((c) => c.celda === p.i);
    const esquinas = [[ESQ, ESQ], [-ESQ, ESQ], [ESQ, -ESQ], [-ESQ, -ESQ]].filter(([ex, ez]) =>
        !suyas.some((c) => Math.abs(c.px - (p.x * CELDA + ex)) < 0.1 && Math.abs(c.pz - (p.z * CELDA + ez)) < 0.1));
    for (let k = 0; suyas.length < 3 && esquinas.length > 0; k++) {
        const [ex, ez] = esquinas.splice(Math.floor(azar() * esquinas.length), 1)[0];
        const cj = { id: 'c' + p.i + '_p' + k, celda: p.i, px: p.x * CELDA + ex, pz: p.z * CELDA + ez,
            rot: Math.floor(azar() * 4), tabla: 'rara', modelo: 'caja_M_valiosa' };
        cajas.push(cj);
        suyas.push(cj);
    }
    for (const cj of suyas) {
        cj.tabla = 'rara';
        cj.modelo = cj.modelo.startsWith('caja_S') ? 'caja_S_valiosa' : 'caja_M_valiosa';
    }
    // Lo seguro, en la primera: datos siempre; una reliquia desde el nivel 2; y
    // en el nivel 3, ademas, un arma buena.
    const extra = [{ id: 'nucleo_datos', n: nivel }];
    if (nivel >= 2) extra.push({ id: 'reliquia_militar', n: 1 });
    if (nivel >= 3) extra.push({ id: elige(azar, ['blaster', 'rifle_pulsos']), n: 1 });
    suyas[0].extra = (suyas[0].extra || []).concat(extra);
    // La compuerta de evacuacion.
    const entra = p.puertas.findIndex((x) => x);
    const libres = [0, 1, 2, 3].filter((s) => !p.puertas[s]);
    if (libres.length === 0) return null;
    const lado = libres.includes((entra + 2) % 4) ? (entra + 2) % 4 : libres[0];
    return {
        celda: p.i, lado,
        // La pared, y el sitio desde donde se usa (un paso dentro de la sala).
        px: p.x * CELDA + DX[lado] * CELDA / 2, pz: p.z * CELDA + DZ[lado] * CELDA / 2,
        sx: p.x * CELDA + DX[lado] * (CELDA / 2 - 1.2), sz: p.z * CELDA + DZ[lado] * (CELDA / 2 - 1.2),
    };
}

/**
 * Si cada cerradura (en orden, de la esclusa hacia dentro) tiene una sala
 * con caja antes de ella; con `pon`, ademas mete la tarjeta en esa caja (o
 * pone una caja nueva en una esquina libre si la sala no tenia).
 */
function llavesColocables(salida, porClave, dist, cajas, lista, pon, azar) {
    const esSala = (c) => PASILLOS[c.mod] === undefined && c.mod !== 'esclusa';
    const usadas = new Set();
    for (let k = 0; k < lista.length; k++) {
        const antes = alcanzables(salida, porClave, lista.slice(k));
        const salas = salida.filter((c) => antes.has(c.i) && esSala(c))
            .sort((p, q) => dist[q.i] - dist[p.i]);
        if (salas.length === 0) return false;
        if (!pon) continue;
        const llave = { id: lista[k].llave, n: 1 };
        // La caja de la sala mas honda antes de la puerta: hay que buscarla.
        let caja = null;
        for (const s of salas) {
            caja = cajas.find((c) => c.celda === s.i && !usadas.has(c.id));
            if (caja) break;
        }
        if (!caja) {
            // La primera sala con una esquina libre (en una grande, solo la de fuera).
            let s = salas[0];
            let libres = [];
            for (const cand of salas) {
                libres = esquinasDeCajas(cand).filter(([ex, ez]) => !cajas.some((c) =>
                    Math.abs(c.px - (cand.x * CELDA + ex)) < 0.1 && Math.abs(c.pz - (cand.z * CELDA + ez)) < 0.1));
                if (libres.length > 0) { s = cand; break; }
            }
            const [ex, ez] = libres[Math.floor(azar() * libres.length)] || esquinasDeCajas(s)[0];
            caja = { id: 'c' + s.i + '_l' + k, celda: s.i, px: s.x * CELDA + ex, pz: s.z * CELDA + ez,
                rot: Math.floor(azar() * 4), tabla: 'comun', modelo: 'caja_S_normal' };
            cajas.push(caja);
        }
        usadas.add(caja.id);
        caja.extra = (caja.extra || []).concat([llave]);
    }
    return true;
}

/**
 * Los peligros: uno como mucho por celda, en DENSIDAD_PELIGROS de las que
 * no estan junto a la esclusa. Cada uno donde tiene sentido: los arcos en
 * los pasillos rectos, la radiacion alrededor del nucleo del reactor, las
 * salas sin presion, las torretas colgadas en una esquina del techo y las
 * minas en el paso.
 */
function ponPeligros(azar, nivel, salida, dist, cajas, sin = [], densidad = DENSIDAD_PELIGROS[nivel]) {
    const hay = (t) => nivel >= PELIGROS_DESDE[t] && !sin.includes(t);
    const out = [];
    for (const c of salida) {
        if (c.mod === 'esclusa' || dist[c.i] < 2) continue;
        const cx = c.x * CELDA;
        const cz = c.z * CELDA;
        const sala = PASILLOS[c.mod] === undefined;
        let tipo = null;
        // El reactor pierde radiacion desde el nivel 2, siempre; el puente de
        // un nivel 3 esta vigilado.
        if (c.mod === 'reactor' && nivel >= 2) tipo = 'radiacion';
        else if (c.mod === 'puente' && nivel >= 3) tipo = 'torreta';
        else if (azar() < densidad) {
            // El puente no se despresuriza: es donde se acaba la visita.
            // El puente no se despresuriza, ni una sala grande a medias (el
            // vacio es de una celda y la grande son cuatro sin pared).
            // Y ninguna torreta nada mas entrar: a mas de 3 pasos de la esclusa.
            const lista = (sala
                ? ['radiacion', 'vacio', 'vacio', 'torreta', 'mina']
                : (c.mod === 'pasillo_recto' ? ['arco', 'arco', 'mina'] : ['mina']))
                .filter((t) => hay(t) && !((c.mod === 'puente' || c.grande !== undefined) && t === 'vacio')
                    && !(t === 'torreta' && dist[c.i] <= 3));
            tipo = lista.length > 0 ? elige(azar, lista) : null;
            // Las esquinas y cruces, que solo admiten mina, la llevan una de
            // cada tres veces: si no, un nivel 3 era un campo de minas.
            if (!sala && c.mod !== 'pasillo_recto' && azar() < 0.67) tipo = null;
        }
        if (!tipo) continue;
        const p = { id: 'h' + c.i, tipo, celda: c.i, px: cx, pz: cz };
        if (tipo === 'arco') {
            // De pared a pared, cruzando el paso: eje 0 = a lo largo de X
            // (pasillo N-S), 1 = a lo largo de Z. Con su fase, para que dos
            // arcos seguidos no chasqueen a la vez.
            p.eje = c.puertas[0] ? 0 : 1;
            p.fase = Math.floor(azar() * 3200);
        } else if (tipo === 'mina') {
            // En el paso, a un lado del centro, hacia una de sus puertas.
            const lados = [0, 1, 2, 3].filter((s) => c.puertas[s]);
            const s = elige(azar, lados);
            p.px = cx + DX[s] * 1.7;
            p.pz = cz + DZ[s] * 1.7;
        } else if (tipo === 'torreta') {
            // En una esquina del techo que no tenga caja debajo (se veria
            // atravesandola al mirar arriba).
            const ESQ = CELDA / 2 - 1.1;
            const esq = [[ESQ, ESQ], [-ESQ, ESQ], [ESQ, -ESQ], [-ESQ, -ESQ]];
            const libre = esq.filter(([ex, ez]) => !cajas.some((cj) => cj.celda === c.i
                && Math.hypot(cj.px - cx - ex, cj.pz - cz - ez) < 0.6));
            const [ex, ez] = elige(azar, libre.length > 0 ? libre : esq);
            p.px = cx + ex;
            p.pz = cz + ez;
            p.py = (c.alto || ALTO) - 0.7;
        }
        out.push(p);
    }
    return out;
}


/**
 * Las esquinas de una celda de sala donde puede ir una caja (relativas a su
 * centro). En una sala grande, solo la de fuera de cada celda: las de dentro
 * caen sobre el mueble grande del centro.
 */
function esquinasDeCajas(c) {
    const ESQ = CELDA / 2 - 1.3;
    if (c.grande !== undefined && c.parte !== undefined && (c.tam || 2) === 3) {
        // Colosal: solo en las cuatro celdas de esquina, su esquina de fuera.
        const i = c.parte % 3;
        const j = Math.floor(c.parte / 3);
        if (i === 1 || j === 1) return [];
        return [[i === 0 ? -ESQ : ESQ, j === 0 ? -ESQ : ESQ]];
    }
    if (c.grande !== undefined && c.parte !== undefined) {
        const ex = (c.parte % 2 === 0) ? -ESQ : ESQ;
        const ez = (c.parte < 2) ? -ESQ : ESQ;
        return [[ex, ez]];
    }
    return [[ESQ, ESQ], [-ESQ, ESQ], [ESQ, -ESQ], [-ESQ, -ESQ]];
}

/** Pasos por el grafo desde la celda `origen` a cada una (BFS). */
function distancias(celdas, porClave, origen) {
    const dist = new Array(celdas.length).fill(-1);
    dist[origen] = 0;
    const cola = [origen];
    while (cola.length > 0) {
        const c = celdas[cola.shift()];
        for (let s = 0; s < 4; s++) {
            if (!c.puertas[s]) continue;
            const v = porClave.get(clave(c.x + DX[s], c.z + DZ[s]));
            if (v && dist[v.i] < 0) {
                dist[v.i] = dist[c.i] + 1;
                cola.push(v.i);
            }
        }
    }
    return dist;
}


/**
 * Que el plano se pueda recorrer entero y no tenga trampas: todo
 * conectado desde la esclusa, cada puerta abierta por los dos lados, sin
 * celdas repetidas, cada pasillo con su modulo correcto y las cajas en
 * su celda. Lo usan las pruebas; si falla, el generador tiene un fallo.
 *
 * @returns {string[]} los problemas (vacio si esta bien).
 */
function validaGrafo(desc) {
    const errores = [];
    const porClave = new Map();
    for (const c of desc.celdas) {
        const k = clave(c.x, c.z);
        if (porClave.has(k)) errores.push('celda repetida en ' + k);
        porClave.set(k, c);
    }
    for (const c of desc.celdas) {
        for (let s = 0; s < 4; s++) {
            if (!c.puertas[s]) continue;
            const v = porClave.get(clave(c.x + DX[s], c.z + DZ[s]));
            if (!v) errores.push('puerta al vacio en celda ' + c.i + ' lado ' + s);
            else if (!v.puertas[(s + 2) % 4]) errores.push('puerta de un solo lado ' + c.i + '->' + v.i);
        }
        if (PASILLOS[c.mod] !== undefined && rota(PASILLOS[c.mod], c.rot) !== mascaraDe(c.puertas)) {
            errores.push('pasillo mal girado en celda ' + c.i);
        }
        if (PASILLOS[c.mod] === undefined && !SALAS.includes(c.mod) && !GRANDES.includes(c.mod) && !COLOSALES.includes(c.mod)) {
            errores.push('modulo desconocido ' + c.mod);
        }
    }
    const dist = distancias(desc.celdas, porClave, 0);
    dist.forEach((d, i) => { if (d < 0) errores.push('celda ' + i + ' inalcanzable'); });
    if (desc.celdas[0].mod !== 'esclusa') errores.push('la celda 0 no es la esclusa');
    if (desc.celdas.filter((c) => c.mod === 'esclusa').length !== 1) errores.push('no hay una sola esclusa');
    if (desc.celdas.filter((c) => c.mod === 'puente').length !== 1) errores.push('no hay un solo puente');
    const pte = desc.celdas.find((c) => c.mod === 'puente');
    if (pte && (cuentaAbiertos(pte.puertas) !== 1 || !pte.puertas[(pte.rot + 2) % 4])) {
        errores.push('el puente no tiene su unica puerta al S del modelo');
    }
    // Cada sala grande: cuatro celdas en cuadro, abiertas entre si, mismo modulo.
    const porGrupo = {};
    for (const c of desc.celdas) {
        if (c.grande === undefined) continue;
        (porGrupo[c.grande] = porGrupo[c.grande] || []).push(c);
    }
    for (const g of Object.values(porGrupo)) {
        const xs = g.map((c) => c.x);
        const zs = g.map((c) => c.z);
        const n = g[0].tam || 2;
        const cuadro = g.length === n * n && Math.max(...xs) - Math.min(...xs) === n - 1 && Math.max(...zs) - Math.min(...zs) === n - 1;
        if (!cuadro) { errores.push('sala grande mal formada ' + g[0].grande); continue; }
        if (new Set(g.map((c) => c.mod)).size !== 1 || !(n === 3 ? COLOSALES : GRANDES).includes(g[0].mod)) errores.push('sala grande con modulos distintos');
        for (const a of g) {
            for (const b of g) {
                if (Math.abs(a.x - b.x) + Math.abs(a.z - b.z) !== 1) continue;
                let s = 0;
                while (s < 4 && !(a.x + DX[s] === b.x && a.z + DZ[s] === b.z)) s++;
                if (!a.puertas[s]) errores.push('sala grande cerrada por dentro ' + a.i + '-' + b.i);
            }
        }
    }
    const ids = new Set();
    for (const cj of desc.cajas) {
        if (ids.has(cj.id)) errores.push('caja repetida ' + cj.id);
        ids.add(cj.id);
        const c = desc.celdas[cj.celda];
        if (!c || Math.abs(cj.px - c.x * CELDA) > CELDA / 2 || Math.abs(cj.pz - c.z * CELDA) > CELDA / 2) {
            errores.push('caja fuera de su celda ' + cj.id);
        } else if (PASILLOS[c.mod] !== undefined) {
            // Un pasillo solo tiene paso por el centro: en su esquina, la
            // caja quedaria emparedada en el hueco muerto de la celda.
            errores.push('caja en un pasillo ' + cj.id);
        }
    }
    // Cada cerradura, en una puerta que existe, y con su tarjeta en una caja
    // a la que se llega sin pasar por ella (ni por las que vienen despues).
    const cerr = (desc.cerraduras || []).slice().sort((p, q) => dist[p.a] - dist[q.a]);
    for (let k = 0; k < cerr.length; k++) {
        const p = cerr[k];
        const a = desc.celdas[p.a];
        const b = desc.celdas[p.b];
        if (!a || !b || a.x + DX[p.lado] !== b.x || a.z + DZ[p.lado] !== b.z || !a.puertas[p.lado]) {
            errores.push('cerradura en una puerta que no existe ' + p.id);
            continue;
        }
        // Entre dos pasillos no hay hoja de puerta: la cerradura no se veria.
        if (PASILLOS[a.mod] !== undefined && PASILLOS[b.mod] !== undefined) {
            errores.push('cerradura entre dos pasillos ' + p.id);
        }
        const antes = alcanzables(desc.celdas, porClave, cerr.slice(k));
        const tiene = desc.cajas.some((cj) => antes.has(cj.celda)
            && (cj.extra || []).some((x) => x.id === p.llave));
        if (!tiene) errores.push('la tarjeta de ' + p.id + ' esta detras de su puerta');
    }
    for (const h of desc.peligros || []) {
        const c = desc.celdas[h.celda];
        if (!c || Math.abs(h.px - c.x * CELDA) > CELDA / 2 || Math.abs(h.pz - c.z * CELDA) > CELDA / 2) {
            errores.push('peligro fuera de su celda ' + h.id);
        }
    }
    return errores;
}


// ------------------------------------------------------------
//  Instancias
// ------------------------------------------------------------

// evId -> { ev, desc, abiertas: Set, dentro: Set<shipId> }
const instancias = new Map();

/** La del evento, creandola la primera vez que alguien entra. */
function abre(ev) {
    let inst = instancias.get(ev.id);
    if (!inst) {
        inst = {
            ev: ev,
            desc: genera(ev.semilla, ev.nivel, ev.tipo === 'base' ? { tema: 'base_desierto', faccion: ev.faccion } : undefined),
            abiertas: new Set(Array.isArray(ev.cajasAbiertas) ? ev.cajasAbiertas : []),
            dentro: new Set(),
            // Lo que dejaron los que cayeron dentro (server.js, muerePie).
            bolsas: Array.isArray(ev.bolsas) ? ev.bolsas : [],
            // Las puertas con tarjeta que alguien ya abrio (se quedan abiertas).
            puertasAbiertas: new Set(Array.isArray(ev.puertasAbiertas) ? ev.puertasAbiertas : []),
        };
        instancias.set(ev.id, inst);
    }
    inst.ev = ev;
    return inst;
}

function de(evId) {
    return instancias.get(evId) || null;
}

/** Si hay alguien dentro: una estacion ocupada no se borra del mundo. */
function ocupada(evId) {
    const inst = instancias.get(evId);
    return !!inst && inst.dentro.size > 0;
}

function entra(inst, shipId) {
    if (inst.dentro.size >= Ajustes.valor('estacion_max_dentro') && !inst.dentro.has(shipId)) return false;
    inst.dentro.add(shipId);
    return true;
}

function sale(inst, shipId) {
    inst.dentro.delete(shipId);
}

/** Donde se aparece al entrar y a donde hay que volver para salir. */
function puntoEntrada(inst) {
    return inst.desc.entrada;
}

function cerca(x, z, px, pz, radio) {
    const dx = x - px;
    const dz = z - pz;
    return dx * dx + dz * dz <= radio * radio;
}

/**
 * Abre una caja: la marca como abierta (para todos, y en el evento para
 * que sobreviva a un reinicio) y devuelve su botin. El botin sale de la
 * semilla de la estacion y del id de la caja, asi que no hay forma de
 * "volver a tirar" una caja mala.
 *
 * @returns {{ok: true, botin: Array}|{ok: false, razon: string}}
 */
function abreCaja(inst, cajaId, x, z) {
    const caja = inst.desc.cajas.find((c) => c.id === cajaId);
    if (!caja) return { ok: false, razon: 'esa caja no existe' };
    if (inst.abiertas.has(cajaId)) return { ok: false, razon: 'ya está vacía' };
    if (!cerca(x, z, caja.px, caja.pz, ALCANCE_CAJA)) return { ok: false, razon: 'demasiado lejos' };
    // Desde los ojos hasta el centro de la caja: a traves de una pared no.
    if (!aLaVista(inst, { x, y: Armas.OJOS, z }, { x: caja.px, y: 0.4, z: caja.pz }, cajaId)) {
        return { ok: false, razon: 'no la ves desde ahí' };
    }
    inst.abiertas.add(cajaId);
    inst.ev.cajasAbiertas = Array.from(inst.abiertas);
    return { ok: true, botin: botinDe(inst, cajaId), caja };
}

/** Lo que tiene dentro una caja, sin abrirla (null si no existe). */
function botinDe(inst, cajaId) {
    const caja = inst.desc.cajas.find((c) => c.id === cajaId);
    if (!caja) return null;
    const azar = rng((inst.desc.semilla ^ hash(cajaId)) >>> 0);
    // Y lo que el plano le mete a proposito: una tarjeta, el arma del puente.
    const sitio = inst.desc.tema && inst.desc.tema.id === TEMA_BASE.id ? 'base' : 'estacion';
    return Objetos.tiraBotin(Objetos.tablaDe(caja.tabla, sitio), inst.desc.nivel, azar).concat((caja.extra || []).map((x) => ({ id: x.id, n: x.n })));
}


// ------------------------------------------------------------
//  Puertas con tarjeta
// ------------------------------------------------------------

/** La cerradura que sigue cerrada entre las celdas a y b (indices), o null. */
function cerradaEntre(inst, a, b) {
    for (const p of inst.desc.cerraduras || []) {
        if (((p.a === a && p.b === b) || (p.a === b && p.b === a))
            && !(inst.puertasAbiertas && inst.puertasAbiertas.has(p.id))) return p;
    }
    return null;
}

/**
 * Abre una puerta con tarjeta: hay que estar delante de ella. La tarjeta la
 * gasta server.js, que es quien tiene la mochila.
 */
function abrePuerta(inst, id, x, z) {
    const p = (inst.desc.cerraduras || []).find((q) => q.id === id);
    if (!p) return { ok: false, razon: 'Esa puerta no tiene cerradura.' };
    if (inst.puertasAbiertas.has(id)) return { ok: false, razon: 'Ya está abierta.' };
    if (!cerca(x, z, p.px, p.pz, ALCANCE_CAJA)) return { ok: false, razon: 'Acércate a la puerta.' };
    inst.puertasAbiertas.add(id);
    inst.ev.puertasAbiertas = Array.from(inst.puertasAbiertas);
    // La hoja deja de ser solida para los disparos y la vista.
    inst._solidos = null;
    inst._solidosTodo = null;
    return { ok: true, puerta: p };
}

/**
 * Todo lo solido de la estacion, como cajas {c, s} en sus coordenadas: los
 * modulos girados, los tapones de los huecos sin salida y las cajas de
 * botin. Es la misma colision que pisa el cliente; se calcula una vez.
 * Las puertas no cuentan: se abren al acercarse y cada cliente las mueve
 * por su cuenta.
 */
function solidos(inst) {
    if (inst._solidosTodo) return inst._solidosTodo;
    // Lo fijo, mas las correderas que esten cerradas ahora (mueveCorrederas).
    inst._solidosTodo = solidosFijos(inst).concat(inst._correderasCerradas || []);
    return inst._solidosTodo;
}

// ------------------------------------------------------------
//  Puertas correderas
//
//  Las mismas que monta el cliente (EstacionAbandonada._monta_puertas): una
//  en cada paso que da a una sala. Se abren cuando hay alguien -piloto o
//  enemigo- a menos de RADIO_PUERTA, y cerradas tapan la vista y los tiros.
//  Sin esto, un enemigo veia y disparaba a traves de una puerta cerrada.
// ------------------------------------------------------------
const RADIO_PUERTA = 2.6;

function correderas(inst) {
    if (inst._correderas) return inst._correderas;
    const porClave = new Map(inst.desc.celdas.map((c) => [clave(c.x, c.z), c]));
    const hechas = new Set();
    const out = [];
    for (const c of inst.desc.celdas) {
        for (let lado = 0; lado < 4; lado++) {
            if (!c.puertas[lado]) continue;
            const v = porClave.get(clave(c.x + DX[lado], c.z + DZ[lado]));
            if (!v) continue;
            if (PASILLOS[c.mod] !== undefined && PASILLOS[v.mod] !== undefined) continue;
            if (c.grande !== undefined && c.grande === v.grande) continue;
            const k = Math.min(c.i, v.i) + '_' + Math.max(c.i, v.i);
            if (hechas.has(k)) continue;
            hechas.add(k);
            const ns = lado % 2 === 0;
            out.push({
                id: 'puerta:' + k, a: c.i, b: v.i, corredera: true,
                c: { x: c.x * CELDA + DX[lado] * CELDA / 2, y: 1.4, z: c.z * CELDA + DZ[lado] * CELDA / 2 },
                s: { x: ns ? 2.5 : 0.1, y: 2.8, z: ns ? 0.1 : 2.5 },
            });
        }
    }
    inst._correderas = out;
    return out;
}

/**
 * Abre o cierra las correderas segun quien hay cerca (`gente`: [{x, z}]).
 * Lo llama server.js en cada tic, antes de la IA y los peligros. Hasta la
 * primera llamada estan todas abiertas (asi las pruebas sin servidor miden
 * la geometria fija).
 */
function mueveCorrederas(inst, gente) {
    const cerradas = correderas(inst).filter((p) =>
        // Las de tarjeta cerradas ya las tapa su hoja maciza (solidosFijos).
        !cerradaEntre(inst, p.a, p.b)
        && !gente.some((g) => Math.hypot(g.x - p.c.x, g.z - p.c.z) < RADIO_PUERTA));
    const firma = cerradas.map((p) => p.id).join(',');
    if (firma === inst._firmaCorrederas) return;
    inst._firmaCorrederas = firma;
    inst._correderasCerradas = cerradas;
    inst._solidosTodo = null;
}

function solidosFijos(inst) {
    if (inst._solidos) return inst._solidos;
    const kit = colisionesKit(inst.desc);
    const pre = kitDe(inst.desc).prefijo;
    const out = [];
    const pon = (pieza, cx, cz, rot, id) => {
        for (const b of kit[pieza] || []) {
            // El giro de la pieza: un cuarto de vuelta N->E lleva (x, z) a (-z, x).
            let x = b[0];
            let z = b[2];
            for (let k = 0; k < rot; k++) { const t = x; x = -z; z = t; }
            const impar = rot % 2 === 1;
            out.push({
                c: { x: cx + x, y: b[1], z: cz + z },
                s: { x: impar ? b[5] : b[3], y: b[4], z: impar ? b[3] : b[5] },
                id: id || '',
            });
        }
    };
    for (const c of inst.desc.celdas) {
        const cx = c.x * CELDA;
        const cz = c.z * CELDA;
        const pieza = pre + c.mod + '_v' + c.variante;
        if (c.grande !== undefined) {
            // Una sala grande es UNA pieza, centrada en su bloque de 2 x 2 (o de
            // 3 x 3): la pone su primera celda (parte 0, la de menor x y z).
            const n = c.tam || 2;
            if (c.parte === 0) pon(pieza, cx + (n - 1) * CELDA / 2, cz + (n - 1) * CELDA / 2, 0);
        } else {
            pon(pieza, cx, cz, c.rot);
        }
        if (PASILLOS[c.mod] !== undefined) continue;
        const huecos = huecosKit(inst.desc)[pieza];
        for (let lado = 0; lado < 4; lado++) {
            if (c.puertas[lado] || (c.mod === 'esclusa' && lado === 0)) continue;
            // Solo se tapan los huecos que tiene la pieza (el puente es ciego al E y al O).
            if (huecos && !huecos.includes((lado - c.rot + 4) % 4)) continue;
            pon(pre + 'pared_cierre', cx, cz, lado);
        }
    }
    for (const cj of inst.desc.cajas) {
        const m = MEDIDA_CAJA[cj.modelo.split('_')[1]] || MEDIDA_CAJA.M;
        out.push({ c: { x: cj.px, y: m.y / 2, z: cj.pz }, s: m, id: cj.id });
    }
    // Las puertas con tarjeta que siguen cerradas: una hoja maciza.
    for (const p of inst.desc.cerraduras || []) {
        if (inst.puertasAbiertas && inst.puertasAbiertas.has(p.id)) continue;
        const ns = p.lado % 2 === 0;
        out.push({ c: { x: p.px, y: 1.5, z: p.pz }, s: { x: ns ? 2.8 : 0.3, y: 3.0, z: ns ? 0.3 : 2.8 }, id: p.id });
    }
    inst._solidos = out;
    return out;
}

/**
 * Si nada solido se cruza entre a y b (se ignora lo que tenga id `menos`).
 * `sinPuertas`: como si las correderas estuvieran abiertas (para planear
 * una ruta: al llegar a ellas se abren).
 */
function aLaVista(inst, a, b, menos, sinPuertas) {
    const d = { x: b.x - a.x, y: b.y - a.y, z: b.z - a.z };
    const l = Math.hypot(d.x, d.y, d.z);
    if (l < 1e-6) return true;
    const u = { x: d.x / l, y: d.y / l, z: d.z / l };
    for (const caja of solidos(inst)) {
        if (menos && caja.id === menos) continue;
        if (sinPuertas && caja.corredera) continue;
        if (Armas.rayoCaja(a, u, caja.c, caja.s) < l - 0.05) return false;
    }
    return true;
}

/** Si se puede volver a la nave desde (x, z). */
function enSalida(inst, x, z) {
    const s = inst.desc.entrada.salida;
    return cerca(x, z, s.px, s.pz, ALCANCE_SALIDA) || enEvacuacion(inst, x, z);
}

/** Si esta junto a la compuerta de evacuacion del puente (otra forma de volver). */
function enEvacuacion(inst, x, z) {
    const e = inst.desc.evacuacion;
    return !!e && cerca(x, z, e.sx, e.sz, ALCANCE_SALIDA);
}

/** Olvida las instancias vacias de eventos que ya no existen. */
function limpia(idsVivos) {
    for (const [id, inst] of instancias) {
        if (inst.dentro.size === 0 && !idsVivos.has(id)) instancias.delete(id);
    }
}


module.exports = {
    CELDA,
    ALTO,
    ALCANCE_SALIDA,
    ALCANCE_CAJA,
    MAX_DENTRO,
    MAX_CELDAS,
    MAX_ENEMIGOS,
    DIST_CERCA,
    ENEMIGOS_CERCA,
    BUCLES,
    PASILLOS,
    SALAS,
    GRANDES,
    ALTO_GRANDE,
    COLOSALES,
    ALTO_COLOSAL,
    TEMA_BASE,
    BASE_INTERIOR,
    TEMAS,
    rng,
    rota,
    genera,
    validaGrafo,
    abre,
    de,
    ocupada,
    entra,
    sale,
    puntoEntrada,
    abreCaja,
    botinDe,
    cerradaEntre,
    abrePuerta,
    alcanzables,
    CERRADURAS,
    DENSIDAD_PELIGROS,
    PELIGROS_DESDE,
    solidos,
    aLaVista,
    correderas,
    mueveCorrederas,
    enEvacuacion,
    RADIO_PUERTA,
    enSalida,
    limpia,
    _instancias: instancias,
};
