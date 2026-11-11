// Las piezas pequenas del catalogo real, sobre muebles:  node server/tests/decoracion_pequenos.js
//
// Cada una de las 62 piezas pequenas (vajilla, escritorio, adornos, juegos, tecnologia
// de bolsillo, herramientas, plantas y luces) tiene que poder ponerse sobre una mesa, y
// las que sirven de soporte -una bandeja, un tablero, un libro- tienen que sostener
// otras.
const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_peq_'));
const Deco = require('../decoracion');

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const nueva = () => ({ id: 'c', ownerToken: 't', platformRadius: 26, objetos: [] });
const cat = Object.fromEntries(Deco.catalogoParaCliente().map((e) => [e.id, e]));
const CATS = ['vajilla', 'escritorio', 'adornos_pequenos', 'juegos_pequenos', 'tecnologia_pequena', 'herramientas_pequenas', 'plantas', 'iluminacion'];
const pequenas = Deco.catalogoParaCliente().slice(150).filter((e) => CATS.includes(e.categoria));

console.log('--- El catalogo trae las piezas nuevas ---');
comprueba('62 piezas pequenas', pequenas.length === 62, String(pequenas.length));
comprueba('todas de suelo, dentro o fuera, y se pueden apoyar', pequenas.every((e) => e.montaje === 'suelo' && e.ambito === 'ambos' && e.apoyable === true));
comprueba('ninguna mide mas de 45 cm de lado ni de alto', pequenas.every((e) => e.ancho <= 0.45 && e.fondo <= 0.45 && e.alto <= 0.45),
    pequenas.filter((e) => e.ancho > 0.45 || e.fondo > 0.45 || e.alto > 0.45).map((e) => e.id).join(','));
comprueba('cada una tiene modelo', pequenas.every((e) => e.modelo.startsWith('res://assets/decoracion/') && fs.existsSync(path.join(__dirname, '..', '..', 'client', 'assets', 'decoracion', e.id + '.glb'))));

console.log('--- Cada una sobre una mesa ---');
let malas = [];
for (const e of pequenas) {
    const c = nueva();
    const mesa = Deco.coloca(c, 'mesa', -2, -1, 0).obj;
    const r = Deco.coloca(c, e.id, -2, -1, 0);
    if (!(r.ok && r.obj.sobre === mesa.id && Math.abs(r.obj.y - 0.77) < 0.01)) malas.push(e.id + ':' + (r.ok ? 'sobre ' + r.obj.sobre : r.motivo));
}
comprueba('las 62 se apoyan en el centro de la mesa, a la altura de su tapa', malas.length === 0, malas.join(' '));

console.log('--- Y en el suelo, y fuera ---');
malas = [];
for (const e of pequenas) {
    const c = nueva();
    const dentro = Deco.coloca(c, e.id, -2, -1, 0);
    const fuera = Deco.coloca(nueva(), e.id, 0, 12, 0);
    if (!(dentro.ok && dentro.obj.y === 0 && fuera.ok)) malas.push(e.id);
}
comprueba('caben a ras de suelo dentro de la casa y en el jardin', malas.length === 0, malas.join(' '));

console.log('--- Las que sostienen a otras ---');
let c = nueva();
const mesa = Deco.coloca(c, 'mesa', -2, -1, 0).obj;
const bandeja = Deco.coloca(c, 'bandeja', -2, -1, 0).obj;
comprueba('una bandeja sobre la mesa', bandeja.sobre === mesa.id);
const vaso = Deco.coloca(c, 'vaso', -2.1, -1, 0);
const taza = Deco.coloca(c, 'taza', -1.9, -1, 0);
comprueba('un vaso y una taza sobre la bandeja, no sobre la mesa', vaso.ok && taza.ok && vaso.obj.sobre === bandeja.id && taza.obj.sobre === bandeja.id
    && Math.abs(vaso.obj.y - (0.77 + 0.03)) < 0.01, JSON.stringify(vaso.obj || vaso));
c = nueva();
const tablero = Deco.coloca(c, 'tablero_ajedrez', 0.5, 0.5, 0).obj;
const peones = Deco.coloca(c, 'peones_ajedrez', 0.5, 0.5, 0);
comprueba('las piezas de ajedrez sobre el tablero', peones.ok && peones.obj.sobre === tablero.id && Math.abs(peones.obj.y - 0.022) < 0.005, JSON.stringify(peones.obj || peones));
c = nueva();
const libro = Deco.coloca(c, 'libro', 1, -1, 0).obj;
const plato = Deco.coloca(c, 'plato', 1, -1, 0);
const manzana = Deco.coloca(c, 'manzana', 1, -1, 0);
comprueba('un plato sobre un libro, y una manzana sobre el plato', plato.ok && plato.obj.sobre === libro.id && manzana.ok && manzana.obj.sobre === plato.obj.id, JSON.stringify(manzana.obj || manzana));
c = nueva();
const escritorio = Deco.coloca(c, 'escritorio', -2.5, -2.0, 0).obj;
const pila = Deco.coloca(c, 'pila_libros', -2.9, -2.0, 0);
const lampara = Deco.coloca(c, 'lampara_mesa', -2.0, -2.0, 0);
const lapiz = Deco.coloca(c, 'lapiz', -2.4, -1.8, 0.3);
comprueba('un escritorio con pila de libros, lampara y lapiz encima', pila.ok && lampara.ok && lapiz.ok
    && [pila, lampara, lapiz].every((r) => r.obj.sobre === escritorio.id), [pila, lampara, lapiz].map((r) => r.ok ? r.obj.sobre : r.motivo).join(' '));
const mueve = Deco.mueve(c, escritorio.id, 2.0, 0.5, Math.PI / 2);
comprueba('mover el escritorio se lleva todo lo suyo', mueve.ok && mueve.hijos.length === 3, mueve.ok ? String(mueve.hijos.length) : mueve.motivo);

try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
