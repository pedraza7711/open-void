// MISIONES DE GRUPO (fase 4 del multijugador), sin servidor.
//
//     node server/tests/misiones.js
//
//   - CONVOY: sale en el tablon (aparte de las seis), con muchas cajas, mas
//     de lo que carga una nave, y mejor pagado; solo se acepta en escuadron
//     con dos pilotos o mas;
//   - CONTRATO DE ESCUADRON: las cajas se asignan por sitio libre, a nombre de
//     cada miembro; las entregas se apuntan por piloto; la paga y la
//     reputacion se reparten a partes iguales o por cajas; la fianza va al
//     responsable; el lider cambia el reparto; cada uno ve su recibo;
//   - DESGUACE A DOS: un papel solo espera; el mismo piloto no hace los dos;
//     con los dos a la vez la seccion se suelta, botin para cada uno, y la
//     paga se reparte con los compañeros;
//   - CONTENEDOR: cae con el mineral y las cajas propias; un tercero se lo
//     lleva cerrado; la clave (y sus intentos); el dueño saca lo que quepa;
//     vacio desaparece; soltar le devuelve el GPS; nada se anida; caduca solo
//     flotando; sobrevive a un reinicio;
//   - ESCOLTA: garantia, aceptar, la fraccion de carga que llega, y cuanto
//     cobra cada uno al llegar, al morir, al cancelar o al abandonar;
//   - las noticias del director con los nombres.

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_misiones_'));
const Cities = require('../planet_cities');
const Puestos = require('../puestos');
const Cajas = require('../cajas');
const Contratos = require('../contratos');
const S = require('../salvamento');
const Mar = require('../mar');
const { Deposito, VIDA_MS, VIDA_MIN_SOLTAR_MS, INTENTOS_CLAVE } = require('../contenedores');
const { Tablon, cargaDe, fraccion } = require('../escoltas');
const Director = require('../director');

let fallos = 0;
function comprueba(n, c, d = '') {
    if (!c) fallos++;
    console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`);
}
function azarCon(semilla) {
    let s = semilla >>> 0;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}

const planetas = [
    { id: 'planet_jita_1', radius: 7000, terrainSeed: 3.7, seaLevel: 0.30, systemId: 'Jita', x: 2500, y: -6800, z: 4000 },
    { id: 'planet_jita_2', radius: 7000, terrainSeed: 1005.4, seaLevel: 0.0, systemId: 'Jita', x: -30000, y: -6800, z: -20000 },
];
const mundo = { puestos: [], saltos: (a, b) => (a === b ? 0 : 1) };
for (const pl of planetas) {
    for (const p of Puestos.generaPuestos(pl, Cities.generateCities(pl), Cities.generateDeposits(pl), Cities.generatePOIs(pl))) {
        mundo.puestos.push({ puesto: p, planeta: pl });
    }
}

console.log('--- El convoy en el tablon ---');
let convoy = null;
for (let t = 0; t < 40 && !convoy; t++) {
    Contratos.repone(mundo, 1000000 + t * 61000);
    for (const { puesto } of mundo.puestos) {
        const c = Contratos.ofertas(puesto.id).find((o) => o.convoy);
        if (c) { convoy = c; break; }
    }
}
comprueba('sale algun convoy', !!convoy, convoy ? convoy.id + ' ' + convoy.nCajas + ' cajas ' + convoy.kg + ' kg' : '');
const pesoFreelancer = 1500;
comprueba('con muchas cajas medianas y mas peso del que carga una Freelancer', convoy && convoy.talla === 'M'
    && convoy.nCajas >= Contratos.CONVOY_CAJAS[0] && convoy.kg > pesoFreelancer);
comprueba('pide dos pilotos y no pide frio ni licencia', convoy && convoy.minPilotos === 2 && !convoy.requisitos.compartimento
    && !convoy.requisitos.licencia);
{
    const puestoC = mundo.puestos.find((x) => Contratos.ofertas(x.puesto.id).includes(convoy)).puesto;
    const resto = Contratos.ofertas(puestoC.id).filter((o) => !o.convoy);
    comprueba('el convoy va aparte de las seis', resto.length === Contratos.OFERTAS_POR_PUESTO, resto.length);
    // Lo que pagaria la misma carga en un contrato corriente por esa ruta.
    const corriente = 250 + convoy.kg * (0.35 + convoy.km * 0.11);
    comprueba('y paga mas que la misma carga en un contrato corriente', convoy.pagoBase >= corriente * 1.6,
        convoy.pagoBase + ' vs ' + Math.round(corriente));
}

console.log('--- Aceptar el convoy ---');
const ana = { token: 'tok_ana', name: 'Ana', credits: 5000, reputacion: { general: 50, empresas: {} } };
const beto = { token: 'tok_beto', name: 'Beto', credits: 100, reputacion: { general: 50, empresas: {} } };
const carla = { token: 'tok_carla', name: 'Carla', credits: 100, reputacion: { general: 50, empresas: {} } };
const opc = (miembros) => ({ capacidad: { pesoMax: pesoFreelancer, volumen: 20 }, nRanuras: 16,
    escuadron: miembros ? { grupoId: 'G1', reparto: 'iguales', miembros } : undefined });
let r = Contratos.acepta(convoy.id, ana, opc(null));
comprueba('solo, no se acepta', !r.ok && r.motivo === 'solo_escuadron', r.motivo);
r = Contratos.acepta(convoy.id, ana, opc([{ token: ana.token, nombre: 'Ana', pesoMax: pesoFreelancer }]));
comprueba('en escuadron de uno, tampoco', !r.ok && r.motivo === 'faltan_pilotos', r.motivo);
r = Contratos.acepta(convoy.id, ana, opc([{ token: 'otro', nombre: 'X', pesoMax: 9999 }, { token: 'otro2', nombre: 'Y', pesoMax: 9999 }]));
comprueba('si el que acepta no esta en la lista, no', !r.ok && r.motivo === 'sin_escuadron', r.motivo);
r = Contratos.acepta(convoy.id, ana, opc([{ token: ana.token, nombre: 'Ana', pesoMax: 400 }, { token: beto.token, nombre: 'Beto', pesoMax: 400 }]));
comprueba('si entre los dos no cabe, no', !r.ok && r.motivo === 'escuadron_pequeno', r.motivo);
r = Contratos.acepta(convoy.id, ana, opc([{ token: ana.token, nombre: 'Ana', pesoMax: 2000 }, { token: beto.token, nombre: 'Beto', pesoMax: 1000 }]));
comprueba('con Ana (2000 kg) y Beto (1000 kg), si', r.ok, r.motivo);
const c = r.contrato;
const cajasC = c.cajaIds.map(Cajas.get);
const deAna = cajasC.filter((k) => k.token === ana.token).length;
const deBeto = cajasC.filter((k) => k.token === beto.token).length;
comprueba('las cajas se reparten por sitio libre (Ana lleva mas)', deAna + deBeto === c.nCajas && deAna > deBeto && deBeto > 0,
    deAna + ' / ' + deBeto);
comprueba('el contrato apunta el escuadron y el responsable', c.escuadron.miembros.length === 2 && c.token === ana.token);
const pc = Contratos.paraCliente(c);
comprueba('lo que ve el cliente no lleva tokens', !JSON.stringify(pc).includes('tok_') && pc.escuadron.miembros[1].nombre === 'Beto');
comprueba('Beto lo ve entre los de su escuadron', Contratos.deEscuadronDe(beto.token).some((x) => x.id === c.id)
    && !Contratos.activosDe(beto.token).some((x) => x.id === c.id));
comprueba('Beto puede cargar una caja de Ana del mismo contrato', Contratos.puedeCargar(cajasC.find((k) => k.token === ana.token), beto.token));
comprueba('Carla no', !Contratos.puedeCargar(cajasC[0], carla.token));

console.log('--- Reparto ---');
comprueba('el reparto lo cambia el lider', Contratos.cambiaReparto(c.id, beto.token, 'cajas', true).ok && c.escuadron.reparto === 'cajas');
comprueba('un miembro que no es lider, no', Contratos.cambiaReparto(c.id, beto.token, 'iguales', false).motivo === 'no_lider');
comprueba('el responsable si', Contratos.cambiaReparto(c.id, ana.token, 'cajas', false).ok);
comprueba('alguien de fuera, no', Contratos.cambiaReparto(c.id, carla.token, 'iguales', true).motivo === 'no_es_tuyo');
comprueba('un reparto inventado, no', Contratos.cambiaReparto(c.id, ana.token, 'todo_para_mi', true).motivo === 'reparto_invalido');
{
    const p = Contratos.repartoPaga(1000, 4, [{ token: 'a', nombre: 'A' }, { token: 'b', nombre: 'B' }, { token: 'c', nombre: 'C' }], {}, 'iguales');
    comprueba('a partes iguales: 334/333/333, reputacion entera', p.map((x) => x.creditos).join('/') === '334/333/333'
        && p.every((x) => x.rep === 4), JSON.stringify(p));
    const q = Contratos.repartoPaga(1000, 4, [{ token: 'a', nombre: 'A' }, { token: 'b', nombre: 'B' }], { a: 3, b: 1 }, 'cajas');
    comprueba('por cajas (3 y 1): 750/250, reputacion 6 y 2', q[0].creditos === 750 && q[1].creditos === 250
        && q[0].rep === 6 && q[1].rep === 2, JSON.stringify(q));
    const z = Contratos.repartoPaga(0, -10, [{ token: 'a', nombre: 'A' }, { token: 'b', nombre: 'B' }], {}, 'cajas');
    comprueba('fallido: la reputacion la pierden todos', z.every((x) => x.rep === -10 && x.creditos === 0));
}

console.log('--- Entregar y liquidar ---');
{
    const destino = mundo.puestos.find((x) => x.puesto.id === c.destino).puesto;
    // Ana entrega 4 cajas, Beto todas las demas (tambien alguna de Ana).
    let n = 0;
    for (const k of cajasC) {
        const quien = n < 4 ? ana.token : beto.token;
        Cajas.mueve(k.id, ['muelle'], { tipo: 'entregada', puestoId: c.destino, bahia: c.bahia, t: Date.now() }, 'entregada', '');
        const e = Contratos.anotaEntrega(Cajas.get(k.id), destino, quien);
        n++;
        if (e.completo) break;
    }
    comprueba('las entregas se apuntan por piloto', c.escuadron.porMiembro[ana.token] === 4
        && c.escuadron.porMiembro[beto.token] === c.nCajas - 4, JSON.stringify(c.escuadron.porMiembro));
    const creditosAntes = ana.credits;
    const r2 = Contratos.liquida(c.id, ana, 'entregado');
    comprueba('al liquidar no se toca la nave de quien liquida', ana.credits === creditosAntes);
    comprueba('devuelve el reparto por cajas', r2.reparto.length === 2 && r2.reparto[1].creditos > r2.reparto[0].creditos
        && r2.reparto[0].creditos + r2.reparto[1].creditos === r2.recibo.total, JSON.stringify(r2.reparto.map((p) => p.creditos)));
    comprueba('...con el pago total del convoy', r2.recibo.total >= convoy.pagoBase, r2.recibo.total + ' >= ' + convoy.pagoBase);
    comprueba('el responsable es Ana', r2.responsable.token === ana.token);
    const recA = Contratos.recibosDe(ana.token)[0];
    const recB = Contratos.recibosDe(beto.token)[0];
    comprueba('cada uno tiene su recibo con su parte', recA && recB && recA.tuParte === r2.reparto[0].creditos
        && recB.tuParte === r2.reparto[1].creditos && recB.escuadron.partes.length === 2 && recA.convoy);
    comprueba('y el contrato se cierra', !Contratos.activo(c.id));
}

console.log('--- Desguace a dos ---');
{
    const monta = (p) => { const pl = Object.assign({ systemId: 'Jita' }, p); pl.cities = Cities.generateCities(pl); return pl; };
    const rens = monta({ id: 'planet_rens_1', name: 'Rens VI', radius: 7000, terrainSeed: 19.4, seaLevel: 0.35, planetType: 'terrestrial' });
    const inc = S.pon(S.nace(rens, 'carguero', 0, azarCon(77)));
    comprueba('nace un carguero partido', !!inc && inc.elementos.length === 2 && inc.elementos.every((e) => e.ax !== undefined), inc && inc.texto);
    const dir = (e) => [e.nx, e.ny, e.nz];
    const amarre = (e) => [e.ax, e.ay, e.az];
    const pc2 = S.paraCliente(inc);
    comprueba('el cliente recibe la junta y el amarre de cada seccion', pc2.coop && pc2.elementos[0].ax !== undefined);
    const A = { token: 'tA', name: 'Ana' }, B = { token: 'tB', name: 'Beto' };
    const e0 = inc.elementos[0];
    let t = 1000000;
    let q = S.accion(rens, inc, 0, A, { dir: dir(e0), aPie: true, speeder: false, ahora: t });
    comprueba('Ana corta: espera a quien sostenga', q.ok && q.esperando && q.rol === 'corta' && q.falta === 'sostiene', JSON.stringify(q));
    q = S.accion(rens, inc, 0, A, { dir: amarre(e0), aPie: true, speeder: true, ahora: t + 1000 });
    comprueba('la misma Ana no puede sostener a la vez', q.ok && q.esperando && q.solo, JSON.stringify(q));
    const lejos = (d, m) => { const sem = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0]; const u = Mar.norm(Mar.cruz(sem, d));
        return Mar.norm([d[0] + u[0] * m / rens.radius, d[1] + u[1] * m / rens.radius, d[2] + u[2] * m / rens.radius]); };
    q = S.accion(rens, inc, 0, B, { dir: lejos(amarre(e0), 120), aPie: false, posada: true, ahora: t + 1500 });
    comprueba('con la nave posada lejos del amarre, no', !q.ok && q.motivo === 'lejos');
    // Ana vuelve a cortar; Beto llega tarde (fuera de la ventana).
    S.accion(rens, inc, 0, A, { dir: dir(e0), aPie: true, ahora: t + 2000 });
    q = S.accion(rens, inc, 0, B, { dir: amarre(e0), aPie: false, posada: true, ahora: t + 2000 + S.VENTANA_COOP_MS + 100 });
    comprueba('fuera de la ventana no cuenta (Beto espera)', q.ok && q.esperando && q.rol === 'sostiene');
    q = S.accion(rens, inc, 0, A, { dir: dir(e0), aPie: true, ahora: t + 2000 + S.VENTANA_COOP_MS + 900 });
    comprueba('Ana corta mientras Beto sostiene con la nave: ¡se suelta!', q.ok && q.coop && !q.esperando && q.pilotos.length === 2
        && q.botines.tA.length > 0 && q.botines.tB.length > 0 && !q.terminado, JSON.stringify(q.pilotos));
    comprueba('no dos veces', S.accion(rens, inc, 0, A, { dir: dir(e0), aPie: true, ahora: t + 9000 }).motivo === 'ya_hecho');
    const e1 = inc.elementos[1];
    S.accion(rens, inc, 1, B, { dir: dir(e1), aPie: true, ahora: t + 20000 });
    q = S.accion(rens, inc, 1, A, { dir: amarre(e1), aPie: true, speeder: true, ahora: t + 21000 });
    comprueba('la segunda: Beto corta, Ana sostiene con el speeder, y se termina', q.ok && q.coop && q.terminado
        && q.participantes.length === 2 && !S.deLPlaneta(rens.id).includes(inc), JSON.stringify(q.participantes));
    const rep = S.repartoCoop(1500, ['tA', 'tB'], (x) => (x === 'tA' ? ['tA', 'tC'] : []));
    comprueba('la paga: los dos y la compañera de Ana, a partes iguales', rep.length === 3 && rep.every((x) => x.creditos === 500),
        JSON.stringify(rep));
    comprueba('sin compañeros, mitad y mitad', S.repartoCoop(1501, ['tA', 'tB'], () => []).map((x) => x.creditos).join('/') === '751/750');
}

console.log('--- El contenedor ---');
{
    const archivo = path.join(process.env.NAVES_DATA, 'cont_prueba.json');
    const dep = new Deposito(archivo);
    const muerto = { token: 'tM', name: 'Muerto', cargoHold: { Feldespato: 40, Corindón: 0, Piroxeno: 10 }, cargoCapacity: 2500 };
    const caja1 = Cajas.crea({ producto: 'ref_feldespato', token: 'tM' }, { tipo: 'bodega', token: 'tM', x: 0, y: 0, z: 0 });
    const cajaContrato = Cajas.crea({ producto: 'componentes', token: 'tM', contratoId: '#1' }, { tipo: 'bodega', token: 'tM', x: 1, y: 0, z: 0 });
    const pos = { systemId: 'Jita', x: 100, y: 0, z: 0 };
    const k = dep.creaAlMorir(muerto, [caja1], pos, 1000, azarCon(3));
    comprueba('cae con el mineral y la caja propia', k && k.mineral.Feldespato === 40 && k.mineral.Piroxeno === 10 && k.cajas.length === 1
        && !('Corindón' in k.mineral), JSON.stringify(k && k.mineral));
    comprueba('la bodega de mineral queda vacia', muerto.cargoHold.Feldespato === 0 && muerto.cargoHold.Piroxeno === 0);
    comprueba('la caja esta en el contenedor (y la de contrato, no)', Cajas.get(caja1.id).ubicacion.tipo === 'contenedor'
        && Cajas.get(cajaContrato.id).ubicacion.tipo === 'bodega');
    comprueba('con una clave legible', /^\d{4}-[A-Z]{2}$/.test(k.clave), k.clave);
    comprueba('sin nada, no cae ningun contenedor', dep.creaAlMorir({ token: 'tZ', cargoHold: { Feldespato: 0 } }, [], pos) === null);
    const pd = dep.paraDueño(k);
    comprueba('el dueño ve la clave y donde flota (GPS)', pd.clave === k.clave && pd.estado === 'flotando' && pd.sistema === 'Jita' && pd.x === 100);
    const ladron = { token: 'tL', name: 'Ladron', cargoHold: {}, cargoCapacity: 500 };
    comprueba('el dueño no se lo lleva entero', dep.recoge(k.id, muerto).motivo === 'es_tuyo');
    comprueba('un tercero no puede sacar nada', dep.sacaMineral(k.id, ladron, { Feldespato: 1 }).motivo === 'cerrado');
    const po = dep.paraOtro(k, 'tL');
    comprueba('un tercero no ve el contenido', !po.abierto && po.mineral === undefined && po.nCajas === 1 && po.dueño === 'Muerto');
    comprueba('un tercero se lo lleva cerrado', dep.recoge(k.id, ladron, 2000).ok && k.ubicacion.tipo === 'nave' && k.ubicacion.token === 'tL');
    comprueba('el GPS se apaga: el dueño solo sabe que se lo han llevado', dep.paraDueño(k).estado === 'robado' && dep.paraDueño(k).x === undefined);
    comprueba('lo cuenta como ajeno (la aduana lo huele)', dep.ajenos('tL').length === 1 && dep.ajenos('tM').length === 0);
    comprueba('no se lo puede llevar otro mientras lo lleva', dep.recoge(k.id, { token: 'tX' }).motivo === 'ya_no_esta');
    // La vida no corre a bordo.
    const vida = k.restanteMs;
    dep.tick(60000);
    comprueba('la vida no corre mientras lo llevan', k.restanteMs === vida);
    // Claves
    for (let i = 0; i < INTENTOS_CLAVE - 1; i++) dep.abre(k.id, 'tL', '0000-AA', 3000 + i);
    let ab = dep.abre(k.id, 'tL', '0000-AA', 3100);
    comprueba('una clave mala no abre', !ab.ok && ab.motivo === 'clave_mal' && ab.quedan === 0, JSON.stringify(ab));
    ab = dep.abre(k.id, 'tL', k.clave, 3200);
    comprueba('tras ' + INTENTOS_CLAVE + ' intentos se bloquea, aunque sea la buena', !ab.ok && ab.motivo === 'demasiados_intentos');
    ab = dep.abre(k.id, 'tL', k.clave.toLowerCase().replace('-', ' '), 3200 + 11 * 60000);
    comprueba('pasado el rato, la buena abre (sin mirar mayusculas ni guiones)', ab.ok && dep.puedeAbrir(k, 'tL'));
    // Nada se anida: muere el ladron con el contenedor.
    ladron.cargoHold = { Feldespato: 5 };
    const sueltos = dep.sueltaTodos('tL', { systemId: 'Amamake', x: 0, y: 0, z: 0 }, 4000);
    const suyo = dep.creaAlMorir(ladron, [], { systemId: 'Amamake', x: 0, y: 0, z: 0 }, 4000, azarCon(9));
    comprueba('muere el ladron: el ajeno cae por su cuenta, con su dueño y su clave', sueltos.length === 1 && sueltos[0].dueño === 'tM'
        && sueltos[0].ubicacion.tipo === 'espacio' && sueltos[0].ubicacion.systemId === 'Amamake');
    comprueba('...y otro con la carga del ladron', suyo && suyo.dueño === 'tL' && suyo.mineral.Feldespato === 5 && suyo.id !== k.id);
    comprueba('el GPS del dueño vuelve a emitir', dep.paraDueño(k).estado === 'flotando' && dep.paraDueño(k).sistema === 'Amamake');
    // El dueño saca lo que quiere y le cabe.
    muerto.cargoHold = {};
    muerto.cargoCapacity = 30 * 25;   // 30 unidades de mineral
    comprueba('el dueño no saca mas de lo que hay', dep.sacaMineral(k.id, muerto, { Feldespato: 41 }).motivo === 'no_hay');
    comprueba('ni lo que no le cabe', dep.sacaMineral(k.id, muerto, { Feldespato: 31 }).motivo === 'no_cabe');
    comprueba('ni cantidades raras', dep.sacaMineral(k.id, muerto, { Feldespato: -3 }).motivo === 'pedido_invalido'
        && dep.sacaMineral(k.id, muerto, { Feldespato: 1.5 }).motivo === 'pedido_invalido');
    let s1 = dep.sacaMineral(k.id, muerto, { Piroxeno: 10, Feldespato: 20 });
    comprueba('elige: los 10 de Piroxeno y 20 de Feldespato', s1.ok && muerto.cargoHold.Piroxeno === 10 && muerto.cargoHold.Feldespato === 20
        && k.mineral.Feldespato === 20 && !k.mineral.Piroxeno && !s1.vacio);
    // Reinicio: lo que flota sigue ahi.
    const dep2 = new Deposito(archivo);
    dep2.carga();
    comprueba('sobrevive a un reinicio', dep2.get(k.id) && dep2.get(k.id).mineral.Feldespato === 20 && dep2.get(suyo.id));
    // El ladron (con la clave) se lleva el resto; vacio desaparece.
    ladron.cargoHold = {}; ladron.cargoCapacity = 5000;
    s1 = dep.sacaMineral(k.id, ladron, { Feldespato: 20 });
    comprueba('con la clave, el ladron saca como el dueño', s1.ok && ladron.cargoHold.Feldespato === 20 && !s1.vacio);
    s1 = dep.quitaCaja(k.id, caja1.id, 'Ladron');
    comprueba('vacio, desaparece en el acto', s1.ok && s1.vacio && !dep.get(k.id));
    // Soltar y caducar.
    const r3 = dep.recoge(suyo.id, { token: 'tQ', name: 'Q' }, 5000);
    suyo.restanteMs = 1000;
    const s2 = dep.suelta(suyo.id, { token: 'tQ' }, { systemId: 'Jita', x: 5, y: 5, z: 5 }, 6000);
    comprueba('al soltarlo le quedan al menos 30 minutos', r3.ok && s2.ok && suyo.restanteMs === VIDA_MIN_SOLTAR_MS);
    comprueba('solo lo suelta quien lo lleva', dep.suelta(suyo.id, { token: 'tQ' }, pos).motivo === 'no_lo_llevas');
    const cad = dep.tick(VIDA_MIN_SOLTAR_MS + 1);
    comprueba('y flotando caduca', cad.length === 1 && cad[0].id === suyo.id && !dep.get(suyo.id));
    comprueba('la vida entera son dos horas', VIDA_MS === 2 * 3600 * 1000);
}

console.log('--- La aduana ---');
{
    const Cont = require('../contenedores');
    Cont.arranca({ ships: new Map(), wss: { clients: [] }, createShip: (id, name, sys) => ({ id, name, systemId: sys }),
        SOLAR_SYSTEMS: { Jita: { security: 1.0 }, Amamake: { security: 0.4 } } });
    const ladron = { token: 'tAduana', name: 'Aduana', systemId: 'Jita' };
    comprueba('sin nada ajeno, el mercado atiende', Cont.bloqueoMercado(ladron) === '');
    const k = Cont.deposito.creaAlMorir({ token: 'tDueña', name: 'Dueña', cargoHold: { Feldespato: 3 } }, [], { systemId: 'Jita', x: 0, y: 0, z: 0 });
    Cont.deposito.recoge(k.id, ladron);
    comprueba('con un contenedor ajeno, en Jita no', /dudosa procedencia/.test(Cont.bloqueoMercado(ladron)), Cont.bloqueoMercado(ladron));
    ladron.systemId = 'Amamake';
    comprueba('en Amamake (sin ley), si', Cont.bloqueoMercado(ladron) === '' && Cont.refugio('Amamake') && !Cont.refugio('Jita'));
    comprueba('el propio a bordo no estorba', Cont.bloqueoMercado({ token: 'tDueña', systemId: 'Jita' }) === '');
}

console.log('--- La escolta ---');
{
    const tab = new Tablon(path.join(process.env.NAVES_DATA, 'escoltas_prueba.json'));
    const k1 = Cajas.crea({ producto: 'nucleos', token: 'tMer' }, { tipo: 'bodega', token: 'tMer', x: 0, y: 0, z: 0 });
    const k2 = Cajas.crea({ producto: 'herramientas', token: 'tMer' }, { tipo: 'bodega', token: 'tMer', x: 1, y: 0, z: 0 });
    const antes = cargaDe([k1, k2], { Feldespato: 100 });
    comprueba('la carga se valora: cajas y mineral', antes.valor === k1.valor + k2.valor + 100 * 8, antes.valor);
    comprueba('llega toda: fraccion 1', fraccion(antes, cargaDe([k1, k2], { Feldespato: 100 })) === 1);
    comprueba('lo comprado por el camino no suma', fraccion(antes, cargaDe([k1, k2], { Feldespato: 500, Corindón: 50 })) === 1);
    const f = fraccion(antes, cargaDe([k2], { Feldespato: 100 }));
    comprueba('sin la caja de nucleos, la parte que vale el resto', Math.abs(f - (k2.valor + 800) / antes.valor) < 1e-9, f.toFixed(3));
    const mer = { token: 'tMer', name: 'Mercante', credits: 3000, systemId: 'Jita' };
    const esc = { token: 'tEsc', name: 'Escolta' };
    const dest = { id: 'P1', nombre: 'Granja Sur', sistema: 'Jita' };
    comprueba('sin carga no se publica', tab.publica(mer, { destino: dest, pago: 1000 }, cargaDe([], {})).motivo === 'sin_carga');
    comprueba('un pago raro no vale', tab.publica(mer, { destino: dest, pago: 10.5 }, antes).motivo === 'pago_invalido'
        && tab.publica(mer, { destino: dest, pago: 50 }, antes).motivo === 'pago_invalido');
    comprueba('mas de lo que tiene, no', tab.publica(mer, { destino: dest, pago: 9000 }, antes).motivo === 'sin_creditos');
    let p = tab.publica(mer, { destino: dest, pago: 2000 }, antes);
    comprueba('publica: la garantia sale de su cuenta', p.ok && mer.credits === 1000);
    comprueba('una sola a la vez', tab.publica(mer, { destino: dest, pago: 300 }, antes).motivo === 'ya_tienes');
    comprueba('no se escolta a si mismo', tab.acepta(p.escolta.id, mer, antes).motivo === 'tu_mismo');
    const a = tab.acepta(p.escolta.id, esc, antes);
    comprueba('el escolta acepta', a.ok && a.escolta.estado === 'en_curso' && a.escolta.escoltaNombre === 'Escolta');
    comprueba('y no puede escoltar a dos a la vez', tab.acepta('nada', esc, antes).motivo === 'ya_no_esta');
    let cz = tab.cierra(p.escolta.id, 'llegada', { escoltaCerca: true, fraccionLlega: 0.5 });
    comprueba('llega con la mitad: el escolta cobra la mitad, el resto vuelve', cz.ok && cz.pagoEscolta === 1000 && cz.devolucion === 1000
        && cz.escolta.estado === 'cumplida');
    comprueba('no se cierra dos veces', !tab.cierra(p.escolta.id, 'llegada', { escoltaCerca: true, fraccionLlega: 1 }).ok);
    const casos = [
        ['llegada', { escoltaCerca: false, fraccionLlega: 1 }, 0, 'el escolta no estaba: no cobra'],
        ['muerte', {}, 0, 'el mercante muere: no cobra'],
        ['abandono', {}, 0, 'el escolta abandona: no cobra'],
        ['cancela', {}, 600, 'el mercante cancela en marcha: el escolta se lleva el 30 %'],
        ['plazo', {}, 0, 'sin plazo: no cobra'],
        ['llegada', { escoltaCerca: true, fraccionLlega: 1 }, 2000, 'llega entera con el escolta al lado: todo'],
    ];
    for (const [motivo, datos, espera, nombre] of casos) {
        mer.credits = 5000;
        const q = tab.publica(mer, { destino: dest, pago: 2000 }, antes);
        tab.acepta(q.escolta.id, esc, antes);
        const z = tab.cierra(q.escolta.id, motivo, datos);
        comprueba(nombre, z.ok && z.pagoEscolta === espera && z.devolucion === 2000 - espera, z.pagoEscolta + '/' + z.devolucion);
    }
    mer.credits = 5000;
    const q = tab.publica(mer, { destino: dest, pago: 2000 }, antes);
    const z = tab.cierra(q.escolta.id, 'retirada');
    comprueba('retirarla sin escolta devuelve todo', z.ok && z.devolucion === 2000 && z.escolta.estado === 'retirada');
    const tab2 = new Tablon(tab.archivo);
    tab2.carga();
    comprueba('sobrevive a un reinicio', tab2.get(p.escolta.id) && tab2.get(p.escolta.id).pagado === 1000);
    const vista = tab.paraCliente(tab.get(p.escolta.id), 'tEsc');
    comprueba('lo que ve el cliente no lleva tokens', !JSON.stringify(vista).includes('tMer') && vista.escolto && !vista.mio);
}

console.log('--- Las noticias ---');
{
    const est = { frases: [] };
    const t1 = Director.redactaGrupo('convoy_fin', { pilotos: ['Ana', 'Beto'], destino: 'Granja Sur', sistema: 'Jita', creditos: 9000 }, est, azarCon(1));
    comprueba('el director nombra a los participantes', /Ana y Beto/.test(t1) && /Granja Sur/.test(t1), t1);
    const t2 = Director.redactaGrupo('convoy_fin', { pilotos: ['Ana', 'Beto'], destino: 'Granja Sur', sistema: 'Jita', creditos: 9000 }, est, azarCon(1));
    comprueba('y no repite la misma frase seguida', t1 !== t2, t2);
    comprueba('tres nombres: "A, B y C"', Director.listaNombres(['A', 'B', 'C']) === 'A, B y C');
    for (const tipo of Object.keys(Director.GRUPO_NUCLEOS)) {
        const t = Director.redactaGrupo(tipo, { pilotos: ['Ana', 'Beto'], mercante: 'Ana', escolta: 'Beto', destino: 'X', planeta: 'P', sistema: 'Jita' }, est);
        comprueba('noticia de ' + tipo + ' sin huecos', t && !/\{\w+\}/.test(t), t);
    }
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
