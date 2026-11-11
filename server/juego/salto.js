/**
 * SALTO GALACTICO: el mapa de la galaxia y el motor de salto.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 *
 * La galaxia es infinita (galaxia.js): los sistemas generados se cargan la
 * primera vez que alguien va (cargaSistema, en server.js) y ya no se
 * descargan. Las puertas estelares del nucleo siguen como estaban; el salto
 * va de cualquier sistema a cualquier otro a menos de RANGO_SALTO años luz.
 *
 * El servidor manda: el cliente solo pide. Un salto se CARGA unos segundos y
 * se aborta si en ese tiempo la nave baja a la atmosfera, se posa, se guarda
 * o recibe daño -un salto no es una via de escape gratis en mitad de un
 * combate-.
 *
 * EL RITUAL DE LA PALANCA (11/10/2026). Elegir destino en el mapa ya no
 * salta: FIJA EL RUMBO (c_salto) y el motor se carga. Cargado, se queda
 * LISTO y espera: el piloto tiene que poner el morro hacia la estrella de
 * destino (Galaxia.direccion: a menos de `salto_alinea_grados`), llevar la
 * nave hacia alla a `salto_vel_min` o mas y tirar de la palanca de salto
 * (c_salto_palanca; en la cabina, la mano del piloto la sube). Entonces la
 * nave ENTRA en el salto -las estrellas se estiran en el cliente- y a los
 * `salto_entrada_s` cambia de sistema. Fases de ship.saltoCarga.fase:
 *
 *     carga  ->  listo  ->  entrada  ->  (cambio de sistema, 'hecho')
 *
 * Mensajes s_salto.estado: cargando, listo, entrando, hecho, cancelado,
 * rechazado y palanca_no (la palanca no entra: desalineado o lenta; el
 * motor sigue listo).
 */

const Sistemas = require('../sistemas_nave');
const Ajustes = require('../ajustes');
const Galaxia = require('../galaxia');
const Combustible = require('../combustible');
const IANave = require('../ia_nave');
// Los sistemas nuevos se preparan en otro hilo mientras carga el motor.
const Generador = require('../generador_sistemas.js');
// Lo mas que una nave espera en el tunel a que su otro hilo acabe el sistema (si el
// hilo se cae deja de estar pendiente y se hace aqui al momento).
const ESPERA_GENERADOR_MS = 60000;

let ctx;
let SOLAR_SYSTEMS, aduana, citiesForSystem, enviaCajas, ships, syncHeadingFromAngles, socketDe;

function conecta(c) {
    ctx = c;
    ({ SOLAR_SYSTEMS, aduana, citiesForSystem, enviaCajas, ships, syncHeadingFromAngles, socketDe } = ctx);
}

// Segundos de carga del motor de salto.
const CARGA_SALTO_MS = 6000;

// EL HELIO-3 (gas.js): el motor de salto llega a RANGO_SALTO años luz con
// el combustible de siempre. Inyectando Helio-3 de la bodega llega hasta
// HELIO_RANGO, a HELIO_POR_AL unidades por cada año luz de mas. Es lo que
// hace de los gigantes gaseosos las gasolineras de las rutas largas, y lo
// que obliga a decidir entre venderlo caro en un astillero o quemarlo.
const HELIO_RANGO = 8.0;
const HELIO_POR_AL = 2;
const HELIO = 'Helio-3';

/** Unidades de Helio-3 que pide un salto de `d` años luz (0 dentro del rango normal). */
function helioPara(d) {
    if (!(d > Ajustes.valor('salto_alcance') + 1e-9)) return 0;
    return Math.ceil((d - Ajustes.valor('salto_alcance')) * Ajustes.valor('salto_helio_por_al') - 1e-9);
}

function helioDe(ship) {
    return Math.floor((ship.cargoHold && ship.cargoHold[HELIO]) || 0);
}

/**
 * Lleva una nave a otro sistema y se lo cuenta a su cliente. Lo usan el salto
 * galactico y las puertas estelares: una sola cuenta para "cambiar de
 * sistema", o acabarian haciendo cosas distintas (la aduana, por ejemplo).
 */
function cambiaDeSistema(ship, socket, destino, llegada, como) {
    aduana(ship, socket, SOLAR_SYSTEMS[ship.systemId], SOLAR_SYSTEMS[destino]);
    // Los viajeros a bordo: el salto les cuesta y, en las puertas de alta seguridad, la aduana de
    // pasaje (juego/viajeros.js, fase 5 de pasajeros)
    if (ctx.saltoViajeros) ctx.saltoViajeros(ship, SOLAR_SYSTEMS[ship.systemId], SOLAR_SYSTEMS[destino]);
    // Un intercambio a medias no viaja: se cierra sin mover nada (comercio.js).
    require('../comercio').alCambiar(ship, 'otro_sistema');
    syncHeadingFromAngles(ship);
    console.log(`[${como}] ${ship.name} va de ${ship.systemId} a ${destino}`);
    ship.systemId = destino;
    if (socket) socket.playerSystemId = destino;
    ship.x = llegada.x; ship.y = llegada.y; ship.z = llegada.z;
    ship.vx = 0; ship.vy = 0; ship.vz = 0;
    ship.isNavigating = false;
    ship.isWarping = false;
    ship.isMining = false;
    ship.lockedTargetId = null;
    ship.formacionId = null;
    ship.saltoCarga = null;
    if (socket) {
        socket.send(JSON.stringify({
            type: 's_system_changed',
            systemId: destino,
            systemName: SOLAR_SYSTEMS[destino].name,
            spawnX: ship.x, spawnY: ship.y, spawnZ: ship.z,
            planetCities: citiesForSystem(destino, ship.token),
        }));
        enviaCajas(socket, ship);
    }
    // Quien iba de visita dentro no salta de pie: vuelve a sus mandos y su nave
    // salta con esta, al lado (juego/a_bordo.js).
    if (ctx.ABordo) ctx.ABordo.alSaltar(ship, destino, llegada, (v, s, d, l) => cambiaDeSistema(v, s, d, l, como), socketDe);
}

/** Donde aparece quien llega a un sistema por salto (no por puerta). */
function puntoDeLlegada(sysId) {
    const s = SOLAR_SYSTEMS[sysId];
    if (s && s.llegada) return { ...s.llegada };
    // El nucleo no tiene llegada escrita: junto a su estacion, como al nacer.
    const est = s && s.entities.find((e) => e.type === 'station');
    return est ? { x: est.x, y: est.y + 20, z: est.z + 160 } : { x: 0, y: 20, z: 160 };
}

function nombresNucleo() {
    const out = {};
    for (const id of Object.keys(Galaxia.NUCLEO)) out[id] = SOLAR_SYSTEMS[id] ? SOLAR_SYSTEMS[id].name : id;
    return out;
}

/** El mapa alrededor del sistema donde esta la nave. */
function enviaMapa(ship, socket) {
    const mapa = Galaxia.mapaDesde(ship.systemId, nombresNucleo());
    if (!mapa) return;
    // Los ya cargados -visitados por alguien-, para pintarlos distinto.
    for (const e of mapa.estrellas) e.conocido = !!SOLAR_SYSTEMS[e.id];
    mapa.carga = ship.saltoCarga ? { destino: ship.saltoCarga.destino, quedaMs: Math.max(0, ship.saltoCarga.hasta - Date.now()),
        ...datosGuia(ship) } : null;
    // Hasta donde llega con el Helio-3 que lleva, y a cuanto sale el año luz.
    mapa.rangoHelio = Ajustes.valor('salto_alcance_helio');
    mapa.helio = helioDe(ship);
    mapa.helioPorAl = Ajustes.valor('salto_helio_por_al');
    // Compañeros de escuadron y amigos conectados (grupos.js), con su
    // estrella aunque quede fuera del radio del mapa: hay que poder ir.
    mapa.companeros = require('../grupos.js').paraMapa(ship.token);
    const centro = Galaxia.estrellaDe(ship.systemId);
    for (const cp of mapa.companeros) {
        if (mapa.estrellas.some((e) => e.id === cp.sistema)) continue;
        const e = Galaxia.estrellaDe(cp.sistema);
        if (e && centro) mapa.estrellas.push(Object.assign(Galaxia.entradaMapa(e, centro, nombresNucleo()),
            { conocido: !!SOLAR_SYSTEMS[cp.sistema] }));
    }
    socket.send(JSON.stringify({ type: 's_mapa_galaxia', ...mapa }));
}

/** Por que esta nave no puede saltar ahora mismo, o '' si puede. */
function impideSalto(ship) {
    if (ship.isLanded) return 'posada';
    if (ship.isParked || ship.guardada) return 'aparcada';
    if (ship.isInAtmosphere) return 'atmosfera';
    if (ship.isDestroyed) return 'destruida';
    if (!Combustible.puedeSaltar(ship)) return 'sin_combustible';
    const fx = Sistemas.fxDe(ship);
    if (fx && fx.salto <= 0) return 'impulsor_averiado';
    return '';
}

function vida(ship) {
    return (ship.shield || 0) + (ship.armor || 0) + (ship.hull || 0);
}

/** Donde queda la estrella de destino, vista desde el sistema de la nave. */
function direccionSalto(ship, destino) {
    return Galaxia.direccion(ship.systemId, destino);
}

/**
 * ¿Entra la palanca? motivo '' si si; si no 'desalineado' o 'lenta'. Con el
 * angulo del morro a la estrella (grados) y la velocidad hacia ella (m/s).
 * Cuenta la velocidad HACIA la estrella, no la total: derrapar no vale.
 */
function compruebaPalanca(ship, dir) {
    const f = { x: ship.headingX || 0, y: ship.headingY || 0, z: ship.headingZ || 0 };
    const nf = Math.hypot(f.x, f.y, f.z) || 1;
    const c = (f.x * dir.x + f.y * dir.y + f.z * dir.z) / nf;
    const angulo = (Math.acos(Math.max(-1, Math.min(1, c))) * 180) / Math.PI;
    const vel = (ship.vx || 0) * dir.x + (ship.vy || 0) * dir.y + (ship.vz || 0) * dir.z;
    let motivo = '';
    if (angulo > Ajustes.valor('salto_alinea_grados') + 1e-6) motivo = 'desalineado';
    else if (vel < Ajustes.valor('salto_vel_min') - 1e-6) motivo = 'lenta';
    return { motivo, angulo: Math.round(angulo * 10) / 10, vel: Math.round(vel * 10) / 10 };
}

/** Lo que el cliente necesita para guiar al piloto (va en cada s_salto). */
function datosGuia(ship) {
    const c = ship.saltoCarga;
    return {
        dir: c.dir, fase: c.fase,
        alinea: Ajustes.valor('salto_alinea_grados'), velMin: Ajustes.valor('salto_vel_min'),
    };
}

function pideSalto(ship, socket, destino) {
    const responde = (estado, extra = {}) =>
        socket.send(JSON.stringify({ type: 's_salto', estado, destino, ...extra }));
    if (typeof destino !== 'string' || destino === ship.systemId) return responde('rechazado', { motivo: 'destino' });
    const d = Galaxia.distancia(ship.systemId, destino);
    if (!Number.isFinite(d)) return responde('rechazado', { motivo: 'destino' });
    if (d > Ajustes.valor('salto_alcance_helio') + 1e-9) return responde('rechazado', { motivo: 'lejos', distancia: d });
    const helio = helioPara(d);
    if (helio > helioDe(ship)) {
        IANave.evento(ship, 'salto_sin_helio');
        return responde('rechazado', { motivo: 'sin_helio', distancia: d, helio: helioDe(ship), necesita: helio });
    }
    const motivo = impideSalto(ship);
    if (motivo === 'sin_combustible') {
        IANave.evento(ship, 'salto_sin_combustible');
        return responde('rechazado', { motivo, combustible: Math.floor(ship.combustible || 0),
            necesita: Ajustes.valor('combustible_salto') });
    }
    if (motivo) return responde('rechazado', { motivo });
    const dir = direccionSalto(ship, destino);
    if (!dir) return responde('rechazado', { motivo: 'destino' });
    ship.saltoCarga = { destino, dir, fase: 'carga', hasta: Date.now() + (Ajustes.valor('salto_carga_s') * 1000),
        vida: vida(ship), helio };
    // Un sistema que nadie ha visitado se empieza a preparar ya, en otro hilo,
    // mientras carga el motor: al llegar no para el servidor (generador_sistemas.js).
    if (!SOLAR_SYSTEMS[destino]) Generador.pide(destino);
    if (helio > 0) IANave.evento(ship, 'salto_helio');
    else IANave.evento(ship, 'salto_rumbo');
    responde('cargando', { segundos: (Ajustes.valor('salto_carga_s') * 1000) / 1000, distancia: d, helio, ...datosGuia(ship) });
}

/**
 * El piloto tira de la palanca de salto. Solo con el motor listo, el morro
 * hacia la estrella y velocidad hacia ella; si no, 'palanca_no' y el motor
 * sigue listo (no se pierde la carga por tirar antes de tiempo).
 */
function tiraPalanca(ship, socket) {
    const c = ship.saltoCarga;
    const responde = (estado, extra = {}) =>
        socket.send(JSON.stringify({ type: 's_salto', estado, destino: c ? c.destino : null, ...extra }));
    if (!c) return responde('palanca_no', { motivo: 'sin_rumbo' });
    if (c.fase === 'carga') return responde('palanca_no', { motivo: 'cargando', ...datosGuia(ship) });
    if (c.fase !== 'listo') return;
    const p = compruebaPalanca(ship, c.dir);
    if (p.motivo) {
        IANave.evento(ship, p.motivo === 'lenta' ? 'salto_lenta' : 'salto_desalineado');
        return responde('palanca_no', { ...p, ...datosGuia(ship) });
    }
    c.fase = 'entrada';
    c.entra = Date.now() + Ajustes.valor('salto_entrada_s') * 1000;
    console.log(`[SALTO GALACTICO] ${ship.name} tira de la palanca hacia ${c.destino} (${p.angulo} grados, ${p.vel} m/s)`);
    responde('entrando', { segundos: Ajustes.valor('salto_entrada_s'), ...datosGuia(ship) });
}

function cancelaSalto(ship, socket, motivo) {
    if (!ship.saltoCarga) return;
    const destino = ship.saltoCarga.destino;
    ship.saltoCarga = null;
    if (socket) socket.send(JSON.stringify({ type: 's_salto', estado: 'cancelado', destino, motivo }));
}

/** Cada decima: las cargas que acaban saltan, las que ya no pueden se cancelan. */
function tickSaltos() {
    const ahora = Date.now();
    for (const ship of ships.values()) {
        if (!ship.saltoCarga || ship.isNPC) continue;
        const socket = socketDe(ship);
        const c = ship.saltoCarga;
        // Con la palanca ya arriba no hay vuelta atras: un disparo en ese
        // segundo y medio no deja la nave a medias entre dos sistemas. Antes,
        // cargando o esperando lista, cualquier daño la descarga.
        const dano = c.fase !== 'entrada' && vida(ship) < c.vida - 1e-6;
        const motivo = impideSalto(ship) || (dano ? 'dano' : '');
        if (motivo) { cancelaSalto(ship, socket, motivo); continue; }
        // El helio se mira hasta el ultimo momento: venderlo a medio cargar
        // no puede dejar saltar gratis.
        if ((c.helio || 0) > helioDe(ship)) { cancelaSalto(ship, socket, 'sin_helio'); continue; }
        if (c.fase === 'carga') {
            if (ahora < c.hasta) continue;
            // Cargado: no salta solo. Espera la palanca (tiraPalanca).
            c.fase = 'listo';
            IANave.evento(ship, 'salto_listo');
            if (socket) socket.send(JSON.stringify({ type: 's_salto', estado: 'listo', destino: c.destino, ...datosGuia(ship) }));
            continue;
        }
        if (c.fase !== 'entrada' || ahora < c.entra) continue;
        const destino = ship.saltoCarga.destino;
        const helio = ship.saltoCarga.helio || 0;
        // Si su otro hilo aun lo esta preparando, la nave sigue en el tunel un
        // poco mas (como mucho ESPERA_GENERADOR_MS; luego se hace aqui).
        if (!SOLAR_SYSTEMS[destino] && Generador.pendiente(destino) && ahora - c.entra < ESPERA_GENERADOR_MS) continue;
        // El sistema se genera y se carga ahora, si nadie habia ido antes.
        if (!ctx.cargaSistema(destino)) { cancelaSalto(ship, socket, 'destino'); continue; }
        Combustible.cobraSalto(ship);
        if (helio > 0) ship.cargoHold[HELIO] = helioDe(ship) - helio;
        cambiaDeSistema(ship, socket, destino, puntoDeLlegada(destino), 'SALTO GALACTICO');
        require('../novato').hito(ship, 'primer_salto');
        if (socket) socket.send(JSON.stringify({ type: 's_salto', estado: 'hecho', destino }));
    }
}

/**
 * Tras leer la ficha de un piloto: si estaba en un sistema generado que aun
 * no esta cargado (el servidor acaba de arrancar y nadie lo habia
 * visitado... o el archivo de visitados se perdio), se carga. Si el id no es
 * de ningun sistema, vuelve al de inicio en vez de quedarse en el vacio.
 */
function asegurarSistemaDe(ship) {
    if (SOLAR_SYSTEMS[ship.systemId]) return;
    if (ctx.cargaSistema(ship.systemId)) return;
    console.log(`[GALAXIA] ${ship.name} estaba en un sistema que no existe (${ship.systemId}): vuelve al de inicio`);
    ship.systemId = Galaxia.SISTEMA_INICIO;
    const ll = puntoDeLlegada(Galaxia.SISTEMA_INICIO);
    ship.x = ll.x; ship.y = ll.y; ship.z = ll.z;
    ship.isLanded = false;
    ship.isParked = false;
}

function arranca() {
    setInterval(tickSaltos, 100);
}

module.exports = {
    conecta, arranca, cambiaDeSistema, puntoDeLlegada, enviaMapa, pideSalto, cancelaSalto, tiraPalanca,
    tickSaltos, asegurarSistemaDe, CARGA_SALTO_MS, HELIO_RANGO, HELIO_POR_AL, helioPara, compruebaPalanca,
};
