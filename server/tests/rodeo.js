/**
 * RODEAR UN PLANETA
 *
 *     node server/tests/rodeo.js
 *
 * Este calculo vivia solo dentro de npc_flota.js. Al generalizarlo para
 * que tambien lo usen `c_approach`/`c_warp_to` y la IA de combate
 * (server/server.js, server/npc_ai.js), hace falta un banco propio: es
 * geometria pura, sin mundo alrededor, y tiene que poder medirse sola.
 */

const Rodeo = require('../rodeo.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const CENTRO = { x: 0, y: 0, z: 0 };
const RADIO = 7000;

console.log('--- atajaPorDentro ---');
{
    comprueba('un camino que pasa por caras opuestas SI atraviesa',
        Rodeo.atajaPorDentro({ x: RADIO + 350, y: 0, z: 0 },
            { x: -(RADIO + 3000), y: 300, z: 0 }, CENTRO, RADIO + 400));
    comprueba('uno que pasa lejos del planeta no',
        !Rodeo.atajaPorDentro({ x: 0, y: 0, z: 50000 },
            { x: 1000, y: 0, z: 50000 }, CENTRO, RADIO + 400));
    comprueba('llegar A un punto dentro del radio no cuenta como atravesar '
        + '-se esta aterrizando, no cruzando-',
        !Rodeo.atajaPorDentro({ x: RADIO + 5000, y: 0, z: 0 },
            { x: RADIO + 350, y: 0, z: 0 }, CENTRO, RADIO + 400));
    comprueba('un tramo de longitud casi nula no revienta',
        !Rodeo.atajaPorDentro({ x: 10, y: 0, z: 0 }, { x: 10.001, y: 0, z: 0 },
            CENTRO, RADIO + 400));
}

console.log('');
console.log('--- rodeaUno ---');
{
    const planeta = { centro: CENTRO, radioSuelo: RADIO + 400, radioAlto: RADIO + 4500 };
    const libre = Rodeo.rodeaUno({ x: 0, y: 0, z: 50000 }, { x: 1000, y: 0, z: 50000 }, planeta);
    comprueba('si el camino esta libre, el destino no cambia',
        libre.x === 1000 && libre.y === 0 && libre.z === 50000);

    const a = { x: RADIO + 350, y: 0, z: 0 };
    const b = { x: -(RADIO + 3000), y: 300, z: 0 };
    const rodeo = Rodeo.rodeaUno(a, b, planeta);
    comprueba('si atraviesa, el punto de rodeo ya no apunta al centro',
        !(rodeo.x === b.x && rodeo.y === b.y && rodeo.z === b.z));
    const distCentro = Math.sqrt(rodeo.x ** 2 + rodeo.y ** 2 + rodeo.z ** 2);
    comprueba('y esta a la altura de vuelo, no pegado al suelo',
        Math.abs(distCentro - planeta.radioAlto) < 1.0, distCentro.toFixed(1));
    comprueba('el siguiente tramo -de a al rodeo- ya no atraviesa el planeta',
        !Rodeo.atajaPorDentro(a, rodeo, CENTRO, RADIO + 400));

    // Persiguiendo el punto de rodeo tick a tick se tiene que llegar de
    // verdad al otro lado sin nunca meterse por dentro del radio de
    // suelo: es la comprobacion de punta a punta de todo el modulo.
    let pos = { x: a.x, y: a.y, z: a.z };
    let masCerca = Infinity;
    let vueltas = 0;
    while (Math.hypot(pos.x - b.x, pos.y - b.y, pos.z - b.z) > 50 && vueltas < 8000) {
        const rumbo = Rodeo.evita(pos, b, [planeta]);
        const dx = rumbo.x - pos.x, dy = rumbo.y - pos.y, dz = rumbo.z - pos.z;
        const d = Math.hypot(dx, dy, dz) || 1;
        const paso = Math.min(d, 15);
        pos = { x: pos.x + (dx / d) * paso, y: pos.y + (dy / d) * paso, z: pos.z + (dz / d) * paso };
        masCerca = Math.min(masCerca, Math.hypot(pos.x, pos.y, pos.z));
        vueltas++;
    }
    comprueba('rodeando de verdad, tick a tick, se llega al otro lado',
        vueltas < 8000, vueltas + ' pasos');
    // No es un limite exacto: el momento en que se deja de rodear es
    // justo aquel en que la linea recta al destino ROZA la esfera de
    // radioSuelo por fuera -es la condicion de salida-, asi que el ultimo
    // tramo del rodeo puede pasar tangente a un pelo por dentro antes de
    // que el siguiente tick detecte que ya hay via libre. Lo que importa
    // es que no la ATRAVIESE de verdad, no que la roce con precision
    // infinita -de eso se encarga ademas, en el juego real, la cancelacion
    // de curvatura al entrar en atmosfera, como segunda red-.
    comprueba('sin haberse metido de verdad por dentro del planeta',
        masCerca >= planeta.radioSuelo * 0.97, 'lo mas cerca: ' + masCerca.toFixed(1)
        + ' (suelo ' + planeta.radioSuelo + ')');
}

console.log('');
console.log('--- El caso antipodal no tiembla ---');
{
    // Origen y destino justo en polos opuestos: el eje de giro no sale de
    // ninguna componente perpendicular -es cero-, asi que tiene que caer
    // en la perpendicular fija. Repetido, tiene que dar SIEMPRE el mismo
    // punto, o la nave se quedaria vibrando en el sitio.
    const planeta = { centro: CENTRO, radioSuelo: RADIO + 400, radioAlto: RADIO + 4500 };
    const a = { x: RADIO + 5000, y: 0, z: 0 };
    const b = { x: -(RADIO + 5000), y: 0, z: 0 };
    const r1 = Rodeo.rodeaUno(a, b, planeta);
    const r2 = Rodeo.rodeaUno(a, b, planeta);
    comprueba('el mismo par de puntos da siempre el mismo rodeo',
        r1.x === r2.x && r1.y === r2.y && r1.z === r2.z,
        JSON.stringify(r1) + ' vs ' + JSON.stringify(r2));
}

console.log('');
console.log('--- evita, con varios planetas ---');
{
    const lejano = { centro: { x: 0, y: 0, z: 500000 }, radioSuelo: 7400, radioAlto: 11500 };
    const cercano = { centro: CENTRO, radioSuelo: RADIO + 400, radioAlto: RADIO + 4500 };
    const a = { x: RADIO + 350, y: 0, z: 0 };
    const b = { x: -(RADIO + 3000), y: 300, z: 0 };
    const conDosListas = Rodeo.evita(a, b, [lejano, cercano]);
    comprueba('salta al planeta que de verdad estorba, no al primero de la lista porque si',
        !(conDosListas.x === b.x && conDosListas.y === b.y && conDosListas.z === b.z));
    comprueba('sin ningun planeta en la lista, va directo',
        JSON.stringify(Rodeo.evita(a, b, [])) === JSON.stringify(b));
    comprueba('con lista vacia o sin lista tambien', Rodeo.evita(a, b) === b);
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
