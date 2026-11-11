'use strict';

// ============================================================
//  PUEBLOS DEL DESIERTO: EL GENERADOR
//
//  En los planetas aridos y de cañones los puestos de carga no son un
//  modelo fijo sobre una losa: son PUEBLOS de adobe que salen de una
//  semilla (las laminas de referencia del usuario: casas de barro blanco y
//  terracota en escalones, mercado con toldos, pista con la nave, trineos
//  de carga, palmeras y deposito de agua). Dos pueblos no se parecen.
//
//  Es PURO y determinista, como bases.js: la misma semilla, el mismo tipo y
//  el mismo relieve dan el mismo pueblo. Lo corre solo el servidor; el
//  cliente recibe el plano hecho (PuebloDesierto.gd lo monta).
//
//  EL MARCO: el del puesto (puestos.js): origen en el centro de la plaza a
//  la cota del allanado, x y z sobre el plano tangente, y arriba. La pista
//  queda hacia -Z, la calle mayor sale hacia +Z.
//
//  EL SUELO. La plaza y la pista se ALLANAN (radio ALLANADO.radio con su
//  talud, la misma cuenta que la casa del jugador: Viviendas.sueloCasas);
//  fuera, cada pieza se asienta en el relieve de verdad con `suelo(x, z)` y
//  lleva un zocalo donde el terreno baja (como las bases del desierto).
//
//  LO QUE TIENE QUE SEGUIR FUNCIONANDO (contratos y cajas): el plano trae
//  `ranuras` (muelle de expedicion), `bahias` (entregas), `terminal` y
//  `pista` con la MISMA forma que los modelos antiguos de
//  puestos_modelos.json, y el mismo numero de ranuras y bahias que el tipo
//  tenia, para que las cajas guardadas sigan en su sitio.
//
//  LAS PIEZAS son las de tools/blender_pueblo_kit.py (client/assets/pueblo);
//  huellas, cajas solidas y anclas salen de pueblo_kit.json, que escribe ese
//  mismo script. Solo se giran en cuartos de vuelta (r: la pieza canonica
//  girada r cuartos N->E; su frente, -Z, acaba mirando a FRENTE[r]).
// ============================================================

const KIT = require('./pueblo_kits.js');
const Nieve = require('./pueblos_nieve.js');
const Templado = require('./pueblos_templado.js');
const Exotico = require('./pueblos_exotico.js');
const Interiores = require('./interiores.js');

// La plaza allanada: radio llano y talud (m). La pista (36 m) y la plaza
// caben dentro; el resto del pueblo baja o sube con el terreno.
const ALLANADO = { radio: 44.0, talud: 26.0 };
const PISTA = { centro: [0, 0, -21], radio: 20 };
// Hasta donde puede llegar una pieza (m desde el centro).
const RADIO_MAX = 98.0;

// Casas: forma -> peso (las grandes, menos). Cada una en acabado _b o _t.
const CASAS = { pb_casa_a: 3, pb_casa_b: 3, pb_casa_c: 3, pb_casa_d: 1.4, pb_torre: 1.2, pb_casa_e: 2, pb_casa_f: 1.6,
    pb_casa_g: 2.4, pb_casa_h: 1.8 };
// Lo que se asienta a la cota de su FACHADA (la puerta a ras de suelo).
const CON_FACHADA = /^pb_(casa|torre|cantina|tienda|almacen|cupula)/;
const COLORES = ['roja', 'azul', 'amarilla', 'naranja'];
const TRASTOS_TECHO = [
    // nombre, ancho, fondo, peso
    ['pb_parabolica', 1.4, 1.4, 3], ['pb_antena', 1.4, 1.0, 3], ['pb_panel_solar', 1.2, 1.3, 2.5], ['pb_molino', 1.4, 1.4, 1.5],
    ['pb_tanque_techo', 1.2, 1.2, 2], ['pb_cajas_techo', 2.0, 1.4, 2],
];

// Como de grande es cada tipo y que lleva de propio (las laminas: la colonia
// con huertos, palmeras y deposito de agua; el puerto con grua y
// contenedores; la estacion con cupulas y mastiles...).
const TIPOS = {
    colonia: { calle: [58, 70], cruce: 0.8, casas: 1.0, sabor: { pb_huerto: [3, 5], pb_tanque_agua: [1, 1], pb_palmera: [7, 11], pb_paneles: [0, 1] } },
    puerto_industrial: { calle: [48, 60], cruce: 0.6, casas: 0.9, sabor: { pb_grua: [1, 2], pb_contenedor: [4, 7], pb_bidones: [2, 3], pb_generador: [1, 1], pb_palmera: [1, 3] } },
    investigacion: { calle: [40, 52], cruce: 0.4, casas: 0.8, sabor: { pb_cupula: [2, 3], pb_mastil: [1, 2], pb_paneles: [2, 3], pb_generador: [1, 1], pb_palmera: [2, 4] } },
    deposito: { calle: [40, 50], cruce: 0.4, casas: 0.8, sabor: { pb_depositos: [2, 2], pb_contenedor: [2, 3], pb_generador: [1, 2], pb_cofres: [2, 3], pb_palmera: [1, 3] } },
    avanzado: { calle: [30, 40], cruce: 0.2, casas: 0.65, sabor: { pb_mastil: [1, 1], pb_paneles: [2, 3], pb_parabolica: [1, 2], pb_generador: [1, 1], pb_palmera: [1, 2] } },
};

// La cantina y la tienda: edificios huecos que se visitan (LocalPueblo.gd); cada pueblo
// saca uno de cada, y su interior lo genera server/interiores.js.
const VARIANTES = {
    pb_cantina: ['pb_cantina', 'pb_cantina_b', 'pb_cantina_c'],
    pb_tienda: ['pb_tienda', 'pb_tienda_b', 'pb_tienda_c'],
};
const LOCAL = /^p[bntem]_(cantina|tienda)(_[a-z])?$/;

// ------------------------------------------------------------
//  Utilidades
// ------------------------------------------------------------

function rng(semilla) {
    let s = (Math.floor(Math.abs(semilla)) >>> 0) ^ 0x51ab1e5;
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

/** (x, z) girado `lado` cuartos de vuelta N->E (igual que el kit de Blender). */
function rq(x, z, lado) {
    for (let i = 0; i < ((lado % 4) + 4) % 4; i++) {
        const t = x;
        x = -z;
        z = t;
    }
    return [x, z];
}

/** El giro que deja el frente de una pieza mirando a (dx, dz) (ejes). */
function giroHacia(dx, dz) {
    if (Math.abs(dx) > Math.abs(dz)) return dx > 0 ? 1 : 3;
    return dz < 0 ? 0 : 2;
}

/** Huella [x, z] de una pieza girada. */
function huella(n, r) {
    const h = KIT.huellas[n] || [2, 2];
    return r % 2 ? [h[1], h[0]] : [h[0], h[1]];
}

/** Las cajas solidas de una pieza puesta: [cx, cy, cz, sx, sy, sz]. */
function cajasDe(p) {
    if (p.a !== undefined) return cajasGiradas(p);
    const out = [];
    const s = p.s || 1;
    if (p.cim) {
        const [w, d] = huella(p.n, p.r);
        out.push([p.x, p.y - p.cim / 2, p.z, w * s, p.cim, d * s]);
    }
    for (const c of KIT.piezas[p.n] || []) {
        const [x, z] = rq(c[0] * s, c[2] * s, p.r);
        const sw = p.r % 2 ? [c[5], c[3]] : [c[3], c[5]];
        out.push([p.x + x, p.y + c[1] * s, p.z + z, sw[0] * s, c[4] * s, sw[1] * s]);
    }
    return out;
}

/**
 * Las cajas de una pieza con giro libre (`a`, pueblos de la nieve): cada caja del kit
 * girada, como la caja alineada que la envuelve (para pruebas y el servidor; el cliente
 * gira las suyas de verdad).
 */
function cajasGiradas(p) {
    const out = [];
    const s = p.s || 1;
    const c = Math.abs(Math.cos(p.a)), sn = Math.abs(Math.sin(p.a));
    const caja = (lx, ly, lz, sx, sy, sz) => {
        const [x, z] = Nieve.rot(lx, lz, p.a);
        out.push([p.x + x, (p.y || 0) + ly, p.z + z, sx * c + sz * sn, sy, sx * sn + sz * c]);
    };
    if (p.cim) {
        const [w, d] = KIT.huellas[p.n] || [2, 2];
        caja(0, -p.cim / 2, 0, w * s, p.cim, d * s);
    }
    for (const q of KIT.piezas[p.n] || []) caja(q[0] * s, q[1] * s, q[2] * s, q[3] * s, q[4] * s, q[5] * s);
    return out;
}

/** Las anclas de un tipo de una pieza puesta, en el marco del pueblo. */
function anclasDe(p, tipo) {
    if (p.a !== undefined) return Nieve.anclas(p, tipo);
    const out = [];
    const s = p.s || 1;
    for (const a of ((KIT.anclas[p.n] || {})[tipo]) || []) {
        const [x, z] = rq(a[0] * s, a[2] * s, p.r);
        const resto = a.slice(3);
        if (tipo === 'puerta') resto[0] = (resto[0] + p.r) % 4;
        if (tipo === 'techo' && p.r % 2) resto.reverse();
        out.push([p.x + x, (p.y || 0) + a[1] * s, p.z + z, ...resto]);
    }
    return out;
}

const r2 = (v) => Math.round(v * 100) / 100;

// ------------------------------------------------------------
//  Ocupacion: rectangulos en planta
// ------------------------------------------------------------

class Ocupa {
    constructor() { this.r = []; }

    libre(x, z, w, d, hol = 0) {
        const x0 = x - w / 2 - hol, x1 = x + w / 2 + hol, z0 = z - d / 2 - hol, z1 = z + d / 2 + hol;
        for (const [cx, cz] of [[x0, z0], [x1, z0], [x1, z1], [x0, z1]]) {
            if (Math.hypot(cx, cz) > RADIO_MAX) return false;
        }
        for (const q of this.r) {
            if (x0 < q[1] && x1 > q[0] && z0 < q[3] && z1 > q[2]) return false;
        }
        return true;
    }

    marca(x, z, w, d) {
        this.r.push([x - w / 2, x + w / 2, z - d / 2, z + d / 2]);
    }
}

// ------------------------------------------------------------
//  El generador
// ------------------------------------------------------------

/**
 * El plano de un pueblo. opciones:
 *   suelo(x, z)  cota local del terreno (ya allanado) bajo (x, z); sin
 *                ella, el plano y = 0 (bancos y pruebas)
 *   nRanuras     huecos del muelle (los del modelo antiguo del tipo)
 *   nBahias      bahias de entrega (idem)
 */
function genera(semilla, tipo, opciones = {}) {
    // Las bases polares de los planetas helados: su propio trazado (pueblos_nieve.js)
    if (opciones.estilo === 'nieve') return Nieve.genera(semilla, tipo, opciones);
    // Los templados: tres maneras segun el sitio (pueblos_templado.js)
    if (opciones.estilo === 'templado') return Templado.genera(semilla, tipo, opciones);
    // Los exoticos: el pantano alienigena de setas luminosas (pueblos_exotico.js)
    if (opciones.estilo === 'exotico') return Exotico.genera(semilla, tipo, opciones);
    // El mar abierto: los asentamientos flotantes (pueblos_mar.js)
    if (opciones.estilo === 'mar') return require('./pueblos_mar.js').genera(semilla, tipo, opciones);
    // Las terminales de viajeros (terminales.js): sin carga, con su propio trazado
    if (opciones.estilo === 'terminal') return require('./terminales.js').genera(semilla, tipo, opciones);
    const azar = rng(semilla);
    const suelo = opciones.suelo || (() => 0);
    const T = TIPOS[tipo] || TIPOS.colonia;
    const nRanuras = Math.max(1, opciones.nRanuras || 12);
    const nBahias = Math.max(1, Math.min(4, opciones.nBahias || 4));
    const ocupa = new Ocupa();
    const piezas = [];
    const pon = (n, x, z, r = 0, extra = {}) => {
        const p = Object.assign({ n, x: r2(x), y: 0, z: r2(z), r }, extra);
        piezas.push(p);
        return p;
    };
    const ponSiCabe = (n, x, z, r, hol = 0.6, extra = {}) => {
        const [w, d] = huella(n, r);
        if (!ocupa.libre(x, z, w, d, hol)) return null;
        ocupa.marca(x, z, w, d);
        return pon(n, x, z, r, extra);
    };

    // 1. LA PISTA y sus postes de baliza (en las dos esquinas que dan a la plaza)
    pon('pb_pista', PISTA.centro[0], PISTA.centro[2], 0);
    ocupa.marca(PISTA.centro[0], PISTA.centro[2], 39, 39);
    for (const s of [-1, 1]) ponSiCabe('pb_poste_baliza', s * 17.5, -0.6, 0, 0);

    // 2. EL MUELLE DE EXPEDICION: rejilla de ranuras con su numero pintado
    // delante, al oeste de la plaza. Ranuras a 2,4 m en x y 3 m en z.
    const cols = Math.min(6, Math.ceil(Math.sqrt(nRanuras * 1.5)));
    const filas = Math.ceil(nRanuras / cols);
    const mx0 = -10.5 - (cols - 1) * 2.4, mz0 = 3.5;
    const ranuras = [];
    for (let k = 0; k < nRanuras; k++) {
        const i = k % cols, j = Math.floor(k / cols);
        const x = mx0 + i * 2.4, z = mz0 + j * 3.0;
        pon('pb_ranura', x, z, 0);
        ranuras.push({ n: k + 1, x, z });
        // el numero, pintado en el pasillo de delante de la ranura
        const txt = String(k + 1);
        for (let c = 0; c < txt.length; c++) {
            const dx = (c - (txt.length - 1) / 2) * 0.42;
            pon('pb_dig_' + txt[c], x + dx, z - 1.42, 0, { s: 0.55 });
        }
    }
    ocupa.marca(mx0 + (cols - 1) * 1.2, mz0 + (filas - 1) * 1.5 - 0.6, cols * 2.4 + 1.0, filas * 3.0 + 1.6);

    // 3. LA TERMINAL DE CONTRATOS, entre la pista y el muelle, mirando a la pista
    const pTerm = pon('pb_terminal', -4.0, 1.4, 0);
    ocupa.marca(-4.0, 1.4, 3.0, 2.4);

    // 4. EL ALMACEN DE RECEPCION al este de la plaza, mirando al oeste, con
    // las bahias delante de sus puertas
    const ax = 25.0, az = 9.5;
    pon('pb_almacen', ax, az, 3);
    ocupa.marca(ax, az, 10.6, 22.6);
    const bahias = [];
    for (let k = 0; k < nBahias; k++) {
        const [lx, lz] = rq((k - 1.5) * 4.6, -5.0 - 2.45, 3);
        bahias.push(pon('pb_bahia', ax + lx, az + lz, 3));
    }
    ocupa.marca(ax - 5.0 - 2.45, az, 5.6, 19.0);

    // 5. LA CALLE MAYOR, hacia +Z desde la plaza, y quiza un cruce
    const w = entre(azar, 4.6, 5.8);
    const zs = 24.0;
    const L = entre(azar, T.calle[0], T.calle[1]);
    const ze = Math.min(zs + L, RADIO_MAX - 8);
    const zc = zs + (ze - zs) * entre(azar, 0.45, 0.62);
    const w2 = entre(azar, 3.8, 4.6);
    const cruce = azar() < T.cruce;
    // la calle y el cruce, vedados
    // (solo el carril del medio: en los bordes van los puestos del mercado)
    ocupa.marca(0, (zs + ze) / 2 + 2, Math.max(3.4, 2 * w - 6.6), ze - zs + 6);
    if (cruce) ocupa.marca(0, zc, 70, Math.max(3.0, 2 * w2 - 6.0));

    // Frentes: tramo recto donde se alinean casas mirando a la calle.
    // (x0, z0) -> (x1, z1) a lo largo del eje; `n` hacia la calle.
    const frentes = [];
    frentes.push({ id: 'mayor_izq', a: [-w, zs + 1], b: [-w, ze], n: [1, 0], mercado: 0.9, cables: true });
    frentes.push({ id: 'mayor_dcha', a: [w, zs + 1], b: [w, ze], n: [-1, 0], mercado: 0.9, cables: true });
    frentes.push({ id: 'plaza_n_izq', a: [-w - 1.0, zs], b: [-34, zs], n: [0, -1], mercado: 0.7 });
    frentes.push({ id: 'plaza_n_dcha', a: [w + 1.0, zs], b: [34, zs], n: [0, -1], mercado: 0.6 });
    frentes.push({ id: 'oeste', a: [-27, 20], b: [-27, -40], n: [1, 0], mercado: 0.15 });
    frentes.push({ id: 'este', a: [27, -4], b: [27, -40], n: [-1, 0], mercado: 0.1 });
    if (cruce) {
        frentes.push({ id: 'cruce_izq_s', a: [-w - 1, zc - w2], b: [-w - 30, zc - w2], n: [0, 1], mercado: 0.55 });
        frentes.push({ id: 'cruce_izq_n', a: [-w - 1, zc + w2], b: [-w - 30, zc + w2], n: [0, -1], mercado: 0.55 });
        frentes.push({ id: 'cruce_dcha_s', a: [w + 1, zc - w2], b: [w + 30, zc - w2], n: [0, 1], mercado: 0.55 });
        frentes.push({ id: 'cruce_dcha_n', a: [w + 1, zc + w2], b: [w + 30, zc + w2], n: [0, -1], mercado: 0.55 });
    }

    // Que casa toca: las especiales (cantina y tienda) van en la boca de la
    // calle mayor, una a cada lado.
    const especiales = { mayor_izq: azar() < 0.5 ? 'pb_cantina' : 'pb_tienda' };
    especiales.mayor_dcha = especiales.mayor_izq === 'pb_cantina' ? 'pb_tienda' : 'pb_cantina';
    // Que edificio de cantina y de tienda (VARIANTES), con su propio azar: el del pueblo no se toca.
    {
        const azv = rng(semilla ^ 0x7a71e5);
        const cual = { pb_cantina: elige(azv, VARIANTES.pb_cantina), pb_tienda: elige(azv, VARIANTES.pb_tienda) };
        for (const k of Object.keys(especiales)) especiales[k] = cual[especiales[k]];
    }
    const casas = [];
    const puestosMercado = [];
    // la que no cabe en su lado de la calle se prueba en los frentes de la plaza
    const pendientes = [];
    const puestas = new Set();
    for (const f of frentes) {
        const ax2 = f.b[0] - f.a[0], az2 = f.b[2 - 1] - f.a[1];
        const largo = Math.hypot(ax2, az2);
        const ux = ax2 / largo, uz = az2 / largo;
        const r = giroHacia(f.n[0], f.n[1]);
        let t = entre(azar, 0.0, 1.5);
        let primera = true;
        const esp = especiales[f.id] || (f.id.startsWith('mayor') ? undefined : pendientes[0]);
        while (t < largo - 2) {
            let n;
            if (primera && esp) n = esp;
            else if (azar() > T.casas) { t += entre(azar, 3, 7); continue; }
            else n = eligePeso(azar, CASAS) + (azar() < 0.55 ? '_b' : '_t');
            const [hw, hd] = huella(n, r);
            const ancho = Math.abs(ux) > 0.5 ? hw : hd;   // a lo largo del frente
            const fondo = Math.abs(ux) > 0.5 ? hd : hw;   // hacia atras
            if (t + ancho > largo + 1) { t += 2; continue; }
            const retranqueo = entre(azar, 0.0, 1.2);
            const cx = f.a[0] + ux * (t + ancho / 2) - f.n[0] * (retranqueo + fondo / 2);
            const cz = f.a[1] + uz * (t + ancho / 2) - f.n[1] * (retranqueo + fondo / 2);
            const p = ponSiCabe(n, cx, cz, r, 0.3);
            // (la cantina o la tienda que no cabe se prueba un poco mas alla: todo pueblo tiene las dos)
            if (!p) { t += 2.0; primera = primera && !!esp; continue; }
            p.frente = f.id;
            casas.push({ p, f });
            primera = false;
            if (n === esp) {
                puestas.add(n);
                if (pendientes.includes(n)) pendientes.splice(pendientes.indexOf(n), 1);
            }
            // La cantina y la tienda se visitan por dentro (LocalPueblo.gd): nada delante
            // de su puerta ni del mostrador de la tienda (sin tocar el azar: solo se vedan).
            if (LOCAL.test(n)) {
                const veda = (lx, lz, largo, fondo2) => {
                    const [qx, qz] = rq(lx, lz, p.r);
                    const girado = p.r % 2 === 1;
                    ocupa.marca(p.x + qx, p.z + qz, girado ? fondo2 : largo, girado ? largo : fondo2);
                };
                for (const a of (KIT.anclas[n] || {}).puerta || []) veda(a[0], a[2] - 1.4, 2.8, 3.6);
                // el mostrador a la calle (el chatarrero esta 1,15 m dentro de la fachada)
                for (const a of (KIT.anclas[n] || {}).puestero || []) veda(a[0], a[2] - 1.15 - 1.3, 4.8, 2.6);
                // y por dentro, amueblada con su propia semilla (server/interiores.js)
                p.dentro = Interiores.genera(n, (semilla ^ (n.length * 0x9e3779b1)) >>> 0);
            }
            // un puesto de mercado delante, mirando a la calle (el puestero
            // queda entre el puesto y la casa)
            if (!n.startsWith('pb_cantina') && azar() < f.mercado) {
                const nPuestos = ancho > 8.5 ? 2 : 1;
                for (let q = 0; q < nPuestos; q++) {
                    const forma = elige(azar, ['a', 'a', 'b', 'c', 'c']);
                    const pn = `pb_puesto_${forma}_${elige(azar, COLORES)}`;
                    const along = nPuestos === 1 ? t + ancho / 2 + entre(azar, -ancho / 4, ancho / 4) : t + ancho * (q ? 0.74 : 0.26);
                    const sx = f.a[0] + ux * along + f.n[0] * 1.6;
                    const sz = f.a[1] + uz * along + f.n[1] * 1.6;
                    const sp = ponSiCabe(pn, sx, sz, giroHacia(f.n[0], f.n[1]), 0.15);
                    if (sp) puestosMercado.push(sp);
                }
                // y trastos del puestero al lado
                if (azar() < 0.6) {
                    const along = t + (azar() < 0.5 ? 0.6 : ancho - 0.6);
                    const n2 = elige(azar, ['pb_cajas_a', 'pb_barriles_a', 'pb_cofres', 'pb_alfombra', 'pb_cajas_b']);
                    ponSiCabe(n2, f.a[0] + ux * along + f.n[0] * 1.3, f.a[1] + uz * along + f.n[1] * 1.3, r, 0.05);
                }
            } else if (azar() < 0.55) {
                const along = t + ancho / 2 + entre(azar, -ancho / 3, ancho / 3);
                const n2 = elige(azar, ['pb_cajas_a', 'pb_barriles_a', 'pb_barriles_b', 'pb_cajas_b', 'pb_cofres', 'pb_bidones', 'pb_banco', 'pb_alfombra']);
                ponSiCabe(n2, f.a[0] + ux * along + f.n[0] * 1.2, f.a[1] + uz * along + f.n[1] * 1.2, r, 0.1);
            }
            t += ancho + (azar() < 0.35 ? entre(azar, 0.0, 0.4) : entre(azar, 1.2, 4.5));
        }
        if (especiales[f.id] && !puestas.has(especiales[f.id])) pendientes.push(especiales[f.id]);
    }

    // 6. EL ARCO al final de la calle mayor (si cabe) y farolas a lo largo
    const pArco = ponSiCabe('pb_arco', 0, ze + 1.5, 0, 0) || null;
    for (let z = zs + 6; z < ze - 2; z += entre(azar, 10, 15)) {
        const s = azar() < 0.5 ? -1 : 1;
        ponSiCabe('pb_farola', s * (w - 0.6), z, s < 0 ? 1 : 3, 0.2);
    }

    // 7. ATREZZO DE LA PLAZA: trineos aparcados, cajas y barriles junto al
    // muelle y el almacen, carteles holograficos, puestos sueltos
    const plazaLibre = (n, x, z, r) => ponSiCabe(n, x, z, r, 0.4);
    plazaLibre('pb_trineo_cajas', -3.0, 9.5, entero(azar, 0, 1) * 2);
    plazaLibre('pb_trineo_vacio', 15.0, -1.5, 1);
    plazaLibre('pb_trineo_tec', 13.0, 19.0, 0);
    const sueltos = ['pb_cajas_a', 'pb_cajas_b', 'pb_cajas_c', 'pb_barriles_a', 'pb_barriles_b', 'pb_cofres', 'pb_bidones', 'pb_generador', 'pb_escombros'];
    for (let i = 0; i < 14; i++) {
        const ang = entre(azar, 0, Math.PI * 2);
        const rr = entre(azar, 8, 34);
        plazaLibre(elige(azar, sueltos), Math.cos(ang) * rr, Math.sin(ang) * rr + 4, entero(azar, 0, 3));
    }
    for (let i = 0; i < 6; i++) {
        const sp = plazaLibre(`pb_puesto_${elige(azar, ['a', 'b', 'c'])}_${elige(azar, COLORES)}`,
            entre(azar, -20, 12), entre(azar, 14, 21), 0);
        if (sp) puestosMercado.push(sp);
    }
    plazaLibre('pb_cartel_azul', entre(azar, 8, 16), entre(azar, 0, 4), 0);

    // 7b. CARGA ALREDEDOR DE LA PISTA (las laminas: cajas, cofres y trineos
    // esperando junto a la nave)
    const carga = ['pb_cajas_a', 'pb_cajas_b', 'pb_cajas_c', 'pb_cofres', 'pb_barriles_a', 'pb_bidones', 'pb_trineo_cajas', 'pb_trineo_tec'];
    for (let i = 0; i < 16; i++) {
        let x, z;
        const lado = azar();
        if (lado < 0.45) { x = entre(azar, -17, 17); z = entre(azar, 0.0, 1.6); }
        else if (lado < 0.72) { x = -entre(azar, 21.5, 24.5); z = entre(azar, -36, -4); }
        else { x = entre(azar, 21.5, 24.5); z = entre(azar, -36, -4); }
        plazaLibre(elige(azar, carga), x, z, entero(azar, 0, 3));
    }

    // 8. LO PROPIO DEL TIPO, fuera del anillo de casas
    const fuera = (n, rMin, rMax) => {
        for (let k = 0; k < 40; k++) {
            const ang = entre(azar, 0, Math.PI * 2);
            const rr = entre(azar, rMin, rMax);
            const x = Math.cos(ang) * rr, z = Math.sin(ang) * rr;
            // nada delante de la pista (por ahi entran las naves)
            if (z < -40 && Math.abs(x) < 22) continue;
            const r = giroHacia(-x, -z);
            const p = ponSiCabe(n, x, z, r, 1.0);
            if (p) return p;
        }
        return null;
    };
    for (const [n, [a, b]] of Object.entries(T.sabor)) {
        const cuantos = entero(azar, a, b);
        for (let i = 0; i < cuantos; i++) {
            if (n === 'pb_palmera') fuera(elige(azar, ['pb_palmera_a', 'pb_palmera_b', 'pb_palmera_c']), 30, 80);
            else fuera(n, 46, 92);
        }
    }
    if (tipo === 'colonia') {
        // las palmeras se juntan alrededor del deposito de agua (el oasis)
        const t = piezas.find((p) => p.n === 'pb_tanque_agua');
        if (t) {
            for (let i = 0; i < 5; i++) {
                const ang = entre(azar, 0, Math.PI * 2);
                ponSiCabe(elige(azar, ['pb_palmera_a', 'pb_palmera_b', 'pb_palmera_c']), t.x + Math.cos(ang) * entre(azar, 5, 9),
                    t.z + Math.sin(ang) * entre(azar, 5, 9), 0, 0.2);
            }
        }
    }
    for (let i = 0; i < entero(azar, 3, 6); i++) fuera(elige(azar, ['pb_arbusto_a', 'pb_arbusto_b']), 36, 95);
    for (let i = 0; i < entero(azar, 1, 3); i++) fuera('pb_escombros', 40, 90);
    for (let i = 0; i < entero(azar, 0, 2); i++) fuera(elige(azar, ['pb_paneles', 'pb_tanque_agua']), 50, 92);

    // 9. ASENTAR cada pieza en el terreno (antes de lo que va encima)
    asienta(piezas, suelo);

    // 10. TRASTOS DE AZOTEA sobre los huecos planos de cada casa
    const delTecho = [];
    for (const { p } of casas) {
        for (const a of anclasDe(p, 'techo')) {
            const [x, y, z, aw, ad] = a;
            if (azar() < 0.3) continue;
            let quedan = [aw, ad];
            const n = Math.min(2, aw * ad > 9 ? 2 : 1);
            for (let k = 0; k < n; k++) {
                const op = TRASTOS_TECHO.filter((t) => t[1] <= quedan[0] && t[2] <= quedan[1]);
                if (!op.length) break;
                const pesos = {};
                for (const t of op) pesos[t[0]] = t[3];
                const tn = eligePeso(azar, pesos);
                const td = TRASTOS_TECHO.find((t) => t[0] === tn);
                const dx = (k === 0 ? -1 : 1) * (aw - td[1]) / 2 * (n > 1 ? 1 : entre(azar, -0.5, 0.5));
                const dz = (ad - td[2]) / 2 * entre(azar, -0.8, 0.8);
                // `techo`: va sobre una casa (el banco no lo puede deducir de la y: una
                // casa asentada en una hondonada deja su azotea por debajo de 2 m).
                delTecho.push({ n: tn, x: r2(x + dx), y: r2(y), z: r2(z + dz), r: entero(azar, 0, 3), techo: 1 });
                quedan = [quedan[0] - td[1], quedan[1]];
            }
        }
    }
    piezas.push(...delTecho);

    // 11. CABLES Y GUIRNALDAS de farolillos entre casas enfrentadas de la
    // calle mayor (y alguna lona tendida de lado a lado)
    const cables = [];
    const izq = casas.filter((c) => c.f.id === 'mayor_izq').flatMap((c) => anclasDe(c.p, 'cable').filter((a) => a[0] > -w - 2.5));
    const dch = casas.filter((c) => c.f.id === 'mayor_dcha').flatMap((c) => anclasDe(c.p, 'cable').filter((a) => a[0] < w + 2.5));
    for (const a of izq) {
        const cands = dch.filter((b) => Math.abs(b[2] - a[2]) < 5);
        if (!cands.length || azar() < 0.25) continue;
        const b = elige(azar, cands);
        const t = azar();
        const tipoCable = t < 0.5 ? 'guirnalda' : t < 0.82 ? 'cable' : 'lona';
        cables.push({ t: tipoCable, a: a.slice(0, 3).map(r2), b: b.slice(0, 3).map(r2), caida: r2(tipoCable === 'lona' ? 0.5 : entre(azar, 0.6, 1.6)),
            c: tipoCable === 'lona' ? elige(azar, COLORES) : '' });
    }
    // cables sueltos entre casas vecinas del mismo lado (los de las laminas)
    for (const lado of [izq, dch]) {
        for (let i = 0; i + 1 < lado.length; i++) {
            if (azar() < 0.5) continue;
            const a = lado[i], b = lado[i + 1];
            if (Math.hypot(a[0] - b[0], a[2] - b[2]) > 14) continue;
            cables.push({ t: 'cable', a: a.slice(0, 3).map(r2), b: b.slice(0, 3).map(r2), caida: r2(entre(azar, 0.4, 1.0)), c: '' });
        }
    }

    // 12. LO QUE USA EL JUEGO, ya resuelto en el marco del pueblo
    const yTerm = pTerm.y;
    const terminal = {
        pos: [r2(pTerm.x), r2(yTerm), r2(pTerm.z - 1.0)],
        mira: [r2(pTerm.x), r2(yTerm + 1.35), r2(pTerm.z - 0.1)],
    };
    const ranurasOut = ranuras.map((q) => {
        const p = piezas.find((pp) => pp.n === 'pb_ranura' && pp.x === r2(q.x) && pp.z === r2(q.z));
        return { n: q.n, pos: [r2(q.x), r2((p ? p.y : 0) + 0.14), r2(q.z)] };
    });
    const bahiasOut = bahias.map((b, i) => ({
        n: i + 1, centro: [b.x, b.y, b.z],
        // ancho = medida en x, fondo = en z (cajas.js comprueba por ejes)
        ancho: b.r % 2 ? 4.6 : 4.0, fondo: b.r % 2 ? 4.0 : 4.6,
    }));
    const pPista = piezas.find((p) => p.n === 'pb_pista');
    const pista = { centro: [PISTA.centro[0], r2(pPista.y), PISTA.centro[2]], radio: PISTA.radio };

    const balizas = anclasDe(pPista, 'baliza').map((a) => a.slice(0, 3).map(r2));
    const lucesBahia = bahias.map((b) => (anclasDe(b, 'luzbahia')[0] || [b.x, b.y + 2.5, b.z]).slice(0, 3).map(r2));
    const luces = [];
    for (const p of piezas) for (const a of anclasDe(p, 'luz')) luces.push(a.map(r2));

    // La vida: puesteros (de pie tras su puesto, mirando a la calle),
    // rutas de paseantes por la calle mayor, el cruce y la plaza, y la ruta
    // de los trineos entre el muelle y el almacen.
    const puesteros = [];
    for (const p of puestosMercado.concat(piezas.filter((q) => q.n === 'pb_tienda'))) {
        for (const a of anclasDe(p, 'puestero')) puesteros.push([r2(a[0]), r2(a[1]), r2(a[2]), p.r]);
    }
    const cota = (x, z) => r2(suelo(x, z));
    const ruta = (pts) => pts.map(([x, z]) => [r2(x), cota(x, z), r2(z)]);
    const rutas = [
        ruta([[0, 4], [0, zs], [0, (zs + ze) / 2], [0, ze - 2]]),
        ruta([[-8, 16], [-18, 18], [-22, 0], [-14, -1], [-4, -1.5]]),
        ruta([[10, 2], [17, 6], [17, 16], [6, 20], [0, zs]]),
    ];
    if (cruce) rutas.push(ruta([[-w - 26, zc], [0, zc], [w + 26, zc]]));
    const trineos = [
        { n: 'pb_trineo_cajas', ruta: ruta([[mx0 + cols * 1.2, mz0 + filas * 3 + 1.5], [0, 13], [ax - 9, az], [ax - 9, az - 6], [4, -0.5], [mx0 + cols * 1.2, -0.5]]) },
    ];
    if (azar() < 0.6) trineos.push({ n: 'pb_trineo_tec', ruta: ruta([[0, zs - 2], [0, ze - 4]]) });

    // radio que cubre de verdad lo puesto
    let radio = 0;
    for (const p of piezas) {
        const [hw, hd] = huella(p.n, p.r);
        radio = Math.max(radio, Math.hypot(Math.abs(p.x) + hw / 2, Math.abs(p.z) + hd / 2));
    }

    return {
        semilla,
        tipo,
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
        cables,
        vida: { puesteros, rutas, trineos },
        calle: { w: r2(w), zs, ze: r2(ze), zc: cruce ? r2(zc) : null, w2: r2(w2) },
        // Tierra pisada (mas oscura y lisa que la arena): rectangulos [cx, cz, ancho, fondo]
        // que el cliente funde con el terreno por los bordes.
        suelos: [
            [0, 10, 50, 32], [0, r2((zs + ze) / 2), r2(2 * w + 1.5), r2(ze - zs + 6)],
            [-23, -20, 6, 38], [23, -20, 6, 38],
            ...(cruce ? [[0, r2(zc), 64, r2(2 * w2 + 1)]] : []),
        ],
        arco: !!pArco,
    };
}

/**
 * Pone cada pieza a la altura del terreno que pisa y apunta en `cim` cuanto
 * zocalo necesita donde el terreno baja (como bases.js): las de fachada, a la
 * cota de su puerta; el resto, a la media de su huella. Lo que va en una
 * azotea ya trae su y.
 */
function asienta(piezas, suelo) {
    for (const p of piezas) {
        const s = p.s || 1;
        const h = (KIT.huellas[p.n] || [2, 2]).map((v) => v * s);
        const pts = [[0, 0], [-h[0] / 2, -h[1] / 2], [h[0] / 2, -h[1] / 2], [h[0] / 2, h[1] / 2], [-h[0] / 2, h[1] / 2]]
            .map(([a, b]) => { const [x, z] = rq(a, b, p.r); return suelo(p.x + x, p.z + z); });
        let g;
        if (CON_FACHADA.test(p.n)) {
            const [fx, fz] = rq(0, -h[1] / 2, p.r);
            g = (suelo(p.x + fx, p.z + fz) + pts[0]) / 2;
        } else {
            g = pts.reduce((a, v) => a + v, 0) / pts.length;
        }
        const bajo = Math.min(...pts);
        // Las piezas pintadas en el suelo van a ras; el resto se hunde un
        // pelo para no flotar sobre un terreno que no es plano del todo.
        const pintada = /^pb_(dig_|ranura|bahia|pista)/.test(p.n);
        p.y = r2(g - (pintada ? -0.01 : 0.1));
        // Zocalo para TODA pieza que quede al aire (wipe del 15/10/2026: con el kit del
        // desierto tambien en planetas no aridos y los surcos de erosion, antenas,
        // molinos y parabolicas flotaban 3-4 m; banco puestos.js).
        if (!pintada && g - bajo > 0.3) {
            p.cim = r2(g - bajo + 0.5);
        }
    }
}

/** Las cajas solidas de todo el pueblo (cliente y pruebas). */
function solidosDe(plano) {
    const out = [];
    for (const p of plano.piezas) for (const c of cajasDe(p)) out.push(c);
    return out;
}

module.exports = {
    ALLANADO,
    PISTA,
    VARIANTES,
    LOCAL,
    TIPOS,
    KIT,
    genera,
    cajasDe,
    anclasDe,
    huella,
    rq,
    solidosDe,
};
