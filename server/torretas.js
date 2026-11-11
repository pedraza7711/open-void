// ============================================================
//  TORRETAS DE LA LABORER, EN MANOS DE LA IA DE A BORDO
//
//  Una carguera de 38 m no gira como un caza: 20-32 °/s contra los 70-80
//  de un pirata. Asi que no pelea apuntando con el morro, pelea con
//  torretas. Las lleva la IA de la nave -la misma voz que se rie del
//  capitan-, y lo que el capitan pone es la NAVE: la IA le pide como
//  colocarla para tener angulo.
//
//  DOS TORRETAS, DOS MEDIAS ESFERAS
//
//    dorsal   en el lomo, delante del canal de servicio. Ve todo lo que
//             queda por encima del plano de las alas (y unos grados por
//             debajo: el casco cae en curva). No ve hacia popa a ras del
//             lomo: las aletas de las gondolas y el propio canal tapan.
//    ventral  en la panza, entre el tren delantero y el de las gondolas.
//             Retractil: posada hay 90 cm hasta el suelo. Ve lo de abajo,
//             pero no hacia proa a ras de la panza: la barbilla del morro.
//
//  Solo coinciden en una franja a la altura de las alas: un pirata DE
//  COSTADO lo tienen las dos. Eso es lo que la IA pide. Encima o debajo,
//  tira una sola; delante a ras de la panza o detras a ras del lomo, a
//  veces ninguna.
//
//  COMO APUNTA. Cada torreta guarda hacia donde mira en EJES DE LA NAVE y
//  gira hacia el punto de adelanto a su velocidad: si la nave gira, la
//  torreta tiene que corregir. Dispara rafagas cuando esta encima del
//  blanco. El error crece con lo que gira la nave (los bandazos del piloto
//  le estropean la punteria) y con la distancia.
//
//  A QUIEN. Solo con el seguro quitado (c_armamento), y solo a hostiles:
//  a quien nos tenga fijados, al pirata que el capitan haya fijado, y -en
//  modo «libre»- a cualquier pirata en alcance (salvo que el capitan siga
//  con la tregua del novato: no se la rompe la IA por su cuenta). Nunca a
//  un piloto ni a un civil. Modos: libre | fijado | alto.
//
//  EL MODO COMBATE (ifcs.js, env.combate): con un hostil encima, o si las
//  torretas han disparado hace poco, los propulsores de maniobra van a
//  plena potencia. Lo decide esto y viaja en el estado del IFCS.
//
//  Puro, sin red: server/tests/torretas.js. Lo cablea server/juego/torretas.js.
// ============================================================

const Ajustes = require('./ajustes');
const { giraHacia } = require('./misiles.js');
const Disparos = require('./disparos.js');

const GRAD = 180 / Math.PI;

// Donde va cada torreta, en ejes de la nave del servidor: r a estribor,
// u arriba, f a proa (m). Salen del generador de la Laborer (Blender: x
// estribor, y proa, z arriba) menos FREELANCER_BAJADA (3 m) en altura:
//   dorsal  (0, 3,6, 8,1) en el lomo   -> pivote 0,45 m por encima
//   ventral (0, -6,0, 0,95) en la panza -> pivote 0,45 m por debajo
// (el eje de cabeceo del glb va a 0,35 m, y el juego la monta a 1,3).
// `n` es hacia donde mira su media esfera. COPIA en client/scripts/TorretasNave.gd.
const MONTAJES = [
    { id: 'dorsal', r: 0, u: 5.55, f: 3.6, n: 1, ciega: -1 },
    { id: 'ventral', r: 0, u: -2.5, f: -6.0, n: -1, ciega: 1 },
];
// Lo que se baja cada torreta por debajo de su plano (°): el casco cae en curva.
const BAJA_PLANO = 8;
// El cono tapado de cada una (° alrededor de popa la dorsal, de proa la
// ventral), y hasta que elevacion tapa (° sobre su plano).
const CIEGA_CONO = 28;
const CIEGA_ALTO = 14;

// El cañon de las torretas: algo mas rapido que el del piloto (alcance ~650 m).
const TORRETA = Object.assign({}, Disparos.CANON, {
    velocidad: 520,
    vida: 1.25,
    danio: 3.5,
    cadencia: 0,
    capCoste: 0,
});

const GIRO = 110;            // °/s que gira una torreta
const ALCANCE = 620;         // m: mas lejos no gasta municion
const RAFAGA = 4;            // disparos por rafaga
const ENTRE = 0.11;          // s entre disparos de la rafaga
const PAUSA = 0.55;          // s entre rafagas
const ENCIMA = 2.0;          // ° de la torreta al punto de adelanto para soltar la rafaga
const ERROR_BASE = 0.9;      // ° de error con la nave quieta
const ERROR_GIRO = 0.06;     // ° de error mas por cada °/s que gire la nave
const ERROR_LEJOS = 0.6;     // ° de error mas a todo el alcance
// Modo combate: cuanto dura despues del ultimo hostil o el ultimo disparo.
const COMBATE_RADIO = 2500;  // m: un hostil que nos fija a menos de esto
const COMBATE_S = 8;         // s que se queda puesto despues
// La nave da bandazos: por encima de esto (°/s) la IA se queja.
const BANDAZOS = 24;

const MODOS = ['libre', 'fijado', 'alto'];

const _clamp = (v, a, b) => (v < a ? a : (v > b ? b : v));
const _dot = (a, b) => a.x * b.x + a.y * b.y + a.z * b.z;

/** La base de la nave (unitaria): f a proa, u arriba, r = f x u (estribor). */
function base(ship) {
    let f = { x: ship.headingX, y: ship.headingY, z: ship.headingZ };
    if (!Number.isFinite(f.x) || Math.hypot(f.x, f.y, f.z) < 0.5) {
        const yr = (ship.rotY || 0) / GRAD, pr = (ship.rotX || 0) / GRAD;
        f = { x: Math.sin(yr) * Math.cos(pr), y: Math.sin(pr), z: Math.cos(yr) * Math.cos(pr) };
    }
    const fl = Math.hypot(f.x, f.y, f.z) || 1;
    f = { x: f.x / fl, y: f.y / fl, z: f.z / fl };
    let u = { x: ship.upX, y: ship.upY, z: ship.upZ };
    if (!Number.isFinite(u.x)) u = { x: 0, y: 1, z: 0 };
    const fu = _dot(f, u);
    u = { x: u.x - f.x * fu, y: u.y - f.y * fu, z: u.z - f.z * fu };
    let ul = Math.hypot(u.x, u.y, u.z);
    if (ul < 0.05) { u = Math.abs(f.y) < 0.9 ? { x: 0, y: 1, z: 0 } : { x: 1, y: 0, z: 0 }; ul = 1; }
    u = { x: u.x / ul, y: u.y / ul, z: u.z / ul };
    const r = { x: f.y * u.z - f.z * u.y, y: f.z * u.x - f.x * u.z, z: f.x * u.y - f.y * u.x };
    return { f, u, r };
}

/** De ejes de la nave (r, u, f) al mundo, y al reves. */
function aMundo(b, l) {
    return {
        x: b.r.x * l.r + b.u.x * l.u + b.f.x * l.f,
        y: b.r.y * l.r + b.u.y * l.u + b.f.y * l.f,
        z: b.r.z * l.r + b.u.z * l.u + b.f.z * l.f,
    };
}
function aNave(b, v) {
    return { r: _dot(v, b.r), u: _dot(v, b.u), f: _dot(v, b.f) };
}

/** Donde esta el pivote de una torreta, en el mundo. */
function posicion(ship, b, m) {
    const o = aMundo(b, m);
    return { x: ship.x + o.x, y: ship.y + o.y, z: ship.z + o.z };
}

/**
 * Si la torreta `m` puede apuntar hacia `d` (unitario, ejes de la nave
 * {r,u,f}). Devuelve '' si si, o por que no: 'plano' (al otro lado del
 * casco) o 'tapado' (el cono ciego).
 */
function enArco(m, d) {
    const el = Math.asin(_clamp(d.u * m.n, -1, 1)) * GRAD;
    if (el < -Ajustes.valor('torreta_baja_plano')) return 'plano';
    // El cono ciego: hacia popa la dorsal (ciega -1), hacia proa la ventral.
    const haciaCiega = d.f * m.ciega;
    if (el < CIEGA_ALTO && haciaCiega > Math.cos(CIEGA_CONO / GRAD)) return 'tapado';
    return '';
}

/** Lo que gira la nave ahora (°/s), del IFCS. */
function giroNave(ship) {
    return Math.hypot(ship.wp || 0, ship.wy || 0, ship.wr || 0);
}

/** El estado nuevo de las torretas de una nave. */
function estadoNuevo() {
    return {
        modo: 'libre',
        // Hacia donde mira cada una, en ejes de la nave (de serie, a proa).
        t: MONTAJES.map((m) => ({ id: m.id, d: { r: 0, u: 0, f: 1 }, queda: 0, espera: 0, blanco: '', estado: 'reposo' })),
        combateHasta: 0,
        disparoUltimo: 0,
        bandazosS: 0,
    };
}

/**
 * Los blancos posibles de la IA, por prioridad: quien nos fija primero,
 * luego el fijado del capitan, luego cualquier pirata en alcance. Cada uno
 * con su distancia. `esHostil(n)` dice si es un pirata (o de una faccion
 * hostil al piloto); `fijaA(n)` si nos tiene fijados.
 */
function blancos(ship, candidatos, esHostil, modo) {
    const out = [];
    if (modo === 'alto') return out;
    for (const n of candidatos) {
        if (n === ship || n.id === ship.id || n.isDestroyed || n.guardada || n.isLanded) continue;
        if (!Disparos.esBlanco(n)) continue;
        if (n.systemId !== ship.systemId) continue;
        const dist = Math.hypot(n.x - ship.x, n.y - ship.y, n.z - ship.z);
        if (dist > ALCANCE * 1.6) continue;
        const nosFija = n.isNPC && n.lockedTargetId === ship.id && n.aiState === 'ATTACK';
        const fijado = ship.lockedTargetId === n.id;
        const hostil = esHostil(n);
        let pri = -1;
        if (nosFija) pri = 3;
        else if (fijado && hostil) pri = 2;
        else if (hostil && modo === 'libre' && !ship.novatoIntocable) pri = 1;
        if (pri < 0) continue;
        out.push({ n, dist, pri });
    }
    out.sort((a, b) => (b.pri - a.pri) || (a.dist - b.dist));
    return out;
}

/** Una direccion con un error al azar dentro de un cono de `err` grados. */
function desvia(d, err, azar) {
    const ang = err / GRAD * Math.sqrt(azar());
    const rot = azar() * Math.PI * 2;
    const ref = Math.abs(d.y) < 0.9 ? { x: 0, y: 1, z: 0 } : { x: 1, y: 0, z: 0 };
    let ux = d.y * ref.z - d.z * ref.y, uy = d.z * ref.x - d.x * ref.z, uz = d.x * ref.y - d.y * ref.x;
    const ul = Math.hypot(ux, uy, uz) || 1;
    ux /= ul; uy /= ul; uz /= ul;
    const wx = d.y * uz - d.z * uy, wy = d.z * ux - d.x * uz, wz = d.x * uy - d.y * ux;
    const s = Math.sin(ang), c = Math.cos(ang);
    const px = Math.cos(rot) * ux + Math.sin(rot) * wx;
    const py = Math.cos(rot) * uy + Math.sin(rot) * wy;
    const pz = Math.cos(rot) * uz + Math.sin(rot) * wz;
    return { x: d.x * c + px * s, y: d.y * c + py * s, z: d.z * c + pz * s };
}

/**
 * Un paso de las torretas de `ship`. `candidatos` son las naves del
 * sistema. Devuelve los disparos que salen: [{o, d, blanco}] (el que llama
 * los da de alta). `dt` en s, `ahora` en ms.
 *
 * `opc`: { esHostil(n), azar }.
 */
function paso(ship, candidatos, dt, ahora, opc) {
    const est = ship.torretas || (ship.torretas = estadoNuevo());
    const azar = (opc && opc.azar) || Math.random;
    const esHostil = (opc && opc.esHostil) || ((n) => n.isNPC && n.faccion === 'pirata');
    const b = base(ship);
    const salen = [];
    const lista = blancos(ship, candidatos, esHostil, est.modo);
    const armada = !!ship.armado && !ship.isLanded && !ship.isOnFoot && !ship.isDestroyed;
    // La ventral se recoge posada o con el tren fuera (aterrizando).
    const recogida = (m) => m.id === 'ventral' && (ship.isLanded || ship.landingMode);
    const giroN = giroNave(ship);

    // El modo combate: alguien nos fija cerca, o hemos disparado hace poco.
    const amenaza = candidatos.some((n) => n.isNPC && !n.isDestroyed && n.lockedTargetId === ship.id
        && n.aiState === 'ATTACK' && Math.hypot(n.x - ship.x, n.y - ship.y, n.z - ship.z) < COMBATE_RADIO);
    if (amenaza) est.combateHasta = ahora + COMBATE_S * 1000;

    for (let i = 0; i < MONTAJES.length; i++) {
        const m = MONTAJES[i];
        const t = est.t[i];
        t.espera = Math.max(0, t.espera - dt);
        if (recogida(m)) {
            t.estado = 'recogida'; t.blanco = ''; t.queda = 0;
            t.d = { r: 0, u: 0, f: 1 };
            continue;
        }
        const o = posicion(ship, b, m);
        // El primer blanco de la lista que esta torreta puede ver.
        let elegido = null, dirN = null, dirMundo = null;
        for (const c of lista) {
            const n = c.n;
            const v = { x: n.vx || 0, y: n.vy || 0, z: n.vz || 0 };
            const tt = Disparos.interceptacion(o, n, v, TORRETA.velocidad);
            if (tt === null) continue;
            const px = n.x + v.x * tt - o.x, py = n.y + v.y * tt - o.y, pz = n.z + v.z * tt - o.z;
            const l = Math.hypot(px, py, pz) || 1;
            if (l > Ajustes.valor('torreta_alcance')) continue;
            const dm = { x: px / l, y: py / l, z: pz / l };
            const dn = aNave(b, dm);
            if (enArco(m, dn) !== '') continue;
            elegido = c; dirN = dn; dirMundo = dm;
            break;
        }
        if (!elegido) {
            t.blanco = ''; t.queda = 0;
            t.estado = lista.length ? 'sin_angulo' : 'reposo';
            // Sin nada que hacer vuelve despacio a proa.
            const vuelta = giraHacia({ x: t.d.r, y: t.d.u, z: t.d.f }, { x: 0, y: 0, z: 1 }, GIRO / GRAD * dt * 0.5);
            t.d = { r: vuelta.x, u: vuelta.y, f: vuelta.z };
            continue;
        }
        // Girar hacia el punto de adelanto, en ejes de la nave.
        const nuevo = giraHacia({ x: t.d.r, y: t.d.u, z: t.d.f }, { x: dirN.r, y: dirN.u, z: dirN.f },
            Ajustes.valor('torreta_giro') / GRAD * dt);
        t.d = { r: nuevo.x, u: nuevo.y, f: nuevo.z };
        t.blanco = elegido.n.id;
        const fuera = Math.acos(_clamp(t.d.r * dirN.r + t.d.u * dirN.u + t.d.f * dirN.f, -1, 1)) * GRAD;
        if (!armada) { t.estado = 'seguro'; t.queda = 0; continue; }
        t.estado = fuera <= ENCIMA ? 'fuego' : 'busca';
        // La rafaga: empieza encima del blanco y, empezada, se acaba.
        if (t.queda <= 0 && t.espera <= 0 && fuera <= ENCIMA) {
            t.queda = RAFAGA;
        }
        if (t.queda > 0 && t.espera <= 0) {
            t.queda--;
            t.espera = t.queda > 0 ? ENTRE : Ajustes.valor('torreta_pausa');
            const err = Ajustes.valor('torreta_error') + ERROR_GIRO * giroN
                + ERROR_LEJOS * _clamp(elegido.dist / ALCANCE, 0, 1);
            const dirReal = aMundo(b, t.d);
            const d = desvia(dirReal, err, azar);
            // Sale de la boca de los cañones, no del pivote.
            const boca = { x: o.x + dirReal.x * 2.2, y: o.y + dirReal.y * 2.2, z: o.z + dirReal.z * 2.2 };
            salen.push({ o: boca, d, blanco: elegido.n.id, torreta: m.id });
            est.disparoUltimo = ahora;
            est.combateHasta = Math.max(est.combateHasta, ahora + COMBATE_S * 1000);
        }
        void dirMundo;
    }

    // Bandazos: la nave gira mucho mientras hay a quien disparar.
    if (lista.length && giroN > BANDAZOS) est.bandazosS += dt;
    else est.bandazosS = Math.max(0, est.bandazosS - dt * 2);

    est.combate = ahora < est.combateHasta;
    est.consejo = consejo(ship, b, lista[0] || null, est, armada);
    // El blanco principal, en ejes de la nave: el HUD lo pinta en la vista
    // desde popa, con la franja donde lo tienen las dos torretas.
    est.principal = null;
    if (lista[0]) {
        const n = lista[0].n;
        const l = lista[0].dist || 1;
        est.principal = { id: n.id, dist: lista[0].dist,
            d: aNave(b, { x: (n.x - ship.x) / l, y: (n.y - ship.y) / l, z: (n.z - ship.z) / l }) };
    }
    return salen;
}

/**
 * Lo que la IA le pide al capitan para tener angulo, mirando el blanco
 * principal. { c, lado } o null si no hay nada que pedir.
 *
 *   seguro        hay un hostil y las armas estan en seguro
 *   bien          lo tienen las dos torretas: asi
 *   morro         lo tiene delante del morro: que dispare el
 *   levanta_ala   esta por encima, de un lado: levantar el ala de ese lado
 *   baja_ala      por debajo, de un lado: bajar el ala de ese lado
 *   alabee        encima o debajo, en la vertical: alabear y dejarlo de costado
 *   gire          delante o detras a ras: girar para dejarlo de costado
 *   lejos         fuera de alcance
 *   quieto        la nave da bandazos y no acierta
 *
 * Levantar el ala de estribor (alabear a babor) inclina el «arriba» de la
 * nave hacia babor: lo que estaba arriba a estribor baja hacia el plano
 * de las alas. Por eso, arriba a un lado se pide levantar ESE ala.
 */
function consejo(ship, b, c, est, armada) {
    if (!c) return null;
    const n = c.n;
    const rel = { x: n.x - ship.x, y: n.y - ship.y, z: n.z - ship.z };
    const l = Math.hypot(rel.x, rel.y, rel.z) || 1;
    const d = aNave(b, { x: rel.x / l, y: rel.y / l, z: rel.z / l });
    const lado = d.r >= 0 ? 'estribor' : 'babor';
    if (!armada && !ship.isLanded) return { c: 'seguro', lado };
    if (c.dist > Ajustes.valor('torreta_alcance') * 1.15) return { c: 'lejos', lado };
    if (est.bandazosS > 2.0) return { c: 'quieto', lado };
    let ven = 0;
    for (const m of MONTAJES) {
        // Desde el pivote de cada torreta, no desde el centro.
        const o = aMundo(b, m);
        const r2 = { x: rel.x - o.x, y: rel.y - o.y, z: rel.z - o.z };
        const l2 = Math.hypot(r2.x, r2.y, r2.z) || 1;
        if (enArco(m, aNave(b, { x: r2.x / l2, y: r2.y / l2, z: r2.z / l2 })) === '') ven++;
    }
    if (ven >= 2) return { c: 'bien', lado };
    if (d.f > Math.cos(20 / GRAD)) return { c: 'morro', lado };
    if (Math.abs(d.r) > 0.35) return { c: d.u > 0 ? 'levanta_ala' : 'baja_ala', lado };
    if (Math.abs(d.u) >= Math.abs(d.f)) return { c: 'alabee', lado };
    return { c: 'gire', lado };
}

/** Cambia el modo de las torretas ('libre' | 'fijado' | 'alto' | 'siguiente'). */
function ponModo(ship, modo) {
    const est = ship.torretas || (ship.torretas = estadoNuevo());
    if (modo === 'siguiente') modo = MODOS[(MODOS.indexOf(est.modo) + 1) % MODOS.length];
    if (!MODOS.includes(modo)) return false;
    est.modo = modo;
    return true;
}

/** Lo que va al piloto (s_torretas). */
function paraCliente(ship) {
    const est = ship.torretas;
    if (!est) return null;
    const r2 = (v) => Math.round(v * 1000) / 1000;
    return {
        modo: est.modo,
        combate: !!est.combate,
        consejo: est.consejo || null,
        blanco: est.principal ? { id: est.principal.id, dist: Math.round(est.principal.dist),
            d: [r2(est.principal.d.r), r2(est.principal.d.u), r2(est.principal.d.f)] } : null,
        t: est.t.map((t) => ({ id: t.id, d: [r2(t.d.r), r2(t.d.u), r2(t.d.f)], estado: t.estado, blanco: t.blanco })),
    };
}

/** Lo que ven los demas: hacia donde miran (ejes de la nave), redondeado. */
function aimsDe(ship) {
    const est = ship.torretas;
    if (!est) return undefined;
    const r2 = (v) => Math.round(v * 100) / 100;
    const out = [];
    for (const t of est.t) out.push(r2(t.d.r), r2(t.d.u), r2(t.d.f));
    return out;
}

module.exports = {
    MONTAJES, TORRETA, MODOS, ALCANCE, BAJA_PLANO, CIEGA_CONO, CIEGA_ALTO, GIRO, PAUSA, ERROR_BASE, BANDAZOS,
    base, aMundo, aNave, posicion, enArco, estadoNuevo, blancos, paso, consejo, ponModo, paraCliente, aimsDe,
};
