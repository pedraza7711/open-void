/**
 * SALIR DEL HANGAR EN EL ASCENSOR
 *
 * Despegar de una ciudad no es soltar la nave: es subirla. La nave esta
 * en el fondo de la bahia, 34 unidades por debajo de la pista, y
 * quitarle el `isLanded` la hacia aparecer arriba de golpe.
 *
 * La solucion es una retencion: al pedir el despegue la nave SIGUE
 * posada -y quieta, y el servidor la mantiene clavada como a cualquier
 * nave posada- mientras el cliente sube la plataforma con ella encima.
 * Al acabar la retencion se suelta, ya a la altura de la pista, asi que
 * no hay salto que disimular.
 *
 * Vive aparte de server.js por lo de siempre: server.js abre el puerto
 * nada mas cargarse y no se puede exigir desde un banco sin levantar un
 * servidor. Esto es una maquina de estados de tres lineas y es
 * exactamente lo que hay que poder medir.
 */
const Ajustes = require('./ajustes');

// Cuanto dura la retencion.
//
// El recorrido del ascensor son 5 s en el cliente
// (HangarCiudad.RECORRIDO_S). Aqui va un poco mas para que la nave se
// suelte con la plataforma YA arriba: al reves se soltaria a medio
// camino y daria el salto que se quiere quitar. Es la unica constante
// duplicada entre los dos lados, y por eso lleva margen en vez de ir
// justa.
const HANGAR_LIFT_SECONDS = 5.4;

/**
 * Que hacer cuando el piloto pide despegar.
 *
 * Devuelve que ha pasado, para que quien llame ponga el resto del estado
 * y escriba en el registro:
 *   'ascensor' — retenida, subiendo en la plataforma del hangar
 *   'ascenso'  — despegue normal, fuera de una ciudad
 *   'nada'     — no se puede, o ya estaba subiendo
 */
function pideDespegue(ship, hayPlanetaDebajo) {
    if ((ship.takeoffLift || 0) > 0) return 'nada';
    if (ship.isLanded && ship.landedCityId) {
        ship.takeoffLift = Ajustes.valor('hangar_ascensor_s');
        return 'ascensor';
    }
    if (hayPlanetaDebajo) {
        ship.isLanded = false;
        ship.landedOnId = null;
        return 'ascenso';
    }
    return 'nada';
}

/**
 * Corre la retencion un tick. Devuelve true en el tick en que la nave
 * queda suelta, para que quien llame lo anote.
 */
function avanzaAscensor(ship, dt) {
    if (!((ship.takeoffLift || 0) > 0)) return false;
    ship.takeoffLift -= dt;
    // Quieta mientras sube: la lleva la plataforma.
    ship.speed = 0;
    ship.vx = 0; ship.vy = 0; ship.vz = 0;
    if (ship.takeoffLift > 0) return false;

    ship.takeoffLift = 0;
    ship.isLanded = false;
    ship.landedOnId = null;
    ship.landedCity = "";
    ship.landedCityId = "";
    ship.landedCityRole = "";
    ship.climbMode = true;
    return true;
}

/**
 * Si la nave puede despegar dando gas. En campo abierto si; en una
 * ciudad no, porque de un hangar cerrado se sale en el ascensor y con el
 * gas se colaba por el techo.
 */
function despegaConGas(ship) {
    return !!ship.isLanded && !ship.landedCityId;
}

module.exports = {
    HANGAR_LIFT_SECONDS,
    pideDespegue,
    avanzaAscensor,
    despegaConGas,
};
