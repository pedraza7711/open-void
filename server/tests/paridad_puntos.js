// Genera client/tests/_paridad_puntos.json: 4.000 direcciones al azar (semilla
// fija) en diez semillas de planeta -dos de cada FORMA: continentes, cañon,
// hielo, archipielago y gas-, con el radio de superficie y la elevacion que da
// ESTE servidor. Lo lee client/tests/paridad_relieve.gd.
//
//     node server/tests/paridad_puntos.js
const T = require('../planet_terrain.js');
const fs = require('fs');
const path = require('path');
const out = [];
let s = 12345;
function rnd() { s = (s * 1103515245 + 12345) % 2147483648; return s / 2147483648; }
// Continentes: una de cada arquetipo del caracter (v4) mas los planetas a mano.
const SEMILLAS = [3.7, 11.9, 7.2, 19.4, 1.1, 1.0, 1.9, 1.4, 1.8, 0.1, 0.2, 1005.4, 1061.3, 2011.2, 2047.8, 3029.4, 3071.6, 4012.3, 4066.6];
const RADIOS = [7000, 21000, 200000];
for (let i = 0; i < 6000; i++) {
    const z = rnd() * 2 - 1, a = rnd() * 6.283185, r = Math.sqrt(1 - z * z);
    const n = [r * Math.cos(a), z, r * Math.sin(a)];
    const seed = SEMILLAS[i % SEMILLAS.length];
    // El ultimo campo, con la direccion redondeada a 32 bits: es la que ve
    // el cliente (un Vector3 de GDScript es de 32 bits). En las paredes de
    // una grieta de hielo -116 m de caida en 30- ese redondeo solo ya da
    // 5 mm; contra el radio exacto el banco no distinguiria eso de un fallo.
    const f = Math.fround;
    // Tres tamaños: 7 km, 21 km (el ultimo con el relieve de siempre) y 200 km
    // (relieve a escala, ver RELIEVE_RADIO). 17 semillas y 3 radios: se cruzan todos.
    const R = RADIOS[i % RADIOS.length];
    out.push([n[0], n[1], n[2], seed,
        T.planetSurfaceRadius(n[0], n[1], n[2], R, seed, 0.30),
        T.planetElevation(n[0], n[1], n[2], seed, R),
        T.planetSurfaceRadius(f(n[0]), f(n[1]), f(n[2]), R, seed, 0.30), R]);
}
const destino = path.join(__dirname, '..', '..', 'client', 'tests', '_paridad_puntos.json');
// El caracter de cada semilla, campo a campo, para compararlo tal cual.
const caracteres = SEMILLAS.filter(sd => T.forma(sd) === 'normal').map(sd => {
    const c = T.caracter(sd);
    return [sd, c.arquetipo, c.montes, c.pot, c.alto, c.filo, c.roquedo, c.roqPeldanos, c.terrazas, c.terrPeldanos, c.escala, c.warp, c.peine, c.micro, c.torsion, c.surcos, c.erosion];
});
fs.writeFileSync(destino, JSON.stringify({ puntos: out, caracteres }));
console.log('escrito ' + destino + ' (' + out.length + ' puntos, terreno v' + T.TERRAIN_VERSION + ')');
