'use strict';

// ============================================================
//  EL ARBITRO DEL COMBATE A PIE
//
//      node server/tests/arbitro_combate.js            (todo)
//      node server/tests/arbitro_combate.js --rapido   (menos semillas)
//
//  Un banco ADVERSARIAL: en vez de comprobar que cada pieza hace lo que dice,
//  pone un piloto-bot a pelear de verdad contra la IA de las estaciones
//  abandonadas (estacion_ia.js, tambien el interior de las bases) y la de los
//  guardias de fuera de las bases del desierto (base_ia.js), con las armas
//  de armas_mano.js, y busca lo que un jugador notaria y le haria decir "esto
//  esta roto" o "esto es injusto":
//
//    TRAMPAS DE LA IA   tiros que atraviesan paredes, enemigos que cruzan
//                       muebles o se quedan clavados, que aciertan detras
//                       de una cobertura o que te matan antes de verlos.
//    JUSTICIA           el primer tiro al descubrirte no debe acertar casi
//                       nunca (aviso), el francotirador avisa antes de
//                       disparar, y el tiempo en morir (TTK) no baja de lo
//                       que da tiempo a reaccionar.
//    QUE SE PUEDA GANAR un bot con punteria humana gana la mayoria de duelos
//                       uno contra uno, y todos los enemigos de cada mision
//                       se pueden alcanzar (las bases se pueden limpiar).
//    SENSACION AAA      los enemigos se mueven en combate (no son estatuas),
//                       se cubren al recargar o al sentir los tiros cerca,
//                       y gritan lo que hacen.
//    REGISTRO DE TIROS  la caja de impacto respeta al agachado, la cabeza es
//                       la cabeza, la dispersion es la misma en el cliente y
//                       en el servidor (semilla), y un tiro bien apuntado a
//                       lo que se VE en pantalla (100-150 ms en el pasado)
//                       acierta: compensacion de latencia.
//
//  Cada prueba dice OK o MAL con su numero, y al final un veredicto. Sale con
//  1 si hay algun MAL, para que lo vea quien lo lance.
// ============================================================

process.env.NAVES_DATA = process.env.NAVES_DATA || require('path').join(require('os').tmpdir(), 'naves_arbitro');

const Armas = require('../armas_mano.js');
const Estaciones = require('../estaciones.js');
const EIA = require('../estacion_ia.js');
const Bases = require('../bases.js');
const BIA = require('../base_ia.js');
const Ajustes = require('../ajustes');

const RAPIDO = process.argv.includes('--rapido');
const DT = 0.1;
const LAG_MS = 150;            // lo que va el cliente por detras (interpolacion + medio ping)
const REACCION_BOT = 0.25;     // s: lo que tarda el bot en reaccionar
const SALUD_PIE = 100;

let fallos = 0;
const informe = [];
function comprueba(grupo, nombre, ok, detalle) {
    if (!ok) fallos++;
    informe.push({ grupo, nombre, ok, detalle });
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  [' + grupo + '] ' + nombre + (detalle ? '   ' + detalle : ''));
}

function azarFijo(semilla) {
    let s = semilla >>> 0 || 1;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}
function gauss(azar) {
    return Math.sqrt(-2 * Math.log(Math.max(1e-9, azar()))) * Math.cos(2 * Math.PI * azar());
}
const pct = (a, b) => (b > 0 ? Math.round(a / b * 100) : 0) + '%';
const media = (l) => (l.length ? l.reduce((s, v) => s + v, 0) / l.length : 0);

// ------------------------------------------------------------
//  El disparo del piloto, como lo hace el servidor (juego/estaciones.js y
//  juego/bases.js), con la compensacion de latencia si la IA la tiene.
// ------------------------------------------------------------

function dispersion(def, estado) {
    if (Armas.dispersionTiro) return Armas.dispersionTiro(def, estado);
    return Armas.dispersionDe(def, !!estado.apunta);
}

function desvio(d, ang, semilla, azar) {
    if (Armas.desviaSemilla && semilla != null) return Armas.desviaSemilla(d, ang, semilla);
    return Armas.desvia(d, ang, azar);
}

/** Blancos de la IA tal como estaban hace `lagMs` (o ahora, si no guarda historia). */
function blancos(IA, inst, ahora, lagMs) {
    return IA.comoBlancos(inst, ahora - lagMs);
}

// ------------------------------------------------------------
//  1. REGISTRO DE TIROS (geometria pura)
// ------------------------------------------------------------
console.log('\n== Registro de tiros ==');
{
    const o = { x: 0, y: 1.5, z: -10 };
    const d = { x: 0, y: 0, z: 1 };
    const de = Armas.impacto(o, d, 50, [], [{ id: 'a', x: 0, y: 0, z: 0 }]);
    comprueba('registro', 'un tiro a 1,5 m da a una persona de pie', de.que === 'persona');
    const ag = Armas.impacto(o, d, 50, [], [{ id: 'a', x: 0, y: 0, z: 0, agacha: true }]);
    comprueba('registro', 'el mismo tiro pasa por encima de uno agachado', ag.que !== 'persona',
        'da en: ' + ag.que);
    const bajo = Armas.impacto({ x: 0, y: 0.9, z: -10 }, d, 50, [], [{ id: 'a', x: 0, y: 0, z: 0, agacha: true }]);
    comprueba('registro', 'y a 0,9 m si le da al agachado', bajo.que === 'persona');
    const cab = Armas.impacto({ x: 0, y: 1.68, z: -10 }, d, 50, [], [{ id: 'a', x: 0, y: 0, z: 0 }]);
    comprueba('registro', 'a 1,68 m es la cabeza', cab.que === 'persona' && cab.cabeza);
    const hombro = Armas.impacto({ x: 0.36, y: 1.62, z: -10 }, d, 50, [], [{ id: 'a', x: 0, y: 0, z: 0 }]);
    comprueba('registro', 'el hombro a la altura de la cabeza NO es la cabeza', !(hombro.que === 'persona' && hombro.cabeza),
        hombro.que + (hombro.cabeza ? ' (cabeza)' : ''));
    const pecho = Armas.impacto({ x: 0, y: 1.3, z: -10 }, d, 50, [], [{ id: 'a', x: 0, y: 0, z: 0 }]);
    comprueba('registro', 'a 1,3 m es el pecho, no la cabeza', pecho.que === 'persona' && !pecho.cabeza);
    const cabAg = Armas.impacto({ x: 0, y: 1.12, z: -10 }, d, 50, [], [{ id: 'a', x: 0, y: 0, z: 0, agacha: true }]);
    comprueba('registro', 'la cabeza del agachado esta mas baja (1,12 m)', cabAg.que === 'persona' && cabAg.cabeza);
    const pierna = Armas.impacto({ x: 0, y: 0.45, z: -10 }, d, 50, [], [{ id: 'a', x: 0, y: 0, z: 0 }]);
    comprueba('registro', 'las piernas cuentan menos', pierna.que === 'persona' && (pierna.zona === 'piernas'),
        'zona: ' + (pierna.zona || 'sin zonas'));
}
{
    // Dispersion con semilla: el cliente pinta el rayo donde va de verdad.
    const ok = typeof Armas.desviaSemilla === 'function'
        && JSON.stringify(Armas.desviaSemilla({ x: 0, y: 0, z: -1 }, 0.05, 12345))
            === JSON.stringify(Armas.desviaSemilla({ x: 0, y: 0, z: -1 }, 0.05, 12345));
    comprueba('registro', 'la dispersion sale de una semilla (cliente y servidor ven el mismo tiro)', ok);
    if (Armas.desviaSemilla) {
        // Los vectores de referencia que tambien comprueba el cliente (fps/Balistica.gd).
        const v = Armas.desviaSemilla({ x: 0, y: 0, z: -1 }, 0.05, 777);
        const ang = Math.acos(Math.max(-1, Math.min(1, -v.z)));
        comprueba('registro', 'y no se sale del cono', ang <= 0.0501, 'ang ' + ang.toFixed(4));
    }
    const def = Armas.ARMAS.rifle_pulsos;
    if (Armas.dispersionTiro) {
        const quieto = Armas.dispersionTiro(def, { apunta: true });
        const corre = Armas.dispersionTiro(def, { apunta: false, mueve: 1 });
        const caliente = Armas.dispersionTiro(def, { apunta: false, calor: 1 });
        const agachado = Armas.dispersionTiro(def, { apunta: true, agacha: true });
        comprueba('registro', 'apuntar quieto < cadera; moverse y la rafaga abren el cono',
            quieto < Armas.dispersionTiro(def, {}) && corre > Armas.dispersionTiro(def, {}) && caliente > Armas.dispersionTiro(def, {}),
            [quieto, corre, caliente].map((x) => x.toFixed(4)).join(' / '));
        comprueba('registro', 'agachado se apunta mejor', agachado < quieto);
    } else {
        comprueba('registro', 'la dispersion depende de moverse, la rafaga y agacharse', false, 'solo apuntar/cadera');
    }
}

// ------------------------------------------------------------
//  2. ESTACIONES (y el interior de las bases)
// ------------------------------------------------------------

/**
 * Si el centro del cuerpo de `e` (a la altura de la rodilla o de la cintura)
 * esta dentro de algo solido: eso es atravesar un mueble. (Rozar una esquina
 * con un rayo infinitamente fino, no.) Las correderas no cuentan: se abren.
 */
function dentroDeSolido(inst, e) {
    return Estaciones.solidos(inst).some((k) => !k.corredera
        && Math.abs(e.x - k.c.x) < k.s.x / 2 - 0.02 && Math.abs(e.z - k.c.z) < k.s.z / 2 - 0.02
        && [0.5, 1.2].some((y) => Math.abs(y - k.c.y) < k.s.y / 2));
}

/** Si cabe una persona (capsula de 0,4 m) en p: no dentro de la columna del reactor. */
function cabe(inst, p) {
    return !Estaciones.solidos(inst).some((k) => !k.corredera
        && Math.abs(p.x - k.c.x) < k.s.x / 2 + 0.42 && Math.abs(p.z - k.c.z) < k.s.z / 2 + 0.42
        && k.c.y - k.s.y / 2 < 1.7 && k.c.y + k.s.y / 2 > 0.2);
}

/** Un sitio a 6-14 m del enemigo `e` que el enemigo ve (y el bot a el). */
function sitioFrente(inst, e, azar) {
    const C = Estaciones.CELDA;
    const op = [];
    for (const c of inst.desc.celdas) {
        for (const [ox, oz] of [[0, 0], [1.5, 0], [-1.5, 0], [0, 1.5], [0, -1.5]]) {
            const p = { x: c.x * C + ox, y: 0, z: c.z * C + oz };
            const d = Math.hypot(p.x - e.x, p.z - e.z);
            if (d < 6 || d > 14) continue;
            if (!cabe(inst, p)) continue;
            if (!Estaciones.aLaVista(inst, { x: e.x, y: Armas.OJOS, z: e.z }, { x: p.x, y: 1.2, z: p.z })) continue;
            if (!Estaciones.aLaVista(inst, { x: p.x, y: Armas.OJOS, z: p.z }, { x: e.x, y: 1.2, z: e.z })) continue;
            op.push(p);
        }
    }
    return op.length ? op[Math.floor(azar() * op.length)] : null;
}

/**
 * Un duelo: un bot en `p` contra los enemigos `ids` (los demas, fuera). El
 * bot apunta al pecho del mas cercano que VE (LAG_MS en el pasado) con un
 * error humano y dispara a la cadencia del arma. Devuelve las medidas.
 */
function dueloEstacion(inst, ids, p, opciones, azar) {
    const { arma = 'rifle_pulsos', errorRad = 0.03, lag = LAG_MS, quieto = false, agacha = false, dispara = true,
        ahora0 = 1e7, maxS = 40, cajaPuesta = false } = opciones;
    if (!Array.isArray(ids)) ids = [ids];
    const todos = EIA.prepara(inst);
    for (const k of Array.from(todos.keys())) if (!ids.includes(k)) todos.delete(k);
    const enemigos = ids.map((id) => todos.get(id)).filter(Boolean);
    const def = Armas.ARMAS[arma];
    const r = { gana: false, muere: false, tMuerte: null, tirosNPC: 0, aciertosNPC: 0, primerTiroAcierta: null,
        tPrimerTiro: null, atraviesa: 0, cruzaMueble: 0, ticksCombate: 0, ticksMoviendo: 0, atascado: 0,
        tirosBot: 0, aciertosBot: 0, gritos: new Set(), seCubre: false, agacho: false, bajas: 0 };
    let salud = SALUD_PIE;
    let visto = null;
    let fijado = null;
    let ultimoTiro = -10;
    let ahora = ahora0;
    const jug = { id: 'bot', x: p.x, y: 0, z: p.z, moviendose: !quieto, agacha };
    const seg = new Map(enemigos.map((e) => [e.id, { antes: { x: e.x, z: e.z }, quietoDesde: ahora }]));
    let n = 0;
    for (let t = 0; t < maxS; t += DT) {
        ahora = ahora0 + t * 1000;
        if (!quieto) {
            // Se mueve de lado a lado, como un jugador que no se queda plantado.
            const nx = p.x + Math.sin(t * 1.3) * 1.2;
            if (cabe(inst, { x: nx, z: p.z }) && Estaciones.aLaVista(inst, { x: jug.x, y: 0.5, z: jug.z }, { x: nx, y: 0.5, z: p.z }, null, true)) jug.x = nx;
        }
        const res = EIA.tick(inst, [jug], DT, ahora, azar);
        for (const g of res.gritos || []) r.gritos.add(g.grito);
        const vivos = enemigos.filter((e) => e.salud > 0);
        if (vivos.length === 0) { r.gana = true; break; }
        // Lo que hizo cada enemigo este tic
        for (const e of vivos) {
            const s = seg.get(e.id);
            const movio = Math.hypot(e.x - s.antes.x, e.z - s.antes.z);
            if (e.estado === 'ataque') {
                r.ticksCombate++;
                if (movio > 0.05) r.ticksMoviendo++;
            }
            if (e.estado === 'cubrirse') r.seCubre = true;
            if (e.agachado) r.agacho = true;
            // Clavado: con ruta por andar y sin moverse 3 s seguidos (el rato
            // quieto sin ruta, en reposo o agachado tras algo, no cuenta).
            if (movio > 0.01 || !(e.ruta && e.ruta.length > 0)) {
                // (Con la caja de la prueba de cobertura puesta a mano no: no esta en
                // el plano y las rutas no la conocen.)
                if (movio > 0.01 && !cajaPuesta && dentroDeSolido(inst, e)) {
                    r.cruzaMueble++;
                    if (process.env.ARB_DEBUG) console.log('cruza', inst.ev.id, e.id, e.estado, e.maniobra, JSON.stringify(s.antes), e.x.toFixed(3), e.z.toFixed(3), JSON.stringify(e.lado), JSON.stringify(e.ruta), 'ancla', JSON.stringify(e.ancla), 'migas', (e.migas || []).length, JSON.stringify((e.migas || []).slice(-3)));
                }
                s.quietoDesde = ahora;
            } else if (ahora - s.quietoDesde > 3000) {
                r.atascado++;
                if (process.env.ARB_DEBUG) console.log('atasco', e.id, e.estado, JSON.stringify(e.ruta), e.x.toFixed(2), e.z.toFixed(2));
                s.quietoDesde = ahora;
            }
            s.antes = { x: e.x, z: e.z };
        }
        for (const d of res.disparos) {
            r.tirosNPC++;
            if (r.tPrimerTiro == null) r.tPrimerTiro = t;
            // ¿El tiro llega a donde dice sin cruzar nada?
            const largo = Math.hypot(d.fin.x - d.o.x, d.fin.y - d.o.y, d.fin.z - d.o.z);
            if (largo > 0.6) {
                const u = { x: (d.fin.x - d.o.x) / largo, y: (d.fin.y - d.o.y) / largo, z: (d.fin.z - d.o.z) / largo };
                const casi = { x: d.fin.x - u.x * 0.3, y: d.fin.y - u.y * 0.3, z: d.fin.z - u.z * 0.3 };
                if (!Estaciones.aLaVista(inst, d.o, casi)) r.atraviesa++;
            }
            const acierta = d.que === 'persona';
            if (r.primerTiroAcierta == null) r.primerTiroAcierta = acierta;
            if (acierta) {
                r.aciertosNPC++;
                salud -= d.dano;
                if (salud <= 0 && !r.muere) { r.muere = true; r.tMuerte = t; }
            }
        }
        if (r.muere) break;
        // El bot: el enemigo vivo mas cercano que ve; reacciona y dispara.
        const ojos = { x: jug.x, y: agacha ? 1.0 : Armas.OJOS, z: jug.z };
        let e = null;
        for (const q of vivos) {
            if (!Estaciones.aLaVista(inst, ojos, { x: q.x, y: q.agachado ? 0.7 : 1.2, z: q.z })) continue;
            if (!e || Math.hypot(q.x - jug.x, q.z - jug.z) < Math.hypot(e.x - jug.x, e.z - jug.z)) e = q;
        }
        if (!e) { visto = null; continue; }
        // Cambiar de blanco tambien cuesta reaccionar.
        if (visto == null || fijado !== e.id) { visto = t; fijado = e.id; }
        if (!dispara || t - visto < REACCION_BOT) continue;
        if (t - ultimoTiro < def.cadencia) continue;
        ultimoTiro = t;
        n++;
        // Apunta a lo que ve: donde estaba hace `lag` ms.
        const vistoEn = EIA.comoBlancos(inst, ahora - lag).find((b) => b.id === 'e:' + e.id) || { x: e.x, y: 0, z: e.z };
        const pecho = { x: vistoEn.x, y: (vistoEn.agacha ? 0.7 : 1.15), z: vistoEn.z };
        const dist = Math.hypot(pecho.x - ojos.x, pecho.z - ojos.z);
        let dir = Armas.normaliza({ x: pecho.x - ojos.x + gauss(azar) * errorRad * dist, y: pecho.y - ojos.y + gauss(azar) * errorRad * dist,
            z: pecho.z - ojos.z });
        dir = desvio(dir, dispersion(def, { apunta: true, agacha, mueve: quieto ? 0 : 0.3 }), n * 7919, azar);
        r.tirosBot++;
        const imp = Armas.impacto(ojos, dir, def.alcance, Estaciones.solidos(inst), blancos(EIA, inst, ahora, lag));
        if (EIA.cercano) EIA.cercano(inst, ojos, dir, imp.t, ahora);
        EIA.ruido(inst, jug.x, jug.z, ahora);
        if (imp.que === 'persona') {
            r.aciertosBot++;
            const dano = def.dano * Armas.multZona(imp.zona);
            const k = EIA.dana(inst, imp.id.slice(2), dano, { x: jug.x, z: jug.z }, ahora, azar);
            if (k.muerto) {
                r.bajas++;
                if (enemigos.every((q) => q.salud <= 0)) { r.gana = true; break; }
            }
        }
    }
    return r;
}

console.log('\n== Estaciones abandonadas y el interior de las bases ==');
{
    const semillas = [];
    const porNivel = RAPIDO ? 4 : 10;
    for (const nivel of [1, 2, 3]) for (let k = 1; k <= porNivel; k++) semillas.push({ s: k * 7919 + nivel * 31, nivel, tipo: 'estacion' });
    for (let k = 1; k <= (RAPIDO ? 3 : 8); k++) semillas.push({ s: k * 104729, nivel: 3, tipo: 'base' });
    const duelos = [];
    const quietos = [];
    const cubiertos = [];
    const refriegas = [];
    let inalcanzables = [];
    let sinJefe = 0;
    let basesInt = 0;
    const azar = azarFijo(99);
    for (const { s, nivel, tipo } of semillas) {
        const ev = { id: 'arb_' + tipo + s, semilla: s, nivel, tipo: tipo === 'base' ? 'base' : undefined,
            faccion: tipo === 'base' ? { id: 'vanguardia', nombre: 'V', atuendos: ['Soldado_Imperial'], armas: ['rifle_pulsos', 'blaster'] } : undefined };
        // MISION: todos los enemigos se pueden alcanzar desde la esclusa (con
        // las puertas de tarjeta abiertas: las llaves las coloca el generador).
        const inst = Estaciones.abre(ev);
        for (const p of inst.desc.cerraduras) inst.puertasAbiertas.add(p.id);
        inst._solidos = null;
        const ent = inst.desc.entrada;
        for (const e of inst.desc.enemigos) {
            const ruta = EIA.ruta(inst, { x: ent.px, z: ent.pz + 1 }, { x: e.px, z: e.pz });
            if (ruta.length === 0) inalcanzables.push(tipo + s + ':' + e.id);
        }
        if (tipo === 'base') {
            basesInt++;
            if (!inst.desc.enemigos.some((e) => e.jefe)) sinJefe++;
        }
        // REFRIEGA (nivel 3): contra el primero y los dos que tenga mas cerca, a la vez.
        if (nivel === 3 && inst.desc.enemigos.length >= 3) {
            const fresca = Estaciones.abre(Object.assign({}, ev, { id: ev.id + '_refriega' }));
            for (const p of fresca.desc.cerraduras) fresca.puertasAbiertas.add(p.id);
            const lista = Array.from(EIA.prepara(fresca).values());
            const e0 = lista[0];
            const otros = lista.slice(1).sort((a, b) => Math.hypot(a.x - e0.x, a.z - e0.z) - Math.hypot(b.x - e0.x, b.z - e0.z)).slice(0, 2);
            const p = sitioFrente(fresca, e0, azar);
            if (p) refriegas.push(dueloEstacion(fresca, [e0.id].concat(otros.map((o) => o.id)), p, { maxS: 60 }, azar));
        }
        // DUELOS: hasta 3 enemigos de cada una, de uno en uno.
        const ids = inst.desc.enemigos.map((e) => e.id).slice(0, 3);
        for (const id of ids) {
            for (const modo of ['duelo', 'quieto', 'cubierto']) {
                const fresca = Estaciones.abre(Object.assign({}, ev, { id: ev.id + '_' + id + modo }));
                for (const p of fresca.desc.cerraduras) fresca.puertasAbiertas.add(p.id);
                fresca._solidos = null;
                const e = EIA.prepara(fresca).get(id);
                if (!e) continue;
                const p = sitioFrente(fresca, e, azar);
                if (!p) continue;
                if (modo === 'duelo') duelos.push(Object.assign({ nivel }, dueloEstacion(fresca, id, p, {}, azar)));
                else if (modo === 'quieto') quietos.push(Object.assign({ nivel }, dueloEstacion(fresca, id, p, { quieto: true, dispara: false, maxS: 12 }, azar)));
                else {
                    // Detras de una caja de 1 m entre los dos, agachado y sin disparar.
                    const dx = e.x - p.x, dz = e.z - p.z, l = Math.hypot(dx, dz);
                    const caja = { c: { x: p.x + dx / l * 0.8, y: 0.55, z: p.z + dz / l * 0.8 }, s: { x: 1.6, y: 1.1, z: 1.6 } };
                    const solidosAntes = Estaciones.solidos(fresca);
                    fresca._solidosTodo = solidosAntes.concat([caja]);
                    cubiertos.push(dueloEstacion(fresca, id, p, { quieto: true, agacha: true, dispara: false, maxS: 10, cajaPuesta: true }, azar));
                }
            }
        }
    }
    // MISION: jugando de verdad con las tarjetas (cada una se gasta al abrir
    // una puerta de su nivel o menos), se llega a todas las salas.
    const atascadas = [];
    for (const { s, nivel, tipo } of semillas) {
        const desc = Estaciones.genera(s, nivel, tipo === 'base' ? { tema: 'base_desierto', faccion: { id: 'vanguardia', nombre: 'V',
            atuendos: ['Soldado_Imperial'], armas: ['rifle_pulsos', 'blaster'] } } : undefined);
        const porClave = new Map(desc.celdas.map((c) => [c.x + ',' + c.z, c]));
        const DXs = [0, 1, 0, -1], DZs = [-1, 0, 1, 0];
        const abiertas = new Set();
        const cogidas = new Set();
        const llaves = [];
        const cerrada = (a, b) => (desc.cerraduras || []).find((p) => ((p.a === a && p.b === b) || (p.a === b && p.b === a)) && !abiertas.has(p.id));
        let alcanzo = new Set();
        for (let vuelta = 0; vuelta < 50; vuelta++) {
            alcanzo = new Set([0]);
            const cola = [desc.celdas[0]];
            while (cola.length) {
                const c = cola.shift();
                for (let k = 0; k < 4; k++) {
                    if (!c.puertas[k]) continue;
                    const v = porClave.get((c.x + DXs[k]) + ',' + (c.z + DZs[k]));
                    if (!v || alcanzo.has(v.i) || cerrada(c.i, v.i)) continue;
                    alcanzo.add(v.i);
                    cola.push(v);
                }
            }
            for (const cj of desc.cajas) {
                if (!alcanzo.has(cj.celda) || cogidas.has(cj.id)) continue;
                cogidas.add(cj.id);
                for (const x of cj.extra || []) if (/^llave_nivel_\d$/.test(x.id)) llaves.push(Number(x.id.slice(-1)));
            }
            // Una puerta cerrada al borde de lo alcanzado que se pueda abrir.
            const p = (desc.cerraduras || []).find((q) => !abiertas.has(q.id) && (alcanzo.has(q.a) || alcanzo.has(q.b))
                && llaves.some((n) => n >= Number(String(q.llave).slice(-1))));
            if (!p) break;
            const nec = Number(String(p.llave).slice(-1));
            llaves.sort((a, b) => a - b);
            llaves.splice(llaves.findIndex((n) => n >= nec), 1);
            abiertas.add(p.id);
        }
        if (alcanzo.size < desc.celdas.length) atascadas.push(tipo + s + ' (' + alcanzo.size + '/' + desc.celdas.length + ' salas)');
    }
    comprueba('mision', 'con las tarjetas que se encuentran dentro se abre todo (ninguna mision se queda a medias)',
        atascadas.length === 0, atascadas.slice(0, 5).join(' ') || semillas.length + ' estaciones');
    comprueba('mision', 'todos los enemigos se pueden alcanzar desde la esclusa', inalcanzables.length === 0,
        inalcanzables.length ? inalcanzables.slice(0, 6).join(' ') : semillas.length + ' estaciones');
    comprueba('mision', 'todo interior de base tiene comandante', sinJefe === 0, basesInt + ' interiores');

    const todos = duelos.concat(quietos, refriegas);
    const atraviesa = todos.reduce((s, r) => s + r.atraviesa, 0);
    const tiros = todos.reduce((s, r) => s + r.tirosNPC, 0);
    comprueba('trampas', 'ningun tiro enemigo atraviesa una pared o un mueble', atraviesa === 0, atraviesa + ' de ' + tiros);
    const cruza = todos.reduce((s, r) => s + r.cruzaMueble, 0);
    comprueba('trampas', 'ningun enemigo cruza un mueble al moverse', cruza === 0, cruza + ' pasos');
    const atascos = todos.reduce((s, r) => s + r.atascado, 0);
    comprueba('trampas', 'ningun enemigo se queda clavado con ruta', atascos === 0, atascos + ' veces');
    const aciertosCubierto = cubiertos.reduce((s, r) => s + r.aciertosNPC, 0);
    comprueba('trampas', 'agachado tras una caja no te dan', aciertosCubierto === 0,
        aciertosCubierto + ' aciertos en ' + cubiertos.length + ' pruebas');

    const primeros = quietos.filter((r) => r.primerTiroAcierta != null);
    const primeroAcierta = primeros.filter((r) => r.primerTiroAcierta).length;
    comprueba('justicia', 'el primer tiro al verte casi nunca acierta (aviso)', primeroAcierta / Math.max(1, primeros.length) <= 0.25,
        pct(primeroAcierta, primeros.length) + ' de ' + primeros.length);
    for (const nivel of [1, 2, 3]) {
        const q = quietos.filter((r) => r.nivel === nivel && r.muere);
        const ttk = media(q.map((r) => r.tMuerte));
        comprueba('justicia', 'nivel ' + nivel + ': quieto y sin responder, un enemigo tarda en matarte >= 3 s',
            q.length === 0 || Math.min(...q.map((r) => r.tMuerte)) >= 3.0,
            q.length ? 'medio ' + ttk.toFixed(1) + ' s, minimo ' + Math.min(...q.map((r) => r.tMuerte)).toFixed(1) + ' s' : 'no mata');
        const d = duelos.filter((r) => r.nivel === nivel);
        const gana = d.filter((r) => r.gana).length;
        const minimo = { 1: 0.8, 2: 0.7, 3: 0.55 }[nivel];
        // Uno contra uno, un buen jugador gana casi siempre: el peligro esta
        // en los grupos (la refriega).
        const maximo = 1.0;
        comprueba('ganable', 'nivel ' + nivel + ': un bot con punteria humana gana ' + Math.round(minimo * 100) + '-' + Math.round(maximo * 100) + '% de los duelos uno contra uno',
            gana / Math.max(1, d.length) >= minimo && gana / Math.max(1, d.length) <= maximo, pct(gana, d.length) + ' de ' + d.length);
    }
    const comb = duelos.concat(quietos, refriegas).reduce((s, r) => s + r.ticksCombate, 0);
    const mov = duelos.concat(quietos, refriegas).reduce((s, r) => s + r.ticksMoviendo, 0);
    comprueba('aaa', 'en combate se mueven (no son estatuas): >= 30% del tiempo', mov / Math.max(1, comb) >= 0.3, pct(mov, comb));
    const seCubren = duelos.filter((r) => r.seCubre || r.agacho).length;
    comprueba('aaa', 'se cubren o se agachan en mas de la mitad de los duelos', seCubren / Math.max(1, duelos.length) > 0.5,
        pct(seCubren, duelos.length));
    const gritos = new Set();
    for (const r of duelos.concat(refriegas)) for (const g of r.gritos) gritos.add(g);
    const gr = refriegas.filter((r) => r.gana).length;
    comprueba('ganable', 'nivel 3, contra tres a la vez: se puede ganar pero no siempre (25-90%)',
        gr / Math.max(1, refriegas.length) >= 0.25 && gr / Math.max(1, refriegas.length) <= 0.9,
        pct(gr, refriegas.length) + ' de ' + refriegas.length + ', bajas medias ' + media(refriegas.map((r) => r.bajas)).toFixed(1));
    const muertesRef = refriegas.filter((r) => r.muere);
    comprueba('justicia', 'contra tres a la vez, morir lleva >= 4 s (da tiempo a cubrirse)',
        muertesRef.every((r) => r.tMuerte >= 4), muertesRef.map((r) => r.tMuerte.toFixed(1)).join(' ') || 'nadie muere');
    comprueba('aaa', 'avisan a gritos (contacto, recargando, cubridme...)', gritos.size >= 3, Array.from(gritos).join(', ') || 'mudos');
    const aciertoBot = duelos.reduce((s, r) => s + r.aciertosBot, 0) / Math.max(1, duelos.reduce((s, r) => s + r.tirosBot, 0));
    comprueba('registro', 'el bot (error humano, ' + LAG_MS + ' ms de retraso) acierta >= 55% de sus tiros', aciertoBot >= 0.55,
        Math.round(aciertoBot * 100) + '%');
}

// ------------------------------------------------------------
//  3. GUARDIAS DE FUERA DE LAS BASES
// ------------------------------------------------------------

function baseDePrueba(semilla, suelo = () => 0) {
    const plano = Bases.genera(semilla, { suelo });
    const inst = BIA.crea({ id: 'arb_b' + semilla, muertos: [] }, plano, suelo);
    return { plano, inst };
}

/** Un sitio a `dist` m delante de `g` con linea de vista mutua. */
function sitioAnte(inst, g, dist, azar) {
    for (let k = 0; k < 40; k++) {
        const a = Math.atan2(g.hx, g.hz) + (azar() - 0.5) * 1.2;
        const p = { x: g.x + Math.sin(a) * dist, y: 0, z: g.z + Math.cos(a) * dist };
        p.y = inst.suelo(p.x, p.z);
        if (!Bases.puntoLibre(inst.solidos, p.x, p.z, 0.5)) continue;
        if (!BIA.aLaVista(inst, { x: g.x, y: g.y + Armas.OJOS, z: g.z }, { x: p.x, y: p.y + 1.2, z: p.z })) continue;
        return p;
    }
    return null;
}

function dueloBase(inst, id, p, opciones, azar) {
    const { arma = 'rifle_pulsos', errorRad = 0.006, lag = LAG_MS, quieto = false, dispara = true, maxS = 40, ahora0 = 1e7 } = opciones;
    const gs = BIA.prepara(inst);
    for (const k of Array.from(gs.keys())) if (k !== id) gs.delete(k);
    const g = gs.get(id);
    const def = Armas.ARMAS[arma];
    const r = { gana: false, muere: false, tMuerte: null, tirosNPC: 0, aciertosNPC: 0, primerTiroAcierta: null, tPrimerTiro: null,
        ticksCombate: 0, ticksMoviendo: 0, tirosBot: 0, aciertosBot: 0, tirosMoviendose: 0, aciertosMoviendose: 0,
        atraviesa: 0, sale: 0, fijoSeMueve: 0, gritos: new Set() };
    const casa = { x: g.x, z: g.z };
    let salud = SALUD_PIE;
    let visto = null;
    let ultimoTiro = -10;
    let n = 0;
    const jug = { id: 'bot', x: p.x, y: p.y, z: p.z, moviendose: !quieto };
    for (let t = 0; t < maxS; t += DT) {
        const ahora = ahora0 + t * 1000;
        if (!quieto) {
            jug.x = p.x + Math.sin(t * 1.1) * 2.0;
            jug.y = inst.suelo(jug.x, jug.z);
        }
        const antes = { x: g.x, z: g.z };
        const res = BIA.tick(inst, [jug], DT, ahora, azar);
        for (const s of res.sucesos || []) if (s.que === 'grito') r.gritos.add(s.grito);
        if (g.salud <= 0) break;
        const movio = Math.hypot(g.x - antes.x, g.z - antes.z) > 0.05;
        if (!g.fijo && g.estado === 'ataque') {
            r.ticksCombate++;
            if (movio) r.ticksMoviendo++;
        }
        if (g.fijo && Math.hypot(g.x - casa.x, g.z - casa.z) > 0.01) r.fijoSeMueve++;
        if (Math.hypot(g.x, g.z) > (inst.plano.radio || 100) + Ajustes.valor('base_correa') + 1) r.sale++;
        for (const d of res.disparos) {
            r.tirosNPC++;
            if (r.tPrimerTiro == null) r.tPrimerTiro = t;
            const acierta = d.que === 'persona';
            if (r.primerTiroAcierta == null) r.primerTiroAcierta = acierta;
            const largo = Math.hypot(d.fin.x - d.o.x, d.fin.y - d.o.y, d.fin.z - d.o.z);
            if (largo > 0.6) {
                const u = { x: (d.fin.x - d.o.x) / largo, y: (d.fin.y - d.o.y) / largo, z: (d.fin.z - d.o.z) / largo };
                if (!BIA.aLaVista(inst, d.o, { x: d.fin.x - u.x * 0.3, y: d.fin.y - u.y * 0.3, z: d.fin.z - u.z * 0.3 })) r.atraviesa++;
            }
            if (acierta) {
                r.aciertosNPC++;
                salud -= d.dano;
                if (salud <= 0) { r.muere = true; r.tMuerte = t; }
            }
        }
        if (r.muere) break;
        const ojos = { x: jug.x, y: jug.y + Armas.OJOS, z: jug.z };
        const veo = BIA.aLaVista(inst, ojos, { x: g.x, y: g.y + 1.2, z: g.z });
        if (veo && visto == null) visto = t;
        if (!veo) visto = null;
        if (!dispara || visto == null || t - visto < REACCION_BOT || t - ultimoTiro < def.cadencia) continue;
        ultimoTiro = t;
        n++;
        const vistoEn = BIA.comoBlancos(inst, ahora - lag).find((b) => b.id === 'g:' + id) || { x: g.x, y: g.y, z: g.z };
        const pecho = { x: vistoEn.x, y: vistoEn.y + (vistoEn.agacha ? 0.75 : 1.2), z: vistoEn.z };
        const dist = Math.hypot(pecho.x - ojos.x, pecho.z - ojos.z);
        let dir = Armas.normaliza({ x: pecho.x - ojos.x + gauss(azar) * errorRad * dist, y: pecho.y - ojos.y + gauss(azar) * errorRad * dist,
            z: pecho.z - ojos.z });
        dir = desvio(dir, dispersion(def, { apunta: true }), n * 104723, azar);
        const imp = BIA.impacto(inst, ojos, dir, def.alcance, blancos(BIA, inst, ahora, lag));
        const sucesos = [];
        if (BIA.cercano) BIA.cercano(inst, ojos, dir, imp.t, ahora);
        BIA.ruido(inst, jug.x, jug.y, jug.z, arma, ahora, azar, sucesos);
        r.tirosBot++;
        if (movio) r.tirosMoviendose++;
        if (imp.que === 'persona') {
            r.aciertosBot++;
            if (movio) r.aciertosMoviendose++;
            const k = BIA.dana(inst, imp.id.slice(2), def.dano * (imp.cabeza ? 2 : 1), jug, ahora, azar, sucesos);
            if (k.muerto) { r.gana = true; break; }
        }
    }
    return r;
}

console.log('\n== Guardias de las bases del desierto ==');
{
    const azar = azarFijo(4242);
    const nBases = RAPIDO ? 5 : 14;
    const duelos = [];
    const quietos = [];
    const francos = [];
    let enSolido = [];
    let rutasMalas = [];
    for (let k = 1; k <= nBases; k++) {
        const semilla = k * 2654435 + 17;
        const { plano, inst } = baseDePrueba(semilla);
        // El plano: nadie empieza metido en una caja, las rutas se andan.
        for (const g of plano.guardias) {
            const enAlto = g.y > 1.5;
            if (!enAlto && !Bases.puntoLibre(inst.solidos, g.x, g.z, 0.3)) enSolido.push(semilla + ':' + g.id);
            if (Array.isArray(g.ruta)) {
                for (let i = 0; i + 1 < g.ruta.length; i++) {
                    if (!Bases.segmentoLibre(inst.solidos, g.ruta[i][0], g.ruta[i][1], g.ruta[i + 1][0], g.ruta[i + 1][1], 0.3)) {
                        rutasMalas.push(semilla + ':' + g.id);
                        break;
                    }
                }
            }
        }
        const deA = plano.guardias.filter((g) => g.tipo !== 'francotirador').slice(0, 4);
        for (const g0 of deA) {
            for (const modo of ['duelo', 'quieto']) {
                const b = baseDePrueba(semilla);
                const g = BIA.prepara(b.inst).get(g0.id);
                const p = sitioAnte(b.inst, g, 35, azar);
                if (!p) continue;
                if (modo === 'duelo') duelos.push(dueloBase(b.inst, g0.id, p, {}, azar));
                else quietos.push(dueloBase(b.inst, g0.id, p, { quieto: true, dispara: false, maxS: 15 }, azar));
            }
        }
        for (const g0 of plano.guardias.filter((g) => g.tipo === 'francotirador').slice(0, 2)) {
            const b = baseDePrueba(semilla);
            const g = BIA.prepara(b.inst).get(g0.id);
            const p = sitioAnte(b.inst, g, 160, azar);
            if (!p) continue;
            francos.push(dueloBase(b.inst, g0.id, p, { dispara: false, maxS: 20, arma: 'rifle_precision' }, azar));
        }
    }
    comprueba('mision', 'ningun guardia empieza metido en una caja', enSolido.length === 0, enSolido.slice(0, 6).join(' '));
    comprueba('mision', 'las rondas de las patrullas se pueden andar', rutasMalas.length === 0, rutasMalas.slice(0, 6).join(' '));
    const todos = duelos.concat(quietos).concat(francos);
    const atr = todos.reduce((s, r) => s + r.atraviesa, 0);
    comprueba('trampas', 'ningun tiro de guardia atraviesa una caja o el relieve', atr === 0,
        atr + ' de ' + todos.reduce((s, r) => s + r.tirosNPC, 0));
    const sale = todos.reduce((s, r) => s + r.sale, 0);
    comprueba('trampas', 'ningun guardia se aleja de su base mas de la correa', sale === 0, sale + ' tics');
    const fijo = todos.reduce((s, r) => s + r.fijoSeMueve, 0);
    comprueba('trampas', 'los de torre y nido no bajan andando por el aire', fijo === 0, fijo + ' tics');

    const primeros = quietos.filter((r) => r.primerTiroAcierta != null);
    const pa = primeros.filter((r) => r.primerTiroAcierta).length;
    comprueba('justicia', 'el primer tiro de un guardia al verte casi nunca acierta', pa / Math.max(1, primeros.length) <= 0.25,
        pct(pa, primeros.length) + ' de ' + primeros.length);
    const muertos = quietos.filter((r) => r.muere);
    comprueba('justicia', 'quieto a 35 m y sin responder, un guardia tarda >= 4 s en matarte',
        muertos.length === 0 || Math.min(...muertos.map((r) => r.tMuerte)) >= 4.0,
        muertos.length ? 'minimo ' + Math.min(...muertos.map((r) => r.tMuerte)).toFixed(1) + ' s' : 'no mata');
    const fr = francos.filter((r) => r.tPrimerTiro != null);
    comprueba('justicia', 'el francotirador tarda >= 2,5 s en su primer tiro (se ve el destello)',
        fr.every((r) => r.tPrimerTiro >= 2.5), fr.map((r) => r.tPrimerTiro.toFixed(1)).join(' ') || 'sin tiros');
    const frAc = fr.filter((r) => r.primerTiroAcierta).length;
    comprueba('justicia', 'y su primer tiro falla (te da la oportunidad de cubrirte)', frAc === 0, frAc + ' de ' + fr.length);
    const gana = duelos.filter((r) => r.gana).length;
    comprueba('ganable', 'un bot con punteria humana gana 60-97% de los duelos a 35 m',
        gana / Math.max(1, duelos.length) >= 0.6 && gana / Math.max(1, duelos.length) <= 0.97, pct(gana, duelos.length) + ' de ' + duelos.length);
    const comb = duelos.reduce((s, r) => s + r.ticksCombate, 0);
    const mov = duelos.reduce((s, r) => s + r.ticksMoviendo, 0);
    comprueba('aaa', 'los guardias de a pie se mueven en combate >= 30% del tiempo', mov / Math.max(1, comb) >= 0.3, pct(mov, comb));
    const gritos = new Set();
    for (const r of duelos) for (const g of r.gritos) gritos.add(g);
    comprueba('aaa', 'los guardias avisan a gritos', gritos.size >= 3, Array.from(gritos).join(', ') || 'mudos');
    const tm = duelos.reduce((s, r) => s + r.tirosMoviendose, 0);
    const am = duelos.reduce((s, r) => s + r.aciertosMoviendose, 0);
    comprueba('registro', 'compensacion de latencia: a un guardia que se mueve se le da lo mismo (>= 70% de los tiros)',
        tm < 10 || am / tm >= 0.7, pct(am, tm) + ' de ' + tm);
}

// ------------------------------------------------------------
//  Veredicto
// ------------------------------------------------------------
const grupos = {};
for (const i of informe) {
    grupos[i.grupo] = grupos[i.grupo] || { ok: 0, mal: 0 };
    grupos[i.grupo][i.ok ? 'ok' : 'mal']++;
}
console.log('\n== Veredicto ==');
for (const g of Object.keys(grupos)) console.log('  ' + g.padEnd(10) + grupos[g].ok + ' bien, ' + grupos[g].mal + ' mal');
console.log(fallos === 0 ? '\nEL ARBITRO DA POR BUENO EL COMBATE' : '\nEL ARBITRO ENCUENTRA ' + fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
