'use strict';

// ============================================================
//  ARMERIA DE CIUDAD
//
//  Donde se compran las armas de mano y sus cargadores. Antes solo se
//  sacaban del kit inicial y de las cajas de las estaciones, y quien perdia
//  la mochila al caer se quedaba sin nada con que volver a entrar.
//
//  Lo comprado va a la MOCHILA (inventario.js), igual que lo rescatado: no
//  hay un inventario aparte. Un "cargador" son celulas de energia, que es
//  lo que gastan todas las armas de mano.
//
//  El precio de compra va muy por encima del `valor` del catalogo de
//  objetos (lo que paga el mercado al vender): si no, comprar y revender
//  seria una maquina de hacer dinero.
//
//  Modulo puro, como deco_tienda.js: muta la mochila y los creditos y
//  devuelve un resultado; quien lo llama guarda. Se prueba con node
//  (tests/armeria.js).
// ============================================================

const Objetos = require('./objetos.js');
const Inventario = require('./inventario.js');
const Armas = require('./armas_mano.js');

// Cuantas veces se puede comprar una oferta de una vez.
const MAX_COMPRA = 10;

// objeto: id del catalogo de objetos. n: unidades por compra. precio: cr.
// Editable en el mando (ajustes_tablas.js, "Armería de ciudad").
const OFERTAS = {
    pistola_ligera: { nombre: 'Pistola ligera', objeto: 'pistola_ligera', n: 1, precio: 1000 },
    blaster: { nombre: 'Blaster', objeto: 'blaster', n: 1, precio: 2400 },
    rifle_pulsos: { nombre: 'Rifle de pulsos', objeto: 'rifle_pulsos', n: 1, precio: 4500 },
    rifle_precision: { nombre: 'Rifle de precisión', objeto: 'rifle_precision', n: 1, precio: 6500 },
    cargador_12: { nombre: 'Cargador de 12 células', objeto: 'celula_energia', n: 12, precio: 60 },
    cargador_30: { nombre: 'Cargador de 30 células', objeto: 'celula_energia', n: 30, precio: 140 },
    caja_60: { nombre: 'Caja de 60 células', objeto: 'celula_energia', n: 60, precio: 260 },
};


/** Lo que se le enseña al cliente: las ofertas, con la ficha del arma si lo es. */
function lista() {
    return Object.keys(OFERTAS).map((id) => {
        const o = OFERTAS[id];
        const arma = Armas.ARMAS[o.objeto];
        return {
            id, nombre: o.nombre, objeto: o.objeto, n: o.n, precio: o.precio,
            tipo: (Objetos.CATALOGO[o.objeto] || {}).tipo || '',
            arma: arma ? { dano: arma.dano, cadencia: arma.cadencia, cargador: arma.cargador, alcance: arma.alcance } : null,
        };
    });
}


/**
 * Compra `veces` la oferta `id`: cobra y lo mete en la mochila. Si no cabe
 * entero no se compra nada (no se cobra lo que no se entrega).
 */
function compra(ship, inv, id, veces) {
    const o = Object.prototype.hasOwnProperty.call(OFERTAS, id) ? OFERTAS[id] : null;
    if (!o || !Objetos.existe(o.objeto)) return { ok: false, motivo: 'No se vende eso aquí.' };
    const v = Math.floor(Number(veces === undefined ? 1 : veces));
    if (!Number.isFinite(v) || v < 1 || v > MAX_COMPRA) return { ok: false, motivo: 'Cantidad no válida.' };
    const unidades = o.n * v;
    if (Inventario.cabe(inv, o.objeto) < unidades) return { ok: false, motivo: 'No te cabe en la mochila.' };
    const coste = o.precio * v;
    if (!((ship.credits || 0) >= coste)) return { ok: false, motivo: 'No tienes créditos suficientes.', coste };
    ship.credits -= coste;
    Inventario.mete(inv, o.objeto, unidades);
    return { ok: true, id, objeto: o.objeto, nombre: o.nombre, unidades, coste };
}


module.exports = { OFERTAS, MAX_COMPRA, lista, compra };
