// Comprobaciones de la economia. Se ejecuta con:
//     node server/tests/economia.js
//
// Lo que se comprueba no es que las funciones no revienten, sino la
// propiedad de DISENO que justifica todo el modulo: que cada mineral
// tenga un mejor destino claro. Si dos papeles pagan igual por lo mismo,
// el mapa vuelve a ser un menu y el trabajo no ha servido de nada.

const E = require('../economy');

let fallos = 0;
function comprueba(nombre, condicion, detalle) {
    if (condicion) {
        console.log('  OK   ' + nombre);
    } else {
        console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : ''));
        fallos++;
    }
}

console.log('\n--- Tabla de precios por papel ---');
const anchoOre = Math.max(...E.ORE_TYPES.map((o) => o.length));
process.stdout.write('  '.padEnd(anchoOre + 4));
for (const rol of E.ROLE_ORDER) process.stdout.write(rol.padStart(12));
process.stdout.write('   mejor\n');

const mejorDe = {};
for (const ore of E.ORE_TYPES) {
    process.stdout.write('  ' + ore.padEnd(anchoOre + 2));
    let mejor = null, mejorPrecio = -1, empatados = 0;
    for (const rol of E.ROLE_ORDER) {
        const p = E.priceFor(rol, ore);
        process.stdout.write(String(p).padStart(12));
        if (p > mejorPrecio) { mejorPrecio = p; mejor = rol; empatados = 1; }
        else if (p === mejorPrecio) { empatados++; }
    }
    mejorDe[ore] = { rol: mejor, precio: mejorPrecio, empatados };
    process.stdout.write('   ' + mejor + (empatados > 1 ? '  (EMPATE)' : '') + '\n');
}

console.log('\n--- Propiedades de diseno ---');

// 1. Cada mineral tiene un unico mejor destino.
for (const ore of E.ORE_TYPES) {
    comprueba('"' + ore + '" tiene un unico mejor destino',
        mejorDe[ore].empatados === 1,
        'empatan ' + mejorDe[ore].empatados + ' papeles');
}

// 2. Los cuatro papeles son el mejor destino de algo. Un papel que nunca
//    es la mejor opcion es un sitio al que no hay razon de ir.
const destinos = new Set(E.ORE_TYPES.map((o) => mejorDe[o].rol));
for (const rol of E.ROLE_ORDER) {
    if (rol === 'puerto') continue;   // el puerto es la red de seguridad, a proposito
    comprueba('"' + rol + '" es el mejor destino de algun mineral',
        destinos.has(rol));
}

// 3. Y el puerto NO debe ser el mejor de nada, pero tampoco el peor:
//    su papel es que nunca te quedes con la bodega invendible.
comprueba('"puerto" no es el mejor de ningun mineral', !destinos.has('puerto'));
let puertoSiempreSobreBase = true;
for (const ore of E.ORE_TYPES) {
    if (E.priceFor('puerto', ore) < E.ORE_BASE_PRICE[ore]) puertoSiempreSobreBase = false;
}
comprueba('"puerto" paga siempre al menos el precio base', puertoSiempreSobreBase);

// 4. Vale la pena viajar: el mejor destino paga bastante mas que el peor.
for (const ore of E.ORE_TYPES) {
    let peor = Infinity;
    for (const rol of E.ROLE_ORDER) peor = Math.min(peor, E.priceFor(rol, ore));
    const razon = mejorDe[ore].precio / peor;
    comprueba('"' + ore + '" premia el viaje (mejor/peor >= 1.8)', razon >= 1.8,
        'razon ' + razon.toFixed(2));
}

console.log('\n--- Reparto de papeles entre planetas ---');
// Las semillas reales del juego.
for (const semilla of [3.7, 11.9]) {
    const papeles = [0, 1, 2, 3].map((i) => E.roleForCity(semilla, i));
    console.log('  semilla ' + semilla + ': ' + papeles.join(', '));
    comprueba('  semilla ' + semilla + ' reparte los cuatro papeles sin repetir',
        new Set(papeles).size === 4);
}
// Los dos planetas del juego no deben ser el mismo sitio dos veces.
comprueba('Jita Prime I y Aura IV NO reparten igual',
    E.roleForCity(3.7, 0) !== E.roleForCity(11.9, 0));
// Determinista: el mismo planeta debe dar siempre lo mismo, o el jugador
// vuelve a "su" refineria y se encuentra otra cosa.
comprueba('el reparto es determinista',
    E.roleForCity(3.7, 1) === E.roleForCity(3.7, 1));

console.log('');
console.log('--- Valoracion de bodega ---');
// Una bodega PURA tiene que valer mas en el destino de ese mineral que
// en ningun otro sitio. Es la propiedad que de verdad importa.
//
// Ojo: con bodegas MIXTAS no se cumple, y no debe cumplirse. 100 de
// Feldespato mas 40 de Piroxeno valen 2800 tanto en refineria como en
// astillero. Es un punto de equilibrio real, y que existan es lo que
// hace que la decision sea interesante en vez de automatica. La primera
// version de este banco daba ese empate por fallo.
for (const ore of E.ORE_TYPES) {
    const pura = {}; pura[ore] = 100;
    let mejorRol = null, mejorValor = -1, empatados = 0;
    for (const rol of E.ROLE_ORDER) {
        const v = E.valueOfCargo(rol, pura).total;
        if (v > mejorValor) { mejorValor = v; mejorRol = rol; empatados = 1; }
        else if (v === mejorValor) { empatados++; }
    }
    comprueba('100 de "' + ore + '" vale mas en ' + mejorDe[ore].rol,
        mejorRol === mejorDe[ore].rol && empatados === 1);
}

const bodega = { 'Feldespato': 100, 'Piroxeno': 40 };
console.log('  equilibrio, 100 Feldespato + 40 Piroxeno:  refineria '
    + E.valueOfCargo('refineria', bodega).total
    + '   astillero ' + E.valueOfCargo('astillero', bodega).total);
comprueba('un mineral con cantidad cero no aporta',
    E.valueOfCargo('puerto', { 'Feldespato': 0 }).total === 0);

console.log('\n--- Reparacion ---');
const naveRota = { maxArmor: 100, armor: 40, maxHull: 100, hull: 75 };
for (const rol of E.ROLE_ORDER) {
    const q = E.repairQuote(rol, naveRota);
    console.log('  ' + rol.padEnd(11) + ' 60 blindaje + 25 casco = ' + q.coste + ' creditos');
}
comprueba('reparar en una avanzada cuesta mas que en una refineria',
    E.repairQuote('avanzada', naveRota).coste > E.repairQuote('refineria', naveRota).coste);
comprueba('una nave intacta no paga nada',
    E.repairQuote('puerto', { maxArmor: 100, armor: 100, maxHull: 100, hull: 100 }).coste === 0);

console.log('\n--- Ampliacion de bodega ---');
comprueba('solo el astillero amplia bodegas',
    E.cargoUpgradeQuote('refineria', {}) === null
    && E.cargoUpgradeQuote('astillero', {}) !== null);
comprueba('la ampliacion se encarece cada vez',
    E.cargoUpgradeQuote('astillero', { cargoUpgrades: 1 }).coste
    > E.cargoUpgradeQuote('astillero', { cargoUpgrades: 0 }).coste);
comprueba('hay tope de ampliaciones',
    E.cargoUpgradeQuote('astillero', { cargoUpgrades: E.CARGO_MAX_UPGRADES }) === null);

console.log('');
console.log('--- Transacciones ---');

function naveDePrueba(extra) {
    return Object.assign({
        maxArmor: 100, armor: 100, maxHull: 100, hull: 100,
        cargoCapacity: 500, cargoUpgrades: 0, credits: 0,
        cargoHold: { 'Feldespato': 0, 'Corindón': 0, 'Agua Pesada': 0, 'Piroxeno': 0 },
    }, extra || {});
}

let n = naveDePrueba({ cargoHold: { 'Feldespato': 100, 'Piroxeno': 20, 'Corindón': 0, 'Agua Pesada': 0 } });
let r = E.applySale(n, 'refineria', null);
comprueba('vender la bodega entera paga y la vacia',
    // Sin lotes, todo es del lote comun (pureza 300): la ciudad paga 0,88.
    r.ok && n.credits === Math.round(100 * E.priceFor('refineria', 'Feldespato') * 0.88)
                        + Math.round(20 * E.priceFor('refineria', 'Piroxeno') * 0.88)
        && n.cargoHold['Feldespato'] === 0 && n.cargoHold['Piroxeno'] === 0,
    'creditos ' + n.credits);

n = naveDePrueba({ cargoHold: { 'Feldespato': 100, 'Piroxeno': 20, 'Corindón': 0, 'Agua Pesada': 0 } });
r = E.applySale(n, 'astillero', 'Piroxeno');
comprueba('vender un solo mineral deja el resto en la bodega',
    r.ok && n.cargoHold['Piroxeno'] === 0 && n.cargoHold['Feldespato'] === 100);

n = naveDePrueba();
r = E.applySale(n, 'puerto', null);
comprueba('con la bodega vacia no se cobra nada', !r.ok && n.credits === 0);

n = naveDePrueba({ cargoHold: { 'Feldespato': 50, 'Corindón': 0, 'Agua Pesada': 0, 'Piroxeno': 0 } });
E.applySale(n, 'refineria', null);
const trasPrimera = n.credits;
E.applySale(n, 'refineria', null);
comprueba('vender dos veces seguidas no duplica el dinero',
    n.credits === trasPrimera, 'quedo en ' + n.credits);

n = naveDePrueba({ armor: 40, hull: 75, credits: 10 });
r = E.applyRepair(n, 'puerto');
comprueba('no se repara sin creditos suficientes',
    !r.ok && n.armor === 40 && n.credits === 10);

n = naveDePrueba({ armor: 40, hull: 75, credits: 5000 });
const antes = n.credits;
r = E.applyRepair(n, 'refineria');
comprueba('reparar deja la nave nueva y cobra',
    r.ok && n.armor === n.maxArmor && n.hull === n.maxHull && n.credits < antes,
    'costo ' + (antes - n.credits));

n = naveDePrueba({ credits: 100000 });
r = E.applyCargoUpgrade(n, 'refineria');
comprueba('una refineria no amplia bodegas', !r.ok && n.cargoCapacity === 500);

n = naveDePrueba({ credits: 100000 });
for (let i = 0; i < E.CARGO_MAX_UPGRADES; i++) E.applyCargoUpgrade(n, 'astillero');
comprueba('tres ampliaciones llevan la bodega a ' + (500 + 3 * E.CARGO_STEP),
    n.cargoCapacity === 500 + E.CARGO_MAX_UPGRADES * E.CARGO_STEP,
    'quedo en ' + n.cargoCapacity);
r = E.applyCargoUpgrade(n, 'astillero');
comprueba('pasado el tope, la cuarta se rechaza', !r.ok);

// El bucle entero: bodega llena del mineral bueno -> vender donde toca ->
// poder pagar una mejora. Si esto no cierra, el bucle no engancha.
n = naveDePrueba({ cargoHold: { 'Piroxeno': 500, 'Feldespato': 0, 'Corindón': 0, 'Agua Pesada': 0 } });
const enElSitioMalo = E.valueOfCargo('avanzada', n.cargoHold).total;
E.applySale(n, 'astillero', null);
console.log('  500 de Piroxeno:  en una avanzada ' + enElSitioMalo
    + ', en el astillero ' + n.credits
    + '   (+' + Math.round((n.credits / enElSitioMalo - 1) * 100) + '%)');
comprueba('una bodega llena del mineral bueno paga una ampliacion',
    n.credits >= E.cargoUpgradeQuote('astillero', n).coste,
    'llevaba ' + n.credits);

console.log('\n' + (fallos === 0 ? 'TODO CORRECTO' : fallos + ' COMPROBACIONES FALLIDAS') + '\n');
process.exit(fallos === 0 ? 0 : 1);
