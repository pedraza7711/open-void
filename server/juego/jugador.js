/**
 * EL PILOTO: muerte, ficha, ropa y reaparicion.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 */

// Los sistemas de a bordo (sistemas_nave/): al reaparecer, la nave sale reparada.
const Sistemas = require('../sistemas_nave');
const Ajustes = require('../ajustes');
// Las libreas de la nave (pinturas.js): se limpian y se mandan al entrar.
const Pinturas = require('../pinturas');

let ctx;
let CARGA_NOTICIABLE, Cajas, DecoTienda, IANave, Persist, RESPAWN_ARMOR_FRACTION,
    RESPAWN_HULL_FRACTION, RESPAWN_SECONDS, RESPAWN_SPREAD, Radio, Ropa, SOLAR_SYSTEMS, Viviendas,
    getGroundRadius, pierdeCargaDe, saleDeEstacion, sendToPlayer, ships, stationOfSystem,
    syncHeadingFromAngles;

function conecta(c) {
    ctx = c;
    ({ CARGA_NOTICIABLE, Cajas, DecoTienda, IANave, Persist, RESPAWN_ARMOR_FRACTION,
    RESPAWN_HULL_FRACTION, RESPAWN_SECONDS, RESPAWN_SPREAD, Radio, Ropa, SOLAR_SYSTEMS, Viviendas,
    getGroundRadius, pierdeCargaDe, saleDeEstacion, sendToPlayer, ships, stationOfSystem,
    syncHeadingFromAngles } = ctx);
}

function mataJugador(ship, killer) {
    const nombreAsesino = killer ? killer.name : '';
    IANave.evento(ship, 'muerte');
    // Un intercambio a medias se cierra sin mover nada (comercio.js).
    require('../comercio').alCambiar(ship, 'muerto');
    if (ship.enEstacion) saleDeEstacion(ship, 'nave_destruida', false);
    // La radio: un derribo entre pilotos, y una bodega cara que se pierde.
    // Se mira ANTES de pierdeCargaDe, que la vacia.
    if (killer && !killer.isNPC && killer.id !== ship.id) {
        Radio.suceso('derribo', { piloto: ship.name, asesino: killer.name, sistema: ship.systemId });
    }
    const valorPerdido = ship.token
        ? Cajas.enBodega(ship.token).reduce((a, c) => a + (c.valor || 0), 0) : 0;
    if (valorPerdido >= Ajustes.valor('carga_noticiable')) {
        Radio.suceso('carga', { piloto: ship.name, creditos: valorPerdido, sistema: ship.systemId });
    }
    // Su escolta falla, y su carga (mineral y cajas propias) y lo ajeno que
    // llevaba caen en contenedores (contenedores.js). Lo de contrato sigue
    // su camino de siempre en pierdeCargaDe.
    require('../escoltas').alMorir(ship);
    // El piloto nuevo (novato.js) conserva su mineral y sus cajas propias: lo
    // de contrato si se pierde, como a todos (es carga ajena).
    const protegido = require('../novato').protegido(ship);
    if (!protegido) require('../contenedores').alMorir(ship);
    pierdeCargaDe(ship, 'destruida', protegido);
    // Los encargos de viajeros fallan (la guardia rescata a los viajeros: juego/viajeros.js).
    ctx.fallanViajerosDe(ship);
    console.log(`[MUERTE] ${ship.name} destruido por ${nombreAsesino || 'causas desconocidas'}`);

    sendToPlayer(ship.id, {
        type: 's_you_died',
        killerId: killer ? killer.id : '',
        killerName: nombreAsesino,
        seconds: Ajustes.valor('reaparicion_s'),
    });

    setTimeout(() => {
        // El jugador puede haberse desconectado mientras estaba muerto: al
        // desconectar se hace ships.delete(playerId), asi que esta nave
        // seria un objeto huerfano y revivirla no reviviria a nadie.
        if (ships.get(ship.id) !== ship) return;
        reapareceJugador(ship);
    }, Ajustes.valor('reaparicion_s') * 1000);
}

/** Guarda la ficha de un piloto ahora mismo, sin esperar al guardado periodico. */
function guardaFichaDe(ship) {
    if (!ship.token) return;
    Persist.anotaFicha(ship.token, ship);
    Persist.guardaEnDisco();
}

/** Le dice al piloto que piezas de decoracion tiene, y si tiene el catalogo entero. */
function enviaInventarioDeco(socket, ship) {
    socket.send(JSON.stringify(Object.assign({ type: 's_deco_inventory' }, DecoTienda.paraCliente(ship))));
}

/** Kit de mudanza: una vez, al tener casa. Devuelve true si se le acaba de dar. */
// ------------------------------------------------------------
//  ROPA (ver ropa.js)
// ------------------------------------------------------------

/** El inventario de ropa y lo que lleva puesto, a su dueño. */
function enviaRopa(socket, ship) {
    if (!socket) return;
    socket.send(JSON.stringify(Object.assign({ type: 's_ropa_inventario', look: ship.footLook || '' },
        Ropa.paraCliente(ship))));
}

/** Pone el look (si es valido y todo es suyo) en la nave y en su pasajero. */
function ponLook(ship, socket, look) {
    const r = Ropa.leeLook(look, ship);
    if (!r.ok) {
        if (socket) socket.send(JSON.stringify({ type: 's_look_result', ok: false, motivo: r.motivo, id: r.id || '' }));
        return false;
    }
    ship.footLook = look;
    ship.footAtuendo = Ropa.atuendoDeLook(look);
    if (socket && socket.pasajeroId && ships.has(socket.pasajeroId)) {
        const pas = ships.get(socket.pasajeroId);
        pas.footLook = ship.footLook;
        pas.footAtuendo = ship.footAtuendo;
    }
    if (socket) socket.send(JSON.stringify({ type: 's_look_result', ok: true, look }));
    guardaFichaDe(ship);
    return true;
}

/** Un conjunto entero por su nombre de siempre ("Femenino_Piloto"), si es suyo. */
function ponAtuendoEntero(ship, socket, nombre) {
    const fem = nombre.startsWith('Femenino_');
    const conjunto = fem ? nombre.slice('Femenino_'.length) : nombre;
    const look = Ropa.lookDeConjunto(conjunto || 'Piloto', fem ? 'Femenino' : 'Masculino');
    return look ? ponLook(ship, socket, look) : false;
}

/** Al entrar: el traje de la primera vez, el catalogo y lo que tiene. */
function ropaAlEntrar(socket, ship) {
    if (Ropa.daKit(ship)) guardaFichaDe(ship);
    // Un piloto de antes de que la ropa se comprase, o nuevo: va de Piloto.
    if (!ship.footLook || !Ropa.leeLook(ship.footLook, ship).ok) {
        ship.footLook = Ropa.lookDeConjunto('Piloto', ship.footAtuendo && ship.footAtuendo.startsWith('Femenino_')
            ? 'Femenino' : 'Masculino');
        ship.footAtuendo = Ropa.atuendoDeLook(ship.footLook);
    }
    socket.send(JSON.stringify({ type: 's_ropa_catalogo', catalogo: Ropa.catalogoParaCliente() }));
    enviaRopa(socket, ship);
    // Y las libreas de la nave: el catalogo (para pintar tambien las de los
    // demas) y las suyas.
    Pinturas.alEntrar(ship);
    socket.send(JSON.stringify({ type: 's_pintura_catalogo', libreas: Pinturas.catalogoParaCliente() }));
    enviaPinturas(socket, ship);
}

function enviaPinturas(socket, ship) {
    if (!socket) return;
    socket.send(JSON.stringify(Object.assign({ type: 's_pintura_inventario' }, Pinturas.paraCliente(ship))));
}

function daKitSiToca(ship) {
    if (!ship.token || !Viviendas.deLJugador(ship.token)) return false;
    if (!DecoTienda.daKit(ship)) return false;
    guardaFichaDe(ship);
    return true;
}

/**
 * Deja la nave POSADA en el suelo, a 15 m de la casa. Devuelve false si el
 * planeta de la casa no esta en el mundo. Sirve para reaparecer en casa y
 * para los bancos de pruebas.
 */
function posaJuntoACasa(ship, casa) {
    const planeta = casa && ships.get(casa.planetId);
    if (!planeta) return false;
    const n = { x: casa.nx, y: casa.ny, z: casa.nz };
    let t = { x: n.z, y: 0, z: -n.x };
    const lt = Math.hypot(t.x, t.z) || 1;
    t = { x: t.x / lt, y: 0, z: t.z / lt };
    const px = n.x * casa.deckRadius + t.x * 15;
    const py = n.y * casa.deckRadius;
    const pz = n.z * casa.deckRadius + t.z * 15;
    const lp = Math.hypot(px, py, pz);
    const d = { x: px / lp, y: py / lp, z: pz / lp };
    const r = getGroundRadius(planeta, d.x, d.y, d.z);
    ship.systemId = casa.systemId;
    ship.x = planeta.x + d.x * r; ship.y = planeta.y + d.y * r; ship.z = planeta.z + d.z * r;
    ship.isLanded = true; ship.landedOnId = planeta.id;
    ship.isOnFoot = false;
    ship.speed = 0; ship.targetSpeed = 0;
    ship.vx = 0; ship.vy = 0; ship.vz = 0;
    return true;
}

/**
 * Devuelve al jugador al juego junto a la estacion de SU sistema.
 *
 * Restaurar la vida no basta: hay que limpiar tambien las ordenes que
 * tuviera dadas. Si muere navegando, minando o descendiendo a un planeta,
 * esos indicadores siguen puestos y al revivir la nave retomaria una
 * maniobra que ya no tiene sentido, desde un sitio completamente distinto.
 */
function reapareceJugador(ship) {
    // Si el jugador lo pidio, reaparece en su casa -solo si esta en el mismo
    // sistema que ella: cambiar de sistema al morir es otra historia-.
    const casaR = Viviendas.deLJugador(ship.token);
    const enCasa = !!(casaR && casaR.reaparecer === true && casaR.systemId === ship.systemId
        && ships.get(casaR.planetId));
    const estacion = stationOfSystem(ship.systemId);
    const centro = estacion || { x: 0, y: 0, z: 0 };
    ship.x = centro.x + (Math.random() - 0.5) * Ajustes.valor('reaparicion_dispersion');
    ship.y = centro.y + (Math.random() - 0.5) * Ajustes.valor('reaparicion_dispersion') * 0.4;
    ship.z = centro.z + (Math.random() - 0.5) * Ajustes.valor('reaparicion_dispersion');

    // El escudo y el condensador vuelven enteros porque se regeneran
    // solos de todas formas; el blindaje y el casco no, y esos son la
    // factura que el jugador paga en una ciudad.
    ship.shield = ship.maxShield;
    ship.capacitor = ship.maxCapacitor;
    // Los sistemas de a bordo vuelven funcionando, pero gastados: todas las
    // piezas al 60 % (decidido el 16-10-2026; antes volvian nuevas y morir
    // salia mas barato que reparar). El piloto nuevo (novato.js) se libra.
    if (require('../novato').protegido(ship)) Sistemas.reparaTodo(ship);
    else Sistemas.desgastaAlReaparecer(ship);
    ship.armor = Math.max(1, Math.round(ship.maxArmor * Ajustes.valor('reaparicion_blindaje')));
    ship.hull = Math.max(1, Math.round(ship.maxHull * Ajustes.valor('reaparicion_casco')));

    ship.isDestroyed = false;
    ship.speed = 0; ship.targetSpeed = 0;
    ship.vx = 0; ship.vy = 0; ship.vz = 0;
    // La nave nueva sale sin hielo (ifcs.js, HIELO_*).
    ship.ifcsHielo = 0; ship.ifcsEmpA = 0;
    ship.isNavigating = false;
    ship.isWarping = false;
    ship.isMining = false;
    ship.miningTargetId = null;
    ship.isMiningPlanet = false;
    ship.planetMiningTargetId = null;
    ship.followTargetId = null;
    ship.formacionId = null;
    ship.lockedTargetId = null;
    ship.isFiringWeapon = false;
    ship.isLanded = false;
    ship.landedOnId = null;
    ship.landedCity = "";
    ship.landedCityId = "";
    ship.landedCityRole = "";
    ship.townCityId = "";
    ship.landingMode = false;
    ship.climbMode = false;
    ship.manualFlight = false;
    ship.isInAtmosphere = false;
    ship.altitude = 0;
    ship.inYaw = 0; ship.inPitch = 0; ship.inRoll = 0;
    ship.inThrottle = 0; ship.inLift = 0;

    // Deja morro y vertical coherentes con rotY/rotX, que es lo que hace
    // el servidor al crear una nave (ver el manejador de conexion).
    syncHeadingFromAngles(ship);

    if (enCasa) posaJuntoACasa(ship, casaR);

    console.log(`[REAPARICION] ${ship.name} vuelve junto a `
        + (enCasa ? 'su casa' : (estacion ? estacion.name : 'el centro del sistema')));

    sendToPlayer(ship.id, {
        type: 's_respawn',
        x: Number(ship.x.toFixed(2)),
        y: Number(ship.y.toFixed(2)),
        z: Number(ship.z.toFixed(2)),
        stationName: enCasa ? '' : (estacion ? estacion.name : ''),
        enCasa: enCasa,
        systemName: (SOLAR_SYSTEMS[ship.systemId] || {}).name || ship.systemId,
        hull: ship.hull,
        armor: ship.armor,
    });
    // Los sistemas como vuelven (gastados): el escaner y la MFD lo enseñan ya.
    sendToPlayer(ship.id, { type: 's_sistemas', estado: Sistemas.paraCliente(ship) });
    IANave.evento(ship, 'reaparicion');
}

module.exports = {
    conecta, mataJugador, guardaFichaDe, enviaInventarioDeco, enviaRopa, ponLook, ponAtuendoEntero,
    ropaAlEntrar, enviaPinturas, daKitSiToca, posaJuntoACasa, reapareceJugador,
};
