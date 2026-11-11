'use strict';

// ============================================================
//  CIRCUITOS DE CARRERAS: DONDE ESTAN
//
//  carreras.js dice COMO es un circuito (de su semilla); este modulo dice
//  DONDE esta cada uno y guarda lo que pasa en el (los records):
//
//   - En todo planeta rocoso con tierra: uno; en los aridos y de cañones
//     (los de las carreras de verdad), dos.
//   - La FORMA de la pista sale de la semilla; el SITIO se busca para esa
//     forma: se prueban muchos centros (lejos de ciudades, puestos, casas,
//     bases y otros circuitos) y varios giros de cada uno, y se queda el
//     que deja la pista mas corrible (carreras.mide: sin agua, sin paredes,
//     sin ir ladeada). El terreno no se toca: el speeder sigue el relieve.
//   - Viven en disco (data/circuitos.json): la semilla, el sitio y los
//     records. El plano se regenera de ahi y se guarda en memoria.
// ============================================================

const Comarcas = require('./comarcas.js');
const fs = require('fs');
const path = require('path');
const Carreras = require('./carreras.js');
const Terrain = require('./planet_terrain');
const Puestos = require('./puestos.js');

const { DATA } = require('./rutas.js');
const ARCHIVO = () => path.join(DATA, 'circuitos.json');

const LEJOS_CIUDAD = 1500;
const LEJOS_PUESTO = 700;
const LEJOS_CASA = 300;
const LEJOS_BASE = 2500;
const LEJOS_CIRCUITO = 1500;
const MAX_LATITUD = 0.75;
const CANDIDATAS = 400;
const FINALISTAS = 18;
const GIROS = 6;
// Elevacion (fraccion) por encima del mar para que no cuente como agua.
const MARGEN_AGUA = 0.01;

// planetId -> { circuitos: [...], seq }
let estado = {};
let sucio = false;
const planos = new Map();   // id -> plano de Carreras.genera (en memoria)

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

function esArido(p) {
    const fam = p.perfil && p.perfil.familia;
    return fam === 'arido' || fam === 'canon' || p.planetType === 'canyon';
}

/** Cuantos circuitos tiene un planeta. */
function cuota(p) {
    if (!p || p.gaseoso) return 0;
    if (process.env.NAVES_CIRCUITOS_POR_PLANETA) return Number(process.env.NAVES_CIRCUITOS_POR_PLANETA);
    return esArido(p) ? 2 : 1;
}

// Comarcas que cambian el decorado del circuito: las de nieve, las aridas y
// las volcanicas (comarcas.js). Las de vegetacion se quedan con el del planeta.
const KIT_COMARCA = {
    aurora: 'hielo', hielo_azul: 'hielo', geiseres: 'hielo', bosque_nevado: 'hielo', tundra: 'hielo',
    salar: 'desierto', dunas_rojas: 'desierto', pedregal: 'desierto', bandas: 'desierto', sabana: 'desierto',
    ceniza: 'volcanico', azufre: 'volcanico', lava: 'volcanico', basalto: 'volcanico',
};

/**
 * El kit de decorado: el de la comarca del sitio `d` si la tiene, si no el
 * del planeta (el cliente lo afina con la nieve y el desierto del sitio).
 */
function kitDe(p, d) {
    const com = d ? Comarcas.en(p, d) : null;
    if (com && KIT_COMARCA[com]) return KIT_COMARCA[com];
    const fam = (p.perfil && p.perfil.familia) || '';
    const tipo = p.planetType || '';
    if (fam === 'arido' || fam === 'canon' || tipo === 'canyon' || tipo === 'desert') return 'desierto';
    if (fam === 'helado' || tipo === 'ice') return 'hielo';
    if (fam === 'volcanico' || tipo === 'volcanic') return 'volcanico';
    return 'templado';
}

function direccionAlAzar(azar) {
    const z = azar() * 2 - 1;
    const t = azar() * Math.PI * 2;
    const s = Math.sqrt(1 - z * z);
    return [s * Math.cos(t), z, s * Math.sin(t)];
}

/** Un marco (como el de un puesto) en la direccion `d`, girado `giro`, con su cota. */
function marcoEn(d, giro, R, seed, mar) {
    const { ex, ez } = Puestos.marco(d, giro);
    return { nx: d[0], ny: d[1], nz: d[2], ex, ez,
        deckRadius: Terrain.planetSurfaceRadius(d[0], d[1], d[2], R, seed, mar), R, seed, mar };
}

/** La cota del terreno bajo (x, z) del marco `m`, en ese marco (como Bases sueloDe). */
function sueloDe(m) {
    return (x, z) => {
        const q = Puestos.aPlaneta(m, x, 0, z);
        const l = Math.hypot(q.x, q.y, q.z);
        const r = Terrain.planetSurfaceRadius(q.x / l, q.y / l, q.z / l, m.R, m.seed, m.mar);
        const s = r / l;
        return Puestos.aLocal(m, q.x * s, q.y * s, q.z * s).y;
    };
}

/** ¿Hay agua bajo (x, z) del marco `m`? */
function aguaDe(m) {
    return (x, z) => {
        const q = Puestos.aPlaneta(m, x, 0, z);
        const l = Math.hypot(q.x, q.y, q.z);
        return Terrain.planetElevation(q.x / l, q.y / l, q.z / l, m.seed, m.R) <= m.mar + MARGEN_AGUA;
    };
}

/**
 * Un circuito nuevo en `planeta`, o null si no hay sitio. `otros`: los que
 * ya tiene. Prueba varias semillas: una forma que no cabe en ningun sitio
 * se cambia por otra.
 */
function nace(planeta, otros, azar = Math.random, seq = 0) {
    const R = planeta.radius || 7000.0;
    const seed = planeta.terrainSeed || 0.0;
    const mar = planeta.seaLevel || 0.0;
    for (let semillas = 0; semillas < 4; semillas++) {
        const semilla = Math.floor(azar() * 2147483647);
        const cat = Carreras.categoriaDe(semilla);
        const f = Carreras.forma(semilla, cat);
        if (!f) continue;
        const C = Carreras.CATEGORIAS[cat];
        let rLazo = 0;
        for (const p of f.pts) rLazo = Math.max(rLazo, Math.hypot(p[0], p[1]));
        const evitar = [];
        for (const c of planeta.cities || []) evitar.push({ d: [c.nx, c.ny, c.nz], m: (c.cityRadius || c.platformRadius || 900) + LEJOS_CIUDAD + rLazo });
        for (const p of (planeta.puestos || []).concat(planeta.terminales || [])) evitar.push({ d: [p.nx, p.ny, p.nz], m: (p.plataformaRadio || 80) + LEJOS_PUESTO + rLazo });
        for (const h of planeta.houses || []) evitar.push({ d: [h.nx, h.ny, h.nz], m: LEJOS_CASA + rLazo });
        for (const b of planeta.bases || []) evitar.push({ d: [b.nx, b.ny, b.nz], m: (b.plataformaRadio || 150) + LEJOS_BASE + rLazo });
        for (const o of otros || []) evitar.push({ d: [o.nx, o.ny, o.nz], m: (o.radio || 1000) + LEJOS_CIRCUITO + rLazo });
        // Ni encima de una maravilla (maravillas.js).
        for (const o of planeta.maravillas || []) evitar.push({ d: [o.nx, o.ny, o.nz], m: (o.radio || 300) + 800 + rLazo });
        // A grandes rasgos: 16 puntos del lazo, todos en tierra; se ordenan por desnivel.
        const muestras = [];
        for (let k = 0; k < 16; k++) muestras.push(f.pts[Math.floor((k * f.pts.length) / 16)]);
        const gruesas = [];
        for (let i = 0; i < CANDIDATAS; i++) {
            const d = direccionAlAzar(azar);
            if (Math.abs(d[1]) > MAX_LATITUD) continue;
            if (Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + MARGEN_AGUA) continue;
            if (evitar.some((e) => arco(d, e.d, R) < e.m)) continue;
            const m = marcoEn(d, 0, R, seed, mar);
            const suelo = sueloDe(m), agua = aguaDe(m);
            let lo = Infinity, hi = -Infinity, moja = false;
            for (const [x, z] of muestras) {
                if (agua(x, z)) { moja = true; break; }
                const y = suelo(x, z);
                lo = Math.min(lo, y); hi = Math.max(hi, y);
            }
            if (moja) continue;
            gruesas.push({ d, relieve: hi - lo });
        }
        gruesas.sort((a, b) => a.relieve - b.relieve);
        let mejor = null;
        for (const c of gruesas.slice(0, FINALISTAS)) {
            const g0 = azar() * Math.PI * 2;
            for (let g = 0; g < GIROS; g++) {
                const giro = g0 + (g * Math.PI * 2) / GIROS;
                const m = marcoEn(c.d, giro, R, seed, mar);
                const med = Carreras.mide(f.pts, C.ancho, sueloDe(m), aguaDe(m));
                if (!med) continue;
                if (!mejor || med.nota < mejor.nota) mejor = { d: c.d, giro, nota: med.nota, m };
            }
        }
        if (!mejor) continue;
        const d = mejor.d;
        const plano = Carreras.genera(semilla, { categoria: cat, pts: f.pts, rectaSalida: f.rectaSalida, suelo: sueloDe(mejor.m),
            kit: kitDe(planeta, d) });
        const circuito = {
            id: `${planeta.id}_circuito_${seq}`,
            planetId: planeta.id,
            semilla,
            categoria: cat,
            nombre: plano.nombre,
            nx: d[0], ny: d[1], nz: d[2],
            ex: mejor.m.ex, ez: mejor.m.ez,
            giro: Number(mejor.giro.toFixed(6)),
            deckRadius: Number(mejor.m.deckRadius.toFixed(3)),
            radio: Math.ceil(rLazo + 60),
            kit: kitDe(planeta, d),
            R, seed, mar,
            nota: Number(mejor.nota.toFixed(4)),
            nacio: Date.now(),
            records: {},
            carreras: 0,
        };
        planos.set(circuito.id, plano);
        return circuito;
    }
    return null;
}

/** El plano completo de un circuito (de su semilla y su sitio; en memoria). */
function plano(c) {
    let p = planos.get(c.id);
    if (!p) {
        const f = Carreras.forma(c.semilla, c.categoria);
        p = Carreras.genera(c.semilla, { categoria: c.categoria, pts: f && f.pts, rectaSalida: f && f.rectaSalida,
            suelo: sueloDe(c), kit: c.kit });
        planos.set(c.id, p);
    }
    return p;
}

function valida(c) {
    return c && typeof c.id === 'string' && [c.nx, c.ny, c.nz, c.semilla, c.deckRadius, c.categoria]
        .every((v) => typeof v === 'number' && isFinite(v)) && Array.isArray(c.ex) && Array.isArray(c.ez);
}

function carga() {
    estado = {};
    try {
        const bruto = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
        for (const [pid, e] of Object.entries(bruto.planetas || {})) {
            estado[pid] = {
                circuitos: (e.circuitos || []).filter(valida).map((c) => Object.assign({ records: {}, carreras: 0 }, c)),
                seq: Number(e.seq) || 0,
            };
        }
    } catch (e) { /* sin archivo: nacen */ }
}

/**
 * Los circuitos de un planeta, completando la cuota si faltan. Despues de
 * ciudades, puestos, casas y bases: nacen lejos de todo eso.
 */
function prepara(planeta, azar = null) {
    const e = estado[planeta.id] || (estado[planeta.id] = { circuitos: [], seq: 0 });
    // Determinista por planeta: el mismo mundo da los mismos circuitos la
    // primera vez (luego viven en disco).
    if (!azar) azar = Carreras.rng(hash(String(planeta.id) + ':circuitos:' + e.seq));
    for (const c of e.circuitos) {
        if (!c.R) {
            Object.assign(c, { R: planeta.radius || 7000.0, seed: planeta.terrainSeed || 0.0, mar: planeta.seaLevel || 0.0 });
            planos.delete(c.id);
        }
    }
    let fallos = 0;
    while (e.circuitos.length < cuota(planeta) && fallos < 2) {
        const t0 = Date.now();
        const c = nace(planeta, e.circuitos, azar, e.seq);
        if (!c) { fallos++; continue; }
        e.seq++;
        e.circuitos.push(c);
        sucio = true;
        console.log(`[CARRERAS] ${planeta.name || planeta.id}: nace «${c.nombre}» (categoría ${c.categoria}) en ${Date.now() - t0} ms`);
    }
    return e.circuitos;
}

/**
 * Los circuitos de un planeta nuevo calculados en otro hilo
 * (generador_sistemas.js): {circuitos, seq, planos}. Solo si este hilo aun no
 * tiene ninguno para el (si no, prepara hace lo de siempre).
 */
function adopta(pid, r) {
    if (!r || !Array.isArray(r.circuitos) || (estado[pid] && estado[pid].circuitos.length)) return false;
    estado[pid] = { circuitos: r.circuitos, seq: r.seq || r.circuitos.length };
    r.circuitos.forEach((c, i) => { if (r.planos && r.planos[i]) planos.set(c.id, r.planos[i]); });
    if (r.circuitos.length) sucio = true;
    return true;
}

function deLPlaneta(pid) {
    return (estado[pid] && estado[pid].circuitos) || [];
}

function busca(id) {
    for (const e of Object.values(estado)) for (const c of e.circuitos) if (c.id === id) return c;
    return null;
}

/** Un record nuevo (vuelta o carrera). Devuelve true si lo es. */
function anotaRecord(c, tipo, t, nombre) {
    const r = c.records[tipo];
    if (r && r.t <= t) return false;
    c.records[tipo] = { t: Number(t.toFixed(3)), nombre, cuando: Date.now() };
    sucio = true;
    return true;
}

function cuentaCarrera(c) {
    c.carreras = (c.carreras || 0) + 1;
    sucio = true;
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
        console.log('[CARRERAS] no se pudo guardar: ' + e.message);
    }
}

/** Lo que se le cuenta al cliente: el sitio y el plano (el cliente no genera). */
function paraCliente(c) {
    return {
        id: c.id, planetId: c.planetId, nombre: c.nombre, categoria: c.categoria,
        nx: c.nx, ny: c.ny, nz: c.nz, ex: c.ex, ez: c.ez, deckRadius: c.deckRadius, radio: c.radio,
        kit: c.kit, records: c.records, carreras: c.carreras || 0,
        plano: Carreras.paraCliente(plano(c)),
    };
}

module.exports = {
    cuota, kitDe, nace, plano, sueloDe, aguaDe, marcoEn, carga, prepara, adopta, deLPlaneta, busca, anotaRecord, cuentaCarrera,
    guarda, paraCliente, esArido,
    _estado: () => estado,
};
