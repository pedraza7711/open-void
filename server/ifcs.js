/**
 * IFCS -SISTEMA INTELIGENTE DE CONTROL DE VUELO-, semirrealista.
 *
 * Inspirado en el de Star Citizen: la nave es un cuerpo con seis grados de
 * libertad empujado por PROPULSORES LIMITADOS, y el piloto no mueve la nave,
 * le pide cosas al IFCS, que decide cuanto empuje dar en cada eje:
 *
 *   ACOPLADO (por defecto): los mandos piden una VELOCIDAD -adelante,
 *     lateral, vertical- en los ejes de la nave. Soltar los mandos es pedir
 *     velocidad cero: el IFCS frena solo, anula la deriva y compensa la
 *     gravedad (la nave se queda flotando). Girar el morro a mucha velocidad
 *     obliga a los propulsores laterales a torcer la trayectoria, y como no
 *     les llega, la nave DERRAPA: eso es lo que da el tacto.
 *   DESACOPLADO: los mandos son EMPUJE. La velocidad se conserva (inercia
 *     pura) y se puede volar de lado o hacia atras mirando a otro sitio. Solo
 *     se sigue compensando la gravedad, para no caer como una piedra.
 *
 * En los dos, los giros van por VELOCIDAD ANGULAR con aceleracion limitada:
 * el morro arranca y se para con inercia, no se clava.
 *
 * DENTRO DEL AIRE (20/10/2026) la nave ya no vuela como en el vacio. El casco
 * SUSTENTA segun el angulo de ataque (y entra en PERDIDA si se tira de mas o
 * se va lenta), el aire la orienta hacia su trayectoria como una VELETA,
 * volar de lado frena y sacude, el VIENTO la empuja y las RAFAGAS la zarandean
 * (un campo de turbulencia que se calcula igual aqui y en el cliente, sin
 * red). Y el IFCS tiene dos maneras de llevarlo, el boton ASISTENCIA:
 *
 *   REALISTA (por defecto): el control de giro es BLANDO (no anula los
 *     golpes del aire, solo los amortigua) y, cuando hay presion de aire
 *     para volar como un avion -velocidad y densidad-, el IFCS deja de anular
 *     la deriva y de compensar la gravedad con los propulsores: a velocidad
 *     se vuela con las alas. Para virar hay que alabear y tirar del morro; la
 *     guiñada sola apenas tuerce la trayectoria. Lento o parada (precision,
 *     aterrizar), los propulsores de sustentacion vuelven a mandar, con el
 *     viento encima.
 *   ASISTIDO: como antes de esta fecha: el IFCS anula derivas, golpes y
 *     aire con lo que den los propulsores. A cambio, en el aire el tope de
 *     velocidad baja (`ifcs_asistido_tope`): los propulsores van ocupados.
 *
 * Modos de velocidad: PRECISION (aterrizar y maniobrar en la ciudad), SCM
 * (combate, el normal) y NAV (viaje: mas rapido, gira peor). El LIMITADOR se
 * ajusta dentro del tope del modo. CRUCERO fija la velocidad hacia delante.
 * POSTCOMBUSTION multiplica los propulsores y gasta una reserva que se
 * recarga. FRENO: velocidad cero con todo lo que den los propulsores, en
 * cualquier modo. G-SAFE recorta el empuje para que el piloto no pase de sus
 * limites de fuerza G.
 *
 * El piloto AGUANTA fuerza G: sostenida por encima de su tolerancia acumula
 * estres (vision en tunel en el cliente) y si llega al tope pierde el
 * conocimiento unos segundos -los mandos no responden; el IFCS acoplado
 * mantiene la nave-.
 *
 * ESTE ARCHIVO TIENE UNA COPIA EXACTA EN client/scripts/IFCS.gd: el cliente
 * lo usa para PREDECIR la nave propia sin esperar al servidor. Cualquier
 * cambio aqui va alli tambien, y el banco de paridad
 * (server/tests/ifcs_paridad.js + client/tests/ifcs_paridad.gd) lo vigila.
 * Por eso aqui no hay objetos ni vectores: numeros sueltos, las mismas
 * operaciones en el mismo orden.
 *
 * Modulo puro: no sabe de barcos del servidor, ni de red, ni de disco.
 */
const Ajustes = require('./ajustes');

const G0 = 9.81;
const GRAD = 180 / Math.PI;

// Pasos de integracion por segundo. El servidor corre a 10 Hz: son 6
// subpasos por tick. El cliente usa el mismo paso fijo.
const PASO = 1 / 60;

// Cuanto tarda el IFCS acoplado en alcanzar la velocidad pedida si los
// propulsores dieran de si (constante de tiempo, s). Mas pequeño es mas
// nervioso; mas grande, mas blando. ASISTIDO usa TAU; REALISTA, TAU_REAL.
const TAU = 0.30;
const TAU_REAL = 0.90;
const TAU_FRENO = 0.12;
// REALISTA: el control de giro persigue la velocidad angular pedida con esta
// constante de tiempo (s) y sin anular lo que empuja el aire. Lo que el aire
// empuja de mas se queda: a 0,25 s un golpe de 20 °/s² tuerce el morro 5 °/s.
const RIGIDEZ_GIRO = 0.25;
// ASISTIDO, dentro del aire: fraccion del tope de velocidad del modo.
const ASISTIDO_TOPE = 0.80;
// Presion dinamica (normalizada: 1 = la velocidad de sustentacion del perfil a
// nivel del mar) entre la que la nave pasa de volar con los propulsores a
// volar con el casco. Por debajo, VTOL; por encima, avion.
const AERO_Q_DESDE = 0.15;
const AERO_Q_HASTA = 0.60;
// Fuerza de los golpes de las rafagas en el giro (°/s² por m/s de rafaga).
const TURB_GIRO = 4.0;
// NIVELAR volando como un avion: lleva la senda (no el morro) al horizonte.
// Ganancia del angulo de ataque (1/s) y cuantos grados de angulo de ataque
// pide por cada grado de senda.
const NIVELA_ALFA = 3.0;
const NIVELA_SENDA = 0.8;

// AVERIAS QUE SE NOTAN EN LAS MANOS (20/10/2026). Los sistemas de a bordo
// (sistemas_nave/, fxIFCS) dicen donde queda el centro de empuje de los
// motores principales (`averia.mx`, metros a estribor del eje) y lo que
// sustenta cada lado del casco (`averia.alaB` / `alaE`, 0..1). Un motor roto
// a un lado deja el empuje torcido: la nave guiña hacia el lado del motor
// muerto (°/s² por m/s² de empuje adelante y por metro de desvio). Un lado
// tocado sustenta menos y la nave alabea hacia el (°/s² por m/s² de
// sustentacion y por unidad de diferencia). ASISTIDO compensa esta fraccion;
// lo que queda se nota (REALISTA no compensa nada: es el control blando).
const AVERIA_MOTOR_GIRO = 0.2;
const AVERIA_ALA_ALABEO = 3.0;
const AVERIA_COMPENSA = 0.6;
// MASA A UN LADO (fase 4 de pasajeros: la gente en una ventanilla). `averia.cm`: toneladas de mas en
// babor (negativo, en estribor). Alabea hacia ese lado aunque la nave no vuele como un avion (en
// estacionario los propulsores tambien la notan): °/s² por m/s² de gravedad y por tonelada.
const AVERIA_CM_ALABEO = 0.7;

// HIELO EN EL CASCO (0..1, `e.hielo`). Con frio (`env.frio`, 0..1) y humedad
// (`env.humedad`) se acumula; pesa (masa +HIELO_PESO entero), sustenta menos
// (-HIELO_SUST), entra antes en perdida (-HIELO_PERDIDA °) y frena
// (+HIELO_CD de resistencia). Se va con el calor: sin frio (por debajo de
// HIELO_FRIO_FUNDE se funde a HIELO_DERRITE por segundo), con el de la
// reentrada (por encima de HIELO_V_CALOR m/s respecto al aire) y, en el
// vacio, se sublima despacio. El servidor calcula frio y humedad (vuelo.js,
// frioEn) y se los manda al cliente: las dos copias integran lo mismo.
const HIELO_ACUMULA = 0.011;
const HIELO_DERRITE = 0.02;
const HIELO_FRIO_FUNDE = 0.25;
const HIELO_SUBLIMA = 0.002;
const HIELO_REENTRADA = 0.5;
const HIELO_V_CALOR = 200.0;
const HIELO_PESO = 0.25;
const HIELO_SUST = 0.30;
const HIELO_PERDIDA = 6.0;
const HIELO_CD = 0.0004;

// EFECTO SUELO: a menos de media envergadura del suelo o del agua (env.alt),
// el aire que empuja el casco hacia abajo rebota: hasta SUELO_SUST mas de
// sustentacion, SUELO_CDI menos de resistencia inducida, y los propulsores de
// sustentacion rinden SUELO_COLCHON mas (el colchon de una nave parada).
// Crece con el cuadrado de lo que falta para la media envergadura.
const SUELO_SUST = 0.35;
const SUELO_CDI = 0.6;
const SUELO_COLCHON = 0.12;

const MODOS = ['precision', 'scm', 'nav'];

// ASISTENCIA DE PROXIMIDAD AL SUELO (solo acoplado): la velocidad de bajada
// que se pide nunca pasa de la que los propulsores de sustentacion pueden
// frenar antes de tocar el suelo. Con el mando abajo a fondo la nave llega
// al suelo despacio en vez de estrellarse. Fraccion de la frenada disponible
// que se usa, y la bajada minima que siempre se permite (m/s).
const PROX_FRENADA = 0.6;
const PROX_MINIMA = 1.5;
const PROX_MARGEN = 2.0;
// Y los ULTIMOS METROS: la bajada nunca pasa de PROX_ULTIMOS m/s por metro de
// altura (sobre el margen). El servidor da la nave por posada a 14 m
// (posado_altura) y con solo la frenada llegaba ahi a 8-9 m/s: el tren sonaba
// a toma dura en cada aterrizaje. Con 0,2 llega a unos 2,4 m/s.
const PROX_ULTIMOS = 0.2;

// NIVELAR (orden de cabina, apagada por defecto): en los ejes que el piloto
// NO esta tocando, el IFCS lleva la nave a la actitud nivelada con el MISMO
// rumbo: alas a nivel y morro en el horizonte. Ganancia (1/s): a que ritmo
// corrige.
const NIVELA_K = 2.5;
// Cuanto gira la nave en cada modo, respecto a sus tasas de giro.
const GIRO_MODO = { precision: 0.45, scm: 1.0, nav: 0.6 };
// Modo combate (torretas.js): giro maximo, aceleracion de giro y blandura
// del control de giro, como factores.
const COMBATE_GIRO = 1.15;
const COMBATE_ACEL = 1.6;
const COMBATE_RIGIDEZ = 0.4;

// Tolerancia del piloto (G sostenidas) y lo rapido que se estresa y se
// recupera. Positivas: aceleracion hacia arriba de la nave (el piloto se
// hunde en el asiento, la sangre baja: vision en gris). Negativas: al reves
// (la sangre sube a la cabeza: vision en rojo), se aguantan mucho menos.
const TOL_POSITIVA = 5.0;
const TOL_NEGATIVA = 2.5;
// Unos 3,5 s a 9 g y unos 5 s a -4 g hasta perder el conocimiento.
const ESTRES_POR_G_POS = 0.07;
const ESTRES_POR_G_NEG = 0.12;
const RECUPERA = 0.20;
const INCONSCIENTE_S = 3.5;

// Perfil por defecto: la Cendal Laborer, una carguera de 38 m. Hasta el
// 20/10/2026 era el de un caza ligero (6 g hacia delante, 4 g de
// sustentacion: flotaba como un dron). Las clases de naves.js lo pisan campo
// a campo (ver perfilDe).
const PERFIL_BASE = {
    // Aceleracion maxima de los propulsores, m/s², nave vacia. Arriba da
    // ~1,8 g: flotar parada gasta mas de la mitad, y con la bodega llena (y
    // hasta con sobrecarga) todavia despega.
    acel: { adelante: 18, atras: 10, lateral: 8, arriba: 18, abajo: 9 },
    // Velocidad de giro maxima (grados/s) y su aceleracion (grados/s²).
    giro: { cabeceo: 32, guinada: 20, alabeo: 60 },
    acelGiro: { cabeceo: 55, guinada: 35, alabeo: 110 },
    // Topes de velocidad de cada modo, m/s.
    vmax: { precision: 25, scm: 150, nav: 330 },
    // Postcombustion: cuanto multiplica, y cuanto dura y tarda en recargarse
    // la reserva entera (s).
    boost: 1.5,
    boostDuracion: 8,
    boostRecarga: 14,
    // G-safe: aceleracion maxima que deja sentir al piloto en cada eje (g).
    // En vertical, justo su tolerancia (TOL_POSITIVA / TOL_NEGATIVA): con el
    // G-safe puesto no se acumula estres.
    gsafe: { adelante: 7, atras: 5, lateral: 4.5, arriba: 5, abajo: 2.5 },
    // Cuanto pesa la bodega llena: la aceleracion se divide por
    // (1 + carga * pesoCarga), con carga de 0 a 1 (hasta 1,5 con sobrecarga).
    pesoCarga: 0.4,
    // El casco en el aire (densidad 1 = nivel del mar):
    aero: {
        // Velocidad (m/s) a la que el casco, con `alfaRef` grados de angulo de
        // ataque y vacia, sostiene justo su peso (1 g).
        vSust: 75,
        alfaRef: 8,
        // Angulo de PERDIDA (°) y lo que tarda en caer la sustentacion despues.
        alfaPerdida: 15,
        anchoPerdida: 6,
        // Pasada la perdida el casco es una placa: sustentacion = plana *
        // (alfaPerdida/alfaRef) * sin(2 alfa).
        plana: 0.6,
        // Resistencia: parasita, inducida (por la sustentacion al cuadrado) y
        // de canto (volar de lado, de panza o hacia atras). a = rho * cd * V².
        cd0: 0.0003,
        cdi: 0.00008,
        cdCanto: 0.006,
        // Fuerza lateral del casco al derrapar (a = rho * kLado * V * v_lateral).
        kLado: 0.0008,
        // Momentos del aire (°/s² por grado, a presion dinamica 1): veleta en
        // cabeceo y en guiñada, y el diedro: derrapar levanta el ala que va
        // delante (a estribor, alabea a babor), y por eso, con un alabeo
        // puesto y los mandos sueltos, la nave se nivela sola.
        kCabeceo: 2.0,
        kGuinada: 1.5,
        kDiedro: 0.6,
        // Amortiguamiento del aire (1/s a presion 1) en cabeceo, guiñada y alabeo.
        amortCabeceo: 1.5,
        amortGuinada: 1.2,
        amortAlabeo: 2.5,
        // En perdida, el ala cae a un lado (°/s² a presion 1).
        caidaAla: 30,
        // Punta a punta de las gondolas (m): el efecto suelo llega a la mitad.
        envergadura: 28,
    },
};


function perfilDe(parcial) {
    const p = JSON.parse(JSON.stringify(PERFIL_BASE));
    if (!parcial) return p;
    for (const k of Object.keys(parcial)) {
        if (p[k] && typeof p[k] === 'object' && typeof parcial[k] === 'object') Object.assign(p[k], parcial[k]);
        else p[k] = parcial[k];
    }
    return p;
}


/** Estado de vuelo nuevo, quieto, con la actitud dada. */
function estadoNuevo(px, py, pz, fx, fy, fz, ux, uy, uz) {
    return {
        px, py, pz, vx: 0, vy: 0, vz: 0,
        fx, fy, fz, ux, uy, uz,
        wp: 0, wy: 0, wr: 0,
        boost: 1, estres: 0, inconsciente: 0,
        cruceroVel: 0,
        // Hielo en el casco (0..1) y el empuje hacia delante del ultimo paso
        // (m/s²): con un motor roto, de el sale la guiñada.
        hielo: 0, empA: 0,
    };
}


/** Configuracion del IFCS: lo que cambian los botones de la cabina. */
function configNueva() {
    return {
        modo: 'scm',
        desacoplado: false,
        gsafe: true,
        crucero: false,
        nivelar: false,
        // Asistencia atmosferica: apagada es el vuelo realista.
        asistido: false,
        // Tope elegido por el piloto dentro del del modo (m/s). 0 = el del modo.
        limitador: 0,
    };
}


function _clamp(v, a, b) {
    return v < a ? a : (v > b ? b : v);
}


function _suave(a, b, x) {
    const t = _clamp((x - a) / (b - a), 0, 1);
    return t * t * (3 - 2 * t);
}


/** Tope de velocidad efectivo: el del modo, recortado por el limitador. */
function topeVelocidad(perfil, cfg) {
    const vm = perfil.vmax[cfg.modo] || perfil.vmax.scm;
    return cfg.limitador > 0 ? Math.min(vm, cfg.limitador) : vm;
}


// Gira el vector (x, y, z) alrededor del eje unitario (ax, ay, az) un angulo
// a (radianes), Rodrigues. Devuelve un array de tres.
function _gira(x, y, z, ax, ay, az, a) {
    const c = Math.cos(a);
    const s = Math.sin(a);
    const d = (ax * x + ay * y + az * z) * (1 - c);
    return [
        x * c + (ay * z - az * y) * s + ax * d,
        y * c + (az * x - ax * z) * s + ay * d,
        z * c + (ax * y - ay * x) * s + az * d,
    ];
}


// ------------------------------------------------------------ rafagas
//
// Turbulencia: seis canales (tres de viento, tres de golpe de giro), cada uno
// la suma de tres ondas planas de 260, 110 y 47 m con direcciones fijas, que
// avanzan a RAF_DERIVA m/s por su direccion. Volando, la nave las cruza (a
// 150 m/s, golpes de 0,6 a 3 Hz); parada, le pasan por encima. Es una funcion
// de la posicion (respecto al centro del planeta) y del reloj del servidor:
// la misma en las dos copias, sin un solo mensaje.
const RAF_ONDAS = [260, 110, 47];
const RAF_AMP = [1.0, 0.75, 0.55];
const RAF_DERIVA = 5.0;
// Direcciones sin normalizar: canal c, onda o en RAF_CRUDAS[c * 3 + o].
const RAF_CRUDAS = [
    [0.62, 0.31, -0.72], [-0.18, 0.93, 0.33], [0.77, -0.41, 0.49],
    [-0.55, 0.12, 0.83], [0.29, -0.86, -0.42], [0.91, 0.37, 0.18],
    [0.08, 0.68, -0.73], [-0.81, -0.27, 0.52], [0.44, 0.59, 0.67],
    [0.71, -0.66, 0.24], [-0.35, -0.38, -0.86], [0.13, 0.97, -0.21],
    [-0.93, 0.21, -0.30], [0.52, 0.81, -0.26], [-0.24, -0.53, 0.81],
    [0.36, -0.14, -0.92], [-0.67, 0.72, 0.17], [0.87, 0.06, 0.49],
];
const RAF_DIRS = RAF_CRUDAS.map((d) => {
    const l = Math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
    return [d[0] / l, d[1] / l, d[2] / l];
});
// Para que cada canal tenga desviacion tipica 1.
const RAF_NORMA = 1 / Math.sqrt((RAF_AMP[0] * RAF_AMP[0] + RAF_AMP[1] * RAF_AMP[1] + RAF_AMP[2] * RAF_AMP[2]) / 2);

/** Los seis canales de turbulencia (desviacion tipica 1) en (x, y, z) y el instante t (s). */
function rafaga(x, y, z, t) {
    const out = [0, 0, 0, 0, 0, 0];
    for (let c = 0; c < 6; c++) {
        let s = 0;
        for (let o = 0; o < 3; o++) {
            const d = RAF_DIRS[c * 3 + o];
            const k = 2 * Math.PI / RAF_ONDAS[o];
            s += RAF_AMP[o] * Math.sin(k * (d[0] * x + d[1] * y + d[2] * z - RAF_DERIVA * t) + (c * 3 + o) * 2.4);
        }
        out[c] = s * RAF_NORMA;
    }
    return out;
}


/**
 * Un paso de integracion de `h` segundos.
 *
 *   e   estado (se modifica)
 *   m   mandos: { cabeceo, guinada, alabeo, adelante, lateral, vertical }
 *       de -1 a 1, y { boost, freno } booleanos
 *   cfg configuracion (se modifica solo cruceroVel, en `e`)
 *   p   perfil
 *   env { gx, gy, gz: gravedad (m/s²); densidad: 0 fuera del aire; carga: 0..1;
 *         alt: metros sobre el suelo, o negativo si no hay suelo debajo;
 *         vientoX/Y/Z: viento medio (m/s, mundo); rafaga: desviacion tipica
 *         de las rafagas (m/s); cx/cy/cz: centro del planeta; t: reloj del
 *         servidor (s) en este paso }
 *   t   telemetria (se rellena): lo que enseña la avionica
 */
function paso(e, m, cfg, p, env, h, t) {
    const consciente = e.inconsciente <= 0;
    const k = (v) => (consciente ? v : 0);
    const inCab = k(m.cabeceo);
    const inGui = k(m.guinada);
    const inAla = k(m.alabeo);
    const inAde = k(m.adelante);
    const inLat = k(m.lateral);
    const inVer = k(m.vertical);
    // El boton, y si ademas queda reserva: vacia, pulsarlo ya no empuja
    // mas, pero tampoco la deja recargarse hasta soltarlo.
    const boostBoton = consciente && !!m.boost;
    const boostPide = boostBoton && e.boost > 0;
    const freno = consciente && !!m.freno;
    const asistido = !!cfg.asistido;
    // El hielo del casco pesa como carga.
    const hielo = _clamp(e.hielo || 0, 0, 1);
    const masa = 1 + _clamp(env.carga, 0, 1.5) * p.pesoCarga + hielo * Ajustes.valor('hielo_peso');
    // Las averias de los sistemas que tuercen la nave (conDanos): sin ellas, nada.
    const av = p.averia || null;

    // --- El aire: viento, rafagas y la velocidad respecto a el ---
    // Todo con la actitud del principio del paso.
    const ae = p.aero;
    const rho = env.densidad > 0 ? env.densidad : 0;
    // Con hielo el ala entra antes en perdida.
    const alfaPerd = ae.alfaPerdida - hielo * Ajustes.valor('hielo_perdida');
    // Efecto suelo (0..1): a menos de media envergadura del suelo o del agua.
    let ge = 0;
    if (rho > 0 && env.alt >= 0) {
        const xs = 1 - _clamp(env.alt / ((ae.envergadura || 28) * 0.5), 0, 1);
        ge = xs * xs;
    }
    let wvx = 0, wvy = 0, wvz = 0;
    let raf = null;
    const sgRaf = rho > 0 ? (env.rafaga || 0) : 0;
    if (rho > 0) {
        wvx = env.vientoX || 0; wvy = env.vientoY || 0; wvz = env.vientoZ || 0;
        if (sgRaf > 0) {
            raf = rafaga(e.px - (env.cx || 0), e.py - (env.cy || 0), e.pz - (env.cz || 0), env.t || 0);
            wvx += sgRaf * raf[0]; wvy += sgRaf * raf[1]; wvz += sgRaf * raf[2];
        }
    }
    const vax = e.vx - wvx, vay = e.vy - wvy, vaz = e.vz - wvz;
    const va = Math.sqrt(vax * vax + vay * vay + vaz * vaz);
    // Derecha = morro x arriba.
    const r0x = e.fy * e.uz - e.fz * e.uy;
    const r0y = e.fz * e.ux - e.fx * e.uz;
    const r0z = e.fx * e.uy - e.fy * e.ux;
    let aerX = 0, aerY = 0, aerZ = 0;
    let mP = 0, mY = 0, mR = 0;
    let alfa = 0, beta = 0, perdida = 0, sust = 0, qn = 0, aLift = 0;
    if (rho > 0 && va > 0.5) {
        const vf = vax * e.fx + vay * e.fy + vaz * e.fz;
        const vr = vax * r0x + vay * r0y + vaz * r0z;
        const vu = vax * e.ux + vay * e.uy + vaz * e.uz;
        const pl = Math.sqrt(vf * vf + vu * vu);
        qn = rho * va * va / (ae.vSust * ae.vSust);
        const sinB = vr / va;
        beta = Math.asin(_clamp(sinB, -1, 1)) * GRAD;
        // Sustentacion: en el plano de simetria, perpendicular al aire.
        let sinA = 0, cosA = 1;
        if (pl > 1e-6) {
            sinA = -vu / pl; cosA = vf / pl;
            const aRad = Math.atan2(-vu, vf);
            alfa = aRad * GRAD;
            const absA = Math.abs(alfa);
            const lin = alfa / ae.alfaRef;
            const plana = ae.plana * (ae.alfaPerdida / ae.alfaRef) * Math.sin(2 * aRad);
            perdida = _suave(alfaPerd, alfaPerd + ae.anchoPerdida, absA);
            // El hielo y un lado tocado sustentan menos; el suelo, mas.
            let L = lin * (1 - perdida) + plana * perdida;
            L *= (1 - hielo * Ajustes.valor('hielo_sustentacion')) * (1 + ge * Ajustes.valor('suelo_sustentacion'));
            if (av) L *= ((av.alaB === undefined ? 1 : av.alaB) + (av.alaE === undefined ? 1 : av.alaE)) * 0.5;
            const aL = G0 * rho * pl * pl / (ae.vSust * ae.vSust) * L / masa;
            sust = aL / G0;
            aLift = aL;
            // Direccion: derecha x aire, entre su largo (pl).
            const lx = (r0y * vaz - r0z * vay) / pl;
            const ly = (r0z * vax - r0x * vaz) / pl;
            const lz = (r0x * vay - r0y * vax) / pl;
            aerX += lx * aL; aerY += ly * aL; aerZ += lz * aL;
            // Resistencia: parasita + inducida + de canto.
            const fr = vf > 0 ? vf / va : 0;
            const cdt = ae.cd0 + hielo * Ajustes.valor('hielo_resistencia')
                + ae.cdi * L * L * (1 - ge * Ajustes.valor('suelo_resistencia')) + ae.cdCanto * (1 - fr * fr);
            const kd = rho * cdt * va / masa;
            aerX -= kd * vax; aerY -= kd * vay; aerZ -= kd * vaz;
        }
        // Fuerza lateral del casco al derrapar.
        const kl = rho * ae.kLado * va * vr / masa;
        aerX -= kl * r0x; aerY -= kl * r0y; aerZ -= kl * r0z;
        // Momentos (°/s²). Veleta en cabeceo hacia el angulo de ataque que
        // sostiene la nave (autocompensado, como un avion con el trim puesto).
        const qa = Math.min(qn, 6);
        const aTrim = _clamp(ae.alfaRef * masa / Math.max(qn, 0.05), 0, alfaPerd * 0.7) / GRAD;
        mP = -ae.kCabeceo * qa * GRAD * (sinA * Math.cos(aTrim) - cosA * Math.sin(aTrim));
        mY = ae.kGuinada * qa * GRAD * sinB;
        // Diedro: `wr` positivo es ala de BABOR abajo y `sinB` positivo es
        // derrapar a estribor (20/10/2026: tenia el signo cambiado y hacia
        // espiral).
        mR = ae.kDiedro * qa * GRAD * sinB;
        const dq = Math.min(rho * va / ae.vSust, 3);
        mP -= ae.amortCabeceo * dq * e.wp;
        mY -= ae.amortGuinada * dq * e.wy;
        mR -= ae.amortAlabeo * dq * e.wr;
        if (raf) {
            // Parada (solo el viento le da) golpean poco; volando, mucho.
            const tg = sgRaf * Ajustes.valor('aero_turb_giro') * (0.15 + Math.sqrt(qa));
            mP += tg * raf[3];
            mY += tg * raf[4] * 0.6;
            mR += tg * raf[5] + perdida * ae.caidaAla * Math.sqrt(qa) * raf[5];
        }
    }
    // --- Averias: empuje torcido (guiña hacia el motor muerto) y un lado que
    // sustenta menos (alabea hacia el). Positivo en guiñada = morro a
    // estribor; en alabeo (como `wr`) = ala de BABOR abajo: el ala de estribor
    // tocada da negativo.
    let mAvY = 0, mAvR = 0;
    if (av) {
        mAvY = -Ajustes.valor('averia_motor_guinada') * (e.empA || 0) * (av.mx || 0);
        const lB = av.alaB === undefined ? 1 : av.alaB;
        const lE = av.alaE === undefined ? 1 : av.alaE;
        mAvR = Ajustes.valor('averia_ala_alabeo') * aLift * (lE - lB);
        if (av.cm) mAvR += Ajustes.valor('averia_cm_alabeo') * Math.sqrt(env.gx * env.gx + env.gy * env.gy + env.gz * env.gz) * av.cm;
        mY += mAvY;
        mR += mAvR;
    }
    // Cuanto vuela como un avion (0 = con los propulsores, 1 = con el casco).
    const aeroB = rho > 0 ? _suave(Ajustes.valor('aero_q_desde'), Ajustes.valor('aero_q_hasta'), qn) : 0;
    const bReal = asistido ? 0 : aeroB;

    // --- Giro: la tasa sigue a la pedida con aceleracion limitada ---
    // MODO COMBATE (env.combate, lo decide torretas.js): los propulsores de
    // maniobra a plena potencia. El giro arranca y frena antes y aguanta
    // mejor el empuje del aire; la tasa maxima sube poco: sigue siendo una
    // carguera.
    const cb = env.combate ? 1 : 0;
    const gm = (GIRO_MODO[cfg.modo] || 1) * (1 + cb * (Ajustes.valor('ifcs_combate_giro') - 1));
    const ac = 1 + cb * (Ajustes.valor('ifcs_combate_acel') - 1);
    const D = Math.PI / 180;
    let objP = inCab * p.giro.cabeceo * gm;
    let objY = inGui * p.giro.guinada * gm;
    let objR = inAla * p.giro.alabeo * gm;
    const gn = Math.sqrt(env.gx * env.gx + env.gy * env.gy + env.gz * env.gz);
    if (cfg.nivelar && gn > 0.01) {
        // Actitud objetivo: arriba = vertical del sitio, morro = el de ahora
        // proyectado al horizonte (si mira casi en vertical, el arriba de
        // ahora proyectado hace de morro).
        const tx = -env.gx / gn, ty = -env.gy / gn, tz = -env.gz / gn;
        let hx = e.fx - tx * (e.fx * tx + e.fy * ty + e.fz * tz);
        let hy = e.fy - ty * (e.fx * tx + e.fy * ty + e.fz * tz);
        let hz = e.fz - tz * (e.fx * tx + e.fy * ty + e.fz * tz);
        let hl = Math.sqrt(hx * hx + hy * hy + hz * hz);
        if (hl < 0.05) {
            const su = e.ux * tx + e.uy * ty + e.uz * tz;
            hx = -(e.ux - tx * su); hy = -(e.uy - ty * su); hz = -(e.uz - tz * su);
            hl = Math.sqrt(hx * hx + hy * hy + hz * hz) || 1;
        }
        hx /= hl; hy /= hl; hz /= hl;
        // Vector de giro (aprox.) que lleva la base de ahora a la objetivo:
        // la mitad de (morro x morro objetivo + arriba x arriba objetivo).
        const wx = 0.5 * ((e.fy * hz - e.fz * hy) + (e.uy * tz - e.uz * ty));
        const wy = 0.5 * ((e.fz * hx - e.fx * hz) + (e.uz * tx - e.ux * tz));
        const wz = 0.5 * ((e.fx * hy - e.fy * hx) + (e.ux * ty - e.uy * tx));
        const K = Ajustes.valor('ifcs_nivelar') * 180 / Math.PI;
        // A tasas de la nave, con los convenios de mas abajo: cabeceo sobre
        // la derecha, alabeo y guiñada con el signo cambiado.
        if (inCab === 0) {
            objP = _clamp(K * (wx * r0x + wy * r0y + wz * r0z), -p.giro.cabeceo * gm, p.giro.cabeceo * gm);
            if (bReal > 0) {
                // Volando como un avion, lo que se nivela es la SENDA: el
                // angulo de ataque que la lleva al horizonte.
                const vv0 = Math.sqrt(e.vx * e.vx + e.vy * e.vy + e.vz * e.vz);
                const senda = vv0 > 0.5 ? Math.asin(_clamp((e.vx * tx + e.vy * ty + e.vz * tz) / vv0, -1, 1)) * GRAD : 0;
                const aTrimN = _clamp(ae.alfaRef * masa / Math.max(qn, 0.05), 0, alfaPerd * 0.7);
                const aPide = aTrimN + _clamp(-Ajustes.valor('ifcs_nivelar_senda') * senda, -6, 6);
                const objS = _clamp(Ajustes.valor('ifcs_nivelar_alfa') * (aPide - alfa), -p.giro.cabeceo * gm, p.giro.cabeceo * gm);
                objP = objP * (1 - bReal) + objS * bReal;
            }
        }
        if (inAla === 0) objR = _clamp(-K * (wx * e.fx + wy * e.fy + wz * e.fz), -p.giro.alabeo * gm, p.giro.alabeo * gm);
        if (inGui === 0) objY = _clamp(-K * (wx * e.ux + wy * e.uy + wz * e.uz), -p.giro.guinada * gm, p.giro.guinada * gm);
    }
    // ASISTIDO: llega a la tasa pedida en un paso si cabe, anulando lo que
    // empuje el aire. REALISTA: la persigue con RIGIDEZ_GIRO y el aire suma.
    const rig = asistido ? 0 : Ajustes.valor('ifcs_rigidez_giro') * (cb ? Ajustes.valor('ifcs_combate_rigidez') : 1);
    // ASISTIDO anula el empuje torcido y el ala tocada como cualquier otro
    // empuje del aire, pero no del todo: deja pasar la deriva que tendria el
    // control blando por la parte que no compensa.
    if (asistido && av) {
        const fuga = (1 - Ajustes.valor('averia_asistido_compensa')) * Ajustes.valor('ifcs_rigidez_giro');
        objY += mAvY * fuga;
        objR += mAvR * fuga;
    }
    e.wp = _ejeGiro(e.wp, objP, mP, p.acelGiro.cabeceo * ac, h, rig);
    e.wy = _ejeGiro(e.wy, objY, mY, p.acelGiro.guinada * ac, h, rig);
    e.wr = _ejeGiro(e.wr, objR, mR, p.acelGiro.alabeo * ac, h, rig);

    let fx = e.fx, fy = e.fy, fz = e.fz;
    let ux = e.ux, uy = e.uy, uz = e.uz;
    // Alabeo: la vertical gira sobre el morro.
    if (e.wr !== 0) {
        const r = _gira(ux, uy, uz, fx, fy, fz, -e.wr * D * h);
        ux = r[0]; uy = r[1]; uz = r[2];
    }
    // Derecha = morro x arriba.
    let rx = fy * uz - fz * uy;
    let ry = fz * ux - fx * uz;
    let rz = fx * uy - fy * ux;
    // Cabeceo: morro y vertical giran sobre la derecha (positivo = morro arriba).
    if (e.wp !== 0) {
        const a = e.wp * D * h;
        const f2 = _gira(fx, fy, fz, rx, ry, rz, a);
        const u2 = _gira(ux, uy, uz, rx, ry, rz, a);
        fx = f2[0]; fy = f2[1]; fz = f2[2];
        ux = u2[0]; uy = u2[1]; uz = u2[2];
    }
    // Guiñada: el morro gira sobre la vertical (positivo = a la derecha).
    if (e.wy !== 0) {
        const f2 = _gira(fx, fy, fz, ux, uy, uz, -e.wy * D * h);
        fx = f2[0]; fy = f2[1]; fz = f2[2];
    }
    // Reortonormalizar.
    let lf = Math.sqrt(fx * fx + fy * fy + fz * fz);
    fx /= lf; fy /= lf; fz /= lf;
    rx = fy * uz - fz * uy;
    ry = fz * ux - fx * uz;
    rz = fx * uy - fy * ux;
    let lr = Math.sqrt(rx * rx + ry * ry + rz * rz);
    rx /= lr; ry /= lr; rz /= lr;
    ux = ry * fz - rz * fy;
    uy = rz * fx - rx * fz;
    uz = rx * fy - ry * fx;
    e.fx = fx; e.fy = fy; e.fz = fz;
    e.ux = ux; e.uy = uy; e.uz = uz;

    // --- Fuerzas que no son de la nave: gravedad y aire ---
    const exx = env.gx + aerX;
    const exy = env.gy + aerY;
    const exz = env.gz + aerZ;

    // --- Limites de los propulsores ---
    const mb = (boostPide ? p.boost : 1) / masa;
    let limAde = p.acel.adelante * mb;
    let limAtr = p.acel.atras * mb;
    let limLat = p.acel.lateral * mb;
    let limArr = p.acel.arriba * mb;
    let limAba = p.acel.abajo * mb;
    if (cfg.gsafe) {
        limAde = Math.min(limAde, p.gsafe.adelante * G0);
        limAtr = Math.min(limAtr, p.gsafe.atras * G0);
        limLat = Math.min(limLat, p.gsafe.lateral * G0);
        limArr = Math.min(limArr, p.gsafe.arriba * G0);
        limAba = Math.min(limAba, p.gsafe.abajo * G0);
    }

    // --- Lo que se le pide a los propulsores (en ejes del mundo) ---
    let tope = topeVelocidad(p, cfg);
    if (asistido && rho > 0) tope *= Ajustes.valor('ifcs_asistido_tope');
    const tau = asistido ? Ajustes.valor('ifcs_respuesta') : Ajustes.valor('ifcs_respuesta_real');
    let qx, qy, qz;
    if (freno) {
        qx = -e.vx / Ajustes.valor('ifcs_respuesta_freno') - exx;
        qy = -e.vy / Ajustes.valor('ifcs_respuesta_freno') - exy;
        qz = -e.vz / Ajustes.valor('ifcs_respuesta_freno') - exz;
        e.cruceroVel = 0;
    } else if (!cfg.desacoplado) {
        let dAde;
        if (cfg.crucero) {
            // El gas mueve la velocidad de crucero, no la velocidad.
            e.cruceroVel = _clamp(e.cruceroVel + inAde * limAde * h, -tope * 0.5, tope);
            dAde = e.cruceroVel;
        } else {
            dAde = inAde * tope;
        }
        // VERTICAL: con gravedad debajo, subir y bajar van por la vertical del
        // sitio, como un VTOL, y no por el "arriba" de la nave: con el morro
        // cabeceado, bajar por el eje de la nave tambien la llevaba hacia
        // atras (o hacia delante). En el espacio, el eje de la nave.
        const gv = Math.sqrt(env.gx * env.gx + env.gy * env.gy + env.gz * env.gz);
        let vux = ux, vuy = uy, vuz = uz;
        if (gv > 0.01) { vux = -env.gx / gv; vuy = -env.gy / gv; vuz = -env.gz / gv; }
        let dx = fx * dAde + rx * inLat * tope + vux * inVer * tope;
        let dy = fy * dAde + ry * inLat * tope + vuy * inVer * tope;
        let dz = fz * dAde + rz * inLat * tope + vuz * inVer * tope;
        const ld = Math.sqrt(dx * dx + dy * dy + dz * dz);
        if (ld > tope) {
            dx *= tope / ld; dy *= tope / ld; dz *= tope / ld;
        }
        const gg = Math.sqrt(env.gx * env.gx + env.gy * env.gy + env.gz * env.gz);
        if (env.alt >= 0 && gg > 0.01) {
            const bx = env.gx / gg, by = env.gy / gg, bz = env.gz / gg;
            const baja = dx * bx + dy * by + dz * bz;
            const frenada = Math.max(2, limArr - gg) * Ajustes.valor('ifcs_prox_frenada');
            // Mirando por delante lo que tarda el IFCS en seguir la orden
            // (TAU): sin eso llega tarde al limite, que cerca del suelo baja
            // muy deprisa.
            const vBaja = Math.max(0, e.vx * bx + e.vy * by + e.vz * bz);
            const hueco = env.alt - Ajustes.valor('ifcs_prox_margen') - vBaja * tau;
            let maxBaja = Math.max(Ajustes.valor('ifcs_prox_minima'), Math.sqrt(2 * frenada * Math.max(0, hueco)));
            // Los ultimos metros, despacio (PROX_ULTIMOS).
            maxBaja = Math.min(maxBaja, Math.max(Ajustes.valor('ifcs_prox_minima'),
                Ajustes.valor('ifcs_prox_ultimos') * (env.alt - Ajustes.valor('ifcs_prox_margen'))));
            if (baja > maxBaja) {
                dx -= bx * (baja - maxBaja); dy -= by * (baja - maxBaja); dz -= bz * (baja - maxBaja);
            }
        }
        // La correccion de velocidad se recorta ENTERA si algun propulsor no
        // da para ella, conservando su direccion; la compensacion de la
        // gravedad no se toca. Recortada eje a eje, con topes distintos en
        // cada eje, se torcia: bajar a fondo con el morro cabeceado llevaba
        // la nave hacia atras mientras aceleraba.
        //
        // REALISTA volando como un avion (bReal): lo lateral y lo vertical ya
        // no lo corrige ni lo compensa el IFCS -lo hace el casco-; solo la
        // velocidad hacia delante (un autogases).
        //
        // Y REALISTA no adivina el aire de lado ni de arriba: compensa la
        // gravedad (la conoce) y la resistencia hacia delante (el autogases),
        // y lo demas -viento, rafagas, sustentacion- lo corrige cuando ya ha
        // movido la nave. ASISTIDO lo compensa todo.
        const cx0 = (dx - e.vx) / tau, cy0 = (dy - e.vy) / tau, cz0 = (dz - e.vz) / tau;
        const cA = cx0 * fx + cy0 * fy + cz0 * fz;
        const cL = (cx0 * rx + cy0 * ry + cz0 * rz) * (1 - bReal);
        const cV = (cx0 * ux + cy0 * uy + cz0 * uz) * (1 - bReal);
        const kx = asistido ? exx : env.gx, ky = asistido ? exy : env.gy, kz = asistido ? exz : env.gz;
        const gA = -(exx * fx + exy * fy + exz * fz);
        const gL = -(kx * rx + ky * ry + kz * rz) * (1 - bReal);
        const gV = -(kx * ux + ky * uy + kz * uz) * (1 - bReal);
        let s = 1;
        s = _cabe(s, cA, gA, limAde, limAtr);
        s = _cabe(s, cL, gL, limLat, limLat);
        s = _cabe(s, cV, gV, limArr, limAba);
        // Y volando como un avion, los mandos lateral y vertical son empuje.
        const pL = inLat * limLat * bReal;
        const pV = (inVer >= 0 ? inVer * limArr : inVer * limAba) * bReal;
        const qA = cA * s + gA;
        const qL = cL * s + gL + pL;
        const qV = cV * s + gV + pV;
        qx = fx * qA + rx * qL + ux * qV;
        qy = fy * qA + ry * qL + uy * qV;
        qz = fz * qA + rz * qL + uz * qV;
    } else {
        // Empuje directo, y lo justo para no caer (volando como un avion, ni eso).
        const bAde = inAde >= 0 ? inAde * limAde : inAde * limAtr;
        const bLat = inLat * limLat;
        const bVer = inVer >= 0 ? inVer * limArr : inVer * limAba;
        qx = fx * bAde + rx * bLat + ux * bVer - env.gx * (1 - bReal);
        qy = fy * bAde + ry * bLat + uy * bVer - env.gy * (1 - bReal);
        qz = fz * bAde + rz * bLat + uz * bVer - env.gz * (1 - bReal);
    }

    // A ejes de la nave, recortado eje por eje.
    let aAde = qx * fx + qy * fy + qz * fz;
    let aLat = qx * rx + qy * ry + qz * rz;
    let aVer = qx * ux + qy * uy + qz * uz;
    aAde = _clamp(aAde, -limAtr, limAde);
    aLat = _clamp(aLat, -limLat, limLat);
    aVer = _clamp(aVer, -limAba, limArr);
    // El colchon de aire: cerca del suelo los propulsores de sustentacion
    // rinden mas de lo que el IFCS les pide (la nave flota un poco al posarse).
    const colchon = ge * Ajustes.valor('suelo_colchon') * Math.max(0, aVer);

    // --- Integrar ---
    const ax = fx * aAde + rx * aLat + ux * (aVer + colchon) + exx;
    const ay = fy * aAde + ry * aLat + uy * (aVer + colchon) + exy;
    const az = fz * aAde + rz * aLat + uz * (aVer + colchon) + exz;
    e.vx += ax * h;
    e.vy += ay * h;
    e.vz += az * h;
    e.px += e.vx * h;
    e.py += e.vy * h;
    e.pz += e.vz * h;
    // El empuje hacia delante de este paso: la guiñada de un motor roto en el siguiente.
    e.empA = Math.max(0, aAde);

    // --- Hielo en el casco ---
    let dH;
    if (rho > 0) {
        const frio = _clamp(env.frio || 0, 0, 1);
        const hum = _clamp(env.humedad || 0, 0, 1);
        dH = Ajustes.valor('hielo_acumula') * frio * (0.3 + 0.7 * hum) * (0.4 + 0.6 * Math.min(1, va / 120)) * (1 - 0.5 * hielo)
            - Ajustes.valor('hielo_derrite') * Math.max(0, 1 - frio / HIELO_FRIO_FUNDE);
        const calor = (va - Ajustes.valor('hielo_v_calor')) / 100;
        if (calor > 0) dH -= Ajustes.valor('hielo_reentrada') * Math.sqrt(rho) * calor * calor;
    } else {
        dH = -Ajustes.valor('hielo_sublima');
    }
    e.hielo = _clamp(hielo + dH * h, 0, 1);

    // --- Postcombustion: la reserva se gasta solo si empuja de verdad ---
    const empujando = Math.abs(aAde) + Math.abs(aLat) + Math.abs(aVer) > 1.0;
    if (boostPide && empujando) e.boost = Math.max(0, e.boost - h / p.boostDuracion);
    else if (!boostBoton) e.boost = Math.min(1, e.boost + h / p.boostRecarga);

    // --- Lo que siente el piloto: todo menos la gravedad ---
    const pAde = (aAde + aerX * fx + aerY * fy + aerZ * fz) / G0;
    const pLat = (aLat + aerX * rx + aerY * ry + aerZ * rz) / G0;
    const pVer = (aVer + colchon + aerX * ux + aerY * uy + aerZ * uz) / G0;
    if (pVer > Ajustes.valor('g_tolerancia_pos')) e.estres += (pVer - Ajustes.valor('g_tolerancia_pos')) * Ajustes.valor('g_estres_pos') * h;
    else if (pVer < -Ajustes.valor('g_tolerancia_neg')) e.estres += (-Ajustes.valor('g_tolerancia_neg') - pVer) * Ajustes.valor('g_estres_neg') * h;
    else e.estres = Math.max(0, e.estres - Ajustes.valor('g_recuperacion') * h);
    if (e.inconsciente > 0) {
        e.inconsciente = Math.max(0, e.inconsciente - h);
        if (e.inconsciente <= 0) e.estres = 0.6;
    } else if (e.estres >= 1) {
        e.estres = 1;
        e.inconsciente = Ajustes.valor('g_inconsciente_s');
    }

    if (t) {
        t.gAde = pAde; t.gLat = pLat; t.gVer = pVer;
        // Uso de cada propulsor, de -1 a 1 (respecto a su tope sin postcombustion).
        t.empAde = aAde >= 0 ? aAde / (p.acel.adelante / masa) : aAde / (p.acel.atras / masa);
        t.empLat = aLat / (p.acel.lateral / masa);
        t.empVer = aVer >= 0 ? aVer / (p.acel.arriba / masa) : aVer / (p.acel.abajo / masa);
        t.boosting = boostPide && empujando;
        t.tope = tope;
        // Velocidad en ejes de la nave (para el vector de velocidad del HUD).
        t.vAde = e.vx * fx + e.vy * fy + e.vz * fz;
        t.vLat = e.vx * rx + e.vy * ry + e.vz * rz;
        t.vVer = e.vx * ux + e.vy * uy + e.vz * uz;
        // El aire: angulo de ataque y derrape (°), perdida (0..1),
        // sustentacion (g), cuanto vuela como avion (0..1), velocidad
        // respecto al aire, rafagas (m/s) y el viento en ejes de la nave.
        t.alfa = alfa; t.beta = beta; t.perdida = perdida; t.sust = sust;
        t.aero = aeroB; t.vAire = va; t.rafaga = sgRaf;
        t.vientoAde = wvx * fx + wvy * fy + wvz * fz;
        t.vientoLat = wvx * rx + wvy * ry + wvz * rz;
        t.vientoVer = wvx * ux + wvy * uy + wvz * uz;
        // Hielo (0..1), efecto suelo (0..1) y lo que tuercen las averias (°/s²).
        t.hielo = e.hielo; t.suelo = ge; t.avGui = mAvY; t.avAla = mAvR;
    }
}


/**
 * Un eje de giro: la tasa `w` (°/s) hacia `obj` con aceleracion de control
 * hasta `amax` (°/s²), y el aire empujando `aero` (°/s²). Con `rig` 0
 * (ASISTIDO) el control llega en un paso si cabe y anula el aire; con `rig`
 * (s, REALISTA) persigue la tasa con esa constante de tiempo y el aire suma.
 */
function _ejeGiro(w, obj, aero, amax, h, rig) {
    const c = rig > 0 ? (obj - w) / rig : (obj - w) / h - aero;
    return w + (_clamp(c, -amax, amax) + aero) * h;
}


/**
 * El perfil con los daños de los sistemas de a bordo (sistemas_nave/,
 * `fxIFCS`): cada factor multiplica el empuje o el giro de su eje, y `post`
 * lo que añade la postcombustion. Sin daños (`d` nulo) devuelve el mismo
 * perfil. Nunca baja de 0,01: un eje muerto no empuja, pero no divide por
 * cero en la telemetria. Y si los motores quedan descompensados (`mx`) o un
 * lado del casco tocado (`alaB`, `alaE`), el perfil lleva `averia`.
 * COPIA EXACTA en client/scripts/IFCS.gd (con_danos).
 */
function conDanos(p, d) {
    if (!d) return p;
    const f = (v) => Math.max(0.01, Math.min(1, Number(v)));
    const q = JSON.parse(JSON.stringify(p));
    q.acel.adelante *= f(d.ade);
    q.acel.atras *= f(d.atr);
    q.acel.lateral *= f(d.lat);
    q.acel.arriba *= f(d.arr);
    q.acel.abajo *= f(d.aba);
    q.giro.cabeceo *= f(d.cab);
    q.giro.guinada *= f(d.gui);
    q.giro.alabeo *= f(d.ala);
    q.acelGiro.cabeceo *= f(d.cab);
    q.acelGiro.guinada *= f(d.gui);
    q.acelGiro.alabeo *= f(d.ala);
    q.boost = 1 + (q.boost - 1) * (d.post <= 0 ? 0 : f(d.post));
    // Lo que tuerce la nave: centro de empuje de los motores (m a estribor)
    // y lo que sustenta cada lado (ver AVERIA_* arriba).
    const mx = Number(d.mx) || 0;
    const aB = d.alaB === undefined ? 1 : Math.max(0, Math.min(1, Number(d.alaB)));
    const aE = d.alaE === undefined ? 1 : Math.max(0, Math.min(1, Number(d.alaE)));
    const cm = Math.max(-2, Math.min(2, Number(d.cm) || 0));
    if (mx !== 0 || aB < 1 || aE < 1 || cm !== 0) q.averia = { mx, alaB: aB, alaE: aE, cm };
    return q;
}


/**
 * Cuanto de la correccion `c` (componente en un eje) cabe en ese eje con la
 * compensacion `g` ya puesta, sin pasar de `hi` ni de `-lo`. Devuelve el
 * menor entre `s` y esa fraccion, entre 0 y 1.
 */
function _cabe(s, c, g, hi, lo) {
    let f = 1;
    if (c > 1e-9) f = (hi - g) / c;
    else if (c < -1e-9) f = (-lo - g) / c;
    return Math.max(0, Math.min(s, f));
}

/** Avanza `dt` segundos en pasos fijos de PASO (el ultimo, lo que sobre). */
function avanza(e, m, cfg, p, env, dt, t) {
    let resto = dt;
    const t0 = env.t || 0;
    while (resto > 1e-9) {
        const h = Math.min(PASO, resto);
        paso(e, m, cfg, p, env, h, t);
        resto -= h;
        env.t = t0 + (dt - resto);
    }
    env.t = t0;
}


module.exports = {
    G0, PASO, TAU, TAU_REAL, TAU_FRENO, RIGIDEZ_GIRO, MODOS, GIRO_MODO, PERFIL_BASE,
    TOL_POSITIVA, TOL_NEGATIVA, INCONSCIENTE_S, RAF_DERIVA,
    HIELO_PESO, HIELO_PERDIDA, HIELO_SUST, SUELO_SUST,
    perfilDe, conDanos, estadoNuevo, configNueva, topeVelocidad, paso, avanza, rafaga,
};
