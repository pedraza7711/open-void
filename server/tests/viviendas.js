// Las reglas de una parcela de vivienda:
//
//     node server/tests/viviendas.js
//
// Lo que se comprueba aqui es que NO SE PUEDA construir donde no se
// debe -agua, ladera, dentro de una ciudad, sobre un yacimiento, encima
// del vecino- y que, donde si se puede, la cubierta quede por encima de
// todo el terreno de la parcela.
//
// Desde el asiento 2 la casa NO va sobre una losa: el terreno se allana a
// la cota MEDIA de la zona plana (lo que se rebaja compensa lo que se
// rellena). Lo que se comprueba es que esa cota cae dentro del relieve que
// habia y que es su media de verdad, medida con una rejilla propia.

process.env.NAVES_DATA = require('path').join(__dirname, '_tmp_viviendas');

const fs = require('fs');
const path = require('path');
const Viviendas = require('../viviendas');
const Ciudades = require('../planet_cities');
const Terreno = require('../planet_terrain');

const DIR = process.env.NAVES_DATA;

function limpia() {
    try {
        if (fs.existsSync(DIR)) fs.rmSync(DIR, { recursive: true, force: true });
    } catch (e) { /* da igual */ }
}

limpia();
Viviendas._reinicia();

let fallos = 0;

function comprueba(nombre, condicion, detalle) {
    if (condicion) {
        console.log(`  OK   ${nombre}${detalle ? ': ' + detalle : ''}`);
    } else {
        console.log(`  MAL  ${nombre}${detalle ? ': ' + detalle : ''}`);
        fallos++;
    }
}

// --- Planeta de pruebas, el mismo Jita Prime I del juego ---
const planeta = {
    id: 'planet_jita_1',
    radius: 7000,
    terrainSeed: 3.7,
    seaLevel: 0.30,
};
planeta.cities = Ciudades.generateCities(planeta);
planeta.deposits = Ciudades.generateDeposits(planeta);

console.log('=== Sitios que NO valen ===');

// Dentro de una ciudad.
const c0 = planeta.cities[0];
let v = Viviendas.validaParcela(planeta, c0.nx, c0.ny, c0.nz, []);
comprueba('el centro de una ciudad se rechaza', !v.ok && v.motivo === 'en_ciudad', v.motivo);

// Sobre un yacimiento.
if (planeta.deposits && planeta.deposits.length > 0) {
    const d0 = planeta.deposits[0];
    v = Viviendas.validaParcela(planeta, d0.nx, d0.ny, d0.nz, []);
    comprueba('un yacimiento se rechaza', !v.ok && v.motivo === 'sobre_yacimiento', v.motivo);
}

// Agua. Se busca un punto de oceano de verdad en vez de suponerlo.
let dirAgua = null;
for (let i = 0; i < 4000 && !dirAgua; i++) {
    const y = 1.0 - (2.0 * i + 1.0) / 4000;
    const r = Math.sqrt(Math.max(0, 1 - y * y));
    const th = 2.399963 * i;
    const d = [Math.cos(th) * r, y, Math.sin(th) * r];
    if (Terreno.planetElevation(d[0], d[1], d[2], planeta.terrainSeed) <= planeta.seaLevel - 0.02) {
        dirAgua = d;
    }
}
if (dirAgua) {
    v = Viviendas.validaParcela(planeta, dirAgua[0], dirAgua[1], dirAgua[2], []);
    comprueba('el oceano se rechaza', !v.ok && v.motivo === 'agua', v.motivo);
} else {
    console.log('  --   sin oceano en este mundo, no se puede probar el agua');
}

console.log('');
console.log('=== Un sitio que SI vale ===');

// Se barre la esfera hasta encontrar una parcela valida.
let buena = null;
for (let i = 0; i < 6000 && !buena; i++) {
    const y = 1.0 - (2.0 * i + 1.0) / 6000;
    const r = Math.sqrt(Math.max(0, 1 - y * y));
    const th = 2.399963 * i + 0.7;
    const d = [Math.cos(th) * r, y, Math.sin(th) * r];
    const res = Viviendas.validaParcela(planeta, d[0], d[1], d[2], []);
    if (res.ok) buena = { dir: d, res };
}

comprueba('se encuentra alguna parcela valida en el planeta', buena !== null);

if (buena) {
    const { dir, res } = buena;
    console.log(`       parcela en (${dir[0].toFixed(3)}, ${dir[1].toFixed(3)}, ${dir[2].toFixed(3)}), relieve ${res.relieve}`);

    // LA COMPROBACION IMPORTANTE. Rejilla propia, mucho mas fina y
    // girada respecto a la del generador: la media tiene que ser la del
    // relieve de verdad, no la de los puntos que eligio el generador.
    const N = 121;
    const half = Viviendas.PLATFORM_RADIUS / planeta.radius;
    const a = Math.abs(dir[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    let t = [
        dir[1] * a[2] - dir[2] * a[1],
        dir[2] * a[0] - dir[0] * a[2],
        dir[0] * a[1] - dir[1] * a[0],
    ];
    const tl = Math.hypot(t[0], t[1], t[2]);
    t = [t[0] / tl, t[1] / tl, t[2] / tl];
    const b = [
        dir[1] * t[2] - dir[2] * t[1],
        dir[2] * t[0] - dir[0] * t[2],
        dir[0] * t[1] - dir[1] * t[0],
    ];

    let rBajo = Infinity, rAlto = -Infinity, suma = 0, cuenta = 0;
    for (let j = 0; j < N; j++) {
        for (let i = 0; i < N; i++) {
            const u = -half + (2 * half * i) / (N - 1);
            const w = -half + (2 * half * j) / (N - 1);
            if (u * u + w * w > half * half) continue;
            let p = [
                dir[0] + t[0] * u + b[0] * w,
                dir[1] + t[1] * u + b[1] * w,
                dir[2] + t[2] * u + b[2] * w,
            ];
            const pl = Math.hypot(p[0], p[1], p[2]);
            p = [p[0] / pl, p[1] / pl, p[2] / pl];
            const suelo = Terreno.planetSurfaceRadius(p[0], p[1], p[2],
                planeta.radius, planeta.terrainSeed, planeta.seaLevel);
            rBajo = Math.min(rBajo, suelo);
            rAlto = Math.max(rAlto, suelo);
            suma += suelo;
            cuenta++;
        }
    }
    const media = suma / cuenta;
    comprueba('la cota allanada cae dentro del relieve que habia',
        res.deckRadius >= rBajo && res.deckRadius <= rAlto,
        `${rBajo.toFixed(2)} <= ${res.deckRadius} <= ${rAlto.toFixed(2)}`);
    comprueba('y es la media del relieve (rebaja = relleno)', Math.abs(res.deckRadius - media) < 0.25,
        `cota ${res.deckRadius}, media fina ${media.toFixed(3)}`);
    comprueba('lleva talud y la zona plana es la nueva', res.talud === Viviendas.TALUD
        && res.platformRadius === Viviendas.PLATFORM_RADIUS, `${res.platformRadius} + ${res.talud}`);

    // El cimiento baja por debajo de la cota, enterrado.
    comprueba('el cimiento queda por debajo de la cota',
        res.baseRadius < res.deckRadius,
        `base ${res.baseRadius}, cota ${res.deckRadius}`);

    // --- Vecindad ---
    const casaFicticia = {
        nx: dir[0], ny: dir[1], nz: dir[2],
        platformRadius: Viviendas.PLATFORM_RADIUS,
    };
    v = Viviendas.validaParcela(planeta, dir[0], dir[1], dir[2], [casaFicticia]);
    comprueba('no se puede construir encima de otra casa',
        !v.ok && v.motivo === 'vecino_cerca', v.motivo);

    // --- Compra, cobro y persistencia ---
    const nave = {
        id: 'conexion_efimera_1',
        token: 'token-estable-abc',
        name: 'Piloto',
        credits: 5000,
        footX: dir[0], footY: dir[1], footZ: dir[2],
    };
    const compra = Viviendas.aplicaCompra(nave, planeta, [], 'Jita');
    comprueba('la compra sale bien', compra.ok, compra.motivo);
    comprueba('cobra el precio', nave.credits === 5000 - Viviendas.PRECIO,
        `quedan ${nave.credits}`);
    comprueba('la ficha apunta a la casa', nave.homeId === (compra.casa && compra.casa.id));

    // Segunda casa: no.
    const nave2 = Object.assign({}, nave, { credits: 5000 });
    const otra = Viviendas.aplicaCompra(nave2, planeta, [compra.casa], 'Jita');
    comprueba('un jugador no puede tener dos casas',
        !otra.ok && otra.motivo === 'ya_tienes_casa', otra.motivo);

    // Planeta FUERA DEL ORIGEN, como en el juego: los pies van en coordenadas
    // del sistema y la compra tiene que medir desde el centro del planeta.
    // Antes medía desde el origen y daba 'agua' donde la previa daba verde.
    const R0 = planeta.radius || 7000;
    const planetaLejos = Object.assign({}, planeta, { x: 81234, y: -4567, z: 39012 });
    const nave3 = {
        id: 'c3', token: 'token-desplazado', name: 'Lejos', credits: 5000,
        footX: planetaLejos.x + dir[0] * R0, footY: planetaLejos.y + dir[1] * R0, footZ: planetaLejos.z + dir[2] * R0,
    };
    const desplazada = Viviendas.aplicaCompra(nave3, planetaLejos, [], 'Jita');
    comprueba('con el planeta lejos del origen la compra mide bajo los pies',
        desplazada.ok, desplazada.motivo);
    if (desplazada.ok) Viviendas.elimina(nave3, 0);

    // Sitio elegido en la vista cenital, con giro: se guarda tal cual (el giro
    // reducido a [0, 2pi)) y viaja al cliente.
    const nave4 = { id: 'c4', token: 'token-cenital', name: 'Cenital', credits: 5000, footX: 0, footY: 0, footZ: 0 };
    const elegida = Viviendas.aplicaCompra(nave4, planeta, [], 'Jita', undefined,
        { nx: dir[0], ny: dir[1], nz: dir[2], giro: -Math.PI / 2 });
    comprueba('el sitio elegido se compra aunque los pies esten en otra parte', elegida.ok, elegida.motivo);
    if (elegida.ok) {
        comprueba('con su giro', Math.abs(elegida.casa.giro - 1.5 * Math.PI) < 0.001, elegida.casa.giro);
        const pub = Viviendas.paraCliente(elegida.casa, 'otro');
        comprueba('el giro y el talud viajan al cliente', pub.giro === elegida.casa.giro && pub.talud === Viviendas.TALUD);
        Viviendas.elimina(nave4, 0);
    }

    // Sin creditos.
    const pobre = {
        id: 'c2', token: 'token-pobre', name: 'Pelado', credits: 10,
        footX: dir[0], footY: dir[1], footZ: dir[2],
    };
    const sinPlata = Viviendas.aplicaCompra(pobre, planeta, [], 'Jita');
    comprueba('sin creditos no se compra',
        !sinPlata.ok && sinPlata.motivo === 'sin_creditos', sinPlata.motivo);

    // --- EL TOKEN NO SALE POR LA RED ---
    const publico = Viviendas.paraCliente(compra.casa, 'token-de-otro');
    comprueba('lo que viaja al cliente no lleva el token del dueño',
        JSON.stringify(publico).indexOf('token-estable-abc') === -1);
    comprueba('un extraño no ve la casa como suya', publico.mio === false);
    const propio = Viviendas.paraCliente(compra.casa, 'token-estable-abc');
    comprueba('el dueño si la ve como suya', propio.mio === true);

    // --- Ida y vuelta a disco ---
    comprueba('el archivo existe', fs.existsSync(path.join(DIR, 'viviendas.json')));
    Viviendas._reinicia();
    Viviendas.carga();
    const tras = Viviendas.deLJugador('token-estable-abc');
    comprueba('la casa sobrevive a un reinicio', tras !== null && tras.id === compra.casa.id);
    const delPlaneta = Viviendas.deLPlaneta('planet_jita_1');
    comprueba('la casa aparece en su planeta', delPlaneta.length === 1);

    // --- El suelo que veria el servidor ---
    const bajo = Viviendas.casaEnDireccion(delPlaneta, dir[0], dir[1], dir[2], planeta.radius);
    comprueba('el centro de la parcela devuelve la casa', bajo !== null);

    // Y un punto claramente fuera, no.
    const lejos = [
        dir[0] + t[0] * (400 / planeta.radius),
        dir[1] + t[1] * (400 / planeta.radius),
        dir[2] + t[2] * (400 / planeta.radius),
    ];
    const ll = Math.hypot(lejos[0], lejos[1], lejos[2]);
    const fuera = Viviendas.casaEnDireccion(delPlaneta,
        lejos[0] / ll, lejos[1] / ll, lejos[2] / ll, planeta.radius);
    comprueba('400 unidades mas alla ya no es la casa', fuera === null);

    // --- Mudanza: la MISMA casa (mismo id, muebles y almacen) en otra parcela ---
    const casaM = Viviendas.deLJugador('token-estable-abc');
    casaM.objetos = [{ id: 'd1', tipo: 'sofa', x: 0, z: 0, giro: 0 }];
    casaM.almacen = { hierro: 3 };
    let destino = null;
    for (const metros of [200, 300, 450, 600, 800, 1000]) {
        for (const signo of [1, -1]) {
            const p = [dir[0] + signo * t[0] * (metros / planeta.radius), dir[1] + signo * t[1] * (metros / planeta.radius),
                dir[2] + signo * t[2] * (metros / planeta.radius)];
            const lp = Math.hypot(p[0], p[1], p[2]);
            const c = [p[0] / lp, p[1] / lp, p[2] / lp];
            if (!destino && Viviendas.validaParcela(planeta, c[0], c[1], c[2], []).ok) destino = c;
        }
    }
    comprueba('hay una parcela libre cerca para la prueba de mudanza', destino !== null);
    if (destino) {
        const navM = Viviendas.deLJugador('token-estable-abc') && { token: 'token-estable-abc', credits: 1000, systemId: 'Jita' };
        const r = Viviendas.muda(navM, planeta, destino[0], destino[1], destino[2], Viviendas.deLPlaneta('planet_jita_1'), 'Jita');
        comprueba('la mudanza sale bien', r.ok, r.motivo);
        comprueba('cobra la mudanza', navM.credits === 1000 - Viviendas.PRECIO_MUDANZA, `quedan ${navM.credits}`);
        const ya = Viviendas.deLJugador('token-estable-abc');
        comprueba('es la misma casa', ya.id === compra.casa.id);
        comprueba('en el sitio nuevo', Math.abs(ya.nx - destino[0]) < 1e-5 && Math.abs(ya.nz - destino[2]) < 1e-5);
        comprueba('con sus muebles y su almacen', ya.objetos.length === 1 && ya.almacen.hierro === 3);
        const pobreM = { token: 'token-estable-abc', credits: 5 };
        const r2 = Viviendas.muda(pobreM, planeta, dir[0], dir[1], dir[2], [], 'Jita');
        comprueba('sin creditos no se muda', !r2.ok && r2.motivo === 'sin_creditos', r2.motivo);
    }

    // --- Derribar: nunca con cosas dentro que se perderian ---
    const navE = { token: 'token-estable-abc', homeId: compra.casa.id };
    let e = Viviendas.elimina(navE, 0);
    comprueba('con mineral en el almacen no se derriba', !e.ok && e.motivo === 'almacen_lleno', e.motivo);
    Viviendas.deLJugador('token-estable-abc').almacen = { hierro: 0 };
    e = Viviendas.elimina(navE, 2);
    comprueba('con cajas guardadas no se derriba', !e.ok && e.motivo === 'cajas_en_casa', e.motivo);
    e = Viviendas.elimina(navE, 0);
    comprueba('vacia, si', e.ok, e.motivo);
    comprueba('y ya no tiene casa', Viviendas.deLJugador('token-estable-abc') === null && navE.homeId === null);
    comprueba('devuelve los muebles que tenia, para el inventario', e.casa && e.casa.objetos.length === 1);
    Viviendas._reinicia();
    Viviendas.carga();
    comprueba('el derribo queda en disco', Viviendas.deLJugador('token-estable-abc') === null);
    comprueba('y se puede volver a comprar', Viviendas.aplicaCompra(Object.assign({}, nave, { credits: 5000 }), planeta, [], 'Jita').ok);
}

limpia();

console.log('');
if (fallos === 0) {
    console.log('TODO CORRECTO');
} else {
    console.log(`${fallos} COMPROBACIONES FALLIDAS`);
}
process.exit(fallos === 0 ? 0 : 1);
