'use strict';
// Escribe el plano de un asentamiento del MAR para verlo en Blender sin arrancar el juego
// (tools/blender_pueblo_mar_vista.py).
//
//   node server/tests/pueblo_mar_prueba.js <salida.json> [tipo] [semilla]
//
// Sin planeta: el generador no necesita relieve (la cubierta esta en y = 0 y el agua en calma,
// CUBIERTA metros mas abajo).

const fs = require('fs');
const Mar = require('../pueblos_mar');
const MODELOS = require('../puestos_modelos.json');

const salida = process.argv[2] || 'pueblo_mar.json';
const tipo = process.argv[3] || 'colonia';
const semilla = Number(process.argv[4] || 12345);
const m = MODELOS.tipos[tipo] || {};
const plano = Mar.genera(semilla, tipo, { nRanuras: (m.ranuras || []).length || 12, nBahias: (m.bahias || []).length || 4 });
fs.writeFileSync(salida, JSON.stringify(plano));
console.log(tipo, semilla, plano.piezas.length, 'piezas, radio', plano.radio, '->', salida);
