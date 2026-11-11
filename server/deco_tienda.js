/**
 * TIENDA DE DECORACION E INVENTARIO
 *
 * Las piezas de decoracion se COMPRAN: cada unidad que se compra queda en el
 * inventario del piloto (`ship.decoInv`, id -> unidades) y colocarla en la casa
 * la gasta; quitarla la devuelve. El inventario es lo que tienes SIN colocar,
 * asi que lo que ya esta puesto en una casa no cuenta.
 *
 * Modulo puro, como almacen.js: muta la nave y devuelve un resultado; no sabe de
 * sockets ni de disco. Quien lo llama guarda, y en un orden que importa (ver
 * server.js): un corte a medias tiene que perder una pieza, nunca duplicarla.
 *
 * NAVES_DECO_TODO=1 abre todo el catalogo sin comprar nada, para construir sin
 * limites o para los bancos de pruebas.
 *
 * PIEZAS FABRICADAS (taller.js, planos de muebles): cuentan en el inventario
 * como cualquier otra, y ademas `ship.decoFab` (id -> [calidades]) guarda la
 * calidad de cada una de las que son fabricadas. Al colocar se gasta primero
 * la mejor fabricada, y la pieza puesta lleva su `cal` (deco_mejoras.js).
 */

const Deco = require('./decoracion');
const Ajustes = require('./ajustes');

// Unidades de una misma pieza que se pueden tener sin colocar.
const MAX_POR_PIEZA = 99;
// Cuantas se pueden comprar de una vez.
const MAX_COMPRA = 20;

// Lo que se regala al tener casa, una sola vez: lo justo para vivir.
const KIT = { cama: 1, mesita: 1, mesa: 1, silla: 2, sofa: 1, lampara: 1, alfombra: 1, planta: 1, cuadro_paisaje: 1, armario: 1 };


function todo() {
    return process.env.NAVES_DECO_TODO === '1';
}


function _inv(ship) {
    if (!ship.decoInv || typeof ship.decoInv !== 'object') ship.decoInv = {};
    return ship.decoInv;
}


/** Cuantas unidades sin colocar tiene de esa pieza. */
function cuantas(ship, tipo) {
    const n = Math.floor(Number(_inv(ship)[tipo]));
    return Number.isFinite(n) && n > 0 ? n : 0;
}


function tiene(ship, tipo) {
    return todo() || cuantas(ship, tipo) >= 1;
}


function _fab(ship) {
    if (!ship.decoFab || typeof ship.decoFab !== 'object' || Array.isArray(ship.decoFab)) ship.decoFab = {};
    return ship.decoFab;
}

/** Calidades de las unidades fabricadas sin colocar, de mejor a peor. */
function fabricadas(ship, tipo) {
    const l = _fab(ship)[tipo];
    return Array.isArray(l) ? l : [];
}

/** Que no haya mas calidades que unidades (lo que sobra, las peores). */
function _cuadra(ship, tipo) {
    const l = fabricadas(ship, tipo).filter((c) => Number.isFinite(c) && c > 0).sort((a, b) => b - a)
        .slice(0, cuantas(ship, tipo));
    if (l.length) _fab(ship)[tipo] = l; else delete _fab(ship)[tipo];
}

/**
 * Gasta una unidad. Devuelve false si no hay; si hay, {cal}: la calidad de
 * la fabricada que se gasta (la mejor), o 0 si era de tienda.
 */
function consume(ship, tipo) {
    // Con el catalogo abierto, lo de tienda no se gasta; lo fabricado si.
    if (todo() && fabricadas(ship, tipo).length < 1) return { cal: 0 };
    const n = cuantas(ship, tipo);
    if (n < 1) return false;
    if (n === 1) delete _inv(ship)[tipo]; else _inv(ship)[tipo] = n - 1;
    const l = fabricadas(ship, tipo);
    const cal = l.length ? l.shift() : 0;
    _cuadra(ship, tipo);
    return { cal };
}


/** Devuelve una unidad al inventario (al quitar una pieza de la casa), con su calidad si la tiene. */
function devuelve(ship, tipo, cal) {
    if (todo() && !(cal > 0)) return;
    if (cuantas(ship, tipo) >= Ajustes.valor('deco_por_pieza')) return;
    _inv(ship)[tipo] = cuantas(ship, tipo) + 1;
    if (cal > 0) {
        _fab(ship)[tipo] = fabricadas(ship, tipo).concat([Math.round(cal * 1000) / 1000]);
        _cuadra(ship, tipo);
    }
}


/** Mete una pieza recien fabricada. false si ya hay demasiadas de esa. */
function meteFabricada(ship, tipo, cal) {
    if (!Deco.deCatalogo(tipo)) return false;
    if (cuantas(ship, tipo) >= Ajustes.valor('deco_por_pieza')) return false;
    devuelve(ship, tipo, Math.max(0.001, Number(cal) || 0));
    return true;
}


/** Compra `cantidad` unidades de `tipo`. Muta creditos e inventario. */
function compra(ship, tipo, cantidad) {
    const e = Deco.deCatalogo(tipo);
    if (!e) return { ok: false, motivo: 'objeto_desconocido' };
    const n = Math.floor(Number(cantidad));
    if (!Number.isFinite(n) || n < 1 || n > Ajustes.valor('deco_max_compra')) return { ok: false, motivo: 'cantidad_invalida' };
    if (cuantas(ship, tipo) + n > Ajustes.valor('deco_por_pieza')) return { ok: false, motivo: 'demasiadas' };
    const coste = e.precio * n;
    if (!((ship.credits || 0) >= coste)) return { ok: false, motivo: 'sin_creditos', coste };
    ship.credits -= coste;
    _inv(ship)[tipo] = cuantas(ship, tipo) + n;
    return { ok: true, tipo, cantidad: n, coste };
}


/** Mete `n` unidades regaladas (sin pasar del tope por pieza). */
function regala(ship, tipo, n) {
    if (!Deco.deCatalogo(tipo)) return false;
    _inv(ship)[tipo] = Math.min(Ajustes.valor('deco_por_pieza'), cuantas(ship, tipo) + n);
    return true;
}


/** El regalo de bienvenida a una casa, una sola vez por piloto. */
function daKit(ship) {
    if (ship.decoKit === true) return false;
    const inv = _inv(ship);
    for (const [id, n] of Object.entries(KIT)) {
        if (Deco.deCatalogo(id)) inv[id] = Math.min(Ajustes.valor('deco_por_pieza'), cuantas(ship, id) + n);
    }
    ship.decoKit = true;
    return true;
}


/** Lo que viene del disco, sin fiarse: solo piezas que existen y cantidades sanas. */
function limpia(inv) {
    const out = {};
    if (!inv || typeof inv !== 'object') return out;
    for (const id of Object.keys(inv)) {
        if (!Deco.deCatalogo(id)) continue;
        const n = Math.floor(Number(inv[id]));
        if (Number.isFinite(n) && n > 0) out[id] = Math.min(n, Ajustes.valor('deco_por_pieza'));
    }
    return out;
}


/** Las calidades del disco, sin fiarse y cuadradas con el inventario ya limpio. */
function limpiaFab(fab, inv) {
    const out = {};
    if (!fab || typeof fab !== 'object') return out;
    for (const id of Object.keys(fab)) {
        if (!Deco.deCatalogo(id) || !Array.isArray(fab[id])) continue;
        const l = fab[id].map(Number).filter((c) => Number.isFinite(c) && c > 0).map((c) => Math.min(1, c))
            .sort((a, b) => b - a).slice(0, inv ? (inv[id] || 0) : Ajustes.valor('deco_por_pieza'));
        if (l.length) out[id] = l;
    }
    return out;
}


/** Lo que se le manda al cliente. */
function paraCliente(ship) {
    const inventario = Object.assign({}, limpia(ship.decoInv));
    return { inventario, fabricadas: limpiaFab(ship.decoFab, inventario), todo: todo() };
}


module.exports = { MAX_POR_PIEZA, MAX_COMPRA, KIT, todo, cuantas, tiene, consume, devuelve, compra, regala, daKit, limpia, limpiaFab,
    fabricadas, meteFabricada, paraCliente };
