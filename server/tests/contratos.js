// CONTRATOS: el tablon, aceptar, entregar y el RECIBO.
//
//     node server/tests/contratos.js
//
// Banco del modulo contratos.js sin servidor: un mundo con los puestos de
// Jita Prime y Kaisu, un piloto de mentira y cajas de verdad (cajas.js) en
// una carpeta de datos temporal. Se comprueba cada linea del recibo: pago
// base, entrega rapida, intacta, amarrada, daños, retraso, cajas perdidas,
// fianza y deuda; y la reputacion que sube y baja.

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_contratos_'));
const Cities = require('../planet_cities');
const Puestos = require('../puestos');
const Cajas = require('../cajas');
const Contratos = require('../contratos');
const Reputacion = require('../reputacion');

let fallos = 0;
function comprueba(n, c, d = '') {
    if (!c) fallos++;
    console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`);
}

const planetas = [
    { id: 'planet_jita_1', radius: 7000, terrainSeed: 3.7, seaLevel: 0.30, systemId: 'Jita', x: 2500, y: -6800, z: 4000 },
    { id: 'planet_jita_2', radius: 7000, terrainSeed: 1005.4, seaLevel: 0.0, systemId: 'Jita', x: -30000, y: -6800, z: -20000 },
    { id: 'planet_rens_1', radius: 7000, terrainSeed: 19.4, seaLevel: 0.35, systemId: 'Rens', x: 2500, y: -6800, z: 4000 },
];
const mundo = { puestos: [], saltos: (a, b) => (a === b ? 0 : 1) };
for (const pl of planetas) {
    for (const p of Puestos.generaPuestos(pl, Cities.generateCities(pl), Cities.generateDeposits(pl), Cities.generatePOIs(pl))) {
        mundo.puestos.push({ puesto: p, planeta: pl });
    }
}

console.log('--- El tablon ---');
Contratos.repone(mundo, 1000000);
const puerto = mundo.puestos.find((x) => x.puesto.tipo === 'puerto_industrial' && x.planeta.id === 'planet_jita_1').puesto;
const of = Contratos.ofertas(puerto.id);
comprueba('seis ofertas por puesto (el convoy va aparte)', of.filter((o) => !o.convoy).length === Contratos.OFERTAS_POR_PUESTO, `${of.length}`);
comprueba('salen de lo que produce el puerto', of.every((o) => puerto.produce.includes(o.producto)), of.map((o) => o.producto).join(','));
{
    // Variedad: cada tablon trae todo lo que el puesto puede mandar (la
    // colonia, alimentos refrigerados y grano), sea cual sea el minuto.
    const colonias = mundo.puestos.filter((x) => x.puesto.tipo === 'colonia').map((x) => x.puesto);
    const faltan = colonias.filter((c) => !c.produce.every((pr) => Contratos.ofertas(c.id).some((o) => o.producto === pr)));
    comprueba('cada colonia ofrece de todo lo que produce', colonias.length > 0 && faltan.length === 0,
        faltan.map((c) => c.id + ': ' + Contratos.ofertas(c.id).map((o) => o.producto).join(',')).join(' | '));
}
comprueba('y van a quien lo consume', of.every((o) => mundo.puestos.find((d) => d.puesto.id === o.destino).puesto.consume.includes(o.producto)));
const alcances = new Set();
for (const x of mundo.puestos) for (const o of Contratos.ofertas(x.puesto.id)) alcances.add(o.alcance);
comprueba('hay contratos locales, interplanetarios y entre sistemas', alcances.size === 3, [...alcances].join(','));
const loc = of.find((o) => o.alcance === 'local');
comprueba('un local paga cientos, con plazo de minutos', loc && loc.pagoBase > 250 && loc.pagoBase < 3000 && loc.plazoS >= 600,
    loc ? `${loc.pagoBase} cr, ${Math.round(loc.plazoS / 60)} min, ${loc.km} km` : '');
// "Que puede": produce algo normal o fragil que otro puesto de su planeta consume.
const puedeMenor = (x) => x.puesto.produce.some((pr) => ['normal', 'fragil'].includes(Cajas.producto(pr).categoria)
    && mundo.puestos.some((d) => d !== x && d.planeta.id === x.planeta.id && d.puesto.consume.includes(pr)));
comprueba('los cinco tipos de puesto tienen algo sencillo que mandar', mundo.puestos.every(puedeMenor),
    mundo.puestos.filter((x) => !puedeMenor(x)).map((x) => x.puesto.tipo).join(','));
const sinMenor = mundo.puestos.filter((x) => !Contratos.ofertas(x.puesto.id).some(Contratos.esMenor));
comprueba('la repetidora manda sus muestras a analizar (tiene encargos)',
    mundo.puestos.filter((x) => x.puesto.tipo === 'avanzado').every((x) => Contratos.ofertas(x.puesto.id).length > 0));
comprueba('TODO tablon lleva un encargo menor (para el explorador de inicio)', sinMenor.length === 0,
    sinMenor.map((x) => x.puesto.id).join(','));
const menor = of.find(Contratos.esMenor);
comprueba('...local, sin reputacion y que cabe en 800 kg', menor && menor.alcance === 'local' && menor.repMin === 0 && menor.kg <= 800,
    menor ? `${menor.nCajas}x${menor.talla} ${menor.nombreProducto}, ${menor.kg} kg, ${menor.pagoBase} cr` : '');
Contratos.repone(mundo, 1000500);
comprueba('reponer no cambia las que siguen vivas', Contratos.ofertas(puerto.id)[0].id === of[0].id);

console.log('--- Aceptar ---');
const ship = { token: 'tokpiloto1', name: 'Piloto', credits: 1000, reputacion: Reputacion.nueva() };
const oferta = of.find((o) => o.repMin <= 10) || of[0];
let r = Contratos.acepta(oferta.id, ship, { capacidad: { pesoMax: 100, volumen: 5 }, nRanuras: 16 });
comprueba('una nave pequeña no puede', !r.ok && r.motivo === 'nave_pequena', r.motivo);
r = Contratos.acepta(oferta.id, ship, { capacidad: { pesoMax: 5000, volumen: 100 }, nRanuras: 16 });
comprueba('se acepta y crea las cajas en el muelle', r.ok && r.contrato.cajaIds.length === oferta.nCajas
    && r.contrato.cajaIds.every((id) => Cajas.get(id).ubicacion.tipo === 'muelle'), r.motivo);
const c = r.contrato;
comprueba('la oferta sale del tablon', !Contratos.ofertas(puerto.id).some((o) => o.id === c.id));
r = Contratos.acepta(c.id, ship, { capacidad: { pesoMax: 5000, volumen: 100 }, nRanuras: 16 });
comprueba('no se acepta dos veces', !r.ok, r.motivo);

console.log('--- Entregar y liquidar: el caso perfecto ---');
// Las cajas "viajan": pasan por la mano y se entregan en la bahia correcta.
for (const id of c.cajaIds) {
    Cajas.mueve(id, 'muelle', { tipo: 'mano', token: ship.token }, 'recogida', puerto.id);
    comprueba(`bahia equivocada no vale (${id})`, !Contratos.puedeEntregar(Cajas.get(id), c.destino, c.bahia % 4 + 1).ok || c.bahia % 4 + 1 === c.bahia);
    const v = Contratos.puedeEntregar(Cajas.get(id), c.destino, c.bahia);
    Cajas.mueve(id, 'mano', { tipo: 'entregada', puestoId: c.destino, bahia: c.bahia, t: 2 }, 'entregada', c.destino);
    Contratos.anotaEntrega(Cajas.get(id));
    if (!v.ok) comprueba('bahia correcta', false, v.motivo);
}
Contratos.sumaTiempo(ship.token, 60);
const antes = ship.credits;
const repAntes = ship.reputacion.general;
let liq = Contratos.liquida(c.id, ship, 'entregado');
const base = c.pagoBase;
const esperado = Math.round(base) + Math.round(base * 0.08) + Math.round(base * 0.05) + Math.round(base * 0.03);
comprueba('recibo: base + rapida 8 % + intacta 5 % + amarrada 3 %', liq.recibo.total === esperado,
    liq.recibo.lineas.map((l) => `${l.concepto}: ${l.importe}`).join(' | '));
comprueba('se cobra', ship.credits === antes + esperado, `${antes} -> ${ship.credits}`);
comprueba('sube la reputacion', ship.reputacion.general > repAntes && ship.reputacion.empresas[c.empresaId] > repAntes,
    `${repAntes} -> ${ship.reputacion.general}`);
comprueba('queda en los recibos', Contratos.recibosDe(ship.token)[0].contrato === c.id);

console.log('--- Tarde, dañado y con una caja perdida ---');
Contratos.repone(mundo, 2000000);
const o2 = Contratos.ofertas(puerto.id).find((o) => o.nCajas >= 3 && o.repMin <= ship.reputacion.general);
r = Contratos.acepta(o2.id, ship, { capacidad: { pesoMax: 5000, volumen: 100 }, nRanuras: 16 });
const c2 = r.contrato;
const [k1, k2, ...resto] = c2.cajaIds;
Cajas.actualiza(k1, { estado: 60, siempreAmarrada: false });
for (const id of [k1, k2]) {
    Cajas.mueve(id, 'muelle', { tipo: 'entregada', puestoId: c2.destino, bahia: c2.bahia, t: 3 }, 'entregada', c2.destino);
    Contratos.anotaEntrega(Cajas.get(id));
}
for (const id of resto) {
    Cajas.mueve(id, 'muelle', { tipo: 'perdida', motivo: 'destruida', t: 3 }, 'perdida', '');
    Contratos.anotaPerdida(Cajas.get(id));
}
Contratos.sumaTiempo(ship.token, c2.plazoS * 1.25);
const credAntes = ship.credits;
liq = Contratos.liquida(c2.id, ship, 'entregado');
const conceptos = liq.recibo.lineas.map((l) => l.concepto).join(' | ');
comprueba('el recibo trae daño, retraso y cajas no entregadas', /dañada/.test(conceptos) && /Fuera de plazo/.test(conceptos)
    && /no entregada/.test(conceptos), conceptos);
comprueba('y no trae bonos', !/rápida|intacta|asegurada/.test(conceptos));
const b2 = c2.pagoBase, n2 = c2.nCajas;
const esp2 = Math.max(0, Math.round(b2 * 2 / n2) - Math.round((b2 / n2) * 0.4 * 1.5) - Math.round(b2 * 0.25)
    - resto.length * Math.round(b2 / n2));
comprueba('las cuentas cuadran', Math.abs(liq.recibo.total - esp2) <= 2, `${liq.recibo.total} vs ${esp2}`);
comprueba('se cobra lo que dice el recibo', ship.credits - credAntes === liq.recibo.total);
comprueba('baja la reputacion', liq.recibo.reputacion < 0, `${liq.recibo.reputacion}`);

console.log('--- Carga valiosa perdida: fianza y deuda ---');
const deposito = mundo.puestos.find((x) => x.puesto.tipo === 'deposito' && x.planeta.id === 'planet_jita_1').puesto;
Contratos.repone(mundo, 3000000);
const rico = { token: 'tokrico', name: 'Rico', credits: 100000, reputacion: { general: 95, empresas: {} } };
const o3 = Contratos.ofertas(deposito.id).find((o) => o.categoria === 'valiosa');
if (!o3) {
    comprueba('el deposito ofrece carga valiosa', false, Contratos.ofertas(deposito.id).map((o) => o.producto).join(','));
} else {
    r = Contratos.acepta(o3.id, rico, { capacidad: { pesoMax: 5000, volumen: 100 }, nRanuras: 16 });
    comprueba('se cobra la fianza al aceptar', r.ok && rico.credits === 100000 - o3.fianza, `fianza ${o3.fianza}`);
    for (const id of r.contrato.cajaIds) {
        Cajas.mueve(id, 'muelle', { tipo: 'perdida', motivo: 'destruida', t: 4 }, 'perdida', '');
        Contratos.anotaPerdida(Cajas.get(id));
    }
    liq = Contratos.liquida(r.contrato.id, rico, 'fallido');
    const valor = r.contrato.valor;
    comprueba('la fianza cubre parte y el resto es deuda', rico.deuda === valor - o3.fianza, `deuda ${rico.deuda}, valor ${valor}`);
    Contratos.repone(mundo, 3100000);
    const o4 = Contratos.ofertas(puerto.id)[0];
    comprueba('con deuda no se aceptan contratos', !Contratos.acepta(o4.id, rico, { capacidad: { pesoMax: 5000, volumen: 100 }, nRanuras: 16 }).ok);
}

console.log('--- Abandonar ---');
Contratos.repone(mundo, 4000000);
const o5 = Contratos.ofertas(puerto.id).find((o) => o.repMin <= ship.reputacion.general);
r = Contratos.acepta(o5.id, ship, { capacidad: { pesoMax: 5000, volumen: 100 }, nRanuras: 16 });
const rep5 = ship.reputacion.general;
const ab = Contratos.abandona(r.contrato.id, ship);
comprueba('abandonar: -8 y la empresa recoge las cajas', ab.ok && Math.abs(ship.reputacion.general - (rep5 - 8)) < 0.01
    && r.contrato.cajaIds.every((id) => Cajas.get(id).ubicacion.tipo === 'perdida'));

console.log('--- Persistencia ---');
Contratos.repone(mundo, 5000000);
const o6 = Contratos.ofertas(puerto.id).find((o) => o.repMin <= ship.reputacion.general);
Contratos.acepta(o6.id, ship, { capacidad: { pesoMax: 5000, volumen: 100 }, nRanuras: 16 });
Contratos.sumaTiempo(ship.token, 123);
Contratos.guarda();
Contratos._reinicia();
Contratos.carga();
const act = Contratos.activosDe(ship.token);
comprueba('los activos sobreviven al reinicio, con su tiempo', act.length === 1 && act[0].usadoS === 123);

try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* */ }
console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : `${fallos} FALLOS`);
process.exit(fallos ? 1 : 0);
