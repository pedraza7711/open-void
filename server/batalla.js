/**
 * ============================================================
 *  BATALLAS
 *
 *  Dos flotas armadas se matan en un sitio. Este modulo NO las pilota ni
 *  decide quien dispara a quien: de eso ya se encargan npc_ai.js y la
 *  tabla de facciones. Lo unico que hace es traducir entre el libro de
 *  cuentas del evento y las naves del mundo, en los dos sentidos:
 *
 *      evento.vetas[i]  ->  la nave i existe con ese casco
 *      la nave i        ->  evento.vetas[i] vale lo que le queda
 *
 *  Y cuando una llega a cero, lo que queda no es nada: son RESTOS con la
 *  carga que llevaba dentro. Ahi esta el motivo para meterse en medio.
 *
 *  POR QUE ASI. Es la misma forma que el cinturon de un hallazgo, y no por
 *  simetria: es que resuelve el mismo problema. Si las naves de la batalla
 *  fuesen solo objetos en memoria, un reinicio del servidor resucitaria a
 *  la flota entera con el casco lleno. El apunte por indice -el mismo que
 *  impide que reiniciar rellene una veta- hace que la nave que exploto
 *  siga explotada.
 *
 *  LO QUE UNA BATALLA HACE A LA ECONOMIA NO SE ESCRIBE EN NINGUN NUMERO
 *  DE PRECIO. Su impacto es cero a proposito. Lo que hace es estorbar:
 *  mientras dure, la flota civil no pasa por ahi (npc_flota.js lee
 *  Eventos.peligros), asi que la escasez que los cargueros tenian que
 *  cubrir se alarga sola. El precio sube porque nadie pudo llevar la
 *  carga, que es la unica razon decente para que suba un precio.
 * ============================================================
 */

const Facciones = require('./facciones.js');
const Ajustes = require('./ajustes');

// Lo que aguanta una nave de linea, repartido en las tres capas que ya
// usa el juego. La suma es lo que va en el libro: asi las barras de
// escudo/blindaje/casco del cliente siguen significando algo y el apunte
// del evento y lo que se ve son el mismo numero.
const ESCUDO = 120;
const BLINDAJE = 180;
const CASCO = 400;
// Lo que aguanta entera (700 de fabrica). Funcion y no constante: las tres capas se cambian en el
// mando de eventos (server/ajustes/combate.js).
function integridadMax() {
    return Ajustes.valor('batalla_escudo') + Ajustes.valor('batalla_blindaje') + Ajustes.valor('batalla_casco');
}

// Como se plantan las dos flotas: una enfrente de la otra, a esta
// distancia del centro del combate. Tiene que ser menor que el alcance de
// deteccion o se quedan mirandose.
const SEPARACION = 260.0;
const FRENTE = 90.0;

// Armamento. Con estos numeros un combate de seis naves se resuelve en
// unos cinco minutos: lo bastante largo para que dé tiempo a llegar desde
// el otro lado del sistema, y lo bastante corto para que la escasez que
// bloquea no se eternice.
const DAÑO = 8.0;
const CADENCIA = 3.2;
const ALCANCE_ARMA = 550.0;
const ALCANCE_RADAR = 900.0;
const DISTANCIA_OPTIMA = 350.0;
const VELOCIDAD = 16.0;
const CORREA = 1200.0;

// Lo que se rasca de una nave reventada, y cuanto flota antes de
// dispersarse.
const CARGA_RESTOS = 8;
const DURACION_RESTOS_MS = 12 * 60 * 1000;

const LETRAS = 'ABCDEFGHJKLMNPRSTUVXYZ';

// Los tipos de evento que arman naves por indice, con el mismo libro de
// cuentas. Una patrulla es una batalla con un solo bando -bandoA a 0, todas
// las naves de faccionB-: no se pelean entre ellas porque comparten
// faccion, pero facciones.js ya las hace hostiles al piloto y a los
// civiles, que es justo lo que hace falta para bloquear una ruta sin
// necesitar un segundo bando que las mate.
const TIPOS_FLOTA = ['batalla', 'patrulla'];


/** De que bando es la nave con ese indice. */
function faccionDe(ev, i) {
    return (i < ev.bandoA) ? ev.faccionA : ev.faccionB;
}


/** Integridad de una nave viva: las tres capas sumadas. */
function integridad(nave) {
    return Math.max(0, (nave.shield || 0) + (nave.armor || 0) + (nave.hull || 0));
}


function _matricula(ev, i) {
    const s = (ev.semilla || 0) + i * 613;
    return LETRAS[s % LETRAS.length] + '-' + (100 + (s % 900));
}


/**
 * Donde se planta la nave i. Los dos bandos enfrentados, cada uno en su
 * lado y en linea, para que se vean y se acerquen. Determinista a partir
 * del evento, como todo lo demas: si el servidor se reinicia a mitad de
 * combate, la flota vuelve al sitio donde estaba y no a otro.
 */
function sitioDe(ev, i) {
    const esA = i < ev.bandoA;
    const cuantosBando = esA ? ev.bandoA : (ev.cuantos - ev.bandoA);
    const puesto = esA ? i : (i - ev.bandoA);
    const centrado = puesto - (cuantosBando - 1) * 0.5;
    const lado = esA ? 1 : -1;
    return {
        x: ev.x + lado * SEPARACION,
        y: ev.y + centrado * 40.0,
        z: ev.z + centrado * FRENTE,
    };
}


/**
 * Las naves que TIENE que haber ahora mismo, sacadas del libro.
 *
 * Las que figuran a cero no salen: esas ya explotaron, y lo que hay en su
 * sitio son restos.
 */
function navesDe(ev) {
    const out = [];
    if (!TIPOS_FLOTA.includes(ev.tipo) || !ev.vetas) return out;
    for (let i = 0; i < ev.cuantos; i++) {
        const queda = ev.vetas[i];
        if (!(queda > 0)) continue;
        const faccion = faccionDe(ev, i);
        const ficha = Facciones.ficha(faccion);
        const sitio = sitioDe(ev, i);
        out.push({
            id: ev.id + '_n' + i,
            indice: i,
            faccion: faccion,
            modelo: ficha.modelo,
            name: ficha.icono + ' ' + ficha.nombre + ' ' + _matricula(ev, i),
            x: sitio.x, y: sitio.y, z: sitio.z,
            integridad: Math.min(queda, integridadMax()),
        });
    }
    return out;
}


/** Todos los ids de nave que puede llegar a crear una batalla. */
function idsNaves(ev) {
    const out = [];
    if (!TIPOS_FLOTA.includes(ev.tipo)) return out;
    for (let i = 0; i < ev.cuantos; i++) out.push(ev.id + '_n' + i);
    return out;
}


/**
 * Deja una nave recien creada lista para pelear.
 *
 * Se le ponen A MANO todos los campos que npc_ai.initNpcData pondria,
 * porque esa funcion solo corre si la nave no tiene \`aiState\` y aqui hace
 * falta decidir las distancias: dos flotas plantadas mas lejos que su
 * alcance de deteccion se quedan mirandose eternamente, y con el radar por
 * nombre -que es como lo decide initNpcData, buscando "Crucero" en el
 * nombre- eso dependeria de como se llame la nave.
 */
function viste(nave, spec, ev) {
    nave.isNPC = true;
    nave.entityType = 'ship';
    nave.faccion = spec.faccion;
    nave.modelo = spec.modelo;
    nave.deBatalla = ev.id;
    nave.indiceBatalla = spec.indice;
    nave.x = spec.x; nave.y = spec.y; nave.z = spec.z;

    // El reparto de la integridad entre las tres capas. Se llena de abajo
    // arriba -primero casco, luego blindaje, luego escudo- porque una nave
    // a medio matar tiene el casco tocado y el escudo caido, no al reves.
    let queda = spec.integridad;
    nave.maxHull = Ajustes.valor('batalla_casco'); nave.maxArmor = Ajustes.valor('batalla_blindaje'); nave.maxShield = Ajustes.valor('batalla_escudo');
    nave.hull = Math.min(Ajustes.valor('batalla_casco'), queda); queda -= nave.hull;
    nave.armor = Math.min(Ajustes.valor('batalla_blindaje'), queda); queda -= nave.armor;
    nave.shield = Math.min(Ajustes.valor('batalla_escudo'), queda);

    nave.maxCapacitor = 100; nave.capacitor = 100;
    nave.maxSpeed = Ajustes.valor('batalla_velocidad');
    nave.weaponDamage = Ajustes.valor('batalla_dano');
    nave.weaponRange = Ajustes.valor('batalla_alcance');
    nave.weaponCapCost = 0;
    nave.weaponCooldown = 0;
    nave.detectRadius = Ajustes.valor('batalla_radar');
    nave.optimalRange = Ajustes.valor('batalla_distancia');
    // Corta a proposito: una batalla tiene que quedarse DONDE ESTA. Si sus
    // naves persiguen a un fugitivo por medio sistema, el combate deja de
    // estorbar la ruta que tenia que estorbar y el evento pierde su unica
    // consecuencia economica.
    nave.leashRadius = Ajustes.valor('batalla_correa');

    // Lo que initNpcData haria. Se pone aqui para que no lo haga: si lo
    // hiciera, pisaria las distancias de arriba.
    nave.aiState = 'PATROL';
    nave.patrolRadius = 200.0;
    nave.patrolTimer = 0.0;
    nave.spawnX = spec.x; nave.spawnY = spec.y; nave.spawnZ = spec.z;
    nave.waypointX = spec.x; nave.waypointY = spec.y; nave.waypointZ = spec.z;
    return nave;
}


/**
 * Pasa al libro lo que le queda a una nave. Devuelve true si acaba de
 * caer.
 *
 * Este es el sentido que importa: aqui es donde el disparo de un jugador
 * cuenta igual que el de un NPC. Si el piloto entra a favor de un bando,
 * la batalla se decide antes y se decide de su lado, y eso no necesita
 * ninguna linea que hable del jugador.
 */
function apunta(ev, nave) {
    if (!ev || !ev.vetas) return false;
    const i = nave.indiceBatalla;
    if (!(i >= 0) || i >= ev.vetas.length) return false;
    const antes = ev.vetas[i];
    ev.vetas[i] = Math.max(0, Math.min(integridadMax(), Math.round(integridad(nave))));
    return antes > 0 && ev.vetas[i] <= 0;
}


/**
 * Si a esa nave se le recarga el escudo sola.
 *
 * A las de una batalla NO, y es lo que hace que un combate pueda
 * terminar: tres puntos de escudo por segundo son mas de lo que hace un
 * canon de linea, asi que con recarga las dos flotas se disparan
 * indefinidamente y no cae nadie. Medido rompiendolo a proposito: la
 * batalla llegaba al tope de una hora simulada sin decidirse.
 *
 * Esta aqui y no dentro del bucle del servidor para que se pueda medir: un
 * banco que no aplica la misma regla que el juego no puede ver este fallo.
 */
function recargaEscudo(nave) {
    return !nave || !nave.deBatalla;
}


/**
 * Los restos de una nave caida: chatarra con la carga que llevaba dentro.
 *
 * Son un asteroide a efectos del juego, y eso no es un apaño: un resto es
 * exactamente eso, una cosa a la que se le apunta con el laser para
 * sacarle material. Cuando haya malla propia, se le cambia el \`modelo\` y
 * ya. Lo que si cambia es que no rebrota y que caduca.
 */
function restosDe(ev, nave, ahora) {
    return {
        id: nave.id + '_restos',
        name: '💥 Restos de ' + nave.name,
        oreType: ev.recurso,
        oreAmount: Ajustes.valor('batalla_restos'),
        maxOre: Ajustes.valor('batalla_restos'),
        x: nave.x, y: nave.y, z: nave.z,
        caduca: ahora + (Ajustes.valor('batalla_restos_min') * 60000),
        modelo: 'restos',
    };
}


module.exports = {
    get INTEGRIDAD() { return integridadMax(); },
    ESCUDO, BLINDAJE, CASCO,
    CARGA_RESTOS,
    DURACION_RESTOS_MS,
    SEPARACION,
    faccionDe,
    integridad,
    sitioDe,
    navesDe,
    idsNaves,
    viste,
    apunta,
    recargaEscudo,
    restosDe,
};
