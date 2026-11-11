'use strict';

// Los guardias de fuera de las bases del desierto (base_ia.js), sin servidor:
//
//     node server/tests/base_ia.js
//
// Que ven de frente y no por la espalda; que una caja o una loma los tapan;
// que un tiro los pone a buscar y la base entra en alarma; que el que ve
// caer a un compañero sale a buscar; que disparan y aciertan a veces; que la
// patrulla recorre su ruta sin meterse en las cajas; y la cabeza.

const BaseIA = require('../base_ia.js');
const Bases = require('../bases.js');
const Armas = require('../armas_mano.js');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}

function azarFijo(semilla) {
    let s = semilla >>> 0;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}

/** Una base de juguete: un guardia (o los que se pidan) y las cajas que se den. */
function deJuguete(guardias, solidos = [], suelo = () => 0) {
    const plano = { radio: 200, piezas: [], guardias };
    const inst = BaseIA.crea({ id: 'b', muertos: [] }, plano, suelo);
    inst.solidos = solidos;
    return inst;
}

const g0 = (extra = {}) => Object.assign({ id: 'g0', tipo: 'centinela', x: 0, y: 0, z: 0, atuendo: 'X', arma: 'rifle_pulsos', mira: 0 }, extra);

// --- Ver ---
{
    // mira = 0: mira a +z
    const inst = deJuguete([g0()]);
    const t0 = 1e6;
    BaseIA.tick(inst, [{ id: 'p', x: 0, y: 0, z: 40, moviendose: true }], 0.1, t0, azarFijo(1));
    comprueba('ve a quien tiene delante a 40 m', BaseIA.vivos(inst)[0].estado === 'ataque');
    comprueba('y la base entra en alarma', BaseIA.enAlarma(inst, t0));
}
{
    const inst = deJuguete([g0()]);
    BaseIA.tick(inst, [{ id: 'p', x: 0, y: 0, z: -40, moviendose: true }], 0.1, 1e6, azarFijo(1));
    comprueba('no ve a quien tiene a la espalda', BaseIA.vivos(inst)[0].estado !== 'ataque');
}
{
    const inst = deJuguete([g0()]);
    BaseIA.tick(inst, [{ id: 'p', x: 0, y: 0, z: 130, moviendose: true }], 0.1, 1e6, azarFijo(1));
    comprueba('un centinela no ve a 130 m', BaseIA.vivos(inst)[0].estado !== 'ataque');
    const f = deJuguete([g0({ tipo: 'francotirador', arma: 'rifle_precision', y: 10 })]);
    BaseIA.tick(f, [{ id: 'p', x: 0, y: 0, z: 200, moviendose: true }], 0.1, 1e6, azarFijo(1));
    comprueba('un francotirador si ve a 200 m', BaseIA.vivos(f)[0].estado === 'ataque');
}
{
    // Una caja de 4 m de alto en medio
    const inst = deJuguete([g0()], [[0, 2, 20, 6, 4, 1]]);
    BaseIA.tick(inst, [{ id: 'p', x: 0, y: 0, z: 40, moviendose: true }], 0.1, 1e6, azarFijo(1));
    comprueba('una caja lo tapa', BaseIA.vivos(inst)[0].estado !== 'ataque');
}
{
    // Una loma de 12 m a mitad de camino
    const loma = (x, z) => 12 * Math.exp(-((z - 50) ** 2) / 60);
    const inst = deJuguete([g0()], [], loma);
    BaseIA.tick(inst, [{ id: 'p', x: 0, y: 0, z: 100, moviendose: true }], 0.1, 1e6, azarFijo(1));
    comprueba('una loma lo tapa', BaseIA.vivos(inst)[0].estado !== 'ataque');
    const vis = BaseIA.aLaVista(inst, { x: 0, y: 1.6, z: 0 }, { x: 0, y: 1.2, z: 30 });
    comprueba('y antes de la loma si se ve', vis);
}

// --- Oir un tiro ---
{
    const inst = deJuguete([g0(), g0({ id: 'g1', x: 200, z: 0 })]);
    const suc = [];
    BaseIA.ruido(inst, 0, 0, 100, 'pistola_ligera', 1e6, azarFijo(2), suc);
    const [a, b] = BaseIA.vivos(inst);
    comprueba('un tiro a 100 m pone a buscar', a.estado === 'busqueda');
    comprueba('al que esta a 220 m no le llega', b.estado !== 'busqueda');
    comprueba('y suena la alarma', suc.some((s) => s.que === 'alarma') && BaseIA.enAlarma(inst, 1e6));
    comprueba('el que no oyo nada queda en alarma', b.estado === 'alarma');
    const inst2 = deJuguete([g0({ x: 200 })]);
    BaseIA.ruido(inst2, 0, 0, 100, 'rifle_precision', 1e6, azarFijo(2));
    comprueba('el rifle de precision se oye a 220 m', BaseIA.vivos(inst2)[0].estado === 'busqueda');
}
{
    // Busqueda: avanza a saltos hacia el tiro
    const inst = deJuguete([g0({ tipo: 'patrulla' })]);
    BaseIA.ruido(inst, 0, 0, 60, 'blaster', 1e6, azarFijo(3));
    let t = 1e6;
    const rnd = azarFijo(4);
    for (let i = 0; i < 220; i++) { t += 100; BaseIA.tick(inst, [], 0.1, t, rnd); }
    const g = BaseIA.vivos(inst)[0];
    comprueba('buscando se acerca a donde sono el tiro', g.z > 30, 'z=' + g.z.toFixed(1));
}

// --- Caer ---
{
    const inst = deJuguete([g0(), g0({ id: 'g1', x: 10, z: 0, mira: -Math.PI / 2 })]);
    const suc = [];
    const r = BaseIA.dana(inst, 'g0', 500, { x: 0, y: 0, z: 300 }, 1e6, azarFijo(5), suc);
    comprueba('un tiro de 500 lo tumba', r.muerto && BaseIA.vivos(inst).length === 1);
    comprueba('deja una bolsa con botin', r.bolsa && r.bolsa.cosas.length > 0 && inst.bolsas.length === 1);
    comprueba('el que lo ve caer sale a buscar', BaseIA.vivos(inst)[0].estado === 'busqueda');
    comprueba('alarma al caer', suc.some((s) => s.que === 'alarma'));
    const otra = BaseIA.crea({ id: 'b', muertos: ['g0'] }, { radio: 200, piezas: [], guardias: [g0(), g0({ id: 'g1' })] }, () => 0);
    comprueba('los muertos guardados no se levantan', BaseIA.vivos(otra).length === 1);
}

// --- Disparar ---
{
    const inst = deJuguete([g0()]);
    const rnd = azarFijo(7);
    let t = 1e6, tiros = 0, aciertos = 0;
    for (let i = 0; i < 400; i++) {
        t += 100;
        const r = BaseIA.tick(inst, [{ id: 'p', x: 0, y: 0, z: 30, moviendose: false }], 0.1, t, rnd);
        for (const d of r.disparos) { tiros++; if (d.que === 'persona' && d.id === 'p') aciertos++; }
    }
    comprueba('dispara', tiros >= 10, tiros + ' tiros en 40 s');
    comprueba('y acierta algunos, no todos', aciertos > 0 && aciertos < tiros, aciertos + '/' + tiros);
}
{
    // Fuera de su alcance un centinela fijo (en una torre) no dispara
    const inst = deJuguete([g0({ y: 8, arma: 'pistola_ligera' })]);
    let t = 1e6, tiros = 0;
    const rnd = azarFijo(8);
    for (let i = 0; i < 100; i++) {
        t += 100;
        tiros += BaseIA.tick(inst, [{ id: 'p', x: 0, y: 0, z: 100, moviendose: true }], 0.1, t, rnd).disparos.length;
    }
    comprueba('la pistola no llega a 100 m', tiros === 0);
}

// --- Patrulla ---
{
    const plano = Bases.genera(4242);
    const inst = BaseIA.crea({ id: 'b', muertos: [] }, plano, () => 0);
    const pat = BaseIA.vivos(inst).filter((g) => g.tipo === 'patrulla');
    const antes = pat.map((g) => [g.x, g.z]);
    let t = Date.now();
    const rnd = azarFijo(9);
    let dentro = 0;
    for (let i = 0; i < 600; i++) {
        t += 100;
        BaseIA.tick(inst, [], 0.1, t, rnd);
        for (const g of pat) if (!Bases.puntoLibre(inst.solidos, g.x, g.z, 0.1)) dentro++;
    }
    const movidas = pat.filter((g, k) => Math.hypot(g.x - antes[k][0], g.z - antes[k][1]) > 2).length;
    comprueba('las patrullas se mueven', pat.length > 0 && movidas >= Math.ceil(pat.length / 2), movidas + '/' + pat.length);
    comprueba('sin meterse en las cajas', dentro === 0, dentro + ' pasos dentro');
}

// --- Alarma que se apaga ---
{
    const inst = deJuguete([g0({ tipo: 'patrulla', ruta: [[0, 0], [0, 20]] })]);
    BaseIA.ruido(inst, 0, 0, 30, 'blaster', 1e6, azarFijo(3));
    let t = 1e6, calma = false;
    const rnd = azarFijo(10);
    for (let i = 0; i < (BaseIA.ALARMA_MS / 100) + 50; i++) {
        t += 100;
        if (BaseIA.tick(inst, [], 0.1, t, rnd).sucesos.some((s) => s.que === 'calma')) calma = true;
    }
    const g = BaseIA.vivos(inst)[0];
    comprueba('la alarma se apaga sola', calma && !BaseIA.enAlarma(inst, t));
    comprueba('y la patrulla vuelve a lo suyo', g.estado === 'patrulla' || g.estado === 'reposo', g.estado);
}

// --- Impacto: cabeza, relieve ---
{
    const inst = deJuguete([]);
    const o = { x: 0, y: 1.6, z: 0 };
    const cab = BaseIA.impacto(inst, o, Armas.normaliza({ x: 0, y: 0.05, z: 50 }), 450, [{ id: 'p', x: 0, y: 0, z: 50 }]);
    comprueba('a la cabeza', cab.que === 'persona' && cab.cabeza === true);
    const pecho = BaseIA.impacto(inst, o, Armas.normaliza({ x: 0, y: -0.4, z: 50 }), 450, [{ id: 'p', x: 0, y: 0, z: 50 }]);
    comprueba('al pecho no es cabeza', pecho.que === 'persona' && !pecho.cabeza);
    const loma = deJuguete([], [], (x, z) => (z > 30 && z < 45 ? 5 : 0));
    const r = BaseIA.impacto(loma, o, { x: 0, y: 0, z: 1 }, 450, [{ id: 'p', x: 0, y: 0, z: 50 }]);
    comprueba('el relieve para el tiro', r.que === 'suelo' && r.t > 29 && r.t < 31, 't=' + r.t.toFixed(2));
    const enEstacion = Armas.impacto(o, Armas.normaliza({ x: 0, y: 0.05, z: 50 }), 450, [], [{ id: 'p', x: 0, y: 0, z: 50 }]);
    comprueba('Armas.impacto tambien dice la cabeza', enEstacion.cabeza === true);
}

// --- El rifle de precision ---
{
    const r = Armas.ARMAS.rifle_precision;
    comprueba('rifle de precision: daño 95, cadencia 1,4, cargador 5, alcance 450, recarga 3',
        r && r.dano === 95 && r.cadencia === 1.4 && r.cargador === 5 && r.alcance === 450 && r.recarga === 3);
    comprueba('casi sin dispersion apuntando y mucha desde la cadera',
        Armas.dispersionDe(r, true) < 0.002 && Armas.dispersionDe(r, false) > 0.05);
}

console.log(fallos ? '\n' + fallos + ' FALLOS' : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
