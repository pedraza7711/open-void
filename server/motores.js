/**
 * MOTORES DE LA NAVE
 *
 * Encender y apagar. La regla es una sola y es la que importa: **apagar
 * solo estando posado**. Apagar en vuelo seria un boton para quedarse
 * tirado, no una decision, y la avionica de la cabina no debe ofrecer
 * nada que deje la partida rota.
 *
 * El cliente ya dibuja el boton apagado cuando no toca, pero eso es
 * cortesia, no seguridad: la autoridad sobre el estado de la nave es del
 * servidor, y aqui se vuelve a comprobar.
 *
 * Vive aparte de server.js por lo de siempre: server.js abre el puerto
 * nada mas cargarse y no se puede exigir desde un banco sin levantar un
 * servidor.
 */
const Ajustes = require('./ajustes');

/**
 * Atiende la peticion. Devuelve lo que ha pasado:
 *   'encendida' — se han encendido
 *   'apagada'   — se han apagado
 *   'nada'      — no se puede, o ya estaba asi
 */
function pideMotores(ship, quiere) {
    const ahora = ship.enginesOn !== false;
    if (quiere === ahora) return 'nada';
    if (quiere) {
        ship.enginesOn = true;
        ship.enginesOnAt = Date.now();
        // Hasta que el monitor del cliente diga 100 % (c_motores_listos).
        ship.motoresConfirmados = false;
        return 'encendida';
    }
    if (!ship.isLanded) return 'nada';
    ship.enginesOn = false;
    return 'apagada';
}

/** Si la nave esta apagada. */
function apagada(ship) {
    return ship.enginesOn === false;
}

// Lo que tardan en calentarse al encenderlos. Es el MOTOR_CALENTAMIENTO del cliente (ShipController.gd):
// alli la pantalla los da por listos a los 5 s de VER el encendido, que siempre es despues que aqui.
const CALENTAMIENTO_MS = 5000;

/**
 * Encendidos Y calientes: lo que hace falta para despegar. Una nave que lleva encendida desde antes
 * de existir esta cuenta (sin enginesOnAt) se da por caliente.
 */
function listos(ship, ahora = Date.now()) {
    if (apagada(ship)) return false;
    const pasado = ahora - (ship.enginesOnAt || 0);
    if (pasado < (Ajustes.valor('motores_calentamiento') * 1000)) return false;
    // El monitor de la cabina empieza a contar cuando VE el encendido, despues que aqui: se espera a
    // que diga 100 %. Si su aviso no llega (cliente viejo), vale igual pasado un margen.
    return ship.motoresConfirmados !== false || pasado >= (Ajustes.valor('motores_calentamiento') * 1000) + MARGEN_CONFIRMA_MS;
}

// Lo que se espera como mucho al aviso del cliente despues del calentamiento.
const MARGEN_CONFIRMA_MS = 4000;

/** El cliente avisa de que su monitor ha llegado al 100 %. */
function confirmaListos(ship) {
    if (!apagada(ship)) ship.motoresConfirmados = true;
}

/**
 * La nave sale del almacen del hangar FRIA: motores y faro apagados. La avionica y las luces
 * interiores son del cliente y las apaga el (ShipController, al ver la fase 'pedida_baja').
 */
function apagaTodo(ship) {
    ship.enginesOn = false;
    ship.enginesOnAt = 0;
    ship.faro = false;
}

module.exports = { pideMotores, apagada, listos, confirmaListos, apagaTodo, CALENTAMIENTO_MS };
