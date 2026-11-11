/**
 * DECORACION DEL INTERIOR DE LA NAVE
 *
 * Como la de la casa (decoracion.js), pero dentro de la propia nave y solo con
 * las piezas de ambito "nave" del catalogo. Lo puesto vive en la ficha del
 * piloto (`ship.decoNave`), porque la nave es suya y va con el: se guarda con
 * el resto de la partida (persistence.js).
 *
 * COORDENADAS: las LOCALES del interior -las del .glb, las mismas que usa
 * NaveInterior.gd-: origen en el umbral de la escotilla, +x hacia dentro, y
 * arriba, z a los lados; en metros. El suelo pisable esta en y = 0.08 y el
 * techo en 3.0. Cada pieza guarda donde queda SU ORIGEN (el centro de la base
 * del modelo) y su giro alrededor de la vertical; el cliente decide ese origen
 * segun a que se apunte -suelo, pared o techo- y el servidor comprueba que
 * cae dentro de la nave y que no se mete en otra pieza.
 *
 * Modulo puro, como deco_tienda.js: muta la ficha y devuelve un resultado; no
 * sabe de sockets ni de disco.
 */

const Deco = require('./decoracion');
const Ajustes = require('./ajustes');
const Naves = require('./naves');
const Bodegas = require('./bodegas');

// Cuantas piezas caben en una nave.
const MAX_OBJETOS = 80;

// Holgura con la que una pieza puede asomar de la sala donde esta su origen:
// un cuadro colgado tiene el origen pegado al muro, y un pie de lampara en la
// esquina asoma unos centimetros por el zocalo.
const HOLGURA_SALA = 0.2;

// Dos piezas que solo se tocan -una encima de otra, dos cajas lado a lado- no
// se solapan: hace falta meterse mas que esto.
const TOLERANCIA_SOLAPE = 0.01;

const SUELO = 0.08;
const TECHO = 3.0;

// Las salas de cada interior, en planta: [x0, x1, z0, z1], y la altura del
// techo. Salen de server/bodegas.json, la misma fuente que usan la bodega, el
// cliente y los scripts de Blender que construyen los interiores. Antes eran
// una tabla copiada aqui y en DecoNave.gd.
function salasDe(ship) {
    return Bodegas.salas(ship);
}

const SALAS = new Proxy({}, {
    get: (_o, id) => (Bodegas.claseInterior(id) || {}).salas,
});


function normalizaGiro(g) {
    const DOS_PI = Math.PI * 2;
    let r = g % DOS_PI;
    if (r > Math.PI) r -= DOS_PI;
    if (r <= -Math.PI) r += DOS_PI;
    return Math.round(r * 10000) / 10000;
}


/**
 * Caja alineada con los ejes que ocupa una pieza con su origen en (x, y, z) y
 * ese giro. La planta girada se envuelve en su caja: para piezas de palmo es
 * de sobra precisa, y es lo mismo que calcula el cliente para el fantasma.
 *
 * El modelo tiene el frente en -z (Godot) y, en las de pared, el fondo en z=0:
 * su planta va de -fondo a 0 en z local, no centrada.
 */
function caja(e, x, y, z, giro) {
    const z0 = e.montaje === 'pared' ? -e.fondo : -e.fondo / 2;
    const z1 = e.montaje === 'pared' ? 0 : e.fondo / 2;
    return Object.assign(_planta(x, z, giro, e.ancho, z0, z1), { minY: y + (e.elevacion || 0), maxY: y + e.alto });
}

// La planta girada de un rectangulo de la pieza (x de -ancho/2 a ancho/2, z
// de z0 a z1, en sus ejes), envuelta en su caja.
function _planta(x, z, giro, ancho, z0, z1) {
    const c = Math.cos(giro);
    const s = Math.sin(giro);
    let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
    for (const lx of [-ancho / 2, ancho / 2]) {
        for (const lz of [z0, z1]) {
            // Giro alrededor de +y, como Basis(Vector3.UP, giro) en Godot.
            const wx = x + lx * c + lz * s;
            const wz = z - lx * s + lz * c;
            minX = Math.min(minX, wx); maxX = Math.max(maxX, wx);
            minZ = Math.min(minZ, wz); maxZ = Math.max(maxZ, wz);
        }
    }
    return { minX, maxX, minZ, maxZ };
}


// ------------------------------------------------------------
//  ASIENTOS DE PASAJE (viajeros.js)
//
//  Las piezas con `plazas` en el catalogo. Van en el suelo, y delante
//  necesitan un hueco libre (`viajeros_asiento_frente`, del suelo a 1,8 m)
//  para poder sentarse: ni piezas ni cajas. Donde hay un asiento o su hueco
//  no se estiban cajas (Bodegas.validaCaja): mas plazas, menos bodega.
// ------------------------------------------------------------

const ALTO_FRENTE = 1.8;

function esAsiento(e) {
    return !!(e && Array.isArray(e.plazas) && e.plazas.length);
}

/** El hueco de delante de un asiento (el frente de la pieza es -z). */
function frenteDe(e, x, y, z, giro) {
    const f = Ajustes.valor('viajeros_asiento_frente');
    return Object.assign(_planta(x, z, giro, e.ancho, -e.fondo / 2 - f, -e.fondo / 2), { minY: y, maxY: y + ALTO_FRENTE });
}

/** Lo que ocupan los asientos puestos, con su hueco: [{minX..maxZ}]. */
function zonasDeAsientos(ship, excluyeId = '') {
    const out = [];
    // Sin nada puesto no hace falta ni cargar el catalogo (la estiba lo llama mucho).
    if (!Array.isArray(ship.decoNave) || !ship.decoNave.length) return out;
    for (const o of ship.decoNave) {
        if (o.id === excluyeId) continue;
        const e = Deco.deCatalogo(o.tipo);
        if (!esAsiento(e)) continue;
        out.push(caja(e, o.x, o.y, o.z, o.giro), frenteDe(e, o.x, o.y, o.z, o.giro));
    }
    return out;
}

/**
 * Las plazas de la nave en el orden en que se ocupan (pieza a pieza, para
 * que los de un encargo vayan juntos): {id: "<pieza>:<n>", pieza, clase,
 * x, y, z, giro}, con (x, y, z) la cadera en coordenadas del interior.
 */
function plazasDe(ship) {
    const out = [];
    for (const o of lista(ship)) {
        const e = Deco.deCatalogo(o.tipo);
        if (!esAsiento(e)) continue;
        const c = Math.cos(o.giro);
        const s = Math.sin(o.giro);
        const mm = (v) => Math.round(v * 1000) / 1000;
        e.plazas.forEach(([lx, ly, lz], k) => {
            out.push({ id: `${o.id}:${k}`, pieza: o.id, clase: e.clase, giro: o.giro,
                x: mm(o.x + lx * c + lz * s), y: mm(o.y + ly), z: mm(o.z - lx * s + lz * c) });
        });
    }
    return out;
}

function _dentroDeSalas(salas, r) {
    // Las cuatro esquinas, cada una en alguna sala (las salas se tocan).
    for (const [px, pz] of [[r.minX, r.minZ], [r.minX, r.maxZ], [r.maxX, r.minZ], [r.maxX, r.maxZ]]) {
        if (!salas.some(([x0, x1, z0, z1]) => px >= x0 - 0.01 && px <= x1 + 0.01 && pz >= z0 - 0.01 && pz <= z1 + 0.01)) return false;
    }
    return true;
}

function _solapaPlanta(a, b) {
    const t = TOLERANCIA_SOLAPE;
    return a.minX < b.maxX - t && a.maxX > b.minX + t && a.minZ < b.maxZ - t && a.maxZ > b.minZ + t;
}


function seSolapan(a, b) {
    const t = TOLERANCIA_SOLAPE;
    return a.minX < b.maxX - t && a.maxX > b.minX + t
        && a.minY < b.maxY - t && a.maxY > b.minY + t
        && a.minZ < b.maxZ - t && a.maxZ > b.minZ + t;
}


function lista(ship) {
    if (!Array.isArray(ship.decoNave)) ship.decoNave = [];
    return ship.decoNave;
}


/**
 * ¿Se puede poner `tipo` con el origen en (x, y, z)? No toca nada.
 * `opciones.cajas`: las plantas de las cajas de la bodega ({minX..maxZ}),
 * que no pueden pisar un asiento ni su hueco.
 */
function valida(ship, tipo, x, y, z, giro, excluyeId, opciones = {}) {
    const e = Deco.deCatalogo(tipo);
    if (!e) return { ok: false, motivo: 'objeto_desconocido' };
    if (e.ambito !== 'nave') return { ok: false, motivo: 'no_es_de_nave' };
    if (![x, y, z, giro].every(Number.isFinite)) return { ok: false, motivo: 'posicion_invalida' };
    const salas = salasDe(ship);
    if (!salas) return { ok: false, motivo: 'sin_interior' };

    const px = Math.round(x * 1000) / 1000;
    const py = Math.round(y * 1000) / 1000;
    const pz = Math.round(z * 1000) / 1000;
    const pg = normalizaGiro(giro);

    const h = HOLGURA_SALA;
    const enSala = salas.some(([x0, x1, z0, z1]) => px >= x0 - h && px <= x1 + h && pz >= z0 - h && pz <= z1 + h);
    if (!enSala) return { ok: false, motivo: 'fuera_de_la_nave' };
    const r = caja(e, px, py, pz, pg);
    if (r.minY < SUELO - 0.05 || r.maxY > Bodegas.techo(ship) + 0.05) return { ok: false, motivo: 'fuera_de_la_nave' };

    // La refineria de a bordo y su bandeja (bodegas.json, carga.refineria).
    const ref = (Bodegas.cargaDe(ship) || {}).refineria;
    if (ref) {
        for (const [x0, x1, z0, z1] of [ref.maquina, ref.bandeja]) {
            if (r.minX < x1 && r.maxX > x0 && r.minZ < z1 && r.maxZ > z0) return { ok: false, motivo: 'ocupado' };
        }
    }
    for (const o of lista(ship)) {
        if (o.id === excluyeId) continue;
        const eo = Deco.deCatalogo(o.tipo);
        if (!eo) continue;
        if (seSolapan(r, caja(eo, o.x, o.y, o.z, o.giro))) return { ok: false, motivo: 'ocupado', con: o.id };
        // Nada en el hueco de delante de un asiento.
        if (esAsiento(eo) && seSolapan(r, frenteDe(eo, o.x, o.y, o.z, o.giro))) return { ok: false, motivo: 'tapa_asiento', con: o.id };
    }
    if (esAsiento(e)) {
        if (r.minY > SUELO + 0.02) return { ok: false, motivo: 'asiento_en_el_suelo' };
        const f = frenteDe(e, px, py, pz, pg);
        if (!_dentroDeSalas(salas, f)) return { ok: false, motivo: 'asiento_sin_paso' };
        if (ref) {
            for (const [x0, x1, z0, z1] of [ref.maquina, ref.bandeja]) {
                if (f.minX < x1 && f.maxX > x0 && f.minZ < z1 && f.maxZ > z0) return { ok: false, motivo: 'asiento_sin_paso' };
            }
        }
        for (const o of lista(ship)) {
            if (o.id === excluyeId) continue;
            const eo = Deco.deCatalogo(o.tipo);
            if (eo && seSolapan(f, caja(eo, o.x, o.y, o.z, o.giro))) return { ok: false, motivo: 'asiento_sin_paso', con: o.id };
        }
        for (const k of (opciones.cajas || [])) {
            if (_solapaPlanta(r, k) || _solapaPlanta(f, k)) return { ok: false, motivo: 'asiento_sobre_cajas' };
        }
    }
    // Desde la rampa se tiene que poder llegar andando a cada asiento (fase 3 de pasajeros,
    // camino_nave.js): ni el nuevo puede quedar encerrado ni la pieza puede cortar el paso a otro.
    if (esAsiento(e) || lista(ship).some((o) => esAsiento(Deco.deCatalogo(o.tipo)))) {
        const CN = require('./camino_nave');
        const piezas = lista(ship).filter((o) => o.id !== excluyeId).concat([{ id: excluyeId || '_nueva', tipo, x: px, y: py, z: pz, giro: pg }]);
        const antes = CN.alcanzables(ship, { cajas: opciones.cajas });
        const despues = CN.alcanzables(ship, { piezas, cajas: opciones.cajas });
        for (const p of plazasDe({ decoNave: piezas })) {
            const nueva = p.pieza === (excluyeId || '_nueva');
            if (!despues.has(p.id) && (nueva || antes.has(p.id))) return { ok: false, motivo: 'asiento_sin_camino', con: p.pieza };
        }
    }
    return { ok: true, x: px, y: py, z: pz, giro: pg };
}


/** `cal`: la calidad si la pieza es fabricada (deco_mejoras.js). */
function coloca(ship, tipo, x, y, z, giro, cal, opciones = {}) {
    if (lista(ship).length >= Ajustes.valor('deco_max_nave')) return { ok: false, motivo: 'nave_llena' };
    const v = valida(ship, tipo, x, y, z, giro, '', opciones);
    if (!v.ok) return v;
    ship.decoNaveSeq = (Number(ship.decoNaveSeq) || 0) + 1;
    const obj = { id: 'n' + ship.decoNaveSeq, tipo, x: v.x, y: v.y, z: v.z, giro: v.giro };
    if (cal > 0) obj.cal = Math.min(1, cal);
    lista(ship).push(obj);
    return { ok: true, obj };
}


/** `opciones.ocupadas`: ids de las piezas con un viajero sentado, que no se tocan. */
function mueve(ship, id, x, y, z, giro, opciones = {}) {
    const obj = lista(ship).find((o) => o.id === id);
    if (!obj) return { ok: false, motivo: 'no_existe' };
    if (opciones.ocupadas && opciones.ocupadas.has(id)) return { ok: false, motivo: 'asiento_ocupado' };
    const v = valida(ship, obj.tipo, x, y, z, giro, id, opciones);
    if (!v.ok) return v;
    obj.x = v.x; obj.y = v.y; obj.z = v.z; obj.giro = v.giro;
    return { ok: true, obj };
}


function quita(ship, id, opciones = {}) {
    const l = lista(ship);
    const i = l.findIndex((o) => o.id === id);
    if (i < 0) return { ok: false, motivo: 'no_existe' };
    if (opciones.ocupadas && opciones.ocupadas.has(id)) return { ok: false, motivo: 'asiento_ocupado' };
    const obj = l[i];
    l.splice(i, 1);
    return { ok: true, obj };
}


/**
 * Solo el dueño, a pie y con la nave quieta: posada o aparcada. De visita en
 * una nave ajena no se toca nada -el visitante va en su propio slot de
 * pasajero, no en el de a pie, asi que esto ya lo deja fuera-.
 */
function puedeEditar(ship, esPasajero) {
    if (!ship || !ship.token) return { ok: false, motivo: 'sin_sesion' };
    if (esPasajero) return { ok: false, motivo: 'no_es_tuya' };
    if (!salasDe(ship)) return { ok: false, motivo: 'sin_interior' };
    if (process.env.NAVES_DECO_SIN_CERCANIA === '1') return { ok: true };
    if (!ship.isOnFoot) return { ok: false, motivo: 'no_estas_a_pie' };
    if (!(ship.isLanded || ship.isParked || process.env.NAVES_TEST_POSADO === '1')) {
        return { ok: false, motivo: 'nave_en_marcha' };
    }
    return { ok: true };
}


/** Lo que viene del disco, sin fiarse: solo piezas de nave y numeros sanos. */
function limpia(l) {
    const out = [];
    if (!Array.isArray(l)) return out;
    const vistos = new Set();
    for (const o of l) {
        if (!o || typeof o.id !== 'string' || vistos.has(o.id)) continue;
        const e = Deco.deCatalogo(o.tipo);
        if (!e || e.ambito !== 'nave') continue;
        const n = [o.x, o.y, o.z, o.giro].map(Number);
        if (!n.every(Number.isFinite)) continue;
        vistos.add(o.id);
        const x = { id: o.id, tipo: o.tipo, x: n[0], y: n[1], z: n[2], giro: n[3] };
        if (Number(o.cal) > 0) x.cal = Math.min(1, Number(o.cal));
        out.push(x);
        if (out.length >= Ajustes.valor('deco_max_nave')) break;
    }
    return out;
}


function publica(o) {
    const p = { id: o.id, tipo: o.tipo, x: o.x, y: o.y, z: o.z, giro: o.giro };
    if (o.cal > 0) p.cal = o.cal;
    return p;
}


function paraCliente(ship) {
    return lista(ship).map(publica);
}


module.exports = {
    MAX_OBJETOS, SALAS, SUELO, TECHO,
    valida, coloca, mueve, quita, puedeEditar, limpia, publica, paraCliente,
    esAsiento, frenteDe, zonasDeAsientos, plazasDe,
    // Para los bancos.
    caja, seSolapan,
};
