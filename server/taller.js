/**
 * ============================================================
 *  TALLER DE FABRICACION
 *
 *  Un banco de taller en la casa del piloto. Con el mineral del almacen y
 *  las cajas refinadas guardadas en casa se fabrican, en tres capas:
 *
 *    1. COMPONENTES: placa de casco, bobina conductora, inyector, celda de
 *       energia y filtro. Salen de mineral.
 *    2. PIEZAS DE NAVE: versiones fabricadas de los modulos (laser, motor,
 *       blindaje, escudo, deposito, casco de presion). Salen de componentes.
 *    3. CONSUMIBLES: celulas de combustible y de energia, botiquines y
 *       parches. Van a la mochila.
 *    4. MUEBLES: un plano por familia de muebles (iluminacion, bodega de
 *       nave...). Al fabricar se elige el MODELO del catalogo de decoracion,
 *       y el mineral que pide sale de su tamaño. Van al inventario de
 *       decoracion con su calidad, y colocados dan mejoras (deco_mejoras.js).
 *
 *  LA CALIDAD SALE DE LOS LOTES (lotes.js). Cada plano dice que atributos
 *  pesan en cada una de sus estadisticas; la calidad de partida es la media
 *  ponderada de los atributos de lo que se le echa, entre 0 y 1. Un
 *  componente sale con su propia calidad, y esa calidad cuenta como
 *  atributo en la capa siguiente.
 *
 *  EXPERIMENTAR. Con el prototipo en el banco se reparten puntos entre las
 *  estadisticas. Cada punto es una tirada que se enseña ANTES de pulsar:
 *  lo unico oculto es el dado. El fallo critico rompe el prototipo y se
 *  pierden los ingredientes. La mejora tiene un tope de +0,20.
 *
 *  EN SERIE. Un buen prototipo se fija como plano; despues se fabrican
 *  copias en cola, sin experimentar y con 0,05 menos en cada estadistica.
 *  Nadie tiene que repetir lo mismo quince veces a mano.
 *
 *  LAS PIEZAS SE GASTAN. Montada en la nave, una pieza da mas que el
 *  modulo de catalogo (que equivale a calidad 0,35) pero tiene aguante:
 *  horas de uso que salen de su estabilidad. Por debajo del 25 % rinde un
 *  15 % menos; a cero queda averiada y no da nada hasta que se repara, y
 *  cada reparacion le quita un 10 % del aguante maximo.
 *
 *  Todo vive en `ship.taller`, que se guarda con la ficha. Funciones puras
 *  sobre la nave y la casa que les pasan (y cajas.js para las cajas): se
 *  prueba con node sin levantar el juego (ver tests/taller.js).
 * ============================================================
 */

const Lotes = require('./lotes');
const Ajustes = require('./ajustes');
const Cajas = require('./cajas');
const Modulos = require('./modulos');
const Deco = require('./decoracion');
const DecoMejoras = require('./deco_mejoras');

const ATR = Lotes.ATRIBUTOS;

// --- Reglas ---
const CALIDAD_CATALOGO = 0.35;      // a lo que equivale un modulo de tienda
const EXTRA_POR_CALIDAD = 2.5;      // pasos de modulo por cada punto de calidad sobre el catalogo
const TOPE_MEJORA = 0.20;
const SERIE_PENALIZA = 0.05;
const SERIE_S = Number(process.env.NAVES_TALLER_SERIE_S) || 20;   // segundos por unidad en serie
const AGUANTE_MIN_H = 4;
const AGUANTE_MAX_H = 20;
const DESGASTE_BAJO = 0.25;         // por debajo, rinde menos
const RINDE_BAJO = 0.85;
const REPARA_PIERDE = 0.10;
const NIVELES_TALLER = [5000, 12000, 25000];   // coste de cada mejora del taller
const INV_MAX = 80;                 // componentes + piezas guardados en el taller

// --- Planos ---
//
// `ranuras`: lo que hay que echarle. Una ranura de mineral dice que clases
// valen y cuantas unidades; una de componente, de que plano y cuantos.
// `peso` reparte la influencia de cada ranura en la mezcla de atributos.
// `stats`: lo que se mide del resultado y que atributos pesan en cada una.
// En un componente las stats SON atributos (salen con ese nombre); en una
// pieza son `principal` (lo que mejora el modulo) y `aguante`.
const METAL = ['Feldespato', 'Piroxeno', 'Corindón'];
const CONDUCTOR = ['Corindón', 'Salmuera', 'Cristal Abisal'];
const COMBUSTIBLE = ['Agua Pesada', 'Clatrato de Gas', 'Hidrógeno', 'Helio-3'];
const CRISTAL = ['Cristal Abisal', 'Salmuera', 'Agua Pesada'];
const ORGANICO = ['Sardina Estelar', 'Atún de Plata', 'Bacalao Polar', 'Calamar Abisal'];

const PLANOS = {
    // --- Componentes ---
    comp_placa: {
        id: 'comp_placa', capa: 'comp', nombre: 'Placa de casco', valor: 180,
        ranuras: [{ nombre: 'Metal', clases: METAL, n: 10, peso: 1 }],
        stats: { dur: { pur: 0.3, dur: 0.7 }, est: { pur: 0.3, est: 0.7 } },
    },
    comp_bobina: {
        id: 'comp_bobina', capa: 'comp', nombre: 'Bobina conductora', valor: 220,
        ranuras: [{ nombre: 'Conductor', clases: CONDUCTOR, n: 10, peso: 2 },
            { nombre: 'Metal', clases: METAL, n: 5, peso: 1 }],
        stats: { con: { pur: 0.3, con: 0.7 }, est: { pur: 0.3, est: 0.7 } },
    },
    comp_inyector: {
        id: 'comp_inyector', capa: 'comp', nombre: 'Inyector', valor: 240,
        ranuras: [{ nombre: 'Combustible', clases: COMBUSTIBLE, n: 10, peso: 2 },
            { nombre: 'Metal', clases: METAL, n: 5, peso: 1 }],
        stats: { ene: { pur: 0.3, ene: 0.7 }, est: { pur: 0.3, est: 0.7 } },
    },
    comp_celda: {
        id: 'comp_celda', capa: 'comp', nombre: 'Celda de energía', valor: 260,
        ranuras: [{ nombre: 'Energía', clases: COMBUSTIBLE, n: 10, peso: 2 },
            { nombre: 'Conductor', clases: CONDUCTOR, n: 5, peso: 1 }],
        stats: { ene: { pur: 0.2, ene: 0.6, con: 0.2 }, con: { pur: 0.3, con: 0.7 } },
    },
    comp_filtro: {
        id: 'comp_filtro', capa: 'comp', nombre: 'Filtro', valor: 200,
        ranuras: [{ nombre: 'Cristal', clases: CRISTAL, n: 10, peso: 1 }],
        stats: { pur: { pur: 1 }, est: { pur: 0.3, est: 0.7 } },
    },
    // --- Piezas de nave ---
    pz_laser: {
        id: 'pz_laser', capa: 'pieza', modulo: 'laser', nombre: 'Láser de minería', valor: 2400,
        ranuras: [{ nombre: 'Bobinas', comp: 'comp_bobina', n: 2, peso: 2 },
            { nombre: 'Placa', comp: 'comp_placa', n: 1, peso: 1 },
            { nombre: 'Filtro', comp: 'comp_filtro', n: 1, peso: 1 }],
        stats: { principal: { con: 0.6, pur: 0.4 }, aguante: { est: 0.7, dur: 0.3 } },
    },
    pz_motor: {
        id: 'pz_motor', capa: 'pieza', modulo: 'motor', nombre: 'Motor de crucero', valor: 3600,
        ranuras: [{ nombre: 'Inyectores', comp: 'comp_inyector', n: 2, peso: 2 },
            { nombre: 'Placa', comp: 'comp_placa', n: 1, peso: 1 }],
        stats: { principal: { ene: 0.6, pur: 0.4 }, aguante: { est: 0.7, dur: 0.3 } },
    },
    pz_blindaje: {
        id: 'pz_blindaje', capa: 'pieza', modulo: 'blindaje', nombre: 'Blindaje reforzado', valor: 3000,
        ranuras: [{ nombre: 'Placas', comp: 'comp_placa', n: 3, peso: 1 }],
        stats: { principal: { dur: 0.7, pur: 0.3 }, aguante: { est: 0.7, dur: 0.3 } },
    },
    pz_escudo: {
        id: 'pz_escudo', capa: 'pieza', modulo: 'escudo', nombre: 'Escudo ampliado', valor: 2400,
        ranuras: [{ nombre: 'Bobinas', comp: 'comp_bobina', n: 2, peso: 2 },
            { nombre: 'Celda', comp: 'comp_celda', n: 1, peso: 1 }],
        stats: { principal: { con: 0.5, ene: 0.3, pur: 0.2 }, aguante: { est: 0.7, con: 0.3 } },
    },
    pz_deposito: {
        id: 'pz_deposito', capa: 'pieza', modulo: 'deposito', nombre: 'Depósito ampliado', valor: 3600,
        ranuras: [{ nombre: 'Placas', comp: 'comp_placa', n: 2, peso: 1 },
            { nombre: 'Inyector', comp: 'comp_inyector', n: 1, peso: 1 }],
        stats: { principal: { dur: 0.4, ene: 0.4, pur: 0.2 }, aguante: { est: 0.7, dur: 0.3 } },
    },
    pz_casco_presion: {
        id: 'pz_casco_presion', capa: 'pieza', modulo: 'casco_presion', nombre: 'Casco de presión', valor: 4200,
        ranuras: [{ nombre: 'Placas', comp: 'comp_placa', n: 3, peso: 2 },
            { nombre: 'Filtro', comp: 'comp_filtro', n: 1, peso: 1 }],
        stats: { principal: { dur: 0.6, est: 0.2, pur: 0.2 }, aguante: { est: 0.7, dur: 0.3 } },
    },
    // --- Consumibles (a la mochila; la calidad decide cuantos salen) ---
    cons_celula: {
        id: 'cons_celula', capa: 'cons', objeto: 'celula_combustible', nombre: 'Células de combustible', valor: 120,
        ranuras: [{ nombre: 'Celda', comp: 'comp_celda', n: 1, peso: 1 },
            { nombre: 'Inyector', comp: 'comp_inyector', n: 1, peso: 1 }],
        stats: { rendimiento: { ene: 0.7, pur: 0.3 } }, min: 1, max: 4,
    },
    cons_municion: {
        id: 'cons_municion', capa: 'cons', objeto: 'celula_energia', nombre: 'Células de energía', valor: 2,
        ranuras: [{ nombre: 'Celda', comp: 'comp_celda', n: 1, peso: 1 }],
        stats: { rendimiento: { ene: 0.5, con: 0.3, pur: 0.2 } }, min: 20, max: 60,
    },
    cons_botiquin: {
        id: 'cons_botiquin', capa: 'cons', objeto: 'botiquin', nombre: 'Botiquines', valor: 80,
        ranuras: [{ nombre: 'Orgánico', clases: ORGANICO, n: 10, peso: 2 },
            { nombre: 'Filtro', comp: 'comp_filtro', n: 1, peso: 1 }],
        stats: { rendimiento: { pur: 0.6, ene: 0.4 } }, min: 1, max: 4,
    },
    cons_parche: {
        id: 'cons_parche', capa: 'cons', objeto: 'parche_traje', nombre: 'Parches de traje', valor: 60,
        ranuras: [{ nombre: 'Placa', comp: 'comp_placa', n: 1, peso: 1 },
            { nombre: 'Orgánico', clases: ORGANICO, n: 5, peso: 1 }],
        stats: { rendimiento: { dur: 0.5, pur: 0.5 } }, min: 1, max: 4,
    },
};

// --- Muebles ---
//
// Un plano por familia: sirve para cualquier modelo de sus categorias del
// catalogo de decoracion. Cada ranura pide una FRACCION del material del
// modelo (DecoMejoras.material: de 2 a 40 unidades segun su tamaño), asi
// que una lampara de mesa pide poco y una de pie, mucho; y como la mejora
// sale de material x calidad, ninguna rinde mas por mineral que la otra.
// `casa`: se encuentra en las estaciones abandonadas (eran hogares);
// `nave`: en las bases del desierto (son militares). Los pecios, de todo.
const MUEBLES = [
    // Casa
    ['dormitorio', 'Dormitorio y baño', 'casa', ['dormitorio', 'bano'], [[ORGANICO, 0.5], [METAL, 0.5]], { pur: 0.4, est: 0.6 }],
    ['salon', 'Salón', 'casa', ['salon', 'elegante', 'moderno'], [[METAL, 0.6], [ORGANICO, 0.4]], { pur: 0.5, dur: 0.5 }],
    ['iluminacion', 'Iluminación', 'casa', ['iluminacion'], [[CONDUCTOR, 0.6], [CRISTAL, 0.4]], { con: 0.6, pur: 0.4 }],
    ['tecnologia', 'Tecnología', 'casa', ['tecnologia', 'tecnologia_pequena', 'hologramas'], [[CONDUCTOR, 0.6], [METAL, 0.4]], { con: 0.5, ene: 0.3, pur: 0.2 }],
    ['droides', 'Droides', 'casa', ['droides'], [[METAL, 0.5], [CONDUCTOR, 0.3], [COMBUSTIBLE, 0.2]], { con: 0.4, ene: 0.4, pur: 0.2 }],
    ['almacenaje', 'Almacenaje', 'casa', ['almacenaje'], [[METAL, 1]], { dur: 0.6, est: 0.4 }],
    ['cocina', 'Cocina y cantina', 'casa', ['cocina', 'vajilla', 'cantina'], [[METAL, 0.5], [CRISTAL, 0.5]], { pur: 0.6, est: 0.4 }],
    ['taller', 'Taller y escritorio', 'casa', ['taller', 'herramientas_pequenas', 'escritorio'], [[METAL, 0.7], [CONDUCTOR, 0.3]], { dur: 0.5, con: 0.3, pur: 0.2 }],
    ['plantas', 'Plantas y jardín', 'casa', ['plantas', 'exterior'], [[ORGANICO, 0.6], [CRISTAL, 0.4]], { pur: 0.5, est: 0.5 }],
    ['adornos', 'Adornos', 'casa', ['adornos', 'adornos_pequenos', 'miniaturas', 'tematico'], [[CRISTAL, 0.5], [METAL, 0.5]], { pur: 0.7, est: 0.3 }],
    ['ocio', 'Ocio y gimnasio', 'casa', ['juegos', 'juegos_pequenos', 'gimnasio', 'vehiculos'], [[METAL, 0.6], [CONDUCTOR, 0.4]], { dur: 0.4, con: 0.3, pur: 0.3 }],
    ['trofeos', 'Trofeos', 'casa', ['trofeos', 'veterano'], [[METAL, 0.7], [CRISTAL, 0.3]], { dur: 0.4, pur: 0.6 }],
    ['arte', 'Arte y arquitectura', 'casa', ['arte', 'arquitectura', 'rustico'], [[CRISTAL, 0.5], [METAL, 0.5]], { pur: 0.8, est: 0.2 }],
    // Nave
    ['nave_puente', 'Puente de mando', 'nave', ['nave_puente', 'nave_tecnologia'], [[CONDUCTOR, 0.6], [METAL, 0.4]], { con: 0.6, pur: 0.4 }],
    ['nave_camarote', 'Camarote y pasillo', 'nave', ['nave_camarote', 'nave_pasillo'], [[METAL, 0.6], [ORGANICO, 0.4]], { est: 0.6, pur: 0.4 }],
    ['nave_bodega', 'Bodega de nave', 'nave', ['nave_bodega'], [[METAL, 1]], { dur: 0.7, est: 0.3 }],
    ['nave_cocina', 'Cocina de a bordo', 'nave', ['nave_cocina'], [[METAL, 0.5], [CRISTAL, 0.5]], { pur: 0.6, est: 0.4 }],
    ['nave_droides', 'Droides de a bordo', 'nave', ['nave_droides'], [[METAL, 0.5], [CONDUCTOR, 0.3], [COMBUSTIBLE, 0.2]], { con: 0.4, ene: 0.4, pur: 0.2 }],
    ['nave_enfermeria', 'Enfermería', 'nave', ['nave_enfermeria'], [[ORGANICO, 0.5], [CRISTAL, 0.5]], { pur: 0.7, est: 0.3 }],
    ['nave_trofeos', 'Trofeos de a bordo', 'nave', ['nave_trofeos'], [[METAL, 0.7], [CRISTAL, 0.3]], { dur: 0.4, pur: 0.6 }],
    ['nave_ambiente', 'Ambiente de a bordo', 'nave', ['nave_plantas', 'nave_luces', 'nave_ocio', 'nave_mascotas'], [[ORGANICO, 0.4], [CONDUCTOR, 0.3], [CRISTAL, 0.3]], { pur: 0.5, est: 0.5 }],
];
const NOMBRE_RANURA = new Map([[METAL, 'Metal'], [CONDUCTOR, 'Conductor'], [COMBUSTIBLE, 'Combustible'], [CRISTAL, 'Cristal'], [ORGANICO, 'Orgánico']]);
for (const [id, nombre, ambito, cats, ranuras, pesos] of MUEBLES) {
    PLANOS['deco_' + id] = {
        id: 'deco_' + id, capa: 'deco', nombre: 'Muebles: ' + nombre, ambito, cats, valor: 400,
        ranuras: ranuras.map(([clases, frac]) => ({ nombre: NOMBRE_RANURA.get(clases), clases, frac, n: 1, peso: frac })),
        stats: { acabado: pesos },
    };
}
const PLANOS_MUEBLES = Object.keys(PLANOS).filter((id) => PLANOS[id].capa === 'deco');

// Con lo que se empieza: los componentes, un consumible y los muebles de
// iluminacion, para probar. Lo demas se gana en los contratos del gremio,
// en los pecios, en las estaciones abandonadas y en las bases del desierto.
const PLANOS_INICIALES = ['comp_placa', 'comp_bobina', 'comp_inyector', 'comp_celda', 'comp_filtro', 'cons_botiquin', 'deco_iluminacion'];
const PLANOS_PREMIO = Object.keys(PLANOS).filter((id) => !PLANOS_INICIALES.includes(id));

// La familia de una pieza para el andamiaje: el modulo que sustituye.
const FAMILIAS = Object.values(PLANOS).filter((p) => p.modulo).map((p) => p.modulo);


function plano(id) {
    return PLANOS[id] || null;
}

/** Los modelos del catalogo de decoracion que fabrica un plano de muebles. */
function modelosDe(p) {
    if (!p || p.capa !== 'deco') return [];
    return Deco.catalogoParaCliente().filter((e) => p.cats.includes(e.categoria));
}

/**
 * Las ranuras con las cantidades de verdad. En un plano de muebles salen del
 * material del modelo; en los demas son las del plano.
 */
function ranurasDe(p, modelo) {
    if (p.capa !== 'deco') return p.ranuras;
    const m = DecoMejoras.material(modelo);
    return p.ranuras.map((r) => Object.assign({}, r, { n: Math.max(1, Math.round(m * r.frac)) }));
}

/** null si ese modelo vale para ese plano, o el motivo. */
function modeloInvalido(p, modelo) {
    if (p.capa !== 'deco') return null;
    const e = Deco.deCatalogo(modelo);
    if (!e) return 'elige_modelo';
    return p.cats.includes(e.categoria) ? null : 'modelo_no_es_de_ese_plano';
}

const clamp01 = (v) => Math.max(0, Math.min(1, v));
const r3 = (v) => Math.round(v * 1000) / 1000;


// --- El taller de la nave ---

function asegura(ship) {
    let t = ship.taller;
    if (!t || typeof t !== 'object') t = ship.taller = {};
    if (!Array.isArray(t.planos)) t.planos = PLANOS_INICIALES.slice();
    t.planos = t.planos.filter((id) => PLANOS[id]);
    for (const id of PLANOS_INICIALES) if (!t.planos.includes(id)) t.planos.push(id);
    if (!Array.isArray(t.inv)) t.inv = [];
    if (!Array.isArray(t.fijados)) t.fijados = [];
    if (!Array.isArray(t.cola)) t.cola = [];
    if (!Number.isFinite(t.nivel)) t.nivel = 0;
    t.nivel = Math.max(0, Math.min(NIVELES_TALLER.length, Math.floor(t.nivel)));
    if (!Number.isFinite(t.rep)) t.rep = 0;
    if (!Number.isFinite(t.vendidas)) t.vendidas = 0;
    if (!Number.isFinite(t.seq)) t.seq = 0;
    if (t.proto && (typeof t.proto !== 'object' || !PLANOS[t.proto.plano])) t.proto = null;
    return t;
}

function nuevoId(t, pre) {
    t.seq = (t.seq || 0) + 1;
    return pre + t.seq.toString(36).toUpperCase() + Math.floor(Math.random() * 1296).toString(36).toUpperCase();
}

function puntosDe(t) {
    return 3 + (t.nivel || 0) + Math.floor((t.rep || 0) / 25);
}

function colaMax(t) {
    return 3 + 3 * (t.nivel || 0);
}

function aprende(ship, id) {
    const t = asegura(ship);
    if (!PLANOS[id]) return { ok: false, motivo: 'plano_desconocido' };
    if (t.planos.includes(id)) return { ok: false, motivo: 'ya_lo_sabes', plano: id };
    t.planos.push(id);
    return { ok: true, plano: id, nombre: PLANOS[id].nombre };
}

/** Un plano de premio que el piloto aun no sabe, o ''. `azar` 0..1. */
function planoNuevoPara(ship, azar = Math.random) {
    const t = asegura(ship);
    const faltan = PLANOS_PREMIO.filter((id) => !t.planos.includes(id));
    if (!faltan.length) return '';
    return faltan[Math.floor(azar() * faltan.length) % faltan.length];
}


// --- Ingredientes ---
//
// Las opciones de cada ranura, sacadas de lo que hay: mineral del almacen
// de la casa (por lote), cajas refinadas guardadas en casa (por lote, cinco
// unidades cada una) y componentes del taller (los mejores primero).

function _cajasCasa(casa) {
    if (!casa) return [];
    return Cajas.enCasa(casa.id).filter((c) => Cajas.esRefinado(c));
}

function opcionesRanura(ship, casa, ranura) {
    const t = asegura(ship);
    const out = [];
    if (ranura.comp) {
        const comps = t.inv.filter((x) => x.tipo === 'comp' && x.plano === ranura.comp)
            .sort((a, b) => b.calidad - a.calidad);
        if (comps.length) {
            out.push({ id: 'comp|' + ranura.comp, tipo: 'comp', plano: ranura.comp,
                nombre: PLANOS[ranura.comp].nombre + ' (las mejores)', disponible: comps.length,
                calidad: r3(comps.slice(0, ranura.n).reduce((s, c) => s + c.calidad, 0) / Math.min(ranura.n, comps.length)),
                attr: Lotes.mezcla(comps.slice(0, ranura.n).map((c) => ({ attr: c.attr, n: 1 }))) });
        }
        return out;
    }
    if (casa) {
        const lotes = Lotes.reconcilia(casa.lotes || (casa.lotes = {}), casa.almacen || {});
        for (const clase of ranura.clases) {
            for (const [id, n] of Object.entries(lotes[clase] || {})) {
                if (!(n > 0)) continue;
                const l = Lotes.info(id) || Lotes.info(Lotes.COMUN);
                out.push({ id: 'alm|' + clase + '|' + id, tipo: 'mineral', clase, lote: id,
                    nombre: clase + ' «' + l.nombre + '» (almacén)', disponible: n, attr: Object.assign({}, l.attr) });
            }
        }
        const grupos = {};
        for (const c of _cajasCasa(casa)) {
            if (!ranura.clases.includes(c.mineral)) continue;
            const k = c.mineral + '|' + (c.lote || '');
            const g = grupos[k] || (grupos[k] = { clase: c.mineral, lote: c.lote || '', cajas: [], attr: [] });
            g.cajas.push(c);
        }
        for (const g of Object.values(grupos)) {
            const l = Lotes.info(g.lote) || Lotes.info(Lotes.COMUN);
            out.push({ id: 'caja|' + g.clase + '|' + g.lote, tipo: 'caja', clase: g.clase, lote: g.lote,
                nombre: g.clase + ' «' + l.nombre + '» (cajas refinadas)',
                disponible: g.cajas.length * Ajustes.valor('refinado_unidades'),
                attr: Lotes.mezcla(g.cajas.map((c) => ({ attr: c.attr || Lotes.ATTR_COMUN, n: 1 }))) });
        }
    }
    out.sort((a, b) => (b.attr.pur || 0) - (a.attr.pur || 0));
    return out;
}

function opciones(ship, casa, planoId) {
    const p = PLANOS[planoId];
    if (!p) return [];
    return p.ranuras.map((r) => opcionesRanura(ship, casa, r));
}

/**
 * Comprueba y SACA los ingredientes elegidos (`elegidas`: un id de opcion
 * por ranura; si falta, la mejor). Devuelve {ok, mezcla:[{attr,n}], lote}
 * o {ok:false, motivo}. No saca nada si falla algo.
 */
function tomaIngredientes(ship, casa, p, elegidas, consumir = true, modelo = '') {
    const t = asegura(ship);
    const plan = [];
    const ranuras = ranurasDe(p, modelo);
    for (let i = 0; i < ranuras.length; i++) {
        const r = ranuras[i];
        const ops = opcionesRanura(ship, casa, r);
        const quiero = elegidas && elegidas[i];
        const op = ops.find((o) => o.id === quiero && o.disponible >= r.n) || ops.find((o) => o.disponible >= r.n);
        if (!op) return { ok: false, motivo: 'faltan_ingredientes', ranura: r.nombre };
        // Una misma opcion elegida en dos ranuras no puede contar dos veces.
        const usado = plan.filter((x) => x.op.id === op.id).reduce((s, x) => s + x.r.n, 0);
        if (usado + r.n > op.disponible) return { ok: false, motivo: 'faltan_ingredientes', ranura: r.nombre };
        plan.push({ r, op });
    }
    if (!consumir) return { ok: true, plan };
    const mezcla = [];
    let lote = '';
    for (const { r, op } of plan) {
        if (op.tipo === 'comp') {
            const comps = t.inv.filter((x) => x.tipo === 'comp' && x.plano === op.plano)
                .sort((a, b) => b.calidad - a.calidad).slice(0, r.n);
            const ids = new Set(comps.map((c) => c.id));
            t.inv = t.inv.filter((x) => !ids.has(x.id));
            mezcla.push({ attr: Lotes.mezcla(comps.map((c) => ({ attr: c.attr, n: 1 }))), n: r.peso || 1 });
            if (!lote && comps[0] && comps[0].lote) lote = comps[0].lote;
        } else if (op.tipo === 'mineral') {
            Lotes.reconcilia(casa.lotes, casa.almacen);
            const partes = Lotes.quita(casa.lotes, op.clase, r.n, op.lote);
            casa.almacen[op.clase] = Math.max(0, (casa.almacen[op.clase] || 0) - r.n);
            if (casa.almacen[op.clase] <= 0) delete casa.almacen[op.clase];
            mezcla.push({ attr: Lotes.mezcla(partes), n: r.peso || 1 });
            if (!lote) lote = op.lote;
        } else if (op.tipo === 'caja') {
            const cajas = _cajasCasa(casa).filter((c) => c.mineral === op.clase && (c.lote || '') === op.lote)
                .slice(0, Math.ceil(r.n / Ajustes.valor('refinado_unidades')));
            for (const c of cajas) {
                Cajas.mueve(c.id, 'casa', { tipo: 'perdida', motivo: 'consumida', t: Date.now() }, 'consumida en el taller', '');
            }
            mezcla.push({ attr: Lotes.mezcla(cajas.map((c) => ({ attr: c.attr || Lotes.ATTR_COMUN, n: 1 }))), n: r.peso || 1 });
            if (!lote) lote = op.lote;
        }
    }
    return { ok: true, mezcla, lote };
}

/** Calidad de partida de cada stat del plano con esos atributos mezclados. */
function calidades(p, attr) {
    const out = {};
    for (const [s, pesos] of Object.entries(p.stats)) {
        let num = 0, den = 0;
        for (const [a, w] of Object.entries(pesos)) { num += (attr[a] || 0) * w; den += w; }
        out[s] = r3(clamp01(den ? num / den / 1000 : 0));
    }
    return out;
}


// --- Prototipo y experimentacion ---

const vaAlTaller = (capa) => capa === 'comp' || capa === 'pieza';

/** `modelo`: en un plano de muebles, que modelo del catalogo se fabrica. */
function empieza(ship, casa, planoId, elegidas, modelo = '') {
    const t = asegura(ship);
    const p = PLANOS[planoId];
    if (!p) return { ok: false, motivo: 'plano_desconocido' };
    if (!t.planos.includes(planoId)) return { ok: false, motivo: 'no_sabes_ese_plano' };
    if (t.proto) return { ok: false, motivo: 'ya_hay_prototipo' };
    if (vaAlTaller(p.capa) && t.inv.length >= Ajustes.valor('taller_inv_max')) return { ok: false, motivo: 'taller_lleno' };
    const malo = modeloInvalido(p, modelo);
    if (malo) return { ok: false, motivo: malo };
    const ing = tomaIngredientes(ship, casa, p, elegidas, true, modelo);
    if (!ing.ok) return ing;
    const attr = Lotes.mezcla(ing.mezcla);
    const base = calidades(p, attr);
    const stats = {};
    for (const [s, c] of Object.entries(base)) stats[s] = { base: c, mejora: 0, puntos: 0 };
    // Los muebles fabricados de la casa: el rincon de taller da puntos y la
    // buena luz, acierto (deco_mejoras.js).
    const bon = DecoMejoras.deCasa(casa);
    t.proto = { plano: planoId, attr, lote: ing.lote || '', stats, puntos: puntosDe(t) + bon.experimentacion.valor,
        bonoExito: bon.precision.valor, usados: 0, t: Date.now() };
    if (p.capa === 'deco') t.proto.modelo = modelo;
    return { ok: true, proto: t.proto };
}

function _media(proto) {
    const v = Object.values(proto.stats);
    return v.length ? v.reduce((s, x) => s + clamp01(x.base + x.mejora), 0) / v.length : 0;
}

/** Las probabilidades del siguiente punto en esa stat, para enseñarlas antes. */
function probabilidades(proto, stat) {
    const st = proto && proto.stats[stat];
    if (!st) return null;
    const exito = Math.max(0.05, Math.min(0.95, 0.55 + 0.35 * _media(proto) - 0.03 * st.puntos + (proto.bonoExito || 0)));
    const critico = Math.min(0.5, 0.02 + 0.01 * st.puntos);
    const tope = st.mejora >= Ajustes.valor('taller_tope_mejora') - 1e-9;
    return { exito: r3(exito), critico: r3(critico), tope };
}

/**
 * Un punto en `stat`. `azar` 0..1. Resultados: 'critico' (+0,04),
 * 'exito' (+0,02), 'nada', 'fallo' (-0,01), 'roto' (se pierde todo).
 */
function experimenta(ship, stat, azar = Math.random) {
    const t = asegura(ship);
    const proto = t.proto;
    if (!proto) return { ok: false, motivo: 'sin_prototipo' };
    const st = proto.stats[stat];
    if (!st) return { ok: false, motivo: 'stat_desconocida' };
    if (proto.usados >= proto.puntos) return { ok: false, motivo: 'sin_puntos' };
    const pr = probabilidades(proto, stat);
    if (pr.tope) return { ok: false, motivo: 'al_tope' };
    proto.usados++;
    st.puntos++;
    const r = azar();
    let resultado;
    if (r < pr.critico) {
        t.proto = null;
        return { ok: true, resultado: 'roto', stat };
    } else if (r < pr.critico + pr.exito) {
        resultado = azar() < 0.05 ? 'critico' : 'exito';
        st.mejora = Math.min(Ajustes.valor('taller_tope_mejora'), st.mejora + (resultado === 'critico' ? 0.04 : 0.02));
    } else {
        resultado = azar() < 0.5 ? 'nada' : 'fallo';
        if (resultado === 'fallo') st.mejora = Math.max(-Ajustes.valor('taller_tope_mejora'), st.mejora - 0.01);
    }
    st.mejora = r3(st.mejora);
    return { ok: true, resultado, stat, proto };
}

/** Deja el prototipo. Los ingredientes ya se gastaron al empezar: no se devuelven. */
function abandona(ship) {
    const t = asegura(ship);
    if (!t.proto) return { ok: false, motivo: 'sin_prototipo' };
    t.proto = null;
    return { ok: true };
}

function _finales(stats, menos = 0) {
    const out = {};
    for (const [s, x] of Object.entries(stats)) out[s] = r3(clamp01(x.base + x.mejora - menos));
    return out;
}

/** Crea el objeto que sale de un plano con esas calidades finales. */
function producto(t, p, finales, attrBase, lote, fabricante, modelo) {
    const media = r3(Object.values(finales).reduce((s, v) => s + v, 0) / Math.max(1, Object.keys(finales).length));
    if (p.capa === 'deco') {
        // Al inventario de decoracion: quien llama lo mete (DecoTienda.meteFabricada).
        const e = Deco.deCatalogo(modelo);
        return { tipo: 'deco', plano: p.id, modelo, nombre: e ? e.nombre : modelo, calidad: Math.max(0.001, media),
            fabricante: fabricante || '' };
    }
    if (p.capa === 'comp') {
        const attr = Object.assign({}, attrBase);
        for (const [s, v] of Object.entries(finales)) attr[s] = Math.round(v * 1000);
        return { id: nuevoId(t, 'K'), tipo: 'comp', plano: p.id, nombre: p.nombre, calidad: media, stats: finales,
            attr, lote: lote || '', fabricante: fabricante || '' };
    }
    if (p.capa === 'pieza') {
        const extra = r3(Math.max(0, finales.principal - Ajustes.valor('taller_calidad_catalogo')) * Ajustes.valor('taller_extra_calidad'));
        const horas = Ajustes.valor('taller_aguante_min_h') + (Ajustes.valor('taller_aguante_max_h') - Ajustes.valor('taller_aguante_min_h')) * finales.aguante;
        const aguanteMax = Math.round(horas * 3600);
        return { id: nuevoId(t, 'P'), tipo: 'pieza', plano: p.id, modulo: p.modulo, nombre: p.nombre, calidad: media,
            stats: finales, extra, aguanteMax, aguante: aguanteMax, reparaciones: 0, montada: false,
            lote: lote || '', fabricante: fabricante || '' };
    }
    // Consumible: cuantos salen depende de la calidad.
    const n = Math.max(1, Math.round(p.min + (p.max - p.min) * finales.rendimiento));
    return { tipo: 'cons', plano: p.id, objeto: p.objeto, n, calidad: media };
}

/**
 * Termina el prototipo. `fijar`: guarda las mejoras como plano fijado para
 * hacer copias en serie. Devuelve {ok, item} (item.tipo 'cons' => quien
 * llama lo mete en la mochila).
 */
function termina(ship, fijar, nombreFijado) {
    const t = asegura(ship);
    const proto = t.proto;
    if (!proto) return { ok: false, motivo: 'sin_prototipo' };
    const p = PLANOS[proto.plano];
    const finales = _finales(proto.stats);
    const item = producto(t, p, finales, proto.attr, proto.lote, ship.name, proto.modelo);
    if (vaAlTaller(item.tipo)) t.inv.push(item);
    let fijado = null;
    if (fijar) {
        const mejoras = {};
        for (const [s, x] of Object.entries(proto.stats)) mejoras[s] = x.mejora;
        const porDefecto = p.capa === 'deco' ? item.nombre + ' fijado' : p.nombre + ' fijado';
        fijado = { id: nuevoId(t, 'F'), plano: p.id, nombre: String(nombreFijado || porDefecto).slice(0, 40),
            mejoras, calidad: item.calidad };
        if (proto.modelo) fijado.modelo = proto.modelo;
        t.fijados.push(fijado);
        if (t.fijados.length > 20) t.fijados.shift();
    }
    t.proto = null;
    return { ok: true, item, fijado };
}


// --- En serie ---

function serie(ship, casa, fijadoId, n, elegidas, ahora = Date.now()) {
    const t = asegura(ship);
    const f = t.fijados.find((x) => x.id === fijadoId);
    if (!f) return { ok: false, motivo: 'fijado_desconocido' };
    const p = PLANOS[f.plano];
    if (!p) return { ok: false, motivo: 'plano_desconocido' };
    const hueco = colaMax(t) - t.cola.length;
    if (hueco <= 0) return { ok: false, motivo: 'cola_llena' };
    const cuantos = Math.max(1, Math.min(Math.floor(n) || 1, hueco));
    if (vaAlTaller(p.capa) && t.inv.length + t.cola.length + cuantos > Ajustes.valor('taller_inv_max')) return { ok: false, motivo: 'taller_lleno' };
    const malo = modeloInvalido(p, f.modelo);
    if (malo) return { ok: false, motivo: malo };
    // Los muebles de descanso de la casa: la serie va mas deprisa (deco_mejoras.js).
    const paso = Ajustes.valor('taller_serie_s') * 1000 * (1 - DecoMejoras.deCasa(casa).descanso.valor);
    let hechos = 0;
    let fin = t.cola.length ? t.cola[t.cola.length - 1].fin : ahora;
    let motivo = '';
    for (let i = 0; i < cuantos; i++) {
        const ing = tomaIngredientes(ship, casa, p, elegidas, true, f.modelo);
        if (!ing.ok) { motivo = ing.motivo; break; }
        const attr = Lotes.mezcla(ing.mezcla);
        const base = calidades(p, attr);
        const stats = {};
        for (const [s, c] of Object.entries(base)) stats[s] = { base: c, mejora: f.mejoras[s] || 0 };
        const item = producto(t, p, _finales(stats, Ajustes.valor('taller_serie_penaliza')), attr, ing.lote, ship.name, f.modelo);
        fin = Math.max(fin, ahora) + paso;
        t.cola.push({ fin, item });
        hechos++;
    }
    if (!hechos) return { ok: false, motivo: motivo || 'faltan_ingredientes' };
    return { ok: true, hechos, motivo };
}

/**
 * Saca de la cola lo que ya esta hecho. Devuelve los items terminados
 * (los consumibles los mete en la mochila quien llama).
 */
function avanza(ship, ahora = Date.now()) {
    const t = asegura(ship);
    const hechos = [];
    while (t.cola.length && t.cola[0].fin <= ahora) {
        const { item } = t.cola.shift();
        if (vaAlTaller(item.tipo)) t.inv.push(item);
        hechos.push(item);
    }
    return hechos;
}

function mejoraTaller(ship) {
    const t = asegura(ship);
    if (t.nivel >= NIVELES_TALLER.length) return { ok: false, motivo: 'al_maximo' };
    const coste = NIVELES_TALLER[t.nivel];
    if ((ship.credits || 0) < coste) return { ok: false, motivo: 'sin_creditos', coste };
    ship.credits -= coste;
    t.nivel++;
    return { ok: true, nivel: t.nivel, coste };
}


// --- Piezas montadas y desgaste ---

function piezaMontada(ship, modulo) {
    const t = ship && ship.taller;
    if (!t || !Array.isArray(t.inv)) return null;
    return t.inv.find((x) => x.tipo === 'pieza' && x.montada && x.modulo === modulo) || null;
}

/**
 * Lo que suma una pieza montada a su modulo, en PASOS del modulo. Lo usa
 * Modulos.aplica. 0 si no hay pieza o esta averiada.
 */
function extraDe(ship, modulo) {
    const p = piezaMontada(ship, modulo);
    if (!p || !(p.aguante > 0)) return 0;
    const bajo = p.aguante < p.aguanteMax * Ajustes.valor('taller_desgaste_bajo');
    return (p.extra || 0) * (bajo ? Ajustes.valor('taller_rinde_bajo') : 1);
}

function monta(ship, piezaId) {
    const t = asegura(ship);
    const p = t.inv.find((x) => x.id === piezaId && x.tipo === 'pieza');
    if (!p) return { ok: false, motivo: 'no_tienes_esa_pieza' };
    for (const x of t.inv) if (x.tipo === 'pieza' && x.modulo === p.modulo) x.montada = false;
    p.montada = true;
    return { ok: true, pieza: p };
}

function desmonta(ship, piezaId) {
    const t = asegura(ship);
    const p = t.inv.find((x) => x.id === piezaId && x.tipo === 'pieza');
    if (!p) return { ok: false, motivo: 'no_tienes_esa_pieza' };
    p.montada = false;
    return { ok: true, pieza: p };
}

/**
 * Repara una pieza con un componente cualquiera del taller (el peor). Le
 * quita un 10 % del aguante maximo y la deja al 100 % del nuevo maximo.
 */
function repara(ship, piezaId) {
    const t = asegura(ship);
    const p = t.inv.find((x) => x.id === piezaId && x.tipo === 'pieza');
    if (!p) return { ok: false, motivo: 'no_tienes_esa_pieza' };
    if (p.aguante >= p.aguanteMax) return { ok: false, motivo: 'no_hace_falta' };
    const comps = t.inv.filter((x) => x.tipo === 'comp').sort((a, b) => a.calidad - b.calidad);
    if (!comps.length) return { ok: false, motivo: 'sin_componentes' };
    t.inv = t.inv.filter((x) => x.id !== comps[0].id);
    p.aguanteMax = Math.round(p.aguanteMax * (1 - Ajustes.valor('taller_repara_pierde')));
    p.aguante = p.aguanteMax;
    p.reparaciones = (p.reparaciones || 0) + 1;
    return { ok: true, pieza: p, gastado: comps[0].nombre };
}

/**
 * Gasta las piezas montadas. `uso`: segundos de uso de cada modulo en este
 * paso ({laser: 1, motor: 1, ...}). Devuelve los cambios de estado
 * ([{pieza, a: 'baja'|'averiada'}]) para avisar y recalcular la nave.
 */
function desgasta(ship, uso) {
    const t = ship && ship.taller;
    if (!t || !Array.isArray(t.inv)) return [];
    const cambios = [];
    // Cocina y camarote fabricados a bordo: todo se gasta mas despacio (deco_mejoras.js).
    let menos = null;
    for (const p of t.inv) {
        if (p.tipo !== 'pieza' || !p.montada || !(p.aguante > 0)) continue;
        if (menos === null) menos = DecoMejoras.bono(ship, 'cocina');
        const s = (uso[p.modulo] || 0) * (1 - menos);
        if (!(s > 0)) continue;
        const antes = p.aguante;
        p.aguante = Math.max(0, p.aguante - s);
        const umbral = p.aguanteMax * Ajustes.valor('taller_desgaste_bajo');
        if (antes > 0 && p.aguante <= 0) cambios.push({ pieza: p, a: 'averiada' });
        else if (antes >= umbral && p.aguante < umbral) cambios.push({ pieza: p, a: 'baja' });
    }
    return cambios;
}

/** Valor de referencia de un item (para el NPC, el mercado y el gremio). */
function valorDe(item) {
    const p = PLANOS[item.plano];
    if (!p) return 0;
    let v = p.valor * (0.5 + (item.calidad || 0));
    if (item.tipo === 'pieza' && item.aguanteMax) v *= 0.4 + 0.6 * (item.aguante / item.aguanteMax);
    return Math.round(v);
}

/** Suma reputacion de fabricante por algo vendido o entregado. */
function anotaVenta(ship, item, n = 1) {
    const t = asegura(ship);
    t.vendidas = (t.vendidas || 0) + n;
    // Los trofeos y el arte fabricados de la casa: mas reputacion (deco_mejoras.js).
    const prestigio = 1 + DecoMejoras.bono(ship, 'prestigio');
    t.rep = Math.min(100, r3((t.rep || 0) + n * (0.3 + 2 * (item.calidad || 0)) * (item.tipo === 'pieza' ? 2 : 0.5) * prestigio));
    return t.rep;
}

/** Saca un item del taller (para venderlo, entregarlo o ponerlo en el mercado). */
function quitaItem(ship, id) {
    const t = asegura(ship);
    const i = t.inv.findIndex((x) => x.id === id);
    if (i < 0) return null;
    const [item] = t.inv.splice(i, 1);
    if (item.montada) item.montada = false;
    return item;
}

function meteItem(ship, item) {
    const t = asegura(ship);
    if (t.inv.length >= Ajustes.valor('taller_inv_max')) return false;
    item.montada = false;
    t.inv.push(item);
    return true;
}


// --- Lo que ve el cliente ---

function itemParaCliente(x) {
    if (!x) return null;
    const o = Object.assign({}, x);
    if (x.tipo === 'pieza') {
        const d = Modulos.def(x.modulo);
        o.moduloNombre = d ? d.label : x.modulo;
        o.aguanteH = Math.round(x.aguante / 360) / 10;
        o.aguanteMaxH = Math.round(x.aguanteMax / 360) / 10;
        o.averiada = !(x.aguante > 0);
        o.baja = x.aguante < x.aguanteMax * Ajustes.valor('taller_desgaste_bajo');
        o.mejoraModulo = d ? r3((d.paso || 0) * (x.extra || 0)) : 0;
        o.unidad = d ? d.unidad : '';
    }
    o.valor = valorDe(x);
    const l = x.lote ? Lotes.info(x.lote) : null;
    o.loteNombre = l ? l.nombre : '';
    return o;
}

function planoParaCliente(p, sabe) {
    const o = {
        id: p.id, capa: p.capa, nombre: p.nombre, modulo: p.modulo || '', sabe: !!sabe,
        ranuras: p.ranuras.map((r) => ({ nombre: r.nombre, clases: r.clases || null, comp: r.comp || '',
            compNombre: r.comp ? PLANOS[r.comp].nombre : '', n: r.n, peso: r.peso || 1, frac: r.frac || 0 })),
        stats: Object.keys(p.stats),
        pesos: p.stats,
    };
    if (p.capa === 'deco') {
        // Que modelos hace y cuanto mineral pide cada uno, y a que mejora va.
        o.ambito = p.ambito;
        o.cats = p.cats;
        o.modelos = modelosDe(p).map((e) => ({ id: e.id, nombre: e.nombre, categoria: e.categoria,
            material: DecoMejoras.material(e.id), funcion: DecoMejoras.funcionDe(e.id),
            ranuras: ranurasDe(p, e.id).map((r) => r.n) }));
        const fns = [...new Set(p.cats.map((c) => DecoMejoras.FUNCION_DE_CATEGORIA[c]).filter(Boolean))];
        o.funciones = fns.map((f) => DecoMejoras.FUNCIONES[f].nombre + ': ' + DecoMejoras.FUNCIONES[f].efecto);
    }
    return o;
}

function paraCliente(ship, casa, ahora = Date.now()) {
    const t = asegura(ship);
    const proto = t.proto ? Object.assign({}, t.proto, {
        nombre: PLANOS[t.proto.plano].nombre,
        probabilidades: Object.fromEntries(Object.keys(t.proto.stats).map((s) => [s, probabilidades(t.proto, s)])),
        finales: _finales(t.proto.stats),
    }) : null;
    return {
        nivel: t.nivel,
        nivelMax: NIVELES_TALLER.length,
        costeMejora: t.nivel < NIVELES_TALLER.length ? NIVELES_TALLER[t.nivel] : null,
        rep: Math.floor(t.rep || 0),
        vendidas: t.vendidas || 0,
        puntos: puntosDe(t) + DecoMejoras.deCasa(casa).experimentacion.valor,
        colaMax: colaMax(t),
        mejoras: DecoMejoras.paraCliente(ship, casa),
        invMax: Ajustes.valor('taller_inv_max'),
        planos: Object.values(PLANOS).map((p) => planoParaCliente(p, t.planos.includes(p.id))),
        inv: t.inv.map(itemParaCliente),
        fijados: t.fijados.map((f) => Object.assign({ planoNombre: PLANOS[f.plano] ? PLANOS[f.plano].nombre : '' }, f)),
        cola: t.cola.map((c) => ({ fin: c.fin, quedaS: Math.max(0, Math.round((c.fin - ahora) / 1000)), nombre: c.item.nombre || (PLANOS[c.item.plano] || {}).nombre || '' })),
        proto,
        opciones: Object.fromEntries(t.planos.map((id) => [id, opciones(ship, casa, id)])),
    };
}


module.exports = {
    PLANOS, PLANOS_INICIALES, PLANOS_PREMIO, PLANOS_MUEBLES, MUEBLES, FAMILIAS, CALIDAD_CATALOGO, EXTRA_POR_CALIDAD, TOPE_MEJORA,
    SERIE_PENALIZA, SERIE_S, NIVELES_TALLER, INV_MAX, DESGASTE_BAJO, RINDE_BAJO,
    plano, modelosDe, ranurasDe, asegura, aprende, planoNuevoPara, puntosDe, colaMax,
    opcionesRanura, opciones, tomaIngredientes, calidades,
    empieza, probabilidades, experimenta, abandona, termina, serie, avanza, mejoraTaller,
    piezaMontada, extraDe, monta, desmonta, repara, desgasta,
    valorDe, anotaVenta, quitaItem, meteItem,
    itemParaCliente, planoParaCliente, paraCliente,
};
