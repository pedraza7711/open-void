// Estiba automatica (Bodegas.buscaHueco) y el peso de la bodega de la
// Freelancer segun sus mejoras (Bodegas.pesoMax).
//
//     node server/tests/estiba.js

const B = require('../bodegas');

let fallos = 0;
function comprueba(n, c, d = '') {
    if (!c) fallos++;
    console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`);
}

console.log('--- Peso con "Bodega ampliada" ---');
const pesos = [0, 1, 2, 3].map((n) => B.capacidad({ shipModel: 'scout', modulos: { bodega: n } }).pesoMax);
comprueba('1500 de base y +500 por nivel', pesos.join(',') === '1500,2000,2500,3000', pesos.join(','));
comprueba('una clase sin ese dato no cambia', B.capacidad({ shipModel: 'crucero', modulos: { bodega: 3 } }).pesoMax === 5000);

console.log('--- Llenar la bodega de medianas ---');
const ship = { shipModel: 'scout', modulos: { bodega: 3 } };
const cajas = [];
let peorMs = 0;
for (let i = 0; i < 400; i++) {
    const c = { id: 'c' + i, talla: 'M', kg: 10, categoria: 'normal', ubicacion: {} };
    const t0 = Date.now();
    const h = B.buscaHueco(ship, cajas, c);
    peorMs = Math.max(peorMs, Date.now() - t0);
    if (!h) break;
    c.ubicacion = { tipo: 'bodega', x: h.x, y: h.y, z: h.z, giro: h.giro };
    cajas.push(c);
}
const pisos = {};
for (const c of cajas) pisos[c.ubicacion.y] = (pisos[c.ubicacion.y] || 0) + 1;
// 42 y no 48: la refineria de a bordo y su bandeja ocupan el arranque de
// la banda de estribor, junto a la rampa (bodegas.json, carga.refineria).
comprueba('caben 42 por piso y cuatro pisos (3,3 de alto)', cajas.length === 168
    && Object.values(pisos).every((n) => n === 42), JSON.stringify(pisos));
comprueba('primero todo el suelo', cajas.slice(0, 42).every((c) => c.ubicacion.y === 0.08));
comprueba('la primera, al fondo (junto al mamparo) y contra la pared', cajas[0].ubicacion.x > 12.5
    && Math.abs(cajas[0].ubicacion.z) > 2.9, JSON.stringify(cajas[0].ubicacion));
comprueba('ninguna en el pasillo', cajas.every((c) => Math.abs(c.ubicacion.z) >= 0.8 + 0.5 - 1e-6));
let valida = true;
for (let i = 0; i < cajas.length; i++) {
    // Contra las que ya estaban cuando se puso.
    const c = cajas[i];
    const v = B.validaCaja(ship, cajas.slice(0, i), c, c.ubicacion.x, c.ubicacion.z, c.ubicacion.giro);
    if (!v.ok || Math.abs(v.y - c.ubicacion.y) > 1e-6) { valida = false; break; }
}
comprueba('todas donde las reglas las dejan', valida);
comprueba('rapido (peor caso)', peorMs < 50, `${peorMs} ms`);

console.log('--- Con prisa por el peso ---');
const pesadas = [];
let n = 0;
for (; n < 40; n++) {
    const c = { id: 'p' + n, talla: 'M', kg: 130, categoria: 'normal', ubicacion: {} };
    const h = B.buscaHueco({ shipModel: 'scout' }, pesadas, c);
    if (!h) break;
    c.ubicacion = { tipo: 'bodega', x: h.x, y: h.y, z: h.z, giro: h.giro };
    pesadas.push(c);
}
comprueba('sin mejorar, 11 de 130 kg (1430 de 1500)', n === 11, `${n}`);

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : `${fallos} FALLOS`);
process.exit(fallos ? 1 : 0);
