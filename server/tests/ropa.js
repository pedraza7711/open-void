'use strict';

// La ropa del piloto (ropa.js), sin servidor:
//
//     node server/tests/ropa.js
//
// El catalogo (todas las prendas del personaje, sin la ropa basica), los
// precios (el conjunto sale con descuento, y solo se paga lo que falta), el
// traje de la primera vez, y el look: se pueden mezclar prendas de conjuntos
// distintos, una por hueco, y solo las que son tuyas.

const Ropa = require('../ropa.js');
const CAT = require('../catalogo_ropa.json');
const PERSONAJE = require('../../client/personaje/exportados/catalogo.json');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}

// --- Catalogo ---
const conConjunto = new Set(PERSONAJE.prendas.filter((p) => p.conjunto).map((p) => p.id));
comprueba('estan todas las prendas del personaje', Object.keys(CAT.piezas).length === conConjunto.size
    && [...conConjunto].every((id) => Ropa.pieza(id)), Object.keys(CAT.piezas).length + ' prendas');
comprueba('y los 73 conjuntos', Object.keys(CAT.conjuntos).length === 73);
comprueba('la ropa basica no se vende', !Ropa.pieza('Ropa_Interior') && !Ropa.pieza('Cejas'));
const malPrecio = Object.entries(CAT.piezas).filter(([, p]) => !(p.precio >= 10 && p.precio % 5 === 0));
comprueba('cada prenda con su precio', malPrecio.length === 0);
const c = CAT.conjuntos.Comando_Pesado || Object.values(CAT.conjuntos)[5];
const suma = c.piezas.reduce((s, id) => s + Ropa.pieza(id).precio, 0);
comprueba('el conjunto entero sale con descuento', c.precio < suma, c.precio + ' frente a ' + suma);
comprueba('el Piloto es gratis', CAT.conjuntos.Piloto.precio === 0);

// --- Traje de la primera vez ---
const nave = { credits: 5000 };
Ropa.daKit(nave);
comprueba('el piloto nuevo tiene el traje de Piloto', CAT.conjuntos.Piloto.piezas.every((id) => Ropa.tiene(nave, id)));
comprueba('  una sola vez', Ropa.daKit(nave) === false);

// --- Comprar ---
const casco = Object.keys(CAT.piezas).find((id) => CAT.piezas[id].slot === 'Cabeza' && !id.startsWith('Piloto'));
let r = Ropa.compra(nave, { id: casco });
comprueba('comprar una prenda cobra su precio', r.ok && nave.credits === 5000 - CAT.piezas[casco].precio, casco + ' por ' + r.coste);
comprueba('  y ya es tuya', Ropa.tiene(nave, casco));
comprueba('  no se compra dos veces', Ropa.compra(nave, { id: casco }).motivo === 'ya_lo_tienes');
const conj = CAT.piezas[casco].conjunto;
const antes = nave.credits;
r = Ropa.compra(nave, { conjunto: conj });
comprueba('del conjunto solo se paga lo que falta', r.ok && !r.ids.includes(casco)
    && r.coste < CAT.conjuntos[conj].precio && nave.credits === antes - r.coste, conj + ': ' + r.coste + ' de ' + CAT.conjuntos[conj].precio);
comprueba('sin creditos no se compra', Ropa.compra({ credits: 5 }, { conjunto: 'Comando_Pesado' }).motivo === 'sin_creditos'
    || !CAT.conjuntos.Comando_Pesado);

// --- El look: mezclar ---
const botas = Object.keys(CAT.piezas).find((id) => CAT.piezas[id].slot === 'Pies' && CAT.piezas[id].conjunto !== 'Piloto'
    && CAT.piezas[id].conjunto !== conj);
Ropa.compra(Object.assign(nave, { credits: 99999 }), { id: botas });
const mezcla = 'Masculino|' + [casco, 'Piloto_Mono', 'Piloto_Pantalon', botas].join(',');
comprueba('se mezclan prendas de tres conjuntos', Ropa.leeLook(mezcla, nave).ok, mezcla);
comprueba('  y vale para el otro cuerpo', Ropa.leeLook(mezcla.replace('Masculino', 'Femenino'), nave).ok);
comprueba('no dos prendas en el mismo hueco', Ropa.leeLook('Masculino|Piloto_Casco,' + casco, nave).motivo === 'hueco_repetido');
const ajena = Object.keys(CAT.piezas).find((id) => !Ropa.tiene(nave, id));
comprueba('no se puede llevar lo que no es tuyo', Ropa.leeLook('Masculino|' + ajena, nave).motivo === 'no_es_tuya', ajena);
comprueba('cuerpo o prenda inventados, fuera', !Ropa.leeLook('Robot|Piloto_Casco').ok && !Ropa.leeLook('Masculino|Nada_Casco').ok
    && !Ropa.leeLook('').ok);
comprueba('el atuendo de siempre sale del conjunto que mas pesa', Ropa.atuendoDeLook(mezcla) === 'Piloto'
    && Ropa.atuendoDeLook(mezcla.replace('Masculino', 'Femenino')) === 'Femenino_Piloto');
comprueba('el look de un conjunto entero', Ropa.leeLook(Ropa.lookDeConjunto('Piloto', 'Femenino'), nave).ok);
comprueba('limpia lo que viene del disco', JSON.stringify(Ropa.limpia(['Piloto_Casco', 'Piloto_Casco', 'Nada', 3]))
    === JSON.stringify(['Piloto_Casco']));

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
