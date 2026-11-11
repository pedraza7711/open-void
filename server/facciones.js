/**
 * ============================================================
 *  FACCIONES
 *
 *  Quien es cada nave y con quien se lleva mal. UNA tabla, y con ella el
 *  sistema de combate deja de preguntar "¿es un jugador?" para preguntar
 *  "¿es de los otros?".
 *
 *  Hasta ahora una faccion era un emoji en el nombre: `🏴‍☠️ Drone Pirata
 *  Alfa`. Nadie leia eso, asi que la unica regla de combate posible era
 *  "los NPC atacan a lo que no sea NPC" -o sea, al jugador y a nadie mas-.
 *  Por eso dos NPC nunca se habian disparado: no habia con que decidirlo.
 *
 *  LA HOSTILIDAD NO ES SIMETRICA, y eso es a proposito. `esHostil(a, b)`
 *  quiere decir "a le dispara a b", no "a y b son enemigos". Un pirata
 *  ataca a un minero civil; el minero no ataca a nadie, porque va
 *  desarmado y porque un carguero que abre fuego deja de ser un carguero.
 *  Con una relacion simetrica no habria forma de escribir eso.
 *
 *  Para que dos bandos se peleen de verdad -una batalla- hacen falta las
 *  dos direcciones, y por eso guardia y pirata se listan mutuamente.
 *
 *  Modulo aparte y sin dependencias: esto lo lee npc_ai.js, npc_flota.js
 *  y server.js, y tiene que poder medirse solo.
 * ============================================================
 */

// Cada fila:
//
//   nombre    — para los titulares y los nombres de nave.
//   icono     — se ve en la vision general del cliente.
//   modelo    — que casco le pone el cliente (client/scripts/ModelosNave.gd).
//               Vacio = el casco generado de siempre.
//   hostiles  — a QUIEN LE DISPARA esta faccion. No a quien le dispara a
//               ella.
//   combate   — si sus naves llevan armas. Los civiles no.
const FACCIONES = {
    // El jugador. Esta aqui porque tiene que poder ser objetivo y, algun
    // dia, tener reputacion con las demas; no dispara a nadie por su
    // cuenta -eso lo decide quien juega.
    piloto: {
        nombre: 'Pilotos independientes',
        icono: '🚀',
        modelo: '',
        hostiles: [],
        combate: true,
    },
    // Los de siempre. Le disparan a todo lo que no sea pirata, que es
    // exactamente como se portaban antes de que existiera esta tabla.
    pirata: {
        nombre: 'Piratas',
        icono: '🏴‍☠️',
        modelo: 'pirata',
        hostiles: ['piloto', 'guardia', 'civil'],
        combate: true,
    },
    // La ley. Existe para tener con quien pelearse: sin un segundo bando
    // armado, una batalla es un bando disparando al vacio. Antes se
    // llamaba "Guardia de Jita" a secas, de cuando era el unico sistema
    // con NPC de este bando; ahora tambien patrulla Rens.
    guardia: {
        nombre: 'Guardia estelar',
        icono: '🛡️',
        modelo: 'guardia',
        hostiles: ['pirata'],
        combate: true,
    },
    // Mineros y cargueros de los eventos. No disparan a nadie.
    civil: {
        nombre: 'Civiles',
        icono: '⛏',
        modelo: '',
        hostiles: [],
        combate: false,
    },
};

// La de una nave que no dice de cual es.
//
// Un NPC sin faccion es pirata: es lo unico que habia antes de esta tabla
// y lo unico que hay en los sistemas ya escritos, asi que asi el mundo
// existente se sigue portando igual. Y lo que no es NPC es el jugador.
const POR_DEFECTO_NPC = 'pirata';
const POR_DEFECTO_JUGADOR = 'piloto';


/** La faccion de una nave, siempre una de la tabla. */
function de(nave) {
    if (!nave) return POR_DEFECTO_JUGADOR;
    const f = nave.faccion;
    if (f && FACCIONES[f]) return f;
    return nave.isNPC ? POR_DEFECTO_NPC : POR_DEFECTO_JUGADOR;
}


/** La fila de una faccion. Nunca devuelve nada vacio. */
function ficha(id) {
    return FACCIONES[id] || FACCIONES[POR_DEFECTO_NPC];
}


/**
 * Si `a` le dispara a `b`. Ojo al sentido: no es "son enemigos".
 *
 * Nadie se dispara a si mismo ni a los suyos, y eso no hace falta
 * escribirlo en cada fila.
 */
function esHostil(a, b) {
    if (!a || !b || a === b) return false;
    return ficha(a).hostiles.indexOf(b) !== -1;
}


// Con dos enemigos a tiro, a quien se le dispara primero. Numero mas
// alto, antes.
//
// El jugador va por delante de todo lo demas, y es una decision de juego,
// no una optimizacion: un pirata que te ignora para disparar al carguero
// que tienes al lado convierte un ataque en un espectaculo. Ademas
// protege un poco a la flota civil, que si no acabaria siendo el blanco
// facil que siempre esta mas cerca.
const PRIORIDAD = {
    piloto: 3,
    guardia: 2,
    pirata: 2,
    civil: 1,
};


/** Cuanto le apetece a alguien disparar a esa faccion, de mayor a menor. */
function prioridad(id) {
    return PRIORIDAD[id] || 1;
}


/** Si esa faccion lleva armas. */
function combate(id) {
    return !!ficha(id).combate;
}


/** Si esas dos naves se pueden pelear, mire quien mire. */
function enemigas(unaNave, otraNave) {
    const a = de(unaNave);
    const b = de(otraNave);
    return esHostil(a, b) || esHostil(b, a);
}


module.exports = {
    FACCIONES,
    PRIORIDAD,
    prioridad,
    de,
    ficha,
    esHostil,
    combate,
    enemigas,
    POR_DEFECTO_NPC,
    POR_DEFECTO_JUGADOR,
};
