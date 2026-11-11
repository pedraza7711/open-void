'use strict';

// Las armas de mano (armas_mano.js) y lo solido de una estacion
// (Estaciones.solidos), sin servidor:
//
//     node server/tests/armas_mano.js
//
// Que el rayo acierta y falla donde debe, que la dispersion no pasa de la
// del arma, que las paredes de una estacion de verdad paran los disparos y
// la vista, y que la colision del servidor es la MISMA que pisa el cliente.

const fs = require('fs');
const path = require('path');
const Armas = require('../armas_mano.js');
const Estaciones = require('../estaciones.js');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}
const cerca = (a, b, e) => Math.abs(a - b) < (e || 1e-6);

// --- Geometria ---
const o = { x: 0, y: 1, z: 0 };
const adelante = { x: 0, y: 0, z: 1 };
comprueba('el rayo entra en una caja de frente', cerca(Armas.rayoCaja(o, adelante, { x: 0, y: 1, z: 5 }, { x: 2, y: 2, z: 2 }), 4));
comprueba('y no en una que esta a un lado', Armas.rayoCaja(o, adelante, { x: 5, y: 1, z: 5 }, { x: 2, y: 2, z: 2 }) === Infinity);
comprueba('ni en una que queda detras', Armas.rayoCaja(o, adelante, { x: 0, y: 1, z: -5 }, { x: 2, y: 2, z: 2 }) === Infinity);
comprueba('a una persona de frente, en su radio', cerca(Armas.rayoPersona(o, adelante, { x: 0, y: 0, z: 10 }), 10 - Armas.PERSONA_RADIO));
comprueba('por encima de su cabeza, no', Armas.rayoPersona({ x: 0, y: 2.5, z: 0 }, adelante, { x: 0, y: 0, z: 10 }) === Infinity);
const imp = Armas.impacto(o, adelante, 40, [{ c: { x: 0, y: 1, z: 20 }, s: { x: 4, y: 4, z: 1 } }],
    [{ id: 'a', x: 0, y: 0, z: 10 }, { id: 'b', x: 0, y: 0, z: 30 }]);
comprueba('lo primero que cruza es la persona de delante', imp.que === 'persona' && imp.id === 'a');
const tapado = Armas.impacto(o, adelante, 40, [{ c: { x: 0, y: 1, z: 5 }, s: { x: 4, y: 4, z: 1 } }],
    [{ id: 'a', x: 0, y: 0, z: 10 }]);
comprueba('una pared delante la protege', tapado.que === 'pared' && cerca(tapado.t, 4.5));
comprueba('sin nada, acaba en su alcance', Armas.impacto(o, adelante, 40, [], []).t === 40);

// --- Dispersion ---
let peor = 0;
let r = 1;
const azar = () => { r = (r * 16807) % 2147483647; return r / 2147483647; };
for (let k = 0; k < 2000; k++) {
    const d = Armas.desvia(adelante, Armas.ARMAS.rifle_pulsos.dispersion, azar);
    peor = Math.max(peor, Math.acos(Math.min(1, d.z)));
}
comprueba('la dispersion no pasa de la del arma', peor <= Armas.ARMAS.rifle_pulsos.dispersion + 1e-6,
    peor.toFixed(4) + ' rad');

// --- La colision del servidor es la del cliente ---
const servidor = fs.readFileSync(path.join(__dirname, '..', 'estacion_colisiones.json'), 'utf8');
const cliente = fs.readFileSync(path.join(__dirname, '..', '..', 'client', 'assets', 'estacion', 'colisiones.json'), 'utf8');
comprueba('servidor y cliente usan la misma colision', JSON.stringify(JSON.parse(servidor)) === JSON.stringify(JSON.parse(cliente)));

// --- En una estacion de verdad ---
const inst = Estaciones.abre({ id: 'ev_armas', semilla: 777, nivel: 2 });
// Con las puertas de tarjeta abiertas: cerradas son una hoja maciza a
// proposito (tests/estacion_peligros.js las prueba).
for (const p of inst.desc.cerraduras) inst.puertasAbiertas.add(p.id);
const sol = Estaciones.solidos(inst);
comprueba('la estacion tiene cajas de colision', sol.length > 200, sol.length + ' cajas');
const e = inst.desc.entrada;
const ojo = { x: e.px, y: Armas.OJOS, z: e.pz };
const aLaCompuerta = Armas.impacto(ojo, { x: 0, y: 0, z: -1 }, 40, sol, []);
comprueba('un disparo hacia la compuerta choca con la pared de la esclusa', aLaCompuerta.que === 'pared'
    && aLaCompuerta.t < 2.2, 'a ' + aLaCompuerta.t.toFixed(2) + ' m');
const alSuelo = Armas.impacto(ojo, { x: 0, y: -1, z: 0 }, 40, sol, []);
comprueba('y hacia el suelo, en el suelo', alSuelo.que === 'pared' && cerca(alSuelo.t, Armas.OJOS, 0.02));
// Por cada paso abierto entre dos celdas se ve de un lado al otro, y a
// traves de una pared cerrada no.
let pasosCiegos = 0;
let paredesQueSeVen = 0;
const DX = [0, 1, 0, -1];
const DZ = [-1, 0, 1, 0];
for (const c of inst.desc.celdas) {
    for (let lado = 0; lado < 4; lado++) {
        const a = { x: c.x * 8 + DX[lado] * 2.8, y: 1.6, z: c.z * 8 + DZ[lado] * 2.8 };
        const b = { x: c.x * 8 + DX[lado] * 5.2, y: 1.6, z: c.z * 8 + DZ[lado] * 5.2 };
        const ve = Estaciones.aLaVista(inst, a, b);
        if (c.puertas[lado] && !ve) pasosCiegos++;
        // Un lado cerrado se mira desde donde se puede estar: en un pasillo,
        // desde dentro del paso (a 2,8 m ya es el hueco muerto tras su pared).
        const desde = Estaciones.PASILLOS[c.mod] !== undefined ? 1.0 : 2.8;
        const a2 = { x: c.x * 8 + DX[lado] * desde, y: 1.6, z: c.z * 8 + DZ[lado] * desde };
        if (!c.puertas[lado] && Estaciones.aLaVista(inst, a2, b)) paredesQueSeVen++;
    }
}
comprueba('por cada paso abierto se ve al otro lado', pasosCiegos === 0, pasosCiegos + ' ciegos');
comprueba('y a traves de cada lado cerrado no', paredesQueSeVen === 0, paredesQueSeVen + ' transparentes');

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
