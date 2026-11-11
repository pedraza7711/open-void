'use strict';
// Escribe el plano de un pueblo sobre un relieve de dunas de mentira (allanado
// como en el juego) y la rejilla de ese relieve, para verlo en Blender
// (tools/blender_pueblo_vista.py) sin arrancar el juego.
//
//   node server/tests/pueblo_plano_prueba.js <salida.json> [semilla] [tipo] [estilo: desierto|nieve]

const fs = require('fs');
const Pueblos = require('../pueblos.js');

const salida = process.argv[2] || 'pueblo_plano.json';
const semilla = Number(process.argv[3] || 12345);
const tipo = process.argv[4] || 'colonia';
const estilo = process.argv[5] || 'desierto';

const A = Pueblos.ALLANADO;
const natural = (x, z) => 2.6 * Math.sin(x / 23 + 1.3) + 1.9 * Math.cos(z / 17) + 1.1 * Math.sin((x + z) / 9) + 0.004 * x * z / 10;
const cota = natural(0, 0);
const smooth = (a, b, t) => { const u = Math.max(0, Math.min(1, (t - a) / (b - a))); return u * u * (3 - 2 * u); };
const suelo = (x, z) => {
    const d = Math.hypot(x, z);
    return cota + (natural(x, z) - cota) * smooth(A.radio, A.radio + A.talud, d) - cota;
};
const plano = Pueblos.genera(semilla, tipo, { estilo, suelo, nRanuras: 12, nBahias: 4 });
const paso = 2.0, n = 120;
const rejilla = [];
for (let j = 0; j <= n; j++) {
    const fila = [];
    for (let i = 0; i <= n; i++) fila.push(+suelo(-n * paso / 2 + i * paso, -n * paso / 2 + j * paso).toFixed(3));
    rejilla.push(fila);
}
fs.writeFileSync(salida, JSON.stringify({ plano, rejilla: { paso, n, alturas: rejilla } }));
console.log(`plano ${tipo} ${semilla}: ${plano.piezas.length} piezas -> ${salida}`);
