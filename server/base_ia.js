'use strict';

// ============================================================
//  GUARDIAS DE FUERA DE LAS BASES DEL DESIERTO
//
//  Los guardias que bases.js pone en el plano (`guardias`: centinelas en
//  torres, bastiones y portones; francotiradores en los nidos; patrullas
//  con ruta de ida y vuelta por el patio) y lo que hacen, simulado en el
//  SERVIDOR a 10 Hz y solo en bases con algun piloto a pie a menos de
//  ACTIVA m: una base sin nadie cerca se queda congelada. Calcado de
//  estacion_ia.js, pero al aire libre: sin rejilla de celdas, se anda en
//  linea recta esquivando las cajas solidas del kit (Bases.solidosDe), y lo
//  que se ve y lo que para un disparo es la misma colision de cajas MAS el
//  relieve del planeta (`suelo`, muestreado cada MUESTRA_RELIEVE m).
//
//  Todo en el marco LOCAL de la base (Puestos.aLocal: origen en el centro,
//  a la cota del terreno; y hacia arriba). Los guardias llevan su `y`: los
//  de las torres estan a 8-15 m del suelo.
//
//  Estados:
//    reposo     quieto en su puesto, mirando alrededor
//    patrulla   recorre su ruta en vaiven
//    alerta     perdio de vista a alguien: va a donde lo vio
//    ataque     ve a alguien: dispara (los de a pie se acercan a su alcance)
//    cubrirse   malherido: se aparta de la linea de tiro
//    busqueda   oyo un tiro o vio caer a un compañero: se cubre y avanza a
//               saltos hacia de donde vino
//    alarma     toda la base en alerta: nadie da la espalda, se ve en
//               redondo y mas lejos, hasta que pasa ALARMA_MS sin ver a nadie
//
//  Puro: `tick` devuelve los disparos y lo que paso (alarma, bajas) y
//  juego/bases.js lo reparte por la red.
// ============================================================

const Armas = require('./armas_mano.js');
const Ajustes = require('./ajustes');
const Bases = require('./bases.js');
const Objetos = require('./objetos.js');
const CIA = require('./combate_ia.js');

// Hasta donde tiene que haber un piloto a pie para que la base se mueva.
const ACTIVA = 1500;
const SALUD = 70;
const SALUD_FRANCO = 55;
const VISTA = 120;
const VISTA_FRANCO = 250;
// En alarma se ve un poco mas lejos y en redondo.
const MULT_VISTA_ALARMA = 1.25;
const COS_CAMPO = Math.cos(65 * Math.PI / 180);
// A esta distancia se oye a alguien aunque este a la espalda.
const OIDO_PASOS = 8;
// Hasta donde se oye un disparo (el del rifle de precision, mas: no lleva
// silenciador).
const OIDO_DISPARO = 150;
const OIDO_RIFLE = 320;
const PUNTERIA = 0.62;
const PUNTERIA_FRANCO = 0.55;
const DANO = 0.55;
const FRENO_CADENCIA = 1.8;
const MIN_ENTRE_DISPAROS_MS = 600;
const REACCION_MS = 700;
// El francotirador tarda en encarar: se ve venir (destello) antes del tiro.
const REACCION_FRANCO_MS = 2600;
// Al aire libre las armas de los guardias llegan algo mas lejos que en un
// pasillo (alcance del arma por esto), salvo el rifle de precision.
const MULT_ALCANCE = 1.5;
const VEL_PATRULLA = 1.5;
const VEL_COMBATE = 3.2;
const CUBRIRSE_BAJO = 0.4;
const OLVIDA_S = 14;
const BUSQUEDA_S = 25;
const ALARMA_MS = 120000;
// Un guardia de a pie no se aleja de su base mas que esto del muro.
const CORREA = 60;
const MUESTRA_RELIEVE = 10;
// Lo que tiene que estar un guardia por encima del suelo para que no se
// mueva de su puesto (torre, nido, tejado).
const ALTO_FIJO = 1.5;

const NOMBRES = { centinela: 'Centinela', francotirador: 'Francotirador', patrulla: 'Guardia' };


// ------------------------------------------------------------
//  La instancia de una base
// ------------------------------------------------------------

/**
 * `base`: la de bases_mundo.js (con `muertos`). `plano`: su Bases.genera.
 * `suelo(x, z)`: la cota del terreno en el marco de la base.
 */
function crea(base, plano, suelo) {
    const cache = new Map();
    // El relieve no cambia: se guarda a medio metro, que es lo que se pide
    // una y otra vez (las rutas, los rayos que muestrean).
    const sueloCache = (x, z) => {
        const k = Math.round(x * 2) + ',' + Math.round(z * 2);
        let v = cache.get(k);
        if (v === undefined) {
            v = suelo(Math.round(x * 2) / 2, Math.round(z * 2) / 2);
            if (cache.size > 200000) cache.clear();
            cache.set(k, v);
        }
        return v;
    };
    return {
        base, plano, suelo: sueloCache,
        solidos: Bases.solidosDe(plano),
        guardias: null,
        alarmaHasta: 0,
        bolsas: [],
        ultimoTic: 0,
    };
}

function prepara(inst) {
    if (inst.guardias) return inst.guardias;
    const muertos = new Set(inst.base.muertos || []);
    inst.guardias = new Map();
    for (const g of inst.plano.guardias || []) {
        if (muertos.has(g.id)) continue;
        const franco = g.tipo === 'francotirador';
        const max = franco ? Ajustes.valor('base_salud_franco') : Ajustes.valor('base_salud');
        const suelo = inst.suelo(g.x, g.z);
        const ruta = Array.isArray(g.ruta) ? g.ruta.map(([x, z]) => ({ x, z })) : [];
        const e = Object.assign(CIA.estadoInicial(), {
            id: g.id, tipo: g.tipo, nombre: NOMBRES[g.tipo] || 'Guardia', atuendo: g.atuendo, arma: g.arma,
            x: g.x, y: g.y, z: g.z, hx: Math.sin(g.mira || 0), hz: Math.cos(g.mira || 0),
            casa: { x: g.x, y: g.y, z: g.z },
            fijo: franco || g.y - suelo > ALTO_FIJO,
            ruta, iRuta: 0, sentido: 1,
            salud: max, max,
            estado: ruta.length > 1 ? 'patrulla' : 'reposo',
            hasta: 0, ultimaPos: null, tVisto: 0, tBusca: 0,
            ultimoDisparo: 0, disparos: 0, recargaHasta: 0, cubierto: false,
            moviendo: false, agachado: false, paso: null, lado: null,
        });
        // La pareja de una patrulla sale con retraso por la misma ruta.
        if (g.desfase && ruta.length > 1) e.hasta = Date.now() + g.desfase * 1000;
        inst.guardias.set(g.id, e);
    }
    return inst.guardias;
}

function vivos(inst) {
    return Array.from(prepara(inst).values()).filter((g) => g.salud > 0);
}

function enAlarma(inst, ahora) {
    return inst.alarmaHasta > ahora;
}

/** Lo que se manda a los de cerca, en s_base_estado. */
function paraCliente(inst) {
    const r2 = (v) => Number(v.toFixed(2));
    return vivos(inst).map((g) => ({
        id: g.id, tipo: g.tipo, nombre: g.nombre, atuendo: g.atuendo,
        arma: (Armas.ARMAS[g.arma] || {}).modelo || '',
        x: r2(g.x), y: r2(g.y), z: r2(g.z),
        hx: Number(g.hx.toFixed(3)), hz: Number(g.hz.toFixed(3)),
        salud: g.salud, max: g.max, estado: g.estado, mueve: g.moviendo ? 1 : 0, agacha: g.agachado ? 1 : 0,
    }));
}

/**
 * Como blancos para un disparo: [{id: 'g:<id>', x, y, z, agacha}]. Con `t`
 * (ms), como estaban entonces (compensacion de latencia, Armas.enTiempo).
 */
function comoBlancos(inst, t) {
    const ahora = vivos(inst).map((g) => ({ id: 'g:' + g.id, x: g.x, y: g.y, z: g.z, agacha: !!g.agachado }));
    return t == null ? ahora : Armas.enTiempo(inst.historia, t, ahora);
}


// ------------------------------------------------------------
//  Rayos: cajas, relieve y personas
// ------------------------------------------------------------

/**
 * Donde corta el rayo o + d*t al relieve antes de `hasta`, o Infinity.
 * Se mira cada MUESTRA_RELIEVE m y, en el tramo donde se mete bajo el
 * suelo, se afina a medias.
 */
function rayoRelieve(inst, o, d, hasta) {
    let tAntes = 0;
    const bajo = (t) => o.y + d.y * t < inst.suelo(o.x + d.x * t, o.z + d.z * t) - 0.05;
    if (bajo(0)) return Infinity;   // el que dispara esta "dentro" del suelo: no se le castiga
    for (let t = MUESTRA_RELIEVE; ; t += MUESTRA_RELIEVE) {
        const tt = Math.min(t, hasta);
        if (bajo(tt)) {
            let a = tAntes, b = tt;
            for (let k = 0; k < 6; k++) {
                const m = (a + b) / 2;
                if (bajo(m)) b = m; else a = m;
            }
            return b;
        }
        tAntes = tt;
        if (tt >= hasta) return Infinity;
    }
}

/**
 * Lo primero que cruza un disparo en la base: una caja, el relieve o una
 * persona. Como Armas.impacto (mismo resultado, con `cabeza`), mas el
 * relieve. Las cajas en las que esta metido el que dispara (un guardia en
 * su garita) no cuentan.
 */
function impacto(inst, o, d, alcance, personas) {
    let mejor = { t: alcance, que: 'nada', id: '' };
    for (const c of inst.solidos) {
        const t = Armas.rayoCaja(o, d, { x: c[0], y: c[1], z: c[2] }, { x: c[3], y: c[4], z: c[5] });
        if (t > 0.05 && t < mejor.t) mejor = { t, que: 'pared', id: '' };
    }
    mejor = Armas.personaAntes(o, d, mejor, personas);
    const tr = rayoRelieve(inst, o, d, mejor.t);
    if (tr < mejor.t) mejor = { t: tr, que: 'suelo', id: '' };
    return mejor;
}

/** ¿Hay linea de vista de a a b (cajas y relieve)? */
function aLaVista(inst, a, b) {
    const dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z;
    const l = Math.hypot(dx, dy, dz);
    if (l < 1e-3) return true;
    const d = { x: dx / l, y: dy / l, z: dz / l };
    // Medio metro antes del blanco: lo que tiene pegado (la pared en la que
    // se apoya) no lo tapa.
    const hasta = Math.max(0, l - 0.5);
    for (const c of inst.solidos) {
        const t = Armas.rayoCaja(a, d, { x: c[0], y: c[1], z: c[2] }, { x: c[3], y: c[4], z: c[5] });
        if (t > 0.05 && t < hasta) return false;
    }
    return rayoRelieve(inst, a, d, hasta) === Infinity;
}

function ojos(g) {
    return { x: g.x, y: g.y + (g.agachado ? Armas.OJOS_AGACHADO : Armas.OJOS), z: g.z };
}

// Si `g` ve a `j`: a la altura de la cara (agachado tras una caja baja, no).
function ve(inst, g, j) {
    return aLaVista(inst, ojos(g), { x: j.x, y: (j.y || 0) + (j.agacha ? 0.95 : 1.4), z: j.z });
}

/**
 * Un tiro de piloto que pasa de o a o + d*t (marco de la base): a los que
 * les pasa cerca los pone bajo fuego (se agachan, se cubren, apuntan peor)
 * y saben de donde viene.
 */
function cercano(inst, o, d, t, ahora) {
    const sienten = CIA.sienteTiro(vivos(inst), o, d, t, null, (g) => ({ x: g.x, y: g.y + (g.agachado ? 0.7 : 1.15), z: g.z }));
    for (const g of sienten) {
        if (g.estado !== 'ataque') aBuscar(g, o.x, o.y - Armas.OJOS, o.z, ahora);
        mira(g, o.x, o.z);
    }
    return sienten.length;
}

function pendientes(inst) {
    if (!inst.gritos) inst.gritos = [];
    return inst.gritos;
}


// ------------------------------------------------------------
//  Lo que les pasa
// ------------------------------------------------------------

function subeAlarma(inst, ahora, sucesos) {
    if (!enAlarma(inst, ahora) && sucesos) sucesos.push({ que: 'alarma' });
    inst.alarmaHasta = ahora + (Ajustes.valor('base_alarma_s') * 1000);
    for (const g of vivos(inst)) {
        if (g.estado === 'reposo' || g.estado === 'patrulla') {
            g.estado = 'alarma';
            g.hasta = 0;
        }
    }
}

/** Se pone a buscar hacia (x, z): se cubre y avanza. */
function aBuscar(g, x, y, z, ahora) {
    if (g.estado === 'ataque' || g.estado === 'cubrirse') return;
    g.estado = 'busqueda';
    g.ultimaPos = { x, y, z };
    g.tBusca = ahora;
    g.hasta = ahora + 600 + Math.random() * 900;   // un momento agachado antes de moverse
    g.agachado = true;
    g.paso = null;
}

/**
 * Un disparo en (x, y, z) del marco de la base: lo oyen los de cerca (mas
 * lejos el rifle de precision) y salen a buscar. Lo que oyen no es exacto:
 * cuanto mas lejos, mas se equivocan de sitio.
 */
function ruido(inst, x, y, z, arma, ahora, azar = Math.random, sucesos = null) {
    const oido = arma === 'rifle_precision' ? Ajustes.valor('base_oido_rifle') : Ajustes.valor('base_oido_disparo');
    let alguien = false;
    for (const g of vivos(inst)) {
        const d = Math.hypot(g.x - x, g.z - z);
        if (d > oido) continue;
        const err = d * 0.12;
        aBuscar(g, x + (azar() - 0.5) * 2 * err, y, z + (azar() - 0.5) * 2 * err, ahora);
        alguien = true;
    }
    if (alguien) subeAlarma(inst, ahora, sucesos);
    return alguien;
}

/**
 * Le dan a un guardia. `desde`: donde esta quien disparo (en el marco de
 * la base). Devuelve {muerto, guardia, bolsa}.
 */
function dana(inst, id, dano, desde, ahora, azar = Math.random, sucesos = null) {
    const g = prepara(inst).get(id);
    if (!g || g.salud <= 0) return { muerto: false };
    g.salud = Math.max(0, g.salud - dano);
    // Un balazo asusta mas que uno que pasa cerca.
    g.supresion = Math.min(1, (g.supresion || 0) + 0.45);
    if (g.salud > 0) {
        // Quien te dispara te ha delatado: se gira hacia alli y busca.
        if (desde) {
            if (g.estado !== 'ataque') aBuscar(g, desde.x, desde.y || 0, desde.z, ahora);
            const dx = desde.x - g.x, dz = desde.z - g.z, l = Math.hypot(dx, dz);
            if (l > 1e-3) { g.hx = dx / l; g.hz = dz / l; }
        }
        CIA.grita(inst, g, 'herido', ahora, pendientes(inst), azar, 'g:');
        subeAlarma(inst, ahora, sucesos);
        return { muerto: false, guardia: g };
    }
    // Los que lo ven caer salen a buscar hacia de donde vino el tiro (y lo dicen).
    let dicho = false;
    for (const otro of vivos(inst)) {
        const d = Math.hypot(otro.x - g.x, otro.z - g.z);
        if (d > (otro.tipo === 'francotirador' ? Ajustes.valor('base_vista_franco') : Ajustes.valor('base_vista'))) continue;
        if (!aLaVista(inst, ojos(otro), { x: g.x, y: g.y + 1.0, z: g.z })) continue;
        const p = desde || g;
        const err = desde ? Math.hypot(desde.x - otro.x, desde.z - otro.z) * 0.15 : 10;
        aBuscar(otro, p.x + (azar() - 0.5) * 2 * err, p.y || 0, p.z + (azar() - 0.5) * 2 * err, ahora);
        if (!dicho) dicho = CIA.grita(inst, otro, 'hombre_abajo', ahora, pendientes(inst), azar, 'g:');
    }
    subeAlarma(inst, ahora, sucesos);
    const cosas = Objetos.tiraBotin('comun', 2, azar);
    if (azar() < (g.tipo === 'francotirador' ? 0.35 : 0.2)) cosas.push({ id: g.arma, n: 1 });
    const bolsa = {
        id: 'b' + id + '_' + ahora.toString(36),
        px: Number(g.x.toFixed(2)), py: Number(g.y.toFixed(2)), pz: Number(g.z.toFixed(2)),
        dueno: g.nombre, cosas,
    };
    inst.bolsas.push(bolsa);
    return { muerto: true, guardia: g, bolsa };
}


// ------------------------------------------------------------
//  Andar al aire libre
// ------------------------------------------------------------

function mira(g, x, z) {
    const dx = x - g.x, dz = z - g.z, d = Math.hypot(dx, dz);
    if (d > 1e-3) { g.hx = dx / d; g.hz = dz / d; }
}

/**
 * Un paso hacia (x, z): recto si se puede y, si una caja lo tapa, por el
 * primer rumbo libre a los lados. Devuelve la distancia que queda (o -1 si
 * no hay por donde).
 */
function anda(inst, g, x, z, vel, dt) {
    const dx = x - g.x, dz = z - g.z;
    const d = Math.hypot(dx, dz);
    if (d < 0.2) return 0;
    const paso = Math.min(d, vel * dt);
    const a0 = Math.atan2(dx, dz);
    for (const giro of [0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]) {
        const a = a0 + giro;
        const ux = Math.sin(a), uz = Math.cos(a);
        // Se mira un poco mas alla del paso: que no se quede pegado a la esquina.
        const mira1 = Math.min(d, 1.6);
        if (!Bases.segmentoLibre(inst.solidos, g.x, g.z, g.x + ux * mira1, g.z + uz * mira1, 0.45)) continue;
        const nx = g.x + ux * paso, nz = g.z + uz * paso;
        if (Math.hypot(nx, nz) > (inst.plano.radio || 100) + Ajustes.valor('base_correa')) continue;
        g.x = nx;
        g.z = nz;
        g.y = inst.suelo(nx, nz);
        g.hx = ux;
        g.hz = uz;
        g.moviendo = true;
        return d - paso;
    }
    return -1;
}

/** Un sitio a cubierto de `de`: a unos metros, a un lado, donde no lo vea. */
function buscaCubierto(inst, g, de, azar) {
    const a0 = Math.atan2(g.x - de.x, g.z - de.z);
    for (let k = 0; k < 10; k++) {
        const a = a0 + (azar() - 0.5) * Math.PI * 1.6;
        const r = 5 + azar() * 7;
        const x = g.x + Math.sin(a) * r, z = g.z + Math.cos(a) * r;
        if (!Bases.puntoLibre(inst.solidos, x, z, 0.5)) continue;
        if (!Bases.segmentoLibre(inst.solidos, g.x, g.z, x, z, 0.45)) continue;
        const y = inst.suelo(x, z);
        if (!aLaVista(inst, { x, y: y + 1.2, z }, { x: de.x, y: (de.y || 0) + 1.6, z: de.z })) return { x, y, z };
    }
    return null;
}


// ------------------------------------------------------------
//  Un paso de la simulacion
// ------------------------------------------------------------

function alcanceDe(def, arma) {
    return arma === 'rifle_precision' ? def.alcance : def.alcance * Ajustes.valor('base_mult_alcance');
}

/**
 * Un tic. `jugadores`: [{id, x, y, z, moviendose}] (pies, marco de la
 * base). Devuelve {disparos: [{por, arma, o, fin, que, id, dano}],
 * sucesos: [{que: 'alarma'}]}.
 */
function tick(inst, jugadores, dt, ahora, azar = Math.random) {
    const disparos = [];
    const sucesos = [];
    const alarma = enAlarma(inst, ahora);
    // Se acabo la alarma: vuelven a lo suyo.
    if (!alarma && inst._alarmaAntes) {
        for (const g of vivos(inst)) {
            if (g.estado === 'alarma' || g.estado === 'busqueda' || g.estado === 'alerta') vuelveACasa(g);
        }
        sucesos.push({ que: 'calma' });
    }
    inst._alarmaAntes = alarma;
    for (const g of vivos(inst)) {
        g.moviendo = false;
        CIA.enfria(g, dt);
        const franco = g.tipo === 'francotirador';
        // --- A quien ve ---
        const atento = alarma || ['ataque', 'alerta', 'busqueda', 'cubrirse', 'alarma'].includes(g.estado);
        const vista = (franco ? Ajustes.valor('base_vista_franco') : Ajustes.valor('base_vista')) * (alarma ? Ajustes.valor('base_vista_alarma') : 1);
        let blanco = null;
        let dBlanco = Infinity;
        for (const j of jugadores) {
            const dx = j.x - g.x, dz = j.z - g.z;
            const d = Math.hypot(dx, dz, (j.y || 0) - g.y);
            if (d > vista) continue;
            const delante = d < 1e-3 ? 1 : (dx * g.hx + dz * g.hz) / Math.max(1e-3, Math.hypot(dx, dz));
            if (d > Ajustes.valor('base_oido_pasos') && delante < COS_CAMPO && !atento) continue;
            // De lejos y quieto se ve peor: a mas de media vista, un piloto
            // quieto solo se ve de frente y con la base en calma no se ve.
            if (d > vista * 0.6 && !j.moviendose && !atento) continue;
            if (!ve(inst, g, j)) continue;
            if (d < dBlanco) { blanco = j; dBlanco = d; }
        }
        if (blanco) {
            const nuevo = CIA.ve(g, ahora);
            if (g.estado !== 'ataque' && g.estado !== 'cubrirse') {
                g.paso = null;
                g.agachado = false;
                g.maniobra = null;
                g.maniobraHasta = 0;
                const reaccion = (franco ? Ajustes.valor('base_reaccion_franco_ms') : Ajustes.valor('base_reaccion_ms')) + dBlanco * 6;
                g.ultimoDisparo = Math.max(g.ultimoDisparo, ahora + reaccion - Ajustes.valor('base_min_tiro_ms'));
                if (nuevo) CIA.grita(inst, g, 'contacto', ahora, pendientes(inst), azar, 'g:');
            }
            if (g.estado !== 'cubrirse') g.estado = 'ataque';
            g.ultimaPos = { x: blanco.x, y: blanco.y || 0, z: blanco.z };
            g.tVisto = ahora;
            if (!enAlarma(inst, ahora) || inst.alarmaHasta - ahora < (Ajustes.valor('base_alarma_s') * 1000) - 2000) subeAlarma(inst, ahora, sucesos);
        }

        // --- Que hace ---
        if (g.estado === 'cubrirse') {
            const p = g.paso;
            const queda = p ? anda(inst, g, p.x, p.z, Ajustes.valor('base_vel_combate'), dt) : 0;
            if (queda <= 0.25) g.agachado = true;
            if ((queda <= 0.25 || queda < 0) && ahora > g.hasta) {
                g.agachado = false;
                g.paso = null;
                g.estado = blanco ? 'ataque' : 'busqueda';
                g.tBusca = ahora;
            }
        } else if (g.estado === 'ataque' && blanco) {
            const def = Armas.ARMAS[g.arma] || Armas.ARMAS.pistola_ligera;
            const alcance = alcanceDe(def, g.arma);
            maniobra(inst, g, blanco, dBlanco, alcance, ahora, azar);
            if (g.estado === 'cubrirse') continue;
            mueveManiobra(inst, g, blanco, dBlanco, alcance, dt, azar);
            mira(g, blanco.x, blanco.z);
            // El de la torre agachado tras el parapeto no tira: se asoma para tirar.
            if (dBlanco <= alcance && !(g.fijo && g.agachado)) {
                const entre = Math.max(def.cadencia * 1000 * Ajustes.valor('base_freno_cadencia'), Ajustes.valor('base_min_tiro_ms'));
                if (ahora >= g.recargaHasta && ahora - g.ultimoDisparo >= entre) {
                    g.ultimoDisparo = ahora;
                    g.disparos++;
                    if (g.disparos % def.cargador === 0) {
                        g.recargaHasta = ahora + def.recarga * 1000;
                        // Que no recargue plantado: la siguiente maniobra, ya.
                        g.maniobraHasta = 0;
                    }
                    disparos.push(disparo(inst, g, def, alcance, blanco, dBlanco, jugadores, ahora, azar));
                }
            }
        } else if (g.estado === 'ataque' || g.estado === 'alerta') {
            // Lo perdio de vista: va a donde lo vio (los fijos miran hacia alli).
            if (g.estado === 'ataque') CIA.grita(inst, g, 'perdido', ahora, pendientes(inst), azar, 'g:');
            g.estado = 'alerta';
            g.agachado = false;
            g.lado = null;
            g.maniobra = null;
            g.flanquea = false;
            if (g.ultimaPos) {
                if (!g.fijo) {
                    if (anda(inst, g, g.ultimaPos.x, g.ultimaPos.z, Ajustes.valor('base_vel_combate'), dt) <= 0.5) g.ultimaPos = null;
                } else {
                    mira(g, g.ultimaPos.x, g.ultimaPos.z);
                }
            }
            if (ahora - g.tVisto > Ajustes.valor('base_olvida') * 1000) {
                g.estado = enAlarma(inst, ahora) ? 'alarma' : 'reposo';
                if (!enAlarma(inst, ahora)) vuelveACasa(g);
            }
        } else if (g.estado === 'busqueda') {
            busca(inst, g, dt, ahora, azar);
        } else if (g.estado === 'alarma') {
            // Toda la base en guardia: los de a pie vigilan desde su sitio,
            // girando; nadie da la espalda mucho rato.
            g.agachado = false;
            if (!g.fijo && g.vuelta) {
                if (anda(inst, g, g.vuelta.x, g.vuelta.z, Ajustes.valor('base_vel_patrulla') * 1.4, dt) <= 0.3) g.vuelta = null;
            } else if (azar() < dt * 0.8) {
                const a = Math.atan2(g.hx, g.hz) + (azar() - 0.5) * 2.4;
                g.hx = Math.sin(a);
                g.hz = Math.cos(a);
            }
        } else if (g.estado === 'patrulla') {
            patrulla(inst, g, dt, ahora, azar);
        } else {
            // Reposo: mira alrededor; si tiene ruta, vuelve a ella.
            if (g.vuelta && !g.fijo) {
                if (anda(inst, g, g.vuelta.x, g.vuelta.z, Ajustes.valor('base_vel_patrulla'), dt) <= 0.3) {
                    g.vuelta = null;
                    if (g.ruta.length > 1) g.estado = 'patrulla';
                }
            } else if (g.ruta.length > 1) {
                g.estado = 'patrulla';
            } else if (azar() < dt * 0.25) {
                const a = Math.atan2(g.hx, g.hz) + (azar() - 0.5) * 1.6;
                g.hx = Math.sin(a);
                g.hz = Math.cos(a);
            }
        }
    }
    // Lo que han gritado (aqui y al recibir tiros) va con los sucesos.
    for (const gr of pendientes(inst).splice(0)) sucesos.push(gr);
    if (!inst.historia) inst.historia = [];
    Armas.guardaHistoria(inst.historia, ahora, comoBlancos(inst));
    return { disparos, sucesos };
}

function vuelveACasa(g) {
    g.estado = 'reposo';
    g.agachado = false;
    g.paso = null;
    g.ultimaPos = null;
    if (g.fijo) return;
    if (g.ruta.length > 1) {
        // Al punto de su ruta mas cercano, y de ahi sigue.
        let mejor = 0;
        for (let k = 1; k < g.ruta.length; k++) {
            if (Math.hypot(g.ruta[k].x - g.x, g.ruta[k].z - g.z) < Math.hypot(g.ruta[mejor].x - g.x, g.ruta[mejor].z - g.z)) mejor = k;
        }
        g.iRuta = mejor;
        g.vuelta = { x: g.ruta[mejor].x, z: g.ruta[mejor].z };
    } else {
        g.vuelta = { x: g.casa.x, z: g.casa.z };
    }
}

function patrulla(inst, g, dt, ahora, azar) {
    if (ahora < g.hasta) return;
    const p = g.ruta[g.iRuta];
    const queda = anda(inst, g, p.x, p.z, Ajustes.valor('base_vel_patrulla'), dt);
    if (queda > 0.25) return;
    // Al llegar a un extremo da la vuelta y se para un momento a mirar.
    let sig = g.iRuta + g.sentido;
    if (sig < 0 || sig >= g.ruta.length) {
        g.sentido = -g.sentido;
        sig = g.iRuta + g.sentido;
        g.hasta = ahora + 2000 + azar() * 2500;
    }
    g.iRuta = Math.max(0, Math.min(g.ruta.length - 1, sig));
}

/**
 * Buscar: a saltos de 6-10 m hacia de donde vino el tiro, agachado entre
 * salto y salto. Los fijos (torres, nidos) solo encaran hacia alli.
 */
function busca(inst, g, dt, ahora, azar) {
    const obj = g.ultimaPos;
    if (!obj || ahora - g.tBusca > Ajustes.valor('base_busqueda') * 1000) {
        g.agachado = false;
        g.estado = 'alarma';
        g.vuelta = null;
        return;
    }
    if (g.fijo) {
        mira(g, obj.x, obj.z);
        // El de la torre se asoma y se agacha.
        g.agachado = Math.floor(ahora / 1800) % 2 === 0;
        return;
    }
    if (ahora < g.hasta) {
        mira(g, obj.x, obj.z);
        return;
    }
    if (!g.paso) {
        const d = Math.hypot(obj.x - g.x, obj.z - g.z);
        if (d < 6) {
            // Ya esta alli: mira alrededor hasta que pase el rato.
            g.agachado = false;
            if (azar() < dt * 0.8) {
                const a = Math.atan2(g.hx, g.hz) + (azar() - 0.5) * 2.4;
                g.hx = Math.sin(a);
                g.hz = Math.cos(a);
            }
            return;
        }
        const salto = Math.min(d - 3, 6 + azar() * 4);
        g.paso = { x: g.x + (obj.x - g.x) / d * salto, z: g.z + (obj.z - g.z) / d * salto };
        g.agachado = false;
    }
    const queda = anda(inst, g, g.paso.x, g.paso.z, Ajustes.valor('base_vel_combate'), dt);
    if (queda <= 0.25 || queda < 0) {
        g.paso = null;
        g.agachado = true;
        g.hasta = ahora + 1200 + azar() * 1300;
        mira(g, obj.x, obj.z);
    }
}

function disparo(inst, g, def, alcance, blanco, dBlanco, jugadores, ahora, azar) {
    const o = ojos(g);
    const franco = g.tipo === 'francotirador';
    const base = franco ? Ajustes.valor('base_punteria_franco') : Ajustes.valor('base_punteria');
    // El rifle de precision castiga menos la distancia (es su oficio).
    const p = CIA.punteria(g, base, dBlanco, alcance, blanco, ahora, franco ? 0.25 : 0.45);
    const d = CIA.direccionTiro(o, blanco, CIA.acierta(g, p, azar), azar);
    const imp = impacto(inst, o, d, alcance, jugadores.map((j) => ({ id: j.id, x: j.x, y: j.y || 0, z: j.z, agacha: !!j.agacha })));
    return {
        por: 'g:' + g.id, arma: g.arma, o, que: imp.que, id: imp.id, cabeza: !!imp.cabeza,
        dano: Math.max(1, Math.round(def.dano * Ajustes.valor('base_dano') * Armas.multZona(imp.zona, 1.5))),
        fin: { x: o.x + d.x * imp.t, y: o.y + d.y * imp.t, z: o.z + d.z * imp.t },
    };
}


// ------------------------------------------------------------
//  Maniobras de combate (combate_ia.js)
// ------------------------------------------------------------

/**
 * Elige la maniobra cuando se acaba la que lleva (o cuando lo obligan:
 * recargar, el fuego encima) y la pone en marcha. Los fijos (torres, nidos)
 * solo se agachan tras el parapeto y se asoman.
 */
function maniobra(inst, g, blanco, d, alcance, ahora, azar) {
    const recargando = ahora < g.recargaHasta;
    if (ahora < g.maniobraHasta && !CIA.urge(g, recargando, ahora)) return;
    const gritos = pendientes(inst);
    g.lado = null;
    g.agachado = false;
    if (g.fijo) {
        // Asomado a tirar la mayor parte del tiempo; bajo fuego o recargando, abajo.
        const abajo = recargando || g.supresion > CIA.supresionCubre() || azar() < 0.2;
        g.agachado = abajo;
        g.maniobra = abajo ? 'agacha' : 'planta';
        g.maniobraHasta = ahora + (abajo ? 900 + azar() * 900 : 1500 + azar() * 2000);
        if (recargando) CIA.grita(inst, g, 'recargando', ahora, gritos, azar, 'g:');
        return;
    }
    const malherido = g.salud < g.max * Ajustes.valor('base_cubrirse') && !g.cubierto;
    const companero = vivos(inst).some((o) => o !== g && o.estado === 'ataque' && !o.flanquea && !o.fijo);
    let m = CIA.eligeManiobra(g, { recargando, malherido, lejos: d > alcance * 0.8, cerca: d < 12,
        companero, puedeFlanquear: d > 12 }, azar);
    if (m === 'cubre') {
        const c = buscaCubierto(inst, g, blanco, azar);
        if (c) {
            if (malherido) g.cubierto = true;
            g.estado = 'cubrirse';
            g.paso = c;
            g.hasta = ahora + CIA.duracion('cubre', azar);
            g.maniobra = 'cubre';
            g.maniobraHasta = g.hasta;
            CIA.grita(inst, g, recargando ? 'recargando' : malherido ? 'herido' : 'cubrete', ahora, gritos, azar, 'g:');
            return;
        }
        m = 'agacha';
        if (recargando) CIA.grita(inst, g, 'recargando', ahora, gritos, azar, 'g:');
    }
    if (m === 'flanco') {
        // Rodear: a 70-100 grados del blanco, a la misma distancia (sin
        // pasar de la correa); el otro lo tiene fijado mientras.
        const a0 = Math.atan2(g.x - blanco.x, g.z - blanco.z);
        const giro = (azar() < 0.5 ? -1 : 1) * (1.2 + azar() * 0.5);
        const r = Math.max(12, Math.min(30, d));
        const p = { x: blanco.x + Math.sin(a0 + giro) * r, z: blanco.z + Math.cos(a0 + giro) * r };
        if (Bases.puntoLibre(inst.solidos, p.x, p.z, 0.5) && Math.hypot(p.x, p.z) < (inst.plano.radio || 100) + Ajustes.valor('base_correa')) {
            g.lado = p;
            g.flanquea = true;
            CIA.grita(inst, g, 'flanqueo', ahora, gritos, azar, 'g:');
        } else {
            m = 'lado';
        }
    }
    if (m === 'lado') {
        g.lado = puntoAlLado(inst, g, blanco, azar);
        if (!g.lado) m = 'planta';
    }
    if (m === 'avanza') CIA.grita(inst, g, 'avanza', ahora, gritos, azar, 'g:');
    if (m === 'agacha') g.agachado = true;
    g.maniobra = m;
    g.maniobraHasta = ahora + (m === 'flanco' ? 9000 : CIA.duracion(m, azar));
}

/** Un punto a 2-5 m a un lado (de cara al blanco) al que se puede ir, o null. */
function puntoAlLado(inst, g, blanco, azar) {
    const dx = blanco.x - g.x, dz = blanco.z - g.z, l = Math.hypot(dx, dz) || 1;
    const fx = dx / l, fz = dz / l;
    // De lado; si no cabe, en diagonal o mas corto.
    for (const [r, adelante] of [[2 + azar() * 3, 0], [2.5, 1.2], [2.5, -1.2], [1.2, 0]]) {
        for (const s of [g.ladoStrafe || 1, -(g.ladoStrafe || 1)]) {
            const p = { x: g.x + fz * s * r + fx * adelante, z: g.z - fx * s * r + fz * adelante };
            if (!Bases.segmentoLibre(inst.solidos, g.x, g.z, p.x, p.z, 0.45)) continue;
            if (Math.hypot(p.x, p.z) > (inst.plano.radio || 100) + Ajustes.valor('base_correa')) continue;
            g.ladoStrafe = -s;   // la proxima, al otro lado
            return p;
        }
    }
    return null;
}

/** Lo que se mueve en la maniobra que lleva, un tic. */
function mueveManiobra(inst, g, blanco, d, alcance, dt, azar) {
    if (g.fijo) return;
    if ((g.maniobra === 'lado' || g.maniobra === 'flanco') && g.lado) {
        const vel = Ajustes.valor('base_vel_combate') * (g.maniobra === 'flanco' ? 1.1 : 0.85);
        const queda = anda(inst, g, g.lado.x, g.lado.z, vel, dt);
        if (queda <= 0.25 || queda < 0) {
            if (g.maniobra === 'flanco') {
                g.flanquea = false;
                g.maniobra = null;
                g.maniobraHasta = 0;
                g.lado = null;
            } else {
                // Llegado, si aun le queda rato, al otro lado: no se queda quieto.
                g.lado = puntoAlLado(inst, g, blanco, azar);
            }
        }
    } else if (g.maniobra === 'avanza') {
        // Se acerca hasta tenerlo a tiro (y algo mas).
        if (d > alcance * 0.6) anda(inst, g, blanco.x, blanco.z, Ajustes.valor('base_vel_combate'), dt);
        else { g.maniobra = null; g.maniobraHasta = 0; }
    } else if (d > alcance * 0.95) {
        // Sea cual sea la maniobra, fuera de alcance se acerca.
        anda(inst, g, blanco.x, blanco.z, Ajustes.valor('base_vel_combate'), dt);
    }
}


module.exports = {
    ACTIVA,
    SALUD,
    VISTA,
    VISTA_FRANCO,
    ALARMA_MS,
    OIDO_DISPARO,
    OIDO_RIFLE,
    MUESTRA_RELIEVE,
    crea,
    prepara,
    vivos,
    enAlarma,
    paraCliente,
    comoBlancos,
    impacto,
    aLaVista,
    cercano,
    rayoRelieve,
    ruido,
    dana,
    tick,
};
