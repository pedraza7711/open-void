/**
 * A BORDO DE LA NAVE DE OTRO: viajar de pasajero.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx).
 *
 * Un pasajero (createPasajero, en server.js) es alguien caminando dentro de la nave
 * de otro. Antes vivia solo mientras la nave estaba posada: al despegar se le echaba
 * y su cliente lo devolvia a donde se habia subido. Ahora VIAJA: la nave despega con
 * el dentro, y al bajarse esta donde la nave este AHORA.
 *
 * Su propia nave (la del dueño del pasajero, `p.dueno`) se queda posada donde la dejo
 * mientras viaja y le SIGUE al bajarse (decidido con el usuario el 11/10/2026: nadie
 * se queda tirado en la otra punta del planeta):
 *
 *   se baja por la rampa lejos de donde subio  -> su nave queda posada al lado (posaJuntoA)
 *   la nave entra en el almacen de una ciudad  -> la suya queda guardada en ese almacen
 *                                                 (la pide en el terminal, como siempre)
 *   la nave salta a otro sistema               -> ninguno va de pie en un salto: vuelve a
 *                                                 sus mandos y su nave salta al lado
 *
 * Lejos = la nave anfitriona se ha movido mas de MOVIDA_M desde que el pasajero subio.
 */

const HangarC = require('../hangar_ciudad');

let ctx;
let ships, getGroundRadius, broadcastEventToSystem, guardaFichaDe;

function conecta(c) {
    ctx = c;
    ({ ships, getGroundRadius, broadcastEventToSystem, guardaFichaDe } = ctx);
}

// Cuanto tiene que haberse movido la nave anfitriona para que bajarse sea "en otro sitio".
const MOVIDA_M = 30;
// A que distancia del costado de la anfitriona queda posada la nave del pasajero.
const AL_LADO_M = 34;

const ORIENTACION = ['rotX', 'rotY', 'rotZ', 'headingX', 'headingY', 'headingZ', 'upX', 'upY', 'upZ'];

/** Los pasajeros que van dentro de una nave: [[id, pasajero], ...]. */
function pasajerosDe(shipId) {
    const out = [];
    for (const [pid, p] of ships.entries()) {
        if (p.entityType === 'pasajero' && p.insideShipId === shipId) out.push([pid, p]);
    }
    return out;
}

/** Saca a UN pasajero: se borra y su cliente sale del interior (s_sale_interior). */
function expulsaPasajero(pid, p, motivo) {
    ships.delete(pid);
    broadcastEventToSystem(p.systemId, { type: 's_sale_interior', pasajeroId: pid, motivo, insideShipId: p.insideShipId });
}

/** ¿Se ha movido la anfitriona desde que el pasajero subio? */
function haViajado(p, host) {
    if (!host || p.hostX0 === undefined) return false;
    return Math.hypot(host.x - p.hostX0, host.y - p.hostY0, host.z - p.hostZ0) > MOVIDA_M
        || (host.landedOnId || null) !== (p.hostLandedOn0 || null);
}

function _copiaOrientacion(de, a) {
    for (const k of ORIENTACION) if (de[k] !== undefined) a[k] = de[k];
}

function _quieta(n) {
    n.speed = 0; n.targetSpeed = 0;
    n.vx = 0; n.vy = 0; n.vz = 0;
    n.isNavigating = false;
    n.isWarping = false;
    n.followTargetId = null;
    n.formacionId = null;
    n.landingMode = false;
    n.climbMode = false;
    n.isParked = false;
    n.inYaw = 0; n.inPitch = 0; n.inRoll = 0; n.inThrottle = 0; n.inLift = 0;
}

/**
 * Deja la nave `v` POSADA en el suelo, a AL_LADO_M del costado de `host`, mirando
 * como ella. Si `host` no esta sobre un planeta no hace nada (false).
 */
function posaJuntoA(v, host) {
    const planeta = ships.get(host.landedOnId) || null;
    if (!planeta || planeta.entityType !== 'planet') return false;
    const ux = host.x - planeta.x, uy = host.y - planeta.y, uz = host.z - planeta.z;
    const lu = Math.hypot(ux, uy, uz) || 1;
    const n = { x: ux / lu, y: uy / lu, z: uz / lu };
    // El costado de la anfitriona: su morro cruzado con la vertical. Sin morro util, cualquier tangente.
    let h = { x: host.headingX || 0, y: host.headingY || 0, z: host.headingZ || 1 };
    let lado = { x: h.y * n.z - h.z * n.y, y: h.z * n.x - h.x * n.z, z: h.x * n.y - h.y * n.x };
    let ll = Math.hypot(lado.x, lado.y, lado.z);
    if (ll < 1e-3) {
        lado = { x: n.z, y: 0, z: -n.x };
        ll = Math.hypot(lado.x, lado.y, lado.z) || 1;
    }
    const px = host.x + (lado.x / ll) * AL_LADO_M - planeta.x;
    const py = host.y + (lado.y / ll) * AL_LADO_M - planeta.y;
    const pz = host.z + (lado.z / ll) * AL_LADO_M - planeta.z;
    const lp = Math.hypot(px, py, pz) || 1;
    const d = { x: px / lp, y: py / lp, z: pz / lp };
    const r = getGroundRadius(planeta, d.x, d.y, d.z);
    HangarC.libera(v);
    _quieta(v);
    v.systemId = host.systemId;
    v.x = planeta.x + d.x * r; v.y = planeta.y + d.y * r; v.z = planeta.z + d.z * r;
    _copiaOrientacion(host, v);
    v.isLanded = true;
    v.landedOnId = planeta.id;
    v.amarizada = false;
    v.guardada = false;
    // En un puesto queda en el puesto, como la anfitriona. Ciudad no: en ciudad se aterriza en la
    // plataforma del hangar, y esa la lleva guardaEnCiudad.
    v.landedCity = '';
    v.landedCityId = '';
    v.landedCityRole = '';
    v.landedPuestoId = host.landedPuestoId || '';
    v.isOnFoot = true;
    v.footInt = null;
    return true;
}

/** La nave `v` queda GUARDADA en el almacen de la ciudad donde `host` acaba de entrar. */
function guardaEnCiudad(v, host, ciudadId) {
    HangarC.libera(v);
    _quieta(v);
    v.systemId = host.systemId;
    v.x = host.x; v.y = host.y; v.z = host.z;
    _copiaOrientacion(host, v);
    v.isLanded = true;
    v.landedOnId = host.landedOnId;
    v.amarizada = false;
    v.landedCity = host.landedCity || '';
    v.landedCityId = ciudadId;
    v.landedCityRole = host.landedCityRole || '';
    v.landedPuestoId = '';
    HangarC.guarda(v, ciudadId);
    v.guardada = true;
    v.isOnFoot = true;
    v.footInt = null;
    v.footX = host.x; v.footY = host.y; v.footZ = host.z;
}

/**
 * Se baja un pasajero por la rampa (c_sale_interior). Si la anfitriona ha viajado,
 * su nave le sigue y queda posada al lado. Devuelve true si se ha movido.
 */
function alBajar(p, v) {
    const host = ships.get(p.insideShipId);
    if (!v || !host || !haViajado(p, host)) return false;
    if (!(host.isLanded || host.isParked)) return false;
    if (!posaJuntoA(v, host)) return false;
    if (guardaFichaDe) guardaFichaDe(v);
    console.log(`[A BORDO] ${v.name} baja de la nave de ${host.name}: su nave le espera al lado`);
    return true;
}

/** La anfitriona entra en el almacen de una ciudad: fuera todos, y sus naves, a ese almacen. */
function alGuardar(host, ciudadId) {
    for (const [pid, p] of pasajerosDe(host.id)) {
        const v = ships.get(p.dueno);
        if (v && haViajado(p, host)) {
            guardaEnCiudad(v, host, ciudadId);
            if (guardaFichaDe) guardaFichaDe(v);
            console.log(`[A BORDO] ${v.name} llega a ${ciudadId} en la nave de ${host.name}: su nave, al almacen`);
        }
        expulsaPasajero(pid, p, 'guardada');
    }
}

/**
 * La anfitriona cambia de sistema (salto o puerta). A cada pasajero se le saca del
 * interior (vuelve a sus mandos) y su nave cambia de sistema con ella, al lado.
 * `cambia(nave, socket, destino, llegada)` es salto.cambiaDeSistema.
 */
function alSaltar(host, destino, llegada, cambia, socketDe) {
    let i = 0;
    for (const [pid, p] of pasajerosDe(host.id)) {
        expulsaPasajero(pid, p, 'salto');
        const v = ships.get(p.dueno);
        if (!v || v.isDestroyed) continue;
        i++;
        HangarC.libera(v);
        _quieta(v);
        v.isLanded = false;
        v.landedOnId = null;
        v.amarizada = false;
        v.landedCity = ''; v.landedCityId = ''; v.landedCityRole = ''; v.landedPuestoId = '';
        v.guardada = false;
        v.isOnFoot = false;
        v.footInt = null;
        v.speeder = null;
        _copiaOrientacion(host, v);
        // En hilera a un costado, para no aparecer unos dentro de otros.
        const sitio = { x: llegada.x + 45 * i, y: llegada.y, z: llegada.z + 12 * i };
        cambia(v, socketDe(v), destino, sitio);
        console.log(`[A BORDO] ${v.name} salta con la nave de ${host.name}`);
    }
}

/** Pasajeros cuya anfitriona ya no esta (desconectada, destruida): fuera. */
function huerfanos() {
    for (const [pid, p] of ships.entries()) {
        if (p.entityType !== 'pasajero') continue;
        const host = ships.get(p.insideShipId);
        if (!host || host.isDestroyed || host.systemId !== p.systemId) expulsaPasajero(pid, p, 'nave_perdida');
    }
}

// Todo bajo un solo nombre en ctx (ctx.ABordo): son nombres cortos y corrientes que chocarian con los
// de otros trozos.
module.exports = {
    conecta,
    ABordo: { pasajerosDe, expulsaPasajero, haViajado, posaJuntoA, guardaEnCiudad, alBajar, alGuardar, alSaltar, huerfanos, MOVIDA_M },
};
