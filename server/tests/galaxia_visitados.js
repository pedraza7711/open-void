// LOS SISTEMAS VISITADOS SE APUNTAN Y NO CAMBIAN (desde el wipe del 15/10/2026)
//
//     node server/tests/galaxia_visitados.js
//
// Antes este banco comprobaba que las generaciones 1-3 (gigantes de 60-200 km)
// no movieran nada de lo visitado; el wipe las borro a proposito (copia del
// banco viejo en _copias/wipe_2026-10-15/tests). Ahora, con datos temporales:
//   - un sistema que se visita queda apuntado con la generacion de ahora;
//   - releido el archivo, sigue visitado y con la misma generacion;
//   - su definicion (planeta, lunas, estacion, piratas...) sale identica antes
//     y despues de releer: lo que alguien dejo alli no se mueve de sitio;
//   - el sistema de inicio no hace falta apuntarlo (se carga siempre).

const fs = require('fs');
const os = require('os');
const path = require('path');

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'galaxia_vis_'));
process.env.NAVES_DATA = tmp;
const G = require('../galaxia');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}

const ini = G.estrellaDe(G.SISTEMA_INICIO);
const vecinos = G.estrellasCerca(ini.x, ini.y, 6).filter((e) => e.id !== G.SISTEMA_INICIO).slice(0, 5).map((e) => e.id);
const antes = Object.fromEntries(vecinos.map((id) => [id, JSON.stringify(G.definicion(id))]));

console.log('--- Apuntar visitados ---');
comprueba('al empezar no hay ninguno', G.visitados().length === 0, JSON.stringify(G.visitados()));
for (const id of vecinos) G.anotaVisitado(id);
comprueba('quedan apuntados', vecinos.every((id) => G.visitados().includes(id)), G.visitados().join(', '));
comprueba('con la generacion de ahora', vecinos.every((id) => G.generacionDe(id) === G.GENERACION), String(G.GENERACION));
const disco = JSON.parse(fs.readFileSync(path.join(tmp, 'galaxia.json'), 'utf8'));
comprueba('en el archivo, con su generacion', vecinos.every((id) => disco.visitados.includes(id) && disco.generacion[id] === G.GENERACION));

console.log('--- Releer ---');
G.releeVisitados();
comprueba('siguen visitados tras releer', vecinos.every((id) => G.visitados().includes(id)));
const cambian = vecinos.filter((id) => JSON.stringify(G.definicion(id)) !== antes[id]);
comprueba('cada visitado se regenera igual', cambian.length === 0, cambian.join(', '));
comprueba('el de inicio no hace falta apuntarlo', !G.visitados().includes(G.SISTEMA_INICIO) && !!G.definicion(G.SISTEMA_INICIO));

try { fs.rmSync(tmp, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
