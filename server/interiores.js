'use strict';

// ============================================================
//  INTERIORES DE LA CANTINA Y LA TIENDA DE LOS PUEBLOS
//
//  Generador puro: de la cascara de un local (pb_cantina*, pb_tienda*,
//  huecas en tools/blender_pueblo_kit.py) y una semilla, la sala amueblada
//  con las piezas pbi_ del kit de interiores
//  (tools/blender_pueblo_interior_kit.py). Cada pueblo sale distinto:
//
//    - la PALETA (color del enlucido, del zocalo y de las telas) y el SUELO
//      (baldosa, losa o tablas);
//    - en la cantina: en que pared va la BARRA (y su largo), donde la TELE,
//      cuantas TRAGAPERRAS (2-5 segun la sala) y donde caben, si hay una
//      ARCADA de pilares y arcos, como se sienta la gente (mesas con
//      taburetes, o mesas bajas con cojines y alfombra), poyos de obra,
//      tapices, alacenas, faroles y trastos;
//    - en la tienda: el MOSTRADOR (el de la calle, si la cascara lo trae, o
//      uno dentro frente a la puerta), el genero de las estanterias
//      (chatarra, repuestos o viveres), banco de trabajo, vitrinas, montones
//      de chatarra y lo que cuelga del techo.
//
//  Todo cuadra con la fachada: se leen de las anclas de la cascara la sala,
//  las aberturas (puerta, mostrador a la calle), las ventanas que se ven por
//  dentro (vdentro) y el sitio del chatarrero (puestero). Nada tapa la
//  puerta, ni las ventanas, ni el paso.
//
//  Salida (en el marco de la pieza, como sus anclas):
//    { sala: [x0, y0, z0, x1, y1, z1], paleta,
//      piezas: [{n, x, y, z, r, e?: [sx, sy, sz], t?: '#rrggbb'}],
//      anclas: { luz, traga: [x, y, z, giro], tele: [x, y, z, ancho, alto, r], barra: [a, b],
//                camarero, parroquiano, chatarrero: [x, y, z, lado] },
//      solidos: [[cx, cy, cz, sx, sy, sz]] }       (ademas de las cajas de cada pieza)
//  `r` en cuartos de vuelta, como el resto del pueblo: el -Z de la pieza
//  mira hacia rq(0, -1, r). Las piezas de pared tienen la pared detras (+Z).
//  `e` estira la pieza en sus propios ejes. `t` es el tinte (solo teñibles).
// ============================================================

const KIT = require('./pueblo_kits.js');

const INT = KIT.interior || { suelo: 0.075, enganche: {}, tenibles: [] };
// El suelo de la sala va ALZA m por encima del terreno: la tierra pisada del pueblo (PuebloDesierto,
// +0,12 m sobre el relieve) lo tapaba. Los muebles se ponen encima (SUELO).
const ALZA = 0.12;
const SUELO = INT.suelo + ALZA;
const CELDA = 0.25;
// De la pared a la cara de la barra que da al camarero (el pasillo de detras, con el botellero).
const BARRA_D = 1.6;

const PALETAS = [
    { nombre: 'cal', pared: '#f2ece0', zocalo: '#9a4a2a', telas: ['#b8322a', '#2f5f8a', '#d9a32b', '#3d7a5a'] },
    { nombre: 'ocre', pared: '#e8c890', zocalo: '#6b4a2b', telas: ['#9b2d2d', '#e0b040', '#4a6b8a', '#7a3f6b'] },
    { nombre: 'añil', pared: '#c9d8ee', zocalo: '#2f4f8a', telas: ['#2f4f8a', '#d9a32b', '#b8322a', '#e9e0d0'] },
    { nombre: 'verdeagua', pared: '#cfe5d6', zocalo: '#2f6b5a', telas: ['#2f6b5a', '#c96a2b', '#e0c070', '#8a2f3f'] },
    { nombre: 'rosa', pared: '#efd2c4', zocalo: '#a0503a', telas: ['#a0503a', '#3a6a7a', '#d8b050', '#5a3f7a'] },
    { nombre: 'terracota', pared: '#d99a72', zocalo: '#5a2f1f', telas: ['#e8d8b0', '#2f5f6a', '#c03a2a', '#e0a030'] },
];
const SUELOS = ['pbi_suelo_baldosa', 'pbi_suelo_losa', 'pbi_suelo_tablas'];

function rng(semilla) {
    let s = (Math.floor(Math.abs(semilla)) >>> 0) ^ 0x1a7e510;
    return () => {
        s = (s + 0x6d2b79f5) >>> 0;
        let t = s;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}
const entre = (az, a, b) => a + (b - a) * az();
const elige = (az, l) => l[Math.floor(az() * l.length)];
const r2 = (v) => Math.round(v * 100) / 100;

function rq(x, z, lado) {
    for (let i = 0; i < ((lado % 4) + 4) % 4; i++) {
        const t = x;
        x = -z;
        z = t;
    }
    return [x, z];
}
function giroHacia(dx, dz) {
    if (Math.abs(dx) > Math.abs(dz)) return dx > 0 ? 1 : 3;
    return dz < 0 ? 0 : 2;
}

/** Las anclas de un tipo de una pieza de interior puesta (con su giro y su estiramiento). */
function anclasPieza(p, tipo) {
    const out = [];
    const e = p.e || [1, 1, 1];
    for (const a of ((KIT.anclas[p.n] || {})[tipo]) || []) {
        const [x, z] = rq(a[0] * e[0], a[2] * e[2], p.r);
        out.push([r2(p.x + x), r2(p.y + a[1] * e[1]), r2(p.z + z), ...a.slice(3)]);
    }
    return out;
}

/** Cajas solidas de una pieza de interior puesta: [cx, cy, cz, sx, sy, sz]. */
function cajasPieza(p) {
    const e = p.e || [1, 1, 1];
    return (KIT.piezas[p.n] || []).map((c) => {
        const [x, z] = rq(c[0] * e[0], c[2] * e[2], p.r);
        const sx = c[3] * e[0], sz = c[5] * e[2];
        const [w, d] = p.r % 2 ? [sz, sx] : [sx, sz];
        return [r2(p.x + x), r2(p.y + c[1] * e[1]), r2(p.z + z), r2(w), r2(c[4] * e[1]), r2(d)];
    });
}

// ------------------------------------------------------------
//  La sala
// ------------------------------------------------------------

class Sala {
    constructor(cascara, az) {
        const an = KIT.anclas[cascara] || {};
        const s = an.sala;
        if (!s || s.length < 2) throw new Error('la cascara ' + cascara + ' no tiene ancla sala');
        this.x0 = Math.min(s[0][0], s[1][0]); this.x1 = Math.max(s[0][0], s[1][0]);
        this.z0 = Math.min(s[0][2], s[1][2]); this.z1 = Math.max(s[0][2], s[1][2]);
        this.H = Math.max(s[0][1], s[1][1]);
        this.w = this.x1 - this.x0; this.d = this.z1 - this.z0;
        this.az = az;
        this.piezas = [];
        this.solidos = [];
        this.pilares = [];
        this.anclas = { luz: [], traga: [], tele: [], barra: [], camarero: [], parroquiano: [], chatarrero: [] };
        // Las cuatro paredes: la de delante (la de la puerta, z0) mira a +Z...
        this.paredes = {
            delante: { id: 'delante', r: 2, o: [this.x0, this.z0], dir: [1, 0], n: [0, 1], len: this.w },
            fondo: { id: 'fondo', r: 0, o: [this.x1, this.z1], dir: [-1, 0], n: [0, -1], len: this.w },
            izq: { id: 'izq', r: 1, o: [this.x0, this.z1], dir: [0, -1], n: [1, 0], len: this.d },
            dcha: { id: 'dcha', r: 3, o: [this.x1, this.z0], dir: [0, 1], n: [-1, 0], len: this.d },
        };
        for (const p of Object.values(this.paredes)) p.ocupado = [];      // tramos [t0, t1] ya usados
        // Lo que se abre en la fachada: puertas y mostradores (abertura) y ventanas (vdentro)
        this.aberturas = (an.abertura || []).map((a) => ({ xa: Math.min(a[0], a[3]), xb: Math.max(a[0], a[3]), ya: a[1], yb: a[4] }));
        this.ventanas = (an.vdentro || []).map((v) => ({ x: v[0], ya: v[1], w: v[3], yb: v[4] }));
        this.puestero = (an.puestero || [])[0] || null;
        // La rejilla del suelo
        this.nx = Math.ceil(this.w / CELDA); this.nz = Math.ceil(this.d / CELDA);
        this.rej = new Uint8Array(this.nx * this.nz);
        for (const a of this.aberturas) {
            const tramo = [a.xa - this.x0 - 0.15, a.xb - this.x0 + 0.15];
            this.paredes.delante.ocupado.push(tramo);
            // delante de una puerta, el paso libre; delante de un mostrador a la calle, el del chatarrero
            this.marca(a.xa - 0.35, a.xb + 0.35, this.z0, this.z0 + (a.ya < 0.3 ? 2.8 : 1.9));
        }
        for (const v of this.ventanas) this.paredes.delante.ocupado.push([v.x - v.w / 2 - this.x0 - 0.2, v.x + v.w / 2 - this.x0 + 0.2]);
    }

    // --- rejilla
    _celdas(x0, x1, z0, z1) {
        const i0 = Math.max(0, Math.floor((x0 - this.x0) / CELDA)), i1 = Math.min(this.nx - 1, Math.ceil((x1 - this.x0) / CELDA) - 1);
        const j0 = Math.max(0, Math.floor((z0 - this.z0) / CELDA)), j1 = Math.min(this.nz - 1, Math.ceil((z1 - this.z0) / CELDA) - 1);
        return [i0, i1, j0, j1];
    }
    libre(x0, x1, z0, z1) {
        if (x0 < this.x0 - 1e-6 || x1 > this.x1 + 1e-6 || z0 < this.z0 - 1e-6 || z1 > this.z1 + 1e-6) return false;
        const [i0, i1, j0, j1] = this._celdas(x0 + 0.01, x1 - 0.01, z0 + 0.01, z1 - 0.01);
        for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) if (this.rej[j * this.nx + i]) return false;
        return true;
    }
    marca(x0, x1, z0, z1) {
        const [i0, i1, j0, j1] = this._celdas(x0 + 0.01, x1 - 0.01, z0 + 0.01, z1 - 0.01);
        for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) this.rej[j * this.nx + i] = 1;
    }
    /** Rectangulo en planta (x0, x1, z0, z1) de lo que ocupa desde la pared `p`, del tramo [t0, t1] y de fondo d0..d1. */
    rect(p, t0, t1, d0, d1) {
        const a = this.punto(p, t0, d0), b = this.punto(p, t1, d1);
        return [Math.min(a[0], b[0]), Math.max(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[1], b[1])];
    }
    punto(p, t, d) {
        return [p.o[0] + p.dir[0] * t + p.n[0] * d, p.o[1] + p.dir[1] * t + p.n[1] * d];
    }
    tramoLibre(p, t0, t1) {
        return t0 >= -1e-6 && t1 <= p.len + 1e-6 && !p.ocupado.some(([a, b]) => t0 < b && t1 > a);
    }

    // --- piezas
    pon(n, x, y, z, r, extra = {}) {
        const p = { n, x: r2(x), y: r2(y), z: r2(z), r: ((r % 4) + 4) % 4 };
        if (extra.e) p.e = extra.e.map(r2);
        if (extra.t) p.t = extra.t;
        this.piezas.push(p);
        for (const a of anclasPieza(p, 'luz')) this.anclas.luz.push(a);
        for (const a of anclasPieza(p, 'tele')) this.anclas.tele.push([...a, p.r]);
        return p;
    }
    /** Pieza de pared en el punto t de la pared p, a `d` de ella y a altura y. */
    enPared(n, p, t, y, d = 0, extra = {}) {
        const [x, z] = this.punto(p, t, d);
        return this.pon(n, x, y, z, p.r, extra);
    }

    /** Busca en las paredes (en ese orden) un tramo libre de `largo` con el suelo libre hasta `fondo`. */
    buscaTramo(ids, largo, fondo, paso = 0.25, desde = null) {
        const cands = [];
        for (const id of ids) {
            const p = this.paredes[id];
            for (let t = 0.15; t + largo <= p.len - 0.15 + 1e-6; t += paso) {
                if (!this.tramoLibre(p, t, t + largo)) continue;
                const [x0, x1, z0, z1] = this.rect(p, t, t + largo, 0, fondo);
                if (!this.libre(x0, x1, z0, z1)) continue;
                cands.push({ p, t });
            }
        }
        if (!cands.length) return null;
        if (desde === 'centro') {
            cands.sort((a, b) => Math.abs(a.t + largo / 2 - a.p.len / 2) - Math.abs(b.t + largo / 2 - b.p.len / 2));
            return cands[0];
        }
        return elige(this.az, cands);
    }
    ocupaTramo(p, t0, t1, fondo) {
        p.ocupado.push([t0, t1]);
        if (fondo > 0) {
            const [x0, x1, z0, z1] = this.rect(p, t0, t1, 0, fondo);
            this.marca(x0, x1, z0, z1);
        }
    }
}

// ------------------------------------------------------------
//  Lo comun: suelo, paredes, techo, ventanas, luces
// ------------------------------------------------------------

function cascaron(S, pal) {
    const az = S.az;
    // Suelo: solo cual (el cliente lo embaldosa con parches de 1 m: son mas de cien por sala)
    S.suelo = elige(az, SUELOS);
    S.solidos.push([r2((S.x0 + S.x1) / 2), r2((SUELO - 0.3) / 2), r2((S.z0 + S.z1) / 2), r2(S.w), r2(0.3 + SUELO), r2(S.d)]);
    // Paredes: enlucido de color arriba, zocalo abajo y una moldura; en la de delante, alrededor de los huecos
    const Z = 0.95;
    const huecosDelante = S.aberturas.map((a) => [a.xa - S.x0, a.xb - S.x0, a.ya, a.yb])
        .concat(S.ventanas.map((v) => [v.x - v.w / 2 - S.x0 - 0.12, v.x + v.w / 2 - S.x0 + 0.12, v.ya - 0.12, v.yb + 0.12]))
        .sort((a, b) => a[0] - b[0]);
    for (const p of Object.values(S.paredes)) {
        const huecos = p.id === 'delante' ? huecosDelante : [];
        const tramos = [];       // [t0, t1, y0, y1]
        let t = 0;
        for (const [a, b, ya, yb] of huecos) {
            if (a > t) tramos.push([t, a, 0, S.H]);
            if (ya > 0.05) tramos.push([Math.max(a, t), b, 0, ya]);
            tramos.push([Math.max(a, t), b, yb, S.H]);
            t = Math.max(t, b);
        }
        if (t < p.len) tramos.push([t, p.len, 0, S.H]);
        for (const [t0, t1, y0, y1] of tramos) {
            const L = t1 - t0;
            if (L < 0.05 || y1 - y0 < 0.05) continue;
            const tc = (t0 + t1) / 2;
            const zTop = Math.min(Z, y1);
            if (y0 < Z && zTop > y0) {
                S.enPared('pbi_zocalo', p, tc, y0, 0, { e: [L, zTop - y0, 1], t: pal.zocalo });
                if (y1 > Z + 0.08) S.enPared('pbi_moldura', p, tc, Z - 0.035, 0, { e: [L, 1, 1] });
            }
            const yE = Math.max(y0, Z);
            if (y1 > yE + 0.05) S.enPared('pbi_enlucido', p, tc, yE, 0, { e: [L, y1 - yE, 1], t: pal.pared });
        }
    }
    // Ventanas que se ven por dentro (cristal esmerilado)
    for (const v of S.ventanas) {
        S.enPared('pbi_ventana', S.paredes.delante, v.x - S.x0, v.ya, 0.02, { e: [v.w, v.yb - v.ya, 1] });
    }
    // Techo: entablado y vigas de lado a lado por lo estrecho
    S.pon('pbi_cielo', (S.x0 + S.x1) / 2, S.H, (S.z0 + S.z1) / 2, 0, { e: [S.w, 1, S.d] });
    const aLoAncho = S.w <= S.d;          // vigas paralelas a x si la sala es mas estrecha en x
    const largo = aLoAncho ? S.d : S.w;
    const nV = Math.max(2, Math.round(largo / entre(az, 1.0, 1.35)));
    for (let k = 0; k < nV; k++) {
        const s = (k + 0.5) / nV;
        if (aLoAncho) S.pon('pbi_viga', (S.x0 + S.x1) / 2, S.H - 0.03, S.z0 + s * S.d, 0, { e: [S.w, 1, 1] });
        else S.pon('pbi_viga', S.x0 + s * S.w, S.H - 0.03, (S.z0 + S.z1) / 2, 1, { e: [S.d, 1, 1] });
    }
}

/** Faroles colgados repartidos por la sala, lejos de las paredes. */
function faroles(S, n) {
    const cols = Math.max(1, Math.round(Math.sqrt(n * S.w / S.d)));
    const filas = Math.max(1, Math.ceil(n / cols));
    for (let j = 0; j < filas; j++) {
        for (let i = 0; i < cols; i++) {
            let x = S.x0 + (i + 0.5) * S.w / cols + entre(S.az, -0.3, 0.3);
            let z = S.z0 + (j + 0.5) * S.d / filas + entre(S.az, -0.3, 0.3);
            // que no cuelgue pegado a un pilar
            for (const [px, pz] of S.pilares) {
                const dx = x - px, dz = z - pz, dd = Math.hypot(dx, dz);
                if (dd < 1.0) { x = px + (dd > 0.01 ? dx / dd : 1) * 1.0; z = pz + (dd > 0.01 ? dz / dd : 0) * 1.0; }
            }
            S.pon('pbi_farol', x, S.H - 0.03, z, 0);
        }
    }
}

/** Arcada: una fila de pilares con arcos que cruza la sala (paralela a x si `enX`), donde no estorbe. */
function arcada(S, pal, enX, pos) {
    const az = S.az;
    const largo = enX ? S.w : S.d;
    const nTramos = Math.max(2, Math.round(largo / entre(az, 2.8, 3.6)));
    const apoyos = [0];
    for (let k = 1; k < nTramos; k++) {
        const t = k * largo / nTramos;
        const x = enX ? S.x0 + t : pos, z = enX ? pos : S.z0 + t;
        if (S.libre(x - 0.4, x + 0.4, z - 0.4, z + 0.4)) {
            apoyos.push(t);
            S.marca(x - 0.45, x + 0.45, z - 0.45, z + 0.45);
        }
    }
    apoyos.push(largo);
    if (apoyos.length < 3) return false;
    for (let k = 1; k < apoyos.length - 1; k++) {
        const t = apoyos[k];
        const x = enX ? S.x0 + t : pos, z = enX ? pos : S.z0 + t;
        S.pon('pbi_basa', x, SUELO, z, 0);
        S.pilares.push([x, z]);
        S.pon('pbi_pilar', x, SUELO, z, 0, { e: [1, S.H - SUELO, 1], t: pal.pared });
        S.pon('pbi_zapata', x, S.H, z, enX ? 0 : 1);
    }
    for (let k = 0; k < apoyos.length - 1; k++) {
        const a = apoyos[k] + (k === 0 ? 0 : 0.25), b = apoyos[k + 1] - (k === apoyos.length - 2 ? 0 : 0.25);
        const luz = (b - a) / 2;
        const arranque = Math.max(2.15, S.H - Math.min(1.25, 0.25 + luz * 0.42));
        const c = (a + b) / 2;
        const x = enX ? S.x0 + c : pos, z = enX ? pos : S.z0 + c;
        S.pon('pbi_arco', x, arranque, z, enX ? 0 : 1, { e: [luz, S.H - arranque, 1], t: pal.pared });
    }
    return true;
}

/** Trastos y adornos en lo que quede libre: en paredes (tapices, alacenas, faroles de pared) y rincones. */
function adornos(S, pal, cuantos, muros) {
    const az = S.az;
    for (let k = 0; k < cuantos; k++) {
        const q = az();
        if (q < 0.4) {
            const c = S.buscaTramo(muros, 1.5, 0.3);
            if (!c) continue;
            S.ocupaTramo(c.p, c.t, c.t + 1.5, 0);
            S.enPared('pbi_tapiz', c.p, c.t + 0.75, Math.min(S.H - 0.45, 3.1), 0.03, { t: elige(az, pal.telas) });
        } else if (q < 0.65) {
            const c = S.buscaTramo(muros, 1.3, 0.4);
            if (!c) continue;
            S.ocupaTramo(c.p, c.t, c.t + 1.3, 0.3);
            S.enPared('pbi_nicho', c.p, c.t + 0.65, SUELO, 0.02);
        } else {
            const c = S.buscaTramo(muros, 0.6, 0.6);
            if (!c) continue;
            S.ocupaTramo(c.p, c.t, c.t + 0.6, 0);
            S.enPared('pbi_farol_pared', c.p, c.t + 0.3, SUELO, 0.02);
        }
    }
    // rincones y huecos de pared con trastos de suelo
    const trastos = ['pbi_barriles', 'pbi_tinajas', 'pbi_planta', 'pbi_cajas'];
    for (let k = 0; k < Math.ceil(cuantos * 0.7); k++) {
        const n = elige(az, trastos);
        const h = KIT.huellas[n] || [1, 1];
        const c = S.buscaTramo(muros, h[0] + 0.1, h[1] + 0.2);
        if (!c) continue;
        S.ocupaTramo(c.p, c.t, c.t + h[0] + 0.1, h[1] + 0.2);
        const [x, z] = S.punto(c.p, c.t + (h[0] + 0.1) / 2, h[1] / 2 + 0.1);
        S.pon(n, x, SUELO, z, c.p.r);
    }
}

// ------------------------------------------------------------
//  La cantina
// ------------------------------------------------------------

function cantina(S, pal) {
    const az = S.az;
    const area = S.w * S.d;
    // 1. LA BARRA contra una pared (nunca la de la puerta), con hueco en una punta para pasar detras
    const paredesBarra = ['izq', 'dcha', 'fondo'].map((id) => S.paredes[id]).filter((p) => p.len >= 4.8);
    paredesBarra.sort(() => az() - 0.5);
    const pb = paredesBarra[0] || S.paredes.fondo;
    const L = Math.max(3, Math.min(Math.floor(pb.len - 1.4), Math.round(entre(az, 3.6, 6.5))));
    // la barra va pegada a un rincon; el paso del camarero queda en la otra punta
    const tbarra = az() < 0.5 ? 0.15 : pb.len - 0.15 - L;
    const conGrifos = Math.floor(az() * L);
    for (let k = 0; k < L; k++) {
        const n = k === conGrifos ? 'pbi_barra_grifos' : (k === (conGrifos + 2) % L && L > 2 ? 'pbi_barra_caja' : 'pbi_barra');
        S.enPared(n, pb, tbarra + k + 0.5, SUELO, BARRA_D);
    }
    S.ocupaTramo(pb, Math.max(0, tbarra - 0.2), Math.min(pb.len, tbarra + L + 1.3), 0);
    {
        const [x0, x1, z0, z1] = S.rect(pb, Math.max(0, tbarra - 0.2), Math.min(pb.len, tbarra + L + 0.2), 0, BARRA_D + 1.85);
        S.marca(x0, x1, z0, z1);
    }
    // el botellero detras, y taburetes delante
    const nBot = Math.max(1, Math.floor(L / 2));
    const tb = tbarra + (L - nBot * 2) / 2;
    for (let k = 0; k < nBot; k++) S.enPared('pbi_botellero', pb, tb + k * 2 + 1, SUELO, 0.02);
    for (let t = tbarra + 0.45; t < tbarra + L - 0.2; t += entre(az, 0.85, 1.0)) {
        const [x, z] = S.punto(pb, t, BARRA_D + 1.05);
        S.pon('pbi_taburete', x, SUELO, z, pb.r);
    }
    const gira = (pb.r + 2) % 4;        // de cara a la pared
    const pa = S.punto(pb, tbarra + 0.35, BARRA_D + 1.3), pz = S.punto(pb, tbarra + L - 0.35, BARRA_D + 1.3);
    S.anclas.barra.push([r2(pa[0]), SUELO, r2(pa[1])], [r2(pz[0]), SUELO, r2(pz[1])]);
    const cam = S.punto(pb, tbarra + L * entre(az, 0.35, 0.65), BARRA_D - 0.5);
    S.anclas.camarero.push([r2(cam[0]), SUELO, r2(cam[1]), gira]);
    const par = S.punto(pb, tbarra + L * entre(az, 0.2, 0.8), BARRA_D + 1.4);
    S.anclas.parroquiano.push([r2(par[0]), SUELO, r2(par[1]), pb.r]);

    // 2. LA TELE, en otra pared que no sea la de delante, centrada en lo que quede libre
    const otras = ['fondo', 'izq', 'dcha'].filter((id) => id !== pb.id);
    let tele = S.buscaTramo(otras.slice(0, 1), 3.9, 1.2, 0.25, 'centro') || S.buscaTramo(otras, 3.9, 1.2, 0.25, 'centro');
    if (tele) {
        S.ocupaTramo(tele.p, tele.t, tele.t + 3.9, 0);
        S.enPared('pbi_tele', tele.p, tele.t + 1.95, Math.min(0, S.H - 3.42), 0.02);
        if (az() < 0.6) {
            for (const dt of [0.95, 2.95]) {
                S.enPared('pbi_banco_obra', tele.p, tele.t + dt, SUELO, 0.02);
                S.enPared('pbi_colchon', tele.p, tele.t + dt, SUELO, 0.02, { t: elige(az, pal.telas) });
            }
            S.ocupaTramo(tele.p, tele.t, tele.t + 3.9, 0.7);
        }
        const mira = S.punto(tele.p, tele.t + 1.95 + entre(az, -1.2, 1.2), 2.6);
        if (S.libre(mira[0] - 0.3, mira[0] + 0.3, mira[1] - 0.3, mira[1] + 0.3)) {
            S.anclas.parroquiano.push([r2(mira[0]), SUELO, r2(mira[1]), (tele.p.r + 2) % 4]);
            S.marca(mira[0] - 0.35, mira[0] + 0.35, mira[1] - 0.35, mira[1] + 0.35);
        }
    }

    // 3. LAS TRAGAPERRAS (2-5), mejor en la pared de la puerta, a los lados
    const nTraga = Math.max(2, Math.min(5, Math.round(area / 32 + entre(az, -1.2, 1.2))));
    const muros = ['delante', ...otras];
    for (let k = 0; k < nTraga; k++) {
        const c = S.buscaTramo(muros, 1.0, 2.0);
        if (!c) break;
        S.ocupaTramo(c.p, c.t, c.t + 1.0, 0.9);
        const [x0, x1, z0, z1] = S.rect(c.p, c.t, c.t + 1.0, 0.9, 2.0);
        S.marca(x0, x1, z0, z1);
        const [x, z] = S.punto(c.p, c.t + 0.5, 0.42);
        S.anclas.traga.push([r2(x), SUELO + 0.025, r2(z), (c.p.r + 2) % 4]);
    }

    // 4. ARCADA si la sala es honda o muy larga
    if (S.d >= 9.5 && az() < 0.8) arcada(S, pal, true, S.z0 + S.d * entre(az, 0.5, 0.62));
    else if (S.w >= 15 && az() < 0.8) arcada(S, pal, false, S.x0 + S.w * entre(az, 0.42, 0.58));

    // 5. DONDE SE SIENTA LA GENTE
    const estilo = az() < 0.5 ? 'mesas' : (az() < 0.6 ? 'cojines' : 'mixto');
    const nMesas = Math.max(2, Math.round(area / 11));
    let puestas = 0;
    for (let intento = 0; intento < 160 && puestas < nMesas; intento++) {
        const cojines = estilo === 'cojines' || (estilo === 'mixto' && az() < 0.5);
        const rad = cojines ? 1.35 : 1.2;
        const x = entre(az, S.x0 + rad, S.x1 - rad), z = entre(az, S.z0 + rad, S.z1 - rad);
        if (!S.libre(x - rad, x + rad, z - rad, z + rad)) continue;
        S.marca(x - rad + 0.1, x + rad - 0.1, z - rad + 0.1, z + rad - 0.1);
        const giro = Math.floor(az() * 4);
        if (cojines) {
            S.pon(az() < 0.5 ? 'pbi_alfombra' : 'pbi_alfombra_b', x, SUELO, z, giro, { t: elige(az, pal.telas) });
            S.pon('pbi_mesa_baja', x, SUELO + 0.015, z, giro);
            for (let j = 0; j < 4; j++) {
                const ang = j * Math.PI / 2 + giro * Math.PI / 2;
                S.pon('pbi_cojin', x + Math.cos(ang) * 0.8, SUELO + 0.015, z + Math.sin(ang) * 0.8, j, { t: elige(az, pal.telas) });
            }
        } else {
            S.pon('pbi_mesa', x, SUELO, z, giro);
            const a0 = az() * 6.28;
            for (let j = 0; j < 3; j++) {
                const ang = a0 + j * 2.094 + entre(az, -0.3, 0.3);
                S.pon('pbi_taburete_bajo', x + Math.cos(ang) * 0.95, SUELO, z + Math.sin(ang) * 0.95, Math.floor(az() * 4));
            }
        }
        puestas++;
    }

    // 6. POYOS de obra en lo que quede de pared, ADORNOS y LUZ
    for (let k = 0; k < 2; k++) {
        const c = S.buscaTramo(otras, 2.1, 0.7);
        if (!c || az() < 0.35) continue;
        S.ocupaTramo(c.p, c.t, c.t + 2.1, 0.7);
        S.enPared('pbi_banco_obra', c.p, c.t + 1.05, SUELO, 0.02);
        S.enPared('pbi_colchon', c.p, c.t + 1.05, SUELO, 0.02, { t: elige(az, pal.telas) });
    }
    const rot = S.buscaTramo(['fondo', 'izq', 'dcha'], 1.8, 0, 0.25);
    if (rot) {
        S.ocupaTramo(rot.p, rot.t, rot.t + 1.8, 0);
        S.enPared('pbi_rotulo', rot.p, rot.t + 0.9, Math.min(2.2, S.H - 1.1), 0.02);
    }
    adornos(S, pal, Math.round(area / 18) + 2, muros);
    faroles(S, Math.max(3, Math.min(8, Math.round(area / 17))));
}

// ------------------------------------------------------------
//  La tienda
// ------------------------------------------------------------

const GENEROS = { chatarra: 'pbi_estanteria_chatarra', repuestos: 'pbi_estanteria_repuestos', viveres: 'pbi_estanteria_viveres' };

function tienda(S, pal) {
    const az = S.az;
    const area = S.w * S.d;
    const genero = az() < 0.5 ? 'chatarra' : (az() < 0.6 ? 'repuestos' : 'viveres');
    const otro = elige(az, Object.keys(GENEROS).filter((g) => g !== genero));
    // 1. EL MOSTRADOR: el de la calle (la cascara lo trae: puestero) o uno dentro, frente a la puerta
    if (S.puestero) {
        const [px, , pz] = S.puestero;
        S.anclas.chatarrero.push([r2(px), SUELO, r2(pz), 0]);
        S.marca(px - 0.5, px + 0.5, pz - 0.5, pz + 0.5);
    } else {
        const zc = S.z0 + S.d * entre(az, 0.5, 0.6);
        const anchoM = S.w >= 6.5 ? 4 : 2;
        const x0 = S.x0 + (S.w - anchoM) / 2 + entre(az, -0.3, 0.3);
        for (let k = 0; k < anchoM / 2; k++) {
            S.pon(az() < 0.5 ? 'pbi_mostrador' : 'pbi_mostrador_vitrina', x0 + 1 + k * 2, SUELO, zc, 0);
        }
        S.marca(x0 - 0.1, x0 + anchoM + 0.1, zc - 0.75, zc + 1.0);
        const px = x0 + entre(az, 0.6, anchoM - 0.6);
        S.anclas.chatarrero.push([r2(px), SUELO, r2(zc + 0.6), 0]);
        // y la zona del cliente, libre
        S.marca(x0, x0 + anchoM, zc - 1.6, zc - 0.75);
    }
    // 2. ESTANTERIAS por las paredes (el genero de la casa, y alguna de otro)
    const muros = ['fondo', 'izq', 'dcha'];
    const nEst = Math.max(2, Math.round((S.w + S.d) / 3.2));
    for (let k = 0; k < nEst; k++) {
        const c = S.buscaTramo(muros, 2.15, 0.6);
        if (!c) break;
        S.ocupaTramo(c.p, c.t, c.t + 2.15, 0.6);
        S.enPared(az() < 0.75 ? GENEROS[genero] : GENEROS[otro], c.p, c.t + 1.075, SUELO, 0.02);
    }
    // 3. BANCO DE TRABAJO
    const bt = S.buscaTramo(muros.concat(['delante']), 2.7, 1.5);
    if (bt) {
        S.ocupaTramo(bt.p, bt.t, bt.t + 2.7, 0.85);
        S.enPared('pbi_banco_trabajo', bt.p, bt.t + 1.35, SUELO, 0.02);
    }
    // 4. VITRINAS y CHATARRA por el suelo
    const nV = Math.round(entre(az, 0, Math.min(2, area / 25)));
    for (let k = 0, intento = 0; k < nV && intento < 60; intento++) {
        const giro = Math.floor(az() * 4);
        const [hw, hd] = giro % 2 ? [0.6, 1.2] : [1.2, 0.6];
        const x = entre(az, S.x0 + 1, S.x1 - 1), z = entre(az, S.z0 + 1.2, S.z1 - 1);
        if (!S.libre(x - hw / 2 - 0.7, x + hw / 2 + 0.7, z - hd / 2 - 0.7, z + hd / 2 + 0.7)) continue;
        S.marca(x - hw / 2 - 0.2, x + hw / 2 + 0.2, z - hd / 2 - 0.2, z + hd / 2 + 0.2);
        S.pon('pbi_vitrina', x, SUELO, z, giro);
        k++;
    }
    if (genero === 'chatarra' || az() < 0.5) {
        const c = S.buscaTramo(muros.concat(['delante']), 1.5, 1.3);
        if (c) {
            S.ocupaTramo(c.p, c.t, c.t + 1.5, 1.3);
            const [x, z] = S.punto(c.p, c.t + 0.75, 0.65);
            S.pon('pbi_chatarra', x, SUELO, z, c.p.r);
        }
    }
    // cajas de genero recien llegado, contra una pared o en un rincon
    if (az() < 0.75) {
        const c = S.buscaTramo(muros.concat(['delante']), 1.6, 1.1);
        if (c) {
            S.ocupaTramo(c.p, c.t, c.t + 1.6, 1.1);
            const [x, z] = S.punto(c.p, c.t + 0.8, 0.55);
            S.pon('pbi_cajas', x, SUELO, z, c.p.r);
        }
    }
    // 5. LO QUE CUELGA del techo
    for (let k = 0; k < (az() < 0.5 ? 1 : 2); k++) {
        const x = entre(az, S.x0 + 1.2, S.x1 - 1.2), z = entre(az, S.z0 + 1.5, S.z1 - 1.2);
        S.pon(az() < 0.5 ? 'pbi_motor' : 'pbi_helice', x, S.H - 0.03, z, Math.floor(az() * 4));
    }
    adornos(S, pal, Math.round(area / 16) + 1, muros.concat(['delante']));
    faroles(S, Math.max(2, Math.min(5, Math.round(area / 14))));
}

// ============================================================
//  EL TEMPLADO: cabañas de madera (pt_cantina, pt_tienda) con el kit pti_
//  (tools/blender_pueblo_interior_templado_kit.py). Cuatro laminas del usuario:
//  tablas anchas de madera calida, algun lienzo de paneles blancos con
//  remaches, porticos de color, chimenea de piedra o estufa de hierro con un
//  rincon de sofas y sillones, lamparas de jaula, tira de luz en el techo,
//  ventanales con vistas a un cañon, baldas con plantas, mapas y cuadros.
// ============================================================

const PALETAS_TEMPLADO = [
    { nombre: 'miel', madera: '#c4844a', panel: '#efe9df', acento: '#e0782a', tapiz: ['#b9b6ae', '#d8d0c0'], telas: ['#e0782a', '#f0b048', '#8a4a2e', '#e9e0d0'] },
    { nombre: 'nogal', madera: '#8a5434', panel: '#e8e2d6', acento: '#d8662a', tapiz: ['#8f8e8a', '#a8a399'], telas: ['#e07a2a', '#d9a32b', '#efe6d4', '#6b3a28'] },
    { nombre: 'cedro', madera: '#b0623a', panel: '#f0ece4', acento: '#2f7a8a', tapiz: ['#c9c3b5', '#9aa3a0'], telas: ['#2f7a8a', '#e0a040', '#b8442a', '#efe6d4'] },
    { nombre: 'pino', madera: '#cf9a5e', panel: '#ecebe6', acento: '#3d6b4a', tapiz: ['#a9aca4', '#c8c2b4'], telas: ['#3d6b4a', '#e0782a', '#d9b050', '#7a4a32'] },
    { nombre: 'ceniza', madera: '#a08a70', panel: '#f2f0ea', acento: '#e06a1a', tapiz: ['#7f8183', '#b0aea8'], telas: ['#e06a1a', '#f2c060', '#3a4a5a', '#e9e0d0'] },
    { nombre: 'brasa', madera: '#a85a34', panel: '#ece4d8', acento: '#a8322a', tapiz: ['#6f7b70', '#a39a8a'], telas: ['#a8322a', '#e09a2a', '#2f5f6a', '#efe6d4'] },
];
const SUELOS_TEMPLADO = ['pti_suelo_tablas', 'pti_suelo_ancho', 'pti_suelo_damero'];
// Lo que sale de la pared el forro de tablas (las piezas de pared van delante)
const FORRO = 0.035;

// ============================================================
//  EL EXOTICO: modulos blancos (pe_cantina, pe_tienda) con el kit pei_
//  (tools/blender_pueblo_interior_exotico_kit.py). Cinco laminas del usuario:
//  paneles blancos achaflanados con remaches, tiras de luz calida, costillas
//  en el techo, remates naranjas, sofas azules, consolas con pantallas,
//  hologramas naranjas, capsulas encendidas, alguna pared de tablas (el
//  camarote), plantas moradas, estanterias de cultivo y ventanales al pantano
//  de setas. Usa las MISMAS funciones que el templado: el kit pei_ tiene una
//  pieza por cada pti_ (misma huella y anclas) y N() traduce el nombre.
// ============================================================

const PALETAS_EXOTICO = [
    // madera (la pared de tablas), panel (los paneles blancos), acento (porticos), tapiz (sofas), telas (cojines y alfombras)
    { nombre: 'nacar', madera: '#c4844a', panel: '#d9d5cc', acento: '#e8701e', tapiz: ['#4f7da0', '#5b8db0'], telas: ['#e8701e', '#f2efe8', '#3d6680', '#d9a32b'] },
    { nombre: 'perla', madera: '#a8683c', panel: '#d2d3d4', acento: '#e06a1a', tapiz: ['#3f6f8f', '#7a8a98'], telas: ['#e06a1a', '#2f5f7a', '#efe6d4', '#8a5ac0'] },
    { nombre: 'crema', madera: '#cf9a5e', panel: '#d8d0c2', acento: '#2f8a8a', tapiz: ['#5a86a8', '#4a6f8a'], telas: ['#2f8a8a', '#e0782a', '#f0e9dc', '#6a4a9a'] },
    { nombre: 'laboratorio', madera: '#9a6a44', panel: '#d6d6d6', acento: '#f07a12', tapiz: ['#e07a2a', '#c96a2a'], telas: ['#f07a12', '#e9e9e9', '#4a4f58', '#3d7a9a'] },
    { nombre: 'pantano', madera: '#8a5434', panel: '#cfd6d2', acento: '#3aa08a', tapiz: ['#3f6f8f', '#4f8a7a'], telas: ['#3aa08a', '#8a5ac0', '#e0b048', '#e6ece8'] },
    { nombre: 'atardecer', madera: '#b0623a', panel: '#dad2c8', acento: '#d8502a', tapiz: ['#5b7fa0', '#8a6a9a'], telas: ['#d8502a', '#f0b048', '#4a6f8a', '#f3ece4'] },
];
const SUELOS_EXOTICO = ['pei_suelo_placas', 'pei_suelo_franja', 'pei_suelo_tablas'];
// las piezas que en el exotico cambian de papel (el resto: pti_x -> pei_x)
const MAPA_EXOTICO = {
    pti_chimenea: 'pei_terrario', pti_estufa: 'pei_capsula', pti_lena: 'pei_maceta_cristal',
    pti_ventanal_geo: 'pei_ventanal_oct', pti_estanteria_herramientas: 'pei_estanteria_cultivo',
};
// el estilo de la sala que se esta generando (genera lo pone y lo quita)
let EXO = false;
/** El nombre de la pieza en el estilo en curso. */
function N(n) {
    return EXO && n.startsWith('pti_') ? (MAPA_EXOTICO[n] || 'pei_' + n.slice(4)) : n;
}

/** Pieza de suelo puesta en coordenadas de una pared: a `t` de su origen y `d` hacia la sala. */
function enSuelo(S, n, p, t, d, r, extra = {}) {
    const [x, z] = S.punto(p, t, d);
    return S.pon(n, x, SUELO, z, r, extra);
}

/** Paredes de tablas (o de paneles), zocalo, ventanas, techo de tablas, vigas, tira de luz y porticos. */
function cascaronMadera(S, pal) {
    const az = S.az;
    S.suelo = elige(az, EXO ? SUELOS_EXOTICO : SUELOS_TEMPLADO);
    S.solidos.push([r2((S.x0 + S.x1) / 2), r2((SUELO - 0.3) / 2), r2((S.z0 + S.z1) / 2), r2(S.w), r2(0.3 + SUELO), r2(S.d)]);
    const huecosDelante = S.aberturas.map((a) => [a.xa - S.x0, a.xb - S.x0, a.ya, a.yb])
        .concat(S.ventanas.map((v) => [v.x - v.w / 2 - S.x0 - 0.1, v.x + v.w / 2 - S.x0 + 0.1, v.ya - 0.12, v.yb + 0.12]))
        .sort((a, b) => a[0] - b[0]);
    // una pared (nunca la de la puerta) de paneles blancos con remaches, en algunas salas
    const conPaneles = az() < 0.45 ? elige(az, ['fondo', 'izq', 'dcha']) : null;
    for (const p of Object.values(S.paredes)) {
        const huecos = p.id === 'delante' ? huecosDelante : [];
        const tramos = [];
        let t = 0;
        for (const [a, b, ya, yb] of huecos) {
            if (a > t) tramos.push([t, a, 0, S.H]);
            if (ya > 0.05) tramos.push([Math.max(a, t), b, 0, ya]);
            tramos.push([Math.max(a, t), b, yb, S.H]);
            t = Math.max(t, b);
        }
        if (t < p.len) tramos.push([t, p.len, 0, S.H]);
        // (en el exotico al reves: todo de paneles blancos y, a veces, UNA pared de tablas, el camarote)
        const panel = EXO ? p.id !== conPaneles : p.id === conPaneles;
        for (const [t0, t1, y0, y1] of tramos) {
            const L = t1 - t0, h = y1 - y0;
            if (L < 0.05 || h < 0.05) continue;
            const n = Math.max(1, Math.ceil(L / (panel ? 1.3 : 2.0)));
            const m = Math.max(1, Math.round(h / (panel ? 1.15 : 1.0)));
            for (let i = 0; i < n; i++) {
                for (let j = 0; j < m; j++) {
                    S.enPared(panel ? N('pti_panel') : N('pti_tablas'), p, t0 + (i + 0.5) * L / n, y0 + j * h / m, 0,
                        { e: [L / n, h / m, 1], t: panel ? pal.panel : pal.madera });
                }
            }
            if (y0 < 0.05 && h > 0.5) S.enPared(N('pti_zocalo'), p, (t0 + t1) / 2, SUELO - 0.01, FORRO, { e: [L, 1, 1] });
        }
        if (panel && p.len > 3) S.enPared(N('pti_rejilla'), p, p.len * entre(az, 0.2, 0.8), S.H - 0.6, FORRO);
    }
    // ventanas de la fachada vistas por dentro
    for (const v of S.ventanas) {
        S.enPared(N('pti_ventana'), S.paredes.delante, v.x - S.x0, v.ya, FORRO, { e: [v.w, v.yb - v.ya, 1] });
    }
    // techo de tablas (losetas de 2 m) y vigas por lo estrecho
    const nx = Math.ceil(S.w / 2), nz = Math.ceil(S.d / 2);
    for (let i = 0; i < nx; i++) {
        for (let j = 0; j < nz; j++) {
            S.pon(N('pti_cielo'), S.x0 + (i + 0.5) * S.w / nx, S.H, S.z0 + (j + 0.5) * S.d / nz, 0, { e: [S.w / nx / 2, 1, S.d / nz / 2] });
        }
    }
    const aLoAncho = S.w <= S.d;
    const largo = aLoAncho ? S.d : S.w;
    const nV = Math.max(2, Math.round(largo / entre(az, 1.3, 1.7)));
    for (let k = 0; k < nV; k++) {
        const s = (k + 0.5) / nV;
        if (aLoAncho) S.pon(N('pti_viga'), (S.x0 + S.x1) / 2, S.H - 0.035, S.z0 + s * S.d, 0, { e: [S.w, 1, 1] });
        else S.pon(N('pti_viga'), S.x0 + s * S.w, S.H - 0.035, (S.z0 + S.z1) / 2, 1, { e: [S.d, 1, 1] });
    }
    // tira de luz calida alrededor del techo (lamina 2)
    if (az() < 0.55) {
        const y = S.H - 0.035;
        S.pon(N('pti_tira_led'), (S.x0 + S.x1) / 2, y, S.z0 + 0.2, 0, { e: [S.w - 0.5, 1, 1] });
        S.pon(N('pti_tira_led'), (S.x0 + S.x1) / 2, y, S.z1 - 0.2, 0, { e: [S.w - 0.5, 1, 1] });
        S.pon(N('pti_tira_led'), S.x0 + 0.2, y, (S.z0 + S.z1) / 2, 1, { e: [S.d - 0.5, 1, 1] });
        S.pon(N('pti_tira_led'), S.x1 - 0.2, y, (S.z0 + S.z1) / 2, 1, { e: [S.d - 0.5, 1, 1] });
    }

}

/** Porticos de color de pared a pared, por lo estrecho (lamina 4), donde no estorben (se ponen al final). */
function porticos(S, pal) {
    const az = S.az;
    if (az() >= 0.6) return;
    // todos los sitios donde caben los dos postes, en una direccion o en la otra
    const cands = [];
    for (const enX of [true, false]) {
        const [pa, pb] = enX ? [S.paredes.delante, S.paredes.fondo] : [S.paredes.izq, S.paredes.dcha];
        const L = enX ? S.w : S.d;
        for (let c0 = 1.0; c0 <= L - 1.0; c0 += 0.25) {
            const c = (enX ? S.x0 : S.z0) + c0;
            const ta = enX ? c - S.x0 : S.z1 - c, tb = enX ? S.x1 - c : c - S.z0;
            if (!S.tramoLibre(pa, ta - 0.3, ta + 0.3) || !S.tramoLibre(pb, tb - 0.3, tb + 0.3)) continue;
            if (!S.libre(...S.rect(pa, ta - 0.3, ta + 0.3, 0, 0.3)) || !S.libre(...S.rect(pb, tb - 0.3, tb + 0.3, 0, 0.3))) continue;
            cands.push({ enX, pa, pb, c, ta, tb });
        }
    }
    const n = Math.max(S.w, S.d) > 10 ? 2 : 1;
    const puestos = [];
    for (let k = 0; k < n && cands.length; k++) {
        const libres = cands.filter((q) => puestos.every((o) => o.enX !== q.enX ? false : Math.abs(o.c - q.c) > 3.0));
        if (!libres.length) break;
        const q = elige(az, libres);
        puestos.push(q);
        for (const [p, tt] of [[q.pa, q.ta], [q.pb, q.tb]]) {
            S.ocupaTramo(p, tt - 0.3, tt + 0.3, 0.3);
            S.enPared(N('pti_poste'), p, tt, 0, FORRO, { e: [1, S.H, 1], t: pal.acento });
            S.enPared(N('pti_cartela'), p, tt, S.H - 0.3 - 0.55, FORRO + 0.2, { t: pal.acento });
        }
        if (q.enX) S.pon(N('pti_dintel'), q.c, S.H - 0.01, (S.z0 + S.z1) / 2, 1, { e: [S.d, 1, 1], t: pal.acento });
        else S.pon(N('pti_dintel'), (S.x0 + S.x1) / 2, S.H - 0.01, q.c, 0, { e: [S.w, 1, 1], t: pal.acento });
    }
}

/** Lamparas de jaula colgadas, repartidas por la sala. */
function lamparas(S, n, pieza = N('pti_lampara')) {
    const cols = Math.max(1, Math.round(Math.sqrt(n * S.w / S.d)));
    const filas = Math.max(1, Math.ceil(n / cols));
    for (let j = 0; j < filas; j++) {
        for (let i = 0; i < cols; i++) {
            const x = S.x0 + (i + 0.5) * S.w / cols + entre(S.az, -0.3, 0.3);
            const z = S.z0 + (j + 0.5) * S.d / filas + entre(S.az, -0.3, 0.3);
            S.pon(pieza, x, S.H - 0.035, z, 0);
        }
    }
}

/** Un sofa o sillon con sus cojines (teñidos), en el suelo, de cara a `r`. */
function asiento(S, pal, n, x, z, r) {
    S.pon(n, x, SUELO, z, r, { t: elige(S.az, pal.tapiz) });
    const xs = n === N('pti_sofa') ? [-0.62, 0.62] : [0];
    for (const lx of xs) {
        const [dx, dz] = rq(lx + entre(S.az, -0.05, 0.05), 0.16, r);
        S.pon(N('pti_cojin'), x + dx, SUELO + 0.56, z + dz, r, { t: elige(S.az, pal.telas) });
    }
}

/** El fuego (chimenea o estufa) en una pared libre y el rincon de estar delante. */
function rinconFuego(S, pal, muros, chimenea) {
    const az = S.az;
    if (chimenea) {
        // con sillones a los lados (4,9 m de pared) o, si no caben, solo el sofa (3 m)
        let c = S.buscaTramo(muros, 4.9, 4.2, 0.25, 'centro');
        const ancho = c ? 4.9 : 3.0;
        if (!c) c = S.buscaTramo(muros, 3.0, 4.2, 0.25, 'centro');
        if (!c) return false;
        S.ocupaTramo(c.p, c.t, c.t + ancho, 4.2);
        const tc = c.t + ancho / 2, p = c.p;
        S.enPared(N('pti_chimenea'), p, tc, SUELO, 0.02 + FORRO);
        if (ancho > 4) enSuelo(S, N('pti_lena'), p, tc + (az() < 0.5 ? 1.55 : -1.55), 0.62 + FORRO, p.r + 1);
        enSuelo(S, ancho > 4 ? elige(az, [N('pti_alfombra'), N('pti_alfombra_b')]) : N('pti_alfombra_b'), p, tc, 2.5, p.r, { t: elige(az, pal.telas) });
        enSuelo(S, N('pti_mesa_centro'), p, tc, 2.35, p.r);
        const [sx, sz] = S.punto(p, tc, 3.6);
        asiento(S, pal, N('pti_sofa'), sx, sz, p.r + 2);
        for (const s of [-1, 1]) {
            if (ancho < 4 || az() < 0.25) continue;
            const [x, z] = S.punto(p, tc + s * 1.85, 2.35);
            asiento(S, pal, N('pti_sillon'), x, z, giroHacia(-s * p.dir[0], -s * p.dir[1]));
        }
        return true;
    }
    // la estufa con dos sillones delante o, si no caben, sola
    let c = S.buscaTramo(muros, 3.2, 3.5, 0.25, 'centro');
    if (!c) {
        c = S.buscaTramo(muros, 1.5, 1.4);
        if (!c) return false;
        S.ocupaTramo(c.p, c.t, c.t + 1.5, 1.4);
        S.enPared(N('pti_estufa'), c.p, c.t + 0.75, SUELO, FORRO);
        return true;
    }
    S.ocupaTramo(c.p, c.t, c.t + 3.2, 3.5);
    const tc = c.t + 1.6, p = c.p;
    S.enPared(N('pti_estufa'), p, tc, SUELO, FORRO);
    enSuelo(S, N('pti_lena'), p, tc + (az() < 0.5 ? 1.05 : -1.05), 0.62 + FORRO, p.r + 1);
    enSuelo(S, N('pti_alfombra_b'), p, tc, 2.4, p.r, { t: elige(az, pal.telas) });
    for (const s of [-1, 1]) {
        const [x, z] = S.punto(p, tc + s * 0.75, 2.6);
        asiento(S, pal, N('pti_sillon'), x, z, p.r + 2);
    }
    return true;
}

/** Un ventanal con vistas en una pared libre (geodesico, ancho u ojo de buey). */
function ventanal(S, muros, tipos) {
    const ANCHO = { [N('pti_ventanal_geo')]: 2.95, [N('pti_ventanal')]: 3.55, [N('pti_ojo_buey')]: 1.45 };
    let n = elige(S.az, tipos);
    const centro = S.az() < 0.6 ? 'centro' : null;
    let c = S.buscaTramo(muros, ANCHO[n], 0.9, 0.25, centro);
    if (!c && n !== N('pti_ojo_buey')) {
        n = N('pti_ojo_buey');            // si no cabe el grande, el redondo
        c = S.buscaTramo(muros, ANCHO[n], 0.9, 0.25, centro);
    }
    if (!c) return false;
    S.ocupaTramo(c.p, c.t, c.t + ANCHO[n], 0.9);
    S.enPared(n, c.p, c.t + ANCHO[n] / 2, 0, FORRO);
    return true;
}

/** Mesas de tablas con 2-4 sillas mirando a la mesa (y, si no caben, de dos sillas en menos sitio). */
function mesasConSillas(S, cuantas) {
    const az = S.az;
    let puestas = 0;
    for (const [rx, rz, enteras] of [[1.35, 1.15, true], [1.35, 0.7, false]]) {
        for (let intento = 0; intento < 160 && puestas < cuantas; intento++) {
            const x = entre(az, S.x0 + rx, S.x1 - rx), z = entre(az, S.z0 + rz, S.z1 - rz);
            if (!S.libre(x - rx, x + rx, z - rz, z + rz)) continue;
            S.marca(x - rx + 0.15, x + rx - 0.15, z - rz + 0.15, z + rz - 0.15);
            const giro = az() < 0.5 ? 0 : 2;
            S.pon(N('pti_mesa'), x, SUELO, z, giro);
            let sitios = [[0.95, 0], [-0.95, 0]];
            if (enteras) {
                sitios = [[0.95, 0], [-0.95, 0], [0, 0.75], [0, -0.75]].filter(() => az() < 0.8);
                if (sitios.length < 2) sitios = [[0.95, 0], [-0.95, 0]];
            }
            for (const [lx, lz] of sitios) {
                const [dx, dz] = rq(lx, lz, giro);
                S.pon(N('pti_silla'), x + dx + entre(az, -0.06, 0.06), SUELO, z + dz + entre(az, -0.06, 0.06), giroHacia(-dx, -dz));
            }
            puestas++;
        }
        if (puestas >= 2) break;
    }
}

/** Cuadros, mapas, baldas, apliques en las paredes y trastos por el suelo. */
function adornosMadera(S, pal, cuantos, muros) {
    const az = S.az;
    for (let k = 0; k < cuantos; k++) {
        const q = az();
        if (q < 0.3) {
            const b = az() < 0.5;
            const c = S.buscaTramo(muros, b ? 1.1 : 1.6, 0.3);
            if (!c) continue;
            S.ocupaTramo(c.p, c.t, c.t + (b ? 1.1 : 1.6), 0);
            S.enPared(b ? N('pti_cuadro_b') : N('pti_cuadro'), c.p, c.t + (b ? 0.55 : 0.8), Math.min(1.85, S.H - 1.0), FORRO);
        } else if (q < 0.45) {
            const c = S.buscaTramo(muros, 1.5, 0.3);
            if (!c) continue;
            S.ocupaTramo(c.p, c.t, c.t + 1.5, 0);
            S.enPared(N('pti_mapa'), c.p, c.t + 0.75, 1.75, FORRO);
        } else if (q < 0.7) {
            const c = S.buscaTramo(muros, 1.4, 0.4);
            if (!c) continue;
            S.ocupaTramo(c.p, c.t, c.t + 1.4, 0);
            S.enPared(N('pti_balda'), c.p, c.t + 0.7, 2.0, FORRO);
        } else {
            const c = S.buscaTramo(muros, 0.6, 0.5);
            if (!c) continue;
            S.ocupaTramo(c.p, c.t, c.t + 0.6, 0);
            S.enPared(N('pti_aplique'), c.p, c.t + 0.3, 2.1, FORRO);
        }
    }
    const trastos = [N('pti_barriles'), N('pti_cajas'), N('pti_planta'), N('pti_planta'), N('pti_lena')];
    for (let k = 0; k < Math.ceil(cuantos * 0.7); k++) {
        const n = elige(az, trastos);
        const h = KIT.huellas[n] || [1, 1];
        const c = S.buscaTramo(muros, h[0] + 0.1, h[1] + 0.2);
        if (!c) continue;
        S.ocupaTramo(c.p, c.t, c.t + h[0] + 0.1, h[1] + 0.2);
        enSuelo(S, n, c.p, c.t + (h[0] + 0.1) / 2, h[1] / 2 + 0.1 + FORRO, c.p.r);
    }
}

function cantinaMadera(S, pal) {
    const az = S.az;
    const area = S.w * S.d;
    // 1. LA BARRA contra una pared que no sea la de la puerta, pegada a un rincon
    const cands = ['izq', 'dcha', 'fondo'].map((id) => S.paredes[id]).filter((p) => p.len >= 4.8);
    cands.sort(() => az() - 0.5);
    const L0 = Math.round(entre(az, 3.6, 6.5));
    let pb = null, L = 0, tbarra = 0, rincon0 = true;
    for (const p of cands) {
        const pega0 = az() < 0.5;
        for (let l = Math.min(L0, Math.floor(p.len - 1.4)); l >= 3 && !pb; l--) {
            for (const r0 of (pega0 ? [true, false] : [false, true])) {
                const t = r0 ? 0.15 : p.len - 0.15 - l;
                const a = r0 ? t - 0.15 : t - 1.3, b = r0 ? t + l + 1.3 : t + l + 0.15;
                if (S.tramoLibre(p, Math.max(0, a), Math.min(p.len, b))) { pb = p; L = l; tbarra = t; rincon0 = r0; break; }
            }
        }
        if (pb) break;
    }
    if (!pb) { pb = S.paredes.fondo; L = 3; tbarra = 0.15; }
    const conGrifos = Math.floor(az() * L);
    for (let k = 0; k < L; k++) {
        const n = k === conGrifos ? N('pti_barra_grifos') : (k === (conGrifos + 2) % L && L > 2 ? N('pti_barra_caja') : N('pti_barra'));
        S.enPared(n, pb, tbarra + k + 0.5, SUELO, BARRA_D);
    }
    // el paso del camarero, en la punta que no da al rincon
    const pa = rincon0 ? tbarra - 0.15 : tbarra - 1.3, pz = rincon0 ? tbarra + L + 1.3 : tbarra + L + 0.15;
    S.ocupaTramo(pb, Math.max(0, pa), Math.min(pb.len, pz), 0);
    {
        const [x0, x1, z0, z1] = S.rect(pb, Math.max(0, pa), Math.min(pb.len, pz), 0, BARRA_D);
        S.marca(x0, x1, z0, z1);
        const [y0, y1, w0, w1] = S.rect(pb, Math.max(0, tbarra - 0.2), Math.min(pb.len, tbarra + L + 0.2), 0, BARRA_D + 1.85);
        S.marca(y0, y1, w0, w1);
    }
    const nBot = Math.max(1, Math.floor(L / 2));
    const tb = tbarra + (L - nBot * 2) / 2;
    for (let k = 0; k < nBot; k++) S.enPared(N('pti_botellero'), pb, tb + k * 2 + 1, SUELO, FORRO);
    for (let t = tbarra + 0.45; t < tbarra + L - 0.2; t += entre(az, 0.8, 0.95)) {
        const [x, z] = S.punto(pb, t, BARRA_D + 1.05);
        S.pon(N('pti_taburete'), x, SUELO, z, pb.r);
    }
    const gira = (pb.r + 2) % 4;
    const qa = S.punto(pb, tbarra + 0.35, BARRA_D + 1.3), qz = S.punto(pb, tbarra + L - 0.35, BARRA_D + 1.3);
    S.anclas.barra.push([r2(qa[0]), SUELO, r2(qa[1])], [r2(qz[0]), SUELO, r2(qz[1])]);
    const cam = S.punto(pb, tbarra + L * entre(az, 0.35, 0.65), BARRA_D - 0.5);
    S.anclas.camarero.push([r2(cam[0]), SUELO, r2(cam[1]), gira]);
    const par = S.punto(pb, tbarra + L * entre(az, 0.2, 0.8), BARRA_D + 1.4);
    S.anclas.parroquiano.push([r2(par[0]), SUELO, r2(par[1]), pb.r]);

    const otras = ['fondo', 'izq', 'dcha'].filter((id) => id !== pb.id);
    // 2. LA TELE, en otra pared (mejor en un costado: el fondo queda para el fuego), centrada
    const costados = otras.filter((id) => id !== 'fondo');
    const tele = S.buscaTramo(costados, 4.9, 1.2, 0.25, 'centro') || S.buscaTramo(otras, 4.9, 1.2, 0.25, 'centro');
    if (tele) {
        S.ocupaTramo(tele.p, tele.t, tele.t + 4.9, 0.4);
        S.enPared(N('pti_tele'), tele.p, tele.t + 2.45, Math.min(0, S.H - 3.42), FORRO);
        const mira = S.punto(tele.p, tele.t + 2.45 + entre(az, -1.2, 1.2), 2.6);
        if (S.libre(mira[0] - 0.3, mira[0] + 0.3, mira[1] - 0.3, mira[1] + 0.3)) {
            S.anclas.parroquiano.push([r2(mira[0]), SUELO, r2(mira[1]), (tele.p.r + 2) % 4]);
            S.marca(mira[0] - 0.35, mira[0] + 0.35, mira[1] - 0.35, mira[1] + 0.35);
        }
    }

    // 3. LAS TRAGAPERRAS (2-5): primero las que quepan en la pared de la puerta...
    const nTraga = Math.max(2, Math.min(5, Math.round(area / 32 + entre(az, -1.2, 1.2))));
    const muros = ['delante', ...otras];
    const traga = (ids) => {
        const c = S.buscaTramo(ids, 1.0, 2.0);
        if (!c) return false;
        S.ocupaTramo(c.p, c.t, c.t + 1.0, 0.9);
        const [x0, x1, z0, z1] = S.rect(c.p, c.t, c.t + 1.0, 0.9, 2.0);
        S.marca(x0, x1, z0, z1);
        const [x, z] = S.punto(c.p, c.t + 0.5, 0.42 + FORRO);
        S.anclas.traga.push([r2(x), SUELO + 0.025, r2(z), (c.p.r + 2) % 4]);
        return true;
    };
    while (S.anclas.traga.length < nTraga && traga(['delante']));

    // 4. EL FUEGO y el rincon de estar; 5. un VENTANAL con vistas (o dos en las salas grandes)
    rinconFuego(S, pal, otras, az() < 0.65) || rinconFuego(S, pal, otras, false);
    ventanal(S, otras, [N('pti_ventanal_geo'), N('pti_ventanal'), N('pti_ojo_buey')]);
    if (area > 90 && az() < 0.5) ventanal(S, otras, [N('pti_ojo_buey'), N('pti_ventanal')]);

    // ...y las que falten, donde quede sitio
    while (S.anclas.traga.length < nTraga && traga(muros));

    // 6. PORTICOS, MESAS con sillas, el ROTULO, ADORNOS y LUZ
    porticos(S, pal);
    mesasConSillas(S, Math.max(2, Math.round(area / 16)));
    const rot = S.buscaTramo(otras, 2.0, 0, 0.25);
    if (rot) {
        S.ocupaTramo(rot.p, rot.t, rot.t + 2.0, 0);
        S.enPared(N('pti_rotulo'), rot.p, rot.t + 1.0, Math.min(2.3, S.H - 1.05), FORRO);
    }
    adornosMadera(S, pal, Math.round(area / 16) + 2, muros);
    lamparas(S, Math.max(3, Math.min(6, Math.round(area / 19))));
}

const GENEROS_TEMPLADO = { herramientas: N('pti_estanteria_herramientas'), repuestos: N('pti_estanteria_repuestos'), viveres: N('pti_estanteria_viveres') };

function tiendaMadera(S, pal) {
    const az = S.az;
    const area = S.w * S.d;
    const genero = elige(az, Object.keys(GENEROS_TEMPLADO));
    const otro = elige(az, Object.keys(GENEROS_TEMPLADO).filter((g) => g !== genero));
    // 1. EL MOSTRADOR: el de la calle (la cascara lo trae) o uno dentro, frente a la puerta
    if (S.puestero) {
        const [px, , pz] = S.puestero;
        S.anclas.chatarrero.push([r2(px), SUELO, r2(pz), 0]);
        S.marca(px - 0.5, px + 0.5, pz - 0.5, pz + 0.5);
    } else {
        const zc = S.z0 + S.d * entre(az, 0.5, 0.6);
        const anchoM = S.w >= 6.5 ? 4 : 2;
        const x0 = S.x0 + (S.w - anchoM) / 2 + entre(az, -0.3, 0.3);
        for (let k = 0; k < anchoM / 2; k++) S.pon(az() < 0.5 ? N('pti_mostrador') : N('pti_mostrador_vitrina'), x0 + 1 + k * 2, SUELO, zc, 0);
        S.marca(x0 - 0.1, x0 + anchoM + 0.1, zc - 0.75, zc + 1.0);
        S.anclas.chatarrero.push([r2(x0 + entre(az, 0.6, anchoM - 0.6)), SUELO, r2(zc + 0.6), 0]);
        S.marca(x0, x0 + anchoM, zc - 1.6, zc - 0.75);
    }
    const muros = ['fondo', 'izq', 'dcha'];
    // y un mostrador de muestras en medio, de cara a la puerta (si cabe)
    if (S.puestero && az() < 0.7) {
        const vit = az() < 0.5;
        for (let intento = 0; intento < 30; intento++) {
            const x = entre(az, S.x0 + 1.6, S.x1 - 1.6), z = entre(az, S.z0 + 2.4, S.z1 - 1.8);
            if (!S.libre(x - 1.5, x + 1.5, z - 1.4, z + 0.9)) continue;
            S.pon(vit ? N('pti_mostrador_vitrina') : N('pti_mostrador'), x, SUELO, z, 0);
            S.marca(x - 1.5, x + 1.5, z - 1.4, z + 0.9);
            break;
        }
    }
    // 2. un VENTANAL (lo primero: necesita pared entera) y, a veces, la ESTUFA con dos sillones
    ventanal(S, muros, [N('pti_ventanal'), N('pti_ojo_buey'), N('pti_ojo_buey')]);
    if (az() < 0.5) rinconFuego(S, pal, muros, false);
    // 3. ESTANTERIAS del genero de la casa (y alguna de otro)
    const nEst = Math.max(2, Math.round((S.w + S.d) / 3.4));
    for (let k = 0; k < nEst; k++) {
        const c = S.buscaTramo(muros, 2.15, 0.6);
        if (!c) break;
        S.ocupaTramo(c.p, c.t, c.t + 2.15, 0.6);
        S.enPared(N(az() < 0.75 ? GENEROS_TEMPLADO[genero] : GENEROS_TEMPLADO[otro]), c.p, c.t + 1.075, SUELO, FORRO);
    }
    // 4. MESA DE TRABAJO con el mapa, y el APARADOR o la CONSOLA
    const bt = S.buscaTramo(muros.concat(['delante']), 2.5, 1.5);
    if (bt) {
        S.ocupaTramo(bt.p, bt.t, bt.t + 2.5, 0.85);
        S.enPared(N('pti_banco_trabajo'), bt.p, bt.t + 1.25, SUELO, FORRO);
    }
    const ap = az() < 0.5;
    const ca = S.buscaTramo(muros.concat(['delante']), ap ? 2.15 : 1.25, 1.3);
    if (ca) {
        S.ocupaTramo(ca.p, ca.t, ca.t + (ap ? 2.15 : 1.25), 0.7);
        S.enPared(ap ? N('pti_aparador') : N('pti_consola'), ca.p, ca.t + (ap ? 1.075 : 0.625), SUELO, FORRO);
    }
    // 5. CAJAS de genero y algun trasto
    for (const n of [N('pti_cajas'), N('pti_barriles')]) {
        if (az() < 0.3) continue;
        const h = KIT.huellas[n] || [1, 1];
        const c = S.buscaTramo(muros.concat(['delante']), h[0] + 0.1, h[1] + 0.3);
        if (!c) continue;
        S.ocupaTramo(c.p, c.t, c.t + h[0] + 0.1, h[1] + 0.3);
        enSuelo(S, n, c.p, c.t + (h[0] + 0.1) / 2, h[1] / 2 + 0.1 + FORRO, c.p.r);
    }
    porticos(S, pal);
    adornosMadera(S, pal, Math.round(area / 16) + 1, muros.concat(['delante']));
    lamparas(S, Math.max(2, Math.min(4, Math.round(area / 16))), az() < 0.6 ? N('pti_lampara') : N('pti_foco'));
}

// ------------------------------------------------------------

/** El interior de la cascara `n` (pb_cantina*, pb_tienda*, pt_cantina, pt_tienda, pe_cantina, pe_tienda) con la semilla `semilla`. */
function genera(n, semilla) {
    const az = rng(semilla);
    const S = new Sala(n, az);
    // (los exoticos, pe_, van con las funciones de madera y su propio kit pei_: ver N())
    // (y los del mar, pm_, con los mismos modulos blancos: el interior del exotico)
    const madera = n.startsWith('pt_') || n.startsWith('pe_') || n.startsWith('pm_');
    EXO = n.startsWith('pe_') || n.startsWith('pm_');
    const lista = EXO ? PALETAS_EXOTICO : (madera ? PALETAS_TEMPLADO : PALETAS);
    const pal = lista[Math.floor(az() * lista.length)];
    if (madera) {
        try {
            cascaronMadera(S, pal);
            if (/^p[bntem]_cantina/.test(n)) cantinaMadera(S, pal);
            else tiendaMadera(S, pal);
        } finally {
            EXO = false;
        }
    } else {
        cascaron(S, pal);
        if (/^p[bnt]_cantina/.test(n)) cantina(S, pal);
        else tienda(S, pal);
    }
    return {
        sala: [r2(S.x0), 0, r2(S.z0), r2(S.x1), r2(S.H), r2(S.z1)],
        paleta: pal.nombre,
        suelo: S.suelo,
        alza: ALZA,
        piezas: S.piezas,
        anclas: S.anclas,
        solidos: S.solidos,
    };
}

/** Todas las cajas solidas de un interior (las de sus piezas y las suyas). */
function solidosDe(int) {
    const out = int.solidos.slice();
    for (const p of int.piezas) for (const c of cajasPieza(p)) out.push(c);
    return out;
}

/**
 * El interior tal como viaja al cliente (Puestos.paraCliente): las piezas, que son casi todo el
 * peso, van en tablas en vez de objetos sueltos. `pz` = { n: [nombres], t: [tintes], q: [...] },
 * con q plano de 9 numeros por pieza: indice del nombre, indice del tinte (-1 sin tinte), x, y, z,
 * r, e[0], e[1], e[2]. Lo despliega LocalPueblo._piezas_de. No cambia nada de lo que se ve.
 */
function paraCliente(dentro) {
    if (!dentro || !Array.isArray(dentro.piezas)) return dentro;
    const nombres = [], tintes = [], q = [];
    const iN = new Map(), iT = new Map();
    const indice = (m, lista, v) => { if (!m.has(v)) { m.set(v, lista.length); lista.push(v); } return m.get(v); };
    for (const p of dentro.piezas) {
        const e = p.e || [1, 1, 1];
        q.push(indice(iN, nombres, p.n), p.t != null ? indice(iT, tintes, p.t) : -1,
            p.x || 0, p.y || 0, p.z || 0, p.r || 0, e[0], e[1], e[2]);
    }
    const out = Object.assign({}, dentro, { pz: { n: nombres, t: tintes, q } });
    delete out.piezas;
    return out;
}

module.exports = { genera, paraCliente, solidosDe, cajasPieza, anclasPieza, PALETAS, PALETAS_TEMPLADO, PALETAS_EXOTICO, SUELOS, SUELOS_TEMPLADO, SUELOS_EXOTICO, SUELO, ALZA };
