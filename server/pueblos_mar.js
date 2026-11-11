'use strict';

// ============================================================
//  ASENTAMIENTOS DEL MAR: EL GENERADOR
//
//  En el mar abierto de los planetas (puestos.js `sitiosMarinos`) hay uno o
//  dos puestos de carga mas que FLOTAN: un mercado-puerto que sale de una
//  semilla, al estilo de diecisiete laminas del usuario (17/10/2026). En
//  medio, la PLATAFORMA REDONDA de aterrizaje con el muelle de ranuras al
//  oeste, las bahias al este y la terminal; alrededor, un anillo de ISLAS
//  HEXAGONALES en panal unidas a ella por PASARELAS, cada una con su barrio:
//
//    locales     la cantina y la tienda (siempre hay una)
//    mercado     tenderetes con toldos de colores y carpas a los dos lados
//                de un pasillo, guirnaldas
//    casas       edificios blancos y naranjas alrededor de un cesped
//    puerto      pilas de contenedores, grua de portico, gruas de columna,
//                carretillas y un carguero atracado
//    almacen     la nave de recepcion con contenedores y carretillas
//    jardin      el islote de cesped con palmeras
//    energia     placas solares, deposito de agua, parabolica
//
//  y por fuera muelles con barcas, islotes sueltos y pasarelas entre islas
//  vecinas. Lancha y drones que se mueven (vida.barcos, vida.drones).
//
//  EL SUELO. Las islas y la plataforma son FIJAS (sobre pilotes y
//  flotadores): su cubierta esta en y = 0 del marco del puesto, y el agua
//  en calma, CUBIERTA metros mas abajo. Lo que se pisa lo dice
//  `plataformas` (un circulo y hexagonos: puestos.js las pasa al allanado,
//  con la forma hexagonal, en el servidor y en el cliente). Las pasarelas y
//  los muelles se pisan por su colision.
//
//  LOS HEXAGONOS no giran: tienen un vertice en +X (las islas del kit) y
//  sus seis caras miran a 30, 90, 150... grados. Las islas del anillo van
//  en esas direcciones, cada una con una cara de frente a la plataforma.
//  Sin cuartos de vuelta al final (el mar no tiene un lado especial).
//
//  Mismo contrato que los otros generadores (pueblos.js llama aqui con
//  `opciones.estilo === 'mar'`). Las piezas, de tools/blender_pueblo_mar_kit.py.
// ============================================================

const KIT = require('./pueblo_kits.js');
const Interiores = require('./interiores.js');
const N = require('./pueblos_nieve.js');

const { rot, rng, mirando, cuarto, eligePeso } = N;
const PI = Math.PI;
const C30 = Math.cos(PI / 6);
const CUBIERTA = 2.2;           // de la cubierta al agua en calma
const R_CENTRAL = 31.0;         // la plataforma redonda
const ALLANADO = { radio: R_CENTRAL - 0.4, talud: 0.4 };
const PISTA = { radio: 18 };
const RADIO_MAX = 150;
const HEX = { pm_hex_g: 20.0, pm_hex_m: 16.5, pm_hex_p: 10.5, pm_hex_jardin: 12.0 };
const LOCAL = /^pm_(cantina|tienda)$/;
const BARANDA = { pm_hex_g: 'pm_baranda_g', pm_hex_m: 'pm_baranda_m', pm_hex_p: 'pm_baranda_p', pm_hex_jardin: 'pm_baranda_j' };

// Los barrios del anillo por tipo de puesto (el primero, siempre: los locales).
const TIPOS = {
    colonia: { barrios: ['locales', 'mercado', 'mercado', 'casas', 'jardin', 'casas', 'energia'], fuera: 0.5 },
    puerto_industrial: { barrios: ['locales', 'puerto', 'puerto', 'almacen', 'casas', 'mercado', 'energia'], fuera: 0.45 },
    investigacion: { barrios: ['locales', 'casas', 'energia', 'casas', 'jardin', 'mercado', 'casas'], fuera: 0.4 },
    deposito: { barrios: ['locales', 'almacen', 'energia', 'puerto', 'casas', 'jardin', 'mercado'], fuera: 0.4 },
    avanzado: { barrios: ['locales', 'casas', 'energia', 'jardin', 'mercado', 'casas', 'puerto'], fuera: 0.35 },
};
const HEX_DE = { locales: 'pm_hex_g', mercado: 'pm_hex_g', puerto: 'pm_hex_g', almacen: 'pm_hex_g', casas: 'pm_hex_g', jardin: 'pm_hex_jardin', energia: 'pm_hex_m' };

const CASAS = { pm_casa_a: 3, pm_casa_a3: 2, pm_casa_b: 2.5, pm_casa_c: 1.6, pm_casa_d: 2, pm_taller: 1.2, pm_modulo_a: 1.2, pm_modulo_b: 1.2, pm_modulo_cristal: 1.0, pm_torre: 0.8 };
const PUESTOS = { pm_puesto_fruta_r: 2, pm_puesto_fruta_v: 2, pm_puesto_fruta_a: 1.5, pm_puesto_fruta_m: 1.5, pm_puesto_pescado_a: 2, pm_puesto_pescado_t: 1.5, pm_puesto_telas: 1.5, pm_puesto_tarros: 1.5 };
const CARPAS = ['pm_carpa_roja', 'pm_carpa_azul', 'pm_carpa_verde', 'pm_carpa_amarilla', 'pm_carpa_morada'];
const BARCAS = { pm_barca_a: 2, pm_barca_b: 2, pm_lancha: 2, pm_lancha_cabina: 1.5 };
const SUELTOS = ['pm_cajas_a', 'pm_cajas_b', 'pm_barriles', 'pm_cajas_a', 'pm_barriles'];
const FLOTA = /^pm_(barca|lancha|remolcador|carguero)/;
// lo que va sobre el cesped del islote ajardinado (16 cm mas alto)
const SOBRE_CESPED = 0.16;

const entre = (azar, a, b) => a + (b - a) * azar();
const entero = (azar, a, b) => a + Math.floor(azar() * (b - a + 1));
const elige = (azar, l) => l[Math.floor(azar() * l.length)];
const r2 = (v) => Math.round(v * 100) / 100;
const r4 = (v) => Math.round(v * 10000) / 10000;
const huellaDe = (n) => KIT.huellas[n] || [2, 2];
const hexM = (x, z) => Math.max(Math.abs(z), Math.abs(x * C30 + z * 0.5), Math.abs(x * C30 - z * 0.5));
const deg = (g) => g * PI / 180;

/** Ocupacion en planta: rejilla de 1 m que admite rectangulos girados (la de la nieve, mas grande). */
class Ocupa {
    constructor() {
        this.N = 2 * Math.ceil(RADIO_MAX + 8);
        this.c = new Uint8Array(this.N * this.N);
    }

    _celdas(x, z, w, d, a, hol, f) {
        const hw = w / 2 + hol, hd = d / 2 + hol;
        const R = Math.hypot(hw, hd);
        const h = this.N / 2;
        for (let i = Math.floor(x - R); i <= Math.ceil(x + R); i++) {
            for (let j = Math.floor(z - R); j <= Math.ceil(z + R); j++) {
                const [lx, lz] = rot(i + 0.5 - x, j + 0.5 - z, -a);
                if (Math.abs(lx) > hw || Math.abs(lz) > hd) continue;
                const ii = i + h, jj = j + h;
                if (ii < 0 || jj < 0 || ii >= this.N || jj >= this.N) {
                    if (f(-1) === false) return false;
                    continue;
                }
                if (f(jj * this.N + ii) === false) return false;
            }
        }
        return true;
    }

    libre(x, z, w, d, a = 0, hol = 0) {
        return this._celdas(x, z, w, d, a, hol, (k) => (k < 0 ? false : this.c[k] === 0));
    }

    marca(x, z, w, d, a = 0, hol = 0) {
        this._celdas(x, z, w, d, a, hol, (k) => {
            if (k >= 0) this.c[k] = 1;
        });
    }
}

// ------------------------------------------------------------
//  El generador
// ------------------------------------------------------------

function genera(semilla, tipo, opciones = {}) {
    const azar = rng(semilla ^ 0x3a9e7);
    const T = TIPOS[tipo] || TIPOS.colonia;
    const nRanuras = Math.max(1, opciones.nRanuras || 12);
    const nBahias = Math.max(1, Math.min(4, opciones.nBahias || 4));
    const ocupa = new Ocupa();
    const piezas = [];
    const plataformas = [];
    const cables = [];
    const rutas = [];
    const barcosVida = [];
    const dronesVida = [];

    const pon = (n, x, z, a = 0, extra = {}) => {
        const p = Object.assign({ n, x: r2(x), y: 0, z: r2(z), r: cuarto(a) }, extra);
        const resto = ((a - p.r * PI / 2) % (2 * PI) + 2 * PI) % (2 * PI);
        if (resto > 1e-4 && 2 * PI - resto > 1e-4) p.a = r4(a);
        piezas.push(p);
        return p;
    };
    // ¿Cabe la huella (girada) entera sobre la isla, con `margen` al borde?
    const dentro = (isla, x, z, w, d, a, margen) => {
        for (const [fx, fz] of [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]]) {
            const [ex, ez] = rot(fx * w, fz * d, a);
            const px = x + ex - isla.x, pz = z + ez - isla.z;
            if (isla.forma === 'circulo' ? Math.hypot(px, pz) > isla.R - margen : hexM(px, pz) > isla.ap - margen) return false;
        }
        return true;
    };
    const ponEn = (isla, n, x, z, a, hol = 0.4, margen = 0.9, extra = {}) => {
        const [w, d] = huellaDe(n).map((v) => v * (extra.s || 1));
        if (isla && !dentro(isla, x, z, w, d, a, margen)) return null;
        if (!ocupa.libre(x, z, w, d, a, hol)) return null;
        ocupa.marca(x, z, w, d, a);
        const p = pon(n, x, z, a, extra);
        if (isla && isla.cesped) p.y = SOBRE_CESPED;
        return p;
    };
    // En el agua: libre y lejos de las plataformas (barcos, muelles).
    const enAgua = (x, z, w, d, a, hol = 0.6) => {
        for (const [fx, fz] of [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5], [0, 0]]) {
            const [ex, ez] = rot(fx * w, fz * d, a);
            const px = x + ex, pz = z + ez;
            if (Math.hypot(px, pz) > RADIO_MAX - 4) return false;
            for (const pl of plataformas) {
                const qx = px - pl.x, qz = pz - pl.z;
                if (pl.forma === 'circulo' ? Math.hypot(qx, qz) < pl.R + 1.0 : hexM(qx, qz) < pl.ap + 1.0) return false;
            }
        }
        return ocupa.libre(x, z, w, d, a, hol);
    };
    const ponAgua = (n, x, z, a, hol = 0.6) => {
        const [w, d] = huellaDe(n);
        if (!enAgua(x, z, w, d, a, hol)) return null;
        ocupa.marca(x, z, w, d, a);
        return pon(n, x, z, a, { y: -CUBIERTA });
    };
    // Una isla en (x, z): la pieza, su hueco en la ocupacion... y se marca el agua de alrededor
    // (1,5 m) para que nada atraque pegado.
    const isla = (n, x, z, extra = {}) => {
        const R = HEX[n];
        const I = Object.assign({ n, x, z, R, ap: R * C30, forma: 'hex', cesped: n === 'pm_hex_jardin' }, extra);
        plataformas.push(I);
        pon(n, x, z, 0);
        return I;
    };
    const solapa = (x, z, R, hueco = 3.0) => plataformas.some((pl) => Math.hypot(pl.x - x, pl.z - z) < (pl.forma === 'circulo' ? pl.R : pl.R) + R + hueco)
        || Math.hypot(x, z) + R > RADIO_MAX - 6;
    // Pasarela recta de (x0, z0) a (x1, z1): tramos de 6 m y de 2 m (solapados un pelo para que
    // cuadre el largo).
    const estiloPasarela = azar() < 0.55 ? 'pm_pasarela' : 'pm_pasarela_metal';
    const pasarelas = [];
    const pasarela = (x0, z0, x1, z1) => {
        const L = Math.hypot(x1 - x0, z1 - z0);
        const dx = (x1 - x0) / L, dz = (z1 - z0) / L;
        const n6 = Math.floor(L / 6.0);
        const n2 = Math.max(n6 ? 0 : 1, Math.ceil((L - 6.0 * n6) / 2.0 - 1e-6));
        const tramos = Array(n6).fill(6.0).concat(Array(n2).fill(2.0));
        const f = L / tramos.reduce((m, v) => m + v, 0);
        const a = mirando(dx, dz);
        let t = 0;
        for (const l of tramos) {
            t += l * f / 2;
            pon(l > 2 ? estiloPasarela + '_6' : estiloPasarela, x0 + dx * t, z0 + dz * t, a);
            t += l * f / 2;
        }
        ocupa.marca((x0 + x1) / 2, (z0 + z1) / 2, 3.0, L, a);
        pasarelas.push({ x0, z0, x1, z1 });
        return { dx, dz, a };
    };

    // 1. LA PLATAFORMA DEL CENTRO
    const centro = { n: 'pm_central', x: 0, z: 0, R: R_CENTRAL, forma: 'circulo' };
    plataformas.push(centro);
    const pPista = pon('pm_central', 0, 0, 0);
    ocupa.marca(0, 0, 37.6, 37.6, 0);           // la zona de toma (y lo que la rodea)

    // 2. EL MUELLE DE RANURAS al oeste (3 o 4 columnas a lo largo de x, filas en z)
    const cols = nRanuras > 12 ? 4 : 3;
    const filas = Math.ceil(nRanuras / cols);
    const pz = filas > 4 ? 2.7 : 3.1;
    const ranuras = [];
    for (let k = 0; k < nRanuras; k++) {
        const i = k % cols, j = Math.floor(k / cols);
        const x = -21.2 - i * 2.5, z = (j - (filas - 1) / 2) * pz;
        pon('pm_ranura', x, z, 0);
        ranuras.push({ n: k + 1, x, z });
        const txt = String(k + 1);
        for (let c = 0; c < txt.length; c++) {
            const dx = (c - (txt.length - 1) / 2) * 0.42;
            pon('pm_dig_' + txt[c], x + dx, z - 1.38, 0, { s: 0.55 });
        }
    }
    const mcx = -21.2 - (cols - 1) * 1.25;
    ocupa.marca(mcx, 0, cols * 2.5 + 1.6, filas * pz + 2.4, 0);

    // 3. LAS BAHIAS al este, mirando a la pista
    const bahias = [];
    for (let k = 0; k < nBahias; k++) {
        const kk = nBahias === 4 ? k : k + (4 - nBahias) / 2;
        bahias.push(pon('pm_bahia', 25.0, -(kk - 1.5) * 4.6, 3 * PI / 2));
    }
    ocupa.marca(25.0, 0, 5.4, 19.4, 0);

    // 4. LA TERMINAL entre dos pasarelas (al suroeste), mirando a la pista
    const tAng = deg(236 + entre(azar, -5, 5));
    const tx = Math.cos(tAng) * 23.6, tz = Math.sin(tAng) * 23.6;
    // (en cuartos de vuelta: con giro libre su caja de colision envuelve al sitio del piloto)
    const aTerm = cuarto(mirando(-tx, -tz)) * PI / 2;
    const pTerm = pon('pm_terminal', tx, tz, aTerm);
    ocupa.marca(tx, tz, 3.4, 3.4, aTerm);

    // 5. EL ANILLO DE ISLAS: seis huecos, en las caras de un panal (30, 90, 150... grados).
    // Los barrios del tipo, barajados (los locales nunca en el hueco de la terminal, 210-270).
    const barrios = T.barrios.slice(0, 6);
    for (let i = barrios.length - 1; i > 1; i--) {
        const j = 1 + Math.floor(azar() * i);
        [barrios[i], barrios[j]] = [barrios[j], barrios[i]];
    }
    // un hueco puede quedar de agua (no el de los locales)
    const vacio = azar() < 0.35 ? 1 + Math.floor(azar() * 5) : -1;
    const huecos = [0, 1, 2, 3, 4, 5].map((k) => ({ k, ang: deg(30 + 60 * k) }));
    // los locales, en un hueco al azar entre los de arriba (90, 150) o a los lados (30, 330)
    const kLoc = elige(azar, [0, 1, 2, 5]);
    const orden = [kLoc, ...[0, 1, 2, 3, 4, 5].filter((k) => k !== kLoc)];
    const anillo = [];
    orden.forEach((k, i) => {
        if (i === vacio) return;
        const b = barrios[i];
        const n = HEX_DE[b];
        const ap = HEX[n] * C30;
        const gap = 2 * entero(azar, 3, 4);
        const D = R_CENTRAL + gap + ap;
        const ux = Math.cos(huecos[k].ang), uz = Math.sin(huecos[k].ang);
        const I = isla(n, ux * D, uz * D, { barrio: b, ang: huecos[k].ang, ux, uz, D, k });
        anillo[k] = I;
        pasarela(ux * (R_CENTRAL - 0.6), uz * (R_CENTRAL - 0.6), ux * (D - ap + 0.4), uz * (D - ap + 0.4));
        // el pasillo de entrada de la isla, y la boca en el paseo del centro, libres
        ocupa.marca(ux * (D - ap + 3.0), uz * (D - ap + 3.0), 3.4, 6.0, mirando(ux, uz));
        ocupa.marca(ux * 25.5, uz * 25.5, 3.6, 11.0, mirando(ux, uz));
    });

    // 6. PASARELAS entre islas vecinas del anillo (de cara a cara)
    for (let k = 0; k < 6; k++) {
        const A = anillo[k], B = anillo[(k + 1) % 6];
        if (!A || !B || azar() < 0.45) continue;
        const dx = B.x - A.x, dz = B.z - A.z;
        const L = Math.hypot(dx, dz);
        const ux = dx / L, uz = dz / L;
        if (L - A.ap - B.ap < 3) continue;
        pasarela(A.x + ux * (A.ap - 0.4), A.z + uz * (A.ap - 0.4), B.x - ux * (B.ap - 0.4), B.z - uz * (B.ap - 0.4));
        A.unida = (A.unida || []).concat([Math.atan2(uz, ux)]);
        B.unida = (B.unida || []).concat([Math.atan2(-uz, -ux)]);
        ocupa.marca(A.x + ux * (A.ap - 2.5), A.z + uz * (A.ap - 2.5), 3.4, 5.0, mirando(ux, uz));
        ocupa.marca(B.x - ux * (B.ap - 2.5), B.z - uz * (B.ap - 2.5), 3.4, 5.0, mirando(ux, uz));
    }

    // 7. LOS BARRIOS
    const casasPuestas = [];
    let localesPendientes = [];
    const enIsla = (I, r, t) => [I.x + I.ux * r - I.uz * t, I.z + I.uz * r + I.ux * t];
    const haciaCentro = (I) => mirando(-I.ux, -I.uz);
    const haciaFuera = (I) => mirando(I.ux, I.uz);
    for (const I of anillo) {
        if (!I) continue;
        if (I.barrio === 'locales') locales(I);
        else if (I.barrio === 'mercado') mercado(I);
        else if (I.barrio === 'casas') casas(I);
        else if (I.barrio === 'puerto') puerto(I);
        else if (I.barrio === 'almacen') almacen(I);
        else if (I.barrio === 'jardin') jardin(I);
        else energia(I);
    }
    // la cantina o la tienda que no cupo: en cualquier isla grande que tenga hueco
    for (const n of localesPendientes) {
        let ok = false;
        for (const I of anillo.filter(Boolean).sort((a, b) => b.ap - a.ap)) {
            for (let k = 0; k < 40 && !ok; k++) {
                const r = entre(azar, -I.ap * 0.4, I.ap * 0.4), t = entre(azar, -I.ap * 0.5, I.ap * 0.5);
                const [x, z] = enIsla(I, r, t);
                const a = mirando(I.x - x + I.ux * 0.01, I.z - z + I.uz * 0.01);
                if (ponLocal(I, n, x, z, a, 0.3)) ok = true;
            }
            if (ok) break;
        }
    }

    // 8. FUERA DEL ANILLO: muelles con barcas, islotes sueltos y gruas de columna en los cantos
    for (const I of anillo) {
        if (!I) continue;
        const sitioMuelle = I.barrio !== 'puerto' && I.barrio !== 'jardin';
        if (sitioMuelle && azar() < 0.75) muelleCon(I, entre(azar, -I.ap * 0.35, I.ap * 0.35), azar() < 0.6 ? 'pm_muelle' : 'pm_muelle_corto');
        else if (azar() < T.fuera) islote(I);
    }
    // islotes ajardinados sueltos entre los brazos del anillo (se llega en barca)
    for (let k = 0; k < 6; k++) {
        if (azar() > 0.3) continue;
        const ang = deg(60 * k + entre(azar, -6, 6));
        const R = HEX.pm_hex_jardin;
        const D = entre(azar, 82, 100);
        const x = Math.cos(ang) * D, z = Math.sin(ang) * D;
        if (solapa(x, z, R, 4)) continue;
        const I = isla('pm_hex_jardin', x, z, { barrio: 'jardin', ang, ux: Math.cos(ang), uz: Math.sin(ang), D });
        jardin(I);
    }

    // 9. BARCAS sueltas fondeadas en el agua entre las islas, y BARANDILLAS en los bordes libres
    for (let i = 0; i < entero(azar, 3, 6); i++) {
        for (let k = 0; k < 30; k++) {
            const ang = entre(azar, 0, 2 * PI), D = entre(azar, 36, 110);
            const m60 = (ang * 180 / PI) % 60;
            if (Math.min(m60, 60 - m60) < 6) continue;        // los canales (0, 60...) libres
            const n = eligePeso(azar, BARCAS);
            if (ponAgua(n, Math.cos(ang) * D, Math.sin(ang) * D, entre(azar, 0, 2 * PI), 1.2)) break;
        }
    }
    for (const I of plataformas) {
        if (I.forma !== 'hex' || azar() < 0.25) continue;
        for (let e = 0; e < 6; e++) {
            const phi = deg(30 + 60 * e);
            const nx = Math.cos(phi), nz = Math.sin(phi);
            // no en las caras con pasarela o muelle
            const usada = pasarelas.some((p) => {
                for (const [px, pz] of [[p.x0, p.z0], [p.x1, p.z1]]) {
                    const qx = px - I.x, qz = pz - I.z;
                    if (Math.abs(qx * nx + qz * nz - I.ap) < 1.5 && Math.abs(-qx * nz + qz * nx) < I.R / 2) return true;
                }
                return false;
            }) || (I.muelles || []).some((m) => Math.abs(Math.atan2(Math.sin(m - phi), Math.cos(m - phi))) < 0.2);
            if (usada || azar() < 0.35) continue;
            // de una pieza toda la cara si esta libre; si no, a tramos de 4 m
            {
                const nm = BARANDA[I.n];
                const Lb = huellaDe(nm)[0];
                const r = I.ap - 0.45;
                const x = I.x + nx * r, z = I.z + nz * r;
                if (ocupa.libre(x, z, Lb, 0.3, phi + PI / 2, 0)) {
                    ocupa.marca(x, z, Lb, 0.3, phi + PI / 2);
                    pon(nm, x, z, phi + PI / 2);
                    continue;
                }
            }
            const nb = Math.floor((I.R - 1.5) / 4.0);
            for (let s = 0; s < nb; s++) {
                const t = (s - (nb - 1) / 2) * 4.0;
                const r = I.ap - 0.45;
                const x = I.x + nx * r - nz * t, z = I.z + nz * r + nx * t;
                if (ocupa.libre(x, z, 4.0, 0.3, phi + PI / 2, 0)) {
                    ocupa.marca(x, z, 4.0, 0.3, phi + PI / 2);
                    pon('pm_baranda', x, z, phi + PI / 2);
                }
            }
        }
    }

    // 10. LA PLATAFORMA DEL CENTRO: farolas, bolardos de luz en las bocas de las pasarelas, cajas,
    // carros y (en la colonia) unas carpas de mercado en el paseo
    for (const p of pasarelas.filter((q) => Math.hypot(q.x0, q.z0) < R_CENTRAL)) {
        const ang = Math.atan2(p.z0, p.x0);
        for (const s of [azar() < 0.5 ? -1 : 1]) {
            const a2 = ang + s * 2.6 / 28.5;
            ponEn(centro, 'pm_farola', Math.cos(a2) * 28.6, Math.sin(a2) * 28.6, mirando(-Math.cos(a2), -Math.sin(a2)), 0.1, 0.5);
        }
    }
    const paseo = (n, hol = 0.4) => {
        for (let k = 0; k < 30; k++) {
            const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 21.5, 28.0);
            const x = Math.cos(ang) * rr, z = Math.sin(ang) * rr;
            const a = /carpa|puesto/.test(n) ? mirando(-x, -z) : entre(azar, 0, 2 * PI);
            const p = ponEn(centro, n, x, z, a, hol, 1.0);
            if (p) return p;
        }
        return null;
    };
    if (tipo === 'colonia' || azar() < 0.4) for (let i = 0; i < entero(azar, 2, 4); i++) paseo(azar() < 0.5 ? elige(azar, CARPAS) : eligePeso(azar, PUESTOS), 0.8);
    for (let i = 0; i < entero(azar, 5, 9); i++) paseo(elige(azar, SUELTOS));
    paseo('pm_carro_vacio');
    for (let i = 0; i < 2; i++) paseo('pm_banco');
    for (let i = 0; i < 2; i++) paseo('pm_salvavidas');

    // 11. LO QUE USA EL JUEGO
    const an = (p, t) => N.anclas(p, t);
    const ta = an(pTerm, 'terminal')[0] || [pTerm.x, 0, pTerm.z];
    const tm = an(pTerm, 'mira')[0] || [pTerm.x, 1.35, pTerm.z];
    const luces = [];
    const humos = [];
    const puesteros = [];
    for (const p of piezas) {
        for (const a of an(p, 'luz')) luces.push(a);
        for (const a of an(p, 'humo')) humos.push(a.slice(0, 3));
        if (/^pm_(puesto|carpa|tienda|casa_d|casa_b)/.test(p.n)) {
            for (const a of an(p, 'puestero')) puesteros.push([a[0], a[1], a[2], p.a !== undefined ? p.a : p.r * PI / 2]);
        }
    }
    // rutas de los paseantes: el paseo del centro y de el a cada isla por su pasarela
    const P = (x, y, z) => [r2(x), r2(y), r2(z)];
    const corro = [];
    for (let k = 0; k <= 32; k++) {
        const t = k * 2 * PI / 32;
        corro.push(P(Math.cos(t) * 26.6, 0, Math.sin(t) * 26.6));
    }
    rutas.unshift(corro);
    for (const I of anillo) {
        if (!I) continue;
        rutas.push([P(I.ux * 26.6, 0, I.uz * 26.6), P(I.ux * R_CENTRAL, 0, I.uz * R_CENTRAL), P(I.ux * (I.D - I.ap), 0, I.uz * (I.D - I.ap)),
            P(I.x - I.ux * 3, I.cesped ? SOBRE_CESPED : 0, I.z - I.uz * 3)]);
    }
    const cant = piezas.find((q) => q.n === 'pm_cantina');
    if (cant) {
        const pu = an(cant, 'puerta')[0];
        if (pu) rutas.push([P(pu[0] + (cant.x - pu[0]) * -0.6, 0, pu[2] + (cant.z - pu[2]) * -0.6), P(pu[0], 0, pu[2])]);
    }
    // el carro de carga: del muelle de ranuras a las bahias por el paseo
    const carro = [];
    for (let k = 0; k <= 16; k++) {
        const t = PI + k * PI / 16;
        carro.push(P(Math.cos(t) * 24.0, 0, Math.sin(t) * 24.0));
    }
    for (let k = 15; k >= 1; k--) {
        const t = PI + k * PI / 16;
        carro.push(P(Math.cos(t) * 24.0, 0, Math.sin(t) * 24.0));
    }
    const trineos = [{ n: 'pm_carro_cajas', ruta: carro }];
    // una o dos lanchas que salen y entran por los canales; drones de reparto entre las islas
    for (let i = 0; i < entero(azar, 1, 2); i++) {
        const ang = deg(60 * entero(azar, 0, 5)) + entre(azar, -0.03, 0.03);
        const c = Math.cos(ang), s = Math.sin(ang);
        const ruta = [];
        for (const d of [38, 70, 110, 150, 110, 70, 38]) ruta.push(P(c * d - s * (d > 100 ? 8 : 2), -CUBIERTA, s * d + c * (d > 100 ? 8 : 2)));
        barcosVida.push({ n: azar() < 0.5 ? 'pm_lancha' : 'pm_lancha_cabina', ruta });
    }
    for (let i = 0; i < entero(azar, 2, 4); i++) {
        const A = elige(azar, plataformas), B = elige(azar, plataformas);
        if (A === B) continue;
        const h = entre(azar, 12, 20);
        dronesVida.push({ n: 'pm_dron', ruta: [P(A.x, h, A.z), P((A.x + B.x) / 2, h + 3, (A.z + B.z) / 2), P(B.x, h, B.z), P((A.x + B.x) / 2, h - 2, (A.z + B.z) / 2), P(A.x, h, A.z)] });
    }

    let radio = 0;
    for (const p of piezas) {
        const [hw, hd] = huellaDe(p.n);
        radio = Math.max(radio, Math.hypot(p.x, p.z) + Math.hypot(hw, hd) / 2);
    }

    // (el sitio del piloto, un pelo por debajo de la cubierta como en los otros pueblos)
    // (el suelo del juego en la plataforma es una cascara a deckRadius, no el plano: a 30 m del centro
    // cae x^2/2R, 6 cm en un planeta de 7 km; lo que se usa para jugar va a ese suelo)
    const Rc = opciones.radioCubierta || 0;
    const cae = (x, z) => (Rc ? (x * x + z * z) / (2 * Rc) : 0);
    const terminal = { pos: P(ta[0], ta[1] - 0.1 - cae(ta[0], ta[2]), ta[2]), mira: P(tm[0], tm[1], tm[2]) };
    const ranurasOut = ranuras.map((q) => ({ n: q.n, pos: [r2(q.x), r2(0.14 - cae(q.x, q.z)), r2(q.z)] }));
    const bahiasOut = bahias.map((b, i) => ({ n: i + 1, centro: [b.x, r2(-cae(b.x, b.z)), b.z], ancho: 4.6, fondo: 4.0 }));
    const balizas = an(pPista, 'baliza').map((a) => a.slice(0, 3).map(r2));
    const lucesBahia = bahias.map((b) => (an(b, 'luzbahia')[0] || [b.x, 2.5, b.z]).slice(0, 3).map(r2));
    return {
        semilla,
        tipo,
        estilo: 'mar',
        manera: anillo.some((I) => I && I.barrio === 'puerto') ? 'puerto' : 'mercado',
        cubierta: CUBIERTA,
        radio: r2(radio),
        allanado: ALLANADO,
        plataformas: plataformas.map((pl) => (pl.forma === 'circulo'
            ? { forma: 'circulo', x: r2(pl.x), z: r2(pl.z), r: r2(pl.R) }
            : { forma: 'hex', x: r2(pl.x), z: r2(pl.z), r: r2(pl.ap) })),
        piezas,
        ranuras: ranurasOut,
        bahias: bahiasOut,
        terminal,
        pista: { centro: [0, 0, 0], radio: PISTA.radio },
        balizas,
        lucesBahia,
        luces: luces.map((a) => a.slice(0, 3).map(r2).concat(a.slice(3).map(r2))),
        humos: humos.map((a) => a.map(r2)),
        cables: cables.map((c) => Object.assign(c, { a: c.a.map(r2), b: c.b.map(r2), caida: r2(c.caida) })),
        vida: {
            puesteros: puesteros.slice(0, 16).map((v) => [r2(v[0]), r2(v[1]), r2(v[2]), cuarto(v[3]), r4(v[3])]),
            rutas,
            trineos,
            barcos: barcosVida,
            drones: dronesVida,
        },
        suelos: [],
    };

    // ------------------------------------------------------------ los barrios

    // La cantina o la tienda, con su interior; la puerta, libre.
    function ponLocal(I, n, x, z, a, hol = 0.4) {
        const p = ponEn(I, n, x, z, a, hol, 0.6);
        if (!p) return null;
        for (const pu of (KIT.anclas[n] || {}).puerta || []) {
            const [qx, qz] = rot(pu[0], pu[2] - 1.0, a);
            ocupa.marca(x + qx, z + qz, 2.8, 3.4, a);
        }
        p.dentro = Interiores.genera(n, (semilla ^ (n.length * 0x9e3779b1)) >>> 0);
        return p;
    }

    function farolas(I, n) {
        for (let k = 0; k < 24 && n > 0; k++) {
            const e = entero(azar, 0, 5);
            const phi = deg(e * 60);
            const rr = I.R - 2.2;
            const x = I.x + Math.cos(phi) * rr, z = I.z + Math.sin(phi) * rr;
            if (ponEn(I, 'pm_farola', x, z, mirando(I.x - x, I.z - z), 0.2, 0.3)) n--;
        }
    }

    function relleno(I, lista, n, rmin = 0.0, hol = 0.5) {
        for (let k = 0; k < n * 8 && n > 0; k++) {
            const t = entre(azar, 0, 2 * PI), rr = entre(azar, rmin, I.ap * 0.85);
            const x = I.x + Math.cos(t) * rr, z = I.z + Math.sin(t) * rr;
            const nm = elige(azar, lista);
            const a = /terraza|banco|parterre/.test(nm) ? mirando(I.x - x, I.z - z) : entre(azar, 0, 2 * PI);
            if (ponEn(I, nm, x, z, a, hol, 0.9)) n--;
        }
    }

    function locales(I) {
        const a = haciaCentro(I);
        const lado = azar() < 0.5 ? 1 : -1;
        const prueba = [[4.0, -5.4 * lado, 4.6, 8.0 * lado], [3.0, -6.0 * lado, 3.4, 7.6 * lado], [5.0, -4.8 * lado, -6.5, 8.6 * lado]];
        let cant = null, tien = null;
        for (const [rc, tc, rt, tt] of prueba) {
            if (!cant) {
                const [x, z] = enIsla(I, rc, tc);
                cant = ponLocal(I, 'pm_cantina', x, z, a);
            }
            if (!tien) {
                const [x, z] = enIsla(I, rt, tt);
                tien = ponLocal(I, 'pm_tienda', x, z, rt < 0 ? haciaFuera(I) + (lado > 0 ? -PI / 2 : PI / 2) : a);
            }
            if (cant && tien) break;
        }
        if (!cant) localesPendientes.push('pm_cantina');
        if (!tien) localesPendientes.push('pm_tienda');
        // terrazas delante de la cantina, jardineras y farolas
        relleno(I, ['pm_terraza', 'pm_terraza', 'pm_parterre', 'pm_banco'], entero(azar, 3, 5), 0.0, 0.6);
        farolas(I, entero(azar, 2, 3));
        relleno(I, SUELTOS, entero(azar, 1, 3));
    }

    function mercado(I) {
        // pasillo central desde la entrada (eje radial) con puestos a los dos lados mirandolo
        const ancho = 3.6;
        const filas = [];
        for (const s of [-1, 1]) {
            for (const fila of [0, 1]) {
                const t = s * (ancho / 2 + 1.35 + fila * 4.9);
                const a = mirando(I.uz * s, -I.ux * s);      // de cara al pasillo
                const lista = [];
                for (let r = -I.ap + 5.0; r < I.ap - 2.0; r += 4.15) {
                    const [x, z] = enIsla(I, r, t);
                    const n = fila === 1 && azar() < 0.4 ? elige(azar, CARPAS) : eligePeso(azar, PUESTOS);
                    if (azar() < 0.1) continue;
                    const p = ponEn(I, n, x, z, a, 0.15, 0.8);
                    if (p) lista.push(p);
                }
                filas.push({ s, fila, lista });
            }
        }
        // guirnaldas de banderines entre los toldos de un lado y el otro del pasillo
        const izq = filas.find((f) => f.s < 0 && f.fila === 0).lista, dch = filas.find((f) => f.s > 0 && f.fila === 0).lista;
        for (const p of izq) {
            const q = dch.find((o) => Math.hypot(o.x - p.x, o.z - p.z) < ancho + 4);
            if (!q || azar() < 0.2) continue;
            cables.push({ t: 'guirnalda', a: [p.x, 2.9, p.z], b: [q.x, 2.9, q.z], caida: entre(azar, 0.3, 0.7), c: '' });
        }
        // al fondo del pasillo, una terraza o unas cajas de genero
        relleno(I, ['pm_terraza', 'pm_cajas_a', 'pm_barriles', 'pm_parterre'], entero(azar, 3, 5), 0.0, 0.5);
        farolas(I, 2);
    }

    function casas(I) {
        // un cesped en medio y los edificios alrededor mirandolo (la entrada, libre)
        if (azar() < 0.7) ponEn(I, 'pm_cesped', I.x + I.ux * 1.0, I.z + I.uz * 1.0, 0, 0.3, 0.9);
        const n = entero(azar, 3, 4);
        let puestas = 0;
        const base = entre(azar, 0, 2 * PI);
        for (let k = 0; k < 24 && puestas < n; k++) {
            const t = base + k * (2 * PI / 6) + entre(azar, -0.15, 0.15);
            const nm = eligePeso(azar, CASAS);
            const [hw, hd] = huellaDe(nm);
            let p = null;
            for (const holgura of [0.8, 1.8, 2.8]) {
                const rr = I.ap - hd / 2 - holgura;
                const x = I.x + Math.cos(t) * rr, z = I.z + Math.sin(t) * rr;
                p = ponEn(I, nm, x, z, mirando(I.x - x, I.z - z), 0.6, 0.5);
                if (p) break;
            }
            if (p) {
                puestas++;
                casasPuestas.push(p);
                for (const pu of an2(p, 'puerta')) ocupa.marca(pu[0], pu[2], 2.4, 2.4, 0);
            }
        }
        relleno(I, ['pm_terraza', 'pm_parterre', 'pm_banco', 'pm_parterre_largo', 'pm_palmera_c'], entero(azar, 2, 4), 0.0, 0.5);
        farolas(I, entero(azar, 1, 3));
        if (azar() < 0.4) relleno(I, ['pm_paneles'], 1);
    }

    function puerto(I) {
        const fuera = haciaFuera(I);
        // la grua de portico en el canto de fuera, con la viga sobre el agua
        const [gx, gz] = enIsla(I, I.ap - 4.6, entre(azar, -3, 3));
        const portico = azar() < 0.65 ? ponEn(I, 'pm_grua_portico', gx, gz, fuera, 0.2, 0.0) : null;
        // gruas de columna en los cantos de los lados, con la pluma hacia fuera
        for (const s of [-1, 1]) {
            if (azar() < 0.4) continue;
            const phi = I.ang + s * deg(60);
            const rr = I.ap - 2.0;
            const x = I.x + Math.cos(phi) * rr, z = I.z + Math.sin(phi) * rr;
            ponEn(I, elige(azar, ['pm_grua_pluma_a', 'pm_grua_pluma_b', 'pm_grua_pluma_c']), x, z, mirando(Math.cos(phi), Math.sin(phi)), 0.2, 0.2);
        }
        // pilas de contenedores en hileras paralelas a la cara de dentro
        const tang = Math.atan2(I.ux, -I.uz);      // el eje x de la pieza, a lo largo de la cara
        for (const r of [-I.ap * 0.45, -I.ap * 0.05, I.ap * 0.32]) {
            for (const t of [-8, 0, 8]) {
                const nm = elige(azar, ['pm_pila_a', 'pm_pila_b', 'pm_pila_c', 'pm_pila_a', 'pm_contenedor_naranja', 'pm_contenedor_blanco']);
                const [x, z] = enIsla(I, r, t + entre(azar, -1.5, 1.5));
                ponEn(I, nm, x, z, tang + (azar() < 0.2 ? PI / 2 : 0), 1.0, 0.9);
            }
        }
        relleno(I, ['pm_carretilla', 'pm_carretilla', 'pm_cinta', 'pm_cajas_b', 'pm_barriles', 'pm_contenedor_gris'], entero(azar, 3, 5), 0.0, 0.8);
        farolas(I, 2);
        // un carguero o un remolcador atracado de costado en la cara de fuera
        const lado = azar() < 0.5 ? 1 : -1;
        for (const [nm, ancho] of [['pm_carguero', 8.6], ['pm_remolcador', 5.0]]) {
            if (nm === 'pm_carguero' && azar() < 0.3) continue;
            const r = I.ap + ancho / 2 + 1.6 + (portico && nm === 'pm_carguero' ? 0.0 : 0.0);
            const [x, z] = enIsla(I, r, lado * entre(azar, 0, 6));
            if (ponAgua(nm, x, z, Math.atan2(I.uz, I.ux) + (azar() < 0.5 ? PI : 0), 0.4)) break;
        }
        I.muelles = (I.muelles || []).concat([I.ang]);
    }

    function almacen(I) {
        const [x, z] = enIsla(I, I.ap * 0.32, 0);
        ponEn(I, 'pm_almacen', x, z, haciaCentro(I), 0.5, 0.5);
        relleno(I, ['pm_contenedor_naranja', 'pm_contenedor_blanco', 'pm_pila_b', 'pm_carretilla', 'pm_cajas_b', 'pm_barriles', 'pm_carro_vacio'], entero(azar, 4, 7), 0.0, 0.7);
        farolas(I, 2);
    }

    function jardin(I) {
        for (let i = 0; i < entero(azar, 3, 6); i++) {
            for (let k = 0; k < 20; k++) {
                const t = entre(azar, 0, 2 * PI), rr = entre(azar, 1.0, I.ap - 4.0);
                if (ponEn(I, elige(azar, ['pm_palmera_a', 'pm_palmera_b', 'pm_palmera_c']), I.x + Math.cos(t) * rr, I.z + Math.sin(t) * rr, entre(azar, 0, 2 * PI), 1.2, 3.2)) break;
            }
        }
        relleno(I, ['pm_banco', 'pm_terraza', 'pm_parterre'], entero(azar, 1, 3), 2.0, 0.6);
        if (azar() < 0.4) relleno(I, ['pm_deposito'], 1);
    }

    function energia(I) {
        const tang = Math.atan2(I.ux, -I.uz);      // el eje x de la pieza, a lo largo de la cara
        for (const r of [-I.ap * 0.3, 0.0, I.ap * 0.3, I.ap * 0.6]) {
            for (const t of [-5, 5]) {
                const [x, z] = enIsla(I, r, t);
                ponEn(I, 'pm_paneles', x, z, tang, 0.4, 0.8);
            }
        }
        relleno(I, ['pm_deposito', 'pm_parabolica', 'pm_generador', 'pm_tanques'], entero(azar, 2, 3), 0.0, 0.8);
        farolas(I, 1);
    }

    // Un muelle que sale de la cara de fuera de la isla, con barcas a los dos lados.
    function muelleCon(I, t, nm) {
        const L = huellaDe(nm)[1];
        const [x, z] = enIsla(I, I.ap - 0.3 + L / 2, t);
        const a = haciaFuera(I);
        if (!ocupa.libre(x, z, 3.8, L, a, 0.2)) return;
        ocupa.marca(x, z, 3.8, L, a);
        pon(nm, x, z, a);
        I.muelles = (I.muelles || []).concat([I.ang]);
        const [px, pz] = enIsla(I, I.ap - 1.6, t + 2.2);
        ponEn(I, 'pm_salvavidas', px, pz, haciaFuera(I), 0.0, 0.3);
        for (const s of [-1, 1]) {
            for (let i = 0; i < 2; i++) {
                if (azar() < 0.3) continue;
                const nb = eligePeso(azar, BARCAS);
                const [bw, bl] = huellaDe(nb);
                const r = I.ap + 1.5 + bl / 2 + i * (bl + 0.8);
                if (r + bl / 2 > I.ap + L + 1.5) continue;
                const [bx, bz] = enIsla(I, r, t + s * (1.9 + 0.4 + bw / 2));
                ponAgua(nb, bx, bz, a + (azar() < 0.5 ? PI : 0), 0.15);
            }
        }
    }

    // Un islote pequeño mas alla de la isla (por su cara de fuera) con su pasarela: una grua de
    // columna con su contenedor, unas palmeras o placas.
    function islote(I) {
        const n = azar() < 0.5 ? 'pm_hex_p' : 'pm_hex_jardin';
        const ap2 = HEX[n] * C30;
        const gap = 2 * entero(azar, 2, 4);
        const D2 = I.D + I.ap + gap + ap2;
        const x = I.ux * D2, z = I.uz * D2;
        if (solapa(x, z, HEX[n], 2.5)) return;
        const J = isla(n, x, z, { barrio: 'islote', ang: I.ang, ux: I.ux, uz: I.uz, D: D2 });
        pasarela(I.x + I.ux * (I.ap - 0.4), I.z + I.uz * (I.ap - 0.4), x - I.ux * (ap2 - 0.4), z - I.uz * (ap2 - 0.4));
        I.muelles = (I.muelles || []).concat([I.ang]);
        ocupa.marca(x - I.ux * (ap2 - 2.5), z - I.uz * (ap2 - 2.5), 3.4, 5.0, mirando(I.ux, I.uz));
        if (n === 'pm_hex_jardin') jardin(J);
        else if (azar() < 0.6) {
            ponEn(J, elige(azar, ['pm_grua_pluma_a', 'pm_grua_pluma_b', 'pm_grua_pluma_c']), x, z, mirando(I.ux, I.uz), 0.2, 0.3);
            relleno(J, ['pm_contenedor_naranja', 'pm_contenedor_gris', 'pm_cajas_a', 'pm_barriles'], entero(azar, 1, 3), 3.0, 0.5);
        } else {
            relleno(J, ['pm_paneles', 'pm_deposito', 'pm_generador'], entero(azar, 2, 3), 0.0, 0.5);
        }
    }

    function an2(p, t) {
        return N.anclas(p, t);
    }
}

/** Las piezas que flotan (barcos): el cliente las mece con las olas. */
function flota(n) {
    return FLOTA.test(n);
}

module.exports = { genera, TIPOS, ALLANADO, PISTA, LOCAL, CUBIERTA, R_CENTRAL, hexM, flota };
