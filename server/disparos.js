// ============================================================
//  CAÑONES: DISPAROS APUNTADOS CON LA NAVE
//
//  Fase 2 del combate: se apunta con el morro, no fijando. El piloto
//  mantiene el gatillo y la nave suelta proyectiles hacia donde mira; el
//  servidor los vuela y decide si pegan.
//
//  Tres cosas que no son evidentes:
//
//  1. COMPENSACION DE RETARDO. El cliente dibuja las naves ajenas en el
//     pasado: interpola entre fotos del mundo (unos 100 ms) y las fotos
//     llegan con la latencia de la red. Si el servidor comprobara el
//     disparo contra la posicion de AHORA, apuntar a lo que se ve fallaria
//     siempre contra un caza rapido. Asi que se guarda un historial corto
//     de posiciones (`Historial`) y cada proyectil se prueba contra donde
//     estaba cada nave en el instante que el piloto veia (`tv`, que manda
//     el cliente), con un tope para que nadie dispare al pasado lejano.
//
//  2. EL CLIENTE MANDA EL ORIGEN Y LA DIRECCION -ya con la asistencia de
//     punteria aplicada-, y aqui se validan: el origen cerca de donde el
//     servidor tiene la nave y la direccion cerca de su morro. Asi el
//     proyectil que se ve salir del cañon es el mismo que se simula.
//
//  3. LOS NPC TAMBIEN DISPARAN PROYECTILES, sin retardo que compensar,
//     con el punto de adelanto calculado y un error a proposito
//     (`apuntaNpc`): se ven venir y se pueden esquivar.
//
//  Todo puro, sin red ni reloj propio: server/tests/disparos.js.
// ============================================================

const CANON = {
    velocidad: 450,        // m/s del proyectil
    vida: 0.9,             // s: alcance ~400 m
    danio: 6,              // por proyectil
    cadencia: 0.2,         // s entre disparos: 5 por segundo, 30 de daño/s
    capCoste: 1.6,         // condensador por disparo (recarga 6/s)
    desvioMax: 25,         // grados entre la direccion pedida y el morro del servidor
    retrocesoMax: 350,     // ms como mucho de compensacion de retardo
};

// Los de los piratas: mas lentos -se ven venir- y flojos. Cada tipo de
// NPC pone su daño, su cadencia y su error en npc_ai.js.
const CANON_NPC = Object.assign({}, CANON, {
    velocidad: 320,
    vida: 1.4,
    danio: 2.5,
    capCoste: 0,
});

let _siguiente = 1;

/** El radio con el que se prueba el impacto contra una nave. */
function radioDe(nave) {
    if (nave.radioImpacto) return nave.radioImpacto;
    const n = nave.name || '';
    if (n.includes('Crucero') || n.includes('Acorazado')) return 12;
    return 7;
}

/** Si una entidad puede recibir un disparo: pilotos y NPC, nada mas. */
function esBlanco(e) {
    const t = e.entityType || 'ship';
    return (t === 'ship' || t === 'npc') && !e.isDestroyed && !e.guardada;
}

/**
 * Por que no se acepta un disparo del piloto, o '' si se acepta.
 * `o` y `d` son el origen y la direccion que manda el cliente.
 */
function valida(nave, o, d, conf = CANON, ahora = Date.now()) {
    if (nave.isLanded) return 'posado';
    // En tiempo real y con holgura, no en tics: los tics del servidor no
    // caen cada 100 ms justos (en Windows, ~109) y los paquetes llegan con
    // vaiven. Contado en tics, uno de cada dos disparos se rechazaba por
    // llegar un pelo antes. La holgura no deja disparar mas rapido a la
    // larga: cada disparo aceptado corre la marca.
    if (nave.canonUltimo && ahora - nave.canonUltimo < conf.cadencia * 1000 * 0.7) return 'cadencia';
    if ((nave.capacitor || 0) < conf.capCoste) return 'condensador';
    if (![o.x, o.y, o.z, d.x, d.y, d.z].every(Number.isFinite)) return 'datos';
    const l = Math.hypot(d.x, d.y, d.z);
    if (l < 0.5) return 'datos';
    // El cliente predice su nave por delante del servidor: el margen crece
    // con la velocidad (en un tic a 170 m/s son 17 m).
    const v = Math.hypot(nave.vx || 0, nave.vy || 0, nave.vz || 0);
    const lejos = Math.hypot(o.x - nave.x, o.y - nave.y, o.z - nave.z);
    if (lejos > 25 + v * 0.4) return 'origen';
    // El morro desde los ANGULOS, no desde headingX/Y/Z: el vuelo manual
    // (IFCS) pone los dos, pero el piloto automatico -aproximarse, orbitar-
    // solo gira los angulos y deja la proa vieja. Medido: con la nave en
    // aproximacion, cuatro de cada cinco disparos se rechazaban.
    let hx = nave.headingX, hy = nave.headingY, hz = nave.headingZ;
    if (Number.isFinite(nave.rotY)) {
        const yr = nave.rotY * Math.PI / 180, pr = (nave.rotX || 0) * Math.PI / 180;
        hx = Math.sin(yr) * Math.cos(pr); hy = Math.sin(pr); hz = Math.cos(yr) * Math.cos(pr);
    }
    if (hx !== undefined && Number.isFinite(hx)) {
        const hl = Math.hypot(hx, hy, hz) || 1;
        const cos = (d.x * hx + d.y * hy + d.z * hz) / (l * hl);
        if (cos < Math.cos(conf.desvioMax * Math.PI / 180)) return 'direccion';
    }
    return '';
}

/**
 * Crea el proyectil. `tv` es el instante (ms del servidor) que el tirador
 * estaba viendo; `ahora`, el del servidor. Gasta cadencia y condensador.
 */
function dispara(nave, o, d, tv, ahora, conf = CANON) {
    const l = Math.hypot(d.x, d.y, d.z) || 1;
    const retroceso = Math.max(0, Math.min(conf.retrocesoMax, ahora - (Number.isFinite(tv) ? tv : ahora)));
    nave.canonUltimo = ahora;
    if (conf.capCoste) nave.capacitor = Math.max(0, (nave.capacitor || 0) - conf.capCoste);
    return {
        id: 'd' + (_siguiente++),
        atacanteId: nave.id,
        sistema: nave.systemId,
        faccion: nave.isNPC ? (nave.faccion || 'pirata') : '',
        x: o.x, y: o.y, z: o.z,
        dx: d.x / l, dy: d.y / l, dz: d.z / l,
        t: 0,
        tv: ahora - retroceso,
        danio: conf.danio,
        conf,
    };
}

/**
 * Un paso del proyectil. `candidatos` son las naves del sistema;
 * `posEn(nave, ms)` da donde estaba cada una en ese instante (el
 * historial). Devuelve { r: 'vuela' | 'impacto' | 'fin', nave }.
 *
 * El impacto se prueba en el marco de cada nave -el proyectil moviendose
 * respecto a ella durante el paso-, contra el segmento entero: a 450 m/s
 * un tic son 45 m y una nave mide 7.
 */
function avanza(p, candidatos, dt, posEn, esAmigo) {
    const c = p.conf || CANON;
    const t0 = p.t;
    const t1 = Math.min(c.vida, t0 + dt);
    const paso = (t1 - t0) * c.velocidad;
    const ax = p.x, ay = p.y, az = p.z;
    const bx = ax + p.dx * paso, by = ay + p.dy * paso, bz = az + p.dz * paso;
    let mejor = null, mejorU = Infinity;
    for (const n of candidatos) {
        if (n.id === p.atacanteId || !esBlanco(n)) continue;
        if (esAmigo && esAmigo(p, n)) continue;
        const pa = posEn(n, p.tv + t0 * 1000);
        const pb = posEn(n, p.tv + t1 * 1000);
        // Descarte rapido: lejos de todo el tramo.
        const r = radioDe(n);
        const u = cortaSegmento(ax - pa.x, ay - pa.y, az - pa.z, bx - pb.x, by - pb.y, bz - pb.z, r);
        if (u !== null && u < mejorU) { mejorU = u; mejor = n; }
    }
    if (mejor) {
        p.x = ax + (bx - ax) * mejorU; p.y = ay + (by - ay) * mejorU; p.z = az + (bz - az) * mejorU;
        p.t = t0 + (t1 - t0) * mejorU;
        return { r: 'impacto', nave: mejor };
    }
    p.x = bx; p.y = by; p.z = bz; p.t = t1;
    return { r: p.t >= c.vida - 1e-9 ? 'fin' : 'vuela', nave: null };
}

/**
 * Donde corta el segmento A-B (relativo a la nave, que queda en el
 * origen) la esfera de radio r: la fraccion 0..1 del primer punto a menos
 * de r, o null.
 */
function cortaSegmento(ax, ay, az, bx, by, bz, r) {
    const dx = bx - ax, dy = by - ay, dz = bz - az;
    const a = dx * dx + dy * dy + dz * dz;
    const b = 2 * (ax * dx + ay * dy + az * dz);
    const cc = ax * ax + ay * ay + az * az - r * r;
    if (cc <= 0) return 0;               // ya empieza dentro
    if (a < 1e-9) return null;
    const disc = b * b - 4 * a * cc;
    if (disc < 0) return null;
    const u = (-b - Math.sqrt(disc)) / (2 * a);
    return (u >= 0 && u <= 1) ? u : null;
}

/**
 * El instante en que un proyectil de velocidad `vb`, saliendo de `o`,
 * alcanza a un blanco en `p` que se mueve con `v`. null si no puede.
 */
function interceptacion(o, p, v, vb) {
    const rx = p.x - o.x, ry = p.y - o.y, rz = p.z - o.z;
    const a = v.x * v.x + v.y * v.y + v.z * v.z - vb * vb;
    const b = 2 * (rx * v.x + ry * v.y + rz * v.z);
    const c = rx * rx + ry * ry + rz * rz;
    if (Math.abs(a) < 1e-6) return b < 0 ? -c / b : null;
    const disc = b * b - 4 * a * c;
    if (disc < 0) return null;
    const s = Math.sqrt(disc);
    const t1 = (-b - s) / (2 * a), t2 = (-b + s) / (2 * a);
    const t = Math.min(t1, t2) > 0 ? Math.min(t1, t2) : Math.max(t1, t2);
    return t > 0 ? t : null;
}

/**
 * La direccion a la que dispara un NPC: al punto de adelanto, con un
 * error de hasta `error` grados. `azar` es un generador 0..1 (Math.random
 * por defecto; los bancos pasan uno fijo).
 */
function apuntaNpc(o, blanco, conf, error, azar = Math.random) {
    const v = { x: blanco.vx || 0, y: blanco.vy || 0, z: blanco.vz || 0 };
    const t = interceptacion(o, blanco, v, conf.velocidad) || 0;
    let dx = blanco.x + v.x * t - o.x, dy = blanco.y + v.y * t - o.y, dz = blanco.z + v.z * t - o.z;
    const l = Math.hypot(dx, dy, dz) || 1;
    dx /= l; dy /= l; dz /= l;
    // Error: un giro al azar dentro de un cono de `error` grados.
    const ang = error * Math.PI / 180 * Math.sqrt(azar());
    const rot = azar() * Math.PI * 2;
    const ref = Math.abs(dy) < 0.9 ? { x: 0, y: 1, z: 0 } : { x: 1, y: 0, z: 0 };
    let ux = dy * ref.z - dz * ref.y, uy = dz * ref.x - dx * ref.z, uz = dx * ref.y - dy * ref.x;
    const ul = Math.hypot(ux, uy, uz) || 1;
    ux /= ul; uy /= ul; uz /= ul;
    const wx = dy * uz - dz * uy, wy = dz * ux - dx * uz, wz = dx * uy - dy * ux;
    const s = Math.sin(ang), co = Math.cos(ang);
    const px = Math.cos(rot) * ux + Math.sin(rot) * wx;
    const py = Math.cos(rot) * uy + Math.sin(rot) * wy;
    const pz = Math.cos(rot) * uz + Math.sin(rot) * wz;
    return { x: dx * co + px * s, y: dy * co + py * s, z: dz * co + pz * s };
}

/**
 * Las posiciones de los ultimos instantes de cada nave, para la
 * compensacion de retardo. Una muestra por tic; se queda con `ms` de
 * historia.
 */
class Historial {
    constructor(ms = 1000) {
        this.ms = ms;
        this.muestras = new Map();   // id -> [{t, x, y, z}] de mas viejo a mas nuevo
    }

    anota(nave, t) {
        let l = this.muestras.get(nave.id);
        if (!l) { l = []; this.muestras.set(nave.id, l); }
        l.push({ t, x: nave.x, y: nave.y, z: nave.z });
        while (l.length > 2 && l[0].t < t - this.ms) l.shift();
    }

    olvida(id) { this.muestras.delete(id); }

    /** Donde estaba `nave` en el instante `t`; la posicion actual si no hay historia. */
    posicion(nave, t) {
        const l = this.muestras.get(nave.id);
        if (!l || l.length === 0 || t >= l[l.length - 1].t) return { x: nave.x, y: nave.y, z: nave.z };
        if (t <= l[0].t) return l[0];
        for (let i = l.length - 1; i > 0; i--) {
            const a = l[i - 1], b = l[i];
            if (t >= a.t) {
                const k = (t - a.t) / ((b.t - a.t) || 1);
                return { x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k, z: a.z + (b.z - a.z) * k };
            }
        }
        return l[0];
    }
}

module.exports = {
    CANON,
    CANON_NPC,
    radioDe,
    esBlanco,
    valida,
    dispara,
    avanza,
    interceptacion,
    apuntaNpc,
    Historial,
};
