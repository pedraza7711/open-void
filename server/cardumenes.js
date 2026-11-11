/**
 * LOS CARDUMENES: bancos de peces que se mueven por el mar de los planetas.
 *
 * Cada planeta con agua (Mar.tieneMar) tiene POR_PLANETA bancos. Cada uno:
 *
 *   - nace en un sitio de mar abierto al azar, y la especie la decide el
 *     sitio (peces.js: fondo y latitud);
 *   - nada despacio en linea recta por la superficie y, cuando lo que tiene
 *     delante deja de ser mar, gira: nunca sale a tierra;
 *   - tiene una cantidad de peces; pescando se gasta, y a cero desaparece y
 *     pasado REPOSICION_MS nace otro lejos de todos los pilotos.
 *
 * Se pesca en el bucle (juego/bucle.js, "1c. PESCA"): con la red puesta, en
 * rasante sobre el banco. NO se guardan en disco: no son una propiedad del
 * mundo como un yacimiento sino algo vivo, y un reinicio que los recoloca
 * no le quita nada a nadie.
 *
 * Funciones puras sobre el planeta: se prueban sin el juego (tests/cardumenes.js).
 */
const Mar = require('./mar');
const Ajustes = require('./ajustes');
const Peces = require('./peces');

const POR_PLANETA = 6;
const RADIO = 120.0;                  // m: dentro de esto se pesca
const REPOSICION_MS = Number(process.env.NAVES_CARDUMEN_REPOSICION_MS) || 3 * 60 * 1000;
const LEJOS_DE_PILOTOS = 1500.0;      // m: el nuevo no nace a la vista
const ENTRE_BANCOS = 800.0;           // m entre dos bancos al nacer
const MIRA_DELANTE = 90.0;            // m: lo que mira antes de nadar
const INTENTOS = 300;

// planetId -> { bancos: [...], pendientes: [{ cuando }], seq }
const estado = new Map();

function arco(a, b, r) {
    const dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    return Math.acos(Math.max(-1, Math.min(1, dot))) * r;
}

function direccionAlAzar(azar) {
    const z = azar() * 2 - 1;
    const t = azar() * Math.PI * 2;
    const s = Math.sqrt(1 - z * z);
    return [s * Math.cos(t), z, s * Math.sin(t)];
}

/** Un rumbo tangente al azar en `d`. */
function rumboAlAzar(d, azar) {
    const semilla = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    const u = Mar.norm(Mar.cruz(semilla, d));
    const v = Mar.cruz(d, u);
    const a = azar() * Math.PI * 2;
    return [u[0] * Math.cos(a) + v[0] * Math.sin(a), u[1] * Math.cos(a) + v[1] * Math.sin(a),
        u[2] * Math.cos(a) + v[2] * Math.sin(a)];
}

/** El punto a `m` metros de `d` siguiendo el rumbo `h` (tangente). */
function avanza(d, h, m, r) {
    const ang = m / r;
    return Mar.norm([d[0] + h[0] * ang, d[1] + h[1] * ang, d[2] + h[2] * ang]);
}

/** El rumbo `h` vuelto a hacer tangente en `d` (se tuerce al moverse por la esfera). */
function tangente(h, d) {
    const k = h[0] * d[0] + h[1] * d[1] + h[2] * d[2];
    return Mar.norm([h[0] - d[0] * k, h[1] - d[1] * k, h[2] - d[2] * k]);
}

/** Gira `h` un angulo `a` alrededor de la vertical `d`. */
function gira(h, d, a) {
    const c = Math.cos(a), s = Math.sin(a);
    const x = Mar.cruz(d, h);
    return [h[0] * c + x[0] * s, h[1] * c + x[1] * s, h[2] * c + x[2] * s];
}

/** Un banco nuevo en mar abierto, o null si no se encuentra sitio. */
function nace(planeta, otros, pilotos, azar = Math.random, seq = 0) {
    if (!Mar.tieneMar(planeta)) return null;
    const r = planeta.radius || 7000.0;
    for (let i = 0; i < INTENTOS; i++) {
        const d = direccionAlAzar(azar);
        if (!Mar.discoEnMar(planeta, d, Ajustes.valor('cardumen_radio'), 1.0)) continue;
        if (otros.some((b) => arco(d, [b.nx, b.ny, b.nz], r) < ENTRE_BANCOS)) continue;
        if (pilotos.some((p) => arco(d, p, r) < LEJOS_DE_PILOTOS)) continue;
        const especie = Peces.elige(Mar.fondoRelativo(planeta, d), Math.abs(d[1]), azar);
        if (!especie) continue;
        const e = Peces.ESPECIES[especie];
        const cantidad = Math.round(e.cantidad[0] + azar() * (e.cantidad[1] - e.cantidad[0]));
        const h = rumboAlAzar(d, azar);
        return {
            id: planeta.id + '_banco_' + seq,
            especie,
            nx: d[0], ny: d[1], nz: d[2],
            hx: h[0], hy: h[1], hz: h[2],
            vel: Math.round((e.vel[0] + azar() * (e.vel[1] - e.vel[0])) * 100) / 100,
            radio: Ajustes.valor('cardumen_radio'),
            cantidad,
            restante: cantidad,
        };
    }
    return null;
}

/** Los bancos de un planeta, completando hasta POR_PLANETA. */
function prepara(planeta, azar = Math.random) {
    let e = estado.get(planeta.id);
    if (!e) { e = { bancos: [], pendientes: [], seq: 0 }; estado.set(planeta.id, e); }
    const cuota = Mar.tieneMar(planeta) ? Ajustes.valor('cardumen_por_planeta') : 0;
    while (e.bancos.length + e.pendientes.length < cuota) {
        const b = nace(planeta, e.bancos, [], azar, e.seq);
        if (!b) break;
        e.seq++;
        e.bancos.push(b);
    }
    return e.bancos;
}

function bancosDe(planeta) {
    const e = estado.get(planeta.id);
    return e ? e.bancos : [];
}

/**
 * Nada `dt` segundos. Si lo que tiene delante no es mar, gira (prueba
 * varios angulos, cada vez mas abiertos); si no encuentra salida, se da la
 * vuelta. Un poco de deriva para que no vayan en linea recta para siempre.
 */
function mueve(planeta, dt, azar = Math.random) {
    const r = planeta.radius || 7000.0;
    for (const b of bancosDe(planeta)) {
        let d = [b.nx, b.ny, b.nz];
        let h = tangente([b.hx, b.hy, b.hz], d);
        h = gira(h, d, (azar() - 0.5) * 0.15 * dt);
        if (!Mar.esMar(planeta, avanza(d, h, MIRA_DELANTE, r))) {
            let salida = null;
            for (const base of [0.6, 1.1, 1.6, 2.2, 2.8]) {
                const a = base * (azar() < 0.5 ? -1 : 1);
                const g = gira(h, d, a);
                if (Mar.esMar(planeta, avanza(d, g, MIRA_DELANTE, r))) { salida = g; break; }
                const g2 = gira(h, d, -a);
                if (Mar.esMar(planeta, avanza(d, g2, MIRA_DELANTE, r))) { salida = g2; break; }
            }
            h = salida || [-h[0], -h[1], -h[2]];
        }
        const nd = avanza(d, h, b.vel * dt, r);
        // Nunca a tierra: si el paso cae fuera del mar, se queda donde estaba.
        if (Mar.esMar(planeta, nd)) d = nd;
        h = tangente(h, d);
        b.nx = d[0]; b.ny = d[1]; b.nz = d[2];
        b.hx = h[0]; b.hy = h[1]; b.hz = h[2];
    }
}

/** El banco sobre el que esta la direccion `d`, o null. */
function bancoEn(planeta, d) {
    const r = planeta.radius || 7000.0;
    let mejor = null, md = Infinity;
    for (const b of bancosDe(planeta)) {
        const a = arco(d, [b.nx, b.ny, b.nz], r);
        if (a <= b.radio && a < md) { md = a; mejor = b; }
    }
    return mejor;
}

/** Se han sacado `n` peces de `b`. True si con esto se ha agotado. */
function pesca(planeta, b, n, ahora) {
    b.restante = Math.max(0, b.restante - n);
    if (b.restante > 0) return false;
    const e = estado.get(planeta.id);
    if (!e) return true;
    const i = e.bancos.indexOf(b);
    if (i >= 0) e.bancos.splice(i, 1);
    e.pendientes.push({ cuando: ahora + (Ajustes.valor('cardumen_reposicion_min') * 60000) });
    return true;
}

/** Hace nacer los bancos que ya tocan. Devuelve los planetas que cambiaron. */
function repone(planetas, pilotosDe, ahora, azar = Math.random) {
    const cambiados = [];
    for (const planeta of planetas) {
        const e = estado.get(planeta.id);
        if (!e || !e.pendientes.length) continue;
        let cambio = false;
        for (const p of e.pendientes.slice()) {
            if (p.cuando > ahora) continue;
            const b = nace(planeta, e.bancos, pilotosDe(planeta), azar, e.seq);
            if (!b) continue;
            e.seq++;
            e.bancos.push(b);
            e.pendientes.splice(e.pendientes.indexOf(p), 1);
            cambio = true;
        }
        if (cambio) cambiados.push(planeta);
    }
    return cambiados;
}

const r4 = (v) => Math.round(v * 1e6) / 1e6;

/** Lo que se le cuenta al cliente: con rumbo y velocidad, para que lo mueva entre mensajes. */
function paraCliente(b) {
    return {
        id: b.id, especie: b.especie, nx: r4(b.nx), ny: r4(b.ny), nz: r4(b.nz),
        hx: r4(b.hx), hy: r4(b.hy), hz: r4(b.hz), vel: b.vel, radio: b.radio,
        restante: b.restante, cantidad: b.cantidad,
    };
}

module.exports = {
    POR_PLANETA, RADIO, REPOSICION_MS, LEJOS_DE_PILOTOS, ENTRE_BANCOS,
    nace, prepara, bancosDe, mueve, bancoEn, pesca, repone, paraCliente, arco,
    _estado: () => estado,
};
