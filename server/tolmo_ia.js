'use strict';

// ============================================================
//  EL TOLMO: lo que piensa y lo que hace (28/10/2026)
//
//  La bestia de cueva que guarda el cofre (blender/tolmo.py; en el cliente, Tolmo.gd). Todo en el
//  marco del interior de su cueva (server/cuevas.js): x, z en el suelo, y arriba.
//
//   dormido   en el nido. Se despierta si alguien se le acerca a menos de `tolmo_despierta_m`, si
//             suena un disparo en la guarida o si le dan.
//   despierta la animación de despertar (se levanta y brama).
//   alerta    mira al más cercano de los que están en la guarida y decide:
//               - a menos de `tolmo_zarpazo_m`, zarpazo (daño en un arco por delante);
//               - hasta 45 m y con la piedra lista, LANZA una piedra: tiro parabólico a donde va a
//                 estar el blanco; la piedra vuela en el servidor y daña al que alcanza (o al que
//                 está cerca de donde cae);
//               - si no, se acerca andando, o a la carga si está a media distancia.
//   brama     al despertar y una vez al bajar a media vida: se yergue, ruge y remata con un
//             puñetazo al suelo que daña a los que están a menos de 9 m.
//   herido    cada 450 de daño se tambalea (golpe), salvo a mitad de un ataque.
//   muerto    la muerte; se queda así hasta que la cueva se repone.
//
//  NUNCA SALE DE LA GUARIDA (decisión del usuario): se mueve dentro de su radio, y si no queda nadie
//  dentro vuelve al nido y se duerme.
//
//  Los tiempos de cada acción salen de las animaciones (client/assets/fauna/tolmo/tolmo_datos.json,
//  que escribe blender/tolmo_exportar.py): cuánto dura, en qué fotograma suelta la piedra o golpea.
// ============================================================

const path = require('path');
const fs = require('fs');
const Ajustes = require('./ajustes');

let DATOS = null;
function datos() {
    if (!DATOS) {
        try {
            DATOS = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'client', 'assets', 'fauna', 'tolmo', 'tolmo_datos.json'), 'utf8'));
        } catch (e) {
            DATOS = { fps: 30, acciones: {} };
        }
    }
    return DATOS;
}
/** Duración (s) de una acción y el segundo de su suceso (suelta, golpe). */
function dura(n) { const a = datos().acciones[n]; return a ? a.fotogramas / (datos().fps || 30) : 2.0; }
function marca(n, k) { const a = datos().acciones[n]; return a && a[k] != null ? a[k] / (datos().fps || 30) : dura(n) * 0.5; }
function velocidad(n) { const a = datos().acciones[n]; return (a && a.velocidad) || 0; }

const GIRO = 70 * Math.PI / 180;         // rad/s que gira como mucho
const LANZA_M = 45;                       // hasta donde lanza piedras
const CARGA_M = [12, 30];                 // entre estas distancias carga en vez de andar
const ESPERA_LANZA = 6.5;                 // s entre dos piedras
const SOLO = 8.0;                         // s sin nadie en la guarida para volver a dormir
const TAMBALEA = 450;                     // daño acumulado que le hace tambalearse
const G = 9.8;
const MANO = { x: 1.9, y: 7.2, z: 1.2 };  // de dónde sale la piedra (marco del tolmo: z delante)
const R_PIEDRA = 0.65;
const PUNO_M = 9;

const angDif = (a, b) => { let d = a - b; while (d > Math.PI) d -= 2 * Math.PI; while (d < -Math.PI) d += 2 * Math.PI; return d; };

/** El tolmo de una cueva (de su guarida y de su estado guardado). */
function crea(cv, muerto = false) {
    const g = cv.guarida;
    return {
        cv,
        estado: muerto ? 'muerto' : 'dormido',
        x: g.tolmo.x, y: g.tolmo.y, z: g.tolmo.z,
        // yaw: el frente del tolmo (+Z de sus animaciones en Blender, -Z en glTF) en el marco del interior
        yaw: g.tolmo.yaw,
        anim: muerto ? 'muerte' : 'dormido',
        animDesde: Date.now(),
        animHasta: 0,
        salud: muerto ? 0 : Ajustes.valor('tolmo_salud'),
        max: Ajustes.valor('tolmo_salud'),
        objetivo: null,
        listoLanza: 0,
        soloDesde: 0,
        bramoMitad: false,
        acumulado: 0,
        sucesoHecho: false,
        piedras: [],
        siguientePiedra: 1,
    };
}

function pon(inst, anim, ahora, durar = 0) {
    inst.anim = anim;
    inst.animDesde = ahora;
    inst.animHasta = durar > 0 ? ahora + durar * 1000 : 0;
    inst.sucesoHecho = false;
}

/** Frente del tolmo en el suelo: (sin yaw, cos yaw) en el marco del interior. */
function frente(inst) { return { x: Math.sin(inst.yaw), z: Math.cos(inst.yaw) }; }

/** Mano de la piedra en el marco del interior. */
function mano(inst) {
    const c = Math.cos(inst.yaw), s = Math.sin(inst.yaw);
    return { x: inst.x + MANO.x * c + MANO.z * s, y: inst.y + MANO.y, z: inst.z - MANO.x * s + MANO.z * c };
}

/**
 * Ruido en la guarida (un disparo, `x,z` donde suena): despierta al dormido.
 */
function ruido(inst, ahora) {
    if (inst.estado === 'dormido') despierta(inst, ahora);
}

function despierta(inst, ahora) {
    inst.estado = 'despierta';
    pon(inst, 'despertar', ahora, dura('despertar'));
}

/** Le dan: daño `d` (ya con el multiplicador de la cabeza). Devuelve { muerto, salud }. */
function dana(inst, d, ahora) {
    if (inst.estado === 'muerto') return { muerto: false, salud: 0 };
    inst.salud = Math.max(0, inst.salud - d);
    if (inst.salud <= 0) {
        inst.estado = 'muerto';
        pon(inst, 'muerte', ahora, 0);
        inst.piedras = [];
        return { muerto: true, salud: 0 };
    }
    if (inst.estado === 'dormido') despierta(inst, ahora);
    inst.acumulado += d;
    if (inst.acumulado >= TAMBALEA && ['alerta', 'anda', 'carga', 'gira'].includes(inst.estado)) {
        inst.acumulado = 0;
        inst.estado = 'herido';
        pon(inst, 'golpe', ahora, dura('golpe'));
    }
    return { muerto: false, salud: inst.salud };
}

/**
 * Su cuerpo, para los disparos: cápsulas en el marco del interior [{a, b, r, cabeza}].
 * Dormido va tumbado y más bajo; de pie, el tronco inclinado hacia delante y la cabeza por delante.
 */
function cuerpo(inst) {
    const c = Math.cos(inst.yaw), s = Math.sin(inst.yaw);
    const w = (x, y, z) => ({ x: inst.x + x * c + z * s, y: inst.y + y, z: inst.z - x * s + z * c });
    if (inst.estado === 'dormido' || inst.estado === 'muerto') {
        return [{ a: w(0, 1.6, -2.0), b: w(0, 2.8, 2.0), r: 2.4, cabeza: false },
            { a: w(0, 3.0, 3.0), b: w(0, 3.0, 3.6), r: 1.1, cabeza: true }];
    }
    return [{ a: w(0, 2.2, -1.4), b: w(0, 6.6, 1.3), r: 2.5, cabeza: false },
        { a: w(-2.9, 1.0, 2.4), b: w(-2.4, 6.6, 1.2), r: 0.95, cabeza: false },     // brazos
        { a: w(2.9, 1.0, 2.4), b: w(2.4, 6.6, 1.2), r: 0.95, cabeza: false },
        { a: w(0, 6.2, 3.1), b: w(0, 6.0, 4.3), r: 1.0, cabeza: true }];
}

/** Distancia del rayo (o, d unitario, hasta `t`) al segmento a-b. Devuelve {dist, t} del punto más cercano. */
function rayoSegmento(o, d, tmax, a, b) {
    const u = { x: b.x - a.x, y: b.y - a.y, z: b.z - a.z };
    const w = { x: o.x - a.x, y: o.y - a.y, z: o.z - a.z };
    const A = d.x * d.x + d.y * d.y + d.z * d.z, B = d.x * u.x + d.y * u.y + d.z * u.z;
    const C = u.x * u.x + u.y * u.y + u.z * u.z, D = d.x * w.x + d.y * w.y + d.z * w.z;
    const E = u.x * w.x + u.y * w.y + u.z * w.z;
    const den = A * C - B * B;
    let t = den > 1e-9 ? (B * E - C * D) / den : 0;
    t = Math.max(0, Math.min(tmax, t));
    let k = C > 1e-9 ? (B * t + E) / C : 0;
    k = Math.max(0, Math.min(1, k));
    // reproyecta t con el k recortado
    const q = { x: a.x + u.x * k, y: a.y + u.y * k, z: a.z + u.z * k };
    t = Math.max(0, Math.min(tmax, (q.x - o.x) * d.x + (q.y - o.y) * d.y + (q.z - o.z) * d.z));
    const p = { x: o.x + d.x * t, y: o.y + d.y * t, z: o.z + d.z * t };
    return { dist: Math.hypot(p.x - q.x, p.y - q.y, p.z - q.z), t };
}

/** ¿El tiro (origen o, dirección d, alcance) le da? { t, cabeza } o null. */
function impacto(inst, o, d, alcance) {
    if (inst.estado === 'muerto') return null;
    let mejor = null;
    for (const cap of cuerpo(inst)) {
        const r = rayoSegmento(o, d, alcance, cap.a, cap.b);
        if (r.dist <= cap.r && (!mejor || r.t < mejor.t)) mejor = { t: r.t, cabeza: cap.cabeza };
    }
    return mejor;
}

/** La velocidad para que la piedra que sale de `p0` caiga en `p1` (tiro bajo; si no llega, a 45°). */
function tiro(p0, p1, v) {
    const dx = p1.x - p0.x, dz = p1.z - p0.z, dy = p1.y - p0.y;
    const h = Math.hypot(dx, dz) || 0.01;
    const v2 = v * v;
    const disc = v2 * v2 - G * (G * h * h + 2 * dy * v2);
    const ang = disc >= 0 ? Math.atan((v2 - Math.sqrt(disc)) / (G * h)) : Math.PI / 4;
    return { x: dx / h * v * Math.cos(ang), y: v * Math.sin(ang), z: dz / h * v * Math.cos(ang) };
}

/**
 * Un paso. `jugadores`: los que están en la cueva [{id, x, y, z, enGuarida}] (marco del interior).
 * Devuelve { sucesos: [...] } con lo que hay que contar o aplicar:
 *   { que: 'dano', id, dano, por }     un jugador recibe daño
 *   { que: 'piedra', piedra }          sale una piedra (para el cliente)
 *   { que: 'impacto', id, p }          una piedra cae o da
 *   { que: 'puno', p }                 el puñetazo al suelo
 *   { que: 'zarpazo' }                 el zarpazo golpea (para el sonido)
 */
function tick(inst, jugadores, dt, ahora, azar = Math.random) {
    const sucesos = [];
    piedras(inst, jugadores, dt, ahora, sucesos);
    if (inst.estado === 'muerto') return { sucesos };
    const g = inst.cv.guarida;
    const enSala = jugadores.filter((j) => j.enGuarida);
    // el más cercano de la guarida
    let obj = null, dObj = Infinity;
    for (const j of enSala) {
        const d = Math.hypot(j.x - inst.x, j.z - inst.z);
        if (d < dObj) { dObj = d; obj = j; }
    }
    inst.objetivo = obj ? obj.id : null;
    const t = (ahora - inst.animDesde) / 1000;
    const acaba = inst.animHasta && ahora >= inst.animHasta;

    switch (inst.estado) {
    case 'dormido': {
        if (obj && dObj < Ajustes.valor('tolmo_despierta_m')) despierta(inst, ahora);
        return { sucesos };
    }
    case 'despierta':
        if (acaba) { inst.estado = 'brama'; pon(inst, 'bramido', ahora, dura('bramido')); }
        return { sucesos };
    case 'brama':
        if (!inst.sucesoHecho && t >= marca('bramido', 'golpe')) {
            inst.sucesoHecho = true;
            const p = { x: inst.x + frente(inst).x * 3, y: inst.y, z: inst.z + frente(inst).z * 3 };
            sucesos.push({ que: 'puno', p });
            for (const j of jugadores) {
                const d = Math.hypot(j.x - p.x, j.z - p.z);
                if (d < PUNO_M) sucesos.push({ que: 'dano', id: j.id, dano: Math.round(Ajustes.valor('tolmo_dano_puno') * (1 - d / PUNO_M * 0.6)), por: 'El tolmo' });
            }
        }
        if (acaba) inst.estado = 'alerta';
        return { sucesos };
    case 'herido':
        if (acaba) inst.estado = 'alerta';
        return { sucesos };
    case 'zarpazo':
        if (!inst.sucesoHecho && t >= marca('zarpazo', 'golpe')) {
            inst.sucesoHecho = true;
            sucesos.push({ que: 'zarpazo' });
            const f = frente(inst);
            for (const j of jugadores) {
                const dx = j.x - inst.x, dz = j.z - inst.z;
                const d = Math.hypot(dx, dz);
                if (d < Ajustes.valor('tolmo_zarpazo_m') + 1.5 && (dx * f.x + dz * f.z) / (d || 1) > Math.cos(75 * Math.PI / 180)) {
                    sucesos.push({ que: 'dano', id: j.id, dano: Ajustes.valor('tolmo_dano_zarpazo'), por: 'El tolmo' });
                }
            }
        }
        if (acaba) inst.estado = 'alerta';
        return { sucesos };
    case 'lanza':
        if (!inst.sucesoHecho && t >= marca('lanzar', 'suelta')) {
            inst.sucesoHecho = true;
            const blanco = jugadores.find((j) => j.id === inst.lanzaA) || obj;
            if (blanco) {
                const p0 = mano(inst);
                const v = Ajustes.valor('tolmo_piedra_vel');
                // adónde va a estar: su velocidad de los últimos pasos por lo que tardará la piedra
                const vuelo = Math.hypot(blanco.x - p0.x, blanco.z - p0.z) / (v * 0.8);
                const p1 = { x: blanco.x + (blanco.vx || 0) * vuelo, y: blanco.y + 1.0, z: blanco.z + (blanco.vz || 0) * vuelo };
                const pd = { id: inst.siguientePiedra++, x: p0.x, y: p0.y, z: p0.z, v: tiro(p0, p1, v), desde: ahora };
                inst.piedras.push(pd);
                sucesos.push({ que: 'piedra', piedra: pd });
            }
        }
        if (acaba) inst.estado = 'alerta';
        return { sucesos };
    default:
        break;
    }

    // ---- alerta, anda, carga, gira: decidir ----
    if (!obj) {
        // solo: vuelve al nido y se duerme
        if (!inst.soloDesde) inst.soloDesde = ahora;
        const nido = g.tolmo;
        const d = Math.hypot(nido.x - inst.x, nido.z - inst.z);
        if (d > 1.0) {
            camina(inst, nido, d, dt, ahora, false, 0.3);
        } else if (ahora - inst.soloDesde > SOLO * 1000) {
            inst.estado = 'dormido';
            inst.yaw = g.tolmo.yaw;
            pon(inst, 'dormido', ahora, 0);
            inst.salud = Math.min(inst.max, inst.salud + inst.max * 0.25);     // descansa algo
        } else if (inst.anim !== 'reposo') {
            inst.estado = 'alerta';
            pon(inst, 'reposo', ahora, 0);
        }
        return { sucesos };
    }
    inst.soloDesde = 0;
    // a media vida, brama una vez
    if (!inst.bramoMitad && inst.salud < inst.max * 0.5) {
        inst.bramoMitad = true;
        inst.estado = 'brama';
        pon(inst, 'bramido', ahora, dura('bramido'));
        return { sucesos };
    }
    const quiere = Math.atan2(obj.x - inst.x, obj.z - inst.z);
    const giro = angDif(quiere, inst.yaw);
    if (dObj < Ajustes.valor('tolmo_zarpazo_m')) {
        if (Math.abs(giro) > 0.5) return gira(inst, giro, dt, ahora, { sucesos });
        inst.estado = 'zarpazo';
        pon(inst, 'zarpazo', ahora, dura('zarpazo'));
        return { sucesos };
    }
    if (dObj < LANZA_M && ahora >= inst.listoLanza) {
        if (Math.abs(giro) > 0.35) return gira(inst, giro, dt, ahora, { sucesos });
        inst.estado = 'lanza';
        inst.lanzaA = obj.id;
        inst.listoLanza = ahora + (ESPERA_LANZA + azar() * 2.5) * 1000;
        pon(inst, 'lanzar', ahora, dura('lanzar'));
        return { sucesos };
    }
    camina(inst, obj, dObj, dt, ahora, dObj > CARGA_M[0] && dObj < CARGA_M[1]);
    return { sucesos };
}

function gira(inst, giro, dt, ahora, r) {
    inst.yaw += Math.sign(giro) * Math.min(Math.abs(giro), GIRO * dt);
    const anim = giro > 0 ? 'girar_izq' : 'girar_der';
    if (inst.anim !== anim) { inst.estado = 'gira'; pon(inst, anim, ahora, 0); }
    return r;
}

/** Hacia `meta` sin salir de la guarida, andando o a la carga; se para a `parar` m de ella. */
function camina(inst, meta, d, dt, ahora, aCarga, parar = 2.0) {
    const g = inst.cv.guarida;
    const quiere = Math.atan2(meta.x - inst.x, meta.z - inst.z);
    const giro = angDif(quiere, inst.yaw);
    inst.yaw += Math.sign(giro) * Math.min(Math.abs(giro), GIRO * dt * (aCarga ? 0.7 : 1));
    // solo avanza si mira más o menos hacia allí
    if (Math.abs(giro) > 1.0) {
        const anim = giro > 0 ? 'girar_izq' : 'girar_der';
        if (inst.anim !== anim) { inst.estado = 'gira'; pon(inst, anim, ahora, 0); }
        return;
    }
    const anim = aCarga ? 'carga' : 'andar';
    const v = velocidad(anim) || (aCarga ? 6 : 2);
    const paso = Math.min(v * dt, Math.max(0, d - parar));
    let nx = inst.x + Math.sin(inst.yaw) * paso, nz = inst.z + Math.cos(inst.yaw) * paso;
    // dentro de la guarida
    const cx = g.centro.x, cz = g.centro.z;
    const dc = Math.hypot(nx - cx, nz - cz);
    if (dc > g.radio) { nx = cx + (nx - cx) / dc * g.radio; nz = cz + (nz - cz) / dc * g.radio; }
    inst.x = nx; inst.z = nz;
    if (inst.anim !== anim) { inst.estado = aCarga ? 'carga' : 'anda'; pon(inst, anim, ahora, 0); }
}

/** Las piedras en vuelo: gravedad, y dan al que alcanzan o caen al suelo de la guarida. */
function piedras(inst, jugadores, dt, ahora, sucesos) {
    const suelo = inst.cv.guarida.centro.y;
    for (const p of inst.piedras.slice()) {
        const pasos = 3;
        let fin = null;
        for (let k = 0; k < pasos && !fin; k++) {
            const h = dt / pasos;
            p.v.y -= G * h;
            p.x += p.v.x * h; p.y += p.v.y * h; p.z += p.v.z * h;
            for (const j of jugadores) {
                if (Math.hypot(j.x - p.x, j.y + 1.0 - p.y, j.z - p.z) < R_PIEDRA + 0.6) { fin = { id: j.id, lleno: true }; break; }
            }
            if (!fin && p.y <= suelo + R_PIEDRA) fin = { id: '', lleno: false };
            if (!fin && ahora - p.desde > 6000) fin = { id: '', lleno: false, perdida: true };
        }
        if (!fin) continue;
        inst.piedras.splice(inst.piedras.indexOf(p), 1);
        if (fin.perdida) continue;
        const dano = Ajustes.valor('tolmo_dano_piedra');
        if (fin.lleno) {
            sucesos.push({ que: 'dano', id: fin.id, dano, por: 'Una piedra del tolmo' });
        } else {
            // al caer, salpica de esquirlas a los que están cerca
            for (const j of jugadores) {
                const d = Math.hypot(j.x - p.x, j.z - p.z);
                if (d < 3.0) sucesos.push({ que: 'dano', id: j.id, dano: Math.round(dano * 0.45 * (1 - d / 3.0)), por: 'Una piedra del tolmo' });
            }
        }
        sucesos.push({ que: 'impacto', piedra: p.id, id: fin.id, p: { x: p.x, y: p.y, z: p.z } });
    }
}

/** Lo que el cliente necesita para verlo: dónde, hacia dónde, qué animación y desde cuándo. */
function paraCliente(inst, ahora = Date.now()) {
    const r2 = (v) => Math.round(v * 100) / 100;
    return { x: r2(inst.x), y: r2(inst.y), z: r2(inst.z), yaw: Math.round(inst.yaw * 1000) / 1000,
        estado: inst.estado, anim: inst.anim, t: Math.max(0, (ahora - inst.animDesde) / 1000),
        salud: Math.round(inst.salud), max: inst.max };
}

module.exports = { crea, tick, dana, ruido, impacto, cuerpo, paraCliente, tiro, dura, marca, mano, _datos: datos };
