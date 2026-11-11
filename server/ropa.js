/**
 * ROPA DEL PILOTO: PRENDAS SUELTAS, PROPIEDAD Y LO QUE LLEVA PUESTO
 *
 * La ropa se COMPRA por prendas (un casco, unas botas) o por conjuntos
 * enteros, que salen con descuento. Lo comprado es para siempre y vale para
 * los dos cuerpos: una prenda se identifica por su id LOGICA ("Piloto_Casco"),
 * la misma en el masculino y en el femenino (ver tools/genera_catalogo_ropa.js,
 * que escribe catalogo_ropa.json a partir del catalogo del personaje).
 *
 * Lo que se lleva puesto es el LOOK: una cadena compacta y facil de validar,
 *
 *     "<Cuerpo>|<id>,<id>,..."      p. ej. "Masculino|Piloto_Mono,Comando_Pesado_Casco"
 *
 * con una prenda como mucho por hueco. Se pueden mezclar prendas de conjuntos
 * distintos; lo que no se puede es ponerse lo que no se tiene.
 *
 * Modulo puro, como deco_tienda.js: muta la nave y devuelve un resultado.
 * NAVES_ROPA_TODO=1 abre todo el catalogo gratis (bancos de pruebas).
 */

const CATALOGO = require('./catalogo_ropa.json');

const CUERPOS = ['Masculino', 'Femenino'];
const MAX_LOOK = 600;


function todo() {
    return process.env.NAVES_ROPA_TODO === '1';
}

function pieza(id) {
    return Object.prototype.hasOwnProperty.call(CATALOGO.piezas, id) ? CATALOGO.piezas[id] : null;
}

function conjunto(nombre) {
    return Object.prototype.hasOwnProperty.call(CATALOGO.conjuntos, nombre) ? CATALOGO.conjuntos[nombre] : null;
}


function _inv(ship) {
    if (!Array.isArray(ship.ropaInv)) ship.ropaInv = [];
    return ship.ropaInv;
}

/** Si tiene esa prenda (el kit y NAVES_ROPA_TODO cuentan). */
function tiene(ship, id) {
    if (todo()) return !!pieza(id);
    return _inv(ship).includes(id);
}


/** El traje de la primera vez, una sola vez por piloto. */
function daKit(ship) {
    if (ship.ropaKit === true) return false;
    const c = conjunto(CATALOGO.kit);
    const inv = _inv(ship);
    for (const id of (c ? c.piezas : [])) if (!inv.includes(id)) inv.push(id);
    ship.ropaKit = true;
    return true;
}


/**
 * Compra una prenda (`que.id`) o un conjunto entero (`que.conjunto`). Del
 * conjunto solo se cobra lo que falta: quien ya tiene el casco paga el resto
 * con el mismo descuento.
 */
function compra(ship, que) {
    let ids;
    let coste;
    if (que && que.conjunto) {
        const c = conjunto(String(que.conjunto));
        if (!c) return { ok: false, motivo: 'conjunto_desconocido' };
        ids = c.piezas.filter((id) => !tiene(ship, id));
        if (ids.length === 0) return { ok: false, motivo: 'ya_lo_tienes' };
        const suma = c.piezas.reduce((s, id) => s + pieza(id).precio, 0);
        const falta = ids.reduce((s, id) => s + pieza(id).precio, 0);
        // El precio del conjunto, en proporcion a lo que falta.
        coste = Math.round(c.precio * (falta / suma) / 5) * 5;
    } else {
        const id = String((que && que.id) || '');
        const p = pieza(id);
        if (!p) return { ok: false, motivo: 'prenda_desconocida' };
        if (tiene(ship, id)) return { ok: false, motivo: 'ya_lo_tienes' };
        ids = [id];
        coste = p.precio;
    }
    if (!((ship.credits || 0) >= coste)) return { ok: false, motivo: 'sin_creditos', coste };
    ship.credits -= coste;
    const inv = _inv(ship);
    for (const id of ids) if (!inv.includes(id)) inv.push(id);
    return { ok: true, ids, coste };
}


/**
 * Lee un look. Devuelve {ok, cuerpo, ids} o {ok:false, motivo}. Con `ship`,
 * comprueba ademas que todo lo que lleva sea suyo.
 */
function leeLook(look, ship) {
    const txt = String(look || '');
    if (txt.length === 0 || txt.length > MAX_LOOK) return { ok: false, motivo: 'look_invalido' };
    const partes = txt.split('|');
    if (partes.length !== 2 || !CUERPOS.includes(partes[0])) return { ok: false, motivo: 'cuerpo_invalido' };
    const cuerpo = partes[0];
    const ids = partes[1] === '' ? [] : partes[1].split(',');
    const huecos = new Set();
    for (const id of ids) {
        const p = pieza(id);
        if (!p || !p.cuerpos.includes(cuerpo)) return { ok: false, motivo: 'prenda_invalida', id };
        if (huecos.has(p.slot)) return { ok: false, motivo: 'hueco_repetido', id };
        huecos.add(p.slot);
        if (ship && !tiene(ship, id)) return { ok: false, motivo: 'no_es_tuya', id };
    }
    return { ok: true, cuerpo, ids };
}


/** El look de un conjunto entero en un cuerpo. */
function lookDeConjunto(nombre, cuerpo) {
    const c = conjunto(nombre);
    if (!c) return '';
    return (CUERPOS.includes(cuerpo) ? cuerpo : 'Masculino') + '|'
        + c.piezas.filter((id) => pieza(id).cuerpos.includes(cuerpo)).join(',');
}


/**
 * El nombre de atuendo "de siempre" (footAtuendo) que corresponde a un look:
 * el conjunto del que mas prendas lleva, con su prefijo de cuerpo. Lo usan
 * los clientes viejos y los sitios que solo saben de conjuntos enteros.
 */
function atuendoDeLook(look) {
    const r = leeLook(look);
    if (!r.ok || r.ids.length === 0) return '';
    const cuenta = {};
    for (const id of r.ids) cuenta[pieza(id).conjunto] = (cuenta[pieza(id).conjunto] || 0) + 1;
    const mejor = Object.keys(cuenta).sort((a, b) => cuenta[b] - cuenta[a])[0];
    return (r.cuerpo === 'Femenino' ? 'Femenino_' : '') + mejor;
}


/** Lo que viene del disco, sin fiarse: solo prendas que existen, sin repetir. */
function limpia(inv) {
    if (!Array.isArray(inv)) return [];
    return Array.from(new Set(inv.map(String).filter((id) => pieza(id))));
}

function paraCliente(ship) {
    return { inventario: limpia(ship.ropaInv), todo: todo() };
}

function catalogoParaCliente() {
    return { piezas: CATALOGO.piezas, conjuntos: CATALOGO.conjuntos, kit: CATALOGO.kit };
}


module.exports = {
    CUERPOS, MAX_LOOK, todo, pieza, conjunto, tiene, daKit, compra, leeLook, lookDeConjunto,
    atuendoDeLook, limpia, paraCliente, catalogoParaCliente,
};
