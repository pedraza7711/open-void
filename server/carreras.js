'use strict';

// ============================================================
//  CIRCUITOS DE CARRERAS DE SPEEDERS: EL GENERADOR
//
//  De una semilla sale un circuito entero: la pista (un lazo cerrado), sus
//  puertas de paso, la parrilla de salida, los obstaculos (arcos de roca,
//  rocas que estrechan la pista, agujas), el decorado (gradas, boxes,
//  banderines, el portico de salida), los pilotos de la casa que corren alli
//  y lo que cuesta y paga correr. Es PURO y determinista: lo corre solo el
//  servidor; el cliente recibe el plano hecho y lo monta (CircuitoCarreras.gd),
//  como las bases del desierto.
//
//  LA PISTA PRIMERO. La forma sale solo de la semilla (no del terreno): un
//  lazo de puntos de control alrededor del centro, suavizado con una
//  Catmull-Rom, remuestreado cada PASO metros y relajado hasta que ninguna
//  curva es mas cerrada que RMIN. El terreno no se toca: el speeder levita
//  y sigue el relieve, asi que la pista va por donde el suelo deja. Lo que
//  si mira el terreno es `mide`: que no pise agua, que las cuestas no sean
//  paredes y que la pista no vaya ladeada. carreras_mundo.js prueba la misma
//  forma en muchos sitios y giros y se queda con el que mejor la deja.
//
//  EL MARCO, como el de las bases: el plano tangente en el centro (x, z),
//  y hacia arriba. La pista va de la muestra 0 (la linea de salida, en
//  mitad de la recta mas larga) hacia delante; `lat` > 0 es a la DERECHA
//  del sentido de la marcha (der = (-tz, tx)), igual que en Speeder.gd.
// ============================================================

const PASO = 5.0;              // m entre muestras de la pista
const PUERTA_CADA = 220;       // m entre puertas, mas o menos
const ARRANQUE = 14;           // m de la linea a la primera fila de la parrilla
const FILA = 9;                // m entre filas de la parrilla

// Lo que el speeder S-03 da de si en una curva (Speeder.gd): gira entre
// GIRO_LENTO parado y GIRO_RAPIDO a tope (VEL_TURBO). Una curva de
// curvatura k se toma, como mucho, a la v con k*v = giro(v).
const VEL_TURBO = 55.6;
const GIRO_LENTO = 2.0;
const GIRO_RAPIDO = 0.75;
const EMPUJE = 17.0;
const FRENO = 38.0;

// Por categoria: lo largo, lo ancho, lo cerrado de las curvas, cuantas
// vueltas, cuantos de la casa, lo buenos que son y lo que cuesta.
const CATEGORIAS = {
    1: { nombre: 'Aficionados', largo: [2400, 3200], ancho: 30, rmin: 48, vueltas: 2, rivales: 3,
        habilidad: [0.78, 0.86], cuota: 150, chicanes: 2, arcos: [2, 3], agujas: 0 },
    2: { nombre: 'Profesional', largo: [2900, 3900], ancho: 26, rmin: 40, vueltas: 3, rivales: 5,
        habilidad: [0.84, 0.91], cuota: 600, chicanes: 4, arcos: [2, 4], agujas: 2 },
    3: { nombre: 'Gran Premio', largo: [3400, 4600], ancho: 22, rmin: 32, vueltas: 3, rivales: 7,
        habilidad: [0.89, 0.955], cuota: 2000, chicanes: 6, arcos: [3, 4], agujas: 5 },
};

const NOMBRES_SITIO = ['la Hoz Roja', 'Cañada Seca', 'los Arcos', 'el Pedregal', 'el Espinazo', 'la Rambla Vieja',
    'la Cuesta del Viento', 'las Tres Agujas', 'la Polvareda', 'la Chatarrería', 'el Desfiladero Mudo', 'Piedra Hueca',
    'la Garganta', 'los Cuervos', 'el Llano Quemado', 'Peñas Altas', 'la Herradura', 'el Barranco Largo',
    'los Colmillos', 'la Vieja Mina', 'el Salitral', 'Roca Partida', 'el Mirador', 'la Torca'];
const PREFIJOS = { 1: ['Circuito de', 'Carrera de', 'Rally de'], 2: ['Desafío de', 'Copa de', 'Circuito de'],
    3: ['Gran Premio de', 'Trofeo de', 'Gran Premio de'] };

// Los de la casa: nombre, mote y lo que llevan puesto (client/personaje/godot/conjuntos).
const PILOTOS = [
    ['Rook Varela', 'el Topo'], ['Nia Calder', 'Chispa'], ['Brann Okafor', 'el Martillo'], ['Sela Moru', 'la Viuda'],
    ['Tobi Ferro', 'Tuercas'], ['Ilya Dross', 'el Zorro'], ['Mara Quist', 'Polvorilla'], ['Juno Teske', 'la Hiena'],
    ['Dag Holm', 'el Lento'], ['Vex Arrin', 'Navaja'], ['Kai Benn', 'Ráfaga'], ['Oona Pell', 'la Muda'],
    ['Cass Ridley', 'el Cojo'], ['Zia Okon', 'Avispa'], ['Hector Lau', 'el Viejo'], ['Lin Sorrow', 'la Sombra'],
];
const ATUENDOS = ['Bandido_Swoop', 'Merodeador', 'Carronero', 'Mercenario_Clan', 'Tecnico', 'Cyborg_Mercenario'];
const COLORES = [[0.9, 0.25, 0.15], [0.95, 0.7, 0.1], [0.2, 0.55, 0.95], [0.3, 0.85, 0.35], [0.85, 0.3, 0.85],
    [0.95, 0.5, 0.15], [0.2, 0.85, 0.85], [0.95, 0.95, 0.95]];

function rng(semilla) {
    let s = (Math.floor(Math.abs(semilla)) >>> 0) ^ 0x2545f491;
    return () => {
        s = (s + 0x6d2b79f5) >>> 0;
        let t = s;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

const entre = (azar, a, b) => a + azar() * (b - a);
const elige = (azar, l) => l[Math.floor(azar() * l.length) % l.length];

// ------------------------------------------------------------
//  La forma
// ------------------------------------------------------------

/** Catmull-Rom centripeta cerrada por los puntos de control: polilinea fina. */
function catmull(ctrl, porTramo = 24) {
    const n = ctrl.length;
    const out = [];
    for (let i = 0; i < n; i++) {
        const p0 = ctrl[(i - 1 + n) % n], p1 = ctrl[i], p2 = ctrl[(i + 1) % n], p3 = ctrl[(i + 2) % n];
        const tj = (a, b) => Math.pow(Math.hypot(b[0] - a[0], b[1] - a[1]), 0.5) || 1e-3;
        const t0 = 0, t1 = t0 + tj(p0, p1), t2 = t1 + tj(p1, p2), t3 = t2 + tj(p2, p3);
        for (let k = 0; k < porTramo; k++) {
            const t = t1 + (t2 - t1) * k / porTramo;
            const L = (a, b, ta, tb) => [a[0] * (tb - t) / (tb - ta) + b[0] * (t - ta) / (tb - ta),
                a[1] * (tb - t) / (tb - ta) + b[1] * (t - ta) / (tb - ta)];
            const A1 = L(p0, p1, t0, t1), A2 = L(p1, p2, t1, t2), A3 = L(p2, p3, t2, t3);
            const B1 = L(A1, A2, t0, t2), B2 = L(A2, A3, t1, t3);
            out.push(L(B1, B2, t1, t2));
        }
    }
    return out;
}

/** Remuestrea una polilinea cerrada cada `paso` metros (el ultimo tramo se reparte). */
function remuestrea(pts, paso) {
    let total = 0;
    const n = pts.length;
    for (let i = 0; i < n; i++) total += Math.hypot(pts[(i + 1) % n][0] - pts[i][0], pts[(i + 1) % n][1] - pts[i][1]);
    const m = Math.max(8, Math.round(total / paso));
    const d = total / m;
    const out = [];
    let i = 0, acc = 0, objetivo = 0;
    for (let k = 0; k < m; k++) {
        objetivo = k * d;
        while (true) {
            const a = pts[i % n], b = pts[(i + 1) % n];
            const l = Math.hypot(b[0] - a[0], b[1] - a[1]);
            if (acc + l >= objetivo || i > n * 2) {
                const t = l > 1e-9 ? (objetivo - acc) / l : 0;
                out.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]);
                break;
            }
            acc += l;
            i++;
        }
    }
    return out;
}

/** Curvatura con signo en cada muestra (> 0 gira a la DERECHA) y rumbo (tx, tz). */
function curvaturas(pts) {
    const n = pts.length;
    const k = new Float64Array(n);
    const t = [];
    for (let i = 0; i < n; i++) {
        const a = pts[(i - 1 + n) % n], b = pts[i], c = pts[(i + 1) % n];
        const ux = b[0] - a[0], uz = b[1] - a[1], vx = c[0] - b[0], vz = c[1] - b[1];
        const lu = Math.hypot(ux, uz) || 1, lv = Math.hypot(vx, vz) || 1;
        // Angulo de u a v: a la derecha (der = (-tz, tx)) es positivo.
        const cruz = (ux / lu) * (vz / lv) - (uz / lu) * (vx / lv);
        const punto = (ux / lu) * (vx / lv) + (uz / lu) * (vz / lv);
        k[i] = Math.atan2(cruz, punto) / ((lu + lv) / 2);
        const tx = c[0] - a[0], tz = c[1] - a[1], lt = Math.hypot(tx, tz) || 1;
        t.push([tx / lt, tz / lt]);
    }
    return { k, t };
}

/** Relaja los puntos donde la curva es mas cerrada que `rmin` (laplaciano local). */
function relaja(pts, rmin, vueltas = 80) {
    let p = pts.map((q) => q.slice());
    for (let it = 0; it < vueltas; it++) {
        const { k } = curvaturas(p);
        let peor = 0;
        const n = p.length;
        const sig = p.map((q) => q.slice());
        for (let i = 0; i < n; i++) {
            const exceso = Math.abs(k[i]) * rmin;
            peor = Math.max(peor, exceso);
            if (exceso <= 0.92) continue;
            // Los vecinos tambien: una curva cerrada se abre en un tramo, no en un punto.
            for (let j = -3; j <= 3; j++) {
                const m = (i + j + n) % n;
                const a = p[(m - 1 + n) % n], b = p[(m + 1) % n];
                const w = 0.35 * (1 - Math.abs(j) / 4);
                sig[m][0] += ((a[0] + b[0]) / 2 - p[m][0]) * w;
                sig[m][1] += ((a[1] + b[1]) / 2 - p[m][1]) * w;
            }
        }
        p = remuestrea(sig, PASO);
        if (peor <= 1.0) break;
    }
    return p;
}

/** ¿Se cruza o se acerca demasiado a si misma? (tramos a mas de 150 m de recorrido) */
function seRoza(pts, separacion) {
    const n = pts.length;
    const salto = Math.ceil(150 / PASO);
    const s2 = separacion * separacion;
    for (let i = 0; i < n; i += 2) {
        for (let j = i + salto; j < n; j += 2) {
            if (n - j + i < salto) break;
            const dx = pts[i][0] - pts[j][0], dz = pts[i][1] - pts[j][1];
            if (dx * dx + dz * dz < s2) return true;
        }
    }
    return false;
}

/**
 * La forma de la pista de una semilla (sin terreno): muestras [x, z] cada
 * PASO metros, ya con la salida en la muestra 0. Puede no salir (null) si
 * tras varios intentos el lazo se pisa a si mismo.
 */
function forma(semilla, cat) {
    const azar = rng(semilla ^ 0x51ed);
    const C = CATEGORIAS[cat];
    for (let intento = 0; intento < 12; intento++) {
        const largo = entre(azar, C.largo[0], C.largo[1]);
        const K = 8 + Math.floor(azar() * 6);
        const R0 = largo / (2 * Math.PI) / 1.12;
        // Alargado: rectas largas a los lados de un ovalo deformado.
        const sx = entre(azar, 0.75, 1.45), sz = 1 / sx;
        const giro = azar() * Math.PI * 2;
        const ctrl = [];
        for (let k = 0; k < K; k++) {
            const th = (2 * Math.PI * k) / K + (azar() - 0.5) * 0.55 * (2 * Math.PI / K);
            const r = R0 * entre(azar, 0.55, 1.2);
            const x = Math.cos(th) * r * sx, z = Math.sin(th) * r * sz;
            ctrl.push([x * Math.cos(giro) - z * Math.sin(giro), x * Math.sin(giro) + z * Math.cos(giro)]);
        }
        let pts = remuestrea(catmull(ctrl), PASO);
        pts = relaja(pts, C.rmin);
        if (seRoza(pts, C.ancho * 2.4)) continue;
        // Sentido: la mitad de las veces al reves.
        if (azar() < 0.5) pts.reverse();
        // La salida, en mitad de la recta mas larga.
        const { k } = curvaturas(pts);
        const n = pts.length;
        let mejor = 0, mejorLargo = -1;
        for (let i = 0; i < n; i++) {
            let l = 0;
            while (l < n && Math.abs(k[(i + l) % n]) < 1 / 350) l++;
            if (l > mejorLargo) { mejorLargo = l; mejor = i; }
            if (l > 0) i += l - 1;
        }
        const inicio = (mejor + Math.floor(mejorLargo * 0.55)) % n;
        pts = pts.slice(inicio).concat(pts.slice(0, inicio));
        // Centrada en (0, 0): el centro del marco es el del lazo.
        let cx = 0, cz = 0;
        for (const q of pts) { cx += q[0]; cz += q[1]; }
        cx /= n; cz /= n;
        return { pts: pts.map((q) => [q[0] - cx, q[1] - cz]), rectaSalida: mejorLargo * PASO };
    }
    return null;
}

// ------------------------------------------------------------
//  Medir la pista sobre el terreno
// ------------------------------------------------------------

/**
 * Cuanto vale la forma `pts` puesta sobre un terreno: `suelo(x, z)` da la
 * cota en el marco, `agua(x, z)` si hay agua. Devuelve las cotas y una nota
 * (mas baja, mejor) o null si no vale: agua, paredes o la pista muy ladeada.
 */
function mide(pts, ancho, suelo, agua = () => false) {
    const n = pts.length;
    const { t } = curvaturas(pts);
    const ys = new Float64Array(n);
    let nota = 0, peorCuesta = 0, peorLado = 0;
    for (let i = 0; i < n; i++) {
        const [x, z] = pts[i];
        const der = [-t[i][1], t[i][0]];
        const h = ancho / 2 + 4;
        const xi = x - der[0] * h, zi = z - der[1] * h, xd = x + der[0] * h, zd = z + der[1] * h;
        if (agua(x, z) || agua(xi, zi) || agua(xd, zd)) return null;
        ys[i] = suelo(x, z);
        const lado = Math.abs(suelo(xd, zd) - suelo(xi, zi)) / (2 * h);
        peorLado = Math.max(peorLado, lado);
        nota += lado * lado * 4;
    }
    for (let i = 0; i < n; i++) {
        const c = Math.abs(ys[(i + 1) % n] - ys[i]) / PASO;
        peorCuesta = Math.max(peorCuesta, c);
        const c2 = Math.abs(ys[(i + 1) % n] - 2 * ys[i] + ys[(i - 1 + n) % n]);
        nota += c * c + c2 * 0.4;
    }
    // Paredes y pistas que se caen de lado: no.
    if (peorCuesta > 0.55 || peorLado > 0.42) return null;
    return { ys, nota: nota / n, peorCuesta, peorLado };
}

// ------------------------------------------------------------
//  Velocidades: lo que da el S-03 en cada punto (para los de la casa)
// ------------------------------------------------------------

/** Velocidad tope en cada muestra y tiempo de vuelta ideal (s). */
function perfil(k, pend) {
    const n = k.length;
    const v = new Float64Array(n);
    const pendienteGiro = (GIRO_LENTO - GIRO_RAPIDO) / VEL_TURBO;
    for (let i = 0; i < n; i++) {
        // k*v <= GIRO_LENTO - pendienteGiro*v
        const kk = Math.abs(k[i]);
        v[i] = Math.min(VEL_TURBO, GIRO_LENTO / (kk + pendienteGiro));
        // En una cresta empinada el speeder sale volando: se levanta el pie.
        if (pend && pend[i] < -0.25) v[i] = Math.min(v[i], VEL_TURBO * 0.9);
    }
    // Hacia delante (lo que acelera) y hacia atras (lo que frena), dos vueltas.
    for (let pase = 0; pase < 2; pase++) {
        for (let j = 0; j < n; j++) {
            const i = (j + 1) % n;
            v[i] = Math.min(v[i], Math.sqrt(v[j] * v[j] + 2 * EMPUJE * PASO));
        }
        for (let j = n - 1; j >= 0; j--) {
            const i = (j - 1 + n) % n;
            v[i] = Math.min(v[i], Math.sqrt(v[j] * v[j] + 2 * FRENO * PASO));
        }
    }
    let t = 0;
    for (let i = 0; i < n; i++) t += PASO / Math.max(v[i], 1);
    return { v, t };
}

// ------------------------------------------------------------
//  El circuito entero
// ------------------------------------------------------------

/** La categoria que le toca a una semilla (o la forzada). */
function categoriaDe(semilla, forzada) {
    if (forzada) return forzada;
    const r = rng(semilla ^ 0xca7)();
    return r < 0.4 ? 1 : r < 0.8 ? 2 : 3;
}

/**
 * El plano de un circuito. `opciones.suelo(x, z)` es la cota del terreno en
 * el marco (sin planeta: el plano y = 0); `opciones.pts` la forma ya
 * elegida (si no, sale de la semilla); `opciones.categoria` la fuerza;
 * `opciones.kit` 'desierto' añade desfiladeros y torres de roca.
 */
function genera(semilla, opciones = {}) {
    const cat = categoriaDe(semilla, opciones.categoria);
    const C = CATEGORIAS[cat];
    const suelo = opciones.suelo || (() => 0);
    const f = opciones.pts ? { pts: opciones.pts, rectaSalida: opciones.rectaSalida || 300 } : forma(semilla, cat);
    if (!f) return null;
    const pts = f.pts;
    const n = pts.length;
    const azar = rng(semilla);
    const ancho = C.ancho;
    const { k, t } = curvaturas(pts);
    const ys = opciones.ys || pts.map(([x, z]) => suelo(x, z));
    const pend = new Float64Array(n);
    for (let i = 0; i < n; i++) pend[i] = (ys[(i + 1) % n] - ys[i]) / PASO;

    // Hacia donde queda el interior del lazo: el lado al que se gira de media.
    let giroTotal = 0;
    for (let i = 0; i < n; i++) giroTotal += k[i] * PASO;
    const interior = giroTotal > 0 ? 1 : -1;     // +1: el interior esta a la derecha
    const der = (i) => [-t[i][1], t[i][0]];
    const enPista = (i, lat) => { const d = der(i); return [pts[i][0] + d[0] * lat, pts[i][1] + d[1] * lat]; };
    const ocupado = new Uint8Array(n);           // muestras con algo ya puesto cerca
    const marca = (i, m) => { for (let j = -m; j <= m; j++) ocupado[(i + j + n) % n] = 1; };
    const libre = (i, m) => { for (let j = -m; j <= m; j++) if (ocupado[(i + j + n) % n]) return false; return true; };
    // La recta de salida (portico, gradas, boxes) queda reservada.
    marca(0, Math.ceil(160 / PASO));
    // Y la parrilla, detras de la linea.
    for (let j = 0; j < Math.ceil((ARRANQUE + FILA * 4 + 20) / PASO); j++) ocupado[(n - j) % n] = 1;

    // Tramos rectos: ventanas de 120 m sin curva fuerte.
    const recta = (i) => {
        for (let j = -12; j <= 12; j++) if (Math.abs(k[(i + j + n) % n]) > 1 / 300) return false;
        return true;
    };

    // --- Puertas: cada ~PUERTA_CADA, empezando por la linea (0).
    const puertas = [0];
    const nPuertas = Math.max(6, Math.round((n * PASO) / PUERTA_CADA));
    for (let g = 1; g < nPuertas; g++) puertas.push(Math.round((g * n) / nPuertas) % n);

    // --- Parrilla: dos columnas detras de la linea.
    const parrilla = [];
    for (let s = 0; s < 8; s++) {
        const fila = Math.floor(s / 2);
        const atras = ARRANQUE + fila * FILA + (s % 2) * 3;
        const i = (n - Math.round(atras / PASO)) % n;
        parrilla.push({ i, lat: +(((s % 2) ? 1 : -1) * ancho * 0.22).toFixed(2) });
    }

    // --- Obstaculos (en el marco: x, z, y la cota de su pie; r el radio de choque).
    const obst = [];
    const ponObst = (tipo, i, lat, r, extra = {}) => {
        const [x, z] = enPista(i, lat);
        const o = Object.assign({ tipo, i, lat: +lat.toFixed(2), x: +x.toFixed(2), z: +z.toFixed(2),
            y: +suelo(x, z).toFixed(2), r: +r.toFixed(2) }, extra);
        obst.push(o);
        return o;
    };

    // Arcos de roca sobre la pista, en las rectas: la pasada espectacular.
    // Algunos con un pilar en medio: hay que elegir carril.
    const arcos = [];
    const nArcos = C.arcos[0] + Math.floor(azar() * (C.arcos[1] - C.arcos[0] + 1));
    const cand = [];
    for (let i = 0; i < n; i += 4) if (recta(i)) cand.push(i);
    for (let intento = 0; intento < 200 && arcos.length < nArcos && cand.length; intento++) {
        const i = elige(azar, cand);
        if (!libre(i, Math.ceil(70 / PASO))) continue;
        if (arcos.some((a) => Math.min(Math.abs(a.i - i), n - Math.abs(a.i - i)) * PASO < 380)) continue;
        const doble = azar() < (cat === 1 ? 0.2 : 0.45);
        const vano = ancho / 2 + 4 + azar() * 6;
        const alto = entre(azar, 15, 27);
        const grueso = entre(azar, 5, 8);
        const [x, z] = pts[i];
        const a = { tipo: doble ? 'arco_doble' : 'arco', i, x: +x.toFixed(2), z: +z.toFixed(2), y: +ys[i].toFixed(2),
            rumbo: +Math.atan2(t[i][0], t[i][1]).toFixed(4), vano: +vano.toFixed(2), alto: +alto.toFixed(2),
            grueso: +grueso.toFixed(2), forma: Math.floor(azar() * 1000),
            // La cota de cada pie (el arco se apoya donde caiga el terreno).
            yi: +suelo(...enPista(i, -vano)).toFixed(2), yd: +suelo(...enPista(i, vano)).toFixed(2) };
        arcos.push(a);
        marca(i, Math.ceil(60 / PASO));
        // Los pies chocan; el pilar del doble, tambien.
        ponObst('pie', i, -vano, grueso * 0.55, { de: arcos.length - 1 });
        ponObst('pie', i, vano, grueso * 0.55, { de: arcos.length - 1 });
        if (doble) ponObst('pilar', i, 0, grueso * 0.45, { de: arcos.length - 1 });
    }

    // Chicanes: rocas que se meten en la pista por un lado y, 40 m despues,
    // por el otro. Siempre queda un carril de 11 m o mas.
    let puestas = 0;
    for (let intento = 0; intento < 300 && puestas < C.chicanes; intento++) {
        const i = Math.floor(azar() * n);
        if (!libre(i, Math.ceil(50 / PASO))) continue;
        if (Math.abs(k[i]) > 1 / 120) continue;
        const lado = azar() < 0.5 ? -1 : 1;
        for (const [di, s] of [[0, lado], [Math.round(40 / PASO), -lado]]) {
            const r = entre(azar, 3.5, 6.5);
            // Lo que se mete en la pista, dejando el carril.
            const mete = Math.min(r * 0.9, ancho - 11 - r * 0.2);
            ponObst('roca', (i + di) % n, s * (ancho / 2 + r - mete), r, { forma: Math.floor(azar() * 12), escala: +(r * 1.6).toFixed(2) });
        }
        marca(i, Math.ceil(70 / PASO));
        puestas++;
    }

    // Agujas: columnas finas en mitad de la recta (eslalon), solo en las duras.
    let agujas = 0;
    for (let intento = 0; intento < 200 && agujas < C.agujas; intento++) {
        const i = elige(azar, cand.length ? cand : [0]);
        if (!libre(i, Math.ceil(30 / PASO))) continue;
        const lat = entre(azar, -ancho * 0.28, ancho * 0.28);
        ponObst('aguja', i, lat, entre(azar, 1.6, 2.4), { alto: +entre(azar, 9, 18).toFixed(2), forma: Math.floor(azar() * 1000) });
        marca(i, Math.ceil(35 / PASO));
        agujas++;
    }

    // Rocas grandes por fuera de las curvas cerradas: si se abre de mas, se paga.
    const curvas = [];
    for (let i = 0; i < n; i++) {
        const a = Math.abs(k[i]);
        if (a < 1 / 110) continue;
        if (a >= Math.abs(k[(i - 1 + n) % n]) && a >= Math.abs(k[(i + 1) % n])) curvas.push(i);
    }
    curvas.sort((a, b) => Math.abs(k[b]) - Math.abs(k[a]));
    const vertices = [];
    for (const i of curvas) {
        if (vertices.some((v) => Math.min(Math.abs(v - i), n - Math.abs(v - i)) * PASO < 120)) continue;
        vertices.push(i);
    }
    for (const i of vertices.slice(0, 6)) {
        const fuera = -Math.sign(k[i]);
        for (let j = 0; j < 2 + Math.floor(azar() * 2); j++) {
            const r = entre(azar, 5, 11);
            const ii = (i + Math.round(entre(azar, -8, 8))) % n;
            ponObst('roca', (ii + n) % n, fuera * (ancho / 2 + 3 + r * 0.7), r, { forma: Math.floor(azar() * 12), escala: +(r * 1.6).toFixed(2) });
        }
    }

    // Saltos: crestas que caen de golpe (el speeder sale volando).
    const saltos = [];
    for (let i = 0; i < n; i++) {
        const antes = ys[(i - 6 + n) % n], despues = ys[(i + 6) % n];
        if (ys[i] - antes > 1.5 && ys[i] - despues > 3.0 && pend[i] < -0.15) {
            if (saltos.some((s) => Math.min(Math.abs(s - i), n - Math.abs(s - i)) * PASO < 150)) continue;
            saltos.push(i);
        }
    }

    // --- Decorado.
    const deco = [];
    // Portico de salida y meta.
    deco.push({ tipo: 'portico', i: 0 });
    // Gradas: en la recta de salida, por fuera del lazo, y en las dos curvas
    // mas cerradas (las de mas espectaculo), tambien por fuera.
    const fuera0 = -interior;
    deco.push({ tipo: 'grada', i: Math.round(-20 / PASO + n) % n, lado: fuera0, largo: 36, filas: 6 });
    deco.push({ tipo: 'grada', i: Math.round(30 / PASO), lado: fuera0, largo: 36, filas: 6 });
    if (cat >= 2) deco.push({ tipo: 'grada', i: Math.round(75 / PASO), lado: fuera0, largo: 28, filas: 5 });
    for (const i of vertices.slice(0, cat === 3 ? 3 : 2)) {
        const ladoFuera = -Math.sign(k[i]);
        // La grada de curva va un poco antes del vertice, mas atras que las rocas.
        deco.push({ tipo: 'grada', i: (i - 6 + n) % n, lado: ladoFuera, largo: 24, filas: 4, curva: true, aparte: 30 });
    }
    // Boxes: dentro del lazo, junto a la recta de salida.
    deco.push({ tipo: 'boxes', i: Math.round(-60 / PASO + n) % n, lado: interior, largo: 90 });
    // Banderines: a los dos lados de la recta de salida y en las curvas con grada.
    deco.push({ tipo: 'banderines', desde: (n - Math.round(90 / PASO)) % n, hasta: Math.round(120 / PASO), lado: -1 });
    deco.push({ tipo: 'banderines', desde: (n - Math.round(90 / PASO)) % n, hasta: Math.round(120 / PASO), lado: 1 });
    for (const i of vertices.slice(0, 3)) {
        deco.push({ tipo: 'banderines', desde: (i - 10 + n) % n, hasta: (i + 10) % n, lado: -Math.sign(k[i]) || 1 });
    }
    // Los decorados con su sitio ya resuelto (x, z, y, rumbo del tramo).
    for (const d of deco) {
        if (d.i === undefined) continue;
        const lat = d.lado ? d.lado * (ancho / 2 + (d.aparte || (d.tipo === 'boxes' ? 30 : 13))) : 0;
        const [x, z] = enPista(d.i, lat);
        Object.assign(d, { x: +x.toFixed(2), z: +z.toFixed(2), y: +suelo(x, z).toFixed(2),
            rumbo: +Math.atan2(t[d.i][0], t[d.i][1]).toFixed(4) });
    }

    // --- El desierto: desfiladeros y torres de roca (con su propio azar, para
    // que los circuitos de antes no cambien de rivales ni de nombre).
    const desfiladeros = [];
    const torres = [];
    if (opciones.kit === 'desierto') {
        const az = rng(semilla ^ 0xde5e);
        const lejosDeco = (x, z, m) => deco.every((d) => d.x === undefined || Math.hypot(d.x - x, d.z - z) > m);
        // Lo mas cerca que pasa (x, z) de la pista, sin contar las muestras de i0 a i1.
        const aLaPista = (x, z, i0 = -1, i1 = -1) => {
            let md = Infinity;
            for (let j = 0; j < n; j += 2) {
                if (i0 >= 0 && ((j - i0 + n) % n) <= ((i1 - i0 + n) % n)) continue;
                md = Math.min(md, Math.hypot(pts[j][0] - x, pts[j][1] - z));
            }
            return md;
        };
        // Desfiladeros: paredes de arenisca a los dos lados de un tramo sin
        // curvas cerradas; la pista pasa por el fondo.
        const nDesf = cat === 1 ? 1 : 2;
        for (let intento = 0; intento < 600 && desfiladeros.length < nDesf * 2; intento++) {
            const largoT = Math.round(entre(az, 130, 260) / PASO);
            const i0 = Math.floor(az() * n);
            let vale = true;
            for (let j = 0; j <= largoT && vale; j++) {
                const i = (i0 + j) % n;
                if (ocupado[i] || Math.abs(k[i]) > 1 / 100) vale = false;
            }
            if (!vale) continue;
            const sep = ancho / 2 + entre(az, 5, 11);
            for (let j = 0; j <= largoT && vale; j += 3) {
                const i = (i0 + j) % n;
                for (const l of [-1, 1]) {
                    const [x, z] = enPista(i, l * (sep + 6));
                    if (aLaPista(x, z, (i0 - 12 + n) % n, (i0 + largoT + 12) % n) < ancho / 2 + 22 || !lejosDeco(x, z, 45)) vale = false;
                }
            }
            if (!vale) continue;
            const alto = entre(az, 22, 42);
            const forma = Math.floor(az() * 1000);
            for (const l of [-1, 1]) {
                desfiladeros.push({ lado: l, desde: i0, hasta: (i0 + largoT) % n, sep: +sep.toFixed(2),
                    alto: +(alto * entre(az, 0.8, 1.15)).toFixed(2), forma: forma + (l > 0 ? 7 : 0) });
            }
            marca((i0 + Math.floor(largoT / 2)) % n, Math.ceil(largoT / 2) + 8);
        }
        // Torres de roca alrededor: lo que se ve de lejos en un desierto.
        const nTorres = 7 + Math.floor(az() * 7);
        for (let intento = 0; intento < 400 && torres.length < nTorres; intento++) {
            const i = Math.floor(az() * n);
            const r = entre(az, 7, 18);
            const lat = (az() < 0.6 ? -interior : interior) * entre(az, ancho / 2 + 40 + r, 380);
            const [x, z] = enPista(i, lat);
            if (aLaPista(x, z) < ancho / 2 + 25 + r) continue;
            if (!lejosDeco(x, z, 70 + r)) continue;
            if (torres.some((o) => Math.hypot(o.x - x, o.z - z) < o.r + r + 25)) continue;
            torres.push({ x: +x.toFixed(2), z: +z.toFixed(2), y: +suelo(x, z).toFixed(2), r: +r.toFixed(2),
                alto: +entre(az, 25, 75).toFixed(2), forma: Math.floor(az() * 1000) });
        }
    }

    // --- Los de la casa.
    const rivales = [];
    const usados = new Set();
    for (let r = 0; r < C.rivales; r++) {
        let p;
        do { p = Math.floor(azar() * PILOTOS.length); } while (usados.has(p) && usados.size < PILOTOS.length);
        usados.add(p);
        rivales.push({
            id: 'npc' + r, nombre: PILOTOS[p][0], mote: PILOTOS[p][1],
            atuendo: elige(azar, ATUENDOS), color: elige(azar, COLORES),
            habilidad: +entre(azar, C.habilidad[0], C.habilidad[1]).toFixed(3),
            // Lo que se arriesga en las curvas (mas: mas rapido y mas errores).
            riesgo: +entre(azar, 0.3, 1.0).toFixed(2),
            // De que lado prefiere ir por la pista.
            carril: +entre(azar, -0.6, 0.6).toFixed(2),
        });
    }

    // --- Velocidades del S-03 en cada punto y tiempo de vuelta ideal.
    const { v, t: vueltaIdeal } = perfil(k, pend);

    const sitio = elige(azar, NOMBRES_SITIO);
    const nombre = `${elige(azar, PREFIJOS[cat])} ${sitio}`.replace(/ de el /, ' del ');
    const largo = n * PASO;
    const desc = {
        semilla, categoria: cat, categoriaNombre: C.nombre, nombre,
        paso: PASO, largo: +largo.toFixed(1), ancho, vueltas: C.vueltas, interior,
        cuota: C.cuota,
        // La bolsa: lo que pone cada inscrito (los de la casa tambien) menos la comision.
        reparto: [0.6, 0.25, 0.15],
        puertas, parrilla,
        // La pista: [x, y, z] cada PASO (el cliente la usa cada dos muestras).
        pista: pts.map(([x, z], i) => [+x.toFixed(2), +ys[i].toFixed(2), +z.toFixed(2)]),
        arcos, obst, saltos, deco, rivales, desfiladeros, torres,
        vueltaIdeal: +vueltaIdeal.toFixed(2),
    };
    // Lo que solo usa el servidor (simular a los de la casa), fuera del JSON.
    Object.defineProperty(desc, '_k', { value: k, enumerable: false });
    Object.defineProperty(desc, '_t', { value: t, enumerable: false });
    Object.defineProperty(desc, '_v', { value: v, enumerable: false });
    return desc;
}

/** Lo que va al cliente: la pista cada dos muestras (10 m); lo demas, entero. */
function paraCliente(desc) {
    const p = [];
    for (let i = 0; i < desc.pista.length; i += 2) p.push(desc.pista[i]);
    return {
        semilla: desc.semilla, categoria: desc.categoria, categoriaNombre: desc.categoriaNombre, nombre: desc.nombre,
        paso: desc.paso * 2, largo: desc.largo, ancho: desc.ancho, vueltas: desc.vueltas, interior: desc.interior,
        cuota: desc.cuota, reparto: desc.reparto,
        puertas: desc.puertas.map((i) => i / 2), parrilla: desc.parrilla.map((g) => ({ i: g.i / 2, lat: g.lat })),
        pista: p,
        arcos: desc.arcos.map((a) => Object.assign({}, a, { i: a.i / 2 })),
        obst: desc.obst.map((o) => Object.assign({}, o, { i: o.i / 2 })),
        saltos: desc.saltos.map((i) => i / 2),
        deco: desc.deco.map((d) => {
            const o = Object.assign({}, d);
            for (const c of ['i', 'desde', 'hasta']) if (o[c] !== undefined) o[c] = o[c] / 2;
            return o;
        }),
        desfiladeros: (desc.desfiladeros || []).map((d) => Object.assign({}, d, { desde: d.desde / 2, hasta: d.hasta / 2 })),
        torres: desc.torres || [],
        rivales: desc.rivales.map((r) => ({ id: r.id, nombre: r.nombre, mote: r.mote, atuendo: r.atuendo, color: r.color })),
        vueltaIdeal: desc.vueltaIdeal,
    };
}

module.exports = {
    PASO, CATEGORIAS, PILOTOS, VEL_TURBO, GIRO_LENTO, GIRO_RAPIDO, EMPUJE, FRENO,
    rng, forma, mide, genera, curvaturas, perfil, categoriaDe, paraCliente, remuestrea, catmull, relaja, seRoza,
};
