'use strict';

// ============================================================
//  PUEBLOS TEMPLADOS: EL GENERADOR
//
//  En los planetas templados el puesto de carga es un pueblo que sale de una
//  semilla, con una de las TRES maneras de las laminas del usuario segun el
//  SITIO donde cae (16/10/2026):
//
//    BOSQUE  (llano, lamina 1): cabañas modulares de madera con marco blanco
//            en corro mirando a la plataforma redonda, caminos de tierra, y
//            un bosque cerrado de pinos y abedules alrededor.
//    COSTA   (con agua a menos de ~100 m, lamina 2): casas encaladas con
//            tejado de paja o teja, palafitos en la orilla, EMBARCADEROS con
//            barcas y una plataforma de celosia sobre el agua.
//    LADERA  (relieve fuerte, lamina 3): casas de piedra escalonadas cuesta
//            arriba, con invernaderos y terrazas, y una plataforma cuadrada
//            de celosia en el lado que cae.
//
//  Mismo contrato que pueblos.js y pueblos_nieve.js (pueblos.js llama aqui con
//  `opciones.estilo === 'templado'`): puro, determinista, el mismo plano -
//  ranuras, bahias, terminal, pista, balizas, luces, vida, suelos- y el MISMO
//  numero de ranuras y bahias que el tipo tenia. Giro libre `a` como la nieve.
//
//  EL MARCO. Se genera en un marco "canonico" donde lo especial del sitio (el
//  agua, la cuesta arriba) cae al NORTE (+Z), y al final todo se gira un
//  numero entero de cuartos de vuelta (`q`) hasta el marco del puesto: asi
//  las bahias y el muelle siguen alineados con los ejes.
//
//  opciones (ademas de las de pueblos.js): agua(x, z) -> profundidad del agua
//  en metros (> 0 en el mar, <= 0 en tierra), en el marco del puesto.
//
//  LAS PIEZAS son las de tools/blender_pueblo_templado_kit.py (pt_*).
// ============================================================

const KIT = require('./pueblo_kits.js');
const Interiores = require('./interiores.js');
const N = require('./pueblos_nieve.js');

const { rot, Ocupa, rng, mirando, cuarto, eligePeso } = N;
const PI = Math.PI;
const ALLANADO = { radio: 44.0, talud: 26.0 };
const PISTA = { radio: 20 };
const BORDE_PAD = 20.6;
const RADIO_MAX = N.RADIO_MAX;
// Lo del agua (embarcaderos, barcas, la plataforma) puede ir mas alla: la orilla esta a ~100 m.
const RADIO_AGUA = 140;

const TIPOS = {
    colonia: { casas: [5, 7], fuera: [2, 4],
        sabor: { pt_huerto: [2, 3], pt_deposito: [1, 1], pt_lena: [1, 2], pt_paneles: [1, 1], pt_molino: [0, 1], pt_rover: [0, 1] } },
    puerto_industrial: { casas: [4, 5], fuera: [1, 3],
        sabor: { pt_grua: [1, 2], pt_contenedor_a: [1, 3], pt_contenedor_b: [1, 2], pt_tanques: [0, 1], pt_generador: [1, 2], pt_rover: [1, 1] } },
    investigacion: { casas: [3, 5], fuera: [1, 2],
        sabor: { pt_torre_radio: [1, 1], pt_parabolica: [1, 2], pt_paneles: [1, 1], pt_mastil: [1, 1], pt_rover: [1, 1], pt_molino: [0, 1] } },
    deposito: { casas: [3, 4], fuera: [1, 2],
        sabor: { pt_tanques: [2, 3], pt_deposito: [1, 2], pt_contenedor_a: [1, 2], pt_generador: [1, 1], pt_rover: [0, 1] } },
    avanzado: { casas: [2, 3], fuera: [0, 2],
        sabor: { pt_torre_radio: [1, 1], pt_parabolica: [1, 1], pt_paneles: [1, 2], pt_mastil: [1, 1], pt_molino: [1, 1] } },
};

// Las casas de cada manera: forma -> peso
const CASAS = {
    bosque: { pt_cabana_a: 3, pt_cabana_b: 3, pt_cabana_c: 1.6 },
    costa: { pt_casa_paja_a: 3, pt_casa_paja_b: 2, pt_casa_teja_a: 2.5, pt_casa_teja_b: 2 },
    ladera: { pt_cabana_a: 2, pt_cabana_b: 1.5, pt_piedra_b: 2 },
};
const CASAS_FUERA = {
    bosque: { pt_cabana_a: 3, pt_cabana_b: 2, pt_cabana_c: 1 },
    costa: { pt_casa_paja_a: 2, pt_casa_teja_a: 2, pt_casa_paja_b: 1, pt_casa_teja_b: 1 },
    ladera: { pt_piedra_a: 3, pt_piedra_c: 1.5, pt_piedra_d: 2, pt_piedra_b: 1 },
};
const ARBOLES = {
    bosque: { pt_pino_a: 3, pt_pino_b: 3, pt_pino_d: 2, pt_pino_c: 1.5, pt_abedul_a: 2, pt_abedul_b: 1.5, pt_frondoso_a: 0.8 },
    costa: { pt_palmera_a: 2.5, pt_palmera_b: 2, pt_frondoso_a: 2, pt_frondoso_b: 1.5, pt_arbusto_a: 1.5, pt_arbusto_b: 1, pt_pino_c: 0.6 },
    ladera: { pt_pino_a: 3, pt_pino_b: 2, pt_pino_c: 2, pt_frondoso_a: 2, pt_frondoso_b: 1.5, pt_abedul_a: 1, pt_arbusto_a: 1 },
};
const LOCAL = /^pt_(cantina|tienda)$/;
const EN_AGUA = /^pt_(muelle|barca|lancha|plataforma)/;

const entre = (azar, a, b) => a + (b - a) * azar();
const entero = (azar, a, b) => a + Math.floor(azar() * (b - a + 1));
const elige = (azar, l) => l[Math.floor(azar() * l.length)];
const r2 = (v) => Math.round(v * 100) / 100;
const r4 = (v) => Math.round(v * 10000) / 10000;
const huellaDe = (n) => KIT.huellas[n] || [2, 2];
const norm = (a) => {
    let x = a % (2 * PI);
    if (x > PI) x -= 2 * PI;
    if (x < -PI) x += 2 * PI;
    return x;
};

// ------------------------------------------------------------
//  El sitio
// ------------------------------------------------------------

/**
 * Que manera de pueblo le toca al sitio: 'costa' si hay agua a menos de ~100 m
 * (y hacia donde), 'ladera' si el relieve de alrededor sube mucho (y hacia donde
 * sube), 'bosque' si no. Angulos en el marco del puesto (x = cos, z = sin).
 */
function sitio(suelo, agua) {
    if (agua) {
        let mejor = null;
        for (let k = 0; k < 48; k++) {
            const t = 2 * PI * k / 48;
            for (let r = 50; r <= 118; r += 3) {
                if (agua(Math.cos(t) * r, Math.sin(t) * r) > 0.4) {
                    if (!mejor || r < mejor.r) mejor = { t, r };
                    break;
                }
            }
        }
        if (mejor) return { manera: 'costa', ang: mejor.t, orilla: mejor.r };
    }
    let lo = Infinity, hi = -Infinity, tHi = 0;
    for (let k = 0; k < 24; k++) {
        const t = 2 * PI * k / 24;
        let m = 0;
        for (const r of [72, 84, 96]) m += suelo(Math.cos(t) * r, Math.sin(t) * r);
        m /= 3;
        lo = Math.min(lo, m);
        if (m > hi) {
            hi = m;
            tHi = t;
        }
    }
    if (hi - lo > 9.0) return { manera: 'ladera', ang: tHi, desnivel: hi - lo };
    return { manera: 'bosque', ang: PI / 2 };
}

// ------------------------------------------------------------
//  El generador
// ------------------------------------------------------------

function genera(semilla, tipo, opciones = {}) {
    const azar = rng(semilla ^ 0x7e3a1);
    const sueloF = opciones.suelo || (() => 0);
    const aguaF = opciones.agua || null;
    const T = TIPOS[tipo] || TIPOS.colonia;
    const nRanuras = Math.max(1, opciones.nRanuras || 12);
    const nBahias = Math.max(1, Math.min(4, opciones.nBahias || 4));

    // El sitio y el cuarto de vuelta que lleva lo especial al norte del marco canonico
    const S = sitio(sueloF, aguaF);
    const q = ((Math.round((S.ang - PI / 2) / (PI / 2)) % 4) + 4) % 4;
    const Q = q * PI / 2;
    // del canonico al marco del puesto: girar Q
    const aPuesto = (x, z) => rot(x, z, Q);
    const suelo = (x, z) => {
        const [a, b] = aPuesto(x, z);
        return sueloF(a, b);
    };
    const agua = aguaF ? (x, z) => {
        const [a, b] = aPuesto(x, z);
        return aguaF(a, b);
    } : () => -1;
    const angC = S.ang - Q;   // lo especial, en el canonico (a menos de 45 grados del norte)
    const manera = S.manera;

    const ocupa = new Ocupa();
    const piezas = [];
    const pon = (n, x, z, a = 0, extra = {}) => {
        const p = Object.assign({ n, x: r2(x), y: 0, z: r2(z), r: cuarto(a) }, extra);
        if (Math.abs(a - p.r * PI / 2) > 1e-4 && Math.abs(Math.abs(a - p.r * PI / 2) - 2 * PI) > 1e-4) p.a = r4(a);
        piezas.push(p);
        return p;
    };
    // tierra firme bajo la huella (el centro y las cuatro esquinas)
    const seco = (x, z, w, d, a) => {
        for (const [fx, fz] of [[0, 0], [-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]]) {
            const [ex, ez] = rot(fx * w, fz * d, a);
            if (agua(x + ex, z + ez) > -0.15) return false;
        }
        return true;
    };
    const ponSiCabe = (n, x, z, a = 0, hol = 0.6, extra = {}, rmax = RADIO_MAX) => {
        const [w, d] = huellaDe(n).map((v) => v * (extra.s || 1));
        if (!ocupa.libre(x, z, w, d, a, hol, rmax)) return null;
        if (!EN_AGUA.test(n) && !seco(x, z, w, d, a)) return null;
        ocupa.marca(x, z, w, d, a);
        return pon(n, x, z, a, extra);
    };

    // 1. LA PLATAFORMA
    pon('pt_pista', 0, 0, 0);
    ocupa.marcaCirculo(0, 0, BORDE_PAD + 0.6);

    // 2. EL MUELLE DE RANURAS al oeste
    const cols = Math.min(4, Math.ceil(Math.sqrt(nRanuras)));
    const filas = Math.ceil(nRanuras / cols);
    const mx0 = -24.0, mz0 = -(filas - 1) * 1.5;
    const ranuras = [];
    for (let k = 0; k < nRanuras; k++) {
        const i = k % cols, j = Math.floor(k / cols);
        const x = mx0 - i * 2.4, z = mz0 + j * 3.0;
        pon('pt_ranura', x, z, 0);
        ranuras.push({ n: k + 1, x, z });
        const txt = String(k + 1);
        for (let c = 0; c < txt.length; c++) {
            const dx = (c - (txt.length - 1) / 2) * 0.42;
            pon('pt_dig_' + txt[c], x + dx, z - 1.42, 0, { s: 0.55 });
        }
    }
    const mcx = mx0 - (cols - 1) * 1.2, mcz = mz0 + (filas - 1) * 1.5;
    ocupa.marca(mcx, mcz - 0.4, cols * 2.4 + 1.4, filas * 3.0 + 2.2, 0);

    // 3. LA TERMINAL entre la plataforma y el muelle
    const tAng = (196 + entre(azar, 0, 8)) * PI / 180;
    const tR = 23.2;
    const tx = Math.cos(tAng) * tR, tz = Math.sin(tAng) * tR;
    const pTerm = pon('pt_terminal', tx, tz, PI / 2);
    ocupa.marca(tx, tz, 3.2, 3.6, PI / 2);

    // 4. EL ALMACEN al este con las bahias delante
    const ax = 35.0, az = 0.0;
    pon('pt_almacen', ax, az, 3 * PI / 2);
    ocupa.marca(ax, az, 12.0, 23.5, 0);
    const bahias = [];
    for (let k = 0; k < nBahias; k++) {
        const kk = nBahias === 4 ? k : k + (4 - nBahias) / 2;
        const x = ax - 7.6, z = -(kk - 1.5) * 4.6;
        bahias.push(pon('pt_bahia', x, z, 3 * PI / 2));
    }
    ocupa.marca(ax - 7.6, 0, 5.6, 20.0, 0);

    // 5. EL CORRO DE CASAS al norte mirando a la plataforma (con la cantina y la tienda)
    const nCasas = entero(azar, T.casas[0], T.casas[1]);
    const items = [{ n: 'pt_cantina', local: true }, { n: 'pt_tienda', local: true }];
    for (let i = 0; i < nCasas; i++) items.push({ n: eligePeso(azar, CASAS[manera]), local: false });
    for (let i = items.length - 1; i > 0; i--) {
        const j = Math.floor(azar() * (i + 1));
        [items[i], items[j]] = [items[j], items[i]];
    }
    // la cantina y la tienda al centro del arco: en las puntas chocan con el almacen y el muelle
    {
        const locales = items.filter((it) => it.local);
        const resto = items.filter((it) => !it.local);
        const m = Math.floor(resto.length / 2);
        items.length = 0;
        items.push(...resto.slice(0, m), ...(azar() < 0.5 ? locales : locales.reverse()), ...resto.slice(m));
    }
    for (const it of items) {
        const [hw, hd] = huellaDe(it.n);
        const rf = it.local ? 23.6 : entre(azar, 24.5, 27.5);   // la fachada, del lado de la plataforma
        it.rc = rf + hd / 2;
        // el angulo, en el radio de la fachada: es donde las esquinas de dos vecinas se tocan
        it.ang = (hw + (it.local ? 1.4 : entre(azar, 1.5, 3.2))) / rf;
    }
    const casas = [];
    let total = 0;
    const fotoOcupa = ocupa.c.slice();
    const nPiezas = piezas.length;
    const giroArco = entre(azar, -0.1, 0.1);
    for (let vuelta = 0; vuelta < 8; vuelta++) {
        ocupa.c.set(fotoOcupa);
        piezas.length = nPiezas;
        casas.length = 0;
        total = items.reduce((s, it) => s + it.ang, 0);
        // (de 32 a 148 grados: al este esta el almacen y al oeste el muelle y la terminal)
        const MAX_ARCO = 116 * PI / 180;
        while (total > MAX_ARCO && items.some((it) => !it.local)) {
            // se quita por las puntas, alternando, para que los locales sigan en medio
            const ks = items.map((it, i) => (it.local ? -1 : i)).filter((i) => i >= 0);
            const k = (vuelta + items.length) % 2 ? ks[0] : ks[ks.length - 1];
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
            if (!ocupa.libre(x, z, hw, hd, a, 0.1) || !seco(x, z, hw, hd, a)) {
                if (it.local) falta = true;
                continue;
            }
            ocupa.marca(x, z, hw, hd, a);
            const p = pon(it.n, x, z, a);
            casas.push(p);
            if (it.local) {
                for (const an of (KIT.anclas[it.n] || {}).puerta || []) {
                    const [qx, qz] = rot(an[0], an[2] - 1.0, a);
                    ocupa.marca(x + qx, z + qz, 2.8, 3.4, a);
                }
                // y por dentro, amueblada con su propia semilla (server/interiores.js)
                p.dentro = Interiores.genera(it.n, (semilla ^ (it.n.length * 0x9e3779b1)) >>> 0);
            }
        }
        if (!falta || !items.some((it) => !it.local)) break;
        const ks = items.map((it, i) => (it.local ? -1 : i)).filter((i) => i >= 0);
        items.splice(vuelta % 2 ? ks[0] : ks[ks.length - 1], 1);
    }
    const huecosArco = casas.map((p) => Math.atan2(p.z, p.x));

    // 6. LO ESPECIAL DEL SITIO
    const deAgua = [];
    const caminos = [];   // tierra pisada de mas: [cx, cz, ancho, largo, giro]
    if (manera === 'costa') {
        costa();
    } else if (manera === 'ladera') {
        ladera();
    }
    // casas sueltas fuera del allanado (sobre el relieve, con zocalo), mirando a la plataforma
    {
        const nFuera = entero(azar, T.fuera[0], T.fuera[1]) + (manera === 'ladera' ? 1 : 0);
        let puestas = 0;
        for (let k = 0; k < 60 && puestas < nFuera; k++) {
            const ang = manera === 'bosque' ? entre(azar, 0, 2 * PI) : angC + entre(azar, -1.1, 1.1);
            const rr = entre(azar, 50, manera === 'ladera' ? 74 : 66);
            const x = Math.cos(ang) * rr, z = Math.sin(ang) * rr;
            const n = eligePeso(azar, CASAS_FUERA[manera]);
            if (ponSiCabe(n, x, z, mirando(-x, -z) + entre(azar, -0.25, 0.25), 1.5)) puestas++;
        }
    }

    // 7. LO PROPIO DEL TIPO, en la mitad sur (fuera del corro)
    const fuera = (n, rMin, rMax, sur = false) => {
        for (let k = 0; k < 40; k++) {
            const ang = sur ? entre(azar, 200, 340) * PI / 180 : entre(azar, 0, 2 * PI);
            const rr = entre(azar, rMin, rMax);
            const x = Math.cos(ang) * rr, z = Math.sin(ang) * rr;
            const p = ponSiCabe(n, x, z, mirando(-x, -z) + entre(azar, -0.5, 0.5), 1.0);
            if (p) return p;
        }
        return null;
    };
    for (const [n, [a0, b0]] of Object.entries(T.sabor)) {
        const cuantos = entero(azar, a0, b0);
        for (let i = 0; i < cuantos; i++) {
            if (/rover/.test(n)) fuera(n, 26, 40, true);
            else if (/contenedor|generador|deposito|huerto|lena/.test(n)) fuera(n, 24, 42, true) || fuera(n, 46, 80);
            else fuera(n, 46, 86, true) || fuera(n, 46, 86);
        }
    }

    // 8. ATREZZO de la plaza
    const plaza = (n, x, z, a) => ponSiCabe(n, x, z, a, 0.35, {}, ALLANADO.radio - 1);
    plaza('pt_carro_cajas', -22.5, mcz + filas * 1.5 + 2.5, entre(azar, -0.4, 0.4));
    plaza('pt_carro_vacio', 25.5, -14.5, PI / 2 + entre(azar, -0.3, 0.3));
    const sueltos = ['pt_cajas_a', 'pt_cajas_b', 'pt_barriles', 'pt_banco', 'pt_cajas_b', 'pt_lena', 'pt_generador'];
    for (let i = 0; i < 14; i++) {
        const ang = entre(azar, 150, 390) * PI / 180;
        const rr = entre(azar, 23, 40);
        plaza(elige(azar, sueltos), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI));
    }

    // 9. LUCES: balizas en corro alrededor de la plataforma (donde no hay casa) y en el camino
    // del sur; farolas de madera junto al muelle, el almacen y entre las casas
    for (let k = 0; k < 20; k++) {
        const ang = (k + 0.5) * 2 * PI / 20;
        if (huecosArco.some((h) => Math.abs(((ang - h + 3 * PI) % (2 * PI)) - PI) < 0.1)) continue;
        plaza('pt_baliza', Math.cos(ang) * 21.8, Math.sin(ang) * 21.8, 0);
    }
    for (let rr = 26; rr < 46; rr += 5) {
        for (const s of [-1, 1]) ponSiCabe('pt_baliza', s * 2.4, -rr, 0, 0.2);
    }
    for (const [x, z] of [[-28, -9.5], [-28, 9.5], [27.5, -12.5], [27.5, 12.5]]) plaza('pt_farola', x, z, mirando(-x, -z));
    for (let k = 0; k + 1 < casas.length; k++) {
        const A = casas[k], B = casas[k + 1];
        const t = (Math.atan2(A.z, A.x) + Math.atan2(B.z, B.x)) / 2;
        plaza('pt_farola', Math.cos(t) * 22.6, Math.sin(t) * 22.6, mirando(-Math.cos(t), -Math.sin(t)));
    }

    // 10. ARBOLES Y ROCAS (lo ultimo: rellenan lo que queda)
    const arboles = ARBOLES[manera];
    const nb = manera === 'bosque' ? entero(azar, 9, 13) : entero(azar, 5, 8);
    for (let b = 0; b < nb; b++) {
        const ang = manera === 'costa' ? angC + PI + entre(azar, -2.2, 2.2) : entre(azar, 0, 2 * PI);
        const rr = entre(azar, 50, 88);
        const bx = Math.cos(ang) * rr, bz = Math.sin(ang) * rr;
        const n = manera === 'bosque' ? entero(azar, 16, 30) : entero(azar, 8, 16);
        for (let i = 0; i < n; i++) {
            const t = entre(azar, 0, 2 * PI), d = Math.sqrt(azar()) * entre(azar, 9, 18);
            ponSiCabe(eligePeso(azar, arboles), bx + Math.cos(t) * d, bz + Math.sin(t) * d, entre(azar, 0, 2 * PI), -0.9);
        }
    }
    // sueltos por el borde del allanado y entre las casas de fuera (como la lamina 1)
    for (let i = 0; i < entero(azar, 22, 36); i++) {
        const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 40, 94);
        ponSiCabe(eligePeso(azar, arboles), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), -0.5);
    }
    const rocas = ['pt_roca_a', 'pt_roca_b', 'pt_roca_c', 'pt_roca_c', 'pt_roca_d'];
    for (let i = 0; i < entero(azar, manera === 'ladera' ? 9 : 5, manera === 'ladera' ? 16 : 10); i++) {
        const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 30, 92);
        ponSiCabe(elige(azar, rocas), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), 0.3);
    }

    // 11. ASENTAR
    asienta(piezas, suelo);

    // ---- la costa: embarcaderos, barcas y la plataforma sobre el agua
    function costa() {
        // la orilla en la direccion del agua (y a los lados): donde empieza el agua de verdad
        const rayos = [angC, angC + entre(azar, 0.35, 0.6), angC - entre(azar, 0.35, 0.6)];
        let conPlataforma = false;
        rayos.forEach((t, iR) => {
            const dx = Math.cos(t), dz = Math.sin(t);
            let rs = null;
            for (let r = 46; r < 120; r += 1.0) {
                if (agua(dx * r, dz * r) > 0.25) {
                    rs = r;
                    break;
                }
            }
            if (rs === null) return;
            const a = mirando(dx, dz);
            const r0 = rs - 1.6;
            const nT = iR === 0 ? entero(azar, 4, 6) : entero(azar, 3, 5);
            let ok = true;
            for (let k = 0; k < nT; k++) {
                const rr = r0 + 1.5 + k * 3.0;
                if (!ocupa.libre(dx * rr, dz * rr, 2.4, 3.0, a, 0.0, RADIO_AGUA)) {
                    ok = false;
                    break;
                }
            }
            if (!ok) return;
            for (let k = 0; k < nT; k++) {
                const rr = r0 + 1.5 + k * 3.0;
                const p = pon(k === nT - 1 ? 'pt_muelle_fin' : 'pt_muelle', dx * rr, dz * rr, a);
                ocupa.marca(p.x, p.z, 2.4, 3.0, a);
                deAgua.push(p);
            }
            const fin = r0 + nT * 3.0;
            // el camino de tierra del borde de la plaza a la raiz del embarcadero
            const c0 = ALLANADO.radio - 2.0, c1 = r0 + 0.5;
            if (c1 > c0 + 2) caminos.push([dx * (c0 + c1) / 2, dz * (c0 + c1) / 2, 2.6, c1 - c0, mirando(dx, dz)]);
            // casas a lo largo de la orilla, a los dos lados del camino, mirando al agua
            for (const s of [-1, 1]) {
                for (let k = 0; k < 2; k++) {
                    const lado = s * entre(azar, 9, 17) * (k + 1);
                    const atras = entre(azar, 7, 13);
                    const [ox, oz] = rot(lado, 0, a);
                    const x = dx * (rs - atras) + ox, z = dz * (rs - atras) + oz;
                    if (Math.hypot(x, z) < ALLANADO.radio + 4) continue;
                    ponSiCabe(eligePeso(azar, CASAS_FUERA.costa), x, z, a + entre(azar, -0.2, 0.2), 1.2, {}, RADIO_AGUA);
                }
            }
            // barcas amarradas a los lados
            for (let k = 0; k < entero(azar, 1, 3); k++) {
                const s = azar() < 0.5 ? -1 : 1;
                const rr = r0 + 3.0 + k * 3.4 + entre(azar, 0, 1.0);
                const [ox, oz] = rot(s * 2.6, 0, a);
                const n = iR === 0 && k === 0 ? 'pt_lancha' : elige(azar, ['pt_barca_a', 'pt_barca_b']);
                const bx = dx * rr + ox, bz = dz * rr + oz;
                if (agua(bx, bz) > 0.4) {
                    const p = ponSiCabe(n, bx, bz, a + entre(azar, -0.15, 0.15), 0.1, {}, RADIO_AGUA);
                    if (p) deAgua.push(p);
                }
            }
            // la plataforma de celosia al final del primer embarcadero (si hay hondo)
            if (!conPlataforma && iR === 0) {
                const rr = fin + 6.6;
                const px = dx * rr, pz = dz * rr;
                let hondo = true;
                for (const [fx, fz] of [[0, 0], [-0.45, -0.45], [0.45, -0.45], [0.45, 0.45], [-0.45, 0.45]]) {
                    const [ex, ez] = rot(fx * 13, fz * 13, a);
                    if (agua(px + ex, pz + ez) < 0.6) hondo = false;
                }
                if (hondo && ocupa.libre(px, pz, 13.6, 12.4, a, 0.0, RADIO_AGUA + 20)) {
                    ocupa.marca(px, pz, 13.6, 12.4, a);
                    deAgua.push(pon('pt_plataforma', px, pz, a));
                    conPlataforma = true;
                }
            }
        });
        // palafitos en la orilla (mirando a tierra, con los pilotes en el agua somera)
        for (let k = 0; k < 30 && k < 60; k++) {
            const t = angC + entre(azar, -1.2, 1.2);
            const dx = Math.cos(t), dz = Math.sin(t);
            let rs = null;
            for (let r = 46; r < 104; r += 1.0) {
                if (agua(dx * r, dz * r) > 0.1) {
                    rs = r;
                    break;
                }
            }
            if (rs === null) continue;
            const rr = rs - 2.5;
            const x = dx * rr, z = dz * rr;
            const [w, d] = huellaDe('pt_palafito');
            const a = mirando(-dx, -dz);
            if (!ocupa.libre(x, z, w, d, a, 0.8)) continue;
            // el frente (la escalera) en tierra
            const [fx, fz] = rot(0, -d / 2, a);
            if (agua(x + fx, z + fz) > -0.1) continue;
            ocupa.marca(x, z, w, d, a);
            pon('pt_palafito', x, z, a);
            if (piezas.filter((p) => p.n === 'pt_palafito').length >= 3) break;
        }
    }

    // ---- la ladera: casas de piedra escalonadas cuesta arriba y una plataforma de celosia abajo
    function ladera() {
        let puestas = 0;
        for (let k = 0; k < 80 && puestas < entero(azar, 3, 5); k++) {
            const t = angC + entre(azar, -1.0, 1.0);
            const rr = entre(azar, 48, 72);
            const x = Math.cos(t) * rr, z = Math.sin(t) * rr;
            const n = eligePeso(azar, CASAS_FUERA.ladera);
            // mirando cuesta abajo, a la plataforma: la terraza da al valle
            if (ponSiCabe(n, x, z, mirando(-x, -z), 1.2)) puestas++;
        }
        // la plataforma cuadrada en el lado que baja, fuera del allanado
        for (let k = 0; k < 30; k++) {
            const t = angC + PI + entre(azar, -0.9, 0.9);
            const rr = entre(azar, 52, 64);
            const x = Math.cos(t) * rr, z = Math.sin(t) * rr;
            if (ponSiCabe('pt_plataforma', x, z, mirando(-x, -z), 1.0)) break;
        }
    }

    // 12. LO QUE USA EL JUEGO (en el canonico; al final se gira todo Q)
    const an = (p, t) => N.anclas(p, t);
    const ta = an(pTerm, 'terminal')[0] || [pTerm.x, pTerm.y, pTerm.z];
    const tm = an(pTerm, 'mira')[0] || [pTerm.x, pTerm.y + 1.35, pTerm.z];
    const pPista = piezas[0];
    const luces = [];
    const humos = [];
    for (const p of piezas) {
        for (const a of an(p, 'luz')) luces.push(a);
        for (const a of an(p, 'humo')) humos.push(a.slice(0, 3));
    }
    const puesteros = [];
    for (const p of piezas.filter((qq) => qq.n === 'pt_tienda')) {
        for (const a of an(p, 'puestero')) puesteros.push([a[0], a[1], a[2], p.a !== undefined ? p.a : p.r * PI / 2]);
    }
    const cota = (x, z) => suelo(x, z);
    const ruta = (pts) => pts.map(([x, z]) => [x, cota(x, z), z]);
    const corro = [];
    for (let k = 0; k <= 16; k++) {
        const t = PI * 0.15 + k * PI * 1.7 / 16;
        corro.push([Math.cos(t) * 22.8, Math.sin(t) * 22.8]);
    }
    const rutas = [ruta(corro), ruta([[0, -21.5], [0, -30], [0, -44]])];
    const cant = piezas.find((qq) => qq.n === 'pt_cantina');
    if (cant) {
        const pu = an(cant, 'puerta')[0];
        if (pu) rutas.push(ruta([[pu[0] * 0.82, pu[2] * 0.82], [pu[0], pu[2]]]));
    }
    const carros = [{ n: 'pt_carro_cajas', ruta: ruta([[mcx + 3.0, mcz + filas * 1.5 + 2.0], [-22.5, -10], [-12, -21], [0, -23.5], [12, -21], [24, -10], [26.4, 0], [24, 10], [22.6, 0]].concat([[12, -21], [0, -23.5], [-12, -21], [-22.5, -10]])) }];
    if (azar() < 0.5) carros.push({ n: 'pt_carro_vacio', ruta: ruta([[0, -22.5], [0, -42]]) });
    // tierra pisada: el corro, el muelle de ranuras, las bahias, el camino del sur y un camino a cada puerta
    const suelos = [];
    for (let k = 0; k < 20; k++) {
        const t = (k + 0.5) * 2 * PI / 20;
        suelos.push([Math.cos(t) * 22.6, Math.sin(t) * 22.6, 7.8, 3.4, t + PI / 2]);
    }
    suelos.push([mcx, mcz - 0.5, cols * 2.4 + 4, filas * 3 + 4, 0]);
    suelos.push([ax - 7.6, 0, 7.0, 21.0, 0]);
    suelos.push([0, -34, 4.4, 26.0, 0]);
    for (const c of caminos) suelos.push(c);
    for (const p of casas) {
        const g = p.a !== undefined ? p.a : p.r * PI / 2;
        const pu = an(p, 'puerta')[0] || [p.x - Math.sin(g) * 3, p.y, p.z + Math.cos(g) * 3];
        const dx = pu[0], dz = pu[2];
        const d0 = Math.hypot(dx, dz);
        const L = Math.max(1.0, d0 - BORDE_PAD - 0.3);
        const m = (BORDE_PAD + 0.3 + d0) / 2 / d0;
        suelos.push([dx * m, dz * m, 2.2, L + 1.0, Math.atan2(dx, -dz) + PI]);
    }

    let radio = 0;
    for (const p of piezas) {
        const [hw, hd] = huellaDe(p.n);
        radio = Math.max(radio, Math.hypot(p.x, p.z) + Math.hypot(hw, hd) / 2);
    }

    // ---- del canonico al marco del puesto: un cuarto de vuelta entero (q)
    const P = (x, z) => aPuesto(x, z).map(r2);
    for (const p of piezas) {
        const [x, z] = P(p.x, p.z);
        p.x = x;
        p.z = z;
        const g0 = p.a !== undefined ? p.a : p.r * PI / 2;
        const g = g0 + Q;
        p.r = cuarto(g);
        delete p.a;
        if (Math.abs(norm(g - p.r * PI / 2)) > 1e-4) p.a = r4(g);
    }
    const P3 = (v) => {
        const [x, z] = P(v[0], v[2]);
        return [x, r2(v[1]), z];
    };
    const terminal = { pos: P3(ta), mira: P3(tm) };
    const ranurasOut = ranuras.map((qq) => {
        const [x, z] = P(qq.x, qq.z);
        const p = piezas.find((pp) => pp.n === 'pt_ranura' && pp.x === x && pp.z === z);
        return { n: qq.n, pos: [x, r2((p ? p.y : 0) + 0.14), z] };
    });
    const bahiasOut = bahias.map((b, i) => ({ n: i + 1, centro: [b.x, b.y, b.z], ancho: q % 2 ? 4.0 : 4.6, fondo: q % 2 ? 4.6 : 4.0 }));
    const pista = { centro: [0, r2(pPista.y), 0], radio: PISTA.radio };
    const balizas = an(pPista, 'baliza').map((a) => a.slice(0, 3).map(r2));
    const lucesBahia = bahias.map((b) => (an(b, 'luzbahia')[0] || [b.x, b.y + 2.5, b.z]).slice(0, 3).map(r2));
    return {
        semilla,
        tipo,
        estilo: 'templado',
        manera,
        radio: r2(radio),
        allanado: ALLANADO,
        piezas,
        ranuras: ranurasOut,
        bahias: bahiasOut,
        terminal,
        pista,
        balizas,
        lucesBahia,
        luces: luces.map((a) => P3(a).concat(a.slice(3).map(r2))),
        humos: humos.map(P3),
        cables: [],
        vida: {
            puesteros: puesteros.map((v) => P3(v).concat([cuarto(v[3] + Q), r4(v[3] + Q)])),
            rutas: rutas.map((rr) => rr.map(P3)),
            trineos: carros.map((c) => ({ n: c.n, ruta: c.ruta.map(P3) })),
        },
        suelos: suelos.map((sv) => {
            const [x, z] = P(sv[0], sv[1]);
            return [x, z, r2(sv[2]), r2(sv[3]), r4((sv[4] || 0) + Q)];
        }),
    };
}

/**
 * Cota de cada pieza: lo pintado a ras; arboles y rocas hundidos; lo del agua sobre la lamina
 * (el suelo sobre el mar es el agua); la cantina y la tienda a la cota mas alta de su huella;
 * el resto a la media con zocalo donde el terreno baja.
 */
function asienta(piezas, suelo) {
    for (const p of piezas) {
        const s = p.s || 1;
        const a = p.a !== undefined ? p.a : (p.r || 0) * PI / 2;
        const h = huellaDe(p.n).map((v) => v * s);
        const pts = [[0, 0], [-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]].map(([fx, fz]) => {
            const [x, z] = rot(fx * h[0], fz * h[1], a);
            return suelo(p.x + x, p.z + z);
        });
        const g = pts.reduce((m, v) => m + v, 0) / pts.length;
        // (el zocalo baja tambien hasta las esquinas de la huella en cuartos de vuelta: en una
        // ladera fuerte, con el giro libre, quedaban mas bajas que las de verdad)
        const hr = (p.r || 0) % 2 ? [h[1], h[0]] : h;
        const cuartos = [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]].map(([fx, fz]) => suelo(p.x + fx * hr[0], p.z + fz * hr[1]));
        const bajo = Math.min(...pts, ...cuartos);
        if (/^pt_(dig_|ranura|bahia|pista)/.test(p.n)) p.y = r2(g + 0.01);
        else if (/^pt_(pino|abedul|frondoso|palmera|arbusto)/.test(p.n)) p.y = r2(Math.min(pts[0] - 0.25, bajo + 0.35));
        else if (/^pt_roca/.test(p.n)) p.y = r2(bajo - 0.4);
        else if (EN_AGUA.test(p.n)) {
            // las barcas flotan (el agua es lo mas bajo de su huella, y es plana); los embarcaderos y la
            // plataforma, 0,6 m mas altos: el mar del cliente tiene oleaje y los tapaba
            p.y = r2(bajo + (/barca|lancha/.test(p.n) ? -0.18 : 0.6));
        } else if (p.n === 'pt_palafito') {
            // sobre pilotes (bajan 1,2 m por debajo de la tarima): que lleguen al suelo
            p.y = r2(Math.min(Math.max(...pts) - 0.1, bajo + 1.0));
        } else if (LOCAL.test(p.n)) {
            const alto = Math.max(...pts);
            p.y = r2(alto + 0.02);
            if (alto - bajo > 0.3) p.cim = r2(alto - bajo + 0.5);
        } else {
            p.y = r2(g - 0.08);
            if (g - bajo > 0.3) p.cim = r2(g - bajo + 0.5);
        }
    }
}

module.exports = { genera, sitio, TIPOS, ALLANADO, PISTA, LOCAL };
