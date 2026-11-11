/**
 * ============================================================
 *  MEJORAS POR DECORACION
 *
 *  Los muebles FABRICADOS en el taller (taller.js, planos "deco_*") dan una
 *  mejora pequeña segun su categoria. Los comprados en la tienda siguen
 *  siendo decoracion pura: no dan nada.
 *
 *  LA MEJORA DEPENDE DEL MATERIAL, NO DEL NUMERO DE PIEZAS. Cada pieza
 *  aporta a su funcion `material x calidad` puntos, y el material sale del
 *  tamaño del modelo (lo mismo que pide el taller al fabricarla). Diez
 *  lamparas pequeñas suman lo mismo que dos grandes con el mismo mineral:
 *  ninguna es "la buena" y cada uno pone la que le guste.
 *
 *  RENDIMIENTOS DECRECIENTES sobre los puntos de la funcion:
 *      valor = tope · (1 − e^(−puntos / escala))
 *  La primera pieza da mucho y la quinta casi nada, asi que compensa un
 *  poco de todo antes que sesenta macetas.
 *
 *  Las de casa cuentan en la casa del piloto; las de nave, en su nave.
 *  Funciones puras sobre las listas de objetos: se prueba con node
 *  (tests/deco_mejoras.js).
 * ============================================================
 */

const Deco = require('./decoracion');

// `tope`: lo maximo que da la funcion. `entero`: se redondea (puntos de
// experimentacion). `menos`: la mejora resta (el desgaste va mas lento).
const FUNCIONES = {
    // --- Casa ---
    experimentacion: {
        ambito: 'casa', nombre: 'Taller', efecto: 'puntos de experimentación', tope: 2, escala: 70, entero: true,
        cats: ['taller', 'herramientas_pequenas', 'escritorio'],
    },
    precision: {
        ambito: 'casa', nombre: 'Luz y tecnología', efecto: 'éxito al experimentar', tope: 0.08, escala: 70,
        cats: ['iluminacion', 'tecnologia', 'tecnologia_pequena', 'hologramas', 'droides'],
    },
    almacen: {
        ambito: 'casa', nombre: 'Almacenaje', efecto: 'capacidad del almacén', tope: 0.15, escala: 70,
        cats: ['almacenaje', 'rustico', 'exterior', 'vehiculos'],
    },
    descanso: {
        ambito: 'casa', nombre: 'Descanso', efecto: 'velocidad de la producción en serie', tope: 0.15, escala: 70,
        cats: ['dormitorio', 'bano', 'gimnasio', 'cocina', 'vajilla', 'cantina', 'salon'],
    },
    prestigio: {
        ambito: 'casa', nombre: 'Prestigio', efecto: 'reputación de fabricante por venta', tope: 0.15, escala: 70,
        cats: ['trofeos', 'veterano', 'arte', 'arquitectura', 'elegante', 'moderno', 'adornos', 'adornos_pequenos',
            'miniaturas', 'tematico', 'plantas', 'juegos', 'juegos_pequenos'],
    },
    // --- Nave ---
    bodega: {
        ambito: 'nave', nombre: 'Bodega', efecto: 'capacidad de la bodega', tope: 0.10, escala: 70,
        cats: ['nave_bodega'],
    },
    enfermeria: {
        ambito: 'nave', nombre: 'Enfermería', efecto: 'curación de los botiquines', tope: 0.15, escala: 50,
        cats: ['nave_enfermeria'],
    },
    puente: {
        ambito: 'nave', nombre: 'Puente', efecto: 'alcance del detector de yacimientos', tope: 0.15, escala: 70,
        cats: ['nave_puente', 'nave_tecnologia', 'nave_droides'],
    },
    cocina: {
        ambito: 'nave', nombre: 'Cocina y camarote', efecto: 'desgaste de las piezas montadas', tope: 0.15, escala: 70, menos: true,
        cats: ['nave_cocina', 'nave_camarote', 'nave_pasillo', 'nave_pasaje'],
    },
    humor: {
        ambito: 'nave', nombre: 'Ambiente', efecto: 'humor de la IA de a bordo', tope: 1, escala: 60,
        cats: ['nave_plantas', 'nave_luces', 'nave_ocio', 'nave_mascotas', 'nave_trofeos'],
    },
};
const IDS = Object.keys(FUNCIONES);

const FUNCION_DE_CATEGORIA = {};
for (const [id, f] of Object.entries(FUNCIONES)) for (const c of f.cats) FUNCION_DE_CATEGORIA[c] = id;


/** Unidades de mineral que lleva un modelo: de 2 (un vaso) a 40 (una cama). */
function material(tipo) {
    const e = typeof tipo === 'string' ? Deco.deCatalogo(tipo) : tipo;
    if (!e) return 0;
    const v = e.ancho * e.fondo * Math.max(0.02, e.alto);
    return Math.max(2, Math.min(40, Math.round(2 + 28 * Math.sqrt(v))));
}

function funcionDe(tipo) {
    const e = Deco.deCatalogo(tipo);
    return e ? (FUNCION_DE_CATEGORIA[e.categoria] || '') : '';
}

/** Puntos que aporta un objeto colocado: 0 si no es fabricado. */
function puntosDe(o) {
    const cal = Number(o && o.cal);
    if (!(cal > 0)) return 0;
    return material(o.tipo) * Math.min(1, cal);
}

function valorDe(f, puntos) {
    const v = f.tope * (1 - Math.exp(-puntos / f.escala));
    return f.entero ? Math.round(v) : Math.round(v * 1000) / 1000;
}

/**
 * Las funciones de un ambito con esos objetos colocados:
 * {id: {puntos, piezas, valor}}. Solo cuentan las del ambito.
 */
function calcula(objetos, ambito) {
    const out = {};
    for (const id of IDS) if (FUNCIONES[id].ambito === ambito) out[id] = { puntos: 0, piezas: 0, valor: 0 };
    for (const o of (Array.isArray(objetos) ? objetos : [])) {
        const id = funcionDe(o.tipo);
        if (!id || !out[id]) continue;
        const p = puntosDe(o);
        if (!(p > 0)) continue;
        out[id].puntos += p;
        out[id].piezas++;
    }
    for (const [id, x] of Object.entries(out)) {
        x.puntos = Math.round(x.puntos * 10) / 10;
        x.valor = valorDe(FUNCIONES[id], x.puntos);
    }
    return out;
}

function deCasa(casa) {
    return calcula(casa && casa.objetos, 'casa');
}

function deNave(ship) {
    return calcula(ship && ship.decoNave, 'nave');
}

function _casaDe(ship) {
    if (!ship || !ship.token) return null;
    try { return require('./viviendas').deLJugador(ship.token); } catch (e) { return null; }
}

/** El valor de una funcion para ese piloto (su casa o su nave). 0 si no tiene. */
function bono(ship, id, casa) {
    const f = FUNCIONES[id];
    if (!f) return 0;
    const m = f.ambito === 'casa' ? deCasa(casa !== undefined ? casa : _casaDe(ship)) : deNave(ship);
    return m[id] ? m[id].valor : 0;
}

/** "+1 punto", "+8 %", "−12 %"... */
function textoValor(f, v) {
    if (!(v > 0) && f !== FUNCIONES.humor) return 'nada todavía';
    if (f.entero) return '+' + v + (v === 1 ? ' punto' : ' puntos');
    if (f === FUNCIONES.humor) return v >= 0.66 ? 'de muy buen humor' : (v >= 0.33 ? 'de buen humor' : (v > 0 ? 'algo más animada' : 'como siempre'));
    const pc = Math.round(v * 1000) / 10;
    return (f.menos ? '−' : '+') + String(pc).replace('.', ',') + ' %';
}

function listaParaCliente(m) {
    return Object.entries(m).map(([id, x]) => {
        const f = FUNCIONES[id];
        return { id, nombre: f.nombre, efecto: f.efecto, cats: f.cats, puntos: x.puntos, piezas: x.piezas,
            valor: x.valor, tope: f.tope, texto: textoValor(f, x.valor) };
    });
}

/** Lo que se le manda al cliente: las mejoras de su casa y de su nave. */
function paraCliente(ship, casa) {
    return {
        casa: listaParaCliente(deCasa(casa !== undefined ? casa : _casaDe(ship))),
        nave: listaParaCliente(deNave(ship)),
    };
}


module.exports = {
    FUNCIONES, IDS, FUNCION_DE_CATEGORIA,
    material, funcionDe, puntosDe, valorDe, calcula, deCasa, deNave, bono, textoValor, paraCliente,
};
