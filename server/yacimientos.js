/**
 * YACIMIENTOS DE SUPERFICIE: al azar, con fondo, y que se reponen.
 *
 * Antes eran cuatro por planeta, fijos (sacados de la semilla del planeta)
 * e inagotables: una vez encontrados, no habia nada mas que buscar. Ahora:
 *
 *   - Cada uno nace en un sitio AL AZAR del planeta, en tierra firme y lejos
 *     de ciudades, puestos, casas, ruinas y de los otros yacimientos.
 *   - Toma el mineral y el nombre del bioma donde cae (el mismo criterio que
 *     el bucle usa para saber sobre que bioma esta una nave).
 *   - Tiene una cantidad de mineral (`restante`). Minando dentro se gasta;
 *     a cero desaparece y, pasado REPOSICION_MS, nace otro en otro sitio.
 *   - El nuevo nunca nace cerca de un piloto (nada aparece delante de nadie).
 *   - Viven en disco (yacimientos.json): un reinicio no los recoloca.
 *
 * Los puestos de carga NO dependen de esto: se siguen colocando esquivando
 * los yacimientos "de semilla" de siempre (Cities.generateDeposits), para
 * que no cambien de sitio. Son los yacimientos los que esquivan a los puestos.
 */
const Comarcas = require('./comarcas.js');
const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const Terrain = require('./planet_terrain');
const Cities = require('./planet_cities');
const Mar = require('./mar');
// Los cristales que asoman alrededor de cada uno (se recogen con el speeder).
const Prospeccion = require('./prospeccion');
const { DATA } = require('./rutas.js');

const POR_PLANETA = 4;
// Ademas de los de tierra, en los planetas con agua (mar.js). Van aparte: si
// compartieran cuota, el mar -que es media superficie- se comeria la tierra.
const POR_PLANETA_MAR = 2;
const RADIO = 350.0;                  // m de la zona activa (depositAtDirection)
const CANTIDAD_MIN = 60;              // unidades de mineral al nacer
const CANTIDAD_MAX = 120;
const RIQUEZA_MIN = 1.6;
const RIQUEZA_MAX = 2.5;
const REPOSICION_MS = Number(process.env.NAVES_YACIMIENTO_REPOSICION_MS) || 5 * 60 * 1000;
const LEJOS_DE_PILOTOS = 2500.0;      // m por la superficie: el nuevo no nace a la vista
const ENTRE_YACIMIENTOS = 1500.0;     // m minimos entre dos yacimientos
const MARGEN_CIUDAD = 150.0;
const MARGEN_PUESTO = 120.0;
const MARGEN_CASA = 100.0;
const MARGEN_RUINA = 100.0;
const INTENTOS = 400;

// Del bioma (mismo criterio que juego/bucle.js) al mineral y los nombres.
const POR_BIOMA = {
    glacial: { biome: 'Glacial (Polos/Agua)', ore: 'Agua Pesada',
        nombres: ['Bolsa de Agua Pesada', 'Glaciar Fósil de Agua Pesada', 'Lente de Hielo Pesado'] },
    montanoso: { biome: 'Montañoso (Basalto/Feldespato)', ore: 'Feldespato',
        nombres: ['Veta Madre de Feldespato', 'Filón de Feldespato', 'Cresta de Feldespato'] },
    volcanico: { biome: 'Volcánico (Lava/Piroxeno)', ore: 'Piroxeno',
        nombres: ['Veta Rica de Piroxeno', 'Chimenea de Piroxeno', 'Colada de Piroxeno'] },
    desertico: { biome: 'Desértico (Cráteres/Corindón)', ore: 'Corindón',
        nombres: ['Grieta Profunda de Corindón', 'Hondonada de Corindón', 'Afloramiento de Corindón'] },
};

// Del fondo que hay bajo la lamina al mineral: lo que se forma en un bajio
// no es lo que se forma en la fosa. El fondo se mide RELATIVO al mas hondo
// posible del planeta (0 en la orilla, 1 en el abismo): en metros, un mundo
// grande y de mar alto tiene fosas de 240 m y uno arido no pasa de 30, y con
// cortes absolutos el primero no tendria bajios y el segundo, fosas. Los
// cortes dejan cada tercio de los sitios validos (discos enteros de agua)
// en Jita, Rens y los generados que se probaron.
const POR_PROFUNDIDAD = [
    { hasta: 0.60, biome: 'Océano (Bajío)', ore: 'Salmuera',
        nombres: ['Lente de Salmuera de Litio', 'Poza de Salmuera', 'Bajío Salino'] },
    { hasta: 0.82, biome: 'Océano (Plataforma)', ore: 'Cristal Abisal',
        nombres: ['Arrecife de Cristal Abisal', 'Lecho de Cristal Abisal', 'Pradera de Cristal Abisal'] },
    { hasta: Infinity, biome: 'Océano (Fosa)', ore: 'Clatrato de Gas',
        nombres: ['Bolsa de Clatrato', 'Fumarola de Clatrato', 'Campo de Clatrato de Gas'] },
];

/** `rel`: fondo relativo (Mar.fondoRelativo), de 0 a 1. */
function tipoPorProfundidad(rel) {
    for (const t of POR_PROFUNDIDAD) if (rel < t.hasta) return t;
    return POR_PROFUNDIDAD[POR_PROFUNDIDAD.length - 1];
}

const ARCHIVO = () => path.join(DATA, 'yacimientos.json');

// planetId -> { yacimientos: [...], pendientes: [{ cuando }], seq }
let estado = {};
let sucio = false;


/** Distancia por la superficie entre dos direcciones unitarias. */
function arco(a, b, r) {
    const dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    return Math.acos(Math.max(-1, Math.min(1, dot))) * r;
}

function direccionAlAzar(azar) {
    // Uniforme sobre la esfera.
    const z = azar() * 2 - 1;
    const t = azar() * Math.PI * 2;
    const s = Math.sqrt(1 - z * z);
    return [s * Math.cos(t), z, s * Math.sin(t)];
}

/** El bioma de roca en una direccion, o null si es mar, lava o ciudad. */
function biomaEn(planeta, d) {
    const r = planeta.radius || 7000.0;
    const seed = planeta.terrainSeed || 0.0;
    const mar = planeta.seaLevel || 0.0;
    if (Cities.townAtDirection(planeta.cities, d[0], d[1], d[2], r)) return null;
    const bruta = Terrain.planetElevation(d[0], d[1], d[2], seed, r);
    if (bruta <= mar + 0.005) return null;
    const suelo = Terrain.planetSurfaceRadius(d[0], d[1], d[2], r, seed, mar);
    const elev = (suelo - r - Terrain.MIN_HEIGHT) / Terrain.amplitud(r);
    if (Math.abs(d[1]) > 0.70) return 'glacial';
    if (elev > 0.62) return 'montanoso';
    if (elev < 0.18) return 'volcanico';
    return 'desertico';
}

/**
 * Lo que da un yacimiento de tierra en `d`: el mineral de su comarca si es de
 * roca (salar, geiseres, lava, cristales...: comarcas.js), si no el de su bioma.
 */
function tipoEnTierra(planeta, d) {
    const com = Comarcas.en(planeta, d);
    const inf = com && Comarcas.info(com);
    if (inf && inf.ore) return { biome: `${inf.nombre} (${inf.ore})`, ore: inf.ore, nombres: inf.nombres };
    return POR_BIOMA[biomaEn(planeta, d)];
}

/** Tierra firme en todo el disco: el centro y ocho puntos del borde. */
function discoEnTierra(planeta, d) {
    if (!biomaEn(planeta, d)) return false;
    const r = planeta.radius || 7000.0;
    const semilla = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    // Dos ejes tangentes.
    const u = norm(cruz(semilla, d));
    const v = cruz(d, u);
    const ang = (RADIO * 0.9) / r;
    for (let i = 0; i < 8; i++) {
        const a = i / 8 * Math.PI * 2;
        const p = norm([
            d[0] + (u[0] * Math.cos(a) + v[0] * Math.sin(a)) * ang,
            d[1] + (u[1] * Math.cos(a) + v[1] * Math.sin(a)) * ang,
            d[2] + (u[2] * Math.cos(a) + v[2] * Math.sin(a)) * ang,
        ]);
        const bruta = Terrain.planetElevation(p[0], p[1], p[2], planeta.terrainSeed || 0.0, planeta.radius);
        if (bruta <= (planeta.seaLevel || 0.0) + 0.005) return false;
        if (Cities.townAtDirection(planeta.cities, p[0], p[1], p[2], r)) return false;
    }
    return true;
}

function cruz(a, b) {
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
}

function norm(v) {
    const l = Math.hypot(v[0], v[1], v[2]) || 1;
    return [v[0] / l, v[1] / l, v[2] / l];
}

/**
 * ¿Puede nacer un yacimiento con centro en `d`? `pilotos` son direcciones
 * unitarias de las naves y pilotos que hay sobre este planeta.
 */
function sitioValido(planeta, d, otros, pilotos, medio = 'tierra') {
    const r = planeta.radius || 7000.0;
    for (const c of (planeta.cities || [])) {
        const cr = c.cityRadius || c.platformRadius || 360.0;
        if (arco(d, [c.nx, c.ny, c.nz], r) < cr + RADIO + MARGEN_CIUDAD) return false;
    }
    for (const p of (planeta.puestos || []).concat(planeta.terminales || [])) {
        const pr = (p.plataformaRadio || 60) + (p.talud || 0);
        if (arco(d, [p.nx, p.ny, p.nz], r) < pr + RADIO + MARGEN_PUESTO) return false;
    }
    for (const h of (planeta.houses || [])) {
        if (h.nx === undefined) continue;
        if (arco(d, [h.nx, h.ny, h.nz], r) < (h.platformRadius || 40) + RADIO + MARGEN_CASA) return false;
    }
    for (const poi of (planeta.pois || [])) {
        if (arco(d, [poi.nx, poi.ny, poi.nz], r) < (poi.radius || 250) + RADIO + MARGEN_RUINA) return false;
    }
    for (const y of otros) {
        if (arco(d, [y.nx, y.ny, y.nz], r) < Ajustes.valor('yac_separacion')) return false;
    }
    for (const p of pilotos) {
        if (arco(d, p, r) < Ajustes.valor('yac_lejos_pilotos')) return false;
    }
    if (medio === 'mar') return Mar.discoEnMar(planeta, d, RADIO * 0.9, 2.0);
    return discoEnTierra(planeta, d);
}

/**
 * Un yacimiento nuevo en un sitio al azar, o null si no se encuentra sitio.
 * `medio` 'mar' lo busca en el agua: el mineral sale de la profundidad, no
 * del bioma de roca.
 */
function nace(planeta, otros, pilotos, azar = Math.random, seq = 0, medio = 'tierra') {
    if (medio === 'mar' && !Mar.tieneMar(planeta)) return null;
    for (let i = 0; i < INTENTOS; i++) {
        const d = direccionAlAzar(azar);
        if (!sitioValido(planeta, d, otros, pilotos, medio)) continue;
        const prof = medio === 'mar' ? Mar.profundidad(planeta, d) : 0;
        const tipo = medio === 'mar' ? tipoPorProfundidad(Mar.fondoRelativo(planeta, d))
            : tipoEnTierra(planeta, d);
        const cantidad = Math.round(Ajustes.valor('yac_cantidad_min') + azar() * (Ajustes.valor('yac_cantidad_max') - Ajustes.valor('yac_cantidad_min')));
        const y = {
            id: planeta.id + (medio === 'mar' ? '_yacm_' : '_yac_') + seq,
            name: tipo.nombres[Math.floor(azar() * tipo.nombres.length)],
            biome: tipo.biome,
            oreType: tipo.ore,
            richness: Math.round((Ajustes.valor('yac_riqueza_min') + azar() * (Ajustes.valor('yac_riqueza_max') - Ajustes.valor('yac_riqueza_min'))) * 10) / 10,
            nx: Number(d[0].toFixed(6)),
            ny: Number(d[1].toFixed(6)),
            nz: Number(d[2].toFixed(6)),
            radius: RADIO,
            cantidad,
            restante: cantidad,
        };
        if (medio === 'mar') {
            y.marino = true;
            y.profundidad = Math.round(prof);
        } else {
            Prospeccion.prepara(planeta, y, (p) => !!biomaEn(planeta, p));
        }
        return y;
    }
    return null;
}

/** 'mar' o 'tierra': de que cuota es un yacimiento o una reposicion pendiente. */
function medioDe(x) {
    return x && (x.marino || x.medio === 'mar') ? 'mar' : 'tierra';
}

function cuota(planeta, medio) {
    if (medio === 'mar') return Mar.tieneMar(planeta) ? Ajustes.valor('yac_por_planeta_mar') : 0;
    return Ajustes.valor('yac_por_planeta');
}

function valido(y) {
    return y && typeof y.id === 'string' && [y.nx, y.ny, y.nz, y.richness, y.restante, y.cantidad]
        .every((v) => typeof v === 'number' && isFinite(v)) && y.restante > 0;
}

/** Carga lo guardado. Se llama una vez al arrancar, antes de `prepara`. */
function carga() {
    estado = {};
    try {
        const bruto = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
        for (const [pid, e] of Object.entries(bruto.planetas || {})) {
            estado[pid] = {
                yacimientos: (e.yacimientos || []).filter(valido),
                pendientes: (e.pendientes || []).filter((p) => p && isFinite(p.cuando)),
                seq: Number(e.seq) || 0,
            };
        }
    } catch (e) { /* sin archivo: se generan */ }
}

/**
 * Los yacimientos vivos de un planeta, completando hasta POR_PLANETA si
 * faltan (primer arranque, o archivo de otra version) -sin contar los que
 * esperan su reposicion-. Devuelve el array que el planeta debe usar como
 * `deposits`: se modifica en el sitio, asi que el planeta siempre lo ve al dia.
 */
function prepara(planeta, azar = Math.random) {
    const e = estado[planeta.id] || (estado[planeta.id] = { yacimientos: [], pendientes: [], seq: 0 });
    // Los guardados de antes de los afloramientos los reciben ahora.
    for (const y of e.yacimientos) {
        if (!y.marino && !Array.isArray(y.afl)) {
            Prospeccion.prepara(planeta, y, (p) => !!biomaEn(planeta, p));
            sucio = true;
        }
    }
    for (const medio of ['tierra', 'mar']) {
        const cuenta = () => e.yacimientos.filter((y) => medioDe(y) === medio).length
            + e.pendientes.filter((p) => medioDe(p) === medio).length;
        while (cuenta() < cuota(planeta, medio)) {
            const y = nace(planeta, e.yacimientos, [], azar, e.seq, medio);
            if (!y) break;
            e.seq++;
            e.yacimientos.push(y);
            sucio = true;
        }
    }
    return e.yacimientos;
}

/**
 * Se ha sacado `n` de `y`. Devuelve true si con esto se ha agotado (y ya no
 * esta en la lista del planeta, y hay un reemplazo en espera).
 */
function gasta(planeta, y, n, ahora) {
    y.restante = Math.max(0, y.restante - n);
    sucio = true;
    if (y.restante > 0) return false;
    const e = estado[planeta.id];
    if (!e) return true;
    const i = e.yacimientos.indexOf(y);
    if (i >= 0) e.yacimientos.splice(i, 1);
    e.pendientes.push({ cuando: ahora + (Ajustes.valor('yac_reposicion_min') * 60000), medio: medioDe(y) });
    return true;
}

/**
 * Hace nacer los reemplazos que ya tocan. `pilotosDe(planeta)` da las
 * direcciones de quienes estan sobre el. Devuelve los planetas que cambiaron.
 */
function repone(planetas, pilotosDe, ahora, azar = Math.random) {
    const cambiados = [];
    for (const planeta of planetas) {
        const e = estado[planeta.id];
        if (!e || !e.pendientes.length) continue;
        let cambio = false;
        for (const p of e.pendientes.slice()) {
            if (p.cuando > ahora) continue;
            const y = nace(planeta, e.yacimientos, pilotosDe(planeta), azar, e.seq, medioDe(p));
            // Sin sitio lejos de todos (pilotos por todas partes): se vuelve
            // a intentar en el siguiente repaso.
            if (!y) continue;
            e.seq++;
            e.yacimientos.push(y);
            e.pendientes.splice(e.pendientes.indexOf(p), 1);
            cambio = true;
        }
        if (cambio) { sucio = true; cambiados.push(planeta); }
    }
    return cambiados;
}

/** Hay algo que guardar (un cristal recogido o rebrotado). */
function marcaSucio() {
    sucio = true;
}

/** Escribe a disco si algo cambio desde la ultima vez. */
function guarda(forzar = false) {
    if (!sucio && !forzar) return;
    sucio = false;
    try {
        fs.mkdirSync(DATA, { recursive: true });
        const tmp = ARCHIVO() + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify({ version: 1, planetas: estado }));
        fs.renameSync(tmp, ARCHIVO());
    } catch (e) {
        console.log('[YACIMIENTOS] no se pudo guardar: ' + e.message);
    }
}

/** Lo que se le cuenta al cliente de un yacimiento. */
function paraCliente(y) {
    return {
        id: y.id, name: y.name, biome: y.biome, oreType: y.oreType, richness: y.richness,
        nx: y.nx, ny: y.ny, nz: y.nz, radius: y.radius,
        restante: y.restante, cantidad: y.cantidad,
        marino: !!y.marino, profundidad: y.profundidad || 0,
        afloramientos: Prospeccion.paraCliente(y, Date.now()),
    };
}

module.exports = {
    POR_PLANETA, POR_PLANETA_MAR, POR_PROFUNDIDAD, RADIO, CANTIDAD_MIN, CANTIDAD_MAX, REPOSICION_MS, LEJOS_DE_PILOTOS, ENTRE_YACIMIENTOS,
    biomaEn, tipoEnTierra, sitioValido, nace, medioDe, tipoPorProfundidad, carga, prepara, gasta, repone, guarda, paraCliente, arco,
    marcaSucio,
    _estado: () => estado,
};
