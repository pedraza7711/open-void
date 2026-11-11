// Los gigantes gaseosos: bajar a las nubes, el sifon, la presion, las
// refinerias flotantes, el Helio-3 y el salto largo. Puro, sin el juego:
//     node server/tests/gas.js

const Gas = require('../gas');
const Terrain = require('../planet_terrain');
const Cities = require('../planet_cities');
const Economy = require('../economy');
const Modulos = require('../modulos');
const Salto = require('../juego/salto');
const Galaxia = require('../galaxia');
const Frases = require('../ia_nave/frases');

let fallos = 0;
function comprueba(nombre, cond, detalle) {
    console.log((cond ? '  OK   ' : '  MAL  ') + nombre + (detalle !== undefined ? '   ' + detalle : ''));
    if (!cond) fallos++;
}

const planeta = { id: 'p_gas', radius: 14000, terrainSeed: 4012.5, gaseoso: true };

console.log('\n--- Nubes y fondo ---');
const nubes = Gas.radioNubes(planeta);
const capaTerreno = Terrain.planetSurfaceRadius(1, 0, 0, 14000, 4012.5, 0);
comprueba('la capa de nubes es la del terreno (lo que dibuja el cliente)', Math.abs(nubes - capaTerreno) < 1e-6,
    nubes + ' frente a ' + capaTerreno);
comprueba('el fondo queda PROF_FONDO por debajo', Math.abs(nubes - Gas.radioFondo(planeta) - Gas.PROF_FONDO) < 1e-9);
comprueba('profundidad cero por encima de las nubes', Gas.profundidad(planeta, nubes + 50) === 0);
comprueba('y la cuenta bien por debajo', Math.abs(Gas.profundidad(planeta, nubes - 321) - 321) < 1e-9);

console.log('\n--- El sifon ---');
const nave = (extra) => Object.assign({ modSifon: 1, speed: 30, armor: 100, hull: 100, cargoHold: {} }, extra);
let n = nave({ modSifon: 0 });
comprueba('sin sifon no se recoge', Gas.tick(n, 200, 0.1, 10).estado === 'sin_sifon');
comprueba('fuera de las nubes no hay estado', Gas.tick(nave(), 0, 0.1, 10).estado === '');
comprueba('por encima de PROF_MIN, aun no', Gas.tick(nave(), Gas.PROF_MIN - 1, 0.1, 10).estado === 'somero');
comprueba('demasiado rapido, la toma se ahoga', Gas.tick(nave({ speed: Gas.VEL_MAX + 1 }), 200, 0.1, 10).estado === 'rapido');
comprueba('sin hueco en la bodega, llena', Gas.tick(nave(), 200, 0.1, 0).estado === 'llena');

function recoge(n, prof, segundos) {
    let u = 0, recurso = '';
    for (let t = 0; t < segundos; t += 0.1) {
        const r = Gas.tick(n, prof, 0.1, 99);
        u += r.unidades;
        if (r.unidades) recurso = r.recurso;
    }
    return { u, recurso };
}
let r = recoge(nave(), 300, 60);
comprueba('arriba sale Hidrogeno', r.recurso === Gas.HIDROGENO, r.recurso);
comprueba('a unos 6 s por unidad con el sifon de serie', r.u >= 9 && r.u <= 10, r.u + ' en un minuto');
r = recoge(nave({ modSifon: 2, profSegura: 2000 }), 300, 60);
comprueba('el sifon a tope va bastante mas rapido', r.u >= 14, r.u + ' en un minuto');
r = recoge(nave({ profSegura: 2000 }), Gas.PROF_HELIO + 10, 60);
comprueba('por debajo de PROF_HELIO sale Helio-3', r.recurso === Gas.HELIO, r.recurso);
comprueba('y mas despacio', r.u >= 4 && r.u <= 5, r.u + ' en un minuto');

console.log('\n--- La presion ---');
n = nave();
Gas.tick(n, Gas.PROF_SEGURA - 1, 1, 10);
comprueba('por encima de la profundidad segura no hace nada', n.armor === 100 && n.hull === 100);
n = nave();
for (let t = 0; t < 10; t += 0.1) Gas.tick(n, Gas.PROF_SEGURA + 300, 0.1, 10);
comprueba('por debajo aplasta el blindaje primero', n.armor < 100 && n.hull === 100,
    'blindaje ' + n.armor.toFixed(1) + ' casco ' + n.hull);
for (let t = 0; t < 60; t += 0.1) Gas.tick(n, Gas.PROF_SEGURA + 300, 0.1, 10);
comprueba('y luego el casco', n.armor === 0 && n.hull < 100, 'casco ' + n.hull.toFixed(1));
comprueba('el escudo no la para (no lo toca)', n.shield === undefined);
comprueba('la presion crece con el exceso',
    Gas.danoPresion(nave(), Gas.PROF_SEGURA + 600) > 2 * Gas.danoPresion(nave(), Gas.PROF_SEGURA + 100));
// El helio esta mas hondo de lo que aguanta una nave de serie: bajar a por el es una decision.
comprueba('el helio empieza mas hondo de lo que aguanta una nave de serie', Gas.PROF_HELIO > Gas.PROF_SEGURA);
const conCasco = { modulos: { casco_presion: 1 } };
Modulos.aplica(conCasco);
comprueba('con un nivel de casco de presion ya se llega al helio', Gas.profSegura(conCasco) > Gas.PROF_HELIO,
    Gas.profSegura(conCasco) + ' m');
const aTope = { modulos: { casco_presion: 2 } };
Modulos.aplica(aTope);
comprueba('pero ni a tope se llega al fondo', Gas.profSegura(aTope) < Gas.PROF_FONDO, Gas.profSegura(aTope) + ' m');

console.log('\n--- Refinerias flotantes ---');
const gaseras = Cities.generateGaseras(planeta);
// Wipe del 15/10/2026: una refineria por gigante, sea del tamaño que sea.
comprueba('un gaseoso tiene una', gaseras.length === 1, gaseras.length);
comprueba('uno de 100 km, tambien una', Cities.generateGaseras({ ...planeta, radius: 100000 }).length === 1);
comprueba('son deterministas', JSON.stringify(gaseras) === JSON.stringify(Cities.generateGaseras(planeta)));
comprueba('flotan sobre las nubes', gaseras.every((c) => c.deckRadius > nubes + 100 && c.baseRadius > nubes),
    gaseras.map((c) => Math.round(c.deckRadius - nubes)).join(', '));
comprueba('con papel de gasera y marcadas flotantes', gaseras.every((c) => c.role === 'gasera' && c.flotante));
comprueba('su plataforma es suelo (cityAtDirection)',
    Cities.cityAtDirection(gaseras, gaseras[0].nx, gaseras[0].ny, gaseras[0].nz, 14000) === gaseras[0]);
comprueba('lejos de los polos', gaseras.every((c) => Math.abs(c.ny) <= 0.45));
let minAng = 9;
for (let i = 0; i < gaseras.length; i++) for (let j = i + 1; j < gaseras.length; j++) {
    const a = gaseras[i], b = gaseras[j];
    minAng = Math.min(minAng, Math.acos(a.nx * b.nx + a.ny * b.ny + a.nz * b.nz));
}
comprueba('y separadas entre si', minAng > 1.1, minAng.toFixed(2) + ' rad');
// Dos gaseosos distintos no las ponen en el mismo sitio.
const otras = Cities.generateGaseras({ ...planeta, terrainSeed: 4044.1 });
comprueba('otro gaseoso las pone en otro sitio', otras[0].nx !== gaseras[0].nx);

console.log('\n--- Economia ---');
const mejor = (ore) => Economy.ROLE_ORDER.reduce((m, rol) => Economy.priceFor(rol, ore) > Economy.priceFor(m, ore) ? rol : m, 'puerto');
comprueba('el Hidrogeno lo paga mejor la refineria', mejor('Hidrógeno') === 'refineria');
comprueba('el Helio-3 lo paga mejor el astillero', mejor('Helio-3') === 'astillero');
comprueba('la gasera no entra en el reparto de las ciudades', !Economy.ROLE_ORDER.includes('gasera'));
comprueba('la gasera compra el gas por debajo del mejor comprador',
    Economy.priceFor('gasera', 'Helio-3') < Economy.priceFor('astillero', 'Helio-3')
    && Economy.priceFor('gasera', 'Hidrógeno') < Economy.priceFor('refineria', 'Hidrógeno'));
comprueba('pero por encima del precio base', Economy.priceFor('gasera', 'Helio-3') > Economy.ORE_BASE_PRICE['Helio-3']);
comprueba('el gas no se refina a bordo', !Economy.REFINABLES.includes('Helio-3') && !Economy.REFINABLES.includes('Hidrógeno'));
const seca = { combustible: 0, combustibleMax: 100 };
comprueba('repostar en la gasera es lo mas barato',
    Economy.refuelQuote('gasera', seca).coste < Math.min(...Economy.ROLE_ORDER.map((rol) => Economy.refuelQuote(rol, seca).coste)),
    Economy.refuelQuote('gasera', seca).coste + ' frente a ' + Economy.refuelQuote('refineria', seca).coste);
comprueba('la gasera vende sifon y casco de presion',
    Economy.moduleCatalog({}, 'gasera').map((m) => m.id).join(',') === 'sifon,casco_presion,deposito');
const llena = Economy.unitsThatFit({}, 500) * Economy.priceFor('astillero', 'Helio-3');
comprueba('una bodega de Helio-3 en el astillero no compra media progresion', llena < 1500, llena + ' creditos');

console.log('\n--- El salto largo ---');
comprueba('dentro del alcance normal no pide helio', Salto.helioPara(Galaxia.RANGO_SALTO) === 0);
comprueba('medio año luz de mas pide una unidad', Salto.helioPara(Galaxia.RANGO_SALTO + 0.5) === 1);
comprueba('el tope pide (tope - normal) x HELIO_POR_AL',
    Salto.helioPara(Salto.HELIO_RANGO) === (Salto.HELIO_RANGO - Galaxia.RANGO_SALTO) * Salto.HELIO_POR_AL);
comprueba('y llegar al tope cuesta menos de una bodega de helio',
    Salto.helioPara(Salto.HELIO_RANGO) < Economy.unitsThatFit({}, 500));

console.log('\n--- El mapa ---');
const mapa = Galaxia.mapaDesde(Galaxia.SISTEMA_INICIO, {});
const conGas = mapa.estrellas.filter((e) => e.gas);
comprueba('el mapa marca los sistemas con gaseoso', conGas.length > 0, conGas.length + ' de ' + mapa.estrellas.length);
comprueba('ninguno del nucleo (no tiene gaseosos)', conGas.every((e) => !e.nucleo));
const unoGas = conGas[0];
const def = Galaxia.definicion(unoGas.id);
const Receta = require('../receta_planeta');
comprueba('y es verdad: tiene un planeta gaseoso',
    def.entities.some((e) => e.type === 'planet' && Receta.receta(e.receta).familia === 'gaseoso'), unoGas.id);
const alcanzables = mapa.estrellas.filter((e) => e.gas && e.distancia <= Salto.HELIO_RANGO);
comprueba('desde Jita hay alguno a menos del alcance con helio', alcanzables.length > 0,
    alcanzables.map((e) => e.id + ' ' + e.distancia).slice(0, 3).join(', '));

console.log('\n--- La IA ---');
for (const m of ['gas_entra', 'gas_recoge', 'gas_helio', 'gas_presion', 'gas_presion_critica', 'salto_helio', 'salto_sin_helio']) {
    const f = Frases.MOMENTOS[m];
    comprueba('la IA tiene frases para ' + m, !!f && f.datos.length >= 3);
    if (f) comprueba('  sin cifras ni exclamaciones', ![...f.datos, ...f.remates].some((t) => /[0-9!¡]/.test(t.replace(/^E[0-9]+\|/, ''))));
}

console.log(fallos ? `\n${fallos} COMPROBACIONES FALLIDAS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
