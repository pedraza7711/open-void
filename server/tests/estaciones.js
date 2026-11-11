'use strict';

// El generador de estaciones abandonadas (estaciones.js), sin servidor:
//
//     node server/tests/estaciones.js
//
// Que la misma semilla da la misma estacion, que todas las que salen se
// pueden recorrer enteras (validaGrafo) y que el tamaño, las salas y las
// cajas cuadran con el nivel. Y que el botin de una caja es fijo.

const Estaciones = require('../estaciones.js');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}

// --- Determinismo ---
const a = JSON.stringify(Estaciones.genera(12345, 2));
const b = JSON.stringify(Estaciones.genera(12345, 2));
comprueba('la misma semilla da la misma estacion', a === b);
comprueba('otra semilla da otra estacion', a !== JSON.stringify(Estaciones.genera(12346, 2)));

// --- Validez en masa ---
const errores = [];
const tamaños = { 1: [], 2: [], 3: [] };
const temas = new Set();
const modulos = new Set();
let cajasRaras = { 1: 0, 2: 0, 3: 0 };
let cajasTotal = { 1: 0, 2: 0, 3: 0 };
for (let nivel = 1; nivel <= 3; nivel++) {
    for (let s = 0; s < 500; s++) {
        const semilla = s * 7919 + nivel * 104729;
        const d = Estaciones.genera(semilla, nivel);
        const e = Estaciones.validaGrafo(d);
        if (e.length > 0) errores.push(semilla + '/' + nivel + ': ' + e[0]);
        tamaños[nivel].push(d.celdas.length);
        temas.add(d.tema.id);
        d.celdas.forEach((c) => modulos.add(c.mod));
        cajasTotal[nivel] += d.cajas.length;
        cajasRaras[nivel] += d.cajas.filter((c) => c.tabla === 'rara').length;
    }
}
comprueba('1500 estaciones se recorren enteras', errores.length === 0,
    errores.length ? errores.slice(0, 3).join(' | ') : '');
const media = (l) => l.reduce((s, x) => s + x, 0) / l.length;
comprueba('nivel 1 es mas pequeña que nivel 3', media(tamaños[1]) < media(tamaños[3]),
    media(tamaños[1]).toFixed(1) + ' / ' + media(tamaños[2]).toFixed(1) + ' / ' + media(tamaños[3]).toFixed(1));
comprueba('no pasa del maximo de celdas', Math.max(...tamaños[3]) <= Estaciones.MAX_CELDAS[3]);
comprueba('salen los cinco temas', temas.size === Estaciones.TEMAS.length, Array.from(temas).join(','));
comprueba('salen los cuatro pasillos', ['pasillo_recto', 'pasillo_esquina', 'pasillo_t', 'pasillo_cruz']
    .every((m) => modulos.has(m)));
comprueba('salen todas las salas', Estaciones.SALAS.every((m) => modulos.has(m)), Array.from(modulos).join(','));
const pr = (n) => cajasRaras[n] / Math.max(1, cajasTotal[n]);
comprueba('mas cajas raras a mas nivel', pr(1) < pr(2) && pr(2) < pr(3),
    pr(1).toFixed(2) + ' / ' + pr(2).toFixed(2) + ' / ' + pr(3).toFixed(2));
comprueba('hay cajas en todas', cajasTotal[1] > 500 && cajasTotal[3] > 500,
    cajasTotal[1] + ' / ' + cajasTotal[3]);

// --- Instancias y botin ---
const ev = { id: 'ev_prueba', semilla: 424242, nivel: 3 };
const inst = Estaciones.abre(ev);
const caja = inst.desc.cajas[0];
const lejos = Estaciones.abreCaja(inst, caja.id, caja.px + 20, caja.pz);
comprueba('una caja no se abre de lejos', !lejos.ok);
const r1 = Estaciones.abreCaja(inst, caja.id, caja.px + 1, caja.pz);
comprueba('se abre de cerca y da botin', r1.ok && r1.botin.length > 0, JSON.stringify(r1.botin));
const r2 = Estaciones.abreCaja(inst, caja.id, caja.px + 1, caja.pz);
comprueba('la segunda vez esta vacia', !r2.ok);
comprueba('se apunta en el evento', ev.cajasAbiertas.includes(caja.id));

// Tras un "reinicio": la misma caja de otra instancia igual da lo mismo,
// y la ya abierta sigue abierta.
Estaciones._instancias.clear();
const ev2 = { id: 'ev_prueba2', semilla: 424242, nivel: 3 };
const inst2 = Estaciones.abre(ev2);
const r3 = Estaciones.abreCaja(inst2, caja.id, caja.px + 1, caja.pz);
comprueba('la misma caja da siempre el mismo botin', JSON.stringify(r3.botin) === JSON.stringify(r1.botin));
Estaciones._instancias.clear();
const inst3 = Estaciones.abre(ev);
comprueba('un reinicio no rellena las cajas abiertas', inst3.abiertas.has(caja.id));

// Entrar y salir.
comprueba('se entra', Estaciones.entra(inst3, 'p1'));
comprueba('ocupada con alguien dentro', Estaciones.ocupada(ev.id));
for (let k = 2; k <= Estaciones.MAX_DENTRO; k++) Estaciones.entra(inst3, 'p' + k);
comprueba('no caben mas de ' + Estaciones.MAX_DENTRO, !Estaciones.entra(inst3, 'p99'));
const s = inst3.desc.entrada.salida;
comprueba('se sale junto a la compuerta', Estaciones.enSalida(inst3, s.px, s.pz + 1));
comprueba('no desde el fondo de la estacion', !Estaciones.enSalida(inst3, 0, 20));
for (let k = 1; k <= Estaciones.MAX_DENTRO; k++) Estaciones.sale(inst3, 'p' + k);
comprueba('libre cuando salen todos', !Estaciones.ocupada(ev.id));

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
