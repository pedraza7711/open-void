/**
 * MODULOS DE NAVE
 *
 *     node server/tests/modulos.js
 *
 * Lo que se mide aqui no es "la funcion devuelve un numero": es que el
 * NIVEL sea la unica verdad y el numero salga siempre de el. Esa decision
 * es la que hace que reconectar no te regale bodega, que reequilibrar la
 * tabla arregle las naves ya compradas, y que no pueda haber descuadre
 * entre lo que pone la ficha y lo que vuela.
 *
 * Y se prueba la MIGRACION, que es lo que mas duele si sale mal: un
 * piloto que pago tres ampliaciones de bodega no puede entrar un dia y
 * encontrarse la nave de fabrica.
 */

const Modulos = require('../modulos.js');
const Economy = require('../economy.js');

let fallos = 0;

function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

function nave(extra) {
    return Object.assign({
        credits: 0,
        modulos: {},
        shield: 100, maxShield: 100,
        armor: 100, maxArmor: 100,
        cargoCapacity: 500,
        maxSpeed: 17.5,
        miningPulsoS: 4.0,
    }, extra || {});
}

// Todas las ciudades juntas: sirve para probar el modulo sin arrastrar
// quien lo vende.
const TODO = Modulos.IDS;


console.log('--- La tabla ---');
comprueba('hay quince modulos (los cinco de siempre, frio y contencion del transportista, deposito y colector del combustible, la red, sifon y casco de presion de los gaseosos, y las tres obras de astillero de los sistemas de a bordo)', Modulos.IDS.length === 15,
    Modulos.IDS.join(', '));
{
    let bien = true;
    const lineas = [];
    for (const id of Modulos.IDS) {
        const d = Modulos.def(id);
        const tope = Modulos.maxNivel(id);
        const de = Modulos.valor(id, 0);
        const a = Modulos.valor(id, tope);
        lineas.push('       ' + d.label.padEnd(20) + String(de).padStart(6)
            + ' -> ' + String(a).padEnd(7) + d.unidad.padEnd(14)
            + d.costes.join(' + ') + ' = ' + d.costes.reduce((x, y) => x + y, 0));
        // Todo modulo tiene que MEJORAR algo, y en la direccion que dice.
        if (d.mejorMenos ? !(a < de) : !(a > de)) bien = false;
        // Y los costes tienen que subir: si el tercer nivel cuesta lo
        // mismo que el primero, no hay progresion, hay una lista.
        for (let i = 1; i < d.costes.length; i++) {
            if (d.costes[i] <= d.costes[i - 1]) bien = false;
        }
    }
    for (const l of lineas) console.log(l);
    comprueba('cada uno mejora en su direccion y encarece por nivel', bien);
}
comprueba('el nivel 0 es la nave de fabrica',
    Modulos.valor('bodega', 0) === 500 && Modulos.valor('motor', 0) === 17.5
    && Modulos.valor('laser', 0) === 4.0);
comprueba('y el laser mejora BAJANDO',
    Modulos.valor('laser', 3) < Modulos.valor('laser', 0),
    Modulos.valor('laser', 0) + ' -> ' + Modulos.valor('laser', 3) + ' s');
// 4.0 - 3*0.5 en coma flotante da 2.4999999999999996 si no se redondea.
comprueba('sin cola binaria en el numero que se enseña',
    String(Modulos.valor('laser', 3)) === '2.5',
    String(Modulos.valor('laser', 3)));


console.log('');
console.log('--- El nivel manda, el numero se deriva ---');
{
    const n = nave({ modulos: { bodega: 2 } });
    Modulos.aplica(n);
    comprueba('la bodega sale del nivel, no de lo que hubiera',
        n.cargoCapacity === 700, n.cargoCapacity + ' m³');

    // LO QUE MAS IMPORTA. Si `aplica` sumase sobre lo anterior en vez de
    // calcular desde la base, cada reconexion regalaria 200 m3.
    Modulos.aplica(n); Modulos.aplica(n); Modulos.aplica(n);
    comprueba('aplicarla cuatro veces deja lo mismo que una',
        n.cargoCapacity === 700, n.cargoCapacity + ' m³');

    // Y una ficha con el numero manipulado no gana nada: manda el nivel.
    const trucada = nave({ modulos: { bodega: 1 }, cargoCapacity: 99999 });
    Modulos.aplica(trucada);
    comprueba('una ficha con la capacidad inflada se corrige sola',
        trucada.cargoCapacity === 600, trucada.cargoCapacity + ' m³');

    const pasada = nave({ modulos: { bodega: 9, motor: 4 } });
    Modulos.aplica(pasada);
    comprueba('un nivel por encima del tope se acota',
        pasada.cargoCapacity === 800 && pasada.maxSpeed === 25,
        pasada.cargoCapacity + ' m³, ' + pasada.maxSpeed + ' u/s');

    const inventado = nave({ modulos: { rayotractor: 3 } });
    Modulos.aplica(inventado);
    comprueba('un modulo que no existe se descarta',
        inventado.modulos.rayotractor === undefined);
}


console.log('');
console.log('--- La ficha vieja no pierde lo pagado ---');
{
    // Asi es EXACTAMENTE como esta hoy una partida guardada en el disco.
    const viejo = { credits: 18215, cargoUpgrades: 3, cargoCapacity: 800 };
    Modulos.aplica(viejo);
    comprueba('las tres ampliaciones se convierten en nivel 3 de bodega',
        viejo.modulos.bodega === 3, JSON.stringify(viejo.modulos));
    comprueba('y la bodega sigue siendo la que pago',
        viejo.cargoCapacity === 800, viejo.cargoCapacity + ' m³');
    comprueba('el campo viejo desaparece, no se queda de zombi',
        viejo.cargoUpgrades === undefined);

    const aMedias = { cargoUpgrades: 1, cargoCapacity: 600 };
    Modulos.aplica(aMedias);
    comprueba('una ficha a medio progresar tambien',
        aMedias.modulos.bodega === 1 && aMedias.cargoCapacity === 600,
        aMedias.cargoCapacity + ' m³');

    const nuevo = { credits: 0 };
    Modulos.aplica(nuevo);
    comprueba('y un piloto nuevo sale de fabrica',
        nuevo.cargoCapacity === 500 && nuevo.maxSpeed === 17.5
        && nuevo.miningPulsoS === 4.0);
}


console.log('');
console.log('--- Comprar ---');
{
    const n = nave({ credits: 100 });
    let r = Modulos.compra(n, 'motor', TODO, 1.0);
    comprueba('sin creditos no se compra', !r.ok, r.razon);
    comprueba('y no se cobra nada', n.credits === 100 && n.maxSpeed === 17.5);

    n.credits = 3000;
    r = Modulos.compra(n, 'motor', TODO, 1.0);
    comprueba('con creditos si', r.ok === true, r.razon || '');
    comprueba('se cobra el precio de la tabla', n.credits === 0,
        'quedan ' + n.credits);
    comprueba('y la nave vuela mas rapido', n.maxSpeed === 20.0,
        n.maxSpeed + ' u/s');

    // El segundo nivel cuesta mas que el primero: si no, comprar tres
    // veces seguidas es lo mismo que comprar una vez tres.
    n.credits = 100000;
    const c1 = Modulos.presupuesto(n, 'motor', TODO, 1.0).coste;
    Modulos.compra(n, 'motor', TODO, 1.0);
    const c2 = Modulos.presupuesto(n, 'motor', TODO, 1.0).coste;
    comprueba('cada nivel cuesta mas que el anterior', c2 > c1, c1 + ' -> ' + c2);

    Modulos.compra(n, 'motor', TODO, 1.0);
    r = Modulos.compra(n, 'motor', TODO, 1.0);
    comprueba('al llegar al tope ya no se vende', !r.ok, r.razon);
    comprueba('y el tope es el de la tabla', n.maxSpeed === Modulos.valor('motor', 3),
        n.maxSpeed + ' u/s');

    r = Modulos.compra(n, 'rayotractor', TODO, 1.0);
    comprueba('un modulo inventado se rechaza', !r.ok, r.razon);
}


console.log('');
console.log('--- Cada ciudad vende lo suyo ---');
{
    const n = nave({ credits: 100000 });
    comprueba('en una refineria no montan motores',
        !Economy.applyModule(n, 'refineria', 'motor').ok);
    comprueba('pero si mejoran el laser',
        Economy.applyModule(n, 'refineria', 'laser').ok === true);
    comprueba('y en un astillero, motores',
        Economy.applyModule(n, 'astillero', 'motor').ok === true);

    // El puerto vende de TODO y por eso cobra de mas. Es lo mismo que ya
    // hacia con el mineral, y es lo que le da caracter sin inventarle uno.
    const a = nave({ credits: 100000 });
    const b = nave({ credits: 100000 });
    const enAstillero = Economy.applyModule(a, 'astillero', 'motor').total;
    const enPuerto = Economy.applyModule(b, 'puerto', 'motor').total;
    comprueba('el puerto lo tiene todo pero cobra el recargo',
        enPuerto > enAstillero,
        enAstillero + ' en el astillero, ' + enPuerto + ' en el puerto');

    let cubiertos = {};
    // Con la refineria de gas: el sifon y el casco de presion solo se venden
    // sobre las nubes, a proposito (hay que ir al gaseoso a por ellos).
    for (const rol of [...Economy.ROLE_ORDER, 'gasera']) {
        for (const id of Economy.CITY_ROLES[rol].modulos) cubiertos[id] = true;
    }
    comprueba('entre las cuatro y la refineria de gas se pueden comprar todos',
        Object.keys(cubiertos).length === Modulos.IDS.length,
        Object.keys(cubiertos).join(', '));

    // Si una sola ciudad tuviera de todo SIN recargo, el mapa volveria a
    // ser un menu de destinos intercambiables.
    let atajo = '';
    for (const rol of Economy.ROLE_ORDER) {
        const d = Economy.CITY_ROLES[rol];
        if (d.modulos.length === Modulos.IDS.length && d.modulo_factor <= 1.0) {
            atajo = rol;
        }
    }
    comprueba('y ninguna lo tiene todo a precio normal', atajo === '', atajo);
}


console.log('');
console.log('--- La bodega vieja y la nueva son la misma cosa ---');
{
    // `c_upgrade_cargo` sigue existiendo porque el cliente lo manda. Lo
    // que no puede es cobrar algo distinto de lo que cobra el catalogo:
    // dos sitios con el precio escrito es un sitio de mas.
    const a = nave({ credits: 100000 });
    const b = nave({ credits: 100000 });
    const viejo = Economy.applyCargoUpgrade(a, 'astillero');
    const nuevo = Economy.applyModule(b, 'astillero', 'bodega');
    comprueba('cuestan lo mismo', viejo.total === nuevo.total,
        viejo.total + ' y ' + nuevo.total);
    comprueba('y dejan la misma bodega',
        a.cargoCapacity === b.cargoCapacity, a.cargoCapacity + ' m³');
    comprueba('el presupuesto de siempre sigue contestando',
        Economy.cargoUpgradeQuote('astillero', a).coste
            === Modulos.presupuesto(a, 'bodega', ['bodega'], 1.0).coste);
    comprueba('y donde no venden bodega, no hay presupuesto',
        Economy.cargoUpgradeQuote('avanzada', nave()) === null);
}


console.log('');
console.log('--- El catalogo que ve el piloto ---');
{
    const n = nave({ modulos: { bodega: 1 } });
    Modulos.aplica(n);
    const cat = Economy.moduleCatalog(n, 'astillero');
    comprueba('lista lo que vende esa ciudad y nada mas',
        cat.length === Economy.CITY_ROLES.astillero.modulos.length,
        cat.map((c) => c.id).join(', '));
    const bodega = cat.find((c) => c.id === 'bodega');
    comprueba('dice en que nivel vas', bodega.nivel === 1 && bodega.de === 3,
        bodega.nivel + '/' + bodega.de);
    comprueba('y en que se va a notar',
        bodega.ahora === 600 && bodega.despues === 700,
        bodega.ahora + ' -> ' + bodega.despues + ' ' + bodega.unidad);

    // Lo que se enseña tiene que ser lo que se cobra. Es el mismo fallo
    // que ya se cazo con la tabla de precios del mineral: si el catalogo
    // y la compra calculan por su cuenta, un recargo los separa.
    let cuadra = true;
    for (const rol of Economy.ROLE_ORDER) {
        const p = nave({ credits: 1000000, modulos: {} });
        for (const linea of Economy.moduleCatalog(p, rol)) {
            const cobrado = Economy.applyModule(p, rol, linea.id).total;
            if (cobrado !== linea.coste) cuadra = false;
        }
    }
    comprueba('lo anunciado en el catalogo es lo que se cobra al comprar',
        cuadra);

    const tope = nave({ modulos: { bodega: 3 } });
    Modulos.aplica(tope);
    const c2 = Economy.moduleCatalog(tope, 'astillero').find((c) => c.id === 'bodega');
    comprueba('al maximo no hay precio que enseñar',
        c2.coste === null && c2.despues === null);
}


console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
