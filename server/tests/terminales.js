// Las TERMINALES DE VIAJEROS (terminales.js, puestos.js generaTerminales).
//
//     node server/tests/terminales.js
//
// En planetas de prueba de cada bioma (y uno con mar):
//   - dos en tierra y una en el mar si lo hay; deterministas; lejos de ciudades y puestos;
//   - el suelo: la pista ALZA_PAD mas alta que el paseo, el paseo a la cota de la plaza;
//   - todas las piezas existen en los kits; nada de lo de dentro cae sobre la plataforma;
//   - la terminal de encargos, delante del vestibulo y fuera de toda caja de colision;
//   - sin ranuras ni bahias (no hay carga), con sitios para sentarse y pantallas;
//   - el plano pesa poco y cada semilla da una terminal distinta.

const Puestos = require('../puestos');
const Ciudades = require('../planet_cities');
const Receta = require('../receta_planeta');
const Viviendas = require('../viviendas');
const T = require('../terminales');
const KIT = require('../pueblo_kits');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}
const ang = (a, b) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));
const rot = (x, z, a) => [x * Math.cos(a) - z * Math.sin(a), x * Math.sin(a) + z * Math.cos(a)];

const PLANETAS = [
    { id: 'planet_jita_1', radius: 7000, terrainSeed: 3.7, seaLevel: 0.30, planetType: 'terrestrial' },
    { id: 'planet_jita_2', radius: 7000, terrainSeed: 1005.4, seaLevel: 0.0, planetType: 'canyon' },
    Receta.expande({ id: 'planet_gen_helado', receta: 1 }),
    Receta.expande({ id: 'planet_gen_templado', receta: 9 }),
    Receta.expande({ id: 'planet_gen_exotico', receta: 4 }),
];

for (const pl of PLANETAS) {
    console.log(`--- ${pl.id} (${(pl.perfil || {}).familia || pl.planetType}) ---`);
    pl.cities = Ciudades.generateCities(pl);
    const puestos = Puestos.generaPuestos(pl, pl.cities, Ciudades.generateDeposits(pl));
    const pois = Ciudades.generatePOIs(pl, puestos);
    const ts = Puestos.generaTerminales(pl, pl.cities, puestos, pois, []);
    const otra = Puestos.generaTerminales(pl, pl.cities, puestos, pois, []);
    const tierra = ts.filter((t) => t.variante !== 'mar');
    comprueba('dos terminales en tierra', tierra.length === 2, ts.map((t) => `${t.nombre} [${t.variante}]`).join(', '));
    comprueba('deterministas', JSON.stringify(ts) === JSON.stringify(otra));
    const nombres = new Set(puestos.map((p) => p.nombre));
    comprueba('nombres que no repiten los de los pueblos', ts.every((t) => !nombres.has(t.nombre)));
    for (const t of ts) {
        const d = [t.nx, t.ny, t.nz];
        const ciudad = Math.min(...pl.cities.map((c) => ang(d, [c.nx, c.ny, c.nz]) * pl.radius - (c.cityRadius || 900)));
        const puesto = Math.min(...puestos.map((p) => ang(d, [p.nx, p.ny, p.nz]) * pl.radius));
        comprueba(`${t.id}: lejos de la ciudad y de los puestos`, ciudad > 1000 && puesto > 1400, `${Math.round(ciudad)} m, ${Math.round(puesto)} m`);
        const p = Puestos.planoDe(t);
        comprueba(`${t.id}: sin carga (ni ranuras ni bahias)`, p.ranuras.length === 0 && p.bahias.length === 0);
        const faltan = [...new Set(p.piezas.map((q) => q.n).filter((n) => !KIT.huellas[n]))];
        comprueba(`${t.id}: todas las piezas en los kits`, faltan.length === 0, faltan.join(','));
        comprueba(`${t.id}: sitios para sentarse y pantallas de salidas`, p.vida.sentados.length >= 20 && p.pantallas.length >= 4,
            `${p.vida.sentados.length} sitios, ${p.pantallas.length} pantallas`);
        const kb = JSON.stringify(Puestos.paraCliente(t)).length / 1024;
        comprueba(`${t.id}: el plano pesa poco (< 40 KB)`, kb < 40, kb.toFixed(1) + ' KB');
        // la terminal: delante del vestibulo y fuera de las cajas
        const vest = p.piezas.find((q) => /^tp_vestibulo/.test(q.n));
        comprueba(`${t.id}: tiene vestibulo con la terminal`, !!vest);
        const tp = p.terminal.pos;
        let dentroDeCaja = '';
        for (const q of p.piezas) {
            // (el casco de las islas y la plataforma del mar va bajo la cubierta, que es el allanado)
            if (/^pm_(hex|central)/.test(q.n)) continue;
            const g = q.a !== undefined ? q.a : (q.r || 0) * Math.PI / 2;
            for (const c of KIT.piezas[q.n] || []) {
                const [lx, lz] = rot(tp[0] - q.x, tp[2] - q.z, -g);
                const [cx, cy, cz, tx, ty, tz] = c;
                if (Math.abs(lx - cx) < tx / 2 && Math.abs(lz - cz) < tz / 2 && tp[1] - (q.y || 0) < cy + ty / 2 && tp[1] + 1.8 - (q.y || 0) > cy - ty / 2) dentroDeCaja = q.n;
            }
        }
        comprueba(`${t.id}: la terminal se alcanza`, !dentroDeCaja, dentroDeCaja);
        if (t.variante === 'mar') {
            comprueba(`${t.id}: flota (allanados del mar, uno por plataforma)`, t.allanados.length === p.plataformas.length && t.allanados.every((a) => a.mar));
            continue;
        }
        // nada (salvo la plataforma y las losas de debajo) sobre la pista
        const sobre = p.piezas.filter((q) => !/^tp_(pad|losa|rampa)/.test(q.n) && Math.hypot(q.x, q.z) < p.radioPista - 0.5);
        comprueba(`${t.id}: la pista, despejada`, sobre.length === 0, sobre.map((q) => q.n).join(','));
        // el suelo: pista alzada, paseo a la cota de la plaza
        const suelo = (x, z) => {
            const w = Puestos.aPlaneta(t, x, 0, z);
            const l = Math.hypot(w.x, w.y, w.z);
            return Viviendas.sueloCasas(t.allanados, w.x / l, w.y / l, w.z / l, pl.radius, 0) - t.deckRadius;
        };
        comprueba(`${t.id}: la pista, ${T.ALZA_PAD} m sobre el paseo`, Math.abs(suelo(5, 3) - (T.ALZA_PAD - T.HUNDE)) < 0.02 && Math.abs(suelo(30, 4) + T.HUNDE) < 0.02,
            `pista ${suelo(5, 3).toFixed(2)}, paseo ${suelo(30, 4).toFixed(2)}`);
        const ali = p.piezas.filter((q) => /^tp_losa/.test(q.n) && Math.abs(q.y + T.ALTO_LOSA) > 0.01);
        comprueba(`${t.id}: las losas, con la cara a ras del allanado`, ali.length === 0, ali.length + ' mal');
    }
}

console.log('--- Todas distintas ---');
const firmas = new Set();
for (let s = 1; s <= 40; s++) {
    for (const v of ['pradera', 'desierto', 'bosque', 'nieve', 'exotico', 'mar']) {
        const p = T.genera(s * 7919, 'terminal', { variante: v });
        firmas.add(v + ':' + p.piezas.filter((q) => /^tp_(sala|vestibulo|taquilla|domo|marquesina|modulo|pad)/.test(q.n)).map((q) => q.n + '@' + Math.round(Math.atan2(q.z, q.x) * 10)).join(','));
    }
}
comprueba('240 semillas, 240 terminales distintas', firmas.size === 240, `${firmas.size} distintas`);

console.log('');
console.log(fallos ? `${fallos} FALLOS` : 'TODO CORRECTO');
process.exit(fallos ? 1 : 0);
