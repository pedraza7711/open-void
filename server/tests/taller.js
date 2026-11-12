/**
 * TALLER DE FABRICACION
 *
 *     node server/tests/taller.js
 *
 * Que la calidad salga de los lotes, que experimentar haga lo que enseña,
 * que nada se fabrique sin gastar sus ingredientes (ni dos veces con los
 * mismos), y que una pieza montada mejore la nave y se gaste.
 */

const path = require('path');
const os = require('os');
const fs = require('fs');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'taller-'));
process.env.NAVES_TALLER_SERIE_S = '10';

const Lotes = require('../lotes.js');
const Cajas = require('../cajas.js');
const Taller = require('../taller.js');
const Modulos = require('../modulos.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

// Lotes inventados con atributos fijos: se escribe el registro y se recarga.
const LB = { pur: 900, dur: 900, con: 900, ene: 900, est: 900 };
const LM = { pur: 100, dur: 100, con: 100, ene: 100, est: 100 };
fs.writeFileSync(path.join(process.env.NAVES_DATA, 'lotes.json'), JSON.stringify({ version: 1, lotes: {
    BUENO: { id: 'BUENO', clase: 'Feldespato', nombre: 'Bueno', attr: LB, muere: Date.now() + 1e9, reservas: 1e6, gastado: 0 },
    MALO: { id: 'MALO', clase: 'Feldespato', nombre: 'Malo', attr: LM, muere: Date.now() + 1e9, reservas: 1e6, gastado: 0 },
    CRIS: { id: 'CRIS', clase: 'Cristal Abisal', nombre: 'Cris', attr: LB, muere: Date.now() + 1e9, reservas: 1e6, gastado: 0 },
    SCOR: { id: 'SCOR', clase: 'Corindón', nombre: 'Scor', attr: LB, muere: Date.now() + 1e9, reservas: 1e6, gastado: 0 },
} }));
Lotes.carga();

function nave() {
    return { name: 'Pedraza', token: 'tok', credits: 50000, modulos: {}, shield: 100, armor: 100,
        maxShield: 100, maxArmor: 100, cargoHold: {} };
}
function casa() {
    return { id: 'casa1', almacen: { Feldespato: 40, 'Cristal Abisal': 20, Corindón: 30 },
        lotes: { Feldespato: { BUENO: 20, MALO: 20 }, 'Cristal Abisal': { CRIS: 20 }, Corindón: { SCOR: 30 } } };
}
const fijo = (v) => () => v;

console.log('\nCalidad desde los lotes');
{
    const s = nave(), c = casa();
    const ops = Taller.opciones(s, c, 'comp_placa')[0];
    comprueba('el almacén da una opción por lote', ops.filter((o) => o.clase === 'Feldespato').length === 2, ops.map((o) => o.id).join(', '));
    let r = Taller.empieza(s, c, 'comp_placa', ['alm|Feldespato|BUENO']);
    comprueba('empezar con el lote bueno', r.ok, JSON.stringify(r.proto && r.proto.stats));
    comprueba('calidad alta', r.proto.stats.dur.base === 0.9);
    comprueba('se gastan los ingredientes', c.almacen.Feldespato === 30 && c.lotes.Feldespato.BUENO === 10);
    comprueba('no se puede empezar otro', Taller.empieza(s, c, 'comp_placa', []).motivo === 'ya_hay_prototipo');
    Taller.termina(s, false);
    r = Taller.empieza(s, c, 'comp_placa', ['alm|Feldespato|MALO']);
    comprueba('con el malo, calidad baja', r.proto.stats.dur.base === 0.1);
    Taller.abandona(s);
    comprueba('sin mineral no se fabrica', Taller.empieza(s, { id: 'x', almacen: {}, lotes: {} }, 'comp_placa', []).motivo === 'faltan_ingredientes');
}

console.log('\nExperimentar');
{
    const s = nave(), c = casa();
    Taller.empieza(s, c, 'comp_placa', ['alm|Feldespato|BUENO']);
    const pr = Taller.probabilidades(s.taller.proto, 'dur');
    comprueba('las probabilidades se ven antes', pr.exito > 0.5 && pr.critico === 0.02, JSON.stringify(pr));
    let r = Taller.experimenta(s, 'dur', fijo(0.5));
    comprueba('éxito suma 0,02', r.resultado === 'exito' && s.taller.proto.stats.dur.mejora === 0.02);
    r = Taller.experimenta(s, 'dur', fijo(0.99));
    comprueba('fallo resta 0,01', r.resultado === 'fallo' && s.taller.proto.stats.dur.mejora === 0.01);
    r = Taller.experimenta(s, 'est', fijo(0.001));
    comprueba('el crítico rompe el prototipo', r.resultado === 'roto' && !s.taller.proto);
    Taller.empieza(s, c, 'comp_placa', ['alm|Feldespato|BUENO']);
    const puntos = s.taller.proto.puntos;
    for (let i = 0; i < 20; i++) Taller.experimenta(s, 'dur', fijo(0.5));
    comprueba('no se pasa de los puntos', s.taller.proto.usados === puntos, puntos + ' puntos');
    comprueba('tope de mejora', s.taller.proto.stats.dur.mejora <= 0.2);
    const t = Taller.termina(s, true, 'Placa buena');
    comprueba('sale el componente', t.ok && t.item.tipo === 'comp' && t.item.attr.dur > 900, JSON.stringify(t.item.stats));
    comprueba('se fija el plano', t.fijado && s.taller.fijados.length === 1);
}

console.log('\nPiezas y serie');
{
    const s = nave(), c = casa();
    // Componentes: 3 placas buenas.
    for (let i = 0; i < 3; i++) { Taller.empieza(s, c, 'comp_placa', ['alm|Feldespato|BUENO', ]); Taller.termina(s, false); }
    comprueba('el blindaje no se sabe al principio', Taller.empieza(s, c, 'pz_blindaje', []).motivo === 'no_sabes_ese_plano');
    comprueba('aprender el plano', Taller.aprende(s, 'pz_blindaje').ok);
    const r = Taller.empieza(s, c, 'pz_blindaje', []);
    comprueba('pieza con componentes', r.ok, JSON.stringify(r.proto && r.proto.stats));
    comprueba('se gastan las placas', s.taller.inv.filter((x) => x.plano === 'comp_placa').length === 0);
    const t = Taller.termina(s, false);
    const p = t.item;
    comprueba('pieza con extra', p.tipo === 'pieza' && p.extra > 1, 'extra ' + p.extra + ' aguante ' + (p.aguanteMax / 3600).toFixed(1) + ' h');
    Modulos.aplica(s);
    const antes = s.maxArmor;
    Taller.monta(s, p.id);
    Modulos.aplica(s);
    comprueba('montada mejora la nave', s.maxArmor > antes, antes + ' → ' + s.maxArmor);
    Modulos.aplica(s);
    comprueba('aplicar dos veces no suma dos veces', s.maxArmor === antes + 50 * p.extra);
    // Con la clase de nave encima (naves.js): la pieza no se pierde.
    const Naves = require('../naves.js');
    const conClase = Object.assign({}, s, { shipModel: 'scout' });
    Naves.aplica(conClase);
    const sinPieza = Object.assign({}, s, { shipModel: 'scout', taller: { inv: [] } });
    Naves.aplica(sinPieza);
    comprueba('con la clase de nave, la pieza sigue sumando', Math.abs(conClase.maxArmor - sinPieza.maxArmor - 50 * p.extra) < 1e-6,
        sinPieza.maxArmor + ' → ' + conClase.maxArmor);
    const cambios = Taller.desgasta(s, { blindaje: p.aguanteMax * 0.8 });
    comprueba('bajo el 25 % avisa', cambios.length === 1 && cambios[0].a === 'baja');
    Modulos.aplica(s);
    comprueba('y rinde menos', s.maxArmor < antes + 50 * p.extra);
    Taller.desgasta(s, { blindaje: p.aguanteMax });
    Modulos.aplica(s);
    comprueba('averiada no da nada', s.maxArmor === antes);
    // Reparar: necesita un componente.
    comprueba('reparar sin componentes no', Taller.repara(s, p.id).motivo === 'sin_componentes');
    Taller.empieza(s, c, 'comp_placa', ['alm|Feldespato|MALO']); Taller.termina(s, false);
    const rp = Taller.repara(s, p.id);
    comprueba('reparar pierde un 10 %', rp.ok && p.aguanteMax === Math.round(Math.round((4 + 16 * p.stats.aguante) * 3600) * 0.9) && p.aguante === p.aguanteMax);
    // Serie con el fijado de una placa.
    Taller.empieza(s, c, 'comp_placa', ['alm|Feldespato|BUENO']);
    const f = Taller.termina(s, true).fijado;
    const ahora = Date.now();
    const se = Taller.serie(s, c, f.id, 2, ['alm|Corindón|SCOR'], ahora);
    comprueba('en serie', se.ok && se.hechos === 2 && s.taller.cola.length === 2);
    comprueba('nada sale antes de tiempo', Taller.avanza(s, ahora + 5000).length === 0);
    const hechos = Taller.avanza(s, ahora + 25000);
    comprueba('salen a su hora', hechos.length === 2);
    comprueba('en serie 0,05 menos', Math.abs(hechos[0].stats.dur - (0.9 - 0.05)) < 1e-9, JSON.stringify(hechos[0].stats));
}

console.log('\nCajas refinadas');
{
    const s = nave(), c = { id: 'casa2', almacen: {}, lotes: {} };
    for (let i = 0; i < 2; i++) {
        Cajas.crea({ producto: 'ref_feldespato', token: 'tok', attr: { pur: 990, dur: 800, con: 100, ene: 100, est: 700 }, lote: 'BUENO' },
            { tipo: 'casa', token: 'tok', casaId: 'casa2' });
    }
    const ops = Taller.opciones(s, c, 'comp_placa')[0];
    comprueba('las cajas son una opción', ops.length === 1 && ops[0].tipo === 'caja' && ops[0].disponible === 10);
    const r = Taller.empieza(s, c, 'comp_placa', [ops[0].id]);
    comprueba('fabricar con cajas', r.ok && r.proto.stats.dur.base > 0.8);
    comprueba('las cajas se consumen', Cajas.enCasa('casa2').length === 0);
}

console.log('\nConsumibles');
{
    const s = nave(), c = casa();
    c.almacen['Calamar Abisal'] = 10;
    Taller.empieza(s, c, 'comp_filtro', ['alm|Cristal Abisal|CRIS']); Taller.termina(s, false);
    const r = Taller.empieza(s, c, 'cons_botiquin', []);
    comprueba('botiquín con pescado del común', r.ok);
    const t = Taller.termina(s, false);
    comprueba('salen a la mochila', t.item.tipo === 'cons' && t.item.objeto === 'botiquin' && t.item.n >= 1, t.item.n + ' botiquines');
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
