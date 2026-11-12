/**
 * CAJAS DE CARGA: mercancia fisica y persistente.
 *
 * Una caja existe de verdad: tiene id, producto, peso, dueño, origen y
 * destino, un estado (0-100) y un HISTORIAL -recogida, cargada, golpe,
 * entregada-, y esta siempre en UN sitio:
 *
 *   {tipo:'muelle',   puestoId, ranura, nivel}   en un pale del muelle de un puesto
 *   {tipo:'mano',     token, previa}             en brazos de un piloto
 *   {tipo:'suelo',    planetId, nx,ny,nz, r, giro}   soltada en el suelo
 *   {tipo:'bodega',   token, x,y,z, giro, amarrada, anclaje}   en la bodega de una nave
 *   {tipo:'entregada', puestoId, bahia, t}
 *   {tipo:'vendida',  ciudadId|puestoId, t}      mineral refinado vendido
 *   {tipo:'casa',     token, casaId}            en el almacen de la vivienda
 *   {tipo:'perdida',  motivo, t}
 *
 * `mueve` es la UNICA funcion que cambia la ubicacion. Comprueba que la caja
 * esta donde el que la mueve cree que esta -si dos peticiones compiten por la
 * misma caja, la segunda falla en vez de duplicarla- y guarda en disco en el
 * acto (.tmp + rename): un cierre del servidor no puede dejar una caja en dos
 * sitios ni en ninguno. Es la leccion del bug de duplicacion por lista de ids.
 *
 * Puro respecto a la red: no sabe de sockets. server.js valida la geometria
 * (distancias, bodega) y llama aqui.
 */

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const { DATA } = require('./rutas');
const TALLAS = require('./cajas_tallas.json').tallas;

const ARCHIVO = () => path.join(DATA, 'cajas.json');
const PURGA_DIAS = 7;
const HISTORIAL_MAX = 40;

// Que se transporta. La categoria decide el trato (y el modelo): frágil no
// admite nada encima y sufre mas con los golpes; refrigerada necesita frio;
// peligrosa, licencia y contencion; valiosa, fianza.
const PRODUCTOS = {
    componentes: { nombre: 'Componentes industriales', categoria: 'normal', tallas: ['M', 'L'], valorKg: 18 },
    herramientas: { nombre: 'Herramientas', categoria: 'normal', tallas: ['S', 'M'], valorKg: 14 },
    repuestos: { nombre: 'Repuestos', categoria: 'normal', tallas: ['S', 'M'], valorKg: 16 },
    alimentos: { nombre: 'Alimentos', categoria: 'refrigerada', tallas: ['M'], valorKg: 6, temp: [2, 6] },
    medicamentos: { nombre: 'Medicamentos', categoria: 'refrigerada', tallas: ['S'], valorKg: 90, temp: [2, 6] },
    muestras: { nombre: 'Muestras biológicas', categoria: 'fragil', tallas: ['S'], valorKg: 60, fragilidad: 0.8 },
    cristal: { nombre: 'Cristal industrial', categoria: 'fragil', tallas: ['M'], valorKg: 30, fragilidad: 0.8 },
    reactivos: { nombre: 'Reactivos químicos', categoria: 'peligrosa', tallas: ['M'], valorKg: 25 },
    nucleos: { nombre: 'Núcleos tecnológicos', categoria: 'valiosa', tallas: ['S'], valorKg: 260 },
    // Lo sencillo de cada puesto: todos tienen algo que un novato con el
    // explorador pueda llevar (sin frio, sin licencia) -ver contratos.esMenor-.
    grano: { nombre: 'Grano y semillas', categoria: 'normal', tallas: ['S', 'M'], valorKg: 5 },
    instrumental: { nombre: 'Instrumental científico', categoria: 'fragil', tallas: ['S'], valorKg: 45, fragilidad: 0.6 },
    // MINERAL REFINADO: lo que suelta la refineria de a bordo (refineria.js),
    // REFINADO_UNIDADES de mineral prensadas en una caja metalica. No es de
    // ningun contrato: es del piloto, que la vende cuando y donde quiera o la
    // guarda en casa. `mineral` es el nombre del ore en economy.js; el valor
    // NO se fija aqui sino al venderla, con los precios de ese momento.
    ref_feldespato: { nombre: 'Feldespato refinado', categoria: 'mineral', tallas: ['M'], mineral: 'Feldespato', kg: 96 },
    ref_corindon: { nombre: 'Corindón refinado', categoria: 'mineral', tallas: ['M'], mineral: 'Corindón', kg: 104 },
    ref_agua_pesada: { nombre: 'Agua Pesada refinada', categoria: 'mineral', tallas: ['M'], mineral: 'Agua Pesada', kg: 88 },
    ref_piroxeno: { nombre: 'Piroxeno refinado', categoria: 'mineral', tallas: ['M'], mineral: 'Piroxeno', kg: 118 },
    ref_salmuera: { nombre: 'Sales de litio', categoria: 'mineral', tallas: ['M'], mineral: 'Salmuera', kg: 84 },
    ref_cristal_abisal: { nombre: 'Cristal Abisal tallado', categoria: 'mineral', tallas: ['M'], mineral: 'Cristal Abisal', kg: 110 },
    ref_clatrato: { nombre: 'Clatrato estabilizado', categoria: 'mineral', tallas: ['M'], mineral: 'Clatrato de Gas', kg: 92 },
};

const FRAGILIDAD = { normal: 0.15, fragil: 0.8, refrigerada: 0.3, peligrosa: 0.35, valiosa: 0.4, mineral: 0.1 };

// Cuantas unidades de mineral lleva una caja de refinado.
const REFINADO_UNIDADES = 5;

/** El id de producto refinado de un mineral ('Agua Pesada' -> 'ref_agua_pesada'), o ''. */
function productoRefinado(mineral) {
    for (const [id, p] of Object.entries(PRODUCTOS)) if (p.mineral === mineral) return id;
    return '';
}

/** ¿Es una caja de mineral refinado? */
function esRefinado(caja) {
    return !!(caja && caja.mineral);
}

let estado = null;   // { version, seq, cajas: { id: caja } }

function _vacio() {
    return { version: 1, seq: 48000, cajas: {} };
}

function carga() {
    try {
        const d = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
        estado = (d && d.cajas) ? d : _vacio();
    } catch (e) {
        estado = _vacio();
    }
    return estado;
}

function _estado() {
    if (!estado) carga();
    return estado;
}

function guarda() {
    const e = _estado();
    try {
        fs.mkdirSync(DATA, { recursive: true });
        const tmp = ARCHIVO() + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify(e));
        fs.renameSync(tmp, ARCHIVO());
    } catch (err) {
        console.error('[CAJAS] no se pudo guardar:', err.message);
    }
}

function producto(id) {
    return PRODUCTOS[id] || null;
}

function _kg(talla, semilla) {
    const t = TALLAS[talla];
    const u = Math.abs(Math.sin(semilla * 12.9898) * 43758.5453) % 1;
    return Math.round(t.kg[0] + (t.kg[1] - t.kg[0]) * u);
}

/**
 * Crea una caja en `ubicacion`. `datos`: producto, talla, token (dueño: quien
 * la tiene que transportar), contratoId, empresaId, origen, destino.
 */
function crea(datos, ubicacion, ahora = Date.now()) {
    const e = _estado();
    const p = producto(datos.producto);
    if (!p) throw new Error('producto desconocido: ' + datos.producto);
    const talla = datos.talla && TALLAS[datos.talla] ? datos.talla : p.tallas[0];
    e.seq += 1 + (e.seq % 7);
    const id = 'C' + e.seq;
    const kg = Number.isFinite(datos.kg) ? datos.kg : (p.kg || _kg(talla, e.seq));
    const caja = {
        id,
        producto: datos.producto,
        nombre: p.nombre,
        categoria: p.categoria,
        talla,
        kg,
        valor: Math.round(kg * p.valorKg),
        fragilidad: p.fragilidad || FRAGILIDAD[p.categoria],
        temp: p.temp ? { min: p.temp[0], max: p.temp[1], actual: (p.temp[0] + p.temp[1]) / 2 } : null,
        token: datos.token || '',
        contratoId: datos.contratoId || '',
        empresaId: datos.empresaId || '',
        origen: datos.origen || '',
        destino: datos.destino || '',
        estado: 100,
        siempreAmarrada: true,
        historial: [{ t: ahora, suceso: 'creada', lugar: datos.origen || '' }],
        ubicacion,
    };
    if (p.mineral) {
        caja.mineral = p.mineral;
        caja.unidades = Number.isFinite(datos.unidades) ? datos.unidades : Ajustes.valor('refinado_unidades');
        caja.valor = 0;
        // La calidad del lote del que salio (lotes.js). Refinar purifica: la
        // refineria le sube la pureza un 10 %, que es lo que hace que fabricar
        // con cajas refinadas valga mas que con mineral suelto.
        if (datos.attr && typeof datos.attr === 'object') {
            const a = {};
            for (const k of ['pur', 'dur', 'con', 'ene', 'est']) a[k] = Math.max(1, Math.min(1000, Math.round(Number(datos.attr[k]) || 300)));
            caja.attr = a;
            caja.lote = String(datos.lote || '');
        }
    }
    e.cajas[id] = caja;
    guarda();
    return caja;
}

function get(id) {
    return _estado().cajas[id] || null;
}

function _anota(caja, suceso, lugar, ahora) {
    caja.historial.push({ t: ahora, suceso, lugar: lugar || '' });
    if (caja.historial.length > HISTORIAL_MAX) caja.historial.splice(1, caja.historial.length - HISTORIAL_MAX);
}

/**
 * Mueve la caja `id` a `nueva` si ahora mismo esta en un sitio de tipo
 * `desde` (cadena o lista) y, si se da, de ese `token`. La unica puerta.
 */
function mueve(id, desde, nueva, suceso, lugar, opciones = {}) {
    const caja = get(id);
    if (!caja) return { ok: false, motivo: 'caja_desconocida' };
    const tipos = Array.isArray(desde) ? desde : [desde];
    if (!tipos.includes(caja.ubicacion.tipo)) return { ok: false, motivo: 'no_esta_ahi', caja };
    if (opciones.token && caja.ubicacion.token !== undefined && caja.ubicacion.token !== opciones.token) {
        return { ok: false, motivo: 'no_es_tuya', caja };
    }
    caja.ubicacion = nueva;
    _anota(caja, suceso, lugar, opciones.ahora || Date.now());
    guarda();
    return { ok: true, caja };
}

/** Cambia algo de la caja que no es su sitio (amarre, estado, temperatura). */
function actualiza(id, cambios, suceso, lugar, ahora = Date.now()) {
    const caja = get(id);
    if (!caja) return null;
    for (const [k, v] of Object.entries(cambios)) {
        if (k === 'ubicacion') continue;
        caja[k] = v;
    }
    if (suceso) _anota(caja, suceso, lugar, ahora);
    guarda();
    return caja;
}

/** Cambia campos de la ubicacion ACTUAL (amarrada, anclaje, posicion en la bodega). */
function ajustaUbicacion(id, cambios, suceso, lugar, ahora = Date.now(), guardar = true) {
    const caja = get(id);
    if (!caja) return null;
    Object.assign(caja.ubicacion, cambios);
    if (suceso) _anota(caja, suceso, lugar, ahora);
    if (guardar) guarda();
    return caja;
}

function _filtra(fn) {
    return Object.values(_estado().cajas).filter(fn);
}

function enMano(token) {
    return _filtra((c) => c.ubicacion.tipo === 'mano' && c.ubicacion.token === token)[0] || null;
}

function enBodega(token) {
    return _filtra((c) => c.ubicacion.tipo === 'bodega' && c.ubicacion.token === token);
}

function enMuelle(puestoId) {
    return _filtra((c) => c.ubicacion.tipo === 'muelle' && c.ubicacion.puestoId === puestoId);
}

/** Las cajas guardadas en el almacen de una casa. */
function enCasa(casaId) {
    return _filtra((c) => c.ubicacion.tipo === 'casa' && c.ubicacion.casaId === casaId);
}

/**
 * CRAFTEO (todavia sin usar): las `n` primeras cajas de refinado de `mineral`
 * que el piloto tiene en su casa, o null si no le llegan. Quien fabrique algo
 * las pasara a {tipo:'perdida', motivo:'consumida'} con `mueve`, una a una,
 * para que una receta a medias nunca duplique material.
 */
function refinadoParaCraftear(casaId, mineral, n) {
    const hay = enCasa(casaId).filter((c) => c.mineral === mineral);
    return hay.length >= n ? hay.slice(0, n) : null;
}

function enSuelo(planetId) {
    return _filtra((c) => c.ubicacion.tipo === 'suelo' && c.ubicacion.planetId === planetId);
}

function deContrato(contratoId) {
    return _filtra((c) => c.contratoId === contratoId);
}

/** Todas las cajas vivas (ni entregadas ni perdidas). */
function vivas() {
    return _filtra((c) => c.ubicacion.tipo !== 'entregada' && c.ubicacion.tipo !== 'perdida'
        && c.ubicacion.tipo !== 'vendida');
}

/** Ranura libre del muelle de un puesto (con hasta dos alturas por pale). */
function ranuraLibre(puestoId, nRanuras) {
    const ocupadas = new Map();
    for (const c of enMuelle(puestoId)) {
        const k = c.ubicacion.ranura;
        ocupadas.set(k, (ocupadas.get(k) || 0) + 1);
    }
    for (let nivel = 0; nivel < 2; nivel++) {
        for (let r = 1; r <= nRanuras; r++) {
            if ((ocupadas.get(r) || 0) === nivel) return { ranura: r, nivel };
        }
    }
    return null;
}

/** Lo que ve el cliente de una caja (sin tokens ajenos). */
function paraCliente(caja, tokenQueMira) {
    const u = Object.assign({}, caja.ubicacion);
    const mia = caja.token === tokenQueMira;
    if (u.token !== undefined) {
        u.mia = u.token === tokenQueMira;
        delete u.token;
    }
    delete u.previa;
    return {
        id: caja.id, producto: caja.producto, nombre: caja.nombre, categoria: caja.categoria,
        talla: caja.talla, kg: caja.kg, valor: caja.valor, estado: Math.round(caja.estado),
        temp: caja.temp, contratoId: caja.contratoId, origen: caja.origen, destino: caja.destino,
        mia, ubicacion: u, fuga: !!caja.fuga, rescate: !!caja.rescate,
        mineral: caja.mineral || '', unidades: caja.unidades || 0,
        attr: caja.attr || null, lote: caja.lote || '',
        historial: mia ? caja.historial.slice(-8) : [],
    };
}

/** Borra del registro lo entregado o perdido hace mas de una semana. */
function purga(ahora = Date.now()) {
    const e = _estado();
    const limite = ahora - Ajustes.valor('cajas_purga_dias') * 86400000;
    let n = 0;
    for (const [id, c] of Object.entries(e.cajas)) {
        const u = c.ubicacion;
        if ((u.tipo === 'entregada' || u.tipo === 'perdida' || u.tipo === 'vendida') && (u.t || 0) < limite) {
            delete e.cajas[id];
            n++;
        }
    }
    if (n) guarda();
    return n;
}

function _reinicia() {
    estado = _vacio();
}

module.exports = {
    PRODUCTOS,
    FRAGILIDAD,
    REFINADO_UNIDADES,
    productoRefinado,
    esRefinado,
    enCasa,
    refinadoParaCraftear,
    TALLAS,
    carga,
    guarda,
    producto,
    crea,
    get,
    mueve,
    actualiza,
    ajustaUbicacion,
    enMano,
    enBodega,
    enMuelle,
    enSuelo,
    deContrato,
    vivas,
    ranuraLibre,
    paraCliente,
    purga,
    _reinicia,
};
