/**
 * ============================================================
 *  SISTEMAS DE LA NAVE (fase 1: el grafo)
 *
 *  La nave por dentro: piezas (catalogo.js) colocadas en un plano
 *  (plano_freelancer.js) y unidas por cinco redes fisicas -bus primario,
 *  servicio, datos, refrigeracion y combustible-. Esto RESUELVE el grafo:
 *  dice que pieza funciona, a que rinde, que le falta, y lo resume en
 *  FACTORES que el resto del juego puede leer (empuje por eje, escudo,
 *  armas, curvatura...).
 *
 *  FASE 1: con la nave sana todo sale a 1 y nadie lee los factores todavia.
 *  La fase 2 rompe piezas y lineas con los impactos y conecta los factores
 *  al IFCS, al escudo y a las armas.
 *
 *  COMO SE RESUELVE. Punto fijo desde "todo apagado": la bateria no
 *  necesita nada y arranca; su servicio llega por el cuadro al reactor, que
 *  arranca; su potencia llega al convertidor, que da mas servicio; los
 *  nodos reparten datos... y asi hasta que nada cambia. Es el arranque de
 *  la nave de verdad, y por eso los bucles (el reactor necesita las bombas,
 *  que necesitan el servicio, que sale del reactor) no son un problema: la
 *  bateria los ceba. Despues se hace el BALANCE: si en una isla de la red
 *  se pide mas potencia de la que hay, el cuadro corta por prioridad y se
 *  vuelve a resolver.
 *
 *  LA CORRIENTE Y LOS DATOS solo cruzan una pieza que FUNCIONA; EL LIQUIDO
 *  cruza cualquier pieza entera (salvo una bomba de combustible parada,
 *  que es una valvula cerrada). Un circuito de refrigeracion solo enfria si
 *  en su isla hay una bomba en marcha Y un radiador entero.
 *
 *  SE GUARDA LO ROTO, NO LO SANO. `ship.sistemas = {salud: {id: 0..1},
 *  lineas: {id: 'cortada'|'fuga'}}`, y una nave nueva lo tiene vacio. Todo
 *  lo demas se deriva, como los modulos.
 *
 *  Funciones puras sobre datos: tests/sistemas_nave.js.
 * ============================================================
 */

const { REDES, HERRAMIENTAS, FABRICANTES, CATALOGO } = require('./catalogo');
const Ajustes = require('../ajustes');
const PLANO = require('./plano_freelancer');

const ESTADOS_LINEA = ['cortada', 'fuga'];

// Ejes del control de vuelo, en coordenadas del generador (X estribor,
// Y proa, Z arriba). Traslacion: hacia donde empuja. Rotacion: el eje del
// par, con la regla de la mano derecha (par +X levanta el morro, +Z lo
// lleva a babor, +Y baja el ala de estribor).
const EJES_TRASLACION = {
    avance: [0, 1, 0], retro: [0, -1, 0], estribor: [1, 0, 0], babor: [-1, 0, 0], subir: [0, 0, 1], bajar: [0, 0, -1],
};
const EJES_ROTACION = {
    morro_arriba: [1, 0, 0], morro_abajo: [-1, 0, 0], guinada_babor: [0, 0, 1], guinada_estribor: [0, 0, -1],
    alabeo_estribor: [0, 1, 0], alabeo_babor: [0, -1, 0],
};

const resta = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const cruz = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const punto = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
const r3 = (x) => Math.round(x * 1000) / 1000;

/**
 * La caja que ocupa una pieza en la nave: sus medidas (ancho X, fondo Y, alto
 * Z, sin girar) giradas con su `giro` (grados sobre Z, de 90 en 90).
 */
function cajaDe(p) {
    const m = CATALOGO[p.tipo].medidas;
    const giro = (((p.giro || 0) % 180) + 180) % 180;
    const [w, l] = giro === 90 ? [m[1], m[0]] : [m[0], m[1]];
    return [[p.pos[0] - w / 2, p.pos[1] - l / 2, p.pos[2] - m[2] / 2], [p.pos[0] + w / 2, p.pos[1] + l / 2, p.pos[2] + m[2] / 2]];
}

/** Rendimiento de una pieza segun su salud: entera hasta el 60 %, luego cae. */
function rendimientoPorSalud(s) {
    if (!(s > 0)) return 0;
    if (s >= 0.6) return 1;
    return 0.35 + 0.65 * (s / 0.6);
}


// --- Compilar el plano: indices que no cambian ---

function separa(extremo) {
    const i = extremo.indexOf('.');
    return { pieza: extremo.slice(0, i), puerto: extremo.slice(i + 1) };
}

// --- Encauzar: los tramos van por los ejes y no cruzan el aire de las salas ---

function enAire(p, aire) {
    for (const a of aire) {
        const [mn, mx] = a.caja;
        if (p[0] > mn[0] && p[0] < mx[0] && p[1] > mn[1] && p[1] < mx[1] && p[2] > mn[2] && p[2] < mx[2]) return true;
    }
    return false;
}

/** Metros de un tramo recto que pasan por el aire (muestreo cada 5 cm). */
function aireDeTramo(a, b, aire) {
    const L = dist(a, b);
    const n = Math.max(1, Math.ceil(L / 0.05));
    let dentro = 0;
    for (let i = 0; i < n; i++) {
        const t = (i + 0.5) / n;
        if (enAire([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t], aire)) dentro++;
    }
    return (dentro / n) * L;
}

const ORDENES = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]];

/**
 * De a a b en tramos paralelos a los ejes, en el orden que menos aire cruza
 * (a igualdad, el que menos pisa las salas, aunque sea pegado a la pared;
 * y si aun empatan, el primero de la lista: primero en X). Asi va un cable de
 * verdad: por la canaleta del suelo hasta debajo de la pared, y luego por
 * dentro de la pared hacia arriba.
 */
function encauza(a, b, aire, salas = []) {
    let mejor = null;
    for (const orden of ORDENES) {
        const pts = [a.slice()];
        const p = a.slice();
        for (const eje of orden) {
            if (Math.abs(p[eje] - b[eje]) < 1e-6) continue;
            p[eje] = b[eje];
            pts.push(p.slice());
        }
        let aireM = 0, salaM = 0;
        for (let i = 1; i < pts.length; i++) {
            aireM += aireDeTramo(pts[i - 1], pts[i], aire);
            salaM += aireDeTramo(pts[i - 1], pts[i], salas);
        }
        const coste = aireM * 1000 + salaM;
        if (!mejor || coste < mejor.coste - 1e-9) mejor = { pts, coste };
    }
    return mejor.pts;
}

function compila(plano) {
    const piezas = new Map();
    for (const p of plano.PIEZAS) {
        const def = CATALOGO[p.tipo];
        if (!def) { console.warn(`[SISTEMAS] pieza ${p.id}: tipo desconocido ${p.tipo}`); continue; }
        piezas.set(p.id, Object.assign({}, p, { def }));
    }
    const lineas = [];
    for (const l of plano.LINEAS) {
        const a = separa(l.a), b = separa(l.b);
        const pa = piezas.get(a.pieza), pb = piezas.get(b.pieza);
        if (!pa || !pb || !pa.def.puertos[a.puerto] || !pb.def.puertos[b.puerto]) {
            console.warn(`[SISTEMAS] linea ${l.id}: extremo desconocido`);
            continue;
        }
        const pasos = [pa.pos, ...l.por.map((k) => plano.PASOS[k]).filter(Boolean), pb.pos];
        const recorrido = [pasos[0].slice()];
        for (let i = 1; i < pasos.length; i++) recorrido.push(...encauza(pasos[i - 1], pasos[i], plano.AIRE || [], plano.SALAS || []).slice(1));
        let longitud = 0;
        for (let i = 1; i < recorrido.length; i++) longitud += dist(recorrido[i - 1], recorrido[i]);
        lineas.push(Object.assign({}, l, { pa: a, pb: b, recorrido, longitud }));
    }
    return { plano, piezas, lineas };
}

const COMPILADO = compila(PLANO);


// --- Resolver ---

function nivelModulo(modulos, id) {
    return Math.max(0, Math.floor(Number((modulos || {})[id]) || 0));
}

/** Las piezas y lineas que existen con estos modulos. */
function presentes(c, modulos) {
    const piezas = new Map();
    for (const [id, p] of c.piezas) {
        if (p.requiereModulo && nivelModulo(modulos, p.requiereModulo) <= 0) continue;
        piezas.set(id, p);
    }
    const lineas = c.lineas.filter((l) => piezas.has(l.pa.pieza) && piezas.has(l.pb.pieza)
        && !(l.requiereModulo && nivelModulo(modulos, l.requiereModulo) <= 0));
    return { piezas, lineas };
}

function consumoDe(def, red, uso) {
    let kw = (def.consumo || {})[red] || 0;
    if (def.uso && uso[def.uso] && def.consumoEnUso && def.consumoEnUso[red] !== undefined) kw = def.consumoEnUso[red];
    if (def.ralenti && uso[def.ralenti.uso]) kw *= def.ralenti.factor;
    return kw;
}

/**
 * Resuelve el grafo. Puro.
 *   estado: {salud, lineas} (lo roto)
 *   opc: {modulos, reactor (false = en espera, motores apagados), uso: {curvatura, salto, disparando, minando}}
 */
function resuelve(estado = {}, opc = {}, c = COMPILADO) {
    const salud = (estado && estado.salud) || {};
    const estLineas = (estado && estado.lineas) || {};
    // El cuadro (fase 4): ramales con el disyuntor abierto y prioridades
    // que el piloto ha cambiado.
    const abiertos = new Set((estado && estado.cuadro && estado.cuadro.abiertos) || []);
    const prioPiloto = (estado && estado.cuadro && estado.cuadro.prioridades) || {};
    const prioDe = (id) => (prioPiloto[id] !== undefined ? prioPiloto[id] : (piezas.get(id).def.prioridad || 0));
    const uso = opc.uso || {};
    const reactorEncendido = opc.reactor !== false;
    // Lo que ya estaba en marcha no necesita volver a arrancar (el reactor
    // sin bateria). Sin dato, se supone en marcha: la nave entra volando.
    const enMarcha = new Set(opc.enMarcha || (reactorEncendido ? ['reactor'] : []));
    const { piezas, lineas } = presentes(c, opc.modulos);

    const saludDe = (id) => {
        const v = salud[id];
        return v === undefined ? 1 : Math.max(0, Math.min(1, Number(v) || 0));
    };
    const lineaConduce = (l) => estLineas[l.id] !== 'cortada' && !abiertos.has(l.id);

    // Adyacencia por red: pieza -> [{linea, otra}]
    const ady = {};
    for (const red of Object.keys(REDES)) ady[red] = new Map();
    for (const l of lineas) {
        if (!lineaConduce(l)) continue;
        const m = ady[l.red];
        if (!m.has(l.pa.pieza)) m.set(l.pa.pieza, []);
        if (!m.has(l.pb.pieza)) m.set(l.pb.pieza, []);
        m.get(l.pa.pieza).push(l.pb.pieza);
        m.get(l.pb.pieza).push(l.pa.pieza);
    }

    const recortadas = new Set();
    let op, alcance, islas;

    const esFuente = (id, red) => {
        const p = piezas.get(id);
        if (!p.def.genera || !p.def.genera[red] || !op.get(id)) return false;
        if (p.def.tipo === 'reactor' && !reactorEncendido) return false;
        return true;
    };
    const conduce = (id, red) => {
        const p = piezas.get(id);
        const modo = (p.def.pasa || {})[red];
        if (modo === 'operativa') return !!op.get(id);
        if (REDES[red].fluido) return saludDe(id) > 0;   // el liquido cruza lo que este entero
        if (modo === 'intacta') return saludDe(id) > 0;
        return esFuente(id, red);                         // una fuente reparte lo suyo
    };

    // Recorre cada red desde sus fuentes. Devuelve, por red, pieza -> isla.
    function propaga() {
        alcance = {};
        islas = {};
        for (const red of Object.keys(REDES)) {
            const visto = new Map();
            const lista = [];
            for (const id of piezas.keys()) {
                if (!esFuente(id, red) || visto.has(id)) continue;
                const isla = { id: lista.length, red, fuentes: [], miembros: [] };
                lista.push(isla);
                const cola = [id];
                visto.set(id, isla.id);
                while (cola.length) {
                    const x = cola.shift();
                    isla.miembros.push(x);
                    if (esFuente(x, red)) isla.fuentes.push(x);
                    if (x !== id && !conduce(x, red)) continue;   // sumidero: recibe, no reparte
                    for (const y of (ady[red].get(x) || [])) {
                        if (visto.has(y)) continue;
                        visto.set(y, isla.id);
                        cola.push(y);
                    }
                }
            }
            // La refrigeracion solo enfria si en la isla hay un radiador entero.
            if (red === 'refrigerante') {
                for (const isla of lista) {
                    isla.disipa = isla.miembros.reduce((s, x) => s + ((piezas.get(x).def.disipa || 0) * (saludDe(x) > 0 ? 1 : 0)), 0);
                    if (isla.disipa <= 0) for (const x of isla.miembros) visto.delete(x);
                }
            }
            alcance[red] = visto;
            islas[red] = lista;
        }
    }

    function operativas() {
        const nuevo = new Map();
        for (const [id, p] of piezas) {
            let ok = saludDe(id) > 0 && !recortadas.has(id);
            if (ok) {
                for (const pt of Object.values(p.def.puertos)) {
                    if (pt.necesita === 'si' && !alcance[pt.red].has(id)) { ok = false; break; }
                    if (pt.necesita === 'arranque' && !enMarcha.has(id) && !alcance[pt.red].has(id)) { ok = false; break; }
                }
            }
            nuevo.set(id, ok);
        }
        return nuevo;
    }

    function puntoFijo() {
        op = new Map();
        for (const id of piezas.keys()) op.set(id, false);
        for (let i = 0; i < piezas.size + 2; i++) {
            propaga();
            const nuevo = operativas();
            let cambia = false;
            for (const [id, v] of nuevo) if (v !== op.get(id)) { cambia = true; break; }
            op = nuevo;
            if (!cambia) break;
        }
        propaga();
    }

    const rendDe = (id) => {
        if (!op.get(id)) return 0;
        const p = piezas.get(id);
        let r = rendimientoPorSalud(saludDe(id));
        for (const pt of Object.values(p.def.puertos)) {
            if (pt.necesita === 'rendimiento' && !alcance[pt.red].has(id)) r *= pt.sin;
        }
        return r;
    };

    // Balance de cada isla de potencia y de servicio; corta por prioridad.
    function balance() {
        const resumen = {};
        let corta = null;
        for (const red of ['potencia', 'auxiliar']) {
            resumen[red] = { genera: 0, demanda: 0, islas: [] };
            for (const isla of islas[red]) {
                const genera = isla.fuentes.reduce((s, f) => s + piezas.get(f).def.genera[red] * rendDe(f), 0);
                const consumidores = isla.miembros.filter((x) => op.get(x) && consumoDe(piezas.get(x).def, red, uso) > 0);
                const demanda = consumidores.reduce((s, x) => s + consumoDe(piezas.get(x).def, red, uso), 0);
                resumen[red].genera += genera;
                resumen[red].demanda += demanda;
                resumen[red].islas.push({ fuentes: isla.fuentes.slice(), genera: r3(genera), demanda: r3(demanda) });
                if (demanda > genera + 1e-6 && !corta) {
                    // El menos importante, y entre iguales el que mas gasta.
                    const candidatas = consumidores.filter((x) => prioDe(x) > 0)
                        .sort((a, b) => (prioDe(b) - prioDe(a))
                            || (consumoDe(piezas.get(b).def, red, uso) - consumoDe(piezas.get(a).def, red, uso)));
                    if (candidatas.length) corta = candidatas[0];
                }
            }
        }
        return { resumen, corta };
    }

    puntoFijo();
    let bal = balance();
    for (let i = 0; bal.corta && i < piezas.size; i++) {
        recortadas.add(bal.corta);
        puntoFijo();
        bal = balance();
    }

    // --- Salida por pieza ---
    const salida = {};
    for (const [id, p] of piezas) {
        const falta = [];
        for (const pt of Object.values(p.def.puertos)) {
            if ((pt.necesita === 'si' || pt.necesita === 'rendimiento') && !alcance[pt.red].has(id) && !falta.includes(pt.red)) falta.push(pt.red);
        }
        const funciones = {};
        for (const pt of Object.values(p.def.puertos)) {
            if (pt.necesita === 'funcion') funciones[pt.funcion] = op.get(id) && alcance[pt.red].has(id);
        }
        const e = { op: op.get(id), rend: r3(rendDe(id)), salud: r3(saludDe(id)) };
        if (falta.length) e.falta = falta;
        if (recortadas.has(id)) e.recortada = true;
        if (p.def.tipo === 'reactor' && !reactorEncendido) e.espera = true;
        if (Object.keys(funciones).length) e.funciones = funciones;
        salida[id] = e;
    }

    return {
        piezas: salida,
        // Las fuentes que estan generando: lo que no necesitara arrancar en
        // la proxima resolucion.
        enMarcha: [...piezas.keys()].filter((id) => Object.keys(REDES).some((red) => esFuente(id, red))
            && piezas.get(id).def.puertos && Object.values(piezas.get(id).def.puertos).some((pt) => pt.necesita === 'arranque')),
        fx: factores(piezas, salida),
        balance: {
            potencia: { genera: r3(bal.resumen.potencia.genera), demanda: r3(bal.resumen.potencia.demanda), islas: bal.resumen.potencia.islas },
            auxiliar: { genera: r3(bal.resumen.auxiliar.genera), demanda: r3(bal.resumen.auxiliar.demanda), islas: bal.resumen.auxiliar.islas },
        },
        lineas: Object.fromEntries(lineas.filter((l) => estLineas[l.id]).map((l) => [l.id, estLineas[l.id]])),
    };
}


// --- Factores para el resto del juego ---

// Autoridad de cada eje: lo que empujan (o giran) las toberas que
// funcionan, sobre lo que empujarian todas sanas.
function autoridad(piezas, rendDe) {
    const cm = PLANO.CENTRO_MASAS;
    const t = {}, r = {};
    for (const k of Object.keys(EJES_TRASLACION)) t[k] = 0;
    for (const k of Object.keys(EJES_ROTACION)) r[k] = 0;
    for (const [id, p] of piezas) {
        if (!p.toberas) continue;
        const f = rendDe(id) * (p.def.empuje || 0);
        if (f <= 0) continue;
        const brazo = resta(p.pos, cm);
        for (const d of p.toberas) {
            for (const [k, eje] of Object.entries(EJES_TRASLACION)) t[k] += Math.max(0, punto(d, eje)) * f;
            if (p.def.tipo !== 'rcs') continue;     // los motores principales no giran la nave
            const par = cruz(brazo, d);
            for (const [k, eje] of Object.entries(EJES_ROTACION)) r[k] += Math.max(0, punto(par, eje)) * f;
        }
    }
    return Object.assign({}, t, r);
}

let AUTORIDAD_SANA = null;
// Lo que deja de sustentar un lado del casco con todas sus piezas de gondola y
// pilon destrozadas (ajuste averia_ala_merma).
const ALA_MERMA = 0.6;

function factores(piezas, s) {
    if (!AUTORIDAD_SANA) AUTORIDAD_SANA = autoridad(COMPILADO.piezas, () => 1);
    const rend = (id) => (s[id] ? s[id].rend : 0);
    const hay = (id) => !!s[id];
    const actual = autoridad(piezas, rend);
    const ejes = {};
    for (const [k, v] of Object.entries(actual)) ejes[k] = AUTORIDAD_SANA[k] > 0 ? r3(Math.min(1, v / AUTORIDAD_SANA[k])) : 1;

    const motores = ['motor_1', 'motor_2', 'motor_3', 'motor_4'];
    const post = motores.reduce((acc, id) => acc + (s[id] && s[id].funciones && s[id].funciones.postcombustion ? rend(id) : 0), 0) / motores.length;
    const canales = ['fcc_a', 'fcc_b'].filter((id) => s[id] && s[id].op).length;
    const emisores = (rend('emisor_dorsal') + rend('emisor_ventral')) / 2;
    const mod = (id) => (hay(id) ? r3(rend(id)) : undefined);

    // Lo que tuerce la nave (20/10/2026, ifcs.js AVERIA_*): el centro de empuje
    // de los motores principales, en metros a estribor del centro de masas
    // (0 si empujan parejos), y lo que sustenta cada lado del casco -sus
    // gondolas y pilones-: el daño de esas piezas (lo que no rinden por su
    // salud, asi que al 60 % o mas no cuenta) por ALA_MERMA.
    const cm = PLANO.CENTRO_MASAS;
    let sumF = 0, sumX = 0;
    for (const id of motores) {
        const p = piezas.get(id);
        if (!p) continue;
        sumF += rend(id);
        sumX += rend(id) * (p.pos[0] - cm[0]);
    }
    const lado = (l) => {
        let n = 0, dano = 0;
        for (const [id, p] of piezas) {
            if (p.zona !== `gondola_${l}` && p.zona !== `pilon_${l}`) continue;
            n++;
            dano += 1 - rendimientoPorSalud(s[id] ? s[id].salud : 0);
        }
        return n ? r3(1 - Ajustes.valor('averia_ala_merma') * dano / n) : 1;
    };

    return {
        ejes,
        empuje: { mx: sumF > 1e-6 ? r3(sumX / sumF) : 0, alaB: lado('b'), alaE: lado('e') },
        control: { canales, acoplado: canales > 0 && !!(s.imu && s.imu.op) },
        postcombustion: r3(post),
        escudo: r3(rend('escudo_gen') * emisores),
        condensador: r3(rend('condensador')),
        armas: { canon_b: r3(rend('canon_b')), canon_e: r3(rend('canon_e')), torreta: r3(rend('torreta')), misiles: r3(rend('lanzador')) },
        mineria: r3(rend('drones')),
        curvatura: r3(rend('curvatura')),
        salto: r3(rend('salto')),
        sensores: r3(rend('sensores')),
        radarPopa: r3(rend('radar_popa')),
        comunicaciones: r3(rend('comunicaciones')),
        cabina: r3(rend('consola')),
        soporteVital: r3(rend('soporte_vital')),
        hidraulica: r3(rend('hidraulica')),
        modulos: { colector: mod('colector'), red: mod('red_arrastre'), sifon: mod('sifon'), frio: mod('frigorifico'), contencion: mod('contencion') },
    };
}


// --- Estado en la nave ---

/** El estado limpio para guardar: solo ids que existen y solo lo roto. */
function limpia(v) {
    const out = { salud: {}, lineas: {} };
    if (!v || typeof v !== 'object') return out;
    for (const [id, x] of Object.entries(v.salud || {})) {
        const n = Number(x);
        if (!COMPILADO.piezas.has(id) || !Number.isFinite(n)) continue;
        const c = Math.max(0, Math.min(1, n));
        if (c < 1) out.salud[id] = Math.round(c * 1000) / 1000;
    }
    const ids = new Set(COMPILADO.lineas.map((l) => l.id));
    for (const [id, e] of Object.entries(v.lineas || {})) {
        if (ids.has(id) && ESTADOS_LINEA.includes(e)) out.lineas[id] = e;
    }
    // El cuadro: solo ramales que salen de el y prioridades de lo que no es vital.
    const c = v.cuadro && typeof v.cuadro === 'object' ? v.cuadro : null;
    if (c) {
        const abiertos = (Array.isArray(c.abiertos) ? c.abiertos : []).filter((id) => RAMALES.has(id));
        const prioridades = {};
        for (const [id, n] of Object.entries(c.prioridades || {})) {
            if (prioridadEditable(id) && Number.isInteger(n) && n >= PRIORIDAD_MIN && n <= PRIORIDAD_MAX) prioridades[id] = n;
        }
        if (abiertos.length || Object.keys(prioridades).length) out.cuadro = { abiertos: [...new Set(abiertos)], prioridades };
    }
    // El fallo concreto de cada pieza tocada (el de su ficha), solo si sigue tocada.
    const fallos = {};
    for (const [id, f] of Object.entries(v.fallos || {})) {
        const pz = COMPILADO.piezas.get(id);
        if (pz && out.salud[id] !== undefined && (pz.def.fallos || []).some((x) => x.id === f)) fallos[id] = f;
    }
    if (Object.keys(fallos).length) out.fallos = fallos;
    return out;
}

function asegura(ship) {
    if (!ship.sistemas || typeof ship.sistemas !== 'object') ship.sistemas = { salud: {}, lineas: {} };
    if (!ship.sistemas.salud) ship.sistemas.salud = {};
    if (!ship.sistemas.lineas) ship.sistemas.lineas = {};
    return ship.sistemas;
}

function usoDe(ship) {
    return {
        curvatura: !!ship.isWarping,
        disparando: !!ship.isFiringWeapon || (Date.now() - (ship.canonUltimo || 0)) < 500,
        minando: !!ship.isMining,
    };
}

const MODULOS_CON_PIEZA = ['colector', 'red', 'sifon', 'frio', 'contencion', 'anillo_datos', 'radiador_dorsal', 'alimentacion_doble'];

function esperandoEmergencia(ship) {
    return !!ship._emergenciaDesde;
}

/** El grafo resuelto de una nave, sin recalcular si nada ha cambiado. */
function de(ship) {
    const est = asegura(ship);
    const uso = usoDe(ship);
    // Lo que generaba en la resolucion anterior sigue en marcha (ver el
    // puerto `arranque` del reactor).
    const prev = ship._sistemasCache && ship._sistemasCache.r;
    const enMarcha = prev ? prev.enMarcha : null;
    const clave = [
        JSON.stringify(est),
        MODULOS_CON_PIEZA.map((m) => (nivelModulo(ship.modulos, m) > 0 ? 1 : 0)).join(''),
        ship.enginesOn !== false ? 1 : 0,
        uso.curvatura ? 1 : 0, uso.disparando ? 1 : 0, uso.minando ? 1 : 0,
        enMarcha ? enMarcha.join(',') : '-',
    ].join('|');
    const cache = ship._sistemasCache;
    if (cache && cache.clave === clave && !esperandoEmergencia(ship)) return cache.r;
    let r = resuelve(est, { modulos: ship.modulos, reactor: ship.enginesOn !== false, uso, enMarcha: enMarcha || undefined });
    // Arranque de emergencia: motores pedidos, reactor entero y parado.
    const rx = r.piezas.reactor;
    if (ship.enginesOn !== false && rx && !rx.op && rx.salud > 0) {
        if (!ship._emergenciaDesde) Object.defineProperty(ship, '_emergenciaDesde', { value: Date.now(), writable: true, configurable: true, enumerable: false });
        if (Date.now() - ship._emergenciaDesde >= (Ajustes.valor('arranque_emergencia_s') * 1000)) {
            r = resuelve(est, { modulos: ship.modulos, reactor: true, uso, enMarcha: ['reactor'] });
            r.emergencia = 'arrancado';
            ship._emergenciaDesde = 0;
        } else {
            r.emergencia = Math.ceil(((Ajustes.valor('arranque_emergencia_s') * 1000) - (Date.now() - ship._emergenciaDesde)) / 1000);
        }
    } else if (ship._emergenciaDesde) {
        ship._emergenciaDesde = 0;
    }
    Object.defineProperty(ship, '_sistemasCache', { value: { clave, r }, writable: true, configurable: true, enumerable: false });
    return r;
}

/** Lo que va al cliente de su propia nave: corto. */
function paraCliente(ship) {
    const r = de(ship);
    const piezas = {};
    for (const [id, e] of Object.entries(r.piezas)) {
        const x = { op: e.op ? 1 : 0, rend: e.rend };
        if (e.salud < 1) x.salud = e.salud;
        if (e.falta) x.falta = e.falta;
        if (e.recortada) x.recortada = 1;
        if (e.espera) x.espera = 1;
        piezas[id] = x;
    }
    const out = { piezas, lineas: r.lineas, fx: r.fx, balance: { potencia: r.balance.potencia, auxiliar: r.balance.auxiliar } };
    // Los modulos y obras que cambian el grafo y estan comprados: el interior
    // del cliente esconde las piezas y cables de los demas.
    const modulos = MODULOS_CON_PIEZA.filter((m) => nivelModulo(ship.modulos, m) > 0);
    if (modulos.length) out.modulos = modulos;
    if (r.emergencia) out.emergencia = r.emergencia;
    const fallos = (ship.sistemas && ship.sistemas.fallos) || {};
    if (Object.keys(fallos).length) out.fallos = fallos;
    const cuadro = ship.sistemas && ship.sistemas.cuadro;
    if (cuadro && ((cuadro.abiertos || []).length || Object.keys(cuadro.prioridades || {}).length)) out.cuadro = cuadro;
    // Fase 5: las piezas fabricadas en el taller (taller.js) van montadas en
    // su sitio del grafo: el generador de escudo, los motores, los depositos,
    // los drones. Cada pieza del plano con `modulo` dice cual lleva.
    const montadas = {};
    const Taller = require('../taller');
    for (const p of COMPILADO.piezas.values()) {
        if (!p.modulo || !piezas[p.id]) continue;
        const t = Taller.piezaMontada(ship, p.modulo);
        if (t) montadas[p.id] = { nombre: t.nombre, calidad: t.calidad, fabricante: t.fabricante || '',
            aguante: t.aguanteMax ? Math.round((t.aguante / t.aguanteMax) * 100) / 100 : 1 };
    }
    if (Object.keys(montadas).length) out.montadas = montadas;
    return out;
}

// El plano completo para el cliente: las fichas, las piezas y los
// recorridos. No cambia nunca, asi que se monta una vez.
let PLANO_CLIENTE = null;
function planoParaCliente() {
    if (PLANO_CLIENTE) return PLANO_CLIENTE;
    const tipos = {};
    for (const p of COMPILADO.piezas.values()) tipos[p.tipo] = CATALOGO[p.tipo];
    PLANO_CLIENTE = {
        clase: PLANO.clase,
        nombre: PLANO.nombre,
        coordenadas: 'generador',
        centroMasas: PLANO.CENTRO_MASAS,
        zonas: PLANO.ZONAS,
        pisoBahias: PLANO.PISO_BAHIAS,
        // Los disyuntores del cuadro (en el orden del plano) y el rango de prioridades.
        cuadro: { ramales: [...RAMALES], prioridadMin: PRIORIDAD_MIN, prioridadMax: PRIORIDAD_MAX },
        casco: PLANO.CASCO,
        redes: REDES,
        herramientas: HERRAMIENTAS,
        fabricantes: FABRICANTES,
        tipos,
        piezas: [...COMPILADO.piezas.values()].map((p) => {
            const x = { id: p.id, tipo: p.tipo, nombre: p.nombre, pos: p.pos, zona: p.zona, acceso: p.acceso };
            if (p.modulo) x.modulo = p.modulo;
            if (p.requiereModulo) x.requiereModulo = p.requiereModulo;
            if (p.toberas) x.toberas = p.toberas;
            if (p.giro) x.giro = p.giro;
            return x;
        }),
        lineas: COMPILADO.lineas.map((l) => {
            const x = { id: l.id, red: l.red, a: l.a, b: l.b, recorrido: l.recorrido, longitud: r3(l.longitud) };
            if (l.nombre) x.nombre = l.nombre;
            if (l.requiereModulo) x.requiereModulo = l.requiereModulo;
            return x;
        }),
    };
    return PLANO_CLIENTE;
}



// --- Fase 2: lo que leen el vuelo, las armas y el resto del juego ---

/** Los factores de una nave de jugador, o null (los NPC no tienen sistemas). */
function fxDe(ship) {
    if (!ship || ship.isNPC || ship.entityType && ship.entityType !== 'ship') return null;
    return de(ship).fx;
}

/**
 * Lo que el IFCS necesita de los sistemas, o null si la nave vuela entera:
 * un factor por eje (ade, atr, lat, arr, aba, cab, gui, ala), lo que queda de
 * postcombustion y si hay que volar desacoplado (sin unidad inercial). Sin
 * ningun canal de ordenador de vuelo, todo a cero: nadie manda a los
 * propulsores. Los ejes con dos sentidos que el IFCS trata como uno (lateral,
 * los tres giros) se quedan con el peor de los dos.
 */
function fxIFCS(ship) {
    const fx = fxDe(ship);
    if (!fx) return null;
    if (ship.enginesOn === false) return null;      // posada y apagada: el IFCS no vuela
    const e = fx.ejes;
    const k = fx.control.canales === 0 ? () => 0 : (v) => r3(v);
    const d = {
        ade: k(e.avance), atr: k(e.retro), lat: k(Math.min(e.estribor, e.babor)),
        arr: k(e.subir), aba: k(e.bajar),
        cab: k(Math.min(e.morro_arriba, e.morro_abajo)), gui: k(Math.min(e.guinada_babor, e.guinada_estribor)),
        ala: k(Math.min(e.alabeo_estribor, e.alabeo_babor)),
        post: k(fx.postcombustion),
        desacoplado: !fx.control.acoplado,
        // Empuje torcido y lados tocados (ifcs.js, conDanos -> averia).
        mx: fx.empuje.mx, alaB: fx.empuje.alaB, alaE: fx.empuje.alaE,
    };
    const sano = !d.desacoplado && ['ade', 'atr', 'lat', 'arr', 'aba', 'cab', 'gui', 'ala', 'post'].every((x) => d[x] >= 1)
        && d.mx === 0 && d.alaB >= 1 && d.alaE >= 1;
    return sano ? null : d;
}

// --- Fase 2: el impacto que pasa escudo y blindaje rompe algo concreto ---

// La envolvente para hallar el punto de entrada: un elipsoide que abarca casco
// y gondolas, en coordenadas del generador. El pivote de la nave del juego
// esta en (0, 0, 3) del generador (ShipController.monta_freelancer).
const ENVOLVENTE = { centro: [0, -1.5, 4.4], semi: [12.6, 18.0, 4.6] };
const PIVOTE = [0, 0, 3];
const RADIO_IMPACTO = 3.0;     // m alrededor del punto de entrada que puede tocar el golpe

/** Distancia de un punto a una caja [min, max]. */
function distCaja(p, caja) {
    const [mn, mx] = caja;
    let d2 = 0;
    for (let k = 0; k < 3; k++) {
        const v = p[k] < mn[k] ? mn[k] - p[k] : (p[k] > mx[k] ? p[k] - mx[k] : 0);
        d2 += v * v;
    }
    return Math.sqrt(d2);
}

/** Distancia de un punto a un recorrido (polilinea). */
function distRecorrido(p, pts) {
    let mejor = Infinity;
    for (let i = 1; i < pts.length; i++) {
        const a = pts[i - 1], b = pts[i];
        const ab = resta(b, a), ap = resta(p, a);
        const L2 = punto(ab, ab) || 1e-9;
        const t = Math.max(0, Math.min(1, punto(ap, ab) / L2));
        mejor = Math.min(mejor, dist(p, [a[0] + ab[0] * t, a[1] + ab[1] * t, a[2] + ab[2] * t]));
    }
    return mejor;
}

/**
 * Punto de entrada en coordenadas del generador para un golpe que viene de
 * `origen` (mundo). La base de la nave sale de su morro y su arriba: en el
 * generador, X es estribor (= morro x arriba), Y el morro y Z arriba.
 */
function puntoDeEntrada(ship, origen) {
    const f = [ship.headingX || 0, ship.headingY || 0, ship.headingZ || 1];
    const u = [ship.upX || 0, ship.upY || 1, ship.upZ || 0];
    const r = cruz(f, u);
    const w = [origen.x - ship.x, origen.y - ship.y, origen.z - ship.z];
    let d = [punto(w, r), punto(w, f), punto(w, u)];
    const n = Math.hypot(d[0], d[1], d[2]);
    if (!(n > 1e-6)) return null;
    d = d.map((v) => v / n);
    const c = ENVOLVENTE.centro, a = ENVOLVENTE.semi;
    const t = 1 / Math.sqrt((d[0] / a[0]) ** 2 + (d[1] / a[1]) ** 2 + (d[2] / a[2]) ** 2);
    return [c[0] + d[0] * t, c[1] + d[1] * t, c[2] + d[2] * t];
}

/** El nombre legible de una linea: el suyo, o «Red: pieza → pieza». */
function nombreLinea(l) {
    if (l.nombre) return l.nombre;
    const pa = COMPILADO.piezas.get(l.pa.pieza), pb = COMPILADO.piezas.get(l.pb.pieza);
    return `${REDES[l.red].nombre}: ${pa ? pa.nombre : l.pa.pieza} → ${pb ? pb.nombre : l.pb.pieza}`;
}

/**
 * Un golpe que ha llegado al casco con `danio` puntos, desde `origen` (mundo).
 * Busca lo que hay cerca del punto de entrada -piezas y lineas- y rompe una,
 * con mas probabilidad cuanto mas cerca. Devuelve lo que ha pasado, o null si
 * el golpe solo ha abollado estructura. `rnd` se inyecta en los bancos.
 */
function impacto(ship, danio, origen, rnd = Math.random) {
    if (!ship || ship.isNPC || !(danio > 0) || !origen) return null;
    const est = asegura(ship);
    const p = puntoDeEntrada(ship, origen);
    if (!p) return null;
    const { piezas, lineas } = presentes(COMPILADO, ship.modulos);
    const cand = [];
    for (const [id, pz] of piezas) {
        const d = distCaja(p, cajaDe(pz));
        if (d <= Ajustes.valor('impacto_radio') && (est.salud[id] === undefined || est.salud[id] > 0)) cand.push({ tipo: 'pieza', id, d });
    }
    for (const l of lineas) {
        const d = distRecorrido(p, l.recorrido);
        if (d <= Ajustes.valor('impacto_radio') && est.lineas[l.id] !== 'cortada') cand.push({ tipo: 'linea', id: l.id, d, l });
    }
    if (!cand.length) return { tipo: 'estructura', punto: p.map(r3) };
    const pesos = cand.map((c) => 1 / ((0.4 + c.d) ** 2));
    let x = rnd() * pesos.reduce((a, b) => a + b, 0);
    let elegido = cand[cand.length - 1];
    for (let i = 0; i < cand.length; i++) { x -= pesos[i]; if (x <= 0) { elegido = cand[i]; break; } }

    if (elegido.tipo === 'pieza') {
        const pz = piezas.get(elegido.id);
        const antes = est.salud[elegido.id] === undefined ? 1 : est.salud[elegido.id];
        const pierde = Math.min(1, danio / 45) * (0.7 + 0.6 * rnd());
        const despues = Math.max(0, Math.round((antes - pierde) * 1000) / 1000);
        est.salud[elegido.id] = despues;
        // El fallo: con la pieza a cero, el mas grave (el ultimo de la ficha);
        // si no, uno de los otros.
        const fallos = pz.def.fallos || [];
        const fallo = despues <= 0 ? fallos[fallos.length - 1]
            : fallos[Math.min(fallos.length - 1, Math.floor(rnd() * Math.max(1, fallos.length - 1)))];
        if (fallo) {
            est.fallos = est.fallos || {};
            est.fallos[elegido.id] = fallo.id;
        }
        return { tipo: 'pieza', id: elegido.id, nombre: pz.nombre, familia: pz.def.familia, antes, salud: despues,
            fallo: fallo ? { id: fallo.id, nombre: fallo.nombre, efecto: fallo.efecto, sintoma: fallo.sintoma } : null,
            punto: p.map(r3) };
    }
    const l = elegido.l;
    const fluido = REDES[l.red].fluido;
    const estado = (danio * (0.5 + rnd()) >= 10 || !fluido) ? 'cortada' : 'fuga';
    est.lineas[l.id] = estado;
    return { tipo: 'linea', id: l.id, nombre: nombreLinea(l), red: l.red, estado, punto: p.map(r3) };
}

// --- Fase 2: nunca quedarse tirado ---
//
// Sin bateria (o sin servicio) el reactor parado no arranca. Para que eso no
// deje a nadie varado, el cuadro dispara el ARRANQUE DE EMERGENCIA: un
// cartucho que da el pulso de arranque por su cuenta, a los 30 s de pedir
// motores sin lograrlo. La IA lo avisa.
const ARRANQUE_EMERGENCIA_MS = 30000;

// --- Cambiar el estado (los usara la fase 2; hoy, los bancos y el admin) ---

function ponSalud(ship, id, s) {
    if (!COMPILADO.piezas.has(id)) return false;
    const est = asegura(ship);
    const c = Math.max(0, Math.min(1, Number(s)));
    if (!Number.isFinite(c)) return false;
    if (c >= 1) {
        delete est.salud[id];
        if (est.fallos) delete est.fallos[id];
    } else est.salud[id] = Math.round(c * 1000) / 1000;
    return true;
}

function ponLinea(ship, id, estado) {
    if (!COMPILADO.lineas.some((l) => l.id === id)) return false;
    const est = asegura(ship);
    if (!estado || estado === 'sana') delete est.lineas[id];
    else if (ESTADOS_LINEA.includes(estado)) est.lineas[id] = estado;
    else return false;
    return true;
}

function reparaTodo(ship) {
    // Lo que el piloto ha puesto en el cuadro no es una averia: se queda.
    const cuadro = ship.sistemas && ship.sistemas.cuadro;
    ship.sistemas = { salud: {}, lineas: {} };
    if (cuadro) ship.sistemas.cuadro = cuadro;
    delete ship._reparando;
}

/**
 * La nave que reaparece tras ser derribada (decidido el 16-10-2026): NADA
 * vuelve nuevo. Cada pieza que lleva la nave queda a `reaparicion_sistemas`
 * (60 %) -rinde entera, pero sin margen- y las lineas, sanas para poder
 * volar. Asi morir siempre sale peor que reparar lo que rompio el pirata, y
 * nadie se tira a un gigante gaseoso para tener la nave como nueva. Lo del
 * cuadro (disyuntores, prioridades) se queda: no es una averia.
 */
function desgastaAlReaparecer(ship) {
    const tope = Ajustes.valor('reaparicion_sistemas');
    const cuadro = ship.sistemas && ship.sistemas.cuadro;
    ship.sistemas = { salud: {}, lineas: {} };
    if (cuadro) ship.sistemas.cuadro = cuadro;
    delete ship._reparando;
    if (tope >= 1) return;
    for (const id of presentes(COMPILADO, ship.modulos).piezas.keys()) ponSalud(ship, id, tope);
}

// --- Fase 4: el cuadro, desde la cabina ---
//
// Los ramales que salen de las barras de 800 V y de la red de 28 V tienen
// cada uno su disyuntor (los del modelo del cuadro, uno por linea). Abierto,
// el ramal no conduce: lo que cuelga de el se apaga, y su consumo deja de
// contar en el balance. Las prioridades deciden que se corta primero cuando
// no hay potencia para todo (1, lo ultimo en cortarse; 6, lo primero); lo
// vital (prioridad 0 en su ficha: reactor, baterias, soporte vital...) no
// se toca. Se manejan desde la pagina CUADRO de la MFD de sistemas, por la
// red de datos: con el cuadro sin servicio, los disyuntores no responden.
const RAMALES = new Set(COMPILADO.lineas.filter((l) => l.pa.pieza === 'cuadro' && (l.red === 'potencia' || l.red === 'auxiliar')).map((l) => l.id));
const PRIORIDAD_MIN = 1;
const PRIORIDAD_MAX = 6;

function prioridadEditable(id) {
    const p = COMPILADO.piezas.get(id);
    return !!p && (p.def.prioridad || 0) > 0;
}

function cuadroResponde(ship) {
    const r = de(ship);
    return !!(r.piezas.cuadro && r.piezas.cuadro.salud > 0);
}

function ponDisyuntor(ship, lineaId, abierto) {
    if (!ship || ship.isNPC) return { ok: false, motivo: 'sin_sistemas' };
    if (!RAMALES.has(lineaId)) return { ok: false, motivo: 'no_es_ramal' };
    if (!cuadroResponde(ship)) return { ok: false, motivo: 'cuadro_averiado' };
    const est = asegura(ship);
    const c = est.cuadro || (est.cuadro = { abiertos: [], prioridades: {} });
    c.abiertos = c.abiertos.filter((x) => x !== lineaId);
    if (abierto) c.abiertos.push(lineaId);
    return { ok: true };
}

function ponPrioridad(ship, piezaId, n) {
    if (!ship || ship.isNPC) return { ok: false, motivo: 'sin_sistemas' };
    if (!prioridadEditable(piezaId)) return { ok: false, motivo: 'vital' };
    if (!Number.isInteger(n) || n < PRIORIDAD_MIN || n > PRIORIDAD_MAX) return { ok: false, motivo: 'fuera_de_rango' };
    if (!cuadroResponde(ship)) return { ok: false, motivo: 'cuadro_averiado' };
    const est = asegura(ship);
    const c = est.cuadro || (est.cuadro = { abiertos: [], prioridades: {} });
    c.prioridades = c.prioridades || {};
    if (n === COMPILADO.piezas.get(piezaId).def.prioridad) delete c.prioridades[piezaId];
    else c.prioridades[piezaId] = n;
    return { ok: true };
}

// --- Fase 3: reparar a pie ---
//
// El piloto, a pie y con la nave posada o aparcada, abre el registro de una
// pieza rota (o llega a la linea cortada con el escaner) y la repara. Cada
// ficha dice la herramienta (van en el arcon de a bordo: no se compran), los
// minutos y los componentes del taller (taller.js) que gasta. El tiempo de
// juego es mas corto que el de la ficha: REPARA_S_POR_MIN segundos por minuto.
// Los componentes se comprueban al empezar y se gastan AL TERMINAR: si se
// interrumpe (se aleja, despega, se desconecta), no se pierde nada.
const REPARA_S_POR_MIN = Number(process.env.NAVES_REPARA_S_POR_MIN) || 6;
const ALCANCE_REPARA = 45;     // m del pie a la nave (lo mismo que las cajas)

/** Lo que haria falta para reparar `que` ({pieza} o {linea}), o null si no esta roto. */
function trabajoDe(ship, que) {
    const est = asegura(ship);
    if (que && que.pieza) {
        const p = COMPILADO.piezas.get(String(que.pieza));
        const s = p ? est.salud[p.id] : undefined;
        if (!p || s === undefined || s >= 1) return null;
        const r = CATALOGO[p.tipo].reparacion || {};
        // Una pieza tocada se arregla antes que una destrozada.
        const min = (r.minutos || 5) * Math.max(0.35, 1 - s);
        return { tipo: 'pieza', id: p.id, nombre: p.nombre, herramienta: r.herramienta || 'llave',
            minutos: Math.round(min * 10) / 10, componentes: Object.assign({}, r.componentes || {}) };
    }
    if (que && que.linea) {
        const l = COMPILADO.lineas.find((x) => x.id === String(que.linea));
        const e = l ? est.lineas[l.id] : undefined;
        if (!l || !e) return null;
        const r = REDES[l.red].reparacion || {};
        // Una fuga se cierra con juntas en la mitad de tiempo que cambiar el tramo.
        const min = (r.minutos || 3) * (e === 'fuga' ? 0.5 : 1);
        return { tipo: 'linea', id: l.id, nombre: nombreLinea(l), estado: e, herramienta: e === 'fuga' ? 'kit_juntas' : (r.herramienta || 'soldador'),
            minutos: Math.round(min * 10) / 10, componentes: Object.assign({}, r.componentes || {}) };
    }
    return null;
}

/** Los componentes del taller de cada tipo que pide `comps`, peores primero; o lo que falta. */
function buscaComponentes(ship, comps) {
    const Taller = require('../taller');
    const inv = Taller.asegura(ship).inv;
    const usar = [];
    const faltan = {};
    for (const [c, n] of Object.entries(comps)) {
        const hay = inv.filter((x) => x.tipo === 'comp' && x.plano === c).sort((a, b) => (a.calidad || 0) - (b.calidad || 0));
        if (hay.length < n) faltan[c] = n - hay.length;
        usar.push(...hay.slice(0, n));
    }
    return { usar, faltan };
}

// `nave`: la que se repara. Es la propia, o la de un compañero de escuadron
// en la que se esta DE VISITA (quien llama comprueba la visita y el
// escuadron): entonces la distancia no cuenta -se esta dentro- y los
// componentes los pone quien repara.
function puedeReparar(ship, nave = ship) {
    if (!ship || ship.isNPC || !nave || nave.isNPC) return 'sin_sistemas';
    if (!ship.isOnFoot) return 'no_a_pie';
    if (!(nave.isLanded || nave.isParked || process.env.NAVES_TEST_POSADO === '1')) return 'en_vuelo';
    if (nave !== ship) return '';
    const d = Math.hypot((ship.footX || 0) - ship.x, (ship.footY || 0) - ship.y, (ship.footZ || 0) - ship.z);
    if (d > Ajustes.valor('repara_alcance') && process.env.NAVES_TEST_POSADO !== '1') return 'lejos_de_la_nave';
    return '';
}

/**
 * Empieza a reparar `que` en `nave` (la propia si no se dice). Devuelve
 * {ok, trabajo, segundos} o {ok:false, motivo, faltan?}.
 */
function empiezaReparacion(ship, que, ahora = Date.now(), nave = ship) {
    const no = puedeReparar(ship, nave);
    if (no) return { ok: false, motivo: no };
    if (ship._reparando) return { ok: false, motivo: 'ya_reparando', trabajo: ship._reparando.trabajo };
    const t = trabajoDe(nave, que);
    if (!t) return { ok: false, motivo: 'no_esta_rota' };
    const { faltan } = buscaComponentes(ship, t.componentes);
    if (Object.keys(faltan).length) return { ok: false, motivo: 'faltan_componentes', faltan, trabajo: t };
    const segundos = Math.max(3, Math.round(t.minutos * Ajustes.valor('repara_s_por_min')));
    ship._reparando = { trabajo: t, fin: ahora + segundos * 1000 };
    if (nave !== ship) ship._reparando.nave = nave.id;
    return { ok: true, trabajo: t, segundos };
}

function cancelaReparacion(ship) {
    const r = ship._reparando;
    delete ship._reparando;
    return r ? r.trabajo : null;
}

/**
 * Cada tick: si hay una reparacion en marcha, o sigue, o se interrumpe
 * ({cancelada, motivo}) o termina ({hecha}: la pieza a 1 o la linea sana,
 * y los componentes gastados).
 */
function avanzaReparacion(ship, ahora = Date.now(), nave = ship) {
    const r = ship._reparando;
    if (!r) return null;
    const no = nave ? puedeReparar(ship, nave) : 'se_fue';
    if (no) { cancelaReparacion(ship); return { cancelada: r.trabajo, motivo: no }; }
    if (ahora < r.fin) return null;
    const t = trabajoDe(nave, { [r.trabajo.tipo]: r.trabajo.id });
    delete ship._reparando;
    if (!t) return { cancelada: r.trabajo, motivo: 'no_esta_rota' };
    const { usar, faltan } = buscaComponentes(ship, t.componentes);
    if (Object.keys(faltan).length) return { cancelada: t, motivo: 'faltan_componentes', faltan };
    const Taller = require('../taller');
    for (const it of usar) Taller.quitaItem(ship, it.id);
    if (t.tipo === 'pieza') ponSalud(nave, t.id, 1);
    else ponLinea(nave, t.id, 'sana');
    return { hecha: t, gastados: usar.map((x) => x.plano) };
}

/**
 * En el taller de una ciudad (c_repair) los sistemas se reparan con lo
 * demas, pero peor y mas caro que a pie (decidido el 16-10-2026: "no hay
 * nada como hacerlo uno mismo"):
 *  - cada trabajo cuesta `taller_sistemas_factor` veces (4) lo que valen los
 *    componentes que gastaria repararlo a pie;
 *  - una pieza sale del taller al `taller_sistemas_salud` (80 %). La que ya
 *    esta a eso o mas no se toca: el resto, a mano.
 *  - las lineas cortadas o con fuga si quedan sanas (no tienen salud).
 * `trabajosTaller` dice que haria el taller; `costeTaller`, lo que cobra.
 */
function trabajosTaller(ship) {
    const est = (ship && ship.sistemas) || {};
    const tope = Ajustes.valor('taller_sistemas_salud');
    const out = [];
    for (const [id, s] of Object.entries(est.salud || {})) {
        if (!COMPILADO.piezas.has(id) || !(s < tope)) continue;
        const t = trabajoDe(ship, { pieza: id });
        if (t) out.push(t);
    }
    for (const id of Object.keys(est.lineas || {})) {
        const t = trabajoDe(ship, { linea: id });
        if (t) out.push(t);
    }
    return out;
}

/** Lo que valen a pie los componentes de un trabajo (su `valor` en taller.js). */
function valorComponentes(comps) {
    const Taller = require('../taller');
    return Object.entries(comps || {}).reduce((s, [c, n]) => s + ((Taller.plano(c) || {}).valor || 200) * n, 0);
}

function costeTaller(ship) {
    const k = Ajustes.valor('taller_sistemas_factor');
    return Math.ceil(trabajosTaller(ship).reduce((s, t) => s + k * valorComponentes(t.componentes), 0));
}

/** Hace lo que cobra `costeTaller`: piezas al 80 %, lineas sanas. Devuelve cuantos trabajos. */
function reparaEnTaller(ship) {
    const tope = Ajustes.valor('taller_sistemas_salud');
    const hechos = trabajosTaller(ship);
    for (const t of hechos) {
        if (t.tipo === 'pieza') {
            ponSalud(ship, t.id, tope);
            // Ya no falla: queda gastada, no averiada.
            if (ship.sistemas.fallos) delete ship.sistemas.fallos[t.id];
        } else ponLinea(ship, t.id, 'sana');
    }
    delete ship._reparando;
    return hechos.length;
}

module.exports = {
    REDES, HERRAMIENTAS, FABRICANTES, CATALOGO, PLANO, COMPILADO,
    EJES_TRASLACION, EJES_ROTACION,
    rendimientoPorSalud, compila, resuelve, aireDeTramo, cajaDe,
    fxDe, fxIFCS, impacto, puntoDeEntrada, nombreLinea, ARRANQUE_EMERGENCIA_MS,
    limpia, asegura, de, paraCliente, planoParaCliente,
    ponSalud, ponLinea, reparaTodo, desgastaAlReaparecer,
    RAMALES, PRIORIDAD_MIN, PRIORIDAD_MAX, prioridadEditable, ponDisyuntor, ponPrioridad,
    REPARA_S_POR_MIN, trabajoDe, buscaComponentes, empiezaReparacion, cancelaReparacion, avanzaReparacion, costeTaller,
    trabajosTaller, reparaEnTaller, valorComponentes,
};
