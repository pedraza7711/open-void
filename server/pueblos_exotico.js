'use strict';

// ============================================================
//  PUEBLOS EXOTICOS: EL GENERADOR
//
//  En los planetas exoticos (familia 'exotico' de receta_planeta.js) el puesto
//  de carga es un pueblo de PANTANO ALIENIGENA que sale de una semilla (doce
//  laminas del usuario, 17/10/2026): la plataforma redonda con su anillo ambar
//  en medio de un claro, MODULOS prefabricados blancos y naranjas en corro
//  mirando a ella, setas gigantes luminosas, cipreses con musgo que brilla,
//  pinos morados, cristales, plantas rojas y turquesas. Dos maneras:
//
//    CLARO   (sin agua cerca): el corro, casetas de chapa sueltas fuera y un
//            bosque de cipreses y setas alrededor.
//    PANTANO (con agua a menos de ~110 m y casi a la altura de la plaza):
//            ademas, PASARELAS de tablas que salen de la plaza y cruzan el
//            agua hasta PALAFITOS; nenufares y juncos. O, en la mitad de los
//            claros, uno o dos palafitos metidos en una CHARCA de la plaza.
//    Todos llevan CHARCAS (agua oscura con nenufares) detras del corro.
//
//  Mismo contrato que pueblos_templado.js (y el mismo marco canonico: lo del
//  agua cae al norte y al final se gira un numero entero de cuartos `q`).
//  pueblos.js llama aqui con `opciones.estilo === 'exotico'`.
//
//  LAS PIEZAS son las de tools/blender_pueblo_exotico_kit.py (pe_*).
// ============================================================

const KIT = require('./pueblo_kits.js');
const Interiores = require('./interiores.js');
const N = require('./pueblos_nieve.js');
const Templado = require('./pueblos_templado.js');

const { rot, Ocupa, rng, mirando, cuarto, eligePeso } = N;
const PI = Math.PI;
const ALLANADO = { radio: 44.0, talud: 26.0 };
const PISTA = { radio: 20 };
const BORDE_PAD = 20.6;
const RADIO_MAX = N.RADIO_MAX;
const RADIO_AGUA = 140;

const TIPOS = {
    colonia: { casas: [5, 7], fuera: [2, 4],
        sabor: { pe_cultivo: [2, 3], pe_paneles: [1, 1], pe_generador: [1, 1], pe_rover: [0, 1] } },
    puerto_industrial: { casas: [4, 5], fuera: [1, 3],
        sabor: { pe_grua: [1, 2], pe_contenedor_a: [1, 3], pe_contenedor_b: [1, 2], pe_tanques: [0, 1], pe_generador: [1, 2], pe_rover: [1, 1] } },
    investigacion: { casas: [3, 5], fuera: [1, 2],
        sabor: { pe_torre_radio: [1, 1], pe_parabolica: [1, 2], pe_paneles: [1, 1], pe_mastil: [1, 1], pe_rover: [1, 1], pe_cultivo: [0, 1] } },
    deposito: { casas: [3, 4], fuera: [1, 2],
        sabor: { pe_tanques: [2, 3], pe_contenedor_a: [1, 2], pe_contenedor_b: [0, 1], pe_generador: [1, 1], pe_rover: [0, 1] } },
    avanzado: { casas: [2, 3], fuera: [0, 2],
        sabor: { pe_torre_radio: [1, 1], pe_parabolica: [1, 1], pe_paneles: [1, 2], pe_mastil: [1, 1] } },
};

const CASAS = { pe_modulo_a: 3, pe_modulo_b: 3, pe_modulo_c: 1.2, pe_modulo_cristal: 1.4 };
const CASAS_FUERA = { pe_caseta_a: 2.5, pe_caseta_b: 2.5, pe_modulo_a: 2, pe_modulo_b: 1 };
const SOBRE_AGUA = { pe_palafito_a: 3, pe_palafito_b: 2, pe_caseta_pilote: 2 };
// lo grande del bosque (rodales) y lo que va suelto entre las casas
const ARBOLES = {
    pe_cipres_a: 3, pe_cipres_b: 2.5, pe_cipres_c: 2, pe_pino_morado_a: 1.6, pe_pino_morado_b: 1.2, pe_paraguas: 1.0,
    pe_seta_cian: 1.4, pe_seta_verde: 1.2, pe_seta_morada: 1.0, pe_seta_roja: 0.8, pe_seta_naranja: 0.8, pe_seta_azul: 1.0,
};
const SETAS = { pe_seta_cian: 3, pe_seta_verde: 2.5, pe_seta_morada: 2, pe_seta_roja: 1.5, pe_seta_naranja: 1.5, pe_seta_azul: 2.5 };
const MATAS = { pe_setas_a: 3, pe_setas_b: 3, pe_setas_c: 2.5, pe_planta_roja: 2, pe_planta_turquesa: 2, pe_hoja_grande: 1.5, pe_roca_c: 1 };
const CRISTALES = ['pe_cristal_cian', 'pe_cristal_blanco', 'pe_cristal_verde'];
const LOCAL = /^pe_(cantina|tienda)$/;
const EN_AGUA = /^pe_(pasarela|palafito|caseta_pilote|nenufares|juncos)/;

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

/** 'pantano' si hay agua a menos de ~118 m (y hacia donde), 'claro' si no. */
function sitio(suelo, agua) {
    const s = Templado.sitio(suelo, agua);
    // (y la lamina del agua casi a la altura de la plaza: en un promontorio sobre el mar las
    // pasarelas quedaban 70 m mas abajo, sueltas)
    if (s.manera === 'costa') {
        const lamina = suelo(Math.cos(s.ang) * (s.orilla + 4), Math.sin(s.ang) * (s.orilla + 4));
        if (suelo(0, 0) - lamina < 8.0) return { manera: 'pantano', ang: s.ang, orilla: s.orilla };
    }
    return { manera: 'claro', ang: PI / 2 };
}

function genera(semilla, tipo, opciones = {}) {
    const azar = rng(semilla ^ 0x5e7a9);
    const sueloF = opciones.suelo || (() => 0);
    const aguaF = opciones.agua || null;
    const T = TIPOS[tipo] || TIPOS.colonia;
    const nRanuras = Math.max(1, opciones.nRanuras || 12);
    const nBahias = Math.max(1, Math.min(4, opciones.nBahias || 4));

    const S = sitio(sueloF, aguaF);
    const q = ((Math.round((S.ang - PI / 2) / (PI / 2)) % 4) + 4) % 4;
    const Q = q * PI / 2;
    const aPuesto = (x, z) => rot(x, z, Q);
    const suelo = (x, z) => {
        const [a, b] = aPuesto(x, z);
        return sueloF(a, b);
    };
    const agua = aguaF ? (x, z) => {
        const [a, b] = aPuesto(x, z);
        return aguaF(a, b);
    } : () => -1;
    const angC = S.ang - Q;
    const manera = S.manera;

    const ocupa = new Ocupa();
    const piezas = [];
    const pon = (n, x, z, a = 0, extra = {}) => {
        const p = Object.assign({ n, x: r2(x), y: 0, z: r2(z), r: cuarto(a) }, extra);
        if (Math.abs(a - p.r * PI / 2) > 1e-4 && Math.abs(Math.abs(a - p.r * PI / 2) - 2 * PI) > 1e-4) p.a = r4(a);
        piezas.push(p);
        return p;
    };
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
    pon('pe_pista', 0, 0, 0);
    ocupa.marcaCirculo(0, 0, BORDE_PAD + 0.6);

    // 2. EL MUELLE DE RANURAS al oeste
    const cols = Math.min(4, Math.ceil(Math.sqrt(nRanuras)));
    const filas = Math.ceil(nRanuras / cols);
    const mx0 = -24.0, mz0 = -(filas - 1) * 1.5;
    const ranuras = [];
    for (let k = 0; k < nRanuras; k++) {
        const i = k % cols, j = Math.floor(k / cols);
        const x = mx0 - i * 2.4, z = mz0 + j * 3.0;
        pon('pe_ranura', x, z, 0);
        ranuras.push({ n: k + 1, x, z });
        const txt = String(k + 1);
        for (let c = 0; c < txt.length; c++) {
            const dx = (c - (txt.length - 1) / 2) * 0.42;
            pon('pe_dig_' + txt[c], x + dx, z - 1.42, 0, { s: 0.55 });
        }
    }
    const mcx = mx0 - (cols - 1) * 1.2, mcz = mz0 + (filas - 1) * 1.5;
    ocupa.marca(mcx, mcz - 0.4, cols * 2.4 + 1.4, filas * 3.0 + 2.2, 0);

    // 3. LA TERMINAL entre la plataforma y el muelle
    const tAng = (196 + entre(azar, 0, 8)) * PI / 180;
    const tR = 23.2;
    const tx = Math.cos(tAng) * tR, tz = Math.sin(tAng) * tR;
    const pTerm = pon('pe_terminal', tx, tz, PI / 2);
    ocupa.marca(tx, tz, 3.2, 3.6, PI / 2);

    // 4. EL ALMACEN al este con las bahias delante
    const ax = 35.0, az = 0.0;
    pon('pe_almacen', ax, az, 3 * PI / 2);
    ocupa.marca(ax, az, 12.0, 23.5, 0);
    const bahias = [];
    for (let k = 0; k < nBahias; k++) {
        const kk = nBahias === 4 ? k : k + (4 - nBahias) / 2;
        const x = ax - 7.6, z = -(kk - 1.5) * 4.6;
        bahias.push(pon('pe_bahia', x, z, 3 * PI / 2));
    }
    ocupa.marca(ax - 7.6, 0, 5.6, 20.0, 0);

    // 5. EL CORRO DE MODULOS al norte mirando a la plataforma (con la cantina y la tienda en medio)
    const nCasas = entero(azar, T.casas[0], T.casas[1]);
    const items = [{ n: 'pe_cantina', local: true }, { n: 'pe_tienda', local: true }];
    for (let i = 0; i < nCasas; i++) items.push({ n: eligePeso(azar, CASAS), local: false });
    for (let i = items.length - 1; i > 0; i--) {
        const j = Math.floor(azar() * (i + 1));
        [items[i], items[j]] = [items[j], items[i]];
    }
    {
        const locales = items.filter((it) => it.local);
        const resto = items.filter((it) => !it.local);
        const m = Math.floor(resto.length / 2);
        items.length = 0;
        items.push(...resto.slice(0, m), ...(azar() < 0.5 ? locales : locales.reverse()), ...resto.slice(m));
    }
    for (const it of items) {
        const [hw, hd] = huellaDe(it.n);
        const rf = it.local ? 23.6 : entre(azar, 24.0, 26.5);
        it.rc = rf + hd / 2;
        it.ang = (hw + (it.local ? 1.4 : entre(azar, 1.2, 2.6))) / rf;
    }
    const casas = [];
    const fotoOcupa = ocupa.c.slice();
    const nPiezas = piezas.length;
    const giroArco = entre(azar, -0.1, 0.1);
    for (let vuelta = 0; vuelta < 8; vuelta++) {
        ocupa.c.set(fotoOcupa);
        piezas.length = nPiezas;
        casas.length = 0;
        let total = items.reduce((s, it) => s + it.ang, 0);
        const MAX_ARCO = 116 * PI / 180;
        while (total > MAX_ARCO && items.some((it) => !it.local)) {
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
                p.dentro = Interiores.genera(it.n, (semilla ^ (it.n.length * 0x9e3779b1)) >>> 0);
            }
        }
        if (!falta || !items.some((it) => !it.local)) break;
        const ks = items.map((it, i) => (it.local ? -1 : i)).filter((i) => i >= 0);
        items.splice(vuelta % 2 ? ks[0] : ks[ks.length - 1], 1);
    }
    // los modulos que no caben en el arco del norte cierran el corro por el sur (las laminas los
    // ponen alrededor de toda la plataforma): entre el muelle y el camino, y entre el camino y el almacen
    {
        let faltan = nCasas + 2 - casas.length;
        for (const [g0, g1] of [[216, 259], [281, 324]]) {
            let th = g0 * PI / 180 + entre(azar, 0.0, 0.05);
            for (let k = 0; k < 6 && faltan > 0; k++) {
                const n = eligePeso(azar, CASAS);
                const [hw, hd] = huellaDe(n);
                const rf = entre(azar, 24.0, 26.0);
                const w = (hw + entre(azar, 1.0, 2.2)) / rf;
                if (th + w > g1 * PI / 180) break;
                const c = th + w / 2;
                th += w;
                const dx = Math.cos(c), dz = Math.sin(c);
                const rc = rf + hd / 2;
                const p = ponSiCabe(n, dx * rc, dz * rc, mirando(-dx, -dz), 0.1);
                if (p) {
                    casas.push(p);
                    faltan--;
                }
            }
        }
    }
    const huecosArco = casas.map((p) => Math.atan2(p.z, p.x));

    // 6. EL PANTANO: pasarelas sobre el agua hasta palafitos y casetas sobre pilotes
    const caminos = [];
    if (manera === 'pantano') pantano();

    // 6b. LAS CHARCAS del pantano, detras del corro en el anillo llano de la plaza (y fuera, donde
    // el terreno sea llano). En la mitad de los pueblos, uno o dos PALAFITOS metidos en su charca:
    // como las laminas, aunque el mar quede lejos (en los exoticos la costa es siempre un
    // acantilado, decenas de metros por debajo de la plaza).
    let maneraFin = manera;
    {
        const llano = (x, z, w, d, a) => {
            let lo = Infinity, hi = -Infinity;
            for (const fx of [-0.5, 0, 0.5]) {
                for (const fz of [-0.5, 0, 0.5]) {
                    const [ex, ez] = rot(fx * w, fz * d, a);
                    const g = suelo(x + ex, z + ez);
                    lo = Math.min(lo, g);
                    hi = Math.max(hi, g);
                }
            }
            return hi - lo < 0.3;
        };
        const nPal = manera === 'pantano' ? 0 : (azar() < 0.5 ? entero(azar, 1, 2) : 0);
        let puestos = 0;
        for (let k = 0; k < 40 && puestos < nPal; k++) {
            const t = entre(azar, 0, 2 * PI);
            const rr = entre(azar, 37.5, 39.0);
            const x = Math.cos(t) * rr, z = Math.sin(t) * rr;
            const a = mirando(-x, -z);
            const n = azar() < 0.6 ? 'pe_palafito_a' : 'pe_caseta_pilote';
            const [w, d] = huellaDe(n);
            const [cw, cd] = huellaDe('pe_charca_b');
            if (!ocupa.libre(x, z, Math.max(w, cw), Math.max(d, cd), a, 0.3, ALLANADO.radio - 0.5)) continue;
            if (!seco(x, z, cw, cd, a)) continue;
            ocupa.marca(x, z, Math.max(w, cw), Math.max(d, cd), a);
            const [bx, bz] = rot(0, 1.0, a);
            pon('pe_charca_b', x + bx, z + bz, a);
            pon(n, x, z, a);
            puestos++;
        }
        if (puestos > 0) maneraFin = 'pantano';
        const nCh = entero(azar, maneraFin === 'pantano' ? 4 : 2, maneraFin === 'pantano' ? 6 : 4);
        let hechas = 0;
        for (let k = 0; k < 60 && hechas < nCh; k++) {
            const grande = k % 3 === 2;
            const n = grande ? 'pe_charca_c' : elige(azar, ['pe_charca_a', 'pe_charca_b']);
            const t = entre(azar, 0, 2 * PI);
            const rr = grande ? entre(azar, 52, 70) : entre(azar, 35.5, 40.0);
            const x = Math.cos(t) * rr, z = Math.sin(t) * rr;
            const a = mirando(-x, -z) + entre(azar, -0.3, 0.3);
            const [w, d] = huellaDe(n);
            if (grande && !llano(x, z, w, d, a)) continue;
            if (ponSiCabe(n, x, z, a, 0.4, {}, grande ? RADIO_MAX : ALLANADO.radio - 0.5)) hechas++;
        }
    }

    // casas sueltas fuera del allanado (casetas de chapa y modulos), mirando a la plataforma
    {
        const nFuera = entero(azar, T.fuera[0], T.fuera[1]);
        let puestas = 0;
        for (let k = 0; k < 60 && puestas < nFuera; k++) {
            const ang = entre(azar, 0, 2 * PI);
            const rr = entre(azar, 50, 66);
            const x = Math.cos(ang) * rr, z = Math.sin(ang) * rr;
            if (ponSiCabe(eligePeso(azar, CASAS_FUERA), x, z, mirando(-x, -z) + entre(azar, -0.25, 0.25), 1.5)) puestas++;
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
            else if (/contenedor|generador|cultivo/.test(n)) fuera(n, 24, 42, true) || fuera(n, 46, 80);
            else fuera(n, 46, 86, true) || fuera(n, 46, 86);
        }
    }

    // 8. ATREZZO de la plaza
    const plaza = (n, x, z, a) => ponSiCabe(n, x, z, a, 0.35, {}, ALLANADO.radio - 1);
    plaza('pe_carro_cajas', -22.5, mcz + filas * 1.5 + 2.5, entre(azar, -0.4, 0.4));
    plaza('pe_carro_vacio', 25.5, -14.5, PI / 2 + entre(azar, -0.3, 0.3));
    const sueltos = ['pe_cajas_a', 'pe_cajas_b', 'pe_barriles', 'pe_banco', 'pe_cajas_b', 'pe_generador'];
    for (let i = 0; i < 12; i++) {
        const ang = entre(azar, 150, 390) * PI / 180;
        const rr = entre(azar, 23, 40);
        plaza(elige(azar, sueltos), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI));
    }

    // 9. LUCES: balizas cian en corro alrededor de la plataforma y en el camino del sur; farolas
    for (let k = 0; k < 20; k++) {
        const ang = (k + 0.5) * 2 * PI / 20;
        if (huecosArco.some((h) => Math.abs(((ang - h + 3 * PI) % (2 * PI)) - PI) < 0.1)) continue;
        plaza('pe_baliza', Math.cos(ang) * 21.8, Math.sin(ang) * 21.8, 0);
    }
    for (let rr = 26; rr < 46; rr += 5) {
        for (const s of [-1, 1]) ponSiCabe('pe_baliza', s * 2.4, -rr, 0, 0.2);
    }
    for (const [x, z] of [[-28, -9.5], [-28, 9.5], [27.5, -12.5], [27.5, 12.5]]) plaza('pe_farola', x, z, mirando(-x, -z));
    for (let k = 0; k + 1 < casas.length; k++) {
        const A = casas[k], B = casas[k + 1];
        const t = (Math.atan2(A.z, A.x) + Math.atan2(B.z, B.x)) / 2;
        plaza('pe_farola', Math.cos(t) * 22.6, Math.sin(t) * 22.6, mirando(-Math.cos(t), -Math.sin(t)));
    }

    // 10. LA NATURALEZA (lo ultimo: rellena lo que queda)
    // setas gigantes sueltas por la plaza, detras y entre las casas (como las laminas)
    for (let i = 0; i < entero(azar, 7, 11); i++) {
        const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 31, 46);
        ponSiCabe(eligePeso(azar, SETAS), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), -0.3);
    }
    // corros de setitas y matas pegados a la pista y a las casas
    for (let i = 0; i < entero(azar, 26, 38); i++) {
        const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 22.4, 44);
        ponSiCabe(eligePeso(azar, MATAS), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), 0.1);
    }
    // rodales de cipreses, pinos morados y setas fuera del allanado
    for (let b = 0; b < entero(azar, 9, 13); b++) {
        const ang = entre(azar, 0, 2 * PI);
        const rr = entre(azar, 52, 90);
        const bx = Math.cos(ang) * rr, bz = Math.sin(ang) * rr;
        for (let i = 0; i < entero(azar, 10, 20); i++) {
            const t = entre(azar, 0, 2 * PI), d = Math.sqrt(azar()) * entre(azar, 9, 18);
            ponSiCabe(eligePeso(azar, ARBOLES), bx + Math.cos(t) * d, bz + Math.sin(t) * d, entre(azar, 0, 2 * PI), -0.9);
        }
        for (let i = 0; i < entero(azar, 4, 8); i++) {
            const t = entre(azar, 0, 2 * PI), d = Math.sqrt(azar()) * 16;
            ponSiCabe(eligePeso(azar, MATAS), bx + Math.cos(t) * d, bz + Math.sin(t) * d, entre(azar, 0, 2 * PI), -0.2);
        }
    }
    for (let i = 0; i < entero(azar, 18, 28); i++) {
        const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 44, 94);
        ponSiCabe(eligePeso(azar, ARBOLES), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), -0.5);
    }
    // uno o dos racimos de cristales enormes en el borde
    for (let i = 0; i < entero(azar, 1, 2); i++) {
        for (let k = 0; k < 20; k++) {
            const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 48, 80);
            if (ponSiCabe(elige(azar, CRISTALES), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), 0.5)) break;
        }
    }
    const rocas = ['pe_roca_a', 'pe_roca_b', 'pe_roca_c', 'pe_roca_c'];
    for (let i = 0; i < entero(azar, 5, 9); i++) {
        const ang = entre(azar, 0, 2 * PI), rr = entre(azar, 30, 92);
        ponSiCabe(elige(azar, rocas), Math.cos(ang) * rr, Math.sin(ang) * rr, entre(azar, 0, 2 * PI), 0.3);
    }

    // 11. ASENTAR
    asienta(piezas, suelo);

    // ---- el pantano: pasarelas de tablas que salen de la plaza y cruzan el agua hasta palafitos
    function pantano() {
        const rayos = [angC, angC + entre(azar, 0.45, 0.75), angC - entre(azar, 0.45, 0.75)];
        rayos.forEach((t, iR) => {
            const dx = Math.cos(t), dz = Math.sin(t);
            let rs = null;
            for (let r = 46; r < 118; r += 1.0) {
                if (agua(dx * r, dz * r) > 0.25) {
                    rs = r;
                    break;
                }
            }
            if (rs === null) return;
            const a = mirando(dx, dz);
            // la pasarela empieza en tierra, 6 m antes del agua, y entra 2-4 tramos
            const r0 = rs - 6.0;
            const nT = entero(azar, 3, 5);
            for (let k = 0; k < nT; k++) {
                const rr = r0 + 2.0 + k * 4.0;
                if (!ocupa.libre(dx * rr, dz * rr, 2.0, 4.0, a, 0.0, RADIO_AGUA)) return;
            }
            for (let k = 0; k < nT; k++) {
                const rr = r0 + 2.0 + k * 4.0;
                const p = pon(k < 1 ? 'pe_pasarela_baja' : 'pe_pasarela', dx * rr, dz * rr, a);
                ocupa.marca(p.x, p.z, 2.0, 4.0, a);
            }
            // el camino de tierra del borde de la plaza a la raiz de la pasarela
            const c0 = ALLANADO.radio - 2.0, c1 = r0 + 0.5;
            if (c1 > c0 + 2) caminos.push([dx * (c0 + c1) / 2, dz * (c0 + c1) / 2, 2.4, c1 - c0, mirando(dx, dz)]);
            // al final, un palafito (o una caseta sobre pilotes) mirando a la pasarela
            const fin = r0 + nT * 4.0;
            const n = iR === 0 ? 'pe_palafito_b' : eligePeso(azar, SOBRE_AGUA);
            const [w, d] = huellaDe(n);
            const rr = fin + d / 2 - 0.2;
            const x = dx * rr, z = dz * rr;
            if (ocupa.libre(x, z, w, d, a, 0.2, RADIO_AGUA)) {
                ocupa.marca(x, z, w, d, a);
                pon(n, x, z, a + PI);
            }
            // farolillos a los lados de la pasarela
            for (let k = 1; k < nT; k += 2) {
                const [ox, oz] = rot(1.25 * (k % 4 === 1 ? 1 : -1), 0, a);
                const rr2 = r0 + 2.0 + k * 4.0;
                ponSiCabe('pe_farolillo', dx * rr2 + ox, dz * rr2 + oz, a + PI / 2, -0.2, {}, RADIO_AGUA);
            }
        });
        // nenufares en el agua y juncos en la orilla
        for (let k = 0; k < 40; k++) {
            const t = angC + entre(azar, -1.4, 1.4);
            const rr = entre(azar, 48, 118);
            const x = Math.cos(t) * rr, z = Math.sin(t) * rr;
            const h = agua(x, z);
            if (h > 0.3) ponSiCabe('pe_nenufares', x, z, entre(azar, 0, 2 * PI), 0.0, {}, RADIO_AGUA);
            else if (h > -0.6 && h < 0.15) ponSiCabe('pe_juncos', x, z, entre(azar, 0, 2 * PI), -0.3, {}, RADIO_AGUA);
        }
        // un palafito suelto mas en la orilla, con los pilotes en el agua somera
        for (let k = 0; k < 30; k++) {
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
            const n = 'pe_palafito_a';
            const [w, d] = huellaDe(n);
            const rr = rs - 1.0;
            const x = dx * rr, z = dz * rr;
            const a = mirando(-dx, -dz);
            if (!ocupa.libre(x, z, w, d, a, 0.8, RADIO_AGUA)) continue;
            const [fx, fz] = rot(0, -d / 2, a);
            if (agua(x + fx, z + fz) > -0.1) continue;
            ocupa.marca(x, z, w, d, a);
            pon(n, x, z, a);
            break;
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
    for (const p of piezas.filter((qq) => qq.n === 'pe_tienda')) {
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
    const cant = piezas.find((qq) => qq.n === 'pe_cantina');
    if (cant) {
        const pu = an(cant, 'puerta')[0];
        if (pu) rutas.push(ruta([[pu[0] * 0.82, pu[2] * 0.82], [pu[0], pu[2]]]));
    }
    const carros = [{ n: 'pe_carro_cajas', ruta: ruta([[mcx + 3.0, mcz + filas * 1.5 + 2.0], [-22.5, -10], [-12, -21], [0, -23.5], [12, -21], [24, -10], [26.4, 0], [24, 10], [22.6, 0]].concat([[12, -21], [0, -23.5], [-12, -21], [-22.5, -10]])) }];
    if (azar() < 0.5) carros.push({ n: 'pe_carro_vacio', ruta: ruta([[0, -22.5], [0, -42]]) });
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
        const p = piezas.find((pp) => pp.n === 'pe_ranura' && pp.x === x && pp.z === z);
        return { n: qq.n, pos: [x, r2((p ? p.y : 0) + 0.14), z] };
    });
    const bahiasOut = bahias.map((b, i) => ({ n: i + 1, centro: [b.x, b.y, b.z], ancho: q % 2 ? 4.0 : 4.6, fondo: q % 2 ? 4.6 : 4.0 }));
    const pista = { centro: [0, r2(pPista.y), 0], radio: PISTA.radio };
    const balizas = an(pPista, 'baliza').map((a) => a.slice(0, 3).map(r2));
    const lucesBahia = bahias.map((b) => (an(b, 'luzbahia')[0] || [b.x, b.y + 2.5, b.z]).slice(0, 3).map(r2));
    return {
        semilla,
        tipo,
        estilo: 'exotico',
        manera: maneraFin,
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
 * Cota de cada pieza: lo pintado a ras; arboles, setas y rocas hundidos; las matas a ras del
 * centro; lo que va sobre pilotes con los pilotes hasta el suelo (o el fondo); nenufares a ras
 * del agua; la cantina y la tienda a la cota mas alta de su huella; el resto a la media con zocalo.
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
        const hr = (p.r || 0) % 2 ? [h[1], h[0]] : h;
        const cuartos = [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]].map(([fx, fz]) => suelo(p.x + fx * hr[0], p.z + fz * hr[1]));
        const bajo = Math.min(...pts, ...cuartos);
        const alto = Math.max(...pts);
        if (/^pe_(dig_|ranura|bahia|pista|charca)/.test(p.n)) p.y = r2(g + 0.01);
        else if (/^pe_(cipres|pino|paraguas|seta_|cristal)/.test(p.n)) p.y = r2(Math.min(pts[0] - 0.25, bajo + 0.35));
        else if (/^pe_(setas|planta|hoja|juncos|farolillo)/.test(p.n)) p.y = r2(pts[0] - 0.05);
        else if (/^pe_roca/.test(p.n)) p.y = r2(bajo - 0.4);
        else if (p.n === 'pe_nenufares') p.y = r2(bajo + 0.04);
        else if (/^pe_pasarela/.test(p.n)) p.y = r2(Math.max(alto - 0.3, bajo + 0.35));
        else if (/^pe_(palafito|caseta_pilote)/.test(p.n)) p.y = r2(Math.min(alto - 0.1, bajo + 1.0));
        else if (LOCAL.test(p.n)) {
            p.y = r2(alto + 0.02);
            if (alto - bajo > 0.3) p.cim = r2(alto - bajo + 0.5);
        } else {
            p.y = r2(g - 0.08);
            if (g - bajo > 0.3) p.cim = r2(g - bajo + 0.5);
        }
    }
}

module.exports = { genera, sitio, TIPOS, ALLANADO, PISTA, LOCAL };
