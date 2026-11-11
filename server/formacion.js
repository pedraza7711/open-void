/**
 * VUELO EN FORMACION: sustituye a la vieja orbita automatica.
 *
 * El piloto fija una nave (de otro jugador o un NPC), pulsa FORMACION y su
 * nave se va sola a su hueco en la V, a la separacion pedida, y a partir
 * de ahi la imita: rumbo, velocidad, cabeceo, alabeo, giros... y lo que sea
 * que mueva a la guia (IFCS, curvatura, aproximacion), porque lo que se copia
 * es su DESPLAZAMIENTO de cada tick, no sus mandos.
 *
 * FORMACION EN V. El hueco queda DETRAS y a un lado de la guia, en diagonal
 * (ANGULO_V respecto a su cola): asi el seguidor la tiene siempre delante,
 * a la vista desde la cabina, y no al costado. Los que se van uniendo a la
 * misma guia ocupan la V por filas: el primero, el lado por el que llega;
 * el segundo, el otro lado; el tercero, la segunda fila... Cada fila va a
 * otra separacion mas atras, como los brazos de una V de verdad.
 *
 * El hueco se mide en la base de la guia: si alabea o cabecea, la V gira con
 * ella, como en una patrulla de verdad.
 *
 * Cualquier mando del piloto la rompe (conexiones.js, igual que el resto de
 * automatismos), y tambien que la guia se pose, desaparezca, cambie de
 * sistema o pegue un salto imposible (reaparecer, un teletransporte).
 */
const Ajustes = require('./ajustes');

const SEPARACION_DEF = 50;     // m en diagonal entre una nave y la de delante
const SEPARACION_MIN = 15;
const SEPARACION_MAX = 300;
// Abertura de cada brazo de la V respecto a la cola de la guia. Con 30
// grados y 50 m el hueco queda 43 m detras y 25 m a un lado: la guia se ve
// 30 grados a un lado del morro, dentro de lo que se ve desde la cabina.
const ANGULO_V = 30 * Math.PI / 180;
const FILAS_MAX = 8;
const ALCANCE = 20000;         // m: mas lejos no se puede pedir formacion
const SALTO_IMPOSIBLE = 5000;  // m en un tick: la guia se ha teletransportado
// Lo que corrige el seguidor por encima de lo que se mueve la guia: tanto
// por metro de error (1/s) y con este tope (m/s). Con el tope a 150 m/s
// una nave a 2 km tarda unos 15 s en colocarse.
const GANANCIA = 1.2;
const CORRECCION_MAX = 150;
// Lo rapido que se suaviza la correccion (1/s): sin esto, al llegar al hueco
// la nave pasaria de 150 m/s a 0 de un tick para otro.
const SUAVIZADO = 2.5;
// Con el error por debajo de CERCA (m) la nave copia la actitud de la guia;
// por encima de LEJOS mira hacia donde va. Entre medias, mezcla.
const CERCA = 60;
const LEJOS = 250;
// Lo rapido que gira hacia la actitud que toca (1/s).
const GIRO = 6.0;

const TIPOS_NAVE = new Set(['ship', 'npc']);

// Cada tick del bucle sube este contador, y cada nave apunta en _fTick el
// tick en el que el bucle la ha empezado a mover. Asi el seguidor sabe si la
// guia ya se ha movido en este tick o aun no (depende del orden del Map): si
// aun no, estima donde va a estar. Sin esto, el seguidor que va antes que la
// guia en el Map volaria siempre un tick por detras: 17 m a 170 m/s.
let tick = 0;
function nuevoTick() { tick++; }
function marca(ship) { ship._fTick = tick; }

const len = (v) => Math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z);
const norm = (v) => { const l = len(v) || 1; return { x: v.x / l, y: v.y / l, z: v.z / l }; };
const cross = (a, b) => ({ x: a.y * b.z - a.z * b.y, y: a.z * b.x - a.x * b.z, z: a.x * b.y - a.y * b.x });
const dot = (a, b) => a.x * b.x + a.y * b.y + a.z * b.z;

/** Morro, arriba y derecha de una nave, ortonormales. */
function base(n) {
    let f;
    if (n.headingX !== undefined && (n.headingX || n.headingY || n.headingZ)) {
        f = norm({ x: n.headingX, y: n.headingY, z: n.headingZ });
    } else {
        const yaw = (n.rotY || 0) * Math.PI / 180, pit = (n.rotX || 0) * Math.PI / 180;
        f = { x: Math.sin(yaw) * Math.cos(pit), y: Math.sin(pit), z: Math.cos(yaw) * Math.cos(pit) };
    }
    let u = (n.upX !== undefined && (n.upX || n.upY || n.upZ))
        ? norm({ x: n.upX, y: n.upY, z: n.upZ }) : { x: 0, y: 1, z: 0 };
    if (Math.abs(dot(f, u)) > 0.99) u = Math.abs(f.y) < 0.9 ? { x: 0, y: 1, z: 0 } : { x: 1, y: 0, z: 0 };
    const r = norm(cross(f, u));
    u = norm(cross(r, f));
    return { f, u, r };
}

/** Por que no se puede hacer formacion con `guia` (o null si se puede). */
function motivoNo(ship, guia) {
    if (!guia || guia.isDestroyed) return 'sin_objetivo';
    if (guia.id === ship.id || guia.formacionId === ship.id) return 'ella_misma';
    if (!TIPOS_NAVE.has(guia.entityType)) return 'no_es_nave';
    if (guia.systemId !== ship.systemId) return 'lejos';
    if (ship.isLanded || ship.isOnFoot || ship.isParked) return 'posada';
    if (guia.isLanded || guia.isOnFoot || guia.isParked) return 'guia_posada';
    const d = len({ x: guia.x - ship.x, y: guia.y - ship.y, z: guia.z - ship.z });
    if (d > Ajustes.valor('formacion_alcance')) return 'lejos';
    return null;
}

/**
 * Entra en formacion con `guia`. `todas` son las naves del mundo, para ver
 * que huecos de la V ya estan ocupados. Devuelve el motivo si no puede.
 */
function empieza(ship, guia, separacion, todas) {
    const motivo = motivoNo(ship, guia);
    if (motivo) return motivo;
    const sep = Number(separacion);
    ship.formacionId = guia.id;
    ship.formacionDist = Math.max(SEPARACION_MIN, Math.min(SEPARACION_MAX,
        Number.isFinite(sep) && sep > 0 ? sep : Ajustes.valor('formacion_separacion')));
    // El primer hueco libre de la V, empezando por el lado por el que llega:
    // nadie cruza por delante de la guia para llegar al suyo.
    const { r } = base(guia);
    const prefiere = dot({ x: ship.x - guia.x, y: ship.y - guia.y, z: ship.z - guia.z }, r) < 0 ? -1 : 1;
    const ocupados = new Set();
    for (const o of todas || []) {
        if (o !== ship && o.formacionId === guia.id) ocupados.add(o.formacionLado + ':' + (o.formacionFila || 1));
    }
    ship.formacionLado = prefiere;
    ship.formacionFila = 1;
    buscar: for (let fila = 1; fila <= FILAS_MAX; fila++) {
        for (const lado of [prefiere, -prefiere]) {
            if (!ocupados.has(lado + ':' + fila)) {
                ship.formacionLado = lado;
                ship.formacionFila = fila;
                break buscar;
            }
        }
    }
    ship.formacionPrev = null;
    ship.formacionVc = { x: 0, y: 0, z: 0 };
    ship.formacionEstado = 'uniendose';
    ship.followTargetId = null;
    ship.isWarping = false;
    ship.isNavigating = false;
    ship.landingMode = false;
    ship.climbMode = false;
    ship.fullStop = false;
    return null;
}

/** Sale de la formacion. La nave sigue con la velocidad que llevaba. */
function termina(ship) {
    ship.formacionId = null;
    ship.formacionPrev = null;
    ship.formacionVc = null;
    ship.formacionEstado = null;
}

/**
 * Un tick de formacion. Devuelve el motivo si la formacion se ha roto
 * (para avisar al piloto), o null.
 */
function paso(ship, guia, dt) {
    let motivo = null;
    if (!guia || guia.isDestroyed) motivo = 'sin_objetivo';
    else if (guia.systemId !== ship.systemId) motivo = 'lejos';
    else if (guia.isLanded || guia.isOnFoot || guia.isParked) motivo = 'guia_posada';
    if (motivo) { termina(ship); return motivo; }

    // Donde esta la guia AL FINAL de este tick. Si aun no la ha movido el
    // bucle, se le suma lo que se movio la ultima vez (medido entre dos
    // posiciones REALES suyas: con estimaciones encadenadas oscila).
    const prev = ship.formacionPrev;
    const real = { x: guia.x, y: guia.y, z: guia.z };
    let L = real;
    if (prev && guia._fTick !== tick) {
        L = { x: real.x + real.x - prev.rx, y: real.y + real.y - prev.ry, z: real.z + real.z - prev.rz };
    }
    // Lo que se ha movido la guia desde el tick anterior.
    const d = prev ? { x: L.x - prev.x, y: L.y - prev.y, z: L.z - prev.z } : { x: 0, y: 0, z: 0 };
    if (len(d) > SALTO_IMPOSIBLE) { termina(ship); return 'perdida'; }
    ship.formacionPrev = { x: L.x, y: L.y, z: L.z, rx: real.x, ry: real.y, rz: real.z };

    const B = base(guia);
    const brazo = (ship.formacionDist || Ajustes.valor('formacion_separacion')) * (ship.formacionFila || 1);
    const lat = brazo * Math.sin(ANGULO_V) * (ship.formacionLado || 1);
    const atras = brazo * Math.cos(ANGULO_V);
    const hueco = { x: L.x + B.r.x * lat - B.f.x * atras, y: L.y + B.r.y * lat - B.f.y * atras,
        z: L.z + B.r.z * lat - B.f.z * atras };
    // Primero se mueve lo que la guia; el error se mide desde ahi, que el
    // hueco ya es el del final del tick.
    ship.x += d.x; ship.y += d.y; ship.z += d.z;
    const err = { x: hueco.x - ship.x, y: hueco.y - ship.y, z: hueco.z - ship.z };
    const e = len(err);

    // Correccion proporcional, con tope y suavizada.
    let c = { x: err.x * Ajustes.valor('formacion_ganancia'), y: err.y * Ajustes.valor('formacion_ganancia'), z: err.z * Ajustes.valor('formacion_ganancia') };
    const lc = len(c);
    if (lc > Ajustes.valor('formacion_correccion_max')) { const k = Ajustes.valor('formacion_correccion_max') / lc; c = { x: c.x * k, y: c.y * k, z: c.z * k }; }
    const vc = ship.formacionVc || { x: 0, y: 0, z: 0 };
    const a = Math.min(1, Ajustes.valor('formacion_suavizado') * dt);
    vc.x += (c.x - vc.x) * a; vc.y += (c.y - vc.y) * a; vc.z += (c.z - vc.z) * a;
    ship.formacionVc = vc;

    // Y luego la correccion.
    ship.x += vc.x * dt;
    ship.y += vc.y * dt;
    ship.z += vc.z * dt;
    ship.vx = d.x / dt + vc.x;
    ship.vy = d.y / dt + vc.y;
    ship.vz = d.z / dt + vc.z;
    const v = { x: ship.vx, y: ship.vy, z: ship.vz };
    ship.speed = len(v);
    ship.targetSpeed = ship.speed;

    // Actitud: la de la guia de cerca, la del rumbo de lejos.
    const w = Math.max(0, Math.min(1, (LEJOS - e) / (LEJOS - CERCA)));
    const viaje = ship.speed > 1 ? norm(v) : B.f;
    const fDeseo = norm({ x: viaje.x + (B.f.x - viaje.x) * w, y: viaje.y + (B.f.y - viaje.y) * w,
        z: viaje.z + (B.f.z - viaje.z) * w });
    const yo = base(ship);
    const g = Math.min(1, Ajustes.valor('formacion_giro') * dt);
    const f = norm({ x: yo.f.x + (fDeseo.x - yo.f.x) * g, y: yo.f.y + (fDeseo.y - yo.f.y) * g,
        z: yo.f.z + (fDeseo.z - yo.f.z) * g });
    let u = norm({ x: yo.u.x + (B.u.x - yo.u.x) * g, y: yo.u.y + (B.u.y - yo.u.y) * g,
        z: yo.u.z + (B.u.z - yo.u.z) * g });
    const rr = norm(cross(f, u));
    u = norm(cross(rr, f));
    ship.headingX = f.x; ship.headingY = f.y; ship.headingZ = f.z;
    ship.upX = u.x; ship.upY = u.y; ship.upZ = u.z;
    ship.wp = 0; ship.wy = 0; ship.wr = 0;
    ship.rotY = (Math.atan2(f.x, f.z) * 180) / Math.PI;
    ship.rotX = (Math.atan2(f.y, Math.max(0.001, Math.sqrt(f.x * f.x + f.z * f.z))) * 180) / Math.PI;
    ship.rotZ = 0;

    ship.formacionEstado = e < 10 + (ship.formacionDist || Ajustes.valor('formacion_separacion')) * 0.25 ? 'en_formacion' : 'uniendose';
    ship.isNavigating = false;
    return null;
}

module.exports = {
    SEPARACION_DEF, SEPARACION_MIN, SEPARACION_MAX, ALCANCE, ANGULO_V,
    nuevoTick, marca, motivoNo, empieza, termina, paso, base,
};
