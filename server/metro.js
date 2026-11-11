/**
 * EL SUBTE DE LAS CIUDADES: estado compartido del tren.
 *
 * Cada ciudad tiene UN tren. El servidor no lo mueve fotograma a fotograma: guarda donde esta parado o,
 * si va de camino, de donde a donde sale, cuando arranca y cuanto dura. Con eso cada cliente calcula el
 * mismo movimiento (es una funcion del tiempo), asi que todos ven el mismo tren en el mismo sitio sin
 * mandar una sola posicion. Es la misma idea que la plataforma del hangar: derivado, no replicado.
 *
 * Las x de las estaciones (en el espacio del modelo del hangar) y la velocidad media tienen que ser las
 * de client/scripts/CiudadMetro.gd (ESTACIONES y VEL_MEDIA).
 */

const ESTACIONES = { hangar: 10.0, comercial: -257.2, muelles: 277.2 };
const VEL_MEDIA = 12.0;              // unidades de modelo por segundo, de media
const DUR_MIN = 4.0;
const DUR_MAX = 90.0;
// Lo que tardan en cerrarse las puertas antes de arrancar (el cliente lo dibuja).
const ESPERA_S = 1.4;
// Con un viaje ya pedido detras del que esta en marcha: lo que el tren se queda en la estacion, con las
// puertas abiertas, antes de salir hacia el siguiente destino (para que bajen y suban los de alli).
const PARADA_S = 6.0;

// id de ciudad -> { est, viaje: { de, a, t0, dur } | null, sig: el viaje pedido mientras iba de camino }
//
// UN tren para todos los de la ciudad: si uno lo deja en la galeria y otro llega al hangar, el tren no
// puede estar en los dos sitios. Antes, quien lo pedia con el tren en marcha recibia "tren_en_marcha" y
// tenia que volver a intentarlo; ahora la peticion queda apuntada (`sig`) y el tren va en cuanto llega.
const trenes = new Map();

function estacionValida(id) {
    return typeof id === 'string' && Object.prototype.hasOwnProperty.call(ESTACIONES, id);
}

function duracion(de, a) {
    const d = Math.abs(ESTACIONES[a] - ESTACIONES[de]);
    return Math.min(DUR_MAX, Math.max(DUR_MIN, d / VEL_MEDIA));
}

/** El tren de una ciudad, al instante `ahora` (ms): si ya llego, queda parado en su destino. */
function estado(ciudadId, ahora) {
    let t = trenes.get(ciudadId);
    if (!t) {
        t = { est: 'hangar', viaje: null, sig: null };
        trenes.set(ciudadId, t);
    }
    while (t.viaje && ahora >= t.viaje.t0 + t.viaje.dur * 1000) {
        t.est = t.viaje.a;
        t.viaje = t.sig || null;
        t.sig = null;
    }
    return t;
}

function _fin(v) {
    return v.t0 + v.dur * 1000;
}

/**
 * Pide llevar el tren a la estacion `a`. Parado, sale ya. En marcha, la peticion se apunta y sale en
 * cuanto llegue (tras PARADA_S en esa estacion); solo cabe una apuntada, como un ascensor con un boton.
 */
function solicita(ciudadId, a, ahora) {
    if (!estacionValida(a)) return { ok: false, motivo: 'estacion_desconocida' };
    const t = estado(ciudadId, ahora);
    if (t.viaje) {
        // Ya viene hacia aqui (o ya esta pedido que venga): no hace falta nada mas.
        if (t.viaje.a === a && !t.sig) return { ok: false, motivo: 'ya_viene' };
        if (t.sig) return { ok: false, motivo: t.sig.a === a ? 'ya_viene' : 'tren_en_marcha' };
        t.sig = { de: t.viaje.a, a, t0: _fin(t.viaje) + PARADA_S * 1000, dur: duracion(t.viaje.a, a) };
        return { ok: true, encolado: true, viaje: Object.assign({}, t.sig) };
    }
    if (t.est === a) return { ok: false, motivo: 'ya_esta' };
    t.viaje = { de: t.est, a, t0: ahora + ESPERA_S * 1000, dur: duracion(t.est, a) };
    return { ok: true, viaje: Object.assign({}, t.viaje) };
}

function paraCliente(ciudadId, ahora) {
    const t = estado(ciudadId, ahora);
    return {
        est: t.est,
        viaje: t.viaje ? Object.assign({}, t.viaje) : null,
        sig: t.sig ? Object.assign({}, t.sig) : null,
    };
}

function _reinicia() { trenes.clear(); }

module.exports = { ESTACIONES, VEL_MEDIA, ESPERA_S, PARADA_S, estacionValida, duracion, estado, solicita, paraCliente, _reinicia };
