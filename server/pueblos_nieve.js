'use strict';

// ============================================================
//  PUEBLOS DE LA NIEVE: EL GENERADOR
//
//  En los planetas helados (y en los puestos que caen en un casquete polar)
//  el puesto de carga es una BASE POLAR que sale de una semilla, al estilo de
//  las laminas del usuario: una plataforma circular en el centro, los
//  modulos capsula en arco mirando a la plataforma -cada uno con su pasarela
//  de rejilla-, el almacen con las bahias al este, el muelle de ranuras al
//  oeste, rocas de hielo enormes respaldando el arco, pinos nevados en
//  bosquetes, cupulas geodesicas unidas por tuneles de cristal y lo propio de
//  cada tipo (gruas, tanques, torres de radio...). Dos bases no se parecen.
//
//  Mismo contrato que pueblos.js (el del desierto, que es quien llama aqui
//  con `opciones.estilo === 'nieve'`): puro, determinista, y devuelve el
//  mismo plano -ranuras, bahias, terminal, pista, balizas, luces, vida,
//  suelos-, con el MISMO numero de ranuras y bahias que el tipo tenia.
//
//  EL GIRO. Aqui las piezas giran en cualquier angulo: `a` (radianes, N->E,
//  la misma cuenta que los cuartos de vuelta: a = r * PI/2) ademas de `r`
//  (el cuarto mas cercano, para quien no sepa de `a`). Las cajas solidas y
//  las anclas giran con la pieza (pueblos.js cajasDe/anclasDe). Los tramos de
//  tunel llevan ademas `inc`: cuanto suben (radianes) a lo largo de su z.
//
//  LAS PIEZAS son las de tools/blender_pueblo_nieve_kit.py (pn_*).
// ============================================================

const KIT = require('./pueblo_kits.js');

const PI = Math.PI;
// La plaza allanada: la plataforma (radio 20,5 con su escalon) y el arco de
// modulos caben dentro; las cupulas, las rocas y los pinos van sobre el relieve.
const ALLANADO = { radio: 44.0, talud: 26.0 };
const PISTA = { centro: [0, 0, 0], radio: 20 };
const BORDE_PAD = 20.6;       // donde acaba el escalon de la plataforma
const RADIO_MAX = 96.0;
const PASARELA = 3.0;         // largo de un tramo de pasarela (y de tunel)
const PUERTO_CUPULA = 7.65;   // del centro de una cupula a la boca de su tunel

const TIPOS = {
    colonia: { modulos: [4, 5], domos: [3, 4], cristal: ['pn_cupula_naranja', 'pn_cupula_amarilla'],
        sabor: { pn_paneles: [1, 2], pn_deposito: [1, 2], pn_generador: [1, 1], pn_oruga: [1, 1], pn_motos: [1, 1] } },
    puerto_industrial: { modulos: [3, 4], domos: [0, 2], cristal: ['pn_cupula_amarilla'],
        sabor: { pn_grua: [1, 2], pn_contenedor: [3, 5], pn_tanques: [0, 1], pn_deposito: [1, 2], pn_generador: [1, 2], pn_oruga: [1, 2], pn_rover: [0, 1] } },
    investigacion: { modulos: [3, 4], domos: [2, 3], cristal: ['pn_cupula_azul', 'pn_cupula_azul', 'pn_cupula_naranja'],
        sabor: { pn_torre_radio: [1, 1], pn_parabolica: [1, 2], pn_cupula_oct: [1, 1], pn_mastil: [1, 1], pn_rover: [1, 1], pn_motos: [0, 1] } },
    deposito: { modulos: [3, 3], domos: [0, 2], cristal: ['pn_cupula_naranja'],
        sabor: { pn_tanques: [2, 3], pn_deposito: [2, 3], pn_contenedor: [1, 2], pn_generador: [1, 2], pn_oruga: [1, 1] } },
    avanzado: { modulos: [2, 3], domos: [0, 1], cristal: ['pn_cupula_azul'],
        sabor: { pn_torre_radio: [1, 1], pn_parabolica: [1, 1], pn_cupula_oct: [1, 2], pn_paneles: [1, 2], pn_mastil: [1, 1], pn_motos: [1, 1] } },
};
// Modulos: forma -> peso
const MODULOS = { pn_modulo_a: 3, pn_modulo_b: 3, pn_modulo_c: 1.6, pn_modulo_a_g: 1.4, pn_modulo_b_g: 1.4 };
const LOCAL = /^pn_(cantina|tienda)$/;

// ------------------------------------------------------------
//  Utilidades
// ------------------------------------------------------------

function rng(semilla) {
    let s = (Math.floor(Math.abs(semilla)) >>> 0) ^ 0x5e1ce5;
    return () => {
        s = (s + 0x6d2b79f5) >>> 0;
        let t = s;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}
const entre = (azar, a, b) => a + (b - a) * azar();
const entero = (azar, a, b) => a + Math.floor(azar() * (b - a + 1));
const elige = (azar, l) => l[Math.floor(azar() * l.length)];
const r2 = (v) => Math.round(v * 100) / 100;
const r4 = (v) => Math.round(v * 10000) / 10000;

function eligePeso(azar, pesos) {
    const ks = Object.keys(pesos);
    let tot = 0;
    for (const k of ks) tot += pesos[k];
    let r = azar() * tot;
    for (const k of ks) {
        r -= pesos[k];
        if (r <= 0) return k;
    }
    return ks[ks.length - 1];
}

/** (x, z) girado `a` radianes N->E (a = PI/2 es un cuarto de vuelta, como rq). */
function rot(x, z, a) {
    const c = Math.cos(a), s = Math.sin(a);
    return [x * c - z * s, x * s + z * c];
}
/** El giro que deja el frente (-Z) de una pieza mirando hacia (dx, dz). */
const mirando = (dx, dz) => Math.atan2(dx, -dz);
/** El cuarto de vuelta mas cercano a un giro. */
const cuarto = (a) => ((Math.round(a / (PI / 2)) % 4) + 4) % 4;
const huellaDe = (n) => KIT.huellas[n] || [2, 2];

// ------------------------------------------------------------
//  Ocupacion: una rejilla de 1 m (los rectangulos van girados)
// ------------------------------------------------------------

class Ocupa {
    constructor() {
        this.N = 2 * Math.ceil(RADIO_MAX + 6);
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

    libre(x, z, w, d, a = 0, hol = 0, rmax = RADIO_MAX) {
        // las cuatro esquinas dentro del radio
        for (const [sx, sz] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
            const [ex, ez] = rot(sx * w / 2, sz * d / 2, a);
            if (Math.hypot(x + ex, z + ez) > rmax) return false;
        }
        return this._celdas(x, z, w, d, a, hol, (k) => (k < 0 ? true : this.c[k] === 0));
    }

    /** Un circulo (la plataforma). */
    marcaCirculo(x, z, r) {
        const h = this.N / 2;
        for (let i = Math.floor(x - r); i <= Math.ceil(x + r); i++) {
            for (let j = Math.floor(z - r); j <= Math.ceil(z + r); j++) {
                if (Math.hypot(i + 0.5 - x, j + 0.5 - z) <= r) this.c[(j + h) * this.N + (i + h)] = 1;
            }
        }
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

/**
 * El plano de una base polar. Mismas opciones que Pueblos.genera:
 * suelo(x, z), nRanuras, nBahias.
 */
function genera(semilla, tipo, opciones = {}) {
    const azar = rng(semilla);
    const suelo = opciones.suelo || (() => 0);
    const T = TIPOS[tipo] || TIPOS.colonia;
    const nRanuras = Math.max(1, opciones.nRanuras || 12);
    const nBahias = Math.max(1, Math.min(4, opciones.nBahias || 4));
    const ocupa = new Ocupa();
    const piezas = [];
    // pon: pieza con giro libre `a`
    const pon = (n, x, z, a = 0, extra = {}) => {
        const p = Object.assign({ n, x: r2(x), y: 0, z: r2(z), r: cuarto(a) }, extra);
        if (Math.abs(a - p.r * PI / 2) > 1e-4 && Math.abs(Math.abs(a - p.r * PI / 2) - 2 * PI) > 1e-4) p.a = r4(a);
        piezas.push(p);
        return p;
    };
    const ponSiCabe = (n, x, z, a = 0, hol = 0.6, extra = {}, rmax = RADIO_MAX) => {
        const [w, d] = huellaDe(n).map((v) => v * (extra.s || 1));
        if (!ocupa.libre(x, z, w, d, a, hol, rmax)) return null;
        ocupa.marca(x, z, w, d, a);
        return pon(n, x, z, a, extra);
    };

    // 1. LA PLATAFORMA
    pon('pn_pista', 0, 0, 0);
    ocupa.marcaCirculo(0, 0, BORDE_PAD + 0.6);

    // 2. EL MUELLE DE RANURAS al oeste, junto a la plataforma (con el numero pintado delante)
    const cols = Math.min(4, Math.ceil(Math.sqrt(nRanuras)));
    const filas = Math.ceil(nRanuras / cols);
    const mx0 = -24.0, mz0 = -(filas - 1) * 1.5;
    const ranuras = [];
    for (let k = 0; k < nRanuras; k++) {
        const i = k % cols, j = Math.floor(k / cols);
        const x = mx0 - i * 2.4, z = mz0 + j * 3.0;
        pon('pn_ranura', x, z, 0);
        ranuras.push({ n: k + 1, x, z });
        const txt = String(k + 1);
        for (let c = 0; c < txt.length; c++) {
            const dx = (c - (txt.length - 1) / 2) * 0.42;
            pon('pn_dig_' + txt[c], x + dx, z - 1.42, 0, { s: 0.55 });
        }
    }
    const mcx = mx0 - (cols - 1) * 1.2, mcz = mz0 + (filas - 1) * 1.5;
    ocupa.marca(mcx, mcz - 0.4, cols * 2.4 + 1.4, filas * 3.0 + 2.2, 0);

    // 3. LA TERMINAL entre la plataforma y el muelle, mirando a la plataforma
    const tAng = (196 + entre(azar, 0, 8)) * PI / 180;
    const tR = 23.2;
    const tx = Math.cos(tAng) * tR, tz = Math.sin(tAng) * tR;
    // (en cuarto de vuelta, mirando al este, a la plataforma: el piloto se planta derecho delante)
    const pTerm = pon('pn_terminal', tx, tz, PI / 2);
    ocupa.marca(tx, tz, 3.2, 3.6, PI / 2);

    // 4. EL ALMACEN al este, mirando a la plataforma, con las bahias delante
    const ax = 35.0, az = 0.0;
    pon('pn_almacen', ax, az, 3 * PI / 2);
    ocupa.marca(ax, az, 11.0, 23.0, 0);
    const bahias = [];
    for (let k = 0; k < nBahias; k++) {
        const kk = nBahias === 4 ? k : k + (4 - nBahias) / 2;
        const x = ax - 7.45, z = -(kk - 1.5) * 4.6;
        bahias.push(pon('pn_bahia', x, z, 3 * PI / 2));
    }
    ocupa.marca(ax - 7.45, 0, 5.6, 20.0, 0);

    // 5. EL ARCO DE MODULOS al norte (+Z), cada uno mirando a la plataforma con su pasarela.
    // La cantina y la tienda van en el arco de costado (la fachada larga a la plataforma).
    const nMod = entero(azar, T.modulos[0], T.modulos[1]);
    const items = [{ n: 'pn_cantina', local: true, rf: 24.0 }, { n: 'pn_tienda', local: true, rf: 23.2 }];
    for (let i = 0; i < nMod; i++) items.push({ n: eligePeso(azar, MODULOS), local: false, tramos: azar() < 0.4 ? 2 : 1 });
    // barajar, con la cantina y la tienda lejos de los extremos
    for (let i = items.length - 1; i > 0; i--) {
        const j = Math.floor(azar() * (i + 1));
        [items[i], items[j]] = [items[j], items[i]];
    }
    for (const it of items) {
        const [hw, hd] = huellaDe(it.n);
        if (it.local) {
            it.rc = it.rf + hd / 2;
            it.ang = (hw + 1.6) / it.rc;
        } else {
            it.L = hd - 1.0;
            it.rb = BORDE_PAD + PASARELA * it.tramos;      // donde acaba la pasarela (la boca de la puerta)
            it.rc = it.rb + 0.85 + it.L / 2;
            if (it.rc + it.L / 2 > ALLANADO.radio - 2.5) {
                it.tramos = 1;
                it.rb = BORDE_PAD + PASARELA;
                it.rc = it.rb + 0.85 + it.L / 2;
            }
            it.ang = (hw + entre(azar, 0.8, 2.2)) / it.rc;
        }
    }
    // Se coloca el arco; si la cantina o la tienda no caben, se quita un modulo y se repite
    // (todo pueblo tiene las dos).
    const casas = [];
    let total = 0;
    const fotoOcupa = ocupa.c.slice();
    const nPiezas = piezas.length;
    const giroArco = entre(azar, -0.08, 0.08);
    for (let vuelta = 0; vuelta < 8; vuelta++) {
        ocupa.c.set(fotoOcupa);
        piezas.length = nPiezas;
        casas.length = 0;
        total = items.reduce((s, it) => s + it.ang, 0);
        const MAX_ARCO = 150 * PI / 180;
        while (total > MAX_ARCO && items.some((it) => !it.local)) {
            const k = items.map((it) => !it.local).lastIndexOf(true);
            total -= items[k].ang;
            items.splice(k, 1);
        }
        let th = PI / 2 + total / 2 + giroArco;
        let falta = false;
        for (const it of items) {
            const c = th - it.ang / 2;
            th -= it.ang;
            const dx = Math.cos(c), dz = Math.sin(c);
            const a = mirando(-dx, -dz);
            const x = dx * it.rc, z = dz * it.rc;
            const [hw, hd] = huellaDe(it.n);
            if (!ocupa.libre(x, z, hw, hd, a, 0.1)) {
                if (it.local) falta = true;
                continue;
            }
            ocupa.marca(x, z, hw, hd, a);
            const p = pon(it.n, x, z, a);
            casas.push(p);
            if (it.local) {
                // nada delante de la puerta
                for (const an of (KIT.anclas[it.n] || {}).puerta || []) {
                    const [qx, qz] = rot(an[0], an[2] - 1.0, a);
                    ocupa.marca(x + qx, z + qz, 2.8, 3.4, a);
                }
                continue;
            }
            // la pasarela: tramos de 3 m del escalon de la plataforma a la boca de la puerta
            for (let k = 0; k < it.tramos; k++) {
                const rr = BORDE_PAD + PASARELA * (k + 0.5);
                const pp = pon('pn_pasarela', dx * rr, dz * rr, a);
                ocupa.marca(pp.x, pp.z, 2.3, 3.0, a);
            }
        }
        if (!falta || !items.some((it) => !it.local)) break;
        const k = items.map((it) => !it.local).lastIndexOf(true);
        items.splice(k, 1);
    }
    const huecosArco = casas.map((p) => Math.atan2(p.z, p.x));

    // 6. ROCAS DE HIELO respaldando el arco (y alguna suelta), y PINOS en bosquetes
    const rocas = ['pn_roca_b', 'pn_roca_d', 'pn_roca_a', 'pn_roca_c'];
    // (justo detras del arco, en el borde del allanado: las laminas las tienen pegadas a los modulos)
    for (let ang = PI / 2 + total / 2 + 0.3; ang > PI / 2 - total / 2 - 0.3; ang -= entre(azar, 0.16, 0.28)) {
        const rr = entre(azar, 45, 52);
        ponSiCabe(elige(azar, rocas.slice(0, 2)), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), -3.0);
    }
    // y dos mas grandes en las puntas del arco
    for (const s of [-1, 1]) {
        const ang = PI / 2 + s * (total / 2 + entre(azar, 0.25, 0.45)), rr = entre(azar, 40, 47);
        ponSiCabe('pn_roca_d', Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), -2.0);
    }
    for (let i = 0; i < entero(azar, 3, 6); i++) {
        const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 52, 90);
        ponSiCabe(elige(azar, rocas), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), 0.5);
    }

    // 7. LO PROPIO DEL TIPO
    // 7a. cupulas geodesicas encadenadas por tuneles de cristal
    const tuneles = [];
    // (si la cadena no cabe, se prueba con una cupula menos)
    let nDom = entero(azar, T.domos[0], T.domos[1]);
    let puestas = false;
    for (let intento = 0; nDom > 0 && !puestas && intento < 90; intento++) {
        if (intento > 0 && intento % 30 === 0) nDom--;
        if (nDom <= 0) break;
        {
            const ang = entre(azar, 200, 340) * PI / 180;
            const rr = entre(azar, 58, 72);
            const cx = Math.cos(ang) * rr, cz = Math.sin(ang) * rr;
            const a = mirando(-cx, -cz);
            const lado = azar() < 0.5 ? 1 : -1;
            const cadena = [];
            let px = cx, pz = cz;
            let ok = true;
            for (let k = 0; k < nDom; k++) {
                const n = elige(azar, T.cristal);
                const [hw, hd] = huellaDe(n);
                if (!ocupa.libre(px, pz, hw, hd, a, 0.5)) { ok = false; break; }
                cadena.push({ n, x: px, z: pz });
                const tramos = entero(azar, 2, 3);
                const D = 2 * PUERTO_CUPULA + PASARELA * tramos;
                const [ox, oz] = rot(lado * D, 0, a);
                cadena[cadena.length - 1].tramos = tramos;
                px += ox;
                pz += oz;
            }
            if (!ok || cadena.length < 1) continue;
            // los tuneles tampoco pueden pisar nada
            for (let k = 0; k + 1 < cadena.length; k++) {
                const A = cadena[k], B = cadena[k + 1];
                const mx = (A.x + B.x) / 2, mz = (A.z + B.z) / 2;
                if (!ocupa.libre(mx, mz, Math.hypot(B.x - A.x, B.z - A.z) - 2 * PUERTO_CUPULA, 3.4, a, 0.2)) ok = false;
            }
            if (!ok) continue;
            for (const c of cadena) {
                const [hw, hd] = huellaDe(c.n);
                ocupa.marca(c.x, c.z, hw, hd, a);
                c.p = pon(c.n, c.x, c.z, a);
            }
            for (let k = 0; k + 1 < cadena.length; k++) {
                const A = cadena[k], B = cadena[k + 1];
                const [ux, uz] = rot(lado, 0, a);
                const largo = Math.hypot(B.x - A.x, B.z - A.z) - 2 * PUERTO_CUPULA;
                const n = Math.round(largo / PASARELA);
                const tramo = [];
                for (let i = 0; i < n; i++) {
                    const d = PUERTO_CUPULA + PASARELA * (i + 0.5);
                    tramo.push(pon('pn_tunel', A.x + ux * d, A.z + uz * d, a - PI / 2 * lado));
                }
                ocupa.marca((A.x + B.x) / 2, (A.z + B.z) / 2, largo, 3.4, a);
                tuneles.push({ A: A.p, B: B.p, tramo, largo: largo + 2 * PUERTO_CUPULA });
            }
            puestas = true;
        }
    }
    // 7b. el resto del sabor, fuera del arco
    const fuera = (n, rMin, rMax, sur = false) => {
        for (let k = 0; k < 40; k++) {
            const ang = sur ? entre(azar, 195, 345) * PI / 180 : entre(azar, 0, 2 * PI);
            const rr = entre(azar, rMin, rMax);
            const x = Math.cos(ang) * rr, z = Math.sin(ang) * rr;
            const p = ponSiCabe(n, x, z, mirando(-x, -z) + (n.startsWith('pn_cupula') ? 0 : entre(azar, -0.6, 0.6)), 1.0);
            if (p) return p;
        }
        return null;
    };
    for (const [n, [a0, b0]] of Object.entries(T.sabor)) {
        const cuantos = entero(azar, a0, b0);
        for (let i = 0; i < cuantos; i++) {
            if (/oruga|rover|motos/.test(n)) fuera(n, 26, 40, true);
            else if (/contenedor|deposito|generador/.test(n)) fuera(n, 24, 42, true) || fuera(n, 46, 80);
            else fuera(n, 46, 88);
        }
    }

    // 8. ATREZZO de la plaza: cajas y bidones junto al muelle y el almacen, trineos, generador
    const plaza = (n, x, z, a) => ponSiCabe(n, x, z, a, 0.35, {}, ALLANADO.radio - 1);
    plaza('pn_trineo_cajas', -22.5, mcz + filas * 1.5 + 2.5, entre(azar, -0.4, 0.4));
    plaza('pn_trineo_vacio', 25.5, -14.5, PI / 2 + entre(azar, -0.3, 0.3));
    const sueltos = ['pn_cajas_a', 'pn_cajas_b', 'pn_cajas_c', 'pn_bidones', 'pn_cajas_b', 'pn_deposito', 'pn_generador'];
    for (let i = 0; i < 16; i++) {
        const ang = entre(azar, 150, 390) * PI / 180;
        const rr = entre(azar, 23, 40);
        plaza(elige(azar, sueltos), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI));
    }

    // 9. FAROLAS: balizas bajas en corro alrededor de la plataforma (donde no hay pasarela)
    // y a los lados del camino del sur; farolas altas junto al muelle y el almacen
    for (let k = 0; k < 18; k++) {
        const ang = (k + 0.5) * 2 * PI / 18;
        if (huecosArco.some((h) => Math.abs(((ang - h + 3 * PI) % (2 * PI)) - PI) < 0.09)) continue;
        plaza('pn_farola_baja', Math.cos(ang) * 21.6, Math.sin(ang) * 21.6, 0);
    }
    for (let rr = 26; rr < 46; rr += 4.5) {
        for (const s of [-1, 1]) ponSiCabe('pn_farola_baja', s * 2.2, -rr, 0, 0.2);
    }
    for (const [x, z] of [[-28, -9.5], [-28, 9.5], [27.5, -12.5], [27.5, 12.5]]) {
        plaza('pn_farola', x, z, mirando(-x, -z));
    }

    // 10. PINOS en bosquetes y CRISTALES sueltos (lo ultimo: rellenan lo que queda)
    const pinos = { pn_pino_a: 3, pn_pino_b: 2.5, pn_pino_c: 2, pn_pino_d: 1.4, pn_arbol_nieve: 0.8 };
    const nb = entero(azar, 6, 9);
    for (let b = 0; b < nb; b++) {
        const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 52, 84);
        const bx = Math.cos(ang) * rr, bz = Math.sin(ang) * rr;
        const n = entero(azar, 12, 24);
        for (let i = 0; i < n; i++) {
            const t = entre(azar, 0, 2 * PI), d = Math.sqrt(azar()) * entre(azar, 9, 17);
            const pn = eligePeso(azar, pinos);
            ponSiCabe(pn, bx + Math.cos(t) * d, bz + Math.sin(t) * d, entre(azar, 0, 2 * PI), -0.8);
        }
    }
    for (let i = 0; i < entero(azar, 16, 26); i++) {
        const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 44, 94);
        ponSiCabe(eligePeso(azar, pinos), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), -0.5);
    }
    for (let i = 0; i < entero(azar, 6, 11); i++) {
        const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 24, 80);
        ponSiCabe(elige(azar, ['pn_cristales_a', 'pn_cristales_a', 'pn_cristales_b']), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), 0.2);
    }

    // 11. ASENTAR cada pieza en el terreno, y los tuneles entre sus cupulas
    asienta(piezas, suelo);
    for (const t of tuneles) {
        const yA = t.A.y, yB = t.B.y;
        const inc = Math.atan2(yB - yA, t.largo);
        t.tramo.forEach((p, i) => {
            const f = (PUERTO_CUPULA + PASARELA * (i + 0.5)) / t.largo;
            p.y = r2(yA + (yB - yA) * f);
            if (Math.abs(inc) > 1e-3) p.inc = r4(inc);
        });
    }

    // 12. LO QUE USA EL JUEGO
    const an = (p, tipo) => anclas(p, tipo);
    const ta = an(pTerm, 'terminal')[0] || [pTerm.x, pTerm.y, pTerm.z];
    const tm = an(pTerm, 'mira')[0] || [pTerm.x, pTerm.y + 1.35, pTerm.z];
    const terminal = { pos: ta.slice(0, 3).map(r2), mira: tm.slice(0, 3).map(r2) };
    const ranurasOut = ranuras.map((q) => {
        const p = piezas.find((pp) => pp.n === 'pn_ranura' && pp.x === r2(q.x) && pp.z === r2(q.z));
        return { n: q.n, pos: [r2(q.x), r2((p ? p.y : 0) + 0.14), r2(q.z)] };
    });
    const bahiasOut = bahias.map((b, i) => ({ n: i + 1, centro: [b.x, b.y, b.z], ancho: 4.6, fondo: 4.0 }));
    const pPista = piezas[0];
    const pista = { centro: [0, r2(pPista.y), 0], radio: PISTA.radio };
    const balizas = an(pPista, 'baliza').map((a) => a.slice(0, 3).map(r2));
    const lucesBahia = bahias.map((b) => (an(b, 'luzbahia')[0] || [b.x, b.y + 2.5, b.z]).slice(0, 3).map(r2));
    const luces = [];
    const humos = [];
    for (const p of piezas) {
        for (const a of an(p, 'luz')) luces.push(a.map(r2));
        for (const a of an(p, 'humo')) humos.push(a.slice(0, 3).map(r2));
    }

    // La vida: el chatarrero tras su mostrador, rutas de paseo (el corro de la plataforma, el
    // camino del sur, de la plataforma a la cantina) y el trineo entre el muelle y el almacen.
    const puesteros = [];
    for (const p of piezas.filter((q) => q.n === 'pn_tienda')) {
        for (const a of an(p, 'puestero')) puesteros.push([r2(a[0]), r2(a[1]), r2(a[2]), p.r, r4(p.a !== undefined ? p.a : p.r * PI / 2)]);
    }
    const cota = (x, z) => r2(suelo(x, z));
    const ruta = (pts) => pts.map(([x, z]) => [r2(x), cota(x, z), r2(z)]);
    const corro = [];
    for (let k = 0; k <= 16; k++) {
        const t = PI * 0.15 + k * PI * 1.7 / 16;
        corro.push([Math.cos(t) * 22.6, Math.sin(t) * 22.6]);
    }
    const rutas = [ruta(corro), ruta([[0, -21.5], [0, -30], [0, -44]])];
    const cant = piezas.find((q) => q.n === 'pn_cantina');
    if (cant) {
        const pu = an(cant, 'puerta')[0];
        if (pu) rutas.push(ruta([[pu[0] * 0.82, pu[2] * 0.82], [pu[0], pu[2]]]));
    }
    const trineos = [{ n: 'pn_trineo_cajas', ruta: ruta([[mcx + 3.0, mcz + filas * 1.5 + 2.0], [-22.5, -10], [-12, -21], [0, -23.5], [12, -21], [24, -10], [26, 0], [24, 10], [22.6, 0]].concat([[12, -21], [0, -23.5], [-12, -21], [-22.5, -10]])) }];
    if (azar() < 0.5) trineos.push({ n: 'pn_trineo_vacio', ruta: ruta([[0, -22.5], [0, -42]]) });

    let radio = 0;
    for (const p of piezas) {
        const [hw, hd] = huellaDe(p.n);
        radio = Math.max(radio, Math.hypot(p.x, p.z) + Math.hypot(hw, hd) / 2);
    }

    // nieve pisada: el corro de la plataforma, el muelle, las bahias y el camino del sur
    const suelos = [];
    for (let k = 0; k < 18; k++) {
        const t = (k + 0.5) * 2 * PI / 18;
        suelos.push([r2(Math.cos(t) * 22.4), r2(Math.sin(t) * 22.4), 8.6, 3.6, r4(t + PI / 2)]);
    }
    suelos.push([r2(mcx), r2(mcz - 0.5), r2(cols * 2.4 + 4), r2(filas * 3 + 4)]);
    suelos.push([r2(ax - 7.45), 0, 7.0, 21.0]);
    suelos.push([0, -34, 5.0, 26.0]);
    for (const p of casas) {
        if (LOCAL.test(p.n)) {
            const pu = an(p, 'puerta')[0];
            // delante de la puerta, hacia la plataforma (nunca dentro de la sala: taparia el suelo)
            const g = p.a !== undefined ? p.a : p.r * PI / 2;
            if (pu) suelos.push([r2(pu[0] + Math.sin(g) * 1.6), r2(pu[2] - Math.cos(g) * 1.6), 3.2, 4.0, r4(g)]);
        }
    }

    return {
        semilla,
        tipo,
        estilo: 'nieve',
        radio: r2(radio),
        allanado: ALLANADO,
        piezas,
        ranuras: ranurasOut,
        bahias: bahiasOut,
        terminal,
        pista,
        balizas,
        lucesBahia,
        luces,
        humos,
        cables: [],
        vida: { puesteros, rutas, trineos },
        suelos,
    };
}

/** Las anclas de un tipo de una pieza puesta (con su giro libre), en el marco del pueblo. */
function anclas(p, tipo) {
    const out = [];
    const s = p.s || 1;
    const a = p.a !== undefined ? p.a : (p.r || 0) * PI / 2;
    for (const q of ((KIT.anclas[p.n] || {})[tipo]) || []) {
        const [x, z] = rot(q[0] * s, q[2] * s, a);
        const resto = q.slice(3);
        if (tipo === 'puerta' || tipo === 'puerto') resto[0] = (resto[0] + cuarto(a)) % 4;
        out.push([p.x + x, (p.y || 0) + q[1] * s, p.z + z, ...resto]);
    }
    return out;
}

/**
 * Pone cada pieza a la altura del terreno: las pintadas a ras; los arboles, las rocas y
 * los cristales hundidos (asoman del suelo); los edificios a la media de su huella con un
 * zocalo (`cim`) donde el terreno baja.
 */
function asienta(piezas, suelo) {
    for (const p of piezas) {
        if (p.n === 'pn_tunel') continue;
        const s = p.s || 1;
        const a = p.a !== undefined ? p.a : (p.r || 0) * PI / 2;
        const h = huellaDe(p.n).map((v) => v * s);
        // Las cuatro ESQUINAS de la huella: con el terreno v5 (surcos de erosion) el suelo
        // cambia lo bastante en medio metro de borde para dejar una esquina al aire.
        const pts = [[0, 0], [-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]].map(([fx, fz]) => {
            const [x, z] = rot(fx * h[0], fz * h[1], a);
            return suelo(p.x + x, p.z + z);
        });
        const g = pts.reduce((m, v) => m + v, 0) / pts.length;
        const bajo = Math.min(...pts);
        if (/^pn_(dig_|ranura|bahia|pista)/.test(p.n)) p.y = r2(g + 0.01);
        else if (/^pn_(pino|arbol)/.test(p.n)) p.y = r2(pts[0] - 0.3);
        else if (/^pn_roca/.test(p.n)) p.y = r2(bajo - 0.5);
        else if (/^pn_cristales/.test(p.n)) p.y = r2(pts[0] - 0.12);
        else if (LOCAL.test(p.n)) {
            // las que se visitan, a la cota mas alta de su huella: si no, el terreno asoma por el
            // suelo de la sala; donde baja, zocalo
            const alto = Math.max(...pts);
            p.y = r2(alto + 0.02);
            if (alto - bajo > 0.3) p.cim = r2(alto - bajo + 0.5);
        } else {
            p.y = r2(g - 0.08);
            // Zocalo para cualquier pieza que quede al aire, no solo los edificios: en una
            // ladera quebrada un panel o una antena flotaban 2,5 m (banco puestos.js).
            if (g - bajo > 0.3) p.cim = r2(g - bajo + 0.5);
        }
    }
}

module.exports = { genera, TIPOS, ALLANADO, PISTA, LOCAL, anclas, rot, Ocupa, rng, mirando, cuarto, eligePeso, RADIO_MAX };
