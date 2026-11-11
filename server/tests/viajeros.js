// VIAJEROS: el tablon, aceptar, el confort, el anuncio, el desvio y el RECIBO.
//
//     node server/tests/viajeros.js
//
// Banco del modulo viajeros.js sin servidor: un planeta de mentira de 80 km
// con cinco pueblos y una maravilla a medio camino, un piloto de mentira y
// los datos en una carpeta temporal. Se comprueba que el confort cae mas al
// miedoso que al apurado con las mismas G, que lo perdido deja marca, que el
// anuncio amortigua y que usarlo en balde le quita credibilidad, la curvatura,
// los aterrizajes, el desvio con dos paradas y cada linea del recibo.

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_viajeros_'));
const V = require('../viajeros');
const Reputacion = require('../reputacion');
const Ajustes = require('../ajustes');

let fallos = 0;
function comprueba(n, c, d = '') {
    if (!c) fallos++;
    console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`);
}

// Un punto del planeta a `km` (de arco) del polo norte, en el meridiano `az` (grados).
const R = 80000;
function dir(km, az) {
    const a = km * 1000 / R;
    const b = az * Math.PI / 180;
    return { nx: Math.sin(a) * Math.cos(b), ny: Math.cos(a), nz: Math.sin(a) * Math.sin(b) };
}
const planeta = { id: 'p1', radius: R, maravillas: [Object.assign({ id: 'p1_m0', nombre: 'El Arco Viejo', tipo: 'arco', radio: 400 }, dir(30, 0))] };
const otro = { id: 'p2', radius: R, maravillas: [] };
const pueblo = (id, km, az, pl = planeta) => ({ puesto: Object.assign({ id, nombre: 'Pueblo ' + id, empresaId: '' }, dir(km, az)), planeta: pl });
const mundo = {
    puestos: [pueblo('A', 0, 0), pueblo('B', 60, 0), pueblo('C', 8, 90), pueblo('D', 70, 90), pueblo('E', 400, 0), pueblo('Z', 30, 0, otro)],
};
const ahora0 = 5000000;

console.log('--- El tablon ---');
V._reinicia();
V.repone(mundo, ahora0);
const tablon = V.ofertas('A');
comprueba('el pueblo A tiene ofertas', tablon.length === 3, `${tablon.length}`);
comprueba('todas a otro pueblo del mismo planeta, 15-150 km', tablon.every((o) => ['B', 'D'].includes(o.destino) && o.km >= 15 && o.km <= 150),
    tablon.map((o) => `${o.destino} ${o.km} km`).join(', '));
comprueba('al menos una tranquila (solo tolerantes, 1-2)', tablon.some((o) => o.tranquila && o.viajeros.length <= 2 && o.viajeros.every((v) => v.tipo === 'tolerante')));
comprueba('C (a 8 km) nunca es destino: se va en speeder', !Object.values(V.ofertas('A')).some((o) => o.destino === 'C'));
comprueba('pago y plazo con la distancia', tablon.every((o) => o.pagoBase === o.viajeros.reduce((s, v) => s + v.pago, 0) && o.viajeros.every((v) => v.pago === (v.tipo === 'tolerante' ? Math.round(V.pagoDe(o.km) * Ajustes.valor('viajeros_tarifa_tranquilo')) : V.pagoDe(o.km))) && o.plazoS === V.plazoDe(o.km)));
const conTurista = [];
for (let k = 0; k < 40; k++) {
    const o = V._nuevaOferta(mundo, mundo.puestos[0], Math.random, ahora0 + k * 7200000);
    if (o && o.viajeros.some((v) => v.tipo === 'turista')) conTurista.push(o);
}
comprueba('hay turistas, y solo hacia B (la maravilla está en el camino A-B)', conTurista.length > 0 && conTurista.every((o) => o.destino === 'B' && o.maravilla && o.maravilla.nombre === 'El Arco Viejo'),
    `${conTurista.length} encargos con turista`);
comprueba('el apurado tiene un plazo más corto', conTurista.concat(tablon).flatMap((o) => o.viajeros).filter((v) => v.tipo === 'apurado').every((v, _, l) => v.plazoV < V.plazoDe(1000)));

console.log('--- Tope por corredor ---');
V._reinicia();
for (let k = 0; k < 30; k++) V._nuevaOferta(mundo, mundo.puestos[0], Math.random, ahora0);
const e = JSON.parse(JSON.stringify(require('../viajeros').ofertas('A')));
let porCorredor = 0;
for (let k = 0; k < 30; k++) if (V._nuevaOferta(mundo, mundo.puestos[0], Math.random, ahora0 + 1000)) porCorredor++;
comprueba('ya no salen más por esos corredores en la misma hora', porCorredor === 0, `${porCorredor} de más; ${e.length}`);
comprueba('una hora después, vuelven', !!V._nuevaOferta(mundo, mundo.puestos[0], Math.random, ahora0 + 3700000));

console.log('--- Aceptar ---');
V._reinicia();
function ofertaA(tipos, destino = 'B') {
    const o = V._nuevaOferta(mundo, mundo.puestos[0], Math.random, ahora0 + Math.random() * 1e9);
    o.destino = destino; o.destinoNombre = 'Pueblo ' + destino;
    o.km = Math.round(V.km(mundo.puestos[0].puesto, mundo.puestos.find((x) => x.puesto.id === destino).puesto, planeta) * 10) / 10;
    o.plazoS = V.plazoDe(o.km);
    o.viajeros = tipos.map((tipo, i) => ({ nombre: 'V' + i + ' ' + tipo, tipo, kg: 95, pago: V.pagoDe(o.km),
        plazoV: tipo === 'apurado' ? Math.round(o.plazoS * 0.6) : o.plazoS }));
    o.maravilla = tipos.includes('turista') ? V.maravillaDelCamino(mundo.puestos[0].puesto, mundo.puestos[1].puesto, planeta) : null;
    o.pagoBase = V.pagoDe(o.km) * tipos.length;
    const est = require('../viajeros');
    // A mano en el tablon de A
    est.ofertas('A');
    return o;
}
// El tablon a mano: acepta busca en las ofertas del estado.
function pon(o) {
    const fichero = path.join(process.env.NAVES_DATA, 'viajeros.json');
    V.guarda();
    const d = JSON.parse(fs.readFileSync(fichero, 'utf8'));
    (d.ofertas.A = d.ofertas.A || []).push(o);
    fs.writeFileSync(fichero, JSON.stringify(d));
    V.carga();
    return o;
}
const piloto = { token: 'tok1', name: 'Pruebas', credits: 10000, reputacion: undefined };
let o = pon(ofertaA(['apurado', 'miedoso', 'tolerante']));
let r = V.acepta(o.id, piloto, { plazas: 4 });
comprueba('se acepta', r.ok, r.motivo || '');
comprueba('cobra fianza y tasa por viajero', piloto.credits === 10000 - 3 * (o.fianzaPorPlaza + o.tasaAnden), `${piloto.credits}`);
const o2 = pon(ofertaA(['tolerante', 'tolerante']));
r = V.acepta(o2.id, piloto, { plazas: 4 });
comprueba('no caben 5 en 4 plazas', !r.ok && r.motivo === 'sin_plazas', r.motivo);
const pobre = { token: 'tok2', name: 'Pobre', credits: 50 };
r = V.acepta(o2.id, pobre, { plazas: 4 });
comprueba('sin créditos para la fianza, no', !r.ok && r.motivo === 'sin_creditos', r.motivo);
const c = V.activo(o.id);
comprueba('esperan en el andén', c.viajeros.every((v) => v.estado === 'esperando'));
comprueba('no suben en otro pueblo', V.embarca('tok1', 'B') === 0);
comprueba('suben en el de origen', V.embarca('tok1', 'A') === 3 && V.kgABordo('tok1') === 285, `${V.kgABordo('tok1')} kg`);

console.log('--- El confort ---');
const suave = Array.from({ length: 10 }, () => ({ ade: 0.1, lat: 0.15, ver: 1.1 }));
let ev = [];
for (let k = 0; k < 30; k++) ev = ev.concat(V.paso('tok1', suave, 0.01));
comprueba('volar suave no resta', c.viajeros.every((v) => v.confort === 100) && ev.length === 0);
// Un giro fuerte: 1,5 g de lado durante 10 s.
const giro = Array.from({ length: 10 }, () => ({ ade: 0, lat: 1.5, ver: 1.0 }));
ev = [];
for (let k = 0; k < 100; k++) ev = ev.concat(V.paso('tok1', giro, 0.01));
const [ap, mi, to] = c.viajeros;
comprueba('el miedoso pierde más que el tranquilo, y este más que el apurado', mi.confort < to.confort && to.confort < ap.confort,
    `apurado ${ap.confort.toFixed(1)} · miedoso ${mi.confort.toFixed(1)} · tranquilo ${to.confort.toFixed(1)}`);
comprueba('hay quejas y son del miedoso primero', ev.length > 0 && ev[0].viajeroTipo === 'miedoso', ev.map((x) => x.viajeroTipo + ' ' + x.nivel).join(', '));
comprueba('las quejas quedan en el parte', c.parte.marcas.filter((m) => m.tipo === 'queja').length === ev.length);
const perdidoMi = 100 - mi.confort;
for (let k = 0; k < 2000; k++) V.paso('tok1', [{ ade: 0, lat: 0, ver: 1 }], 0.1);
comprueba('con calma se recupera, pero lo perdido deja marca', mi.confort > 100 - perdidoMi && mi.confort <= 100 - perdidoMi * 0.5 + 0.001,
    `${(100 - perdidoMi).toFixed(1)} -> ${mi.confort.toFixed(1)}`);

console.log('--- El anuncio ---');
const antes = c.viajeros.map((v) => v.confort);
const cred = V.anuncia('tok1', ahora0);
comprueba('anunciar con viajeros a bordo', cred === 1);
for (let k = 0; k < 50; k++) V.paso('tok1', giro, 0.01);
const conAnuncio = antes.map((a, i) => a - c.viajeros[i].confort);
V.tick('tok1', { volando: true, vel: 150, alt: 400 }, 1, mundo, ahora0 + 61000);
comprueba('el anuncio acaba y, como hubo golpe, la credibilidad sube', c.anuncio.cred > 1, `${c.anuncio.cred}`);
const antes2 = c.viajeros.map((v) => v.confort);
for (let k = 0; k < 50; k++) V.paso('tok1', giro, 0.01);
const sinAnuncio = antes2.map((a, i) => a - c.viajeros[i].confort);
comprueba('con anuncio el mismo golpe resta menos', conAnuncio[1] < sinAnuncio[1] * 0.7, `${conAnuncio[1].toFixed(1)} frente a ${sinAnuncio[1].toFixed(1)}`);
V.anuncia('tok1', ahora0 + 100000);
V.tick('tok1', { volando: true, vel: 150, alt: 400 }, 1, mundo, ahora0 + 170000);
const c1 = c.anuncio.cred;
V.anuncia('tok1', ahora0 + 200000);
V.tick('tok1', { volando: true, vel: 150, alt: 400 }, 1, mundo, ahora0 + 270000);
comprueba('anunciar en balde quita credibilidad', c.anuncio.cred < c1 && c1 < 1.15 + 0.01, `${c1} -> ${c.anuncio.cred}`);

console.log('--- Curvatura y aterrizaje ---');
const antes3 = c.viajeros.map((v) => v.confort);
V.curvatura('tok1');
const curva = antes3.map((a, i) => a - c.viajeros[i].confort);
comprueba('la curvatura: al apurado nada, al miedoso mucho', curva[0] === 0 && curva[1] > curva[2], curva.map((x) => x.toFixed(0)).join(' / '));
ev = V.aterrizaje('tok1', 0.4);
const tras = c.viajeros.map((v) => v.confort);
V.aterrizaje('tok1', 0.4);
comprueba('aterrizaje suave: aplausos, y el plus solo una vez', ev.some((x) => x.tipo === 'aplauso') && c.aplauso
    && c.viajeros.every((v, i) => v.confort === tras[i]));
const antes4 = mi.confort;
V.aterrizaje('tok1', 3.5);
comprueba('aterrizaje duro: el miedoso lo paga caro', antes4 - mi.confort >= 35 || mi.confort === 0, `${(antes4 - mi.confort).toFixed(1)}`);

console.log('--- El apurado y la lentitud ---');
const confAp = ap.confort;
for (let k = 0; k < 31; k++) ev = V.tick('tok1', { volando: true, vel: 30, alt: 300 }, 1, mundo, ahora0 + 300000 + k * 1000);
comprueba('volar despacio impacienta al apurado', ap.confort < confAp && c.parte.marcas.some((m) => m.tipo === 'lento'));
comprueba('el parte de vuelo tiene puntos cada 2 s', c.parte.puntos.length >= 15, `${c.parte.puntos.length}`);

console.log('--- El desvio ---');
// (el desvio al azar pudo salir ya en la prueba de la lentitud: se repite desde cero)
// (fase 4: el planificador de la ruta; con el azar a 0,5 la ocasion sale desvio)
c.desvio = null;
c.ventanilla = null;
c.ruta = null;
V._ponAzar(() => 0.5);
c.vueloS = 1000;
ev = V.tick('tok1', { volando: true, vel: 150, alt: 300 }, 1, mundo, ahora0 + 400000);
V._ponAzar(null);
const pide = ev.find((x) => x.tipo === 'desvio');
comprueba('un viajero pide desviarse a D (distancia parecida)', !!pide && pide.destino === 'D' && pide.viajeroTipo !== 'apurado',
    pide ? `${pide.nombre} -> ${pide.destinoNombre}, ${pide.pago} cr` : 'nada');
V.respondeDesvio('tok1', c.id, true);
const desviado = c.viajeros[pide.v];
comprueba('aceptado: su destino cambia', desviado.destino === 'D' && desviado.desviado);
let bajada = V.desembarca('tok1', 'B', piloto, ahora0 + 500000);
comprueba('en B bajan los demás, pero no se liquida aún', bajada.bajados.length === 2 && bajada.liquidados.length === 0);
comprueba('ya no pesan los que bajaron', V.kgABordo('tok1') === 95);
const credAntes = piloto.credits;
bajada = V.desembarca('tok1', 'D', piloto, ahora0 + 600000);
const rec = bajada.liquidados[0] && bajada.liquidados[0].recibo;
comprueba('en D baja el último y se liquida', !!rec && rec.motivo === 'entregado');
comprueba('el recibo: una línea por viajero, la fianza vuelve', rec.lineas.filter((l) => l.concepto.includes('★') || l.concepto.includes('☆')).length === 3
    && rec.lineas.some((l) => l.concepto === 'Fianza devuelta' && l.fianza === 3 * o.fianzaPorPlaza), rec.lineas.map((l) => l.concepto).join(' | '));
comprueba('cobra el total más la fianza', piloto.credits === credAntes + rec.total + 3 * o.fianzaPorPlaza, `${rec.total}`);
comprueba('reseñas con estrellas 1-5', rec.resenas.length === 3 && rec.resenas.every((x) => x.estrellas >= 1 && x.estrellas <= 5),
    rec.resenas.map((x) => `${x.tipo} ${x.estrellas}★ ${x.confort}`).join(', '));
comprueba('el apurado a tiempo cumple su deseo', rec.resenas[0].deseo === true);
comprueba('el parte de vuelo va en el recibo', rec.parte && rec.parte.puntos.length > 0 && rec.parte.marcas.length > 0);
comprueba('y queda en los recibos', V.recibosDe('tok1').length === 1 && !V.activo(o.id));

console.log('--- Rechazar el desvio, plazos ---');
let o3 = pon(ofertaA(['tolerante']));
V.acepta(o3.id, piloto, { plazas: 4 });
V.embarca('tok1', 'A');
let c3 = V.activo(o3.id);
c3.desvio = null;
c3.ruta = null;
c3.vueloS = 1000;
V._ponAzar(() => 0.5);
ev = V.tick('tok1', { volando: true, vel: 150, alt: 300 }, 1, mundo, ahora0 + 700000);
V._ponAzar(null);
comprueba('se propone', ev.some((x) => x.tipo === 'desvio'));
ev = V.tick('tok1', { volando: true, vel: 150, alt: 300 }, 1, mundo, ahora0 + 700000 + 21000);
comprueba('sin respuesta en 20 s se da por rechazado y cuesta confort', ev.some((x) => x.tipo === 'desvio_no') && c3.viajeros[0].confort <= 90,
    `${c3.viajeros[0].confort}`);
c3.usadoS = c3.plazoS * 1.3;
r = V.desembarca('tok1', 'B', piloto, ahora0 + 800000).liquidados[0].recibo;
comprueba('fuera de plazo: descuento', r.lineas[0].concepto.includes('fuera de plazo') && r.total < V.pagoDe(c3.km), r.lineas[0].concepto);

console.log('--- Abandonar, fallar, vencer ---');
let o4 = pon(ofertaA(['tolerante', 'miedoso']));
const credA = piloto.credits;
V.acepta(o4.id, piloto, { plazas: 4 });
const repAntes = Reputacion.conEmpresa(piloto, '');
r = V.abandona(o4.id, piloto);
comprueba('abandonar: se pierde la fianza y la tasa', r.ok && piloto.credits === credA - 2 * (o4.fianzaPorPlaza + o4.tasaAnden), `${credA} -> ${piloto.credits}`);
comprueba('y baja la reputación', Reputacion.conEmpresa(piloto, '') < repAntes);
let o5 = pon(ofertaA(['tolerante']));
V.acepta(o5.id, piloto, { plazas: 4 });
V.embarca('tok1', 'A');
r = V.fallanDe(piloto)[0];
comprueba('nave destruida: falla, sin pago y sin fianza', r.recibo.motivo === 'fallido' && r.recibo.total === 0
    && r.recibo.lineas.some((l) => l.fianza < 0));
let o6 = pon(ofertaA(['tolerante']));
V.acepta(o6.id, piloto, { plazas: 4 });
V.sumaTiempo('tok1', V.activo(o6.id).plazoS * 2 + 1);
comprueba('pasado el doble del plazo, vencido', V.vencidos().some((x) => x.id === o6.id));

console.log('--- Para el cliente ---');
const pc = V.paraCliente(V.activo(o6.id));
comprueba('sin token ni parte', !pc.token && !pc.parte && pc.viajeros[0].tipoNombre === 'Tranquilo');

console.log('--- En el espacio (fase 5): flotar no es un tirón ---');
V.abandona(o6.id, piloto);
const o7 = pon(ofertaA(['tolerante', 'miedoso', 'turista']));
V.acepta(o7.id, piloto, { plazas: 4 });
V.embarca('tok1', 'A');
const c7 = V.activo(o7.id);
c7.viajeros.forEach((v) => { v.confort = 80; });
const flotar = Array.from({ length: 20 }, () => ({ ade: 0, lat: 0, ver: 0, g0: 0, ingr: true }));
V.paso('tok1', flotar, 0.05);
const [tol7, mie7, tur7] = c7.viajeros;
comprueba('flotando en el vacío, el tranquilo no pierde nada', tol7.confort === 80, `${tol7.confort}`);
comprueba('el miedoso se marea un poco', mie7.confort < 80 && mie7.confort > 79, `${mie7.confort.toFixed(3)}`);
comprueba('y al turista le gusta', tur7.confort > 80, `${tur7.confort.toFixed(3)}`);
const caer = Array.from({ length: 20 }, () => ({ ade: 0, lat: 0, ver: 0, g0: 1 }));
V.paso('tok1', caer, 0.05);
comprueba('pero caer a 0 g en el aire de un planeta sí cuesta', tol7.confort < 80, `${tol7.confort.toFixed(2)}`);
const empuje = Array.from({ length: 20 }, () => ({ ade: 2.5, lat: 0, ver: 0, g0: 0, ingr: false }));
const antes7 = mie7.confort;
V.paso('tok1', empuje, 0.05);
comprueba('y empujar fuerte en el vacío, también', mie7.confort < antes7 - 0.5, `${(antes7 - mie7.confort).toFixed(2)}`);

console.log(fallos ? `\n${fallos} FALLOS` : '\nTodo bien.');
process.exit(fallos ? 1 : 0);
