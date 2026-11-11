// ============================================================
//  DECORACION DE VIVIENDAS
//
//  El dueño de una casa la amuebla con objetos del catalogo. El servidor
//  es la unica autoridad sobre DONDE puede ir cada cosa: el cliente
//  propone una posicion y un giro, y aqui se valida, se AJUSTA -una
//  pieza de pared se pega al muro, una de techo cuelga- y se guarda. Lo
//  que el cliente ve mientras apunta es solo una sugerencia; lo que
//  queda puesto es lo que contesta esta funcion.
//
//  COORDENADAS: locales a la casa, en metros. El origen es el centro de
//  la parcela a nivel de cubierta, +x a la derecha, +z hacia la PUERTA
//  (la pared delantera) y el giro es alrededor de la vertical, en
//  radianes. Con giro 0 el FRENTE del objeto mira a -z, es decir, hacia
//  el fondo de la casa dando la espalda a la puerta: es la convencion de
//  los modelos (frente a -Z de Godot).
//
//  LAS MEDIDAS DE LA CASA salen de PlanetHousing.gd. Aqui se repiten
//  porque el servidor no puede leer un .gd, y por eso hay un banco
//  (tests/decoracion.js) que las compara con las del cliente: si alguien
//  cambia el tamaño de la casa en un lado y no en el otro, falla.
// ============================================================

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');

const Viviendas = require('./viviendas.js');

const CATALOGO_ARCHIVO = path.join(__dirname, 'catalogo_decoracion.json');
const APILADO_ARCHIVO = path.join(__dirname, 'catalogo_apilado.json');

// APOYO LIBRE: una pieza de suelo se apoya en CUALQUIER cosa cuya cara superior
// tenga su centro debajo, se salga o no por los bordes -como en la vida real,
// se sostiene mientras su centro este sobre el soporte-. Sin rejilla ni
// anclajes: la posicion es la que se apunta, al milimetro.

// --- La casa (espejo de PlanetHousing.gd) ---
const CASA = {
    ancho: 9.0,          // ANCHO
    fondo: 7.0,          // FONDO
    alto: 3.0,           // ALTO_PARED
    grosor: 0.35,        // GROSOR
    puertaAncho: 1.8,    // PUERTA_ANCHO
    vueloTecho: 0.6,     // TECHO_VUELO
};

// Holgura que se deja a las paredes y entre una pieza y otra, para que
// nada quede exactamente enrasado y parpadee.
const MARGEN = 0.03;

// Cuanto se aleja del borde de la parcela una pieza de exterior.
const MARGEN_PARCELA = 0.30;

// Zona delante y detras de la puerta que ninguna pieza de suelo puede
// ocupar: si se tapa la puerta, se encierra el jugador dentro de su casa.
const PUERTA_LIBRE_X = CASA.puertaAncho / 2 + 0.6;
const PUERTA_LIBRE_Z0 = CASA.fondo / 2 - 1.3;
const PUERTA_LIBRE_Z1 = CASA.fondo / 2 + 3.5;

// Las piezas de menos de esto de alto -alfombras- no estorban: se pisan y
// se pueden poner otras encima.
const ALTO_PLANO = 0.06;

const MAX_OBJETOS = 150;

// A que distancia del centro de la casa hay que estar para amueblarla.
const ALCANCE_EDICION = 70.0;

const TWO_PI = Math.PI * 2;

// Si algo puede quedar encima de otra pieza, en metros, y cuanto puede subir
// una pila: nunca hasta el techo.
const HOLGURA_TECHO = MARGEN;

let catalogo = null;     // id -> entrada
let lista = null;        // en orden del archivo


// Los dos archivos se pueden cambiar solo para los bancos de pruebas.
function cargaCatalogo(archivo = CATALOGO_ARCHIVO, archivoApilado = APILADO_ARCHIVO) {
    catalogo = new Map();
    lista = [];
    let apilado = {};
    try {
        apilado = (JSON.parse(fs.readFileSync(archivoApilado, 'utf8')).piezas) || {};
    } catch (e) {
        console.log('[DECORACION] sin catalogo de apilado: ' + e.message);
    }
    try {
        const bruto = JSON.parse(fs.readFileSync(archivo, 'utf8'));
        for (const o of (bruto.objetos || [])) {
            if (!o || typeof o.id !== 'string') continue;
            if (!(o.ancho > 0) || !(o.fondo > 0) || !(o.alto > 0)) continue;
            const e = {
                id: o.id,
                nombre: o.nombre || o.id,
                categoria: o.categoria || '',
                montaje: o.montaje || 'suelo',
                ambito: o.ambito || 'interior',
                modelo: o.modelo || '',
                ancho: o.ancho,
                fondo: o.fondo,
                alto: o.alto,
                elevacion: o.elevacion || 0,
                superficie: 0,
                apoyable: false,
                precio: 0,
            };
            // Apilado. Toda pieza de suelo con cuerpo (no una alfombra) sostiene cosas:
            // su cara superior medida si la hay, y si no, su altura total. Y toda pieza
            // de suelo se puede apoyar en lo que sea, salvo que se diga que no.
            const ap = apilado[o.id] || {};
            e.superficie = 0;
            if (e.montaje === 'suelo') {
                // Una tapa indicada a mano vale aunque la pieza sea baja -una bandeja, un
                // tablero de ajedrez-; sin ella, solo sostiene lo que tiene cuerpo.
                if (Number.isFinite(ap.superficie) && ap.superficie > 0) e.superficie = Math.min(ap.superficie, e.alto);
                else if (e.alto >= ALTO_PLANO) e.superficie = e.alto;
            }
            e.apoyable = e.montaje === 'suelo' && ap.apoyable !== false;
            // Un precio puesto a mano en el catalogo manda (los asientos de pasaje:
            // por volumen, el banco de dos plazas saldria mas caro que la butaca).
            e.precio = o.precio > 0 ? o.precio : precioDe(e);
            // ASIENTOS DE PASAJE (viajeros.js): la clase y donde va la cadera de
            // cada plaza, [x, y, z] en ejes de la pieza (frente a -z).
            if (Array.isArray(o.plazas) && o.plazas.length) {
                e.clase = String(o.clase || 'banco');
                e.plazas = o.plazas.filter((q) => Array.isArray(q) && q.length === 3 && q.every(Number.isFinite));
                // Donde se agarra el de cada plaza ([izq, der]), para la pose (PoseSentada.gd).
                if (Array.isArray(o.manos)) e.manos = o.manos;
            }
            catalogo.set(e.id, e);
            lista.push(e);
        }
    } catch (e) {
        console.log('[DECORACION] no se pudo leer el catalogo: ' + e.message);
    }
}


function deCatalogo(id) {
    if (!catalogo) cargaCatalogo();
    return catalogo.get(id) || null;
}


// PRECIOS. Salen del tamano de la pieza -su volumen a un exponente que sube poco, para
// que un plato cueste decenas y un sofa cientos-, con un recargo por categoria: lo
// tecnologico y lo elegante valen mas, lo rustico menos. Redondeados a 5.
const RECARGO = {
    tecnologia: 1.5, tecnologia_pequena: 1.6, elegante: 1.5, moderno: 1.4, arte: 1.3, trofeos: 1.3,
    droides: 2.2, holos: 1.6, taller: 0.9, rustico: 0.8, exterior: 0.9, almacenaje: 0.8,
    // Piezas de nave: pequeñas, asi que el volumen solo ya las dejaria en
    // calderilla; lo que cuesta es que esten pensadas para ir a bordo.
    nave_puente: 1.6, nave_camarote: 1.2, nave_pasillo: 1.0, nave_bodega: 0.9, nave_cocina: 1.1,
    nave_tecnologia: 1.7, nave_droides: 2.4, nave_enfermeria: 1.4, nave_trofeos: 1.8,
    nave_plantas: 1.2, nave_luces: 1.3, nave_ocio: 1.3, nave_mascotas: 1.2,
};

function precioDe(e) {
    const v = e.ancho * e.fondo * Math.max(e.alto - Math.min(e.elevacion, 0), 0.05);
    const base = 12 + 260 * Math.pow(v, 0.55);
    const bruto = base * (RECARGO[e.categoria] || 1.0);
    return Math.max(10, Math.min(2500, Math.round(bruto / 5) * 5));
}


/** Todo el catalogo, tal como se le manda al cliente. */
function catalogoParaCliente() {
    if (!catalogo) cargaCatalogo();
    return lista.map(e => ({
        id: e.id, nombre: e.nombre, categoria: e.categoria,
        montaje: e.montaje, ambito: e.ambito, modelo: e.modelo,
        ancho: e.ancho, fondo: e.fondo, alto: e.alto, elevacion: e.elevacion,
        superficie: e.superficie, apoyable: e.apoyable, precio: e.precio,
        ...(e.plazas ? { clase: e.clase, plazas: e.plazas, manos: e.manos || [] } : {}),
    }));
}


// ------------------------------------------------------------
//  Geometria plana: rectangulos orientados
// ------------------------------------------------------------

function normalizaGiro(g) {
    let r = g % TWO_PI;
    if (r > Math.PI) r -= TWO_PI;
    if (r <= -Math.PI) r += TWO_PI;
    return Math.round(r * 10000) / 10000;
}


/**
 * Rectangulo que ocupa una pieza puesta en (x, z) con ese giro.
 * Las piezas de pared tienen su ORIGEN en el muro y sobresalen hacia el
 * frente, asi que su centro esta medio fondo por delante del origen; las
 * de suelo y techo estan centradas en el origen.
 */
function huella(e, x, z, giro) {
    const s = Math.sin(giro);
    const c = Math.cos(giro);
    // Ejes del objeto en el plano: su x local y su z local.
    const ex = [c, -s];
    const ez = [s, c];
    let cx = x;
    let cz = z;
    if (e.montaje === 'pared') {
        // El frente (-z local) apunta a (-s, -c).
        cx += -s * (e.fondo / 2);
        cz += -c * (e.fondo / 2);
    }
    return { cx, cz, ex, ez, hx: e.ancho / 2, hz: e.fondo / 2 };
}


function esquinas(r) {
    const out = [];
    for (const sx of [-1, 1]) {
        for (const sz of [-1, 1]) {
            out.push([
                r.cx + r.ex[0] * r.hx * sx + r.ez[0] * r.hz * sz,
                r.cz + r.ex[1] * r.hx * sx + r.ez[1] * r.hz * sz,
            ]);
        }
    }
    return out;
}


/** Solapamiento de dos rectangulos orientados por ejes separadores. */
function seSolapan(a, b, holgura) {
    const ejes = [a.ex, a.ez, b.ex, b.ez];
    for (const eje of ejes) {
        const pa = proyecta(a, eje);
        const pb = proyecta(b, eje);
        if (pa[1] + holgura <= pb[0] || pb[1] + holgura <= pa[0]) return false;
    }
    return true;
}


function proyecta(r, eje) {
    const centro = r.cx * eje[0] + r.cz * eje[1];
    const rad = Math.abs(r.ex[0] * eje[0] + r.ex[1] * eje[1]) * r.hx
        + Math.abs(r.ez[0] * eje[0] + r.ez[1] * eje[1]) * r.hz;
    return [centro - rad, centro + rad];
}


/** Rectangulo alineado con los ejes, con la misma forma que huella(). */
function rect(x0, x1, z0, z1) {
    return { cx: (x0 + x1) / 2, cz: (z0 + z1) / 2, ex: [1, 0], ez: [0, 1],
        hx: (x1 - x0) / 2, hz: (z1 - z0) / 2 };
}


// Regiones de la casa.
function interior() {
    const ix = CASA.ancho / 2 - CASA.grosor / 2 - MARGEN;
    const iz = CASA.fondo / 2 - CASA.grosor / 2 - MARGEN;
    return { ix, iz };
}

function huellaDeLaCasa() {
    const v = CASA.vueloTecho + MARGEN;
    return rect(-(CASA.ancho / 2 + v), CASA.ancho / 2 + v, -(CASA.fondo / 2 + v), CASA.fondo / 2 + v);
}

function zonaDePuerta() {
    return rect(-PUERTA_LIBRE_X, PUERTA_LIBRE_X, PUERTA_LIBRE_Z0, PUERTA_LIBRE_Z1);
}

// El almacen de cajas, detras de la casa: palés donde se apilan las cajas guardadas. Espejo de
// PlanetHousing.almacen_zona() (5 x 4 palés de 1,3 m desde z = -5, con 0,15 de borde).
const ALMACEN = { cols: 5, filas: 4, paso: 1.3, z0: -5.0, borde: 0.15 };
function zonaDeAlmacen() {
    const ax = ALMACEN.cols * ALMACEN.paso / 2 + ALMACEN.borde;
    return rect(-ax, ax, ALMACEN.z0 - ALMACEN.filas * ALMACEN.paso - ALMACEN.borde, ALMACEN.z0 + ALMACEN.borde);
}


function dentroDelInterior(r) {
    const { ix, iz } = interior();
    return esquinas(r).every(([x, z]) => Math.abs(x) <= ix + 1e-9 && Math.abs(z) <= iz + 1e-9);
}


function dentroDeLaParcela(r) {
    const radio = Viviendas.PLATFORM_RADIUS - MARGEN_PARCELA;
    return esquinas(r).every(([x, z]) => Math.hypot(x, z) <= radio);
}


// ------------------------------------------------------------
//  Paredes
// ------------------------------------------------------------

/**
 * Las cuatro paredes por su cara INTERIOR: un punto de la superficie, la
 * normal que mira al interior, el eje a lo largo del muro y su largo util.
 */
function paredes() {
    const { ix, iz } = interior();
    const m = MARGEN;
    return [
        { nombre: 'fondo', nx: 0, nz: 1, px: 0, pz: -(iz + m), tx: 1, tz: 0, largo: 2 * ix },
        { nombre: 'puerta', nx: 0, nz: -1, px: 0, pz: iz + m, tx: 1, tz: 0, largo: 2 * ix },
        { nombre: 'izquierda', nx: 1, nz: 0, px: -(ix + m), pz: 0, tx: 0, tz: 1, largo: 2 * iz },
        { nombre: 'derecha', nx: -1, nz: 0, px: ix + m, pz: 0, tx: 0, tz: 1, largo: 2 * iz },
    ];
}


/** Giro con el que el frente de un modelo (-z local) mira a (nx, nz). */
function giroHacia(nx, nz) {
    return normalizaGiro(Math.atan2(-nx, -nz));
}


/**
 * Pega una pieza de pared al muro mas cercano a (x, z). Devuelve la
 * posicion y el giro ajustados, o el motivo por el que no cabe.
 */
function ajustaAPared(e, x, z) {
    let mejor = null;
    let mejorD = Infinity;
    for (const w of paredes()) {
        const d = Math.abs((x - w.px) * w.nx + (z - w.pz) * w.nz);
        if (d < mejorD) { mejorD = d; mejor = w; }
    }
    const w = mejor;
    // Posicion a lo largo del muro, dejando que la pieza no se salga por
    // las esquinas.
    const t0 = (x - w.px) * w.tx + (z - w.pz) * w.tz;
    const medio = e.ancho / 2;
    const util = w.largo / 2 - medio;
    if (util < 0) return { ok: false, motivo: 'no_cabe' };
    let t = Math.max(-util, Math.min(util, t0));
    if (w.nombre === 'puerta') {
        // La puerta esta en el centro de la pared delantera: la pieza va a
        // un lado u otro, nunca encima.
        const libre = CASA.puertaAncho / 2 + 0.15 + medio;
        if (Math.abs(t) < libre) {
            t = (t0 >= 0 ? 1 : -1) * libre;
            if (Math.abs(t) > util) return { ok: false, motivo: 'puerta' };
        }
    }
    return {
        ok: true,
        x: Math.round((w.px + w.tx * t) * 1000) / 1000,
        z: Math.round((w.pz + w.tz * t) * 1000) / 1000,
        giro: giroHacia(w.nx, w.nz),
        pared: w.nombre,
    };
}


// ------------------------------------------------------------
//  Validacion
// ------------------------------------------------------------

// Base (altura del origen del modelo sobre la cubierta) y tramo de altura que
// ocupa una pieza YA colocada. `y` es 0 para lo que esta en el suelo.
function baseDe(o) {
    return Number.isFinite(o.y) ? o.y : 0;
}

// El piso de una pieza ya colocada (0 si es de antes de los pisos).
function pisoDe(o) {
    return Number.isInteger(o.p) ? o.p : 0;
}

function tramoDe(o, e) {
    const b = baseDe(o);
    return [b + e.elevacion, b + e.alto];
}

function seCruzanTramos(a, b) {
    return a[1] > b[0] + 1e-6 && b[1] > a[0] + 1e-6;
}


/** Ids de todo lo que hay apoyado, directa o indirectamente, sobre `id`. */
function descendientes(casa, id) {
    const fuera = new Set();
    const cola = [id];
    while (cola.length) {
        const actual = cola.pop();
        for (const o of (casa.objetos || [])) {
            if (o.sobre === actual && !fuera.has(o.id) && o.id !== id) {
                fuera.add(o.id);
                cola.push(o.id);
            }
        }
    }
    return fuera;
}


/** Lo que sostiene a `id`, y lo que sostiene a eso, hasta el suelo (incluido `id`). */
function ancestros(casa, id) {
    const arriba = new Set();
    let actual = id;
    while (actual && !arriba.has(actual)) {
        arriba.add(actual);
        const o = (casa.objetos || []).find((x) => x.id === actual);
        actual = o ? o.sobre : '';
    }
    return arriba;
}


/** El punto (x, z) cae dentro de `s` (un rectangulo orientado)? */
function contiene(s, x, z) {
    const dx = x - s.cx;
    const dz = z - s.cz;
    const a = dx * s.ex[0] + dz * s.ex[1];
    const b = dx * s.ez[0] + dz * s.ez[1];
    return Math.abs(a) <= s.hx && Math.abs(b) <= s.hz;
}


/**
 * Decide si una pieza puede ir ahi y devuelve donde va DE VERDAD.
 * `excluyeId` es la pieza que se esta moviendo, para que no choque
 * consigo misma NI con lo que lleva encima.
 *
 * APILADO: una pieza de suelo `apoyable` cuyo CENTRO cae sobre la cara superior
 * de otra con `superficie` se queda ENCIMA de ella (`sobre` = esa pieza, `y` =
 * la altura de su cara), sobresalga o no por los bordes. Si hay varias, la mas
 * alta. Sin rejilla ni anclajes: donde se apunta es donde queda.
 */
function valida(casa, tipo, x, z, giro, excluyeId, p = 0) {
    const e = deCatalogo(tipo);
    if (!e) return { ok: false, motivo: 'objeto_desconocido' };
    // PISO: 0 es la planta baja (la cubierta); de 1 en adelante, el suelo de ese nivel
    // levantado a mano (vivienda_obra.js). La `y` que se guarda es absoluta: piso por
    // alto de piso, mas lo que suba si va encima de otra pieza.
    const piso = p === undefined || p === null ? 0 : Number(p);
    if (!Number.isInteger(piso) || piso < 0 || piso > Ajustes.valor('obra_pisos')) return { ok: false, motivo: 'piso_invalido' };
    // Las piezas de nave van en la nave (deco_nave.js): aqui ninguna regla de
    // ambito las pararia, y acabarian en cualquier sitio de la parcela.
    if (e.ambito === 'nave') return { ok: false, motivo: 'solo_nave' };
    if (![x, z, giro].every(Number.isFinite)) return { ok: false, motivo: 'posicion_invalida' };
    if (Math.abs(x) > 60 || Math.abs(z) > 60) return { ok: false, motivo: 'fuera_de_parcela' };

    let px = x;
    let pz = z;
    let pg = normalizaGiro(giro);

    // La parcela vacia (estilo obra): no hay caja de casa. Dentro es lo que tiene un techo
    // levantado encima (vivienda_obra.cubierto); las paredes son las de la obra, y de
    // momento en ellas no se cuelga nada.
    const enObra = casa.estilo === 'obra';
    const Obra = require('./vivienda_obra.js');
    // Arriba no hay caja de casa: las reglas son las de la obra, sea cual sea el estilo.
    const comoObra = enObra || piso > 0;
    const base0 = piso * Obra.ALTO;
    if (comoObra && e.montaje === 'pared') return { ok: false, motivo: 'sin_paredes' };

    if (e.montaje === 'pared') {
        const aj = ajustaAPared(e, x, z);
        if (!aj.ok) return aj;
        px = aj.x; pz = aj.z; pg = aj.giro;
    } else {
        px = Math.round(px * 1000) / 1000;
        pz = Math.round(pz * 1000) / 1000;
    }

    const r = huella(e, px, pz, pg);
    const objetos = casa.objetos || [];
    const propios = excluyeId ? descendientes(casa, excluyeId) : new Set();

    // Sobre que se apoya, si es que se apoya en algo.
    let sobre = '';
    let y = base0;
    if (e.montaje === 'suelo' && e.apoyable) {
        for (const o of objetos) {
            if (o.id === excluyeId || propios.has(o.id)) continue;
            // Solo se apoya en lo de su mismo piso: la mesa de abajo no sostiene nada de arriba.
            if (pisoDe(o) !== piso) continue;
            const eo = deCatalogo(o.tipo);
            if (!eo || !(eo.superficie > 0) || eo.montaje !== 'suelo') continue;
            if (!contiene(huella(eo, o.x, o.z, o.giro), px, pz)) continue;
            const cima = baseDe(o) + eo.superficie;
            if (sobre === '' || cima > y) { sobre = o.id; y = cima; }
        }
        y = Math.round(y * 1000) / 1000;
    }

    let dentro = false;
    const bajoTecho = (rr) => esquinas(rr).every(([cx, cz]) => Obra.cubierto(casa, cx, cz, piso + 1));
    // En un piso de arriba, lo que va en el suelo tiene que tener suelo debajo entero.
    if (piso > 0 && e.montaje !== 'techo' && !esquinas(r).every(([cx, cz]) => Obra.pisa(casa, cx, cz, piso))) {
        return { ok: false, motivo: 'sin_suelo' };
    }
    if (e.montaje === 'pared') {
        // Pegada al muro, dentro de la casa por definicion.
    } else if (comoObra) {
        dentro = bajoTecho(r);
        if (e.montaje === 'techo' && !dentro) return { ok: false, motivo: 'fuera_del_interior' };
        if (e.montaje !== 'techo') {
            const enParcela = dentroDeLaParcela(r);
            if (e.ambito === 'interior' && !dentro) return { ok: false, motivo: 'solo_interior' };
            if (e.ambito === 'exterior' && !enParcela) return { ok: false, motivo: 'solo_exterior' };
            if (e.ambito === 'ambos' && !dentro && !enParcela) return { ok: false, motivo: 'fuera_de_sitio' };
            if (piso === 0 && sobre === '' && !dentro && seSolapan(r, zonaDeAlmacen(), 0)) return { ok: false, motivo: 'almacen' };
        }
    } else if (e.montaje === 'techo') {
        dentro = dentroDelInterior(r);
        if (!dentro) return { ok: false, motivo: 'fuera_del_interior' };
    } else {
        dentro = dentroDelInterior(r);
        const casaRect = huellaDeLaCasa();
        const fuera = dentroDeLaParcela(r) && !seSolapan(r, casaRect, 0);
        if (e.ambito === 'interior' && !dentro) return { ok: false, motivo: 'solo_interior' };
        if (e.ambito === 'exterior' && !fuera) return { ok: false, motivo: 'solo_exterior' };
        if (e.ambito === 'ambos' && !dentro && !fuera) return { ok: false, motivo: 'fuera_de_sitio' };
        // La puerta solo importa a ras de suelo: lo que va sobre un mueble ya
        // esta donde el mueble pudo ir.
        if (sobre === '' && e.alto >= ALTO_PLANO && seSolapan(r, zonaDePuerta(), 0)) return { ok: false, motivo: 'puerta' };
        if (sobre === '' && !dentro && seSolapan(r, zonaDeAlmacen(), 0)) return { ok: false, motivo: 'almacen' };
    }

    // Una pila no puede tocar el techo.
    // Bajo un techo levantado, el techo es la cara de abajo de la losa del piso de encima,
    // y no cabe nada mas alto (apilado o no).
    const techo = comoObra ? base0 + Obra.ALTO - Obra.GROSOR_SUELO - HOLGURA_TECHO : CASA.alto - HOLGURA_TECHO;
    if (comoObra && dentro && e.montaje === 'suelo' && y + e.alto > techo) {
        return { ok: false, motivo: 'demasiado_alto', con: sobre };
    }
    if (sobre !== '' && dentro && y + e.alto > techo) {
        return { ok: false, motivo: 'demasiado_alto', con: sobre };
    }

    // Al mover una pieza con cosas encima, la pila entera tiene que seguir cabiendo
    // bajo el techo en el sitio nuevo.
    if (excluyeId && propios.size > 0 && dentro) {
        const mv = objetos.find(o => o.id === excluyeId);
        const dy = mv ? Math.round((y - baseDe(mv)) * 1000) / 1000 : 0;
        for (const o of objetos) {
            if (!propios.has(o.id)) continue;
            const eo = deCatalogo(o.tipo);
            if (eo && baseDe(o) + dy + eo.alto > techo) {
                return { ok: false, motivo: 'demasiado_alto', con: o.id };
            }
        }
    }

    // Las paredes, columnas y adornos levantados a mano son solidos: nada los atraviesa
    // (los suelos no cuentan: se pisan, y el de arriba es el techo de lo colgado).
    if (e.montaje !== 'pared') {
        const con = Obra.choca(casa, r, [y + e.elevacion, y + e.alto], undefined, e.montaje === 'techo' ? piso + 1 : -1, piso);
        if (con) return { ok: false, motivo: 'obra', con };
    }

    // Lo que la sostiene -y lo que sostiene a eso, hasta el suelo- no le estorba: un
    // vaso sobre una bandeja sobre una mesa no choca con ninguna de las dos.
    const bajo = sobre !== '' ? ancestros(casa, sobre) : new Set();
    const mio = [y + e.elevacion, y + e.alto];
    for (const o of objetos) {
        if (o.id === excluyeId || propios.has(o.id) || bajo.has(o.id)) continue;
        const eo = deCatalogo(o.tipo);
        if (!eo) continue;
        if (eo.montaje !== e.montaje) continue;
        // Lo plano se pisa -una alfombra-, pero solo a ras de suelo: un plato sobre una
        // mesa es un objeto como otro cualquiera y nadie le pone una maceta encima.
        if (eo.alto < ALTO_PLANO && baseDe(o) === pisoDe(o) * Obra.ALTO) continue;
        if (e.alto < ALTO_PLANO && y === base0) continue;
        if (!seCruzanTramos(mio, tramoDe(o, eo))) continue;
        if (seSolapan(r, huella(eo, o.x, o.z, o.giro), -MARGEN)) {
            return { ok: false, motivo: 'ocupado', con: o.id };
        }
    }
    return { ok: true, x: px, z: pz, giro: pg, y, sobre, p: piso, entrada: e };
}


// ------------------------------------------------------------
//  Operaciones
// ------------------------------------------------------------

function nuevoId(casa) {
    casa.seqDeco = (casa.seqDeco || 0) + 1;
    return 'd' + casa.seqDeco.toString(36);
}


/** `cal`: la calidad si la pieza es fabricada (deco_mejoras.js); 0 si es de tienda. */
function coloca(casa, tipo, x, z, giro, cal, p = 0) {
    if (!casa.objetos) casa.objetos = [];
    if (casa.objetos.length >= Ajustes.valor('deco_max_casa')) return { ok: false, motivo: 'casa_llena' };
    const v = valida(casa, tipo, x, z, giro, null, p);
    if (!v.ok) return v;
    const obj = { id: nuevoId(casa), tipo, x: v.x, z: v.z, giro: v.giro, y: v.y, sobre: v.sobre };
    if (v.p > 0) obj.p = v.p;
    if (cal > 0) obj.cal = Math.min(1, cal);
    casa.objetos.push(obj);
    Viviendas.guarda();
    return { ok: true, obj };
}


/**
 * Mueve una pieza. Lo que lleva encima VIAJA con ella, como un solido: se
 * traslada y gira alrededor de la pieza, y sube o baja lo mismo que ella.
 * Devuelve `hijos`, las piezas que se han movido por arrastre.
 */
function mueve(casa, id, x, z, giro, p = 0) {
    const obj = (casa.objetos || []).find(o => o.id === id);
    if (!obj) return { ok: false, motivo: 'no_existe' };
    const v = valida(casa, obj.tipo, x, z, giro, id, p);
    if (!v.ok) return v;

    const hijos = [];
    const ids = descendientes(casa, id);
    const dy = Math.round((v.y - baseDe(obj)) * 1000) / 1000;
    const dg = v.giro - obj.giro;
    const c = Math.cos(dg);
    const s = Math.sin(dg);

    for (const o of casa.objetos) {
        if (!ids.has(o.id)) continue;
        const rx = o.x - obj.x;
        const rz = o.z - obj.z;
        // Un giro dg de la pieza hace girar su x local hacia (cos, -sin).
        o.x = Math.round((v.x + c * rx + s * rz) * 1000) / 1000;
        o.z = Math.round((v.z - s * rx + c * rz) * 1000) / 1000;
        o.giro = normalizaGiro(o.giro + dg);
        o.y = Math.round((baseDe(o) + dy) * 1000) / 1000;
        if (v.p > 0) o.p = v.p; else delete o.p;
        hijos.push(o);
    }
    obj.x = v.x; obj.z = v.z; obj.giro = v.giro; obj.y = v.y; obj.sobre = v.sobre;
    if (v.p > 0) obj.p = v.p; else delete obj.p;
    Viviendas.guarda();
    return { ok: true, obj, hijos };
}


function quita(casa, id) {
    const i = (casa.objetos || []).findIndex(o => o.id === id);
    if (i < 0) return { ok: false, motivo: 'no_existe' };
    // Con algo encima no se quita: se quita primero lo de arriba. Dejarlo en el
    // aire -o llevarselo por delante sin avisar- es peor que pedirlo.
    const encima = casa.objetos.find(o => o.sobre === id);
    if (encima) return { ok: false, motivo: 'tiene_encima', con: encima.id };
    const [obj] = casa.objetos.splice(i, 1);
    Viviendas.guarda();
    return { ok: true, obj };
}


/**
 * Puede este jugador amueblar esta casa AHORA? Es del dueño, y esta en el
 * mundo cerca de ella. La cercania importa porque el suelo de la casa es
 * de la casa y no de quien pase: sin ella se podria decorar desde la otra
 * punta del planeta.
 */
function puedeEditar(ship, casa, planeta) {
    if (!casa || !ship || !ship.token) return { ok: false, motivo: 'sin_sesion' };
    if (casa.ownerToken !== ship.token) return { ok: false, motivo: 'no_es_tuya' };
    if (process.env.NAVES_DECO_SIN_CERCANIA === '1') return { ok: true };
    if (!ship.isOnFoot) return { ok: false, motivo: 'no_estas_a_pie' };
    if (!planeta) return { ok: false, motivo: 'no_es_un_planeta' };
    const cx = planeta.x + casa.nx * casa.deckRadius;
    const cy = planeta.y + casa.ny * casa.deckRadius;
    const cz = planeta.z + casa.nz * casa.deckRadius;
    const d = Math.hypot((ship.footX || 0) - cx, (ship.footY || 0) - cy, (ship.footZ || 0) - cz);
    if (!(d <= Ajustes.valor('deco_alcance'))) return { ok: false, motivo: 'estas_lejos' };
    return { ok: true };
}


module.exports = {
    CASA,
    MAX_OBJETOS,
    ALCANCE_EDICION,
    cargaCatalogo,
    deCatalogo,
    catalogoParaCliente,
    valida,
    coloca,
    mueve,
    quita,
    puedeEditar,
    // Para los bancos.
    huella,
    esquinas,
    seSolapan,
    giroHacia,
    precioDe,
    descendientes,
    ancestros,
    contiene,
    // Para la obra (vivienda_obra.js).
    huellaDeLaCasa,
    pisoDe,
    zonaDePuerta,
    zonaDeAlmacen,
};
