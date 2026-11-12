/**
 * EL BUCLE DE SIMULACION: diez veces por segundo mueve, vuela, mina, pelea y manda el estado.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 */

let ctx;
let Yacimientos, difundeYacimientos, Cardumenes, difundeCardumenes, ATMOSPHERE_THICKNESS, ATMO_CEILING, Attitude, Batalla, CLIMB_ACCEL_RATE, Cities, DT, Economy,
    Eventos, FLY_DEADZONE, FLY_PITCH_RATE, FLY_ROLL_RATE, FLY_SPACE_SPEED,
    FLY_SPEED_LERP, FLY_THROTTLE_ACCEL, FLY_VTOL, FLY_YAW_RATE, Facciones, Flota, GROUND_FRICTION,
    HangarC, IANave, LANDING_CLEARANCE, LANDING_DECEL_RATE, LANDING_MIN_SPEED, LANDING_SPEED_LIMIT,
    Lift, MINERIA_POR_PULSO, MINERIA_PULSO_S,
    MINING_CAP_RESERVE, Misiles, Motores, NpcAI, PENDIENTE_REF, PESO_ACELERACION, PESO_FRENADA,
    PESO_GIRO_ATMO, PESO_GIRO_ESPACIO, PESO_PENDIENTE_ALTITUD, PESO_PENDIENTE_VELOCIDAD,
    PESO_TOPE_ATMOSFERA, PESO_VTOL, Puestos, Rodeo, SOLAR_SYSTEMS, TICK_RATE, TOUCHDOWN_ALTITUDE,
    Terrain, agrede, aplicaDanio, avanzaDisparos, avanzaMisiles, avisaMineriaDetenida,
    broadcastEventToSystem, cargoUsed, catalogoDeLaCiudad, catalogoDeNavesDeLaCiudad, createShip,
    cross3, disparaNpc, expulsaPasajerosDe, findPlanetForFlight, findPlanetToLand, findPlanetUnder,
    getGroundRadius, golpeDeAterrizaje, jugadores, lanzaMisilNpc, misilesDe, navesDeFlota, norm3,
    paraClienteIFCS, peligrosDeTodos, planetasDeSistema, preciosDeLaCiudad, resuelveMuerte,
    rotateAround, safeOrbitRadius, ships, sincronizaBatallas, sitiosDe, syncHeadingFromAngles,
    tickRefineria, volarIFCS, mataJugador, ABordo;

// Los sistemas de a bordo (sistemas_nave/): escudo, condensador, torreta, drones.
const Sistemas = require('../sistemas_nave');
const Ajustes = require('../ajustes');
// La torre de control (server/torre/): un modulo unico, como el hangar.
const Torre = require('../torre/index.js');
const Combustible = require('../combustible.js');
const Salvamento = require('../salvamento.js');
const Comarcas = require('../comarcas.js');
const Mar = require('../mar.js');
const Novato = require('../novato');
const Reputacion = require('../reputacion.js');
const Gas = require('../gas.js');
const Lotes = require('../lotes.js');
const DecoMejorasEstado = require('../deco_mejoras.js');
const Pinturas = require('../pinturas.js');
const Torretas = require('../torretas.js');
const Emboscadas = require('../emboscadas.js');
const Clima = require('../clima.js');
const Viento = require('../viento.js');
const IFCSmod = require('../ifcs.js');
const BasesMundo = require('../bases_mundo.js');
// El cronometro del arbitro de rendimiento (NAVES_CRONO=1; apagado no hace nada).
const Crono = require('../crono.js');

/**
 * La primera vez que la bodega recibe unidades de un lote, se le dice al
 * piloto de cual: nombre, atributos y lo que paga la ciudad por su pureza.
 */
function avisaLote(ship, r, como) {
    if (!r || !r.nuevo || !r.lote || !ship || ship.isNPC || !ctx) return;
    ctx.sendToPlayer(ship.id, { type: 's_lote_aviso', como, lote: Lotes.resumen(r.lote),
        factor: Math.round(Lotes.factorPrecio(r.lote.attr) * 100) / 100 });
}
const Formacion = require('../formacion.js');
const PilotoVisible = require('../piloto_visible.js');

function conecta(c) {
    ctx = c;
    ({ Yacimientos, difundeYacimientos, Cardumenes, difundeCardumenes, ATMOSPHERE_THICKNESS, ATMO_CEILING, Attitude, Batalla, CLIMB_ACCEL_RATE, Cities, DT,
    Economy, Eventos, FLY_DEADZONE, FLY_PITCH_RATE, FLY_ROLL_RATE, FLY_SPACE_SPEED,
    FLY_SPEED_LERP, FLY_THROTTLE_ACCEL, FLY_VTOL, FLY_YAW_RATE, Facciones, Flota, GROUND_FRICTION,
    HangarC, IANave, LANDING_CLEARANCE, LANDING_DECEL_RATE, LANDING_MIN_SPEED, LANDING_SPEED_LIMIT,
    Lift, MINERIA_POR_PULSO, MINERIA_PULSO_S,
    MINING_CAP_RESERVE, Misiles, Motores, NpcAI, PENDIENTE_REF, PESO_ACELERACION, PESO_FRENADA,
    PESO_GIRO_ATMO, PESO_GIRO_ESPACIO, PESO_PENDIENTE_ALTITUD, PESO_PENDIENTE_VELOCIDAD,
    PESO_TOPE_ATMOSFERA, PESO_VTOL, Puestos, Rodeo, SOLAR_SYSTEMS, TICK_RATE, TOUCHDOWN_ALTITUDE,
    Terrain, agrede, aplicaDanio, avanzaDisparos, avanzaMisiles, avisaMineriaDetenida,
    broadcastEventToSystem, cargoUsed, catalogoDeLaCiudad, catalogoDeNavesDeLaCiudad, createShip,
    cross3, disparaNpc, expulsaPasajerosDe, findPlanetForFlight, findPlanetToLand, findPlanetUnder,
    getGroundRadius, golpeDeAterrizaje, jugadores, lanzaMisilNpc, misilesDe, navesDeFlota, norm3,
    paraClienteIFCS, peligrosDeTodos, planetasDeSistema, preciosDeLaCiudad, resuelveMuerte,
    rotateAround, safeOrbitRadius, ships, sincronizaBatallas, sitiosDe, syncHeadingFromAngles,
    tickRefineria, volarIFCS, mataJugador, ABordo } = ctx);
}

// La pesca: lo que pide el bloque 1c del bucle.
// La red cuelga de un cable: se pesca por encima de las olas (que llegan a
// ~11 m), no rozandolas. El cliente dibuja el cable con este largo.
const PESCA_ALTURA = 25;       // m sobre el agua, como mucho
// (Los bancos de prueba lo bajan con NAVES_PESCA_VEL_MIN para pescar quietos.)
const PESCA_VEL_MIN = process.env.NAVES_PESCA_VEL_MIN !== undefined ? Number(process.env.NAVES_PESCA_VEL_MIN) : 15;
const PESCA_VEL_MAX = 45;      // m/s: mas rapido, la red se rompe
// Amarizar golpea menos que posarse en roca (el agua cede).
const AMARIZAJE_BLANDO = 0.6;
// Lo rapido que la plataforma del hangar lleva al centro del pozo una nave posada algo desviada (m/s).
const HANGAR_CENTRADO_MS = 12;
const PESCA_PULSO_S = Number(process.env.NAVES_PESCA_PULSO_S) || 1.5;
// Al pairo: amarizada y casi parada sobre el banco, la red se echa a mano.
// Mas lento y la mitad por tiron, pero sin tener que pilotar.
const PESCA_PAIRO_VEL = 4;     // m/s, como mucho
const PESCA_PAIRO_PULSO_S = 4;
// Salirse del banco (o de la altura o la velocidad) un momento no tira lo
// que llevaba el tiron: el contador espera esto antes de volver a cero.
const PESCA_GRACIA_S = 3;

// Lo que da la torreta dorsal (el laser fijado), de 0 a 1. Un NPC, siempre 1.
function torretaFx(ship) {
    const fx = Sistemas.fxDe(ship);
    return fx ? fx.armas.torreta : 1;
}

// El ritmo del laser de mineria con los drones como esten: a medias, a medio
// ritmo; sin drones, nunca (y se avisa una vez).
function pulsoMineria(ship) {
    const base = ship.miningPulsoS || Ajustes.valor('mineria_pulso_s');
    const fx = Sistemas.fxDe(ship);
    if (!fx) return base;
    if (fx.mineria <= 0) {
        if (!ship._avisoDrones) { avisaMineriaDetenida(ship, 'drones_averiados'); ship._avisoDrones = true; }
        return Infinity;
    }
    ship._avisoDrones = false;
    return base / fx.mineria;
}

// El arranque de emergencia del reactor (sistemas_nave/): se avisa al piloto
// mientras cuenta y cuando salta.
function avisaEmergencia(ship) {
    const r = Sistemas.de(ship);
    if (!r.emergencia) { ship._emergenciaAvisada = null; return; }
    const fase = r.emergencia === 'arrancado' ? 'arrancado' : 'contando';
    if (ship._emergenciaAvisada === fase) return;
    ship._emergenciaAvisada = fase;
    ctx.sendToPlayer(ship.id, { type: 's_sistemas', estado: Sistemas.paraCliente(ship) });
    IANave.evento(ship, fase === 'arrancado' ? 'arranque_emergencia_hecho' : 'arranque_emergencia');
}

// Una reparacion a pie (fase 3) que termina o se interrumpe.
function avanzaReparacion(ship) {
    // La nave que se repara: la propia, o la del compañero en la que se esta
    // de visita (mientras su pasajero siga dentro).
    const idNave = ship._reparando.nave;
    let nave = ship;
    if (idNave) {
        const p = ships.get(ship._reparando.pasajero);
        nave = p && p.insideShipId === idNave ? ships.get(idNave) : null;
    }
    const r = Sistemas.avanzaReparacion(ship, Date.now(), nave);
    if (!r) return;
    const ajena = idNave ? { nave: idNave } : {};
    if (r.hecha) {
        ctx.sendToPlayer(ship.id, Object.assign({ type: 's_sistema_reparado', trabajo: r.hecha, gastados: r.gastados,
            estado: Sistemas.paraCliente(nave) }, ajena));
        IANave.evento(nave, 'reparado');
        if (nave !== ship) {
            // Al dueño: quien le ha reparado que, y su estado nuevo.
            ctx.sendToPlayer(nave.id, { type: 's_sistema_reparado', trabajo: r.hecha, por: ship.name, estado: Sistemas.paraCliente(nave) });
        }
        console.log(`[SISTEMAS] ${ship.name} reparo ${r.hecha.nombre}${nave !== ship ? ' en la nave de ' + nave.name : ''} (${r.gastados.join(', ') || 'sin componentes'})`);
    } else {
        ctx.sendToPlayer(ship.id, Object.assign({ type: 's_sistema_reparando', ok: false, motivo: r.motivo, trabajo: r.cancelada, faltan: r.faltan }, ajena));
    }
}

function lerpAngle(fromDeg, toDeg, weight) {
    let diff = (toDeg - fromDeg) % 360;
    if (diff < -180) diff += 360;
    if (diff > 180) diff -= 360;
    return fromDeg + diff * Math.min(1, weight);
}

function lerpVal(from, to, weight) {
    return from + (to - from) * Math.min(1, Math.max(0, weight));
}

/** La fase del hangar de una nave para el cliente: {hangarFase, hangarT0}. */
function hangarParaCliente(ship) {
    if (!ship.landedCityId || ship.isNPC) return { hangarFase: '', hangarT0: 0 };
    const hp = HangarC.paraNave(ship.landedCityId, ship, Date.now());
    return { hangarFase: hp.fase, hangarT0: hp.t0 };
}

function arranca() {
    setInterval(() => {
        Crono.empiezaTick();
        Formacion.nuevoTick();
        // Pasajeros cuya anfitriona se ha ido (desconectada, destruida, en otro sistema).
        ABordo.huerfanos();
        // Los hangares: las naves que acaban de bajar al almacen desaparecen del mundo, y las que se han pedido
        // vuelven a aparecer (ver hangar_ciudad.js).
        for (const su of HangarC.tick(Date.now())) {
            const n = ships.get(su.naveId);
            if (!n) continue;
            if (su.tipo === 'guardada') {
                n.guardada = true;
                // Quien iba de visita baja a la bahia, y si venia de otro sitio su nave queda guardada en
                // este mismo almacen (juego/a_bordo.js).
                ABordo.alGuardar(n, su.ciudadId);
                expulsaPasajerosDe(n.id, 'guardada');
                console.log(`[HANGAR] la nave de ${n.name} queda guardada en ${su.ciudadId}`);
            } else if (su.tipo === 'sacada') {
                n.guardada = false;
                console.log(`[HANGAR] la nave de ${n.name} sale del almacen de ${su.ciudadId}`);
            }
        }

        // Una plataforma no se queda retenida por una nave que ya vuela.
        for (const su of HangarC.sueltaHuerfanas((id) => ships.get(id) || null)) {
            console.log(`[HANGAR] plataforma de ${su.ciudadId} liberada: ${su.naveId} ya no esta en ella`);
        }
        // Quien pidio aterrizar y quedo en la cola de la boca del hangar: en cuanto le toca, baja solo. Si el
        // piloto toca los mandos (conexiones.js) o tarda demasiado, se olvida.
        {
            const ahoraC = Date.now();
            for (const n of ships.values()) {
                const ca = n.colaAterrizaje;
                if (!ca || n.isNPC) continue;
                if (n.isLanded || n.isDestroyed || ahoraC - ca.desde > 5 * 60 * 1000
                        || Math.hypot(n.x - ca.x, n.y - ca.y, n.z - ca.z) > 4000) {
                    n.colaAterrizaje = null;
                    continue;
                }
                if (!HangarC.reserva(ca.ciudadId, n, ahoraC).ok) continue;
                n.colaAterrizaje = null;
                n.targetX = ca.x; n.targetY = ca.y; n.targetZ = ca.z;
                n.isNavigating = false;
                n.isWarping = false;
                n.isMining = false;
                n.landingMode = true;
                n.followTargetId = null;
                Formacion.termina(n);
                console.log(`[APROXIMACION] ${n.name} tiene turno en la boca de ${ca.ciudadId}: baja`);
            }
        }

        // Actualizar Inteligencia Artificial de NPCs Piratas y Guardias en todo el mapa
        Crono.marca('hangar_cola');
        NpcAI.updateAllNpcs(ships, broadcastEventToSystem, lanzaMisilNpc, disparaNpc, resuelveMuerte, opcionesNpc());
        // Emboscadas en ruta y patrullas de las guaridas (emboscadas.js), una vez por segundo.
        Crono.marca('npc_ia');
        if (++_ticsAire >= TICK_RATE) { _ticsAire = 0; tickPiratasAire(Date.now()); }
        // Las torretas de la Laborer, en manos de la IA de a bordo (torretas.js).
        tickTorretas(Date.now());
        // La IA de a bordo mira como ha cambiado cada nave (despegues, daños,
        // quien te fija). Va a su ritmo: cada cuarto de segundo.
        Crono.marca('piratas_torretas');
        IANave.tick(Date.now(), ships);
        Crono.marca('ia_nave');
        // Las ayudas al novato: horas de juego, proteccion y avisos (una vez por segundo).
        Novato.tick(Date.now(), ships);
        Crono.marca('novato');
        // La torre de cada ciudad: contacto, autorizaciones, espera y salida.
        Torre.tick(Date.now(), ships);

        // La flota civil de los eventos: mineros y cargueros. Va en el bucle
        // de simulacion y no en el reloj de eventos porque esto es movimiento
        // -diez veces por segundo-, no cambios de estado del mundo.
        Crono.marca('torre');
        sincronizaBatallas(Date.now());

        Flota.actualiza({
            ahora: Date.now(),
            dt: DT,
            eventos: ctx.eventos,
            peligros: peligrosDeTodos(Date.now()),
            naves: ships,
            flota: navesDeFlota(),
            jugadores: jugadores(),
            sitiosDe: sitiosDe,
            crea: (id, nombre, sistema) => {
                const n = createShip(id, nombre, sistema);
                ships.set(id, n);
                return n;
            },
            borra: (id) => { ships.delete(id); },
            // El mismo aviso que manda el laser del jugador: el cliente ya
            // sabe dibujarlo, y asi se ve picar a la flota.
            pulso: (nave, roca, cuanto) => {
                broadcastEventToSystem(nave.systemId, {
                    type: 's_mining_pulse',
                    minerId: nave.id,
                    asteroidId: roca.id,
                    oreType: roca.oreType,
                    extracted: cuanto,
                    remainingOre: roca.oreAmount,
                    cargoUsed: 0,
                    cargoCapacity: 0,
                });
            },
            descarga: (nave, ev, cuanto, contra) => {
                console.log('[FLOTA] ' + nave.name + ' descarga ' + cuanto
                    + 'u de ' + nave.recursoNpc
                    + (contra > 0 ? ' (' + contra + 'u cubren escasez)' : '')
                    + ' | queda del evento: ' + Eventos.restante(ev) + 'u');
            },
        });

        Crono.marca('batallas_flota');
        avanzaMisiles();
        avanzaDisparos();
        Crono.marca('misiles_disparos');

        for (const [sysId] of Object.entries(SOLAR_SYSTEMS)) {
            const worldUpdate = [];
            // Una vez por sistema y no una vez por nave: son cuatro sistemas,
            // no hace falta recalcularlo para cada piloto y cada NPC.
            const planetasSistema = planetasDeSistema(sysId);

            for (const [id, ship] of ships.entries()) {
                Crono.marca('naves_otros');
                if (ship.isDestroyed || ship.systemId !== sysId) continue;
                Formacion.marca(ship);

                // Un pasajero es una entidad de mentira: no vuela, no dispara,
                // no mina. Solo lleva una posicion a pie (mismos campos foot*
                // que un piloto propio) dentro de una nave AJENA aterrizada.
                // Se salta TODA la simulacion de abajo -que es de vuelo y
                // combate- y va directo al paquete que se manda al cliente.
                if (ship.entityType === 'pasajero') {
                    worldUpdate.push({
                        id: ship.id,
                        name: ship.name,
                        systemId: ship.systemId,
                        entityType: 'pasajero',
                        insideShipId: ship.insideShipId,
                        // De quien es (su cliente no se pinta a si mismo) y su
                        // ultimo gesto, [id, contador] (c_gesto).
                        dueno: ship.dueno || '',
                        gesto: ship.gestoId ? [ship.gestoId, ship.gestoN || 0] : undefined,
                        footLuz: ship.footLuz ? 1 : undefined,
                        footCab: ship.footLuz ? Number((ship.footCab || 0).toFixed(2)) : undefined,
                        isOnFoot: true,
                        footX: Number((ship.footX || 0).toFixed(2)),
                        footY: Number((ship.footY || 0).toFixed(2)),
                        footZ: Number((ship.footZ || 0).toFixed(2)),
                        footHeadingX: Number((ship.footHeadingX || 0).toFixed(3)),
                        footHeadingY: Number((ship.footHeadingY || 0).toFixed(3)),
                        footHeadingZ: Number((ship.footHeadingZ != null ? ship.footHeadingZ : 1).toFixed(3)),
                        footUpX: Number((ship.footUpX || 0).toFixed(3)),
                        footUpY: Number((ship.footUpY != null ? ship.footUpY : 1).toFixed(3)),
                        footUpZ: Number((ship.footUpZ || 0).toFixed(3)),
                        footEscala: Number((ship.footEscala || 1).toFixed(3)),
                        footAtuendo: ship.footAtuendo || '',
                        footLook: ship.footLook || '',
                    });
                    continue;
                }

                // El contenedor de botin (contenedores.js): quieto, sin vida ni
                // combate. Solo se pinta y se fija; de quien es, en el nombre.
                if (ship.entityType === 'contenedor') {
                    worldUpdate.push({
                        id: ship.id, name: ship.name, systemId: ship.systemId, entityType: 'contenedor', isNPC: true,
                        x: Number(ship.x.toFixed(2)), y: Number(ship.y.toFixed(2)), z: Number(ship.z.toFixed(2)),
                        rotY: 0, rotX: 0, speed: 0, shield: 0, armor: 0, hull: 100, maxShield: 100, maxArmor: 100, maxHull: 100,
                        contenedorId: ship.contenedorId || '', dueño: ship.dueñoNombre || '',
                    });
                    continue;
                }

                // LA FLOTA CIVIL NO SE PILOTA DESDE AQUI.
                //
                // Un minero o un carguero de un evento los mueve
                // npc_flota.js, que les pone posicion, rumbo y velocidad en
                // cada tick. Todas las ramas de este bucle que escriben una de
                // esas tres cosas tienen que dejarlos en paz, o se pelean dos
                // pilotos por el mismo timon. Costo dos fallos que solo se
                // vieron con el juego en marcha: la rama de aterrizaje los daba
                // por posados sobre un casquete polar en bucle, y la de inercia
                // hacia que un minero de crucero 60 se moviese a 39 y dijese
                // ir a 21.
                const civil = !!ship.oficio;

                // 0. LA REFINERIA DE A BORDO (juego/cajas.js): suelta la
                // siguiente caja si esta hecha y la bandeja esta libre.
                if (ship.refineria && ship.token && !ship.isNPC) tickRefineria(ship);

                // 1. MODULO DE MINERÍA CONTINUA
                // La flota civil pica con su propio ritmo en npc_flota.js: si
                // entrase tambien aqui, cada unidad se extraeria dos veces.
                if (ship.isMining && ship.miningTargetId && !ship.oficio) {
                    const asteroid = ships.get(ship.miningTargetId);
                    if (!asteroid || asteroid.isDestroyed || asteroid.entityType !== 'asteroid' || asteroid.systemId !== ship.systemId) {
                        ship.isMining = false;
                        ship.miningTargetId = null;
                    } else {
                        const dist = Math.sqrt(Math.pow(ship.x - asteroid.x, 2) + Math.pow(ship.y - asteroid.y, 2) + Math.pow(ship.z - asteroid.z, 2));
                    
                        if (dist > 150.0) {
                            ship.isMining = false;
                            console.log(`[MINERIA] ${ship.name} fuera de alcance del asteroide (${dist.toFixed(1)}m > 150m)`);
                            avisaMineriaDetenida(ship, 'fuera_de_rango');
                        } else {
                            ship.miningTimer += DT;
                            // El ritmo lo pone el LASER DE LA NAVE, no la
                            // constante: ese es todo el efecto del modulo de
                            // mineria. La constante sigue siendo el valor de
                            // fabrica y el que usa una nave sin ficha.
                            if (ship.miningTimer >= pulsoMineria(ship)
                                && ship.capacitor - Math.round(Ajustes.valor('mineria_condensador_asteroide') * Ajustes.valor('mineria_pulso_s')) < Ajustes.valor('mineria_reserva')) {
                                // Item 14.2: no hay condensador para el pulso.
                                // Se SALTA, no se apaga el modulo -el timer se
                                // queda a tope y se reintenta cada tic hasta
                                // que la regeneracion abra hueco-, asi el
                                // ritmo cae solo al que permita el regen en
                                // vez de parar en seco.
                                if (!ship._avisoCapMineria) {
                                    avisaMineriaDetenida(ship, 'sin_condensador');
                                    ship._avisoCapMineria = true;
                                }
                            } else if (ship.miningTimer >= pulsoMineria(ship)) {
                                ship.miningTimer = 0;
                                ship.capacitor -= Math.round(Ajustes.valor('mineria_condensador_asteroide') * Ajustes.valor('mineria_pulso_s'));
                                ship._avisoCapMineria = false;

                                // Espacio ocupado. Se suma la bodega ENTERA:
                                // antes se listaban tres minerales a mano y el
                                // Agua Pesada del bioma glacial no contaba, asi
                                // que con la bodega llena de ella se podia seguir
                                // minando por encima de la capacidad.
                                const currentCargoUsed = cargoUsed(ship);
                            
                                // Lo que cabe se mide en UNIDADES, no en metros
                                // cubicos: una unidad ocupa 25, asi que
                                // restar volumenes y extraer esa cifra en
                                // unidades metia veinticinco veces mas
                                // mineral del que cabe.
                                const hueco = Economy.unitsThatFit(ship.cargoHold,
                                    ship.cargoCapacity);
                                if (hueco > 0 && asteroid.oreAmount > 0) {
                                    let extractAmount = Math.min(
                                        Ajustes.valor('mineria_por_pulso'), asteroid.oreAmount, hueco);
                                    // Si la roca es de un evento, lo que sale
                                    // se apunta en SU libro: el jugador pela
                                    // el cinturon igual que la flota, y el
                                    // precio se mueve por lo mismo. Ese apunte
                                    // es tambien lo que sobrevive a un
                                    // reinicio; sin el, reiniciar el servidor
                                    // rellenaba la veta.
                                    //
                                    // LOS RESTOS DE UNA BATALLA NO ENTRAN AQUI.
                                    // Un resto SI lleva `deEvento` -apunta a la
                                    // batalla, para que sincronizaEventos sepa
                                    // de donde viene-, pero el libro de una
                                    // batalla son cascos de nave en pie, no
                                    // mineral: no tiene sentido "extraer" de
                                    // el, y nunca se le puso un indiceVeta
                                    // porque no le corresponde ninguno. Sin
                                    // esta guarda, minar un resto llamaba a
                                    // extraeDeVeta con el indice a undefined,
                                    // que devolvia NaN, y ese NaN se colaba en
                                    // la bodega del jugador y de ahi al
                                    // guardado -null en el JSON para siempre-.
                                    // Un resto se agota solo, restando de su
                                    // propio oreAmount, como una roca normal.
                                    if (asteroid.deEvento && !asteroid.esResto) {
                                        const suyo = ctx.eventos.find(
                                            (e) => e.id === asteroid.deEvento);
                                        extractAmount = suyo
                                            ? Eventos.extraeDeVeta(suyo,
                                                asteroid.indiceVeta, extractAmount)
                                            : extractAmount;
                                        if (!(extractAmount > 0)) {
                                            // Descuadre: el libro dice que no
                                            // queda y la piedra decia que si.
                                            // Manda el libro. `!(x > 0)` coge
                                            // tambien un NaN que se hubiera
                                            // colado por cualquier otro camino.
                                            asteroid.oreAmount = 0;
                                            ship.isMining = false;
                                            extractAmount = 0;
                                        }
                                    }
                                    // Ultima red: nada que no sea un numero de
                                    // verdad llega a tocar ni la piedra ni la
                                    // bodega del jugador.
                                    if (!Number.isFinite(extractAmount)) extractAmount = 0;
                                    asteroid.oreAmount -= extractAmount;
                                
                                    const ore = asteroid.oreType || 'Feldespato';
                                    ship.cargoHold[ore] = (ship.cargoHold[ore] || 0) + extractAmount;
                                    if (extractAmount > 0) Novato.hito(ship, 'primer_mineral');
                                    // De que lote es (lotes.js): todo un cinturon de
                                    // evento es una misma veta; una roca suelta, la suya.
                                    if (extractAmount > 0) avisaLote(ship, Lotes.extrae(ship, ship.systemId, ore, extractAmount,
                                        'ast:' + (asteroid.deEvento && !asteroid.esResto ? asteroid.deEvento : asteroid.id),
                                        Date.now(), 'espacio'), 'minando');
                                
                                    console.log(`[MINERIA] ${ship.name} extrajo ${extractAmount}u de ${ore}! Bodega: ${currentCargoUsed + extractAmount}/${ship.cargoCapacity} m³`);

                                    broadcastEventToSystem(sysId, {
                                        type: 's_mining_pulse',
                                        minerId: ship.id,
                                        asteroidId: asteroid.id,
                                        oreType: ore,
                                        extracted: extractAmount,
                                        remainingOre: asteroid.oreAmount,
                                        cargoUsed: currentCargoUsed + extractAmount,
                                        cargoCapacity: ship.cargoCapacity
                                    });

                                    // Una veta de evento NO rebrota, y
                                    // tampoco se marca destruida: se queda de
                                    // piedra vacia hasta que nadie la mire, y
                                    // entonces sincronizaEventos la retira.
                                    // Marcarla destruida la sacaria del estado
                                    // del mundo en el tick siguiente, o sea la
                                    // haria esfumarse delante del que acaba de
                                    // picarla.
                                    if (asteroid.oreAmount <= 0 && asteroid.deEvento) {
                                        ship.isMining = false;
                                        console.log('[MINERIA] veta de '
                                            + asteroid.name + ' agotada');
                                    }
                                    // Si el asteroide se agota completamente
                                    else if (asteroid.oreAmount <= 0) {
                                        asteroid.isDestroyed = true;
                                        console.log(`[MINERIA] ¡Asteroide ${asteroid.name} completamente AGOTADO!`);
                                    
                                        // Respawn de asteroide tras 30 segundos
                                        setTimeout(() => {
                                            asteroid.isDestroyed = false;
                                            asteroid.oreAmount = asteroid.maxOre;
                                            console.log(`[RESPAWN] Asteroide ${asteroid.name} se ha regenerado.`);
                                        }, 30000);
                                    }
                                } else {
                                    ship.isMining = false;
                                    console.log(`[MINERIA] ${ship.name} Bodega de Carga LLENA (${currentCargoUsed}/${ship.cargoCapacity} m³)`);
                                    avisaMineriaDetenida(ship, 'bodega_llena');
                                }
                            }
                        }
                    }
                }

                // 1b. MÓDULO DE MINERÍA DE SUPERFICIE PLANETARIA POR BIOMA
                if (ship.isMiningPlanet && ship.planetMiningTargetId) {
                    const planet = ships.get(ship.planetMiningTargetId);
                    // Item 14.3: hace falta estar POSADO de verdad, no solo
                    // "dentro de atmosfera" -eso permitia picar a 599 m de
                    // altura, sobrevolando sin aterrizar nunca.
                    if (!planet || planet.systemId !== ship.systemId
                            || !ship.isLanded || ship.landedOnId !== planet.id) {
                        ship.isMiningPlanet = false;
                    } else {
                        ship.planetMiningTimer = (ship.planetMiningTimer || 0) + DT;
                        if (ship.planetMiningTimer >= pulsoMineria(ship)
                            && ship.capacitor - Math.round(Ajustes.valor('mineria_condensador_superficie') * Ajustes.valor('mineria_pulso_s')) < Ajustes.valor('mineria_reserva')) {
                            // Item 14.2: mismo salto de pulso que en el
                            // cinturon, pero con el coste mas alto de
                            // superficie -aqui es donde de verdad se nota:
                            // sin techo la superficie ganaba en todos los
                            // ejes a la vez.
                            if (!ship._avisoCapMineria) {
                                avisaMineriaDetenida(ship, 'sin_condensador');
                                ship._avisoCapMineria = true;
                            }
                        } else if (ship.planetMiningTimer >= pulsoMineria(ship)) {
                            ship.planetMiningTimer = 0;
                            ship.capacitor -= Math.round(Ajustes.valor('mineria_condensador_superficie') * Ajustes.valor('mineria_pulso_s'));
                            ship._avisoCapMineria = false;

                            // Item 14.3: sin catch-all. Oceano, Mar de Lava y
                            // encima de una ciudad no encajan en ningun bioma
                            // de roca -antes caian en el Feldespato por defecto
                            // de aqui abajo, y medio planeta daba mineral sin
                            // querer-. Sin veta, no hay nada que picar.
                            let ore = null;
                            if (ship.comarcaOre) ore = ship.comarcaOre;
                            else if (ship.currentBiome.includes("Volcánico")) ore = "Piroxeno";
                            else if (ship.currentBiome.includes("Glacial")) ore = "Agua Pesada";
                            else if (ship.currentBiome.includes("Desértico")) ore = "Corindón";
                            else if (ship.currentBiome.includes("Montañoso")) ore = "Feldespato";

                            // Comprobar si se encuentra posado sobre un
                            // Yacimiento Concentrado de Alta Riqueza. Va ANTES
                            // de comprobar si hay bioma valido: un yacimiento
                            // puede traer su propio mineral y anular el "sin
                            // veta" de un bioma que de otro modo no darria nada.
                            let richnessMult = 1.0;
                            let depositName = "";
                            let yac = null;
                            if (planet.deposits) {
                                const dx = ship.x - planet.x, dy = ship.y - planet.y, dz = ship.z - planet.z;
                                const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
                                if (d > 0.001) {
                                    const activeDep = Cities.depositAtDirection(planet.deposits, dx / d, dy / d, dz / d, planet.radius || 7000);
                                    if (activeDep) {
                                        yac = activeDep;
                                        richnessMult = activeDep.richness || 2.0;
                                        depositName = activeDep.name;
                                        ore = activeDep.oreType || ore;
                                    }
                                }
                            }

                            if (!ore) {
                                ship.isMiningPlanet = false;
                                console.log(`[MINERIA PLANETARIA] ${ship.name} sin yacimiento minable en "${ship.currentBiome}"`);
                                avisaMineriaDetenida(ship, 'sin_yacimiento');
                            } else {

                            // Igual que la mineria de asteroide: el hueco se
                            // cuenta en UNIDADES. Aqui ademas se sumaban las
                            // unidades como si fueran metros cubicos, que era
                            // la misma cuenta mal hecha por partida doble.
                            const currentCargoUsed = cargoUsed(ship);
                            const hueco = Economy.unitsThatFit(ship.cargoHold,
                                ship.cargoCapacity);

                            if (hueco > 0) {
                                // El yacimiento rico sigue dando mas, pero de
                                // una unidad base: es un multiplicador, no un
                                // atajo para llenar la bodega de un golpe.
                                const baseYield = Ajustes.valor('mineria_por_pulso');
                                let extractAmount = Math.min(
                                    Math.max(1, Math.round(baseYield * richnessMult)), hueco);
                                // Un yacimiento tiene fondo (yacimientos.js): no da
                                // mas de lo que le queda, y a cero desaparece.
                                let agotado = false;
                                if (yac) {
                                    extractAmount = Math.max(1, Math.min(extractAmount, yac.restante));
                                    agotado = Yacimientos.gasta(planet, yac, extractAmount, Date.now());
                                }
                                ship.cargoHold[ore] = (ship.cargoHold[ore] || 0) + extractAmount;
                                Novato.hito(ship, 'primer_mineral');
                                if (yac && yac.marino) Novato.hito(ship, 'primer_mar');
                                avisaLote(ship, Lotes.extrae(ship, ship.systemId, ore, extractAmount,
                                    'yac:' + (yac ? yac.id : planet.id + ':' + ore), Date.now(), planet.id), 'minando');

                                console.log(`[MINERIA PLANETARIA] ${ship.name} extrajo ${extractAmount}u de ${ore} ${depositName ? `(Yacimiento Rico: ${depositName} x${richnessMult})` : ''}! Bodega: ${currentCargoUsed + extractAmount}/${ship.cargoCapacity} m³`);

                                broadcastEventToSystem(sysId, {
                                    type: 's_planet_mining_pulse',
                                    minerId: ship.id,
                                    planetId: planet.id,
                                    biome: ship.currentBiome,
                                    oreType: ore,
                                    extracted: extractAmount,
                                    cargoUsed: currentCargoUsed + extractAmount,
                                    cargoCapacity: ship.cargoCapacity,
                                    // El yacimiento donde se mina, si hay: nombre,
                                    // riqueza y lo que le queda (0 = agotado).
                                    depositId: yac ? yac.id : '',
                                    depositName: depositName,
                                    richness: yac ? richnessMult : 1,
                                    restante: yac ? yac.restante : 0,
                                    cantidad: yac ? yac.cantidad : 0,
                                });
                                // La IA de a bordo: al empezar a sacar de un yacimiento
                                // (una vez por yacimiento) y al vaciarlo.
                                if (yac && ship._ultimoYac !== yac.id) {
                                    ship._ultimoYac = yac.id;
                                    if (!agotado) IANave.evento(ship, yac.marino ? 'yacimiento_marino' : 'yacimiento_encontrado');
                                }
                                if (agotado) {
                                    console.log(`[YACIMIENTOS] ${depositName} agotado en ${planet.name} por ${ship.name}`);
                                    difundeYacimientos(planet);
                                    IANave.evento(ship, 'yacimiento_agotado');
                                }
                            } else {
                                ship.isMiningPlanet = false;
                                console.log(`[MINERIA PLANETARIA] ${ship.name} bodega de carga llena!`);
                                avisaMineriaDetenida(ship, 'bodega_llena');
                            }
                            }
                        }
                    }
                }

                // 1c. PESCA (cardumenes.js): con la red, sobre un banco. O en
                // rasante (red colgando del cable, hasta PESCA_ALTURA) o al
                // pairo (amarizada y casi parada). La velocidad minima del
                // rasante esta por encima de la de posado (14 m/s) a
                // proposito, para que pescar no amarice la nave.
                //
                // `ship.pesca` es lo que enseña el SONAR de la cabina: por que
                // no se esta pescando, o que si. '' si no hay nada que decir.
                ship.pesca = '';
                if (ship.modRed > 0 && ship.token && !ship.isNPC && !ship.isOnFoot
                        && ship.currentBiome === 'Océano') {
                    const pairo = ship.isLanded && !!ship.amarizada;
                    let fallo = '';
                    if (pairo) {
                        if ((ship.speed || 0) > Ajustes.valor('pesca_pairo_vel')) fallo = 'rapido';
                    } else if (ship.isLanded) {
                        fallo = 'posada';
                    } else if ((ship.altitude || 0) > Ajustes.valor('pesca_altura')) {
                        fallo = 'alto';
                    } else if (ship.speed < Ajustes.valor('pesca_vel_min')) {
                        fallo = 'lento';
                    } else if (ship.speed > Ajustes.valor('pesca_vel_max')) {
                        fallo = 'rapido';
                    }
                    const planet = findPlanetUnder(ship);
                    let banco = null;
                    if (planet && planet.cardumenes) {
                        const dx = ship.x - planet.x, dy = ship.y - planet.y, dz = ship.z - planet.z;
                        const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
                        if (d > 0.001) banco = Cardumenes.bancoEn(planet, [dx / d, dy / d, dz / d]);
                    }
                    if (!banco && !fallo) fallo = 'fuera';
                    if (fallo) {
                        ship.pesca = fallo;
                        // Un momento fuera no tira el tiron que se llevaba.
                        ship.pescaFuera = (ship.pescaFuera || 0) + DT;
                        if (ship.pescaFuera > Ajustes.valor('pesca_gracia_s')) ship.pescaTimer = 0;
                    } else {
                        ship.pesca = pairo ? 'pairo' : 'pescando';
                        ship.pescaFuera = 0;
                        ship.pescaTimer = (ship.pescaTimer || 0) + DT;
                        if (ship.pescaTimer >= (pairo ? Ajustes.valor('pesca_pairo_pulso_s') : Ajustes.valor('pesca_pulso_s'))) {
                            ship.pescaTimer = 0;
                            const hueco = Economy.unitsThatFit(ship.cargoHold, ship.cargoCapacity);
                            if (hueco <= 0) {
                                if (!ship._avisoRedLlena) {
                                    avisaMineriaDetenida(ship, 'bodega_llena');
                                    ship._avisoRedLlena = true;
                                }
                            } else {
                                ship._avisoRedLlena = false;
                                const porTiron = pairo ? Math.max(1, Math.ceil(ship.modRed / 2)) : ship.modRed;
                                const n = Math.min(porTiron, hueco, banco.restante);
                                const agotado = Cardumenes.pesca(planet, banco, n, Date.now());
                                if (!ship.cargoHold) ship.cargoHold = {};
                                ship.cargoHold[banco.especie] = (ship.cargoHold[banco.especie] || 0) + n;
                                if (n > 0) Novato.hito(ship, 'primer_pez');
                                avisaLote(ship, Lotes.extrae(ship, ship.systemId, banco.especie, n, 'pez:' + planet.id + ':' + banco.id,
                                    Date.now(), planet.id), 'pescando');
                                broadcastEventToSystem(sysId, {
                                    type: 's_pesca_pulso',
                                    pescadorId: ship.id,
                                    planetId: planet.id,
                                    bancoId: banco.id,
                                    especie: banco.especie,
                                    extraida: n,
                                    restante: banco.restante,
                                    cantidad: banco.cantidad,
                                    cargoUsed: cargoUsed(ship),
                                    cargoCapacity: ship.cargoCapacity,
                                });
                                // La IA, al empezar con cada banco (una vez por banco).
                                if (ship._ultimoBanco !== banco.id) {
                                    ship._ultimoBanco = banco.id;
                                    if (!agotado) IANave.evento(ship, 'pesca_empieza');
                                }
                                if (agotado) {
                                    difundeCardumenes(planet);
                                    IANave.evento(ship, 'banco_agotado');
                                }
                            }
                        }
                        if (ship._avisoRedLlena) ship.pesca = 'llena';
                    }
                } else {
                    ship.pescaTimer = 0;
                    ship.pescaFuera = 0;
                }

                // 2. MODULO WARP DRIVE (Salto de Curvatura Directo 3D)
                if (ship.isWarping) {
                    const dx = ship.targetX - ship.x;
                    const dy = ship.targetY - ship.y;
                    const dz = ship.targetZ - ship.z;
                    const dist = Math.sqrt(dx * dx + dy * dy + dz * dz);

                    // CURVATURA LARGA (planetas de mas de 21 km): a 250 m/s fijos,
                    // cruzar medio Brumal Magna (600 km) eran 40 minutos. La nave
                    // va a una decima parte por segundo de lo que le falta -arranca
                    // a decenas de km/s y frena sola al acercarse- y solo los
                    // ultimos 3 km a la velocidad de siempre: de punta a punta del
                    // planeta, un par de minutos.
                    const vWarp = ship.warpLargo ? Math.max(ship.speed, (dist - 3000) * 0.1) : ship.speed;
                    const stepDist = vWarp * DT;
                    if (dist <= stepDist * 1.5) {
                        ship.isWarping = false;
                        ship.warpLargo = false;
                        ship.isNavigating = false;
                        // Un jugador sale de la curvatura PARADO, como de un salto
                        // cuantico: el IFCS arranca con la velocidad que traiga
                        // hacia el morro, y a media velocidad maxima se pasaba
                        // cientos de metros del destino frenando con los retros.
                        ship.speed = ship.isNPC ? ship.maxSpeed * 0.5 : 0;
                        if (!ship.isNPC) { ship.vx = 0; ship.vy = 0; ship.vz = 0; ship.ifcsVolando = false; }
                        ship.x = ship.targetX;
                        ship.y = ship.targetY;
                        ship.z = ship.targetZ;
                        console.log(`[WARP LLEGADA] ${ship.name} LLEGÓ A DESTINO: (${ship.x.toFixed(1)}, ${ship.y.toFixed(1)}, ${ship.z.toFixed(1)})`);
                    } else {
                        // El rumbo de VUELO puede desviarse para rodear un
                        // planeta de por medio -rodeo.js-, pero `dist` y la
                        // condicion de llegada de arriba siguen midiendose
                        // contra el destino real: rodear no es llegar.
                        const rumbo = Rodeo.evita(ship,
                            { x: ship.targetX, y: ship.targetY, z: ship.targetZ },
                            planetasSistema);
                        const rdx = rumbo.x - ship.x;
                        const rdy = rumbo.y - ship.y;
                        const rdz = rumbo.z - ship.z;
                        const rdist = Math.sqrt(rdx * rdx + rdy * rdy + rdz * rdz) || 1;
                        const dirX = rdx / rdist;
                        const dirY = rdy / rdist;
                        const dirZ = rdz / rdist;

                        ship.rotY = (Math.atan2(dirX, dirZ) * 180) / Math.PI;
                        const horizDist = Math.sqrt(rdx * rdx + rdz * rdz);
                        ship.rotX = (Math.atan2(rdy, Math.max(0.1, horizDist)) * 180) / Math.PI;

                        // Rodeando, nunca mas alla del punto al que se apunta: a
                        // decenas de km por tic la nave se saldria del arco.
                        const paso = Math.min(vWarp * DT, rdist);
                        ship.x += dirX * paso;
                        ship.y += dirY * paso;
                        ship.z += dirZ * paso;

                        if (Math.random() < 0.1) {
                            console.log(`[WARP TELEMETRIA] ${ship.name} pos: (${ship.x.toFixed(1)}, ${ship.y.toFixed(1)}, ${ship.z.toFixed(1)}) -> target: (${ship.targetX.toFixed(1)}, ${ship.targetY.toFixed(1)}, ${ship.targetZ.toFixed(1)}) | dist: ${dist.toFixed(1)}m | pitch: ${ship.rotX.toFixed(1)}° yaw: ${ship.rotY.toFixed(1)}°`);
                        }
                    }
                }
                // 3. VUELO EN FORMACION (formacion.js)
                //
                // Pegada al costado de la nave guia, copiando su rumbo, su
                // actitud y lo que se mueva, sea como sea que se mueva.
                else if (ship.formacionId) {
                    const rota = Formacion.paso(ship, ships.get(ship.formacionId), DT);
                    if (rota && !ship.isNPC) {
                        ctx.sendToPlayer(ship.id, { type: 's_formacion', estado: 'rota', motivo: rota });
                    }
                }
                else if (ship.followTargetId && ships.has(ship.followTargetId)) {
                    const targetShip = ships.get(ship.followTargetId);
                    if (targetShip.isDestroyed || targetShip.systemId !== ship.systemId) {
                        ship.followTargetId = null;
                    } else if (targetShip.entityType === 'planet') {
                        // Aproximarse al centro de un planeta es volar hacia su
                        // nucleo. El destino se lleva a una cota segura sobre
                        // la superficie, por la vertical de la nave.
                        const fdx = ship.x - targetShip.x;
                        const fdy = ship.y - targetShip.y;
                        const fdz = ship.z - targetShip.z;
                        const fd = Math.sqrt(fdx * fdx + fdy * fdy + fdz * fdz) || 1.0;
                        const r = safeOrbitRadius(ship, targetShip, 0.0);
                        ship.targetX = targetShip.x + (fdx / fd) * r;
                        ship.targetY = targetShip.y + (fdy / fd) * r;
                        ship.targetZ = targetShip.z + (fdz / fd) * r;
                        ship.isNavigating = true;
                    } else {
                        ship.targetX = targetShip.x;
                        ship.targetY = targetShip.y;
                        ship.targetZ = targetShip.z;
                        ship.isNavigating = true;
                    }
                }

                // 3a. VUELO MANUAL (siempre, salvo modos automaticos)
                //
                // La navegacion es manual por defecto, en el espacio y en
                // atmosfera. Solo orbitar, seguir y acercarse siguen siendo
                // automaticos, y cualquier entrada del piloto los cancela.
                //
                // Modelo arcade: la nave va donde apunta el morro. Sin
                // gravedad ni sustentacion, el mismo comportamiento arriba
                // y abajo; lo unico que cambia es el tope de velocidad.
                // --- MOTORES APAGADOS ---
                //
                // Con la nave apagada no hay nada que simular: ni gas, ni
                // navegacion, ni curvatura, ni ascensor. Se apaga estando
                // posada, asi que el bloque de contacto de mas abajo la
                // mantiene clavada y nivelada igual que a cualquier otra.
                // Posada y con los motores aun calentando, igual: sin esto el
                // gas manual la levantaba antes del 100 % (el [L] ya se
                // negaba, pero la W no pasa por c_takeoff). El ascensor del
                // hangar solo arranca con c_takeoff, que ya exige motores listos.
                const motoresFrios = Motores.apagada(ship)
                    || (ship.isLanded && !ship.isNPC && !Motores.listos(ship));
                if (motoresFrios) {
                    ship.targetSpeed = 0;
                    ship.speed = 0;
                    ship.vx = 0; ship.vy = 0; ship.vz = 0;
                    ship.isNavigating = false;
                    ship.isWarping = false;
                    ship.landingMode = false;
                    ship.climbMode = false;
                    ship.takeoffLift = 0;
                }

                // --- SUBIENDO EN EL ASCENSOR DEL HANGAR ---
                //
                // Mientras dura, la nave sigue POSADA y quieta: el bloque de
                // contacto de mas abajo la mantiene clavada y nivelada, y el
                // cliente la dibuja pegada a la plataforma, que sube. Al
                // acabar se suelta ya a la altura de la pista, sin salto.
                if (Lift.avanzaAscensor(ship, DT)) {
                    console.log(`[DESPEGUE] ${ship.name} sale del hangar`);
                }

                const autoMode = ship.isWarping || ship.formacionId
                    || ship.followTargetId || ship.landingMode || ship.climbMode
                    || ship.takeoffLift > 0 || motoresFrios || ship.isParked;
                // Y NO para la flota civil, que tiene su propio piloto.
                //
                // Esta linea es la tercera vez que el bucle intenta volar una
                // nave que ya vuela: sin la guarda, un minero entraba entero en
                // el modelo de vuelo manual del jugador -empuje, actitud,
                // limite de velocidad en atmosfera- porque no lleva ninguna de
                // las banderas de piloto automatico. El sintoma era que un
                // minero de crucero 60 decia ir a 21 (que es maxSpeed * 0.35,
                // el freno de aproximacion) y se movia a 35. Se vio con un
                // cliente de verdad midiendo lo que recorria entre dos estados
                // del mundo; ningun banco con un mundo de mentira podia verlo,
                // porque el mundo de mentira no tiene este bucle.
                ship.manualFlight = !autoMode && !civil;

                if (!ship.manualFlight) ship.ifcsVolando = false;

                if (ship.manualFlight && !ship.isNPC) {
                    volarIFCS(ship);
                } else if (ship.manualFlight && !ship.vueloPropio) {
                    // (Un NPC en combate de caza ya lo ha volado npc_ai.js en
                    // este tic, con su inercia: esta rama le pisaria la
                    // velocidad con el gas a cero.)
                    const planet = findPlanetForFlight(ship);
                    const inAir = planet !== null;

                    // Altitud sobre el terreno, para distinguir "cerca de un
                    // planeta" de "dentro de su atmosfera". El nivelado de
                    // alas y los propulsores usan lo primero; el limite de
                    // velocidad, lo segundo.
                    let flyAltitude = Infinity;
                    if (inAir) {
                        const pdx = ship.x - planet.x;
                        const pdy = ship.y - planet.y;
                        const pdz = ship.z - planet.z;
                        const pd = Math.sqrt(pdx * pdx + pdy * pdy + pdz * pdz) || 1.0;
                        flyAltitude = pd - getGroundRadius(planet,
                            pdx / pd, pdy / pd, pdz / pd);
                    }
                    const inAtmo = flyAltitude < ATMOSPHERE_THICKNESS;

                    // Item 14.1: cuanto pesa la carga en el manejo, AHORA
                    // MISMO -no una foto de al principio del vuelo-, para que
                    // vaciar la bodega se note en la misma maniobra.
                    const kCarga = ship.cargoCapacity > 0
                        ? Math.min(1, cargoUsed(ship) / ship.cargoCapacity) : 0;
                    const kCarga2 = kCarga * kCarga;
                    const pesoGiro = 1 - (inAtmo ? PESO_GIRO_ATMO : PESO_GIRO_ESPACIO) * kCarga2;
                    const pitchRateEff = Ajustes.valor('npc_giro_cabeceo') * pesoGiro;
                    const yawRateEff = Ajustes.valor('npc_giro_guinada') * pesoGiro;
                    const rollRateEff = Ajustes.valor('npc_giro_alabeo') * pesoGiro;
                    const throttleAccelEff = Ajustes.valor('npc_aceleracion') * (1 - PESO_ACELERACION * kCarga2);
                    const speedLerpEff = FLY_SPEED_LERP * (1 - PESO_FRENADA * kCarga2);
                    const atmoSpeedEff = Ajustes.valor('npc_velocidad') * Ajustes.valor('npc_factor_atmosfera') * (1 - PESO_TOPE_ATMOSFERA * kCarga2);
                    const vtolEff = FLY_VTOL * (1 - PESO_VTOL * kCarga2);

                    let fwd = norm3({ x: ship.headingX, y: ship.headingY, z: ship.headingZ });
                    let up = norm3({ x: ship.upX, y: ship.upY, z: ship.upZ });

                    // Ejes con zona muerta: por debajo del umbral se considera
                    // que el piloto ha soltado el mando.
                    const dz = (v) => (Math.abs(v) < FLY_DEADZONE ? 0 : v);
                    const inRoll = dz(ship.inRoll);
                    const inPitch = dz(ship.inPitch);
                    const inYaw = dz(ship.inYaw);

                    // --- Actitud: tres ejes propios de la nave ---
                    // La nave CONSERVA la actitud en la que se la deje, en
                    // atmosfera igual que en el espacio. Antes las alas se
                    // nivelaban solas con el horizonte al soltar los mandos,
                    // como la asistencia de vuelo de NMS; se quito a peticion
                    // del piloto: si suelta con 30 grados de alabeo, sigue
                    // con 30 grados.
                    if (inRoll !== 0) {
                        up = rotateAround(up, fwd,
                            (-inRoll * rollRateEff * DT * Math.PI) / 180);
                    }

                    let right = norm3(cross3(fwd, up));

                    if (inPitch !== 0) {
                        const a = (inPitch * pitchRateEff * DT * Math.PI) / 180;
                        fwd = rotateAround(fwd, right, a);
                        up = rotateAround(up, right, a);
                    }
                    // Igual que con el alabeo: el morro se queda donde se
                    // deje. Ojo con la consecuencia, que es real: sin
                    // gravedad ni sustentacion, volar "recto" cerca de un
                    // planeta es una linea recta sobre una superficie curva,
                    // asi que la altura baja sola. Cerca del suelo hay que
                    // corregir de vez en cuando.
                    if (inYaw !== 0) {
                        const a = (-inYaw * yawRateEff * DT * Math.PI) / 180;
                        fwd = rotateAround(fwd, up, a);
                    }

                    // Reortonormalizar: los giros sucesivos acumulan error.
                    fwd = norm3(fwd);
                    right = norm3(cross3(fwd, up));
                    up = norm3(cross3(right, fwd));

                    ship.headingX = fwd.x; ship.headingY = fwd.y; ship.headingZ = fwd.z;
                    ship.upX = up.x; ship.upY = up.y; ship.upZ = up.z;

                    // --- Gas: fija una velocidad objetivo (adelante y marcha atrás) ---
                    const topSpeed = inAtmo ? atmoSpeedEff : Ajustes.valor('npc_velocidad');
                    const minSpeed = inAtmo ? -atmoSpeedEff * 0.5 : -Ajustes.valor('npc_velocidad') * 0.5;

                    if (ship.fullStop) {
                        if (ship.targetSpeed > 0) {
                            ship.targetSpeed = Math.max(0, ship.targetSpeed - throttleAccelEff * 1.8 * DT);
                        } else if (ship.targetSpeed < 0) {
                            ship.targetSpeed = Math.min(0, ship.targetSpeed + throttleAccelEff * 1.8 * DT);
                        }
                        if (Math.abs(ship.targetSpeed) < 1.0) {
                            ship.targetSpeed = 0;
                            ship.speed = 0;
                            ship.fullStop = false;
                        }
                    } else {
                        ship.targetSpeed = Math.max(minSpeed, Math.min(topSpeed,
                            (ship.targetSpeed || 0) + ship.inThrottle * throttleAccelEff * DT));
                    }

                    const lerpK = Math.min(1, speedLerpEff * DT);
                    ship.speed += (ship.targetSpeed - ship.speed) * lerpK;
                    if (Math.abs(ship.speed) < 0.05) ship.speed = 0;

                    // Desplazamiento: la nave va donde apunta el morro.
                    let mvx = fwd.x * ship.speed;
                    let mvy = fwd.y * ship.speed;
                    let mvz = fwd.z * ship.speed;

                    // Propulsores verticales, solo cerca de un planeta: son
                    // los que permiten posarse sin necesidad de pista.
                    if (inAir && ship.inLift !== 0) {
                        const lu = norm3({
                            x: ship.x - planet.x, y: ship.y - planet.y, z: ship.z - planet.z });
                        const vt = ship.inLift * vtolEff;
                        mvx += lu.x * vt; mvy += lu.y * vt; mvz += lu.z * vt;
                    }

                    ship.vx = mvx; ship.vy = mvy; ship.vz = mvz;
                    ship.x += mvx * DT;
                    ship.y += mvy * DT;
                    ship.z += mvz * DT;

                    // Angulos para orientar la malla en el cliente.
                    ship.rotY = (Math.atan2(fwd.x, fwd.z) * 180) / Math.PI;
                    const horiz = Math.sqrt(fwd.x * fwd.x + fwd.z * fwd.z);
                    ship.rotX = (Math.atan2(fwd.y, Math.max(0.001, horiz)) * 180) / Math.PI;

                    if (inAir) {
                        const lu2 = norm3({
                            x: ship.x - planet.x, y: ship.y - planet.y, z: ship.z - planet.z });
                        const hr = norm3(cross3(fwd, lu2));
                        ship.rotZ = (Math.atan2(
                            up.x * hr.x + up.y * hr.y + up.z * hr.z,
                            up.x * lu2.x + up.y * lu2.y + up.z * lu2.z) * 180) / Math.PI;
                    } else {
                        ship.rotZ = 0;
                    }

                    ship.isNavigating = false;
                    ship.stalling = false;
                }

                // 3b. ASCENSO DE DESPEGUE
                //
                // Simetrico al descenso: la navegacion general no consigue
                // apuntar hacia arriba a 0.9 grados/s y el ascenso se
                // eternizaba. Se sube por radio hasta salir de la atmosfera.
                if (ship.climbMode && !ship.manualFlight) {
                    const planet = findPlanetUnder(ship);
                    if (!planet) {
                        // Fuera de la atmosfera: se recupera el vuelo normal.
                        ship.climbMode = false;
                        ship.isNavigating = false;
                    } else {
                        const dx = ship.x - planet.x;
                        const dy = ship.y - planet.y;
                        const dz = ship.z - planet.z;
                        const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
                        const nx = dx / d, ny = dy / d, nz = dz / d;

                        // Acelera al separarse del suelo, como en un despegue real.
                        const floor = getGroundRadius(planet, nx, ny, nz);
                        const alt = d - floor;
                        const desired = Math.min(ship.maxSpeed,
                            Ajustes.valor('auto_aterrizaje_minima') + alt * Ajustes.valor('despegue_ganancia'));

                        const nd = d + desired * DT;
                        ship.x = planet.x + nx * nd;
                        ship.y = planet.y + ny * nd;
                        ship.z = planet.z + nz * nd;
                        ship.speed = desired;
                        ship.isNavigating = false;
                        ship.rotX = lerpVal(ship.rotX || 0, 22.0, 2.0 * DT);
                    }
                }

                // 3c. ALINEACIÓN Y DESCENSO AUTOMÁTICO DE ATERRIZAJE
                //
                // Fase 1: La nave se desplaza y alinea horizontalmente sobre el centro exacto
                // de la plataforma a 15 metros de altura. Pausa de 0.8s a 15m.
                // Fase 2: Descenso vertical fino desde 15m hasta la cubierta.
                if (ship.landingMode && !ship.manualFlight) {
                    const planet = findPlanetUnder(ship);
                    if (!planet) {
                        ship.landingMode = false;
                        ship.landingPhase = 0;
                    } else {
                        const dx = ship.x - planet.x;
                        const dy = ship.y - planet.y;
                        const dz = ship.z - planet.z;
                        const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
                        const nx = dx / d, ny = dy / d, nz = dz / d;

                        const city = Cities.townAtDirection(planet.cities, nx, ny, nz, planet.radius || 7000.0);
                        let targetNX = nx, targetNY = ny, targetNZ = nz;
                        if (city) {
                            targetNX = city.nx;
                            targetNY = city.ny;
                            targetNZ = city.nz;
                        }

                        const floor = getGroundRadius(planet, targetNX, targetNY, targetNZ);
                        const phase = ship.landingPhase || 1;

                        if (phase === 1) {
                            // --- FASE 1: CENTRADO HORIZONTAL Y DETENCIÓN A 15 METROS ---
                            const holdRadius = floor + 15.0;
                            const destX = planet.x + targetNX * holdRadius;
                            const destY = planet.y + targetNY * holdRadius;
                            const destZ = planet.z + targetNZ * holdRadius;

                            const pdx = destX - ship.x;
                            const pdy = destY - ship.y;
                            const pdz = destZ - ship.z;
                            const distToCenter = Math.sqrt(pdx * pdx + pdy * pdy + pdz * pdz);

                            if (distToCenter > 1.5) {
                                const moveSpeed = Math.min(ship.maxSpeed * 0.6, Math.max(10.0, distToCenter * 1.2));
                                const step = Math.min(distToCenter, moveSpeed * DT);
                                ship.x += (pdx / distToCenter) * step;
                                ship.y += (pdy / distToCenter) * step;
                                ship.z += (pdz / distToCenter) * step;
                                ship.speed = moveSpeed;

                                Attitude.levelToVertical(ship, targetNX, targetNY, targetNZ,
                                    Math.min(1.0, 3.0 * DT));
                            } else {
                                // En el centro exacto a 15m: retención y pausa antes de bajar
                                ship.x = destX;
                                ship.y = destY;
                                ship.z = destZ;
                                ship.speed = 0;
                                Attitude.levelToVertical(ship, targetNX, targetNY, targetNZ,
                                    Math.min(1.0, 5.0 * DT));

                                ship.landingHoldTimer = (ship.landingHoldTimer || 0) + DT;
                                if (ship.landingHoldTimer >= 0.8) {
                                    ship.landingPhase = 2;
                                }
                            }
                        } else {
                            // --- FASE 2: DESCENSO FINAL VERTICAL DESDE 15M ---
                            const alt = d - floor;
                            const desired = Math.max(Ajustes.valor('auto_aterrizaje_minima'),
                                Math.min(ship.maxSpeed * 0.35, alt * Ajustes.valor('auto_aterrizaje_frenada')));

                            const step = Math.min(desired * DT, Math.max(0.0, alt - LANDING_CLEARANCE));
                            const nd = d - step;

                            ship.x = planet.x + targetNX * nd;
                            ship.y = planet.y + targetNY * nd;
                            ship.z = planet.z + targetNZ * nd;
                            ship.speed = desired;
                            ship.isNavigating = false;

                            Attitude.levelToVertical(ship, targetNX, targetNY, targetNZ,
                                Math.min(1.0, 4.0 * DT));
                        }
                    }
                }

                // 4. NAVEGACIÓN VEC. 3D NORMAL
                if (ship.isNavigating && !ship.formacionId && !ship.isWarping && !ship.landingMode
                        && !ship.climbMode && !ship.manualFlight) {
                    const dx = ship.targetX - ship.x;
                    const dy = ship.targetY - ship.y;
                    const dz = ship.targetZ - ship.z;
                    const dist = Math.sqrt(dx * dx + dy * dy + dz * dz);

                    if (dist < 2.5 && !ship.followTargetId) {
                        ship.isNavigating = false;
                        ship.speed = Math.max(0, ship.speed - ship.acceleration * DT * 1.5);
                    } else {
                        // El rumbo hacia el que se gira puede desviarse para
                        // rodear un planeta -rodeo.js-, pero `dist` de arriba
                        // sigue midiendose contra el destino real: sin esto un
                        // objetivo al otro lado de un planeta se atravesaba
                        // por el centro en vez de bordearlo.
                        const rumbo = Rodeo.evita(ship,
                            { x: ship.targetX, y: ship.targetY, z: ship.targetZ },
                            planetasSistema);
                        const rdx = rumbo.x - ship.x;
                        const rdy = rumbo.y - ship.y;
                        const rdz = rumbo.z - ship.z;
                        const rdist = Math.sqrt(rdx * rdx + rdy * rdy + rdz * rdz) || 1;
                        const targetDirX = rdx / rdist;
                        const targetDirY = rdy / rdist;
                        const targetDirZ = rdz / rdist;

                        const targetYawRad = Math.atan2(targetDirX, targetDirZ);
                        const targetYawDeg = (targetYawRad * 180) / Math.PI;

                        const horizDist = Math.sqrt(rdx * rdx + rdz * rdz);
                        const targetPitchRad = Math.atan2(targetDirY, Math.max(0.1, horizDist));
                        const targetPitchDeg = (targetPitchRad * 180) / Math.PI;

                        ship.rotY = lerpAngle(ship.rotY, targetYawDeg, ship.turnSpeed * DT);
                        ship.rotX = lerpAngle(ship.rotX || 0, targetPitchDeg, ship.turnSpeed * DT);
                        ship.speed = Math.min(ship.maxSpeed, ship.speed + ship.acceleration * DT);

                        const currentYawRad = (ship.rotY * Math.PI) / 180;
                        const currentPitchRad = ((ship.rotX || 0) * Math.PI) / 180;
                        const cosPitch = Math.cos(currentPitchRad);

                        ship.vx = Math.sin(currentYawRad) * cosPitch * ship.speed;
                        ship.vy = Math.sin(currentPitchRad) * ship.speed;
                        ship.vz = Math.cos(currentYawRad) * cosPitch * ship.speed;

                        ship.x += ship.vx * DT;
                        ship.y += ship.vy * DT;
                        ship.z += ship.vz * DT;
                    }
                } else if (!ship.isNavigating && !ship.isWarping && ship.speed > 0
                        && !ship.landingMode && !ship.climbMode && !ship.manualFlight
                        && !civil && !ship.formacionId) {
                    // Inercia al soltar el mando. (La formacion ya ha movido
                    // la nave en formacion.js: aqui se moveria dos veces.)
                    //
                    // Tampoco para la flota civil. A un minero lo pilota
                    // npc_flota.js, que le pone la posicion Y la velocidad en
                    // cada tick: esta rama le sumaba encima un avance por su
                    // propia cuenta. Medido con un cliente de verdad, un minero
                    // de crucero 60 se movia a 39 u/s y decia ir a 21. Cualquier
                    // rama que escriba ship.speed o la posicion tiene que
                    // dejar en paz a quien ya tiene piloto.
                    //
                    // Le faltaban las guardas de aterrizaje y despegue, que la
                    // rama de navegacion de arriba si tiene. El descenso fija
                    // ship.speed cada tick para su propio perfil de frenado, y
                    // esta rama tomaba esa velocidad como avance hacia delante:
                    // la nave bajaba en radio mientras se deslizaba de lado.
                    // Medido soltandola sobre una plataforma urbana, se posaba
                    // 535 unidades mas alla, fuera de la ciudad entera.
                    ship.speed = Math.max(0, ship.speed - ship.acceleration * DT);
                    const currentYawRad = (ship.rotY * Math.PI) / 180;
                    const currentPitchRad = ((ship.rotX || 0) * Math.PI) / 180;
                    const cosPitch = Math.cos(currentPitchRad);

                    ship.x += Math.sin(currentYawRad) * cosPitch * ship.speed * DT;
                    ship.y += Math.sin(currentPitchRad) * ship.speed * DT;
                    ship.z += Math.cos(currentYawRad) * cosPitch * ship.speed * DT;
                }


                // 4b. ATMOSFERA, TERRENO Y ATERRIZAJE
                //
                // La altitud se mide sobre el terreno real bajo la nave, no
                // sobre el radio nominal: en una cordillera de 260 unidades
                // ambos valores se diferencian en toda la altura de la montaña.
                Crono.marca('naves_vuelo');
                let nearPlanet = false;
                // Dentro de las nubes de un gaseoso (gas.js): el planeta y la
                // distancia al centro, para el bloque 4d. Null fuera.
                ship._gasEn = null;
                // La flota civil de los eventos NO entra aqui. Descarga en
                // vuelo estacionario sobre la plataforma, y sin esta guarda el
                // bucle la daba por posada en cuanto bajaba a dejar la carga
                // -y al tick siguiente por despegada, y otra vez, y otra. Se
                // vio en el registro del servidor de verdad: "se ha posado /
                // abandona" en bucle. Un minero no aterriza como un jugador
                // porque no es un jugador.
                for (const otherEnt of ships.values()) {
                    if (civil) break;
                    if (otherEnt.systemId !== ship.systemId || otherEnt.entityType !== 'planet') continue;

                    const dx = ship.x - otherEnt.x;
                    const dy = ship.y - otherEnt.y;
                    const dz = ship.z - otherEnt.z;
                    const distToCenter = Math.sqrt(dx * dx + dy * dy + dz * dz);
                    if (distToCenter <= 0.001) continue;

                    const planetRadius = otherEnt.radius || 7000.0;
                    const seed = otherEnt.terrainSeed || 0.0;
                    const seaLvl = otherEnt.seaLevel || 0.0;

                    const nx = dx / distToCenter;
                    const ny = dy / distToCenter;
                    const nz = dz / distToCenter;

                    // Dentro del radio de una plataforma urbana, el suelo
                    // posable NO es el terreno sino la cubierta de la ciudad.
                    // Sustituyendolo aqui, TODO lo que viene despues -altitud,
                    // contacto, rozamiento, despegue- sigue funcionando sin
                    // tocar una linea: la ciudad es simplemente otro suelo.
                    const padCity = Cities.cityAtDirection(otherEnt.cities, nx, ny, nz, planetRadius);
                    const surfaceFloor = getGroundRadius(otherEnt, nx, ny, nz);
                    const altitude = distToCenter - surfaceFloor;
                    // En un gaseoso el suelo de verdad es el fondo de presion,
                    // 1600 m por debajo de las nubes (gas.js). Para todo lo que
                    // NO es tocar fondo -altimetro, atmosfera, bioma- manda la
                    // capa de nubes que se ve: sobre ella se esta "a ras de
                    // suelo", y dentro, a altitud cero. Sobre la cubierta de una
                    // refineria, la cubierta.
                    const nubesR = otherEnt.gaseoso ? Gas.radioNubes(otherEnt) : 0;
                    const altVista = (otherEnt.gaseoso && !padCity) ? distToCenter - nubesR : altitude;
                    if (otherEnt.gaseoso && altVista < ATMO_CEILING) {
                        ship._gasEn = { planeta: otherEnt, prof: Math.max(0, nubesR - distToCenter) };
                    }

                    // La altitud se publica en todo el alcance de aterrizaje,
                    // no solo dentro de la atmosfera: volando en manual por
                    // encima de ella el piloto se quedaba sin altimetro.
                    if (altVista < ATMO_CEILING) {
                        nearPlanet = true;
                        ship.altitude = Math.max(0, Math.round(altVista));
                        ship.groundElevation = Math.round((otherEnt.gaseoso && !padCity ? nubesR : surfaceFloor) - planetRadius);
                    }

                    // Se asigna en ambos sentidos. Antes solo se ponia a
                    // verdadero aqui y a falso al salir del radio entero del
                    // planeta, asi que subiendo de 600 a 3200 la bandera se
                    // quedaba pegada y el HUD seguia diciendo "atmosfera".
                    //
                    // Pero SOLO el planeta bajo la nave: este bucle recorre todos
                    // los del sistema, y Jita tiene dos. Asignando sin condicion,
                    // Kaisu -el ultimo de la lista, a 40 km- ponia la bandera en
                    // falso en cada tick y sobre Jita Prime nunca se estaba en
                    // atmosfera: ni radar, ni HUD de vuelo, "ORBITA BAJA" a 45 m
                    // del suelo. Lejos de todo planeta la limpia `!nearPlanet`,
                    // mas abajo.
                    if (altVista < ATMO_CEILING) {
                        ship.isInAtmosphere = altVista < ATMOSPHERE_THICKNESS;
                    }

                    // La altitud sobre ESTE planeta, no la bandera: con la bandera
                    // ya puesta por Jita Prime, Kaisu entraba aqui tambien y
                    // pisaba el bioma y la ciudad cercana con los suyos.
                    if (altVista < ATMOSPHERE_THICKNESS) {

                        // Bioma por latitud y elevacion: coherente con lo que
                        // pinta el shader, que usa los mismos dos criterios.
                        const latitude = Math.abs(ny);
                        const elevNorm = (surfaceFloor - planetRadius - Terrain.MIN_HEIGHT)
                            / Terrain.amplitud(planetRadius);

                        const townCity = Cities.townAtDirection(otherEnt.cities, nx, ny, nz, planetRadius);
                        const rawElev = Terrain.planetElevation(nx, ny, nz, seed, planetRadius);
                        // La ciudad en cuyo CASCO esta la nave, este o no
                        // sobre la plataforma. Hace falta distinguirlo: el
                        // casco mide 300 y la plataforma 110, asi que se
                        // puede estar "en Refineria Alfa" y no poder operar.
                        ship.townCityId = townCity ? townCity.id : "";
                        if (otherEnt.gaseoso && townCity) {
                            ship.currentBiome = townCity.name;
                        } else if (otherEnt.gaseoso) {
                            ship.currentBiome = altVista < 0 ? "Dentro de las nubes (gigante gaseoso)" : "Capa de nubes (gigante gaseoso)";
                        } else if (townCity) {
                            ship.currentBiome = townCity.name;
                        } else if (rawElev <= seaLvl + 0.005) {
                            ship.currentBiome = (otherEnt.planetType === 'volcanic')
                                ? "Mar de Lava"
                                : (Math.abs(ny) > Mar.BANQUISA ? "Banquisa (Mar Helado)" : "Océano");
                        } else if (latitude > 0.70) {
                            ship.currentBiome = "Glacial (Casquete Polar)";
                        } else if (elevNorm > 0.62) {
                            ship.currentBiome = "Montañoso (Basalto/Feldespato)";
                        } else if (elevNorm < 0.18) {
                            ship.currentBiome = "Volcánico (Cuenca de Lava)";
                        } else {
                            ship.currentBiome = "Desértico (Mesetas/Corindón)";
                        }
                        // La comarca de tierra firme (comarcas.js, la misma cuenta que
                        // pinta el cliente): da nombre al sitio y, si es de roca
                        // (salar, geiseres, lava...), su propio mineral. Las de
                        // vegetacion conservan el bioma de roca para la mineria.
                        ship.comarca = '';
                        ship.comarcaOre = '';
                        if (!otherEnt.gaseoso && !townCity && rawElev > seaLvl + 0.005) {
                            const com = Comarcas.en(otherEnt, [nx, ny, nz]);
                            const inf = com && Comarcas.info(com);
                            if (inf) {
                                ship.comarca = com;
                                if (inf.ore) {
                                    ship.comarcaOre = inf.ore;
                                    ship.currentBiome = `${inf.nombre} (${inf.ore})`;
                                } else {
                                    ship.currentBiome = `${inf.nombre} · ${ship.currentBiome}`;
                                }
                            }
                        }

                        // Entrar en atmosfera cancela la curvatura: no se puede
                        // llegar a la superficie a 250 m/s.
                        if (ship.isWarping) {
                            ship.isWarping = false;
                            ship.warpLargo = false;
                            ship.speed = Math.min(ship.speed, ship.maxSpeed);
                            syncHeadingFromAngles(ship);
                            console.log(`[REENTRADA] ${ship.name} sale de curvatura sobre ${otherEnt.name}`);
                        }
                    }

                    // Contacto con el suelo.
                    //
                    // Posarse exige frenar: pasar rasante a toda velocidad
                    // no aterriza, solo impide atravesar la roca. Asi el
                    // aterrizaje es una maniobra y no un accidente.
                    // El ascenso cuenta como movimiento: sin esto la nave
                    // volvia a posarse en el mismo tick en que despegaba.
                    // Solo cuenta la intencion de SEGUIR volando: empuje hacia
                    // arriba o gas hacia delante. Frenar y descender es
                    // justamente como se aterriza, y con Math.abs el freno
                    // impedia el posado indefinidamente.
                    // Con el piloto a pie nadie vuela la nave: un mando que se
                    // cuele (el gas de la W al caminar) la daba por despegada y
                    // le quitaba al piloto el "a pie" en plena carga.
                    const manualIntent = ship.manualFlight && !ship.isOnFoot
                        && (ship.inLift > 0.05 || ship.inThrottle > 0.05
                            || Math.abs(ship.inStrafe || 0) > 0.05
                            || (ship.ifcsCfg && ship.ifcsCfg.crucero && Math.abs(ship.ifcsCrucero || 0) > 1));

                    const wantsToMove = (ship.isNavigating && !ship.landingMode) || ship.isWarping
                        || ship.climbMode || manualIntent
                        || ship.followTargetId || ship.formacionId;

                    // Item 14.3: en cuesta de verdad -no en una plataforma de
                    // ciudad, que es plana por construccion- hace falta llegar
                    // mas despacio y mas ajustado, no solo mas quieto.
                    let touchdownAltEff = Ajustes.valor('posado_altura');
                    let landingSpeedEff = Ajustes.valor('posado_velocidad');
                    // La cubierta de un puesto es plana como la de una ciudad: la
                    // pendiente del terreno de debajo no cuenta.
                    // (De un pueblo, solo la plaza allanada: el resto sigue al relieve.)
                    const puestoDebajo = Puestos.puestoEnDireccion(otherEnt.puestos, nx, ny, nz)
                        || Puestos.puestoEnDireccion(otherEnt.terminales, nx, ny, nz);
                    const llanoPuesto = puestoDebajo && (!puestoDebajo.pueblo
                        || Math.hypot(nx - puestoDebajo.nx, ny - puestoDebajo.ny, nz - puestoDebajo.nz) * planetRadius <= puestoDebajo.platformRadius);
                    if (!padCity && !llanoPuesto) {
                        const pendiente = Terrain.terrainSlope(nx, ny, nz, planetRadius, seed, seaLvl);
                        const empinado = Math.min(1, pendiente / Ajustes.valor('posado_pendiente_ref'));
                        touchdownAltEff = Ajustes.valor('posado_altura') * (1 - Ajustes.valor('posado_pendiente_altura') * empinado);
                        landingSpeedEff = Ajustes.valor('posado_velocidad') * (1 - Ajustes.valor('posado_pendiente_velocidad') * empinado);
                    }

                    // EL HANGAR (hangar_ciudad.js). Solo lo que se posa SOBRE el
                    // pozo entra en el: mas lejos del centro es la pista, y se
                    // posa como en el campo. Y sobre el pozo no se toca la
                    // plataforma mientras otra nave la ocupa (bajando o
                    // subiendo): la que llega se queda sostenida en el aire.
                    // Asi nunca hay una nave encima de otra.
                    let enPozo = false, retenida = false;
                    if (padCity && !ship.isNPC) {
                        const cosP = nx * padCity.nx + ny * padCity.ny + nz * padCity.nz;
                        enPozo = Math.acos(Math.min(1, cosP)) * planetRadius <= HangarC.CAPTURA_M;
                        retenida = enPozo && !ship.isLanded && !HangarC.puedePosarse(padCity.id, ship, Date.now());
                    }

                    // Sobre un gaseoso no hay nada en que posarse: la capa de
                    // nubes solo impide hundirse en el (la nave flota sobre ella).
                    if (altitude <= touchdownAltEff
                            && (!otherEnt.gaseoso || padCity)
                            && !wantsToMove
                            && !retenida
                            && ship.speed <= landingSpeedEff) {

                        const restRadius = surfaceFloor + LANDING_CLEARANCE;
                        // Como de fuerte toca el suelo: lo nota la carga. La nave se
                        // "posa" hasta desde 14 m de altura (TOUCHDOWN_ALTITUDE), asi
                        // que la velocidad de bajada de ese instante no es la del
                        // contacto: en esos metros el IFCS habria frenado. Se descuenta
                        // una frenada prudente (15 m/s2) sobre la altura que quedaba.
                        // En el agua (sin ciudad debajo) se amariza: el casco entra
                        // en el agua y el golpe es mas blando. La lamina sigue
                        // siendo plana aqui; el vaiven con las olas lo pone el
                        // cliente (OlasMar.gd), que es quien las dibuja.
                        const enAgua = !padCity && Terrain.planetElevation(nx, ny, nz, seed, planetRadius) <= seaLvl + 0.005
                            && otherEnt.planetType !== 'volcanic' && Math.abs(ny) <= Mar.BANQUISA
                            // (sobre una plataforma de un asentamiento del mar el suelo esta por encima
                            // del agua: se posa en la cubierta, no amariza)
                            && surfaceFloor <= Mar.radioMar(otherEnt) + 0.5;
                        if (!ship.isLanded) {
                            const vBaja = Math.max(0, -(ship.vx * nx + ship.vy * ny + ship.vz * nz));
                            const queda = Math.max(0, altitude - 1.0);
                            golpeDeAterrizaje(ship, Math.sqrt(Math.max(0, vBaja * vBaja - 2 * 15.0 * queda))
                                * (enAgua ? Ajustes.valor('amarizaje_blando') : 1));
                        }
                        ship.amarizada = enAgua;
                        // Los naufragos que se traen a bordo (salvamento.js) se
                        // cobran posada en cualquier ciudad.
                        if (padCity && ship.rescatados > 0 && !ship.isNPC) {
                            const pago = Salvamento.cobraRescate(ship, Reputacion);
                            if (pago) {
                                console.log(`[SALVAMENTO] ${ship.name} entrega ${pago.n} naufragos en ${padCity.name}: ${pago.total} cr`);
                                ctx.sendToPlayer(ship.id, { type: 's_salvamento_pago', n: pago.n, total: pago.total,
                                    ciudad: padCity.name, credits: Math.floor(ship.credits || 0) });
                                IANave.evento(ship, 'rescate_pagado');
                            }
                        }
                        // Recien posada sobre el pozo, la plataforma la lleva al
                        // centro mientras espera y empieza a bajar: un posado a
                        // mano unos metros desviado bajaria rozando el borde.
                        let ux = nx, uy = ny, uz = nz;
                        if (enPozo && HangarC.centrando(ship, Date.now())) {
                            const cosC = Math.min(1, nx * padCity.nx + ny * padCity.ny + nz * padCity.nz);
                            const queda = Math.acos(cosC) * planetRadius;
                            if (queda > 0.05) {
                                const k = Math.min(1, (HANGAR_CENTRADO_MS * DT) / queda);
                                ux = nx + (padCity.nx - nx) * k; uy = ny + (padCity.ny - ny) * k; uz = nz + (padCity.nz - nz) * k;
                                const lu = Math.hypot(ux, uy, uz) || 1;
                                ux /= lu; uy /= lu; uz /= lu;
                            }
                        }
                        ship.x = otherEnt.x + ux * restRadius;
                        ship.y = otherEnt.y + uy * restRadius;
                        ship.z = otherEnt.z + uz * restRadius;
                        ship.speed = 0;
                        ship.vx = 0; ship.vy = 0; ship.vz = 0;
                        ship.altitude = 0;

                        // RECTA sobre la plataforma. Y aqui se clava (k = 1),
                        // no se aproxima: posada es el estado en el que mas
                        // se mira la nave, y medio grado de alabeo se ve.
                        Attitude.levelToVertical(ship, ux, uy, uz, 1.0);

                        ship.isNavigating = false;
                        ship.landingMode = false;

                        if (!ship.isLanded) {
                            ship.isLanded = true;
                            ship.landedOnId = otherEnt.id;
                            // Posada en la PLATAFORMA (sobre el pozo): el id y el
                            // papel hacen falta para el hangar, la torre y el
                            // subte; el nombre solo sirve para enseñarlo. En la
                            // pista, lejos del pozo, esta posada como en el campo
                            // (el mercado la reconoce igual, por donde esta).
                            const enPlataforma = enPozo || (padCity && ship.isNPC);
                            ship.landedCity = enPlataforma ? padCity.name : "";
                            ship.landedCityId = enPlataforma ? padCity.id : "";
                            ship.landedCityRole = enPlataforma ? padCity.role : "";
                            const puestoPosado = Puestos.puestoEnDireccion(otherEnt.puestos, nx, ny, nz)
                                || Puestos.puestoEnDireccion(otherEnt.terminales, nx, ny, nz);
                            ship.landedPuestoId = puestoPosado ? puestoPosado.id : "";
                            if (enPozo) {
                                // Empieza su secuencia del hangar. Si el piloto ya tenia la nave
                                // guardada aqui (vuelve a la partida), queda guardada sin mas.
                                const ra = HangarC.aterriza(padCity.id, ship, Date.now());
                                if (ra.guardarYa) ship.guardada = true;
                            }
                            if (enPozo) {
                                console.log(`[ATERRIZAJE] ${ship.name} se ha posado en la plataforma de ${padCity.name}, ${otherEnt.name}`);
                            } else if (padCity) {
                                console.log(`[ATERRIZAJE] ${ship.name} se ha posado en la pista de ${padCity.name}, lejos del pozo del hangar`);
                            } else {
                                console.log(`[ATERRIZAJE] ${ship.name} se ha posado en ${otherEnt.name} (${ship.currentBiome})`);
                            }
                        }
                    } else {
                        if (ship.isLanded && ship.landedOnId === otherEnt.id) {
                            ship.isLanded = false;
                            ship.amarizada = false;
                            ship.landedOnId = null;
                            ship.landedCity = "";
                            ship.landedCityId = "";
                            ship.landedCityRole = "";
                            ship.landedPuestoId = "";
                            HangarC.libera(ship);
                            ship.guardada = false;
                            // Si la nave despega no puede quedar un piloto a
                            // pie registrado: normalmente ya subio antes
                            // (c_board), pero esto es la red de seguridad.
                            ship.isOnFoot = false;
                            ship.footInt = null; ship.footTren = null;
                            // Quien este de visita dentro NO se baja: viaja con
                            // la nave (juego/a_bordo.js).
                            console.log(`[DESPEGUE] ${ship.name} abandona ${otherEnt.name}`);
                        }

                        // Sostenida sobre el pozo mientras otra nave ocupa la
                        // boca del hangar: no baja de RETENIDA_M, y si ya estaba
                        // mas abajo sube despacio, sin saltos. Se le avisa.
                        if (retenida && altitude < HangarC.RETENIDA_M) {
                            const alt = Math.max(altitude, Math.min(HangarC.RETENIDA_M, altitude + 8 * DT));
                            const rr = surfaceFloor + Math.max(LANDING_CLEARANCE, alt);
                            ship.x = otherEnt.x + nx * rr;
                            ship.y = otherEnt.y + ny * rr;
                            ship.z = otherEnt.z + nz * rr;
                            const vr = ship.vx * nx + ship.vy * ny + ship.vz * nz;
                            if (vr < 0) { ship.vx -= nx * vr; ship.vy -= ny * vr; ship.vz -= nz * vr; }
                            const ahoraR = Date.now();
                            if (!ship._avisoRetenida || ahoraR - ship._avisoRetenida > 5000) {
                                ship._avisoRetenida = ahoraR;
                                const ocupa = HangarC.estado(padCity.id, ahoraR);
                                ctx.sendToPlayer(ship.id, { type: 's_hangar_result', ok: false, motivo: 'boca_ocupada',
                                    espera: HangarC.quedaBoca(padCity.id, ahoraR, ship.id), ocupa: ocupa.naveId || '' });
                            }
                        }

                        // Sin posarse, el terreno sigue siendo solido.
                        if (altitude < LANDING_CLEARANCE) {
                            const minRadius = surfaceFloor + LANDING_CLEARANCE;
                            ship.x = otherEnt.x + nx * minRadius;
                            ship.y = otherEnt.y + ny * minRadius;
                            ship.z = otherEnt.z + nz * minRadius;
                            ship.altitude = 0;

                            // Rozamiento con el suelo. Antes el terreno solo
                            // reposicionaba la nave y esta derrapaba indefinida-
                            // mente a 48 m/s sin poder llegar a posarse nunca.
                            if (ship.manualFlight) {
                                // La componente de velocidad contra el suelo se
                                // pierde en el impacto; la horizontal se frena.
                                const vr = ship.vx * nx + ship.vy * ny + ship.vz * nz;
                                if (vr < 0) {
                                    golpeDeAterrizaje(ship, -vr);
                                    ship.vx -= nx * vr;
                                    ship.vy -= ny * vr;
                                    ship.vz -= nz * vr;
                                }
                                const fric = Math.max(0, 1 - Ajustes.valor('suelo_rozamiento') * DT);
                                ship.vx *= fric; ship.vy *= fric; ship.vz *= fric;
                                ship.speed = Math.sqrt(
                                    ship.vx * ship.vx + ship.vy * ship.vy + ship.vz * ship.vz);
                            }
                        }
                    }
                }

                // Restablecer al alejarse de toda influencia planetaria.
                //
                // Este bloque se perdio en una reescritura anterior y sin el
                // isInAtmosphere no volvia a false nunca: tras una sola
                // reentrada el HUD se quedaba en modo atmosferico y las
                // brasas seguian emitiendo indefinidamente.
                Crono.marca('naves_planeta');
                if (!nearPlanet) {
                    ship.isInAtmosphere = false;
                    ship.currentBiome = "";
                    ship.altitude = 0;
                    ship.groundElevation = 0;
                }

                // El descenso puede ordenarse desde antes de entrar en atmosfera,
                // que es donde deja el warp.
                // Solo desde cerca. El descenso ya no se ordena desde
                // fuera de la atmosfera: hay que llegar volando.
                ship.canLand = !ship.isNPC && !ship.isLanded
                    && findPlanetToLand(ship) !== null;

                // 4c. COMBUSTIBLE (combustible.js): cobra lo que empujo la
                // postcombustion y reposta en el agua. Solo pilotos: los NPC
                // no tienen deposito.
                if (ship.token && !ship.isNPC) {
                    const enMar = ship.currentBiome === 'Océano';
                    const r = Combustible.tick(ship, DT, {
                        boostSeg: ship.boostSeg || 0,
                        amarizada: enMar && ship.isLanded,
                        rasante: enMar && !ship.isLanded && !ship.isOnFoot
                            && (ship.altitude || 0) <= Ajustes.valor('combustible_rasante_altura')
                            && (ship.speed || 0) >= Ajustes.valor('combustible_rasante_velocidad'),
                    });
                    ship.boostSeg = 0;
                    ship.repostando = r.repostando ? r.de : '';
                    if (r.repostando && !ship._repostaba) IANave.evento(ship, 'repostando_mar');
                    ship._repostaba = r.repostando;
                    if (r.lleno && (r.de === 'mar' || r.de === 'rasante')) IANave.evento(ship, 'deposito_lleno');
                    if (r.bajo) IANave.evento(ship, 'combustible_bajo');
                }

                // 4d. GAS (gas.js): dentro de las nubes de un gaseoso, el sifon
                // sorbe y la presion aprieta. `ship.gasEstado` es lo que enseña
                // la cabina; la profundidad viaja aparte (gasProf).
                ship.gasEstado = '';
                ship.gasProf = 0;
                // Tambien con el piloto de pie dentro (nave aparcada en pleno vuelo): la
                // presion no espera a que vuelva a los mandos, y el sifon, abierto,
                // sigue sorbiendo con la nave quieta.
                if (ship.token && !ship.isNPC && !ship.isDestroyed && ship._gasEn && !ship.isLanded) {
                    const prof = ship._gasEn.prof;
                    ship.gasProf = prof;
                    const hueco = Economy.unitsThatFit(ship.cargoHold, ship.cargoCapacity);
                    const g = Gas.tick(ship, prof, DT, hueco);
                    ship.gasEstado = g.estado;
                    if (g.unidades > 0) {
                        if (!ship.cargoHold) ship.cargoHold = {};
                        ship.cargoHold[g.recurso] = (ship.cargoHold[g.recurso] || 0) + g.unidades;
                        const gasPl = (ship._gasEn.planeta && ship._gasEn.planeta.id) || '';
                        avisaLote(ship, Lotes.extrae(ship, ship.systemId, g.recurso, g.unidades, 'gas:' + gasPl,
                            Date.now(), gasPl), 'sorbiendo');
                        if (ship._gasUltimo !== g.recurso) {
                            ship._gasUltimo = g.recurso;
                            IANave.evento(ship, g.recurso === Gas.HELIO ? 'gas_helio' : 'gas_recoge');
                        }
                    }
                    if (g.estado === 'llena' && !ship._gasAvisoLlena) {
                        ship._gasAvisoLlena = true;
                        avisaMineriaDetenida(ship, 'bodega_llena');
                    } else if (g.estado !== 'llena') ship._gasAvisoLlena = false;
                    // La IA: al entrar en las nubes, al empezar a apretar la
                    // presion y cuando el casco ya no aguanta.
                    if (prof > 0 && !ship._gasDentro) IANave.evento(ship, 'gas_entra');
                    if (g.dano > 0 && !ship._gasPresion) IANave.evento(ship, 'gas_presion');
                    ship._gasPresion = g.dano > 0;
                    if (g.dano > 0 && ship.hull < (ship.maxHull || 100) * 0.4 && !ship._gasCritica) {
                        ship._gasCritica = true;
                        IANave.evento(ship, 'gas_presion_critica');
                    }
                    if (ship.hull <= 0) {
                        ship.isDestroyed = true;
                        console.log(`[GAS] ${ship.name} aplastado por la presion a ${Math.round(prof)} m`);
                        mataJugador(ship, null);
                    }
                    if (prof <= 0 && ship._gasDentro) { ship._gasUltimo = ''; ship._gasCritica = false; }
                    ship._gasDentro = prof > 0;
                } else {
                    ship._gasDentro = false;
                    ship._gasPresion = false;
                }

                // 5. DISPARO DE ARMAS
                if (ship.weaponCooldown > 0) ship.weaponCooldown -= DT;

                if (ship.isFiringWeapon && ship.lockedTargetId) {
                    const targetShip = ships.get(ship.lockedTargetId);
                    if (!targetShip || targetShip.isDestroyed || targetShip.systemId !== ship.systemId
                            || targetShip.entityType === 'estacion_abandonada' || targetShip.entityType === 'contenedor') {
                        ship.isFiringWeapon = false;
                    } else if (ship.weaponCooldown <= 0) {
                        const dx = targetShip.x - ship.x;
                        const dy = targetShip.y - ship.y;
                        const dz = targetShip.z - ship.z;
                        const distToTarget = Math.sqrt(dx * dx + dy * dy + dz * dz);

                        if (torretaFx(ship) <= 0) {
                            // Sin torreta (sin corriente, sin datos o rota) el laser no sale.
                            ship.isFiringWeapon = false;
                            ctx.sendToPlayer(ship.id, { type: 's_sistemas_niega', que: 'torreta' });
                        } else if (distToTarget <= ship.weaponRange && ship.capacitor >= ship.weaponCapCost) {
                            ship.capacitor -= ship.weaponCapCost;
                            ship.weaponCooldown = 1.0;

                            aplicaDanio(targetShip, ship.weaponDamage * torretaFx(ship), ship);

                            agrede(ship, targetShip, sysId);

                            broadcastEventToSystem(sysId, {
                                type: 's_weapon_fired',
                                attackerId: ship.id,
                                targetId: targetShip.id,
                                damage: ship.weaponDamage,
                                targetShield: targetShip.shield,
                                targetArmor: targetShip.armor,
                                targetHull: targetShip.hull
                            });

                            if (targetShip.hull <= 0) resuelveMuerte(ship, targetShip, sysId);
                        }
                    }
                }

                if (Misiles.esNave(ship)) Misiles.tickNave(ship, DT);

                // Recarga pasiva. La regla de quien recarga vive en
                // batalla.js, junto a su explicacion y donde se puede medir.
                // Con los sistemas de a bordo como esten: sin generador o sin
                // emisores el escudo recarga menos o nada; igual el condensador.
                const fxS = Sistemas.fxDe(ship);
                if (Batalla.recargaEscudo(ship)) {
                    ship.shield = Math.min(ship.maxShield, ship.shield + 0.3 * (fxS ? fxS.escudo : 1));
                }
                ship.capacitor = Math.min(ship.maxCapacitor, ship.capacitor + 0.6 * (fxS ? fxS.condensador : 1));
                if (fxS) avisaEmergencia(ship);
                if (ship._reparando) avanzaReparacion(ship);

                Crono.marca('naves_combate');
                worldUpdate.push({
                    id: ship.id,
                    name: ship.name,
                    systemId: ship.systemId,
                    entityType: ship.entityType || 'ship',
                    // El cliente lo necesita para decidir el casco: los NPC
                    // no vuelan el NOMAD del jugador.
                    isNPC: !!ship.isNPC,
                    // Solo las NAVES tienen bando. Un asteroide es un NPC, asi
                    // que sin esta guarda salia por ahi como pirata -que es el
                    // bando por defecto de un NPC- y una roca no es de nadie.
                    // Ojo: los NPC fijos de cada sistema son entityType 'npc',
                    // no 'ship' (los de batallas y flota si son 'ship'); con
                    // solo 'ship' los piratas de siempre llegaban sin bando y
                    // el cliente no podia saber que son enemigos ([F3]).
                    faccion: ['ship', 'npc'].includes(ship.entityType || 'ship')
                        ? Facciones.de(ship) : '',
                    // Item 8: que se pueda VER quien esta marcado -la guardia
                    // ya actua sobre esto en el servidor, pero sin mandarlo el
                    // cliente no tenia forma de saber por que le disparan-.
                    criminal: !!(ship.criminal && ship.criminalUntil > Date.now()),
                    // QUE ES y A QUE SE DEDICA. Dos cadenas, y con eso el
                    // cliente le pone la malla que sea: hoy el casco generado
                    // con su color, mañana un .glb. Cambiar el modelo de un
                    // minero no toca ni el servidor ni la faena, solo la tabla
                    // de client/scripts/ModelosNave.gd.
                    // El modelo propio si lo tiene; si no, el de su bando. Asi
                    // un pirata de los de siempre -que no lleva ni faccion ni
                    // modelo escritos- y uno de una batalla se ven igual, que es
                    // lo que son. Solo para naves: un asteroide no tiene bando.
                    // Y 'npc' cuenta como nave, igual que en `faccion`: sin eso
                    // la patrulla fija de Jita llegaba sin modelo y el cliente
                    // la pintaba con el rojo pirata por defecto.
                    modelo: ship.modelo
                        || (['ship', 'npc'].includes(ship.entityType || 'ship')
                            ? Facciones.ficha(Facciones.de(ship)).modelo : ''),
                    oficio: ship.oficio || '',
                    oreType: ship.oreType || "",
                    nivelEstacion: ship.nivelEstacion || 0,
                    oreAmount: ship.oreAmount || 0,
                    maxOre: ship.maxOre || 0,
                    targetSystem: ship.targetSystem || "",
                    radius: ship.radius || 0,
                    biomes: ship.biomes || [],
                    isInAtmosphere: ship.isInAtmosphere || false,
                    currentBiome: ship.currentBiome || "",
                    altitude: ship.altitude || 0,
                    groundElevation: ship.groundElevation || 0,
                    enginesOn: !Motores.apagada(ship),
                    // Precios VIVOS de la ciudad que se tiene debajo, con los
                    // eventos del mundo ya aplicados. Van en el estado del
                    // jugador y no en la lista de ciudades -que se manda una
                    // sola vez al entrar- porque ahora cambian solos.
                    cityPrices: preciosDeLaCiudad(ship),
                    // Pureza media de la bodega por clase y su factor de precio
                    // (lotes.js): el mercado enseña el precio ya ajustado.
                    lotesPur: ship.isNPC ? undefined : Lotes.purezas(ship),
                    // Lo que alargan el detector de yacimientos los muebles de
                    // puente fabricados de la nave (deco_mejoras.js).
                    detectorExtra: ship.isNPC ? undefined : DecoMejorasEstado.bono(ship, 'puente'),
                    // Solo cuando esta posado: es un vector de cinco fichas y
                    // no hace falta mandarlo diez veces por segundo a quien
                    // esta volando.
                    cityModules: catalogoDeLaCiudad(ship),
                    // Igual que cityModules, pero el catalogo de naves: solo
                    // llega cuando hay algo que enseñar (posado en un astillero).
                    cityShips: catalogoDeNavesDeLaCiudad(ship),
                    // La CLASE de nave que pilota (ver naves.js). Distinto de
                    // `modelo`, que es el color/malla cosmetica de los NPC.
                    shipModel: ship.shipModel || 'scout',
                    // La librea de la nave (pinturas.js), que la ven todos.
                    // Sin librea no va: JSON.stringify se salta lo undefined.
                    pintura: (!ship.isNPC && ship.pintura) || undefined,
                    // La matricula del costado (pinturas.js matricula()).
                    matricula: Pinturas.matricula(ship),
                    // Los niveles que lleva montados. El cliente los enseña en
                    // la ficha de la nave, y son tambien lo que hace que el
                    // panel se redibuje al comprar.
                    modulos: ship.modulos || {},
                    isLanded: ship.isLanded || false,
                    isParked: ship.isParked || false,
                    // Subiendo en el ascensor del hangar. El cliente lo usa
                    // para mandar la plataforma arriba: mientras dure, la
                    // nave sigue posada y sube pegada a ella.
                    takingOff: (ship.takeoffLift || 0) > 0,
                    landedCity: ship.landedCity || "",
                    landedCityRole: ship.landedCityRole || "",
                    landedCityId: ship.landedCityId || "",
                    landedPuestoId: ship.landedPuestoId || "",
                    townCityId: ship.townCityId || "",
                    // El hangar: en que fase va la plataforma de ESTA nave y cuando empezo (ms del servidor),
                    // y si esta guardada en el almacen (entonces no se dibuja).
                    ...hangarParaCliente(ship),
                    guardada: !!ship.guardada,
                    // Piloto a pie: la nave se queda parada donde esta (su
                    // x/y/z de arriba no se toca) y esto es solo la posicion
                    // de quien camina por el hangar, para que otro jugador en
                    // la misma ciudad lo vea moverse.
                    // Dentro de una estacion abandonada sus foot* son de la
                    // estacion, no del sistema: si se mandasen aqui, los demas
                    // lo verian caminando por el vacio junto a su nave.
                    isOnFoot: (ship.isOnFoot && !ship.enEstacion) || false,
                    enEstacion: ship.enEstacion || '',
                    // La rampa cerrada a mano, con el boton de dentro de la nave.
                    rampaCerrada: !!ship.rampaCerrada,
                    // El faro delantero: para ver el terreno en los sectores
                    // oscuros de un planeta. Se manda para que otras naves lo
                    // vean encendido, no solo su propio piloto.
                    faro: !!ship.faro,
                    // El piloto en su asiento, para los demas: palancas, mirada,
                    // asiento y el ultimo boton (ver piloto_visible.js).
                    cabina: PilotoVisible.publica(ship),
                    // Con la palanca de salto arriba (salto.js, fase 'entrada'):
                    // los demas la ven estirarse y desaparecer en un destello.
                    saltando: !!(ship.saltoCarga && ship.saltoCarga.fase === 'entrada'),
                    footX: Number((ship.footX || 0).toFixed(2)),
                    footY: Number((ship.footY || 0).toFixed(2)),
                    footZ: Number((ship.footZ || 0).toFixed(2)),
                    footHeadingX: Number((ship.footHeadingX || 0).toFixed(3)),
                    footHeadingY: Number((ship.footHeadingY || 0).toFixed(3)),
                    footHeadingZ: Number((ship.footHeadingZ != null ? ship.footHeadingZ : 1).toFixed(3)),
                    footUpX: Number((ship.footUpX || 0).toFixed(3)),
                    footUpY: Number((ship.footUpY != null ? ship.footUpY : 1).toFixed(3)),
                    footUpZ: Number((ship.footUpZ || 0).toFixed(3)),
                    footEscala: Number((ship.footEscala || 1).toFixed(3)),
                    footAtuendo: ship.footAtuendo || '',
                    footLook: ship.footLook || '',
                    // Caminando por DENTRO de su propia nave: la pose en el marco
                    // del interior [x, y, z, morroX, morroY, morroZ] (c_foot_pose
                    // con `int`). foot* de arriba siguen siendo la nave, que es lo
                    // que miran las cajas y el taller para "a pie junto a ella".
                    footInt: ship.isOnFoot && ship.footInt && !ship.enEstacion ? ship.footInt : undefined,
                    // En el subte: la pose en el marco del tren (ciudad, x, y, z, rumbo).
                    footTren: ship.isOnFoot && ship.footTren && !ship.footInt && !ship.enEstacion ? ship.footTren : undefined,
                    // El ultimo gesto a pie (pulsar un boton, saludar): [id, contador].
                    gesto: ship.isOnFoot && ship.gestoId ? [ship.gestoId, ship.gestoN || 0] : undefined,
                    // Nadando (1) o buceando (2): AvatarPersonaje.nada() en los demas.
                    footNado: ship.isOnFoot && ship.footNado ? ship.footNado : undefined,
                    footCab: ship.isOnFoot && (ship.footNado === 2 || ship.footLuz || ship.footArma) ? Number((ship.footCab || 0).toFixed(2)) : undefined,
                    // El arma en la mano ("Pistola"/"Rifle"): los demas le ven
                    // empuñarla (ShipController). En una estacion no: alli los
                    // avatares son los de EstacionAbandonada.
                    footArma: ship.isOnFoot && ship.footArma && !ship.enEstacion && !ship.footInt ? ship.footArma : undefined,
                    // La linterna encendida: los demas pintan su haz (ShipController).
                    footLuz: ship.isOnFoot && ship.footLuz ? 1 : undefined,
                    footBuceo: ship.isOnFoot && ship.footNado === 2 ? Number((ship.footBuceo || 0).toFixed(2)) : undefined,
                    // El speeder de la bodega, fuera (c_speeder): los demas lo pintan.
                    speeder: ship.isOnFoot && ship.speeder ? ship.speeder : undefined,
                    credits: Math.floor(ship.credits || 0),
                    cargoHold: ship.cargoHold || {},
                    cargoCapacity: ship.cargoCapacity || 0,
                    cargoUsed: cargoUsed(ship),
                    canLand: ship.canLand || false,
                    manualFlight: ship.manualFlight || false,
                    stalling: ship.stalling || false,
                    rotZ: Number((ship.rotZ || 0).toFixed(2)),
                    // Vector "arriba" de la nave. Los angulos de Euler no
                    // bastan: rotZ solo se calcula cerca de un planeta, y en
                    // cuanto la nave conserva su actitud hace falta saber
                    // como esta orientada tambien en el espacio. El cliente
                    // arma la base con este vector y el morro.
                    upX: Number((ship.upX || 0).toFixed(4)),
                    upY: Number((ship.upY !== undefined ? ship.upY : 1).toFixed(4)),
                    upZ: Number((ship.upZ || 0).toFixed(4)),
                    // Lo que necesita la prediccion del cliente y la avionica:
                    // velocidad, morro exacto, giros y el estado del IFCS.
                    vx: Number((ship.vx || 0).toFixed(3)),
                    vy: Number((ship.vy || 0).toFixed(3)),
                    vz: Number((ship.vz || 0).toFixed(3)),
                    headingX: Number((ship.headingX || 0).toFixed(5)),
                    headingY: Number((ship.headingY || 0).toFixed(5)),
                    headingZ: Number((ship.headingZ != null ? ship.headingZ : 1).toFixed(5)),
                    ifcs: ship.isNPC ? null : paraClienteIFCS(ship),
                    landingMode: ship.landingMode || false,
                    landingPhase: ship.landingPhase || 0,
                    climbMode: ship.climbMode || false,
                    terrainSeed: ship.terrainSeed || 0,
                    planetType: ship.planetType || '',
                    seaLevel: ship.seaLevel || 0,
                    // Solo se manda cuando es cierto (undefined no viaja en JSON).
                    biomasExtra: ship.biomasExtra ? true : undefined,
                    x: Number(ship.x.toFixed(2)),
                    y: Number(ship.y.toFixed(2)),
                    z: Number(ship.z.toFixed(2)),
                    rotY: Number(ship.rotY.toFixed(2)),
                    rotX: Number((ship.rotX || 0).toFixed(2)),
                    speed: Number(ship.speed.toFixed(1)),
                    shield: Math.round(ship.shield),
                    armor: Math.round(ship.armor),
                    hull: Math.round(ship.hull),
                    capacitor: Math.round(ship.capacitor),
                    maxCapacitor: Math.round(ship.maxCapacitor || 100),
                    // LOS MAXIMOS TAMBIEN. Antes no se mandaban y el cliente
                    // se los suponia de 100, que era verdad mientras nadie
                    // pudiera cambiarlos. Desde que hay modulos de escudo y
                    // blindaje no lo es: una nave de 250 de blindaje a la
                    // mitad le salia al piloto como "sin daños", porque el
                    // panel restaba 100 - 150 y se quedaba en cero.
                    maxShield: Math.round(ship.maxShield || 100),
                    maxArmor: Math.round(ship.maxArmor || 100),
                    maxHull: Math.round(ship.maxHull || 100),
                    maxSpeed: ship.maxSpeed || 0,
                    miningPulsoS: ship.miningPulsoS || Ajustes.valor('mineria_pulso_s'),
                    // El deposito (combustible.js): lo que queda, el maximo y
                    // si esta repostando ahora ('mar', 'rasante' o '').
                    combustible: ship.isNPC ? undefined : Math.round((ship.combustible || 0) * 10) / 10,
                    combustibleMax: ship.isNPC ? undefined : Combustible.max(ship),
                    repostando: ship.repostando || undefined,
                    // Posada en el agua: el cliente la mece con las olas.
                    amarizada: (ship.isLanded && ship.amarizada) || undefined,
                    // La red de pesca: si la lleva, y lo que dice el sonar (bloque 1c).
                    red: (ship.modRed > 0) || undefined,
                    pesca: ship.pesca || undefined,
                    // Dentro de las nubes de un gaseoso: metros bajo la capa,
                    // lo que dice el sifon y lo que aguanta el casco (bloque 4d).
                    gasProf: ship.gasProf ? Math.round(ship.gasProf) : undefined,
                    gasEstado: ship.gasEstado || undefined,
                    profSegura: (!ship.isNPC && ship.gasProf) ? Gas.profSegura(ship) : undefined,
                    sifon: (ship.modSifon > 0) || undefined,
                    // Naufragos a bordo, por cobrar en una ciudad.
                    rescatados: ship.rescatados || undefined,
                    // Sin combustible el boost no empuja: la prediccion del
                    // cliente tiene que saberlo o volaria otra cosa.
                    sinBoost: (!ship.isNPC && !Combustible.puedeBoost(ship)) || undefined,
                    isNavigating: ship.isNavigating,
                    isWarping: ship.isWarping,
                    isMining: ship.isMining,
                    // Para los drones de mineria (DronesMineria.gd): que los
                    // vean todos, no solo el que mina.
                    miningTargetId: ship.isMining ? (ship.miningTargetId || '') : '',
                    isMiningPlanet: !!ship.isMiningPlanet,
                    cargoCapacity: ship.cargoCapacity || 500,
                    cargoHold: ship.cargoHold || {},
                    lockedTargetId: ship.lockedTargetId || "",
                    formacionId: ship.formacionId || "",
                    formacionEstado: ship.formacionEstado || undefined,
                    isFiringWeapon: ship.isFiringWeapon,
                    // El seguro de las armas (c_armamento). Lo ven todos: una
                    // nave armada a tu lado no es lo mismo que una en seguro.
                    armado: ship.isNPC ? undefined : !!ship.armado,
                    misiles: ship.misiles || 0,
                    misilesMax: ship.misilesMax || 0,
                    misilRecarga: ship.misilesMax ? (ship.misilRecarga || 0) / Misiles.MISIL.recarga : 0,
                    // Hacia donde miran sus torretas (ejes de la nave): las ven todos.
                    tor: ship.isNPC ? undefined : Torretas.aimsDe(ship),
                    // Lo de las torretas que solo le importa al piloto: modo,
                    // estado de cada una y el consejo de la IA.
                    torretas: ship.isNPC ? undefined : (Torretas.paraCliente(ship) || undefined),
                });
            }

            Crono.marca('naves_otros');
            difundeEstado(sysId, worldUpdate);
            Crono.marca('difusion');
        }
        Crono.acabaTick();
    }, 1000 / TICK_RATE);
}

// ============================================================
//  PIRATAS EN EL AIRE (npc_ai.js con `opc`, emboscadas.js)
//
//  Lo que los NPC necesitan saber del mundo para volar y ver dentro de una
//  atmosfera: el aire donde estan (densidad, viento, rachas, vertical,
//  altura sobre el suelo), si el relieve tapa entre dos puntos y cuanto les
//  deja ver una tormenta. Y el tic de las emboscadas y las guaridas.
// ============================================================

// En una tormenta a tope, lo que detectan los piratas (fraccion del alcance).
const VISTA_TORMENTA = 0.45;
let _ticsAire = 0;
const _vistaCache = new Map();    // 'a>b' -> {t, v}
const _climaCache = new Map();    // id -> {t, v}

/** El planeta en cuya atmosfera (o su borde) esta un punto de ese sistema, o null. */
function planetaAereo(p, sistema, techo) {
    for (const ent of ships.values()) {
        if (ent.entityType !== 'planet' || ent.systemId !== sistema || ent.gaseoso) continue;
        const dx = p.x - ent.x, dy = p.y - ent.y, dz = p.z - ent.z;
        const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
        if (d < 1) continue;
        if (d - (ent.radius || 7000) < techo + 2500) {
            const suelo = getGroundRadius(ent, dx / d, dy / d, dz / d);
            if (d - suelo < techo) return ent;
        }
    }
    return null;
}

/** Altura sobre el suelo (o el mar) de un punto. */
function aglEn(planeta, x, y, z) {
    const dx = x - planeta.x, dy = y - planeta.y, dz = z - planeta.z;
    const d = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1;
    return d - getGroundRadius(planeta, dx / d, dy / d, dz / d);
}

/**
 * Si desde `a` se ve `b`: el segmento no pasa por debajo del relieve. Fuera
 * de un planeta siempre. Se recuerda 400 ms por pareja (con id).
 */
function veEntre(a, b) {
    const clave = (a.id && b.id) ? a.id + '>' + b.id : null;
    const ahora = Date.now();
    if (clave) {
        const c = _vistaCache.get(clave);
        if (c && ahora - c.t < 400) return c.v;
    }
    const sistema = a.systemId || b.systemId;
    const pl = planetaAereo(a, sistema, 8000) || planetaAereo(b, sistema, 8000);
    let v = true;
    if (pl) {
        for (let k = 1; k < 12; k++) {
            const t = k / 12;
            if (aglEn(pl, a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t) < 3) { v = false; break; }
        }
    }
    if (clave) {
        _vistaCache.set(clave, { t: ahora, v });
        if (_vistaCache.size > 4000) _vistaCache.clear();
    }
    return v;
}

/** El clima en la vertical de una nave (se mira cada dos segundos). */
function climaDe(ship, pl) {
    const c = _climaCache.get(ship.id);
    const ahora = Date.now();
    if (c && ahora - c.t < 2000) return c.v;
    let v = { fuerza: 0 };
    try {
        const dx = ship.x - pl.x, dy = ship.y - pl.y, dz = ship.z - pl.z;
        const d = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1;
        v = Clima.en(pl, [dx / d, dy / d, dz / d], ahora) || v;
    } catch (e) { v = { fuerza: 0 }; }
    _climaCache.set(ship.id, { t: ahora, v });
    return v;
}

/** Lo que npc_ai.js necesita del mundo (ver updateAllNpcs). */
function opcionesNpc() {
    return {
        aire(ship) {
            const pl = planetaAereo(ship, ship.systemId, ATMO_CEILING);
            if (!pl) return null;
            const dx = ship.x - pl.x, dy = ship.y - pl.y, dz = ship.z - pl.z;
            const d = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1;
            const n = [dx / d, dy / d, dz / d];
            const alt = d - getGroundRadius(pl, n[0], n[1], n[2]);
            const esc = Ajustes.valor('aire_escala');
            const dens = Math.max(0, Math.exp(-Math.max(0, alt) / esc) - Math.exp(-ATMO_CEILING / esc));
            const t = Date.now() / 1000;
            const cl = climaDe(ship, pl);
            const w = Viento.en(pl.terrainSeed || 0, n, alt, t, false, cl.fuerza || 0);
            const R = pl.radius || 7000;
            return {
                dens, viento: { x: w.x, y: w.y, z: w.z }, rafaga: w.rafaga,
                racha: w.rafaga > 0 ? IFCSmod.rafaga(ship.x - pl.x, ship.y - pl.y, ship.z - pl.z, t) : null,
                up: { x: n[0], y: n[1], z: n[2] }, g: IFCSmod.G0 * (R / d) * (R / d),
                agl: (x, y, z) => aglEn(pl, x, y, z),
            };
        },
        ve: (a, b) => veEntre(a, b),
        detecta(a, b) {
            // A quien vuela metido en una tormenta se le ve peor.
            const pl = planetaAereo(b, b.systemId, ATMO_CEILING);
            if (!pl) return 1;
            const f = Math.max(0, Math.min(1, climaDe(b, pl).fuerza || 0));
            return 1 - (1 - Ajustes.valor('pirata_vista_tormenta')) * f;
        },
    };
}

/** El tic de las emboscadas y las guaridas (emboscadas.js). */
function tickPiratasAire(ahora) {
    Emboscadas.tick({
        ships, ahora, azar: Math.random,
        planetaDe: (ship) => planetaAereo(ship, ship.systemId, 6000),
        agl: (pl, x, y, z) => aglEn(pl, x, y, z),
        suelo: (pl, d) => getGroundRadius(pl, d.x, d.y, d.z),
        ve: (a, b) => veEntre(a, b),
        seguridad: (sys) => (SOLAR_SYSTEMS[sys] && SOLAR_SYSTEMS[sys].security !== undefined ? SOLAR_SYSTEMS[sys].security : 1),
        clima: (pl, n) => { try { return Clima.en(pl, n, ahora); } catch (e) { return { fuerza: 0 }; } },
        guaridas: (pl) => BasesMundo.deLPlaneta(pl.id),
        crea: (id, nombre, sistema) => createShip(id, nombre, sistema),
        initNpc: (n) => NpcAI.initNpcData(n),
        pon: (n) => ships.set(n.id, n),
        quita: (id) => ships.delete(id),
        avisa: (ship, momento, datos) => IANave.evento(ship, momento, datos),
        radio: (tipo, datos, clave) => ctx.Radio.suceso(tipo, datos, clave),
        restos: (pl, n, nombre) => {
            const inc = Salvamento.nace(pl, 'restos', ahora, Math.random,
                { cerca: { nx: n[0], ny: n[1], nz: n[2] }, exacto: true, motivo: 'Tras una emboscada pirata.' });
            // Sobre el mar (o junto a un poblado) no quedan restos que buscar: se hunden o se los llevan.
            if (!inc) { console.log(`[EMBOSCADA] ${nombre} cae donde no quedan restos`); return; }
            Salvamento.pon(inc);
            ctx.difundeSalvamento(pl.systemId);
            console.log(`[EMBOSCADA] restos de ${nombre} en tierra: ${inc.id}`);
        },
        log: (t) => console.log(t),
    });
}

/**
 * Las torretas de cada Laborer de piloto: la IA de a bordo elige blanco,
 * gira cada torreta y suelta sus rafagas (torretas.js). Los proyectiles son
 * de la nave del piloto -cobra el, agrede el- y van por el mismo camino que
 * los de sus cañones. Ademas decide el modo combate del IFCS y lo anuncia.
 */
function tickTorretas(ahora) {
    const porSistema = new Map();
    for (const n of ships.values()) {
        if (!ctx.Disparos.esBlanco(n)) continue;
        let l = porSistema.get(n.systemId);
        if (!l) { l = []; porSistema.set(n.systemId, l); }
        l.push(n);
    }
    const esHostil = (n) => n.isNPC && !n.oficio && Facciones.esHostil(Facciones.de(n), 'piloto');
    for (const ship of ships.values()) {
        if (ship.isNPC || (ship.entityType || 'ship') !== 'ship' || (ship.shipModel && ship.shipModel !== 'scout')) continue;
        if (ship.isDestroyed || ship.guardada) continue;
        const salen = Torretas.paso(ship, porSistema.get(ship.systemId) || [], DT, ahora, { esHostil });
        for (const s of salen) {
            // Un tirador aparte: `dispara` apunta la cadencia del cañon del
            // piloto en la nave que se le pasa, y las torretas no la gastan.
            const pr = ctx.Disparos.dispara({ id: ship.id, systemId: ship.systemId }, s.o, s.d, ahora, ahora, Torretas.TORRETA);
            pr.torreta = s.torreta;
            ctx.registraDisparo(ship, pr, s.blanco);
        }
        const est = ship.torretas;
        // Tras el aviso de una emboscada (emboscadas.js) no se pisa con «modo combate»:
        // los dos son urgentes y el segundo cortaria al que dice por donde vienen.
        if (est.combate && !ship.enCombate && !((ship._emboscadaAvisada || 0) > ahora)) IANave.evento(ship, 'combate_entra');
        ship.enCombate = !!est.combate;
    }
}

// LO QUE ES DE CADA UNO. Los creditos, la bodega y lo que le ofrece la ciudad
// donde esta posado solo le importan al dueño. Antes iban en la entrada de
// cada nave a todo el sistema: cualquiera podia leer la cartera de otro, y
// con comercio entre jugadores eso es informacion que vale dinero.
const CAMPOS_PRIVADOS = ['credits', 'cargoHold', 'cargoUsed', 'cityPrices', 'cityModules', 'lotesPur', 'detectorExtra',
    'cityShips', 'rescatados', 'enCantina', 'torretas'];

/**
 * Manda el estado del sistema: a cada piloto, su propia nave entera y las
 * demas sin CAMPOS_PRIVADOS.
 *
 * DOS FORMAS. El s_world_state de siempre lleva todas las entidades con todos
 * sus campos (~2 KB cada una, 10 veces por segundo: con 30 pilotos juntos
 * eran 765 KB/s por cliente; tests/arbitro_rendimiento.js). El cliente que
 * lo pide al entrar (c_auth con delta: 1) recibe, una vez que tiene una foto
 * completa del sistema, s_world_delta: solo los campos que cambiaron desde
 * el tick anterior ("cambios"; "~campo" es un objeto del que solo van las
 * claves que cambiaron), los que desaparecieron ("quita"), la lista de ids
 * cuando cambia ("ids") y lo que cambio de su propia entrada, con lo privado
 * ("yo": {id, c, q}). El cliente (NetworkManager.gd, _estado_sistema) rehace
 * con eso exactamente los mismos diccionarios (tests/estado_delta.js).
 *
 * Cada mensaje lleva su numero "n" y el anterior del sistema ("previo"): un cliente
 * solo recibe diferencias si tiene justo el anterior (client.wsN); si no
 * (acaba de entrar, cambia de sistema o pide c_world_full), foto completa.
 * Sin clientes de diferencias en el sistema no se guarda ni calcula nada.
 */
/** La entrada tal como la ven los demas: la de un piloto, sin CAMPOS_PRIVADOS. */
function publica(e) {
    if (e.credits === undefined) return e;
    const pub = {};
    for (const k in e) if (!CAMPOS_PRIVADOS.includes(k)) pub[k] = e[k];
    return pub;
}

let _seqEstado = 0;
const _baseEstado = new Map();   // sysId -> { n, ids, ent: Map(id -> Map(campo -> valor o texto)) }
const OBJ = '\u0001';            // marca de los valores que son objeto (se comparan como texto)

/**
 * Lo que cambio de una entrada respecto a `antes` (null: todo): el estado
 * para la proxima vez, las partes del JSON de cambios y los campos que ya no
 * estan. De un objeto plano que solo cambia en parte (ifcs, cabina...) van
 * solo sus claves cambiadas, como "~campo".
 */
function difEntrada(o, antes) {
    const m = new Map(), subs = new Map(), partes = [];
    for (const k in o) {
        const v = o[k];
        if (v === undefined || typeof v === 'function') continue;
        if (v === null || typeof v !== 'object') {
            m.set(k, v);
            if (!antes || antes.m.get(k) !== v) partes.push(JSON.stringify(k) + ':' + JSON.stringify(v));
            continue;
        }
        let txt, sm = null;
        if (Object.getPrototypeOf(v) === Object.prototype) {
            // El texto de cada clave, y con ellas el del objeto (igual que JSON.stringify).
            sm = new Map();
            const ps = [];
            for (const s in v) {
                const t = JSON.stringify(v[s]);
                if (t === undefined) continue;
                sm.set(s, t);
                ps.push(JSON.stringify(s) + ':' + t);
            }
            txt = '{' + ps.join(',') + '}';
            subs.set(k, sm);
        } else {
            txt = JSON.stringify(v);
        }
        m.set(k, OBJ + txt);
        if (antes && antes.m.get(k) === OBJ + txt) continue;
        const sa = sm && antes ? antes.subs.get(k) : null;
        if (sa) {
            let pierde = false;
            for (const s of sa.keys()) if (!sm.has(s)) { pierde = true; break; }
            if (!pierde) {
                const sp = [];
                for (const [s, t] of sm) if (sa.get(s) !== t) sp.push(JSON.stringify(s) + ':' + t);
                partes.push(JSON.stringify('~' + k) + ':{' + sp.join(',') + '}');
                continue;
            }
        }
        partes.push(JSON.stringify(k) + ':' + txt);
    }
    const fuera = [];
    if (antes) for (const k of antes.m.keys()) if (!m.has(k)) fuera.push(k);
    return { est: { m, subs }, partes, fuera };
}

function difundeEstado(sysId, entradas) {
    const pubs = new Array(entradas.length);
    const completas = new Map(); // id -> indice, solo de pilotos
    for (let i = 0; i < entradas.length; i++) {
        const e = entradas[i];
        pubs[i] = publica(e);
        if (e.credits !== undefined) completas.set(e.id, i);
    }
    const clientes = [];
    let hayDelta = false;
    for (const client of ctx.wss.clients) {
        if (client.readyState !== 1 || client.playerSystemId !== sysId) continue;
        clientes.push(client);
        if (client.estadoDelta) hayDelta = true;
    }
    const n = ++_seqEstado;
    const ahora = Date.now();
    const misiles = JSON.stringify(misilesDe(sysId));
    const nombre = JSON.stringify(SOLAR_SYSTEMS[sysId].name);

    // Las diferencias con el tick anterior de este sistema.
    let base = _baseEstado.get(sysId);
    let delta = null;
    if (!hayDelta) {
        _baseEstado.delete(sysId);
        base = null;
    } else {
        const previa = base;
        const ent = new Map();
        const cambios = [];
        const quita = [];
        const ids = new Array(pubs.length);
        for (let i = 0; i < pubs.length; i++) {
            const id = pubs[i].id;
            ids[i] = id;
            const r = difEntrada(pubs[i], previa ? previa.ent.get(id) || null : null);
            if (r.fuera.length) quita.push(JSON.stringify(id) + ':' + JSON.stringify(r.fuera));
            if (r.partes.length) cambios.push(JSON.stringify(id) + ':{' + r.partes.join(',') + '}');
            ent.set(id, r.est);
        }
        const idsTxt = JSON.stringify(ids);
        base = { n, prev: previa ? previa.n : -1, ids: idsTxt, ent };
        _baseEstado.set(sysId, base);
        delta = '{"type":"s_world_delta","systemId":' + JSON.stringify(sysId) + ',"systemName":' + nombre
            + ',"timestamp":' + ahora + ',"n":' + n + ',"previo":' + base.prev
            + (!previa || previa.ids !== idsTxt ? ',"ids":' + idsTxt : '')
            + ',"cambios":{' + cambios.join(',') + '},"quita":{' + quita.join(',') + '},"misiles":' + misiles + ',"yo":';
    }

    // La foto completa, solo si alguien la necesita.
    let publicas = null, cabeza = null, cola = null, comun = null;
    const completa = (i) => {
        if (!publicas) {
            publicas = pubs.map((o) => JSON.stringify(o));
            cabeza = '{"type":"s_world_state","systemId":' + JSON.stringify(sysId) + ',"systemName":' + nombre
                + ',"timestamp":' + ahora + ',"n":' + n + ',"ships":[';
            cola = '],"misiles":' + misiles + '}';
        }
        if (i === undefined) return comun || (comun = cabeza + publicas.join(',') + cola);
        const mias = publicas.slice();
        mias[i] = JSON.stringify(entradas[i]);
        return cabeza + mias.join(',') + cola;
    };
    for (const client of clientes) {
        const i = completas.get(client.playerId);
        if (delta && client.estadoDelta && client.wsSis === sysId && client.wsN === base.prev && base.prev >= 0) {
            // Lo suyo, con lo privado, tambien por diferencias: {id, c (cambios), q (quita)}.
            let yo = 'null';
            if (i !== undefined) {
                const r = difEntrada(entradas[i], client.yoBase || null);
                client.yoBase = r.est;
                yo = '{"id":' + JSON.stringify(entradas[i].id) + ',"c":{' + r.partes.join(',') + '},"q":' + JSON.stringify(r.fuera) + '}';
            } else {
                client.yoBase = null;
            }
            client.send(delta + yo + '}');
        } else {
            client.send(completa(i));
            // Lo propio que acaba de ver entero: la base de su proximo "yo".
            client.yoBase = client.estadoDelta && i !== undefined ? difEntrada(entradas[i], null).est : null;
        }
        client.wsSis = sysId;
        client.wsN = n;
    }
}

module.exports = {
    conecta, arranca, lerpAngle, lerpVal, CAMPOS_PRIVADOS, publica,
};
