'use strict';

// ============================================================
//  EL CHATARRERO DE LOS PUEBLOS DEL DESIERTO
//
//  La tienda de cada pueblo (pb_tienda, server/pueblos.js) se visita a
//  pie: dentro, o desde la calle por el mostrador, atiende un chatarrero
//  que COMPRA lo que se trae del desierto y de las estaciones -el botin
//  de la mochila, algo mejor que el mercado de una ciudad, porque es su
//  negocio; lo demas, a la mitad- y VENDE lo justo para seguir por ahi:
//  botiquines, parches, celulas de combustible y cargadores. Mas caro que
//  la armeria de una ciudad: esta en mitad de la nada.
//
//  Modulo puro, como armeria.js: muta la mochila y los creditos y
//  devuelve un resultado; quien lo llama (juego/conexiones.js) comprueba
//  que el piloto esta en la tienda y guarda. Se prueba con node
//  (tests/chatarrero.js).
// ============================================================

const Objetos = require('./objetos.js');
const Inventario = require('./inventario.js');
const Ajustes = require('./ajustes.js');

const MAX_COMPRA = 10;

// objeto: id del catalogo de objetos. n: unidades por compra. precio: cr.
// Editable en el mando (ajustes_tablas.js, "Chatarrero de los pueblos").
const OFERTAS = {
    botiquin: { nombre: 'Botiquín', objeto: 'botiquin', n: 1, precio: 140 },
    parche_traje: { nombre: 'Parche de traje', objeto: 'parche_traje', n: 1, precio: 110 },
    celula_combustible: { nombre: 'Célula de combustible', objeto: 'celula_combustible', n: 1, precio: 240 },
    cargador_12: { nombre: 'Cargador de 12 células', objeto: 'celula_energia', n: 12, precio: 75 },
    cargador_30: { nombre: 'Cargador de 30 células', objeto: 'celula_energia', n: 30, precio: 170 },
};


/** Lo que paga por UNA unidad de ese objeto (0: no lo quiere). */
function pagaPor(id) {
    const o = Objetos.CATALOGO[id];
    if (!o || !(o.valor > 0)) return 0;
    const f = o.tipo === 'botin' ? Ajustes.valor('chatarrero_paga_botin') : Ajustes.valor('chatarrero_paga_resto');
    return Math.max(1, Math.round(o.valor * f));
}


/** Lo que se le enseña al cliente: lo que vende y lo que te compra de tu mochila. */
function lista(inv) {
    const ofertas = Object.keys(OFERTAS).map((id) => {
        const o = OFERTAS[id];
        return { id, nombre: o.nombre, objeto: o.objeto, n: o.n, precio: o.precio };
    });
    const compra = [];
    (inv.huecos || []).forEach((h, i) => {
        if (!h) return;
        const unidad = pagaPor(h.id);
        if (!(unidad > 0)) return;
        const o = Objetos.CATALOGO[h.id];
        compra.push({ hueco: i, id: h.id, nombre: o.nombre, tipo: o.tipo, n: h.n, unidad });
    });
    return { ofertas, compra };
}


/** Compra `veces` la oferta `id`: cobra y lo mete en la mochila (todo o nada). */
function compra(ship, inv, id, veces) {
    const o = Object.prototype.hasOwnProperty.call(OFERTAS, id) ? OFERTAS[id] : null;
    if (!o || !Objetos.existe(o.objeto)) return { ok: false, motivo: 'Eso no lo tengo.' };
    const v = Math.floor(Number(veces === undefined ? 1 : veces));
    if (!Number.isFinite(v) || v < 1 || v > MAX_COMPRA) return { ok: false, motivo: 'Cantidad no válida.' };
    const unidades = o.n * v;
    if (Inventario.cabe(inv, o.objeto) < unidades) return { ok: false, motivo: 'No te cabe en la mochila.' };
    const coste = o.precio * v;
    if (!((ship.credits || 0) >= coste)) return { ok: false, motivo: 'No te llega, piloto.', coste };
    ship.credits -= coste;
    Inventario.mete(inv, o.objeto, unidades);
    return { ok: true, accion: 'compra', id, objeto: o.objeto, nombre: o.nombre, unidades, coste };
}


/** Le vende `n` unidades (todas si no se dice) del hueco `i` de la mochila. */
function vende(ship, inv, i, n) {
    const h = inv.huecos && inv.huecos[i];
    if (!h) return { ok: false, motivo: 'Ese hueco está vacío.' };
    const unidad = pagaPor(h.id);
    if (!(unidad > 0)) return { ok: false, motivo: 'Eso no lo quiero ni regalado.' };
    const cuantas = Math.max(1, Math.min(h.n, Math.floor(n === undefined || n === null ? h.n : Number(n)) || 1));
    const sacado = Inventario.saca(inv, i, cuantas);
    if (!sacado) return { ok: false, motivo: 'Ese hueco está vacío.' };
    const pago = unidad * sacado.n;
    ship.credits = (ship.credits || 0) + pago;
    return { ok: true, accion: 'vende', id: sacado.id, nombre: Objetos.CATALOGO[sacado.id].nombre, unidades: sacado.n, pago };
}


module.exports = { OFERTAS, MAX_COMPRA, pagaPor, lista, compra, vende };
