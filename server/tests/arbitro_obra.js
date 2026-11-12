'use strict';

// ============================================================
//  EL ARBITRO DE LA OBRA (la casa hecha a mano, vivienda_obra.js)
//
//      node server/tests/arbitro_obra.js            (todo)
//      node server/tests/arbitro_obra.js --rapido   (menos semillas)
//
//  Un banco ADVERSARIAL: no comprueba que cada regla haga lo que dice, sino
//  que intenta romper el sistema como lo intentaria un jugador con ganas, y
//  vigila que despues de cada golpe sigan siendo ciertas las cosas que no
//  pueden dejar de serlo:
//
//    ENTRADAS HOSTILES  basura en cada campo (tipos raros, NaN, infinitos,
//                       '__proto__', cadenas, objetos): nunca revienta y un
//                       rechazo no toca nada (ni piezas ni material).
//    INVARIANTES        tras miles de pasos al azar (poner, mover, quitar):
//                       una pieza por ranura, todas dentro de la zona
//                       allanada, ninguna en el aire, ninguna libre que
//                       atraviese otra, nada encima de la casa hecha ni del
//                       almacen, ni del hueco de una escalera.
//    CONSERVACION       el material nunca aparece de la nada: poner y quitar
//                       en bucle solo pierde, lo devuelto es del mismo lote
//                       que lo pagado y el almacen no pasa de su capacidad.
//    PERMISOS           un extraño no construye; un invitado no quita, no
//                       desmonta, no paga con el almacen ajeno; una llave
//                       quitada deja de valer.
//    MUEBLES Y OBRA     un mueble no atraviesa una pared levantada; en la
//                       parcela vacia, lo "de interior" va bajo techo y no
//                       en mitad del campo; cambiar de estilo no deja cosas
//                       encerradas ni a la intemperie.
//    COSTE              validar y quitar con la parcela llena sigue siendo
//                       barato (el servidor lo hace por cada clic).
//
//  Cada prueba dice OK o MAL con su numero y al final un veredicto. Sale con
//  1 si hay algun MAL.
// ============================================================

const fs = require('fs');
const os = require('os');
const path = require('path');

process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_arbitro_obra_'));
process.env.NAVES_DECO_SIN_CERCANIA = '1';

const Ajustes = require('../ajustes');
const Viviendas = require('../viviendas');
const Obra = require('../vivienda_obra');
const Deco = require('../decoracion');
const Almacen = require('../almacen');
const Lotes = require('../lotes');

const RAPIDO = process.argv.includes('--rapido');
const SEMILLAS = RAPIDO ? 6 : 30;
const PASOS = RAPIDO ? 400 : 900;

let fallos = 0;
function comprueba(grupo, nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  [' + grupo + '] ' + nombre + (detalle ? '   ' + detalle : ''));
}

function mulberry32(a) {
    return function () {
        a |= 0; a = (a + 0x6D2B79F5) | 0;
        let t = Math.imul(a ^ (a >>> 15), 1 | a);
        t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}
const elige = (rnd, l) => l[Math.floor(rnd() * l.length)];
const total = (m) => Object.values(m || {}).reduce((a, b) => a + (b || 0), 0);
const clon = (o) => JSON.parse(JSON.stringify(o));

const CAT = Obra.catalogoParaCliente();
const RICO = { Feldespato: 400, Corindón: 200, Piroxeno: 300, 'Cristal Abisal': 120, 'Sardina Estelar': 200 };

function casa(estilo = 'obra', almacen = RICO) {
    return { id: 'casa_arb', ownerToken: 'tok_d', ownerName: 'Dueno', planetId: 'p', nx: 0, ny: 1, nz: 0,
        platformRadius: 20, deckRadius: 7040, baseRadius: 7032, estilo, objetos: [], piezas: [], llaves: [],
        almacen: Object.assign({}, almacen), lotes: {} };
}
const dueno = () => ({ token: 'tok_d', name: 'Dueno', cargoHold: {}, isOnFoot: true });

// Una propuesta al azar, como las de un cliente cualquiera.
// Las de los kits de los pueblos (obra_kits.js) son casi todo el catalogo: se eligen una de
// cada cuatro veces, para que el azar siga probando suelos, paredes y escaleras.
const DE_VIVIENDA = CAT.piezas.filter((e) => e.kit === 'vivienda');
const DE_KITS = CAT.piezas.filter((e) => e.kit !== 'vivienda');
function propuesta(rnd) {
    const e = elige(rnd, DE_KITS.length && rnd() < 0.25 ? DE_KITS : DE_VIVIENDA);
    const p = rnd() < 0.55 ? 0 : (rnd() < 0.75 ? 1 : Math.floor(rnd() * 5));
    const d = { tipo: e.id, acabado: elige(rnd, ['madera', 'piedra', 'metal']), p };
    if (e.ranura === 'libre') {
        d.x = Math.round((rnd() - 0.5) * 40 * 100) / 100;
        d.z = Math.round((rnd() - 0.5) * 40 * 100) / 100;
        d.giro = rnd() * 7;
    } else {
        d.i = Math.floor(rnd() * 11) - 5;
        d.j = Math.floor(rnd() * 11) - 5;
        d.giro = elige(rnd, [0, Math.PI / 2, Math.PI, 3 * Math.PI / 2]);
        if (e.ranura === 'borde') d.lado = elige(rnd, ['x', 'z']);
    }
    return d;
}

// ------------------------------------------------------------
//  Invariantes de una casa
// ------------------------------------------------------------
function invariantes(c) {
    const malos = [];
    const piezas = c.piezas || [];
    // Una ranura, una pieza (contando las dos celdas de las escaleras).
    const vistas = new Map();
    for (const p of piezas) {
        if (p.r === 'l') continue;
        const e = Obra.deCatalogo(p.tipo);
        const celdas = p.r === 'v' ? Obra.celdasDe(p, e) : [[p.i, p.j]];
        for (const [i, j] of celdas) {
            const k = p.r + ':' + i + ':' + j + ':' + p.p;
            if (vistas.has(k)) malos.push('ranura repetida ' + k + ' (' + vistas.get(k) + ', ' + p.id + ')');
            vistas.set(k, p.id);
        }
    }
    // Ids unicos.
    if (new Set(piezas.map((p) => p.id)).size !== piezas.length) malos.push('ids repetidos');
    // Todo apoyado.
    const caen = Obra.sueltas(piezas);
    if (caen.length) malos.push('en el aire: ' + caen.slice(0, 3).join(','));
    // Cada pieza, valida contra las demas tal como esta.
    for (const p of piezas) {
        const resto = Object.assign({}, c, { piezas: piezas.filter((o) => o.id !== p.id) });
        const v = Obra.valida(resto, p);
        if (!v.ok) malos.push(p.id + ' ' + p.tipo + ' ya no valdria: ' + v.motivo + (v.con ? ' con ' + v.con : ''));
    }
    if (piezas.length > Ajustes.valor('obra_max_piezas')) malos.push('mas piezas que el maximo');
    // Cada mueble, en cualquier piso, sigue valiendo donde esta: con suelo, bajo techo si es
    // de dentro, sin atravesar la obra ni otro mueble, y a la misma altura.
    for (const o of (c.objetos || [])) {
        const v = Deco.valida(c, o.tipo, o.x, o.z, o.giro, o.id, Deco.pisoDe(o));
        if (!v.ok) malos.push('mueble ' + o.id + ' ' + o.tipo + ' (piso ' + Deco.pisoDe(o) + ') ya no valdria: ' + v.motivo + (v.con ? ' con ' + v.con : ''));
        else if (Math.abs(v.y - (o.y || 0)) > 1e-3) malos.push('mueble ' + o.id + ' flota o se hunde: y ' + o.y + ' -> ' + v.y);
    }
    return malos;
}

function casaDeDosPisos(c) {
    const F = [-1, 0, 1];
    const P = (d) => Obra.coloca(c, dueno(), Object.assign({ acabado: 'piedra', giro: 0 }, d));
    for (const i of F) for (const j of F) P({ tipo: 'suelo', i, j, p: 0 });
    for (const i of F) { P({ tipo: 'pared', i, j: 1, lado: 'z', p: 0 }); P({ tipo: 'pared', i, j: -2, lado: 'z', p: 0 }); }
    for (const j of F) { P({ tipo: 'pared', i: 1, j, lado: 'x', p: 0 }); P({ tipo: 'pared', i: -2, j, lado: 'x', p: 0 }); }
    for (const i of F) for (const j of F) P({ tipo: 'suelo', i, j, p: 1 });
    for (const i of F) P({ tipo: 'pared', i, j: -2, lado: 'z', p: 1 });
    for (const j of [-1, 0]) { P({ tipo: 'pared', i: 1, j, lado: 'x', p: 1 }); P({ tipo: 'pared', i: -2, j, lado: 'x', p: 1 }); }
    for (const i of F) for (const j of [-1, 0]) P({ tipo: 'suelo', i, j, p: 2 });
}

// ------------------------------------------------------------
//  1. Entradas hostiles
// ------------------------------------------------------------
console.log('=== ENTRADAS HOSTILES ===');
{
    const RAROS = [undefined, null, NaN, Infinity, -Infinity, -0, 1e308, -1e308, 2 ** 53, 0.5, -1, '', ' 3 ', '1e2', 'x',
        '__proto__', 'constructor', 'toString', 'hasOwnProperty', true, false, [], [1], {}, { valueOf: () => 2 }];
    const CAMPOS = ['tipo', 'acabado', 'p', 'i', 'j', 'x', 'z', 'giro', 'lado'];
    const rnd = mulberry32(7);
    let lanzadas = 0, tocadas = 0, pruebas = 0, aceptadasRaras = 0;
    const base = casa();
    // Algo de obra ya puesta, para que haya con que chocar.
    for (let k = 0; k < 200; k++) Obra.coloca(base, dueno(), propuesta(rnd));
    for (let n = 0; n < (RAPIDO ? 3000 : 12000); n++) {
        const d = propuesta(rnd);
        const campo = elige(rnd, CAMPOS);
        d[campo] = elige(rnd, RAROS);
        if (rnd() < 0.3) d[elige(rnd, CAMPOS)] = elige(rnd, RAROS);
        const antes = JSON.stringify([base.piezas, base.almacen]);
        let r;
        pruebas++;
        try { r = Obra.coloca(base, dueno(), d); } catch (e) { lanzadas++; if (lanzadas <= 3) console.log('       revienta con ' + JSON.stringify(d, (k, v) => (v === undefined ? 'undefined' : v)) + ': ' + e.message); continue; }
        if (!r.ok && JSON.stringify([base.piezas, base.almacen]) !== antes) tocadas++;
        if (r.ok) {
            // Lo aceptado tiene que estar bien formado.
            const p = r.pieza;
            const bien = typeof p.tipo === 'string' && Obra.deCatalogo(p.tipo) && Obra.acabado(p.acabado) && Number.isInteger(p.p)
                && (p.r === 'l' ? Number.isFinite(p.x) && Number.isFinite(p.z) && Number.isFinite(p.giro)
                    : Number.isInteger(p.i) && Number.isInteger(p.j) && Number.isInteger(p.giro));
            if (!bien) aceptadasRaras++;
            Obra.quita(base, p.id);
        }
    }
    comprueba('hostil', 'ninguna entrada revienta el servidor', lanzadas === 0, lanzadas + ' de ' + pruebas);
    comprueba('hostil', 'un rechazo no toca ni piezas ni material', tocadas === 0, String(tocadas));
    comprueba('hostil', 'lo aceptado queda bien formado', aceptadasRaras === 0, String(aceptadasRaras));
    // Los mismos ataques contra mover, quitar y las llaves.
    let lanz2 = 0;
    for (let n = 0; n < 2000; n++) {
        const raro = elige(rnd, RAROS);
        try {
            Obra.mueve(base, raro, { x: raro, z: raro, p: raro, giro: raro });
            Obra.quita(base, raro);
            Obra.daLlaves(base, dueno(), [{ token: raro, nombre: raro }, raro]);
            Obra.quitaLlave(base, dueno(), raro);
        } catch (e) { lanz2++; if (lanz2 <= 2) console.log('       revienta: ' + e.message); }
    }
    comprueba('hostil', 'mover, quitar y llaves con basura tampoco revientan', lanz2 === 0, String(lanz2));
    let lanz3 = 0, rarosOk = 0;
    const cm = casa();
    for (const i of [-1, 0, 1]) for (const j of [-1, 0, 1]) { Obra.coloca(cm, dueno(), { tipo: 'suelo', acabado: 'piedra', i, j, p: 0 }); }
    for (let n = 0; n < 2000; n++) {
        const raro = elige(rnd, RAROS);
        try {
            const r = Deco.coloca(cm, 'fuente', (rnd() - 0.5) * 10, (rnd() - 0.5) * 10, 0, 0, raro);
            if (r.ok && !(r.obj.p === undefined || Number.isInteger(r.obj.p))) rarosOk++;
            if (r.ok) Deco.quita(cm, r.obj.id);
        } catch (e) { lanz3++; if (lanz3 <= 2) console.log('       revienta: ' + e.message); }
    }
    comprueba('hostil', 'un piso de mueble con basura ni revienta ni se guarda raro', lanz3 === 0 && rarosOk === 0, lanz3 + ' / ' + rarosOk);
    {
        // El giro de la rejilla: basura, sin ser el dueño, y un giro que lo dejaria todo fuera.
        const c = casa('obra', { Feldespato: 1e6, Piroxeno: 1e6, 'Cristal Abisal': 1e6, 'Sardina Estelar': 1e6 });
        for (const g of RAROS) Obra.giraRejilla(c, dueno(), g);
        comprueba('hostil', 'el giro de rejilla con basura queda en un numero', c.rejilla === undefined || Number.isFinite(c.rejilla), String(c.rejilla));
        comprueba('hostil', 'solo el dueño gira la rejilla', !Obra.giraRejilla(c, { token: 'otro' }, 1).ok);
        Obra.giraRejilla(c, dueno(), 0);
        // La parcela es un circulo con centro en el eje del giro: girar no saca nada de ella,
        // pero una losa delante puede acabar, media vuelta despues, sobre los palés del almacen.
        Obra.coloca(c, dueno(), { tipo: 'suelo', acabado: 'piedra', i: 0, j: 3, p: 0 });
        const r = Obra.giraRejilla(c, dueno(), Math.PI);
        comprueba('hostil', 'girar la rejilla no mete una pieza en el almacen', !r.ok && r.motivo === 'almacen' && !c.rejilla, JSON.stringify(r));
    }
    comprueba('hostil', 'las llaves con basura no se guardan', (base.llaves || []).every((l) => typeof l.token === 'string' && l.token.length > 0),
        JSON.stringify((base.llaves || []).slice(0, 3)));
}

// ------------------------------------------------------------
//  2. Invariantes tras construir al azar
// ------------------------------------------------------------
console.log('');
console.log('=== INVARIANTES ===');
{
    let rotas = 0;
    let primero = '';
    let puestas = 0, quitadas = 0, movidas = 0, muebles = 0, mueblesArriba = 0, giros = 0;
    const MUEBLES = Deco.catalogoParaCliente().filter((e) => e.ambito !== 'nave').map((e) => e.id);
    for (let s = 0; s < SEMILLAS; s++) {
        const rnd = mulberry32(100 + s);
        const c = casa(s % 3 === 0 ? 'basica' : 'obra', { Feldespato: 1e6, Piroxeno: 1e6, 'Cristal Abisal': 1e6, 'Sardina Estelar': 1e6 });
        // Con su contador, como si la hubiera puesto Deco.coloca: si no, el primer mueble
        // que se pusiera despues tambien se llamaria d1.
        if (s % 2 === 0) { c.objetos.push({ id: 'd1', tipo: 'fuente', x: 12, z: 6, giro: 0.4, y: 0, sobre: '' }); c.seqDeco = 1; }
        // En la mitad, una casa de dos pisos de partida: que haya donde amueblar arriba y
        // que el azar intente luego quitarle el suelo o el techo a esos muebles.
        if (s % 2 === 1) casaDeDosPisos(c);
        for (let k = 0; k < PASOS; k++) {
            const t = rnd();
            if (t < 0.10) {
                // Un mueble en cualquier piso, cerca de donde suele haber obra; o mover uno.
                const p = elige(rnd, [0, 0, 1, 1, 2]);
                const x = (rnd() - 0.5) * 14, z = (rnd() - 0.5) * 14;
                if (c.objetos.length && rnd() < 0.3) {
                    const o = elige(rnd, c.objetos);
                    Deco.mueve(c, o.id, x, z, rnd() * 6, p);
                } else if (c.objetos.length && rnd() < 0.15) {
                    Deco.quita(c, elige(rnd, c.objetos).id);
                } else {
                    const r = Deco.coloca(c, elige(rnd, MUEBLES), x, z, rnd() * 6, 0, p);
                    if (r.ok) { muebles++; if (p > 0) mueblesArriba++; }
                }
            } else if (t < 0.22 && c.piezas.length) {
                if (Obra.quita(c, elige(rnd, c.piezas).id).ok) quitadas++;
            } else if (t < 0.24) {
                // Girar la rejilla entera con la obra puesta: o todo sigue valiendo, o nada cambia.
                if (Obra.giraRejilla(c, dueno(), rnd() * 7).ok) giros++;
            } else if (t < 0.28 && c.piezas.some((p) => p.r === 'l')) {
                const l = elige(rnd, c.piezas.filter((p) => p.r === 'l'));
                if (Obra.mueve(c, l.id, { x: l.x + (rnd() - 0.5) * 4, z: l.z + (rnd() - 0.5) * 4, p: rnd() < 0.8 ? l.p : 1, giro: rnd() * 6 }).ok) movidas++;
            } else if (Obra.coloca(c, dueno(), propuesta(rnd)).ok) puestas++;
        }
        const m = invariantes(c);
        if (m.length) { rotas++; if (!primero) primero = 'semilla ' + s + ': ' + m.slice(0, 3).join(' | '); }
    }
    comprueba('invariantes', `${SEMILLAS} parcelas construidas al azar siguen sanas`, rotas === 0,
        rotas ? primero : `${puestas} puestas, ${movidas} movidas, ${quitadas} quitadas, ${giros} giros de rejilla; ${muebles} muebles (${mueblesArriba} arriba)`);
    comprueba('invariantes', 'el azar llega a amueblar pisos de arriba', mueblesArriba > 0, String(mueblesArriba));

    // El maximo de piezas se respeta aunque se insista.
    const c = casa('obra', { Feldespato: 1e7 });
    const max = Ajustes.valor('obra_max_piezas');
    let n = 0;
    for (let i = -5; i <= 5 && n < max + 50; i++) for (let j = -5; j <= 5; j++) for (let p = 0; p < 3; p++) {
        for (let k = 0; k < 6; k++) {
            const x = i * 3 + (k % 3 - 1), z = j * 3 + (Math.floor(k / 3) - 0.5);
            if (Obra.coloca(c, dueno(), { tipo: 'farol', x, z, p: 0 }).ok) n++;
        }
    }
    comprueba('invariantes', 'el maximo de piezas por casa se respeta', c.piezas.length <= max, c.piezas.length + ' / ' + max);
}

// ------------------------------------------------------------
//  3. Conservacion del material
// ------------------------------------------------------------
console.log('');
console.log('=== CONSERVACION ===');
{
    // Poner y quitar en bucle: el total solo baja.
    const c = casa('obra', { Feldespato: 500, 'Cristal Abisal': 100 });
    Almacen.lotesDe(c);
    let sube = 0;
    let t0 = total(c.almacen);
    const rnd = mulberry32(55);
    for (let k = 0; k < 2000; k++) {
        const r = Obra.coloca(c, dueno(), propuesta(rnd));
        if (r.ok && rnd() < 0.7) Obra.quita(c, r.pieza.id);
        const t = total(c.almacen);
        if (t > t0) sube++;
        t0 = t;
    }
    comprueba('conservacion', 'poner y quitar en bucle nunca crea material', sube === 0, String(sube));
    comprueba('conservacion', 'el almacen cuadra con sus lotes', Object.keys(c.almacen).every((k) => Lotes.suma ? Lotes.suma(c.lotes, k) === c.almacen[k] : true),
        JSON.stringify(c.almacen));

    // Lo devuelto es del lote que se pago: no se lava calidad.
    const c2 = casa('obra', {});
    c2.almacen = { Feldespato: 12 };
    c2.lotes = { Feldespato: { COMUN: 12 } };
    const r = Obra.coloca(c2, dueno(), { tipo: 'suelo', acabado: 'piedra', i: 0, j: 0, p: 0 });
    const lotes = (r.pieza && r.pieza.mat || []).map((m) => m.id);
    Obra.quita(c2, r.pieza.id);
    comprueba('conservacion', 'lo devuelto vuelve al mismo lote', Object.keys(c2.lotes.Feldespato || {}).every((id) => lotes.includes(id)),
        JSON.stringify(c2.lotes));

    // El almacen lleno no desborda al devolver.
    const c3 = casa('obra', { Feldespato: 100 });
    const r3 = Obra.coloca(c3, dueno(), { tipo: 'pared', acabado: 'piedra', i: 0, j: 0, lado: 'x', p: 0 });
    c3.almacen.Feldespato = Almacen.capacidad(c3);
    Obra.quita(c3, r3.pieza.id);
    comprueba('conservacion', 'devolver no pasa de la capacidad del almacen', Almacen.total(c3) <= Almacen.capacidad(c3),
        Almacen.total(c3) + ' / ' + Almacen.capacidad(c3));

    // Desmontar todo tampoco crea nada.
    const c4 = casa('obra', { Feldespato: 1000, 'Cristal Abisal': 100, Piroxeno: 300 });
    const r4 = mulberry32(9);
    for (let k = 0; k < 400; k++) Obra.coloca(c4, dueno(), propuesta(r4));
    const antes = total(c4.almacen) + c4.piezas.reduce((s, p) => s + (p.mat || []).reduce((a, m) => a + m.n, 0), 0);
    Obra.desmontaTodo(c4);
    comprueba('conservacion', 'desmontar todo devuelve como mucho lo pagado', total(c4.almacen) <= antes, total(c4.almacen) + ' <= ' + antes);

    // El invitado paga con su bodega, y no puede vaciar la del dueño.
    const c5 = casa('obra', { Feldespato: 300 });
    c5.llaves = [{ token: 'tok_i', nombre: 'Invitado' }];
    const inv = { token: 'tok_i', name: 'Invitado', cargoHold: { Feldespato: 7 }, isOnFoot: true };
    const a5 = c5.almacen.Feldespato;
    const p5 = Obra.coloca(c5, inv, { tipo: 'suelo', acabado: 'piedra', i: 0, j: 0, p: 0 });
    const p6 = Obra.coloca(c5, inv, { tipo: 'suelo', acabado: 'piedra', i: 1, j: 0, p: 0 });
    comprueba('conservacion', 'el invitado paga con su bodega y nunca con el almacen ajeno',
        p5.ok && !p6.ok && c5.almacen.Feldespato === a5 && inv.cargoHold.Feldespato === 1, JSON.stringify({ alm: c5.almacen.Feldespato, bodega: inv.cargoHold }));
}

// ------------------------------------------------------------
//  4. Permisos
// ------------------------------------------------------------
console.log('');
console.log('=== PERMISOS ===');
{
    const c = casa();
    const extrano = { token: 'tok_x', name: 'X', cargoHold: { Feldespato: 100 }, isOnFoot: true };
    comprueba('permisos', 'un extraño no construye', !Obra.puedeConstruir(extrano, c, {}).ok);
    comprueba('permisos', 'sin sesion no construye', !Obra.puedeConstruir({ token: '' }, c, {}).ok && !Obra.puedeConstruir(null, c, {}).ok);
    comprueba('permisos', 'un extraño no da llaves', !Obra.daLlaves(c, extrano, [{ token: 'tok_x', nombre: 'X' }]).ok && c.llaves.length === 0);
    Obra.daLlaves(c, dueno(), [{ token: 'tok_x', nombre: 'X' }]);
    comprueba('permisos', 'con llave construye', Obra.puedeConstruir(extrano, c, {}).ok);
    // Dos pilotos con el mismo nombre: quitar la llave a uno no puede dejar al otro dentro.
    Obra.daLlaves(c, dueno(), [{ token: 'tok_y', nombre: 'X' }]);
    Obra.quitaLlave(c, dueno(), 'X');
    comprueba('permisos', 'quitar la llave por nombre la quita a todos los de ese nombre', !Obra.tieneLlave(c, 'tok_x') && !Obra.tieneLlave(c, 'tok_y'),
        JSON.stringify(c.llaves.map((l) => l.nombre)));
    const muchas = [];
    for (let k = 0; k < 100; k++) muchas.push({ token: 't' + k, nombre: 'P' + k });
    Obra.daLlaves(c, dueno(), muchas);
    comprueba('permisos', 'las llaves tienen tope', c.llaves.length <= Obra.MAX_LLAVES, String(c.llaves.length));
    // A pie y cerca: lejos o en la nave, no.
    process.env.NAVES_DECO_SIN_CERCANIA = '';
    const planeta = { x: 0, y: 0, z: 0 };
    const lejos = { token: 'tok_d', isOnFoot: true, footX: 0, footY: 7040 + 500, footZ: 0 };
    const enNave = { token: 'tok_d', isOnFoot: false, footX: 0, footY: 7040, footZ: 0 };
    const cerca = { token: 'tok_d', isOnFoot: true, footX: 3, footY: 7040, footZ: 2 };
    comprueba('permisos', 'lejos o desde la nave no; a pie y cerca si',
        !Obra.puedeConstruir(lejos, c, planeta).ok && !Obra.puedeConstruir(enNave, c, planeta).ok && Obra.puedeConstruir(cerca, c, planeta).ok);
    process.env.NAVES_DECO_SIN_CERCANIA = '1';
}

// ------------------------------------------------------------
//  5. Muebles y obra
// ------------------------------------------------------------
console.log('');
console.log('=== MUEBLES Y OBRA ===');
{
    const rico = { Feldespato: 1e5, 'Cristal Abisal': 1e3 };
    // Una pared levantada en el jardin de una casa hecha.
    const c = casa('basica', rico);
    const pared = Obra.coloca(c, dueno(), { tipo: 'pared', acabado: 'piedra', i: 3, j: 2, lado: 'z', p: 0 });
    const r = Deco.valida(c, 'fuente', 9.0, 7.5, 0);
    comprueba('muebles', 'un mueble no atraviesa una pared levantada', pared.ok && !r.ok, r.ok ? 'la fuente cabe dentro de la pared' : r.motivo);
    const r2 = Deco.valida(c, 'fuente', 12.0, 12.0, 0);
    comprueba('muebles', 'lejos de la pared, el mueble si va', r2.ok, r2.motivo || '');

    // La parcela vacia: un sofa (de interior) en mitad del campo, sin techo.
    const v = casa('obra', rico);
    const sofa = Deco.valida(v, 'sofa', 0, 0, 0);
    comprueba('muebles', 'en la parcela vacia lo de interior no va a la intemperie', !sofa.ok, sofa.ok ? 'el sofa cabe en el campo' : sofa.motivo);
    const fuente = Deco.valida(v, 'fuente', 0, 0, 0);
    comprueba('muebles', 'en la parcela vacia lo de exterior va en el centro (no hay casa)', fuente.ok, fuente.motivo || '');

    // Bajo un techo levantado, lo de interior si.
    for (const i of [-1, 0, 1]) for (const j of [-1, 0, 1]) Obra.coloca(v, dueno(), { tipo: 'suelo', acabado: 'piedra', i, j, p: 0 });
    for (const i of [-1, 0, 1]) {
        Obra.coloca(v, dueno(), { tipo: 'pared', acabado: 'piedra', i, j: 1, lado: 'z', p: 0 });
        Obra.coloca(v, dueno(), { tipo: 'pared', acabado: 'piedra', i, j: -2, lado: 'z', p: 0 });
    }
    for (const i of [-1, 0, 1]) for (const j of [-1, 0, 1]) Obra.coloca(v, dueno(), { tipo: 'suelo', acabado: 'piedra', i, j, p: 1 });
    const bajoTecho = Deco.valida(v, 'sofa', 0, 0, 0);
    comprueba('muebles', 'bajo un techo levantado lo de interior si va', bajoTecho.ok, bajoTecho.motivo || '');
    const contraPared = Deco.valida(v, 'sofa', 0, 4.3, 0);
    comprueba('muebles', 'pero no atravesando la pared de la habitacion', !contraPared.ok, contraPared.ok ? 'atraviesa' : contraPared.motivo);
    const dePared = Deco.valida(v, 'tapiz_desierto', 0, 0, 0);
    comprueba('muebles', 'lo de colgar en la pared no se pega a muros que no existen', !dePared.ok || Math.abs(dePared.z) > 4,
        dePared.ok ? 'quedo en z=' + dePared.z : dePared.motivo);

    // Cambiar de estilo con muebles: de casa hecha a parcela vacia no deja muebles de dentro al raso.
    const c3 = casa('basica', rico);
    c3.objetos.push({ id: 'd1', tipo: 'sofa', x: -2, z: -1, giro: 0, y: 0, sobre: '' });
    const ship = { token: 'tok_d', credits: 1e6 };
    const cambio = Viviendas.cambiaEstilo(c3, ship, 'obra');
    comprueba('muebles', 'no se deja un sofa a la intemperie al vaciar la parcela', !cambio.ok, cambio.ok ? 'se cambio' : cambio.motivo);
    // Y de parcela vacia a casa hecha: un mueble del campo no puede quedar dentro de la caja.
    const c4 = casa('obra', rico);
    c4.objetos.push({ id: 'd2', tipo: 'fuente', x: 0, z: 0, giro: 0, y: 0, sobre: '' });
    const cambio2 = Viviendas.cambiaEstilo(c4, ship, 'basica');
    comprueba('muebles', 'no cae una casa hecha encima de un mueble del campo', !cambio2.ok, cambio2.ok ? 'la fuente queda dentro' : cambio2.motivo);
}

// ------------------------------------------------------------
//  6. Coste
// ------------------------------------------------------------
console.log('');
console.log('=== COSTE ===');
{
    const c = casa('obra', { Feldespato: 1e7, Piroxeno: 1e6, 'Cristal Abisal': 1e6, 'Sardina Estelar': 1e6 });
    const rnd = mulberry32(3);
    let guardo = 0;
    const guardaReal = Viviendas.guarda;
    for (let k = 0; c.piezas.length < Ajustes.valor('obra_max_piezas') - 1 && k < 20000; k++) Obra.coloca(c, dueno(), propuesta(rnd));
    // Con la parcela llena: cuanto cuesta validar y quitar.
    const N = 300;
    let t = process.hrtime.bigint();
    for (let k = 0; k < N; k++) Obra.valida(c, Obra.candidata(propuesta(rnd)).pieza || { tipo: 'suelo', r: 'c', i: 0, j: 0, p: 0 });
    const msValida = Number(process.hrtime.bigint() - t) / 1e6 / N;
    t = process.hrtime.bigint();
    for (let k = 0; k < 50; k++) Obra.sueltas(c.piezas.filter((p, i) => i !== k));
    const msQuitar = Number(process.hrtime.bigint() - t) / 1e6 / 50;
    comprueba('coste', 'validar con la parcela llena cuesta menos de 2 ms', msValida < 2, msValida.toFixed(3) + ' ms (' + c.piezas.length + ' piezas)');
    comprueba('coste', 'comprobar si algo se cae al quitar cuesta menos de 5 ms', msQuitar < 5, msQuitar.toFixed(3) + ' ms');
    // Cada clic guarda las casas en disco: con 20 casas llenas, cuanto tarda.
    const lista = [];
    for (let k = 0; k < 20; k++) lista.push(Object.assign(clon(c), { id: 'casa_' + k }));
    t = process.hrtime.bigint();
    fs.writeFileSync(path.join(process.env.NAVES_DATA, 'prueba.json'), JSON.stringify({ casas: lista }, null, 1));
    const msDisco = Number(process.hrtime.bigint() - t) / 1e6;
    const kb = fs.statSync(path.join(process.env.NAVES_DATA, 'prueba.json')).size / 1024;
    comprueba('coste', 'guardar 20 casas llenas no para el servidor (< 25 ms)', msDisco < 25, msDisco.toFixed(1) + ' ms, ' + kb.toFixed(0) + ' KB');
    void guardo; void guardaReal;
}

// ------------------------------------------------------------
//  7. Lo que ve el cliente: sus copias de las reglas (sin --rapido)
// ------------------------------------------------------------
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
if (!RAPIDO && fs.existsSync(GODOT)) {
    console.log('');
    console.log('=== PARIDAD CON EL CLIENTE ===');
    const { execFileSync } = require('child_process');
    const cliente = path.join(__dirname, '..', '..', 'client');
    const corre = (args) => { try { return execFileSync(GODOT, args, { encoding: 'utf8', timeout: 300000, stdio: ['ignore', 'pipe', 'pipe'] }); } catch (e) { return String(e.stdout || '') + String(e.stderr || ''); } };
    execFileSync(process.execPath, [path.join(__dirname, 'obra_casos.js')], { stdio: 'ignore' });
    execFileSync(process.execPath, [path.join(__dirname, 'deco_casos.js')], { stdio: 'ignore' });
    const o = corre(['--headless', '--path', cliente, '--script', 'tests/obra_paridad.gd']);
    comprueba('cliente', 'el fantasma de [J] dice lo mismo que el servidor (obra y muebles)', /TODO BIEN/.test(o), (o.match(/\d+ pasos comprobados|\d+ FALLOS/g) || []).join(', '));
    const d = corre(['--headless', '--path', cliente, '--script', 'tests/deco_paridad.gd']);
    comprueba('cliente', 'el fantasma de [B] sigue igual en las casas hechas', /TODO (BIEN|CORRECTO)|0 fallos/i.test(d) && !/MAL/.test(d), (d.match(/.*(comprobad|FALLOS|fallos).*/g) || []).slice(-1).join(''));
}

console.log('');
console.log(fallos === 0 ? 'VEREDICTO: SIN FALLOS' : 'VEREDICTO: ' + fallos + ' FALLOS');
try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
process.exit(fallos ? 1 : 0);
