/**
 * PROSPECCION CON EL SPEEDER
 *
 * Lo que da sentido a bajar el speeder de la bodega cerca de un yacimiento
 * (yacimientos.js). Dos cosas, las dos a ras de suelo:
 *
 *   SONDEO — dentro de la zona de un yacimiento, montado y casi parado, el
 *            speeder clava la sonda. La primera vez que ESE piloto sondea
 *            ESE yacimiento cobra el informe (mas cuanto mas rico) y le
 *            queda una baliza (`ship.sondeos`): el cliente la pinta como una
 *            columna de luz para volver luego con la nave a minar.
 *
 *   AFLORAMIENTOS — alrededor de cada yacimiento de tierra asoman cristales
 *            del mismo mineral, sueltos por el campo (de 120 a 750 m del
 *            centro). Pasando al lado con el speeder se recogen en su
 *            parrilla (`ship.speederCarga`, hasta CARGA_SPEEDER unidades) y,
 *            al guardarlo en la bodega, pasan a la bodega de la nave
 *            (`descarga`, con su capacidad). Rebrotan pasado un rato.
 *
 * El servidor no se fia del cliente: la posicion es la del speeder que el
 * propio cliente manda (c_speeder), y solo cuenta montado. Funciones puras
 * sobre planeta, yacimiento y nave: se prueban sin el juego
 * (tests/prospeccion.js).
 */
const Economy = require('./economy');
const Ajustes = require('./ajustes');
const Lotes = require('./lotes');

/** El lote de un yacimiento de tierra: el mismo que da al minarlo (bucle.js). */
function loteDe(planeta, y, ship) {
    const sis = (planeta && planeta.systemId) || (ship && ship.systemId);
    return Lotes.loteParaFuente(sis, y.oreType, 'yac:' + y.id, Date.now(), (planeta && planeta.id) || '');
}

const POR_YACIMIENTO = 7;
const DIST_MIN = 120.0;               // m del centro del yacimiento
const DIST_MAX = 750.0;
const UNIDADES = [4, 9];
const REBROTA_MS = Number(process.env.NAVES_AFLORAMIENTO_REBROTA_MS) || 10 * 60 * 1000;
const ALCANCE_RECOGER = 9.0;          // m del speeder al cristal
const CARGA_SPEEDER = 40;             // unidades en la parrilla
const PAGO_SONDEO = 120;              // creditos base del informe
const PAGO_POR_RIQUEZA = 60;          // mas por cada punto de riqueza
const VEL_SONDEO = 9.0;               // m/s: mas deprisa no se clava la sonda

function arco(a, b, r) {
    const dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    return Math.acos(Math.max(-1, Math.min(1, dot))) * r;
}

function norm(v) {
    const l = Math.hypot(v[0], v[1], v[2]) || 1;
    return [v[0] / l, v[1] / l, v[2] / l];
}

function cruz(a, b) {
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
}

/** Azar repetible a partir de un texto (el id del yacimiento). */
function azarDe(texto) {
    let h = 2166136261;
    for (let i = 0; i < texto.length; i++) h = Math.imul(h ^ texto.charCodeAt(i), 16777619);
    let s = h >>> 0;
    return () => {
        s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
        return s / 4294967296;
    };
}

/**
 * Los cristales de un yacimiento de tierra, creados la primera vez (se
 * guardan en el propio yacimiento: viven en yacimientos.json con el).
 * `enTierra(d)`: si la direccion `d` es tierra firme fuera de poblado.
 */
function prepara(planeta, y, enTierra) {
    if (y.marino) return [];
    if (Array.isArray(y.afl)) return y.afl;
    const r = planeta.radius || 7000.0;
    const d = [y.nx, y.ny, y.nz];
    const ref = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    const u = norm(cruz(ref, d));
    const v = cruz(d, u);
    const azar = azarDe(String(y.id));
    const afl = [];
    for (let k = 0; k < Ajustes.valor('prosp_cristales') * 4 && afl.length < Ajustes.valor('prosp_cristales'); k++) {
        const ang = azar() * Math.PI * 2;
        const dist = Ajustes.valor('prosp_dist_min') + Math.sqrt(azar()) * (Ajustes.valor('prosp_dist_max') - Ajustes.valor('prosp_dist_min'));
        const a = dist / r;
        const p = norm([
            d[0] + (u[0] * Math.cos(ang) + v[0] * Math.sin(ang)) * a,
            d[1] + (u[1] * Math.cos(ang) + v[1] * Math.sin(ang)) * a,
            d[2] + (u[2] * Math.cos(ang) + v[2] * Math.sin(ang)) * a,
        ]);
        const n = UNIDADES[0] + Math.floor(azar() * (UNIDADES[1] - UNIDADES[0] + 1));
        if (enTierra && !enTierra(p)) continue;
        afl.push({ i: afl.length, nx: Number(p[0].toFixed(6)), ny: Number(p[1].toFixed(6)),
            nz: Number(p[2].toFixed(6)), n, tomado: 0 });
    }
    y.afl = afl;
    return afl;
}

function vivo(a, ahora) {
    return !a.tomado || ahora - a.tomado >= (Ajustes.valor('prosp_rebrota_min') * 60000);
}

/** Los que han vuelto a brotar desde la ultima vez: true si cambio algo. */
function rebrota(y, ahora) {
    let cambio = false;
    for (const a of (y.afl || [])) {
        if (a.tomado && ahora - a.tomado >= (Ajustes.valor('prosp_rebrota_min') * 60000)) { a.tomado = 0; cambio = true; }
    }
    return cambio;
}

/** Lo que lleva la parrilla del speeder, en unidades. */
function cargaTotal(ship) {
    let t = 0;
    for (const k in (ship.speederCarga || {})) t += Math.max(0, Math.floor(ship.speederCarga[k] || 0));
    return t;
}

/**
 * Recoger el cristal `i` de `y`. `dir`: direccion unitaria del speeder desde
 * el centro del planeta. Devuelve {ok, mineral, n, carga} o {ok: false, motivo}.
 */
function recoge(planeta, y, i, ship, dir, ahora) {
    const a = (y.afl || [])[i];
    if (!a) return { ok: false, motivo: 'no_existe' };
    if (!vivo(a, ahora)) return { ok: false, motivo: 'ya_tomado' };
    const r = planeta.radius || 7000.0;
    if (arco(dir, [a.nx, a.ny, a.nz], r) > Ajustes.valor('prosp_alcance')) return { ok: false, motivo: 'lejos' };
    const hueco = Ajustes.valor('prosp_carga_speeder') - cargaTotal(ship);
    if (hueco <= 0) return { ok: false, motivo: 'lleno' };
    const n = Math.min(a.n, hueco);
    ship.speederCarga = ship.speederCarga || {};
    ship.speederCarga[y.oreType] = (ship.speederCarga[y.oreType] || 0) + n;
    // Los cristales son del mismo lote que la veta de debajo.
    if (!ship.speederLotes || typeof ship.speederLotes !== 'object') ship.speederLotes = {};
    const sin = Object.assign({}, ship.speederCarga);
    sin[y.oreType] -= n;
    Lotes.reconcilia(ship.speederLotes, sin);
    const l = loteDe(planeta, y, ship);
    Lotes.pon(ship.speederLotes, y.oreType, [{ id: l ? l.id : Lotes.COMUN, n }]);
    if (l) Lotes.gasta(l.id, n);
    a.tomado = ahora;
    return { ok: true, mineral: y.oreType, n, carga: cargaTotal(ship) };
}

/**
 * Sondear `y` desde `dir`, a `vel` m/s. La primera vez paga y deja la
 * baliza. Devuelve {ok, nuevo, pago, ...datos del yacimiento} o {ok: false, motivo}.
 */
function sondea(planeta, y, ship, dir, vel) {
    const r = planeta.radius || 7000.0;
    if (arco(dir, [y.nx, y.ny, y.nz], r) > (y.radius || 350.0)) return { ok: false, motivo: 'fuera' };
    if (Math.abs(vel) > Ajustes.valor('prosp_vel_sondeo')) return { ok: false, motivo: 'deprisa' };
    ship.sondeos = ship.sondeos || {};
    const nuevo = !ship.sondeos[y.id];
    let pago = 0;
    if (nuevo) {
        pago = Math.round(Ajustes.valor('prosp_pago_sondeo') + Ajustes.valor('prosp_pago_riqueza') * (y.richness || 1));
        ship.credits = (ship.credits || 0) + pago;
        ship.sondeos[y.id] = { planetId: planeta.id, nx: y.nx, ny: y.ny, nz: y.nz, name: y.name,
            ore: y.oreType, richness: y.richness };
    }
    // EL INFORME REVELA EL LOTE (lotes.js): sus cinco atributos, cuanto le
    // queda y cuantos dias. El primero que lo sondea le pone su nombre.
    const l = loteDe(planeta, y, ship);
    let lote = null, descubridor = false;
    if (l) {
        descubridor = Lotes.descubre(l.id, ship.name, ship.token);
        lote = Lotes.resumen(l);
        if (ship.sondeos[y.id]) ship.sondeos[y.id].lote = l.id;
    }
    return { ok: true, nuevo, pago, id: y.id, name: y.name, ore: y.oreType, richness: y.richness,
        restante: y.restante, cantidad: y.cantidad, lote, descubridor };
}

/** Quita las balizas de yacimientos que ya no existen (agotados). */
function limpiaSondeos(ship, existe) {
    for (const id of Object.keys(ship.sondeos || {})) if (!existe(id)) delete ship.sondeos[id];
}

/**
 * Pasa la parrilla del speeder a la bodega de la nave, lo que quepa. Lo que
 * no cabe se queda en la parrilla. Devuelve {movido: {mineral: n}, queda: n}.
 */
function descarga(ship) {
    const movido = {};
    ship.cargoHold = ship.cargoHold || {};
    for (const k of Object.keys(ship.speederCarga || {})) {
        const tiene = Math.max(0, Math.floor(ship.speederCarga[k] || 0));
        if (tiene <= 0) { delete ship.speederCarga[k]; continue; }
        const cabe = Economy.unitsThatFit(ship.cargoHold, ship.cargoCapacity || 0);
        const n = Math.min(tiene, Math.max(0, cabe));
        if (n > 0) {
            if (!ship.speederLotes || typeof ship.speederLotes !== 'object') ship.speederLotes = {};
            Lotes.reconcilia(ship.speederLotes, ship.speederCarga);
            Lotes.poneEnNave(ship, k, Lotes.quita(ship.speederLotes, k, n, 'mejor'));
            movido[k] = n;
        }
        ship.speederCarga[k] = tiene - n;
        if (ship.speederCarga[k] <= 0) delete ship.speederCarga[k];
    }
    return { movido, queda: cargaTotal(ship) };
}

/** Lo que el cliente ve de los cristales de un yacimiento: solo los que hay. */
function paraCliente(y, ahora) {
    return (y.afl || []).filter((a) => vivo(a, ahora)).map((a) => ({ i: a.i, nx: a.nx, ny: a.ny, nz: a.nz, n: a.n }));
}

module.exports = {
    POR_YACIMIENTO, DIST_MIN, DIST_MAX, REBROTA_MS, ALCANCE_RECOGER, CARGA_SPEEDER, PAGO_SONDEO, PAGO_POR_RIQUEZA,
    VEL_SONDEO, prepara, rebrota, recoge, sondea, limpiaSondeos, descarga, cargaTotal, paraCliente, vivo, arco,
};
