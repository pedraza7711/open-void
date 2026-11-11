/**
 * LA NAVE SE POSA RECTA
 *
 *     node server/tests/actitud_posado.js
 *
 * La actitud vive en DOS sitios y ese es todo el problema: el vector
 * `up` (mas `heading`), que es lo que usa el vuelo manual, y los angulos
 * rotX/rotY/rotZ, que son lo que usa el piloto automatico. El aterrizaje
 * automatico solo enderezaba los angulos, asi que la nave bajaba recta
 * y, al posarse -cuando landingMode se apaga y vuelve a mando manual-,
 * daba un tiron y se quedaba con la inclinacion que traia de antes.
 *
 * Aqui se comprueban las dos representaciones a la vez, y sobre todo que
 * COINCIDEN: se reconstruye la base como la reconstruye el cliente desde
 * los angulos y se compara con la que sale del vector. Si divergen, la
 * nave da un salto en el instante del relevo, que es lo que pasaba.
 *
 * Y se prueba en varios puntos de la esfera. En el polo norte casi todo
 * funciona por casualidad -alli "horizontal en el mundo" y "horizontal
 * en el suelo" son lo mismo-, asi que un banco que solo probase ahi
 * daria verde con el codigo roto.
 */

const Attitude = require('../ship_attitude.js');

let fallos = 0;

function comprueba(nombre, cond, detalle = '') {
    if (cond) {
        console.log('  OK   ' + nombre + '   ' + detalle);
    } else {
        fallos++;
        console.log('  MAL  ' + nombre + '   ' + detalle);
    }
}

function norm(v) {
    const l = Math.hypot(v.x, v.y, v.z) || 1;
    return { x: v.x / l, y: v.y / l, z: v.z / l };
}
const dot = (a, b) => a.x * b.x + a.y * b.y + a.z * b.z;
const grados = (a, b) => (Math.acos(Math.max(-1, Math.min(1, dot(a, b)))) * 180) / Math.PI;

// El morro tal y como lo reconstruye ShipController._aplica_actitud
// desde rotX / rotY. Es la unica forma de saber si los angulos dicen lo
// mismo que el vector.
function morroDesdeAngulos(ship) {
    const cabeceo = (ship.rotX * Math.PI) / 180;
    const guinada = (ship.rotY * Math.PI) / 180;
    const cp = Math.cos(cabeceo);
    return norm({
        x: Math.sin(guinada) * cp,
        y: Math.sin(cabeceo),
        z: Math.cos(guinada) * cp,
    });
}

// Verticales de prueba: polo, ecuador y un punto cualquiera.
const PUNTOS = [
    ['polo', norm({ x: 0, y: 1, z: 0 })],
    ['ecuador', norm({ x: 1, y: 0.02, z: 0 })],
    ['cualquiera', norm({ x: 0.42, y: 0.68, z: -0.60 })],
    ['antipodas', norm({ x: -0.35, y: -0.62, z: 0.70 })],
];

// Naves torcidas de salida: alabeo, cabeceo, y las dos cosas.
const TORCIDAS = [
    ['alabeo 20', 20.0, 0.0],
    ['cabeceo 15', 0.0, 15.0],
    ['las dos, 25 y 18', 25.0, 18.0],
];

function giraSobre(v, eje, grad) {
    const a = (grad * Math.PI) / 180;
    const c = Math.cos(a), s = Math.sin(a);
    const k = norm(eje);
    const cr = {
        x: k.y * v.z - k.z * v.y,
        y: k.z * v.x - k.x * v.z,
        z: k.x * v.y - k.y * v.x,
    };
    const d = dot(k, v) * (1 - c);
    return {
        x: v.x * c + cr.x * s + k.x * d,
        y: v.y * c + cr.y * s + k.y * d,
        z: v.z * c + cr.z * s + k.z * d,
    };
}

for (const [nombrePunto, arriba] of PUNTOS) {
    console.log('');
    console.log('--- ' + nombrePunto + ' ---');

    // Base local del sitio: un rumbo horizontal de referencia.
    const semilla = Math.abs(arriba.y) < 0.9 ? { x: 0, y: 1, z: 0 } : { x: 1, y: 0, z: 0 };
    const der = norm({
        x: semilla.y * arriba.z - semilla.z * arriba.y,
        y: semilla.z * arriba.x - semilla.x * arriba.z,
        z: semilla.x * arriba.y - semilla.y * arriba.x,
    });
    const rumbo = norm({
        x: arriba.y * der.z - arriba.z * der.y,
        y: arriba.z * der.x - arriba.x * der.z,
        z: arriba.x * der.y - arriba.y * der.x,
    });

    for (const [nombre, alabeo, cabeceo] of TORCIDAS) {
        // Se tuerce la nave a partir de la actitud nivelada.
        let up = giraSobre(arriba, rumbo, alabeo);
        let fwd = giraSobre(rumbo, der, cabeceo);
        up = giraSobre(up, der, cabeceo);

        const ship = {
            upX: up.x, upY: up.y, upZ: up.z,
            headingX: fwd.x, headingY: fwd.y, headingZ: fwd.z,
            rotX: 0, rotY: 0, rotZ: 0,
        };
        const torcida = grados(norm(up), arriba);
        Attitude.levelToVertical(ship, arriba.x, arriba.y, arriba.z, 1.0);

        const upFinal = norm({ x: ship.upX, y: ship.upY, z: ship.upZ });
        const fwdFinal = norm({ x: ship.headingX, y: ship.headingY, z: ship.headingZ });

        comprueba(nombre + ': queda recta', grados(upFinal, arriba) < 0.01,
            'venia con ' + torcida.toFixed(1) + ' grados, queda con '
                + grados(upFinal, arriba).toFixed(3));
        comprueba(nombre + ': el morro queda a ras de suelo',
            Math.abs(dot(fwdFinal, arriba)) < 1e-6,
            'componente vertical ' + dot(fwdFinal, arriba).toExponential(1));
        comprueba(nombre + ': y no ha girado sobre si misma',
            grados(fwdFinal, rumbo) < 0.01,
            'el rumbo se ha movido ' + grados(fwdFinal, rumbo).toFixed(3) + ' grados');
        comprueba(nombre + ': sin alabeo publicado', Math.abs(ship.rotZ) < 0.01,
            'rotZ = ' + ship.rotZ.toFixed(4));

        // LO QUE IMPORTA: que los angulos digan lo mismo que el vector.
        const morro = morroDesdeAngulos(ship);
        comprueba(nombre + ': los angulos coinciden con el vector',
            grados(morro, fwdFinal) < 0.01,
            'difieren ' + grados(morro, fwdFinal).toFixed(4) + ' grados');
    }

    // Y que acercarse poco a poco converge, que es como se usa durante
    // el descenso: sin esto el nivelado seria un salto en el ultimo tick.
    let up = giraSobre(arriba, rumbo, 30.0);
    const ship = {
        upX: up.x, upY: up.y, upZ: up.z,
        headingX: rumbo.x, headingY: rumbo.y, headingZ: rumbo.z,
        rotX: 0, rotY: 0, rotZ: 0,
    };
    let antes = grados(norm({ x: ship.upX, y: ship.upY, z: ship.upZ }), arriba);
    let monotono = true;
    for (let i = 0; i < 60; i++) {
        Attitude.levelToVertical(ship, arriba.x, arriba.y, arriba.z, 0.3);
        const ahora = grados(norm({ x: ship.upX, y: ship.upY, z: ship.upZ }), arriba);
        // Solo mientras el angulo signifique algo. Ya convergido, `acos`
        // de un producto que vale 1 menos una milbillonesima devuelve
        // ruido del orden de 1e-6 grados, y exigir monotonia ahi hacia
        // fallar el banco con el codigo perfectamente bien.
        if (antes > 0.01 && ahora > antes + 1e-6) monotono = false;
        antes = ahora;
    }
    comprueba('acercandose poco a poco, converge', antes < 0.05 && monotono,
        'queda a ' + antes.toFixed(4) + ' grados' + (monotono ? '' : ' Y SE ALEJA EN ALGUN PASO'));
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
