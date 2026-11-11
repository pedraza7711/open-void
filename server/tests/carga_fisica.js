// La carga suelta se mueve; la amarrada no (hasta que revienta la correa).
//
//     node server/tests/carga_fisica.js
//
// Banco del modulo puro carga_fisica.js, en la bodega del scout. Muestras
// de 1/60 s como las del IFCS.
//
// Las paredes y los ejes salen de bodegas.json, no escritos a mano: el
// scout paso a ser la Freelancer MAX (25/9/2026), que se entra por la rampa
// de popa y lleva +x hacia el morro (`proa: '+x'`). Las cuentas de abajo
// valen para cualquier bodega, sea cual sea su orientacion.

const F = require('../carga_fisica');
const Bodegas = require('../bodegas');

let fallos = 0;
function comprueba(n, c, d = '') {
    if (!c) fallos++;
    console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`);
}
const carga = Bodegas.cargaDe({ shipModel: 'scout' });
const zonas = carga.zonas;
const proa = carga.proa || '';
const R = zonas[0].r;                         // [x0, x1, z0, z1]
const MEDIA = 0.5;                            // media caja M
const H = 1 / 60;

// Hacia atras y hacia la derecha de la nave, en ejes del interior.
const ATRAS = proa === '+x' ? { eje: 'x', signo: -1 } : { eje: 'z', signo: 1 };
const DERECHA = proa === '+x' ? { eje: 'z', signo: 1 } : { eje: 'x', signo: 1 };
const centro = { x: (R[0] + R[1]) / 2, z: (R[2] + R[3]) / 2 };
// Donde se para una caja empujada del todo en una direccion: contra la pared.
function pared(dir) {
    const [lo, hi] = dir.eje === 'x' ? [R[0], R[1]] : [R[2], R[3]];
    return dir.signo > 0 ? hi - MEDIA : lo + MEDIA;
}
// Un punto a `der` metros a la derecha y `atras` metros hacia atras del centro.
function en(der, atras = 0) {
    const p = { x: centro.x, z: centro.z };
    p[DERECHA.eje] += der * DERECHA.signo;
    p[ATRAS.eje] += atras * ATRAS.signo;
    return p;
}

function caja(id, p, extra = {}) {
    return Object.assign({ id, talla: 'M', kg: 100, categoria: 'normal', fragilidad: 0.15, estado: 100,
        ubicacion: { tipo: 'bodega', x: p.x, y: 0.08, z: p.z, giro: 0, zona: 'bodega', amarrada: false } }, extra);
}
function simula(cajas, muestra, segundos) {
    const est = {};
    let golpes = [];
    for (let k = 0; k < segundos * 10; k++) {
        const r = F.paso(cajas, zonas, est, Array(6).fill(muestra), H, proa);
        golpes = golpes.concat(r.golpes);
        for (const [id, c] of Object.entries(r.cambios)) {
            const cj = cajas.find((q) => q.id === id);
            Object.assign(cj.ubicacion, { x: c.x, y: c.y, z: c.z, amarrada: c.amarrada });
            cj.estado = c.estado;
        }
    }
    return golpes;
}
const cerca = (a, b) => Math.abs(a - b) < 1e-6;

console.log(`(bodega ${JSON.stringify(R)}, proa '${proa || '-z'}')`);
console.log('--- Posada o sobrevolando (el suelo aprieta 1 g) ---');
let c = [caja('a', en(0))];
const quieta = en(0);
simula(c, { ade: 0.3, lat: 0, ver: 1.0 }, 2);
comprueba('0,3 g hacia delante: no se mueve', cerca(c[0].ubicacion.x, quieta.x) && cerca(c[0].ubicacion.z, quieta.z),
    `x ${c[0].ubicacion.x} z ${c[0].ubicacion.z}`);
simula(c, { ade: 0.9, lat: 0, ver: 1.0 }, 2);
comprueba('0,9 g: resbala hacia atras hasta el mamparo', cerca(c[0].ubicacion[ATRAS.eje], pared(ATRAS)),
    `${ATRAS.eje} ${c[0].ubicacion[ATRAS.eje].toFixed(3)}, mamparo en ${pared(ATRAS)}`);

console.log('--- En el espacio (sin gravedad que compensar) ---');
c = [caja('a', en(0), { categoria: 'fragil', fragilidad: 0.8 })];
let g = simula(c, { ade: 2.0, lat: 0, ver: 0 }, 1);
comprueba('cualquier empuje la lanza contra el mamparo', cerca(c[0].ubicacion[ATRAS.eje], pared(ATRAS)));
comprueba('el golpe daña la fragil', c[0].estado < 60 && g.length > 0, `estado ${c[0].estado.toFixed(1)}, golpe a ${g[0] && g[0].v.toFixed(2)} m/s`);
c = [caja('a', en(0))];
simula(c, { ade: 0, lat: 1.0, ver: 0 }, 1);
const hacia_der = (c[0].ubicacion[DERECHA.eje] - en(0)[DERECHA.eje]) * DERECHA.signo;
comprueba('empuje a la derecha: se va a la izquierda', hacia_der < -0.5, `${hacia_der.toFixed(2)} m a la derecha`);

console.log('--- Amarrada ---');
c = [caja('a', en(0))];
c[0].ubicacion.amarrada = true;
simula(c, { ade: 6.0, lat: 0, ver: 0 }, 1);
comprueba('a 6 g no se mueve', cerca(c[0].ubicacion.x, quieta.x) && cerca(c[0].ubicacion.z, quieta.z)
    && c[0].ubicacion.amarrada && c[0].estado === 100);
const est = {};
const r = F.paso(c, zonas, est, [{ ade: 10.0, lat: 0, ver: 0 }], H, proa);
comprueba('a 10 g revienta la correa', r.cambios.a && r.cambios.a.rota && !r.cambios.a.amarrada);

console.log('--- Dos cajas: se paran la una contra la otra ---');
c = [caja('a', en(-0.8)), caja('b', en(1.0))];
simula(c, { ade: 0, lat: -1.5, ver: 0 }, 2);
const a = c[0].ubicacion[DERECHA.eje] * DERECHA.signo, b = c[1].ubicacion[DERECHA.eje] * DERECHA.signo;
comprueba('no se atraviesan', b - a >= 1.0 - 0.002, `a ${a.toFixed(2)} b ${b.toFixed(2)}`);
comprueba('la de fuera acaba contra la pared', cerca(c[1].ubicacion[DERECHA.eje], pared(DERECHA)),
    `${c[1].ubicacion[DERECHA.eje].toFixed(3)}, pared en ${pared(DERECHA)}`);

console.log('--- Apilada sin apoyo: se cae ---');
c = [caja('a', en(-0.8)), caja('b', en(-0.8))];
c[1].ubicacion.y = 0.88;
c[0].ubicacion.amarrada = true;
simula(c, { ade: 0, lat: -1.5, ver: 0 }, 2);
comprueba('la de arriba resbala, pierde el apoyo y cae al suelo', Math.abs(c[1].ubicacion.y - 0.08) < 1e-6 && c[1].estado < 100,
    `y ${c[1].ubicacion.y}, estado ${c[1].estado.toFixed(1)}`);

console.log('--- Aterrizaje duro ---');
c = [caja('a', en(0), { fragilidad: 0.8 }), caja('b', en(1.0), { fragilidad: 0.8 })];
c[0].ubicacion.amarrada = true;
const at = F.aterrizaje(c, 5.0);
comprueba('a 5 m/s: daña, y mas a la suelta', at.cambios.a.estado > at.cambios.b.estado && at.cambios.a.estado < 100,
    `amarrada ${at.cambios.a.estado.toFixed(1)}, suelta ${at.cambios.b.estado.toFixed(1)}`);
comprueba('a 2 m/s: nada', Object.keys(F.aterrizaje(c, 2.0).cambios).length === 0);

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : `${fallos} FALLOS`);
process.exit(fallos ? 1 : 0);
