// Vuelca el plano de sistemas (server/sistemas_nave/) a JSON para Blender:
//
//     node tools/sistemas_exporta.js
//
// Lo leen los generadores de piezas (naves/sistemas/generar_piezas.py):
// el cuadro saca de aqui un disyuntor por ramal, y la vista en la bodega
// tiende los cables por su recorrido de verdad.
const fs = require('fs');
const path = require('path');
const S = require('../server/sistemas_nave');
const salida = path.join(__dirname, '..', 'naves', 'sistemas', 'plano.json');
fs.writeFileSync(salida, JSON.stringify(S.planoParaCliente(), null, 1));
console.log('Escrito', salida);
