// Dos obras de ejemplo, levantadas con las reglas del servidor, para el banco
// de fotos del cliente (client/tests/obra_fotos.gd):
//
//     node server/tests/obra_ejemplo.js
//
//   obra    parcela vacia con una casa de dos pisos: planta de 3 x 3 celdas,
//           puerta y ventanas, escalera dentro, piso de arriba con terraza y
//           barandilla, tejado a dos aguas, y adornos sueltos fuera.
//   basica  la casa hecha de siempre con un porche de columnas al lado.
//
// Cada pieza pasa por Obra.coloca(): si una regla la rechaza, se dice y el
// banco falla. Escribe client/tests/obra_ejemplo.json.

const fs = require('fs');
const os = require('os');
const path = require('path');

process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_obra_ej_'));
const Obra = require('../vivienda_obra');
const Deco = require('../decoracion');

const dueno = { token: 't', name: 'Tu', cargoHold: {} };
let fallos = 0;

function casa(estilo) {
    return { id: 'casa_foto', ownerToken: 't', platformRadius: 20, estilo, objetos: [], piezas: [], llaves: [],
        almacen: { Feldespato: 1e6, Piroxeno: 1e6, 'Cristal Abisal': 1e6, 'Sardina Estelar': 1e6 } };
}
function pon(c, d) {
    const r = Obra.coloca(c, dueno, Object.assign({ acabado: 'piedra', p: 0, giro: 0 }, d));
    if (!r.ok) { fallos++; console.log('  MAL  ' + JSON.stringify(d) + ' -> ' + r.motivo + (r.con ? ' (' + r.con + ')' : '')); }
    return r;
}

// --- La casa de dos pisos ---
const A = casa('obra');
const ac = process.env.ACABADO || 'piedra';
const P = (d) => pon(A, Object.assign({ acabado: ac }, d));
const filas = [-1, 0, 1];
for (const i of filas) for (const j of filas) P({ tipo: 'suelo', i, j });
// Planta baja: delante puerta en medio y ventanas; detras y a los lados pared y ventana.
for (const i of filas) P({ tipo: i === 0 ? 'pared_puerta' : 'pared_ventana', i, j: 1, lado: 'z' });
for (const i of filas) P({ tipo: i === 0 ? 'pared_ventana' : 'pared', i, j: -2, lado: 'z' });
for (const j of filas) P({ tipo: j === 0 ? 'pared_ventana' : 'pared', i: 1, j, lado: 'x' });
for (const j of filas) P({ tipo: j === 0 ? 'pared_ventana' : 'pared', i: -2, j, lado: 'x' });
// Escalera: sube hacia -x desde (1, 0) y llega arriba en el borde de (-1, 0).
P({ tipo: 'escalera', i: 1, j: 0, giro: Math.PI / 2 });
// Piso de arriba: todo menos el hueco de la escalera.
for (const i of filas) for (const j of filas) {
    if (j === 0 && (i === 0 || i === 1)) continue;
    P({ tipo: 'suelo', i, j, p: 1 });
}
// Habitacion de arriba (filas -1 y 0) y terraza delante (fila 1).
for (const i of filas) P({ tipo: 'pared_ventana', i, j: -2, lado: 'z', p: 1 });
for (const i of filas) P({ tipo: i === -1 ? 'pared_puerta' : 'pared', i, j: 0, lado: 'z', p: 1, giro: Math.PI });
for (const j of [-1, 0]) P({ tipo: j === 0 ? 'pared' : 'pared_ventana', i: 1, j, lado: 'x', p: 1 });
for (const j of [-1, 0]) P({ tipo: 'pared', i: -2, j, lado: 'x', p: 1 });
for (const i of filas) P({ tipo: 'barandilla', i, j: 1, lado: 'z', p: 1 });
P({ tipo: 'barandilla', i: 1, j: 1, lado: 'x', p: 1 });
P({ tipo: 'barandilla', i: -2, j: 1, lado: 'x', p: 1 });
// Tejado a dos aguas sobre la habitacion: la fila 0 sube hacia el fondo y la -1 hacia delante.
for (const i of filas) P({ tipo: 'techo_inclinado', i, j: 0, p: 2, giro: 0 });
for (const i of filas) P({ tipo: 'techo_inclinado', i, j: -1, p: 2, giro: Math.PI });
// Fuera: toldo sobre la puerta, faroles, valla y jardineras.
P({ tipo: 'toldo', x: 0, z: 5.36, giro: Math.PI });
P({ tipo: 'farol', x: 2.6, z: 6.5 });
P({ tipo: 'farol', x: -2.6, z: 6.5 });
P({ tipo: 'jardinera', x: 3.2, z: 5.2 });
P({ tipo: 'jardinera', x: -3.2, z: 5.2 });
for (const x of [-9, -7, 7, 9]) P({ tipo: 'valla', x, z: 8.5 });
P({ tipo: 'farol', x: 2.0, z: 3.0, p: 1 });

// Muebles: la habitacion de arriba (dormitorio y una mesa junto a la escalera) y algo abajo.
const M = (tipo, x, z, giro, p) => {
    const r = Deco.coloca(A, tipo, x, z, giro, 0, p);
    if (!r.ok) { fallos++; console.log('  MAL  mueble ' + tipo + ' (' + x + ', ' + z + ', piso ' + p + ') -> ' + r.motivo + (r.con ? ' (' + r.con + ')' : '')); }
    return r;
};
M('alfombra', 0.3, -3.0, 0, 1);
M('cama', 2.8, -3.15, 0, 1);
M('lampara', 4.0, -1.9, 0, 1);
M('estanteria', -1.3, -4.1, Math.PI, 1);
M('planta', 0.9, -3.8, 0, 1);
M('mesa', -3.0, 0.0, Math.PI / 2, 1);
M('silla', -3.7, 0.0, Math.PI / 2, 1);
M('silla', -2.3, 0.0, -Math.PI / 2, 1);
M('lampara_mesa', -3.0, 0.3, 0, 1);
M('sillon', -3.0, 2.6, Math.PI, 0);
M('mesa_centro', -1.4, 2.6, 0, 0);
M('planta', 3.7, 3.7, 0, 0);

// --- El porche junto a la casa hecha ---
const B = casa('basica');
const Q = (d) => pon(B, Object.assign({ acabado: 'madera' }, d));
for (const i of [3, 4]) for (const j of [0, 1]) Q({ tipo: 'suelo', i, j });
for (const i of [3, 4]) for (const j of [0, 1]) Q({ tipo: 'columna', i, j });
for (const i of [3, 4]) for (const j of [0, 1]) Q({ tipo: 'suelo', i, j, p: 1 });
for (const j of [0, 1]) Q({ tipo: 'media_pared', i: 4, j, lado: 'x' });
Q({ tipo: 'jardinera', x: 10.5, z: -1.6, giro: Math.PI / 2 });
Q({ tipo: 'farol', x: 7.0, z: 5.3 });

// --- kits: piezas de los kits de los pueblos (obra_kits.js) en una parcela vacia ---
// Cada una se prueba en una espiral de sitios hasta que el servidor la acepta: lo que
// se comprueba es que entran por las reglas de siempre, no un sitio a mano.
const K = casa('obra');
const DE_KITS = ['pb_casa_a_b', 'pb_torre_t', 'pt_cabana_a', 'pn_modulo_a', 'pe_modulo_a', 'pm_casa_a',
    'pb_palmera_a', 'pb_puesto_a_roja', 'pb_cajas_a', 'pb_barriles_a', 'pn_pino_a', 'pn_farola',
    'pt_abedul_a', 'pt_carro_cajas', 'pe_planta_roja', 'pe_setas_a', 'pe_cristal_cian', 'pm_carpa_roja',
    'pm_puesto_fruta_r', 'pm_barca_a', 'pbi_barra', 'pbi_mesa', 'pti_sofa', 'pti_estufa', 'pei_terrario'];
const sitios = [];
for (let r = 0; r <= 18; r += 1.5) {
    const n = Math.max(1, Math.round(2 * Math.PI * r / 1.5));
    for (let k = 0; k < n; k++) sitios.push([r * Math.cos(2 * Math.PI * k / n), r * Math.sin(2 * Math.PI * k / n)]);
}
for (const tipo of DE_KITS) {
    if (!Obra.deCatalogo(tipo)) { fallos++; console.log('  MAL  ' + tipo + ' no esta en el catalogo'); continue; }
    let puesta = false;
    for (const [x, z] of sitios) {
        const r = Obra.coloca(K, dueno, { tipo, acabado: 'piedra', p: 0, x, z, giro: Math.atan2(x, z) });
        if (r.ok) { puesta = true; break; }
    }
    if (!puesta) { fallos++; console.log('  MAL  ' + tipo + ' no cabe en ningun sitio'); }
}

// --- girada: la misma casa de dos pisos con la rejilla girada 30 grados, y un camino
// de losas sueltas (libres, con su propio giro) desde la puerta hasta el borde ---
const GZ = casa('obra');
GZ.rejilla = -Math.PI / 6 + 2 * Math.PI;
for (const p of A.piezas) {
    const d = { tipo: p.tipo, acabado: p.acabado, p: p.p };
    // Una celda mas adelante: girada en su sitio, la esquina de atras caeria en el almacen.
    if (p.r === 'l') Object.assign(d, { x: p.x, z: p.z + 3, giro: p.giro });
    else Object.assign(d, { i: p.i, j: p.j + 1, giro: p.giro * Math.PI / 2, lado: p.r === 'bx' ? 'x' : (p.r === 'bz' ? 'z' : undefined) });
    pon(GZ, d);
}
// El camino va en coordenadas de la rejilla: sale de la puerta (+z) y se tuerce.
const camino = [[0, 12.9, 0], [0.5, 14.9, 0.25], [1.6, 16.5, 0.5], [3.2, 17.4, 0.75]];
for (const [x, z, g] of camino) pon(GZ, { tipo: 'losa_media', x, z, giro: g });
pon(GZ, { tipo: 'losa', x: -6.5, z: 11.0, giro: 0.4 });
pon(GZ, { tipo: 'losa', x: -5.6, z: 15.0, giro: 0.15 });

const salida = path.join(__dirname, '..', '..', 'client', 'tests', 'obra_ejemplo.json');
const pub = (c) => c.piezas.map(Obra.publica);
fs.writeFileSync(salida, JSON.stringify({ catalogo: Obra.catalogoParaCliente(), obra: pub(A), basica: pub(B), kits: pub(K), girada: pub(GZ), girada_rejilla: GZ.rejilla,
    obra_objetos: A.objetos, basica_objetos: B.objetos }));
console.log(`obra: ${A.piezas.length} piezas, basica: ${B.piezas.length} piezas, kits: ${K.piezas.length} piezas, girada: ${GZ.piezas.length} piezas`);
console.log(fallos ? fallos + ' RECHAZADAS' : 'TODAS ACEPTADAS');
console.log('-> ' + salida);
process.exit(fallos ? 1 : 0);
