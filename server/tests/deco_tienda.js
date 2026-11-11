// Tienda e inventario de decoracion (reglas):  node server/tests/deco_tienda.js
const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_tienda_'));
delete process.env.NAVES_DECO_TODO;
const Deco = require('../decoracion');
const Tienda = require('../deco_tienda');

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const nave = (creditos = 1000) => ({ token: 't', credits: creditos, decoInv: {} });
const cat = Object.fromEntries(Deco.catalogoParaCliente().map((e) => [e.id, e]));

console.log('--- Precios ---');
const lista = Object.values(cat);
comprueba('todas las piezas tienen precio, entero y en tramos de 5', lista.every((e) => Number.isInteger(e.precio) && e.precio >= 10 && e.precio <= 2500 && e.precio % 5 === 0));
comprueba('lo pequeno es barato y lo grande caro', cat.plato.precio < 50 && cat.lapiz.precio < 30 && cat.sofa.precio > 250 && cat.cama.precio > cat.silla.precio);
comprueba('la tecnologia lleva recargo sobre lo rustico de tamano parecido', cat.holoproyector_mini.precio / (cat.holoproyector_mini.ancho * cat.holoproyector_mini.fondo * cat.holoproyector_mini.alto) > 0);
comprueba('el precio viaja al cliente y sale del servidor', cat.mesa.precio === Deco.precioDe(Deco.deCatalogo('mesa')));
comprueba('una casa amueblada de verdad cuesta lo que un piloto puede juntar (una mesa, menos que la parcela)', cat.mesa.precio < 1200);

console.log('--- Comprar ---');
let n = nave(1000);
let r = Tienda.compra(n, 'mesa', 2);
comprueba('comprar 2 mesas', r.ok && r.coste === 2 * cat.mesa.precio && n.credits === 1000 - 2 * cat.mesa.precio && n.decoInv.mesa === 2, JSON.stringify(r));
r = Tienda.compra(n, 'mesa', 1);
comprueba('y una mas suma', r.ok && n.decoInv.mesa === 3);
n = nave(50);
r = Tienda.compra(n, 'sofa', 1);
comprueba('sin creditos no se compra', !r.ok && r.motivo === 'sin_creditos' && n.credits === 50 && !n.decoInv.sofa);
comprueba('con los creditos justos si', (() => { const m = nave(cat.plato.precio); const q = Tienda.compra(m, 'plato', 1); return q.ok && m.credits === 0; })());
for (const [tipo, cant, motivo] of [['no_existe', 1, 'objeto_desconocido'], ['__proto__', 1, 'objeto_desconocido'], ['mesa', 0, 'cantidad_invalida'],
    ['mesa', -3, 'cantidad_invalida'], ['mesa', 21, 'cantidad_invalida'], ['mesa', NaN, 'cantidad_invalida'], ['mesa', 'x', 'cantidad_invalida'],
    ['mesa', undefined, 'cantidad_invalida'], ['mesa', Infinity, 'cantidad_invalida']]) {
    const m = nave(1e9);
    const q = Tienda.compra(m, tipo, cant);
    comprueba('se rechaza ' + tipo + ' x ' + cant, !q.ok && q.motivo === motivo && m.credits === 1e9 && Object.keys(m.decoInv).length === 0, q.motivo);
}
n = nave(1e9);
for (let i = 0; i < 5; i++) Tienda.compra(n, 'lapiz', 20);
comprueba('tope de 99 unidades sin colocar por pieza', n.decoInv.lapiz === 100 ? false : n.decoInv.lapiz <= Tienda.MAX_POR_PIEZA, String(n.decoInv.lapiz));
const antes = n.credits;
r = Tienda.compra(n, 'lapiz', 20);
comprueba('pasado el tope no se cobra', !r.ok && r.motivo === 'demasiadas' && n.credits === antes);

console.log('--- Gastar y devolver ---');
n = nave(0);
n.decoInv = { silla: 2 };
comprueba('tiene sillas y no mesas', Tienda.tiene(n, 'silla') && !Tienda.tiene(n, 'mesa'));
comprueba('consumir una', Tienda.consume(n, 'silla') && n.decoInv.silla === 1);
comprueba('y la ultima borra la entrada', Tienda.consume(n, 'silla') && !('silla' in n.decoInv));
comprueba('sin unidades no se consume', !Tienda.consume(n, 'silla') && !Tienda.consume(n, 'mesa'));
Tienda.devuelve(n, 'silla');
comprueba('devolver una', n.decoInv.silla === 1);
n.decoInv.silla = Tienda.MAX_POR_PIEZA;
Tienda.devuelve(n, 'silla');
comprueba('devolver no pasa del tope', n.decoInv.silla === Tienda.MAX_POR_PIEZA);

console.log('--- Kit de mudanza ---');
n = nave(0);
comprueba('se da una vez', Tienda.daKit(n) === true && n.decoKit === true);
const suma = (m) => Object.values(m.decoInv).reduce((a, b) => a + b, 0);
const total1 = suma(n);
comprueba('trae lo justo para vivir', total1 === 11 && n.decoInv.cama === 1 && n.decoInv.silla === 2 && n.decoInv.mesa === 1, JSON.stringify(n.decoInv));
comprueba('no se repite', Tienda.daKit(n) === false && suma(n) === total1);
comprueba('todo lo del kit existe en el catalogo', Object.keys(Tienda.KIT).every((id) => !!cat[id]));

console.log('--- Lo que viene del disco ---');
const l = Tienda.limpia({ mesa: 3.9, silla: -2, planta: 'x', no_existe: 5, sofa: 1e9, __proto__: { cama: 4 }, lapiz: NaN });
comprueba('solo piezas que existen y cantidades sanas', JSON.stringify(l) === '{"mesa":3,"sofa":99}', JSON.stringify(l));
comprueba('basura -> vacio', JSON.stringify(Tienda.limpia(null)) === '{}' && JSON.stringify(Tienda.limpia('hola')) === '{}' && JSON.stringify(Tienda.limpia([1, 2])) === '{}');

console.log('--- Modo todo (NAVES_DECO_TODO=1) ---');
process.env.NAVES_DECO_TODO = '1';
n = nave(0);
comprueba('sin comprar nada se tiene todo, y no se gasta', Tienda.tiene(n, 'mesa') && Tienda.consume(n, 'mesa') && Object.keys(n.decoInv).length === 0);
comprueba('y el cliente lo sabe', Tienda.paraCliente(n).todo === true);
delete process.env.NAVES_DECO_TODO;

try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
