'use strict';

// ============================================================
//  COMO PELEAN LOS NPC (lo comun a estacion_ia.js y base_ia.js)
//
//  Lo que separa a un enemigo de un muñeco de feria, a la manera de los
//  juegos de tiros de primera:
//
//    PUNTERIA QUE SE AFINA   Al descubrirte, el primer tiro es de aviso
//                            (pasa rozando, se oye y se ve) y la punteria
//                            sube con el tiempo que te lleva en la mira;
//                            si te pierde, la pierde. Moverte, agacharte,
//                            la distancia y los tiros que le pasan cerca le
//                            hacen fallar mas.
//    FALLOS QUE SE SIENTEN   Un fallo no se va al cielo: pasa a un palmo de
//                            la cabeza o del hombro, para que se oiga el
//                            silbido y se vea el rayo.
//    SUPRESION               Un tiro que le pasa a menos de SUPRESION_M lo
//                            pone nervioso: se agacha, busca donde cubrirse
//                            y apunta peor. Disparar sin acertar sirve.
//    MANIOBRAS               En combate no se queda plantado: se desplaza a
//                            los lados a rafagas, se para a apuntar, se
//                            cubre para recargar y, si son varios, uno
//                            rodea mientras los otros te fijan.
//    GRITOS                  Dice lo que hace ("¡Contacto!", "¡Recargando!",
//                            "¡Lo rodeo!", "¡Hombre abajo!"): el cliente lo
//                            pinta sobre su cabeza y le pone su voz.
//
//  Solo cuentas y decisiones; quien mueve (rutas por celdas en la estacion,
//  linea recta esquivando cajas fuera) es cada modulo.
// ============================================================

const Armas = require('./armas_mano.js');
const Ajustes = require('./ajustes');

// Lo que tarda en afinar: del primer tiro (aviso) a la punteria entera.
const AFINA_MS = 2600;
// Lo que se queda de la punteria al empezar (tras el tiro de aviso).
const AFINA_MIN = 0.35;
// Si te pierde de vista mas de esto, vuelve a empezar (otro aviso).
const PIERDE_MS = 1800;
// A esta distancia de un tiro, se siente encima.
const SUPRESION_M = 2.2;
const SUPRESION_TIRO = 0.3;
const SUPRESION_BAJA = 0.33;   // por segundo
// Por encima de esto se agacha o se cubre.
const SUPRESION_CUBRE = 0.65;
// Gritos: no mas de uno cada tanto por cabeza, ni dos a la vez en la instancia.
const GRITO_CADA_MS = 3500;
const GRITO_INST_MS = 900;
// Cada cuanto puede obligarle a cambiar de maniobra el fuego o la recarga.
const URGE_MS = 2500;

const TEXTOS = {
    contacto: ['¡Contacto!', '¡Ahí está!', '¡Intruso!', '¡Te veo!'],
    recargando: ['¡Recargando!', '¡Cubridme, recargo!', '¡Sin carga!'],
    cubrete: ['¡A cubierto!', '¡Me tiene fijado!', '¡Fuego de supresión!'],
    flanqueo: ['¡Lo rodeo!', '¡Voy por el flanco!', '¡Flanqueando!'],
    hombre_abajo: ['¡Hombre abajo!', '¡Han dado a uno!', '¡Lo han tumbado!'],
    perdido: ['¿Dónde se ha metido?', '¡Lo he perdido!', 'Busca por ahí…'],
    herido: ['¡Me han dado!', '¡Estoy herido!'],
    avanza: ['¡Avanzo!', '¡Cubridme!', '¡Adelante!'],
};


/** La supresion a partir de la que se cubren (0-1). */
function supresionCubre() {
    return Ajustes.valor('npc_supresion_cubre');
}

/** Lo que se pone en cada NPC al crearlo (se mezcla con lo suyo). */
function estadoInicial() {
    return {
        tFijado: 0, tUltVisto: 0, racha: 0, supresion: 0,
        maniobra: null, maniobraHasta: 0, ladoStrafe: 1,
        tGrito: 0, flanquea: false, tAtaque: 0,
    };
}

/**
 * Al ver al blanco (cada tic que lo ve): si es nuevo o lo habia perdido un
 * rato, empieza a afinar otra vez y el primer tiro sera de aviso.
 * Devuelve si acaba de descubrirlo.
 */
function ve(n, ahora) {
    const nuevo = !n.tFijado || ahora - (n.tUltVisto || 0) > PIERDE_MS;
    if (nuevo) {
        n.tFijado = ahora;
        n.racha = 0;
    }
    n.tUltVisto = ahora;
    return nuevo;
}

/** Lo que baja la supresion con el tiempo (cada tic). */
function enfria(n, dt) {
    if (n.supresion > 0) n.supresion = Math.max(0, n.supresion - SUPRESION_BAJA * dt);
}

/**
 * La probabilidad de que el siguiente tiro de `n` acierte. `base`: su
 * punteria (la de su nivel o tipo); `d`: la distancia; `alcance`: la de su
 * arma; `blanco`: {moviendose, agacha}; `castigoDist`: lo que quita estar
 * en el limite del alcance.
 */
function punteria(n, base, d, alcance, blanco, ahora, castigoDist = 0.45) {
    const afina = Math.max(0, Math.min(1, (ahora - (n.tFijado || ahora)) / Math.max(1, Ajustes.valor('npc_afina_ms'))));
    const min = Ajustes.valor('npc_afina_min');
    let p = base * (min + (1 - min) * afina);
    p -= d / Math.max(1, alcance) * castigoDist;
    if (blanco.moviendose) p -= 0.14;
    if (blanco.agacha) p -= 0.1;
    if (n.moviendo) p -= 0.1;
    p -= (n.supresion || 0) * 0.3;
    return Math.max(0.06, Math.min(0.88, p));
}

/**
 * La direccion de un tiro de `o` al blanco (pies en `b`). Si acierta, al
 * centro de lo que se ve de el (pecho, o mas abajo si esta agachado), con
 * un pelo de temblor; si falla, a un palmo de la cabeza o del hombro: que
 * se oiga pasar.
 */
function direccionTiro(o, b, acierta, azar) {
    const by = b.y || 0;
    const centro = { x: b.x, y: by + (b.agacha ? 0.72 : 1.15), z: b.z };
    const d0 = Armas.normaliza({ x: centro.x - o.x, y: centro.y - o.y, z: centro.z - o.z });
    if (acierta) return Armas.desvia(d0, 0.004, azar);
    // Perpendicular horizontal al tiro, y arriba.
    const lx = d0.z, lz = -d0.x, ll = Math.hypot(lx, lz) || 1;
    const lado = azar() < 0.5 ? -1 : 1;
    const pasa = 0.6 + azar() * 0.8;
    const alto = (b.agacha ? 0.7 : 0.55) + azar() * 0.5;
    const p = { x: centro.x + lx / ll * lado * pasa, y: centro.y + alto, z: centro.z + lz / ll * lado * pasa };
    return Armas.normaliza({ x: p.x - o.x, y: p.y - o.y, z: p.z - o.z });
}

/**
 * ¿Acierta este tiro? El primero tras descubrirte nunca (aviso); el resto,
 * a suerte con `punteria`.
 */
function acierta(n, p, azar) {
    const primero = (n.racha || 0) === 0;
    n.racha = (n.racha || 0) + 1;
    if (primero) return false;
    return azar() < p;
}

/**
 * Un tiro de un piloto pasa por o + d*t: los NPC de `lista` a los que les
 * pasa cerca (y no les da) se sienten bajo el fuego. `pecho(n)`: donde
 * tiene el pecho cada uno. Devuelve los que lo han sentido.
 */
function sienteTiro(lista, o, d, t, alcanzado, pecho) {
    const out = [];
    for (const n of lista) {
        if (n.id === alcanzado) continue;
        const dist = Armas.distanciaRayo(o, d, t, pecho(n));
        const radio = Ajustes.valor('npc_supresion_m');
        if (!(dist <= radio)) continue;
        n.supresion = Math.min(1, (n.supresion || 0) + SUPRESION_TIRO * (1 - dist / radio * 0.5));
        out.push(n);
    }
    return out;
}

/**
 * Un grito de `n` (`que`: una de TEXTOS) si le toca: no repite enseguida ni
 * pisa al de otro. `inst._tGrito` lleva el ultimo de la instancia. Lo pone
 * en `lista` como {que: 'grito', id, grito, texto}.
 */
function grita(inst, n, que, ahora, lista, azar = Math.random, prefijo = '') {
    if (!lista || !TEXTOS[que]) return false;
    if (ahora - (n.tGrito || 0) < GRITO_CADA_MS) return false;
    if (ahora - (inst._tGrito || 0) < GRITO_INST_MS) return false;
    n.tGrito = ahora;
    inst._tGrito = ahora;
    const t = TEXTOS[que];
    lista.push({ que: 'grito', id: prefijo + n.id, grito: que, texto: t[Math.floor(azar() * t.length) % t.length] });
    return true;
}

/**
 * La siguiente maniobra de combate de `n` contra un blanco a `d` m:
 *   'cubre'    se aparta a cubierto (suprimido, recargando o malherido)
 *   'agacha'   agachado donde esta, asomando a disparar
 *   'lado'     se desplaza a un lado (ladoStrafe) un momento
 *   'planta'   quieto, apuntando bien
 *   'avanza'   gana terreno (lejos de su distancia)
 *   'flanco'   rodea (solo si otro lo tiene fijado)
 * `ctx`: {recargando, malherido, lejos, cerca, companero}.
 */
function eligeManiobra(n, ctx, azar) {
    if (ctx.recargando || (n.supresion || 0) > supresionCubre() || ctx.malherido) return azar() < 0.8 ? 'cubre' : 'agacha';
    if (ctx.companero && !n.flanquea && ctx.puedeFlanquear && azar() < 0.35) return 'flanco';
    if (ctx.lejos) return azar() < 0.7 ? 'avanza' : 'lado';
    const r = azar();
    if (ctx.cerca) return r < 0.7 ? 'lado' : r < 0.85 ? 'agacha' : 'planta';
    return r < 0.62 ? 'lado' : r < 0.8 ? 'planta' : 'agacha';
}

/**
 * Si hay que cambiar YA de maniobra porque recarga o le llueven tiros (y no
 * esta ya cubriendose). No mas de una vez cada URGE_MS: si no, con fuego
 * continuo se quedaba agachado para siempre.
 */
function urge(n, recargando, ahora) {
    if (n.maniobra === 'cubre' || n.maniobra === 'agacha') return false;
    if (!(recargando || (n.supresion || 0) > supresionCubre())) return false;
    if (ahora - (n.tUrge || 0) < URGE_MS) return false;
    n.tUrge = ahora;
    return true;
}

/** Lo que dura una maniobra (ms). */
function duracion(m, azar) {
    switch (m) {
        case 'lado': return 700 + azar() * 1100;
        case 'planta': return 400 + azar() * 600;
        case 'agacha': return 700 + azar() * 900;
        case 'cubre': return 2200 + azar() * 1500;
        case 'avanza': return 1200 + azar() * 1200;
        default: return 4000;
    }
}


module.exports = {
    AFINA_MS, AFINA_MIN, PIERDE_MS, SUPRESION_M, SUPRESION_CUBRE, TEXTOS, supresionCubre,
    estadoInicial, ve, enfria, punteria, direccionTiro, acierta, sienteTiro, grita, eligeManiobra, urge, duracion,
};
