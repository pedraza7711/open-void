/**
 * LAS RUINAS, MONTADAS (19/10/2026)
 *
 * Cities.generatePOIs dice DONDE estan las tres ruinas de un planeta (tierra firme, fuera de los
 * polos, a un paseo en speeder de la ciudad). Esto dice QUE hay en cada una: de una semilla (la del
 * planeta y el numero de la ruina) elige piezas del kit de las ruinas (tools/blender_ruinas_kit.py,
 * prefijo ru_, 48 piezas), cuantas, donde y con que giro, segun el tipo:
 *
 *   outpost       Silo de Extraccion: silos (enteros, reventados, en pareja), naves de muros rotos,
 *                 torre de perforacion, tolva con su cinta, tuberias, deposito caido, valla.
 *   wreck         Restos del carguero: un SURCO de aterrizaje y, a lo largo de el, chapas, alas, la
 *                 aleta, contenedores reventados, costillas, tramos de casco, motores y la proa al final.
 *   station_ruin  Estacion meteorologica: radomo o mastil roto en medio, el mastil grande tumbado,
 *                 modulos escorados en corro, parabolica, garita, paneles y balizas que aun parpadean.
 *
 * Y en todas, escombros, vigas, bidones, cajas, rocas y a veces un campamento de chatarreros.
 *
 * Las ruinas NO allanan el terreno: cada pieza se posa en la cota mas baja de su huella (las grandes
 * llevan raiz enterrada). El plano va en el poi (`poi.plano`, con `ex`, `ez` y `r0`: el marco local
 * en el centro de la ruina, como el de los puestos) y el cliente lo monta con RuinasPlaneta.gd.
 *
 *   plano = { tipo, radio, piezas: [{ n, x, y, z, a, s }] }   (a: giro en rad, la cuenta de los pueblos)
 *
 * Puro y determinista: la misma ruina sale igual en cada arranque.
 */
'use strict';

const Terrain = require('./planet_terrain');
const KIT = require('./ruinas_kit.json');

const RADIO = 120;           // lo mas lejos del centro que se pone una pieza
const HUNDE = 0.15;          // cuanto se entierra cada pieza bajo la cota mas baja de su huella
const MAX_DESNIVEL = 6.0;    // una pieza grande no va donde su huella tenga mas desnivel
// Piezas de suelo: se pisan con las demas (no ocupan sitio).
const SUELO = new Set(['ru_losa_a', 'ru_losa_b', 'ru_surco', 'ru_placas']);

function rng(semilla) {
    let a = (Math.floor(Math.abs(semilla) * 7919) ^ 0x2545f491) >>> 0;
    return () => {
        a = (a + 0x6d2b79f5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

const norm = (v) => { const l = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0] / l, v[1] / l, v[2] / l]; };
const cruz = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const punto = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];

/** El marco local de una ruina: n arriba, ex y ez tangentes, con ex x n = ez (Basis(ex, n, ez) de Godot). */
function marco(poi) {
    const n = norm([poi.nx, poi.ny, poi.nz]);
    const aux = Math.abs(n[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    const ex = norm(cruz(aux, n));
    const ez = norm(cruz(ex, n));
    return { n, ex, ez };
}

/** (x, z) de la pieza girado `a` (la misma cuenta que transform_pieza del cliente). */
function gira(x, z, a) {
    const c = Math.cos(a), s = Math.sin(a);
    return [x * c - z * s, x * s + z * c];
}

/** Giro `a` que lleva el +Z local de una pieza a la direccion (dx, dz). */
const aLo = (dx, dz) => Math.atan2(-dx, dz);
/** Giro `a` que lleva el FRENTE (-Z) de una pieza a la direccion (dx, dz). */
const aFrente = (dx, dz) => Math.atan2(dx, -dz);

function huella(n) {
    return (KIT.huellas && KIT.huellas[n]) || [2, 2];
}

/**
 * plano(planeta, poi, indice) -> { tipo, radio, piezas } o null (planeta gaseoso).
 */
function plano(planeta, poi, indice = 0) {
    if (!planeta || planeta.gaseoso) return null;
    const R = planeta.radius || 7000;
    const semilla = planeta.terrainSeed || 0;
    const mar = planeta.seaLevel || 0;
    const { n, ex, ez } = marco(poi);
    const r0 = Terrain.planetSurfaceRadius(n[0], n[1], n[2], R, semilla, mar);
    const O = [n[0] * r0, n[1] * r0, n[2] * r0];
    // Cota local del suelo en (x, z) del marco de la ruina
    const suelo = (x, z) => {
        const d = norm([O[0] + ex[0] * x + ez[0] * z, O[1] + ex[1] * x + ez[1] * z, O[2] + ex[2] * x + ez[2] * z]);
        const r = Terrain.planetSurfaceRadius(d[0], d[1], d[2], R, semilla, mar);
        return punto([d[0] * r - O[0], d[1] * r - O[1], d[2] * r - O[2]], n);
    };
    const az = rng(semilla * 31.7 + (indice + 1) * 1013.9 + 7.0);
    const entre = (a, b) => a + (b - a) * az();
    const uno = (lista) => lista[Math.floor(az() * lista.length) % lista.length];
    const tal = (p) => az() < p;

    const piezas = [];
    const ocupa = [];    // [{x, z, r}]
    /**
     * Pone la pieza `nom` en (x, z) con giro a y escala s, si cabe: dentro del radio, sin pisar a
     * otra (salvo las de suelo) y con poco desnivel bajo su huella. Devuelve la pieza o null.
     */
    const pon = (nom, x, z, a, s = 1.0, holgura = 1.0) => {
        if (!KIT.huellas[nom]) return null;
        const [w, d] = huella(nom);
        const rr = Math.hypot(w, d) * 0.5 * s;
        if (Math.hypot(x, z) + rr * 0.5 > RADIO) return null;
        const suelta = SUELO.has(nom);
        // las huellas son rectangulos y el circulo que las envuelve sobra en las esquinas: con 0,72 los
        // trastos se arriman; entre dos grandes (silo y tolva, nave y torre) se exige mas
        const f = (o) => (o.r > 4 && rr > 4 ? 0.88 : 0.72);
        if (!suelta && ocupa.some((o) => Math.hypot(o.x - x, o.z - z) < (o.r + rr) * f(o) + holgura)) return null;
        let lo = Infinity, hi = -Infinity, suma = 0;
        for (const [u, v] of [[0, 0], [-w / 2, -d / 2], [w / 2, -d / 2], [w / 2, d / 2], [-w / 2, d / 2], [0, -d / 2], [0, d / 2], [-w / 2, 0], [w / 2, 0]]) {
            const [gx, gz] = gira(u * s * 0.9, v * s * 0.9, a);
            const h = suelo(x + gx, z + gz);
            lo = Math.min(lo, h);
            hi = Math.max(hi, h);
            suma += h;
        }
        if (!suelta && rr > 3 && hi - lo > MAX_DESNIVEL) return null;
        // las de suelo (losas, surco, chapas), a la cota media: a la mas baja quedarian enterradas
        const y = suelta ? suma / 9 - 0.08 : lo - HUNDE;
        const p = { n: nom, x: +x.toFixed(2), y: +y.toFixed(2), z: +z.toFixed(2), a: +a.toFixed(3) };
        if (Math.abs(s - 1) > 0.005) p.s = +s.toFixed(3);
        piezas.push(p);
        if (!suelta) ocupa.push({ x, z, r: rr });
        return p;
    };
    /** Lo intenta varias veces alrededor de (x, z) con dispersion `disp`. */
    const ponCerca = (nom, x, z, disp, a = null, s = null, intentos = 14) => {
        for (let i = 0; i < intentos; i++) {
            const ang = az() * Math.PI * 2;
            const dd = i === 0 ? 0 : disp * Math.sqrt(az());
            const p = pon(nom, x + Math.cos(ang) * dd, z + Math.sin(ang) * dd, a === null ? az() * Math.PI * 2 : a,
                s === null ? entre(0.9, 1.1) : s);
            if (p) return p;
        }
        return null;
    };
    const enAnillo = (nom, r0a, r1a, a = null, s = null) => {
        for (let i = 0; i < 16; i++) {
            const ang = az() * Math.PI * 2;
            const r = entre(r0a, r1a);
            const p = pon(nom, Math.cos(ang) * r, Math.sin(ang) * r, a === null ? az() * Math.PI * 2 : a, s === null ? entre(0.9, 1.1) : s);
            if (p) return p;
        }
        return null;
    };

    const tipo = poi.type || 'outpost';
    if (tipo === 'wreck') carguero();
    else if (tipo === 'station_ruin') estacion();
    else silo();

    // ---- lo comun: escombros, chatarra, rocas y a veces quien vive de ella
    const nEsc = 3 + Math.floor(az() * 5);
    for (let i = 0; i < nEsc; i++) enAnillo(uno(['ru_escombros_a', 'ru_escombros_b', 'ru_escombros_c']), 4, 70);
    for (let i = 0; i < 1 + Math.floor(az() * 3); i++) enAnillo(uno(['ru_bidones', 'ru_cajas', 'ru_vigas']), 6, 75);
    for (let i = 0; i < 2 + Math.floor(az() * 4); i++) enAnillo(uno(['ru_rocas_a', 'ru_rocas_b']), 40, 110, null, entre(0.8, 1.6));
    if (tal(0.35)) enAnillo('ru_campamento', 30, 75);
    if (tal(0.4)) enAnillo('ru_vehiculo', 15, 70);
    if (tal(0.55)) enAnillo('ru_cartel', 50, 85);

    let radio = 0;
    for (const p of piezas) radio = Math.max(radio, Math.hypot(p.x, p.z) + Math.hypot(...huella(p.n)) * 0.5 * (p.s || 1));
    return { tipo, radio: Math.round(radio), piezas };

    // ================================================================ trazados

    function silo() {
        // Un patio de hormigon roto en medio y la fila de silos a un lado.
        const eje = az() * Math.PI * 2;
        const dx = Math.cos(eje), dz = Math.sin(eje);
        const px = -dz, pz = dx;          // perpendicular
        pon('ru_losa_a', 0, 0, aLo(dx, dz), entre(1.0, 1.6));
        if (tal(0.6)) pon('ru_losa_b', dx * 16 + px * 10, dz * 16 + pz * 10, eje, entre(0.9, 1.3));
        const nSilos = 1 + Math.floor(az() * 3);
        const off = entre(-14, -9);
        for (let i = 0; i < nSilos; i++) {
            const t = (i - (nSilos - 1) / 2) * entre(12, 15);
            ponCerca(uno(['ru_silo_a', 'ru_silo_a', 'ru_silo_b', 'ru_silo_c']), dx * t + px * off, dz * t + pz * off, 3,
                null, entre(0.9, 1.15));
        }
        // la nave (o dos), al otro lado del patio, alineada con la fila
        const naves = tal(0.3) ? ['ru_nave_a', 'ru_nave_b'] : [uno(['ru_nave_a', 'ru_nave_b'])];
        naves.forEach((nv, i) => ponCerca(nv, px * entre(16, 24) + dx * (i ? 20 : -6), pz * entre(16, 24) + dz * (i ? 20 : -6), 6,
            aLo(dx, dz) + (tal(0.5) ? Math.PI : 0), 1.0));
        if (tal(0.7)) enAnillo('ru_torre_extraccion', 26, 45, null, entre(0.9, 1.1));
        if (tal(0.55)) {
            // la tolva y su cinta, que sube hasta ella
            const t = enAnillo('ru_tolva', 22, 50);
            if (t) {
                const ang = az() * Math.PI * 2;
                const cx = t.x + Math.cos(ang) * 13, cz = t.z + Math.sin(ang) * 13;
                pon('ru_cinta', cx, cz, aLo(t.x - cx, t.z - cz), 1.0, 0.0);
            }
        }
        if (tal(0.5)) enAnillo('ru_deposito_caido', 15, 45);
        if (tal(0.6)) ponCerca('ru_tuberias', dx * entre(-30, 30) + px * entre(4, 10), dz * entre(-30, 30) + pz * entre(4, 10), 10,
            aLo(dx, dz) + (tal(0.5) ? Math.PI : 0));
        for (let i = 0; i < 3 + Math.floor(az() * 4); i++) enAnillo(uno(['ru_muro_a', 'ru_muro_b', 'ru_muro_c']), 20, 60);
        valla(entre(52, 64), 3 + Math.floor(az() * 5), true);
    }

    function carguero() {
        // El surco va de donde toco suelo (t = -L/2) a donde se paro la proa (t = +L/2): lo pesado
        // queda al final y las chapas y lo ligero, salpicando por el camino y a los lados.
        const L = entre(80, 120);
        const eje = az() * Math.PI * 2;
        const dx = Math.cos(eje), dz = Math.sin(eje);
        const px = -dz, pz = dx;
        const curva = entre(-0.004, 0.004);      // la trayectoria no es una regla
        const en = (t, lat) => {
            const desv = curva * t * t;
            return [dx * t + px * (lat + desv), dz * t + pz * (lat + desv)];
        };
        const nSurco = 2 + Math.floor(az() * 3);
        for (let i = 0; i < nSurco; i++) {
            const t = -L / 2 + 10 + i * 19;
            const [x, z] = en(t, entre(-1, 1));
            const [x2, z2] = en(t + 1, 0);
            pon('ru_surco', x, z, aLo(x2 - x, z2 - z), entre(0.9, 1.2));
        }
        // la proa, al final, con el morro hacia delante
        const [fx, fz] = en(L / 2 - 8, entre(-3, 3));
        const [fx2, fz2] = en(L / 2 - 7, 0);
        pon('ru_proa', fx, fz, aFrente(fx2 - fx, fz2 - fz) + entre(-0.35, 0.35), entre(0.95, 1.1)) ||
            ponCerca('ru_proa', fx, fz, 10, null, 1.0);
        // tramos de casco detras de la proa, cada uno a su aire
        const cascos = ['ru_casco_a', 'ru_casco_b', 'ru_casco_c'].filter(() => tal(0.7));
        if (!cascos.length) cascos.push(uno(['ru_casco_a', 'ru_casco_c']));
        cascos.forEach((c, i) => {
            const [x, z] = en(L / 2 - 26 - i * entre(12, 18), entre(-9, 9));
            ponCerca(c, x, z, 6, eje + entre(-0.9, 0.9) + (tal(0.5) ? Math.PI : 0), entre(0.95, 1.1));
        });
        const motores = 1 + Math.floor(az() * 2);
        for (let i = 0; i < motores; i++) {
            const [x, z] = en(entre(-5, L / 2 - 20), (tal(0.5) ? 1 : -1) * entre(10, 24));
            ponCerca('ru_motor', x, z, 6);
        }
        if (tal(0.65)) { const [x, z] = en(entre(-L / 4, L / 4), entre(-5, 5)); ponCerca('ru_costillas', x, z, 6, eje + entre(-0.4, 0.4) + Math.PI / 2 * 0); }
        for (const lado of [1, -1]) {
            if (tal(0.75)) { const [x, z] = en(entre(-L / 2 + 15, L / 4), lado * entre(9, 22)); ponCerca('ru_ala', x, z, 6); }
        }
        if (tal(0.6)) { const [x, z] = en(entre(-L / 2 + 10, 0), (tal(0.5) ? 1 : -1) * entre(6, 18)); ponCerca('ru_aleta', x, z, 5); }
        const nCont = 2 + Math.floor(az() * 3);
        for (let i = 0; i < nCont; i++) {
            const [x, z] = en(entre(-L / 3, L / 3), (tal(0.5) ? 1 : -1) * entre(8, 28));
            ponCerca(uno(['ru_contenedor_a', 'ru_contenedor_b']), x, z, 6);
        }
        for (let i = 0; i < 3 + Math.floor(az() * 4); i++) {
            const [x, z] = en(entre(-L / 2, L / 2), entre(-16, 16));
            pon('ru_placas', x, z, az() * Math.PI * 2, entre(0.8, 1.3));
        }
    }

    function estacion() {
        const centro = tal(0.6) ? 'ru_radomo' : 'ru_mastil_roto';
        pon(centro, 0, 0, az() * Math.PI * 2, entre(0.95, 1.1)) || ponCerca(centro, 0, 0, 12);
        if (centro === 'ru_radomo' && tal(0.5)) enAnillo('ru_mastil_roto', 14, 26);
        // el mastil grande, tumbado hacia fuera desde su base
        if (tal(0.75)) {
            const ang = az() * Math.PI * 2;
            const r = entre(16, 30);
            const x = Math.cos(ang) * r, z = Math.sin(ang) * r;
            pon('ru_mastil_caido', x, z, aLo(-Math.cos(ang + entre(-0.6, 0.6)), -Math.sin(ang + entre(-0.6, 0.6))), 1.0, 0.0) ||
                enAnillo('ru_mastil_caido', 20, 40);
        }
        // los modulos en corro, mirando mas o menos al centro, sobre su losa
        const nMod = 1 + Math.floor(az() * 3);
        const a0 = az() * Math.PI * 2;
        for (let i = 0; i < nMod; i++) {
            const ang = a0 + i * entre(0.7, 1.3);
            const r = entre(15, 26);
            const x = Math.cos(ang) * r, z = Math.sin(ang) * r;
            if (tal(0.6)) pon('ru_losa_b', x, z, ang, entre(1.0, 1.3));
            pon(uno(['ru_modulo_a', 'ru_modulo_b']), x, z, aFrente(-x, -z) + Math.PI / 2 + entre(-0.4, 0.4)) ||
                enAnillo(uno(['ru_modulo_a', 'ru_modulo_b']), 14, 34);
        }
        if (tal(0.7)) enAnillo('ru_parabolica', 12, 32);
        if (tal(0.8)) enAnillo('ru_garita', 10, 28);
        if (tal(0.6)) enAnillo('ru_paneles', 18, 40);
        const balizas = (centro === 'ru_mastil_roto' ? 0 : 1) + Math.floor(az() * 2);
        for (let i = 0; i < balizas; i++) enAnillo('ru_baliza', 8, 36, null, 1.0);
        valla(entre(36, 46), 2 + Math.floor(az() * 4), false);
    }

    /** Tramos sueltos de valla sobre un cuadrado (o un circulo) de radio r, con huecos. */
    function valla(r, n, cuadrado) {
        const g0 = az() * Math.PI * 2;
        for (let i = 0; i < n; i++) {
            const ang = g0 + az() * Math.PI * 2;
            let x = Math.cos(ang) * r, z = Math.sin(ang) * r;
            let a = aLo(-Math.sin(ang), Math.cos(ang)) + Math.PI / 2;
            if (cuadrado) {
                // sobre el lado del cuadrado (girado g0) mas cercano
                const [u, v] = gira(x, z, -g0);
                const lado = Math.abs(u) > Math.abs(v);
                const [ux, uz] = lado ? [Math.sign(u) * r, v] : [u, Math.sign(v) * r];
                [x, z] = gira(ux, uz, g0);
                a = g0 + (lado ? Math.PI / 2 : 0);
            }
            pon('ru_valla', x, z, a, 1.0, 0.0);
        }
    }
}

/** Monta el plano de cada ruina de un planeta (con su marco). Se llama una vez al arrancar. */
function monta(planeta, pois) {
    (pois || []).forEach((poi, i) => {
        const pl = plano(planeta, poi, i);
        if (!pl) return;
        const { ex, ez, n } = marco(poi);
        const R = planeta.radius || 7000;
        poi.ex = ex.map((v) => +v.toFixed(6));
        poi.ez = ez.map((v) => +v.toFixed(6));
        poi.r0 = +Terrain.planetSurfaceRadius(n[0], n[1], n[2], R, planeta.terrainSeed || 0, planeta.seaLevel || 0).toFixed(3);
        poi.plano = pl;
    });
    return pois;
}

module.exports = { plano, monta, marco, RADIO };
