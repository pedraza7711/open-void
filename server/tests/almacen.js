// Reglas del almacen de la vivienda:  node server/tests/almacen.js
const Almacen = require('../almacen');
const Economy = require('../economy');
let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };

const casa = () => ({ id: 'c', ownerToken: 'tok', nx: 0, ny: 1, nz: 0, deckRadius: 7000, almacen: {} });
const nave = (hold, cap = 500) => ({ token: 'tok', isOnFoot: true, footX: 0, footY: 7000, footZ: 0,
    cargoHold: Object.assign({ Veldspar: 0, Scordite: 0, 'Agua Pesada': 0, Pyroxeres: 0 }, hold), cargoCapacity: cap });
const planeta = { x: 0, y: 0, z: 0 };
const suma = (n, c) => Object.values(n.cargoHold).reduce((a, b) => a + b, 0) + Almacen.total(c);

console.log('--- Permisos ---');
delete process.env.NAVES_DECO_SIN_CERCANIA;
let c = casa(), n = nave();
comprueba('el dueño a pie en su casa puede', Almacen.puedeUsar(n, c, planeta).ok);
comprueba('otro no', Almacen.puedeUsar(Object.assign({}, n, { token: 'otro' }), c, planeta).motivo === 'no_es_tuya');
comprueba('sin sesion no', Almacen.puedeUsar({}, c, planeta).motivo === 'sin_sesion');
comprueba('en la nave no', Almacen.puedeUsar(Object.assign({}, n, { isOnFoot: false }), c, planeta).motivo === 'no_estas_a_pie');
comprueba('lejos no', Almacen.puedeUsar(Object.assign({}, n, { footX: 500 }), c, planeta).motivo === 'estas_lejos');
comprueba('en el borde de la plataforma si', Almacen.puedeUsar(Object.assign({}, n, { footX: Almacen.ALCANCE - 1 }), c, planeta).ok);

console.log('--- Guardar y sacar ---');
c = casa(); n = nave({ Veldspar: 12, Scordite: 3 });
let r = Almacen.guarda(c, n, 'Veldspar', 5);
comprueba('guarda 5', r.ok && r.movido === 5 && n.cargoHold.Veldspar === 7 && c.almacen.Veldspar === 5);
r = Almacen.guarda(c, n, 'Veldspar', 1e9);
comprueba('un "todo" enorme se recorta a lo que hay', r.ok && r.movido === 7 && n.cargoHold.Veldspar === 0 && c.almacen.Veldspar === 12);
comprueba('sin unidades: no_tienes', Almacen.guarda(c, n, 'Veldspar', 1).motivo === 'no_tienes');
r = Almacen.saca(c, n, 'Veldspar', 4);
comprueba('saca 4', r.ok && r.movido === 4 && c.almacen.Veldspar === 8 && n.cargoHold.Veldspar === 4);
r = Almacen.saca(c, n, 'Veldspar', 1e9);
comprueba('sacar "todo" vacia y borra la entrada', r.ok && r.movido === 8 && !('Veldspar' in c.almacen) && n.cargoHold.Veldspar === 12);
comprueba('nada que sacar', Almacen.saca(c, n, 'Veldspar', 1).motivo === 'no_hay');

console.log('--- Limites ---');
c = casa(); n = nave({ Veldspar: 100 }, 100000);
c.almacen = { Scordite: Almacen.CAPACIDAD - 10 };
r = Almacen.guarda(c, n, 'Veldspar', 100);
comprueba('el almacen se llena y solo entra lo que cabe', r.ok && r.movido === 10 && Almacen.total(c) === Almacen.CAPACIDAD);
comprueba('lleno: almacen_lleno', Almacen.guarda(c, n, 'Veldspar', 1).motivo === 'almacen_lleno');
c = casa(); c.almacen = { Veldspar: 50 }; n = nave({ Scordite: 18 }, 500);   // 18 x 25 = 450 de 500
r = Almacen.saca(c, n, 'Veldspar', 50);
comprueba('la bodega llena limita lo que se saca', r.ok && r.movido === 2 && c.almacen.Veldspar === 48, JSON.stringify(r));
comprueba('bodega llena: bodega_llena', Almacen.saca(c, nave({ Scordite: 20 }), 'Veldspar', 1).motivo === 'bodega_llena');

console.log('--- Entradas malas ---');
c = casa(); n = nave({ Veldspar: 10 });
for (const malo of ['__proto__', 'constructor', 'Oro', '', 'toString', 'Veldspar ']) {
    comprueba('item "' + malo + '" se rechaza', Almacen.guarda(c, n, malo, 1).motivo === 'objeto_desconocido');
}
for (const mala of [0, -5, NaN, Infinity, 'x', null, undefined, {}, [], 0.4]) {
    const before = suma(n, c);
    const res = Almacen.guarda(c, n, 'Veldspar', mala);
    comprueba('cantidad ' + JSON.stringify(mala) + ' ' + (res.ok ? '(' + res.movido + ')' : 'se rechaza'), suma(n, c) === before);
}
comprueba('1.9 unidades cuentan 1 (entero)', (() => { const r2 = Almacen.guarda(c, n, 'Veldspar', 1.9); return r2.ok && r2.movido === 1; })());

console.log('--- Conservacion: nunca se crean ni se pierden unidades ---');
c = casa(); n = nave({ Veldspar: 400, Scordite: 200, Pyroxeres: 77 }, 1e7);
const inicial = suma(n, c);
let s = 12345;
const rnd = () => (s = (s * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff;
let ok = true;
for (let i = 0; i < 4000; i++) {
    const item = Economy.ORE_TYPES[Math.floor(rnd() * Economy.ORE_TYPES.length)];
    const cant = [1, 3, 10, 999, 1e9][Math.floor(rnd() * 5)];
    if (rnd() < 0.5) Almacen.guarda(c, n, item, cant); else Almacen.saca(c, n, item, cant);
    if (suma(n, c) !== inicial) { ok = false; break; }
    if (Object.values(n.cargoHold).some((v) => v < 0) || Object.values(c.almacen).some((v) => v <= 0)) { ok = false; break; }
}
comprueba('4000 operaciones al azar conservan el total (' + inicial + ')', ok);

console.log('--- Lo que viene del disco ---');
const l = Almacen.limpia({ Veldspar: 5.7, Scordite: -3, Pyroxeres: 'x', Oro: 99, __proto__: { Veldspar: 1 }, 'Agua Pesada': NaN });
comprueba('solo minerales conocidos y cantidades sanas', JSON.stringify(l) === '{"Veldspar":5}', JSON.stringify(l));
comprueba('lo que excede la capacidad se recorta (con el tope de los muebles)', Almacen.total({ almacen: Almacen.limpia({ Veldspar: 9999999 }) }) === Almacen.CAPACIDAD_MAX);
comprueba('basura -> vacio', JSON.stringify(Almacen.limpia('hola')) === '{}' && JSON.stringify(Almacen.limpia(null)) === '{}');

console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
