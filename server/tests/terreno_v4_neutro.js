// La v4 con el caracter NEUTRO tiene que dar exactamente la v3 (guardada en
// _copias/terreno_v3_2026-10-08). Si no, el caracter ha cambiado algo mas que
// lo que dicen sus parametros. Y el caracter de cada semilla, para mirarlo.
//
//     node server/tests/terreno_v4_neutro.js
const path = require('path');
const T = require('../planet_terrain.js');
const V = require(path.join(__dirname, '..', '..', '_copias', 'terreno_v3_2026-10-08', 'planet_terrain.js'));
let s = 1;
const r = () => { s = (s * 48271) % 2147483647; return s / 2147483647; };
let mx = 0;
for (let i = 0; i < 20000; i++) {
    const z = r() * 2 - 1, a = r() * 6.283185, q = Math.sqrt(1 - z * z);
    const n = [q * Math.cos(a), z, q * Math.sin(a)];
    const sd = [3.7, 11.9, 42.5, 3071.6, 1005.4, 2011.2][i % 6];
    const nuevo = T.forma(sd) === 'normal' ? T._elevacionContinentes(n[0], n[1], n[2], sd, 0, T.CARACTER_NEUTRO)
        : T.planetElevation(n[0], n[1], n[2], sd);
    // La v3 recortaba en 1; la v4 deja subir hasta H_MAX.
    mx = Math.max(mx, Math.abs(Math.min(nuevo, 1.0) - V.planetElevation(n[0], n[1], n[2], sd)));
}
console.log('diferencia maxima neutro / v3:', mx);
const cuenta = new Array(T.NOMBRES_ARQUETIPO.length).fill(0);
for (let b = 10; b <= 900; b++) cuenta[T.caracter(b / 10).arquetipo]++;
console.log('reparto de arquetipos en semillas 1.0-90.0:', T.NOMBRES_ARQUETIPO.map((nm, i) => nm + ' ' + cuenta[i]).join(', '));
for (const sd of (process.env.SEMILLAS || '3.7,11.9').split(',').map(Number)) {
    const c = T.caracter(sd);
    console.log(sd, T.NOMBRES_ARQUETIPO[c.arquetipo], JSON.stringify(c));
}
process.exit(mx < 1e-12 ? 0 : 1);
