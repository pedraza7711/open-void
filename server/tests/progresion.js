/**
 * EL RITMO DE LA PARTIDA
 *
 *     node server/tests/progresion.js
 *
 * Esto no prueba que una funcion devuelva lo que debe: prueba que el
 * JUEGO cuesta lo que tiene que costar. Es el unico banco de este
 * repositorio que codifica una decision de diseño en vez de una regla de
 * codigo, y esta aqui porque esa decision se rompe sola.
 *
 * Lo que se pidio, jugando: la primera ampliacion de bodega a la hora de
 * juego, la segunda a las dos, la tercera a las tres. Como los costes ya
 * estan en proporcion 1:2:3, basta con acertar el primero.
 *
 * Un viaje -llegar, minar la bodega entera y volver a vender- son unos
 * quince minutos, asi que la primera ampliacion tiene que salir a unos
 * CUATRO viajes con un mineral corriente.
 *
 * El fallo que motiva este banco: con el mineral a 1 m3 la unidad, una
 * bodega llena valia 18.500 y la progresion COMPLETA -las tres
 * ampliaciones, 15.000- se compraba con un solo viaje de quince minutos.
 * Nada fallaba; el juego simplemente no tenia economia. Y no habia forma
 * de que un banco lo viera, porque cada funcion por separado estaba
 * bien.
 */

const Economy = require('../economy.js');
const Modulos = require('../modulos.js');

let fallos = 0;

function comprueba(nombre, cond, detalle = '') {
    if (cond) {
        console.log('  OK   ' + nombre + '   ' + detalle);
    } else {
        fallos++;
        console.log('  MAL  ' + nombre + '   ' + detalle);
    }
}

const BODEGA = 500;
// Lo que tarda un viaje entero, medido jugando.
const VIAJE_MIN = 15;

const unidades = Math.floor(BODEGA / Economy.ORE_VOLUME);

console.log('--- La bodega ---');
comprueba('caben unas veinte unidades', unidades >= 12 && unidades <= 28,
    unidades + ' unidades de ' + Economy.ORE_VOLUME + ' m³');
comprueba('y la cuenta cuadra: la bodega se puede llenar del todo',
    Economy.volumeOf({ Feldespato: unidades }) <= BODEGA
    && Economy.volumeOf({ Feldespato: unidades + 1 }) > BODEGA,
    Economy.volumeOf({ Feldespato: unidades }) + ' de ' + BODEGA);
comprueba('llena no cabe ni una unidad mas',
    Economy.unitsThatFit({ Feldespato: unidades }, BODEGA) === 0);
comprueba('vacia caben todas',
    Economy.unitsThatFit({}, BODEGA) === unidades);
// Mezclada: es el caso que se colaba antes, porque se contaban las
// unidades como si fueran metros cubicos.
const mezcla = { Feldespato: Math.floor(unidades / 2), Corindón: Math.ceil(unidades / 2) };
comprueba('y con la bodega mezclada tampoco',
    Economy.unitsThatFit(mezcla, BODEGA) === 0,
    JSON.stringify(mezcla));

console.log('');
console.log('--- Lo que da un viaje ---');
const mejorDe = {};
for (const ore of Economy.ORE_TYPES) {
    let mejor = 0;
    let donde = '';
    for (const rol of Economy.ROLE_ORDER) {
        const p = Economy.priceFor(rol, ore);
        if (p > mejor) { mejor = p; donde = rol; }
    }
    mejorDe[ore] = { precio: mejor, donde: donde, llena: mejor * unidades };
}
for (const ore of Economy.ORE_TYPES) {
    const m = mejorDe[ore];
    console.log('       ' + ore.padEnd(13) + String(m.precio).padStart(4)
        + ' en ' + m.donde.padEnd(11) + ' -> bodega llena '
        + String(m.llena).padStart(5));
}

const barato = mejorDe[Economy.ORE_TYPES[0]].llena;
const caro = mejorDe[Economy.ORE_TYPES[Economy.ORE_TYPES.length - 1]].llena;
comprueba('una bodega llena vale entre 250 y 1.500',
    barato >= 250 && caro <= 1500,
    'del mas barato ' + barato + ' al mas caro ' + caro);
comprueba('y el mineral raro paga bastante mas que el comun',
    caro >= barato * 3, (caro / barato).toFixed(1) + ' veces');

console.log('');
console.log('--- Lo que cuesta progresar ---');
const nave = { cargoUpgrades: 0, cargoCapacity: BODEGA };
const costes = [];
for (let i = 0; i < 5; i++) {
    const q = Economy.cargoUpgradeQuote('astillero', nave);
    if (!q) break;
    costes.push(q.coste);
    nave.cargoUpgrades = q.siguiente;
}
comprueba('hay tres ampliaciones y no mas', costes.length === 3,
    JSON.stringify(costes));
comprueba('y van en proporcion 1:2:3',
    costes[1] === costes[0] * 2 && costes[2] === costes[0] * 3,
    JSON.stringify(costes));

// El mineral corriente es la referencia: el raro es el premio de buscarlo.
const corriente = mejorDe['Agua Pesada'].llena;
const viajes = costes[0] / corriente;
const horas = (viajes * VIAJE_MIN) / 60;
comprueba('la primera ampliacion cuesta unos cuatro viajes',
    viajes >= 3 && viajes <= 6, viajes.toFixed(1) + ' viajes');
comprueba('o sea alrededor de una hora de juego',
    horas >= 0.7 && horas <= 1.5, horas.toFixed(2) + ' h');
// Y como los costes van 1:2:3, las otras dos salen solas.
comprueba('la segunda, unas dos horas',
    (costes[1] / corriente * VIAJE_MIN) / 60 >= 1.4,
    ((costes[1] / corriente * VIAJE_MIN) / 60).toFixed(2) + ' h');
comprueba('y la tercera, unas tres',
    (costes[2] / corriente * VIAJE_MIN) / 60 >= 2.1,
    ((costes[2] / corriente * VIAJE_MIN) / 60).toFixed(2) + ' h');

// Ni siquiera con el mineral mas caro puede comprarse todo de un viaje,
// que es exactamente lo que pasaba antes.
const todo = costes[0] + costes[1] + costes[2];
comprueba('la progresion entera NO se compra con un viaje',
    caro < todo, 'el mejor viaje da ' + caro + ' y todo cuesta ' + todo);

console.log('');
console.log('--- Y cuando ya tienes la bodega, que ---');
{
    // El agujero que motiva los modulos: con solo la bodega, el sumidero
    // entero eran quince mil creditos. Un piloto con dieciocho mil ya se
    // lo habia comido, y a partir de ahi todo lo que produce dinero -la
    // veta, la escasez, los restos de una batalla- desembocaba en un
    // numero que sube y no hace nada.
    let sumidero = 0;
    const lineas = [];
    for (const id of Modulos.IDS) {
        const suyo = Modulos.def(id).costes.reduce((a, b) => a + b, 0);
        sumidero += suyo;
        lineas.push('       ' + Modulos.def(id).label.padEnd(20)
            + String(suyo).padStart(6));
    }
    for (const l of lineas) console.log(l);

    const horas = (sumidero / corriente * VIAJE_MIN) / 60;
    console.log('       ' + 'TODO'.padEnd(20) + String(sumidero).padStart(6)
        + '   ' + horas.toFixed(1) + ' h de mineral corriente');

    comprueba('equiparse del todo cuesta bastante mas que solo la bodega',
        sumidero > todo * 3, sumidero + ' frente a ' + todo);
    // El techo importa en las dos direcciones: un sumidero de cuatro
    // horas se vacia en una tarde y volvemos a donde estabamos; uno de
    // cincuenta convierte cada compra en una cuesta. El techo subio de 30
    // a 35 con el deposito y el colector (combustible.js): son de lujo,
    // no hacen falta para volar, y la mineria del mar paga mejor. Y de 35 a
    // 42 con el sifon y el casco de presion (gas.js): son el equipo de un
    // oficio aparte, el de bajar a las nubes de un gaseoso, que se paga con
    // el Helio-3 -mas caro que el mineral corriente con el que se mide aqui-.
    // Y de 42 a 48 con las tres obras de astillero de los sistemas de a bordo
    // (anillo de datos, radiador dorsal, segunda alimentacion): redundancia
    // para quien se mete en combates, no hacen falta para volar ni para ganar.
    comprueba('y son entre diez y cuarenta y ocho horas de juego, no dos ni cien',
        horas >= 10 && horas <= 48, horas.toFixed(1) + ' h');

    // Ningun modulo puede ser tan barato que se compre sin pensarlo ni
    // tan caro que nadie lo vea nunca.
    let masBarato = Infinity;
    let masCaro = 0;
    for (const id of Modulos.IDS) {
        for (const c of Modulos.def(id).costes) {
            masBarato = Math.min(masBarato, c);
            masCaro = Math.max(masCaro, c);
        }
    }
    comprueba('el escalon mas barato ya son varios viajes',
        masBarato / corriente >= 2.5,
        (masBarato / corriente).toFixed(1) + ' viajes');
    comprueba('y el mas caro no es una pared',
        (masCaro / corriente * VIAJE_MIN) / 60 <= 4.0,
        ((masCaro / corriente * VIAJE_MIN) / 60).toFixed(1) + ' h');
}

console.log('');
console.log('--- Reparar duele ---');
{
    // Si arreglar la nave es calderilla, chocarse deja de importar.
    const rota = { armor: 0, maxArmor: 100, hull: 0, maxHull: 100 };
    const q = Economy.repairQuote('astillero', rota);
    comprueba('una nave destrozada cuesta arreglarla',
        q.coste > corriente * 0.4,
        q.coste + ' frente a ' + corriente + ' de una bodega llena');
    comprueba('pero no arruina', q.coste < corriente * 3,
        q.coste + ' creditos');
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
