// Vuelca una cueva del planeta del inicio (con lo que el servidor sabe de ella) para los bancos del
// cliente: client/tests/_cueva_muestra.json. Lo usan cueva_logica.gd y cueva_real.gd.
const fs = require('fs');
const path = require('path');
const M = require('./_mundo');
const Cuevas = require('../cuevas');
const pl = Object.assign(M.PRINCIPAL, { cities: M.ciudades(M.PRINCIPAL) });
const cs = Cuevas.genera(pl);
const c = cs[0];
const w = (l, interior = true) => { const q = Cuevas.aPlaneta(c, l.x, l.y, l.z, interior); return [q.x, q.y, q.z]; };
const out = { planeta: { id: pl.id, radius: pl.radius, terrainSeed: pl.terrainSeed, seaLevel: pl.seaLevel || 0 },
    cueva: c, todas: cs,
    // puntos de control en coordenadas del planeta (centro en el origen)
    entrada: w(Cuevas.entrada(c)), fuera: w(Cuevas.fueraDeBoca(c), false), umbral: w(Cuevas.umbral(c), false),
    tolmo: w(c.guarida.tolmo), cofre: w(c.guarida.cofre), centro: w(c.guarida.centro) };
fs.writeFileSync(path.join(__dirname, '..', '..', 'client', 'tests', '_cueva_muestra.json'), JSON.stringify(out, null, 1));
console.log('cueva', c.id, c.nombre, 'prof', c.prof, 'piezas', c.plano.piezas.length);
