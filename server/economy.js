// ============================================================
//  ECONOMIA: PRECIOS, PAPELES DE CIUDAD Y SERVICIOS
//
//  Hasta ahora la mineria no llevaba a ninguna parte: se llenaba la
//  bodega y ahi se quedaba el mineral para siempre. Y las ciudades eran
//  todas el mismo sitio con distinto nombre, asi que el mapa era un menu
//  de destinos intercambiables, no un mapa.
//
//  Esto arregla las dos cosas con una sola idea: cada ciudad tiene un
//  PAPEL, y el papel decide que mineral paga bien y que servicios ofrece.
//  Entonces "donde vendo" pasa a ser una decision, y volar a un sitio
//  concreto tiene un motivo.
//
//  Todo lo de aqui son funciones puras sobre datos: se puede probar con
//  node sin levantar el juego (ver tests/economia.js).
// ============================================================


const Modulos = require('./modulos.js');
const Ajustes = require('./ajustes');
const Naves = require('./naves.js');
const Combustible = require('./combustible.js');
const Lotes = require('./lotes.js');
const Sistemas = require('./sistemas_nave');


// --- Minerales ---
//
// El precio base sigue a la rareza REAL en el mundo, no a un numero
// inventado: Feldespato esta en la mitad de los asteroides y en el bioma
// montanoso; Piroxeno sale de un solo asteroide raro y del bioma
// volcanico; Agua Pesada solo del bioma glacial, que ademas obliga a
// aterrizar en el sitio mas incomodo del planeta.
//
// Los tres del mar (yacimientos.js, POR_PROFUNDIDAD) solo salen de
// yacimientos marinos -no hay bioma que los de-, y cuanto mas hondo, mas
// valen: la fosa esta lejos de la costa. Van antes del Piroxeno para que
// el ultimo siga siendo el mas caro (tests/progresion.js cuenta con ello).
const ORE_BASE_PRICE = {
    'Feldespato': 8,
    'Corindón': 14,
    'Salmuera': 12,
    'Agua Pesada': 22,
    'Cristal Abisal': 24,
    'Clatrato de Gas': 30,
    // La pesca (peces.js, cardumenes.js): perecedera y de bodega, se vende
    // como el mineral, pero no se refina (REFINABLES, abajo).
    'Sardina Estelar': 6,
    'Atún de Plata': 16,
    'Bacalao Polar': 20,
    'Calamar Abisal': 28,
    // Los gaseosos (gas.js): se sorben de las nubes con el sifon. El
    // Hidrogeno sale arriba y vale poco; el Helio-3, por debajo de la
    // profundidad que aguanta una nave de serie, y ademas alarga el salto
    // galactico (juego/salto.js). Antes del Piroxeno, que sigue siendo el
    // ultimo (tests/progresion.js).
    'Hidrógeno': 9,
    'Helio-3': 32,
    'Piroxeno': 35,
};

const ORE_TYPES = Object.keys(ORE_BASE_PRICE);

// Lo que sale de la ROCA: asteroides y vetas de los eventos. Los del mar y
// la pesca no: un "cinturon de Salmuera" o una "veta de Atun" no existen, y
// los eventos y el director sortean el recurso de aqui por eso.
const ROCA = ['Feldespato', 'Corindón', 'Agua Pesada', 'Piroxeno'];

// Lo que se pesca. Va en la bodega y se vende como el mineral, pero no se
// refina: no hay caja de "Atun prensado".
const PESCADO = ['Sardina Estelar', 'Atún de Plata', 'Bacalao Polar', 'Calamar Abisal'];

// Lo que se sorbe de un gigante gaseoso. Tampoco se refina a bordo: un gas
// no se prensa en una caja.
const GASES = ['Hidrógeno', 'Helio-3'];

// Lo que la refineria de a bordo sabe convertir en cajas.
const REFINABLES = ORE_TYPES.filter((o) => !PESCADO.includes(o) && !GASES.includes(o));


// --- Cuanto ABULTA una unidad de mineral ---
//
// Este numero es el que decide el ritmo de la partida entera, asi que
// conviene saber por que vale 25.
//
// La bodega mide 500 m3. Con mineral a 1 m3 la unidad, una bodega llena
// de Agua Pesada valia 18.500 creditos y se llenaba en 62 SEGUNDOS de
// minado: la progresion completa -las tres ampliaciones, 15.000- se
// compraba con un solo viaje, y minar no era una tarea sino un tramite.
//
// A 25 m3 la unidad, en la bodega caben 20 unidades. Una bodega llena
// del mineral mejor pagado ronda los 740 creditos, y las tres
// ampliaciones -2.500, 5.000 y 7.500- salen a una, dos y tres horas de
// juego, que es el ritmo que pidio el piloto. Y como los costes ya
// estaban en proporcion 1:2:3, basta con acertar el primero.
//
// Se toca AQUI y no bajando los precios porque los precios llevan
// diseño: cada mineral tiene una ciudad que lo paga mejor, y dividirlos
// por treinta dejaria toda la tabla en unos y doses.
const ORE_VOLUME = 25;


/** Metros cubicos que ocupa esa cantidad de unidades. */
function volumeOf(cargoHold) {
    let total = 0;
    for (const v of Object.values(cargoHold || {})) total += (v || 0);
    return total * Ajustes.valor('mineral_volumen');
}


/** Cuantas unidades caben todavia en una bodega. */
function unitsThatFit(cargoHold, capacity) {
    const libre = (capacity || 0) - volumeOf(cargoHold);
    return Math.max(0, Math.floor(libre / Ajustes.valor('mineral_volumen')));
}


// --- Papeles de ciudad ---
//
// Cuatro, uno por ciudad del planeta. Cada mineral tiene UN destino
// claramente mejor que los demas: eso es lo que convierte el mapa en un
// mapa. El puerto es la red de seguridad, paga algo mas que la base para
// todo, asi que nunca te quedas con la bodega invendible.
//
// demand: multiplicador sobre el precio base, por mineral.
// default_demand: lo que se aplica a un mineral que no figure.
//
// `modulos` es lo que vende cada una, y es lo que convierte una ciudad en
// un SITIO AL QUE IR en vez de un sitio donde vender. Ninguna las tiene
// todas salvo el puerto, y el puerto cobra de mas: es la misma regla que
// ya seguia con el mineral -nunca es la mejor opcion, pero siempre es una
// opcion-, y asi no hace falta inventarle un caracter nuevo.
//
// El reparto sigue al papel, no al equilibrio: un astillero construye
// cascos, asi que vende bodega y motor; una refineria trata mineral, asi
// que vende el laser; una avanzada vive rodeada de piratas y vende con
// que aguantarlos.
const CITY_ROLES = {
    refineria: {
        id: 'refineria',
        label: 'Refinería',
        // Tratamiento de mineral industrial a granel.
        blurb: 'Funde mineral común a granel. Repara barato y mejora láseres.',
        // La salmuera es materia prima de refineria: de ella sale el litio.
        demand: { 'Feldespato': 1.7, 'Corindón': 1.7, 'Agua Pesada': 0.55,
            'Salmuera': 1.7, 'Clatrato de Gas': 0.55,
            // Y comedores de turno: el bacalao, para las cuadrillas.
            'Bacalao Polar': 1.7, 'Sardina Estelar': 0.55, 'Calamar Abisal': 0.55,
            // El hidrogeno es su materia prima de proceso; el helio no lo quieren.
            'Hidrógeno': 1.7, 'Helio-3': 0.55 },
        default_demand: 1.0,
        repair_factor: 0.7,
        services: ['reparar', 'repostar'],
        // Solo el laser. Le puse tambien la bodega y el banco de economia
        // salto: "solo el astillero amplia bodegas" era una decision de
        // diseño ya tomada, y repartirla entre dos ciudades devuelve el
        // mapa a un menu de destinos intercambiables, que es justo lo que
        // los papeles existen para evitar.
        modulos: ['laser'],
        modulo_factor: 1.0,
    },
    astillero: {
        id: 'astillero',
        label: 'Astillero',
        blurb: 'Construye cascos. Compra mineral raro, amplía bodegas y monta motores.',
        // El cristal abisal va a las toberas y a los blindajes.
        demand: { 'Piroxeno': 1.7, 'Feldespato': 0.55,
            'Cristal Abisal': 1.7, 'Salmuera': 0.55,
            'Atún de Plata': 1.7, 'Bacalao Polar': 0.55,
            // El Helio-3 alimenta los motores de salto que montan: es SU
            // mineral raro de los gaseosos. El hidrogeno, a granel, no.
            'Helio-3': 1.7, 'Hidrógeno': 0.55 },
        default_demand: 1.0,
        repair_factor: 0.85,
        // 'pintar': las libreas de la nave (pinturas.js, PinturaPanel.gd).
        services: ['reparar', 'repostar', 'ampliar_bodega', 'pintar'],
        // Las obras que recablean la nave (sistemas_nave/) solo en el astillero.
        modulos: ['bodega', 'motor', 'blindaje', 'frio', 'contencion', 'deposito', 'colector',
            'anillo_datos', 'radiador_dorsal', 'alimentacion_doble'],
        modulo_factor: 1.0,
        // El astillero construye cascos, asi que es el unico sitio donde
        // se podria cambiar de CLASE de nave (ver naves.js). Hoy no vende
        // ninguna: todos vuelan la Freelancer y la mejoran con modulos.
        naves: [],
    },
    puerto: {
        id: 'puerto',
        label: 'Puerto',
        blurb: 'Compra de todo a precio razonable y vende de todo con recargo. Nunca es la mejor opción.',
        demand: {},
        default_demand: 1.15,
        repair_factor: 1.0,
        services: ['reparar', 'repostar'],
        modulos: ['laser', 'bodega', 'motor', 'blindaje', 'escudo', 'frio', 'contencion', 'deposito', 'colector', 'red'],
        // El precio de la comodidad. Un cuarto mas por no tener que
        // buscar la ciudad que lo monta.
        modulo_factor: 1.25,
    },
    avanzada: {
        id: 'avanzada',
        label: 'Avanzada',
        blurb: 'Aislada y sedienta. Paga el Agua Pesada y el Clatrato como nadie y blinda naves.',
        // Y el clatrato es combustible a mano lejos de todo.
        demand: { 'Agua Pesada': 1.7, 'Corindón': 0.55,
            'Clatrato de Gas': 1.7, 'Cristal Abisal': 0.55,
            // Lejos de todo, lo fresco se paga: sardina y calamar.
            'Sardina Estelar': 1.7, 'Calamar Abisal': 1.7, 'Atún de Plata': 0.55 },
        default_demand: 0.9,
        // Reparar lejos de todo sale caro: no tienen taller, tienen apaños.
        repair_factor: 1.4,
        services: ['reparar', 'repostar'],
        // Y deposito: lejos de todo, lo que falta es autonomia.
        modulos: ['blindaje', 'escudo', 'deposito', 'red'],
        // Lo que se monta lejos de todo tambien sale caro, por el mismo
        // motivo por el que reparar ahi sale caro.
        modulo_factor: 1.15,
    },
    // LA REFINERIA FLOTANTE de los gigantes gaseosos (planet_cities.js,
    // generateGaseras). NO entra en ROLE_ORDER: ese reparto es el de las
    // ciudades de un planeta rocoso, y meterla moveria todos los papeles
    // de todas las ciudades. Solo existe sobre las nubes.
    //
    // Compra el gas en el sitio, mas barato que quien lo paga mejor: venderle
    // aqui es la comodidad de no volar a otro sistema. Lo suyo es el
    // combustible barato -lo destila del gas que le traen- y lo que hace
    // falta para bajar a las nubes: el sifon y el casco de presion.
    gasera: {
        id: 'gasera',
        label: 'Refinería de gas',
        blurb: 'Plataforma flotante sobre las nubes. Combustible barato, sifones y cascos de presión. Compra el gas en el sitio, sin ganas.',
        demand: { 'Hidrógeno': 1.25, 'Helio-3': 1.2 },
        // De todo lo demas, poco: aqui nadie vive de la roca.
        default_demand: 0.7,
        // Reparar sobre un abismo sale caro: los repuestos suben en lanzadera.
        repair_factor: 1.5,
        // Y el combustible, barato: es lo que fabrican.
        fuel_factor: 0.35,
        services: ['reparar', 'repostar'],
        modulos: ['sifon', 'casco_presion', 'deposito'],
        modulo_factor: 1.0,
    },
};

// Orden fijo de reparto. Cada planeta lo rota con su semilla, asi que
// dos planetas no ponen la refineria en el mismo sitio, pero un planeta
// dado siempre coloca las mismas: no hay RNG y la partida es reproducible.
const ROLE_ORDER = ['refineria', 'astillero', 'puerto', 'avanzada'];


/**
 * Papel que le toca a la ciudad `index` de un planeta con esta semilla.
 * Determinista a proposito: el servidor lo recalcula en cada arranque y
 * tiene que dar lo mismo, o el jugador vuelve a "su" refineria y se
 * encuentra un astillero.
 */
function roleForCity(seed, index) {
    // El giro se saca de un hash, no de floor(seed*3): con eso las dos
    // semillas reales del juego -3.7 y 11.9- caian las dos en el giro 3
    // y los dos planetas repartian los papeles EXACTAMENTE igual, que es
    // justo lo que este reparto existe para evitar.
    //
    // Aqui si vale un hash: esto lo calcula solo el servidor, no hay
    // paridad con GLSL que mantener.
    const giro = Math.floor(Math.abs(Math.sin(seed * 12.9898) * 43758.5453))
        % ROLE_ORDER.length;
    return ROLE_ORDER[(index + giro) % ROLE_ORDER.length];
}


/** Definicion del papel, o la del puerto si el id no existe. */
function roleDef(roleId) {
    return CITY_ROLES[roleId] || CITY_ROLES.puerto;
}


/**
 * Precio por unidad que paga esta ciudad por ese mineral.
 * Se redondea a entero: un precio con decimales no se puede leer de un
 * vistazo y aqui el numero es informacion de juego, no contabilidad.
 */
function priceFor(roleId, ore) {
    const base = ORE_BASE_PRICE[ore];
    if (base === undefined) return 0;
    const def = roleDef(roleId);
    const mult = def.demand[ore] !== undefined ? def.demand[ore] : def.default_demand;
    return Math.round(base * mult);
}


/** Tabla completa de precios de una ciudad, para enseñarsela al jugador. */
function priceTable(roleId) {
    const out = {};
    for (const ore of ORE_TYPES) out[ore] = priceFor(roleId, ore);
    return out;
}


/**
 * Cuanto pagarian por la bodega entera, y el desglose.
 * No muta nada: quien vende decide despues.
 *
 * `precios` es opcional: la tabla que de verdad rige ahora en esa
 * ciudad, con los eventos del mundo ya aplicados.
 */
function valueOfCargo(roleId, cargoHold, precios, lotes) {
    let total = 0;
    const desglose = [];
    for (const ore of ORE_TYPES) {
        const cantidad = Math.floor(cargoHold[ore] || 0);
        if (cantidad <= 0) continue;
        // Si llega una tabla de precios se usa ESA, no la del papel de
        // la ciudad. Es como entran los eventos del mundo sin que este
        // modulo tenga que saber nada de ellos, y sobre todo es lo que
        // garantiza que se pague lo mismo que se enseña: el servidor
        // calcula la tabla una vez y la usa para las dos cosas.
        const precio = (precios && precios[ore] !== undefined)
            ? precios[ore] : priceFor(roleId, ore);
        // LA PUREZA (lotes.js): la ciudad compra por clase, pero paga de
        // 0,7 a 1,3 veces segun la pureza media de lo que se le vende.
        // Sin lotes (o todo del lote comun, pureza 300) el factor es 0,88.
        let factor = 1;
        if (lotes) {
            const m = Lotes.mezcla(Object.entries(lotes[ore] || {}).map(([id, n]) => ({ id, n })));
            factor = Lotes.factorPrecio(m);
        }
        const importe = Math.round(cantidad * precio * factor);
        total += importe;
        desglose.push({ ore, cantidad, precio, importe, factor: Math.round(factor * 1000) / 1000 });
    }
    return { total, desglose };
}


// --- Reparacion ---
//
// El ESCUDO no se cobra: se regenera solo a 0.3 por tic. Cobrar por algo
// que vuelve gratis con esperar seria un impuesto al despiste.
const REPAIR_PRICE_ARMOR = 2.0;   // creditos por punto de blindaje
const REPAIR_PRICE_HULL = 5.0;    // el casco es caro, ese es el castigo

/**
 * Precio de dejar la nave nueva, y cuanto falta de cada cosa.
 */
function repairQuote(roleId, ship) {
    const faltaArmor = Math.max(0, (ship.maxArmor || 0) - (ship.armor || 0));
    const faltaHull = Math.max(0, (ship.maxHull || 0) - (ship.hull || 0));
    // Los sistemas de a bordo rotos (sistemas_nave/): 4 veces lo que costaria
    // a pie, en cualquier ciudad. El factor de la ciudad no les toca: la
    // regla es "el taller cuesta 4 veces lo tuyo", y se cumple en todas.
    const sistemas = Sistemas.costeTaller(ship);
    const bruto = faltaArmor * Ajustes.valor('reparar_blindaje') + faltaHull * Ajustes.valor('reparar_casco');
    const coste = Math.ceil(bruto * roleDef(roleId).repair_factor) + sistemas;
    return { faltaArmor, faltaHull, sistemas, coste };
}


// --- Ampliacion de bodega ---
//
// Solo en astilleros, y con tope: sin el, la progresion se vuelve un
// numero que sube y deja de significar nada. Tres ampliaciones llevan la
// bodega de 500 a 800, que es el doble de viajes rentables sin que un
// viaje solo vacie un planeta.
//
// LA BODEGA ES UN MODULO COMO LOS DEMAS desde que hay cinco. Estas dos
// funciones siguen existiendo porque el cliente manda `c_upgrade_cargo` y
// el banco de progresion mide por aqui, pero ya no CALCULAN nada: pasan
// el recado a modulos.js. Dos sitios donde esta escrito lo que cuesta
// ampliar la bodega es un sitio de mas, y el que se olvide de actualizar
// sera el que decida lo que se cobra.
const CARGO_STEP = Modulos.def('bodega').paso;
const CARGO_MAX_UPGRADES = Modulos.maxNivel('bodega');

/** Que ciudades venden bodega, para el rodeo de compatibilidad de abajo. */
function _vendeBodega(roleId) {
    return roleDef(roleId).modulos || [];
}

/** Precio de la SIGUIENTE ampliacion, o null si ya no quedan. */
function cargoUpgradeQuote(roleId, ship) {
    const q = Modulos.presupuesto(ship, 'bodega', _vendeBodega(roleId),
        roleDef(roleId).modulo_factor);
    if (!q.ok) return null;
    return {
        siguiente: q.siguiente,
        de: q.de,
        incremento: CARGO_STEP,
        coste: q.coste,
    };
}


// ============================================================
//  TRANSACCIONES
//
//  Estas funciones SI mutan la nave, pero no saben nada de sockets ni de
//  posiciones: reciben la nave y el papel de la ciudad y devuelven que ha
//  pasado. server.js se encarga de comprobar que la nave esta de verdad
//  posada donde dice, y luego llama aqui.
//
//  Separado asi porque el "donde estoy" necesita volar hasta una ciudad
//  para probarse, y las REGLAS -que no puedas vender lo que no llevas,
//  que no puedas pagar lo que no tienes- se prueban en un milisegundo.
// ============================================================

/**
 * Vende mineral. `ore` vacio o nulo vende la bodega entera.
 * @returns {{ok: boolean, reason?: string, total?: number, desglose?: Array}}
 */
function applySale(ship, roleId, ore, precios) {
    const soloUno = typeof ore === 'string' && ore !== '';
    const bodega = {};
    for (const [k, v] of Object.entries(ship.cargoHold || {})) {
        if (soloUno && k !== ore) continue;
        bodega[k] = v;
    }
    const venta = valueOfCargo(roleId, bodega, precios, Lotes.deNave(ship));
    if (venta.total <= 0) {
        return { ok: false, reason: 'No llevas nada que aquí valga algo.' };
    }
    for (const linea of venta.desglose) {
        Lotes.sacaDeNave(ship, linea.ore, linea.cantidad);
    }
    ship.credits = (ship.credits || 0) + venta.total;
    return { ok: true, total: venta.total, desglose: venta.desglose };
}


// --- MINERAL REFINADO ---
//
// Una caja de la refineria de a bordo (refineria.js) vale lo que sus
// unidades en bruto en ESA ciudad y en ESE momento, mas REFINADO_BONUS por
// el trabajo de refinarlo y estibarlo a mano. Llevarla en persona a la
// bahia de un puesto suma ENTREGA_A_MANO encima. El precio no viaja con la
// caja: se calcula al venderla, y por eso guardarlas en casa hasta que una
// ciudad pague bien tiene sentido.
const REFINADO_BONUS = 1.3;
const ENTREGA_A_MANO = 1.1;

/** Creditos por una caja de refinado con la tabla de precios `precios`. */
function valorRefinado(caja, precios, extra = 1) {
    if (!caja || !caja.mineral) return 0;
    const p = (precios && precios[caja.mineral]) || ORE_BASE_PRICE[caja.mineral] || 0;
    const estado = Math.max(0, Math.min(100, caja.estado == null ? 100 : caja.estado)) / 100;
    // Una caja abollada sigue llevando el mineral dentro: pierde como mucho
    // un cuarto de su valor, no todo.
    // La pureza del lote del que salio (lotes.js), como el mineral suelto.
    const pureza = caja.attr ? Lotes.factorPrecio(caja.attr) : 1;
    return Math.round((caja.unidades || 0) * p * Ajustes.valor('refinado_bonus') * extra * pureza * (0.75 + 0.25 * estado));
}


// --- Combustible ---
//
// En ciudad se paga: el mar lo da gratis (combustible.js), y que la ciudad
// cobre es lo que hace que el mar sea una opcion y no un tramite. Cada
// ciudad cobra con su factor de taller: repostar lejos de todo sale caro.

/** Recargo del combustible en esa ciudad: el suyo propio, o el del taller. */
function factorCombustible(roleId) {
    const def = roleDef(roleId);
    return def.fuel_factor !== undefined ? def.fuel_factor : def.repair_factor;
}

/** Lo que cuesta llenar el deposito aqui, y cuanto falta. */
function refuelQuote(roleId, ship) {
    Combustible.asegura(ship);
    const falta = Math.max(0, Combustible.max(ship) - ship.combustible);
    const coste = Math.ceil(falta * Ajustes.valor('combustible_precio') * factorCombustible(roleId));
    return { falta: Math.round(falta * 10) / 10, coste };
}

/**
 * Llena el deposito. Si no llega el dinero, echa lo que se pueda pagar: un
 * piloto sin blanca y con el deposito seco no tiene que quedarse sin nada.
 */
function applyRefuel(ship, roleId) {
    const q = refuelQuote(roleId, ship);
    if (q.falta < 0.1) return { ok: false, reason: 'El depósito ya está lleno.' };
    const porUnidad = Ajustes.valor('combustible_precio') * factorCombustible(roleId);
    const pagable = Math.floor((ship.credits || 0) / porUnidad);
    const unidades = Math.min(q.falta, pagable);
    if (unidades < 1) {
        return { ok: false, reason: 'Repostar cuesta ' + Math.ceil(porUnidad)
            + ' por unidad y llevas ' + Math.floor(ship.credits || 0) + '.' };
    }
    const coste = unidades >= q.falta ? q.coste : Math.ceil(unidades * porUnidad);
    ship.credits -= coste;
    ship.combustible = Math.min(Combustible.max(ship), ship.combustible + unidades);
    return { ok: true, total: coste, unidades: Math.round(unidades * 10) / 10,
        combustible: Math.round(ship.combustible * 10) / 10, combustibleMax: Combustible.max(ship) };
}


/** Repara blindaje y casco. El escudo no, que vuelve solo. */
function applyRepair(ship, roleId) {
    const q = repairQuote(roleId, ship);
    if (q.coste <= 0) {
        const gastada = Object.keys((ship.sistemas && ship.sistemas.salud) || {}).length > 0;
        return { ok: false, reason: gastada
            ? 'El taller ya no puede dejarla mejor: lo que queda, a mano (F8).'
            : 'La nave no tiene daños.' };
    }
    if ((ship.credits || 0) < q.coste) {
        return { ok: false, reason: 'Reparar cuesta ' + q.coste
            + ' y llevas ' + Math.floor(ship.credits || 0) + '.' };
    }
    ship.credits -= q.coste;
    ship.armor = ship.maxArmor;
    ship.hull = ship.maxHull;
    if (q.sistemas > 0) Sistemas.reparaEnTaller(ship);
    return { ok: true, total: q.coste, sistemas: q.sistemas > 0 };
}


/**
 * Amplia la bodega. Solo donde la vendan y con tope.
 *
 * Es `applyModule(ship, roleId, 'bodega')` con otro nombre: lo unico que
 * hace de suyo es traducir el resultado al vocabulario que ya habla el
 * cliente viejo (`reason`, `cargoCapacity`).
 */
function applyCargoUpgrade(ship, roleId) {
    return applyModule(ship, roleId, 'bodega');
}


/**
 * Cambia de CLASE de nave en esta ciudad. La ciudad decide que clases
 * vende (`naves`, ver CITY_ROLES.astillero); las reglas de la clase viven
 * en naves.js. Sin recargo: el precio de catalogo ya es el de venta.
 */
function applyShip(ship, roleId, id) {
    const def = roleDef(roleId);
    const r = Naves.compra(ship, id, def.naves || []);
    if (!r.ok) return { ok: false, reason: r.razon };
    return {
        ok: true,
        total: r.total,
        shipModel: ship.shipModel,
        nombre: r.nombre,
        cargoCapacity: ship.cargoCapacity,
    };
}


/** El catalogo de naves de una ciudad, tal como se le enseña al piloto. */
function shipCatalog(ship, roleId) {
    const def = roleDef(roleId);
    return Naves.catalogo(ship, def.naves || []);
}


/**
 * Compra un modulo en esta ciudad. La ciudad decide QUE vende y a que
 * recargo; las reglas del modulo viven en modulos.js.
 */
function applyModule(ship, roleId, id) {
    const def = roleDef(roleId);
    const r = Modulos.compra(ship, id, def.modulos || [], def.modulo_factor);
    if (!r.ok) return { ok: false, reason: r.razon };
    return {
        ok: true,
        total: r.total,
        modulo: r.id,
        label: r.label,
        nivel: r.siguiente,
        de: r.de,
        despues: r.despues,
        unidad: r.unidad,
        cargoCapacity: ship.cargoCapacity,
    };
}


/** El catalogo de modulos de esta ciudad, ya con su recargo aplicado. */
function moduleCatalog(ship, roleId) {
    const def = roleDef(roleId);
    return Modulos.catalogo(ship, def.modulos || [], def.modulo_factor);
}


module.exports = {
    REFINADO_BONUS,
    ENTREGA_A_MANO,
    valorRefinado,
    applySale,
    applyModule,
    moduleCatalog,
    applyShip,
    shipCatalog,
    ORE_VOLUME,
    volumeOf,
    unitsThatFit,
    applyRepair,
    refuelQuote,
    applyRefuel,
    applyCargoUpgrade,
    ORE_BASE_PRICE,
    ORE_TYPES,
    ROCA,
    PESCADO,
    GASES,
    REFINABLES,
    CITY_ROLES,
    ROLE_ORDER,
    CARGO_STEP,
    CARGO_MAX_UPGRADES,
    roleForCity,
    roleDef,
    priceFor,
    priceTable,
    valueOfCargo,
    repairQuote,
    cargoUpgradeQuote,
};
