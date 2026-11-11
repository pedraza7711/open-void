'use strict';

// La mochila del piloto (inventario.js), sin servidor:
//
//     node server/tests/inventario.js
//
// Apilado, desborde, mover y juntar pilas, vender, y que lo que venga de
// disco se ponga en forma. Y que `inventario` esta en la lista de lo que
// se guarda, que es la unica forma de que sobreviva a un reinicio.

const Inventario = require('../inventario.js');
const Objetos = require('../objetos.js');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}

const inv = Inventario.nuevo();
comprueba('empieza con ' + Inventario.HUECOS + ' huecos vacios', inv.huecos.length === Inventario.HUECOS
    && inv.huecos.every((h) => h === null));

comprueba('mete todo lo que cabe', Inventario.mete(inv, 'chatarra_placa', 5) === 0);
Inventario.mete(inv, 'chatarra_placa', 30);
const apila = Objetos.CATALOGO.chatarra_placa.apila;
comprueba('llena la pila y abre otra', inv.huecos[0].n === apila && inv.huecos[1].n === 35 - apila,
    JSON.stringify(inv.huecos.slice(0, 2)));
comprueba('un objeto desconocido no entra', Inventario.mete(inv, 'no_existe', 3) === 3);

// Llenarla hasta arriba: lo que sobra se devuelve.
const llena = Inventario.nuevo();
const sobra = Inventario.mete(llena, 'pistola_ligera', Inventario.HUECOS + 3);
comprueba('lo que no cabe se devuelve', sobra === 3, 'sobra ' + sobra);
comprueba('y cabe() lo sabe', Inventario.cabe(llena, 'botiquin') === 0);

// Sacar y mover.
const sac = Inventario.saca(inv, 1, 4);
comprueba('saca parte de una pila', sac.n === 4 && inv.huecos[1].n === 35 - apila - 4);
Inventario.mete(inv, 'botiquin', 2);
const ib = inv.huecos.findIndex((h) => h && h.id === 'botiquin');
Inventario.mueve(inv, ib, 10);
comprueba('mueve a un hueco vacio', inv.huecos[10] && inv.huecos[10].id === 'botiquin' && !inv.huecos[ib]);
Inventario.mueve(inv, 1, 0);
comprueba('mover sobre la misma cosa junta las pilas', inv.huecos[0].n === apila);

// Vender.
comprueba('el valor de venta sale del catalogo', Inventario.vendeValor(inv, 10, 2)
    === Objetos.CATALOGO.botiquin.valor * 2);

// Lo que viene de disco.
const raro = Inventario.normaliza({
    huecos: [{ id: 'chatarra_placa', n: 999 }, { id: 'no_existe', n: 1 }, { id: 'botiquin', n: -2 }],
    equipado: { arma: 'chatarra_placa' },
});
comprueba('normaliza: pila acotada a su maximo', raro.huecos[0].n === apila);
comprueba('normaliza: objetos inexistentes o negativos fuera', !raro.huecos[1] && !raro.huecos[2]);
comprueba('normaliza: solo un arma se puede equipar', raro.equipado.arma === null);
comprueba('normaliza: siempre ' + Inventario.HUECOS + ' huecos', raro.huecos.length === Inventario.HUECOS);

// Se guarda.
// Caer a pie: todo a la bolsa menos un cargador de celulas.
const caido = Inventario.nuevo();
Inventario.mete(caido, 'celula_energia', 40);
Inventario.mete(caido, 'botiquin', 1);
const aBolsa = Inventario.vaciaAlCaer(caido, 12);
comprueba('al caer se queda un cargador de celulas', Inventario.cuenta(caido, 'celula_energia') === 12
    && caido.huecos.filter(Boolean).length === 1);
comprueba('  y el resto va a la bolsa', aBolsa.some((c) => c.id === 'celula_energia' && c.n === 28)
    && aBolsa.some((c) => c.id === 'botiquin'));
const sinCelulas = Inventario.nuevo();
Inventario.mete(sinCelulas, 'pistola_ligera', 2);
const aBolsa2 = Inventario.vaciaAlCaer(sinCelulas, 12);
comprueba('  sin celulas, se completan: no se vuelve desarmado', Inventario.cuenta(sinCelulas, 'celula_energia') === 12
    && aBolsa2.length === 2 && aBolsa2.every((c) => c.id === 'pistola_ligera'));

const fuente = require('fs').readFileSync(require('path').join(__dirname, '..', 'persistence.js'), 'utf8');
comprueba('`inventario` esta en la lista de lo que se guarda', /'inventario'/.test(fuente));

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
