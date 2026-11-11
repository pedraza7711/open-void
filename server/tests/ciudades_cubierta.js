// La cubierta de una ciudad tiene que estar POR ENCIMA de todo el
// terreno que pisa:
//
//     node server/tests/ciudades_cubierta.js
//
// El generador mide el terreno con su propia rejilla y elige la cota de
// la cubierta a partir de ella. Este banco vuelve a medir con una
// rejilla MUCHO mas fina y colocada de otra manera, que es la unica
// forma de saber si la del generador se estaba saltando algun pico.
//
// No es teorico: al triplicar el radio de la ciudad, la rejilla paso de
// medir cada 60 unidades a cada 180 y una loma de Puerto Delta asomaba
// 0,05 por encima de la pista. Si el terreno asoma, la nave se posa
// sobre una plataforma que tiene una piedra atravesada.

const Ciudades = require('../planet_cities');
const Terreno = require('../planet_terrain');

// Rejilla de comprobacion, independiente de la del generador.
const N = 181;

// Lo mas que puede quedar la cubierta por encima del terreno del centro
// de la ciudad. Es lo que separa una terraza construida de un disco
// flotando: por encima de esto la ciudad se lee como un añadido.
const ALTURA_MAXIMA = 60.0;

const MUNDOS = [
    { nombre: 'terrestre', seed: 3.7, sea: 0.30 },
    { nombre: 'volcanico', seed: 11.9, sea: 0.14 },
];

function baseTangente(d) {
    const a = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    let t = [
        d[1] * a[2] - d[2] * a[1],
        d[2] * a[0] - d[0] * a[2],
        d[0] * a[1] - d[1] * a[0],
    ];
    const l = Math.hypot(t[0], t[1], t[2]);
    t = [t[0] / l, t[1] / l, t[2] / l];
    const b = [
        d[1] * t[2] - d[2] * t[1],
        d[2] * t[0] - d[0] * t[2],
        d[0] * t[1] - d[1] * t[0],
    ];
    return [t, b];
}

let fallos = 0;
let peorGlobal = Infinity;

for (const m of MUNDOS) {
    const planeta = { id: 'p', radius: 7000, terrainSeed: m.seed, seaLevel: m.sea };
    const ciudades = Ciudades.generateCities(planeta);

    if (ciudades.length !== 1) {   // wipe del 15/10/2026: una ciudad por planeta
        console.log(`  MAL  ${m.nombre}: ${ciudades.length} ciudades, se esperaba 1`);
        fallos++;
    }

    for (const c of ciudades) {
        const d = [c.nx, c.ny, c.nz];
        const [t, b] = baseTangente(d);
        // Se mide sobre la PLATAFORMA, que es lo unico que se allana.
        // Fuera de ella el terreno queda a la vista a proposito: la
        // ciudad se apoya en el relieve, no lo tapa.
        const half = (c.platformRadius || c.padRadius) / planeta.radius;
        let peor = Infinity;

        for (let j = 0; j < N; j++) {
            for (let i = 0; i < N; i++) {
                const u = -half + (2 * half * i) / (N - 1);
                const v = -half + (2 * half * j) / (N - 1);
                if (u * u + v * v > half * half) continue;
                let p = [
                    d[0] + t[0] * u + b[0] * v,
                    d[1] + t[1] * u + b[1] * v,
                    d[2] + t[2] * u + b[2] * v,
                ];
                const l = Math.hypot(p[0], p[1], p[2]);
                p = [p[0] / l, p[1] / l, p[2] / l];
                const r = Terreno.planetSurfaceRadius(
                    p[0], p[1], p[2], planeta.radius, m.seed, m.sea);
                peor = Math.min(peor, c.deckRadius - r);
            }
        }

        if (peor < peorGlobal) peorGlobal = peor;
        if (peor <= 0) {
            console.log(`  MAL  ${m.nombre} ${c.name}: el terreno asoma ${(-peor).toFixed(2)}`);
            fallos++;
            continue;
        }

        // Y que la losa NO FLOTE. La holgura de arriba solo dice que el
        // terreno no asoma; una losa a doscientas unidades del suelo la
        // cumple de sobra y se ve como un disco pegado al planeta.
        //
        // Paso de verdad: con la losa abarcando la ciudad entera (900 de
        // radio) las cubiertas quedaban entre 49 y 123 sobre el suelo del
        // centro, y el jugador lo describio como "un agregado".
        const suelo = Terreno.planetSurfaceRadius(
            c.nx, c.ny, c.nz, planeta.radius, m.seed, m.sea);
        const vuelo = c.deckRadius - suelo;
        if (vuelo > ALTURA_MAXIMA) {
            console.log(`  MAL  ${m.nombre} ${c.name}: la cubierta vuela ${vuelo.toFixed(1)} sobre el suelo`);
            fallos++;
        } else {
            console.log(`  OK   ${m.nombre} ${c.name}: holgura ${peor.toFixed(2)}, vuela ${vuelo.toFixed(1)}`);
        }
    }
}

console.log('');
if (fallos === 0) {
    console.log(`TODO CORRECTO   peor holgura ${peorGlobal.toFixed(2)}`);
} else {
    console.log(`${fallos} COMPROBACIONES FALLIDAS`);
}
process.exit(fallos === 0 ? 0 : 1);
