// ============================================================
//  VIVIENDAS DE JUGADOR
//
//  Una casa es, como una ciudad, una entidad DISCRETA: el servidor la
//  genera y el cliente dibuja los numeros que recibe. No hay funcion
//  que replicar en tres lenguajes ni paridad numerica que vigilar.
//
//  LA CASA SE ASIENTA EN EL TERRENO, ALLANADO
//
//  Antes iba sobre una losa gris que quedaba por encima del punto mas
//  alto de la parcela. Ahora el terreno se ALLANA: dentro de la zona
//  plana (PLATFORM_RADIUS) el suelo esta a la cota media del relieve que
//  habia -lo que se rebaja compensa lo que se rellena- y en el TALUD de
//  alrededor se funde con el relieve natural. La funcion de relieve NO
//  cambia (esta replicada en tres lenguajes): el allanado es una cuenta
//  aparte sobre la cota que ya se guarda (deckRadius), y la aplican igual
//  sueloCasas() aqui -getGroundRadius-, NetworkManager.nivela_casas en el
//  cliente -lo que pisa el piloto- y PlanetSurface -la malla del parche,
//  que es solo visual-. La medida sigue siendo la de planet_cities
//  (surfaceExtremes), no una copia.
//
//  LA PROPIEDAD ES DEL MUNDO, NO DE LA SESION
//
//  El archivo propio -data/viviendas.json, al estilo de mercado.js- y
//  no un campo en la ficha del jugador, porque una casa tiene que
//  seguir existiendo, viendose y estorbando el paso con su dueño
//  desconectado. La ficha solo guarda un `homeId` de conveniencia para
//  saber de un vistazo si ya tienes casa; si alguna vez discrepan,
//  manda este archivo.
//
//  EL DUEÑO SE GUARDA POR TOKEN, Y EL TOKEN NO SALE DE AQUI
//
//  `ship.id` es de la CONEXION: cambia al reconectar, y una casa atada
//  a el se quedaria huerfana al volver a entrar. El identificador
//  estable de un jugador es su token, que es con lo que persistence.js
//  indexa las fichas. Pero un token es una credencial: mandarselo a
//  los demas clientes para que sepan de quien es la casa seria regalar
//  la cuenta. Por eso nada sale de este modulo en crudo: `paraCliente`
//  traduce el token a un nombre y a un "es tuya", y es la unica forma
//  en que una casa cruza la red.
// ============================================================

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');

const Terrain = require('./planet_terrain');
const Cities = require('./planet_cities');
const Almacen = require('./almacen.js');

const DIR = require('./rutas.js').DATA;
const ARCHIVO = path.join(DIR, 'viviendas.json');
const TEMPORAL = ARCHIVO + '.tmp';
const VERSION = 1;

// --- Escala ---
//
// Una ciudad tiene 170 de radio de plataforma; una casa es una parcela,
// no un asentamiento. 26 da una cubierta de 52 de lado a lado: sitio
// para una construccion con habitaciones por las que se camina y algo
// de patio, sin convertirse en un edificio publico.
const PLATFORM_RADIUS = 20.0;

// Anchura del talud alrededor de la zona plana, donde el terreno allanado
// se funde con el natural (smoothstep, la misma curva en el cliente).
const TALUD = 12.0;

// Version del asiento: 1 = losa sobre el punto mas alto, 2 = terreno allanado
// a la cota media. Una casa con otra se vuelve a medir al arrancar (reasienta).
const ASIENTO = 2;

// Holgura de la antigua losa (asiento 1) sobre el punto mas alto. Ya no se
// usa para medir: se exporta para los bancos que comparan con la losa.
const DECK_CLEARANCE = 3.0;

// El cimiento de la casa baja esto por debajo de la cota allanada (baseRadius).
// Con el terreno exacto queda enterrado; de lejos, cuando la malla del parche
// tiene celdas de decenas de metros y ya no reproduce el allanado, tapa el
// hueco que se abriria bajo las paredes.
const BASE_EMBED = 8.0;

// Desnivel maximo admisible dentro de la parcela. Por encima de esto la
// plataforma seria un pilar y la casa parecerìa encaramada: es la misma
// medida que ordena a las candidatas a ciudad (`relief`), usada aqui
// como umbral en vez de como orden.
const MAX_RELIEF = 18.0;

// Separacion minima entre casas, en unidades de mundo. Casi diez veces
// el radio de plataforma: impide solapes de cubierta -dos cotas de
// suelo distintas para el mismo punto- y, de paso, que se formen
// barrios por acumulacion sin que nadie lo haya decidido.
const MIN_SEPARATION = 240.0;

// Margen sobre el nivel del mar, en METROS de altura (ajuste casa_margen_orilla).
// Antes era el de las ciudades (LAND_MARGIN = 0,02 de elevacion, unos 6 m en un
// planeta de 7 km y 19 en uno de 21): en una costa llana eso dejaba fuera tierra
// seca a 40-100 m del agua, y el jugador leia "aqui hay agua" con el mar lejos.
// Una casa no esconde nada bajo la losa: basta con que no pise el agua.
const MARGEN_ORILLA = 1.5;
function margenOrilla(planetRadius) {
    return Ajustes.valor('casa_margen_orilla') / Terrain.amplitud(planetRadius);
}

// Precio. Anclado en tests/progresion.js: la primera ampliacion de
// bodega cuesta 2500 y es alrededor de una hora de juego; una bodega
// llena de mineral corriente ronda los 625. 1200 son dos viajes -media
// hora- y deja la ampliacion de bodega como primer hito de verdad.
const PRECIO = 1200;

// Paso de la rejilla con la que se mide la parcela.
//
// Empezo en 4 y el banco lo cazo: midiendo despues con una rejilla de
// 121 puntos por lado, la peor holgura contra el terreno quedaba en
// 0,98 de las 3 unidades de DECK_CLEARANCE. O sea que entre dos
// muestras del generador se escondia un pico de dos unidades, y con una
// cubierta un poco mas ajustada habria asomado. A 2 la parcela son 729
// puntos -nada, se mide una vez al comprar- y el margen deja de
// depender de la suerte.
const PASO_REJILLA = 2.0;


// ESTILOS DE CASA. Solo cambia lo que se VE -la cascara del edificio-: la casa de dentro
// mide lo mismo en todos, asi que las reglas de decoracion no distinguen uno de otro. Cada
// estilo suma `extra` al precio base. `basica` es la caja de siempre.
// Los estilos con cascara salen de casas_estilos.json, que escribe tools/blender_casas.py junto
// a los modelos: asi el nombre, la descripcion y el precio de cada uno tienen un solo origen.
const _ESTILOS_MODELADOS = (() => {
    try { return JSON.parse(fs.readFileSync(path.join(__dirname, 'casas_estilos.json'), 'utf8')); } catch (e) { return {}; }
})();
const ESTILOS = { basica: { nombre: 'Básica', extra: 0, familia: 'basica', descripcion: 'La caja de siempre: paredes lisas y techo plano.' } };
// La parcela sin casa: allanada, con su almacen de cajas, para levantar la vivienda a mano
// pieza a pieza (vivienda_obra.js). Se puede construir tambien alrededor de una casa hecha.
ESTILOS.obra = { nombre: 'Parcela vacía (obra propia)', extra: 0, familia: 'obra',
    descripcion: 'Sin casa: levántala tú pieza a pieza con material del almacén.' };
for (const id of Object.keys(_ESTILOS_MODELADOS)) {
    const e = _ESTILOS_MODELADOS[id];
    ESTILOS[id] = { nombre: String(e.nombre), extra: Math.max(0, Math.floor(Number(e.extra) || 0)), familia: String(e.familia), descripcion: String(e.descripcion) };
}
const ESTILO_DEFECTO = 'basica';
// Lo que cuesta obrar la casa para cambiarle el estilo, ademas del extra del nuevo.
const PRECIO_OBRAS = 100;
// Lo que cuesta MUDAR la casa a otra parcela. Se lleva todo -muebles, almacen, cajas- porque la casa
// sigue siendo la misma (mismo id); solo cambia donde esta.
const PRECIO_MUDANZA = 300;

function estiloValido(e) {
    return typeof e === 'string' && Object.prototype.hasOwnProperty.call(ESTILOS, e);
}

/** Lo que cuesta reclamar una parcela con ese estilo. */
function precioDe(estilo) {
    return Ajustes.valor('casa_precio') + (estiloValido(estilo) ? ESTILOS[estilo].extra : 0);
}

function estilosParaCliente() {
    return Object.keys(ESTILOS).map((id) => ({
        id, nombre: ESTILOS[id].nombre, descripcion: ESTILOS[id].descripcion, familia: ESTILOS[id].familia,
        extra: ESTILOS[id].extra, precio: precioDe(id),
        cambio: id === ESTILO_DEFECTO ? Ajustes.valor('casa_obras') : ESTILOS[id].extra + Ajustes.valor('casa_obras'),
    }));
}

let casas = null; // Map id -> casa


function _vacio() {
    casas = new Map();
}


function carga() {
    _vacio();
    try {
        if (!fs.existsSync(ARCHIVO)) return;
        const bruto = JSON.parse(fs.readFileSync(ARCHIVO, 'utf8'));
        if (!bruto || bruto.version !== VERSION || !Array.isArray(bruto.casas)) return;
        for (const c of bruto.casas) {
            if (!c || typeof c.id !== 'string') continue;
            if (!isFinite(c.deckRadius) || !isFinite(c.nx)) continue;
            // Una casa guardada antes de que hubiera decoracion no trae la
            // lista; y un objeto roto no debe tumbar la casa entera.
            c.objetos = Array.isArray(c.objetos)
                ? c.objetos.filter(o => o && typeof o.id === 'string' && typeof o.tipo === 'string'
                    && isFinite(o.x) && isFinite(o.z) && isFinite(o.giro))
                : [];
            // Apilado: una casa guardada antes de que hubiera pilas no trae `y` ni
            // `sobre`; y una pieza apoyada en algo que ya no existe se queda en el
            // suelo en vez de flotar.
            const ids = new Set(c.objetos.map(o => o.id));
            for (const o of c.objetos) {
                o.y = (Number.isFinite(o.y) && o.y >= 0) ? o.y : 0;
                o.sobre = (typeof o.sobre === 'string' && ids.has(o.sobre)) ? o.sobre : '';
                if (o.sobre === '') o.y = 0;
                // La calidad de un mueble fabricado (deco_mejoras.js).
                if (!(Number(o.cal) > 0)) delete o.cal; else o.cal = Math.min(1, Number(o.cal));
            }
            c.almacen = Almacen.limpia(c.almacen);
            c.lotes = require('./lotes.js').limpia(c.lotes);
            c.reaparecer = c.reaparecer === true;
            // El giro de la rejilla de la obra (vivienda_obra.giraRejilla), si es un numero.
            if (!Number.isFinite(c.rejilla) || !c.rejilla) delete c.rejilla;
            // Las casas de antes de los estilos son la caja basica.
            if (!estiloValido(c.estilo)) c.estilo = ESTILO_DEFECTO;
            casas.set(c.id, c);
        }
    } catch (e) {
        console.log('[VIVIENDAS] no se pudo leer: ' + e.message);
    }
}


function guarda() {
    if (!casas) return;
    try {
        if (!fs.existsSync(DIR)) fs.mkdirSync(DIR, { recursive: true });
        const lista = Array.from(casas.values());
        fs.writeFileSync(TEMPORAL, JSON.stringify({ version: VERSION, casas: lista }, null, 1));
        fs.renameSync(TEMPORAL, ARCHIVO);
    } catch (e) {
        console.log('[VIVIENDAS] no se pudo guardar: ' + e.message);
    }
}


/** Las casas de un planeta. El servidor las cachea en planet.houses. */
function deLPlaneta(planetId) {
    if (!casas) carga();
    const out = [];
    for (const c of casas.values()) {
        if (c.planetId === planetId) out.push(c);
    }
    return out;
}


/** La casa de un jugador -por TOKEN, no por id de conexion-, o null. */
function deLJugador(ownerToken) {
    if (!casas) carga();
    if (!ownerToken) return null;
    for (const c of casas.values()) {
        if (c.ownerToken === ownerToken) return c;
    }
    return null;
}


/**
 * La version que se manda por la red. Sin token: lo que el cliente
 * necesita saber es como se llama el dueño y si la casa es suya.
 */
function paraCliente(casa, tokenDelQueMira) {
    return {
        id: casa.id,
        ownerName: casa.ownerName || '',
        mio: !!tokenDelQueMira && casa.ownerToken === tokenDelQueMira,
        planetId: casa.planetId,
        nx: casa.nx, ny: casa.ny, nz: casa.nz,
        platformRadius: casa.platformRadius,
        talud: Number.isFinite(casa.talud) ? casa.talud : TALUD,
        giro: giroValido(casa.giro),
        deckRadius: casa.deckRadius,
        baseRadius: casa.baseRadius,
        seed: casa.seed,
        nivel: casa.nivel || 1,
        estilo: estiloValido(casa.estilo) ? casa.estilo : ESTILO_DEFECTO,
        // Los muebles son PUBLICOS, igual que la casa: quien entra los ve.
        // Se copian objeto a objeto para no dar nunca una referencia viva
        // al registro que se guarda en disco.
        objetos: (casa.objetos || []).map(o => ({ id: o.id, tipo: o.tipo, x: o.x, z: o.z, giro: o.giro,
            y: Number.isFinite(o.y) ? o.y : 0, sobre: typeof o.sobre === 'string' ? o.sobre : '',
            ...(o.cal > 0 ? { cal: o.cal } : {}), ...(o.p > 0 ? { p: o.p } : {}) })),
        // La obra hecha a mano (vivienda_obra.js), publica como los muebles. `llave`: quien
        // mira puede construir aqui aunque no sea suya.
        piezas: (casa.piezas || []).map((p) => {
            const o = { id: p.id, tipo: p.tipo, acabado: p.acabado, r: p.r, p: p.p, giro: p.giro };
            if (p.r === 'l') { o.x = p.x; o.z = p.z; } else { o.i = p.i; o.j = p.j; }
            if (p.cal > 0) o.cal = p.cal;
            return o;
        }),
        // El giro de la rejilla de la obra (rad): las piezas van en ese marco.
        ...(Number.isFinite(casa.rejilla) && casa.rejilla ? { rejilla: casa.rejilla } : {}),
        llave: !!tokenDelQueMira && (casa.llaves || []).some((l) => l.token === tokenDelQueMira),
        // El almacen es PRIVADO: solo lo ve su dueño.
        ...((!!tokenDelQueMira && casa.ownerToken === tokenDelQueMira)
            ? { almacen: Object.assign({}, casa.almacen || {}), reaparecer: casa.reaparecer === true,
                llaves: (casa.llaves || []).map((l) => l.nombre) } : {}),
    };
}


/**
 * Casa cuya PLATAFORMA contiene la direccion dada, o null.
 *
 * Copia deliberada de Cities.cityAtDirection: misma comparacion de
 * cosenos sobre el radio de plataforma. Lo que sustituye al terreno
 * como suelo posable se decide igual para una ciudad que para una casa.
 */
function casaEnDireccion(lista, nx, ny, nz, planetRadius) {
    if (!lista || lista.length === 0) return null;
    for (const c of lista) {
        const dot = nx * c.nx + ny * c.ny + nz * c.nz;
        const radius = c.platformRadius || PLATFORM_RADIUS;
        if (dot >= Math.cos(radius / planetRadius)) return c;
    }
    return null;
}


/**
 * Mide la parcela y dice si se puede construir ahi.
 *
 * Devuelve SIEMPRE la misma respuesta para el mismo sitio: es la unica
 * funcion que decide, y la usan tanto la previsualizacion como la
 * compra. Con dos funciones distintas acabaria marcando en verde un
 * sitio que al pagar se rechaza.
 */
function validaParcela(planetEnt, nx, ny, nz, lista) {
    const planetRadius = planetEnt.radius || 7000.0;
    const seed = planetEnt.terrainSeed || 0.0;
    const seaLevel = planetEnt.seaLevel || 0.0;

    const n = Math.hypot(nx, ny, nz);
    if (!(n > 0.0001)) return { ok: false, motivo: 'direccion_invalida' };
    const d = [nx / n, ny / n, nz / n];

    // Dentro del casco urbano de una ciudad: no es tierra libre. Se mide
    // contra cityRadius y no contra platformRadius a proposito -no
    // queremos casas pegadas a la losa de una ciudad, queremos que estén
    // fuera de la ciudad.
    if (Cities.townAtDirection(planetEnt.cities, d[0], d[1], d[2], planetRadius)) {
        return { ok: false, motivo: 'en_ciudad' };
    }

    // Sobre un yacimiento: es suelo de trabajo, no de vivienda.
    if (Cities.depositAtDirection(planetEnt.deposits, d[0], d[1], d[2], planetRadius)) {
        return { ok: false, motivo: 'sobre_yacimiento' };
    }

    // Junto a un puesto de carga: la parcela no puede pisar su cubierta ni su
    // talud, y una casa pegada al muelle estorbaria a los que cargan.
    for (const p of (planetEnt.puestos || [])) {
        const dot = d[0] * p.nx + d[1] * p.ny + d[2] * p.nz;
        const ang = Math.acos(Math.max(-1, Math.min(1, dot)));
        if (ang * planetRadius < p.plataformaRadio + (p.talud || 0) + PLATFORM_RADIUS + 60.0) {
            return { ok: false, motivo: 'en_puesto' };
        }
    }

    // Demasiado cerca de otra casa. Antes de medir el terreno, que es lo
    // caro.
    for (const c of (lista || [])) {
        const dot = d[0] * c.nx + d[1] * c.ny + d[2] * c.nz;
        const ang = Math.acos(Math.max(-1, Math.min(1, dot)));
        if (ang * planetRadius < Ajustes.valor('casa_separacion')) {
            return { ok: false, motivo: 'vecino_cerca' };
        }
    }

    // El centro tiene que ser tierra firme antes de gastar una rejilla.
    const margen = margenOrilla(planetRadius);
    if (Terrain.planetElevation(d[0], d[1], d[2], seed, planetRadius) <= seaLevel + margen) {
        return { ok: false, motivo: 'agua' };
    }

    const ext = mideParcela(d, planetRadius, seed, seaLevel, margen);

    // Agua en cualquier punto de la parcela, no solo en el centro: una
    // casa a medias sobre la orilla se inunda por un lado.
    if (ext.anyWater) return { ok: false, motivo: 'agua' };

    const relieve = ext.hi - ext.lo;
    if (relieve > Ajustes.valor('casa_relieve_max')) return { ok: false, motivo: 'pendiente' };

    return {
        ok: true,
        motivo: '',
        nx: d[0],
        ny: d[1],
        nz: d[2],
        relieve: Number(relieve.toFixed(3)),
        platformRadius: PLATFORM_RADIUS,
        talud: TALUD,
        deckRadius: Number(ext.media.toFixed(3)),
        baseRadius: Number((ext.media - BASE_EMBED).toFixed(3)),
    };
}


// La zona plana medida: extremos, agua y cota media (la del allanado).
function mideParcela(d, planetRadius, seed, seaLevel, margen) {
    return Cities.surfaceExtremes(d, PLATFORM_RADIUS, planetRadius, seed, seaLevel,
        Cities.gridSamples(PLATFORM_RADIUS, PASO_REJILLA), margen);
}


/**
 * El suelo con las casas allanadas: `rTerreno` es el radio del relieve
 * natural en esa direccion. Dentro de la zona plana de una casa vale su
 * cota (deckRadius); en el talud se funde con smoothstep hasta el relieve;
 * fuera, el relieve tal cual. Distancia por cuerda, como la malla del
 * parche en el cliente (a estas distancias la diferencia con el arco es de
 * milesimas). La MISMA cuenta en NetworkManager.nivela_casas y en
 * PlanetSurface._nivela_casas: si cambia aqui, cambia alli.
 */
function sueloCasas(lista, nx, ny, nz, planetRadius, rTerreno) {
    if (!lista || lista.length === 0) return rTerreno;
    for (const c of lista) {
        const dx = nx - c.nx, dy = ny - c.ny, dz = nz - c.nz;
        let dist = Math.sqrt(dx * dx + dy * dy + dz * dz) * planetRadius;
        // Las islas HEXAGONALES de los asentamientos del mar (pueblos_mar.js): la «distancia» es la del
        // hexagono (con un vertice en el eje x del puesto), no la del circulo. Misma cuenta en
        // NetworkManager.nivela_casas.
        if (c.hex && dist < (c.platformRadius + (c.talud || 0)) * 1.2) {
            const h = c.hex;
            const lx = (dx * h[0] + dy * h[1] + dz * h[2]) * planetRadius;
            const lz = (dx * h[3] + dy * h[4] + dz * h[5]) * planetRadius;
            dist = Math.max(Math.abs(lz), Math.abs(lx * 0.8660254 + lz * 0.5), Math.abs(lx * 0.8660254 - lz * 0.5));
        }
        const r0 = c.platformRadius || PLATFORM_RADIUS;
        const r1 = r0 + (Number.isFinite(c.talud) ? c.talud : TALUD);
        if (dist >= r1) continue;
        if (dist <= r0) return c.deckRadius;
        let t = (dist - r0) / (r1 - r0);
        t = t * t * (3 - 2 * t);
        return c.deckRadius + (rTerreno - c.deckRadius) * t;
    }
    return rTerreno;
}


// El giro de una casa, en [0, 2pi). Lo que no sea un numero, 0.
function giroValido(g) {
    const n = Number(g);
    if (!Number.isFinite(n)) return 0;
    const t = n % (2 * Math.PI);
    return Number((t < 0 ? t + 2 * Math.PI : t).toFixed(4));
}


/**
 * Cobra y da de alta la casa.
 *
 * Muta ship.credits y no sabe nada de sockets, igual que las funciones
 * de economy.js: quien la llama se encarga de contestar y de avisar a
 * los demas.
 */
function aplicaCompra(ship, planetEnt, lista, systemId, estilo, sitio) {
    if (!casas) carga();

    if (estilo === undefined || estilo === null || estilo === '') estilo = ESTILO_DEFECTO;
    if (!estiloValido(estilo)) return { ok: false, motivo: 'estilo_desconocido' };
    const coste = precioDe(estilo);
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    if (deLJugador(ship.token)) return { ok: false, motivo: 'ya_tienes_casa' };
    if ((ship.credits || 0) < coste) return { ok: false, motivo: 'sin_creditos' };

    // Los pies van en coordenadas del sistema: la direccion se mide desde el
    // CENTRO DEL PLANETA, como en parcelaDelPiloto (server.js). Sin restarlo,
    // la previsualizacion daba verde y la compra medía otro punto del
    // planeta -a menudo mar- y contestaba 'agua'.
    // `sitio` ({nx, ny, nz, giro}) es el punto elegido en la vista cenital; quien
    // llama ya comprobo que esta al alcance del piloto. Sin el, bajo los pies.
    const v = sitio
        ? validaParcela(planetEnt, sitio.nx, sitio.ny, sitio.nz, lista)
        : validaParcela(planetEnt, (ship.footX || 0) - (planetEnt.x || 0),
            (ship.footY || 0) - (planetEnt.y || 0), (ship.footZ || 0) - (planetEnt.z || 0), lista);
    if (!v.ok) return { ok: false, motivo: v.motivo };

    let n = 0;
    for (const c of casas.values()) {
        if (c.planetId === planetEnt.id) n++;
    }
    const id = `casa_${planetEnt.id}_${n}_${Date.now().toString(36)}`;

    const casa = {
        id,
        ownerToken: ship.token,
        ownerName: ship.name || '',
        systemId: systemId || ship.systemId || '',
        planetId: planetEnt.id,
        nx: Number(v.nx.toFixed(6)),
        ny: Number(v.ny.toFixed(6)),
        nz: Number(v.nz.toFixed(6)),
        platformRadius: v.platformRadius,
        talud: v.talud,
        deckRadius: v.deckRadius,
        baseRadius: v.baseRadius,
        giro: giroValido(sitio ? sitio.giro : 0),
        asiento: ASIENTO,
        // Semilla propia derivada del id, para que el cliente varie el
        // trazado sin que haga falta mandarle nada mas.
        seed: Number(((n * 37.13 + (Date.now() % 9973) * 0.011) % 1000).toFixed(3)),
        // Contra que forma del terreno se midio la cota (ver reasienta).
        terreno: Terrain.TERRAIN_VERSION,
        nivel: 1,
        estilo,
        objetos: [],
        almacen: {},
        reaparecer: false,
        createdAt: Date.now(),
    };

    casas.set(id, casa);
    ship.credits -= coste;
    ship.homeId = id;
    guarda();

    return { ok: true, motivo: '', casa };
}


/**
 * Vuelve a medir la plataforma de las casas de un planeta cuya cota se
 * calculo con OTRA forma del terreno (Terrain.TERRAIN_VERSION).
 *
 * deckRadius y baseRadius se guardan en disco -son la verdad de lo que se
 * pisa, ver getGroundRadius- y se midieron contra el relieve de su dia. Si
 * la funcion de terreno cambia, la misma casa quedaria flotando sobre un
 * valle nuevo o enterrada bajo una loma nueva. La casa NO se mueve ni se
 * rechaza (el jugador la pago): solo se le vuelve a apoyar la losa con la
 * MISMA cuenta que al comprarla (surfaceExtremes). Devuelve cuantas cambio.
 */
function reasienta(planetEnt, lista) {
    if (!casas) carga();
    const planetRadius = planetEnt.radius || 7000.0;
    const seed = planetEnt.terrainSeed || 0.0;
    const seaLevel = planetEnt.seaLevel || 0.0;
    let n = 0;
    for (const c of (lista || [])) {
        if (c.terreno === Terrain.TERRAIN_VERSION && c.asiento === ASIENTO) continue;
        // Las de la losa (asiento 1) pasan al terreno allanado: misma zona plana
        // y talud que una nueva, sin girar.
        const ext = mideParcela([c.nx, c.ny, c.nz], planetRadius, seed, seaLevel, margenOrilla(planetRadius));
        c.platformRadius = PLATFORM_RADIUS;
        c.talud = TALUD;
        c.deckRadius = Number(ext.media.toFixed(3));
        c.baseRadius = Number((ext.media - BASE_EMBED).toFixed(3));
        c.giro = giroValido(c.giro);
        c.terreno = Terrain.TERRAIN_VERSION;
        c.asiento = ASIENTO;
        n++;
    }
    if (n > 0) guarda();
    return n;
}


/**
 * Cambia el estilo de una casa que ya es del piloto. Cuesta el extra del estilo nuevo mas las
 * obras. No toca nada de dentro: los muebles siguen donde estan.
 */
function cambiaEstilo(casa, ship, estilo) {
    if (!casa || !ship || !ship.token || casa.ownerToken !== ship.token) return { ok: false, motivo: 'no_es_tuya' };
    if (!estiloValido(estilo)) return { ok: false, motivo: 'estilo_desconocido' };
    if ((casa.estilo || ESTILO_DEFECTO) === estilo) return { ok: false, motivo: 'ya_tiene_ese_estilo' };
    // De la parcela vacia a una casa hecha: la caja no puede caer encima de la obra, y los
    // muebles de una casa hecha no se quedan a la intemperie al quitarla.
    if (estilo !== 'obra' && casa.estilo === 'obra' && require('./vivienda_obra.js').estorbaACasa(casa)) {
        return { ok: false, motivo: 'obra_estorba' };
    }
    if (estilo === 'obra' && casa.estilo !== 'obra' && muebleDentro(casa)) return { ok: false, motivo: 'muebles_dentro' };
    // Y al reves: la caja de una casa hecha no puede caer encima de un mueble del campo.
    if (estilo !== 'obra' && casa.estilo === 'obra' && muebleBajoLaCasa(casa)) return { ok: false, motivo: 'muebles_estorban' };
    const coste = ESTILOS[estilo].extra + Ajustes.valor('casa_obras');
    if ((ship.credits || 0) < coste) return { ok: false, motivo: 'sin_creditos', coste };
    ship.credits -= coste;
    casa.estilo = estilo;
    guarda();
    return { ok: true, estilo, coste };
}


/**
 * Muda la casa del piloto a la parcela donde esta de pie. La parcela se valida igual que al
 * comprar, sin contar la propia casa (puede mudarse a pocos metros). Devuelve tambien el planeta
 * en el que estaba, para que quien llame la quite de su cache si cambia de planeta.
 */
function muda(ship, planetEnt, nx, ny, nz, lista, systemId, giro) {
    if (!casas) carga();
    if (!ship || !ship.token) return { ok: false, motivo: 'sin_sesion' };
    const casa = deLJugador(ship.token);
    if (!casa) return { ok: false, motivo: 'no_tienes_casa' };
    if ((ship.credits || 0) < Ajustes.valor('casa_mudanza')) return { ok: false, motivo: 'sin_creditos', coste: Ajustes.valor('casa_mudanza') };
    const otras = (lista || []).filter((c) => c.id !== casa.id);
    const v = validaParcela(planetEnt, nx, ny, nz, otras);
    if (!v.ok) return { ok: false, motivo: v.motivo };
    const planetaAntes = casa.planetId;
    casa.planetId = planetEnt.id;
    casa.systemId = systemId || ship.systemId || casa.systemId;
    casa.nx = Number(v.nx.toFixed(6));
    casa.ny = Number(v.ny.toFixed(6));
    casa.nz = Number(v.nz.toFixed(6));
    casa.platformRadius = v.platformRadius;
    casa.talud = v.talud;
    casa.deckRadius = v.deckRadius;
    casa.baseRadius = v.baseRadius;
    casa.giro = giroValido(giro);
    casa.asiento = ASIENTO;
    casa.terreno = Terrain.TERRAIN_VERSION;
    ship.credits -= Ajustes.valor('casa_mudanza');
    guarda();
    return { ok: true, motivo: '', casa, planetaAntes, coste: Ajustes.valor('casa_mudanza') };
}


/**
 * Derriba la casa del piloto. No se devuelve dinero. Para no perder nada sin querer, se niega si
 * el almacen tiene mineral o hay cajas guardadas (`cajasDentro` lo cuenta quien llama: las cajas
 * viven en otro modulo). Los muebles los devuelve al inventario quien llama, con la casa ya borrada.
 */
function elimina(ship, cajasDentro) {
    if (!casas) carga();
    if (!ship || !ship.token) return { ok: false, motivo: 'sin_sesion' };
    const casa = deLJugador(ship.token);
    if (!casa) return { ok: false, motivo: 'no_tienes_casa' };
    const almacen = casa.almacen || {};
    if (Object.keys(almacen).some((k) => Number(almacen[k]) > 0)) return { ok: false, motivo: 'almacen_lleno' };
    if ((cajasDentro || 0) > 0) return { ok: false, motivo: 'cajas_en_casa' };
    if ((casa.piezas || []).length > 0) return { ok: false, motivo: 'hay_obra' };
    casas.delete(casa.id);
    if (ship.homeId === casa.id) ship.homeId = null;
    guarda();
    return { ok: true, motivo: '', casa };
}


/** Algun mueble dentro de la caja de la casa (decoracion.js decide que es dentro). */
function muebleDentro(casa) {
    const Deco = require('./decoracion.js');
    const ancho = Deco.CASA.ancho / 2, fondo = Deco.CASA.fondo / 2;
    return (casa.objetos || []).some((o) => Math.abs(o.x) < ancho && Math.abs(o.z) < fondo);
}


/** Algun mueble pisa la huella de la casa hecha (con su vuelo). */
function muebleBajoLaCasa(casa) {
    const Deco = require('./decoracion.js');
    const caja = Deco.huellaDeLaCasa();
    return (casa.objetos || []).some((o) => {
        const e = Deco.deCatalogo(o.tipo);
        return e && Deco.seSolapan(Deco.huella(e, o.x, o.z, o.giro), caja, 0);
    });
}


/** Solo para los bancos de pruebas. */
function _reinicia() {
    _vacio();
}


module.exports = {
    PLATFORM_RADIUS,
    TALUD,
    ASIENTO,
    sueloCasas,
    giroValido,
    DECK_CLEARANCE,
    BASE_EMBED,
    MAX_RELIEF,
    MIN_SEPARATION,
    PRECIO,
    ESTILOS,
    ESTILO_DEFECTO,
    PRECIO_OBRAS,
    PRECIO_MUDANZA,
    muda,
    elimina,
    estiloValido,
    precioDe,
    estilosParaCliente,
    cambiaEstilo,
    carga,
    guarda,
    deLPlaneta,
    deLJugador,
    paraCliente,
    casaEnDireccion,
    validaParcela,
    aplicaCompra,
    reasienta,
    _reinicia,
};
