/**
 * ÁRBITRO ADVERSARIAL DE LO QUE PASA EN RUTA (fase 4, docs/pasajeros_fase4.md)
 *
 *     node server/tests/arbitro_viajeros_ruta.js
 *
 * Vuela 1.000 viajes con el módulo de verdad (viajeros.js: tick, peticiones,
 * ventanilla, rumor, pronóstico, desembarco y liquidación) sobre un planeta de
 * 80 km con pueblos repartidos. La nave va en línea recta hacia el destino más
 * cercano que le quede (o al dispensario de una urgencia aceptada), a 180 m/s,
 * y "se posa" al llegar a 1 km. Varias políticas de contestar: siempre sí,
 * siempre no, al azar.
 *
 * Falla si:
 *   - hay dos cosas abiertas a la vez (petición sin contestar, ventanilla,
 *     urgencia de camino);
 *   - un viaje pasa del tope de eventos, o se abre alguno a menos del margen
 *     del destino;
 *   - la urgencia sale más de 1 de cada 12 viajes o menos de 1 de cada 30, o
 *     la media de eventos por viaje sale de 0,5-2;
 *   - una respuesta gana siempre: para la urgencia, decir que sí tiene que
 *     pagar más Y dar más reputación (no es un dilema: es el deber, y rechazar
 *     tiene que doler); para la bajada y el desvío, ni "siempre sí" ni
 *     "siempre no" pueden ganar a la vez en créditos y en estrellas;
 *   - con la ventanilla, llamarles enseguida no cuesta nada al turista o
 *     dejarles no cuesta nada al miedoso;
 *   - el anuncio a tiempo (con el pronóstico) no protege más que el anuncio a
 *     ciegas con los mismos golpes.
 */
const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_arbitro_ruta_'));
const V = require('../viajeros');
const Ajustes = require('../ajustes');

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`); };

let semilla = 777;
const rnd = () => { semilla = (semilla * 1664525 + 1013904223) >>> 0; return semilla / 4294967296; };
Math.random = rnd;
V._ponAzar(rnd);

const R = 80000;
function dir(km, az) {
    const a = km * 1000 / R; const b = az * Math.PI / 180;
    return { nx: Math.sin(a) * Math.cos(b), ny: Math.cos(a), nz: Math.sin(a) * Math.sin(b) };
}
const planeta = { id: 'p1', radius: R, maravillas: [] };
const pueblo = (id, km, az) => ({ puesto: Object.assign({ id, nombre: 'Pueblo ' + id, empresaId: '' }, dir(km, az)), planeta });
const puestos = [pueblo('A', 0, 0), pueblo('B', 30, 10), pueblo('C', 55, 5), pueblo('D', 80, 0), pueblo('E', 45, 60),
    pueblo('F', 65, 300), pueblo('G', 20, 180), pueblo('H', 95, 30)];
const mundo = { puestos };
const porId = Object.fromEntries(puestos.map((p) => [p.puesto.id, p.puesto]));
const kmEntre = (a, b) => V.km(a, b, planeta);

function mueve(p, hacia, m) {
    // Paso de `m` metros por el circulo maximo de p a hacia
    const a = [p.nx, p.ny, p.nz], b = [hacia.nx, hacia.ny, hacia.nz];
    const ang = Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));
    if (ang < 1e-9) return { nx: b[0], ny: b[1], nz: b[2] };
    const t = Math.min(1, (m / R) / ang);
    const s = Math.sin(ang);
    const f0 = Math.sin((1 - t) * ang) / s, f1 = Math.sin(t * ang) / s;
    return { nx: a[0] * f0 + b[0] * f1, ny: a[1] * f0 + b[1] * f1, nz: a[2] * f0 + b[2] * f1 };
}

const FINAL_KM = Ajustes.valor('viajeros_ruta_final_km');
const VEL = 180;

/**
 * Un viaje entero. `politica(ev)` -> true/false (aceptar la peticion); `ventanilla(seg)` -> llamar a sus
 * asientos tras `seg` segundos (o Infinity). Devuelve lo que hace falta para el arbitraje.
 */
function viaje(k, politica, llamaTras = Infinity, opciones = {}) {
    V._reinicia();
    const token = 'tok' + k;
    const ship = { token, name: 'P', credits: 1e6 };
    let o = null;
    while (!o || o.destino === 'A') o = V._nuevaOferta(mundo, puestos[0], rnd, 5e6 + k * 1e6);
    // (sin maravilla en el camino no salen turistas: la ventanilla los pide a mano)
    if (opciones.tipos) {
        while (o.viajeros.length < opciones.tipos.length) o.viajeros.push(Object.assign({}, o.viajeros[0]));
        o.viajeros = o.viajeros.slice(0, opciones.tipos.length);
        o.viajeros.forEach((v, i) => { v.tipo = opciones.tipos[i]; });
    }
    V._ponOferta('A', o);
    const r = V.acepta(o.id, ship, { plazas: 8 });
    if (!r.ok) return null;
    V.embarca(token, 'A');
    const c = V.activo(o.id);
    const credInicial = ship.credits;
    let pos = { nx: porId.A.nx, ny: porId.A.ny, nz: porId.A.nz };
    const out = { abiertos: [], dobles: 0, alFinal: 0, urgencia: 0, eventos: 0, recibo: null, tipos: [], rumores: 0, t: 0, paradas: 0 };
    let ventDesde = -1;
    const vistaEn = opciones.vista ? 30 + Math.floor(rnd() * 60) : -1;
    for (let t = 0; t < 4000; t++) {
        const ahora = 5e6 + k * 1e6 + t * 1000;
        const vivos = c.viajeros.filter((v) => v.estado === 'a_bordo');
        if (!vivos.length) break;
        out.t = t;
        // A donde va: la urgencia aceptada, o el destino mas cercano
        const urg = vivos.find((v) => v.urgencia && !v.urgencia.fin);
        const objetivo = urg ? urg.destino : vivos.map((v) => v.destino).sort((a, b) => kmEntre(pos, porId[a]) - kmEntre(pos, porId[b]))[0];
        pos = mueve(pos, porId[objetivo], VEL);
        const kmA = (pid) => (porId[pid] ? kmEntre(pos, porId[pid]) : null);
        const s = { volando: true, warp: false, alt: 600, vel: VEL, kmA, pos: Object.assign({ planetaId: 'p1' }, pos),
            vista: t === vistaEn ? { nombre: 'Vista', lado: 'babor' } : null,
            rumor: () => ({ clase: 'cueva', lugar: 'a unos 5 km al norte de X', nx: 0, ny: 1, nz: 0, radio: 3000 }) };
        const antesN = c.ruta ? c.ruta.n : 0;
        const evs = V.tick(token, s, 1, mundo, ahora);
        for (const e of evs) {
            if (e.tipo === 'desvio' || e.tipo === 'ventanilla') {
                out.eventos++;
                out.tipos.push(e.clase || e.tipo);
                if (e.clase === 'urgencia') out.urgencia++;
                const cerca = Math.min(...c.viajeros.filter((v) => v.estado === 'a_bordo').map((v) => kmEntre(pos, porId[v.destino])));
                if (cerca < FINAL_KM - 0.01) out.alFinal++;
                if (e.tipo === 'desvio') V.respondeDesvio(token, c.id, politica(e));
                if (e.tipo === 'ventanilla') ventDesde = t;
            }
            if (e.tipo === 'rumor') out.rumores++;
        }
        if (c.ruta && c.ruta.n > Ajustes.valor('viajeros_ruta_max')) out.dobles += 100;
        // Nunca dos cosas abiertas
        const abiertas = (c.desvio && !c.desvio.respondido ? 1 : 0) + (c.ventanilla ? 1 : 0)
            + c.viajeros.filter((v) => v.estado === 'a_bordo' && v.urgencia && !v.urgencia.fin).length;
        if (abiertas > 1) out.dobles++;
        if (c.ventanilla && ventDesde >= 0 && t - ventDesde >= llamaTras) V.vuelvanAsientos(token);
        // Posarse donde baja alguien
        for (const pid of new Set(vivos.map((v) => v.destino))) {
            if (kmEntre(pos, porId[pid]) < 1) {
                out.paradas++;
                const d = V.desembarca(token, pid, ship, ahora);
                if (d.liquidados.length) out.recibo = d.liquidados[0].recibo;
            }
        }
        void antesN;
    }
    if (!out.recibo && V.activo(o.id)) out.recibo = V.liquida(o.id, ship, 'fallido').recibo;
    out.neto = ship.credits - credInicial;
    // El tiempo: el vuelo, mas 90 s por cada parada (posarse, bajar, despegar)
    out.minutos = (out.t + 90 * out.paradas) / 60;
    out.contrato = c;
    return out;
}

console.log('--- 1.000 viajes al azar ---');
let dobles = 0, alFinal = 0, urgencias = 0, eventos = 0, rumores = 0;
const cuenta = {};
for (let k = 0; k < 1000; k++) {
    const r = viaje(k, () => rnd() < 0.5, 8 + rnd() * 30, { vista: rnd() < 0.3 });
    if (!r) continue;
    dobles += r.dobles; alFinal += r.alFinal; urgencias += r.urgencia; eventos += r.eventos; rumores += r.rumores;
    for (const x of r.tipos) cuenta[x] = (cuenta[x] || 0) + 1;
}
comprueba('nunca dos cosas abiertas a la vez ni más del tope', dobles === 0, `${dobles}`);
comprueba('nada se abre al final del viaje', alFinal === 0, `${alFinal}`);
comprueba('la urgencia, rara (entre 1/30 y 1/12 viajes)', urgencias >= 1000 / 30 && urgencias <= 1000 / 12, `${urgencias} en 1000`);
comprueba('eventos por viaje entre 0,5 y 2', eventos / 1000 >= 0.5 && eventos / 1000 <= 2, `${(eventos / 1000).toFixed(2)} (${JSON.stringify(cuenta)})`);
comprueba('hay rumores, pero no en todos los viajes', rumores > 50 && rumores < 900, `${rumores}`);

/** Créditos, estrellas y reputación medias de los viajes con una peticion de `clase`, con una politica. */
function arbitra(clase, si) {
    let n = 0, cred = 0, est = 0, rep = 0;
    for (let k = 0; k < 4000 && n < 150; k++) {
        semilla = 1000 + k * 7919;  // las dos politicas ven los mismos viajes
        const r = viaje(10000 + k, (e) => (e.clase === clase ? si : rnd() < 0.5));
        if (!r || !r.tipos.includes(clase) || !r.recibo) continue;
        n++;
        cred += r.neto / Math.max(1, r.minutos); est += r.recibo.estrellas; rep += r.recibo.reputacion;
    }
    // cred: créditos por minuto (vuelo y paradas)
    return { n, cred: cred / Math.max(1, n), est: est / Math.max(1, n), rep: rep / Math.max(1, n) };
}
// (las mismas semillas para el si y el no: se fuerza a que salga la peticion subiendo su probabilidad)
// (los ajustes van al ajustes.json de NAVES_DATA, que es temporal)
const conProb = (id, v, f) => { Ajustes.guarda(id, v); try { return f(); } finally { Ajustes.guarda(id, undefined); } };

console.log('--- ¿Alguna respuesta gana siempre? ---');
for (const [clase, id] of [['urgencia', 'viajeros_prob_urgencia'], ['bajada', 'viajeros_prob_bajada'], ['desvio', 'viajeros_prob_desvio']]) {
    const [si, no] = conProb(id, 0.9, () => [arbitra(clase, true), arbitra(clase, false)]);
    const linea = (x) => `${Math.round(x.cred)} cr/min, ${x.est.toFixed(2)}★, rep ${x.rep.toFixed(1)} (${x.n})`;
    console.log(`  ${clase}: sí ${linea(si)} · no ${linea(no)}`);
    if (clase === 'urgencia') {
        comprueba('urgencia: atenderla paga más y da más reputación', si.cred > no.cred && si.rep > no.rep + 2);
    } else {
        // (con un margen: una décima de estrella o un 5 % de créditos por minuto)
        const domina = (a, b) => a.cred >= b.cred * 0.95 && a.est >= b.est - 0.1;
        comprueba(`${clase}: ni "siempre sí" ni "siempre no" ganan en créditos y estrellas a la vez`, !domina(si, no) && !domina(no, si));
    }
}

console.log('--- La ventanilla ---');
function ventanilla(llamaTras) {
    let turista = 0, miedoso = 0, n = 0;
    for (let k = 0; k < 400 && n < 120; k++) {
        semilla = 5000 + k * 7919;
        const r = viaje(20000 + k, () => false, llamaTras, { vista: true, tipos: ['turista', 'turista', 'miedoso'] });
        if (!r || !r.tipos.includes('ventanilla')) continue;
        const vs = r.contrato.viajeros;
        const t = vs.filter((v) => v.tipo === 'turista'), m = vs.filter((v) => v.tipo === 'miedoso');
        if (!t.length || !m.length) continue;
        n++;
        turista += t.reduce((s, v) => s + v.confort, 0) / t.length;
        miedoso += m.reduce((s, v) => s + v.confort, 0) / m.length;
    }
    return { n, turista: turista / Math.max(1, n), miedoso: miedoso / Math.max(1, n) };
}
const [pronto, nunca] = conProb('viajeros_prob_ventanilla', 1, () => [ventanilla(3), ventanilla(Infinity)]);
console.log(`  llamarles a los 3 s: turista ${pronto.turista.toFixed(1)}, miedoso ${pronto.miedoso.toFixed(1)} (${pronto.n})`);
console.log(`  dejarles:            turista ${nunca.turista.toFixed(1)}, miedoso ${nunca.miedoso.toFixed(1)} (${nunca.n})`);
comprueba('llamarles pronto le cuesta al turista', pronto.turista < nunca.turista - 3);
comprueba('dejarles le cuesta al miedoso', nunca.miedoso < pronto.miedoso - 3);

console.log('--- El ladeo ---');
{
    V._reinicia();
    const ship = { token: 'tl', name: 'P', credits: 1e6 };
    let o = null;
    while (!o || o.viajeros.length < 3) o = V._nuevaOferta(mundo, puestos[0], rnd, 9e9);
    o.viajeros = o.viajeros.slice(0, 3);
    for (const v of o.viajeros) { v.tipo = 'turista'; v.kg = 80; }
    V._ponOferta('A', o);
    V.acepta(o.id, ship, { plazas: 8 });
    V.embarca('tl', 'A');
    const c = V.activo(o.id);
    c.vueloS = 100;
    conProb('viajeros_prob_ventanilla', 1, () => V.tick('tl', { volando: true, alt: 300, vel: 100, vista: { nombre: 'X', lado: 'estribor' },
        pos: Object.assign({ planetaId: 'p1' }, dir(10, 0)), kmA: () => 50 }, 1, mundo, 9e9));
    const ld = V.ladeo('tl');
    const esperado = Math.min(Ajustes.valor('viajeros_ventanilla_tope'), 240 * Ajustes.valor('viajeros_ventanilla_k'));
    comprueba('tres turistas de 80 kg a estribor ladean la nave lo previsto', ld && ld.lado === 'estribor' && Math.abs(ld.d - esperado) < 1e-3,
        ld ? `${ld.lado} ${ld.d}` : 'nada');
    V.vuelvanAsientos('tl');
    comprueba('y "vuelvan a sus asientos" lo quita', V.ladeo('tl') === null);
}

console.log('--- El anuncio con pronóstico ---');
// Golpes de 1,5 s de 2,2 g lateral cada 60-120 s. Con pronóstico: se anuncia 10 s antes de cada uno.
// A ciegas: los mismos anuncios, en momentos al azar. Se mira el confort final del miedoso.
function anuncios(conPronostico) {
    let suma = 0;
    for (let k = 0; k < 60; k++) {
        V._reinicia();
        const ship = { token: 'ta', name: 'P', credits: 1e6 };
        let o = null;
        while (!o) o = V._nuevaOferta(mundo, puestos[0], rnd, 9e9);
        o.viajeros = o.viajeros.slice(0, 1);
        o.viajeros[0].tipo = 'miedoso';
        V._ponOferta('A', o);
        V.acepta(o.id, ship, { plazas: 8 });
        V.embarca('ta', 'A');
        const c = V.activo(o.id);
        c.ruta.n = 99;          // sin peticiones: solo golpes
        const golpes = [];
        for (let t = 60; t < 900; t += 60 + Math.floor(rnd() * 60)) golpes.push(t);
        const avisos = conPronostico ? golpes.map((t) => t - 10) : golpes.map(() => 20 + Math.floor(rnd() * 860));
        for (let t = 0; t < 900; t++) {
            const ahora = 9e9 + t * 1000;
            if (avisos.includes(t)) V.anuncia('ta', ahora);
            const golpe = golpes.some((g) => t >= g && t < g + 2);
            V.paso('ta', Array.from({ length: 10 }, () => (golpe ? { ade: 0, lat: 2.2, ver: 1 } : { ade: 0, lat: 0.1, ver: 1 })), 0.1);
            V.tick('ta', { volando: true, alt: 600, vel: 150 }, 1, mundo, ahora);
        }
        suma += c.viajeros[0].confort;
    }
    return suma / 60;
}
const cp = anuncios(true), cc = anuncios(false);
comprueba('el anuncio a tiempo protege más que a ciegas', cp > cc + 5, `con pronóstico ${cp.toFixed(1)}, a ciegas ${cc.toFixed(1)}`);

console.log('');
console.log(fallos ? `${fallos} FALLOS` : 'TODO CORRECTO');
process.exit(fallos ? 1 : 0);
