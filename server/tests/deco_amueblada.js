// Amuebla una casa de ejemplo con las reglas REALES del servidor y guarda el
// resultado para que el banco de fotos del cliente la dibuje:
//
//     node server/tests/deco_amueblada.js
//
// Cada pieza pasa por Decoracion.coloca, asi que si alguna no cabe -o
// alguien cambia una regla y deja de caber- se avisa aqui en vez de
// dibujarse en un sitio que el juego no permitiria.

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_amueblada_'));
const Deco = require('../decoracion');

const casa = { id: 'casa_foto', ownerToken: 't', objetos: [], platformRadius: 26 };
const PI = Math.PI;
let fallos = 0;

function pon(tipo, x, z, giro = 0) {
    const r = Deco.coloca(casa, tipo, x, z, giro);
    if (!r.ok) { fallos++; console.log('  NO CABE  ' + tipo + ' en (' + x + ', ' + z + ')  ' + r.motivo + (r.con ? ' con ' + r.con : '')); }
    return r;
}

// --- Fondo: dormitorio y pared de tapices ---
pon('tapiz_desierto', -2.6, -3.3);
pon('espejo_dorado', 0.2, -3.3);
pon('tapiz_estelar', 2.4, -3.3);
pon('cama', 3.3, -1.9, PI);
pon('mesita', 2.0, -2.95, PI);
pon('armario', -3.95, -1.5, -PI / 2);
pon('estantes_flotantes', -4.3, 1.6);            // pared izquierda

// --- Salon ---
pon('alfombra', -1.4, -0.4);
pon('sofa', -1.4, 0.35);
pon('mesa_centro', -1.4, -0.9);
pon('pantalla', -1.4, -2.9, PI);
pon('lampara', -3.9, 2.0);
pon('sillon', -3.2, 0.5, -PI / 2 + 0.3);
pon('planta', -3.0, 2.6);
pon('planta', 3.55, 0.6);
pon('cuadro_paisaje', 4.3, 1.4);                 // pared derecha
pon('arana', -1.4, -0.4);

// --- Cocina, contra la pared de la puerta ---
pon('encimera', 3.35, 2.9);
pon('nevera', 1.95, 2.85);

// --- Apilado: cosas sobre muebles, y cofres sobre cofres ---
pon('mesa_rustica', 1.5, 0.6, 0);
pon('frutero', 1.5, 0.55, 0);
pon('plato', 1.05, 0.55, 0);
pon('plato', 1.95, 0.55, 0);
pon('copa', 1.05, 0.8, 0);
pon('taza', 1.95, 0.8, 0.6);
pon('botella', 1.5, 0.85, 0);
pon('vela', 1.28, 0.30, 0);
pon('libro', 1.75, 0.30, 0.2);
pon('baul', 0.7, -2.7, 0);
pon('baul', 0.7, -2.7, 0);
pon('arcon', -0.3, 1.7, 0);
pon('baul', -0.3, 1.7, 0);

// --- Jardin ---
pon('fuente', 0, 13);
pon('antorcha', -2.2, 6);
pon('antorcha', 2.2, 6);
pon('antorcha', -2.2, 9.5);
pon('antorcha', 2.2, 9.5);
pon('arbol_grande', -12, 5);
pon('palmera', 10, 13);
pon('jardin_desierto', -11, 14);
pon('hoguera', 12, -7);
pon('hamaca', -12, -9);
pon('moto_flotante', 9, 6);
pon('estatua_heroe', -8, -13);
pon('farola', 6, 8);
pon('colector_humedad', 14, 3);
pon('estanque', 0, -14);

console.log('colocadas ' + casa.objetos.length + ' piezas, ' + fallos + ' no caben');
const salida = path.join(__dirname, '..', '..', 'client', 'tests', 'deco_amueblada.json');
fs.writeFileSync(salida, JSON.stringify(casa.objetos));
console.log('-> ' + salida);
try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
process.exit(fallos === 0 ? 0 : 1);
