/**
 * ALMACEN DE LA VIVIENDA
 *
 * Un deposito privado por casa donde guardar mineral fuera de la bodega de
 * la nave. Modulo puro, como decoracion.js: muta la casa y la nave que le
 * pasan y devuelve un resultado; no sabe de sockets ni de disco. Quien lo
 * llama guarda, y en un ORDEN que importa (ver server.js): una operacion
 * que se corta a medias tiene que perder unidades, nunca duplicarlas.
 *
 * Lo que se guarda son unidades de mineral, las mismas que lleva la
 * bodega (`ship.cargoHold`). El almacen no da ventaja de mercado: solo
 * un sitio donde dejarlas.
 */

const Economy = require('./economy');
const Ajustes = require('./ajustes');
const Lotes = require('./lotes');

// Unidades en total, sumados todos los minerales. Una bodega base son 20
// unidades (500 m3 a 25 por unidad), asi que esto son cien bodegas.
const CAPACIDAD = 2000;

// Cajas de mineral refinado (refineria.js) que caben en el almacen, aparte
// del mineral suelto: estan en server/cajas.js como {tipo:'casa'} y se
// guardan y se sacan a mano, de una en una (juego/cajas.js, cajaACasa).
const CAJAS_MAX = 60;

// Distancia maxima al centro de la casa, a pie, para abrir el almacen. Algo
// mas que el radio de la plataforma: se usa desde el jardin.
const ALCANCE = 34;


/** Unidades guardadas en total. */
function total(casa) {
    let t = 0;
    for (const v of Object.values(casa.almacen || {})) t += v || 0;
    return t;
}


/** Quien puede usarlo: el dueño, a pie, en su plataforma. */
function puedeUsar(ship, casa, planeta) {
    if (!casa || !ship || !ship.token) return { ok: false, motivo: 'sin_sesion' };
    if (casa.ownerToken !== ship.token) return { ok: false, motivo: 'no_es_tuya' };
    if (process.env.NAVES_DECO_SIN_CERCANIA === '1') return { ok: true };
    if (!ship.isOnFoot) return { ok: false, motivo: 'no_estas_a_pie' };
    if (!planeta) return { ok: false, motivo: 'no_es_un_planeta' };
    const cx = planeta.x + casa.nx * casa.deckRadius;
    const cy = planeta.y + casa.ny * casa.deckRadius;
    const cz = planeta.z + casa.nz * casa.deckRadius;
    const d = Math.hypot((ship.footX || 0) - cx, (ship.footY || 0) - cy, (ship.footZ || 0) - cz);
    if (!(d <= Ajustes.valor('almacen_alcance'))) return { ok: false, motivo: 'estas_lejos' };
    return { ok: true };
}


// Cantidad pedida -> entero >= 1, o 0 si no vale. Los "todo" del cliente
// llegan como un numero enorme y se recortan contra lo que hay.
function _cantidad(c) {
    const n = Math.floor(Number(c));
    if (!Number.isFinite(n) || n < 1) return 0;
    return Math.min(n, 1e9);
}


function _asegura(casa) {
    if (!casa.almacen || typeof casa.almacen !== 'object') casa.almacen = {};
}


/** Los lotes del almacen (lotes.js), cuadrados con sus cantidades. */
function lotesDe(casa) {
    if (!casa.lotes || typeof casa.lotes !== 'object') casa.lotes = {};
    return Lotes.reconcilia(casa.lotes, casa.almacen || {});
}

/** De la bodega de la nave al almacen. `lote`: si se pide uno concreto, primero ese. */
function guarda(casa, ship, item, cantidad, lote) {
    if (!Economy.ORE_TYPES.includes(item)) return { ok: false, motivo: 'objeto_desconocido' };
    const pedido = _cantidad(cantidad);
    if (!pedido) return { ok: false, motivo: 'cantidad_invalida' };
    _asegura(casa);
    const tengo = Math.floor((ship.cargoHold && ship.cargoHold[item]) || 0);
    if (tengo < 1) return { ok: false, motivo: 'no_tienes' };
    const hueco = capacidad(casa) - total(casa);
    if (hueco < 1) return { ok: false, motivo: 'almacen_lleno' };
    const n = Math.min(pedido, tengo, hueco);
    lotesDe(casa);
    const partes = Lotes.sacaDeNave(ship, item, n, lote || 'peor');
    casa.almacen[item] = (casa.almacen[item] || 0) + n;
    Lotes.pon(casa.lotes, item, partes);
    return { ok: true, item, movido: n };
}


/** Del almacen a la bodega de la nave. */
function saca(casa, ship, item, cantidad, lote) {
    if (!Economy.ORE_TYPES.includes(item)) return { ok: false, motivo: 'objeto_desconocido' };
    const pedido = _cantidad(cantidad);
    if (!pedido) return { ok: false, motivo: 'cantidad_invalida' };
    _asegura(casa);
    const hay = Math.floor(casa.almacen[item] || 0);
    if (hay < 1) return { ok: false, motivo: 'no_hay' };
    if (!ship.cargoHold) ship.cargoHold = {};
    const cabe = Economy.unitsThatFit(ship.cargoHold, ship.cargoCapacity);
    if (cabe < 1) return { ok: false, motivo: 'bodega_llena' };
    const n = Math.min(pedido, hay, cabe);
    lotesDe(casa);
    const partes = Lotes.quita(casa.lotes, item, n, lote || 'mejor');
    casa.almacen[item] = hay - n;
    if (casa.almacen[item] <= 0) delete casa.almacen[item];
    Lotes.poneEnNave(ship, item, partes);
    return { ok: true, item, movido: n };
}


/**
 * Lo que cabe en el almacen de esa casa: los muebles de almacenaje
 * fabricados lo amplian hasta un 15 % (deco_mejoras.js).
 */
function capacidad(casa) {
    const m = require('./deco_mejoras').deCasa(casa);
    return Math.round(Ajustes.valor('almacen_capacidad') * (1 + (m.almacen ? m.almacen.valor : 0)));
}
// (Funcion: CAPACIDAD se cambia en el mando de eventos.)
const capacidadMax = () => Math.round(Ajustes.valor('almacen_capacidad') * 1.15);


/** Lo que cargo del disco, sin fiarse: solo minerales conocidos y cantidades sanas. */
function limpia(almacen) {
    const out = {};
    if (!almacen || typeof almacen !== 'object') return out;
    // Con el tope de los muebles: quitar un mueble no tira mineral, solo impide meter mas.
    let resto = capacidadMax();
    for (const ore of Economy.ORE_TYPES) {
        const v = Math.floor(Number(almacen[ore]));
        if (Number.isFinite(v) && v > 0 && resto > 0) {
            const n = Math.min(v, resto);
            out[ore] = n;
            resto -= n;
        }
    }
    return out;
}


module.exports = {
    CAJAS_MAX, CAPACIDAD, get CAPACIDAD_MAX() { return capacidadMax(); }, ALCANCE, capacidad, total, puedeUsar, guarda, saca, limpia, lotesDe };
