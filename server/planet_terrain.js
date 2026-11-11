// ============================================================
//  TERRENO PLANETARIO - FUNCION CANONICA
//
//  Esta funcion es la unica fuente de verdad sobre la forma de un
//  planeta. Existe replicada, operacion por operacion, en:
//
//    server/planet_terrain.js          (colision, autoridad)
//    client/scripts/PlanetTerrain.gd   (malla de aterrizaje)
//    client/shaders/planet_terrain.gdshaderinc  (esfera lejana)
//
//  Si se modifica una, hay que modificar las tres o la nave
//  volvera a aterrizar sobre una superficie invisible que no
//  coincide con las montañas dibujadas.
//
//  Solo usa sin/cos/pow/abs para que las tres implementaciones
//  den el mismo resultado. Nada de ruido por tabla de hash: los
//  hash enteros no se comportan igual en GLSL que en JS.
//
//  ESTRUCTURA
//
//  La version anterior sumaba continentes y crestas, todos terminos
//  positivos, y comparaba el total contra el nivel del mar. El mar
//  solo aparecia donde todas las capas coincidian en su minimo, asi
//  que salian hilos de agua serpenteando por un mundo de tierra en
//  vez de oceanos. Ahora hay dos piezas separadas:
//
//    mascara  - dos octavas grandes con contraste. Decide donde hay
//               cuenca oceanica y donde plataforma continental.
//    relieve  - todas las crestas. Se atenua dentro de las cuencas,
//               de modo que una cordillera no levanta el fondo del
//               oceano por encima de la lamina de agua.
// ============================================================

// Escala del dominio. Fija e independiente del radio, para que
// todos los planetas tengan un numero de accidentes comparable.
const DOMAIN = 4.2;

// Suelo minimo sobre el radio nominal, en unidades de mundo.
const MIN_HEIGHT = 18.0;

// Amplitud del relieve como fraccion del radio (7000 -> 315).
const AMPLITUDE_RATIO = 0.045;

// Normalizacion de la mascara continental (1.0 + 0.55).
const MASK_NORM = 1.55;

// Sesgo del centro de la mascara. 0.50 reparte mitad y mitad y daba un
// 34% de oceano: pocos mares y continentes pegados entre si. 0.40 deja
// un 55%, proporcion en la que los continentes se leen como tales.
const MASK_BIAS = 0.40;

// Reparto de la altura entre la mascara y el relieve. La suma del
// maximo de ambos queda ligeramente por encima de 1 y se recorta.
const MASK_WEIGHT = 0.645;
const RELIEF_BASE = 0.06;   // relieve en el fondo oceanico
const RELIEF_LAND = 0.38;   // relieve adicional en tierra firme

// ------------------------------------------------------------
//  PLANETAS GRANDES: el relieve no crece con el radio a partir de aqui
//
//  La forma es funcion de la DIRECCION, asi que un planeta mayor era el
//  mismo planeta ampliado: a 200 km las lomas de 1 km median 28 y las
//  sierras se alzaban 9 km, un manto liso visto desde cualquier altura.
//  Por encima de RELIEVE_RADIO el relieve (_relieve) se muestrea mas
//  denso -escala f = radio / RELIEVE_RADIO- y la amplitud vertical tiene
//  tope (amplitud()): en metros queda igual que en Rens VI (21 km). La
//  mascara continental NO cambia: los continentes siguen siendo de escala
//  planetaria. Hasta RELIEVE_RADIO, f = 1 y todo es exactamente lo de antes.
//  Los niveles de detalle (c, en metros) tampoco cambian: el relieve mide
//  en metros lo mismo que en Rens VI.
// ------------------------------------------------------------
const RELIEVE_RADIO = 21000.0;
function escalaRelieve(radio) {
    return (radio && radio > RELIEVE_RADIO) ? radio / RELIEVE_RADIO : 1.0;
}
// Amplitud del relieve en metros: la de siempre (radio * AMPLITUDE_RATIO) hasta
// RELIEVE_RADIO, y a partir de ahi la de Rens VI (945 m). Asi mar, llanuras y
// cumbres quedan a las mismas alturas sobre el radio nominal que en Rens VI, y
// todo lo que mide alturas desde el radio (luz del sitio, bruma, nubes) sigue
// valiendo. TODA cuenta de metros con la elevacion pasa por aqui.
function amplitud(radio) {
    return Math.min(radio || 7000.0, RELIEVE_RADIO) * AMPLITUDE_RATIO;
}

// Version de la FORMA del terreno. Sube cada vez que cambia la funcion, para
// que lo guardado en disco contra la forma anterior (la cota de las
// viviendas) se sepa viejo y se recalcule. Ver viviendas.reasienta().
const TERRAIN_VERSION = 7;  // v7 (16/10/2026): escalones anchos (ROQ_TABICA 0,70); v6: sin surcos por pendiente

// ------------------------------------------------------------
//  RELIEVE (version 2)
//
//  La version 1 sumaba senos de ONDA PLANA -sin(a*x + b*z)-: cada uno es
//  una familia de crestas rectas y paralelas, y de cerca el terreno se leia
//  como una tabla de lavar, franjas que cruzaban continentes enteros en la
//  misma direccion. Ningun paisaje real es asi.
//
//  Aqui la pieza basica es el GIROIDE, sin(x)cos(y) + sin(y)cos(z) +
//  sin(z)cos(x): sigue siendo solo sin/cos -replicable exacto en JS, GDScript
//  y GLSL, sin tablas de hash-, pero no tiene direccion preferida: forma
//  lomas y hondonadas en todas direcciones. Entre octava y octava se gira el
//  dominio con una rotacion fija (la de Inigo Quilez) para que no se alineen,
//  y una deformacion suave del dominio (W) tuerce el conjunto.
//
//  Tres familias:
//    colinas - fbm suave de giroides (950 / 455 / 223 m): las lomas
//              onduladas que dominan casi todo el continente;
//    crestas - (1 - |giroide|)^2, ridged multifractal (2400 / 1150 / 540 m):
//              cordilleras con aristas, SOLO donde la mascara `montes` las
//              pone, para que haya valles abiertos entre sierra y sierra;
//    detalle - dos octavas finas (147 / 93 m) de muy poca amplitud: lo que se
//              pisa.
//
//  Longitudes de onda: una unidad del dominio son 7000/4.2 = 1667 m.
// ------------------------------------------------------------

// Media de la cresta ((1 + k - sqrt(g^2 + k^2))^2, g = giroide/1.5) sobre un
// periodo completo (rejilla de 200^3).
// La del giroide solo es 0 por simetria. Se funde HACIA la media, no a cero:
// fundiendo a cero la costa se desplazaria con la distancia.
// Filo REDONDEADO: 1 + k - sqrt(g^2 + k^2) en vez de 1 - |g|. Con el valor
// absoluto la cumbre era un filo de cuchillo (la pendiente cambia de signo
// de golpe) y la malla del parche, al cruzarlo en diagonal, dibujaba un
// serrucho a lo largo de toda la sierra. Misma altura en la cumbre, sin filo.
const CRESTA_K = 0.08;
const CRESTA_MEAN = 0.39434;
// Con la malla gruesa (aproximacion), un filo de 50 m sigue sin caber en
// celdas de 20-30 y se dibuja como un serrucho a lo largo de la sierra. En el
// nivel de detalle el redondeo crece con la celda: la cumbre ocupa unas dos o
// tres celdas (k >= CRESTA_CELDAS * c / onda). Cambiar k cambia la altura
// MEDIA de la cresta, y con ella la costa: se resta la diferencia con un
// ajuste polinomico de la media en funcion de k (error < 1e-4 entre 0,08 y
// 0,6). Con c = 0 -colision- k es siempre CRESTA_K y no cambia nada.
// Hasta CRESTA_CELDA_EXACTA la malla es la funcion exacta (a pie y al
// posarse, malla y colision coinciden); a partir de ahi el filo se va
// redondeando. Medido contra el serrucho de la aproximacion: 10 no lo quitaba,
// 28 si; 24 da la sierra limpia sin ablandarla de mas.
const CRESTA_CELDAS = 24.0;
const CRESTA_CELDA_EXACTA = 7.0;
const CRESTA_K_MAX = 0.6;
const R1_ONDA = 2436.0, R2_ONDA = 1151.0, R3_ONDA = 543.0;
function _crestaMedia(k) {
    return 0.330678 + k * (0.863483 + k * (-0.889270 + k * (0.733610 + k * -0.324525)));
}
// Cresta redondeada con k segun la celda, con la media compensada.
function _cresta(g, onda, c, k0) {
    let k = k0;
    if (c > CRESTA_CELDA_EXACTA) {
        k = Math.min(CRESTA_K_MAX, Math.max(k0, CRESTA_CELDAS * (c - CRESTA_CELDA_EXACTA) / onda));
    }
    let r = 1.0 + k - Math.sqrt(g * g + k * k);
    r = r * r;
    if (k > k0) r -= _crestaMedia(k) - _crestaMedia(k0);
    return r;
}
// Un cuarto de la longitud de onda de cada octava, en metros: por debajo el
// accidente no se lee y solo aporta centelleo (mismo criterio que la v1).
const R2_LOD = 290.0, R3_LOD = 135.0;
const C1_LOD = 240.0, C2_LOD = 114.0, C3_LOD = 56.0;
const D1_LOD = 37.0, D2_LOD = 23.0;
const SURCO1_ONDA = 806.0, SURCO2_ONDA = 380.0, SURCO1_LOD = 200.0, SURCO2_LOD = 95.0;

// ------------------------------------------------------------
//  CARACTER (version 4)
//
//  Hasta la v3 todos los planetas de continentes eran la MISMA funcion con
//  las mismas constantes: la semilla solo desplazaba el dibujo, y cambiaban
//  los colores pero no las formas. El caracter es un juego de parametros que
//  sale de la semilla y decide la mezcla de formas: un mundo de colinas, uno
//  alpino, uno de mesetas en escalones, uno de estratos...
//
//  Sale de un hash de ENTEROS de 32 bits sobre round(|seed|*10). La
//  multiplicacion entera da exactamente lo mismo en JS (Math.imul), en
//  GDScript (enteros de 64 con el producto por debajo de 2^59 y mascara) y en
//  GLSL (uint): nada de fract(sin(x)*43758), que en float32 da otra cosa.
//  Asi el caracter no hay que mandarlo por la red ni por uniformes.
// ------------------------------------------------------------
const H_MAX = 1.9;          // tope de la elevacion (antes 1): cumbres mas altas
const ALTO_K = 0.90;        // altura extra de las cumbres con alto = 1
const PICO_DESDE = 0.35;    // el relieve por debajo no sube: la costa no se mueve
// v7 (16/10/2026): antes 0,16 y 0,25. Con escalones tan estrechos los cantiles llegaban a 10 m/m
// (50 m de alto en 5 de ancho) y ninguna malla los dibujaba: costas y laderas en serrucho. Con
// 0,70 la orilla mas empinada medida es ~2,3 m/m.
const ROQ_TABICA = 0.70;
const TERR_TABICA = 0.60;
const ESCALON_LOD = 5.0;    // entero hasta 5 m de celda, nada desde 10 (ver _pesoEscalon): el cantil mide ~5 m de ancho

function _hash32(x) {
    x = x >>> 0;
    x = Math.imul(((x >>> 16) ^ x) >>> 0, 0x45d9f3b) >>> 0;
    x = Math.imul(((x >>> 16) ^ x) >>> 0, 0x45d9f3b) >>> 0;
    return ((x >>> 16) ^ x) >>> 0;
}
// Sorteo k-esimo de la semilla: 16 bits enteros, y su uniforme [0,1].
// Las DECISIONES (arquetipo, peldaños) se toman con el entero: en float32 el
// shader podria caer al otro lado de un umbral.
function _e(base, k) {
    return _hash32(base * 16 + k) & 65535;
}
function _u(base, k) {
    return _e(base, k) / 65535.0;
}

// Arquetipos: [peso, montes, pot, alto, filo, roquedo, terrazas, escala, warp].
// El peso va en 65536 avos (suman 65536) para elegir con enteros.
// Cada valor es [minimo, maximo]; el sorteo de cada uno es un _u distinto.
const ARQUETIPOS = [
    // colinas: lomas suaves y anchas, casi sin sierras
    [15729, [-0.30, -0.15], [1.05, 1.25], [0.00, 0.15], [0.12, 0.20], [0, 0], [0, 0], [1.05, 1.35], [0.45, 0.70]],
    // alpino: sierras por todas partes, filos agudos y cumbres altas
    [15729, [0.20, 0.40], [1.45, 1.75], [0.65, 1.00], [0.05, 0.08], [0, 0], [0, 0], [0.80, 1.05], [0.55, 0.85]],
    // mesetas: altiplanos en escalones con cantiles (roquedo)
    [13107, [-0.10, 0.10], [1.00, 1.20], [0.15, 0.40], [0.08, 0.12], [0.60, 0.90], [0, 0], [0.90, 1.20], [0.45, 0.75]],
    // estratos: el relieve de siempre con capas expuestas en terrazas
    [10486, [0.00, 0.20], [1.25, 1.45], [0.25, 0.55], [0.07, 0.10], [0, 0], [0.45, 0.80], [0.90, 1.15], [0.55, 0.85]],
    // mixto: un poco de todo
    [10485, [-0.10, 0.20], [1.20, 1.45], [0.10, 0.45], [0.07, 0.12], [0.00, 0.35], [0.00, 0.30], [0.90, 1.20], [0.50, 0.85]],
];
// v5: dos arquetipos sacados de las recetas de TrueTERRAIN (presets "Alien
// Ridges" y "Rocky Hills"/"Hills"). Mismas columnas que ARQUETIPOS mas
// [torsion, surcos]. Se sortean APARTE (_e(base, 13)): un 30 % de los planetas
// pasa a uno de estos y el resto conserva exactamente su arquetipo y sus
// parametros de la v4.
//   alienigena - Alien Ridges: el ruido de altura muy deformado por otro ruido
//                (X_Factor 0,82): crestas que se retuercen en remolinos.
//   carcavas   - Hills con Ridged Multifractal INVERTIDO: lomas redondas y
//                vaguadas en V que se ramifican, mas un poco de terrazas
//                (modificador Terracing al 0,28-0,38 en los presets).
const ARQUETIPOS_TT = [
    [32768, [0.10, 0.30], [1.30, 1.60], [0.30, 0.70], [0.05, 0.09], [0, 0], [0, 0], [0.85, 1.10], [0.55, 0.85], [0.45, 0.75], [0, 0]],
    [32768, [-0.05, 0.15], [1.10, 1.35], [0.10, 0.35], [0.08, 0.14], [0, 0], [0.00, 0.35], [0.90, 1.20], [0.50, 0.80], [0.00, 0.10], [0.40, 0.65]],
];
const TT_PROB = 19661;      // 30 % de 65536
// Fuerza de los surcos de erosion por arquetipo (colinas, alpino, mesetas,
// estratos, mixto, alienigena, carcavas): sorteo propio, _u(base, 15).
const EROSION_ARQ = [[0.45, 0.80], [1.00, 1.50], [0.70, 1.10], [0.80, 1.20], [0.60, 1.20], [0.60, 1.00], [1.00, 1.50]];
const NOMBRES_ARQUETIPO = ['colinas', 'alpino', 'mesetas', 'estratos', 'mixto', 'alienigena', 'carcavas'];
// El de la v3, para el archipielago (y para comprobar que la v4 con este
// caracter da lo mismo que la v3).
const CARACTER_NEUTRO = Object.freeze({ arquetipo: -1, montes: 0, pot: 1.35, alto: 0, filo: 0.08,
    roquedo: 0, roqPeldanos: 4, terrazas: 0, terrPeldanos: 7, escala: 1, warp: 0.80, peine: 1.0, micro: 0.0,
    torsion: 0, surcos: 0, erosion: 0 });

const _cacheCaracter = new Map();
function caracter(seed) {
    const base = Math.round(Math.abs(seed || 0) * 10);
    let c = _cacheCaracter.get(base);
    if (c) return c;
    let i, A;
    if (_e(base, 13) < TT_PROB) {
        i = _e(base, 14) < ARQUETIPOS_TT[0][0] ? 0 : 1;
        A = ARQUETIPOS_TT[i];
        i += ARQUETIPOS.length;
    } else {
        const t = _e(base, 0);
        i = 0; let acc = ARQUETIPOS[0][0];
        while (i < ARQUETIPOS.length - 1 && t >= acc) { i++; acc += ARQUETIPOS[i][0]; }
        A = ARQUETIPOS[i];
    }
    const v = (k, r) => r[0] + (r[1] - r[0]) * _u(base, k);
    c = Object.freeze({
        arquetipo: i,
        montes: v(1, A[1]), pot: v(2, A[2]), alto: v(3, A[3]), filo: v(4, A[4]),
        roquedo: v(5, A[5]), roqPeldanos: 3 + Math.floor(_e(base, 6) * 3 / 65536),
        terrazas: v(7, A[6]), terrPeldanos: 6 + Math.floor(_e(base, 8) * 5 / 65536),
        escala: v(9, A[7]), warp: v(10, A[8]),
        // Fraccion de la deformacion de los continentes que hereda el relieve.
        // Entera, estira sierras y lomas en la direccion del estiron y todo el
        // planeta sale peinado en estrias; los continentes la necesitan, el
        // relieve no.
        peine: 0.20 + 0.25 * _u(base, 11),
        // Deformacion de las octavas finas (ver _relieve).
        micro: 0.05 + 0.04 * _u(base, 12),
        // v5 (recetas de TrueTERRAIN y surcos de erosion)
        torsion: A.length > 9 ? v(16, A[9]) : 0,
        surcos: A.length > 10 ? v(17, A[10]) : 0,
        erosion: v(15, EROSION_ARQ[i]),
    });
    _cacheCaracter.set(base, c);
    return c;
}

function _gy(x, y, z) {
    return (Math.sin(x) * Math.cos(y) + Math.sin(y) * Math.cos(z) + Math.sin(z) * Math.cos(x)) / 1.5;
}

// Peso de una octava de detalle con celda c (0 = exacto, sin LOD).
// Escalones (roquedo y terrazas): un cantil es un filo; con el fundido lineal de _peso
// seguia a medias con celdas de 28 m (planetas de 85 km a 100 m de altura) y la malla lo
// dibujaba en serrucho. Entero hasta ESCALON_LOD, nada desde el doble (16/10/2026).
function _pesoEscalon(c) {
    return c > 0.0 ? Math.max(0.0, Math.min(1.0, 2.0 - c / ESCALON_LOD)) : 1.0;
}
function _peso(lod, c) {
    return c > 0.0 ? Math.max(0.0, Math.min(1.0, lod / c)) : 1.0;
}

/**
 * Relieve [0,1] sobre el dominio ya deformado. `c` es el tamaño de celda para
 * el nivel de detalle; 0 = exacto (colision). El servidor solo usa c = 0; el
 * cliente usa las dos (PlanetTerrain.gd, planet_terrain.gdshaderinc).
 */
// `grueso` (v5): sin las octavas finas (r3, c3, detalle, micro, la 2a red de
// surcos y la 2a octava del roquedo). Solo para sacar la PENDIENTE de los
// surcos: la direccion de un barranco de 220 m la deciden las formas grandes,
// y asi cuesta la mitad.
function _relieve(px0, py0, pz0, c, car, grueso = false) {
    // Escala horizontal del caracter. Los niveles de detalle estan en metros:
    // con las ondas mas cortas, se funden antes (lod / E).
    const E = car.escala;
    const px = px0 * E, py = py0 * E, pz = pz0 * E;
    // Deformacion suave: tuerce lomas y sierras sin cambiar su escala.
    let qx = px + _gy(px * 3.1 + 1.7, py * 3.1 + 9.2, pz * 3.1 + 4.4) * 0.14;
    let qy = py + _gy(py * 3.3 + 5.1, pz * 3.3 + 2.8, px * 3.3 + 7.6) * 0.14;
    let qz = pz + _gy(pz * 2.9 + 8.3, px * 2.9 + 3.9, py * 2.9 + 6.1) * 0.14;
    // Torsion (v5, receta "Alien Ridges"): una segunda deformacion, grande
    // (~6 km de periodo, hasta ~900 m de desplazamiento), retuerce sierras y
    // lomas en remolinos. Va antes de todo: tambien tuerce la mascara de montes.
    if (car.torsion > 0.0) {
        const T = car.torsion;
        const tx = _gy(qx * 1.6 + 4.7, qy * 1.6 + 0.9, qz * 1.6 + 6.2);
        const ty = _gy(qy * 1.7 + 2.3, qz * 1.7 + 7.4, qx * 1.7 + 1.1);
        const tz = _gy(qz * 1.5 + 8.8, qx * 1.5 + 5.6, qy * 1.5 + 3.0);
        qx += tx * T; qy += ty * T; qz += tz * T;
    }
    // Tres giros del dominio (la matriz es ortonormal: no cambia escalas).
    const ax = 0.80 * qy + 0.60 * qz;
    const ay = -0.80 * qx + 0.36 * qy - 0.48 * qz;
    const az = -0.60 * qx - 0.48 * qy + 0.64 * qz;
    const bx = 0.80 * ay + 0.60 * az;
    const by = -0.80 * ax + 0.36 * ay - 0.48 * az;
    const bz = -0.60 * ax - 0.48 * ay + 0.64 * az;
    let cx = 0.80 * by + 0.60 * bz;
    let cy = -0.80 * bx + 0.36 * by - 0.48 * bz;
    let cz = -0.60 * bx - 0.48 * by + 0.64 * bz;

    // Un giroide es PERIODICO: sus octavas finas, aunque giradas, dibujan una
    // trama regular de estrias en diagonal, la misma en todos los planetas.
    // Un campo de escala media (~1,7 km) tuerce solo esas octavas (la c y la
    // b de las finas); las grandes (sierras, montes) no se tocan.
    let fbx = bx, fby = by, fbz = bz, fax = ax, fay = ay, faz = az;
    if (car.micro > 0.0 && !grueso) {
        const m = car.micro;
        const wx = _gy(ax * 6.1 + 3.3, ay * 6.1 + 7.1, az * 6.1 + 1.9) * m;
        const wy = _gy(ay * 5.7 + 0.8, az * 5.7 + 4.6, ax * 5.7 + 9.0) * m;
        const wz = _gy(az * 6.4 + 6.2, ax * 6.4 + 2.5, ay * 6.4 + 5.3) * m;
        cx += wx; cy += wy; cz += wz;
        fbx += wy; fby += wz; fbz += wx;
        fax += wz; fay += wx; faz += wy;
    }

    // Donde hay sierra y donde valle abierto (escala de ~8 km). El caracter
    // mueve el umbral: un mundo alpino es casi todo sierra.
    let montes = _gy(qx * 1.25 + 11.0, qy * 1.25 + 3.0, qz * 1.25 + 7.0);
    montes = Math.max(0.0, Math.min(1.0, (montes + 0.10 + car.montes) / 0.70));
    montes = montes * montes * (3.0 - 2.0 * montes);

    const k0 = car.filo;
    const mediaK = _crestaMedia(k0);
    const r1g = _gy(ax * 4.3 + 0.3, ay * 4.3 + 1.9, az * 4.3 + 5.2);
    let r1 = _cresta(r1g, R1_ONDA / E, c, k0);
    const r2g = _gy(bx * 9.1 + 4.1, by * 9.1 + 0.7, bz * 9.1 + 2.6);
    let r2 = _cresta(r2g, R2_ONDA / E, c, k0);
    r2 = mediaK + (r2 - mediaK) * _peso(R2_LOD / E, c);
    let r3 = mediaK;
    if (!grueso) {
        const r3g = _gy(cx * 19.3 + 1.3, cy * 19.3 + 6.6, cz * 19.3 + 3.9);
        r3 = mediaK + (_cresta(r3g, R3_ONDA / E, c, k0) - mediaK) * _peso(R3_LOD / E, c);
    }
    // Cada octava de cresta pesa segun la anterior: aristas afiladas arriba,
    // faldas suaves abajo.
    const crestas = r1 * 0.58 + r2 * r1 * 0.30 + r3 * r2 * 0.12;

    const c1 = _gy(fbx * 11.0 + 2.2, fby * 11.0 + 5.5, fbz * 11.0 + 0.9) * _peso(C1_LOD / E, c);
    const c2 = _gy(cx * 23.0 + 6.1, cy * 23.0 + 3.3, cz * 23.0 + 8.8) * _peso(C2_LOD / E, c);
    const c3 = grueso ? 0.0 : _gy(fax * 47.0 + 9.4, fay * 47.0 + 2.8, faz * 47.0 + 4.7) * _peso(C3_LOD / E, c);
    const colinas = 0.5 + 0.5 * (c1 * 0.58 + c2 * 0.40 + c3 * 0.24);

    const d1 = grueso ? 0.0 : _gy(cx * 71.0 + 3.7, cy * 71.0 + 8.1, cz * 71.0 + 1.2) * _peso(D1_LOD / E, c);
    const d2 = grueso ? 0.0 : _gy(fbx * 113.0 + 7.9, fby * 113.0 + 4.4, fbz * 113.0 + 6.3) * _peso(D2_LOD / E, c);
    const detalle = d1 * 0.6 + d2 * 0.4;

    let relief = colinas * 0.70 * (1.0 - montes)
        + (crestas * 0.92 + colinas * 0.20) * montes
        + detalle * 0.03;

    // Roquedo: altiplanos en escalones con cantiles. Un campo de dos octavas
    // (8 y 4 km) cortado en peldaños; el cantil se funde a la rampa cuando la
    // celda no lo resuelve (como la terraza del cañon), con la media intacta.
    if (car.roquedo > 0.0) {
        const m = _gy(bx * 7.5 + 2.4, by * 7.5 + 6.1, bz * 7.5 + 0.8) * 0.7
            + (grueso ? 0.0 : _gy(cx * 16.0 + 5.5, cy * 16.0 + 1.4, cz * 16.0 + 3.3) * 0.3 * _peso(C1_LOD / E, c));
        let t = Math.max(0.0, Math.min(1.0, (m + 0.15) / 0.70));
        t = t * t * (3.0 - 2.0 * t);
        const mesa = t + (_terraza(t, car.roqPeldanos, ROQ_TABICA) - t) * _pesoEscalon(c);
        relief = relief * (1.0 - car.roquedo) + (0.12 + mesa * 0.78 + detalle * 0.02) * car.roquedo;
    }

    // Surcos (v5, receta "Hills" de TrueTERRAIN: ridged multifractal invertido):
    // dos redes de vaguadas en V (800 y 380 m) que hunden el relieve a lo largo
    // de su linea. Es la cresta al reves, con su misma media compensada, y el
    // factor se divide por su media: la altura media no cambia y la costa
    // tampoco. Las octavas se funden hacia la media con la celda.
    if (car.surcos > 0.0) {
        let s1 = mediaK, s2 = mediaK;
        const w1 = _peso(SURCO1_LOD / E, c), w2 = _peso(SURCO2_LOD / E, c);
        if (w1 > 0.0) s1 = mediaK + (_cresta(_gy(bx * 13.0 + 5.3, by * 13.0 + 2.2, bz * 13.0 + 7.1), SURCO1_ONDA / E, c, k0) - mediaK) * w1;
        if (w2 > 0.0 && !grueso) s2 = mediaK + (_cresta(_gy(fax * 27.6 + 1.6, fay * 27.6 + 8.4, faz * 27.6 + 3.7), SURCO2_ONDA / E, c, k0) - mediaK) * w2;
        const v = s1 * 0.75 + s2 * 0.25;
        relief *= 1.0 + car.surcos * ((1.0 - v) / (1.0 - mediaK) - 1.0);
    }

    // Exponente > 1: hunde los valles y afila las cumbres.
    relief = Math.pow(Math.max(0.0, Math.min(1.0, relief)), car.pot);

    // Estratos: capas expuestas en terrazas sobre todo el relieve.
    if (car.terrazas > 0.0) {
        relief += (_terraza(relief, car.terrPeldanos, TERR_TABICA) - relief) * car.terrazas * _pesoEscalon(c);
    }
    return relief;
}

// ------------------------------------------------------------
//  SURCOS POR PENDIENTE: filtro de erosion (v5, 15/10/2026)
//
//  El ruido no talla: ningun giroide da surcos que bajan por la ladera. Un
//  azulejo erosionado fijo tampoco (se probo: sus surcos no siguen la pendiente
//  del monte que tienen debajo y se leian como lomas). Aqui los surcos se
//  ORIENTAN con la pendiente del propio relieve:
//
//    1. La pendiente sale del relieve GRUESO (celda FE_GRAD_C, sin el filtro)
//       por diferencias finitas a FE_GRAD_PASO metros: misma cuenta en las tres
//       copias, con independencia del nivel de detalle de quien pregunte.
//    2. Ondas de Gabor (idea del ruido de erosion de C. John / R. S. Johansen):
//       en cada celda de una reticula un punto al azar emite una onda coseno
//       que varia ATRAVESANDO la ladera, o sea crestas y vaguadas que corren
//       cuesta abajo; las de las 9 celdas vecinas se mezclan con un nucleo
//       suave de radio 1 (sin cortes). El azar es un hash de ENTEROS (exacto
//       en JS, GDScript y GLSL, como el caracter).
//    3. Dos octavas (FE_CELDA); en la segunda la direccion se tuerce con la
//       pendiente de la primera, y asi los surcos finos se ramifican.
//    4. Sobre la esfera, triplanar en METROS (como el sello fijo que sustituye): la
//       pendiente 3D se proyecta en cada plano.
//
//  Solo en tierra (mascara) y con pendiente (FE_PEND_*): en llano no hay
//  surcos. Cada octava se apaga del todo cuando la celda del nivel de detalle
//  ya no la resuelve (y entonces ni se calcula: la esfera lejana no lo paga).
//  La media de la onda es ~0: la costa no se mueve.
// ------------------------------------------------------------
const FE_CELDA = [220.0, 70.0];     // separacion de los surcos de cada octava (m)
const FE_PESO = [1.0, 0.25];
const FE_METROS = 30.0;             // profundidad con erosion = 1 y pendiente plena
const FE_GRAD_C = 140.0;            // celda del relieve del que sale la pendiente
const FE_GRAD_PASO = 45.0;          // paso de la diferencia finita (m)
const FE_PEND_MIN = 0.06, FE_PEND_MAX = 0.35;
const FE_TORCE = 0.3;               // cuanto tuerce la 1a octava la direccion de la 2a
const FE_UMBRAL = 0.1;
const FE_VISTA = 0.6;               // por debajo de esta fraccion de la pendiente, el plano pierde peso
const DOS_PI = 6.283185307179586;
const FE_ONDAS = 1.6;               // ondas por celda: surcos mas largos que anchos
// LOD (solo con celda c > 0): la octava va entera hasta 6 puntos por onda (L/9,6) y nada
// desde 3 (L/4,8). Con 0,4 L/0,8 L un parche de 85 km (celdas de 50-90 m en el borde)
// muestreaba ondas de 137 m con 1-2 puntos: dientes de sierra en toda ladera (16/10/2026).
const FE_FUNDE = 6.0 * FE_ONDAS;
// surcos por pendiente APAGADOS (v6, 16/10/2026): en los planetas de 70-100 km las laderas
// que bajan al mar salian peinadas cada ~140 m y la costa se leia como un serrucho; el
// usuario: "las costas estan rotisimas". El codigo se queda para retomarlo con otra forma.
const SURCOS_ACTIVOS = false;

// La octava de celda L se ve entera hasta c = 0,4 L y desaparece en c = 0,8 L.
function _feFunde(L, c) {
    return c > 0.0 ? Math.max(0.0, Math.min(1.0, 2.0 - c * FE_FUNDE / L)) : 1.0;
}
function _feHash(ix, iy, k) {
    return _hash32((Math.imul(ix, 73856093) ^ Math.imul(iy, 19349663) ^ Math.imul(k, 83492791)) >>> 0);
}
// Una octava en el plano (a, b) en celdas, con la direccion de variacion (dx, dy)
// unitaria. Devuelve el valor [-1, 1] y su derivada en (_feDa, _feDb).
let _feDa = 0.0, _feDb = 0.0;
function _feOnda(a, b, dx, dy, k) {
    const ia = Math.floor(a), ib = Math.floor(b);
    const fa = a - ia, fb = b - ib;
    let va = 0.0, da = 0.0, db = 0.0, wt = 0.0;
    for (let i = -1; i <= 1; i++) {
        for (let j = -1; j <= 1; j++) {
            const h = _feHash(ia + i, ib + j, k);
            const pa = fa - i - (h & 65535) / 131072.0;
            const pb = fb - j - (h >>> 16) / 131072.0;
            const d = pa * pa + pb * pb;
            if (d >= 1.0) continue;
            const w = (1.0 - d) * (1.0 - d);
            const fase = DOS_PI * FE_ONDAS * (pa * dx + pb * dy);
            const sn = Math.sin(fase);
            va += Math.cos(fase) * w;
            da -= sn * dx * w;
            db -= sn * dy * w;
            wt += w;
        }
    }
    _feDa = DOS_PI * FE_ONDAS * da / wt; _feDb = DOS_PI * FE_ONDAS * db / wt;
    return va / wt;
}
// Surcos en un plano: coordenadas (a, b) en metros y pendiente proyectada (ga, gb).
function _fePlano(a, b, ga, gb, k, w1, w2) {
    const gl = Math.sqrt(ga * ga + gb * gb);
    if (gl < 1e-9) return 0.0;
    // La onda varia ATRAVESANDO la ladera: direccion perpendicular a la pendiente.
    let dx = -gb / gl, dy = ga / gl;
    const v1 = _feOnda(a / FE_CELDA[0], b / FE_CELDA[0], dx, dy, k);
    let r = v1 * FE_PESO[0] * w1;
    if (w2 > 0.0) {
        // La segunda octava sigue la pendiente torcida por la primera: ramifica.
        // La derivada de la onda va por celda: a m/m con su celda y su altura.
        const kd = FE_TORCE * FE_METROS / FE_CELDA[0];
        const ta = ga + _feDa * kd, tb = gb + _feDb * kd;
        const tl = Math.sqrt(ta * ta + tb * tb);
        if (tl > 1e-9) { dx = -tb / tl; dy = ta / tl; }
        r += _feOnda(a / FE_CELDA[1], b / FE_CELDA[1], dx, dy, k + 1) * FE_PESO[1] * w2;
    }
    return r;
}
// Surcos en metros en (n) para el planeta (s, car, f, R); c = celda del que pregunta.
function _surcos(nx, ny, nz, s, c, car, f, R) {
    const w1 = _feFunde(FE_CELDA[0], c);
    if (w1 <= 0.0) return 0.0;
    const w2 = _feFunde(FE_CELDA[1], c);
    // Pendiente 3D por diferencias sobre los tres ejes FIJOS del mundo: con una
    // base tangente (como terrainSlope) la direccion salta donde la base cambia
    // de eje y los surcos dejaban una costura recta. Sum(a a^T) = I: la suma
    // ponderada por los ejes da el gradiente tangente sin elegir base.
    const e = FE_GRAD_PASO / R, A = amplitud(R) / FE_GRAD_PASO;
    const h0 = _elevBase(nx, ny, nz, s, FE_GRAD_C, car, f, true);
    let ql = Math.sqrt((nx + e) * (nx + e) + ny * ny + nz * nz);
    const gx0 = (_elevBase((nx + e) / ql, ny / ql, nz / ql, s, FE_GRAD_C, car, f, true) - h0) * A;
    ql = Math.sqrt(nx * nx + (ny + e) * (ny + e) + nz * nz);
    const gy0 = (_elevBase(nx / ql, (ny + e) / ql, nz / ql, s, FE_GRAD_C, car, f, true) - h0) * A;
    ql = Math.sqrt(nx * nx + ny * ny + (nz + e) * (nz + e));
    const gz0 = (_elevBase(nx / ql, ny / ql, (nz + e) / ql, s, FE_GRAD_C, car, f, true) - h0) * A;
    // Quitar la componente radial (la diferencia a lo largo de n es ~0 de todos modos).
    const gr = gx0 * nx + gy0 * ny + gz0 * nz;
    const Gx = gx0 - gr * nx, Gy = gy0 - gr * ny, Gz = gz0 - gr * nz;
    const pend = Math.sqrt(Gx * Gx + Gy * Gy + Gz * Gz);
    let kp = Math.max(0.0, Math.min(1.0, (pend - FE_PEND_MIN) / (FE_PEND_MAX - FE_PEND_MIN)));
    if (kp <= 0.0) return 0.0;
    kp = kp * kp * (3.0 - 2.0 * kp);
    const X = nx * R + s * 311.7, Y = ny * R + s * 173.3, Z = nz * R + s * 529.1;
    let px = nx * nx, py = ny * ny, pz = nz * nz;
    px *= px; py *= py; pz *= pz;
    const sum = px + py + pz;
    // Cada plano pesa tambien por lo bien que ve la pendiente: si la pendiente
    // casi cae a lo largo de su eje, su proyeccion tiende a cero y la direccion
    // de los surcos se daria la vuelta de golpe (costura).
    const qx = Math.min(1.0, Math.sqrt(Gy * Gy + Gz * Gz) / (FE_VISTA * pend));
    const qy = Math.min(1.0, Math.sqrt(Gz * Gz + Gx * Gx) / (FE_VISTA * pend));
    const qz = Math.min(1.0, Math.sqrt(Gx * Gx + Gy * Gy) / (FE_VISTA * pend));
    px = Math.max(0.0, px / sum - FE_UMBRAL) * qx * qx;
    py = Math.max(0.0, py / sum - FE_UMBRAL) * qy * qy;
    pz = Math.max(0.0, pz / sum - FE_UMBRAL) * qz * qz;
    let r = 0.0;
    if (px > 0.0) r += _fePlano(Y, Z, Gy, Gz, 0, w1, w2) * px;
    if (py > 0.0) r += _fePlano(Z, X, Gz, Gx, 2, w1, w2) * py;
    if (pz > 0.0) r += _fePlano(X, Y, Gx, Gy, 4, w1, w2) * pz;
    return r / (px + py + pz) * kp * car.erosion * FE_METROS;
}

// Elevacion de continentes con relieve y caracter: la v3 mas las cumbres.
// Las cumbres suben solo por encima de PICO_DESDE, asi que costas y fondos
// quedan donde los pone la mascara.
function _continentes(rel, mask, car) {
    let h = mask * MASK_WEIGHT + rel * (RELIEF_BASE + RELIEF_LAND * mask);
    if (car.alto > 0.0) {
        const p = Math.max(0.0, (rel - PICO_DESDE) / (1.0 - PICO_DESDE));
        h += car.alto * ALTO_K * mask * p * Math.sqrt(p);
    }
    return Math.max(0.0, Math.min(H_MAX, h));
}

// ------------------------------------------------------------
//  FORMAS ESPECIALES, escondidas en el propio `seed`
//
//  Un seed por encima de cierta base activa otra forma en vez de la de
//  continentes y oceanos. Asi no hay que enhebrar un parametro nuevo por los
//  ~40 sitios que ya pasan `terrainSeed` (aterrizaje, ciudades, viviendas,
//  nubes...). Lo que queda por encima de la base es la semilla de verdad.
//
//    [   0, 1000)  continentes y oceanos
//    [1000, 2000)  cañon: altiplano cortado por gargantas en terrazas
//    [2000, 3000)  hielo: placas partidas por grietas
//    [3000, 4000)  archipielago: mar con islas pequeñas y altas
//    [4000, 5000)  gas: un gigante gaseoso. No tiene suelo: su "superficie"
//                  es la capa alta de nubes, una esfera lisa (GAS_CAPA).
//                  Asi todo lo que mide alturas -gravedad, atmosfera,
//                  avisos de suelo- sigue funcionando sin un caso aparte;
//                  lo que no debe pasar (posarse, ciudades) lo cierra el
//                  servidor mirando la forma.
//
//  Quien necesite saber la forma pregunta a forma(seed), nunca compara
//  contra una base a mano: con una sola base, "seed >= 1000" queria decir
//  cañon, y con tres habria tomado el hielo por un cañon.
// ------------------------------------------------------------
const CANYON_SEED_BASE = 1000.0;
const HIELO_SEED_BASE = 2000.0;
const ARCHIPIELAGO_SEED_BASE = 3000.0;
const GAS_SEED_BASE = 4000.0;
const FORMAS_FIN = 5000.0;
// Cota de la capa de nubes de un gaseoso, en la escala [0,1] del relieve.
const GAS_CAPA = 0.5;

function forma(seed) {
    const s = seed || 0.0;
    if (s >= FORMAS_FIN || s < CANYON_SEED_BASE) return 'normal';
    if (s < HIELO_SEED_BASE) return 'canon';
    if (s < ARCHIPIELAGO_SEED_BASE) return 'hielo';
    if (s < GAS_SEED_BASE) return 'archipielago';
    return 'gas';
}

// Deformacion del dominio comun a todas las formas: sin ella una suma de
// senos da franjas paralelas en vez de manchas organicas.
function _dominio(nx, ny, nz, s) {
    const rx = nx * DOMAIN + s;
    const ry = ny * DOMAIN + s * 0.7;
    const rz = nz * DOMAIN - s * 1.3;
    return [
        rx + Math.sin(ry * 1.7 + 2.1) * Math.cos(rz * 1.3) * 0.80,
        ry + Math.sin(rz * 1.9 + 4.3) * Math.cos(rx * 1.1) * 0.80,
        rz + Math.sin(rx * 2.3 + 1.7) * Math.cos(ry * 1.5) * 0.80,
    ];
}

// Una linea meandrica -el cero de un seno deformado- que corta el terreno.
// `ancho` es el grosor del corte en el dominio deformado; `warp`, cuanto
// serpentea. `fondo` es la fraccion del ancho que es suelo PLANO: 0 da una
// V (el cañon v1, que de cerca se leia como dunas), 0,35 una garganta de
// fondo plano y paredes empinadas.
function _canyonGrieta(px, pz, freqA, freqB, ancho, warp, fase, fondo) {
    const a = px * freqA + Math.sin(pz * freqB * 0.6 + 1.3 + fase) * warp;
    const b = pz * freqB - Math.sin(px * freqA * 0.7 - 2.1 + fase) * warp;
    const v = Math.abs(Math.sin(a + b * 0.7));
    let t = Math.min(1.0, v / ancho);
    t = Math.max(0.0, (t - fondo) / (1.0 - fondo));
    // Suave en vez de un corte duro: la pared tiene talud, no es un escalon
    // de un solo texel.
    return 1.0 - t * t * (3.0 - 2.0 * t);
}

// Escalera de `n` peldaños sobre x en [0,1]: huellas planas y tabicas que
// ocupan la fraccion `d` de cada peldaño. Continua (el final de un peldaño
// es el principio del siguiente), asi que una diferencia minima de entrada
// entre JS y float32 da una diferencia minima de salida. Con la media
// corregida: (1 - d) / (2 n) es lo que la escalera rebaja de media respecto
// a la rampa, y fundirla hacia la rampa con la distancia no mueve la cota
// media.
function _terraza(x, n, d) {
    const f = x * n;
    const i = Math.floor(f);
    let r = Math.max(0.0, Math.min(1.0, (f - i - (1.0 - d)) / d));
    r = r * r * (3.0 - 2.0 * r);
    return (i + r) / n + (1.0 - d) / (2.0 * n);
}

// ---------------- CAÑON (v2) ----------------
// La v1 tenia gargantas en V y laderas lisas cubiertas de un grano de senos:
// de cerca se leia como un campo de dunas. Ahora: gargantas ANCHAS (un cañon
// de verdad es mucho mas ancho que hondo; estrecharlas las convertia en
// rayas finas vistas desde el aire) con FONDO PLANO y paredes en TERRAZAS
// -los estratos-, la meseta de arriba casi lisa, y el grano hecho con
// giroides: el de senos dibujaba un moare de rayas paralelas.
const CANYON_PELDANOS = 6.0;
const CANYON_TABICA = 0.30;

function canyonElevation(nx, ny, nz, seed, f = 1.0) {
    // f: escala del relieve de los planetas grandes (las gargantas guardan su
    // tamaño en metros, como el relieve de los continentes).
    let [px, py, pz] = _dominio(nx, ny, nz, seed);
    px *= f; py *= f; pz *= f;

    // Altiplano: separa la MESETA alta de las tierras bajas entre mesetas.
    let mesa = Math.sin(px * 0.55) * Math.cos(pz * 0.62)
        + 0.5 * Math.sin(pz * 0.9 - py * 0.7) * Math.cos(px * 0.8);
    mesa = mesa / 1.5;
    mesa = Math.max(0.0, Math.min(1.0, mesa * 0.5 + 0.55));
    mesa = mesa * mesa * (3.0 - 2.0 * mesa);
    mesa = mesa * mesa * (3.0 - 2.0 * mesa);

    // Tres redes de gargantas: el cauce principal, afluentes y barrancos.
    const canonPral = _canyonGrieta(px, pz, 0.85, 0.65, 0.55, 1.1, 0.0, 0.30);
    const afluente1 = _canyonGrieta(px, pz, 1.7, 1.35, 0.40, 0.9, 3.3, 0.25);
    const afluente2 = _canyonGrieta(px, pz, 2.6, 3.1, 0.28, 0.7, 6.6, 0.20);
    const hondo = Math.max(0.0, Math.min(1.0, Math.max(canonPral, afluente1 * 0.85, afluente2 * 0.6)));

    // Perfil de la pared: 1 en la meseta, 0,08 en el fondo, en terrazas.
    const perfil = _terraza(1.0 - hondo * 0.92, CANYON_PELDANOS, CANYON_TABICA);

    // Grano: dos octavas de giroide, media 0 (ver GRANO_LOD en el cliente).
    const grano = _gy(px * 31.0 + 2.9, py * 31.0 + 7.7, pz * 31.0 + 5.1) * 0.65
        + _gy(px * 67.0 + 6.4, py * 67.0 + 1.8, pz * 67.0 + 3.3) * 0.35;

    // El grano va sobre todo al FONDO (arena); la meseta es roca casi lisa.
    let h = mesa * perfil;
    h += grano * (0.008 + 0.022 * hondo);
    // Nunca toca 0: con sea_level en 0 para estos mundos, tocar el suelo
    // exacto encenderia agua donde no la hay.
    return Math.max(0.03, Math.min(1.0, h));
}

// ---------------- HIELO ----------------
// Una placa de hielo casi plana, con ondulaciones largas, partida por tres
// redes de grietas finas y hondas en orientaciones distintas. Las grietas
// bajan hasta ~0,05: con un nivel del mar por encima, son canales de agua
// negra entre placas blancas; sin mar, simas.
const HIELO_PLACA = 0.42;

function iceElevation(nx, ny, nz, seed, f = 1.0) {
    let [px, py, pz] = _dominio(nx, ny, nz, seed);
    px *= f; py *= f; pz *= f;

    const placa = HIELO_PLACA
        + 0.07 * _gy(px * 0.9 + 1.3, py * 0.9 + 4.2, pz * 0.9 + 2.7)
        + 0.03 * _gy(px * 2.7 + 5.5, py * 2.7 + 0.6, pz * 2.7 + 8.1);

    // Cada red usa otro par de ejes del dominio: con el mismo par todas las
    // grietas correrian paralelas.
    const g1 = _canyonGrieta(px, pz, 2.1, 1.7, 0.050, 1.4, 0.5, 0.20);
    const g2 = _canyonGrieta(pz, py, 3.3, 2.9, 0.042, 1.2, 2.2, 0.20);
    const g3 = _canyonGrieta(py, px, 5.1, 4.4, 0.034, 1.0, 4.4, 0.15);
    const grieta = Math.max(g1, g2 * 0.85, g3 * 0.65);

    // Sastrugi: el viento riza la nieve en ondas bajas y alargadas. Giroide
    // estirado en un eje, no senos: los senos daban un moare de rayas.
    const sastrugi = _gy(px * 70.0 + 3.1, py * 24.0 + 8.2, pz * 24.0 + 0.4);

    const h = placa * (1.0 - grieta * 0.88) + sastrugi * 0.005;
    return Math.max(0.0, Math.min(1.0, h));
}

// ---------------- ARCHIPIELAGO ----------------
// Mar casi total. Una mascara de escala media decide donde emergen islas, y
// dentro de ellas el relieve de siempre (_relieve) las hace montañosas. Las
// islas se agrupan en cadenas porque la mascara es un giroide.
function archipelagoElevation(nx, ny, nz, seed, c, f = 1.0) {
    const [px, py, pz] = _dominio(nx, ny, nz, seed);

    const m = _gy(px * 1.7 + 2.0, py * 1.7 + 5.0, pz * 1.7 + 1.0) * 0.65
        + _gy(px * 3.9 + 7.3, py * 3.9 + 2.2, pz * 3.9 + 4.8) * 0.35;
    let isla = Math.max(0.0, Math.min(1.0, (m - 0.27) / 0.40));
    isla = isla * isla * (3.0 - 2.0 * isla);

    const relief = _relieve(px * f, py * f, pz * f, c, CARACTER_NEUTRO);
    const h = 0.12 + isla * 0.34 + relief * (0.04 + 0.52 * isla);
    return Math.max(0.0, Math.min(1.0, h));
}

/**
 * Elevacion normalizada [0,1] en un punto de la esfera unidad.
 * @param {number} nx unidad
 * @param {number} ny unidad
 * @param {number} nz unidad
 * @param {number} seed desplazamiento del dominio por planeta
 * @param {number} [radio] radio del planeta; solo cuenta por encima de
 *   RELIEVE_RADIO (ver escalaRelieve). Sin el, el de siempre.
 */
function planetElevation(nx, ny, nz, seed, radio) {
    const s = seed || 0.0;
    const f = escalaRelieve(radio);
    switch (forma(s)) {
        case 'canon': return canyonElevation(nx, ny, nz, s - CANYON_SEED_BASE, f);
        case 'hielo': return iceElevation(nx, ny, nz, s - HIELO_SEED_BASE, f);
        case 'archipielago': return archipelagoElevation(nx, ny, nz, s - ARCHIPIELAGO_SEED_BASE, 0.0, f);
        case 'gas': return GAS_CAPA;
    }
    return _elevacionContinentes(nx, ny, nz, s, 0.0, caracter(s), f, radio);
}

// c: celda del nivel de detalle (0 = exacto). `car` aparte para que los
// bancos puedan forzar el caracter neutro (la v3). Con los surcos (v5).
function _elevacionContinentes(nx, ny, nz, s, c, car, f = 1.0, radio = 7000.0) {
    const h = _elevBase(nx, ny, nz, s, c, car, f);
    if (!SURCOS_ACTIVOS || car.erosion <= 0.0) return h;
    const mask = _mascaraBase;
    if (mask <= 0.0) return h;
    const R = radio || 7000.0;
    const e = _surcos(nx, ny, nz, s, c, car, f, R);
    if (e === 0.0) return h;
    return Math.max(0.0, Math.min(H_MAX, h + e * mask / amplitud(R)));
}

// La elevacion sin los surcos (la de la v4 con el caracter). Deja la mascara
// continental en _mascaraBase para quien la necesite justo despues.
let _mascaraBase = 0.0;
function _elevBase(nx, ny, nz, s, c, car, f, grueso = false) {
    const rx = nx * DOMAIN + s;
    const ry = ny * DOMAIN + s * 0.7;
    const rz = nz * DOMAIN - s * 1.3;

    // Deformacion del dominio. Sin ella, una suma de senos genera un
    // patron periodico de franjas paralelas en vez de continentes.
    // Solo usa sin/cos, asi que sigue siendo replicable exactamente.
    // Con 0,80 en todos los planetas, las mismas estrias diagonales salian en
    // todos: el caracter la modera (0,45-0,85).
    const W = car.warp;
    const px = rx + Math.sin(ry * 1.7 + 2.1) * Math.cos(rz * 1.3) * W;
    const py = ry + Math.sin(rz * 1.9 + 4.3) * Math.cos(rx * 1.1) * W;
    const pz = rz + Math.sin(rx * 2.3 + 1.7) * Math.cos(ry * 1.5) * W;

    // --- Mascara continental ---
    // Solo dos octavas, ambas de escala planetaria: lo que decide si
    // un punto es oceano o tierra tiene que variar despacio, o la
    // costa se fragmenta en islas del tamaño de una montaña.
    let mask =
        Math.sin(px * 1.15) * Math.cos(pz * 0.95) +
        0.55 * Math.sin(pz * 1.9 + py * 1.5) * Math.cos(px * 1.35);

    mask = mask / MASK_NORM;                            // [-1, 1]
    mask = Math.max(0.0, Math.min(1.0, mask * 0.5 + MASK_BIAS));

    // Contraste. Un campo suave cortado por un umbral da una frontera
    // filiforme; empujar los valores hacia 0 o 1 produce cuencas
    // anchas y mesetas anchas, con la costa en una banda estrecha.
    mask = mask * mask * (3.0 - 2.0 * mask);
    mask = mask * mask * (3.0 - 2.0 * mask);

    // --- Relieve --- (ver _relieve), con solo parte de la deformacion.
    const K = car.peine;
    const relief = _relieve((rx + (px - rx) * K) * f, (ry + (py - ry) * K) * f, (rz + (pz - rz) * K) * f, c, car, grueso);

    // El relieve se atenua dentro de las cuencas. Sin esto una cresta
    // en mitad del oceano lo parte en dos.
    _mascaraBase = mask;
    return _continentes(relief, mask, car);
}

/**
 * Distancia desde el centro del planeta hasta la superficie posable.
 *
 * Por debajo del nivel del mar devuelve la lamina de agua, no el fondo:
 * asi la nave ameriza sobre la superficie del oceano en lugar de
 * hundirse hasta el lecho, y el shader puede pintar agua exactamente
 * donde el servidor la considera.
 */
function planetSurfaceRadius(nx, ny, nz, planetRadius, seed, seaLevel) {
    const h = planetElevation(nx, ny, nz, seed, planetRadius);
    const sea = (seaLevel === undefined) ? 0.0 : seaLevel;
    const amp = amplitud(planetRadius);
    return planetRadius + MIN_HEIGHT + Math.max(h, sea) * amp;
}

/**
 * Altura del terreno sobre el radio nominal (sin el radio).
 */
function planetTerrainHeight(nx, ny, nz, planetRadius, seed) {
    const h = planetElevation(nx, ny, nz, seed, planetRadius);
    return MIN_HEIGHT + h * amplitud(planetRadius);
}

// Paso angular para la diferencia finita de la pendiente, en radianes.
// Pequeno para capturar el relieve que se pisa (~86 u de onda, ver
// planetElevation) sin caer en el ruido de una sola muestra.
const SLOPE_EPS_RAD = 0.0015;

/**
 * Pendiente local de la superficie POSABLE (incluye el nivel del mar,
 * no el ruido crudo) en un punto de la esfera unidad. Devuelve la
 * tangente aproximada del angulo de la ladera -0 llano, mayor cuanto
 * mas empinado-, por diferencia finita en una base tangente al punto.
 *
 * Es una funcion PURA, del mismo estilo que el resto de este modulo:
 * no depende de ninguna nave ni de ningun estado del servidor, asi que
 * el item 14.3 (aterrizar de verdad) puede endurecer el aterrizaje en
 * cuesta sin tocar la forma del terreno ni su replica en el cliente.
 */
function terrainSlope(nx, ny, nz, planetRadius, seed, seaLevel) {
    // Base tangente en (nx,ny,nz): cualquier eje del mundo no paralelo
    // sirve de punto de partida para el primer vector tangente.
    const ax = Math.abs(ny) < 0.9 ? 0 : 1;
    const ay = Math.abs(ny) < 0.9 ? 1 : 0;
    const az = 0;
    let ex = ny * az - nz * ay;
    let ey = nz * ax - nx * az;
    let ez = nx * ay - ny * ax;
    const el = Math.sqrt(ex * ex + ey * ey + ez * ez) || 1;
    ex /= el; ey /= el; ez /= el;
    // El segundo tangente, perpendicular al primero y a la normal.
    const tx = ny * ez - nz * ey;
    const ty = nz * ex - nx * ez;
    const tz = nx * ey - ny * ex;

    function alturaHacia(dx, dy, dz) {
        let px = nx + dx * SLOPE_EPS_RAD;
        let py = ny + dy * SLOPE_EPS_RAD;
        let pz = nz + dz * SLOPE_EPS_RAD;
        const l = Math.sqrt(px * px + py * py + pz * pz) || 1;
        return planetSurfaceRadius(px / l, py / l, pz / l, planetRadius, seed, seaLevel);
    }

    const paso = SLOPE_EPS_RAD * planetRadius;
    const gradE = (alturaHacia(ex, ey, ez) - alturaHacia(-ex, -ey, -ez)) / (2 * paso);
    const gradT = (alturaHacia(tx, ty, tz) - alturaHacia(-tx, -ty, -tz)) / (2 * paso);
    return Math.sqrt(gradE * gradE + gradT * gradT);
}

module.exports = {
    DOMAIN,
    MIN_HEIGHT,
    AMPLITUDE_RATIO,
    CANYON_SEED_BASE,
    HIELO_SEED_BASE,
    ARCHIPIELAGO_SEED_BASE,
    GAS_SEED_BASE,
    GAS_CAPA,
    TERRAIN_VERSION,
    RELIEVE_RADIO,
    escalaRelieve,
    amplitud,
    H_MAX,
    CARACTER_NEUTRO,
    ARQUETIPOS,
    ARQUETIPOS_TT,
    NOMBRES_ARQUETIPO,
    _surcos,
    _elevBase,
    caracter,
    _elevacionContinentes,
    _hash32,
    forma,
    planetElevation,
    planetSurfaceRadius,
    planetTerrainHeight,
    terrainSlope,
};
