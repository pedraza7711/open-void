/**
 * EL PILOTO, VISTO POR LOS DEMAS
 *
 * En el cliente, el piloto va sentado de verdad en la cabina
 * (client/scripts/PilotoSentado.gd): manos en las palancas, cabeza, asiento
 * ajustable y botones que pulsa con la mano. Para su propio dueño todo eso
 * sale de su teclado y su raton; para que lo vean los DEMAS hace falta que
 * pase por aqui:
 *
 *   palancas  ya llegan: son los mandos de vuelo (c_flight_input ->
 *             ship.inPitch...). Solo se reenvian.
 *   mirada    hacia donde mira en la cabina (guiñada y cabeceo de la
 *             cabeza, radianes). c_mirada, solo al cambiar.
 *   asiento   el ajuste con las flechas (y arriba, z al morro; metros).
 *             c_asiento, solo al cambiar.
 *   pulsa     el ultimo boton de la placa que ha pulsado, con un contador
 *             para que el mismo boton dos veces se vea dos veces. c_pulsa.
 *
 * Es COSMETICO: nada de la partida depende de esto. Por eso el servidor solo
 * lo limita (que nadie meta a su piloto en el techo de los demas) y no lo
 * comprueba contra nada.
 */

// Los mismos topes que la cabina del cliente
// (ShipController.ASIENTO_TOPES_FREELANCER).
const ASIENTO_MIN = { y: -0.17, z: -0.45 };
const ASIENTO_MAX = { y: 0.70, z: 0.18 };
// La cabeza no da la vuelta: los mismos topes que la mirada en cabina.
const MIRADA_GUINADA = 2.6;
const MIRADA_CABECEO = 1.3;
// Los botones de la placa lateral (CabinaFreelancer.CONSOLA) y la palanca de
// salto del pedestal (la mano izquierda la sube: PilotoSentado.tira_palanca).
const BOTONES = new Set(['avionica', 'motores', 'rampa', 'luces_cabina', 'luces_trip', 'puerta_cabina', 'faro', 'vision', 'desempanar',
    'palanca_salto']);

function _num(v, min, max) {
    const n = Number(v);
    if (!Number.isFinite(n)) return 0;
    return Math.max(min, Math.min(max, n));
}

function _r(v, dec = 2) {
    const f = 10 ** dec;
    return Math.round(v * f) / f;
}

function asiento(ship, data) {
    ship.asientoY = _num(data.y, ASIENTO_MIN.y, ASIENTO_MAX.y);
    ship.asientoZ = _num(data.z, ASIENTO_MIN.z, ASIENTO_MAX.z);
}

function mirada(ship, data) {
    ship.miradaG = _num(data.g, -MIRADA_GUINADA, MIRADA_GUINADA);
    ship.miradaC = _num(data.c, -MIRADA_CABECEO, MIRADA_CABECEO);
}

function pulsa(ship, data) {
    const id = String(data.id || '');
    if (!BOTONES.has(id)) return;
    ship.pulsaId = id;
    ship.pulsaN = ((ship.pulsaN || 0) + 1) % 1000;
}

// Los gestos a pie (c_gesto): animaciones de un solo uso de AvatarPersonaje.
const GESTOS = new Set(['interactuar', 'saludar']);

function gesto(quien, data) {
    const id = String(data.g || '');
    if (!GESTOS.has(id) || !quien) return;
    quien.gestoId = id;
    quien.gestoN = ((quien.gestoN || 0) + 1) % 1000;
}

// Lo que viaja en el world_state de la nave, o undefined (no viaja nada)
// si no hay nadie a los mandos.
function publica(ship) {
    if (ship.isOnFoot || ship.isNPC) return undefined;
    const out = {};
    const p = [ship.inPitch, ship.inYaw, ship.inRoll, ship.inThrottle, ship.inStrafe, ship.inLift]
        .map((v) => _r(_num(v, -1, 1)));
    if (p.some((v) => v !== 0)) out.p = p;
    if (ship.miradaG || ship.miradaC) out.m = [_r(ship.miradaG || 0), _r(ship.miradaC || 0)];
    if (ship.asientoY || ship.asientoZ) out.a = [_r(ship.asientoY || 0, 3), _r(ship.asientoZ || 0, 3)];
    if (ship.pulsaId) out.b = [ship.pulsaId, ship.pulsaN || 0];
    return Object.keys(out).length ? out : undefined;
}

module.exports = { asiento, mirada, pulsa, gesto, publica, ASIENTO_MIN, ASIENTO_MAX, BOTONES, GESTOS };
