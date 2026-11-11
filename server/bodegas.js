/**
 * LAS BODEGAS: donde van las cajas dentro de cada nave, y las reglas para
 * colocarlas.
 *
 * La distribucion sale de server/bodegas.json -una sola fuente: la leen
 * tambien deco_nave.js, el cliente (en s_init) y los scripts de Blender que
 * construyen los interiores-. Coordenadas del interior: origen en el umbral de
 * la escotilla, +x hacia dentro, y arriba, suelo pisable a y = SUELO.
 *
 * Una caja se coloca en planta (x, z) con un giro de 0, 90, 180 o 270 grados:
 * con giros libres dos cajas apiladas no casarian y la estiba seria un
 * rompecabezas de rombos. La ALTURA no la dice el cliente: la calcula el
 * servidor apoyando la caja en lo que tenga debajo -el suelo o la caja mas
 * alta que pise-, igual que haria la gravedad. Reglas de estiba:
 *   - dentro de una zona de carga (bodega o compartimento), sin salirse del
 *     techo de esa zona;
 *   - sin solaparse con otra caja;
 *   - apoyada al menos en un 70 % de su base (si no, se caeria);
 *   - nada encima de una caja FRAGIL;
 *   - cada caja aguanta encima hasta 4 veces su peso;
 *   - el peso total de la bodega no pasa de pesoMax.
 */

const DATOS = require('./bodegas.json');
const TALLAS = require('./cajas_tallas.json').tallas;

const SUELO = 0.08;
const APOYO_MINIMO = 0.70;
const CARGA_MAXIMA = 4.0;
const TOLERANCIA = 0.01;
const HOLGURA_ZONA = 0.02;

let _Naves = null;
function Naves() {
    if (!_Naves) _Naves = require('./naves.js');
    return _Naves;
}

/** Id del interior de la nave (clave de bodegas.json), o null. */
function interiorDe(ship) {
    const c = Naves().def(ship && ship.shipModel);
    return (c && c.interior) || null;
}

function claseDe(ship) {
    const id = interiorDe(ship);
    return (id && DATOS.clases[id]) || null;
}

function claseInterior(id) {
    return DATOS.clases[id] || null;
}

function salas(ship) {
    const c = claseDe(ship);
    return c ? c.salas : null;
}

function techo(ship) {
    const c = claseDe(ship);
    return c ? c.techo : 3.0;
}

/** Puntos de amarre: una reticula en cada zona, a `anclajePaso`. */
function anclajes(defCarga) {
    const out = [];
    const paso = defCarga.anclajePaso || 1.6;
    for (const zona of defCarga.zonas) {
        const [x0, x1, z0, z1] = zona.r;
        const nx = Math.max(1, Math.round((x1 - x0) / paso));
        const nz = Math.max(1, Math.round((z1 - z0) / paso));
        for (let i = 0; i <= nx; i++) {
            for (let j = 0; j <= nz; j++) {
                out.push([
                    Number((x0 + ((x1 - x0) * i) / nx).toFixed(3)),
                    Number((z0 + ((z1 - z0) * j) / nz).toFixed(3)),
                ]);
            }
        }
    }
    return out;
}

function cargaDe(ship) {
    const c = claseDe(ship);
    return c ? c.carga : null;
}

/**
 * Kilos que aguanta la bodega DE ESTA NAVE: los de su clase y, si la clase
 * lo dice (`pesoPorNivelBodega`), lo que añade cada nivel del modulo
 * "Bodega ampliada" (modulos.js). Asi la Freelancer, la nave de todos,
 * carga mas a medida que se mejora.
 */
function pesoMax(ship) {
    const c = cargaDe(ship);
    if (!c) return 0;
    const nivel = require('./modulos').nivelDe(ship, 'bodega');
    return c.pesoMax + (c.pesoPorNivelBodega || 0) * nivel;
}

function capacidad(ship) {
    const c = cargaDe(ship);
    if (!c) return { pesoMax: 0, volumen: 0 };
    let v = 0;
    for (const z of c.zonas) v += (z.r[1] - z.r[0]) * (z.r[3] - z.r[2]) * z.alto;
    return { pesoMax: pesoMax(ship), volumen: Number(v.toFixed(2)) };
}

function medidas(talla) {
    const t = TALLAS[talla];
    return t ? t.medidas : null;
}

function normalizaGiro(g) {
    // A cuartos de vuelta: 0..3
    const q = Math.round((Number(g) || 0) / (Math.PI / 2));
    return ((q % 4) + 4) % 4;
}

/** Caja alineada (con giro a cuartos de vuelta) de una caja en (x, y, z). */
function aabb(talla, x, y, z, cuarto) {
    const m = medidas(talla);
    if (!m) return null;
    const [w, h, d] = m;
    const rot = cuarto % 2 === 1;
    const ax = (rot ? d : w) / 2;
    const az = (rot ? w : d) / 2;
    return { minX: x - ax, maxX: x + ax, minY: y, maxY: y + h, minZ: z - az, maxZ: z + az };
}

function solapanPlanta(a, b) {
    const t = TOLERANCIA;
    return a.minX < b.maxX - t && a.maxX > b.minX + t && a.minZ < b.maxZ - t && a.maxZ > b.minZ + t;
}

function areaComun(a, b) {
    const dx = Math.min(a.maxX, b.maxX) - Math.max(a.minX, b.minX);
    const dz = Math.min(a.maxZ, b.maxZ) - Math.max(a.minZ, b.minZ);
    return dx > 0 && dz > 0 ? dx * dz : 0;
}

function zonaQueContiene(defCarga, r) {
    const h = HOLGURA_ZONA;
    for (const z of defCarga.zonas) {
        const [x0, x1, z0, z1] = z.r;
        if (r.minX >= x0 - h && r.maxX <= x1 + h && r.minZ >= z0 - h && r.maxZ <= z1 + h) return z;
    }
    return null;
}

/**
 * ¿Cabe `caja` en la bodega con su centro en (x, z) y ese giro? `enBodega`
 * son las cajas que ya estan dentro (objetos con talla, kg, categoria y su
 * ubicacion {x, y, z, giro}). Devuelve la altura a la que queda apoyada.
 */
let DecoNave = null;

function validaCaja(ship, enBodega, caja, x, z, giro, opciones = {}) {
    const def = cargaDe(ship);
    if (!def) return { ok: false, motivo: 'sin_bodega' };
    if (![x, z].every(Number.isFinite)) return { ok: false, motivo: 'posicion_invalida' };
    const px = Math.round(x * 1000) / 1000;
    const pz = Math.round(z * 1000) / 1000;
    const cuarto = normalizaGiro(giro);
    const base = aabb(caja.talla, px, 0, pz, cuarto);
    if (!base) return { ok: false, motivo: 'talla_desconocida' };
    const zona = zonaQueContiene(def, base);
    if (!zona) return { ok: false, motivo: 'fuera_de_la_bodega' };
    // Los asientos de pasaje y el hueco de delante quitan bodega (deco_nave.js;
    // se pide aqui dentro: deco_nave ya usa este modulo).
    if (Array.isArray(ship.decoNave) && ship.decoNave.length) {
        DecoNave = DecoNave || require('./deco_nave');
        for (const a of DecoNave.zonasDeAsientos(ship)) {
            if (solapanPlanta(base, a)) return { ok: false, motivo: 'asiento' };
        }
        // ...ni cortar el camino de la rampa a un asiento (camino_nave.js, fase 3 de pasajeros)
        if (!opciones.sinCamino) {
            const CN = require('./camino_nave');
            const plantas = enBodega.filter((o) => o.id !== caja.id && o.ubicacion)
                .map((o) => aabb(o.talla, o.ubicacion.x, o.ubicacion.y, o.ubicacion.z, normalizaGiro(o.ubicacion.giro))).filter(Boolean);
            const antes = CN.alcanzables(ship, { cajas: plantas });
            if (antes.size) {
                const despues = CN.alcanzables(ship, { cajas: plantas.concat([base]) });
                for (const id of antes) if (!despues.has(id)) return { ok: false, motivo: 'corta_el_paso' };
            }
        }
    }

    // Peso total
    let kg = caja.kg;
    for (const o of enBodega) if (o.id !== caja.id) kg += o.kg;
    if (!opciones.sinPeso && kg > pesoMax(ship) + 1e-6) return { ok: false, motivo: 'bodega_sin_peso' };

    // Lo que pisa: cajas cuya planta se solapa con la suya. Se apoya en la mas
    // alta; las demas quedan por debajo.
    const otras = enBodega.filter((o) => o.id !== caja.id).map((o) => ({
        o, r: aabb(o.talla, o.ubicacion.x, o.ubicacion.y, o.ubicacion.z, normalizaGiro(o.ubicacion.giro)),
    }));
    const pisadas = otras.filter((k) => solapanPlanta(base, k.r));
    let y = SUELO;
    for (const k of pisadas) y = Math.max(y, k.r.maxY);
    y = Math.round(y * 1000) / 1000;
    const r = aabb(caja.talla, px, y, pz, cuarto);
    if (r.maxY > SUELO + zona.alto + 0.02) return { ok: false, motivo: 'no_cabe_de_alto' };

    const apoyos = pisadas.filter((k) => Math.abs(k.r.maxY - y) < 0.02);
    if (y > SUELO + 0.001) {
        const area = (r.maxX - r.minX) * (r.maxZ - r.minZ);
        let apoyo = 0;
        for (const k of apoyos) apoyo += areaComun(r, k.r);
        if (apoyo < area * APOYO_MINIMO - 1e-6) return { ok: false, motivo: 'mal_apoyada' };
        if (apoyos.some((k) => k.o.categoria === 'fragil')) return { ok: false, motivo: 'sobre_fragil' };
        // Carga que soporta cada caja de la pila, contando la nueva.
        const cargaSobre = (k, extra) => {
            let total = extra;
            for (const s of otras) {
                if (s === k) continue;
                if (s.r.minY >= k.r.maxY - 0.02 && solapanPlanta(s.r, k.r)) total += s.o.kg;
            }
            return total;
        };
        for (const k of apoyos) {
            if (cargaSobre(k, caja.kg) > CARGA_MAXIMA * k.o.kg + 1e-6) return { ok: false, motivo: 'aplastaria' };
        }
    }
    return { ok: true, x: px, y, z: pz, giro: cuarto * Math.PI / 2, cuarto, zona: zona.tipo };
}

/**
 * ESTIBA AUTOMATICA: el mejor sitio libre para `caja`, o null. Se prueban
 * los sitios que dejan la caja pegada a algo -a las paredes de la zona y a
 * los costados de las otras cajas- y encima de cada una (centrada), con los
 * dos giros, y se queda el primero que valida por este orden:
 *   1. lo mas bajo (primero el suelo, luego apilar);
 *   2. lo mas hacia proa (la bodega se llena desde el fondo: la zona de la
 *      escotilla o la rampa queda libre para seguir cargando);
 *   3. lo mas pegado a la pared.
 * `zonaValida(zona)`: filtro opcional (la carga peligrosa, solo contencion).
 */
function buscaHueco(ship, enBodega, caja, zonaValida = null, opciones = {}) {
    const def = cargaDe(ship);
    if (!def) return null;
    const proaX = def.proa === '+x';
    const otras = enBodega.filter((o) => o.id !== caja.id);
    let mejor = null;
    let clave = null;
    for (const cuarto of [0, 1]) {
        const base = aabb(caja.talla, 0, 0, 0, cuarto);
        if (!base) return null;
        const hx = base.maxX, hz = base.maxZ;
        for (const zona of def.zonas) {
            if (zonaValida && !zonaValida(zona)) continue;
            const [x0, x1, z0, z1] = zona.r;
            // Sin repetidos (las cajas quedan alineadas y casi todas las
            // coordenadas se repiten), y solo de las cajas de esta zona.
            const xs = new Set([x0 + hx, x1 - hx]);
            const zs = new Set([z0 + hz, z1 - hz]);
            const mm = (v) => Math.round(v * 1000) / 1000;
            for (const o of otras) {
                const u = o.ubicacion;
                if (u.x < x0 - 1 || u.x > x1 + 1 || u.z < z0 - 1 || u.z > z1 + 1) continue;
                const r = aabb(o.talla, u.x, u.y, u.z, normalizaGiro(u.giro));
                xs.add(mm(r.minX - hx)); xs.add(mm(r.maxX + hx)); xs.add(mm(u.x));
                zs.add(mm(r.minZ - hz)); zs.add(mm(r.maxZ + hz)); zs.add(mm(u.z));
            }
            const cz = (z0 + z1) / 2;
            for (const x of xs) {
                if (x < x0 + hx - 1e-6 || x > x1 - hx + 1e-6) continue;
                for (const z of zs) {
                    if (z < z0 + hz - 1e-6 || z > z1 - hz + 1e-6) continue;
                    const v = validaCaja(ship, enBodega, caja, x, z, cuarto * Math.PI / 2, opciones);
                    if (!v.ok) continue;
                    // Menor es mejor, en este orden.
                    const k = [Math.round(v.y * 100), Math.round((proaX ? -x : x) * 100),
                        -Math.round(Math.abs(z - cz) * 100)];
                    if (clave === null || k[0] < clave[0] || (k[0] === clave[0] && (k[1] < clave[1]
                            || (k[1] === clave[1] && k[2] < clave[2])))) {
                        clave = k;
                        mejor = v;
                    }
                }
            }
        }
    }
    return mejor;
}

/** El anclaje mas cercano a (x, z), y a que distancia. */
function anclajeCercano(ship, x, z) {
    const def = cargaDe(ship);
    if (!def) return null;
    let mejor = null;
    for (const [ax, az] of anclajes(def)) {
        const d = Math.hypot(ax - x, az - z);
        if (!mejor || d < mejor.d) mejor = { x: ax, z: az, d };
    }
    return mejor;
}

/** Lo que el cliente necesita de las bodegas (una vez, en s_init). */
function paraCliente() {
    const out = {};
    for (const [id, c] of Object.entries(DATOS.clases)) {
        out[id] = Object.assign({}, c, {
            carga: c.carga ? Object.assign({}, c.carga, { anclajes: anclajes(c.carga) }) : null,
        });
    }
    return { clases: out, tallas: TALLAS };
}

module.exports = {
    SUELO,
    APOYO_MINIMO,
    CARGA_MAXIMA,
    interiorDe,
    claseDe,
    claseInterior,
    salas,
    techo,
    cargaDe,
    capacidad,
    pesoMax,
    anclajes,
    anclajeCercano,
    medidas,
    aabb,
    normalizaGiro,
    validaCaja,
    buscaHueco,
    paraCliente,
};
