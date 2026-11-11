'use strict';

// ============================================================
//  PELIGROS DE LAS ESTACIONES ABANDONADAS
//
//  Los coloca el generador (estaciones.js, `peligros`) y aqui se simulan,
//  en el SERVIDOR y al mismo tic de 10 Hz que los enemigos:
//
//    arco       un arco electrico de pared a pared en un pasillo. Chasquea
//               a ratos (ARCO_PERIODO_MS, encendido ARCO_ACTIVO_MS): se
//               cruza esperando el momento.
//    radiacion  alrededor del nucleo de una sala: quita vida poco a poco
//               mientras se esta dentro.
//    vacio      una sala sin presion: quita vida salvo con el traje
//               sellado. Al entrar se gasta un parche_traje de la mochila
//               (eso lo hace server.js, que tiene la mochila) y sella el
//               traje SELLO_MS.
//    torreta    colgada en una esquina del techo: dispara a quien vea. Se
//               puede destruir a tiros.
//    mina       en el paso: al acercarse pita y a MINA_ESPERA_MS revienta.
//               Un tiro la revienta antes, desde lejos.
//
//  Los enemigos conocen su estacion y no los pisan: los peligros solo
//  hacen daño a los pilotos. Las minas reventadas y las torretas rotas se
//  apuntan en el evento (ev.peligrosFuera) y no vuelven.
//
//  Como estacion_ia.js, no manda mensajes: `tick` devuelve lo que pasa y
//  server.js lo reparte.
// ============================================================

const Estaciones = require('./estaciones.js');
const Ajustes = require('./ajustes');
const Armas = require('./armas_mano.js');

const ARCO_PERIODO_MS = 3200;
const ARCO_ACTIVO_MS = 1300;
// Un arco no te da en cada tic: un chispazo cada tanto mientras estes en el.
const ARCO_CADA_MS = 700;
const ARCO_ANCHO = 0.7;
const DANO_ARCO = { 1: 14, 2: 20, 3: 26 };

const RADIO_RADIACION = 2.8;
const DPS_RADIACION = { 1: 4, 2: 6, 3: 8 };

const DPS_VACIO = 7;
const SELLO_MS = 60000;

const MINA_RADIO_PISA = 1.6;
const MINA_ESPERA_MS = 900;
const MINA_RADIO_DANO = 4.0;
const DANO_MINA = { 1: 40, 2: 50, 3: 60 };
const MEDIDA_MINA = { x: 0.6, y: 0.3, z: 0.6 };

const SALUD_TORRETA = { 1: 40, 2: 55, 3: 70 };
const DANO_TORRETA = { 1: 5, 2: 7, 3: 9 };
const PUNTERIA_TORRETA = { 1: 0.5, 2: 0.58, 3: 0.66 };
const TORRETA_VISTA = 16;
const TORRETA_CADENCIA_MS = 900;
const TORRETA_REACCION_MS = 1000;
const MEDIDA_TORRETA = { x: 0.8, y: 0.8, z: 0.8 };


/** El estado de cada peligro que queda en pie (la primera vez). */
function prepara(inst) {
    if (inst.peligros) return inst.peligros;
    const fuera = new Set(Array.isArray(inst.ev.peligrosFuera) ? inst.ev.peligrosFuera : []);
    const nivel = inst.desc.nivel;
    inst.peligros = new Map();
    for (const p of inst.desc.peligros || []) {
        if (fuera.has(p.id)) continue;
        const e = { def: p, id: p.id, tipo: p.tipo };
        if (p.tipo === 'torreta') {
            Object.assign(e, { salud: SALUD_TORRETA[nivel] || 50, max: SALUD_TORRETA[nivel] || 50,
                hx: 0, hz: 1, blanco: null, desde: 0, ultimo: 0 });
        } else if (p.tipo === 'mina') {
            e.revienta = 0;
        }
        inst.peligros.set(p.id, e);
    }
    return inst.peligros;
}

function arcoActivo(p, ahora) {
    return ((ahora + (p.fase || 0)) % Ajustes.valor('est_arco_periodo_ms')) < Ajustes.valor('est_arco_activo_ms');
}

/** Si los pies (x, z) estan en la franja del arco. */
function enArco(p, x, z) {
    const C = Estaciones.CELDA;
    // eje 0: el arco va a lo largo de X y se cruza andando en Z.
    const a = p.eje === 0 ? Math.abs(z - p.pz) : Math.abs(x - p.px);
    const b = p.eje === 0 ? Math.abs(x - p.px) : Math.abs(z - p.pz);
    return a < ARCO_ANCHO && b < C / 2;
}

function enCelda(p, x, z) {
    const C = Estaciones.CELDA;
    return Math.abs(x - p.cx) <= C / 2 && Math.abs(z - p.cz) <= C / 2;
}

/** Donde esta el centro de su celda (lo guarda la primera vez). */
function centro(inst, p) {
    if (p.cx === undefined) {
        const c = inst.desc.celdas[p.celda];
        p.cx = c.x * Estaciones.CELDA;
        p.cz = c.z * Estaciones.CELDA;
    }
    return p;
}

function caja(e) {
    const p = e.def;
    if (e.tipo === 'mina') return { c: { x: p.px, y: MEDIDA_MINA.y / 2, z: p.pz }, s: MEDIDA_MINA };
    if (e.tipo === 'torreta') return { c: { x: p.px, y: p.py, z: p.pz }, s: MEDIDA_TORRETA };
    return null;
}

/**
 * Si un disparo de o en direccion d (unitaria) da antes de `tMax` a una
 * mina o una torreta: {t, id} o null.
 */
function blanco(inst, o, d, tMax) {
    let mejor = null;
    for (const e of prepara(inst).values()) {
        const k = caja(e);
        if (!k) continue;
        const t = Armas.rayoCaja(o, d, k.c, k.s);
        if (t < tMax && (!mejor || t < mejor.t)) mejor = { t, id: e.id };
    }
    return mejor;
}

/** Se quita un peligro para siempre (mina reventada, torreta rota). */
function quita(inst, id) {
    prepara(inst).delete(id);
    inst.ev.peligrosFuera = (inst.ev.peligrosFuera || []).concat([id]);
}

/**
 * Le dan un tiro. Una mina revienta en el proximo tic (lo resuelve `tick`,
 * para que haga daño igual que si la pisaran); una torreta pierde vida.
 * Devuelve {rota: bool} para las torretas.
 */
function golpea(inst, id, dano, ahora) {
    const e = prepara(inst).get(id);
    if (!e) return { rota: false };
    if (e.tipo === 'mina') {
        e.revienta = ahora;
        return { rota: false };
    }
    if (e.tipo === 'torreta') {
        e.salud = Math.max(0, e.salud - dano);
        if (e.salud <= 0) {
            quita(inst, id);
            return { rota: true, e };
        }
        // Quien le dispara ya esta a la vista: sin tiempo de reaccion.
        e.desde = Math.min(e.desde || ahora, ahora - Ajustes.valor('est_torreta_reaccion_ms'));
    }
    return { rota: false };
}

/**
 * Un tic. `jugadores`: [{id, x, y, z, moviendose}]. Devuelve
 *   danos:  [{id, dano, de, tipo}]       lo que quita a cada piloto
 *   disparos: [{por, arma, o, fin, que, id, dano}]  los de las torretas
 *   revientan: [{id, x, z}]             las minas que estallan
 *   enVacio: [idPiloto]                  quien esta en una sala sin presion
 *   zonas: {idPiloto: 'radiacion'|'vacio'|'arco'}  para el aviso del HUD
 */
function tick(inst, jugadores, dt, ahora, azar) {
    const out = { danos: [], disparos: [], revientan: [], enVacio: [], zonas: {} };
    const nivel = inst.desc.nivel;
    inst._chispa = inst._chispa || {};
    inst._dosis = inst._dosis || {};
    for (const e of Array.from(prepara(inst).values())) {
        const p = centro(inst, e.def);
        if (e.tipo === 'arco') {
            const activo = arcoActivo(p, ahora);
            for (const j of jugadores) {
                if (!enArco(p, j.x, j.z)) continue;
                out.zonas[j.id] = 'arco';
                const k = j.id + e.id;
                if (activo && ahora - (inst._chispa[k] || 0) >= Ajustes.valor('est_arco_cada_ms')) {
                    inst._chispa[k] = ahora;
                    out.danos.push({ id: j.id, dano: DANO_ARCO[nivel] || 14, de: 'Un arco eléctrico', tipo: 'arco' });
                }
            }
        } else if (e.tipo === 'radiacion' || e.tipo === 'vacio') {
            for (const j of jugadores) {
                const dentro = e.tipo === 'radiacion'
                    ? Math.hypot(j.x - p.px, j.z - p.pz) < RADIO_RADIACION
                    : enCelda(p, j.x, j.z);
                if (!dentro) continue;
                out.zonas[j.id] = e.tipo;
                if (e.tipo === 'vacio') { out.enVacio.push(j.id); continue; }
                // La dosis se acumula y se cobra por puntos enteros: a 10 Hz,
                // 0,4 de vida por tic serian diez mensajes por segundo.
                const k = j.id + e.id;
                inst._dosis[k] = (inst._dosis[k] || 0) + (DPS_RADIACION[nivel] || 4) * dt;
                if (inst._dosis[k] >= 2) {
                    const n = Math.floor(inst._dosis[k]);
                    inst._dosis[k] -= n;
                    out.danos.push({ id: j.id, dano: n, de: 'La radiación', tipo: 'radiacion' });
                }
            }
        } else if (e.tipo === 'mina') {
            if (!e.revienta) {
                for (const j of jugadores) {
                    if (Math.hypot(j.x - p.px, j.z - p.pz) < MINA_RADIO_PISA) {
                        e.revienta = ahora + Ajustes.valor('est_mina_espera_ms');
                        break;
                    }
                }
            }
            if (e.revienta && ahora >= e.revienta) {
                quita(inst, e.id);
                out.revientan.push({ id: e.id, x: p.px, z: p.pz });
                for (const j of jugadores) {
                    const d = Math.hypot(j.x - p.px, j.z - p.pz);
                    if (d >= Ajustes.valor('est_mina_radio')) continue;
                    // La onda no atraviesa paredes.
                    if (!Estaciones.aLaVista(inst, { x: p.px, y: 0.4, z: p.pz }, { x: j.x, y: (j.y || 0) + 0.9, z: j.z })) continue;
                    const dano = Math.round((DANO_MINA[nivel] || 40) * (1 - d / Ajustes.valor('est_mina_radio') * 0.7));
                    out.danos.push({ id: j.id, dano, de: 'Una mina', tipo: 'mina' });
                }
            }
        } else if (e.tipo === 'torreta') {
            torreta(inst, e, jugadores, ahora, azar, nivel, out);
        }
    }
    return out;
}

function torreta(inst, e, jugadores, ahora, azar, nivel, out) {
    const p = e.def;
    const boca = { x: p.px, y: p.py - 0.25, z: p.pz };
    let mejor = null;
    let dMejor = Infinity;
    for (const j of jugadores) {
        const d = Math.hypot(j.x - p.px, j.z - p.pz);
        if (d > Ajustes.valor('est_torreta_vista') || d >= dMejor) continue;
        if (!Estaciones.aLaVista(inst, boca, { x: j.x, y: (j.y || 0) + 1.2, z: j.z })) continue;
        mejor = j;
        dMejor = d;
    }
    if (!mejor) {
        e.blanco = null;
        e.desde = 0;
        return;
    }
    if (e.blanco !== mejor.id) {
        e.blanco = mejor.id;
        e.desde = ahora;
    }
    const dx = mejor.x - p.px;
    const dz = mejor.z - p.pz;
    const l = Math.hypot(dx, dz) || 1;
    e.hx = dx / l;
    e.hz = dz / l;
    if (ahora - e.desde < Ajustes.valor('est_torreta_reaccion_ms') || ahora - e.ultimo < Ajustes.valor('est_torreta_cadencia_ms')) return;
    e.ultimo = ahora;
    const pecho = { x: mejor.x, y: (mejor.y || 0) + 1.2, z: mejor.z };
    let d = Armas.normaliza({ x: pecho.x - boca.x, y: pecho.y - boca.y, z: pecho.z - boca.z });
    const acierta = Math.max(0.15, (PUNTERIA_TORRETA[nivel] || 0.5) - dMejor / Ajustes.valor('est_torreta_vista') * 0.3
        - (mejor.moviendose ? 0.12 : 0));
    if (azar() > acierta) {
        const lado = azar() < 0.5 ? -1 : 1;
        d = Armas.normaliza({ x: d.x + d.z * lado * 0.12, y: d.y + 0.05, z: d.z - d.x * lado * 0.12 });
    }
    const imp = Armas.impacto(boca, d, Ajustes.valor('est_torreta_vista') + 4, Estaciones.solidos(inst),
        jugadores.map((j) => ({ id: j.id, x: j.x, y: j.y || 0, z: j.z })));
    out.disparos.push({
        por: 't:' + e.id, arma: 'torreta', o: boca, que: imp.que, id: imp.id,
        dano: DANO_TORRETA[nivel] || 6,
        fin: { x: boca.x + d.x * imp.t, y: boca.y + d.y * imp.t, z: boca.z + d.z * imp.t },
    });
}

/** Lo que ven los de dentro, en s_estacion_estado. */
function paraCliente(inst, ahora) {
    const arcos = [];
    const minas = [];
    const torretas = [];
    for (const e of prepara(inst).values()) {
        if (e.tipo === 'arco' && arcoActivo(e.def, ahora)) arcos.push(e.id);
        else if (e.tipo === 'mina' && e.revienta) minas.push(e.id);
        else if (e.tipo === 'torreta') {
            torretas.push({ id: e.id, hx: Number(e.hx.toFixed(3)), hz: Number(e.hz.toFixed(3)),
                salud: e.salud, max: e.max, ve: !!e.blanco });
        }
    }
    return { arcos, minas, torretas };
}

/** Los ids que ya no estan (para quien entra). */
function fuera(inst) {
    return Array.isArray(inst.ev.peligrosFuera) ? inst.ev.peligrosFuera : [];
}


module.exports = {
    // Para el mando de eventos (ajustes_tablas.js).
    DANO_TORRETA, PUNTERIA_TORRETA,
    ARCO_PERIODO_MS,
    ARCO_ACTIVO_MS,
    ARCO_CADA_MS,
    DANO_ARCO,
    RADIO_RADIACION,
    DPS_RADIACION,
    DPS_VACIO,
    SELLO_MS,
    MINA_RADIO_PISA,
    MINA_ESPERA_MS,
    MINA_RADIO_DANO,
    DANO_MINA,
    SALUD_TORRETA,
    TORRETA_VISTA,
    prepara,
    arcoActivo,
    enArco,
    blanco,
    golpea,
    tick,
    paraCliente,
    fuera,
};
