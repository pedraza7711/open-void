/**
 * COMBUSTIBLE: lo que gasta la postcombustion y el salto galactico.
 *
 * VOLAR ES GRATIS. Moverse por un sistema -la subluz, la curvatura, subir y
 * bajar de un planeta- no gasta nada, y asi tiene que seguir: un deposito
 * que se vacia por volar convierte cada viaje en una cuenta, y deja tirado
 * en mitad de la nada a quien se equivoca en ella. Aqui solo gastan dos
 * cosas que son un LUJO:
 *
 *   - la POSTCOMBUSTION (el boost del IFCS), mientras empuja de verdad;
 *   - el SALTO GALACTICO (juego/salto.js), un tanto por salto.
 *
 * Sin combustible no hay ni boost ni salto, nada mas: se sigue volando.
 * Y nunca hay que quedarse varado en un sistema sin agua ni ciudad: la
 * CELULA DE EMERGENCIA recarga sola, despacio, hasta lo que cuesta un salto.
 *
 * Se llena:
 *   - AMARIZADA en el mar (electrolisis): gratis y rapido. Es lo que hace
 *     que el agua de los planetas sirva para algo mas que para mirarla.
 *   - EN RASANTE sobre el agua con el COLECTOR (modulos.js): sin pararse.
 *   - En una CIUDAD, pagando (economy.js, refuelQuote/applyRefuel).
 *   - Con una CELULA DE COMBUSTIBLE de la mochila (objetos.js).
 *
 * El maximo sale del modulo `deposito` (modulos.js, campo combustibleMax);
 * lo que queda se guarda en la ficha (persistence.js). Una ficha de antes
 * de que existiera el combustible entra con el deposito lleno: nadie lo
 * nota hasta que encadena varios saltos.
 *
 * Funciones puras sobre la nave: se prueban sin el juego (tests/combustible.js).
 */
const Ajustes = require('./ajustes');

const env = (nombre, defecto) => {
    const v = Number(process.env[nombre]);
    return Number.isFinite(v) && v > 0 ? v : defecto;
};

const CONSUMO_BOOST = env('NAVES_COMBUSTIBLE_BOOST', 0.6);        // u por segundo de boost
const COSTE_SALTO = env('NAVES_COMBUSTIBLE_SALTO', 20);           // u por salto galactico
const REGEN_EMERGENCIA = env('NAVES_COMBUSTIBLE_EMERGENCIA', 0.02); // u/s, hasta COSTE_SALTO
const REPOSTA_MAR = env('NAVES_COMBUSTIBLE_MAR', 2.0);            // u/s amarizada
const REPOSTA_RASANTE = env('NAVES_COMBUSTIBLE_RASANTE', 1.5);    // u/s con el colector
const RASANTE_ALTURA = 8;                                         // m sobre el agua, como mucho
const RASANTE_VELOCIDAD = 15;                                     // m/s, como poco
const PRECIO_UNIDAD = env('NAVES_COMBUSTIBLE_PRECIO', 3);         // creditos por u en ciudad
const CELULA = 25;                                                // u por celula de combustible
const BAJO = 0.2;
// Vaciado a boost, no vuelve a encenderse hasta tener esto: sin ese margen,
// la pizca que mete la celula de emergencia lo encendia y apagaba a tirones.
const REENCENDIDO_BOOST = 5;                                                 // fraccion: aviso de reserva
const MAX_DEFECTO = 100;

function max(ship) {
    return Number(ship && ship.combustibleMax) > 0 ? Number(ship.combustibleMax) : MAX_DEFECTO;
}

/**
 * Deja el combustible en un numero valido: lleno si no habia (ficha de
 * antes, nave nueva), y nunca por encima del maximo.
 */
function asegura(ship) {
    if (!ship) return;
    const m = max(ship);
    const c = Number(ship.combustible);
    ship.combustible = Number.isFinite(c) ? Math.max(0, Math.min(m, c)) : m;
}

/** Lo que queda. Sin numero todavia cuenta como lleno, igual que en `asegura`. */
function queda(ship) {
    const c = Number(ship && ship.combustible);
    return Number.isFinite(c) ? c : max(ship);
}

/** ¿Hay para la postcombustion? */
function puedeBoost(ship) {
    return queda(ship) > (ship && ship.boostSeco ? REENCENDIDO_BOOST : 0);
}

/** ¿Hay para un salto galactico? */
function puedeSaltar(ship) {
    return queda(ship) >= Ajustes.valor('combustible_salto') - 1e-9;
}

/** Cobra un salto. Devuelve false si no habia bastante (y no toca nada). */
function cobraSalto(ship) {
    if (!puedeSaltar(ship)) return false;
    asegura(ship);
    ship.combustible = Math.max(0, ship.combustible - Ajustes.valor('combustible_salto'));
    return true;
}

/**
 * Un tick. `s` dice que ha pasado en el: `boostSeg` los segundos que la
 * postcombustion empujo de verdad, `amarizada` si esta posada en el mar y
 * `rasante` si pasa en rasante sobre el agua (la condicion la mira el
 * bucle, que sabe la altitud y el bioma).
 *
 * Devuelve {repostando, de: 'mar'|'rasante'|'emergencia'|'', lleno, bajo}:
 * `lleno` y `bajo` solo son true en el tick en que se CRUZA el umbral, para
 * que quien avise lo haga una vez.
 */
function tick(ship, dt, s = {}) {
    asegura(ship);
    const m = max(ship);
    const antes = ship.combustible;
    let c = antes;
    if (s.boostSeg > 0) c -= s.boostSeg * Ajustes.valor('combustible_boost');
    // Seco ANTES de repostar: la emergencia mete algo en el mismo tick.
    if (c <= 0) ship.boostSeco = true;
    let de = '';
    if (s.amarizada) { c += Ajustes.valor('combustible_mar') * dt; de = 'mar'; }
    else if (s.rasante && (ship.modColector || 0) > 0) { c += Ajustes.valor('combustible_rasante') * dt; de = 'rasante'; }
    else if (c < Ajustes.valor('combustible_salto')) { c = Math.min(Ajustes.valor('combustible_salto'), c + Ajustes.valor('combustible_emergencia') * dt); de = 'emergencia'; }
    c = Math.max(0, Math.min(m, c));
    ship.combustible = c;
    if (c >= REENCENDIDO_BOOST) ship.boostSeco = false;
    return {
        repostando: (de === 'mar' || de === 'rasante') && antes < m,
        de,
        lleno: antes < m && c >= m,
        bajo: antes > m * BAJO && c <= m * BAJO,
    };
}

/** Echa una celula de combustible. Devuelve lo que entro (0 si iba lleno). */
function usaCelula(ship) {
    asegura(ship);
    const entra = Math.min(Ajustes.valor('combustible_celula'), max(ship) - ship.combustible);
    ship.combustible += entra;
    return entra;
}

/** Lo que se le cuenta al piloto, redondeado a una decima. */
function paraCliente(ship) {
    return {
        combustible: Math.round((Number(ship.combustible) || 0) * 10) / 10,
        combustibleMax: max(ship),
    };
}

module.exports = {
    CONSUMO_BOOST, COSTE_SALTO, REGEN_EMERGENCIA, REPOSTA_MAR, REPOSTA_RASANTE, RASANTE_ALTURA,
    RASANTE_VELOCIDAD, PRECIO_UNIDAD, CELULA, BAJO, MAX_DEFECTO, REENCENDIDO_BOOST,
    max, asegura, queda, puedeBoost, puedeSaltar, cobraSalto, tick, usaCelula, paraCliente,
};
