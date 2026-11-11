'use strict';
// Escribe el plano de una TERMINAL DE VIAJEROS para verlo en Blender sin arrancar el juego
// (tools/blender_terminal_vista.py).
//
//   node server/tests/terminal_prueba.js <salida.json> [variante] [semilla]
//
// variante: pradera | bosque | desierto | nieve | exotico | mar. Sin planeta: el suelo es plano.

const fs = require('fs');
const T = require('../terminales');

const salida = process.argv[2] || 'terminal.json';
const variante = process.argv[3] || 'pradera';
const semilla = Number(process.argv[4] || 12345);
const plano = T.genera(semilla, 'terminal', { variante });
fs.writeFileSync(salida, JSON.stringify(plano));
console.log(variante, semilla, plano.piezas.length, 'piezas, radio', plano.radio, '->', salida);
