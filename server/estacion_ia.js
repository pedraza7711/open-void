'use strict';

// ============================================================
//  ENEMIGOS DE LAS ESTACIONES ABANDONADAS
//
//  Los que viven dentro (estaciones.js los coloca en el plano, `enemigos`)
//  y lo que hacen, simulado en el SERVIDOR a 10 Hz y solo en estaciones con
//  alguien dentro: una estacion vacia se queda congelada hasta que vuelve
//  alguien.
//
//  Sin malla de navegacion: la estacion es una rejilla de celdas unidas por
//  puertas, asi que una ruta es la lista de celdas (BFS) y dentro de cada
//  una se va en linea recta de puerta a puerta, rodeando el mueble del
//  centro de la sala si lo hay. Lo que se ve y lo que tapa un disparo sale
//  de la misma colision de cajas que pisan los clientes (Estaciones.solidos).
//
//  Estados:
//    reposo    quieto un rato, mirando alrededor
//    patrulla  va a otra sala cercana
//    alerta    oyo un disparo o perdio de vista a alguien: va a donde fue
//    ataque    ve a alguien y pelea: maniobra (a los lados, agachado,
//              plantado, avanza o rodea por otra puerta) y dispara con la
//              punteria que se afina (combate_ia.js)
//    cubrirse  suprimido, recargando o malherido: se va a una celda de al
//              lado sin linea de tiro y se agacha alli un momento
//
//  Este modulo no manda mensajes: `tick` devuelve los disparos y el daño
//  y server.js los reparte, igual que hace con los disparos de los pilotos.
// ============================================================

const Estaciones = require('./estaciones.js');
const Ajustes = require('./ajustes');
const Armas = require('./armas_mano.js');
const Objetos = require('./objetos.js');
const CIA = require('./combate_ia.js');

const SALUD = 60;
const MULT_SALUD = { 1: 1.0, 2: 1.3, 3: 1.7 };
const PUNTERIA = { 1: 0.55, 2: 0.68, 3: 0.8 };
// Lo que quita cada tiro enemigo, sobre el daño del arma. En una estacion
// de nivel 1, dos enemigos a la vez tumbaban a un piloto en cuatro
// segundos: no daba tiempo ni a entender de donde venian los tiros.
const DANO = { 1: 0.5, 2: 0.7, 3: 0.9 };
// Un poco mas lentos que un piloto: los enemigos no pueden disparar a la
// cadencia exacta del arma o una sala con tres seria una trituradora.
const FRENO_CADENCIA = 1.4;
// Y nunca mas de un tiro cada tanto, aunque lleven un rifle automatico: una
// rafaga entera de enemigo no da tiempo a nada.
const MIN_ENTRE_DISPAROS_MS = 380;
// Lo que tarda en apretar el gatillo desde que te ve: sin esto, doblar una
// esquina era recibir el tiro en el mismo instante.
const REACCION_MS = 600;
const VISTA = 22;
const COS_CAMPO = Math.cos(70 * Math.PI / 180);
const OIDO = 5;
const OIDO_DISPARO = 16;
const VEL_PATRULLA = 1.6;
const VEL_COMBATE = 3.0;
const DIST_CERCA = 5;
const DIST_LEJOS = 12;
const CUBRIRSE_BAJO = 0.35;
const OLVIDA_S = 7;

const DX = [0, 1, 0, -1];
const DZ = [-1, 0, 1, 0];


// ------------------------------------------------------------
//  Rejilla y rutas
// ------------------------------------------------------------

function mapa(inst) {
    if (inst._mapa) return inst._mapa;
    const porClave = new Map();
    for (const c of inst.desc.celdas) porClave.set(c.x + ',' + c.z, c);
    inst._mapa = porClave;
    return porClave;
}

function celdaEn(inst, x, z) {
    const C = Estaciones.CELDA;
    return mapa(inst).get(Math.round(x / C) + ',' + Math.round(z / C)) || null;
}

/** Celdas de `a` a `b` por las puertas (incluidas las dos), o null. */
function celdasEntre(inst, a, b) {
    if (!a || !b) return null;
    const m = mapa(inst);
    const previa = new Map([[a.i, null]]);
    const cola = [a];
    while (cola.length > 0) {
        const c = cola.shift();
        if (c.i === b.i) break;
        for (let s = 0; s < 4; s++) {
            if (!c.puertas[s]) continue;
            const v = m.get((c.x + DX[s]) + ',' + (c.z + DZ[s]));
            // Por una puerta con tarjeta cerrada no pasan ni ellos.
            if (v && !previa.has(v.i) && !Estaciones.cerradaEntre(inst, c.i, v.i)) { previa.set(v.i, c); cola.push(v); }
        }
    }
    if (!previa.has(b.i)) return null;
    const out = [];
    for (let c = b; c; c = previa.get(c.i)) out.unshift(c);
    return out;
}

// Si un cuerpo puede ir en linea recta de p a q sin chocar: a la altura de
// la rodilla y de la cintura, que es lo que para los muebles bajos y altos.
function libre(inst, p, q) {
    // Las correderas no cuentan: se abren al llegar a ellas.
    return Estaciones.aLaVista(inst, { x: p.x, y: 0.5, z: p.z }, { x: q.x, y: 0.5, z: q.z }, null, true)
        && Estaciones.aLaVista(inst, { x: p.x, y: 1.2, z: p.z }, { x: q.x, y: 1.2, z: q.z }, null, true);
}

// Puntos para rodear un mueble, relativos al centro de la celda: las
// diagonales (que el kit deja libres), los brazos de la cruz a dos alturas y
// junto a las paredes.
const RODEOS = [[1.9, 1.9], [1.9, -1.9], [-1.9, 1.9], [-1.9, -1.9],
    [0, 2.28], [0, -2.28], [2.28, 0], [-2.28, 0],
    [0, 2.95], [0, -2.95], [2.95, 0], [-2.95, 0]];

/**
 * Los puntos por los que pasar de `desde` a `hasta` (coordenadas de la
 * estacion): el centro de cada puerta, y un rodeo por una esquina de la
 * sala cuando el mueble del centro tapa el paso.
 */
function ruta(inst, desde, hasta) {
    const cs = celdasEntre(inst, celdaEn(inst, desde.x, desde.z), celdaEn(inst, hasta.x, hasta.z));
    if (!cs) return [];
    const C = Estaciones.CELDA;
    const puntos = [];
    for (let k = 0; k + 1 < cs.length; k++) {
        puntos.push({ x: (cs[k].x + cs[k + 1].x) * C / 2, z: (cs[k].z + cs[k + 1].z) * C / 2, celda: cs[k] });
    }
    puntos.push({ x: hasta.x, z: hasta.z, celda: cs[cs.length - 1] });
    const out = [];
    let antes = desde;
    for (const p of puntos) {
        if (!libre(inst, antes, p)) {
            const c = celdaEn(inst, (antes.x + p.x) / 2, (antes.z + p.z) / 2) || p.celda;
            const puntos = RODEOS.map(([ox, oz]) => ({ x: c.x * C + ox, z: c.z * C + oz }));
            const largo = (...q) => q.reduce((s, r, k) => s + (k ? Math.hypot(r.x - q[k - 1].x, r.z - q[k - 1].z) : 0), 0);
            // Un punto de rodeo; si ninguno vale (la sala de mando: mesa en el
            // centro y consolas en las diagonales), dos seguidos.
            let mejor = null;
            for (const r of puntos) {
                if (!libre(inst, antes, r) || !libre(inst, r, p)) continue;
                const l = largo(antes, r, p);
                if (!mejor || l < mejor.l) mejor = { pasos: [r], l };
            }
            if (!mejor) {
                const desdeAqui = puntos.filter((r) => libre(inst, antes, r));
                const hastaAlli = puntos.filter((r) => libre(inst, r, p));
                for (const r1 of desdeAqui) {
                    for (const r2 of hastaAlli) {
                        if (r1 === r2 || !libre(inst, r1, r2)) continue;
                        const l = largo(antes, r1, r2, p);
                        if (!mejor || l < mejor.l) mejor = { pasos: [r1, r2], l };
                    }
                }
            }
            if (mejor) for (const r of mejor.pasos) out.push({ x: r.x, z: r.z });
        }
        out.push({ x: p.x, z: p.z });
        antes = p;
    }
    return out;
}


// ------------------------------------------------------------
//  Los enemigos de una instancia
// ------------------------------------------------------------

/** Pone en pie a los que siguen vivos segun el evento (la primera vez). */
function prepara(inst) {
    if (inst.enemigos) return inst.enemigos;
    const muertos = new Set(Array.isArray(inst.ev.enemigosMuertos) ? inst.ev.enemigosMuertos : []);
    const nivel = inst.desc.nivel;
    inst.enemigos = new Map();
    for (const e of inst.desc.enemigos || []) {
        if (muertos.has(e.id)) continue;
        // `vida`: el comandante de una base aguanta varias veces mas.
        const max = Math.round(Ajustes.valor('est_enemigo_salud') * (MULT_SALUD[nivel] || 1) * (e.vida || 1));
        inst.enemigos.set(e.id, Object.assign(CIA.estadoInicial(), {
            id: e.id, nombre: e.nombre, atuendo: e.atuendo, arma: e.arma, jefe: !!e.jefe,
            x: e.px, z: e.pz, hx: 0, hz: 1,
            salud: max, max,
            estado: 'reposo', hasta: 0, ruta: [], objetivo: null, ultimaPos: null, tVisto: 0,
            ultimoDisparo: 0, disparos: 0, recargaHasta: 0, cubierto: false, moviendo: false, agachado: false,
            lado: null, ancla: { x: e.px, z: e.pz },
        }));
    }
    return inst.enemigos;
}

function vivos(inst) {
    return Array.from(prepara(inst).values()).filter((e) => e.salud > 0);
}

/** Lo que se manda a los de dentro, en s_estacion_estado. */
function paraCliente(inst) {
    return vivos(inst).map((e) => ({
        id: e.id, nombre: e.nombre, atuendo: e.atuendo,
        arma: (Armas.ARMAS[e.arma] || {}).modelo || '',
        x: Number(e.x.toFixed(2)), z: Number(e.z.toFixed(2)),
        hx: Number(e.hx.toFixed(3)), hz: Number(e.hz.toFixed(3)),
        salud: e.salud, max: e.max, estado: e.estado, agacha: e.agachado ? 1 : 0,
    }));
}

/**
 * Como blancos para un disparo: [{id: 'e:<id>', x, y, z, agacha}]. Con `t`
 * (ms), como estaban entonces (compensacion de latencia, Armas.enTiempo).
 */
function comoBlancos(inst, t) {
    const ahora = vivos(inst).map((e) => ({ id: 'e:' + e.id, x: e.x, y: 0, z: e.z, agacha: !!e.agachado }));
    return t == null ? ahora : Armas.enTiempo(inst._historia, t, ahora);
}

function ojos(e) {
    return { x: e.x, y: e.agachado ? Armas.OJOS_AGACHADO : Armas.OJOS, z: e.z };
}

// Si `e` ve a `j`: a la altura de la cara (agachado tras un mueble bajo, no).
function ve(inst, e, j) {
    return Estaciones.aLaVista(inst, ojos(e), { x: j.x, y: (j.y || 0) + (j.agacha ? 0.95 : 1.4), z: j.z });
}

function avisa(e, x, z, ahora) {
    if (e.estado === 'ataque') return;
    e.estado = 'alerta';
    e.ultimaPos = { x, z };
    e.tVisto = ahora;
    e.ruta = [];
}

/**
 * Un tiro de piloto que pasa de o a o + d*t: a los que les pasa cerca los
 * pone bajo fuego (se cubren, apuntan peor) y los avisa de donde viene.
 */
function cercano(inst, o, d, t, ahora) {
    const sienten = CIA.sienteTiro(vivos(inst), o, d, t, null, (e) => ({ x: e.x, y: e.agachado ? 0.7 : 1.15, z: e.z }));
    for (const e of sienten) avisa(e, o.x, o.z, ahora);
    return sienten.length;
}

function pendientes(inst) {
    if (!inst._gritos) inst._gritos = [];
    return inst._gritos;
}

/**
 * Un disparo en (x, z): lo oyen los que estan cerca, aunque haya pared de
 * por medio, y los que lo ven de mas lejos.
 */
function ruido(inst, x, z, ahora) {
    for (const e of vivos(inst)) {
        const d = Math.hypot(e.x - x, e.z - z);
        if (d < Ajustes.valor('est_enemigo_oido_disparo') * 0.6 || (d < Ajustes.valor('est_enemigo_oido_disparo') * 1.4 && ve(inst, e, { x, y: 0, z }))) avisa(e, x, z, ahora);
    }
}

/**
 * Le dan a un enemigo. Devuelve {muerto, bolsa} (la bolsa con lo que
 * suelta, si cae).
 */
function dana(inst, id, dano, desde, ahora, azar) {
    const e = prepara(inst).get(id);
    if (!e || e.salud <= 0) return { muerto: false };
    e.salud = Math.max(0, e.salud - dano);
    if (desde) {
        // Quien te dispara te ha visto: se da la vuelta y va a por el.
        e.estado = 'ataque';
        e.ultimaPos = { x: desde.x, z: desde.z };
        e.tVisto = ahora;
    }
    // Un balazo asusta mas que uno que pasa cerca.
    e.supresion = Math.min(1, (e.supresion || 0) + 0.45);
    if (e.salud > 0) {
        CIA.grita(inst, e, 'herido', ahora, pendientes(inst), azar || Math.random, 'e:');
        return { muerto: false, enemigo: e };
    }
    // Los que lo ven caer lo dicen.
    for (const otro of vivos(inst)) {
        if (otro === e || Math.hypot(otro.x - e.x, otro.z - e.z) > Ajustes.valor('est_enemigo_vista')) continue;
        if (!Estaciones.aLaVista(inst, ojos(otro), { x: e.x, y: 1.0, z: e.z })) continue;
        if (desde) avisa(otro, desde.x, desde.z, ahora);
        if (CIA.grita(inst, otro, 'hombre_abajo', ahora, pendientes(inst), azar || Math.random, 'e:')) break;
    }
    inst.ev.enemigosMuertos = (inst.ev.enemigosMuertos || []).concat([id]);
    const plano = (inst.desc.enemigos || []).find((q) => q.id === id) || {};
    const sitio = inst.desc.tema && inst.desc.tema.id === 'base_desierto' ? 'base' : 'estacion';
    const cosas = Objetos.tiraBotin(Objetos.tablaDe(plano.botin || 'comun', sitio), inst.desc.nivel, azar);
    // A veces tambien su arma (el jefe, siempre, y algo de valor).
    if (plano.jefe || azar() < 0.25) cosas.push({ id: e.arma, n: 1 });
    if (plano.jefe) cosas.push({ id: 'reliquia_militar', n: 1 }, { id: 'nucleo_datos', n: 2 });
    return {
        muerto: true, enemigo: e,
        bolsa: { id: 'b' + id + '_' + ahora.toString(36), px: Number(e.x.toFixed(2)), pz: Number(e.z.toFixed(2)),
            dueno: e.nombre, cosas },
    };
}


// ------------------------------------------------------------
//  Un paso de la simulacion
// ------------------------------------------------------------

function anda(inst, e, dt, vel) {
    while (e.ruta.length > 0) {
        const p = e.ruta[0];
        const dx = p.x - e.x;
        const dz = p.z - e.z;
        const d = Math.hypot(dx, dz);
        if (d < 0.15) {
            // Un punto de ruta (puerta, rodeo): desde aqui se sabe volver.
            if (!p.suelto) { e.ancla = { x: p.x, z: p.z }; e.migas = []; }
            e.ruta.shift();
            continue;
        }
        // Antes de echar a andar hacia un punto nuevo: si no se llega en
        // linea recta (salio de un rincon esquivando), primero desanda lo
        // andado hasta el ancla.
        if (!p.mirado) {
            p.mirado = true;
            if (!libre(inst, e, p)) {
                const v = vuelta(inst, e);
                if (v.length > 0) {
                    e.ruta.unshift(...v);
                    continue;
                }
            }
        }
        const paso = Math.min(d, vel * dt);
        mueve(e, dx / d * paso, dz / d * paso);
        e.hx = dx / d;
        e.hz = dz / d;
        return;
    }
}

// ------------------------------------------------------------
//  Volver a una ruta
//
//  ruta() sabe salir de las puertas, los centros y los rodeos de las salas.
//  En combate un enemigo acaba en cualquier parte (esquivando a los lados,
//  tras un mueble) y desde un rincon la primera recta de una ruta puede
//  cruzar un mueble. Cada uno lleva su ANCLA -el ultimo punto de ruta al que
//  llego- y las MIGAS de lo que ha andado desde alli: para volver a una ruta
//  desanda las migas (lo andado no cruza nada), atajando en cuanto ve el
//  ancla o una miga mas antigua en linea recta.
// ------------------------------------------------------------

const MIGA_CADA = 0.5;
const MIGAS_MAX = 80;

/** Mueve a `e` y apunta la miga si toca. */
function mueve(e, dx, dz) {
    e.x += dx;
    e.z += dz;
    e.moviendo = true;
    if (!e.migas) e.migas = [];
    const u = e.migas[e.migas.length - 1];
    if (!u || Math.hypot(e.x - u.x, e.z - u.z) >= MIGA_CADA) {
        e.migas.push({ x: e.x, z: e.z });
        if (e.migas.length > MIGAS_MAX) e.migas.shift();
    }
}

/** Los puntos para volver de donde esta `e` a su ancla, o [] si no hace falta o no se puede. */
function vuelta(inst, e) {
    if (!e.ancla || Math.hypot(e.ancla.x - e.x, e.ancla.z - e.z) < 0.15) return [];
    const destinos = [e.ancla].concat(e.migas || []);
    const out = [];
    let cur = { x: e.x, z: e.z };
    let desde = destinos.length;   // solo se mira hacia atras (lo mas antiguo primero)
    for (let paso = 0; paso < MIGAS_MAX + 2; paso++) {
        let k = 0;
        while (k < desde && !libre(inst, cur, destinos[k])) k++;
        if (k >= desde) return [];
        const q = destinos[k];
        out.push({ x: q.x, z: q.z, mirado: true, suelto: k > 0 });
        if (k === 0) return out;
        cur = q;
        desde = k;
    }
    return [];
}

/**
 * La ruta de `e` a `hasta`. Si su primer tramo no se puede andar en recto
 * (esta en un rincon), antes la vuelta al ancla.
 */
function rutaDesde(inst, e, hasta) {
    const r = ruta(inst, e, hasta);
    if (r.length > 0 && libre(inst, e, r[0])) return r;
    const v = vuelta(inst, e);
    if (v.length === 0) return r;
    return v.concat(ruta(inst, e.ancla, hasta));
}

function mira(e, x, z) {
    const dx = x - e.x;
    const dz = z - e.z;
    const d = Math.hypot(dx, dz);
    if (d > 1e-3) { e.hx = dx / d; e.hz = dz / d; }
}

/**
 * Un tic. `jugadores`: [{id, x, y, z, moviendose, agacha}] (pies,
 * coordenadas de la estacion). Devuelve {disparos: [{por, arma, o, fin, que,
 * id, dano, cabeza}], gritos: [{que: 'grito', id, grito, texto}]}.
 */
function tick(inst, jugadores, dt, ahora, azar) {
    const disparos = [];
    const gritos = pendientes(inst).splice(0);
    const nivel = inst.desc.nivel;
    const todos = vivos(inst);
    for (const e of todos) {
        e.moviendo = false;
        CIA.enfria(e, dt);
        // Al despertar (entra el primero), un rato en su sitio antes de la
        // primera patrulla: si no, todos salian andando en el mismo tic.
        if (e.hasta === 0) e.hasta = ahora + 4000 + azar() * 6000;
        // --- A quien ve ---
        let blanco = null;
        let dBlanco = Infinity;
        const atento = e.estado === 'ataque' || e.estado === 'alerta' || e.estado === 'cubrirse' || e.supresion > 0.2;
        for (const j of jugadores) {
            const dx = j.x - e.x;
            const dz = j.z - e.z;
            const d = Math.hypot(dx, dz);
            if (d > Ajustes.valor('est_enemigo_vista')) continue;
            const delante = d < 1e-3 ? 1 : (dx * e.hx + dz * e.hz) / d;
            // Agachado se oye menos.
            const oido = Ajustes.valor('est_enemigo_oido') * (j.agacha ? 0.5 : 1);
            if (d > oido && delante < COS_CAMPO && !atento) continue;
            if (!ve(inst, e, j)) continue;
            if (d < dBlanco) { blanco = j; dBlanco = d; }
        }
        if (blanco) {
            const nuevo = CIA.ve(e, ahora);
            if (e.estado !== 'ataque' && e.estado !== 'cubrirse') {
                e.ruta = [];
                e.maniobra = null;
                e.maniobraHasta = 0;
                e.ultimoDisparo = Math.max(e.ultimoDisparo, ahora + Ajustes.valor('est_enemigo_reaccion_ms') - Ajustes.valor('est_enemigo_min_tiro_ms'));
                if (nuevo) CIA.grita(inst, e, 'contacto', ahora, gritos, azar, 'e:');
            }
            if (e.estado !== 'cubrirse') e.estado = 'ataque';
            e.ultimaPos = { x: blanco.x, z: blanco.z };
            e.tVisto = ahora;
        }

        // --- Que hace ---
        const def = Armas.ARMAS[e.arma] || Armas.ARMAS.pistola_ligera;
        const recargando = ahora < e.recargaHasta;
        if (e.estado === 'cubrirse') {
            anda(inst, e, dt, Ajustes.valor('est_enemigo_vel_combate'));
            // Llegado a cubierto, agachado hasta que pase el rato y haya recargado.
            if (e.ruta.length === 0) e.agachado = true;
            if (e.ruta.length === 0 && ahora > e.hasta && !recargando) {
                e.agachado = false;
                e.maniobra = null;
                e.maniobraHasta = 0;
                e.estado = blanco ? 'ataque' : 'alerta';
            }
            // Desde alli, si lo sigue viendo, dispara asomando.
            if (blanco && e.ruta.length === 0) {
                mira(e, blanco.x, blanco.z);
                dispara(inst, e, def, blanco, dBlanco, jugadores, nivel, ahora, azar, disparos);
            }
        } else if (e.estado === 'ataque' && blanco) {
            maniobra(inst, e, blanco, dBlanco, todos, recargando, ahora, azar, gritos);
            if (e.estado === 'cubrirse') continue;
            mueveManiobra(inst, e, blanco, dBlanco, dt, azar);
            mira(e, blanco.x, blanco.z);
            dispara(inst, e, def, blanco, dBlanco, jugadores, nivel, ahora, azar, disparos);
        } else if (e.estado === 'ataque' || e.estado === 'alerta') {
            // Lo perdio de vista: va a donde lo vio por ultima vez.
            if (e.estado === 'ataque') CIA.grita(inst, e, 'perdido', ahora, gritos, azar, 'e:');
            e.estado = 'alerta';
            e.agachado = false;
            e.lado = null;
            e.maniobra = null;
            if (e.ruta.length === 0 && e.ultimaPos
                    && Math.hypot(e.ultimaPos.x - e.x, e.ultimaPos.z - e.z) > 1.0) {
                e.ruta = rutaDesde(inst, e, e.ultimaPos);
            }
            anda(inst, e, dt, Ajustes.valor('est_enemigo_vel_combate'));
            if (ahora - e.tVisto > Ajustes.valor('est_enemigo_olvida') * 1000) {
                e.estado = 'reposo'; e.hasta = ahora + 2000; e.ruta = []; e.flanquea = false;
            }
        } else if (e.estado === 'patrulla') {
            anda(inst, e, dt, Ajustes.valor('est_enemigo_vel_patrulla'));
            if (e.ruta.length === 0) { e.estado = 'reposo'; e.hasta = ahora + 4000 + azar() * 8000; }
        } else {
            // Reposo: mira alrededor y, pasado un rato, a otra sala cercana.
            e.agachado = false;
            if (azar() < dt * 0.3) {
                const a = Math.atan2(e.hx, e.hz) + (azar() - 0.5) * 1.6;
                e.hx = Math.sin(a);
                e.hz = Math.cos(a);
            }
            if (ahora > e.hasta) {
                const aqui = celdaEn(inst, e.x, e.z);
                const salas = inst.desc.celdas.filter((c) => Estaciones.PASILLOS[c.mod] === undefined
                    && c.mod !== 'esclusa' && aqui && Math.abs(c.x - aqui.x) + Math.abs(c.z - aqui.z) <= 3);
                if (salas.length > 0) {
                    const c = salas[Math.floor(azar() * salas.length)];
                    const lado = Math.floor(azar() * 4);
                    e.ruta = rutaDesde(inst, e, { x: c.x * Estaciones.CELDA + DX[lado] * 2.2, z: c.z * Estaciones.CELDA + DZ[lado] * 2.2 });
                    e.estado = 'patrulla';
                }
                e.hasta = ahora + 6000;
            }
        }
    }
    if (!inst._historia) inst._historia = [];
    Armas.guardaHistoria(inst._historia, ahora, comoBlancos(inst));
    return { disparos, gritos };
}

/**
 * Elige la maniobra de combate cuando se acaba la que lleva (o cuando lo
 * obligan: recargar, el fuego encima) y la pone en marcha.
 */
function maniobra(inst, e, blanco, d, todos, recargando, ahora, azar, gritos) {
    if (ahora < e.maniobraHasta && !CIA.urge(e, recargando, ahora)) return;
    const malherido = e.salud < e.max * Ajustes.valor('est_enemigo_cubrirse') && !e.cubierto;
    const companero = todos.some((o) => o !== e && o.estado === 'ataque' && !o.flanquea);
    let m = CIA.eligeManiobra(e, { recargando, malherido, lejos: d > DIST_LEJOS, cerca: d < DIST_CERCA,
        companero, puedeFlanquear: true }, azar);
    e.agachado = false;
    e.lado = null;
    if (m === 'cubre') {
        const r = rutaACubierto(inst, e, blanco);
        if (r) {
            if (malherido) e.cubierto = true;
            e.estado = 'cubrirse';
            e.ruta = r;
            e.hasta = ahora + CIA.duracion('cubre', azar);
            e.maniobra = 'cubre';
            e.maniobraHasta = e.hasta;
            CIA.grita(inst, e, recargando ? 'recargando' : malherido ? 'herido' : 'cubrete', ahora, gritos, azar, 'e:');
            return;
        }
        m = 'agacha';
        if (recargando) CIA.grita(inst, e, 'recargando', ahora, gritos, azar, 'e:');
    }
    if (m === 'flanco') {
        const r = rutaDeFlanco(inst, e, blanco);
        if (r) {
            e.flanquea = true;
            e.ruta = r;
            CIA.grita(inst, e, 'flanqueo', ahora, gritos, azar, 'e:');
        } else {
            m = 'lado';
        }
    }
    if (m === 'lado') {
        e.lado = puntoAlLado(inst, e, blanco, azar);
        if (!e.lado) m = 'planta';
    }
    if (m === 'avanza') {
        e.ruta = rutaDesde(inst, e, blanco).slice(0, 2);
        if (e.ruta.length === 0) m = 'planta';
        else CIA.grita(inst, e, 'avanza', ahora, gritos, azar, 'e:');
    }
    if (m === 'agacha') e.agachado = true;
    if (m !== 'avanza' && m !== 'flanco') e.ruta = [];
    e.maniobra = m;
    e.maniobraHasta = ahora + CIA.duracion(m, azar);
}

/** Lo que se mueve en la maniobra que lleva, un tic. */
function mueveManiobra(inst, e, blanco, d, dt, azar) {
    if (e.maniobra === 'lado' && e.lado) {
        const dx = e.lado.x - e.x, dz = e.lado.z - e.z, l = Math.hypot(dx, dz);
        // Llegado, si aun le queda rato, al otro lado: no se queda quieto.
        if (l < 0.1) { e.lado = puntoAlLado(inst, e, blanco, azar); return; }
        const paso = Math.min(l, Ajustes.valor('est_enemigo_vel_combate') * 0.85 * dt);
        mueve(e, dx / l * paso, dz / l * paso);
    } else if (e.maniobra === 'avanza' || e.maniobra === 'flanco') {
        anda(inst, e, dt, Ajustes.valor('est_enemigo_vel_combate'));
        if (e.ruta.length === 0 || (e.maniobra === 'avanza' && d < DIST_LEJOS * 0.7)) {
            e.ruta = [];
            if (e.maniobra === 'flanco') e.flanquea = false;
            e.maniobra = null;
            e.maniobraHasta = 0;
        }
    }
}

/** El tiro, si le toca (cadencia y recarga). */
function dispara(inst, e, def, blanco, dBlanco, jugadores, nivel, ahora, azar, disparos) {
    const entre = Math.max(def.cadencia * 1000 * Ajustes.valor('est_enemigo_freno'), Ajustes.valor('est_enemigo_min_tiro_ms'));
    if (ahora < e.recargaHasta || ahora - e.ultimoDisparo < entre) return;
    e.ultimoDisparo = ahora;
    e.disparos++;
    if (e.disparos % def.cargador === 0) {
        e.recargaHasta = ahora + def.recarga * 1000;
        // Que no recargue plantado: la siguiente maniobra, ya.
        e.maniobraHasta = 0;
    }
    const o = ojos(e);
    const p = CIA.punteria(e, PUNTERIA[nivel] || 0.6, dBlanco, def.alcance, blanco, ahora);
    const d = CIA.direccionTiro(o, blanco, CIA.acierta(e, p, azar), azar);
    const imp = Armas.impacto(o, d, def.alcance, Estaciones.solidos(inst),
        jugadores.map((j) => ({ id: j.id, x: j.x, y: j.y || 0, z: j.z, agacha: !!j.agacha })));
    disparos.push({
        por: 'e:' + e.id, arma: e.arma, o, que: imp.que, id: imp.id, cabeza: !!imp.cabeza,
        dano: Math.max(1, Math.round(def.dano * (DANO[nivel] || 1) * Armas.multZona(imp.zona, 1.5))),
        fin: { x: o.x + d.x * imp.t, y: o.y + d.y * imp.t, z: o.z + d.z * imp.t },
    });
}

/**
 * Donde cubrirse de `blanco`: un rodeo del mueble de la sala que lo tape
 * estando agachado, o la celda de al lado sin linea de tiro. La ruta, o null.
 */
function rutaACubierto(inst, e, blanco) {
    const c = celdaEn(inst, e.x, e.z);
    if (!c) return null;
    const C = Estaciones.CELDA;
    for (const [ox, oz] of RODEOS) {
        const p = { x: c.x * C + ox, z: c.z * C + oz };
        if (Math.hypot(p.x - e.x, p.z - e.z) > 4.5 || !libre(inst, e, p)) continue;
        if (!Estaciones.aLaVista(inst, { x: p.x, y: Armas.OJOS_AGACHADO, z: p.z }, { x: blanco.x, y: 1.4, z: blanco.z })) return [Object.assign(p, { suelto: true })];
    }
    const m = mapa(inst);
    for (let s = 0; s < 4; s++) {
        if (!c.puertas[s]) continue;
        const v = m.get((c.x + DX[s]) + ',' + (c.z + DZ[s]));
        if (!v || Estaciones.cerradaEntre(inst, c.i, v.i)) continue;
        // En la sala de al lado, un sitio al que se llegue en recto desde la
        // puerta (el centro puede ser el mueble) y que no se vea desde el blanco.
        const puerta = { x: (c.x + v.x) * C / 2, z: (c.z + v.z) * C / 2 };
        for (const [ox, oz] of [[0, 0]].concat(RODEOS)) {
            const punto = { x: v.x * C + ox, z: v.z * C + oz };
            if (!libre(inst, puerta, punto) || ve(inst, punto, blanco)) continue;
            const r = rutaDesde(inst, e, punto);
            if (r.length > 0) return r;
        }
    }
    return null;
}

/**
 * Rodear: a una celda vecina de la del blanco por la que NO se le esta
 * atacando (otra puerta de su sala), sin pasar por ella. La ruta, o null.
 */
function rutaDeFlanco(inst, e, blanco) {
    const cb = celdaEn(inst, blanco.x, blanco.z);
    const ce = celdaEn(inst, e.x, e.z);
    if (!cb || !ce || cb.i === ce.i) return null;
    const m = mapa(inst);
    let mejor = null;
    for (let s = 0; s < 4; s++) {
        if (!cb.puertas[s]) continue;
        const v = m.get((cb.x + DX[s]) + ',' + (cb.z + DZ[s]));
        if (!v || v.i === ce.i || Estaciones.cerradaEntre(inst, cb.i, v.i)) continue;
        const r = rutaDesde(inst, e, { x: v.x * Estaciones.CELDA, z: v.z * Estaciones.CELDA });
        if (r.length === 0 || r.length > 9) continue;
        if (r.some((p) => { const c = celdaEn(inst, p.x, p.z); return c && c.i === cb.i; })) continue;
        if (!mejor || r.length < mejor.length) mejor = r;
    }
    return mejor;
}

/** Un punto a 1,5-3 m a un lado (de cara al blanco) al que se pueda ir, o null. */
function puntoAlLado(inst, e, blanco, azar) {
    const dx = blanco.x - e.x, dz = blanco.z - e.z, l = Math.hypot(dx, dz) || 1;
    const lx = dz / l, lz = -dx / l;
    const fx = dx / l, fz = dz / l;
    // De lado; si no cabe, en diagonal (un paso adelante o atras) o mas corto.
    for (const [r, adelante] of [[1.5 + azar() * 1.5, 0], [1.6, 0.8], [1.6, -0.8], [0.9, 0]]) {
        for (const s of [e.ladoStrafe || 1, -(e.ladoStrafe || 1)]) {
            const ux = lx * s * r + fx * adelante, uz = lz * s * r + fz * adelante, ul = Math.hypot(ux, uz);
            const p = { x: e.x + ux, z: e.z + uz };
            // Medio metro mas alla, libre tambien: que el cuerpo no roce la pared.
            const mas = { x: p.x + ux / ul * 0.5, z: p.z + uz / ul * 0.5 };
            const c = celdaEn(inst, p.x, p.z);
            if (!c || !libre(inst, e, mas)) continue;
            e.ladoStrafe = -s;   // la proxima, al otro lado
            return p;
        }
    }
    return null;
}


module.exports = {
    // Para el mando de eventos (ajustes_tablas.js).
    PUNTERIA, DANO,
    cercano,
    SALUD,
    MULT_SALUD,
    VISTA,
    celdaEn,
    celdasEntre,
    ruta,
    libre,
    prepara,
    vivos,
    paraCliente,
    comoBlancos,
    ruido,
    dana,
    tick,
};
