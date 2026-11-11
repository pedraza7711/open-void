/**
 * CLASES DE NAVE
 *
 *     node server/tests/naves.js
 *
 * Desde el 26/9/2026 todos vuelan la Freelancer MAX (`scout`) y progresan
 * con los modulos. El crucero y el carguero estan retirados: no se venden
 * en ninguna parte, y quien tuviera uno pasa a la Freelancer al cargar su
 * partida, con el precio devuelto UNA vez. Lo de siempre sigue valiendo:
 * aplica() es idempotente y se guarda el ID de la clase, no sus numeros.
 */

const Naves = require('../naves.js');
const Modulos = require('../modulos.js');
const Economy = require('../economy.js');

let fallos = 0;

function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

function nave(extra) {
    const s = Object.assign({
        credits: 0,
        modulos: {},
        shipModel: 'scout',
        shield: 100, maxShield: 100,
        armor: 100, maxArmor: 100,
        hull: 100, maxHull: 100,
        cargoCapacity: 500,
        maxSpeed: 17.5,
        miningPulsoS: 4.0,
    }, extra || {});
    Modulos.aplica(s);
    return s;
}

console.log('--- El catalogo ---');
comprueba('la nave de todos es la Cendal Laborer, gratis', Naves.def('scout').nombre === 'Cendal Laborer'
    && Naves.def('scout').precio === 0);
comprueba('crucero y carguero, retirados', Naves.def('crucero').retirada && Naves.def('carguero').retirada);
let vende = [];
for (const rol of Economy.ROLE_ORDER) vende = vende.concat(Economy.roleDef(rol).naves || []);
comprueba('ninguna ciudad vende naves', vende.length === 0, JSON.stringify(vende));

console.log('');
console.log('--- Una retirada no se compra ni aunque se ofrezca ---');
{
    const n = nave({ credits: 999999 });
    const r = Naves.compra(n, 'crucero', Naves.IDS);
    comprueba('rechaza', !r.ok, r.razon);
    comprueba('no cobra nada', n.credits === 999999);
    comprueba('sigue en la Freelancer', n.shipModel === 'scout');
}

console.log('');
console.log('--- Partida vieja con crucero: pasa a la Freelancer ---');
{
    const n = nave({ credits: 1000, shipModel: 'crucero', modulos: { bodega: 2 } });
    Naves.aplica(n);
    comprueba('shipModel pasa a scout', n.shipModel === 'scout');
    comprueba('devuelve el precio del crucero', n.credits === 1000 + Naves.def('crucero').precio, n.credits);
    comprueba('deja la marca para reacomodar su bodega', n.naveRetirada && n.naveRetirada.id === 'crucero');
    comprueba('conserva sus modulos', n.modulos.bodega === 2 && n.cargoCapacity === 700, n.cargoCapacity);
    delete n.naveRetirada;
    Naves.aplica(n);
    Naves.aplica(n);
    comprueba('una sola vez: aplica() de nuevo no devuelve mas', n.credits === 1000 + Naves.def('crucero').precio
        && !n.naveRetirada, n.credits);
    const c = nave({ credits: 0, shipModel: 'carguero' });
    Naves.aplica(c);
    comprueba('lo mismo con el carguero', c.shipModel === 'scout' && c.credits === Naves.def('carguero').precio);
}

console.log('');
console.log('--- Idempotente: aplica() dos veces no acumula ---');
{
    const n = nave({ credits: 0, modulos: { bodega: 1, blindaje: 2 } });
    Naves.aplica(n);
    const cargo = n.cargoCapacity;
    const armor = n.maxArmor;
    Naves.aplica(n);
    Naves.aplica(n);
    comprueba('la bodega no crece al repetir aplica()', n.cargoCapacity === cargo, n.cargoCapacity);
    comprueba('el blindaje no crece al repetir aplica()', n.maxArmor === armor, n.maxArmor);
    comprueba('y los modulos suman sobre la base', cargo === 600 && armor === 200, `${cargo} / ${armor}`);
}

console.log('');
console.log('--- Una clase desconocida vuelve a la Freelancer ---');
{
    const n = nave({ shipModel: 'no_existe' });
    Naves.aplica(n);
    comprueba('scout', n.shipModel === 'scout' && !n.naveRetirada);
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : (fallos + ' COMPROBACIONES FALLIDAS'));
process.exit(fallos === 0 ? 0 : 1);
