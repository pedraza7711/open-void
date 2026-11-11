// LA EMPRESA DEL JUGADOR: fundar, contratar pilotos NPC con una ruta, sus
// viajes solos (cobran, pagan sueldo, reponen existencias, a veces los roban
// los piratas) y cobrar la caja.
//
//     node server/tests/empresas.js

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_empresas_'));
const Cities = require('../planet_cities');
const Puestos = require('../puestos');
const Contratos = require('../contratos');
const Empresas = require('../empresas');

let fallos = 0;
function comprueba(n, c, d = '') {
    if (!c) fallos++;
    console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`);
}

const planetas = [
    { id: 'planet_jita_1', radius: 7000, terrainSeed: 3.7, seaLevel: 0.30, systemId: 'Jita', seguridad: 1.0, x: 2500, y: -6800, z: 4000 },
    { id: 'planet_amamake_1', radius: 7000, terrainSeed: 7.2, seaLevel: 0.10, systemId: 'Amamake', seguridad: 0.4, x: 0, y: -6800, z: 4000 },
];
const mundo = { puestos: [], saltos: (a, b) => (a === b ? 0 : 1) };
for (const pl of planetas) {
    for (const p of Puestos.generaPuestos(pl, Cities.generateCities(pl), Cities.generateDeposits(pl), Cities.generatePOIs(pl))) {
        mundo.puestos.push({ puesto: p, planeta: pl });
    }
}
const busca = (pl, tipo) => mundo.puestos.find((x) => x.planeta.id === pl && x.puesto.tipo === tipo).puesto;
const puerto = busca('planet_jita_1', 'puerto_industrial');
const colonia = busca('planet_jita_1', 'colonia');
const coloniaA = busca('planet_amamake_1', 'colonia');

console.log('--- Fundar ---');
const novato = { token: 'n', name: 'Novato', credits: 50000, reputacion: { general: 10, empresas: {} } };
comprueba('hace falta reputacion', Empresas.funda(novato, 'Mi Empresa').motivo === 'reputacion');
const jefa = { token: 'j', name: 'Pedraza', credits: 22000, reputacion: { general: 40, empresas: {} } };
comprueba('nombre demasiado corto, no', Empresas.funda(jefa, 'P').motivo === 'nombre_corto');
let r = Empresas.funda(jefa, 'PEDRAZA LOGISTICS');
comprueba('se funda y cuesta 15 000', r.ok && jefa.credits === 7000, `${jefa.credits}`);
comprueba('una sola por piloto', Empresas.funda(jefa, 'Otra').motivo === 'ya_tienes_empresa');

console.log('--- Pilotos ---');
comprueba('una ruta tiene que tener sentido', Empresas.contrata(jefa, mundo, puerto.id, colonia.id, 'alimentos').motivo === 'ruta_invalida');
r = Empresas.contrata(jefa, mundo, puerto.id, colonia.id, 'herramientas');
comprueba('se contrata un piloto para puerto -> colonia (herramientas)', r.ok && jefa.credits === 7000 - Empresas.COSTE_PILOTO,
    r.ok ? `${r.piloto.nombre}, viaje de ${Math.round(r.piloto.duracionS / 60)} min, ${r.piloto.pagoViaje} cr` : r.motivo);
const p1 = r.piloto;
comprueba('sin dinero no se contrata otro', Empresas.contrata(jefa, mundo, puerto.id, colonia.id, 'herramientas').motivo === 'sin_creditos');

console.log('--- Viajes ---');
Contratos.consume(mundo, 10);
const stock0 = Contratos.existencias(colonia).herramientas;
Empresas.tick(mundo, p1.duracionS * 3 + 5, () => 0.99);
const emp = Empresas.de('j');
comprueba('tres viajes hechos solos', emp.pilotos[0].viajes === 3, `${emp.pilotos[0].viajes}`);
const sueldo = Empresas.SUELDO_H * (p1.duracionS * 3 + 5) / 3600;
comprueba('la caja = 3 viajes - sueldo', Math.abs(emp.caja - (3 * p1.pagoViaje - sueldo)) < 0.01, `${Math.round(emp.caja)}`);
comprueba('y la colonia recibe sus herramientas', Contratos.existencias(colonia).herramientas > stock0,
    `${stock0.toFixed(1)} -> ${Contratos.existencias(colonia).herramientas.toFixed(1)}`);

console.log('--- Baja seguridad: piratas ---');
jefa.credits += 20000;
const puertoA = busca('planet_amamake_1', 'puerto_industrial');
r = Empresas.contrata(jefa, mundo, puertoA.id, coloniaA.id, 'herramientas');
comprueba('en Amamake (0,4) la ruta tiene riesgo', r.ok && r.piloto.riesgo > 0.1, `${r.piloto && r.piloto.riesgo}`);
Empresas.tick(mundo, r.piloto.duracionS + 1, () => 0.0);
const pa = Empresas.de('j').pilotos[1];
comprueba('un viaje asaltado no cobra', pa.viajes === 1 && pa.perdidos === 1 && pa.ganado === 0);

console.log('--- Cobrar y persistencia ---');
const antes = jefa.credits;
const caja = Math.round(Empresas.de('j').caja);
r = Empresas.cobra(jefa);
comprueba('el dueño cobra la caja', r.ok && jefa.credits === antes + caja && Math.abs(Empresas.de('j').caja) < 1, `${caja}`);
Empresas._reinicia();
comprueba('la empresa sobrevive al reinicio', (() => { const e = JSON.parse(fs.readFileSync(path.join(process.env.NAVES_DATA, 'empresas.json'))); return e.empresas.j.pilotos.length === 2; })());

try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* */ }
console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : `${fallos} FALLOS`);
process.exit(fallos ? 1 : 0);
