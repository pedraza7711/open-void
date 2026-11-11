'use strict';

// Fase 4 de las estaciones: puertas con tarjeta, peligros y dificultad, sin
// servidor:
//
//     node server/tests/estacion_peligros.js
//
// Que cualquier estacion se puede terminar (1000 semillas por nivel,
// resolviendola como lo haria un jugador: abrir cajas, coger tarjetas,
// abrir puertas, hasta el puente), que las puertas cerradas tapan y cortan
// el paso a los enemigos, que cada peligro hace lo que dice, y que el nivel
// se nota.

const Estaciones = require('../estaciones.js');
const Peligros = require('../estacion_peligros.js');
const IA = require('../estacion_ia.js');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}
const C = Estaciones.CELDA;
const DX = [0, 1, 0, -1];
const DZ = [-1, 0, 1, 0];
let s0 = 11;
const azar = () => { s0 = (s0 * 16807) % 2147483647; return s0 / 2147483647; };


// --- 1. Se puede terminar: como un jugador, sin mirar el validador ---
function resuelve(desc) {
    const porClave = new Map(desc.celdas.map((c) => [c.x + ',' + c.z, c]));
    const abiertas = new Set();
    const llaves = {};
    const registradas = new Set();
    for (let vuelta = 0; vuelta < 10; vuelta++) {
        const llega = new Set([0]);
        const cola = [desc.celdas[0]];
        while (cola.length) {
            const c = cola.shift();
            for (let s = 0; s < 4; s++) {
                if (!c.puertas[s]) continue;
                const v = porClave.get((c.x + DX[s]) + ',' + (c.z + DZ[s]));
                if (!v || llega.has(v.i)) continue;
                const cerr = desc.cerraduras.find((p) => ((p.a === c.i && p.b === v.i) || (p.a === v.i && p.b === c.i)));
                if (cerr && !abiertas.has(cerr.id)) continue;
                llega.add(v.i);
                cola.push(v);
            }
        }
        if (llega.has(desc.celdas.findIndex((c) => c.mod === 'puente'))) return { ok: true, abiertas: abiertas.size };
        for (const cj of desc.cajas) {
            if (!llega.has(cj.celda) || registradas.has(cj.id)) continue;
            registradas.add(cj.id);
            for (const x of cj.extra || []) llaves[x.id] = (llaves[x.id] || 0) + x.n;
        }
        for (const p of desc.cerraduras) {
            if (abiertas.has(p.id) || !(llega.has(p.a) || llega.has(p.b)) || !(llaves[p.llave] > 0)) continue;
            llaves[p.llave]--;
            abiertas.add(p.id);
        }
    }
    return { ok: false };
}

const cuenta = { 1: {}, 2: {}, 3: {} };
const conCerradura = { 1: 0, 2: 0, 3: 0 };
let sinTerminar = [];
let malasGrafo = [];
let puenteSinArma = 0;
for (const n of [1, 2, 3]) {
    for (let s = 1; s <= 1000; s++) {
        const d = Estaciones.genera(s * 7919 + n, n);
        const e = Estaciones.validaGrafo(d);
        if (e.length) malasGrafo.push(s + '/' + n + ': ' + e[0]);
        const r = resuelve(d);
        if (!r.ok) sinTerminar.push(s + '/' + n);
        if (d.cerraduras.length > 0) conCerradura[n]++;
        for (const h of d.peligros) cuenta[n][h.tipo] = (cuenta[n][h.tipo] || 0) + 1;
        cuenta[n].total = (cuenta[n].total || 0) + d.peligros.length;
        if (n === 3) {
            const cj = d.cajas.find((c) => d.celdas[c.celda].mod === 'puente');
            if (cj && !(cj.extra || []).some((x) => x.id === 'blaster' || x.id === 'rifle_pulsos')) puenteSinArma++;
        }
    }
}
comprueba('3000 planos validos (tarjetas antes de sus puertas)', malasGrafo.length === 0, malasGrafo.slice(0, 3).join(' | '));
comprueba('todas se terminan: tarjeta a tarjeta hasta el puente', sinTerminar.length === 0,
    sinTerminar.length ? sinTerminar.slice(0, 8).join(' ') : '3000 de 3000');
comprueba('casi todas llevan puertas con tarjeta', conCerradura[1] > 900 && conCerradura[2] > 900 && conCerradura[3] > 900,
    JSON.stringify(conCerradura));
comprueba('nivel 1 sin minas ni torretas', !cuenta[1].mina && !cuenta[1].torreta, JSON.stringify(cuenta[1]));
comprueba('mas peligros cuanto mas nivel', cuenta[1].total < cuenta[2].total && cuenta[2].total < cuenta[3].total,
    (cuenta[1].total / 1000).toFixed(1) + ' / ' + (cuenta[2].total / 1000).toFixed(1) + ' / ' + (cuenta[3].total / 1000).toFixed(1) + ' por estacion');
comprueba('los cinco peligros salen en nivel 3', ['arco', 'radiacion', 'vacio', 'mina', 'torreta'].every((t) => cuenta[3][t] > 0),
    JSON.stringify(cuenta[3]));
comprueba('el puente de nivel 3 guarda un arma', puenteSinArma === 0, puenteSinArma + ' sin ella');

// El reparto de enemigos es progresivo: nadie en las dos primeras celdas,
// pocos y sueltos en el primer tramo, no mas del maximo del nivel y como
// mucho dos en una sala grande (un espacio abierto: mas era una emboscada
// al abrir la primera puerta). Y ninguna torreta nada mas entrar.
{
    const mal = [];
    for (const n of [1, 2, 3]) {
        for (let s = 1; s <= 1000; s++) {
            const d = Estaciones.genera(s * 7919 + n, n);
            const porClave = new Map(d.celdas.map((c) => [c.x + ',' + c.z, c]));
            const dist = new Array(d.celdas.length).fill(-1);
            dist[0] = 0;
            const cola = [0];
            while (cola.length) {
                const c = d.celdas[cola.shift()];
                for (let k = 0; k < 4; k++) {
                    const v = c.puertas[k] && porClave.get((c.x + DX[k]) + ',' + (c.z + DZ[k]));
                    if (v && dist[v.i] < 0) { dist[v.i] = dist[c.i] + 1; cola.push(v.i); }
                }
            }
            const cerca = d.enemigos.filter((e) => dist[e.celda] <= Estaciones.DIST_CERCA);
            const porGrande = {};
            for (const e of d.enemigos) {
                const c = d.celdas[e.celda];
                if (c.grande !== undefined) porGrande[c.grande] = (porGrande[c.grande] || 0) + 1;
            }
            if (d.enemigos.some((e) => dist[e.celda] < 3)) mal.push(s + '/' + n + ' uno en la entrada');
            else if (cerca.length > Estaciones.ENEMIGOS_CERCA[n]) mal.push(s + '/' + n + ' ' + cerca.length + ' en el primer tramo');
            else if (d.enemigos.length > Estaciones.MAX_ENEMIGOS[n]) mal.push(s + '/' + n + ' demasiados');
            else if (Object.values(porGrande).some((k) => k > 2)) mal.push(s + '/' + n + ' sala grande llena');
            else if (d.peligros.some((h) => h.tipo === 'torreta' && dist[h.celda] <= 3
                && d.celdas[h.celda].mod !== 'puente')) mal.push(s + '/' + n + ' torreta en la entrada');
        }
    }
    comprueba('enemigos: pocos al entrar y mas cuanto mas hondo', mal.length === 0,
        mal.length ? mal.slice(0, 5).join(' | ') : '3000 de 3000');
}

// La sala final: el puente, cerrado por su propia puerta con tarjeta, con lo
// mejor (al menos 3 cajas raras) y una compuerta de evacuacion a la nave en
// una pared sin puerta.
{
    let mal = [];
    for (const n of [1, 2, 3]) {
        for (let s = 1; s <= 1000; s++) {
            const d = Estaciones.genera(s * 7919 + n, n);
            const p = d.celdas.find((c) => c.mod === 'puente');
            const ev = d.evacuacion;
            if (!d.cerraduras.some((c) => c.b === p.i)) mal.push(s + '/' + n + ' sin tarjeta');
            else if (d.cajas.filter((c) => c.celda === p.i && c.tabla === 'rara').length < 3) mal.push(s + '/' + n + ' poco botin');
            else if (!ev || ev.celda !== p.i || p.puertas[ev.lado]) mal.push(s + '/' + n + ' sin evacuacion');
        }
    }
    comprueba('la sala final: el puente, con tarjeta, lo mejor y evacuacion', mal.length === 0,
        mal.length ? mal.slice(0, 5).join(' ') : '3000 de 3000');
    const inst = Estaciones.abre({ id: 'ev_pel_evac', semilla: 777, nivel: 2 });
    const ev = inst.desc.evacuacion;
    comprueba('  junto a la compuerta de evacuacion se puede volver a la nave', Estaciones.enSalida(inst, ev.sx, ev.sz)
        && !Estaciones.enSalida(inst, ev.sx - (ev.px - ev.sx) * 4, ev.sz - (ev.pz - ev.sz) * 4));
}


// --- 2. Instancias para lo demas: una semilla con cada cosa ---
function busca(nivel, cond) {
    for (let s = 1; s < 5000; s++) {
        const d = Estaciones.genera(s, nivel);
        if (cond(d)) return s;
    }
    return 0;
}
let nInst = 0;
function instancia(semilla, nivel, ev) {
    const id = 'ev_pel_' + (nInst++);
    return Estaciones.abre(Object.assign({ id, semilla, nivel }, ev || {}));
}
function tic(inst, jugadores, desde, ms) {
    const todo = { danos: [], disparos: [], revientan: [], enVacio: [], zonas: [] };
    for (let t = desde; t < desde + ms; t += 100) {
        const r = Peligros.tick(inst, jugadores, 0.1, t, azar);
        for (const k of ['danos', 'disparos', 'revientan', 'enVacio']) todo[k].push(...r[k].map((x) => Object.assign({ t }, typeof x === 'object' ? x : { id: x })));
        todo.zonas.push(r.zonas);
    }
    return todo;
}

// Puerta cerrada: tapa, corta a los enemigos y se abre solo de cerca.
{
    const inst = instancia(busca(3, (d) => d.cerraduras.length === 2), 3);
    const p = inst.desc.cerraduras[0];
    const a = inst.desc.celdas[p.a];
    const b = inst.desc.celdas[p.b];
    const ca = { x: a.x * C, y: 1.2, z: a.z * C };
    const cb = { x: b.x * C, y: 1.2, z: b.z * C };
    comprueba('la puerta cerrada es solida', Estaciones.solidos(inst).some((k) => k.id === p.id));
    comprueba('  no se ve a traves de ella', !Estaciones.aLaVista(inst,
        { x: p.px - DX[p.lado] * 1.5, y: 1.2, z: p.pz - DZ[p.lado] * 1.5 }, { x: p.px + DX[p.lado] * 1.5, y: 1.2, z: p.pz + DZ[p.lado] * 1.5 }));
    comprueba('  y los enemigos no tienen ruta por ella', IA.celdasEntre(inst, a, b) === null);
    comprueba('  de lejos no se abre', !Estaciones.abrePuerta(inst, p.id, ca.x - DX[p.lado] * 3, ca.z - DZ[p.lado] * 3).ok);
    const r = Estaciones.abrePuerta(inst, p.id, p.px - DX[p.lado] * 1.2, p.pz - DZ[p.lado] * 1.2);
    comprueba('  delante de ella, si', r.ok, r.razon || '');
    comprueba('  abierta ya no tapa', !Estaciones.solidos(inst).some((k) => k.id === p.id)
        && IA.celdasEntre(inst, a, b) !== null);
    comprueba('  y queda apuntada en el evento', inst.ev.puertasAbiertas.includes(p.id));
    void cb;
    // La tarjeta sale de su caja, con el resto del botin.
    const cj = inst.desc.cajas.find((c) => (c.extra || []).some((x) => x.id === p.llave));
    const botin = Estaciones.botinDe(inst, cj.id);
    comprueba('la caja de la tarjeta la da al abrirla', botin.some((x) => x.id === 'llave_nivel_3'), JSON.stringify(botin));
}

// Puertas correderas: cerradas tapan la vista y los tiros; con alguien al
// lado se abren. Y un enemigo al otro lado de una cerrada ni ve ni dispara.
{
    const inst = instancia(99, 1);
    const pu = Estaciones.correderas(inst).find((p) => !Estaciones.cerradaEntre(inst, p.a, p.b));
    const ns = pu.s.z < pu.s.x; // la hoja va a lo largo de X: se cruza en Z
    const lado = (k) => ({ x: pu.c.x + (ns ? 0 : k), y: 1.4, z: pu.c.z + (ns ? k : 0) });
    comprueba('hasta el primer tic, las correderas no tapan (pruebas sin servidor)',
        Estaciones.aLaVista(inst, lado(-3), lado(3)));
    Estaciones.mueveCorrederas(inst, []);
    comprueba('sin nadie cerca, una puerta cerrada tapa la vista', !Estaciones.aLaVista(inst, lado(-3), lado(3)));
    comprueba('  pero no las rutas (se abre al llegar)', IA.libre(inst, lado(-3), lado(3)));
    Estaciones.mueveCorrederas(inst, [{ x: pu.c.x, z: pu.c.z }]);
    comprueba('  con alguien al lado se abre y se ve', Estaciones.aLaVista(inst, lado(-3), lado(3)));
    // Un enemigo plantado a un lado, mirando; el piloto al otro, a 6 m.
    Estaciones.mueveCorrederas(inst, []);
    const e = Array.from(IA.prepara(inst).values())[0];
    const a = lado(-3);
    const b = lado(3);
    e.x = a.x; e.z = a.z; e.hx = b.x - a.x; e.hz = b.z - a.z;
    const l = Math.hypot(e.hx, e.hz); e.hx /= l; e.hz /= l;
    e.estado = 'ataque';
    let tiros = 0;
    for (let t = 0; t < 3000; t += 100) {
        tiros += IA.tick(inst, [{ id: 'p1', x: b.x, y: 0, z: b.z }], 0.1, 5000000 + t, azar).disparos
            .filter((d) => d.por === 'e:' + e.id).length;
        e.x = a.x; e.z = a.z;
        Estaciones.mueveCorrederas(inst, []);
    }
    comprueba('un enemigo no dispara a traves de una puerta cerrada', tiros === 0, tiros + ' tiros');
}

// Arco: solo hace daño encendido, y solo en su franja.
{
    const inst = instancia(busca(2, (d) => d.peligros.some((h) => h.tipo === 'arco')), 2);
    const h = inst.desc.peligros.find((x) => x.tipo === 'arco');
    const dentro = [{ id: 'p1', x: h.px, y: 0, z: h.pz }];
    const r = tic(inst, dentro, 1000000, 6400);
    const fuera = r.danos.filter((d) => !Peligros.arcoActivo(h, d.t));
    comprueba('arco: chispazos al cruzarlo', r.danos.length >= 2 && r.danos.length <= 6,
        r.danos.length + ' en 6,4 s, de ' + (r.danos[0] || {}).dano);
    comprueba('  solo mientras chasquea', fuera.length === 0);
    const lejos = [{ id: 'p1', x: h.px + (h.eje === 0 ? 0 : 1.6), y: 0, z: h.pz + (h.eje === 0 ? 1.6 : 0) }];
    comprueba('  a un paso y medio, nada', tic(inst, lejos, 2000000, 6400).danos.length === 0);
}

// Radiacion: poco a poco, lo que dice su dosis.
{
    const inst = instancia(busca(3, (d) => d.peligros.some((h) => h.tipo === 'radiacion')), 3);
    const h = inst.desc.peligros.find((x) => x.tipo === 'radiacion');
    const r = tic(inst, [{ id: 'p1', x: h.px + 1, y: 0, z: h.pz }], 1000, 5000);
    const total = r.danos.reduce((s, d) => s + d.dano, 0);
    comprueba('radiacion: ~' + Peligros.DPS_RADIACION[3] * 5 + ' en 5 s dentro', Math.abs(total - Peligros.DPS_RADIACION[3] * 5) <= 3,
        total + ' en ' + r.danos.length + ' golpes');
    comprueba('  y avisa en el HUD', r.zonas.some((z) => z.p1 === 'radiacion'));
    const fuera = tic(inst, [{ id: 'p1', x: h.px + 3.6, y: 0, z: h.pz }], 10000, 3000);
    comprueba('  fuera de su radio, nada', fuera.danos.length === 0);
}

// Vacio: quien esta en la sala sale en enVacio (el parche lo gasta server.js).
{
    const inst = instancia(busca(1, (d) => d.peligros.some((h) => h.tipo === 'vacio')), 1);
    const h = inst.desc.peligros.find((x) => x.tipo === 'vacio');
    const r = tic(inst, [{ id: 'p1', x: h.px + 2.5, y: 0, z: h.pz - 2.5 }, { id: 'p2', x: h.px + C, y: 0, z: h.pz }], 1000, 300);
    comprueba('vacio: en toda la sala, y solo en ella', r.enVacio.some((x) => x.id === 'p1') && !r.enVacio.some((x) => x.id === 'p2'));
}

// Mina: pita, revienta a los 0,9 s, hace daño, y no vuelve.
{
    const semilla = busca(2, (d) => d.peligros.some((h) => h.tipo === 'mina'));
    const ev = {};
    const inst = instancia(semilla, 2, ev);
    const h = inst.desc.peligros.find((x) => x.tipo === 'mina');
    const encima = [{ id: 'p1', x: h.px + 0.8, y: 0, z: h.pz }];
    let r = tic(inst, encima, 1000, 800);
    comprueba('mina: al pisarla pita, no revienta en seco', r.revientan.length === 0
        && Peligros.paraCliente(inst, 1800).minas.includes(h.id));
    r = tic(inst, encima, 1800, 300);
    comprueba('  a los 0,9 s revienta', r.revientan.some((m) => m.id === h.id));
    const d = r.danos.find((x) => x.id === 'p1');
    comprueba('  y hace daño', d && d.dano >= 30, d ? d.dano + ' de vida' : 'nada');
    comprueba('  apuntada en el evento', (inst.ev.peligrosFuera || []).includes(h.id));
    const otra = Estaciones.abre({ id: 'ev_pel_rehecha', semilla, nivel: 2, peligrosFuera: inst.ev.peligrosFuera });
    comprueba('  y al rehacer la estacion ya no esta', !Peligros.prepara(otra).has(h.id));
}
{
    const inst = instancia(busca(2, (d) => d.peligros.some((h) => h.tipo === 'mina')), 2);
    const h = inst.desc.peligros.find((x) => x.tipo === 'mina');
    const o = { x: h.px + 6, y: 1.6, z: h.pz };
    const dir = { x: -6, y: -1.45, z: 0 };
    const l = Math.hypot(dir.x, dir.y, dir.z);
    const b = Peligros.blanco(inst, o, { x: dir.x / l, y: dir.y / l, z: dir.z / l }, 50);
    comprueba('una mina se puede disparar', b && b.id === h.id);
    Peligros.golpea(inst, h.id, 18, 5000);
    const r = tic(inst, [{ id: 'lejos', x: h.px + 6, y: 0, z: h.pz }], 5000, 200);
    comprueba('  y revienta sin que nadie la pise, lejos del que dispara', r.revientan.some((m) => m.id === h.id)
        && r.danos.length === 0);
}

// Torreta: dispara a quien ve (tras reaccionar), no a traves de paredes, y se rompe.
{
    const inst = instancia(busca(3, (d) => d.peligros.some((h) => h.tipo === 'torreta')), 3);
    const h = inst.desc.peligros.find((x) => x.tipo === 'torreta');
    const c = inst.desc.celdas[h.celda];
    let sitio = null;
    for (let s = 0; s < 4 && !sitio; s++) {
        if (!c.puertas[s]) continue;
        const q = { x: c.x * C + DX[s] * 2.2, z: c.z * C + DZ[s] * 2.2 };
        if (Estaciones.aLaVista(inst, { x: h.px, y: h.py - 0.25, z: h.pz }, { x: q.x, y: 1.2, z: q.z })) sitio = q;
    }
    comprueba('torreta: hay sitio desde donde se la ve', !!sitio);
    if (sitio) {
        const r = tic(inst, [{ id: 'p1', x: sitio.x, y: 0, z: sitio.z }], 1000, 4000);
        comprueba('  dispara al que ve', r.disparos.length >= 2, r.disparos.length + ' tiros, '
            + r.disparos.filter((d) => d.que === 'persona').length + ' dan');
        comprueba('  pero no en el mismo instante', r.disparos.length > 0 && r.disparos[0].t >= 1900);
    }
    // Otra celda cualquiera sin vista: nada.
    const lejos = inst.desc.celdas.find((x) => Math.abs(x.x - c.x) + Math.abs(x.z - c.z) >= 3);
    const r2 = tic(inst, [{ id: 'p2', x: lejos.x * C, y: 0, z: lejos.z * C }], 20000, 3000);
    comprueba('  no dispara a quien no ve', r2.disparos.length === 0);
    let rota = false;
    for (let k = 0; k < 10 && !rota; k++) rota = Peligros.golpea(inst, h.id, 18, 30000 + k).rota;
    comprueba('  a tiros se rompe', rota && !Peligros.prepara(inst).has(h.id) && inst.ev.peligrosFuera.includes(h.id));
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
