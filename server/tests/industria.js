/**
 * INDUSTRIA: gremio, mercado de ciudad y andamiaje
 *
 *     node server/tests/industria.js
 */

const path = require('path');
const os = require('os');
const fs = require('fs');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'industria-'));

const Industria = require('../industria.js');
const Taller = require('../taller.js');
const Modulos = require('../modulos.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const AHORA = Date.UTC(2026, 9, 8, 12);
const ciudad = { id: 'c1', name: 'Puerto Varuna', role: 'refineria' };
const otra = { id: 'c2', name: 'Astillero Sur', role: 'astillero' };

function nave(nombre, token) {
    const s = { name: nombre, token, credits: 1000, modulos: {}, maxArmor: 100, armor: 100, maxShield: 100, shield: 100 };
    Taller.asegura(s);
    return s;
}
function comp(s, plano, calidad) {
    const p = Taller.plano(plano);
    const it = { id: 'K' + Math.random().toString(36).slice(2, 8), tipo: 'comp', plano, nombre: p.nombre, calidad,
        stats: {}, attr: { pur: 500, dur: 500, con: 500, ene: 500, est: 500 }, lote: '', fabricante: s.name };
    s.taller.inv.push(it);
    return it;
}

console.log('\nAndamiaje');
{
    comprueba('sin fabricantes, tienda normal', Industria.andamiaje('sol', 'motor', '', AHORA).factor === 1);
    Industria.anotaFabricacion('a', 'Ana', 'sol', 'motor', AHORA);
    Industria.anotaFabricacion('b', 'Bea', 'sol', 'motor', AHORA);
    let a = Industria.andamiaje('sol', 'motor', '', AHORA);
    comprueba('dos fabricantes, +30 %', Math.abs(a.factor - 1.3) < 1e-9 && !a.retirado, JSON.stringify(a));
    comprueba('uno mismo no cuenta', Industria.andamiaje('sol', 'motor', 'a', AHORA).fabricantes === 1);
    Industria.anotaFabricacion('c', 'Cris', 'sol', 'motor', AHORA);
    a = Industria.andamiaje('sol', 'motor', '', AHORA);
    comprueba('tres, la tienda lo retira', a.retirado);
    comprueba('otro sistema no se entera', Industria.andamiaje('vega', 'motor', '', AHORA).fabricantes === 0);
    comprueba('pasada la semana, se olvida', Industria.andamiaje('sol', 'motor', '', AHORA + 8 * 86400000).fabricantes === 0);
    // Enganchado a la tienda.
    Modulos.ponAndamiaje((ship, id) => Industria.andamiaje('sol', id, ship.token, AHORA));
    const s = nave('Dani', 'd');
    const q = Modulos.presupuesto(s, 'motor', ['motor', 'laser'], 1);
    comprueba('la tienda no vende el motor', !q.ok && q.retirado, q.razon);
    const q2 = Modulos.presupuesto(s, 'laser', ['motor', 'laser'], 1);
    comprueba('el láser sí, a su precio', q2.ok && q2.coste === 2000);
    Modulos.ponAndamiaje(null);
}

console.log('\nGremio');
{
    let azarN = 0;
    const azar = () => [0.0, 0.0, 0.5, 0.9][azarN++ % 4];
    const tab = Industria.tablon(ciudad, 'sol', AHORA, azar);
    comprueba('tres encargos', tab.length === 3, tab.map((c) => c.nombre + ' x' + c.n + ' ≥' + c.calidadMin).join(' | '));
    comprueba('la refinería pide componentes', tab.every((c) => c.capa === 'comp'));
    const c = tab[0];
    const s = nave('Pedraza', 'p');
    comprueba('sin piezas no se entrega', Industria.entregaGremio(s, ciudad, c.id, null, AHORA).motivo === 'no_tienes_suficientes');
    for (let i = 0; i < c.n; i++) comp(s, c.plano, Math.min(1, c.calidadMin + 0.25));
    comp(s, c.plano, 0.05);
    const antes = s.credits;
    const r = Industria.entregaGremio(s, ciudad, c.id, null, AHORA, () => 0);
    comprueba('se entrega y se cobra', r.ok && s.credits === antes + r.pago, r.pago + ' cr, calidad ' + r.calidad);
    comprueba('el de mala calidad no se entrega', s.taller.inv.length === 1 && s.taller.inv[0].calidad === 0.05);
    comprueba('primer encargo (y de calidad): plano nuevo', !!r.plano && s.taller.planos.includes(r.plano), r.planoNombre);
    comprueba('sube la reputación de fabricante', s.taller.rep > 0, 'rep ' + s.taller.rep);
    const tab2 = Industria.tablon(ciudad, 'sol', AHORA);
    comprueba('el tablón se rellena', tab2.length === 3 && !tab2.find((x) => x.id === c.id));
    comprueba('pagar más por más calidad', Industria.pagoGremio(c, 0.9) > Industria.pagoGremio(c, 0.5));
    const caducado = Industria.tablon(ciudad, 'sol', AHORA + 4 * 86400000);
    comprueba('a los 3 días caducan', !caducado.find((x) => tab2.some((y) => y.id === x.id)));
}

console.log('\nMercado');
{
    const vende = nave('Vera', 'v');
    const compra = nave('Coro', 'co');
    compra.credits = 5000;
    const it = comp(vende, 'comp_bobina', 0.8);
    let r = Industria.poneEnVenta(vende, ciudad, 'sol', it.id, 900, AHORA);
    comprueba('a la venta', r.ok && vende.taller.inv.length === 0);
    comprueba('se ve en el sistema', Industria.mercado('sol', AHORA).length === 1);
    comprueba('no se compra desde otra ciudad', Industria.compra(compra, otra, r.oferta.id, AHORA).motivo === 'en_otra_ciudad');
    comprueba('no te compras a ti mismo', Industria.compra(vende, ciudad, r.oferta.id, AHORA).motivo === 'es_tuya');
    const c = Industria.compra(compra, ciudad, r.oferta.id, AHORA);
    comprueba('comprar', c.ok && compra.credits === 4100 && compra.taller.inv.length === 1);
    comprueba('ya no está a la venta', Industria.mercado('sol', AHORA).length === 0);
    // Caducar y volver.
    const it2 = comp(vende, 'comp_placa', 0.5);
    r = Industria.poneEnVenta(vende, ciudad, 'sol', it2.id, 100, AHORA);
    comprueba('caducada no se ve', Industria.mercado('sol', AHORA + 8 * 86400000).length === 0);
    const vuelven = Industria.recogeCaducadas(vende, AHORA + 8 * 86400000);
    comprueba('y vuelve al taller', vuelven.length === 1 && vende.taller.inv.length === 1);
    comprueba('precio inválido', Industria.poneEnVenta(vende, ciudad, 'sol', it2.id, -5, AHORA).motivo === 'precio_invalido');
    comprueba('el NPC paga el 40 %', Industria.precioNPC(it2) === Math.round(Taller.valorDe(it2) * 0.4));
}

console.log('\nGuardado');
{
    Industria.guarda(true);
    Industria.carga();
    comprueba('sobrevive al reinicio', Industria.fabricantes('sol', 'motor', '', AHORA) === 3);
    comprueba('hito una sola vez', Industria.hito('primera_pieza', {}) && !Industria.hito('primera_pieza', {}));
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
