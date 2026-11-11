/**
 * EL MUNDO NUEVO PARA LOS BANCOS (desde el wipe del 15/10/2026)
 *
 * Antes los bancos daban por hecho el nucleo escrito a mano (Jita, Aura
 * Prime, Amamake, Rens, Brumal) con sus planetas de 7 km (planet_jita_1 en
 * 2500, -6800, 4000...). Ya no existe: todo sistema sale de galaxia.js y el
 * piloto nace en el de la celda (0, 0), Galaxia.SISTEMA_INICIO. Esto les da a
 * los bancos lo mismo que van a ver en el servidor, calculado con el mismo
 * codigo (galaxia.js + receta_planeta.js), sin copiar numeros a mano:
 *
 *     const M = require('./_mundo');
 *     M.INICIO                 // 'G0_0'
 *     M.PRINCIPAL              // el planeta principal del inicio, expandido (id, x, y, z, radius, terrainSeed, ...)
 *     M.LUNAS                  // sus lunas (puede no haber ninguna)
 *     M.planetas(sistema)      // todos los planetas de un sistema generado
 *     M.planeta(id)            // uno por id (planet_G0_0_1, planet_G0_0_l1...)
 *     M.sueloEn(p, [nx,ny,nz]) // radio del suelo en esa direccion (el relieve de verdad)
 *     M.pose(p, dir, altura)   // punto a `altura` m sobre el suelo, en coordenadas del sistema
 *     M.ciudad(p) / M.ciudades(p) // la ciudad (o ciudades) de un planeta, como en server.js
 *     M.otroSistema()          // un sistema al alcance de un salto desde el inicio
 *     M.buscaPlaneta(pred)     // el planeta mas cercano al inicio que cumpla pred (M.familia(p) === 'canon'...)
 *     M.buscaSistema(pred)     // el sistema mas cercano con una entidad que cumpla pred (piratas, cinturon...)
 *     M.visita(DATOS, ...ids)  // apunta sistemas en galaxia.json para que el servidor los cargue al arrancar
 *     M.buscaDir(p, pred)      // una direccion de dia cerca de la ciudad con pred(dir, suelo, fondo)
 *     M.parcela(p, k)          // la k-esima parcela valida para una casa (viviendas.validaParcela)
 *     await M.listo(puerto)    // espera a que el servidor acabe de cargar el mundo
 *
 * Empieza por "_": todas.js no lo lanza como banco.
 */
const path = require('path');
const net = require('net');
const RAIZ = path.join(__dirname, '..');
const Galaxia = require(path.join(RAIZ, 'galaxia'));
const Receta = require(path.join(RAIZ, 'receta_planeta'));
const Terrain = require(path.join(RAIZ, 'planet_terrain'));

const INICIO = Galaxia.SISTEMA_INICIO;

const cache = new Map();
/** Los planetas (y lunas) de un sistema generado, expandidos como en server.js. */
function planetas(sistema = INICIO) {
    if (cache.has(sistema)) return cache.get(sistema);
    const def = Galaxia.definicion(sistema);
    const out = def ? def.entities.filter((e) => e.type === 'planet')
        .map((e) => Object.assign(Receta.expande(Object.assign({}, e)), { systemId: sistema })) : [];
    cache.set(sistema, out);
    return out;
}
function planeta(id) {
    const m = /^planet_(G-?\d+_-?\d+)_/.exec(String(id));
    return m ? planetas(m[1]).find((p) => p.id === id) || null : null;
}
const PRINCIPAL = planetas().find((p) => !p.luna);
const LUNAS = planetas().filter((p) => p.luna);

const norma = (d) => { const l = Math.hypot(d[0], d[1], d[2]) || 1; return [d[0] / l, d[1] / l, d[2] / l]; };

/** Radio del suelo (o del mar, si esta mas alto) del planeta `p` en la direccion `dir`. */
function sueloEn(p, dir, conMar = true) {
    const [nx, ny, nz] = norma(dir);
    // planetSurfaceRadius ya devuelve la lamina del mar donde el suelo queda debajo.
    return Terrain.planetSurfaceRadius(nx, ny, nz, p.radius, p.terrainSeed, conMar ? p.seaLevel : -1e9);
}

/** Un punto a `altura` m sobre el suelo de `p` en la direccion `dir`, en coordenadas del sistema. */
function pose(p, dir = [0, 1, 0], altura = 0) {
    const u = norma(dir);
    const r = sueloEn(p, u) + altura;
    return { x: p.x + u[0] * r, y: p.y + u[1] * r, z: p.z + u[2] * r, nx: u[0], ny: u[1], nz: u[2], r };
}

const ciudadesCache = new Map();
/** Las ciudades de un planeta, como las calcula server.js (deterministas; la primera es la unica de un rocoso). */
function ciudades(p = PRINCIPAL) {
    if (!ciudadesCache.has(p.id)) {
        const Cities = require(path.join(RAIZ, 'planet_cities'));
        ciudadesCache.set(p.id, Receta.receta(p.receta).planetType === 'gas'
            ? Cities.generateGaseras({ id: p.id, radius: p.radius, terrainSeed: p.terrainSeed })
            : Cities.generateCities({ id: p.id, radius: p.radius, terrainSeed: p.terrainSeed,
                seaLevel: p.seaLevel, planetType: p.planetType, luna: p.luna }));
    }
    return ciudadesCache.get(p.id);
}
/** La ciudad del planeta (la primera). */
function ciudad(p = PRINCIPAL) { return ciudades(p)[0] || null; }

/** Un sistema distinto del inicio al que se llega de un salto. */
function otroSistema() {
    const ini = Galaxia.estrellaDe(INICIO);
    const cerca = Galaxia.estrellasCerca(ini.x, ini.y, Galaxia.RANGO_SALTO)
        .filter((e) => e.id !== INICIO)
        .sort((a, b) => Math.hypot(a.x - ini.x, a.y - ini.y) - Math.hypot(b.x - ini.x, b.y - ini.y));
    return cerca.length ? cerca[0].id : null;
}

/** Los sistemas generados por cercania al inicio (el inicio, el primero). */
function sistemas(radio = 12) {
    const ini = Galaxia.estrellaDe(INICIO);
    return Galaxia.estrellasCerca(ini.x, ini.y, radio)
        .sort((a, b) => Math.hypot(a.x - ini.x, a.y - ini.y) - Math.hypot(b.x - ini.x, b.y - ini.y))
        .map((e) => e.id);
}

/**
 * El planeta mas cercano al inicio que cumpla `pred(p)` (p expandido, con
 * p.perfil.familia: 'templado', 'arido', 'canon', 'helado', 'gaseoso'...).
 * Ojo: si no es del inicio, el banco tiene que apuntar su sistema con visita().
 */
function buscaPlaneta(pred, radio = 12) {
    for (const sis of sistemas(radio)) {
        const p = planetas(sis).find(pred);
        if (p) return p;
    }
    return null;
}
const familia = (p) => (p.perfil && p.perfil.familia) || Receta.receta(p.receta).familia;

/** Un sistema (por cercania) con una entidad que cumpla pred(e) (e de galaxia.definicion). */
function buscaSistema(pred, radio = 12) {
    for (const sis of sistemas(radio)) {
        const def = Galaxia.definicion(sis);
        const e = def && def.entities.find(pred);
        if (e) return { sistema: sis, entidad: e, def };
    }
    return null;
}

/**
 * Apunta sistemas como visitados en el galaxia.json de la carpeta de datos
 * del banco: el servidor los carga al arrancar (el de inicio no hace falta).
 */
function visita(datos, ...ids) {
    const fs = require('fs');
    const f = path.join(datos, 'galaxia.json');
    let d = { version: 2, visitados: [], generacion: {} };
    try { d = Object.assign(d, JSON.parse(fs.readFileSync(f, 'utf8'))); } catch (e) { /* nuevo */ }
    d.generacion = d.generacion || {};
    for (const id of ids) {
        if (!id || id === INICIO || d.visitados.includes(id)) continue;
        d.visitados.push(id);
        d.generacion[id] = Galaxia.GENERACION;
    }
    fs.writeFileSync(f, JSON.stringify(d));
}

// El sol del juego es fijo (el +Z de la StarLight de Main.tscn).
const HACIA_SOL = norma([-0.302, 0.822, -0.483]);
const luz = (d) => { const u = norma(d); return u[0] * HACIA_SOL[0] + u[1] * HACIA_SOL[1] + u[2] * HACIA_SOL[2]; };

/**
 * Una direccion de `p` (cerca de `cerca`, de dia) que cumpla pred(dir, suelo,
 * fondo): suelo = radio del terreno, fondo = metros de agua (0 en tierra).
 * Busca en anillos alrededor de `cerca` (por defecto, la ciudad). null si no hay.
 */
function buscaDir(p, pred, cerca = null, luzMin = 0.3) {
    const c = norma(cerca || (ciudad(p) ? [ciudad(p).nx, ciudad(p).ny, ciudad(p).nz] : HACIA_SOL));
    const e1 = norma(Math.abs(c[1]) < 0.9 ? [c[2], 0, -c[0]] : [1, 0, 0]);
    const e2 = norma([c[1] * e1[2] - c[2] * e1[1], c[2] * e1[0] - c[0] * e1[2], c[0] * e1[1] - c[1] * e1[0]]);
    for (let ang = 0.004; ang < 0.6; ang *= 1.25) {
        for (let k = 0; k < 24; k++) {
            const a = k / 24 * Math.PI * 2;
            const d = norma([c[0] + (e1[0] * Math.cos(a) + e2[0] * Math.sin(a)) * ang,
                c[1] + (e1[1] * Math.cos(a) + e2[1] * Math.sin(a)) * ang,
                c[2] + (e1[2] * Math.cos(a) + e2[2] * Math.sin(a)) * ang]);
            if (luz(d) < luzMin) continue;
            const suelo = Terrain.planetSurfaceRadius(d[0], d[1], d[2], p.radius, p.terrainSeed, -1e9);
            const agua = Terrain.planetSurfaceRadius(d[0], d[1], d[2], p.radius, p.terrainSeed, p.seaLevel || -1e9);
            if (pred(d, suelo, agua - suelo)) return d;
        }
    }
    return null;
}

const parcelas = new Map();
/**
 * Una parcela valida para una casa en `p` (viviendas.validaParcela: tierra
 * firme, llana, fuera de la ciudad y de los puestos), de dia y cerca de la
 * ciudad. La k-esima (k = 0, 1...) para tener varias separadas. Devuelve el
 * resultado de validaParcela (nx, ny, nz, deckRadius, baseRadius...).
 */
function parcela(p = PRINCIPAL, k = 0) {
    const clave = p.id + ':' + k;
    if (parcelas.has(clave)) return parcelas.get(clave);
    const Cities = require(path.join(RAIZ, 'planet_cities'));
    const Puestos = require(path.join(RAIZ, 'puestos'));
    const Viviendas = require(path.join(RAIZ, 'viviendas'));
    const ent = Object.assign({}, p, { cities: ciudades(p), deposits: [] });
    ent.puestos = Puestos.generaPuestos(ent, ent.cities, Cities.generateDeposits(ent), Cities.generatePOIs(ent));
    const previas = [];
    for (let i = 0; i < k; i++) previas.push(parcela(p, i));
    let res = null;
    buscaDir(p, (d) => {
        const v = Viviendas.validaParcela(ent, d[0], d[1], d[2], previas);
        if (v.ok) res = v;
        return v.ok;
    });
    parcelas.set(clave, res);
    return res;
}

/**
 * Espera a que el servidor del puerto conteste un apreton de manos de
 * WebSocket. Cargar el sistema de inicio (planeta de 70-100 km, circuitos,
 * yacimientos) bloquea el bucle varios segundos DESPUES de abrir el puerto:
 * hasta que no acaba, el handshake no se completa.
 */
async function listo(puerto, plazo = 90000) {
    const WebSocket = require(path.join(RAIZ, 'node_modules', 'ws'));
    const t0 = Date.now();
    while (Date.now() - t0 < plazo) {
        const ok = await new Promise((res) => {
            const ws = new WebSocket('ws://127.0.0.1:' + puerto);
            const fin = (v) => { try { ws.terminate(); } catch (e) { /* ya */ } res(v); };
            const t = setTimeout(() => fin(false), 2000);
            ws.on('open', () => { clearTimeout(t); fin(true); });
            ws.on('error', () => { clearTimeout(t); setTimeout(() => fin(false), 150); });
        });
        if (ok) return true;
    }
    throw new Error('el servidor del puerto ' + puerto + ' no termino de cargar en ' + plazo / 1000 + ' s');
}

/** true si algo escucha en el puerto (sin esperar a que cargue). */
function escucha(puerto, ms = 300) {
    return new Promise((res) => {
        const s = net.connect({ host: '127.0.0.1', port: puerto });
        const fin = (ok) => { s.destroy(); res(ok); };
        s.setTimeout(ms, () => fin(false));
        s.on('connect', () => fin(true));
        s.on('error', () => fin(false));
    });
}

module.exports = { INICIO, PRINCIPAL, LUNAS, HACIA_SOL, planetas, planeta, sueloEn, pose, ciudad, ciudades, otroSistema,
    sistemas, buscaPlaneta, buscaSistema, familia, visita, luz, buscaDir, parcela, listo, escucha, Galaxia, Receta, Terrain };
