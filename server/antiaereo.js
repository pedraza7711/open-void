'use strict';

// ============================================================
//  DEFENSA ANTIAEREA DE LAS BASES DEL DESIERTO
//
//  Lo que pidio el jugador: a una base no se llega en nave. Sus lanzadores
//  VLS (las piezas bd_vls del plano) NUNCA se apagan: toda nave que entre
//  en su zona es un blanco. A la base se llega aterrizando lejos y en el
//  speeder; el speeder y el piloto a pie no son blancos (no son naves).
//
//  La zona es un cilindro sobre la base: radio, techo y suelo medidos en el
//  marco local de la base (Puestos.aLocal), asi que no depende de la
//  curvatura. El suelo hace falta: sin el, una nave en la otra cara del
//  planeta o en OTRO planeta alineado con la base quedaba "dentro" (planta
//  corta, altura muy negativa) y le llovian misiles a traves del mundo.
//    AVISO   la IA de a bordo avisa (radar de tiro) y el HUD lo pinta.
//    FUEGO   los VLS lanzan: como mucho DOS misiles en el aire por nave
//            y por base, cada lanzador con su recarga. Un SAM pega mas y
//            corre mas que el misil pirata: tres bastan para tumbar una
//            Freelancer con escudo, asi que quedarse dentro es morir.
//  Una nave POSADA solo se ataca si esta muy cerca (no se puede aparcar al
//  lado de la puerta); la que esta posada lejos es la del que vino a pie.
//
//  Todo lo de aqui es puro -sin red ni reloj propio-: `tick` dice que
//  lanzar y a quien avisar, y server.js lo hace (misiles.js y combate.js
//  vuelan y resuelven los misiles como los demas).
// ============================================================

const Misiles = require('./misiles.js');
const Ajustes = require('./ajustes');
const Puestos = require('./puestos.js');

const MISIL_SAM = Object.assign({}, Misiles.MISIL, {
    alcance: 4000,
    danio: 85,
    velSalida: 45,         // sale vertical del pozo
    velMax: 260,
    acel: 120,
    giroInicial: 0.5,      // los primeros metros, casi recto hacia arriba
    giroMax: 7.5,
    tiempoGiro: 2.2,
    radioImpacto: 9,
    vida: 24,
    cadencia: 0,
});

const RADIO_AVISO = 4500;
const RADIO_FUEGO = 3200;
const TECHO = 2600;
const SUELO = 800;
const RADIO_POSADA = 1500;
const RECARGA_VLS_S = 7;
const MAX_EN_AIRE = 2;
const AVISO_CADA_S = 45;

/** Donde esta `p` (posicion relativa al centro del planeta) respecto de la base: dist en planta y altura. */
function relativa(base, p) {
    const l = Puestos.aLocal(base, p.x, p.y, p.z);
    return { dist: Math.hypot(l.x, l.z), alto: l.y, local: l };
}

/**
 * ¿Que hace la base con esta nave? 'fuego', 'aviso' o ''.
 * `rel` sale de `relativa`.
 */
function zona(rel, posada) {
    if (rel.alto > Ajustes.valor('antiaereo_techo')) return '';
    if (rel.alto < -Ajustes.valor('antiaereo_suelo')) return '';
    if (posada) return rel.dist < Ajustes.valor('antiaereo_posada') ? 'fuego' : '';
    if (rel.dist < Ajustes.valor('antiaereo_fuego')) return 'fuego';
    if (rel.dist < Ajustes.valor('antiaereo_aviso')) return 'aviso';
    return '';
}

/**
 * Un repaso de una base. `naves`: [{ nave, rel, posada }] de las que hay en
 * el sistema. `estado`: lo que la base recuerda entre repasos (recargas,
 * avisos dados). `enAire(naveId)`: cuantos misiles de ESTA base persiguen ya
 * a esa nave. Devuelve { lanzar: [{ vls, nave }], avisos: [{ nave, nivel }] }.
 */
function tick(estado, vls, naves, ahora, enAire) {
    const lanzar = [];
    const avisos = [];
    if (!estado.recarga) estado.recarga = {};
    if (!estado.avisado) estado.avisado = {};
    for (const { nave, rel, posada } of naves) {
        const z = zona(rel, posada);
        if (!z) continue;
        const ultimo = estado.avisado[nave.id];
        if (ultimo === undefined || ahora - ultimo > Ajustes.valor('antiaereo_aviso_cada') * 1000) {
            estado.avisado[nave.id] = ahora;
            avisos.push({ nave, nivel: z });
        }
        if (z !== 'fuego') continue;
        let faltan = Ajustes.valor('antiaereo_en_aire') - enAire(nave.id) - lanzar.filter((l) => l.nave === nave).length;
        // Los lanzadores listos, del mas cercano a la nave al mas lejano
        const listos = vls.filter((v) => (estado.recarga[v.id] || 0) <= ahora)
            .sort((a, b) => Math.hypot(a.x - rel.local.x, a.z - rel.local.z) - Math.hypot(b.x - rel.local.x, b.z - rel.local.z));
        for (const v of listos) {
            if (faltan <= 0) break;
            estado.recarga[v.id] = ahora + Ajustes.valor('antiaereo_recarga') * 1000;
            lanzar.push({ vls: v, nave });
            faltan--;
        }
    }
    return { lanzar, avisos };
}

/**
 * El "lanzador" que pide Misiles.lanza: un punto en la boca del VLS con la
 * proa hacia arriba (la normal de la base), en coordenadas del sistema.
 */
function lanzador(base, planeta, v, systemId) {
    const p = Puestos.aPlaneta(base, v.x, (v.y || 0) + 1.0, v.z);
    return {
        id: 'sam:' + base.id + ':' + v.id,
        name: 'la batería antiaérea',
        isNPC: true,
        systemId,
        x: planeta.x + p.x, y: planeta.y + p.y, z: planeta.z + p.z,
        headingX: base.nx, headingY: base.ny, headingZ: base.nz,
        vx: 0, vy: 0, vz: 0,
    };
}

module.exports = {
    MISIL_SAM, RADIO_AVISO, RADIO_FUEGO, TECHO, SUELO, RADIO_POSADA, RECARGA_VLS_S, MAX_EN_AIRE,
    relativa, zona, tick, lanzador,
};
