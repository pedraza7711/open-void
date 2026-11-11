/**
 * APAGAR LA NAVE
 *
 *     node server/tests/motores.js
 *
 * Una sola regla y es la que importa: se apaga POSADO. Apagar en vuelo
 * seria un boton para quedarse tirado, y ahora hay un boton de verdad en
 * la cabina, asi que la regla tiene que estar en el servidor y no solo
 * en como se dibuja ese boton.
 */

const Motores = require('../motores.js');

let fallos = 0;

function comprueba(nombre, cond, detalle = '') {
    if (cond) {
        console.log('  OK   ' + nombre + '   ' + detalle);
    } else {
        fallos++;
        console.log('  MAL  ' + nombre + '   ' + detalle);
    }
}

console.log('--- Posada ---');
{
    const ship = { isLanded: true, enginesOn: true };
    comprueba('se puede apagar', Motores.pideMotores(ship, false) === 'apagada');
    comprueba('y queda apagada', Motores.apagada(ship) === true);
    comprueba('apagarla otra vez no hace nada',
        Motores.pideMotores(ship, false) === 'nada');
    comprueba('se puede encender', Motores.pideMotores(ship, true) === 'encendida');
    comprueba('y queda encendida', Motores.apagada(ship) === false);
}

console.log('');
console.log('--- Volando ---');
{
    const ship = { isLanded: false, enginesOn: true };
    comprueba('NO se puede apagar en vuelo',
        Motores.pideMotores(ship, false) === 'nada');
    comprueba('y sigue encendida', Motores.apagada(ship) === false);
}

console.log('');
console.log('--- Encender siempre se puede ---');
{
    // Apagada y volando no deberia pasar -solo se apaga posada- pero si
    // pasara, quedarse sin poder encender seria una nave perdida para
    // siempre. Encender no tiene condicion.
    const ship = { isLanded: false, enginesOn: false };
    comprueba('apagada en vuelo, se puede encender',
        Motores.pideMotores(ship, true) === 'encendida');
}

console.log('');
console.log('--- Una nave sin el campo cuenta como encendida ---');
{
    // Las naves guardadas de antes de esto no traen `enginesOn`, y una
    // partida vieja no puede aparecer con la nave muerta.
    const ship = { isLanded: true };
    comprueba('sin campo, encendida', Motores.apagada(ship) === false);
    comprueba('y encenderla no hace nada', Motores.pideMotores(ship, true) === 'nada');
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
