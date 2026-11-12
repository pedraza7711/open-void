// ============================================================
//  CIUDADES PLANETARIAS
//
//  A diferencia del relieve, una ciudad es una entidad DISCRETA, no
//  un campo continuo. Eso permite algo que el terreno no permitia:
//  que el servidor sea el unico que las genera y se las mande al
//  cliente ya calculadas.
//
//  No hay, por tanto, ninguna funcion que replicar en tres lenguajes
//  ni paridad numerica que vigilar. El cliente dibuja exactamente los
//  numeros que recibe, asi que la plataforma sobre la que se posa la
//  nave y la que se ve en pantalla son la misma por construccion.
//
//  EL SUELO NO SE APLANA
//
//  Aplanar el terreno bajo la ciudad obligaria a cambiar la funcion
//  compartida en los tres archivos y a pasarle la lista de ciudades
//  tambien al shader. En su lugar la ciudad se asienta sobre una
//  PLATAFORMA elevada: su cubierta queda por encima del punto mas
//  alto del terreno que ocupa, y su faldon baja por debajo del mas
//  bajo. El relieve no se toca.
// ============================================================

const Terrain = require('./planet_terrain');
const Economy = require('./economy');

// Ciudades por planeta (wipe del 15/10/2026: una sola; antes cuatro).
const CITY_COUNT = 1;

// Extension de la ciudad sobre la superficie, en unidades de mundo.
// A escala del planeta (radio 7000, relieve de 315) esto es una ciudad
// que se cruza volando, no un pueblo que se abarca de un vistazo: 1800
// de lado a lado, con calles por las que se puede entrar.
const CITY_RADIUS = 900.0;

// Puntos por lado de las rejillas con las que se mide el terreno bajo
// una ciudad. Van en funcion del RADIO y no fijos: con 11 puntos fijos,
// triplicar la ciudad triplicaba tambien la distancia entre muestras
// -de 60 a 180 unidades- y un promontorio entre dos muestras asomaria
// por la cubierta. Asi el paso se mantiene alrededor de 60.
// En los bancos con tienda en cualquier ciudad (NAVES_TEST_TIENDA=1) tambien
// se pinta en cualquiera: el sistema de inicio no tiene astillero.
function serviciosDe(role) {
    const s = role.services || [];
    return process.env.NAVES_TEST_TIENDA === '1' && !s.includes('pintar') ? s.concat('pintar') : s;
}

function gridSamples(radius, step) {
    return Math.max(5, Math.round((2.0 * radius) / step) + 1);
}

// Radio de la plataforma de aterrizaje, dentro de la ciudad.
const PAD_RADIUS = 110.0;

// Radio de la PLATAFORMA construida: la losa plana de hormigon con la
// pista en medio. Es lo unico que se allana; el resto de la ciudad se
// apoya en el terreno tal como esta.
//
// Antes la losa abarcaba la ciudad entera (900) y tenia que quedar por
// encima del punto mas alto en 900 unidades a la redonda: las cubiertas
// flotaban entre 49 y 123 unidades sobre el suelo del centro y la
// ciudad se leia como un disco pegado al planeta. Midiendo solo 170, la
// misma cuenta da entre 18 y 39.
const PLATFORM_RADIUS = 170.0;

// La cubierta queda esta distancia por encima del terreno mas alto que
// pisa, para que ningun promontorio asome a traves de ella.
//
// Con la losa de 900 hizo falta subirla a 25: se median nueve veces mas
// superficie, la rejilla siempre mide ENTRE picos y con 12 Puerto Delta
// se quedaba en -0,05, o sea una loma asomando por la pista. Con la losa
// reducida a 170 y paso de 8 unidades vuelve a bastar mucho menos.
// server/tests/ciudades_cubierta.js lo verifica con una rejilla propia.
const DECK_CLEARANCE = 14.0;

// El faldon de la plataforma baja esto por debajo del terreno mas bajo,
// de modo que se vea enterrado y no flotando.
const BASE_EMBED = 10.0;

// Separacion angular minima entre ciudades, en radianes. 0.5 rad sobre
// un radio de 7000 son 3500 unidades: lo bastante para que dos ciudades
// no se vean la una desde la otra.
const MIN_SEPARATION = 0.5;

// Candidatas a evaluar. Espiral de angulo aureo: reparte puntos sobre
// la esfera de forma casi uniforme sin agrupamiento en los polos.
const CANDIDATES = 700;
const GOLDEN_ANGLE = Math.PI * (3.0 - Math.sqrt(5.0));

// Fuera de esta latitud no se fundan ciudades: son los casquetes.
const MAX_LATITUDE = 0.62;

// Margen sobre el nivel del mar para considerar que un punto es tierra
// firme y no una playa que se inunda.
const LAND_MARGIN = 0.02;

// El nombre lo pone el PAPEL de la ciudad, no un adorno rotatorio. Antes
// eran Puerto / Colonia / Enclave / Factoria repartidos por orden, y no
// significaban nada: cuatro sitios idénticos con distinta etiqueta. Ahora
// "Refinería Alfa" te dice a qué vas antes de bajar.
const CITY_SUFFIX = ['Alfa', 'Beta', 'Gamma', 'Delta', 'Epsilon', 'Zeta'];

/**
 * Direcciones candidatas repartidas sobre la esfera.
 * La semilla desplaza el acimut, asi que dos planetas no colocan sus
 * ciudades en los mismos sitios.
 */
function candidateDirections(seed) {
    const out = [];
    for (let i = 0; i < CANDIDATES; i++) {
        const y = 1.0 - (2.0 * i + 1.0) / CANDIDATES;
        const r = Math.sqrt(Math.max(0.0, 1.0 - y * y));
        const th = GOLDEN_ANGLE * i + seed * 2.399;
        out.push([Math.cos(th) * r, y, Math.sin(th) * r]);
    }
    return out;
}

/** Base tangente ortonormal alrededor de una direccion. */
function tangentBasis(d) {
    const up = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    let t = [
        up[1] * d[2] - up[2] * d[1],
        up[2] * d[0] - up[0] * d[2],
        up[0] * d[1] - up[1] * d[0],
    ];
    const tl = Math.hypot(t[0], t[1], t[2]);
    t = [t[0] / tl, t[1] / tl, t[2] / tl];
    const b = [
        d[1] * t[2] - d[2] * t[1],
        d[2] * t[0] - d[0] * t[2],
        d[0] * t[1] - d[1] * t[0],
    ];
    return [t, b];
}

/**
 * Recorre una rejilla de puntos dentro de un radio sobre la superficie
 * y devuelve el radio de superficie minimo y maximo encontrados.
 */
function surfaceExtremes(dir, radius, planetRadius, seed, seaLevel, samples, margen) {
    // `margen`: cuanto por encima del mar cuenta todavia como agua, en unidades
    // de elevacion. Por omision el de las ciudades (LAND_MARGIN).
    const marAgua = seaLevel + (margen === undefined ? LAND_MARGIN : margen);
    const [t, b] = tangentBasis(dir);
    const half = radius / planetRadius;
    let lo = Infinity;
    let hi = -Infinity;
    let anyWater = false;
    let suma = 0.0, cuenta = 0;

    for (let j = 0; j < samples; j++) {
        for (let i = 0; i < samples; i++) {
            const u = -half + (2.0 * half * i) / (samples - 1);
            const v = -half + (2.0 * half * j) / (samples - 1);
            // Fuera del circulo inscrito no se mira: la ciudad es redonda.
            if (u * u + v * v > half * half) continue;

            let p = [
                dir[0] + t[0] * u + b[0] * v,
                dir[1] + t[1] * u + b[1] * v,
                dir[2] + t[2] * u + b[2] * v,
            ];
            const pl = Math.hypot(p[0], p[1], p[2]);
            p = [p[0] / pl, p[1] / pl, p[2] / pl];

            if (Terrain.planetElevation(p[0], p[1], p[2], seed, planetRadius) <= marAgua) {
                anyWater = true;
            }
            const r = Terrain.planetSurfaceRadius(p[0], p[1], p[2], planetRadius, seed, seaLevel);
            if (r < lo) lo = r;
            if (r > hi) hi = r;
            suma += r;
            cuenta++;
        }
    }
    // `media`: la cota media del suelo medido (la usan las viviendas para allanar).
    return { lo, hi, anyWater, media: cuenta > 0 ? suma / cuenta : lo };
}

/**
 * Genera las ciudades de un planeta.
 *
 * @param {object} planet entidad con radius, terrainSeed, seaLevel, name
 * @returns {Array} lista de ciudades listas para enviar al cliente
 */
/**
 * Estilo de arquitectura de una ciudad (familias de client/assets/ciudad): sale del planeta y del
 * oficio. Los puertos de un mundo templado son de marmol ('marmol'), los astilleros de cristal y neon
 * ('cristal'), las avanzadas de adobe ('adobe'); en un mundo volcanico las refinerias son fortalezas
 * de basalto ('basalto') y el puerto es de chapa y obra industrial.
 * (10/11/2026: antes se llamaban como sitios de una franquicia; renombrados para publicar el codigo.)
 */
const ESTILOS_CIUDAD = {
    terrestrial: { puerto: 'marmol', astillero: 'cristal', refineria: 'generica', avanzada: 'adobe' },
    volcanic: { puerto: 'generica', astillero: 'cristal', refineria: 'basalto', avanzada: 'adobe' },
};
function estiloDeCiudad(planetType, roleId) {
    const t = ESTILOS_CIUDAD[planetType] || ESTILOS_CIUDAD.terrestrial;
    return t[roleId] || 'generica';
}


function generateCities(planet) {
    const planetRadius = planet.radius || 7000.0;
    const seed = planet.terrainSeed || 0.0;
    const seaLevel = planet.seaLevel || 0.0;

    // --- Puntuar candidatas ---
    // Wipe del 15/10/2026: con una sola ciudad por planeta, que este de DIA (el
    // sol del juego es fijo, HACIA_SOL). Si en el lado de dia no cabe, la de
    // siempre en cualquier sitio.
    let scored = puntuaSitios(planetRadius, seed, seaLevel, SOL_MIN);
    if (!scored.length) scored = puntuaSitios(planetRadius, seed, seaLevel, -2);
    return eligeYMide(planet, scored);
}

// Hacia el sol del juego: la +Z de la StarLight de client/scenes/Main.tscn.
const HACIA_SOL = [-0.302, 0.822, -0.483];
// Seno de la altura minima del sol sobre el horizonte de la ciudad (~20 grados).
const SOL_MIN = 0.35;

function puntuaSitios(planetRadius, seed, seaLevel, solMin) {
    const scored = [];
    for (const d of candidateDirections(seed)) {
        if (Math.abs(d[1]) > MAX_LATITUDE) continue;
        if (d[0] * HACIA_SOL[0] + d[1] * HACIA_SOL[1] + d[2] * HACIA_SOL[2] < solMin) continue;

        // Descarte barato antes de la rejilla: el centro debe ser tierra.
        const hc = Terrain.planetElevation(d[0], d[1], d[2], seed, planetRadius);
        if (hc <= seaLevel + LAND_MARGIN) continue;

        // Una rejilla gruesa basta para puntuar; la fina solo se calcula
        // para las elegidas.
        const ext = surfaceExtremes(d, CITY_RADIUS, planetRadius, seed, seaLevel,
            gridSamples(CITY_RADIUS, 300.0));
        if (ext.anyWater) continue;

        // Cuanto mas llano, mejor: es lo que decide el grosor de la
        // plataforma y por tanto si la ciudad parece asentada o encaramada.
        //
        // Manda el relieve de la PLATAFORMA, no el de la ciudad entera: la
        // cubierta se apoya en el punto mas alto de la plataforma, asi que su
        // desnivel es exactamente lo que la losa "vuela" sobre el suelo del
        // centro. Con el relieve v2 (lomas onduladas en todas direcciones,
        // ver planet_terrain.js) una ciudad llana en conjunto podia caer con
        // la pista en plena ladera: 70 de vuelo. El de la ciudad entera queda
        // como desempate, para no plantarla entre barrancos.
        const plat = surfaceExtremes(d, PLATFORM_RADIUS, planetRadius, seed, seaLevel,
            gridSamples(PLATFORM_RADIUS, 34.0));
        if (plat.anyWater) continue;
        scored.push({ dir: d, relief: (plat.hi - plat.lo) + 0.25 * (ext.hi - ext.lo) });
    }
    scored.sort((a, b) => a.relief - b.relief);
    return scored;
}

function eligeYMide(planet, scored) {
    const planetRadius = planet.radius || 7000.0;
    const seed = planet.terrainSeed || 0.0;
    const seaLevel = planet.seaLevel || 0.0;

    // --- Elegir con separacion minima ---
    const chosen = [];
    for (const cand of scored) {
        if (chosen.length >= CITY_COUNT) break;
        let tooClose = false;
        for (const c of chosen) {
            const dot = cand.dir[0] * c.dir[0] + cand.dir[1] * c.dir[1] + cand.dir[2] * c.dir[2];
            if (Math.acos(Math.max(-1, Math.min(1, dot))) < MIN_SEPARATION) {
                tooClose = true;
                break;
            }
        }
        if (!tooClose) chosen.push(cand);
    }

    // --- Medir cada una con precision y construir el registro ---
    const cities = [];
    for (let i = 0; i < chosen.length; i++) {
        const d = chosen[i].dir;

        // La cubierta la manda el terreno mas alto DE LA PLATAFORMA, no
        // el de toda la ciudad. El comentario decia ya esto, pero la
        // cuenta tomaba el maximo de las dos: una loma en el borde de la
        // ciudad levantaba la pista entera, y con 900 de radio siempre
        // hay una loma en el borde.
        const plat = surfaceExtremes(d, PLATFORM_RADIUS, planetRadius, seed, seaLevel,
            gridSamples(PLATFORM_RADIUS, 8.0));

        const deckRadius = plat.hi + DECK_CLEARANCE;
        const baseRadius = plat.lo - BASE_EMBED;

        // La ciudad del planeta principal de cada sistema es un PUERTO (vende de todo,
        // con recargo): con una ciudad por planeta, asi todo sistema tiene servicio
        // completo. Las de las lunas tienen el papel que les toque (refineria,
        // astillero, avanzada...) y son la especialidad que justifica el viaje.
        const roleId = planet.luna ? Economy.roleForCity(seed, i) : 'puerto';
        const role = Economy.roleDef(roleId);
        const suffix = CITY_SUFFIX[i % CITY_SUFFIX.length];

        cities.push({
            id: `${planet.id}_city_${i}`,
            name: `${role.label} ${suffix}`,
            // Que hace esta ciudad. De aqui salen los precios que paga y
            // los servicios que ofrece (server/economy.js).
            role: roleId,
            estilo: estiloDeCiudad(planet.planetType, roleId),
            roleLabel: role.label,
            roleBlurb: role.blurb,
            prices: Economy.priceTable(roleId),
            services: serviciosDe(role),
            // Direccion unitaria desde el centro del planeta.
            nx: Number(d[0].toFixed(6)),
            ny: Number(d[1].toFixed(6)),
            nz: Number(d[2].toFixed(6)),
            cityRadius: CITY_RADIUS,
            padRadius: PAD_RADIUS,
            // Radio de la losa construida. Fuera de ella los edificios
            // se apoyan directamente en el relieve.
            platformRadius: PLATFORM_RADIUS,
            // Distancia desde el centro del planeta hasta la cubierta.
            // Es el "suelo" sobre el que se posa la nave dentro del
            // radio de plataforma.
            deckRadius: Number(deckRadius.toFixed(3)),
            // Hasta donde baja el faldon.
            baseRadius: Number(baseRadius.toFixed(3)),
            // Semilla propia: da variedad al trazado sin que el cliente
            // tenga que inventarse nada.
            seed: Number((seed * 7.13 + i * 31.7).toFixed(3)),
        });
    }

    return cities;
}

// --- Refinerias flotantes de los gigantes gaseosos ---
//
// Un gaseoso no tiene suelo donde levantar una ciudad, pero si nubes de las
// que sacar gas. Sus "ciudades" son plataformas que flotan ALTURA_GASERA
// metros sobre la capa de nubes, con el hangar dentro del casco y los
// sifones colgando hacia abajo. Para el servidor son una ciudad mas -la
// cubierta es el suelo dentro de su plataforma, se aterriza con la torre,
// se vende y se reposta-; lo que cambia es el dibujo (PlanetCity.gd,
// `flotante`) y el papel (economy.js, 'gasera').
const ALTURA_GASERA = 240;
// El casco de la plataforma: lo que baja la quilla bajo la cubierta. Cabe
// el hangar (enterrado 34 bajo la cubierta en HangarCiudad) con holgura.
const QUILLA_GASERA = 90;
// El "casco urbano": hasta donde la torre la considera suya.
const RADIO_GASERA = 600;
const NOMBRES_GASERA = ['Columna', 'Fumarola', 'Remanso', 'Vigía', 'Penacho'];

/**
 * Las refinerias flotantes de un gaseoso. Deterministas a partir de la
 * semilla, como las ciudades: un reinicio no las mueve.
 * @param {object} planet entidad con id, radius, terrainSeed
 */
function generateGaseras(planet) {
    const R = planet.radius || 14000.0;
    const seed = planet.terrainSeed || 0.0;
    const nubes = R + Terrain.MIN_HEIGHT + Terrain.GAS_CAPA * Terrain.amplitud(R);
    const deckRadius = nubes + ALTURA_GASERA;
    // Una refineria por gigante (wipe del 15/10/2026: una ciudad por planeta).
    const cuantas = 1;
    const cands = candidateDirections(seed);
    // Se empieza a recorrer la espiral en un punto que sale de la semilla:
    // si no, todos los gaseosos tendrian la primera en el mismo sitio.
    const inicio = Math.floor(Math.abs(Math.sin(seed * 78.233) * 43758.5453)) % cands.length;
    const elegidas = [];
    for (let k = 0; k < cands.length && elegidas.length < cuantas; k++) {
        const d = cands[(inicio + k * 7) % cands.length];
        // Lejos de los polos: alli las bandas se aprietan y el sol pega bajo.
        if (Math.abs(d[1]) > 0.45) continue;
        let lejos = true;
        for (const e of elegidas) {
            const dot = d[0] * e[0] + d[1] * e[1] + d[2] * e[2];
            if (Math.acos(Math.max(-1, Math.min(1, dot))) < 1.2) { lejos = false; break; }
        }
        if (lejos) elegidas.push(d);
    }
    const role = Economy.roleDef('gasera');
    return elegidas.map((d, i) => ({
        id: `${planet.id}_city_${i}`,
        name: `${role.label} ${NOMBRES_GASERA[i % NOMBRES_GASERA.length]}`,
        role: 'gasera',
        estilo: 'gasera',
        // La dibuja PlanetCity._add_gasera, no la trama de calles.
        flotante: true,
        roleLabel: role.label,
        roleBlurb: role.blurb,
        prices: Economy.priceTable('gasera'),
        services: serviciosDe(role),
        nx: Number(d[0].toFixed(6)),
        ny: Number(d[1].toFixed(6)),
        nz: Number(d[2].toFixed(6)),
        cityRadius: RADIO_GASERA,
        padRadius: PAD_RADIUS,
        platformRadius: PLATFORM_RADIUS,
        deckRadius: Number(deckRadius.toFixed(3)),
        baseRadius: Number((deckRadius - QUILLA_GASERA).toFixed(3)),
        // Donde empiezan las nubes, para que el cliente cuelgue los sifones
        // hasta ellas sin rehacer la cuenta.
        nubesRadius: Number(nubes.toFixed(3)),
        seed: Number((seed * 7.13 + i * 31.7).toFixed(3)),
    }));
}

/**
 * Ciudad cuya PLATAFORMA contiene la direccion dada, o null.
 * Es lo que sustituye al terreno como suelo posable.
 */
function cityAtDirection(cities, nx, ny, nz, planetRadius) {
    if (!cities || cities.length === 0) return null;
    for (const c of cities) {
        const dot = nx * c.nx + ny * c.ny + nz * c.nz;
        // Comparar cosenos sobre el radio entero de la plataforma construida
        const radius = c.platformRadius || c.padRadius || 360.0;
        const cosPlat = Math.cos(radius / planetRadius);
        if (dot >= cosPlat) return c;
    }
    return null;
}

/**
 * Ciudad cuyo casco urbano contiene la direccion dada, o null.
 * Sirve para nombrar donde esta la nave, no para el suelo.
 */
function townAtDirection(cities, nx, ny, nz, planetRadius) {
    if (!cities || cities.length === 0) return null;
    for (const c of cities) {
        const dot = nx * c.nx + ny * c.ny + nz * c.nz;
        const cosTown = Math.cos(c.cityRadius / planetRadius);
        if (dot >= cosTown) return c;
    }
    return null;
}

/**
 * Genera Yacimientos de Mineral de Alta Riqueza en la superficie.
 */
function generateDeposits(planet) {
    const seed = planet.terrainSeed || 0.0;
    const dirs = candidateDirections(seed + 42.0);
    const deposits = [];

    const DEPOSIT_TYPES = [
        { name: "Veta Rica de Piroxeno Alfa", biome: "Volcánico (Lava/Piroxeno)", ore: "Piroxeno", richness: 2.2 },
        { name: "Yacimiento Puro de Agua Pesada", biome: "Glacial (Polos/Agua)", ore: "Agua Pesada", richness: 2.0 },
        { name: "Grieta Profunda de Corindón", biome: "Desértico (Cráteres/Corindón)", ore: "Corindón", richness: 1.8 },
        { name: "Veta Madre de Feldespato", biome: "Montañoso (Basalto/Feldespato)", ore: "Feldespato", richness: 2.5 }
    ];

    for (let i = 0; i < DEPOSIT_TYPES.length; i++) {
        const d = dirs[(i * 17 + 5) % dirs.length];
        const type = DEPOSIT_TYPES[i];
        deposits.push({
            id: `${planet.id}_dep_${i}`,
            name: type.name,
            biome: type.biome,
            oreType: type.ore,
            richness: type.richness,
            nx: Number(d[0].toFixed(6)),
            ny: Number(d[1].toFixed(6)),
            nz: Number(d[2].toFixed(6)),
            radius: 350.0
        });
    }

    return deposits;
}

// Las ruinas (19/10/2026). Antes salian de indices fijos de la espiral y en
// TODOS los planetas caian a latitud 0,84-0,97: casquetes o mar, donde no se
// podia esconder nada (salvamento.js las descartaba). Ahora se buscan en
// tierra firme, fuera de los polos, a una distancia de la ciudad que se
// recorre en speeder, y apartadas de la ciudad, los pueblos y los yacimientos.
const RUINA_RADIO = 250.0;
const RUINA_MAX_LATITUD = 0.75;
const RUINA_DIST = [12000.0, 50000.0];  // arco desde la ciudad, en metros
const RUINA_LEJOS_CIUDAD = 3000.0;       // desde el borde del casco urbano
const RUINA_LEJOS_PUEBLO = 1500.0;       // desde el borde de la plataforma
const RUINA_LEJOS_SITIO = 700.0;         // yacimientos de semilla
const RUINA_ENTRE = 8000.0;              // entre dos ruinas
const RUINA_INTENTOS = 600;

/** Azar determinista (mulberry32) a partir de un numero cualquiera. */
function _azarDe(n) {
    let a = (Math.floor(Math.abs(n) * 1000003) ^ 0x9e3779b9) >>> 0;
    return () => {
        a = (a + 0x6d2b79f5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

/** La direccion a `arco` metros de `d` con rumbo `g` (radianes). */
function _desplaza(d, arco, g, R) {
    const [t, b] = tangentBasis(d);
    const a = arco / R, c = Math.cos(a), s = Math.sin(a);
    const cg = Math.cos(g), sg = Math.sin(g);
    const v = [0, 1, 2].map((k) => d[k] * c + (t[k] * cg + b[k] * sg) * s);
    const l = Math.hypot(v[0], v[1], v[2]);
    return [v[0] / l, v[1] / l, v[2] / l];
}

/**
 * Genera Puntos de Interés / Estructuras / Restos en la superficie.
 *
 * `puestos` (opcional): los pueblos ya generados, para no pisarlos. Sin ellos
 * se calculan aqui (puestos.js NO esquiva las ruinas: son ellas las que
 * esquivan a los pueblos, asi que los pueblos no se mueven al cambiarlas).
 */
function generatePOIs(planet, puestos) {
    const seed = planet.terrainSeed || 0.0;
    const R = planet.radius || 7000.0;
    const mar = planet.seaLevel || 0.0;
    const dirs = candidateDirections(seed + 99.0);
    const pois = [];

    const POI_TYPES = [
        { name: "⚙️ Silo de Extracción Abandonado", type: "outpost" },
        { name: "🛸 Restos del Carguero Titan II", type: "wreck" },
        { name: "📡 Estación Meteorológica Caída", type: "station_ruin" }
    ];

    const ciudades = (planet.cities && planet.cities.length) ? planet.cities : generateCities(planet);
    const yacimientos = generateDeposits(planet);
    if (!puestos) {
        const Puestos = require('./puestos');
        puestos = Puestos.generaPuestos(planet, ciudades, yacimientos);
    }
    const Mar = require('./mar.js');
    const conCiudades = Object.assign({}, planet, { cities: ciudades });
    const evitar = [];
    for (const c of ciudades) evitar.push({ d: [c.nx, c.ny, c.nz], m: (c.cityRadius || CITY_RADIUS) + RUINA_LEJOS_CIUDAD });
    for (const y of yacimientos) evitar.push({ d: [y.nx, y.ny, y.nz], m: (y.radius || 350) + RUINA_LEJOS_SITIO });
    for (const p of puestos || []) evitar.push({ d: [p.nx, p.ny, p.nz], m: (p.plataformaRadio || 80) + RUINA_LEJOS_PUEBLO });
    const angulo = (a, b) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));
    const vale = (d) => {
        if (Math.abs(d[1]) > RUINA_MAX_LATITUD) return false;
        if (Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + LAND_MARGIN) return false;
        if (Mar.esMar(conCiudades, d)) return false;
        if (evitar.some((e) => angulo(d, e.d) * R < e.m + RUINA_RADIO)) return false;
        return !surfaceExtremes(d, RUINA_RADIO, R, seed, mar, 7).anyWater;
    };

    // Alrededor de la ciudad, a la distancia de un paseo en speeder (en una luna
    // pequeña, como mucho a 0,45 de media vuelta). Si no sale nada, se abre el
    // anillo hasta media vuelta; y si ni asi, la direccion de siempre.
    const centro = ciudades.length ? [ciudades[0].nx, ciudades[0].ny, ciudades[0].nz] : [1, 0, 0];
    const media = Math.PI * R;
    const azar = _azarDe(seed + 99.0);
    const anillos = [[Math.min(RUINA_DIST[0], media * 0.15), Math.min(RUINA_DIST[1], media * 0.45)], [media * 0.1, media * 0.95]];

    for (let i = 0; i < POI_TYPES.length; i++) {
        let d = null;
        for (const [a0, a1] of anillos) {
            for (let k = 0; k < RUINA_INTENTOS && !d; k++) {
                // Uniforme en area dentro del anillo.
                const arco = Math.sqrt(a0 * a0 + (a1 * a1 - a0 * a0) * azar());
                const c = _desplaza(centro, arco, azar() * Math.PI * 2, R);
                if (vale(c)) d = c;
            }
            if (d) break;
        }
        if (!d) d = dirs[(i * 23 + 9) % dirs.length];
        evitar.push({ d, m: RUINA_ENTRE - RUINA_RADIO });
        const pType = POI_TYPES[i];
        pois.push({
            id: `${planet.id}_poi_${i}`,
            name: pType.name,
            type: pType.type,
            nx: Number(d[0].toFixed(6)),
            ny: Number(d[1].toFixed(6)),
            nz: Number(d[2].toFixed(6)),
            radius: 250.0
        });
    }

    return pois;
}

/**
 * Devuelve el yacimiento rico si la nave se encuentra sobre su zona activa.
 */
function depositAtDirection(deposits, nx, ny, nz, planetRadius) {
    if (!deposits || deposits.length === 0) return null;
    for (const dep of deposits) {
        const dot = nx * dep.nx + ny * dep.ny + nz * dep.nz;
        const cosDep = Math.cos(dep.radius / planetRadius);
        if (dot >= cosDep) return dep;
    }
    return null;
}

module.exports = {
    CITY_COUNT,
    CITY_RADIUS,
    PAD_RADIUS,
    PLATFORM_RADIUS,
    LAND_MARGIN,
    generateCities,
    generateGaseras,
    ALTURA_GASERA,
    generateDeposits,
    generatePOIs,
    cityAtDirection,
    townAtDirection,
    depositAtDirection,
    // Medir el relieve de un trozo de superficie es lo que decide si un
    // sitio vale para construir Y, con la misma cuenta, a que cota queda
    // su cubierta. Lo usan las ciudades y las viviendas: una segunda
    // copia de esta funcion seria una segunda opinion sobre donde esta
    // el suelo, que es exactamente lo que no puede haber.
    surfaceExtremes,
    gridSamples,
    // Los puestos de carga (puestos.js) reparten sus sitios con la misma
    // espiral y miden con la misma base tangente.
    candidateDirections,
    tangentBasis,
};
