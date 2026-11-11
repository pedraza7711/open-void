'use strict';

// ============================================================
//  BASES DEL DESIERTO: DONDE ESTAN Y CUANTO DURAN
//
//  bases.js dice COMO es una base (de su semilla); este modulo dice DONDE
//  esta cada una, en que estado y cuando se muda:
//
//   - Solo en planetas aridos y de cañones (perfil.familia 'arido' o
//     'canon', o planetType 'canyon' como Kaisu). Una por planeta y, en la
//     mitad, una segunda.
//   - Nacen al azar en tierra firme, lejos de ciudades, puestos, casas y de
//     otras bases, en la loma mas llana que se encuentre. NO llevan losa:
//     cada pieza se asienta en el terreno de verdad (Bases.genera con
//     `suelo`, que sale de planet_terrain.js, el mismo relieve que dibuja
//     el cliente) y lleva un zocalo donde el terreno baja. El marco local
//     es el plano tangente en el centro, a la cota del terreno de ahi.
//   - SE MUDAN: cuando se limpia una (todos sus guardias y su interior),
//     queda LIMPIA_MS para saquearla tranquilos, desaparece y, MUDANZA_MS
//     despues, nace otra -con otra semilla- en otro punto del planeta.
//   - Viven en disco (data/bases.json): un reinicio no las recoloca ni
//     resucita a los guardias muertos.
//
//  Lo que se guarda de cada una es poco: la semilla y el sitio. El plano
//  entero se regenera de la semilla cuando hace falta (y se guarda en
//  memoria, fuera del JSON).
// ============================================================

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const Bases = require('./bases.js');
const Terrain = require('./planet_terrain');
const Cities = require('./planet_cities');
const Puestos = require('./puestos.js');
const CaminosMundo = require('./caminos_mundo.js');

const { DATA } = require('./rutas.js');
const ARCHIVO = () => path.join(DATA, 'bases.json');

const LIMPIA_MS = Number(process.env.NAVES_BASE_LIMPIA_MS) || 20 * 60 * 1000;
const MUDANZA_MS = Number(process.env.NAVES_BASE_MUDANZA_MS) || 30 * 60 * 1000;
// Distancias minimas (m sobre la superficie)
const LEJOS_CIUDAD = 5000;
const LEJOS_PUESTO = 2500;
const LEJOS_BASE = 9000;
const LEJOS_CASA = 2000;
const LEJOS_CAMINO = 900;
const MAX_LATITUD = 0.7;
const CANDIDATAS = 500;
const FINALISTAS = 24;
// Alrededor de la huella, lo que se mide y se deja sin vegetacion.
const TALUD = 26.0;

// planetId -> { bases: [...], pendientes: [{ cuando }], seq }
let estado = {};
let sucio = false;
const planos = new Map();   // id de base -> plano de Bases.genera (en memoria)

function hash(txt) {
    let h = 2166136261;
    for (let i = 0; i < txt.length; i++) {
        h ^= txt.charCodeAt(i);
        h = Math.imul(h, 16777619);
    }
    return h >>> 0;
}

function arco(a, b, r) {
    const dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    return Math.acos(Math.max(-1, Math.min(1, dot))) * r;
}

/** ¿Tiene bases este planeta? */
function esArido(p) {
    if (!p || p.gaseoso) return false;
    const fam = p.perfil && p.perfil.familia;
    return fam === 'arido' || fam === 'canon' || p.planetType === 'canyon';
}

/** Cuantas tiene: una, y la mitad de los planetas (por su id), dos. */
function cuota(p) {
    if (!esArido(p)) return 0;
    if (process.env.NAVES_BASES_POR_PLANETA) return Number(process.env.NAVES_BASES_POR_PLANETA);
    return 1 + (hash(String(p.id) + ':bases') % 2);
}

function direccionAlAzar(azar) {
    const z = azar() * 2 - 1;
    const t = azar() * Math.PI * 2;
    const s = Math.sqrt(1 - z * z);
    return [s * Math.cos(t), z, s * Math.sin(t)];
}

/**
 * Una base nueva en `planeta`, lejos de todo, o null si no hay sitio.
 * `otras`: las bases que ya tiene. `pilotos`: direcciones de quienes estan
 * sobre el planeta (no nace encima de nadie).
 */
function nace(planeta, otras, azar = Math.random, seq = 0, pilotos = []) {
    const R = planeta.radius || 7000.0;
    const seed = planeta.terrainSeed || 0.0;
    const mar = planeta.seaLevel || 0.0;
    const semilla = Math.floor(azar() * 2147483647);
    const plano = Bases.genera(semilla);
    const radio = plano.radio;

    const evitar = [];
    for (const c of planeta.cities || []) evitar.push({ d: [c.nx, c.ny, c.nz], m: (c.cityRadius || c.platformRadius || 900) + LEJOS_CIUDAD });
    for (const p of (planeta.puestos || []).concat(planeta.terminales || [])) evitar.push({ d: [p.nx, p.ny, p.nz], m: (p.plataformaRadio || 80) + LEJOS_PUESTO });
    for (const h of planeta.houses || []) evitar.push({ d: [h.nx, h.ny, h.nz], m: LEJOS_CASA });
    for (const b of otras || []) evitar.push({ d: [b.nx, b.ny, b.nz], m: LEJOS_BASE });
    // Ni encima de un circuito de carreras (carreras_mundo.js).
    for (const c of planeta.circuitos || []) evitar.push({ d: [c.nx, c.ny, c.nz], m: (c.radio || 1500) + radio + 2500 });
    for (const d of pilotos || []) evitar.push({ d, m: 4000 });
    // Ni junto a una maravilla (maravillas.js).
    for (const o of planeta.maravillas || []) evitar.push({ d: [o.nx, o.ny, o.nz], m: (o.radio || 300) + radio + 1500 });

    const gruesas = [];
    for (let i = 0; i < CANDIDATAS; i++) {
        const d = direccionAlAzar(azar);
        if (Math.abs(d[1]) > MAX_LATITUD) continue;
        if (Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + Cities.LAND_MARGIN) continue;
        if (evitar.some((e) => arco(d, e.d, R) < e.m)) continue;
        // Ni encima de un camino (caminos_mundo.js): por el pasan caravanas.
        if (CaminosMundo.cerca(planeta, d, radio + LEJOS_CAMINO)) continue;
        const ext = Cities.surfaceExtremes(d, radio * 0.7, R, seed, mar, 7);
        if (ext.anyWater) continue;
        gruesas.push({ d, relieve: ext.hi - ext.lo });
    }
    gruesas.sort((a, b) => a.relieve - b.relieve);
    let mejor = null;
    for (const c of gruesas.slice(0, FINALISTAS)) {
        const ext = Cities.surfaceExtremes(c.d, radio + TALUD, R, seed, mar, Cities.gridSamples(radio + TALUD, 14.0));
        if (ext.anyWater) continue;
        const relieve = ext.hi - ext.lo;
        if (!mejor || relieve < mejor.relieve) mejor = { d: c.d, relieve, ext };
    }
    if (!mejor) return null;
    const d = mejor.d;
    const giro = azar() * Math.PI * 2;
    const { ex, ez } = Puestos.marco(d, giro);
    const id = `${planeta.id}_base_${seq}`;
    const base = {
        id,
        planetId: planeta.id,
        semilla,
        arquetipo: plano.arquetipo,
        nombre: plano.nombre,
        faccion: plano.faccion,
        nx: d[0], ny: d[1], nz: d[2],
        ex, ez,
        giro: Number(giro.toFixed(6)),
        plataformaRadio: radio,
        talud: TALUD,
        // La cota del terreno en el centro: el origen del marco local.
        deckRadius: Number(Terrain.planetSurfaceRadius(d[0], d[1], d[2], R, seed, mar).toFixed(3)),
        // Con que relieve se asienta (lo necesita `plano` para regenerarla).
        R, seed, mar,
        nacio: Date.now(),
        muertos: [],
        limpiadaEn: 0,
    };
    return base;
}

/** La cota del terreno bajo (x, z) del marco local de una base, en ese marco. */
function sueloDe(base) {
    return (x, z) => {
        const q = Puestos.aPlaneta(base, x, 0, z);
        const l = Math.hypot(q.x, q.y, q.z);
        const r = Terrain.planetSurfaceRadius(q.x / l, q.y / l, q.z / l, base.R, base.seed, base.mar);
        const s = r / l;
        return Puestos.aLocal(base, q.x * s, q.y * s, q.z * s).y;
    };
}

/** El plano completo de una base (de su semilla y su sitio; se guarda en memoria). */
function plano(base) {
    let p = planos.get(base.id);
    if (!p) {
        p = Bases.genera(base.semilla, base.R ? { suelo: sueloDe(base) } : {});
        planos.set(base.id, p);
    }
    return p;
}

function valida(b) {
    return b && typeof b.id === 'string' && [b.nx, b.ny, b.nz, b.semilla, b.deckRadius, b.plataformaRadio]
        .every((v) => typeof v === 'number' && isFinite(v)) && Array.isArray(b.ex) && Array.isArray(b.ez);
}

/** Carga lo guardado. Una vez, al arrancar, antes de `prepara`. */
function carga() {
    estado = {};
    try {
        const bruto = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
        for (const [pid, e] of Object.entries(bruto.planetas || {})) {
            estado[pid] = {
                bases: (e.bases || []).filter(valida).map((b) => Object.assign({ muertos: [], limpiadaEn: 0 }, b)),
                pendientes: (e.pendientes || []).filter((p) => p && isFinite(p.cuando)),
                seq: Number(e.seq) || 0,
            };
        }
    } catch (e) { /* sin archivo: nacen */ }
}

/**
 * Las bases de un planeta, completando la cuota si faltan. Devuelve el
 * array que el planeta usa como `bases`: se modifica en el sitio.
 */
function prepara(planeta, azar = Math.random) {
    const e = estado[planeta.id] || (estado[planeta.id] = { bases: [], pendientes: [], seq: 0 });
    // Las guardadas sin el relieve con que se asientan lo toman del planeta.
    for (const b of e.bases) {
        if (!b.R) {
            Object.assign(b, { R: planeta.radius || 7000.0, seed: planeta.terrainSeed || 0.0, mar: planeta.seaLevel || 0.0 });
            planos.delete(b.id);
        }
    }
    while (e.bases.length + e.pendientes.length < cuota(planeta)) {
        const b = nace(planeta, e.bases, azar, e.seq);
        if (!b) break;
        e.seq++;
        e.bases.push(b);
        sucio = true;
    }
    return e.bases;
}

/**
 * Las bases de un planeta nuevo hechas en otro hilo (generador_sistemas.js):
 * {bases, seq, planos}. Nacen al azar alli igual que aqui. Solo si este hilo
 * aun no tiene nada de ese planeta; true si las toma (o no hay ninguna).
 */
function adopta(pid, r) {
    if (!r || !Array.isArray(r.bases)) return false;
    const e = estado[pid];
    if (e && (e.bases.length || e.pendientes.length)) return false;
    if (!r.bases.length) return true;
    estado[pid] = { bases: r.bases, pendientes: [], seq: r.seq || r.bases.length };
    r.bases.forEach((b, i) => { if (r.planos && r.planos[i]) planos.set(b.id, r.planos[i]); });
    sucio = true;
    return true;
}

function deLPlaneta(pid) {
    return (estado[pid] && estado[pid].bases) || [];
}

function busca(id) {
    for (const e of Object.values(estado)) for (const b of e.bases) if (b.id === id) return b;
    return null;
}

/** Un guardia de fuera ha caido. Devuelve true si era nuevo. */
function marcaMuerto(base, guardiaId) {
    if (base.muertos.includes(guardiaId)) return false;
    base.muertos.push(guardiaId);
    sucio = true;
    return true;
}

/** Algo de una base cambio (sus bolsas): hay que guardar. */
function toca() {
    sucio = true;
}

/** ¿Quedan guardias de fuera en pie? */
function guardiasVivos(base) {
    const p = plano(base);
    return p.guardias.filter((g) => !base.muertos.includes(g.id));
}

/** La base queda limpia (lo decide quien sabe tambien del interior). */
function marcaLimpia(base, ahora = Date.now()) {
    if (base.limpiadaEn) return false;
    base.limpiadaEn = ahora;
    sucio = true;
    return true;
}

/**
 * Cada tanto: las limpias que ya cumplieron LIMPIA_MS se van y dejan un
 * pendiente; los pendientes que tocan nacen en otro sitio. `pilotosDe`
 * da las direcciones de quienes estan sobre un planeta. Devuelve
 * { idas: [base], nuevas: [base] }.
 */
function tick(planetas, ahora = Date.now(), pilotosDe = () => [], azar = Math.random) {
    const idas = [], nuevas = [];
    for (const planeta of planetas) {
        const e = estado[planeta.id];
        if (!e) continue;
        for (const b of e.bases.slice()) {
            if (b.limpiadaEn && ahora - b.limpiadaEn >= (Ajustes.valor('base_limpia_min') * 60000)) {
                e.bases.splice(e.bases.indexOf(b), 1);
                planos.delete(b.id);
                e.pendientes.push({ cuando: ahora + (Ajustes.valor('base_mudanza_min') * 60000) });
                idas.push(b);
                sucio = true;
            }
        }
        for (const p of e.pendientes.slice()) {
            if (p.cuando > ahora) continue;
            const b = nace(planeta, e.bases, azar, e.seq, pilotosDe(planeta));
            if (!b) continue;
            e.seq++;
            e.bases.push(b);
            e.pendientes.splice(e.pendientes.indexOf(p), 1);
            nuevas.push(b);
            sucio = true;
        }
    }
    return { idas, nuevas };
}

function guarda(forzar = false) {
    if (!sucio && !forzar) return;
    sucio = false;
    try {
        fs.mkdirSync(DATA, { recursive: true });
        const tmp = ARCHIVO() + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify({ version: 1, planetas: estado }));
        fs.renameSync(tmp, ARCHIVO());
    } catch (e) {
        console.log('[BASES] no se pudo guardar: ' + e.message);
    }
}

/**
 * Lo que se le cuenta al cliente: el sitio y el plano entero (el cliente no
 * genera: monta lo que le llega), con los guardias que siguen en pie.
 */
function paraCliente(b) {
    const p = plano(b);
    // Algunas son guaridas piratas (emboscadas.js): lanzan patrullas y atraen emboscadas.
    const guarida = require('./emboscadas.js').esGuarida(b);
    return {
        id: b.id, planetId: b.planetId, nombre: (guarida ? '☠ Guarida pirata · ' : '') + p.nombre,
        faccion: p.faccionNombre, guarida,
        nx: b.nx, ny: b.ny, nz: b.nz, ex: b.ex, ez: b.ez,
        plataformaRadio: b.plataformaRadio, talud: b.talud, deckRadius: b.deckRadius,
        limpia: !!b.limpiadaEn,
        plano: {
            semilla: p.semilla, arquetipo: p.arquetipo, acento: p.acento, radio: p.radio, muro: p.muro,
            heroe: p.heroe, puerta: p.puerta, piezas: p.piezas, vls: p.vls, humos: p.humos, luces: p.luces, giran: p.giran,
            guardias: p.guardias.filter((g) => !b.muertos.includes(g.id)),
        },
    };
}

function delSistema(planetas) {
    const out = [];
    for (const p of planetas) for (const b of deLPlaneta(p.id)) out.push(paraCliente(b));
    return out;
}

module.exports = {
    LIMPIA_MS, MUDANZA_MS, LEJOS_BASE,
    esArido, cuota, nace, plano, sueloDe, carga, prepara, adopta, deLPlaneta, busca, marcaMuerto, guardiasVivos, marcaLimpia, toca,
    tick, guarda, paraCliente, delSistema,
    _estado: () => estado,
};
