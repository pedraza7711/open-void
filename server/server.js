/**
 * SERVIDOR DEL MUNDO: constantes, sistemas solares, naves, ciudades y la red.
 *
 * TROZOS. El resto del servidor vive en server/juego/, un archivo por tema:
 *
 *   eventos.js     eventos del mundo, batallas, buzon, derelicto, director y radio
 *   bucle.js       el bucle de simulacion (10 por segundo)
 *   vuelo.js       orbitas, planetas cercanos, IFCS y la carga mientras vuela
 *   combate.js     misiles, disparos, daño, muertes y agresion
 *   estaciones.js  estaciones abandonadas: inventario, a pie, armas de mano, peligros
 *   jugador.js     muerte, ficha, ropa y reaparicion del piloto
 *   cajas.js       cajas de carga a pie y en bodega
 *   contratos.js   contratos de transporte y carga especial
 *   conexiones.js  un jugador entra, y todo lo que manda mientras esta
 *   a_bordo.js     viajar de pasajero en la nave de otro
 *   viajeros.js    el transporte de viajeros (encargos de pasajeros NPC)
 *
 * Cada trozo recibe en conecta(ctx) lo que usa de aqui y de los demas (ver
 * `const ctx` mas abajo), y lo que antes se ejecutaba al cargar esta en su
 * arranca(), llamado en el mismo sitio y orden que tenia en este archivo.
 * Un nombre nuevo que un trozo necesite de aqui se añade a `ctx`; si ademas
 * se reasigna (let), con get/set.
 */
const { WebSocketServer } = require('ws');
// Limites, IP real detras de Cloudflare y latido: ver proteccion.js.
const Proteccion = require('./proteccion');
const Ajustes = require('./ajustes');
const http = require('http');
const Terrain = require('./planet_terrain');
const Cities = require('./planet_cities');
const Receta = require('./receta_planeta');
const Galaxia = require('./galaxia');
const Attitude = require('./ship_attitude.js');
const Lift = require('./hangar_lift.js');
const Motores = require('./motores.js');
const Eventos = require('./eventos.js');
const Buzon = require('./buzon.js');
const Director = require('./director.js');
const Radio = require('./radio/index.js');
const IANave = require('./ia_nave/index.js');
const Torre = require('./torre/index.js');
const Actualizaciones = require('./actualizaciones/index.js');
const Flota = require('./npc_flota.js');
const Facciones = require('./facciones.js');
const Batalla = require('./batalla.js');
const Economy = require('./economy');
const Mercado = require('./mercado.js');
const Persist = require('./persistence');
const Modulos = require('./modulos.js');
const Naves = require('./naves.js');
const NpcAI = require('./npc_ai');
const Misiles = require('./misiles.js');
const Disparos = require('./disparos.js');
const Rodeo = require('./rodeo.js');
const Metro = require('./metro');
const HangarC = require('./hangar_ciudad');
const Viviendas = require('./viviendas.js');
const Decoracion = require('./decoracion.js');
const Almacen = require('./almacen.js');
const DecoTienda = require('./deco_tienda.js');
const DecoNave = require('./deco_nave.js');
const IFCS = require('./ifcs.js');
const Puestos = require('./puestos.js');
// Ciudades y pueblos de los sistemas nuevos, calculados en otro hilo (generador_sistemas.js).
const Generador = require('./generador_sistemas.js');
const Ruinas = require('./ruinas.js');
const CaminosMundo = require('./caminos_mundo.js');
// Las maravillas de cada planeta (maravillas.js): arcos, geodas... de la semilla, sin disco.
const Maravillas = require('./maravillas.js');
// Las cuevas de cada planeta, con el tolmo y el cofre (cuevas.js; el juego en juego/cuevas.js).
const Cuevas = require('./cuevas.js');
const Cajas = require('./cajas.js');
const Bodegas = require('./bodegas.js');
const CargaFisica = require('./carga_fisica.js');
const Contratos = require('./contratos.js');
const Reputacion = require('./reputacion.js');
const Empresas = require('./empresas.js');
const Estaciones = require('./estaciones.js');
const Inventario = require('./inventario.js');
const Objetos = require('./objetos.js');
const Armas = require('./armas_mano.js');
const EstacionIA = require('./estacion_ia.js');
const EstacionPeligros = require('./estacion_peligros.js');
const Ropa = require('./ropa.js');
const Admins = require('./admins.js');
const EditorMapa = require('./editor_mapa.js');
const Yacimientos = require('./yacimientos.js');
// Las bases enemigas de los planetas aridos (bases.js, bases_mundo.js).
const BasesMundo = require('./bases_mundo.js');
const Antiaereo = require('./antiaereo.js');
const Prospeccion = require('./prospeccion.js');
// Los circuitos de carreras de speeders (carreras.js, carreras_mundo.js; lo que pasa en ellos, carreras_juego.js).
const CarrerasMundo = require('./carreras_mundo.js');
const Cardumenes = require('./cardumenes.js');
const Salvamento = require('./salvamento.js');
const Clima = require('./clima.js');
const Refineria = require('./refineria.js');
const Gas = require('./gas.js');
// Las ayudas al piloto nuevo: guia del primer dia, hitos, avisos, proteccion y gracias.
const Novato = require('./novato.js');

// Trozos del servidor (server/juego/): ver la cabecera de cada uno.
const JuegoEventos = require('./juego/eventos.js');
const JuegoBucle = require('./juego/bucle.js');
const JuegoVuelo = require('./juego/vuelo.js');
const JuegoCombate = require('./juego/combate.js');
const JuegoEstaciones = require('./juego/estaciones.js');
const JuegoJugador = require('./juego/jugador.js');
const JuegoCajas = require('./juego/cajas.js');
const JuegoContratos = require('./juego/contratos.js');
const JuegoConexiones = require('./juego/conexiones.js');
const JuegoSalto = require('./juego/salto.js');
const JuegoBases = require('./juego/bases.js');
const JuegoABordo = require('./juego/a_bordo.js');
const JuegoCuevas = require('./juego/cuevas.js');
const JuegoViajeros = require('./juego/viajeros.js');
const TROZOS = [JuegoEventos, JuegoBucle, JuegoVuelo, JuegoCombate, JuegoEstaciones, JuegoJugador, JuegoCajas, JuegoContratos, JuegoConexiones, JuegoSalto, JuegoBases, JuegoABordo, JuegoCuevas, JuegoViajeros];
const { eventosDe } = JuegoEventos;
// El mapa que editan los admins (editor_mapa.js): objetos colocados, piezas fijas cambiadas y diseños.
const Editor = new EditorMapa.Editor(require('path').join(require('./rutas.js').DATA, 'editor'));

// El relieve vive en planet_terrain.js, compartido con el cliente.
//
// Aqui NO hay un envoltorio del terreno a secas, a proposito: todo el
// servidor debe preguntar por el suelo a traves de getGroundRadius, que
// tiene en cuenta las plataformas urbanas. Un atajo que devolviese solo
// el terreno volveria a abrir la puerta a que dos partes del codigo no
// se pongan de acuerdo sobre donde esta el suelo.

/**
 * Suelo posable bajo una direccion, para una entidad planeta.
 *
 * Es la UNICA funcion que debe usarse para preguntar "que hay debajo".
 * Si el punto cae dentro de la plataforma de una ciudad, el suelo es su
 * cubierta y no el terreno. Cuando c_land calculaba su destino con el
 * terreno mientras el bucle de simulacion ya usaba la cubierta, pulsar
 * aterrizar sobre una ciudad apuntaba por debajo de la propia
 * plataforma. Con una sola funcion ese desacuerdo no puede repetirse.
 */
function getGroundRadius(planetEnt, nx, ny, nz) {
    const r = planetEnt.radius || 7000.0;
    const city = Cities.cityAtDirection(planetEnt.cities, nx, ny, nz, r);
    if (city) return city.deckRadius;
    // Un gigante gaseoso no tiene suelo: se puede bajar por las nubes hasta
    // un fondo de presion (gas.js). La capa de nubes se sigue viendo en
    // GAS_CAPA, pero ya no para a nadie. Misma cuenta en PrediccionVuelo._suelo.
    if (planetEnt.gaseoso) return Gas.radioFondo(planetEnt);
    // Un puesto de carga: su cubierta es un PLANO, no una cascara a radio
    // fijo (ver puestos.js). Misma cuenta en PilotFPSController._suelo_bajo y
    // PrediccionVuelo._suelo.
    const puesto = Puestos.puestoEnDireccion(planetEnt.puestos, nx, ny, nz);
    if (puesto && !puesto.pueblo) return Puestos.sueloEn(puesto, nx, ny, nz);
    // Una vivienda allana el terreno: su zona plana esta a su cota y el
    // talud se funde con el relieve (Viviendas.sueloCasas). Va DESPUES de
    // la ciudad aunque no puedan solaparse -la parcela se rechaza dentro
    // del casco urbano-, para que si algun dia se solaparan mande la
    // ciudad y no el orden en que se leyo un archivo.
    const terreno = Terrain.planetSurfaceRadius(nx, ny, nz, r,
        planetEnt.terrainSeed || 0.0, planetEnt.seaLevel || 0.0);
    // Los pueblos del desierto allanan su plaza con la misma curva que las
    // casas (Puestos.allanadosDe; mismo orden en el cliente: pueblos y luego casas).
    const conPueblos = planetEnt.allanados && planetEnt.allanados.length
        ? Viviendas.sueloCasas(planetEnt.allanados, nx, ny, nz, r, terreno) : terreno;
    return Viviendas.sueloCasas(planetEnt.houses, nx, ny, nz, r, conPueblos);
}

// El puerto se puede cambiar con la variable PORT. Hace falta para los
// bancos de pruebas de extremo a extremo: levantan su propio servidor y
// no pueden pelearse por el 8080 con el que este jugando el piloto.
const PORT = Number(process.env.PORT) || 8080;

// --- Ritmo de la mineria ---
//
// Una unidad cada cuatro segundos. Con la bodega en 20 unidades,
// llenarla son ochenta segundos junto al asteroide: un rato de trabajo,
// no un tramite:
// antes eran 20 unidades cada 2,5 s y la bodega se llenaba en 62
// segundos... con 500 unidades dentro, o sea veinticinco veces mas
// mineral. Ver ORE_VOLUME en economy.js.
const MINERIA_PULSO_S = 4.0;
const MINERIA_POR_PULSO = 1;

// --- Item 14.2 del ROADMAP: el laser minero gasta condensador ---
//
// El condensador regenera 0.6 por tic = 6/s (mas abajo, junto al resto
// del tick). El coste esta pensado como un RITMO por segundo -7.2/s en
// el cinturon, 10.4/s en superficie- y se cobra de una vez por pulso,
// multiplicado por MINERIA_PULSO_S: si el pulso cambia de duracion, el
// ritmo de gasto sigue siendo el mismo.
// (El gasto por pulso se calcula en juego/bucle.js con los ajustes mineria_condensador_*.)
// La mineria nunca baja el condensador de aqui; el arma si puede. Evita
// el peor caso -morir sin poder disparar un solo tiro por haber minado
// dos minutos antes- sin quitar la decision de seguir minando con
// alguien encima.
const MINING_CAP_RESERVE = 20;

// --- Item 14.1 del ROADMAP: la carga pesa en el manejo ---
//
// factor = 1 - p * k^2, con k = fraccion de bodega ocupada (0..1). La
// curva al cuadrado hace que hasta media bodega apenas se note y que el
// ultimo tercio pese de verdad. Cada `p` es cuanto le importa la carga a
// ESE parametro en concreto: el gas y los giros en atmosfera lo notan
// mucho, la velocidad maxima en el espacio no lo nota nada.
const PESO_GIRO_ATMO = 0.45;
const PESO_GIRO_ESPACIO = 0.35;
const PESO_ACELERACION = 0.50;
const PESO_FRENADA = 0.40;
const PESO_TOPE_ATMOSFERA = 0.25;
const PESO_VTOL = 0.40;
const TICK_RATE = 10; // 10 Ticks por segundo

// Grosor de la atmosfera medido sobre el TERRENO, no sobre el radio
// nominal. Con 600 el punto de aparicion en Jita queda fuera, asi que
// entrar en atmosfera vuelve a ser un evento y no el estado inicial.
const ATMOSPHERE_THICKNESS = 600.0;
// Altura a la que se considera que el tren de aterrizaje toca suelo.
// Umbral de contacto. Con 6 no llegaba a activarse: sobre relieve fino
// la nave se queda apoyada a 10-15 y nunca se marcaba el posado.
const TOUCHDOWN_ALTITUDE = 14.0;
// Separacion en reposo, para que el casco no atraviese la roca.
const LANDING_CLEARANCE = 3.0;
// Velocidad maxima admisible para posarse.
const LANDING_SPEED_LIMIT = 14.0;

// --- Item 14.3 del ROADMAP: la pendiente estrecha el margen de posado ---
//
// Solo sobre terreno crudo -las plataformas de ciudad son planas por
// construccion (Cities.cityAtDirection fuerza una cubierta uniforme) y
// no necesitan este calculo-. `Terrain.terrainSlope` da una pendiente
// tipo tangente (0 llano, mayor cuanto mas empinado); por encima de
// PENDIENTE_REF el estrechamiento satura, para no convertir el punto
// mas escarpado del planeta en un aterrizaje imposible.
const PENDIENTE_REF = 0.7;
const PESO_PENDIENTE_ALTITUD = 0.5;
const PESO_PENDIENTE_VELOCIDAD = 0.5;
// Perfil de aproximacion: velocidad proporcional a la altura restante.
const LANDING_DECEL_RATE = 0.25;
const LANDING_MIN_SPEED = 5.0;
// Holgura sobre la atmosfera al salir de curvatura junto a un planeta.
const WARP_ORBIT_MARGIN = 250.0;
// Alcance del comando de aterrizaje. Mayor que el grosor de atmosfera
// para poder iniciar el descenso desde la orbita a la que deja el warp.
const LANDING_RANGE = 1600.0;
// A que altura sobre la plataforma se puede PEDIR el aterrizaje
// automatico. Antes valia todo el alcance de 1600, o sea que se ordenaba
// desde muy arriba y el automatico se encargaba del descenso entero: la
// maniobra la hacia la maquina y el piloto miraba. Con 100 hay que
// bajar volando y el automatico solo resuelve el ultimo tramo, que es
// donde de verdad ayuda -centrarse en el pozo del hangar-.
const LANDING_ARM_ALTITUDE = 100.0;

// --- Recompensas y agresion (item 8 del ROADMAP) ---
//
// A partir de que numero de seguridad "agredir" tiene consecuencia. Jita
// (1.0) y Rens (0.9) la cruzan; Aura Prime (0.7) y Amamake (0.4) no -son
// zonas donde ya se anuncia que uno esta por su cuenta-.
const SEGURIDAD_ALTA = 0.8;
// Cuanto dura la marca de criminal una vez puesta. Bastante para que la
// guardia tenga tiempo de llegar y para que huir a otro sistema no la
// borre gratis; poco para que no sea una sentencia de por vida por un
// solo disparo.
const DURACION_CRIMINAL_MS = 5 * 60 * 1000;
// Cuanto flota el resto de un NPC de recompensa antes de dispersarse.
// Igual que el de una batalla (Batalla.DURACION_RESTOS_MS): es el mismo
// objeto, solo que no nace de un evento.
const DURACION_RESTOS_NPC_MS = 12 * 60 * 1000;


// --- Vuelo atmosferico manual ---
// Los giros se aplican respecto al horizonte LOCAL del planeta, no a los
// ejes del mundo: volando sobre una esfera, "arriba" cambia con la
// posicion y unos ejes fijos harian los mandos incomprensibles.
// --- VUELO MANUAL (modelo arcade estilo No Man's Sky) ---
//
// La nave va donde apunta el morro. Sin gravedad, sin sustentacion y
// sin perdida: es el esquema de un juego de naves, no un simulador de
// vuelo. El mismo modelo rige en el espacio y en atmosfera; lo unico
// que cambia es el limite de velocidad.
const FLY_PITCH_RATE = 85.0;       // grados/s
const FLY_YAW_RATE = 75.0;
const FLY_ROLL_RATE = 140.0;

// El gas fija una velocidad objetivo que se mantiene sola.
const FLY_THROTTLE_ACCEL = 120.0;   // unidades/s^2
const FLY_SPACE_SPEED = 240.0;
// Dentro de la atmosfera la nave queda al 40% de su velocidad normal.
const FLY_ATMO_SPEED_FACTOR = 0.40;
// Suavizado de la velocidad hacia el objetivo.
const FLY_SPEED_LERP = 6.5;

// Aqui hubo una asistencia de vuelo al estilo NMS que nivelaba alas y
// morro con el horizonte al soltar los mandos. Se retiro: la nave se
// queda en la actitud en que se la deje, dentro y fuera de la atmosfera.
// --- Muerte y reaparicion del jugador ---
//
// Segundos que el jugador pasa muerto antes de reaparecer. Suficiente
// para que la muerte se sienta, corto para no castigar por castigar.
const RESPAWN_SECONDS = 8;
// Valor de la carga perdida a partir del cual la radio lo cuenta. Por
// debajo, una bodega con cuatro cajas de grano no es noticia.
const CARGA_NOTICIABLE = 2000;
// Reaparece con la nave tocada, no nueva: la reparacion se paga en una
// ciudad con applyRepair (server/economy.js). Con estos valores cuesta
// unos 475 creditos en un puerto, que se nota sin arruinar.
const RESPAWN_HULL_FRACTION = 0.35;
const RESPAWN_ARMOR_FRACTION = 0.25;
// Dispersion alrededor de la estacion, para no reaparecer siempre en el
// mismo punto exacto ni encima de otro que acabe de reaparecer.
const RESPAWN_SPREAD = 45.0;

// Zona muerta de los mandos. El eje del raton decae de forma asintotica
// y nunca vale cero exacto, asi que sin esto la asistencia de vuelo no
// llegaba a activarse jamas: la nave seguia picando con un residuo de
// 0.0001 y acababa en el suelo.
const FLY_DEADZONE = 0.04;

// Propulsores verticales para la aproximacion final y el posado.
const FLY_VTOL = 26.0;

// Techo del vuelo manual. Mayor que el alcance de aterrizaje: subiendo
// con el morro se rebasaban los 1600 y la nave perdia los mandos en
// silencio, quedandose parada en el aire.
const ATMO_CEILING = 3200.0;
// Rozamiento del tren contra el suelo, por segundo.
const GROUND_FRICTION = 2.2;
// Ganancia de velocidad con la altura durante el despegue.
const CLIMB_ACCEL_RATE = 0.30;
const DT = 1 / TICK_RATE; // Delta time = 0.1s

// Un servidor HTTP delante del WebSocket, en el MISMO puerto: el juego
// sigue conectando a ws://host:8080 y ademas puede bajarse por
// http://host:8080/radio/... los audios de la radio del mundo
// (server/radio/). Mandarlos por el WebSocket atascaria el estado del
// mundo detras de una cancion de cinco megas.
const servidorHttp = http.createServer((req, res) => {
    if (Radio.sirve(req, res)) return;
    if (IANave.sirve(req, res)) return;
    if (Torre.sirve(req, res)) return;
    if (Actualizaciones.sirve(req, res)) return;
    res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Servidor de Red Estelar: aquí solo hay WebSocket y /radio/.');
});
const wss = new WebSocketServer({ server: servidorHttp,
    maxPayload: Proteccion.MAX_MENSAJE, verifyClient: Proteccion.verifyClient });
Proteccion.arrancaLatido(wss);
// El puerto se abre mas abajo, cuando el mundo ya esta cargado (ver "abre la puerta").

// LOS SISTEMAS CARGADOS. Desde el wipe del 15/10/2026 no hay ninguno escrito a
// mano: todos salen de galaxia.js (tambien el de inicio, SISTEMA_INICIO, que se
// carga al arrancar) y entran aqui con cargaSistema. La copia del nucleo de
// antes (Jita, Aura Prime, Amamake, Rens, Brumal) esta en _copias/wipe_2026-10-15.
const SOLAR_SYSTEMS = {};

const ships = new Map();
// Los misiles en el aire, de todos los sistemas. Van aparte de `ships`
// porque no son naves: no se fijan, no se minan y no se guardan.
const misilesEnVuelo = new Map();
// Los proyectiles de los cañones, y donde estuvo cada nave el ultimo
// segundo: la compensacion de retardo prueba cada disparo contra lo que el
// tirador veia (disparos.js).
const disparosEnVuelo = new Map();
const historialPos = new Disparos.Historial(1000);
let nextPlayerId = 1;
let nextPasajeroId = 1;

function createShip(id, name, systemId = Galaxia.SISTEMA_INICIO) {
    const offsetX = (Math.random() - 0.5) * 60;
    const offsetY = (Math.random() - 0.5) * 20;
    const offsetZ = (Math.random() - 0.5) * 60;
    return {
        id: id,
        name: name || `Piloto_${id}`,
        systemId: systemId,
        x: offsetX,
        y: offsetY,
        z: offsetZ,
        rotY: 0,
        rotX: 0,
        vx: 0,
        vy: 0,
        vz: 0,
        speed: 0,
        maxSpeed: 17.5,
        warpSpeed: 250.0,
        acceleration: 6.0,
        turnSpeed: 0.9,
        targetX: 0,
        targetY: 0,
        targetZ: 0,
        isNavigating: false,
        isWarping: false,
        
        followTargetId: null,
        formacionId: null,
        formacionDist: 40.0,
        formacionLado: 1,

        maxShield: 100, shield: 100,
        maxArmor: 100, armor: 100,
        maxHull: 100, hull: 100,
        maxCapacitor: 100, capacitor: 100,

        lockedTargetId: null,
        isFiringWeapon: false,
        weaponCooldown: 0,
        weaponRange: 200.0,
        weaponDamage: 18.0,
        weaponCapCost: 5.0,

        // Misiles guiados (ver misiles.js): los que lleva, la cadencia y
        // lo que falta para fabricar el siguiente.
        misiles: Misiles.MISIL.cargador,
        misilesMax: Misiles.MISIL.cargador,
        misilCooldown: 0,
        misilRecarga: 0,
        // Cañones apuntados (disparos.js): cuando salio el ultimo disparo.
        canonUltimo: 0,

        // MODULO DE MINERÍA Y BODEGA DE CARGO EVE ONLINE
        isMining: false,
        miningTargetId: null,
        miningTimer: 0,
        cargoCapacity: 500,
        // Lo que tarda un pulso del laser. Esta en la nave y no en una
        // constante porque el modulo de mineria lo baja: una constante no
        // se puede mejorar.
        miningPulsoS: Ajustes.valor('mineria_pulso_s'),
        // Los cuatro minerales, inicializados. Antes faltaba Agua Pesada
        // y solo aparecia si minabas en bioma glacial.
        cargoHold: { Veldspar: 0, Scordite: 0, 'Agua Pesada': 0, Pyroxeres: 0 },
        // Los niveles comprados. Vacio es la nave de fabrica; modulos.js
        // convierte esto en capacidad, velocidad, blindaje y escudo.
        modulos: {},
        // Lo roto de los sistemas de a bordo (sistemas_nave/): vacio es una
        // nave sana. Los numeros (que funciona, a que rinde) se derivan.
        sistemas: { salud: {}, lineas: {} },
        // La CLASE de nave (ver naves.js). Todo el mundo empieza en el
        // explorador de siempre; comprar una nave grande cambia esto.
        shipModel: 'scout',
        credits: 0,

        // Propiedades de Asteroide de Mineral
        oreType: null,
        oreAmount: 0,
        maxOre: 0,
        
        // Motores encendidos. Se apagan desde la avionica de la cabina,
        // y solo POSADO: apagarlos en vuelo seria un boton para
        // quedarse tirado, no una decision.
        enginesOn: true,

        isLanded: false,
        landedOnId: null,
        // Aparcada en pleno vuelo -sin aterrizar en nada- para que el
        // piloto pueda bajarse a caminar dentro. Ver c_disembark: al
        // bajarse SIN estar `isLanded` la nave se frena del todo y esto se
        // pone en true, lo que la saca por completo del bucle de vuelo
        // manual (mismo mecanismo que `Motores.apagada`, ver `autoMode`
        // mas abajo) hasta que su piloto vuelva a subir (c_board la limpia
        // de inmediato). A diferencia de `isLanded`, que el propio bucle
        // de fisica reafirma o retira cada tick segun el contacto real con
        // el terreno, esta bandera no depende de nada fisico -no hay
        // "suelo" en el espacio abierto que la sostenga-, asi que solo la
        // tocan los mensajes c_disembark/c_board.
        isParked: false,

        // Piloto a pie fuera de la nave, dentro del hangar de una ciudad.
        // Antes esto era puramente local -PilotoAPie.gd/ModoAPie.gd lo
        // decian en su propio encabezado: "nadie mas ve tu avatar
        // todavia"-. La nave se queda posada donde esta (su x/y/z no
        // cambia); estos campos aparte son solo la posicion del piloto
        // caminando, para que otro jugador en el mismo hangar lo vea.
        isOnFoot: false,
        footX: 0, footY: 0, footZ: 0,
        footHeadingX: 0, footHeadingY: 0, footHeadingZ: 1,
        footUpX: 0, footUpY: 1, footUpZ: 0,
        // Cuanto mide el piloto en el mundo. Lo dice el cliente al
        // bajarse porque hay dos desembarcos con escalas distintas -el
        // hangar de ciudad va a la suya-, y el servidor solo lo repite.
        footEscala: 1,
        // Atuendo del personaje a pie (nombre de un conjunto de
        // client/personaje/godot/conjuntos). Lo elige el jugador en su
        // probador; '' = el de fabrica.
        footAtuendo: '',
        // Lo que lleva puesto de verdad, prenda a prenda: "<Cuerpo>|id,id,..."
        // (ver ropa.js). footAtuendo se deriva de aqui para quien solo sabe de
        // conjuntos enteros.
        footLook: '',
        // Segundos que quedan de subida en el ascensor del hangar. La
        // nave sigue POSADA mientras corre: es la plataforma la que la
        // lleva, y soltarla antes la haria aparecer arriba de golpe.
        takeoffLift: 0,
        landingMode: false,
        landingPhase: 0,
        landingHoldTimer: 0,
        climbMode: false,
        canLand: false,

        // Vuelo manual en atmosfera. El rumbo se guarda como vector
        // unitario, no como angulos del mundo, porque sobre una esfera
        // los angulos absolutos no significan nada util.
        manualFlight: false,
        // Orientacion completa: el alabeo solo existe si se guarda la
        // vertical propia de la nave, no basta con el morro.
        headingX: 0, headingY: 0, headingZ: 1,
        upX: 0, upY: 1, upZ: 0,
        inYaw: 0, inPitch: 0, inRoll: 0, inThrottle: 0, inLift: 0,
        // IFCS (ver ifcs.js): empuje lateral, postcombustion y freno, la
        // velocidad de giro de cada eje (grados/s) y lo que el piloto ha
        // elegido en la cabina. `ifcsSeq` es el ultimo paquete de mandos
        // recibido, que el cliente necesita para cuadrar su prediccion.
        inStrafe: 0, inBoost: false, inFreno: false,
        wp: 0, wy: 0, wr: 0,
        ifcsCfg: IFCS.configNueva(),
        ifcsBoost: 1, ifcsEstres: 0, ifcsInconsciente: 0, ifcsCrucero: 0, ifcsHielo: 0, ifcsEmpA: 0,
        ifcsT: {},
        ifcsVolando: false,
        ifcsSeq: 0,
        // Los paquetes de mandos con su hora de llegada (ms): el IFCS aplica
        // en cada subpaso el que estaba vigente en ese instante, no el
        // ultimo a todo el tick (ver volarIFCS).
        ifcsCola: [],
        rotZ: 0,
        stalling: false,
        targetSpeed: 0,
        groundElevation: 0,

        isDestroyed: false,
        isNPC: false,
        entityType: 'ship',

        // Marca de criminal: la pone `agrede()` cuando se dispara a un
        // inocente en alta seguridad, y la lee npc_ai.js para que la
        // guardia le dispare a quien la lleve encima, sea de la faccion
        // que sea. Inocua en cualquier otra nave -nunca se pone a true-.
        criminal: false,
        criminalUntil: 0
    };
}

// Un pasajero: alguien caminando dentro del interior de una nave AJENA
// (ver NaveInterior.gd/HangarInterior.gd). No es una nave -no pilota, no
// dispara, no aparece en el radar de combate-, es solo una posicion a pie
// LOCAL al interior de su anfitriona que el tick reenvia tal cual (ver el
// `continue` de entityType === 'pasajero'). Vive y muere con la visita:
// se crea en c_entra_interior y se borra en c_sale_interior, si la nave
// anfitriona se guarda en un almacen o salta de sistema, o si desaparece
// (juego/a_bordo.js). Despegar ya NO lo echa: viaja con ella.
// Un nombre de atuendo que llega del cliente. Solo letras y guiones
// bajos, como los de los archivos de conjuntos; cualquier otra cosa se
// descarta y el cliente que lo vea pone el de fabrica.
function nombreAtuendo(valor) {
    const s = String(valor || '').slice(0, 40);
    return /^[A-Za-z_]*$/.test(s) ? s : '';
}

// `dueno`: el id de la nave del jugador que va de pasajero (la suya, que le
// sigue al bajarse, ver juego/a_bordo.js). `host`: la anfitriona, para
// apuntar donde estaba al subir.
function createPasajero(id, name, systemId, insideShipId, footAtuendo = '', footLook = '', dueno = null, host = null) {
    return {
        id, name, systemId,
        entityType: 'pasajero',
        insideShipId,
        dueno,
        hostX0: host ? host.x : 0, hostY0: host ? host.y : 0, hostZ0: host ? host.z : 0,
        hostLandedOn0: host ? (host.landedOnId || null) : null,
        // El ultimo gesto (pulsar un boton, saludar): [id, contador], como c_pulsa.
        gestoId: '', gestoN: 0,
        isNPC: false,
        isDestroyed: false,
        isOnFoot: true,
        footX: 0, footY: 0, footZ: 0,
        footHeadingX: 0, footHeadingY: 0, footHeadingZ: 1,
        footUpX: 0, footUpY: 1, footUpZ: 0,
        footEscala: 1,
        footAtuendo,
        footLook,
    };
}

// Echa a todos los de visita dentro de una nave: se manda s_sale_interior y
// se borra su entidad. El aviso va por systemId con broadcastEventToSystem
// -el pasajero no sabe que conexion lo maneja, eso solo lo sabe el socket- y
// cada cliente decide si es el suyo comparando pasajeroId. Para guardar en
// un almacen o saltar, que ademas mueven la nave del pasajero, ver
// juego/a_bordo.js (alGuardar, alSaltar).
function expulsaPasajerosDe(shipId, motivo = 'nave_no_disponible') {
    for (const [pid, p] of ships.entries()) {
        if (p.entityType === 'pasajero' && p.insideShipId === shipId) {
            ships.delete(pid);
            broadcastEventToSystem(p.systemId, { type: 's_sale_interior', pasajeroId: pid, motivo, insideShipId: shipId });
        }
    }
}

function initSystemEntities() {
    for (const sysId of Object.keys(SOLAR_SYSTEMS)) initSistema(sysId);
}

/** Crea las entidades de UN sistema (del nucleo o generado). */
// Cuantos piratas ha llevado ya NAVES_TEST_PIRATAS_EN (initSistema).
let testPiratasLlevados = 0;
function initSistema(sysId) {
    const sysData = SOLAR_SYSTEMS[sysId];
    {
        for (const ent of sysData.entities) {
            // Un planeta con `receta` se completa antes de nada: el nombre
            // hace falta ya para createShip.
            Receta.expande(ent);
            const eShip = createShip(ent.id, ent.name, sysId);
            eShip.x = ent.x; eShip.y = ent.y; eShip.z = ent.z;
            eShip.isNPC = true;
            eShip.entityType = ent.type;
            eShip.targetSystem = ent.targetSystem || null;
            
            if (ent.type === 'asteroid') {
                eShip.oreType = ent.oreType;
                eShip.oreAmount = ent.oreAmount;
                eShip.maxOre = ent.maxOre;
                eShip.maxSpeed = 0;
            } else if (ent.type === 'planet') {
                eShip.radius = ent.radius || 350.0;
                eShip.terrainSeed = (ent.terrainSeed !== undefined) ? ent.terrainSeed : 0.0;
                eShip.planetType = ent.planetType || 'terrestrial';
                eShip.seaLevel = (ent.seaLevel !== undefined) ? ent.seaLevel : 0.0;
                // Si el planeta tiene comarcas (cuales, en perfil.comarcas). El
                // cliente las pinta (BiomasExtra.gd) y el servidor hace la misma
                // cuenta (comarcas.js) para el bioma, los yacimientos y las carreras.
                eShip.biomasExtra = !!ent.biomasExtra;
                // Luna de otro planeta del sistema (galaxia.js, wipe del 15/10/2026).
                eShip.luna = !!ent.luna;
                eShip.orbita = ent.orbita || null;
                // Paleta, cielo y nubes de un planeta generado. Sin receta
                // no hay perfil, y el cliente usa las tablas de su tipo.
                eShip.perfil = ent.perfil || null;
                eShip.biomes = ["Volcánico (Lava/Pyroxeres)", "Desértico (Cráteres/Scordite)", "Glacial (Polos/Agua)", "Montañoso (Basalto/Veldspar)"];
                eShip.maxSpeed = 0;
                // Un gigante gaseoso no tiene suelo: ni ciudades de verdad, ni
                // puestos, ni ruinas, ni yacimientos, ni casas, y solo se posa
                // uno en sus refinerias flotantes (findPlanetToLand y el bucle
                // lo miran). Su forma de terreno
                // es una esfera lisa en la capa de nubes (planet_terrain.js),
                // asi que lo demas -gravedad, atmosfera, altitud- funciona igual.
                eShip.gaseoso = Terrain.forma(eShip.terrainSeed) === 'gas';
                if (eShip.gaseoso) {
                    // Sin suelo, pero con refinerias flotantes sobre las nubes
                    // (planet_cities.js, generateGaseras): para el servidor son
                    // ciudades con otra cubierta y otro papel.
                    eShip.cities = Cities.generateGaseras({ id: ent.id, radius: eShip.radius, terrainSeed: eShip.terrainSeed });
                    eShip.pois = [];
                    eShip.puestos = [];
                    eShip.houses = [];
                    eShip.deposits = [];
                    console.log(`[SUPERFICIE] ${ent.name}: gigante gaseoso, ${eShip.cities.length} refinerías flotantes`);
                } else {
                // Las ciudades se calculan UNA vez, al arrancar. Son
                // deterministas a partir de la semilla del planeta, asi
                // que reiniciar el servidor no las mueve de sitio.
                // Si el sistema se preparo fuera del hilo del juego mientras el
                // piloto cargaba el salto (generador_sistemas.js), ya estan hechos.
                const pre = Generador.toma(sysId, ent.id);
                eShip.cities = pre ? pre.cities : Cities.generateCities({
                    id: ent.id,
                    radius: eShip.radius,
                    terrainSeed: eShip.terrainSeed,
                    seaLevel: eShip.seaLevel,
                    planetType: eShip.planetType,
                    luna: eShip.luna,
                });
                // Los puestos de carga, deterministas como las ciudades y
                // sin pisar ciudades ni los yacimientos DE SEMILLA de
                // siempre: los yacimientos de verdad ya no son fijos
                // (yacimientos.js), y si los puestos los esquivaran se
                // moverian de sitio en cada reinicio.
                eShip.puestos = pre ? pre.puestos : Puestos.generaPuestos(eShip, eShip.cities, Cities.generateDeposits(eShip));
                // Las ruinas van DESPUES y esquivan a los pueblos (no al reves).
                eShip.pois = Cities.generatePOIs(eShip, eShip.puestos);
                // Lo que hay en cada ruina (silos, restos del carguero, la estacion), de su semilla
                // con el kit ru_: va en poi.plano y lo monta el cliente (RuinasPlaneta.gd).
                Ruinas.monta(eShip, eShip.pois);
                // Los caminos entre ciudad, pueblos, muelles y algunas ruinas (caminos.js): de la
                // semilla, sin disco. Antes que bases y circuitos, que nacen al azar y los esquivan.
                CaminosMundo.prepara(eShip, pre && pre.caminos);
                // Las maravillas (maravillas.js): despues de los caminos, que esquivan; antes de bases y
                // circuitos, que nacen al azar y se apartan de ellas.
                eShip.maravillas = pre && pre.maravillas ? pre.maravillas : Maravillas.genera(eShip);
                // Las terminales de viajeros (terminales.js, 03/11/2026): de la semilla, despues de lo
                // que sale de ella (ciudades, puestos, ruinas, maravillas). Lo que nace al azar (bases,
                // circuitos, cuevas, yacimientos) las esquiva a ellas.
                eShip.terminales = pre && pre.terminales ? pre.terminales
                    : Puestos.generaTerminales(eShip, eShip.cities, eShip.puestos, eShip.pois, eShip.maravillas);
                eShip.allanados = Puestos.allanadosDe(eShip.terminales).concat(Puestos.allanadosDe(eShip.puestos));
                // Las viviendas NO se generan: las construyeron los
                // jugadores y viven en disco. Se cachean en la entidad
                // porque getGroundRadius las consulta en cada tick y
                // para cada nave.
                eShip.houses = Viviendas.deLPlaneta(ent.id);
                // Casas medidas contra una forma anterior del terreno: se
                // les vuelve a apoyar la losa (ver Viviendas.reasienta).
                const reasentadas = Viviendas.reasienta(eShip, eShip.houses);
                // Los yacimientos, al azar y con fondo (yacimientos.js). Despues
                // de puestos y casas: nacen esquivandolos.
                eShip.deposits = Yacimientos.prepara(eShip);
                // Las bases enemigas, solo en los aridos (bases_mundo.js). Despues
                // de todo lo demas: nacen lejos de ciudades, puestos y casas.
                // Si las hizo el otro hilo (generador_sistemas.js), esas: y entonces
                // tambien valen sus circuitos, que nacieron esquivandolas.
                const preBases = !!(pre && pre.bases && !(eShip.houses || []).length && BasesMundo.adopta(ent.id, pre.bases));
                eShip.bases = BasesMundo.prepara(eShip);
                // Los circuitos de carreras (carreras_mundo.js): los ultimos,
                // lejos de todo lo anterior (las bases que se muden, de ellos).
                if (preBases && pre.carreras) CarrerasMundo.adopta(ent.id, pre.carreras);
                eShip.circuitos = CarrerasMundo.prepara(eShip);
                // Los bancos de peces del mar (cardumenes.js), si tiene agua.
                eShip.cardumenes = Cardumenes.prepara(eShip);
                // Las cuevas con su tolmo y su cofre (cuevas.js): las ultimas, en laderas lejos de todo
                // lo anterior. Bajo el tunel de cada boca el terreno se rebaja (va con los allanados).
                eShip.cuevas = Cuevas.genera(eShip);
                eShip.allanados = (eShip.allanados || []).concat(Cuevas.allanadosDe(eShip.cuevas));
                if (reasentadas > 0) {
                    console.log(`[VIVIENDAS] ${ent.name}: ${reasentadas} casa(s) reasentada(s) sobre el terreno nuevo`);
                }
                console.log(`[SUPERFICIE] ${ent.name}: ${eShip.cities.length} núcleos urbanos, ${eShip.deposits.length} yacimientos ricos, ${eShip.pois.length} ruinas/estructuras`);
                }
            } else if (ent.type === 'station' || ent.type === 'stargate') {
                eShip.maxSpeed = 0;
            } else if (ent.type === 'npc') {
                // La faccion se pone ANTES de initNpcData: esa funcion no
                // la toca, pero es la que decide a quien le dispara este
                // NPC (Facciones.de la lee) y quien le dispara a EL.
                if (ent.faccion) eShip.faccion = ent.faccion;
                // Bancos: NAVES_TEST_PIRATAS_EN=<sistema>:x,y,z lleva los piratas de
                // ese sistema a ese punto, uno cada 250 m (para pelear en una atmosfera).
                const aqui = process.env.NAVES_TEST_PIRATAS_EN;
                if (aqui && ent.faccion === 'pirata' && aqui.split(':')[0] === eShip.systemId) {
                    const [px, py, pz] = aqui.split(':')[1].split(',').map(Number);
                    eShip.x = px + testPiratasLlevados * 250; eShip.y = py; eShip.z = pz;
                    testPiratasLlevados++;
                }
                NpcAI.initNpcData(eShip);
                // Recompensa y botin -item 8 del ROADMAP-. Solo los NPC
                // que lo traen en sus datos: un guardia no suelta botin
                // por que lo maten, y menos aun paga por matarlo.
                if (ent.bounty) eShip.bounty = ent.bounty;
                if (ent.lootOre) { eShip.lootOre = ent.lootOre; eShip.lootAmount = ent.lootAmount || 10; }
            }

            if (ent.maxShield) {
                eShip.maxShield = ent.maxShield;
                eShip.shield = ent.maxShield;
            }
            ships.set(ent.id, eShip);
        }
    }
}

/**
 * Ciudades de todos los planetas de un sistema, indexadas por planeta.
 *
 * Se envia UNA vez -al entrar y al saltar de sistema-, no en el estado
 * del mundo: son datos fijos, y meterlos en un mensaje que sale diez
 * veces por segundo seria repetir lo mismo indefinidamente.
 */
/**
 * Un numero de verdad o el valor por defecto. Lo que manda el cliente en
 * c_disembark/c_foot_pose es posicion y orientacion en bruto -si algo
 * llega corrupto o ausente, mejor un cero/uno quieto que un NaN que se
 * cuele en el worldUpdate y de ahi al guardado en disco.
 */
function numFinito(v, def) {
    const n = Number(v);
    return Number.isFinite(n) ? n : def;
}


/** Metros cubicos ocupados en la bodega, contando TODO lo que lleve. */
function cargoUsed(ship) {
    return Math.floor(Economy.volumeOf(ship.cargoHold));
}


/**
 * Ciudad en cuya plataforma esta posada la nave, o null.
 *
 * No basta con mirar `ship.isLanded`: hay que confirmar que sigue sobre
 * la plataforma, o un cliente manipulado podria vender desde el aire.
 * El servidor no se fia del cliente para nada de esto.
 */
/**
 * La tabla de precios que rige AHORA en una ciudad: precio base, con los
 * eventos del mundo Y la oferta local -lo que se ha vendido hace poco,
 * item 12 del ROADMAP- ya aplicados los dos. Es el UNICO camino: lo que
 * se enseña al piloto y lo que se le cobra al vender salen de aqui, o
 * discreparian.
 */
function preciosDeCiudad(sistema, roleId, ciudadId, ahora) {
    const base = Eventos.preciosDe(eventosDe(sistema), roleId, ciudadId, ahora);
    const out = {};
    for (const ore of Economy.ORE_TYPES) {
        out[ore] = Math.max(1, Math.round(
            base[ore] * Mercado.modificador(ciudadId, ore, ahora)));
    }
    return out;
}


/**
 * Tabla de precios que rige AHORA en la ciudad que la nave tiene debajo,
 * este posada o solo sobrevolandola. Vacia si no hay ninguna.
 */
function preciosDeLaCiudad(ship) {
    const ciudad = landedCityOf(ship) || ciudadPorId(ship.systemId, ship.townCityId);
    if (!ciudad) return {};
    return preciosDeCiudad(ship.systemId, ciudad.role, ciudad.id, Date.now());
}


/**
 * El catalogo de modulos de la ciudad que tiene debajo, con los niveles
 * de ESTA nave y el recargo de ESA ciudad ya aplicados.
 *
 * Lo calcula el servidor por lo mismo que la tabla de precios del
 * mineral: lo que se enseña tiene que ser exactamente lo que se cobra. Un
 * cliente que calculase el precio por su cuenta acabaria enseñando uno
 * distinto en cuanto una ciudad cambiase de recargo.
 */
function catalogoDeLaCiudad(ship) {
    const ciudad = landedCityOf(ship);
    if (!ciudad) return [];
    return Economy.moduleCatalog(ship, ciudad.role);
}


/** El catalogo de naves de la ciudad donde este posado, o vacio si no vende ninguna. */
function catalogoDeNavesDeLaCiudad(ship) {
    const ciudad = landedCityOf(ship);
    if (!ciudad) return [];
    return Economy.shipCatalog(ship, ciudad.role);
}


/** Una ciudad por su id, buscando en los planetas del sistema. */
function ciudadPorId(systemId, ciudadId) {
    if (!ciudadId) return null;
    for (const ent of ships.values()) {
        if (ent.systemId !== systemId || ent.entityType !== 'planet') continue;
        for (const c of ent.cities || []) {
            if (c.id === ciudadId) return c;
        }
    }
    return null;
}


// ------------------------------------------------------------ editor de mapa

function editorDifunde(entrada) {
    const dif = EditorMapa.Editor.difusion(entrada);
    const msg = JSON.stringify(Object.assign({ type: 's_editor_cambio' }, dif));
    // Una restauracion lo cambia todo: tambien la biblioteca de diseños.
    const dis = dif.recarga ? JSON.stringify({ type: 's_editor_disenos', disenos: Editor.disenos() }) : null;
    for (const cliente of wss.clients) {
        if (cliente.readyState !== 1 || !cliente.token) continue;
        if (dis) cliente.send(dis);
        cliente.send(msg);
    }
}

function editorMensaje(socket, ship, data) {
    const responde = (m) => socket.send(JSON.stringify(m));
    if (data.type === 'c_editor_pide') {
        const m = data.marco || {};
        if (!EditorMapa.MARCOS.includes(m.tipo) || typeof m.ref !== 'string') return;
        responde(Object.assign({ type: 's_editor_marco', marco: { tipo: m.tipo, ref: m.ref } }, Editor.marco(m.tipo, m.ref)));
        return;
    }
    // El rol puede cambiar con el juego en marcha (admins.json lo edita la app del mando): F10 pregunta.
    if (data.type === 'c_editor_soy_admin') {
        responde({ type: 's_editor_admin', admin: !!socket.token && Admins.esAdmin(ship.name) });
        return;
    }
    if (!socket.token || !Admins.esAdmin(ship.name)) {
        responde({ type: 's_editor_result', ok: false, motivo: 'no_eres_admin', op: data.op || data.type });
        return;
    }
    const autor = ship.name;
    let r = null;
    switch (data.type) {
        case 'c_editor_op':
            r = Editor.opera(autor, data);
            break;
        case 'c_editor_deshacer':
            r = Editor.deshace(autor);
            break;
        case 'c_editor_rehacer':
            r = Editor.rehace(autor);
            break;
        case 'c_editor_punto_restaura':
            r = Editor.restauraPunto(autor, data.id);
            if (r.ok) console.log(`[EDITOR] ${autor} restaura el punto ${data.id}`);
            break;
        case 'c_editor_punto_crea':
            r = Editor.creaPunto(autor, data.nombre);
            if (r.ok) console.log(`[EDITOR] ${autor} crea el punto ${r.id}`);
            break;
        case 'c_editor_puntos':
            r = { ok: true };
            break;
        default:
            return;
    }
    responde({ type: 's_editor_result', ok: !!r.ok, motivo: r.motivo || '', op: data.op || data.type.slice(9),
        id: r.id || '', ids: r.ids || [], n: r.entrada ? r.entrada.n : 0, pedido: data.pedido || 0 });
    if (r.ok && r.entrada) editorDifunde(r.entrada);
    if (['c_editor_puntos', 'c_editor_punto_crea', 'c_editor_punto_restaura'].includes(data.type) || r.entrada) {
        responde({ type: 's_editor_puntos', puntos: Editor.puntos(), pila: Editor.pila(autor) });
    }
}

function landedCityOf(ship) {
    if (!ship.isLanded || !ship.landedOnId) return null;
    const planet = ships.get(ship.landedOnId);
    if (!planet || planet.entityType !== 'planet' || !planet.cities) return null;
    const dx = ship.x - planet.x, dy = ship.y - planet.y, dz = ship.z - planet.z;
    const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
    if (d < 0.001) return null;
    return Cities.cityAtDirection(planet.cities, dx / d, dy / d, dz / d,
        planet.radius || 7000);
}


/**
 * Donde esta parado el piloto, como direccion sobre su planeta.
 *
 * Sin `pedido`, el cliente no manda el sitio que quiere reclamar: manda que
 * quiere reclamar, y el sitio sale de footX/Y/Z, que es lo que el servidor ya
 * tiene y ya retransmite a los demas. Falsearlo no es imposible, pero no
 * es gratis: mover los pies es mover tambien el avatar que ven los
 * demas, asi que el que lo intente aparecera plantado donde dice estar.
 *
 * Se comprueba ademas que la distancia al centro se parezca al radio del
 * planeta. Sin eso, unas coordenadas absurdas -o simplemente viejas, de
 * otro planeta- se normalizarian igual y darian una direccion valida.
 */
// Hasta donde se puede elegir el sitio de la casa en la vista cenital, en metros
// desde los pies (ajuste casa_alcance_colocar; el cliente lo lee del mismo).
const ALCANCE_COLOCAR = 150;
function parcelaDelPiloto(ship, pedido) {
    if (!ship.isOnFoot) return { ok: false, motivo: 'no_estas_a_pie' };
    if (!ship.isLanded || !ship.landedOnId) return { ok: false, motivo: 'no_estas_posado' };

    const planet = ships.get(ship.landedOnId);
    if (!planet || planet.entityType !== 'planet') {
        return { ok: false, motivo: 'no_es_un_planeta' };
    }

    const dx = (ship.footX || 0) - planet.x;
    const dy = (ship.footY || 0) - planet.y;
    const dz = (ship.footZ || 0) - planet.z;
    const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
    const r = planet.radius || 7000;
    if (!(d > 0.001)) return { ok: false, motivo: 'posicion_invalida' };
    // Margen generoso: el relieve del planeta ya son cientos de
    // unidades, y una plataforma de ciudad levanta mas. Lo que esto
    // descarta es estar a miles de unidades, no estar en una loma.
    if (d < r * 0.9 || d > r * 1.1) return { ok: false, motivo: 'posicion_invalida' };

    const pie = { ok: true, motivo: '', planet, nx: dx / d, ny: dy / d, nz: dz / d, giro: 0 };
    // Con la vista cenital el cliente SI manda un punto (nx, ny, nz, direccion
    // desde el centro del planeta) y el giro de la casa. Se acepta solo cerca de
    // los pies: lo que se puede falsear es donde, dentro de ese alcance.
    if (!pedido || !['nx', 'ny', 'nz'].every((k) => Number.isFinite(Number(pedido[k])))) return pie;
    const tx = Number(pedido.nx), ty = Number(pedido.ny), tz = Number(pedido.nz);
    const tl = Math.sqrt(tx * tx + ty * ty + tz * tz);
    if (!(tl > 0.001)) return { ok: false, motivo: 'posicion_invalida' };
    const t = [tx / tl, ty / tl, tz / tl];
    const ang = Math.acos(Math.max(-1, Math.min(1, t[0] * pie.nx + t[1] * pie.ny + t[2] * pie.nz)));
    if (ang * r > Ajustes.valor('casa_alcance_colocar')) return { ok: false, motivo: 'demasiado_lejos' };
    return { ok: true, motivo: '', planet, nx: t[0], ny: t[1], nz: t[2], giro: Number(pedido.giro) || 0, elegido: true };
}


// `token` solo se usa para marcar cual de las viviendas es del que
// mira. NO viaja: paraCliente lo traduce a un booleano.
/**
 * Carga un sistema GENERADO (galaxia.js) si no lo esta: su definicion entra
 * en SOLAR_SYSTEMS -y desde ahi el bucle, el combate y los contratos lo
 * tratan como a cualquier otro- y se crean sus entidades. Queda apuntado como
 * visitado: al arrancar se vuelve a cargar, porque puede haber cosas guardadas
 * que apunten a el. Devuelve false si el id no es de ningun sistema.
 */
function cargaSistema(id) {
    if (SOLAR_SYSTEMS[id]) return true;
    const def = Galaxia.definicion(id);
    if (!def) return false;
    const t0 = Date.now();
    SOLAR_SYSTEMS[id] = def;
    initSistema(id);
    Generador.olvida(id);
    Galaxia.anotaVisitado(id);
    // Los contratos guardan en cache los puestos de todos los sistemas, y el
    // catalogo del mundo (app de eventos, radio) se escribio al arrancar.
    JuegoContratos.invalidaMundo();
    JuegoEventos.refrescaCatalogo();
    console.log(`[GALAXIA] cargado ${id}: ${def.name}, ${def.entities.length} entidades en ${Date.now() - t0} ms`);
    return true;
}

function citiesForSystem(systemId, token) {
    const out = {};
    for (const ent of ships.values()) {
        if (ent.systemId !== systemId || ent.entityType !== 'planet') continue;
        out[ent.id] = {
            cities: ent.cities || [],
            deposits: (ent.deposits || []).map(Yacimientos.paraCliente),
            cardumenes: Cardumenes.bancosDe(ent).map(Cardumenes.paraCliente),
            pois: ent.pois || [],
            // Con las terminales de viajeros detras (tipo 'terminal': sin carga).
            puestos: (ent.puestos || []).concat(ent.terminales || []).map(Puestos.paraCliente),
            // Cambian (se mudan al limpiarse): llegan tambien sueltas en s_bases.
            bases: (ent.bases || []).map(BasesMundo.paraCliente),
            // Los circuitos de carreras: fijos (el plano entero, ~10 KB cada uno).
            circuitos: (ent.circuitos || []).map(CarrerasMundo.paraCliente),
            // Las maravillas (maravillas.js): fijas, 1-3 por planeta.
            maravillas: ent.maravillas || [],
            // Las cuevas (cuevas.js): fijas, 2-3 por planeta; su estado (tolmo, cofre) va en s_cueva_estado.
            cuevas: (ent.cuevas || []).map(Cuevas.paraCliente),
            // Dato FIJO, como las ciudades: va aqui y no en el tick de
            // 10 Hz. Cuando alguien construye se manda su casa suelta.
            houses: (ent.houses || []).map(c => Viviendas.paraCliente(c, token)),
            // Solo los planetas generados (receta_planeta.js). Fijo, como
            // todo lo de aqui.
            ...(ent.perfil ? { perfil: ent.perfil } : {}),
        };
    }
    return out;
}


/**
 * Los planetas de un sistema, listos para rodeo.js: centro y dos radios
 * -el de suelo, con margen de terreno, y el de vuelo alto para arquear
 * por encima sin rozar la atmosfera-. Generaliza a CUALQUIER planeta del
 * sistema la misma idea que ya usaba la flota civil para su propio
 * evento: la curvatura y la aproximacion del piloto no conocian ningun
 * planeta salvo el que fuera su propio destino, y por eso atravesaban por
 * el centro cualquier otro que se cruzara de camino.
 *
 * El margen de suelo NO es el mismo que el de la flota civil
 * (radio+400): esas naves nunca van en curvatura, asi que rozar la
 * atmosfera no les afecta. Un jugador en curvatura si -"entrar en
 * atmosfera cancela la curvatura", mas abajo-, y el radio de rodeo tiene
 * que quedar CLARAMENTE por fuera de esa zona o el rodeo mismo dispara la
 * cancelacion justo en el tramo tangente, donde mas cerca pasa. Con el
 * margen corto medido en un banco de verdad: unos 250 kmh de curvatura
 * se convertian en 17 kmh de vuelo normal a mitad de maniobra porque la
 * reentrada cortaba el salto en cuanto el rodeo rozaba su propio limite.
 */
function planetasDeSistema(systemId) {
    const out = [];
    for (const ent of ships.values()) {
        if (ent.systemId !== systemId || ent.entityType !== 'planet') continue;
        const radio = ent.radius || 7000;
        if (radio > Terrain.RELIEVE_RADIO) {
            // PLANETA GRANDE: se rodea por ENCIMA del aire de vuelo (el
            // relieve mas alto, ~1,8 km, mas ATMO_CEILING). Con el suelo de
            // los pequeños, el ultimo tramo recto hacia una ciudad lejana se
            // hundia en la atmosfera -en 200 km de radio una cuerda de 50 km
            // baja 1,6 km- y la reentrada cancelaba la curvatura. Asi se
            // llega por arriba y se baja en vertical sobre el destino.
            const aire = radio + Terrain.H_MAX * Terrain.amplitud(radio) + ATMO_CEILING + 300;
            out.push({ centro: { x: ent.x, y: ent.y, z: ent.z }, radioSuelo: aire, radioAlto: aire + 4000 });
            continue;
        }
        out.push({
            centro: { x: ent.x, y: ent.y, z: ent.z },
            radioSuelo: radio + ATMOSPHERE_THICKNESS + Ajustes.valor('curvatura_margen_orbita') + 200,
            radioAlto: radio + ATMOSPHERE_THICKNESS + Ajustes.valor('curvatura_margen_orbita') + 5000,
        });
    }
    return out;
}

// Los trozos de juego/ reciben aqui lo que usan del servidor y de los demas trozos.
// Lo del servidor va por nombre; lo que se reasigna, con get/set para leerlo en el
// momento. Lo de los trozos se lee siempre del modulo (sus valores pueden cambiar).
const ctx = {
    ATMOSPHERE_THICKNESS, ATMO_CEILING, Yacimientos, difundeYacimientos, Cardumenes, difundeCardumenes, Salvamento, difundeSalvamento, Admins, Almacen, Armas, Attitude, Batalla, Bodegas, Buzon,
    CARGA_NOTICIABLE, CLIMB_ACCEL_RATE, Cajas, CargaFisica, Cities, Contratos, DT,
    DURACION_CRIMINAL_MS, DURACION_RESTOS_NPC_MS, DecoNave, DecoTienda, Decoracion, Director,
    Disparos, Economy, Editor, Empresas, EstacionIA, EstacionPeligros, Estaciones, Eventos,
    FLY_DEADZONE, FLY_PITCH_RATE, FLY_ROLL_RATE, FLY_SPACE_SPEED, FLY_SPEED_LERP,
    FLY_THROTTLE_ACCEL, FLY_VTOL, FLY_YAW_RATE, Facciones, Flota, GROUND_FRICTION, HangarC, IANave,
    IFCS, Inventario, LANDING_ARM_ALTITUDE, LANDING_CLEARANCE, LANDING_DECEL_RATE,
    LANDING_MIN_SPEED, LANDING_RANGE, LANDING_SPEED_LIMIT, Lift, MINERIA_POR_PULSO,
    MINERIA_PULSO_S, MINING_CAP_RESERVE,
    Mercado, Metro, Misiles, Motores, Naves, NpcAI, Objetos, PENDIENTE_REF, PESO_ACELERACION,
    PESO_FRENADA, PESO_GIRO_ATMO, PESO_GIRO_ESPACIO, PESO_PENDIENTE_ALTITUD,
    PESO_PENDIENTE_VELOCIDAD, PESO_TOPE_ATMOSFERA, PESO_VTOL, Persist, Puestos,
    RESPAWN_ARMOR_FRACTION, RESPAWN_HULL_FRACTION, RESPAWN_SECONDS, RESPAWN_SPREAD, Radio,
    Refineria, Reputacion, Rodeo, Ropa, SEGURIDAD_ALTA, SOLAR_SYSTEMS, TICK_RATE, TOUCHDOWN_ALTITUDE, Terrain,
    Viviendas, WARP_ORBIT_MARGIN, avisaMineriaDetenida, broadcastEventToSystem, cargoUsed,
    catalogoDeLaCiudad, catalogoDeNavesDeLaCiudad, citiesForSystem, ciudadPorId, createPasajero,
    createShip, disparosEnVuelo, editorMensaje, expulsaPasajerosDe, getGroundRadius, historialPos,
    landedCityOf, misilesEnVuelo, nombreAtuendo, numFinito, parcelaDelPiloto, planetasDeSistema,
    preciosDeCiudad, preciosDeLaCiudad, sendToPlayer, ships, stationOfSystem, wss, cargaSistema,
    get nextPasajeroId() { return nextPasajeroId; }, set nextPasajeroId(v) { nextPasajeroId = v; },
    get nextPlayerId() { return nextPlayerId; }, set nextPlayerId(v) { nextPlayerId = v; },
};
for (const trozo of TROZOS) {
    for (const k of Object.keys(trozo)) {
        if (k === 'conecta' || k === 'arranca') continue;
        if (k in ctx) throw new Error('nombre repetido entre trozos: ' + k);
        Object.defineProperty(ctx, k, { get: () => trozo[k], enumerable: true });
    }
}
for (const trozo of TROZOS) trozo.conecta(ctx);

Yacimientos.carga();
// Los lotes de recurso (lotes.js): se guarda lo gastado cada pocos segundos.
require('./lotes.js').arranca();
// El almacen de cada hangar de ciudad: que nave de que piloto esta guardada donde (data/hangares.json).
HangarC.arranca();
BasesMundo.carga();
CarrerasMundo.carga();
initSystemEntities();
// Los sistemas generados que alguien ya visito: puede haber pilotos, cajas,
// casas o contratos que apunten a ellos.
for (const id of Galaxia.visitados()) cargaSistema(id);
// El de inicio, siempre: ahi nace todo piloto.
cargaSistema(Galaxia.SISTEMA_INICIO);
// Abre la puerta: solo ahora, con el mundo cargado (el sistema de inicio tarda
// ~10 s). Antes se abria al principio y el que llegaba en ese rato conectaba y
// se quedaba colgado sin respuesta hasta que acababa la carga.
// NAVES_HOST=127.0.0.1 en el servidor de la nube: solo cloudflared, que corre
// al lado, puede entrar; sin ella escucha en todas las interfaces, como siempre.
const HOST = process.env.NAVES_HOST || undefined;
servidorHttp.listen(PORT, HOST);
console.log(`[Servidor MMO Espacial 3D - Red Estelar & Minería EVE] Escuchando en ws://${HOST || 'localhost'}:${PORT}`);
Yacimientos.guarda();
BasesMundo.guarda();
CarrerasMundo.guarda();
Persist.carga();
Mercado.carga();

JuegoEventos.arranca();
JuegoViajeros.arranca();

// LAS AYUDAS AL PILOTO NUEVO (novato.js). Los momentos de la IA de a bordo le
// llegan por su oyente (juego/eventos.js, IANave.inicia).
Novato.inicia({
    envia: (id, mensaje) => sendToPlayer(id, mensaje),
    ia: (s, momento) => IANave.guia(s, momento),
    seguridadDe: (sys) => (SOLAR_SYSTEMS[sys] && SOLAR_SYSTEMS[sys].security !== undefined ? SOLAR_SYSTEMS[sys].security : 1),
    sistemas: () => SOLAR_SYSTEMS,
    ships,
    bancosDe: (planeta) => Cardumenes.bancosDe(planeta),
    estrellasCerca: (id) => {
        const e = Galaxia.estrellaDe(id);
        if (!e) return [];
        return Galaxia.estrellasCerca(e.x, e.y, 12).filter((s) => s.id !== id)
            .map((s) => ({ id: s.id, nombre: s.nombre || s.id, al: Math.round(Math.hypot(s.x - e.x, s.y - e.y) * 10) / 10 }))
            .sort((a, b) => a.al - b.al);
    },
    tieneGaseoso: (id) => Galaxia.tieneGaseoso(id),
    tokenDeNombre: (n) => Persist.tokenDeNombre(n),
    naveDeToken: (tok) => {
        for (const s of ships.values()) if (!s.isNPC && s.token === tok && (s.entityType || 'ship') === 'ship') return s;
        return null;
    },
    fichaDe: (tok) => Persist.cargaFicha(tok),
    anota: (s) => { if (s.token) Persist.anotaFicha(s.token, s); },
    guardaDisco: () => Persist.guardaEnDisco(),
});

// YACIMIENTOS: los agotados se reponen en otro sitio, lejos de todo piloto,
// y los que cambiaron se cuentan al sistema. Se guardan si algo cambio.
function pilotosSobre(planeta) {
    const r = planeta.radius || 7000;
    const out = [];
    for (const s of ships.values()) {
        if (s.isNPC || s.systemId !== planeta.systemId) continue;
        if (s.entityType && s.entityType !== 'ship') continue;
        for (const [x, y, z] of [[s.x, s.y, s.z], [s.footX, s.footY, s.footZ]]) {
            if (x === undefined) continue;
            const dx = x - planeta.x, dy = y - planeta.y, dz = z - planeta.z;
            const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
            if (d > 0.001 && d < r * 1.6) out.push([dx / d, dy / d, dz / d]);
        }
    }
    return out;
}
function difundeYacimientos(planeta) {
    broadcastEventToSystem(planeta.systemId, {
        type: 's_yacimientos',
        planetId: planeta.id,
        deposits: (planeta.deposits || []).map(Yacimientos.paraCliente),
    });
}
setInterval(() => {
    const planetas = [...ships.values()].filter((e) => e.entityType === 'planet' && e.deposits);
    for (const p of Yacimientos.repone(planetas, pilotosSobre, Date.now())) {
        console.log('[YACIMIENTOS] nace uno nuevo en ' + p.name);
        difundeYacimientos(p);
    }
    // Los cristales recogidos que vuelven a brotar (prospeccion.js).
    for (const p of planetas) {
        let cambio = false;
        for (const y of p.deposits) if (Prospeccion.rebrota(y, Date.now())) cambio = true;
        if (cambio) { Yacimientos.marcaSucio(); difundeYacimientos(p); }
    }
    Yacimientos.guarda();
}, 5000);

// BASES DEL DESIERTO: las limpias se van al cumplir su plazo y las
// pendientes nacen en otro sitio, lejos de los pilotos. Se cuenta al
// sistema la lista entera del planeta que cambio.
function difundeBases(planeta) {
    broadcastEventToSystem(planeta.systemId, {
        type: 's_bases',
        planetId: planeta.id,
        bases: (planeta.bases || []).map(BasesMundo.paraCliente),
    });
}
/**
 * El rumor de una base nueva: donde, mas o menos. No se da el sitio: la
 * ciudad mas cercana y a cuantos km (redondeado), que es lo que se oye en
 * la radio. El sitio exacto lo enseña el radar al acercarse.
 */
function rumorBase(planeta, b) {
    const R = planeta.radius || 7000;
    let mejor = null;
    for (const c of planeta.cities || []) {
        const dot = Math.max(-1, Math.min(1, c.nx * b.nx + c.ny * b.ny + c.nz * b.nz));
        const d = Math.acos(dot) * R;
        if (!mejor || d < mejor.d) mejor = { c, d };
    }
    const plano = BasesMundo.plano(b);
    const quien = plano.faccionNombre || 'Una facción';
    const donde = mejor ? `a unos ${Math.max(1, Math.round(mejor.d / 1000))} km de ${mejor.c.name || mejor.c.nombre || 'una ciudad'}`
        : 'lejos de las ciudades';
    // 'Kaisu', no '🏜️ Kaisu (Cañón del Colorado 7km)'.
    const nombre = String(planeta.name || 'el desierto').replace(/^[^\p{L}]+/u, '').replace(/\s*\(.*\)\s*$/, '');
    return `🏜 ${quien} instala una base fortificada en ${nombre}, ${donde}. Antiaéreos activos: aterrice lejos.`;
}

setInterval(() => {
    const planetas = [...ships.values()].filter((e) => e.entityType === 'planet' && e.bases);
    const { idas, nuevas } = BasesMundo.tick(planetas, Date.now(), pilotosSobre);
    const tocados = new Set();
    for (const b of idas) {
        console.log('[BASES] se muda ' + b.id);
        tocados.add(b.planetId);
        // Quien siguiera dentro, fuera: ya no hay base.
        for (const s of ships.values()) {
            if (b.interior && s.enEstacion === b.interior.id) JuegoEstaciones.saleDeEstacion(s, 'desmantelada', false);
        }
        JuegoBases.olvidaBase(b.id);
    }
    for (const b of nuevas) {
        console.log('[BASES] nace ' + b.id + ' (' + b.arquetipo + ')');
        tocados.add(b.planetId);
        const planeta = ships.get(b.planetId);
        if (!planeta) continue;
        const texto = rumorBase(planeta, b);
        console.log('[BASES] ' + texto);
        broadcastEventToSystem(planeta.systemId, { type: 's_base_noticia', baseId: b.id, planetId: b.planetId, texto });
        for (const s of ships.values()) {
            if (!s.isNPC && s.token && s.systemId === planeta.systemId) IANave.evento(s, 'base_nueva');
        }
    }
    for (const p of planetas) if (tocados.has(p.id)) difundeBases(p);
    BasesMundo.guarda();
}, Number(process.env.NAVES_BASES_TICK_MS) || 30000);

// ANTIAEREOS de las bases (antiaereo.js): cuatro veces por segundo, en cada
// planeta con bases y alguien en su sistema, cada base mira las naves de
// jugadores que tiene cerca, avisa y lanza. Los misiles vuelan y pegan por
// el camino de siempre (misilesEnVuelo, avanzaMisiles en combate.js).
const _estadoAntiaereo = new Map();   // base.id -> estado de antiaereo.tick
setInterval(() => {
    const ahora = Date.now();
    const conGente = sistemasConGente();
    for (const planeta of ships.values()) {
        if (planeta.entityType !== 'planet' || !planeta.bases || !planeta.bases.length) continue;
        if (!conGente.has(planeta.systemId)) continue;
        const naves = [];
        for (const s of ships.values()) {
            if (s.isNPC || !s.token || s.systemId !== planeta.systemId || s.isDestroyed || s.guardada) continue;
            if (s.entityType && s.entityType !== 'ship') continue;
            naves.push(s);
        }
        if (!naves.length) continue;
        for (const base of planeta.bases) {
            const plano = BasesMundo.plano(base);
            const cand = [];
            for (const s of naves) {
                const rel = Antiaereo.relativa(base, { x: s.x - planeta.x, y: s.y - planeta.y, z: s.z - planeta.z });
                if (rel.dist > Ajustes.valor('antiaereo_aviso') + 500) continue;
                cand.push({ nave: s, rel, posada: !!s.isLanded });
            }
            if (!cand.length) continue;
            if (!_estadoAntiaereo.has(base.id)) _estadoAntiaereo.set(base.id, {});
            const prefijo = 'sam:' + base.id + ':';
            const enAire = (id) => {
                let n = 0;
                for (const m of misilesEnVuelo.values()) if (m.objetivoId === id && m.atacanteId.startsWith(prefijo)) n++;
                return n;
            };
            const r = Antiaereo.tick(_estadoAntiaereo.get(base.id), plano.vls, cand, ahora, enAire);
            for (const a of r.avisos) {
                IANave.evento(a.nave, a.nivel === 'fuego' ? 'antiaereo_fuego' : 'zona_antiaerea');
                sendToPlayer(a.nave.id, { type: 's_base_aviso', baseId: base.id, nivel: a.nivel,
                    texto: a.nivel === 'fuego'
                        ? '⚠ FUEGO ANTIAÉREO — ' + plano.nombre + ': salga de la zona'
                        : '⚠ Zona antiaérea: ' + plano.nombre + ' a ' + (Ajustes.valor('antiaereo_aviso') / 1000).toFixed(1) + ' km. Aterrice lejos.' });
            }
            for (const l of r.lanzar) {
                const lz = Antiaereo.lanzador(base, planeta, l.vls, planeta.systemId);
                const m = Misiles.lanza(lz, l.nave, Antiaereo.MISIL_SAM);
                misilesEnVuelo.set(m.id, m);
                broadcastEventToSystem(planeta.systemId, {
                    type: 's_missile_launched', id: m.id, attackerId: m.atacanteId, targetId: m.objetivoId,
                    x: m.x, y: m.y, z: m.z, vx: m.vx, vy: m.vy, vz: m.vz, semilla: m.semilla,
                    baseId: base.id, vls: l.vls.id,
                });
                IANave.misil(null, l.nave);
            }
        }
    }
}, 250);

// CARDUMENES: nadan cada segundo; cada cinco se cuenta a los sistemas donde
// se ven (con rumbo y velocidad, el cliente los mueve entre medias), y los
// agotados se reponen lejos de los pilotos.
function difundeCardumenes(planeta) {
    broadcastEventToSystem(planeta.systemId, {
        type: 's_cardumenes',
        planetId: planeta.id,
        bancos: Cardumenes.bancosDe(planeta).map(Cardumenes.paraCliente),
    });
}
let _cardumenesTic = 0;
setInterval(() => {
    const planetas = [...ships.values()].filter((e) => e.entityType === 'planet' && e.cardumenes);
    for (const p of planetas) Cardumenes.mueve(p, 1.0);
    for (const p of Cardumenes.repone(planetas, pilotosSobre, Date.now())) {
        console.log('[CARDUMENES] nace un banco nuevo en ' + p.name);
    }
    if (++_cardumenesTic % 5 === 0) {
        // Solo a los sistemas con alguien: el resto no lo ve nadie.
        const conGente = new Set([...ships.values()].filter((s) => !s.isNPC && s.token).map((s) => s.systemId));
        for (const p of planetas) if (conGente.has(p.systemId)) difundeCardumenes(p);
    }
}, 1000);

// SALVAMENTO (salvamento.js): naufragios, pecios y alijos en el mar. Cada
// medio minuto caducan los vencidos y a veces nace uno; cada quince
// segundos se cuenta la lista a los sistemas con alguien (asi le llega
// tambien al que acaba de entrar), y la noticia al nacer.
function difundeSalvamento(systemId) {
    const planetas = [...ships.values()].filter((e) => e.entityType === 'planet' && e.systemId === systemId);
    broadcastEventToSystem(systemId, { type: 's_salvamento', incidentes: Salvamento.delSistema(planetas) });
}
function sistemasConGente() {
    return new Set([...ships.values()].filter((s) => !s.isNPC && s.token).map((s) => s.systemId));
}
// Hasta cuando se han mirado los episodios de clima acabados (Clima.siembraTras).
let _climaVisto = Date.now();
setInterval(() => {
    const ahora = Date.now();
    const planetas = [...ships.values()].filter((e) => e.entityType === 'planet' && !e.gaseoso && e.cities);
    const { nuevos, caducados } = Salvamento.tick(planetas, ahora);
    // Los finales de arco del director (director.js, pasos `tierra`): un
    // incidente de mas en el planeta del arco, con su causa delante, y la
    // radio lo cuenta.
    for (const x of JuegoEventos.tierraDelDirector(ahora)) {
        const pl = ships.get(x.planetaId);
        const inc = pl && !pl.gaseoso && pl.cities
            ? Salvamento.nace(pl, x.incidente, ahora, Math.random, { motivo: x.motivo, campana: x.campana }) : null;
        if (!inc) {
            console.log('[SALVAMENTO] el director pedia ' + x.incidente + ' en ' + x.planetaId + ' y no hubo sitio');
            continue;
        }
        nuevos.push(Salvamento.pon(inc));
        // Sin el icono, ni en la noticia ni en el nombre ("🌍 Kaisu (Planeta 80km)" -> "Kaisu").
        const nombre = String(pl.name || '').replace(/\s*\([^)]*\)\s*$/, '').replace(/^[^\p{L}\p{N}]+/u, '').trim();
        Radio.suceso('tierra', { texto: inc.texto.replace(/^[^\p{L}\p{N}]+/u, ''), planeta: nombre || 'el planeta' }, inc.id);
    }
    // Lo que dejan las tormentas de polvo y las ventiscas al acabar
    // (clima.js): restos o un zulo en esa comarca, aparte del tope normal.
    for (const inc of Clima.siembraTras(planetas, _climaVisto, ahora)) {
        nuevos.push(inc);
        const pl = ships.get(inc.planetId);
        const nombre = String((pl && pl.name) || '').replace(/\s*\([^)]*\)\s*$/, '').replace(/^[^\p{L}\p{N}]+/u, '').trim();
        Radio.suceso('tierra', { texto: inc.texto.replace(/^[^\p{L}\p{N}]+/u, ''), planeta: nombre || 'el planeta' }, inc.id);
    }
    _climaVisto = ahora;
    const tocados = new Set();
    for (const inc of nuevos) {
        console.log('[SALVAMENTO] ' + inc.texto);
        broadcastEventToSystem(inc.systemId, { type: 's_salvamento_noticia', id: inc.id, tipo: inc.tipo, texto: inc.texto });
        for (const s of ships.values()) {
            if (!s.isNPC && s.token && s.systemId === inc.systemId && inc.tipo === 'naufragio') IANave.evento(s, 'socorro_mar');
        }
        tocados.add(inc.systemId);
    }
    for (const inc of caducados) tocados.add(inc.systemId);
    for (const id of tocados) difundeSalvamento(id);
}, Number(process.env.NAVES_SALVAMENTO_TICK_MS) || 30000);
setInterval(() => {
    for (const id of sistemasConGente()) difundeSalvamento(id);
}, 15000);

// Autoguardado. Cada 20 segundos se anota el estado de todos los pilotos
// con token y se vuelca a disco una sola vez. Guardar en cada suceso
// -cada venta, cada mejora- seria mas exacto pero escribiria el archivo
// decenas de veces por minuto sin ganar nada: lo unico que se pierde con
// esta cadencia es lo hecho en los ultimos 20 segundos, y solo si el
// servidor se cae de golpe. Al desconectar se guarda igualmente.
const AUTOGUARDADO_MS = 20000;
setInterval(() => {
    let anotados = 0;
    for (const cliente of wss.clients) {
        if (!cliente.token || cliente.readyState !== 1) continue;
        const nave = ships.get(cliente.playerId);
        if (!nave) continue;
        Persist.anotaFicha(cliente.token, nave);
        anotados++;
    }
    if (anotados > 0) Persist.guardaEnDisco();
}, AUTOGUARDADO_MS);

// Y al cerrar el servidor a mano, que es como se reinicia en desarrollo.
for (const señal of ['SIGINT', 'SIGTERM']) {
    process.on(señal, () => {
        for (const cliente of wss.clients) {
            if (!cliente.token) continue;
            const nave = ships.get(cliente.playerId);
            if (nave) Persist.anotaFicha(cliente.token, nave);
            // Lo que este en un hangar de ciudad (posada, saliendo del almacen...) queda guardado en el.
            if (nave) HangarC.sale(nave);
        }
        Persist.guardaEnDisco();
        HangarC.guardaEnDisco(true);
        Yacimientos.guarda();
        BasesMundo.guarda(true);
        CarrerasMundo.guarda(true);
        console.log('[PERSISTENCIA] guardado al cerrar');
        process.exit(0);
    });
}

JuegoBucle.arranca();
// El cronometro del arbitro de rendimiento (tests/arbitro_rendimiento.js): solo con NAVES_CRONO=1.
require('./crono.js').arranca({ ships, wss });

// Los ajustes del mando (data/ajustes.json): si el admin cambia uno, se manda a todos al momento.
require('./ajustes.js').vigila((valores) => {
    const msg = JSON.stringify({ type: 's_ajustes', valores: valores });
    let n = 0;
    for (const cliente of wss.clients) {
        if (cliente.readyState !== 1) continue;
        cliente.send(msg);
        n++;
    }
    console.log('[AJUSTES] Cambiados desde el mando; enviados a ' + n + ' piloto(s).');
}, 2000);
// Y las tablas (naves, armas, precios...: ajustes_tablas.js), que se cambian dentro de la tabla de
// verdad. El perfil de vuelo de cada clase se guarda calculado: se tira, y a cada piloto se le
// manda el suyo otra vez para que su prediccion use los mismos numeros que el servidor.
require('./ajustes_tablas.js').vigila(() => {
    JuegoVuelo.perfilesIFCS.clear();
    for (const cliente of wss.clients) {
        if (cliente.readyState !== 1) continue;
        const nave = ships.get(cliente.playerId);
        if (!nave || nave.isNPC) continue;
        cliente.send(JSON.stringify({ type: 's_ifcs_perfil', shipModel: nave.shipModel || 'scout', perfil: JuegoVuelo.perfilIFCS(nave) }));
    }
    // Los precios de las libreas tambien pueden haber cambiado.
    const libreas = JSON.stringify({ type: 's_pintura_catalogo', libreas: require('./pinturas.js').catalogoParaCliente() });
    for (const cliente of wss.clients) if (cliente.readyState === 1) cliente.send(libreas);
}, 2000);


/**
 * Manda un mensaje a UN jugador. Hacia falta porque morir es un suceso
 * personal: `s_ship_destroyed` lo ve todo el sistema y sirve para que los
 * demas hagan desaparecer la nave, pero la cuenta atras y la reaparicion
 * solo le importan al muerto.
 */
function sendToPlayer(playerId, data) {
    const payload = JSON.stringify(data);
    for (const client of wss.clients) {
        if (client.readyState === 1 && client.playerId === playerId) {
            client.send(payload);
            return true;
        }
    }
    return false;
}


/**
 * Item 14.2: avisa al jugador de por que la mineria se detuvo o se esta
 * salteando pulsos. Cubre tambien los fallos que YA existian antes de
 * cobrar condensador -bodega llena, fuera de rango- y que hasta ahora
 * fallaban en silencio: sin este aviso, cobrar condensador solo haria
 * que la mineria rindiera menos sin que el jugador supiera por que.
 */
function avisaMineriaDetenida(ship, motivo) {
    if (ship.isNPC) return;
    if (motivo === 'bodega_llena') IANave.evento(ship, 'bodega_llena');
    else if (motivo === 'sin_condensador') IANave.evento(ship, 'condensador');
    sendToPlayer(ship.id, { type: 's_mining_halted', motivo });
}


/** Estacion del sistema. Hay exactamente una por sistema. */
function stationOfSystem(systemId) {
    for (const ent of ships.values()) {
        if (ent.systemId === systemId && ent.entityType === 'station') return ent;
    }
    return null;
}

JuegoEstaciones.arranca();
JuegoBases.arranca();
JuegoCuevas.arranca();
JuegoContratos.arranca();

function broadcastEventToSystem(systemId, data) {
    const payload = JSON.stringify(data);
    for (const client of wss.clients) {
        if (client.readyState === 1 && client.playerSystemId === systemId) {
            client.send(payload);
        }
    }
}
JuegoConexiones.arranca();
JuegoSalto.arranca();
