// Los PUESTOS DE CARGA: donde se recoge y se entrega mercancia.
//
//     node server/tests/puestos.js
//
// Comprueba lo que tiene que ser verdad para que se pueda trabajar en ellos:
//   - cinco por planeta, uno de cada tipo, deterministas y separados de las
//     ciudades, de los yacimientos y entre si;
//   - la cubierta -un PLANO- queda por encima de todo el terreno que pisa,
//     medido con una rejilla mas fina que la del generador;
//   - el marco local es ortonormal y diestro, y aLocal/aPlaneta son inversas;
//   - el suelo en cualquier punto de la cubierta es exactamente ese plano;
//   - la distribucion del modelo (ranuras, bahias, terminal, pista) cae dentro
//     de la huella y ninguna ranura ni bahia queda dentro de una caja de
//     colision (el piloto no podria llegar a ella);
//   - no se puede construir una casa encima.

const Puestos = require('../puestos');
const Ciudades = require('../planet_cities');
const Terreno = require('../planet_terrain');
const Viviendas = require('../viviendas');
const MODELOS = require('../puestos_modelos.json');
const Pueblos = require('../pueblos');
const Receta = require('../receta_planeta');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}

const PLANETAS = [
    { id: 'planet_jita_1', radius: 7000, terrainSeed: 3.7, seaLevel: 0.30, planetType: 'terrestrial' },
    { id: 'planet_jita_2', radius: 7000, terrainSeed: 1005.4, seaLevel: 0.0, planetType: 'canyon' },
    { id: 'planet_aura_1', radius: 7000, terrainSeed: 11.9, seaLevel: 0.14, planetType: 'volcanic' },
    { id: 'planet_amamake_1', radius: 7000, terrainSeed: 7.2, seaLevel: 0.10, planetType: 'volcanic' },
    { id: 'planet_rens_1', radius: 7000, terrainSeed: 19.4, seaLevel: 0.35, planetType: 'terrestrial' },
    // Generados: uno HELADO (sus puestos son bases polares, pueblos_nieve.js) y uno templado
    // con casquetes (los puestos que caen en la nieve, tambien).
    Receta.expande({ id: 'planet_gen_helado', receta: 1 }),
    Receta.expande({ id: 'planet_gen_templado', receta: 9 }),
    // y uno EXOTICO (pantano de setas luminosas, pueblos_exotico.js)
    Receta.expande({ id: 'planet_gen_exotico', receta: 4 }),
];

const ang = (a, b) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));

console.log('--- La distribucion de los modelos ---');
for (const tipo of Puestos.TIPOS) {
    const m = MODELOS.tipos[tipo];
    comprueba(`${tipo}: tiene modelo, ranuras, bahias, terminal y pista`,
        !!(m && m.modelo && m.ranuras.length >= 6 && m.bahias.length >= 2 && m.terminal && m.pista));
    const dentro = (p) => Math.hypot(p[0], p[2]) < m.huella;
    const enCaja = (p, margen) => m.colisiones.some((c) =>
        Math.abs(p[0] - c.c[0]) < c.t[0] / 2 + margen && Math.abs(p[2] - c.c[2]) < c.t[2] / 2 + margen &&
        p[1] < c.c[1] + c.t[1] / 2 && c.c[1] - c.t[1] / 2 < 1.8);
    const r = m.ranuras.filter((x) => !dentro(x.pos) || enCaja(x.pos, 0.3));
    comprueba(`${tipo}: las ${m.ranuras.length} ranuras, dentro y accesibles`, r.length === 0, r.map((x) => x.n).join(','));
    const b = m.bahias.filter((x) => !dentro(x.centro) || enCaja(x.centro, 0.3));
    comprueba(`${tipo}: las ${m.bahias.length} bahias, dentro y accesibles`, b.length === 0, b.map((x) => x.n).join(','));
    comprueba(`${tipo}: la terminal se alcanza`, dentro(m.terminal.pos) && !enCaja(m.terminal.pos, 0.2));
    const pc = m.pista.centro;
    comprueba(`${tipo}: la pista cabe entera en la cubierta`, Math.hypot(pc[0], pc[2]) + m.pista.radio < m.huella);
    const pisada = m.colisiones.filter((c) =>
        Math.hypot(c.c[0] - pc[0], c.c[2] - pc[2]) < m.pista.radio - 0.5 && c.c[1] - c.t[1] / 2 < 3.0);
    comprueba(`${tipo}: nada solido sobre la pista`, pisada.length === 0, `${pisada.length} cajas`);
}

/** Un PUEBLO (planetas aridos, pueblos.js): plaza allanada, contratos y cajas en su sitio. */
function compruebaPueblo(p, ps, pl) {
    const R = pl.radius;
    const plano = Puestos.planoDe(p);
    const viejo = MODELOS.tipos[p.tipo];
    comprueba(`${p.tipo} (pueblo): mismas ranuras y bahias que el modelo del tipo`,
        plano.ranuras.length === viejo.ranuras.length && plano.bahias.length === viejo.bahias.length,
        `${plano.ranuras.length}/${viejo.ranuras.length} ranuras, ${plano.bahias.length}/${viejo.bahias.length} bahias`);
    comprueba(`${p.tipo} (pueblo): Puestos.modelo(puesto) da el plano`, Puestos.modelo(p) === plano);
    // El suelo del juego (pueblos y luego casas, como getGroundRadius) en la plaza es la cota
    const allanados = Puestos.allanadosDe(ps);
    const sueloJuego = (x, z) => {
        const q = Puestos.aPlaneta(p, x, 0, z);
        const r = Math.hypot(q.x, q.y, q.z);
        const t = Terreno.planetSurfaceRadius(q.x / r, q.y / r, q.z / r, R, pl.terrainSeed, pl.seaLevel);
        const g = Viviendas.sueloCasas(allanados, q.x / r, q.y / r, q.z / r, R, t);
        return Puestos.aLocal(p, q.x / r * g, q.y / r * g, q.z / r * g).y;
    };
    let errRanura = 0;
    for (const q of plano.ranuras) errRanura = Math.max(errRanura, Math.abs(q.pos[1] - 0.14 - sueloJuego(q.pos[0], q.pos[2])));
    for (const b of plano.bahias) errRanura = Math.max(errRanura, Math.abs(b.centro[1] - sueloJuego(b.centro[0], b.centro[2])));
    const t = plano.terminal.pos;
    errRanura = Math.max(errRanura, Math.abs(t[1] + 0.1 - sueloJuego(t[0], t[2])));
    comprueba(`${p.tipo} (pueblo): ranuras, bahias y terminal a ras del suelo del juego`, errRanura < 0.05, `${errRanura.toFixed(3)} m`);
    // Nada solido sobre la pista, ni tapando ranuras, bahias o la terminal
    const sol = Pueblos.solidosDe(plano);
    const pc = plano.pista.centro;
    const enCaja = (x, y, z, m) => sol.filter((c) => Math.abs(x - c[0]) < c[3] / 2 + m && Math.abs(z - c[2]) < c[5] / 2 + m
        && c[1] - c[4] / 2 < y + 1.8 && c[1] + c[4] / 2 > y + 0.05);
    // (lo que queda por debajo de la pista no estorba: el casco de las plataformas del mar)
    const sobrePista = sol.filter((c) => Math.hypot(c[0] - pc[0], c[2] - pc[2]) < 17 && c[1] - c[4] / 2 < pc[1] + 3
        && c[1] + c[4] / 2 > pc[1] + 0.05);
    comprueba(`${p.tipo} (pueblo): nada solido sobre la pista`, sobrePista.length === 0, `${sobrePista.length} cajas`);
    const tapadas = plano.ranuras.filter((q) => enCaja(q.pos[0], q.pos[1], q.pos[2], 0.2).length)
        .concat(plano.bahias.filter((b) => enCaja(b.centro[0], b.centro[1], b.centro[2], 0.0).length));
    comprueba(`${p.tipo} (pueblo): ranuras y bahias libres`, tapadas.length === 0, tapadas.map((q) => q.n).join(','));
    comprueba(`${p.tipo} (pueblo): la terminal se alcanza`, enCaja(t[0], t[1], t[2], 0.2).length === 0);
    comprueba(`${p.tipo} (pueblo): pista y muelle dentro de la plaza allanada`,
        Math.hypot(pc[0], pc[2]) + 18 * Math.SQRT2 < Pueblos.ALLANADO.radio + 4
        && plano.ranuras.every((q) => Math.hypot(q.pos[0], q.pos[2]) < Pueblos.ALLANADO.radio));
    // Ninguna pieza flota: su base no queda por encima del suelo en ninguna esquina sin zocalo
    let flota = 0, peorPieza = '';
    for (const q of plano.piezas) {
        if (q.techo || (/^pb_(parabolica|antena|panel_solar|molino|tanque_techo|cajas_techo)$/.test(q.n) && q.y > 2)) continue;
        // (en la nieve: los arboles, las rocas y los cristales se hunden a proposito, y los tuneles
        // van en alto, sobre sus patas, entre dos cupulas)
        if (/^pn_(pino|arbol|roca|cristales|tunel)/.test(q.n)) continue;
        // (en los templados, igual los arboles y las rocas; y lo del agua flota sobre el agua)
        if (/^pt_(pino|abedul|frondoso|palmera|arbusto|roca|muelle|barca|lancha|plataforma)/.test(q.n)) continue;
        // (en los exoticos, los arboles, las setas, los cristales y las rocas se hunden; las matas van a
        // ras del centro; y lo de los pilotes y los nenufares va sobre el agua)
        if (/^pe_(cipres|pino|paraguas|seta|cristal|roca|planta|hoja|juncos|nenufares|pasarela|palafito|caseta_pilote|farolillo)/.test(q.n)) continue;
        // (en el mar: las plataformas, pasarelas y muelles van SOBRE el agua -su huella rectangular
        // asoma por los cantos del hexagono- y los barcos flotan)
        if (/^pm_(central|hex|pasarela|muelle|baranda|barca|lancha|remolcador|carguero|grua_portico|grua_pluma)/.test(q.n)) continue;
        const [w, d] = Pueblos.huella(q.n, q.r);
        const s = q.s || 1;
        // (las del mar giran en cualquier angulo y no llevan zocalo: sus esquinas de verdad)
        const giro = /^pm_/.test(q.n) && q.a !== undefined ? q.a : null;
        const [w0, d0] = giro !== null ? (Pueblos.KIT.huellas[q.n] || [2, 2]) : [w, d];
        for (const [a0, b0] of [[-w0 / 2, -d0 / 2], [w0 / 2, -d0 / 2], [w0 / 2, d0 / 2], [-w0 / 2, d0 / 2]]) {
            const a = giro !== null ? a0 * Math.cos(giro) - b0 * Math.sin(giro) : a0;
            const b = giro !== null ? a0 * Math.sin(giro) + b0 * Math.cos(giro) : b0;
            const g = sueloJuego(q.x + a * s, q.z + b * s);
            const hueco = (q.y - (q.cim || 0)) - g;
            if (hueco > flota) { flota = hueco; peorPieza = q.n; }
        }
    }
    comprueba(`${p.tipo} (pueblo): ninguna pieza flota (> 0,6 m)`, flota < 0.6, `${flota.toFixed(2)} m ${peorPieza}`);
    // El plano viaja con el puesto y no pesa demasiado
    const kb = JSON.stringify(Puestos.paraCliente(p)).length / 1024;
    comprueba(`${p.tipo} (pueblo): el puesto con su plano pesa poco`, kb < 40, `${kb.toFixed(1)} KB`);
    if (p.estilo === 'mar') {
        comprueba(`${p.tipo} (mar): es un asentamiento flotante con plataforma, cantina y tienda`,
            plano.estilo === 'mar' && ['pm_central', 'pm_cantina', 'pm_tienda', 'pm_terminal'].every((n) => plano.piezas.some((q) => q.n === n)));
        const locales = Puestos.localesDe(p).map((l) => l.tipo).sort().join(',');
        comprueba(`${p.tipo} (mar): la cantina y la tienda se visitan`, locales === 'cantina,tienda', locales);
        // se pisa la cubierta en el centro de cada plataforma, y entre ellas esta el mar
        const malPisa = plano.plataformas.filter((q) => Math.abs(sueloJuego(q.x, q.z)) > 0.05);
        comprueba(`${p.tipo} (mar): la cubierta de cada plataforma se pisa`, malPisa.length === 0, `${plano.plataformas.length} plataformas`);
        const agua = sueloJuego(Math.cos(0.0) * (Puestos.planoDe(p).allanado.radio + 3), 0);
        comprueba(`${p.tipo} (mar): fuera de las plataformas, el agua`, Math.abs(agua + plano.cubierta) < 0.3, `${agua.toFixed(2)} m`);
        // la esquina de una isla hexagonal se pisa (no es un circulo)
        const hx = plano.plataformas.find((q) => q.forma === 'hex');
        const esq = hx ? sueloJuego(hx.x + hx.r / 0.866 - 0.6, hx.z) : 0;
        // (cada isla es una cascara a la cota de su centro: en una esquina cae r^2/2R, 0,2 m en un planeta de 7 km)
        comprueba(`${p.tipo} (mar): las islas son hexagonales (su esquina se pisa)`, Math.abs(esq) < 0.25, `${esq.toFixed(2)} m`);
    }
    if (p.estilo === 'nieve') {
        comprueba(`${p.tipo} (nieve): es una base polar con plataforma, cantina y tienda`,
            plano.estilo === 'nieve' && ['pn_pista', 'pn_cantina', 'pn_tienda', 'pn_terminal', 'pn_almacen'].every((n) => plano.piezas.some((q) => q.n === n)));
        const locales = Puestos.localesDe(p).map((l) => l.tipo).sort().join(',');
        comprueba(`${p.tipo} (nieve): la cantina y la tienda se visitan`, locales === 'cantina,tienda', locales);
    }
}

for (const pl of PLANETAS) {
    console.log(`--- ${pl.id} ---`);
    const ciudades = Ciudades.generateCities(pl);
    const yac = Ciudades.generateDeposits(pl);
    const pois = Ciudades.generatePOIs(pl);
    const t0 = Date.now();
    const ps = Puestos.generaPuestos(pl, ciudades, yac, pois);
    const ms = Date.now() - t0;
    // Wipe del 15/10/2026: al menos 10 (los cinco tipos dos veces), todos pueblos.
    comprueba('diez puestos, de todos los tipos', ps.length >= 10 &&
        Puestos.TIPOS.every((t) => ps.some((p) => p.tipo === t)), ps.map((p) => p.tipo).join(','));
    comprueba('todos son pueblos', ps.every((p) => p.estilo), ps.filter((p) => !p.estilo).map((p) => p.nombre).join(','));
    comprueba('generarlos es barato (arranque del servidor)', ms < 3000, `${ms} ms`);
    const otra = Puestos.generaPuestos(pl, ciudades, yac, pois);
    comprueba('deterministas', JSON.stringify(otra) === JSON.stringify(ps));
    const R = pl.radius;
    let lejosCiudad = Infinity, lejosPuesto = Infinity, lejosSitio = Infinity;
    for (const p of ps) {
        const d = [p.nx, p.ny, p.nz];
        for (const c of ciudades) lejosCiudad = Math.min(lejosCiudad, ang(d, [c.nx, c.ny, c.nz]) * R - c.cityRadius);
        for (const s of yac.concat(pois)) lejosSitio = Math.min(lejosSitio, ang(d, [s.nx, s.ny, s.nz]) * R - s.radius);
        for (const q of ps) if (q !== p) lejosPuesto = Math.min(lejosPuesto, ang(d, [q.nx, q.ny, q.nz]) * R);
    }
    comprueba('lejos de las ciudades', lejosCiudad >= Puestos.LEJOS_CIUDAD - 1, `${lejosCiudad.toFixed(0)} m del casco`);
    comprueba('separados entre si', lejosPuesto >= Puestos.LEJOS_PUESTO - 1, `${lejosPuesto.toFixed(0)} m`);
    comprueba('fuera de yacimientos y ruinas', lejosSitio > 300, `${lejosSitio.toFixed(0)} m`);
    if (pl.perfil && pl.perfil.familia === 'helado') {
        comprueba('helado: todos sus puestos son bases polares', ps.every((p) => p.pueblo && p.estilo === 'nieve'),
            ps.map((p) => p.estilo).join(','));
    }
    if (pl.perfil && pl.perfil.familia === 'templado') {
        const pol = ps.filter((p) => p.estilo === 'nieve');
        comprueba('templado con casquetes: el puesto avanzado es una base polar', pol.some((p) => p.tipo === 'avanzado' && Math.abs(p.ny) >= 0.79),
            pol.map((p) => `${p.tipo} lat ${Math.abs(p.ny).toFixed(2)}`).join(', '));
    }

    for (const p of ps) {
        // Marco
        const n = [p.nx, p.ny, p.nz];
        const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
        const cruz = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
        const c = cruz(p.ex, n);
        const orto = Math.abs(dot(p.ex, n)) < 1e-5 && Math.abs(dot(p.ez, n)) < 1e-5 && Math.abs(dot(p.ex, p.ez)) < 1e-5
            && Math.abs(Math.hypot(...p.ex) - 1) < 1e-5 && Math.abs(Math.hypot(...p.ez) - 1) < 1e-5;
        const diestra = Math.hypot(c[0] - p.ez[0], c[1] - p.ez[1], c[2] - p.ez[2]) < 1e-5;
        // Ida y vuelta
        const w = Puestos.aPlaneta(p, 12.5, 1.3, -7.25);
        const l = Puestos.aLocal(p, w.x, w.y, w.z);
        const ida = Math.hypot(l.x - 12.5, l.y - 1.3, l.z + 7.25);
        // Cubierta sobre el terreno, con rejilla fina (paso ~1,5 m)
        const radio = p.plataformaRadio;
        let peor = Infinity, maxAltura = 0;
        const N = Math.ceil(radio * 2 / 1.5);
        for (let j = 0; j <= N; j++) {
            for (let i = 0; i <= N; i++) {
                const x = -radio + (2 * radio * i) / N, z = -radio + (2 * radio * j) / N;
                if (x * x + z * z > radio * radio) continue;
                const q = Puestos.aPlaneta(p, x, 0, z);
                const r = Math.hypot(q.x, q.y, q.z);
                const t = Terreno.planetSurfaceRadius(q.x / r, q.y / r, q.z / r, R, pl.terrainSeed, pl.seaLevel);
                peor = Math.min(peor, r - t);
                maxAltura = Math.max(maxAltura, r - t);
            }
        }
        // El suelo es el plano en cualquier punto de la cubierta, y fuera no hay puesto
        let errPlano = 0;
        for (const [x, z] of [[0, 0], [radio * 0.7, 0], [-radio * 0.5, radio * 0.6], [0, -radio * 0.95]]) {
            const q = Puestos.aPlaneta(p, x, 0, z);
            const r = Math.hypot(q.x, q.y, q.z);
            const pu = Puestos.puestoEnDireccion(ps, q.x / r, q.y / r, q.z / r);
            errPlano = Math.max(errPlano, pu === p ? Math.abs(Puestos.sueloEn(p, q.x / r, q.y / r, q.z / r) - r) : 1e9);
        }
        const fuera = Puestos.aPlaneta(p, radio + 3, 0, 0);
        const rf = Math.hypot(fuera.x, fuera.y, fuera.z);
        const nadie = Puestos.puestoEnDireccion(ps, fuera.x / rf, fuera.y / rf, fuera.z / rf) === null;
        comprueba(`${p.tipo} «${p.nombre}»: marco ortonormal y diestro, ida y vuelta exacta`, orto && diestra && ida < 1e-6,
            `ida ${ida.toExponential(1)}`);
        if (p.pueblo) {
            compruebaPueblo(p, ps, pl);
        } else {
            comprueba(`${p.tipo}: la cubierta no la atraviesa el terreno`, peor > 0.5,
                `holgura minima ${peor.toFixed(2)} m, maxima ${maxAltura.toFixed(1)} m`);
            comprueba(`${p.tipo}: el suelo es el plano de la cubierta, y acaba en su borde`, errPlano < 1e-6 && nadie,
                `error ${errPlano.toExponential(1)}`);
            comprueba(`${p.tipo}: no flota como un disco (desnivel bajo la cubierta <= 16 m)`, maxAltura <= 16.0,
                `${maxAltura.toFixed(1)} m`);
        }
        // Una casa encima o pegada: rechazada
        const planetEnt = Object.assign({}, pl, { cities: ciudades, deposits: yac, puestos: ps });
        const v = Viviendas.validaParcela(planetEnt, p.nx, p.ny, p.nz, []);
        comprueba(`${p.tipo}: no se puede construir una casa encima`, !v.ok && v.motivo === 'en_puesto', v.motivo);
    }
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : `${fallos} FALLOS`);
process.exit(fallos === 0 ? 0 : 1);
