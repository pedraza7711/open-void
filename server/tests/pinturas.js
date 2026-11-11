/**
 * LAS LIBREAS DE LA NAVE (pinturas.js), SOLAS
 *
 *     node server/tests/pinturas.js
 */
const P = require('../pinturas');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const ids = Object.keys(P.LIBREAS);
const id = ids[0];
const ship = { credits: 100, shipModel: 'scout' };
comprueba('sin dinero no se compra', P.compra(ship, id).motivo === 'sin_creditos');
ship.credits = 100000;
const r = P.compra(ship, id);
comprueba('se compra al precio del catalogo', r.ok && r.coste === P.LIBREAS[id].precio && ship.credits === 100000 - r.coste);
comprueba('  y no dos veces', P.compra(ship, id).motivo === 'ya_la_tienes');
comprueba('id raros: __proto__, constructor, 10 KB, numero',
    ['__proto__', 'constructor', 'x'.repeat(10000), 7, null].every((x) => !P.compra(ship, x).ok && !P.pon(ship, x).ok));
comprueba('no se pone lo que no es suyo', P.pon(ship, ids[1]).motivo === 'no_es_tuya');
comprueba('se pone la suya', P.pon(ship, id).ok && ship.pintura === id);
comprueba('  y la de serie siempre', P.pon(ship, '').ok && ship.pintura === '');
comprueba('otra clase de nave no se pinta', P.pon({ shipModel: 'crucero', pinturasInv: [id] }, id).motivo === 'nave_sin_libreas');

const viejo = { pinturasInv: [id, id, 'borrada', 3], pintura: 'borrada' };
P.alEntrar(viejo);
comprueba('al entrar se limpia lo que ya no existe', viejo.pinturasInv.length === 1 && viejo.pintura === '', JSON.stringify(viejo));
const ajena = { pinturasInv: [], pintura: id };
P.alEntrar(ajena);
comprueba('  y la puesta que no es suya vuelve a la de serie', ajena.pintura === '');
const cruc = { shipModel: 'crucero', pinturasInv: [id], pintura: id };
P.alEntrar(cruc);
comprueba('  pero cambiar de clase no se la quita', cruc.pintura === id);

const cat = P.catalogoParaCliente();
comprueba('el catalogo lleva los cuatro canales de cada librea',
    Object.values(cat).every((l) => ['primario', 'secundario', 'terciario', 'oscuro'].every((c) => Array.isArray(l.canales[c]) && l.canales[c].length === 6)));
comprueba('colores en lineal entre 0 y 1', Object.values(cat).every((l) => Object.values(l.canales).every((v) => v.every((x) => x >= 0 && x <= 1))));
comprueba('ids cortos', ids.every((k) => k.length <= P.MAX_ID));

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
