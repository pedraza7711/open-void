/**
 * LAS REGLAS DE LA RULETA (server/ruleta.js)
 *
 *     node server/tests/ruleta_reglas.js
 *
 * Que apuestas valen y cuales no, que cada una cubre lo que debe, que paga lo que una ruleta europea
 * (lo esperado de cada apuesta es 36/37 de lo puesto; con la partage, 36,5/37 en las suertes), las
 * anunciadas y que el cilindro tiene sus 37 numeros con los colores de verdad.
 */
const R = require('../ruleta.js');

let fallos = 0;
function comprueba(n, c, d = '') {
    if (c) console.log('  OK   ' + n + '   ' + d);
    else { fallos++; console.log('  MAL  ' + n + '   ' + d); }
}

comprueba('el cilindro tiene los 37 numeros una vez', new Set(R.CILINDRO).size === 37 && R.CILINDRO.every((n) => n >= 0 && n <= 36));
comprueba('18 rojos que alternan con los negros en el cilindro', R.ROJOS.size === 18
    && R.CILINDRO.slice(1).every((n, i, a) => i === 0 || R.color(n) !== R.color(a[i - 1])));

const validas = [
    ['pleno', [0]], ['pleno', [36]], ['caballo', [0, 1]], ['caballo', [0, 3]], ['caballo', [1, 2]], ['caballo', [2, 3]],
    ['caballo', [1, 4]], ['caballo', [33, 36]], ['transversal', [1, 2, 3]], ['transversal', [34, 35, 36]], ['transversal', [0, 1, 2]],
    ['transversal', [0, 2, 3]], ['cuadro', [1, 2, 4, 5]], ['cuadro', [32, 33, 35, 36]], ['cuatro', []], ['seisena', [1, 2, 3, 4, 5, 6]],
    ['seisena', [31, 32, 33, 34, 35, 36]], ['docena', [1]], ['docena', [3]], ['columna', [2]], ['rojo', []], ['negro', []], ['par', []],
    ['impar', []], ['falta', []], ['pasa', []],
];
const malas = [
    ['pleno', [37]], ['pleno', [1, 2]], ['caballo', [3, 4]], ['caballo', [1, 3]], ['caballo', [0, 4]], ['caballo', [2, 6]],
    ['transversal', [2, 3, 4]], ['transversal', [0, 1, 3]], ['cuadro', [2, 3, 5, 6, 7]], ['cuadro', [3, 4, 6, 7]], ['cuadro', [0, 1, 2, 3]],
    ['seisena', [2, 3, 4, 5, 6, 7]], ['seisena', [34, 35, 36, 37, 38, 39]], ['docena', [4]], ['columna', [0]], ['ruleta_rusa', [1]],
    ['pleno', ['x']], ['caballo', [5, 5]],
];
const mv = validas.filter(([t, n]) => !R.valida(t, n));
comprueba('todas las apuestas validas se aceptan', mv.length === 0, JSON.stringify(mv));
const mm = malas.filter(([t, n]) => R.valida(t, n));
comprueba('ninguna mala se acepta', mm.length === 0, JSON.stringify(mm));

// Lo que cubre cada una y lo esperado.
const cubre = { pleno: 1, caballo: 2, transversal: 3, cuadro: 4, cuatro: 4, seisena: 6, docena: 12, columna: 12, rojo: 18, negro: 18,
    par: 18, impar: 18, falta: 18, pasa: 18 };
for (const [t, n] of validas) {
    const a = Object.assign(R.valida(t, n), { cantidad: 100 });
    let total = 0;
    for (let k = 0; k <= 36; k++) total += R.devuelve(a, k);
    const esperado = R.SUERTES.includes(t) ? 100 * 36.5 : 100 * 36;
    if (a.numeros.length !== cubre[t] || Math.abs(total - esperado) > 1e-9) {
        comprueba(`${t} ${n}: cubre ${a.numeros.length}, devuelve ${total} de 37 tiradas`, false, `esperado ${cubre[t]} y ${esperado}`);
    }
}
comprueba('cada apuesta cubre lo suyo y paga lo de una ruleta europea (ventaja de la casa 2,7 %; 1,35 % en las suertes)', fallos === 0);
const rojo = Object.assign(R.valida('rojo', []), { cantidad: 100 });
comprueba('la partage: con el cero, rojo devuelve la mitad', R.devuelve(rojo, 0) === 50 && R.devuelve(rojo, 1) === 200 && R.devuelve(rojo, 2) === 0);
const pl = Object.assign(R.valida('pleno', [17]), { cantidad: 10 });
comprueba('un pleno paga 35 a 1', R.devuelve(pl, 17) === 360);
comprueba('columna 1 son 1, 4 … 34', R.valida('columna', [1]).numeros.join(',') === '1,4,7,10,13,16,19,22,25,28,31,34');

// Anunciadas: fichas y lo que cubren.
const cubiertos = (lista) => new Set(lista.flatMap((a) => a.numeros));
const vec = R.anunciada('vecinos', 10);
comprueba('vecinos del cero: 9 fichas, 17 numeros', vec.length === 9 && cubiertos(vec).size === 17, [...cubiertos(vec)].sort((a, b) => a - b).join(','));
const ter = R.anunciada('tercio', 10);
comprueba('tercio del cilindro: 6 fichas, 12 numeros', ter.length === 6 && cubiertos(ter).size === 12);
const hue = R.anunciada('huerfanos', 10);
comprueba('huerfanos: 5 fichas, 8 numeros', hue.length === 5 && cubiertos(hue).size === 8);
const todos = new Set([...cubiertos(vec), ...cubiertos(ter), ...cubiertos(hue)]);
comprueba('vecinos + tercio + huerfanos = el cilindro entero, sin repetir', todos.size === 37);
const jc = R.anunciada('juego_cero', 10);
comprueba('juego del cero: 4 fichas, 7 numeros', jc.length === 4 && cubiertos(jc).size === 7);
const v17 = R.anunciada('vecinos_de', 10, 17);
comprueba('vecinos del 17: 25, 17, 34 y dos mas', v17.length === 5 && [...cubiertos(v17)].sort((a, b) => a - b).join(',') === '2,6,17,25,34');
comprueba('una anunciada desconocida no vale', R.anunciada('la_de_mi_abuela', 10) === null && R.anunciada('vecinos_de', 10, 40) === null);

console.log(fallos ? `\n${fallos} fallo(s)` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
