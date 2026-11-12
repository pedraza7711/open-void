/**
 * COMERCIO ENTRE PILOTOS: LA LOGICA PURA
 *
 *     node server/tests/comercio.js
 *
 *  - la mesa: proponer, aceptar, rechazar, nadie en dos mesas a la vez;
 *  - cada cambio de oferta sube la version y quita los "Listo" de los dos;
 *  - la confirmacion final solo con los dos listos y sobre la version vista;
 *  - las ofertas manipuladas (negativos, NaN, decimales, objetos que no
 *    existen, cajas repetidas, listas enormes) se rechazan enteras;
 *  - lo que se ofrece tiene que estar en la cartera, y lo que se recibe
 *    tiene que caber (mochila y mineral), contando lo que sale a la vez;
 *  - las cajas de contrato no se traspasan; las ofrecidas quedan bloqueadas.
 */
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_comercio_'));

const C = require('../comercio.js');
const Inventario = require('../inventario.js');

let n = 0;
function ok(nombre, fn) { fn(); n++; console.log('  ✅ ' + nombre); }

ok('proponer, aceptar y nadie en dos mesas', () => {
    const m = new C.Mesa();
    assert.strictEqual(m.propone('A', 'A', 0).motivo, 'tu_mismo');
    const r = m.propone('A', 'B', 0);
    assert(r.ok && r.trato.estado === 'propuesto');
    assert.strictEqual(m.propone('A', 'C', 0).motivo, 'ya_comerciando');
    assert.strictEqual(m.propone('C', 'B', 0).motivo, 'otro_ocupado');
    assert.strictEqual(m.responde('A', true, 1).motivo, 'sin_propuesta', 'quien propone no se acepta a si mismo');
    assert.strictEqual(m.ofrece('A', C.ofertaVacia()).motivo, 'sin_trato', 'sin aceptar no se ofrece');
    assert(m.responde('B', true, 1).ok && m.trato('A').estado === 'abierto');
});

ok('rechazar libera a los dos', () => {
    const m = new C.Mesa();
    m.propone('A', 'B', 0);
    const r = m.responde('B', false, 1);
    assert(r.ok && r.rechazada && !m.trato('A') && !m.trato('B'));
    assert(m.propone('B', 'A', 2).ok);
});

ok('cambiar la oferta quita los Listo y sube la version', () => {
    const m = new C.Mesa();
    m.propone('A', 'B', 0); m.responde('B', true, 0);
    assert.strictEqual(m.listo('A', true).motivo, 'mesa_vacia');
    m.ofrece('A', Object.assign(C.ofertaVacia(), { creditos: 100 }));
    const v1 = m.trato('A').version;
    assert(m.listo('A', true).ok && m.listo('B', true).ok);
    m.ofrece('B', Object.assign(C.ofertaVacia(), { creditos: 5 }));
    const t = m.trato('A');
    assert(!t.listo.A && !t.listo.B && t.version === v1 + 1);
});

ok('la confirmacion pide los dos listos y la version que se ve', () => {
    const m = new C.Mesa();
    m.propone('A', 'B', 0); m.responde('B', true, 0);
    m.ofrece('A', Object.assign(C.ofertaVacia(), { creditos: 100 }));
    const v = m.trato('A').version;
    m.listo('A', true);
    assert.strictEqual(m.confirma('A', v).motivo, 'no_listos');
    m.listo('B', true);
    assert.strictEqual(m.confirma('A', v - 1).motivo, 'oferta_cambiada', 'una confirmacion vieja no vale');
    let r = m.confirma('A', v);
    assert(r.ok && !r.listos);
    // B cambia la oferta despues de que A confirmara: la confirmacion de A cae.
    m.ofrece('B', Object.assign(C.ofertaVacia(), { creditos: 1 }));
    assert(!m.trato('A').confirma.A);
    const v2 = m.trato('A').version;
    m.listo('A', true); m.listo('B', true);
    m.confirma('A', v2);
    r = m.confirma('B', v2);
    assert(r.ok && r.listos);
    // Quitar el listo tras confirmar tambien quita las confirmaciones.
    m.listo('B', false);
    assert(!m.trato('A').confirma.A && !m.trato('A').confirma.B);
});

ok('ofertas manipuladas: se rechazan enteras', () => {
    const malas = [
        { creditos: -100 }, { creditos: 1.5 }, { creditos: NaN }, { creditos: '100' }, { creditos: Infinity },
        { creditos: 1e12 },
        { objetos: [{ id: 'botiquin', n: -1 }] }, { objetos: [{ id: 'botiquin', n: 0 }] },
        { objetos: [{ id: 'botiquin', n: 2.5 }] }, { objetos: [{ id: 'nave_entera', n: 1 }] },
        { objetos: [{ id: 'botiquin' }] }, { objetos: 'botiquin' },
        { objetos: new Array(30).fill({ id: 'botiquin', n: 1 }) },
        { mineral: { Feldespato: -5 } }, { mineral: { Feldespato: 0.5 } }, { mineral: [5] },
        { cajas: ['C1', 'C1'] }, { cajas: [7] }, { cajas: new Array(20).fill(0).map((_, i) => 'C' + i) },
        null, 'todo', 42,
    ];
    for (const b of malas) assert(!C.normalizaOferta(b).ok, 'deberia rechazar ' + JSON.stringify(b));
    const r = C.normalizaOferta({ creditos: 250, objetos: [{ id: 'botiquin', n: 2 }, { id: 'botiquin', n: 1 }],
        mineral: { Feldespato: 10, Corindón: 0 }, cajas: ['C5'] });
    assert(r.ok);
    assert.deepStrictEqual(r.oferta, { creditos: 250, objetos: [{ id: 'botiquin', n: 3 }], mineral: { Feldespato: 10 }, cajas: ['C5'] });
});

ok('lo ofrecido tiene que estar en la cartera', () => {
    const inv = Inventario.nuevo();
    Inventario.mete(inv, 'botiquin', 3);
    const cajaLibre = { id: 'C1', contratoId: '' };
    const cajaContrato = { id: 'C2', contratoId: '#4701' };
    const cajaRescate = { id: 'C3', contratoId: '#4702', rescate: true };
    const cartera = { creditos: 500.7, inv, carga: { Feldespato: 20.9 }, cajas: [cajaLibre, cajaContrato, cajaRescate],
        encima: (c) => c.id === 'C9' };
    const of = (x) => Object.assign(C.ofertaVacia(), x);
    assert.strictEqual(C.faltaEnCartera(of({ creditos: 500 }), cartera), '');
    assert.strictEqual(C.faltaEnCartera(of({ creditos: 501 }), cartera), 'sin_creditos');
    assert.strictEqual(C.faltaEnCartera(of({ objetos: [{ id: 'botiquin', n: 4 }] }), cartera), 'sin_objetos');
    assert.strictEqual(C.faltaEnCartera(of({ mineral: { Feldespato: 20 } }), cartera), '');
    assert.strictEqual(C.faltaEnCartera(of({ mineral: { Feldespato: 21 } }), cartera), 'sin_mineral');
    assert.strictEqual(C.faltaEnCartera(of({ mineral: { Iridio: 1 } }), cartera), 'sin_mineral');
    assert.strictEqual(C.faltaEnCartera(of({ cajas: ['C1', 'C3'] }), cartera), '');
    assert.strictEqual(C.faltaEnCartera(of({ cajas: ['C2'] }), cartera), 'caja_de_contrato');
    assert.strictEqual(C.faltaEnCartera(of({ cajas: ['C77'] }), cartera), 'caja_no_esta', 'una caja de otro');
    cartera.cajas.push({ id: 'C9', contratoId: '' });
    assert.strictEqual(C.faltaEnCartera(of({ cajas: ['C9'] }), cartera), 'caja_con_encima');
});

ok('lo que se recibe tiene que caber (contando lo que sale)', () => {
    const inv = Inventario.nuevo();
    for (let i = 0; i < Inventario.HUECOS; i++) Inventario.mete(inv, 'pistola_ligera', 1);   // mochila llena (apila 1)
    assert.strictEqual(C.simulaMochila(inv, [], [{ id: 'botiquin', n: 1 }]), null, 'llena: no cabe');
    const s = C.simulaMochila(inv, [{ id: 'pistola_ligera', n: 1 }], [{ id: 'botiquin', n: 5 }]);
    assert(s, 'si sale una pistola entra una pila de botiquines');
    assert.strictEqual(Inventario.cuenta(s, 'botiquin'), 5);
    assert.strictEqual(Inventario.cuenta(inv, 'pistola_ligera'), Inventario.HUECOS, 'la simulacion no toca la mochila de verdad');
    // 25 m³ por unidad (economy.js): en 500 m³ caben 20.
    assert.strictEqual(C.simulaCarga({ Feldespato: 18 }, 500, {}, { Corindón: 3 }), null);
    assert.deepStrictEqual(C.simulaCarga({ Feldespato: 18 }, 500, { Feldespato: 8 }, { Corindón: 10 }), { Feldespato: 10, Corindón: 10 });
    assert(C.simulaCarga({ Feldespato: 50 }, 500, { Feldespato: 1 }, {}), 'sobrecargado de antes, puede dar sin recibir');
});

ok('las cajas ofrecidas quedan bloqueadas mientras la mesa esta abierta', () => {
    const m = new C.Mesa();
    m.propone('A', 'B', 0); m.responde('B', true, 0);
    m.ofrece('A', Object.assign(C.ofertaVacia(), { cajas: ['C1'] }));
    assert(m.bloqueada('C1') && !m.bloqueada('C2'));
    m.cierra(m.trato('A'));
    assert(!m.bloqueada('C1'));
});

ok('propuestas sin respuesta y mesas olvidadas caducan', () => {
    const m = new C.Mesa();
    m.propone('A', 'B', 0);
    m.propone('C', 'D', 0); m.responde('D', true, 0);
    assert.deepStrictEqual(m.caducadas(C.PROPUESTA_MS - 1).length, 0);
    assert.deepStrictEqual(m.caducadas(C.PROPUESTA_MS + 1).map((t) => t.a), ['A']);
    assert.deepStrictEqual(m.caducadas(16 * 60 * 1000).length, 2);
});

ok('transferible: libres y rescatadas si, de contrato no', () => {
    assert(C.transferible({ contratoId: '' }));
    assert(C.transferible({ contratoId: '#1', rescate: true }));
    assert(!C.transferible({ contratoId: '#1' }));
    assert(!C.transferible(null));
});

// ------------------------------------------------------------ encargos (contratos.js)
const Contratos = require('../contratos.js');
const Cajas = require('../cajas.js');
const pl = { id: 'planeta_x', systemId: 'Jita', x: 0, y: 0, z: 0, radius: 7000 };
const origen = { puesto: { id: 'P_ORIGEN', nombre: 'Origen', tipo: 'puerto_industrial', nx: 1, ny: 0, nz: 0 }, planeta: pl };
const destino = { puesto: { id: 'P_DESTINO', nombre: 'Destino', tipo: 'puerto_industrial', nx: 0, ny: 1, nz: 0 }, planeta: pl };
const mundo = { puestos: [origen, destino], saltos: () => 1 };
const nuevaCaja = (tok) => Cajas.crea({ producto: 'ref_feldespato', token: tok }, { tipo: 'bodega', token: tok, x: 1, y: 0.08, z: 1, giro: 0 });
const huecos = (k) => new Array(k).fill(0).map((_, i) => ({ ranura: i + 1, nivel: 0 }));

ok('encargo: la garantia sale al publicar y vuelve al retirar', () => {
    const cliente = { token: 'TOK_CLIENTE', name: 'Cliente', credits: 5000 };
    const cajas = [nuevaCaja(cliente.token), nuevaCaja(cliente.token)];
    assert.strictEqual(Contratos.publica(cliente, { origen, destino, cajas, pago: 50, huecos: huecos(2) }, mundo).motivo, 'pago_invalido');
    assert.strictEqual(Contratos.publica(cliente, { origen, destino, cajas, pago: 9000, huecos: huecos(2) }, mundo).motivo, 'sin_creditos');
    assert.strictEqual(Contratos.publica(cliente, { origen, destino: origen, cajas, pago: 500, huecos: huecos(2) }, mundo).motivo, 'ruta_invalida');
    assert.strictEqual(Contratos.publica(cliente, { origen, destino, cajas: [cajas[0], cajas[0]], pago: 500, huecos: huecos(2) }, mundo).motivo, 'cajas_repetidas');
    const r = Contratos.publica(cliente, { origen, destino, cajas, pago: 1200, huecos: huecos(2) }, mundo);
    assert(r.ok && cliente.credits === 3800 && r.contrato.garantia === 1200);
    assert(Contratos.encargoPublicado(r.contrato.id));
    assert(Contratos.ofertas('P_ORIGEN').some((o) => o.id === r.contrato.id));
    assert(!('cliente' in Contratos.paraCliente(r.contrato)), 'el token del cliente no sale al tablon');
    // Reponer el tablon no se lo lleva aunque pase su hora.
    Contratos.repone({ puestos: [], saltos: () => 1 }, Date.now() + 10 * 3600 * 1000);
    assert(Contratos.encargoPublicado(r.contrato.id), 'repone no toca los encargos');
    const otro = { token: 'TOK_OTRO', credits: 0 };
    assert.strictEqual(Contratos.retira(r.contrato.id, otro).motivo, 'no_es_tuyo');
    assert(Contratos.retira(r.contrato.id, cliente).ok && cliente.credits === 5000);
    assert(!Contratos.encargoPublicado(r.contrato.id));
});

ok('encargo: caduca sin transportista', () => {
    const cliente = { token: 'TOK_CLIENTE2', name: 'Cliente2', credits: 1000 };
    const r = Contratos.publica(cliente, { origen, destino, cajas: [nuevaCaja(cliente.token)], pago: 300, huecos: huecos(1) }, mundo);
    assert(r.ok && cliente.credits === 700);
    assert.strictEqual(Contratos.caducaEncargos(Date.now()).length, 0);
    const c = Contratos.caducaEncargos(Date.now() + Contratos.ENCARGO_VIDA_MS + 1);
    assert(c.length === 1 && c[0].id === r.contrato.id && c[0].garantia === 300, 'el pegamento devuelve los 300');
    assert(!Contratos.encargoPublicado(r.contrato.id));
});

ok('encargo: aceptar, entregar y cobrar; lo no ganado vuelve al cliente', () => {
    const cliente = { token: 'TOK_CLIENTE3', name: 'Cliente3', credits: 2000 };
    const trans = { token: 'TOK_TRANS', name: 'Trans', credits: 0, reputacion: { general: 10, empresas: {} } };
    const cajas = [nuevaCaja(cliente.token), nuevaCaja(cliente.token)];
    const r = Contratos.publica(cliente, { origen, destino, cajas, pago: 1000, huecos: huecos(2) }, mundo);
    // Como hace el pegamento: al muelle de origen, con el contrato puesto.
    cajas.forEach((k, i) => {
        Cajas.mueve(k.id, 'bodega', { tipo: 'muelle', puestoId: 'P_ORIGEN', ranura: i + 1, nivel: 0 }, 'al muelle', '');
        Cajas.actualiza(k.id, { contratoId: r.contrato.id, destino: 'P_DESTINO' }, null, '');
    });
    assert.strictEqual(Contratos.acepta(r.contrato.id, cliente, {}).motivo, 'es_tuyo');
    const a = Contratos.acepta(r.contrato.id, trans, { capacidad: { pesoMax: 5000 } });
    assert(a.ok && Contratos.activo(r.contrato.id));
    assert(cajas.every((k) => Cajas.get(k.id).token === 'TOK_TRANS'), 'las cajas pasan al transportista');
    // Entrega una de dos y la otra se pierde.
    Cajas.mueve(cajas[0].id, 'muelle', { tipo: 'entregada', puestoId: 'P_DESTINO', bahia: 1, t: Date.now() }, 'entregada', '');
    Contratos.anotaEntrega(Cajas.get(cajas[0].id), null);
    Cajas.actualiza(cajas[0].id, { token: cliente.token, contratoId: '' }, null, '');
    const l = Contratos.liquida(r.contrato.id, trans, 'entregado');
    assert.strictEqual(trans.credits, 500, 'cobra la mitad: una caja de dos');
    assert.deepStrictEqual([l.devolucion.token, l.devolucion.creditos], ['TOK_CLIENTE3', 500]);
    assert.deepStrictEqual(l.perdidas.map((k) => k.id), [cajas[1].id]);
    assert(l.recibo.encargo && l.recibo.total === 500);
});

ok('encargo: abandonar devuelve toda la garantia', () => {
    const cliente = { token: 'TOK_CLIENTE4', name: 'Cliente4', credits: 900 };
    const trans = { token: 'TOK_TRANS2', name: 'Trans2', credits: 0, reputacion: { general: 30, empresas: {} } };
    const k = nuevaCaja(cliente.token);
    const r = Contratos.publica(cliente, { origen, destino, cajas: [k], pago: 400, huecos: huecos(1) }, mundo);
    Cajas.mueve(k.id, 'bodega', { tipo: 'muelle', puestoId: 'P_ORIGEN', ranura: 5, nivel: 0 }, 'al muelle', '');
    Cajas.actualiza(k.id, { contratoId: r.contrato.id }, null, '');
    Contratos.acepta(r.contrato.id, trans, { capacidad: { pesoMax: 5000 } });
    const ab = Contratos.abandona(r.contrato.id, trans);
    assert(ab.ok && ab.devolucion.creditos === 400 && trans.credits === 0);
    assert(trans.reputacion.general < 30);
});

console.log(`\n${n} pruebas de comercio en verde`);
