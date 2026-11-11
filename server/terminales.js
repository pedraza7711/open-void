'use strict';

// ============================================================
//  TERMINALES DE VIAJEROS: EL GENERADOR
//
//  En cada planeta, ademas de los pueblos de carga, hay dos o tres
//  TERMINALES de pasajeros (puestos.js `generaTerminales`): estaciones de
//  autobuses del espacio donde se toman y se dejan los viajeros (viajeros.js),
//  al estilo de seis laminas del usuario (03/11/2026). Cada una sale de una
//  semilla y son todas distintas:
//
//    - en medio, la PLATAFORMA DE ATERRIZAJE (octogonal o redonda, alzada
//      ALZA_PAD) con dos rampas;
//    - alrededor, un anillo de LOSAS HEXAGONALES con LOBULOS que salen hacia
//      fuera (el contorno cambia con la semilla) y algun parterre;
//    - en el borde, los EDIFICIOS mirando a la plataforma: el vestibulo (con
//      la terminal de los encargos), la taquilla, salas de espera acristaladas,
//      domos de cristal, marquesinas, modulos de servicio;
//    - en las losas, bancos, filas de asientos, maquinas de billetes, paneles
//      de salidas, hologramas, papeleras, farolas y macetas;
//    - un aparcamiento de AUTOBUSES en un lobulo, y fuera, la vegetacion del
//      bioma (`opciones.variante`): pradera (arboles redondos), bosque (pinos),
//      desierto (cactus), nieve (pinos nevados), exotico (setas y cipreses).
//    - en el MAR (variante 'mar'), la plataforma redonda del kit pm_ con
//      islas hexagonales alrededor unidas por pasarelas, y barcas.
//
//  LA VIDA: `vida.sentados` (sitios donde se sienta la gente que espera: los
//  bancos, las salas, los domos), `vida.rutas` (paseantes), `vida.trineos`
//  (los robots de servicio, que van y vienen por su ruta) y `pantallas`
//  (los carteles de salidas: el cliente los rellena con el tablon).
//
//  EL SUELO: la plaza entera se allana (ALLANADO) a la cota de la cara de
//  arriba de las losas (y = 0: las losas van ALTO_LOSA por debajo); la
//  plataforma lleva su propio allanado, ALZA_PAD mas alto (puestos.js).
//
//  Mismo contrato que los generadores de los pueblos (pueblos.js llama aqui
//  con `opciones.estilo === 'terminal'`); sin ranuras ni bahias (no hay
//  carga). Las piezas, de tools/blender_pueblo_terminal_kit.py (tp_) y de los
//  otros kits (la vegetacion y, en el mar, las islas y los barcos).
// ============================================================

const KIT = require('./pueblo_kits.js');
// Las piezas con sitios para sentarse al aire libre (fase 3 de pasajeros: salen de ahi al embarcar).
const FUERA = /^tp_(banco|asientos|marquesina)/;
const N = require('./pueblos_nieve.js');

const { rot, rng, mirando, cuarto, eligePeso } = N;
const PI = Math.PI;
const C30 = Math.cos(PI / 6);
const R_PAD = 22.0;                     // radio al vertice de la plataforma (el kit)
const ALZA_PAD = 0.3;                   // lo que sube sobre las losas (el kit)
const R_LOSA = 6.0;                     // radio al vertice de una losa (el kit)
const ALTO_LOSA = 0.22;                 // su cara de arriba (el kit)
const AP_LOSA = R_LOSA * C30;
// El terreno allanado queda esto por debajo de la cara de las losas (y la plataforma): a la misma cota
// el terreno las tapaba (se veia la arena por encima en el juego).
const HUNDE = 0.08;
const ALLANADO = { radio: 60, talud: 24 };
const PISTA = { radio: 18 };
const RADIO_MAX = 130;
const CUBIERTA = 2.2;                   // el mar: de la cubierta al agua (pueblos_mar.js)
const R_CENTRAL_MAR = 31.0;
const HEX_MAR = { pm_hex_g: 20.0, pm_hex_m: 16.5 };

// Lo que cambia con el bioma: las losas, los parterres y lo que crece.
const VARIANTES = {
    pradera: { losas: { tp_losa_gris: 6, tp_losa_blanca: 2 }, jardin: 'tp_losa_jardin', enJardin: ['tp_arbol_a', 'tp_arbol_b', 'tp_arbol_c'],
        fuera: { tp_arbol_a: 3, tp_arbol_b: 3, tp_arbol_c: 2, pt_arbusto_a: 3, pt_arbusto_b: 3, pt_roca_a: 1 }, densidad: 0.9 },
    bosque: { losas: { tp_losa_gris: 5, tp_losa_blanca: 3 }, jardin: 'tp_losa_jardin', enJardin: ['tp_arbol_b', 'pt_pino_c', 'pt_pino_d'],
        fuera: { pt_pino_a: 4, pt_pino_b: 4, pt_pino_c: 3, pt_pino_d: 3, pt_arbusto_a: 1 }, densidad: 1.6 },
    desierto: { losas: { tp_losa_arena: 5, tp_losa_blanca: 3 }, jardin: 'tp_losa_jardin_arena', enJardin: ['tp_cactus_a', 'tp_cactus_b', 'tp_cactus_c'],
        fuera: { tp_cactus_a: 3, tp_cactus_b: 3, tp_cactus_c: 2, pb_arbusto_a: 2, pb_arbusto_b: 2 }, densidad: 0.45 },
    nieve: { losas: { tp_losa_blanca: 5, tp_losa_gris: 3 }, jardin: 'tp_losa_jardin', enJardin: ['pn_pino_c', 'pn_pino_d', 'pn_arbol_nieve'],
        fuera: { pn_pino_a: 3, pn_pino_b: 3, pn_pino_c: 2, pn_arbol_nieve: 1, pn_roca_a: 1, pn_roca_b: 1 }, densidad: 0.9 },
    exotico: { losas: { tp_losa_gris: 5, tp_losa_blanca: 2 }, jardin: 'tp_losa_jardin', enJardin: ['pe_seta_cian', 'pe_seta_morada', 'pe_setas_a'],
        fuera: { pe_seta_cian: 2, pe_seta_verde: 2, pe_seta_morada: 2, pe_seta_roja: 1, pe_cipres_a: 2, pe_cipres_b: 2, pe_setas_b: 2, pe_planta_turquesa: 2 }, densidad: 0.8 },
};

// Los edificios que se reparten por el borde (el vestibulo y la taquilla, siempre).
const EDIFICIOS = { tp_sala_a: 3, tp_sala_b: 2, tp_sala_c: 2, tp_domo: 1.4, tp_domo_p: 1.2, tp_marquesina: 2, tp_marquesina_larga: 1.2, tp_modulo_a: 1, tp_modulo_b: 0.8 };
const ROBOTS = ['tp_robot', 'tp_robot_alto'];

const entre = (azar, a, b) => a + (b - a) * azar();
const entero = (azar, a, b) => a + Math.floor(azar() * (b - a + 1));
const elige = (azar, l) => l[Math.floor(azar() * l.length)];
const r2 = (v) => Math.round(v * 100) / 100;
const r4 = (v) => Math.round(v * 10000) / 10000;
const huellaDe = (n) => KIT.huellas[n] || [2, 2];
const hexM = (x, z) => Math.max(Math.abs(z), Math.abs(x * C30 + z * 0.5), Math.abs(x * C30 - z * 0.5));

/** Ocupacion en planta: la rejilla de 1 m de los pueblos del mar, con su radio. */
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

    marcaCirculo(x, z, r) {
        const h = this.N / 2;
        for (let i = Math.floor(x - r); i <= Math.ceil(x + r); i++) {
            for (let j = Math.floor(z - r); j <= Math.ceil(z + r); j++) {
                if (Math.hypot(i + 0.5 - x, j + 0.5 - z) <= r) this.c[(j + h) * this.N + (i + h)] = 1;
            }
        }
    }
}

/**
 * El plano de una terminal. `opciones`: variante ('pradera' | 'bosque' | 'desierto' | 'nieve' |
 * 'exotico' | 'mar'), suelo(x, z) (la cota del terreno con el allanado, en tierra) y radioCubierta
 * (en el mar, la cascara del suelo: ver pueblos_mar.js).
 */
function genera(semilla, tipo, opciones = {}) {
    if (opciones.variante === 'mar') return generaMar(semilla, opciones);
    const azar = rng(semilla ^ 0x7e2a1);
    const V = VARIANTES[opciones.variante] || VARIANTES.pradera;
    const suelo = opciones.suelo || (() => 0);
    const ocupa = new Ocupa();
    const piezas = [];
    const pon = (n, x, z, a = 0, extra = {}) => {
        const p = Object.assign({ n, x: r2(x), y: 0, z: r2(z), r: cuarto(a) }, extra);
        const resto = ((a - p.r * PI / 2) % (2 * PI) + 2 * PI) % (2 * PI);
        if (resto > 1e-4 && 2 * PI - resto > 1e-4) p.a = r4(a);
        piezas.push(p);
        return p;
    };
    const ponLibre = (n, x, z, a, hol = 0.4, extra = {}) => {
        const [w, d] = huellaDe(n);
        if (!ocupa.libre(x, z, w, d, a, hol)) return null;
        ocupa.marca(x, z, w, d, a);
        return pon(n, x, z, a, extra);
    };

    // 1. LA PLATAFORMA, girada un cuarto o no (las rampas, en sus huecos de +X y -X)
    const redonda = azar() < 0.4;
    const q = azar() < 0.5 ? 0 : 1;
    const pPad = pon(redonda ? 'tp_pad_redondo' : 'tp_pad_oct', 0, 0, q * PI / 2);
    const apPad = redonda ? R_PAD : R_PAD * Math.cos(PI / 8);
    ocupa.marcaCirculo(0, 0, R_PAD + 0.6);
    const rampas = [];
    for (const s of [-1, 1]) {
        const [ux, uz] = rot(s, 0, q * PI / 2);
        const d = apPad + 2.6;
        // la rampa sube hacia -Z de la pieza: mirando a la plataforma
        rampas.push(pon('tp_rampa', ux * d, uz * d, mirando(-ux, -uz), { y: -ALTO_LOSA }));
        ocupa.marca(ux * (d + 1.5), uz * (d + 1.5), 4.2, 9.0, mirando(-ux, -uz));
    }

    // 2. EL BORDE: radio de las losas segun el angulo, con 3-5 lobulos
    const nl = entero(azar, 3, 5);
    const lobulos = [];
    const base = entre(azar, 0, 2 * PI);
    for (let k = 0; k < nl; k++) lobulos.push({ t: base + k * 2 * PI / nl + entre(azar, -0.3, 0.3), ancho: entre(azar, 0.28, 0.5), sale: entre(azar, 8, 16) });
    // El aparcamiento de autobuses: el lobulo mas grande
    const bus = lobulos.reduce((m, l) => (l.sale > m.sale ? l : m), lobulos[0]);
    bus.sale = Math.max(bus.sale, 15);
    const dang = (a, b) => Math.abs(((a - b) % (2 * PI) + 3 * PI) % (2 * PI) - PI);
    const R_ANILLO = entre(azar, 35, 39);
    const borde = (t) => {
        let r = R_ANILLO;
        for (const l of lobulos) {
            const d = dang(t, l.t);
            if (d < l.ancho) r = Math.max(r, R_ANILLO + l.sale * Math.cos(d / l.ancho * PI / 2));
        }
        return Math.min(r, ALLANADO.radio - 3);
    };

    // 3. LAS LOSAS: el panal (un vertice en +X) dentro del borde
    const losas = [];
    const acento = elige(azar, ['nada', 'anillo', 'salteadas', 'estrella']);
    const nq = Math.ceil(ALLANADO.radio / (1.5 * R_LOSA)) + 1;
    for (let i = -nq; i <= nq; i++) {
        for (let j = -nq * 2; j <= nq * 2; j++) {
            const x = 1.5 * R_LOSA * i;
            const z = Math.sqrt(3) * R_LOSA * (j + i / 2);
            const d = Math.hypot(x, z);
            if (d < apPad - AP_LOSA * 0.6) continue;           // bajo la plataforma no hace falta
            const t = Math.atan2(z, x);
            if (d > borde(t)) continue;
            losas.push({ x, z, d, t });
        }
    }
    const tipoLosa = (L) => {
        if (acento === 'anillo' && Math.abs(L.d - (apPad + 8.5)) < 3.2) return 'tp_losa_naranja';
        if (acento === 'estrella' && L.d < apPad + 14 && Math.abs(((L.t * 6 / PI) % 2 + 2) % 2 - 1) < 0.18) return 'tp_losa_naranja';
        if (acento === 'salteadas' && azar() < 0.1) return 'tp_losa_naranja';
        return eligePeso(azar, V.losas);
    };

    // 4. LOS EDIFICIOS en el borde de dentro de los lobulos, mirando a la plataforma. El
    // vestibulo y la taquilla primero; los demas al azar hasta llenar el arco (menos los huecos
    // de las rampas y el del aparcamiento).
    const lista = ['tp_vestibulo', 'tp_taquilla'];
    const extra = entero(azar, 6, 9);
    for (let k = 0; k < extra; k++) lista.push(eligePeso(azar, EDIFICIOS));
    if (azar() < 0.3) lista[0] = 'tp_vestibulo_b';
    const vedados = [bus.t].concat([0, PI].map((a) => a + q * PI / 2));
    const edificios = [];
    let ang = entre(azar, 0, 2 * PI);
    const fin = ang + 2 * PI;
    for (const n of lista) {
        const [w, d] = huellaDe(n);
        // el angulo que ocupa a ese radio (por la fachada, el lado de la plataforma)
        // la fachada, en el borde del anillo de losas (lo de detras queda en la hierba allanada)
        const rf = R_ANILLO - 2.0;
        const Rb = rf + d / 2;
        let puesto = null;
        for (let intento = 0; intento < 60 && !puesto && ang < fin; intento++) {
            const half = Math.atan2(w / 2 + 1.2, rf);
            const c = ang + half;
            if (vedados.some((v) => dang(c, v) < half + (v === bus.t ? 0.32 : 0.16))) {
                ang += 0.06;
                continue;
            }
            const x = Math.cos(c) * Rb, z = Math.sin(c) * Rb;
            const a = mirando(-x, -z);
            puesto = ponLibre(n, x, z, a, 0.5);
            if (puesto) {
                edificios.push(puesto);
                ang = c + half + entre(azar, 0.02, 0.12);
            } else ang += 0.06;
        }
    }
    // delante de cada puerta, libre
    for (const p of edificios) {
        for (const pu of N.anclas(p, 'puerta')) ocupa.marca(pu[0], pu[2], 2.6, 2.6, 0);
    }

    // la terminal de encargos (el pupitre del kit), delante del vestibulo y a un lado de la entrada
    let pTerm = null;
    if (vestibuloDe(edificios)) {
        const v = vestibuloDe(edificios);
        const g = v.a !== undefined ? v.a : v.r * PI / 2;
        const [lx, lz] = rot(5.2, -huellaDe(v.n)[1] / 2 + 0.2, g);
        pTerm = ponLibre('tp_terminal', v.x + lx, v.z + lz, g, 0.2);
    }

    // 5. EL APARCAMIENTO: autobuses aparcados en batería en el lobulo grande
    const nb = entero(azar, 1, 3);
    for (let k = 0; k < nb; k++) {
        const t = bus.t + (k - (nb - 1) / 2) * 0.075;
        const rr = R_ANILLO + bus.sale - 9.0;
        const x = Math.cos(t) * rr, z = Math.sin(t) * rr;
        // con el morro hacia fuera (marcha atras al anden)
        ponLibre(azar() < 0.65 ? 'tp_bus' : 'tp_bus_gris', x, z, mirando(x, z), 0.4);
    }
    // la marquesina del anden de los autobuses, del lado de dentro
    {
        const rr = R_ANILLO + bus.sale - 18.5;
        const x = Math.cos(bus.t) * rr, z = Math.sin(bus.t) * rr;
        ponLibre('tp_marquesina_larga', x, z, mirando(x, z), 0.4);
    }

    // 6. EL ATREZZO en las losas: delante de los edificios, bancos y maquinas; por el paseo,
    // farolas, paneles, hologramas, papeleras y macetas
    const vestibulo = edificios.find((p) => /^tp_vestibulo/.test(p.n));
    const taquilla = edificios.find((p) => p.n === 'tp_taquilla');
    if (taquilla) {
        const g = taquilla.a !== undefined ? taquilla.a : taquilla.r * PI / 2;
        for (const s of [-1, 1]) {
            const [lx, lz] = rot(s * (huellaDe('tp_taquilla')[0] / 2 + 0.7), -1.0, g);
            ponLibre('tp_maquina', taquilla.x + lx, taquilla.z + lz, g, 0.1);
        }
    }
    const paseo = (rr, n, lista2, hol = 0.4, salto = 0.0) => {
        for (let k = 0; k < n; k++) {
            const t = salto + k * 2 * PI / n + entre(azar, -0.05, 0.05);
            const x = Math.cos(t) * rr, z = Math.sin(t) * rr;
            const nm = elige(azar, lista2);
            const a = /farola|holo|panel/.test(nm) ? mirando(-x, -z) : mirando(-x, -z) + (azar() < 0.5 ? 0 : PI);
            ponLibre(nm, x, z, a, hol);
        }
    };
    paseo(apPad + 3.2, entero(azar, 10, 16), ['tp_farola', 'tp_baliza', 'tp_baliza'], 0.3, entre(azar, 0, 1));
    // bancos y asientos en corro, de espaldas al paseo de dentro (mirando a la plataforma)
    for (let k = 0; k < entero(azar, 8, 14); k++) {
        const t = entre(azar, 0, 2 * PI), rr = entre(azar, apPad + 7, R_ANILLO - 10);
        const x = Math.cos(t) * rr, z = Math.sin(t) * rr;
        const nm = azar() < 0.6 ? 'tp_banco' : 'tp_asientos';
        const p = ponLibre(nm, x, z, mirando(-x, -z), 0.8);
        if (p && azar() < 0.6) {
            const g = p.a !== undefined ? p.a : p.r * PI / 2;
            const [lx, lz] = rot(huellaDe(nm)[0] / 2 + 0.6, 0, g);
            ponLibre(azar() < 0.5 ? 'tp_papelera' : 'tp_maceta', x + lx, z + lz, g, 0.1);
        }
    }
    for (let k = 0; k < entero(azar, 2, 5); k++) {
        const t = entre(azar, 0, 2 * PI), rr = entre(azar, apPad + 6, R_ANILLO - 9);
        const x = Math.cos(t) * rr, z = Math.sin(t) * rr;
        ponLibre(azar() < 0.55 ? 'tp_panel' : 'tp_holo', x, z, mirando(x, z) + PI, 0.8);
    }
    if (vestibulo) {
        const g = vestibulo.a !== undefined ? vestibulo.a : vestibulo.r * PI / 2;
        for (const s of [-1, 1]) {
            const [lx, lz] = rot(s * 6.5, -huellaDe(vestibulo.n)[1] / 2 - 2.5, g);
            ponLibre(s < 0 ? 'tp_panel' : 'tp_holo', vestibulo.x + lx, vestibulo.z + lz, g, 0.3);
        }
    }

    // 7. LAS LOSAS, ya con lo de encima: las que caen bajo nada y en los lobulos, a veces
    // parterres con su arbol (del bioma)
    for (const L of losas) {
        const libre = ocupa.libre(L.x, L.z, AP_LOSA * 1.6, AP_LOSA * 1.6, 0, 0);
        if (libre && azar() < (L.d > R_ANILLO - 6 ? 0.3 : 0.08)) {
            pon(V.jardin, L.x, L.z, 0, { y: -ALTO_LOSA });
            ocupa.marca(L.x, L.z, AP_LOSA * 1.7, AP_LOSA * 1.7, 0);
            const arbol = elige(azar, V.enJardin);
            pon(arbol, L.x, L.z, entre(azar, 0, 2 * PI), { y: 0.3, a: r4(entre(azar, 0, 2 * PI)) });
            continue;
        }
        pon(tipoLosa(L), L.x, L.z, 0, { y: -ALTO_LOSA });
    }

    // 8. FUERA: lo que crece en el bioma, sobre el terreno, lejos del aparcamiento
    const nf = Math.round(60 * V.densidad);
    let crecen = 0;
    for (let k = 0; k < nf * 3 && crecen < nf; k++) {
        const t = entre(azar, 0, 2 * PI);
        if (dang(t, bus.t) < 0.4) continue;
        const rr = borde(t) + entre(azar, 4, 26 + 20 * V.densidad);
        if (rr > RADIO_MAX - 4) continue;
        const x = Math.cos(t) * rr, z = Math.sin(t) * rr;
        const nm = eligePeso(azar, V.fuera);
        const p = ponLibre(nm, x, z, entre(azar, 0, 2 * PI), 1.0);
        if (p) {
            p.y = r2(suelo(x, z) - (/roca/.test(nm) ? 0.4 : 0.2));
            crecen++;
        }
    }

    // 9. LA VIDA
    const sentados = [];
    const pantallas = [];
    const luces = [];
    for (const p of piezas) {
        const g = p.a !== undefined ? p.a : (p.r || 0) * PI / 2;
        // (el quinto: 1 si es al aire libre -bancos, asientos, marquesinas-, de donde salen los que embarcan andando)
        for (const s of N.anclas(p, 'sentado')) sentados.push([r2(s[0]), r2(s[1]), r2(s[2]), r4(g + (s[3] || 0)), FUERA.test(p.n) ? 1 : 0]);
        for (const s of N.anclas(p, 'pantalla')) pantallas.push([r2(s[0]), r2(s[1]), r2(s[2]), r2(s[3]), r2(s[4]), r4(g + (s[5] || 0) * PI / 2)]);
        for (const s of N.anclas(p, 'luz')) luces.push(s.slice(0, 3).map(r2).concat(s.slice(3).map(r2)));
    }
    const P = (x, z) => [r2(x), 0, r2(z)];
    const corro = (rr, n = 24) => Array.from({ length: n + 1 }, (_, k) => P(Math.cos(k * 2 * PI / n) * rr, Math.sin(k * 2 * PI / n) * rr));
    const rutas = [corro(apPad + 5.0), corro(R_ANILLO - 8.5, 28)];
    for (const p of edificios) {
        const pu = N.anclas(p, 'puerta')[0];
        if (pu) rutas.push([P(pu[0], pu[2]), P(pu[0] * 0.8, pu[2] * 0.8), P(pu[0] * (apPad + 5) / Math.hypot(pu[0], pu[2]), pu[2] * (apPad + 5) / Math.hypot(pu[0], pu[2]))]);
    }
    const trineos = [];
    for (let k = 0; k < entero(azar, 1, 3); k++) {
        const rr = entre(azar, apPad + 4.5, R_ANILLO - 9);
        const t0 = entre(azar, 0, 2 * PI), arco = entre(azar, 1.2, 3.0);
        const pts = [];
        for (let i = 0; i <= 10; i++) pts.push(P(Math.cos(t0 + arco * i / 10) * rr, Math.sin(t0 + arco * i / 10) * rr));
        trineos.push({ n: elige(azar, ROBOTS), ruta: pts.concat(pts.slice(0, -1).reverse()) });
    }

    const conT = pTerm || vestibulo;
    const tA = conT ? N.anclas(conT, 'terminal')[0] : [0, 0, -R_ANILLO + 8];
    const tM = conT ? N.anclas(conT, 'mira')[0] : [0, 1.4, -R_ANILLO + 7];
    let radio = 0;
    for (const p of piezas) {
        const [hw, hd] = huellaDe(p.n);
        radio = Math.max(radio, Math.hypot(p.x, p.z) + Math.hypot(hw, hd) / 2);
    }
    return {
        semilla,
        tipo: 'terminal',
        estilo: 'terminal',
        variante: opciones.variante || 'pradera',
        radio: r2(radio),
        allanado: ALLANADO,
        alzaPista: ALZA_PAD,
        radioPista: r2(apPad - 0.5),
        piezas,
        ranuras: [],
        bahias: [],
        terminal: { pos: [r2(tA[0]), r2(tA[1] - 0.1), r2(tA[2])], mira: [r2(tM[0]), r2(tM[1]), r2(tM[2])] },
        pista: { centro: [0, ALZA_PAD, 0], radio: PISTA.radio },
        balizas: N.anclas(pPad, 'baliza').map((b) => b.slice(0, 3).map(r2)),
        lucesBahia: [],
        luces,
        humos: [],
        cables: [],
        pantallas,
        vida: { puesteros: [], rutas, trineos, sentados },
        suelos: [],
    };
}

/**
 * La terminal del MAR: la plataforma redonda del kit pm_ en medio, cuatro a seis islas
 * hexagonales alrededor (en las caras de un panal, como los asentamientos del mar) unidas por
 * pasarelas, con los edificios de la terminal y las barcas.
 */
function generaMar(semilla, opciones) {
    const azar = rng(semilla ^ 0x51ea7);
    const ocupa = new Ocupa();
    const piezas = [];
    const plataformas = [];
    const pon = (n, x, z, a = 0, extra = {}) => {
        const p = Object.assign({ n, x: r2(x), y: 0, z: r2(z), r: cuarto(a) }, extra);
        const resto = ((a - p.r * PI / 2) % (2 * PI) + 2 * PI) % (2 * PI);
        if (resto > 1e-4 && 2 * PI - resto > 1e-4) p.a = r4(a);
        piezas.push(p);
        return p;
    };
    const dentro = (I, x, z, w, d, a, margen) => [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]].every(([fx, fz]) => {
        const [ex, ez] = rot(fx * w, fz * d, a);
        return hexM(x + ex - I.x, z + ez - I.z) <= I.ap - margen;
    });
    const ponEn = (I, n, x, z, a, hol = 0.4, margen = 1.0) => {
        const [w, d] = huellaDe(n);
        if (!dentro(I, x, z, w, d, a, margen) || !ocupa.libre(x, z, w, d, a, hol)) return null;
        ocupa.marca(x, z, w, d, a);
        return pon(n, x, z, a);
    };
    const enAgua = (x, z, w, d, a) => [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5], [0, 0]].every(([fx, fz]) => {
        const [ex, ez] = rot(fx * w, fz * d, a);
        const px = x + ex, pz = z + ez;
        if (Math.hypot(px, pz) > RADIO_MAX - 6) return false;
        return plataformas.every((pl) => (pl.forma === 'circulo' ? Math.hypot(px - pl.x, pz - pl.z) > pl.R + 1.2 : hexM(px - pl.x, pz - pl.z) > pl.ap + 1.2));
    }) && ocupa.libre(x, z, w, d, a, 0.6);

    plataformas.push({ forma: 'circulo', x: 0, z: 0, R: R_CENTRAL_MAR });
    const pPad = pon('pm_central', 0, 0, 0);
    ocupa.marcaCirculo(0, 0, R_CENTRAL_MAR + 0.5);
    const estilo = azar() < 0.5 ? 'pm_pasarela' : 'pm_pasarela_metal';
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
            pon(l > 2 ? estilo + '_6' : estilo, x0 + dx * t, z0 + dz * t, a);
            t += l * f / 2;
        }
        ocupa.marca((x0 + x1) / 2, (z0 + z1) / 2, 3.0, L, a);
    };

    // las islas: cuatro a seis de las seis caras; la del vestibulo, siempre
    const nI = entero(azar, 4, 6);
    const ks = [0, 1, 2, 3, 4, 5].sort(() => azar() - 0.5).slice(0, nI);
    const islas = [];
    ks.forEach((k, i) => {
        const n = i < 3 || azar() < 0.6 ? 'pm_hex_g' : 'pm_hex_m';
        const R = HEX_MAR[n], ap = R * C30;
        const ang = (30 + 60 * k) * PI / 180;
        const D = R_CENTRAL_MAR + 2 * entero(azar, 3, 4) + ap;
        const ux = Math.cos(ang), uz = Math.sin(ang);
        const I = { n, x: ux * D, z: uz * D, R, ap, ux, uz, ang, forma: 'hex' };
        islas.push(I);
        plataformas.push(I);
        pon(n, I.x, I.z, 0);
        pasarela(ux * (R_CENTRAL_MAR - 0.6), uz * (R_CENTRAL_MAR - 0.6), ux * (D - ap + 0.4), uz * (D - ap + 0.4));
        ocupa.marca(ux * (D - ap + 3.0), uz * (D - ap + 3.0), 3.4, 6.0, mirando(ux, uz));
        // barandillas en las tres caras de fuera (la de la pasarela y sus vecinas, abiertas)
        for (const df of [-60, 0, 60]) {
            const f = ang + df * PI / 180;
            const fx = Math.cos(f), fz = Math.sin(f);
            pon(n === 'pm_hex_g' ? 'pm_baranda_g' : 'pm_baranda_m', I.x + fx * (ap - 0.45), I.z + fz * (ap - 0.45), mirando(fx, fz));
        }
    });
    // pasarelas entre islas vecinas
    for (let i = 0; i < islas.length; i++) {
        for (let j = i + 1; j < islas.length; j++) {
            const A = islas[i], B = islas[j];
            const L = Math.hypot(B.x - A.x, B.z - A.z);
            if (L > A.ap + B.ap + 14 || azar() < 0.4) continue;
            const ux = (B.x - A.x) / L, uz = (B.z - A.z) / L;
            pasarela(A.x + ux * (A.ap - 0.4), A.z + uz * (A.ap - 0.4), B.x - ux * (B.ap - 0.4), B.z - uz * (B.ap - 0.4));
        }
    }
    // los edificios: en cada isla uno grande mirando al centro, y alrededor lo pequeño
    const lista = ['tp_vestibulo_b', 'tp_taquilla'];
    while (lista.length < islas.length) lista.push(eligePeso(azar, { tp_sala_a: 3, tp_sala_b: 2, tp_domo: 2, tp_sala_c: 2 }));
    const edificios = [];
    islas.forEach((I, i) => {
        const n = lista[i];
        const [w, d] = huellaDe(n);
        const rr = Math.min(I.ap - d / 2 - 1.0, 4.0);
        const x = I.x + I.ux * rr, z = I.z + I.uz * rr;
        const a = mirando(-I.ux, -I.uz);
        const p = ponEn(I, n, x, z, a, 0.4, 0.4);
        if (p) {
            edificios.push(p);
            for (const pu of N.anclas(p, 'puerta')) ocupa.marca(pu[0], pu[2], 2.6, 3.2, 0);
        }
        // a los lados, una marquesina, un domo pequeño o una sala; bancos, farolas y maceteros
        for (const lado of [1, -1]) {
            if (azar() < 0.25) continue;
            const t = I.ang + lado * entre(azar, 0.85, 1.2);
            const nm = eligePeso(azar, { tp_marquesina: 3, tp_domo_p: 2, tp_sala_c: 1.5, tp_asientos: 1 });
            ponEn(I, nm, I.x + Math.cos(t) * (I.ap * 0.5), I.z + Math.sin(t) * (I.ap * 0.5), mirando(-Math.cos(t), -Math.sin(t)), 0.4, 0.5);
        }
        for (let k = 0; k < 16; k++) {
            const tt = entre(azar, 0, 2 * PI), r = entre(azar, 2, I.ap - 2.5);
            const nm = elige(azar, ['tp_banco', 'tp_banco', 'tp_maceta', 'tp_papelera', 'tp_farola', 'tp_holo', 'tp_panel']);
            const xx = I.x + Math.cos(tt) * r, zz = I.z + Math.sin(tt) * r;
            ponEn(I, nm, xx, zz, mirando(-xx, -zz), 0.6, 0.6);
        }
    });
    // barcas alrededor de las islas
    for (const I of islas) {
        for (let k = 0; k < 3; k++) {
            if (azar() < 0.45) continue;
            const t = I.ang + entre(azar, -0.8, 0.8);
            const r = I.ap + entre(azar, 4, 9);
            const x = I.x + Math.cos(t) * r, z = I.z + Math.sin(t) * r;
            const nm = elige(azar, ['pm_barca_a', 'pm_barca_b', 'pm_lancha', 'pm_lancha_cabina']);
            const [w, d] = huellaDe(nm);
            const a = entre(azar, 0, 2 * PI);
            if (enAgua(x, z, w, d, a)) {
                ocupa.marca(x, z, w, d, a);
                pon(nm, x, z, a, { y: -CUBIERTA });
            }
        }
    }

    const sentados = [];
    const pantallas = [];
    const luces = [];
    for (const p of piezas) {
        const g = p.a !== undefined ? p.a : (p.r || 0) * PI / 2;
        // (el quinto: 1 si es al aire libre -bancos, asientos, marquesinas-, de donde salen los que embarcan andando)
        for (const s of N.anclas(p, 'sentado')) sentados.push([r2(s[0]), r2(s[1]), r2(s[2]), r4(g + (s[3] || 0)), FUERA.test(p.n) ? 1 : 0]);
        for (const s of N.anclas(p, 'pantalla')) pantallas.push([r2(s[0]), r2(s[1]), r2(s[2]), r2(s[3]), r2(s[4]), r4(g + (s[5] || 0) * PI / 2)]);
        for (const s of N.anclas(p, 'luz')) luces.push(s.slice(0, 3).map(r2).concat(s.slice(3).map(r2)));
    }
    const P = (x, y, z) => [r2(x), r2(y), r2(z)];
    const rutas = [Array.from({ length: 25 }, (_, k) => P(Math.cos(k * PI / 12) * 25, 0, Math.sin(k * PI / 12) * 25))];
    for (const I of islas) rutas.push([P(I.ux * 26, 0, I.uz * 26), P(I.ux * (I.ap + R_CENTRAL_MAR), 0, I.uz * (I.ap + R_CENTRAL_MAR)), P(I.x, 0, I.z)]);
    const barcos = [];
    for (let i = 0; i < entero(azar, 1, 2); i++) {
        const t = (60 * entero(azar, 0, 5)) * PI / 180;
        const c = Math.cos(t), s = Math.sin(t);
        barcos.push({ n: azar() < 0.5 ? 'pm_lancha' : 'pm_lancha_cabina', ruta: [38, 70, 110, 70, 38].map((d) => P(c * d, -CUBIERTA, s * d)) });
    }
    const trineos = [];
    const isla0 = islas[0];
    if (isla0) {
        const pts = [];
        for (let i = 0; i <= 8; i++) pts.push(P(Math.cos(i * PI / 4) * 24, 0, Math.sin(i * PI / 4) * 24));
        trineos.push({ n: elige(azar, ROBOTS), ruta: pts });
    }
    const vest = edificios.find((p) => /^tp_vestibulo/.test(p.n));
    let pTermM = null;
    if (vest) {
        const g = vest.a !== undefined ? vest.a : vest.r * PI / 2;
        const I = islas[edificios.indexOf(vest)] || islas[0];
        for (const dx of [5.2, -5.2, 3.0]) {
            const [lx, lz] = rot(dx, -huellaDe(vest.n)[1] / 2 + 0.2, g);
            pTermM = ponEn(I, 'tp_terminal', vest.x + lx, vest.z + lz, g, 0.2, 0.3);
            if (pTermM) break;
        }
    }
    const Rc = opciones.radioCubierta || 0;
    const cae = (x, z) => (Rc ? (x * x + z * z) / (2 * Rc) : 0);
    const conT = pTermM || vest;
    const tA = conT ? N.anclas(conT, 'terminal')[0] : [0, 0, -25];
    const tM = conT ? N.anclas(conT, 'mira')[0] : [0, 1.4, -26];
    let radio = 0;
    for (const p of piezas) {
        const [hw, hd] = huellaDe(p.n);
        radio = Math.max(radio, Math.hypot(p.x, p.z) + Math.hypot(hw, hd) / 2);
    }
    return {
        semilla,
        tipo: 'terminal',
        estilo: 'terminal',
        variante: 'mar',
        cubierta: CUBIERTA,
        radio: r2(radio),
        allanado: { radio: R_CENTRAL_MAR - 0.4, talud: 0.4 },
        plataformas: plataformas.map((pl) => (pl.forma === 'circulo'
            ? { forma: 'circulo', x: r2(pl.x), z: r2(pl.z), r: r2(pl.R) }
            : { forma: 'hex', x: r2(pl.x), z: r2(pl.z), r: r2(pl.ap) })),
        piezas,
        ranuras: [],
        bahias: [],
        terminal: { pos: P(tA[0], tA[1] - 0.1 - cae(tA[0], tA[2]), tA[2]), mira: P(tM[0], tM[1], tM[2]) },
        pista: { centro: [0, 0, 0], radio: 18 },
        balizas: N.anclas(pPad, 'baliza').map((b) => b.slice(0, 3).map(r2)),
        lucesBahia: [],
        luces,
        humos: [],
        cables: [],
        pantallas,
        vida: { puesteros: [], rutas, trineos, sentados, barcos, drones: [] },
        suelos: [],
    };
}

const vestibuloDe = (l) => l.find((p) => /^tp_vestibulo/.test(p.n));

/** El bioma de una terminal en tierra a partir del estilo de pueblo del sitio y una semilla. */
function varianteDe(estilo, h) {
    if (estilo === 'nieve') return 'nieve';
    if (estilo === 'exotico') return 'exotico';
    if (estilo === 'templado') return (h >>> 7) % 2 ? 'bosque' : 'pradera';
    return 'desierto';
}

module.exports = { genera, varianteDe, ALLANADO, ALZA_PAD, HUNDE, ALTO_LOSA, R_PAD, PISTA, VARIANTES, CUBIERTA };
