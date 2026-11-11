/**
 * SALIR DEL HANGAR EN EL ASCENSOR
 *
 *     node server/tests/despegue_hangar.js
 *
 * De una ciudad no se despega soltando la nave, porque la nave esta en
 * el fondo de la bahia, 34 unidades por debajo de la pista: quitarle el
 * `isLanded` la hacia aparecer arriba de golpe. Se retiene mientras el
 * ascensor la sube, y se suelta ya arriba.
 *
 * Lo que se mide aqui es la maquina de estados. Que la nave siga POSADA
 * durante toda la retencion es lo que importa: es de donde saca el
 * cliente que tiene que dibujarla pegada a la plataforma. Si se soltase
 * antes, la nave daria el salto que se queria quitar, y no habria ningun
 * error en ningun sitio.
 */

const Lift = require('../hangar_lift.js');

let fallos = 0;

function comprueba(nombre, cond, detalle = '') {
    if (cond) {
        console.log('  OK   ' + nombre + '   ' + detalle);
    } else {
        fallos++;
        console.log('  MAL  ' + nombre + '   ' + detalle);
    }
}

function posadaEnCiudad() {
    return {
        name: 'PRUEBA',
        isLanded: true,
        landedOnId: 'planet_1',
        landedCity: 'Avanzada Alfa',
        landedCityId: 'ciudad_1',
        landedCityRole: 'mineria',
        takeoffLift: 0,
        climbMode: false,
        speed: 0, vx: 0, vy: 0, vz: 0,
    };
}

const DT = 0.1;

console.log('--- Despegar de una ciudad sube en el ascensor ---');
{
    const ship = posadaEnCiudad();
    comprueba('lo toma como ascensor',
        Lift.pideDespegue(ship, true) === 'ascensor');
    comprueba('y arranca la retencion',
        ship.takeoffLift > 5.0, ship.takeoffLift.toFixed(2) + ' s');
    comprueba('pero la nave SIGUE posada', ship.isLanded === true);

    // Durante toda la subida tiene que seguir posada y quieta: es de
    // donde saca el cliente que la dibuja pegada a la plataforma.
    let ticks = 0;
    let siemprePosada = true;
    while (ship.takeoffLift > 0 && ticks < 200) {
        ship.speed = 99;   // por si algo la moviera
        const suelta = Lift.avanzaAscensor(ship, DT);
        ticks++;
        if (!suelta && !ship.isLanded) siemprePosada = false;
        if (!suelta && ship.speed !== 0) siemprePosada = false;
        if (suelta) break;
    }
    comprueba('posada y quieta durante toda la subida', siemprePosada);
    const segundos = ticks * DT;
    comprueba('la retencion dura lo que el ascensor',
        segundos >= 5.0 && segundos <= 6.0, segundos.toFixed(1) + ' s');
    comprueba('al acabar se suelta', ship.isLanded === false);
    comprueba('y sube sola', ship.climbMode === true);
    comprueba('y ya no esta en la ciudad', ship.landedCityId === '');
}

console.log('');
console.log('--- Pulsar otra vez no adelanta nada ---');
{
    const ship = posadaEnCiudad();
    Lift.pideDespegue(ship, true);
    const quedaba = ship.takeoffLift;
    Lift.avanzaAscensor(ship, 1.0);
    comprueba('el segundo aviso no hace nada',
        Lift.pideDespegue(ship, true) === 'nada');
    comprueba('y no reinicia la cuenta', ship.takeoffLift < quedaba,
        ship.takeoffLift.toFixed(2) + ' s');
}

console.log('');
console.log('--- Fuera de una ciudad, despegue de siempre ---');
{
    const ship = posadaEnCiudad();
    ship.landedCity = '';
    ship.landedCityId = '';
    comprueba('es un ascenso normal',
        Lift.pideDespegue(ship, true) === 'ascenso');
    comprueba('y se suelta en el acto', ship.isLanded === false);
    comprueba('sin retencion', (ship.takeoffLift || 0) === 0);
}

console.log('');
console.log('--- Del hangar no se sale a gas ---');
{
    // Es la mitad que pidio el piloto: dentro del hangar la barra
    // espaciadora colaba la nave por el techo y aparecia en la pista.
    const ship = posadaEnCiudad();
    comprueba('en una ciudad, el gas no despega',
        Lift.despegaConGas(ship) === false);
    ship.landedCityId = '';
    comprueba('en campo abierto si', Lift.despegaConGas(ship) === true);
    ship.isLanded = false;
    comprueba('y volando no hay nada que despegar',
        Lift.despegaConGas(ship) === false);
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
