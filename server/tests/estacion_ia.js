'use strict';

// Los enemigos de las estaciones (estacion_ia.js), sin servidor:
//
//     node server/tests/estacion_ia.js
//
// Rutas que se pueden andar de verdad (ningun tramo atraviesa una pared ni
// un mueble), que no se ve a traves de las paredes, que un enemigo que ve a
// alguien le dispara y uno que no, no, que un disparo cercano los alerta,
// que persiguen sin atravesar nada, y que al caer sueltan botin y no
// resucitan.

const Estaciones = require('../estaciones.js');
const IA = require('../estacion_ia.js');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}
let semilla = 7;
const azar = () => { semilla = (semilla * 16807) % 2147483647; return semilla / 2147483647; };
const C = Estaciones.CELDA;

// --- Rutas: de la esclusa a cada celda, en tres estaciones enteras ---
let rutas = 0;
let malas = [];
// Las tres de siempre, y 60 mas por nivel (asi entran salas de todos los tipos
// y las grandes de 2 x 2).
const muestra = [[777, 2], [4242, 3], [99, 1]];
for (const n of [1, 2, 3]) for (let k = 1; k <= 60; k++) muestra.push([k * 104729 + n, n]);
for (const [s, n] of muestra) {
    const inst = Estaciones.abre({ id: 'ev_ia_' + s, semilla: s, nivel: n });
    // Con las puertas de tarjeta abiertas: cerradas, lo de detras no tiene
    // ruta a proposito (tests/estacion_peligros.js).
    for (const p of inst.desc.cerraduras) inst.puertasAbiertas.add(p.id);
    inst._solidos = null;
    const e = inst.desc.entrada;
    for (const c of inst.desc.celdas) {
        const desde = { x: e.px, z: e.pz + 1 };
        const hasta = { x: c.x * C, z: c.z * C };
        if (Estaciones.PASILLOS[c.mod] === undefined && c.mod !== 'esclusa') { hasta.x += 2.2; }
        const r = IA.ruta(inst, desde, hasta);
        rutas++;
        let antes = desde;
        for (const p of r) {
            if (!IA.libre(inst, antes, p)) { malas.push(s + ':' + c.i + '(' + c.mod + ')'); break; }
            antes = p;
        }
        if (r.length === 0 && c.i !== 0) malas.push(s + ':' + c.i + ' sin ruta');
    }
}
comprueba('las rutas de la esclusa a cada celda se pueden andar', malas.length === 0,
    rutas + ' rutas' + (malas.length ? ', mal: ' + malas.slice(0, 5).join(' ') : ''));

// --- Una estacion para el resto ---
const inst = Estaciones.abre({ id: 'ev_ia', semilla: 4242, nivel: 3 });
const enemigos = IA.prepara(inst);
comprueba('se ponen en pie los del plano', enemigos.size === inst.desc.enemigos.length && enemigos.size > 5,
    enemigos.size + ' enemigos');
const e = Array.from(enemigos.values())[0];
const celdaE = IA.celdaEn(inst, e.x, e.z);
comprueba('cada uno en una sala', Array.from(enemigos.values()).every((x) =>
    Estaciones.PASILLOS[IA.celdaEn(inst, x.x, x.z).mod] === undefined));

// Un jugador en la misma sala, delante: le ve y le dispara.
const delante = { id: 'p1', x: e.x - e.hx * 0, z: e.z, y: 0 };
// Lo pone al otro lado de la cruz de la sala, a ~4,4 m.
delante.x = celdaE.x * C - (e.x - celdaE.x * C);
delante.z = celdaE.z * C - (e.z - celdaE.z * C);
// Si el mueble del centro tapa ese sitio, otro brazo de la cruz que se vea.
for (const [ox, oz] of [[0, 2.2], [0, -2.2], [2.2, 0], [-2.2, 0]]) {
    if (Estaciones.aLaVista(inst, { x: e.x, y: 1.6, z: e.z }, { x: delante.x, y: 1.2, z: delante.z })) break;
    delante.x = celdaE.x * C + ox;
    delante.z = celdaE.z * C + oz;
}
e.hx = delante.x - e.x; e.hz = delante.z - e.z;
const l = Math.hypot(e.hx, e.hz); e.hx /= l; e.hz /= l;
let disparos = [];
let t = 1000000;
for (let k = 0; k < 40; k++) { t += 100; disparos = disparos.concat(IA.tick(inst, [delante], 0.1, t, azar).disparos.filter((d) => d.por === 'e:' + e.id)); }
comprueba('un enemigo que te ve pasa a atacar', e.estado === 'ataque' || e.estado === 'cubrirse', e.estado);
comprueba('  y dispara', disparos.length > 0, disparos.length + ' disparos en 4 s');
comprueba('  y acierta alguno', disparos.some((d) => d.que === 'persona' && d.id === 'p1'),
    disparos.filter((d) => d.que === 'persona').length + ' en el blanco');

// Un jugador al otro lado de una pared: ni lo ve ni le dispara.
const otra = Estaciones.abre({ id: 'ev_ia2', semilla: 4242, nivel: 3 });
const e2 = Array.from(IA.prepara(otra).values())[0];
const c2 = IA.celdaEn(otra, e2.x, e2.z);
let tapado = null;
for (let s = 0; s < 4 && !tapado; s++) {
    if (c2.puertas[s]) continue;
    const DX = [0, 1, 0, -1];
    const DZ = [-1, 0, 1, 0];
    const p = { id: 'p2', x: c2.x * C + DX[s] * (C * 0.5 + 2.0), y: 0, z: c2.z * C + DZ[s] * (C * 0.5 + 2.0) };
    if (Math.hypot(p.x - e2.x, p.z - e2.z) < 8) tapado = p;
}
if (tapado) {
    let d2 = [];
    // Solo cuentan los suyos: otro enemigo de la estacion puede ver ese sitio.
    for (let k = 0; k < 30; k++) { t += 100; d2 = d2.concat(IA.tick(otra, [tapado], 0.1, t, azar).disparos.filter((d) => d.por === 'e:' + e2.id)); }
    comprueba('a traves de una pared no te ve ni te dispara', d2.length === 0 && e2.estado !== 'ataque',
        e2.estado + ', ' + d2.length + ' disparos');
} else {
    comprueba('hay una pared cerrada junto al enemigo para probar', false);
}

// Un disparo cerca lo alerta aunque no vea al que dispara.
const e3 = Array.from(IA.prepara(otra).values())[1];
e3.estado = 'reposo';
IA.ruido(otra, e3.x + 3, e3.z, t);
comprueba('un disparo cerca lo pone en alerta', e3.estado === 'alerta' || e3.estado === 'ataque', e3.estado);

// Persigue sin atravesar nada: un jugador lejos, en la esclusa, visto una vez.
// Con las puertas de tarjeta abiertas (cerradas, los de detras no tienen
// camino), uno que no sea ninguno de los de antes.
for (const p of otra.desc.cerraduras) otra.puertasAbiertas.add(p.id);
otra._solidos = null;
otra._solidosTodo = null;
const e4 = Array.from(IA.prepara(otra).values()).filter((x) => x !== e2 && x !== e3
    && IA.celdasEntre(otra, IA.celdaEn(otra, x.x, x.z), otra.desc.celdas[0]))
    .sort((a, b) => Math.hypot(b.x, b.z) - Math.hypot(a.x, a.z))[0];
const ent = otra.desc.entrada;
e4.estado = 'alerta';
e4.ultimaPos = { x: ent.px, z: ent.pz + 1 };
e4.tVisto = t;
e4.ruta = [];
let atraviesa = 0;
let antes = { x: e4.x, z: e4.z };
const inicio = Math.hypot(e4.x - ent.px, e4.z - ent.pz);
for (let k = 0; k < 200; k++) {
    t += 100;
    IA.tick(otra, [], 0.1, t, azar);
    if (!IA.libre(otra, antes, e4)) atraviesa++;
    antes = { x: e4.x, z: e4.z };
}
const fin = Math.hypot(e4.x - ent.px, e4.z - ent.pz);
comprueba('va a donde te vio por ultima vez', fin < inicio - 4 || fin < 2, inicio.toFixed(1) + ' m -> ' + fin.toFixed(1) + ' m');
comprueba('  sin atravesar paredes ni muebles', atraviesa === 0, atraviesa + ' tramos a traves');

// Caer: suelta botin, queda apuntado y no vuelve.
const r = IA.dana(inst, e.id, 9999, { x: delante.x, z: delante.z }, t, azar);
comprueba('al caer suelta una bolsa con botin', r.muerto && r.bolsa && r.bolsa.cosas.length > 0,
    r.bolsa ? JSON.stringify(r.bolsa.cosas) : '');
comprueba('  y se apunta en el evento', inst.ev.enemigosMuertos.includes(e.id));
comprueba('  ya no cuenta ni como blanco', !IA.comoBlancos(inst).some((b) => b.id === 'e:' + e.id));
Estaciones._instancias.clear();
const tras = Estaciones.abre(inst.ev);
comprueba('  y tras un reinicio sigue muerto', !IA.prepara(tras).has(e.id));

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
