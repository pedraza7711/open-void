/**
 * LIBREAS DE LA NAVE: LAS PINTURAS QUE SE COMPRAN EN EL ASTILLERO
 *
 * Una librea cambia el color y el acabado de cuatro "canales" del casco de
 * la Laborer (la clase 'scout'): primario (el naranja de serie, tambien el
 * acento naranja de dentro), secundario (el blanco), terciario (el gris) y
 * oscuro; y desde el 17/10/2026 la franja del ala (`franja`, que si la
 * librea no la dice lleva el color del primario). Cada canal es [r, g, b, rugosidad, metal, barniz], con el color
 * en LINEAL, como los de materiales() en el generador de Blender. El cliente
 * pinta cada nave por su cuenta (client/scripts/PinturaNave.gd).
 *
 * Como la ropa (ropa.js): lo comprado es para siempre (`pinturasInv`) y lo
 * que se lleva es `pintura` ('' = la de serie). Se compra y se cambia solo
 * aterrizado en un astillero; cambiar entre las tuyas es gratis.
 *
 * Modulo puro: muta la nave y devuelve un resultado. Los precios se editan
 * desde el mando (ajustes_tablas.js, tabla "libreas"); los colores, aqui.
 * NAVES_PINTURA_TODO=1 abre todo el catalogo gratis (bancos de pruebas).
 */

const MAX_ID = 32;

// Los cuatro de serie, por si una librea no dice algun canal. Desde el
// 20/10/2026 la de serie es gris claro (primario) y gris metal (secundario).
const SERIE = {
    primario: [0.55, 0.56, 0.575, 0.4, 0.15, 0.25],
    secundario: [0.22, 0.23, 0.245, 0.35, 0.6, 0.1],
    terciario: [0.27, 0.28, 0.3, 0.5, 0.0, 0.0],
    oscuro: [0.045, 0.047, 0.05, 0.55, 0.0, 0.0],
    franja: [0.55, 0.56, 0.575, 0.4, 0.15, 0.25],
};

const LIBREAS = {
    ultramar: {
        nombre: 'Ultramar', precio: 2500,
        canales: { primario: [0.015, 0.06, 0.25, 0.4, 0.0, 0.4] },
    },
    selva: {
        nombre: 'Selva', precio: 2500,
        canales: {
            primario: [0.04, 0.16, 0.05, 0.55, 0.0, 0.1], secundario: [0.5, 0.46, 0.36, 0.6, 0.0, 0.0],
            terciario: [0.18, 0.17, 0.14, 0.6, 0.0, 0.0],
        },
    },
    arena: {
        nombre: 'Arena del desierto', precio: 3000,
        canales: {
            primario: [0.42, 0.3, 0.16, 0.7, 0.0, 0.0], secundario: [0.6, 0.54, 0.43, 0.7, 0.0, 0.0],
            terciario: [0.24, 0.19, 0.13, 0.7, 0.0, 0.0],
        },
    },
    artico: {
        nombre: 'Ártico', precio: 3500,
        canales: {
            primario: [0.75, 0.77, 0.79, 0.35, 0.0, 0.4], secundario: [0.3, 0.36, 0.43, 0.4, 0.0, 0.2],
            terciario: [0.32, 0.34, 0.37, 0.45, 0.0, 0.0],
        },
    },
    bengala: {
        nombre: 'Bengala', precio: 4500,
        canales: {
            primario: [0.5, 0.02, 0.015, 0.3, 0.0, 0.6], secundario: [0.04, 0.04, 0.045, 0.35, 0.0, 0.4],
            franja: [0.66, 0.67, 0.66, 0.4, 0.0, 0.4],
        },
    },
    grafito: {
        nombre: 'Grafito', precio: 5000,
        canales: {
            primario: [0.05, 0.05, 0.055, 0.5, 0.2, 0.2], secundario: [0.16, 0.165, 0.17, 0.5, 0.2, 0.1],
            terciario: [0.09, 0.09, 0.095, 0.55, 0.1, 0.0], oscuro: [0.02, 0.02, 0.022, 0.6, 0.0, 0.0],
            franja: [0.72, 0.21, 0.025, 0.4, 0.0, 0.3],
        },
    },
    lima: {
        nombre: 'Lima de carreras', precio: 6000,
        canales: {
            primario: [0.3, 0.6, 0.02, 0.3, 0.0, 0.6], secundario: [0.03, 0.03, 0.03, 0.35, 0.0, 0.4],
            franja: [0.03, 0.03, 0.03, 0.35, 0.0, 0.4],
        },
    },
    nebulosa: {
        nombre: 'Nebulosa', precio: 8000,
        canales: {
            primario: [0.18, 0.03, 0.3, 0.3, 0.5, 0.6], secundario: [0.05, 0.05, 0.07, 0.35, 0.3, 0.4],
        },
    },
    oro_viejo: {
        nombre: 'Oro viejo', precio: 10000,
        canales: {
            primario: [0.55, 0.38, 0.12, 0.35, 0.85, 0.3], secundario: [0.06, 0.055, 0.05, 0.45, 0.2, 0.2],
        },
    },
    espejo: {
        nombre: 'Espejo', precio: 12000,
        canales: {
            // Metal del todo sale negro donde no hay cielo que reflejar (dentro
            // de un hangar, de noche): 0,8 y algo de color propio.
            primario: [0.8, 0.8, 0.82, 0.22, 0.8, 0.3], secundario: [0.38, 0.38, 0.4, 0.28, 0.8, 0.2],
        },
    },
};


function todo() {
    return process.env.NAVES_PINTURA_TODO === '1';
}

/** La librea de un id, o null. Desconfia: solo cadenas cortas y propias del catalogo. */
function librea(id) {
    if (typeof id !== 'string' || id.length === 0 || id.length > MAX_ID) return null;
    return Object.prototype.hasOwnProperty.call(LIBREAS, id) ? LIBREAS[id] : null;
}

function _inv(ship) {
    if (!Array.isArray(ship.pinturasInv)) ship.pinturasInv = [];
    return ship.pinturasInv;
}

function tiene(ship, id) {
    if (id === '') return true;
    if (!librea(id)) return false;
    return todo() || _inv(ship).includes(id);
}

/** Compra una librea (sin ponerla). El precio es el del catalogo. */
function compra(ship, id) {
    const l = librea(id);
    if (!l) return { ok: false, motivo: 'librea_desconocida' };
    if (tiene(ship, id)) return { ok: false, motivo: 'ya_la_tienes' };
    const coste = Math.max(0, Math.round(Number(l.precio) || 0));
    if (!((ship.credits || 0) >= coste)) return { ok: false, motivo: 'sin_creditos', coste };
    ship.credits -= coste;
    _inv(ship).push(id);
    return { ok: true, id, coste };
}

/** Se pone una de las suyas ('' = la de serie). Solo la Laborer se pinta. */
function pon(ship, id) {
    if (typeof id !== 'string' || id.length > MAX_ID) return { ok: false, motivo: 'librea_desconocida' };
    if ((ship.shipModel || 'scout') !== 'scout') return { ok: false, motivo: 'nave_sin_libreas' };
    if (id !== '' && !librea(id)) return { ok: false, motivo: 'librea_desconocida' };
    if (!tiene(ship, id)) return { ok: false, motivo: 'no_es_tuya' };
    const cambia = (ship.pintura || '') !== id;
    ship.pintura = id;
    return { ok: true, id, cambia };
}

/** Lo que viene del disco, sin fiarse: solo libreas que existen, sin repetir. */
function limpia(inv) {
    if (!Array.isArray(inv)) return [];
    return Array.from(new Set(inv.filter((id) => librea(id))));
}

/** Al entrar: el inventario limpio y la puesta, si ya no vale, a la de serie. */
function alEntrar(ship) {
    ship.pinturasInv = limpia(ship.pinturasInv);
    if (typeof ship.pintura !== 'string' || (ship.pintura !== '' && !tiene(ship, ship.pintura))) ship.pintura = '';
}

function paraCliente(ship) {
    return { inventario: limpia(ship.pinturasInv), todo: todo(), puesta: ship.pintura || '' };
}

/** El catalogo con los canales completos (los que no dice una librea, de serie). */
function catalogoParaCliente() {
    const out = {};
    for (const [id, l] of Object.entries(LIBREAS)) {
        const canales = Object.assign({}, SERIE, l.canales);
        if (!l.canales.franja) canales.franja = canales.primario;
        out[id] = { nombre: l.nombre, precio: l.precio, canales };
    }
    return out;
}

/**
 * La matricula del costado (17/10/2026): un codigo fijo por piloto, del tipo
 * "CL-4817", sacado de un hash de su token (o del id, si no tiene: NPC).
 * No se guarda: sale igual siempre. No es unica (10 000 codigos), es un
 * rotulo; el hash no deja sacar nada del token.
 */
const _matriculas = new WeakMap();

function matricula(ship) {
    const base = String((ship && (ship.token || ship.id)) || '');
    if (!base) return '';
    const hecha = _matriculas.get(ship);
    if (hecha && hecha[0] === base) return hecha[1];
    let h = 0x811c9dc5;
    for (let i = 0; i < base.length; i++) {
        h ^= base.charCodeAt(i);
        h = Math.imul(h, 0x01000193) >>> 0;
    }
    const m = 'CL-' + String(h % 10000).padStart(4, '0');
    _matriculas.set(ship, [base, m]);
    return m;
}


module.exports = { LIBREAS, SERIE, MAX_ID, todo, librea, tiene, compra, pon, limpia, alEntrar, paraCliente, catalogoParaCliente, matricula };
