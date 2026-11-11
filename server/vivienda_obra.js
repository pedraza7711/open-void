// ============================================================
//  OBRA: LA VIVIENDA HECHA A MANO, PIEZA A PIEZA
//
//  Ademas de las casas hechas (viviendas.js, estilos), el jugador puede
//  levantar la suya con piezas: suelos, paredes, escaleras, tejados y
//  adornos sueltos. Como en decoracion.js, el cliente propone y aqui se
//  decide: la pieza va donde dice esta funcion o no va.
//
//  LA REJILLA. Celdas de CELDA x CELDA metros y pisos de ALTO metros, en
//  las mismas coordenadas locales de la casa que los muebles (origen en el
//  centro de la parcela a nivel de cubierta, +z hacia la puerta). Cada
//  pieza de rejilla ocupa una RANURA y en una ranura cabe una sola:
//    c  (i, j, p)  la celda a la altura del nivel p: suelo, techo, tejado.
//                  El techo del piso p es el suelo del nivel p+1.
//    v  (i, j, p)  el volumen de la celda en el piso p: escalera, columna.
//    bx (i, j, p)  el borde entre las celdas (i, j) y (i+1, j): pared que
//                  corre a lo largo de z, en x = (i + 0,5) * CELDA.
//    bz (i, j, p)  el borde entre (i, j) y (i, j+1): pared a lo largo de x.
//  Las piezas LIBRES no tienen ranura: posicion y giro al milimetro sobre
//  el suelo de un piso, y chocan por caja (los rectangulos de decoracion).
//
//  APOYO. Sin fisica de cargas: lo del piso 0 descansa en el terreno
//  allanado; un suelo de arriba necesita una pared o columna justo debajo,
//  o un suelo vecino que si la tenga, a VOLADIZO celdas como mucho; una
//  escalera o un adorno de arriba necesita suelo bajo los pies, y una pared
//  suelo a un lado o una pared entera justo debajo. Quitar
//  una pieza que sostiene a otras se niega.
//
//  REJILLA GIRADA. El dueño puede girar la rejilla entera (casa.rejilla, en
//  radianes) alrededor del centro de la parcela: las piezas guardan su sitio
//  en coordenadas de la REJILLA (i, j, y las libres x, z) y forma() las pasa a
//  las de la casa, que son las de los muebles, el almacen y la puerta. Girar
//  con obra puesta solo se deja si todo sigue valiendo en el sitio nuevo.
//
//  QUIEN PAGA. El material sale del almacen de la casa si construye el
//  dueño, y de la bodega de su nave si construye un invitado con llave:
//  nunca del almacen ajeno. Desmontar devuelve una parte al almacen de la
//  casa, que es de quien es la obra.
// ============================================================

const fs = require('fs');
const path = require('path');
const Ajustes = require('./ajustes');
const Lotes = require('./lotes');
const Viviendas = require('./viviendas.js');
const Deco = require('./decoracion.js');
const Almacen = require('./almacen.js');
const ObraKits = require('./obra_kits.js');

const CATALOGO_ARCHIVO = path.join(__dirname, 'catalogo_vivienda.json');

// Medidas de la rejilla. Las repiten ObraGeometria.gd y el kit de Blender
// (tools/blender_vivienda_kit.py): no son un ajuste porque los modelos
// estan hechos a esta medida.
const CELDA = 3.0;
const ALTO = 3.0;
const GROSOR_PARED = 0.2;
const GROSOR_SUELO = 0.15;
// Lo que se separa una pieza del borde de la zona plana.
const MARGEN_PARCELA = 0.3;
// Holgura entre cajas para que lo que se toca no cuente como choque.
const MARGEN = 0.03;

const MAX_PIEZAS = 400;
const PISOS = 4;
const VOLADIZO = 1;
const DEVOLUCION = 0.5;

const RANURAS = ['c', 'v', 'bx', 'bz', 'l'];

let catalogo = null;
let acabados = null;
let vidrio = [];


function cargaCatalogo(archivo = CATALOGO_ARCHIVO) {
    catalogo = new Map();
    acabados = {};
    const bruto = JSON.parse(fs.readFileSync(archivo, 'utf8'));
    for (const [id, a] of Object.entries(bruto.acabados || {})) {
        acabados[id] = { id, nombre: a.nombre || id, clases: a.clases || [], factor: a.factor || 1 };
    }
    vidrio = bruto.vidrio || [];
    // Y las piezas de los kits de los pueblos, libres (obra_kits.js). SIN_OBRA_KITS=1: solo las de la vivienda.
    const deKits = process.env.SIN_OBRA_KITS === '1' ? [] : ObraKits.piezas(Viviendas.PLATFORM_RADIUS - MARGEN_PARCELA);
    const propias = new Set((bruto.piezas || []).map((p) => p.id));
    for (const p of (bruto.piezas || []).concat(deKits.filter((p) => !propias.has(p.id)))) {
        const ranura = p.ranura;
        const e = {
            id: p.id, nombre: p.nombre || p.id, ranura,
            pisable: !!p.pisable, sostiene: !!p.sostiene, puerta: !!p.puerta,
            n: Math.max(1, Math.floor(p.n || 1)), vidrio: Math.max(0, Math.floor(p.vidrio || 0)),
            elevacion: p.elevacion || 0,
            // De que kit sale: 'vivienda' (cv_) o el del pueblo (obra_kits.GRUPOS). La paleta agrupa por esto.
            kit: p.kit || 'vivienda',
            // Una escalera ocupa dos celdas seguidas: la suya y la de delante, hacia
            // donde sube. En una sola, la rampa saldria a 45 grados.
            celdas: p.ranura === 'volumen' ? Math.max(1, Math.min(2, Math.floor(p.celdas || 1))) : 1,
        };
        if (ranura === 'celda') { e.ancho = CELDA; e.fondo = CELDA; e.alto = p.alto || GROSOR_SUELO; }
        else if (ranura === 'volumen') { e.ancho = p.ancho || CELDA; e.fondo = p.fondo || CELDA; e.alto = p.alto || ALTO; }
        else if (ranura === 'borde') { e.ancho = CELDA; e.fondo = p.fondo || GROSOR_PARED; e.alto = p.alto || ALTO; }
        else { e.ancho = p.ancho; e.fondo = p.fondo; e.alto = p.alto; }
        catalogo.set(e.id, e);
    }
}

function deCatalogo(id) {
    if (!catalogo) cargaCatalogo();
    return catalogo.get(id) || null;
}

// Solo los acabados del catalogo: un id como '__proto__' o 'toString' no puede
// colarse por la herencia de los objetos.
function acabado(id) {
    if (!catalogo) cargaCatalogo();
    return typeof id === 'string' && Object.prototype.hasOwnProperty.call(acabados, id) ? acabados[id] : null;
}

function catalogoParaCliente() {
    if (!catalogo) cargaCatalogo();
    return {
        celda: CELDA, alto: ALTO,
        grupos: ObraKits.GRUPOS.map((g) => Object.assign({}, g)),
        acabados: Object.values(acabados).map((a) => ({ id: a.id, nombre: a.nombre, clases: a.clases.slice(), factor: a.factor || 1 })),
        vidrio: vidrio.slice(),
        // Las de los kits son cientos y todas libres: van sin lo que tienen por defecto (el cliente
        // calcula el coste con n y el acabado), para que el mensaje no pese el triple.
        piezas: [...catalogo.values()].map((e) => (e.kit === 'vivienda'
            ? Object.assign({}, e, { coste: costeDe(e, 'piedra') })
            : { id: e.id, nombre: e.nombre, ranura: e.ranura, kit: e.kit, ancho: e.ancho, fondo: e.fondo, alto: e.alto, elevacion: e.elevacion, n: e.n })),
    };
}


/** Lo que cuesta una pieza con ese acabado: [{nombre, clases, n}]. */
function costeDe(e, acab) {
    const a = acabado(acab) || acabados.piedra;
    const out = [{ nombre: a.nombre, clases: a.clases.slice(), n: Math.max(1, Math.round(e.n * (a.factor || 1))) }];
    if (e.vidrio > 0) out.push({ nombre: 'Vidrio', clases: vidrio.slice(), n: e.vidrio });
    return out;
}


// ------------------------------------------------------------
//  Geometria de una pieza
// ------------------------------------------------------------

const r3 = (v) => Math.round(v * 1000) / 1000;
const entero = (v) => Number.isInteger(v);

function normalizaGiro(g) {
    const t = Math.PI * 2;
    let r = g % t;
    if (r < 0) r += t;
    return r3(r);
}

// Giros de las piezas de rejilla: a cuartos de vuelta.
function cuarto(g) {
    return ((Math.round(g / (Math.PI / 2)) % 4) + 4) % 4;
}

// Hacia donde mira el frente (-z local) de una pieza girada `g` cuartos de
// vuelta alrededor de la vertical (como Godot): [di, dj] de una celda.
function delante(g) {
    return [[0, -1], [-1, 0], [0, 1], [1, 0]][((g % 4) + 4) % 4];
}

/** Las celdas (i, j) que ocupa una pieza de volumen. */
function celdasDe(p, e) {
    const out = [[p.i, p.j]];
    if (e && e.celdas > 1) {
        const [di, dj] = delante(p.giro || 0);
        out.push([p.i + di, p.j + dj]);
    }
    return out;
}

/**
 * Centro, rectangulo en planta y tramo de altura de una pieza. Las de
 * rejilla se calculan de su ranura, las libres de lo que guardan.
 */
function forma(p, e, g = 0) {
    let cx, cz, giro, base;
    if (p.r === 'l') {
        cx = p.x; cz = p.z; giro = p.giro; base = p.p * ALTO;
    } else {
        base = p.p * ALTO;
        if (p.r === 'bx') { cx = (p.i + 0.5) * CELDA; cz = p.j * CELDA; giro = Math.PI / 2; }
        else if (p.r === 'bz') { cx = p.i * CELDA; cz = (p.j + 0.5) * CELDA; giro = 0; }
        // Las de rejilla guardan el giro en cuartos de vuelta (0..3).
        else { cx = p.i * CELDA; cz = p.j * CELDA; giro = (p.giro || 0) * Math.PI / 2; }
    }
    let fondo = e.fondo;
    let rx = cx, rz = cz;
    if (p.r === 'v' && e.celdas > 1) {
        // El rectangulo cubre las dos celdas: su centro, media celda por delante.
        const [di, dj] = delante(p.giro || 0);
        rx += di * CELDA / 2; rz += dj * CELDA / 2;
        fondo = e.fondo * e.celdas;
    }
    // Con la rejilla girada (`g`), todo pasa a coordenadas de la casa.
    if (g) {
        [cx, cz] = aCasa(cx, cz, g);
        [rx, rz] = aCasa(rx, rz, g);
        giro += g;
    }
    const rect = Deco.huella({ ancho: e.ancho, fondo, montaje: 'suelo' }, rx, rz, giro);
    // Un suelo tiene su cara de arriba en el nivel y el grosor por debajo.
    const tramo = (p.r === 'c' && e.pisable) ? [base - GROSOR_SUELO, base] : [base + e.elevacion, base + e.alto];
    return { cx, cz, rect, tramo };
}

// ------------------------------------------------------------
//  Rejilla girada
// ------------------------------------------------------------

/** El giro de la rejilla de la obra de esta casa (rad). */
function rejillaDe(casa) {
    const g = Number(casa && casa.rejilla);
    return Number.isFinite(g) ? g : 0;
}

// De la rejilla a la casa (como Basis(UP, g) de Godot y Deco.huella) y al reves.
function aCasa(x, z, g) {
    if (!g) return [x, z];
    const c = Math.cos(g), s = Math.sin(g);
    return [x * c + z * s, -x * s + z * c];
}
function aRejilla(x, z, g) {
    if (!g) return [x, z];
    const c = Math.cos(g), s = Math.sin(g);
    return [x * c - z * s, x * s + z * c];
}

const seCruzan = (a, b) => a[1] > b[0] + 1e-6 && b[1] > a[0] + 1e-6;


// ------------------------------------------------------------
//  Apoyo
// ------------------------------------------------------------

function clave(r, i, j, p) { return r + ':' + i + ':' + j + ':' + p; }

function indice(piezas) {
    const m = new Map();
    for (const p of piezas) {
        if (p.r === 'l') continue;
        if (p.r === 'v') for (const [i, j] of celdasDe(p, deCatalogo(p.tipo))) m.set(clave('v', i, j, p.p), p);
        else m.set(clave(p.r, p.i, p.j, p.p), p);
    }
    return m;
}

function sostiene(ix, k) {
    const p = ix.get(k);
    if (!p) return false;
    const e = deCatalogo(p.tipo);
    return !!(e && e.sostiene);
}

function pisable(ix, i, j, n) {
    const p = ix.get(clave('c', i, j, n));
    if (!p) return false;
    const e = deCatalogo(p.tipo);
    return !!(e && e.pisable);
}

/** La celda (i, j) del nivel n tiene algo justo debajo que la aguante. */
function apoyoDirecto(ix, i, j, n) {
    const q = n - 1;
    return sostiene(ix, clave('bx', i, j, q)) || sostiene(ix, clave('bx', i - 1, j, q))
        || sostiene(ix, clave('bz', i, j, q)) || sostiene(ix, clave('bz', i, j - 1, q))
        || sostiene(ix, clave('v', i, j, q));
}

/**
 * Las celdas del nivel n que se aguantan: las de apoyo directo y, por los
 * suelos vecinos, hasta VOLADIZO celdas mas alla. Devuelve un Set de 'i:j'.
 */
function celdasFirmes(ix, piezas, n) {
    const firmes = new Map();
    const cola = [];
    const deNivel = piezas.filter((p) => p.r === 'c' && p.p === n);
    for (const p of deNivel) {
        if (n === 0 || apoyoDirecto(ix, p.i, p.j, n)) { firmes.set(p.i + ':' + p.j, 0); cola.push(p); }
    }
    const max = Ajustes.valor('obra_voladizo');
    while (cola.length) {
        const a = cola.shift();
        const d = firmes.get(a.i + ':' + a.j);
        if (d >= max) continue;
        // Solo un suelo que se pisa transmite: un tejado no es una losa.
        const ea = deCatalogo(a.tipo);
        if (!ea || !ea.pisable) continue;
        for (const [di, dj] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
            const k = (a.i + di) + ':' + (a.j + dj);
            if (firmes.has(k)) continue;
            const b = ix.get(clave('c', a.i + di, a.j + dj, n));
            if (!b) continue;
            firmes.set(k, d + 1);
            cola.push(b);
        }
    }
    return firmes;
}

/** La pieza `p` se aguanta con lo que hay en `piezas` (que puede incluirla). */
function seAguanta(p, piezas, ix = indice(piezas), firmesPorNivel = new Map()) {
    if (p.p === 0) return true;
    const firmes = (n) => {
        if (!firmesPorNivel.has(n)) firmesPorNivel.set(n, celdasFirmes(ix, piezas, n));
        return firmesPorNivel.get(n);
    };
    if (p.r === 'c') return firmes(p.p).has(p.i + ':' + p.j);
    if (p.r === 'v') return celdasDe(p, deCatalogo(p.tipo)).every(([i, j]) => pisable(ix, i, j, p.p));
    // Una pared se apoya en el suelo de un lado o del otro, o en la pared de debajo.
    if (p.r === 'bx') return pisable(ix, p.i, p.j, p.p) || pisable(ix, p.i + 1, p.j, p.p) || sostiene(ix, clave('bx', p.i, p.j, p.p - 1));
    if (p.r === 'bz') return pisable(ix, p.i, p.j, p.p) || pisable(ix, p.i, p.j + 1, p.p) || sostiene(ix, clave('bz', p.i, p.j, p.p - 1));
    // Libre: suelo bajo su centro.
    return pisable(ix, Math.round(p.x / CELDA), Math.round(p.z / CELDA), p.p);
}

/** Ids de las piezas que se quedarian en el aire. */
function sueltas(piezas) {
    const ix = indice(piezas);
    const cache = new Map();
    return piezas.filter((p) => !seAguanta(p, piezas, ix, cache)).map((p) => p.id);
}


// ------------------------------------------------------------
//  Validacion
// ------------------------------------------------------------

/**
 * Normaliza lo que propone el cliente en una pieza candidata, o da el motivo
 * por el que no vale. `d`: {tipo, acabado, i, j, p, giro} para las de
 * rejilla, {tipo, acabado, x, z, p, giro} para las libres.
 */
function candidata(d) {
    const e = deCatalogo(String(d.tipo || ''));
    if (!e) return { ok: false, motivo: 'pieza_desconocida' };
    const acab = String(d.acabado || 'piedra');
    if (!acabado(acab)) return { ok: false, motivo: 'acabado_desconocido' };
    const p = Number(d.p);
    if (!entero(p) || p < 0 || p >= Ajustes.valor('obra_pisos') + (e.ranura === 'celda' ? 1 : 0)) {
        return { ok: false, motivo: 'piso_invalido' };
    }
    const giro = d.giro === undefined ? 0 : Number(d.giro);
    if (!Number.isFinite(giro)) return { ok: false, motivo: 'posicion_invalida' };
    if (e.ranura === 'libre') {
        const x = Number(d.x), z = Number(d.z);
        if (!Number.isFinite(x) || !Number.isFinite(z)) return { ok: false, motivo: 'posicion_invalida' };
        return { ok: true, e, pieza: { tipo: e.id, acabado: acab, r: 'l', x: r3(x), z: r3(z), p, giro: normalizaGiro(giro) } };
    }
    const i = Number(d.i), j = Number(d.j);
    if (!entero(i) || !entero(j) || Math.abs(i) > 20 || Math.abs(j) > 20) return { ok: false, motivo: 'posicion_invalida' };
    let r;
    if (e.ranura === 'celda') r = 'c';
    else if (e.ranura === 'volumen') r = 'v';
    else {
        r = d.lado === 'x' ? 'bx' : (d.lado === 'z' ? 'bz' : '');
        if (!r) return { ok: false, motivo: 'posicion_invalida' };
    }
    // De rejilla, en cuartos de vuelta (llega en radianes). Las de borde solo tienen
    // dos caras: 0 o 2.
    const g = cuarto(giro);
    return { ok: true, e, pieza: { tipo: e.id, acabado: acab, r, i, j, p, giro: r[0] === 'b' ? (g % 2) * 2 : g } };
}

/**
 * Puede ir `pieza` (ya normalizada) en esta casa? `excluyeId`: la que se
 * esta moviendo. Devuelve {ok} o {ok:false, motivo, con}.
 */
function valida(casa, pieza, excluyeId = '') {
    const e = deCatalogo(pieza.tipo);
    if (!e) return { ok: false, motivo: 'pieza_desconocida' };
    const piezas = (casa.piezas || []).filter((o) => o.id !== excluyeId);
    const G = rejillaDe(casa);
    const f = forma(pieza, e, G);

    // Dentro de la zona plana.
    const radio = (casa.platformRadius || Viviendas.PLATFORM_RADIUS) - MARGEN_PARCELA;
    if (!Deco.esquinas(f.rect).every(([x, z]) => Math.hypot(x, z) <= radio + 1e-6)) {
        return { ok: false, motivo: 'fuera_de_parcela' };
    }

    // Una ranura, una pieza; y una escalera no tiene techo encima.
    if (pieza.r !== 'l') {
        const ix = indice(piezas);
        const celdas = pieza.r === 'v' ? celdasDe(pieza, e) : [[pieza.i, pieza.j]];
        for (const [i, j] of celdas) {
            const ya = ix.get(clave(pieza.r, i, j, pieza.p));
            if (ya) return { ok: false, motivo: 'ocupado', con: ya.id };
        }
        if (pieza.r === 'c' && pieza.p > 0) {
            const esc = ix.get(clave('v', pieza.i, pieza.j, pieza.p - 1));
            if (esc && esc.tipo === 'escalera') return { ok: false, motivo: 'hueco_de_escalera', con: esc.id };
        }
        if (pieza.r === 'v' && pieza.tipo === 'escalera') {
            for (const [i, j] of celdas) {
                const arriba = ix.get(clave('c', i, j, pieza.p + 1));
                if (arriba) return { ok: false, motivo: 'hueco_de_escalera', con: arriba.id };
            }
        }
    }

    // La casa hecha, la puerta y el almacen de cajas.
    const conCasa = (casa.estilo || Viviendas.ESTILO_DEFECTO) !== 'obra';
    const aRas = f.tramo[0] < 0.5;
    // Lo que va a ras o por debajo (un suelo, una losa suelta) se pisa: no tapa la puerta.
    const plana = (pieza.r === 'c' && e.pisable) || f.tramo[1] <= pieza.p * ALTO + 0.05;
    if (conCasa && Deco.seSolapan(f.rect, Deco.huellaDeLaCasa(), 0)) return { ok: false, motivo: 'casa' };
    if (conCasa && aRas && !plana && Deco.seSolapan(f.rect, Deco.zonaDePuerta(), 0)) {
        return { ok: false, motivo: 'puerta' };
    }
    if (aRas && Deco.seSolapan(f.rect, Deco.zonaDeAlmacen(), 0)) return { ok: false, motivo: 'almacen' };

    // Los muebles, en cualquier piso (su `y` es absoluta). Solo no cuenta la losa del
    // piso 0, que va enterrada a ras del terreno.
    if (!(pieza.r === 'c' && e.pisable && pieza.p === 0)) {
        for (const o of (casa.objetos || [])) {
            const eo = Deco.deCatalogo(o.tipo);
            if (!eo || eo.montaje === 'pared') continue;
            // La losa de la que cuelga una lampara no choca con ella.
            if (eo.montaje === 'techo' && pieza.r === 'c' && e.pisable && pieza.p === Deco.pisoDe(o) + 1) continue;
            // Ni el suelo que pisa.
            if (pieza.r === 'c' && e.pisable && pieza.p === Deco.pisoDe(o)) continue;
            const b = Number.isFinite(o.y) ? o.y : 0;
            if (!seCruzan(f.tramo, [b + eo.elevacion, b + eo.alto])) continue;
            if (Deco.seSolapan(f.rect, Deco.huella(eo, o.x, o.z, o.giro), -MARGEN)) return { ok: false, motivo: 'mueble', con: o.id };
        }
    }

    // Lo libre choca por caja con todo lo que no sea suelo; lo de rejilla, con
    // lo libre (entre ellas ya se reparten las ranuras).
    for (const o of piezas) {
        if (pieza.r !== 'l' && o.r !== 'l') continue;
        const eo = deCatalogo(o.tipo);
        if (!eo) continue;
        if ((o.r === 'c' && eo.pisable) || (pieza.r === 'c' && e.pisable)) continue;
        const fo = forma(o, eo, G);
        if (!seCruzan(f.tramo, fo.tramo)) continue;
        if (Deco.seSolapan(f.rect, fo.rect, -MARGEN)) return { ok: false, motivo: 'ocupado', con: o.id };
    }

    if (!seAguanta(pieza, piezas.concat([pieza]))) return { ok: false, motivo: 'sin_apoyo' };
    return { ok: true };
}


// ------------------------------------------------------------
//  Material
// ------------------------------------------------------------

/**
 * Elige de donde sale cada ranura del coste, sin sacar nada: la clase con
 * mas existencias que llegue. `fuente`: {cantidades, lotes}.
 */
function planPago(coste, cantidades) {
    const plan = [];
    const usado = {};
    for (const r of coste) {
        const ops = r.clases.filter((c) => Math.floor(cantidades[c] || 0) - (usado[c] || 0) >= r.n)
            .sort((a, b) => (cantidades[b] || 0) - (cantidades[a] || 0));
        if (!ops.length) return { ok: false, motivo: 'faltan_materiales', falta: r.nombre, n: r.n, clases: r.clases };
        usado[ops[0]] = (usado[ops[0]] || 0) + r.n;
        plan.push({ clase: ops[0], n: r.n });
    }
    return { ok: true, plan };
}

/**
 * Cobra la pieza: del almacen si `ship` es el dueño, de la bodega si es un
 * invitado. `orden` dice que lote se gasta primero ('mejor' o 'peor').
 * Devuelve {ok, mat:[{c, id, n}], cal} o el motivo, sin tocar nada si falla.
 */
function cobra(casa, ship, coste, orden = 'mejor') {
    const dueno = casa.ownerToken === ship.token;
    const cantidades = dueno ? (casa.almacen || {}) : (ship.cargoHold || {});
    const pp = planPago(coste, cantidades);
    if (!pp.ok) return Object.assign(pp, { de: dueno ? 'almacen' : 'bodega' });
    const mat = [];
    const partesTodas = [];
    for (const { clase, n } of pp.plan) {
        let partes;
        if (dueno) {
            Almacen.lotesDe(casa);
            partes = Lotes.quita(casa.lotes, clase, n, orden);
            casa.almacen[clase] = Math.max(0, (casa.almacen[clase] || 0) - n);
            if (casa.almacen[clase] <= 0) delete casa.almacen[clase];
        } else {
            partes = Lotes.sacaDeNave(ship, clase, n, orden);
        }
        for (const p of partes) { mat.push({ c: clase, id: p.id, n: p.n }); partesTodas.push(p); }
    }
    const cal = r3(Math.min(1, (Lotes.mezcla(partesTodas).pur || 0) / 1000));
    return { ok: true, mat, cal };
}

/** Devuelve al almacen de la casa la parte de una pieza que se desmonta. */
function devuelve(casa, pieza) {
    const f = Ajustes.valor('obra_devolucion');
    Almacen.lotesDe(casa);
    let hueco = Almacen.capacidad(casa) - Almacen.total(casa);
    const vuelto = {};
    for (const m of (pieza.mat || [])) {
        const n = Math.min(Math.floor((m.n || 0) * f), Math.max(0, hueco));
        if (n <= 0) continue;
        hueco -= n;
        casa.almacen[m.c] = (casa.almacen[m.c] || 0) + n;
        Lotes.pon(casa.lotes, m.c, [{ id: m.id || Lotes.COMUN, n }]);
        vuelto[m.c] = (vuelto[m.c] || 0) + n;
    }
    return vuelto;
}


// ------------------------------------------------------------
//  Permisos y llaves
// ------------------------------------------------------------

function tieneLlave(casa, token) {
    return !!token && (casa.llaves || []).some((l) => l.token === token);
}

/** Dueño o con llave, a pie y cerca: como amueblar, pero con invitados. */
function puedeConstruir(ship, casa, planeta) {
    if (!casa || !ship || !ship.token) return { ok: false, motivo: 'sin_sesion' };
    if (casa.ownerToken !== ship.token && !tieneLlave(casa, ship.token)) return { ok: false, motivo: 'sin_llave' };
    if (process.env.NAVES_DECO_SIN_CERCANIA === '1') return { ok: true };
    if (!ship.isOnFoot) return { ok: false, motivo: 'no_estas_a_pie' };
    if (!planeta) return { ok: false, motivo: 'no_es_un_planeta' };
    const cx = planeta.x + casa.nx * casa.deckRadius;
    const cy = planeta.y + casa.ny * casa.deckRadius;
    const cz = planeta.z + casa.nz * casa.deckRadius;
    const d = Math.hypot((ship.footX || 0) - cx, (ship.footY || 0) - cy, (ship.footZ || 0) - cz);
    if (!(d <= Ajustes.valor('deco_alcance'))) return { ok: false, motivo: 'estas_lejos' };
    return { ok: true };
}

const MAX_LLAVES = 24;

/** Da llave a [{token, nombre}]. Solo el dueño, y nunca a si mismo. */
function daLlaves(casa, ship, quienes) {
    if (!casa || !ship || casa.ownerToken !== ship.token) return { ok: false, motivo: 'no_es_tuya' };
    if (!casa.llaves) casa.llaves = [];
    let n = 0;
    for (const q of (Array.isArray(quienes) ? quienes : [])) {
        if (!q || typeof q.token !== 'string' || !q.token || q.token === casa.ownerToken || tieneLlave(casa, q.token)) continue;
        if (casa.llaves.length >= MAX_LLAVES) return { ok: false, motivo: 'demasiadas_llaves', dadas: n };
        casa.llaves.push({ token: q.token, nombre: String(q.nombre || '').slice(0, 40) });
        n++;
    }
    if (n) Viviendas.guarda();
    return { ok: true, dadas: n };
}

/** Quita la llave por nombre (el cliente no conoce tokens ajenos). */
function quitaLlave(casa, ship, nombre) {
    if (!casa || !ship || casa.ownerToken !== ship.token) return { ok: false, motivo: 'no_es_tuya' };
    const antes = (casa.llaves || []).length;
    casa.llaves = (casa.llaves || []).filter((l) => l.nombre !== nombre);
    if (casa.llaves.length === antes) return { ok: false, motivo: 'no_tiene_llave' };
    Viviendas.guarda();
    return { ok: true };
}


// ------------------------------------------------------------
//  Operaciones
// ------------------------------------------------------------

function nuevoId(casa) {
    casa.seqObra = (casa.seqObra || 0) + 1;
    return 'o' + casa.seqObra.toString(36);
}

/** Lo que se manda por la red de una pieza: sin el desglose de lotes. */
function publica(p) {
    const o = { id: p.id, tipo: p.tipo, acabado: p.acabado, r: p.r, p: p.p, giro: p.giro };
    if (p.r === 'l') { o.x = p.x; o.z = p.z; } else { o.i = p.i; o.j = p.j; }
    if (p.cal > 0) o.cal = p.cal;
    return o;
}

/** Valida, cobra y pone. `d` como en candidata(); `orden` el lote a gastar. */
function coloca(casa, ship, d, orden) {
    if (!casa.piezas) casa.piezas = [];
    if (casa.piezas.length >= Ajustes.valor('obra_max_piezas')) return { ok: false, motivo: 'obra_llena' };
    const c = candidata(d);
    if (!c.ok) return c;
    const v = valida(casa, c.pieza);
    if (!v.ok) return v;
    const pago = cobra(casa, ship, costeDe(c.e, c.pieza.acabado), orden === 'peor' ? 'peor' : 'mejor');
    if (!pago.ok) return pago;
    const pieza = Object.assign({ id: nuevoId(casa) }, c.pieza, { cal: pago.cal, mat: pago.mat, por: ship.name || '' });
    casa.piezas.push(pieza);
    Viviendas.guarda();
    return { ok: true, pieza };
}

/** Solo las libres se mueven; las de rejilla se quitan y se ponen. */
function mueve(casa, id, d) {
    const pieza = (casa.piezas || []).find((p) => p.id === id);
    if (!pieza) return { ok: false, motivo: 'no_existe' };
    if (pieza.r !== 'l') return { ok: false, motivo: 'no_se_mueve' };
    const c = candidata(Object.assign({}, d, { tipo: pieza.tipo, acabado: pieza.acabado }));
    if (!c.ok) return c;
    const v = valida(casa, c.pieza, id);
    if (!v.ok) return v;
    pieza.x = c.pieza.x; pieza.z = c.pieza.z; pieza.p = c.pieza.p; pieza.giro = c.pieza.giro;
    Viviendas.guarda();
    return { ok: true, pieza };
}

/**
 * El primer mueble que dejaria de valer con estas piezas (se quedaria sin suelo
 * debajo, o lo de dentro sin techo encima), o ''. Solo se miran los de arriba y,
 * en la parcela vacia, todos: en una casa hecha los de abajo no dependen de la obra.
 */
function muebleQueCae(casa, piezas) {
    const otra = Object.assign({}, casa, { piezas });
    for (const o of (casa.objetos || [])) {
        if (!(Deco.pisoDe(o) > 0 || casa.estilo === 'obra')) continue;
        const v = Deco.valida(otra, o.tipo, o.x, o.z, o.giro, o.id, Deco.pisoDe(o));
        if (!v.ok || Math.abs(v.y - (Number.isFinite(o.y) ? o.y : 0)) > 1e-3) return o.id;
    }
    return '';
}

/** Quita una pieza si no deja nada en el aire, y devuelve parte del material. */
function quita(casa, id) {
    const i = (casa.piezas || []).findIndex((p) => p.id === id);
    if (i < 0) return { ok: false, motivo: 'no_existe' };
    const resto = casa.piezas.filter((p) => p.id !== id);
    const caen = sueltas(resto);
    if (caen.length) return { ok: false, motivo: 'sostiene', con: caen[0] };
    const mueble = muebleQueCae(casa, resto);
    if (mueble) return { ok: false, motivo: 'mueble_encima', con: mueble };
    const [pieza] = casa.piezas.splice(i, 1);
    const vuelto = devuelve(casa, pieza);
    Viviendas.guarda();
    return { ok: true, pieza, vuelto };
}

/**
 * Gira la rejilla de la obra a `g` radianes. Solo el dueño. Con obra puesta, solo
 * si cada pieza sigue valiendo en su sitio nuevo y ningun mueble se queda sin suelo,
 * sin techo o atravesado.
 */
function giraRejilla(casa, ship, g) {
    if (!casa || !ship || casa.ownerToken !== ship.token) return { ok: false, motivo: 'no_es_tuya' };
    g = Number(g);
    if (!Number.isFinite(g)) return { ok: false, motivo: 'posicion_invalida' };
    g = normalizaGiro(g);
    const antes = rejillaDe(casa);
    casa.rejilla = g;
    for (const p of (casa.piezas || [])) {
        const v = valida(casa, p, p.id);
        if (!v.ok) { casa.rejilla = antes; return { ok: false, motivo: v.motivo, con: v.con || p.id }; }
    }
    const mueble = muebleQueCae(casa, casa.piezas || []);
    if (mueble) { casa.rejilla = antes; return { ok: false, motivo: 'mueble', con: mueble }; }
    if (!g) delete casa.rejilla;
    Viviendas.guarda();
    return { ok: true, rejilla: g };
}

/**
 * Desmonta toda la obra de arriba abajo, devolviendo material al almacen
 * hasta donde quepa. Para derribar la casa, que exige no tener obra.
 */
function desmontaTodo(casa) {
    const mueble = muebleQueCae(casa, []);
    if (mueble) return { ok: false, motivo: 'mueble_encima', con: mueble };
    const piezas = (casa.piezas || []).slice()
        .sort((a, b) => (b.p - a.p) || ((a.r === 'c') - (b.r === 'c')));
    const vuelto = {};
    for (const p of piezas) {
        for (const [c, n] of Object.entries(devuelve(casa, p))) vuelto[c] = (vuelto[c] || 0) + n;
    }
    const ids = piezas.map((p) => p.id);
    casa.piezas = [];
    Viviendas.guarda();
    return { ok: true, ids, vuelto };
}

/**
 * La obra vista desde los muebles (decoracion.js). `cubierto(x, z)`: hay techo
 * levantado sobre ese punto de la planta baja (una pieza de celda en el nivel 1).
 * `choca(rect, tramo)`: la pieza de obra (no un suelo) con la que chocaria una
 * caja, o ''.
 */
function cubierto(casa, x, z, n = 1) {
    [x, z] = aRejilla(x, z, rejillaDe(casa));
    const i = Math.round(x / CELDA), j = Math.round(z / CELDA);
    return (casa.piezas || []).some((p) => p.r === 'c' && p.p === n && p.i === i && p.j === j);
}

/** Hay un suelo que se pisa en el nivel n bajo ese punto (para los muebles de arriba). */
function pisa(casa, x, z, n) {
    [x, z] = aRejilla(x, z, rejillaDe(casa));
    const i = Math.round(x / CELDA), j = Math.round(z / CELDA);
    return (casa.piezas || []).some((p) => {
        if (p.r !== 'c' || p.p !== n || p.i !== i || p.j !== j) return false;
        const e = deCatalogo(p.tipo);
        return !!(e && e.pisable);
    });
}

// Las losas de arriba tambien son solidas (un arbol alto del jardin no puede asomar por
// el suelo de una terraza); solo no cuentan la del piso 0, enterrada, la del piso del
// mueble (la pisa, aunque sus patas bajen unos milimetros) y la del nivel `cuelgaDe`,
// de la que cuelga una lampara de techo.
function choca(casa, rect, tramo, holgura = -MARGEN, cuelgaDe = -1, piso = 0) {
    for (const p of (casa.piezas || [])) {
        const e = deCatalogo(p.tipo);
        if (!e || (p.r === 'c' && e.pisable && (p.p === 0 || p.p === cuelgaDe || p.p === piso))) continue;
        const f = forma(p, e, rejillaDe(casa));
        if (!seCruzan(tramo, f.tramo)) continue;
        if (Deco.seSolapan(rect, f.rect, holgura)) return p.id;
    }
    return '';
}

/** Alguna pieza pisa la caja de la casa hecha (para cambiar de estilo). */
function estorbaACasa(casa) {
    for (const p of (casa.piezas || [])) {
        const e = deCatalogo(p.tipo);
        if (e && Deco.seSolapan(forma(p, e, rejillaDe(casa)).rect, Deco.huellaDeLaCasa(), 0)) return p.id;
    }
    return '';
}


module.exports = {
    delante, celdasDe, rejillaDe, aCasa, aRejilla, giraRejilla,
    CELDA, ALTO, GROSOR_PARED, GROSOR_SUELO, MAX_PIEZAS, PISOS, VOLADIZO, DEVOLUCION, RANURAS, MAX_LLAVES,
    cargaCatalogo, deCatalogo, acabado, catalogoParaCliente, costeDe,
    candidata, valida, forma, seAguanta, sueltas, planPago, cobra, devuelve,
    tieneLlave, puedeConstruir, daLlaves, quitaLlave,
    publica, coloca, mueve, quita, desmontaTodo, estorbaACasa, cubierto, pisa, choca, muebleQueCae,
};
