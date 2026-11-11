/**
 * ============================================================
 *  LOS GIGANTES GASEOSOS: BAJAR A LAS NUBES
 *
 *  Un gaseoso no tiene suelo. Su "superficie" es la capa alta de nubes
 *  (planet_terrain.js, forma 'gas', GAS_CAPA), y hasta ahora la nave
 *  flotaba sobre ella como sobre un suelo de cristal. Ahora se puede
 *  BAJAR: por debajo de la capa hay un mar de gas que se espesa con la
 *  profundidad, hasta un fondo a PROF_FONDO metros donde la presion ya no
 *  deja pasar.
 *
 *  Para que bajar sirva de algo:
 *
 *    - RECOGER. Con el SIFON (modulos.js) la nave sorbe gas mientras vuela
 *      despacio dentro de las nubes. Arriba sale Hidrogeno, barato; por
 *      debajo de PROF_HELIO sale Helio-3, que es el que vale.
 *    - EL PRECIO. Por debajo de la profundidad segura de la nave (base
 *      PROF_SEGURA, mas con el CASCO DE PRESION) la presion aplasta el
 *      blindaje y luego el casco. El Helio-3 empieza mas hondo de lo que
 *      aguanta una nave de serie: bajar a por el es una decision.
 *    - PARA QUE. El Helio-3 se vende caro en los astilleros o se quema en
 *      el motor de salto para llegar mas lejos (juego/salto.js, HELIO_*).
 *
 *  La profundidad se mide desde la capa de nubes, que es la MISMA esfera
 *  que dibuja el cliente (ShipController.radio_gas) y que el terreno
 *  devuelve para el gas. El fondo es otra esfera, mas abajo: es el suelo
 *  de getGroundRadius (server.js) y de PrediccionVuelo._suelo, con la
 *  misma cuenta en los dos (radioFondo / GAS_PROF_FONDO).
 *
 *  Funciones puras sobre la nave y el planeta: se prueban sin levantar el
 *  juego (tests/gas.js).
 * ============================================================
 */

const Terrain = require('./planet_terrain');
const Ajustes = require('./ajustes');

// Metros por debajo de la capa de nubes hasta el fondo. El mismo numero
// esta en PrediccionVuelo.gd (GAS_PROF_FONDO): si no coinciden, la
// prediccion del cliente choca con un suelo que el servidor no tiene.
const PROF_FONDO = 1600;
// Por encima de esto se va entre jirones: aun no hay gas que sorber.
const PROF_MIN = 40;
// Desde aqui el sifon saca Helio-3 en vez de Hidrogeno.
const PROF_HELIO = 700;
// Lo que aguanta una nave de serie sin que la presion le haga nada.
const PROF_SEGURA = 450;
// Con el sifon abierto hay que ir despacio: a mas velocidad la toma se
// ahoga y no entra nada.
const VEL_MAX = 70;
// Segundos por unidad de Hidrogeno con el sifon de nivel 1. Cada nivel
// recorta (SIFON_PASO); el Helio-3 tarda HELIO_LENTO veces mas.
const PULSO_S = 6.0;
const HELIO_LENTO = 2.0;
// Daño de la presion por segundo: una base al pasarse y lo que crece por
// cada cien metros de exceso. Va contra el blindaje y luego el casco: el
// escudo no para la presion.
const PRESION_BASE = 1.5;
const PRESION_POR_100 = 1.6;

const HIDROGENO = 'Hidrógeno';
const HELIO = 'Helio-3';

/** Radio de la capa de nubes: la esfera que se ve, y desde donde se mide la profundidad. */
function radioNubes(planeta) {
    const R = planeta.radius || 7000;
    return R + Terrain.MIN_HEIGHT + Terrain.GAS_CAPA * Terrain.amplitud(R);
}

/** Radio del fondo: hasta donde se puede bajar. Es el suelo del gaseoso. */
function radioFondo(planeta) {
    return radioNubes(planeta) - PROF_FONDO;
}

/** Metros por debajo de la capa de nubes (0 si se esta por encima). */
function profundidad(planeta, distCentro) {
    return Math.max(0, radioNubes(planeta) - distCentro);
}

/** Lo que aguanta esta nave sin daño: la base, o lo que diga su casco de presion. */
function profSegura(ship) {
    const p = Number(ship && ship.profSegura);
    return Number.isFinite(p) && p > 0 ? p : Ajustes.valor('gas_prof_segura');
}

/** Segundos por unidad con este sifon y a esta profundidad. */
function pulso(ship, prof) {
    const nivel = Math.max(1, Math.floor(Number(ship && ship.modSifon) || 1));
    // 6 s y 4 s: el segundo nivel vale menos que el primero.
    const s = Ajustes.valor('gas_pulso_s') * [1, 0.67][Math.min(1, nivel - 1)];
    return prof >= Ajustes.valor('gas_prof_helio') ? s * Ajustes.valor('gas_helio_lento') : s;
}

/** Daño por segundo de la presion a esta profundidad (0 si es segura). */
function danoPresion(ship, prof) {
    const exceso = prof - profSegura(ship);
    if (exceso <= 0) return 0;
    return Ajustes.valor('gas_presion_base') + Ajustes.valor('gas_presion_por_100') * exceso / 100;
}

/**
 * Un tick dentro (o fuera) de un gaseoso. Mira y cobra, pero no suelta la
 * carga en la bodega ni avisa a nadie: devuelve que ha pasado y el bucle
 * hace lo demas (sabe la bodega, los sockets y la IA).
 *
 *   ship    la nave (usa modSifon, profSegura, speed, armor, hull)
 *   prof    metros bajo la capa de nubes (0 fuera)
 *   dt      segundos del tick
 *   hueco   unidades que caben aun en la bodega
 *
 * Devuelve {estado, recurso, unidades, dano}:
 *   estado  '' fuera de las nubes; si no, lo que enseña la cabina:
 *           'sin_sifon' | 'somero' | 'rapido' | 'llena' | 'recogiendo'
 *   recurso lo que sale a esta profundidad (Hidrogeno o Helio-3)
 *   unidades las que entran en este tick (0 casi siempre)
 *   dano    lo que la presion le quito al blindaje y al casco
 */
function tick(ship, prof, dt, hueco) {
    const out = { estado: '', recurso: prof >= Ajustes.valor('gas_prof_helio') ? HELIO : HIDROGENO, unidades: 0, dano: 0 };
    if (prof <= 0) {
        ship.gasTimer = 0;
        return out;
    }
    // La presion, primero: aplasta igual se este recogiendo o no.
    const dps = danoPresion(ship, prof);
    if (dps > 0) {
        let d = dps * dt;
        out.dano = d;
        const a = Math.min(Math.max(0, ship.armor || 0), d);
        ship.armor = (ship.armor || 0) - a;
        d -= a;
        if (d > 0) ship.hull = Math.max(0, (ship.hull || 0) - d);
    }
    if (!((ship.modSifon || 0) > 0)) { out.estado = 'sin_sifon'; return out; }
    if (prof < Ajustes.valor('gas_prof_min')) { out.estado = 'somero'; ship.gasTimer = 0; return out; }
    if ((ship.speed || 0) > Ajustes.valor('gas_vel_max')) { out.estado = 'rapido'; return out; }
    if (hueco <= 0) { out.estado = 'llena'; return out; }
    out.estado = 'recogiendo';
    // Al cambiar de gas se empieza la cuenta: medio pulso de Hidrogeno no
    // se convierte en medio pulso de Helio por bajar un metro.
    if (ship.gasRecurso !== out.recurso) { ship.gasRecurso = out.recurso; ship.gasTimer = 0; }
    ship.gasTimer = (ship.gasTimer || 0) + dt;
    const p = pulso(ship, prof);
    if (ship.gasTimer >= p) {
        ship.gasTimer -= p;
        out.unidades = 1;
    }
    return out;
}

module.exports = {
    PROF_FONDO, PROF_MIN, PROF_HELIO, PROF_SEGURA, VEL_MAX, PULSO_S, HELIO_LENTO,
    PRESION_BASE, PRESION_POR_100, HIDROGENO, HELIO,
    radioNubes, radioFondo, profundidad, profSegura, pulso, danoPresion, tick,
};
