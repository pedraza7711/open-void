// ASIENTOS DE PASAJE (fase 2 de los viajeros): colocarlos, que quiten bodega,
// las plazas que dan, la plaza de cada viajero y lo que cambia su clase.
//
//     node server/tests/asientos_pasaje.js
//
// Sin servidor, con una Laborer de mentira (bodegas.json, clase scout): la
// bodega de babor va de z -3,5 a -0,8 con el pasillo central en |z| < 0,8. Un
// asiento contra el costado y mirando al pasillo lleva giro PI (el frente de
// las piezas es -z).

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_asientos_'));
const DecoNave = require('../deco_nave');
const Bodegas = require('../bodegas');
const Deco = require('../decoracion');
const DecoTienda = require('../deco_tienda');
const V = require('../viajeros');
const Ajustes = require('../ajustes');

let fallos = 0;
function comprueba(n, c, d = '') {
    if (!c) fallos++;
    console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`);
}

const PI = Math.PI;
const S = 0.08;
const nave = () => ({ token: 'tok1', name: 'Pruebas', shipModel: 'scout', credits: 50000, decoNave: [], modulos: {} });

console.log('--- El catálogo ---');
const ids = ['ps_banco_pasaje', 'ps_butaca', 'ps_butaca_acolchada'];
comprueba('tres asientos de nave con plazas y clase', ids.every((id) => {
    const e = Deco.deCatalogo(id);
    return e && e.ambito === 'nave' && DecoNave.esAsiento(e) && ['banco', 'butaca', 'acolchada'].includes(e.clase);
}));
comprueba('el banco da dos plazas', Deco.deCatalogo('ps_banco_pasaje').plazas.length === 2);
comprueba('precios a mano: banco < butaca < acolchada', Deco.deCatalogo('ps_banco_pasaje').precio < Deco.deCatalogo('ps_butaca').precio
    && Deco.deCatalogo('ps_butaca').precio < Deco.deCatalogo('ps_butaca_acolchada').precio);
comprueba('y el cliente los recibe con sus plazas', Deco.catalogoParaCliente().filter((e) => ids.includes(e.id)).every((e) => e.plazas && e.clase));

console.log('--- Colocar ---');
let ship = nave();
let r = DecoNave.coloca(ship, 'ps_butaca', 6, S, -3.0, PI);
comprueba('butaca contra el costado, mirando al pasillo', r.ok, r.motivo || '');
const p = DecoNave.plazasDe(ship);
comprueba('una plaza, de butaca, con la cadera sobre el cojín', p.length === 1 && p[0].clase === 'butaca' && p[0].id === r.obj.id + ':0'
    && Math.abs(p[0].x - 6) < 0.01 && Math.abs(p[0].z - (-3.0 + 0.05)) < 0.01 && Math.abs(p[0].y - (S + 0.56)) < 0.01, JSON.stringify(p[0]));
r = DecoNave.coloca(ship, 'ps_butaca', 4, S, -3.0, 0);
comprueba('mirando a la pared no: no hay por dónde sentarse', !r.ok && r.motivo === 'asiento_sin_paso', r.motivo);
r = DecoNave.coloca(ship, 'ps_butaca', 4, 1.2, -3.0, PI);
comprueba('en el aire o encima de algo no', !r.ok && r.motivo === 'asiento_en_el_suelo', r.motivo);
r = DecoNave.coloca(ship, 'nv_consola_navegacion', 6, S, -2.2, 0);
comprueba('nada en el hueco de delante de un asiento', !r.ok && r.motivo === 'tapa_asiento', r.motivo);
r = DecoNave.coloca(ship, 'nv_consola_navegacion', 8.5, S, -2.1, 0);
comprueba('y un mueble suelto donde no estorba, sí', r.ok, r.motivo || '');
r = DecoNave.coloca(ship, 'ps_butaca', 8.5, S, -3.0, PI);
comprueba('ni un asiento con un mueble en su hueco', !r.ok && r.motivo === 'asiento_sin_paso', r.motivo);
DecoNave.quita(ship, ship.decoNave[1].id);
r = DecoNave.coloca(ship, 'ps_banco_pasaje', 8.5, S, -3.0, PI);
comprueba('un banco de dos al lado', r.ok, r.motivo || '');
comprueba('tres plazas en total, la butaca primero', DecoNave.plazasDe(ship).map((q) => q.clase).join(',') === 'butaca,banco,banco');
const caja = Bodegas.aabb('M', 3.0, S, -3.0, 0);
r = DecoNave.coloca(ship, 'ps_butaca', 3.2, S, -3.0, PI, 0, { cajas: [caja] });
comprueba('un asiento no se pone encima de las cajas', !r.ok && r.motivo === 'asiento_sobre_cajas', r.motivo);
r = DecoNave.coloca(ship, 'ps_butaca', 2.5, S, 2.95, 0);
comprueba('a estribor, al lado de la refinería, no', !r.ok, r.motivo);

console.log('--- Quitan bodega ---');
const M = { id: 'k', talla: 'M', kg: 10, categoria: 'normal', ubicacion: {} };
let v = Bodegas.validaCaja(ship, [], M, 6, -3.0, 0);
comprueba('una caja no va donde hay un asiento', !v.ok && v.motivo === 'asiento', v.motivo);
v = Bodegas.validaCaja(ship, [], M, 6, -1.6, 0);
comprueba('ni en su hueco', !v.ok && v.motivo === 'asiento', v.motivo);
v = Bodegas.validaCaja(ship, [], M, 10.5, -3.0, 0);
comprueba('lejos de los asientos, sí', v.ok, v.motivo || '');
const llena = (s) => {
    const cajas = [];
    for (let i = 0; i < 400; i++) {
        const c = { id: 'c' + i, talla: 'M', kg: 1, categoria: 'normal', ubicacion: {} };
        const h = Bodegas.buscaHueco(s, cajas, c, null, { sinPeso: true });
        if (!h) break;
        c.ubicacion = { tipo: 'bodega', x: h.x, y: h.y, z: h.z, giro: h.giro };
        cajas.push(c);
    }
    return cajas;
};
const sin = llena(nave());
const con = llena(ship);
const zonas = DecoNave.zonasDeAsientos(ship);
const pisa = con.filter((c) => zonas.some((a) => {
    const b = Bodegas.aabb(c.talla, c.ubicacion.x, c.ubicacion.y, c.ubicacion.z, Bodegas.normalizaGiro(c.ubicacion.giro));
    return b.minX < a.maxX - 0.01 && b.maxX > a.minX + 0.01 && b.minZ < a.maxZ - 0.01 && b.maxZ > a.minZ + 0.01;
}));
comprueba('la estiba automática los esquiva', pisa.length === 0, `${pisa.length} cajas encima`);
comprueba('con asientos caben menos cajas', con.length < sin.length, `${con.length} de ${sin.length}`);

console.log('--- Ocupados ---');
const ocupadas = new Set([ship.decoNave[0].id]);
r = DecoNave.quita(ship, ship.decoNave[0].id, { ocupadas });
comprueba('no se quita un asiento con alguien sentado', !r.ok && r.motivo === 'asiento_ocupado', r.motivo);
r = DecoNave.mueve(ship, ship.decoNave[0].id, 5, S, -3.0, PI, { ocupadas });
comprueba('ni se mueve', !r.ok && r.motivo === 'asiento_ocupado', r.motivo);

console.log('--- El regalo ---');
const novato = nave();
DecoTienda.regala(novato, 'ps_butaca', 1);
comprueba('una butaca al inventario', DecoTienda.cuantas(novato, 'ps_butaca') === 1);

console.log('--- La plaza de cada viajero ---');
const R = 80000;
const dir = (km, az) => {
    const a = km * 1000 / R; const b = az * PI / 180;
    return { nx: Math.sin(a) * Math.cos(b), ny: Math.cos(a), nz: Math.sin(a) * Math.sin(b) };
};
const planeta = { id: 'p1', radius: R, maravillas: [] };
const mundo = { puestos: [
    { puesto: Object.assign({ id: 'A', nombre: 'Pueblo A', empresaId: '' }, dir(0, 0)), planeta },
    { puesto: Object.assign({ id: 'B', nombre: 'Pueblo B', empresaId: '' }, dir(60, 0)), planeta },
] };
V._reinicia();
const ahora = 5000000;
let rnd = 1;
const azar = () => { rnd = (rnd * 16807) % 2147483647; return rnd / 2147483647; };
function encargo(n) {
    let o = null;
    while (!o || o.viajeros.length < n) o = V._nuevaOferta(mundo, mundo.puestos[0], azar, ahora + Math.floor(azar() * 1e9));
    o.viajeros = o.viajeros.slice(0, n);
    for (const x of o.viajeros) { x.tipo = 'tolerante'; x.pago = 1000; x.plazoV = o.plazoS; }
    o.pagoBase = n * 1000;
    o.maravilla = null;
    V._ponOferta('A', o);
    return o;
}
const piloto = nave();
DecoNave.coloca(piloto, 'ps_banco_pasaje', 8.5, S, -3.0, PI);
DecoNave.coloca(piloto, 'ps_butaca', 6, S, -3.0, PI);
DecoNave.coloca(piloto, 'ps_butaca_acolchada', 4, S, -3.0, PI);
const plazas = DecoNave.plazasDe(piloto);
comprueba('cuatro plazas: banco, banco, butaca, acolchada', plazas.map((q) => q.clase).join(',') === 'banco,banco,butaca,acolchada');
const o1 = encargo(2);
const o2 = encargo(2);
comprueba('se aceptan los dos', V.acepta(o1.id, piloto, { plazas: plazas.length }).ok && V.acepta(o2.id, piloto, { plazas: plazas.length }).ok);
comprueba('suben los cuatro', V.embarca('tok1', 'A', plazas) === 4);
const c1 = V.activo(o1.id);
const c2 = V.activo(o2.id);
comprueba('los del primer encargo, juntos en el banco', c1.viajeros.every((x) => x.plaza.startsWith(plazas[0].pieza + ':') && x.clase === 'banco'),
    c1.viajeros.map((x) => x.plaza).join(' '));
comprueba('los del segundo, en las butacas', c2.viajeros.map((x) => x.clase).join(',') === 'butaca,acolchada');
comprueba('las plazas tomadas, sin repetir', new Set(V.plazasTomadas('tok1')).size === 4);
comprueba('las piezas ocupadas', V.piezasOcupadas('tok1').size === 3);
comprueba('y el cliente sabe la plaza y el aspecto', V.paraCliente(c2).viajeros.every((x) => x.plaza && x.clase && x.aspecto));

console.log('--- La clase de la plaza ---');
const meneo = Array.from({ length: 10 }, () => ({ ade: 0.4, lat: 0.9, ver: 1.3 }));
for (let k = 0; k < 40; k++) V.paso('tok1', meneo, 0.01);
const conf = (x) => Math.round(x.confort * 10) / 10;
const banco = c1.viajeros[0];
const [butaca, acolchada] = c2.viajeros;
comprueba('con las mismas G, la butaca pierde menos que el banco y la acolchada menos aún',
    banco.confort < butaca.confort && butaca.confort < acolchada.confort, `${conf(banco)} < ${conf(butaca)} < ${conf(acolchada)}`);
const pierde = (x) => 100 - x.confort;
comprueba('en la proporción de los ajustes', Math.abs(pierde(butaca) / pierde(banco) - Ajustes.valor('viajeros_plaza_sens_butaca')) < 0.02
    && Math.abs(pierde(acolchada) / pierde(banco) - Ajustes.valor('viajeros_plaza_sens_acolchada')) < 0.02);
const sinLlegar = V.embarca('tok1', 'A', plazas);
comprueba('sin plazas libres no sube nadie más', sinLlegar === 0);
// La tarifa: mismo confort, el de la acolchada cobra ×1,15.
for (const x of c2.viajeros) { x.confort = 80; x.perdido = 0; x.susto = 0; }
const rec = V.desembarca('tok1', 'B', piloto, ahora + 100000);
const recibo = rec.liquidados.find((l) => l.recibo.contrato === o2.id).recibo;
const linea = (n) => recibo.lineas.find((l) => l.concepto.startsWith(n)).importe;
comprueba('la butaca acolchada paga más', Math.abs(linea(acolchada.nombre) / linea(butaca.nombre) - Ajustes.valor('viajeros_plaza_tarifa_acolchada')) < 0.01,
    `${linea(butaca.nombre)} y ${linea(acolchada.nombre)}`);
comprueba('y lo dice el recibo', recibo.lineas.some((l) => l.concepto.includes('butaca acolchada')));

console.log('');
console.log(fallos ? `${fallos} FALLOS` : 'TODO CORRECTO');
process.exit(fallos ? 1 : 0);
