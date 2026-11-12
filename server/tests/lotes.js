/**
 * LOTES DE RECURSO
 *
 *     node server/tests/lotes.js
 *
 * Lo que importa: que la semilla de siempre lo mismo, que un lote muera a
 * su hora o al agotarse, y sobre todo que la bodega NUNCA gane ni pierda
 * unidades por culpa de los lotes, venga el codigo viejo por donde venga.
 */

const path = require('path');
const os = require('os');
const fs = require('fs');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'lotes-'));

const Lotes = require('../lotes.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const AHORA = Date.UTC(2026, 9, 8, 12);

console.log('\nSemilla');
{
    const a = Lotes.vivos('sol', 'Corindón', AHORA).map((l) => l.id + JSON.stringify(l.attr));
    const b = Lotes.vivos('sol', 'Corindón', AHORA).map((l) => l.id + JSON.stringify(l.attr));
    comprueba('misma semilla, mismos lotes', JSON.stringify(a) === JSON.stringify(b), a.length + ' lotes');
    comprueba('entre 2 y 4 lotes vivos', a.length >= 2 && a.length <= 4);
    const otro = Lotes.vivos('vega', 'Corindón', AHORA).map((l) => l.id);
    comprueba('otro sistema, otros lotes', otro[0] !== Lotes.vivos('sol', 'Corindón', AHORA)[0].id);
    for (const l of Lotes.vivos('sol', 'Helio-3', AHORA)) {
        comprueba('Helio-3 con mucha energía', l.attr.ene >= 700, l.nombre + ' ene ' + l.attr.ene);
        const dias = (l.muere - l.nace) / Lotes.DIA;
        comprueba('vive 6-21 días', dias >= 6 - 1e-9 && dias <= 21 + 1e-9, dias.toFixed(1) + ' días');
    }
}

console.log('\nRotación');
{
    const l0 = Lotes.loteParaFuente('sol', 'Feldespato', 'yac1', AHORA);
    const l1 = Lotes.loteParaFuente('sol', 'Feldespato', 'yac1', AHORA + 1000);
    comprueba('la misma fuente da el mismo lote', l0.id === l1.id, l0.id + ' ' + l0.nombre);
    const tarde = Lotes.loteParaFuente('sol', 'Feldespato', 'yac1', l0.muere + 1);
    comprueba('pasada su hora, ese lote ya no sale', tarde && tarde.id !== l0.id || !tarde);
    // Agotarlo.
    const agotado = Lotes.gasta(l0.id, l0.reservas);
    comprueba('agotarlo avisa', agotado === true);
    const despues = Lotes.loteParaFuente('sol', 'Feldespato', 'yac1', AHORA);
    comprueba('agotado, la fuente pasa a otro lote vivo', despues && despues.id !== l0.id);
}

console.log('\nBodega');
{
    const ship = { cargoHold: { Corindón: 10 } };
    Lotes.deNave(ship);
    comprueba('lo de antes es del lote común', ship.lotes.Corindón[Lotes.COMUN] === 10);
    ship.cargoHold.Corindón += 5;
    const r = Lotes.extrae(ship, 'sol', 'Corindón', 5, 'roca7', AHORA);
    const l = r.lote;
    comprueba('lo minado va a su lote', ship.lotes.Corindón[l.id] === 5, l.nombre);
    comprueba('y avisa de que es un lote nuevo en la bodega', r.nuevo === true);
    ship.cargoHold.Corindón += 1;
    comprueba('la segunda vez ya no', Lotes.extrae(ship, 'sol', 'Corindón', 1, 'roca7', AHORA).nuevo === false);
    ship.cargoHold.Corindón -= 1;
    Lotes.deNave(ship);
    comprueba('cuadra', Lotes.suma(ship.lotes, 'Corindón') === ship.cargoHold.Corindón);
    // Codigo viejo que quita sin decir nada.
    ship.cargoHold.Corindón -= 12;
    Lotes.deNave(ship);
    comprueba('quitar a ciegas cuadra quitando de los peores', Lotes.suma(ship.lotes, 'Corindón') === 3);
    const quedaBueno = l.attr.pur > Lotes.ATTR_COMUN.pur ? (ship.lotes.Corindón[l.id] || 0) : (ship.lotes.Corindón[Lotes.COMUN] || 0);
    comprueba('quedan los mejores', quedaBueno === 3);
    // Codigo viejo que pone sin decir nada.
    ship.cargoHold.Feldespato = 4;
    Lotes.deNave(ship);
    comprueba('poner a ciegas va al común', ship.lotes.Feldespato[Lotes.COMUN] === 4);
    // Vender todo.
    ship.cargoHold.Corindón = 0;
    Lotes.deNave(ship);
    comprueba('vaciar borra los lotes', !ship.lotes.Corindón);
}

console.log('\nSacar y poner');
{
    const ship = { cargoHold: {} };
    ship.cargoHold.Piroxeno = 8;
    Lotes.entra(ship, 'Piroxeno', 8, 'LX1');
    const partes = Lotes.sacaDeNave(ship, 'Piroxeno', 5, 'mejor');
    comprueba('sacar quita de la bodega', ship.cargoHold.Piroxeno === 3);
    comprueba('las partes dicen el lote', partes.length === 1 && partes[0].id === 'LX1' && partes[0].n === 5);
    const otra = { cargoHold: {} };
    Lotes.poneEnNave(otra, 'Piroxeno', partes);
    comprueba('poner en otra nave', otra.cargoHold.Piroxeno === 5 && otra.lotes.Piroxeno.LX1 === 5);
    const pedido = Lotes.sacaDeNave(ship, 'Piroxeno', 99);
    comprueba('no se saca mas de lo que hay', pedido.reduce((t, p) => t + p.n, 0) === 3 && ship.cargoHold.Piroxeno === 0);
}

console.log('\nMezcla y precio');
{
    const m = Lotes.mezcla([{ attr: { pur: 1000, dur: 0, con: 0, ene: 0, est: 0 }, n: 1 },
        { attr: { pur: 0, dur: 0, con: 0, ene: 0, est: 0 }, n: 3 }]);
    comprueba('media ponderada', m.pur === 250, JSON.stringify(m));
    comprueba('precio por pureza (0,7 a 1,3)', Math.abs(Lotes.factorPrecio({ pur: 1000 }) - 1.3) < 1e-9
        && Math.abs(Lotes.factorPrecio({ pur: 0 }) - 0.7) < 1e-9);
    const a = Lotes.loteParaFuente('sol', 'Feldespato', 'x', AHORA, 'planet_a');
    const b = Lotes.loteParaFuente('sol', 'Feldespato', 'x', AHORA, 'espacio');
    comprueba('cada planeta y el espacio tienen sus propios lotes', a.id !== b.id, a.nombre + ' / ' + b.nombre);
}

console.log('\nDescubrimiento y guardado');
{
    const l = Lotes.loteParaFuente('sol', 'Cristal Abisal', 'y9', AHORA);
    comprueba('primer descubridor', Lotes.descubre(l.id, 'Pedraza', 'tok', AHORA) === true);
    comprueba('el segundo no', Lotes.descubre(l.id, 'Otro', 'tok2', AHORA) === false);
    Lotes.guarda(true);
    Lotes.carga();
    comprueba('sobrevive al reinicio', Lotes.info(l.id).descubridor === 'Pedraza');
    const c = Lotes.paraCliente({ 'Cristal Abisal': { [l.id]: 4, COMUN: 2 } }, AHORA);
    comprueba('el cliente ve el desglose', c['Cristal Abisal'].length === 2 && c['Cristal Abisal'][0].n > 0);
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
