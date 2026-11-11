'use strict';

// ============================================================
//  ARMAS DE MANO
//
//  Lo que dispara el piloto a pie dentro de una estacion abandonada. El
//  disparo es instantaneo (un rayo, como el laser de la nave) y lo resuelve
//  el SERVIDOR: el cliente dice desde donde y hacia donde, el servidor le
//  pone la dispersion del arma, busca lo primero que cruza el rayo -una
//  pared, una caja, una persona- y avisa a todos de donde acabo.
//
//  Aqui solo hay geometria y numeros, sin red ni estado: server.js lleva la
//  cadencia, el cargador y la salud.
// ============================================================

const Ajustes = require('./ajustes');

// dano: puntos por impacto. cadencia: segundos entre disparos. cargador:
// celulas que caben. alcance: metros. dispersion: radianes de desvio
// maximo. recarga: segundos. modelo: el arma del personaje que se ve en la
// mano (Equipamiento.ARMAS).
// dispersion / dispersionCadera: el cono apuntando con la mira y sin apuntar.
// calorTiro / enfria: lo que abre el cono cada disparo seguido y lo que se
// cierra por segundo (la rafaga: el quinto tiro de un rifle a todo correr ya
// no va donde el primero). El cliente hace la misma cuenta para su cruz.
const ARMAS = {
    pistola_ligera: { dano: 18, cadencia: 0.35, cargador: 12, alcance: 40, dispersion: 0.006, dispersionCadera: 0.026,
        calorTiro: 0.22, enfria: 2.6, recarga: 1.4, modelo: 'Pistola' },
    blaster: { dano: 30, cadencia: 0.6, cargador: 8, alcance: 35, dispersion: 0.009, dispersionCadera: 0.034,
        calorTiro: 0.35, enfria: 2.2, recarga: 1.8, modelo: 'Pistola' },
    rifle_pulsos: { dano: 12, cadencia: 0.12, cargador: 30, alcance: 55, dispersion: 0.007, dispersionCadera: 0.032,
        calorTiro: 0.11, enfria: 2.0, recarga: 2.2, modelo: 'Rifle' },
    // El de las bases del desierto: casi sin dispersion apuntando con la
    // mira, y mucha desde la cadera. Un tiro a la cabeza tumba a cualquiera.
    rifle_precision: { dano: 95, cadencia: 1.4, cargador: 5, alcance: 450, dispersion: 0.0012, dispersionCadera: 0.07,
        calorTiro: 1.0, enfria: 1.1, recarga: 3.0, modelo: 'Rifle' },
};

// Antes la cabeza era todo lo que pasaba de esta altura; se deja por si
// alguien la lee. Ahora es una esfera (golpePersona).
const CABEZA = 1.5;
const MULT_CABEZA = 2;
const MULT_PIERNAS = 0.75;

/** La dispersion de un disparo: la de apuntar o, si la tiene, la de cadera. */
function dispersionDe(def, apunta) {
    if (!def) return 0;
    return !apunta && def.dispersionCadera ? def.dispersionCadera : def.dispersion;
}

/**
 * El cono de un disparo segun como se dispara (radianes). `estado`:
 *   apunta  con la mira (boton derecho)
 *   mueve   0..1, lo deprisa que va (1 = corriendo)
 *   salto   en el aire
 *   agacha  agachado
 *   calor   la rafaga (lo que lleva acumulado, calorAntes)
 * Apuntar y quieto es el cono del arma; desde la cadera, el ancho; moverse,
 * saltar y la rafaga lo abren y agacharse lo cierra. El cliente pinta la
 * cruz con la misma cuenta (fps/Balistica.gd).
 */
function dispersionTiro(def, estado = {}) {
    if (!def) return 0;
    const apunta = !!estado.apunta;
    const mueve = Math.max(0, Math.min(1, Number(estado.mueve) || 0));
    const calor = Math.max(0, Math.min(1.5, Number(estado.calor) || 0));
    let mult = 1 + mueve * (apunta ? 0.9 : 1.6) + (estado.salto ? 2.5 : 0) + calor * (apunta ? 0.8 : 1.4);
    if (estado.agacha) mult *= 0.72;
    return dispersionDe(def, apunta) * mult;
}

/** La rafaga que queda en `ahora` de la que habia en `tAntes` (ms). */
function calorAntes(def, calor, tAntes, ahora) {
    if (!def) return 0;
    return Math.max(0, (calor || 0) - Math.max(0, (ahora - (tAntes || 0)) / 1000) * (def.enfria || 2));
}

// Lo que mide una persona para un disparo: un cilindro vertical (piernas y
// torso) de los tobillos al cuello y, encima, la cabeza: una esfera.
// Agachada, todo mas bajo. Antes era un cilindro de 1,8 m con algo de mas
// de radio "por la red": por encima de un guardia agachado tras una caja se
// le seguia dando. El margen de la red lo pone ahora la compensacion de
// latencia (enTiempo).
const PERSONA_RADIO = 0.4;
const PERSONA_ALTO = 1.8;
const CUELLO = 1.5;
const CUELLO_AGACHADO = 0.98;
const CABEZA_Y = 1.66;
const CABEZA_Y_AGACHADO = 1.13;
const CABEZA_R = 0.19;
// Por debajo de esto (sobre los pies), las piernas.
const PIERNAS = 0.85;
const PIERNAS_AGACHADO = 0.45;
// Donde estan los ojos, sobre los pies: de ahi sale el disparo.
const OJOS = 1.6;
const OJOS_AGACHADO = 1.0;


/** Un vector unitario desviado como mucho `ang` radianes de `d`. */
function desvia(d, ang, azar) {
    if (!(ang > 0)) return d;
    return desviaCon(d, ang, azar(), azar());
}

// Dos ejes perpendiculares a d y un punto del disco: r1 da el radio (con
// raiz, para que el disco salga parejo) y r2 el angulo.
function desviaCon(d, ang, r1, r2) {
    const aux = Math.abs(d.y) < 0.9 ? { x: 0, y: 1, z: 0 } : { x: 1, y: 0, z: 0 };
    let u = cruz(d, aux);
    u = normaliza(u);
    const w = cruz(d, u);
    const r = ang * Math.sqrt(r1);
    const a = r2 * Math.PI * 2;
    const tu = Math.tan(r) * Math.cos(a);
    const tw = Math.tan(r) * Math.sin(a);
    return normaliza({ x: d.x + u.x * tu + w.x * tw, y: d.y + u.y * tu + w.y * tw, z: d.z + u.z * tu + w.z * tw });
}

// ------------------------------------------------------------
//  Dispersion con semilla
//
//  El cliente pinta el rayo en cuanto se aprieta el gatillo y el servidor
//  decide luego donde fue. Con el azar de cada uno, el rayo de la pantalla
//  y el de verdad no coincidian: se veia dar y no daba. Ahora los dos sacan
//  la desviacion de la misma semilla -la sal de la visita, que da el
//  servidor en s_mano_estado, y el numero de tiro- con el mismo generador
//  (mulberry32 en enteros de 32 bits; fps/Balistica.gd es la copia).
// ------------------------------------------------------------

function mulberry(semilla) {
    let s = semilla >>> 0;
    return () => {
        s = (s + 0x6D2B79F5) >>> 0;
        let t = Math.imul(s ^ (s >>> 15), s | 1) >>> 0;
        t = (t ^ (t + Math.imul(t ^ (t >>> 7), t | 61))) >>> 0;
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

/** La semilla del tiro numero `n` con la sal `sal`. */
function semillaTiro(sal, n) {
    return ((sal >>> 0) ^ Math.imul(n >>> 0, 0x9E3779B1)) >>> 0;
}

/** Desvia `d` como mucho `ang` con la semilla: igual aqui que en el cliente. */
function desviaSemilla(d, ang, semilla) {
    if (!(ang > 0)) return d;
    const r = mulberry(semilla);
    return desviaCon(d, ang, r(), r());
}

function cruz(a, b) {
    return { x: a.y * b.z - a.z * b.y, y: a.z * b.x - a.x * b.z, z: a.x * b.y - a.y * b.x };
}

function normaliza(v) {
    const l = Math.hypot(v.x, v.y, v.z) || 1;
    return { x: v.x / l, y: v.y / l, z: v.z / l };
}


/**
 * Donde entra el rayo o + d*t en la caja (centro c, medidas s), o Infinity.
 * El metodo de las franjas: el rayo esta dentro de la caja mientras este
 * dentro de las tres franjas a la vez.
 */
function rayoCaja(o, d, c, s) {
    let t0 = 0;
    let t1 = Infinity;
    for (const k of ['x', 'y', 'z']) {
        const min = c[k] - s[k] / 2;
        const max = c[k] + s[k] / 2;
        if (Math.abs(d[k]) < 1e-9) {
            if (o[k] < min || o[k] > max) return Infinity;
            continue;
        }
        let a = (min - o[k]) / d[k];
        let b = (max - o[k]) / d[k];
        if (a > b) { const x = a; a = b; b = x; }
        if (a > t0) t0 = a;
        if (b < t1) t1 = b;
        if (t0 > t1) return Infinity;
    }
    return t0;
}


// Donde entra el rayo en el cilindro vertical de radio PERSONA_RADIO con eje
// en (p.x, p.z), entre las alturas y0 e y1 (por el lado o por la tapa de
// arriba: un tiro desde una torre), o Infinity.
function rayoCilindro(o, d, p, y0, y1) {
    const R2 = PERSONA_RADIO * PERSONA_RADIO;
    const ox = o.x - p.x;
    const oz = o.z - p.z;
    const a = d.x * d.x + d.z * d.z;
    let mejor = Infinity;
    if (a > 1e-9) {
        const b = 2 * (ox * d.x + oz * d.z);
        const c = ox * ox + oz * oz - R2;
        const disc = b * b - 4 * a * c;
        if (disc >= 0) {
            const r = Math.sqrt(disc);
            for (const t of [(-b - r) / (2 * a), (-b + r) / (2 * a)]) {
                if (t < 0) continue;
                const y = o.y + d.y * t;
                if (y >= y0 && y <= y1) { mejor = t; break; }
            }
        }
    }
    if (Math.abs(d.y) > 1e-9) {
        const t = (y1 - o.y) / d.y;
        if (t >= 0 && t < mejor) {
            const x = ox + d.x * t, z = oz + d.z * t;
            if (x * x + z * z <= R2) mejor = t;
        }
    }
    return mejor;
}

// Donde entra el rayo en la esfera de centro c y radio r, o Infinity.
function rayoEsfera(o, d, c, r) {
    const ox = o.x - c.x, oy = o.y - c.y, oz = o.z - c.z;
    const b = ox * d.x + oy * d.y + oz * d.z;
    const disc = b * b - (ox * ox + oy * oy + oz * oz - r * r);
    if (disc < 0) return Infinity;
    const s = Math.sqrt(disc);
    if (-b - s >= 0) return -b - s;
    return -b + s >= 0 ? 0 : Infinity;
}

/**
 * Donde y en que zona entra el rayo en una persona con los pies en p (y
 * `p.agacha` si lo esta): {t, zona: 'cabeza'|'torso'|'piernas'} o null.
 */
function golpePersona(o, d, p) {
    const py = p.y || 0;
    const ag = !!p.agacha;
    const tc = rayoCilindro(o, d, p, py, py + (ag ? CUELLO_AGACHADO : CUELLO));
    const th = rayoEsfera(o, d, { x: p.x, y: py + (ag ? CABEZA_Y_AGACHADO : CABEZA_Y), z: p.z }, CABEZA_R);
    if (tc === Infinity && th === Infinity) return null;
    if (th <= tc) return { t: th, zona: 'cabeza' };
    const y = o.y + d.y * tc - py;
    return { t: tc, zona: y < (ag ? PIERNAS_AGACHADO : PIERNAS) ? 'piernas' : 'torso' };
}

/** Donde entra el rayo en una persona con los pies en p, o Infinity. */
function rayoPersona(o, d, p) {
    const g = golpePersona(o, d, p);
    return g ? g.t : Infinity;
}

/** Lo que multiplica el daño un tiro en `zona`. */
function multZona(zona, multCabeza = MULT_CABEZA) {
    return zona === 'cabeza' ? multCabeza : zona === 'piernas' ? Ajustes.valor('pie_mult_piernas') : 1;
}

/** Lo mas cerca que pasa de p un tiro de o a o + d*t (m). */
function distanciaRayo(o, d, t, p) {
    const vx = p.x - o.x, vy = p.y - o.y, vz = p.z - o.z;
    const k = Math.max(0, Math.min(t, vx * d.x + vy * d.y + vz * d.z));
    return Math.hypot(vx - d.x * k, vy - d.y * k, vz - d.z * k);
}


/**
 * Lo primero que cruza un disparo. `solidos`: cajas {c, s} de la estacion.
 * `personas`: [{id, x, y, z, agacha}] (pies). Devuelve {t, que: 'nada'|
 * 'pared'|'persona', id, cabeza, zona} (`zona`: cabeza, torso o piernas;
 * `cabeza`, si fue en la cabeza).
 */
function impacto(o, d, alcance, solidos, personas) {
    let mejor = { t: alcance, que: 'nada', id: '' };
    for (const caja of solidos) {
        const t = rayoCaja(o, d, caja.c, caja.s);
        if (t < mejor.t) mejor = { t, que: 'pared', id: '' };
    }
    return personaAntes(o, d, mejor, personas);
}

/** La persona que cruza el rayo antes que `mejor`, si la hay; si no, `mejor`. */
function personaAntes(o, d, mejor, personas) {
    for (const p of personas || []) {
        const g = golpePersona(o, d, p);
        if (g && g.t < mejor.t) mejor = { t: g.t, que: 'persona', id: p.id, cabeza: g.zona === 'cabeza', zona: g.zona };
    }
    return mejor;
}


// ------------------------------------------------------------
//  Compensacion de latencia
//
//  El cliente ve a los enemigos donde estaban hace un rato: lo que tarda en
//  llegar su posicion y lo que se suaviza al pintarla (100-200 ms). Si el
//  servidor mira el disparo contra donde estan AHORA, a uno que cruza
//  corriendo no se le da aunque la cruz este encima. La IA guarda donde
//  estuvo cada uno el ultimo segundo, y el disparo se mira contra donde
//  estaban cuando se apreto el gatillo: lo que el cliente dice que lleva de
//  retraso, con tope (si no, se podria disparar "al pasado").
// ------------------------------------------------------------

const HISTORIA_MS = 1000;
const REBOBINA_MAX_MS = 300;

/** Apunta donde estan ahora los blancos `lista` ([{id, x, y, z, agacha}]). */
function guardaHistoria(historia, ahora, lista) {
    historia.push({ t: ahora, m: new Map(lista.map((b) => [b.id, b])) });
    while (historia.length > 2 && historia[0].t < ahora - HISTORIA_MS) historia.shift();
}

/**
 * Los blancos `actuales` como estaban en el instante `t`, interpolando
 * entre las dos fotos de alrededor. El que no sale en la historia, como esta.
 */
function enTiempo(historia, t, actuales) {
    if (!historia || historia.length === 0 || !(t < historia[historia.length - 1].t)) return actuales;
    let k = historia.length - 1;
    while (k > 0 && historia[k - 1].t > t) k--;
    const b = historia[k];
    const a = k > 0 ? historia[k - 1] : null;
    const f = a ? Math.max(0, Math.min(1, (t - a.t) / Math.max(1, b.t - a.t))) : 1;
    return actuales.map((p) => {
        const pb = b.m.get(p.id);
        const pa = a ? a.m.get(p.id) : null;
        if (!pb) return p;
        if (!pa) return Object.assign({}, p, { x: pb.x, y: pb.y, z: pb.z, agacha: pb.agacha });
        return Object.assign({}, p, {
            x: pa.x + (pb.x - pa.x) * f, y: pa.y + (pb.y - pa.y) * f, z: pa.z + (pb.z - pa.z) * f,
            agacha: f < 0.5 ? pa.agacha : pb.agacha,
        });
    });
}

/**
 * La direccion de verdad del disparo de un piloto: la que apunta el cliente
 * (`data.dx/dy/dz`, sin dispersion) desviada con su semilla y el cono de
 * como dispara (data.apunta, data.mueve 0..1, data.salto; agachado lo dice
 * su pose, `ship.footAgacha`). Lleva en `ship` la sal de la visita
 * (manoSal), el ultimo numero de tiro (manoN) y la rafaga (manoCalor). Un
 * numero de tiro que no sigue a los anteriores no usa semilla (no se puede
 * elegir un tiro bueno saltandose numeros). Devuelve el vector unitario, o
 * null si el cliente no mando direccion.
 */
function tiroPiloto(ship, def, data, ahora, azar = Math.random) {
    const n2 = (k) => { const v = Number(data[k]); return Number.isFinite(v) ? v : 0; };
    const bruto = { x: n2('dx'), y: n2('dy'), z: n2('dz') };
    if (Math.hypot(bruto.x, bruto.y, bruto.z) < 1e-6) return null;
    if (!(ship.manoSal >>> 0)) ship.manoSal = (Math.floor(azar() * 4294967295) >>> 0) || 1;
    const calor = calorAntes(def, ship.manoCalor, ship.manoCalorT, ahora);
    const ang = dispersionTiro(def, { apunta: !!data.apunta, mueve: n2('mueve'), salto: !!data.salto,
        agacha: !!ship.footAgacha, calor });
    ship.manoCalor = calor + (def.calorTiro || 0.2);
    ship.manoCalorT = ahora;
    const n = Math.floor(n2('n'));
    const antes = ship.manoN || 0;
    const d = normaliza(bruto);
    if (n > antes && n - antes <= 8) {
        ship.manoN = n;
        return desviaSemilla(d, ang, semillaTiro(ship.manoSal, n));
    }
    return desvia(d, ang, azar);
}

/** Cuanto se rebobina un disparo: lo que dice el cliente, con tope. */
function rebobina(lag) {
    const v = Number(lag);
    return Number.isFinite(v) ? Math.max(0, Math.min(Ajustes.valor('pie_rebobina_max_ms'), v)) : 0;
}


module.exports = {
    ARMAS,
    PERSONA_RADIO,
    PERSONA_ALTO,
    OJOS,
    OJOS_AGACHADO,
    CABEZA,
    MULT_CABEZA,
    MULT_PIERNAS,
    REBOBINA_MAX_MS,
    dispersionDe,
    dispersionTiro,
    calorAntes,
    desvia,
    desviaSemilla,
    semillaTiro,
    mulberry,
    normaliza,
    rayoCaja,
    rayoPersona,
    golpePersona,
    personaAntes,
    multZona,
    distanciaRayo,
    impacto,
    guardaHistoria,
    enTiempo,
    rebobina,
    tiroPiloto,
};
