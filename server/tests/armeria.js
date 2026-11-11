'use strict';

// La armeria de ciudad (armeria.js), sin servidor:
//
//     node server/tests/armeria.js
//
// Que cobra y mete en la mochila, que no cobra lo que no cabe ni lo que no
// se puede pagar, y que comprar y revender no da dinero.

const Armeria = require('../armeria.js');
const Inventario = require('../inventario.js');
const Objetos = require('../objetos.js');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}

const ship = { credits: 10000 };
const inv = Inventario.nuevo();

let r = Armeria.compra(ship, inv, 'blaster', 1);
comprueba('compra un blaster', r.ok && Inventario.cuenta(inv, 'blaster') === 1);
comprueba('y lo cobra', ship.credits === 10000 - Armeria.OFERTAS.blaster.precio, String(ship.credits));

r = Armeria.compra(ship, inv, 'cargador_30', 2);
comprueba('dos cargadores de 30 son 60 celulas', r.ok && Inventario.cuenta(inv, 'celula_energia') === 60);

const antes = ship.credits;
r = Armeria.compra(ship, inv, 'no_existe', 1);
comprueba('lo que no se vende no se compra', !r.ok && ship.credits === antes);
r = Armeria.compra(ship, inv, 'blaster', 0);
comprueba('cantidad 0 no vale', !r.ok);
r = Armeria.compra(ship, inv, 'blaster', Armeria.MAX_COMPRA + 1);
comprueba('mas del maximo no vale', !r.ok);
r = Armeria.compra(ship, inv, '__proto__', 1);
comprueba('ids raros no rompen nada', !r.ok);

const pobre = { credits: 50 };
r = Armeria.compra(pobre, Inventario.nuevo(), 'pistola_ligera', 1);
comprueba('sin creditos no hay compra', !r.ok && pobre.credits === 50);

const llena = Inventario.nuevo();
Inventario.mete(llena, 'pistola_ligera', Inventario.HUECOS);
const rico = { credits: 99999 };
r = Armeria.compra(rico, llena, 'rifle_pulsos', 1);
comprueba('con la mochila llena no se cobra', !r.ok && rico.credits === 99999, r.motivo);

for (const [id, o] of Object.entries(Armeria.OFERTAS)) {
    comprueba('existe el objeto de ' + id, Objetos.existe(o.objeto));
    comprueba('revender ' + id + ' da menos de lo que costo', Objetos.CATALOGO[o.objeto].valor * o.n < o.precio);
}
comprueba('la lista lleva la ficha de las armas', Armeria.lista().find((o) => o.id === 'rifle_pulsos').arma.cargador > 0);

console.log(fallos ? '\n' + fallos + ' FALLOS' : '\nTodo bien.');
process.exit(fallos ? 1 : 0);
