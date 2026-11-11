// ============================================================
//  MISILES GUIADOS
//
//  Lo que pidio el jugador: que tarden un poco en llegar, que vayan
//  serpenteando y que el seguimiento sea bueno de verdad -que si sale,
//  pega-.
//
//  El reparto:
//    - AQUI (servidor) vive el misil de verdad: posicion, velocidad,
//      guiado e impacto. Es quien decide que ha pegado y cuando.
//    - El SERPENTEO es del cliente (client/scripts/CombateFX.gd): un
//      vaiven lateral alrededor de la posicion que manda el servidor, que
//      se apaga al acercarse al blanco. Asi el zigzag no cuesta ni un byte
//      de red ni puede hacer fallar un misil por mala suerte de fase.
//
//  El guiado es navegacion proporcional con punto de intercepcion: el
//  misil apunta a DONDE VA A ESTAR la nave, no a donde esta, y el giro
//  maximo crece con el tiempo de vuelo. Recien salido gira poco -se ve
//  como sale recto del lanzador y luego tuerce-, y a los pocos segundos
//  gira mas que cualquier nave: huir en linea recta no sirve, y dar
//  vueltas solo retrasa el impacto.
//
//  Todo lo de aqui es puro -sin red, sin reloj-, para poder medirlo en
//  server/tests/misiles.js.
// ============================================================

const MISIL = {
    alcance: 900,          // hasta donde se puede lanzar (el laser: 200)
    danio: 45,             // un misil = 2,5 disparos de laser
    cadencia: 1.2,         // s entre lanzamientos
    cargador: 6,           // misiles que lleva la nave
    recarga: 10,           // s para fabricar uno nuevo
    velSalida: 35,         // m/s ademas de la velocidad de la nave
    velMax: 150,           // m/s de crucero
    acel: 55,              // m/s² hasta la de crucero
    giroInicial: 1.2,      // rad/s recien salido
    giroMax: 9.0,          // rad/s tras `tiempoGiro`
    tiempoGiro: 3.0,       // s hasta el giro maximo
    radioImpacto: 7,       // m: el casco mas el radio de la espoleta
    vida: 16,              // s de combustible; despues se pierde
};

// La version de los piratas. Mas lenta y floja: un crucero pirata que
// lanza uno de estos cada rato mete tension -el aviso de misil entrante-
// sin convertir cada encuentro en una muerte segura.
const MISIL_NPC = Object.assign({}, MISIL, {
    danio: 22,
    velMax: 95,
    giroMax: 5.0,
    cadencia: 14,
});

// Lo que devuelve `puedeLanzar` durante la cadencia: no se lanza, pero
// tampoco se avisa.
const ESPERA = 'espera';

let _siguiente = 1;

/** Los campos de misil que lleva una nave recien creada. */
function equipaNave(nave) {
    nave.misiles = MISIL.cargador;
    nave.misilesMax = MISIL.cargador;
    nave.misilCooldown = 0;
    nave.misilRecarga = 0;
}

/**
 * La recarga y la cadencia, una vez por tick. Una nave vieja cargada de
 * disco no trae los campos: se los pone aqui en vez de fallar.
 */
function tickNave(nave, dt) {
    if (nave.misiles === undefined) equipaNave(nave);
    if (nave.misilCooldown > 0) nave.misilCooldown = Math.max(0, nave.misilCooldown - dt);
    if (nave.misiles < nave.misilesMax) {
        nave.misilRecarga += dt;
        if (nave.misilRecarga >= MISIL.recarga) {
            nave.misilRecarga = 0;
            nave.misiles++;
        }
    } else {
        nave.misilRecarga = 0;
    }
}

/**
 * Por que NO se puede lanzar, o '' si se puede. El texto va tal cual al
 * HUD del piloto.
 */
function puedeLanzar(nave, objetivo, conf = MISIL) {
    if (!objetivo) return 'Sin objetivo fijado';
    if (objetivo.id === nave.id) return 'Sin objetivo fijado';
    if (objetivo.isDestroyed || objetivo.guardada) return 'Objetivo perdido';
    if (objetivo.systemId !== nave.systemId) return 'Objetivo perdido';
    if (!esNave(objetivo)) return 'Los misiles solo fijan naves';
    if (nave.isLanded) return 'No se lanzan misiles posado';
    if (nave.misiles !== undefined && nave.misiles <= 0) return 'Sin misiles: recargando';
    // Pulsar dos veces seguidas no es un error que haya que contar.
    if (nave.misilCooldown > 0) return ESPERA;
    const d = distancia(nave, objetivo);
    if (d > conf.alcance) return 'Fuera de alcance de misil (' + Math.round(d) + ' / ' + conf.alcance + ' m)';
    return '';
}

/**
 * Crea el misil. Sale hacia la proa de la nave -o hacia el objetivo si
 * la nave no tiene proa conocida-, con su velocidad mas la de salida.
 * Quien llama ya ha comprobado `puedeLanzar`.
 */
function lanza(nave, objetivo, conf = MISIL) {
    let fx = nave.headingX, fy = nave.headingY, fz = nave.headingZ;
    if (fx === undefined || !isFinite(fx) || (fx * fx + fy * fy + fz * fz) < 0.01) {
        const d = norm({ x: objetivo.x - nave.x, y: objetivo.y - nave.y, z: objetivo.z - nave.z });
        fx = d.x; fy = d.y; fz = d.z;
    }
    const f = norm({ x: fx, y: fy, z: fz });
    const vx0 = nave.vx || 0, vy0 = nave.vy || 0, vz0 = nave.vz || 0;
    const m = {
        id: 'misil_' + (_siguiente++),
        atacanteId: nave.id,
        objetivoId: objetivo.id,
        sistema: nave.systemId,
        // Un poco por delante del morro, para que no nazca dentro del casco.
        x: nave.x + f.x * 4, y: nave.y + f.y * 4, z: nave.z + f.z * 4,
        vx: vx0 + f.x * conf.velSalida,
        vy: vy0 + f.y * conf.velSalida,
        vz: vz0 + f.z * conf.velSalida,
        t: 0,
        danio: conf.danio,
        conf: conf,
        // La fase del serpenteo del cliente. Sale de aqui para que dos
        // jugadores vean el mismo zigzag.
        semilla: Math.floor(Math.random() * 1e6),
    };
    if (conf.cadencia) nave.misilCooldown = conf.cadencia;
    if (nave.misiles !== undefined) nave.misiles--;
    return m;
}

/**
 * Un paso de vuelo. Devuelve 'vuela', 'impacto' o 'perdido'.
 *
 * El impacto se mira contra el SEGMENTO recorrido en el paso, no contra
 * el punto final: a 150 m/s y 10 tic/s el misil avanza 15 m por tic, el
 * doble del radio de impacto, y mirando solo el final atravesaria la
 * nave sin tocarla.
 */
function avanza(m, objetivo, dt) {
    const c = m.conf || MISIL;
    m.t += dt;
    if (!objetivo || objetivo.isDestroyed || objetivo.guardada
            || objetivo.systemId !== m.sistema) {
        return 'perdido';
    }
    if (m.t > c.vida) return 'perdido';

    // --- Punto de intercepcion: donde estara la nave cuando llegue ---
    const tvx = objetivo.vx || 0, tvy = objetivo.vy || 0, tvz = objetivo.vz || 0;
    const rx = objetivo.x - m.x, ry = objetivo.y - m.y, rz = objetivo.z - m.z;
    const dist = Math.sqrt(rx * rx + ry * ry + rz * rz);
    const vel = Math.sqrt(m.vx * m.vx + m.vy * m.vy + m.vz * m.vz) || 1;
    const tLlegada = Math.min(4.0, dist / Math.max(vel, 1));
    const ax = rx + tvx * tLlegada, ay = ry + tvy * tLlegada, az = rz + tvz * tLlegada;
    const deseado = norm({ x: ax, y: ay, z: az });

    // --- Giro limitado, que crece con el tiempo de vuelo ---
    const k = Math.min(1, m.t / c.tiempoGiro);
    const giro = c.giroInicial + (c.giroMax - c.giroInicial) * k * k;
    const actual = { x: m.vx / vel, y: m.vy / vel, z: m.vz / vel };
    const nuevo = giraHacia(actual, deseado, giro * dt);

    // --- Empuje hasta la velocidad de crucero ---
    const v2 = Math.min(c.velMax, vel + c.acel * dt);
    const px = m.x, py = m.y, pz = m.z;
    m.vx = nuevo.x * v2; m.vy = nuevo.y * v2; m.vz = nuevo.z * v2;
    m.x += m.vx * dt; m.y += m.vy * dt; m.z += m.vz * dt;

    // --- Impacto contra el segmento del paso ---
    // La nave tambien se ha movido en este tic: se mira en SU marco, con
    // el misil moviendose respecto a ella.
    const ox = objetivo.x, oy = objetivo.y, oz = objetivo.z;
    const d = distPuntoSegmento(ox, oy, oz,
        px - tvx * dt, py - tvy * dt, pz - tvz * dt, m.x, m.y, m.z);
    if (d <= c.radioImpacto) {
        m.x = ox; m.y = oy; m.z = oz;
        return 'impacto';
    }
    return 'vuela';
}

/**
 * Si se le puede lanzar. Los pilotos son 'ship' y los piratas y guardias
 * del mapa, 'npc'; una roca, un planeta o una estacion, no.
 */
function esNave(e) {
    const t = e.entityType || 'ship';
    return t === 'ship' || t === 'npc';
}

// --- Geometria ---

function distancia(a, b) {
    const dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z;
    return Math.sqrt(dx * dx + dy * dy + dz * dz);
}

function norm(v) {
    const l = Math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) || 1;
    return { x: v.x / l, y: v.y / l, z: v.z / l };
}

/** Gira el vector unitario `a` hacia `b` como mucho `maxAng` radianes. */
function giraHacia(a, b, maxAng) {
    const dot = Math.max(-1, Math.min(1, a.x * b.x + a.y * b.y + a.z * b.z));
    const ang = Math.acos(dot);
    if (ang <= maxAng || ang < 1e-6) return b;
    // La perpendicular a `a` en el plano a-b. Si estan opuestos, cualquier
    // perpendicular vale.
    let px = b.x - a.x * dot, py = b.y - a.y * dot, pz = b.z - a.z * dot;
    let pl = Math.sqrt(px * px + py * py + pz * pz);
    if (pl < 1e-6) {
        const eje = Math.abs(a.y) < 0.9 ? { x: 0, y: 1, z: 0 } : { x: 1, y: 0, z: 0 };
        px = a.y * eje.z - a.z * eje.y;
        py = a.z * eje.x - a.x * eje.z;
        pz = a.x * eje.y - a.y * eje.x;
        pl = Math.sqrt(px * px + py * py + pz * pz);
    }
    px /= pl; py /= pl; pz /= pl;
    const c = Math.cos(maxAng), s = Math.sin(maxAng);
    return norm({ x: a.x * c + px * s, y: a.y * c + py * s, z: a.z * c + pz * s });
}

function distPuntoSegmento(qx, qy, qz, ax, ay, az, bx, by, bz) {
    const abx = bx - ax, aby = by - ay, abz = bz - az;
    const l2 = abx * abx + aby * aby + abz * abz;
    let t = l2 > 0 ? ((qx - ax) * abx + (qy - ay) * aby + (qz - az) * abz) / l2 : 0;
    t = Math.max(0, Math.min(1, t));
    const cx = ax + abx * t - qx, cy = ay + aby * t - qy, cz = az + abz * t - qz;
    return Math.sqrt(cx * cx + cy * cy + cz * cz);
}

module.exports = {
    MISIL,
    MISIL_NPC,
    ESPERA,
    esNave,
    equipaNave,
    tickNave,
    puedeLanzar,
    lanza,
    avanza,
    giraHacia,
};
