// SALVAMENTO (server/salvamento.js)
//
//     node server/tests/salvamento.js
//
//   - nacen los tres tipos en el mar de Jita y Rens, y ninguno sin agua;
//   - cada uno a su profundidad, con sus elementos en el agua;
//   - el naufrago se recoge nadando a su lado o amarizando cerca, no de lejos
//     ni volando; se cuenta a bordo y se cobra en ciudad;
//   - el pecio da botin sembrado (el mismo punto, lo mismo) y termina cuando
//     se registra entero;
//   - caducan a su plazo.
const Cities = require('../planet_cities');
const Mar = require('../mar');
const S = require('../salvamento');
const Reputacion = require('../reputacion');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle !== '' ? '   ' + detalle : ''}`);
}
function azarCon(semilla) {
    let s = semilla >>> 0;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}
const dir = (o) => [o.nx, o.ny, o.nz];
const monta = (p) => { const pl = Object.assign({ systemId: 'Jita' }, p); pl.cities = Cities.generateCities(pl); return pl; };

const jita = monta({ id: 'planet_jita_1', name: 'Jita Prime I', radius: 7000, terrainSeed: 3.7, seaLevel: 0.30, planetType: 'terrestrial' });
const rens = monta({ id: 'planet_rens_1', name: 'Rens VI', radius: 7000, terrainSeed: 19.4, seaLevel: 0.35, planetType: 'terrestrial' });
const kaisu = monta({ id: 'planet_jita_2', name: 'Kaisu', radius: 7000, terrainSeed: 1005.4, seaLevel: 0.0, planetType: 'canyon' });
const aura = monta({ id: 'planet_aura_1', name: 'Aura IV', radius: 7000, terrainSeed: 11.9, seaLevel: 0.14, planetType: 'volcanic' });

console.log('--- Nacen');
for (const pl of [jita, rens]) {
    for (const tipo of S.NOMBRES.filter((n) => S.TIPOS[n].medio === 'mar')) {
        const inc = S.nace(pl, tipo, 0, azarCon(pl.terrainSeed * 10 + tipo.length));
        comprueba(`${pl.name}: nace un ${tipo}`, !!inc, inc ? inc.texto : '');
        if (!inc) continue;
        const [a, b] = S.TIPOS[tipo].prof;
        comprueba(`  a su profundidad`, inc.profundidad >= a && inc.profundidad <= b, inc.profundidad + ' m');
        comprueba(`  con sus ${S.TIPOS[tipo].elementos} elementos en el agua`, inc.elementos.length === S.TIPOS[tipo].elementos
            && inc.elementos.every((e) => Mar.esMar(pl, dir(e))));
    }
}
for (const pl of [kaisu, aura]) {
    comprueba(`${pl.name}: sin agua, nada del mar`, S.NOMBRES.filter((t) => S.TIPOS[t].medio === 'mar').every((t) => S.nace(pl, t, 0) === null));
}

console.log('--- El naufragio');
{
    const inc = S.pon(S.nace(jita, 'naufragio', 0, azarCon(5)));
    const ship = { credits: 0 };
    const e0 = inc.elementos[0];
    const actor = (d, extra) => Object.assign({ dir: d, sobreMar: 0.5, aPie: true, amarizada: false }, extra);
    comprueba('de lejos no', S.accion(jita, inc, 0, ship, actor(dir(inc.elementos[1]).map((v, i) => v + (i === 0 ? 0.01 : 0)))).ok === false);
    comprueba('volando por encima no', S.accion(jita, inc, 0, ship, actor(dir(e0), { sobreMar: 20 })).ok === false);
    const r = S.accion(jita, inc, 0, ship, actor(dir(e0)));
    comprueba('nadando a su lado si', r.ok && ship.rescatados === 1, JSON.stringify(r));
    comprueba('y no dos veces', S.accion(jita, inc, 0, ship, actor(dir(e0))).motivo === 'ya_hecho');
    // Desde la nave amarizada, a unos metros.
    const r2 = S.accion(jita, inc, 1, ship, actor(dir(inc.elementos[1]), { aPie: false, amarizada: true }));
    comprueba('amarizando al lado se le lanza un cabo', r2.ok && ship.rescatados === 2);
    const r3 = S.accion(jita, inc, 2, ship, actor(dir(inc.elementos[2])));
    comprueba('con el ultimo, el incidente termina', r3.ok && r3.terminado && !S.deLPlaneta(jita.id).includes(inc));
    const pago = S.cobraRescate(ship, Reputacion);
    comprueba('en ciudad se cobran', pago && pago.n === 3 && ship.credits === 3 * S.RECOMPENSA_NAUFRAGO && ship.rescatados === 0,
        JSON.stringify(pago));
    comprueba('y suben la reputacion', ship.reputacion.general > 10, ship.reputacion.general);
    comprueba('sin nadie a bordo no se cobra nada', S.cobraRescate(ship, Reputacion) === null);
    const lleno = { rescatados: S.MAX_A_BORDO };
    const otro = S.pon(S.nace(jita, 'naufragio', 0, azarCon(6)));
    comprueba('con la nave llena no caben mas', S.accion(jita, otro, 0, lleno, actor(dir(otro.elementos[0]))).motivo === 'a_bordo_lleno');
}

console.log('--- El pecio');
{
    const inc = S.nace(rens, 'pecio', 0, azarCon(9));
    const copia = JSON.parse(JSON.stringify(inc));
    S.pon(inc);
    const r = S.accion(rens, inc, 1, {}, { dir: dir(inc.elementos[1]), sobreMar: 0.3, aPie: true });
    comprueba('registrar un punto da botin', r.ok && r.botin.length > 0, JSON.stringify(r.botin));
    const r2 = S.accion(rens, copia, 1, {}, { dir: dir(copia.elementos[1]), sobreMar: 0.3, aPie: true });
    comprueba('el mismo punto da siempre lo mismo', JSON.stringify(r.botin) === JSON.stringify(r2.botin));
    comprueba('desde la nave no se registra', S.accion(rens, inc, 0, {}, { dir: dir(inc.elementos[0]), sobreMar: 3, aPie: false, amarizada: true }).ok === false);
}

console.log('--- El alijo');
{
    const inc = S.pon(S.nace(jita, 'alijo', 0, azarCon(11)));
    comprueba('va oculto al cliente', S.paraCliente(inc).oculto === true);
    const r = S.accion(jita, inc, 0, {}, { dir: dir(inc.elementos[0]), sobreMar: 0.3, aPie: true });
    comprueba('da celulas de combustible', r.ok && r.botin.some((b) => b.id === 'celula_combustible' && b.n >= 2), JSON.stringify(r.botin));
}

console.log('--- El tick');
{
    for (const lista of S._estado().values()) lista.length = 0;
    let nuevos = 0;
    for (let i = 0; i < 20; i++) nuevos += S.tick([jita, rens, kaisu, aura], 1000, azarCon(i + 1)).nuevos.length;
    const delMar = (pl) => S.deLPlaneta(pl.id).filter((x) => x.medio === 'mar');
    const deTierra = (pl) => S.deLPlaneta(pl.id).filter((x) => x.medio === 'tierra');
    comprueba('los del mar, solo en los planetas con mar', nuevos > 0 && delMar(kaisu).length === 0 && delMar(aura).length === 0);
    comprueba('en el mar uno por planeta, en tierra hasta su tope', [jita, rens, kaisu, aura].every((pl) => delMar(pl).length <= 1
        && deTierra(pl).length <= S.MAX_TIERRA_POR_PLANETA));
    comprueba('en tierra varios a la vez', [jita, rens, kaisu, aura].some((pl) => deTierra(pl).length > 1),
        [jita, rens, kaisu, aura].map((pl) => deTierra(pl).length).join(' / '));
    comprueba('los de tierra, tambien en los secos', [kaisu, aura].some((pl) => deTierra(pl).length >= 1));
    const r = S.tick([], 1000 + 2 * 60 * 60 * 1000);
    comprueba('y caducan a su plazo', r.caducados.length === nuevos && S.deLPlaneta(jita.id).length === 0, r.caducados.length);
}

console.log('--- En tierra: restos y zulo');
for (const pl of [jita, rens, kaisu]) {
    for (const tipo of ['restos', 'zulo']) {
        const inc = S.nace(pl, tipo, 0, azarCon(pl.terrainSeed * 7 + tipo.length));
        comprueba(`${pl.name}: nace un ${tipo}`, !!inc, inc ? inc.texto : '');
        if (!inc) continue;
        comprueba('  en tierra firme, con sus elementos', inc.elementos.length === S.TIPOS[tipo].elementos
            && [dir(inc), ...inc.elementos.map(dir)].every((d) => S.esTierra(pl, d)));
        let cerca = Infinity;
        for (const c of pl.cities) cerca = Math.min(cerca, S.arco(dir(inc), [c.nx, c.ny, c.nz], pl.radius));
        comprueba('  lejos de la ciudad, pero no demasiado', cerca >= S.TIPOS[tipo].ciudad[0] - 1
            && cerca <= S.TIPOS[tipo].ciudad[1] + 600, Math.round(cerca) + ' m');
        comprueba('  oculto si es el zulo', S.paraCliente(inc).oculto === (tipo === 'zulo'));
    }
}
{
    for (const lista of S._estado().values()) lista.length = 0;
    const inc = S.pon(S.nace(rens, 'restos', 0, azarCon(5)));
    const e = inc.elementos[0];
    const ship = { credits: 0 };
    const a = (dist, speeder, aPie = true) => {
        const [u] = (() => { const d = dir(e); const sem = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
            return [Mar.norm(Mar.cruz(sem, d))]; })();
        const d = dir(e);
        const p = Mar.norm([d[0] + u[0] * dist / rens.radius, d[1] + u[1] * dist / rens.radius, d[2] + u[2] * dist / rens.radius]);
        return { dir: p, sobreMar: 500, aPie, amarizada: false, speeder };
    };
    comprueba('restos: desde la nave, no', !S.accion(rens, inc, 0, ship, a(1, false, false)).ok);
    comprueba('restos: a pie y lejos, no', !S.accion(rens, inc, 0, ship, a(6.5, false)).ok);
    const r = S.accion(rens, inc, 0, ship, a(6.5, true));
    comprueba('restos: en speeder a 6,5 m, si (y sin mirar la lamina)', r.ok && r.botin && r.botin.length > 0, JSON.stringify(r));
}

console.log('--- En tierra, por todo el planeta: pueblos y ruinas');
{
    // Un planeta del tamaño de los de ahora (70-100 km), con sus pueblos y
    // sus ruinas, montado igual que en server.js.
    const Puestos = require('../puestos');
    const grande = monta({ id: 'planet_grande_1', name: 'Grande I', radius: 85000, terrainSeed: 21.3, seaLevel: 0.30, planetType: 'terrestrial' });
    grande.pois = Cities.generatePOIs(grande);
    grande.puestos = Puestos.generaPuestos(grande, grande.cities, Cities.generateDeposits(grande), grande.pois);
    comprueba('el planeta tiene pueblos y ruinas', grande.puestos.length >= 5 && grande.pois.length >= 2,
        grande.puestos.length + ' pueblos, ' + grande.pois.length + ' ruinas');
    const anclas = { ciudad: 0, pueblo: 0, ruina: 0 };
    const lejosCiudad = [];
    let validos = 0, total = 0, apartados = true;
    for (let i = 0; i < 60; i++) {
        const tipo = ['restos', 'zulo', 'carguero'][i % 3];
        const inc = S.nace(grande, tipo, 0, azarCon(Math.imul(1000 + i, 2654435761)));
        total++;
        if (!inc) continue;
        validos++;
        anclas[inc.ancla.tipo]++;
        let c = Infinity;
        for (const k of grande.cities) c = Math.min(c, S.arco(dir(inc), [k.nx, k.ny, k.nz], grande.radius));
        lejosCiudad.push(c);
        for (const p of grande.puestos) {
            if (S.arco(dir(inc), [p.nx, p.ny, p.nz], grande.radius) < (p.plataformaRadio || 80) + 300) apartados = false;
        }
        if (i < 3 || (inc.ancla.tipo === 'ruina' && anclas.ruina === 1)) console.log('       ' + inc.texto);
    }
    comprueba('casi siempre encuentra sitio', validos >= total * 0.9, validos + ' de ' + total);
    comprueba('se cuelgan de pueblos, no solo de la ciudad', anclas.pueblo > anclas.ciudad, JSON.stringify(anclas));
    // Desde el 19/10/2026 las ruinas caen en tierra firme y fuera de los polos
    // (generatePOIs): todas sirven de ancla y el zulo se esconde en ellas.
    comprueba('las ruinas en tierra, fuera de los polos', grande.pois.every((r) => Math.abs(r.ny) <= 0.75 && S.esTierra(grande, [r.nx, r.ny, r.nz])),
        grande.pois.map((r) => r.ny.toFixed(2)).join(' '));
    comprueba('  y todas sirven de ancla', S.anclasDe(grande, 'zulo').filter((a) => a.ancla === 'ruina').length === grande.pois.length && anclas.ruina > 0,
        JSON.stringify(anclas));
    lejosCiudad.sort((a, b) => a - b);
    comprueba('repartidos lejos de la ciudad (la mitad a mas de 10 km)', lejosCiudad[Math.floor(lejosCiudad.length / 2)] > 10000,
        'mediana ' + Math.round(lejosCiudad[Math.floor(lejosCiudad.length / 2)] / 1000) + ' km, el mas lejano ' + Math.round(lejosCiudad[lejosCiudad.length - 1] / 1000) + ' km');
    comprueba('nunca encima de un pueblo', apartados);

    // En uno seco (semilla de Kaisu), el zulo tambien se esconde en sus ruinas.
    const seco = monta({ id: 'planet_seco_1', name: 'Seco II', radius: 85000, terrainSeed: 1005.4, seaLevel: 0.0, planetType: 'canyon' });
    seco.pois = Cities.generatePOIs(seco);
    seco.puestos = Puestos.generaPuestos(seco, seco.cities, Cities.generateDeposits(seco), seco.pois);
    const ruinas = [];
    for (let i = 0; i < 40; i++) {
        const z = S.nace(seco, 'zulo', 0, azarCon(Math.imul(3000 + i, 2654435761)));
        if (z && z.ancla.tipo === 'ruina') ruinas.push(z);
    }
    comprueba('el zulo a veces entre ruinas (si hay ruinas en tierra)', ruinas.length > 0, ruinas.length + ' de 40');
    if (ruinas.length) {
        const z = ruinas[0];
        const r = seco.pois.find((p) => z.texto.includes(p.name.replace(/^[^\p{L}\p{N}]+/u, '').trim()));
        const dr = r ? S.arco(dir(z), Mar.norm([r.nx, r.ny, r.nz]), seco.radius) : -1;
        comprueba('  dentro de las ruinas, y la noticia las nombra', !!r && dr >= S.TIPOS.zulo.ruina[0] - 1 && dr <= S.TIPOS.zulo.ruina[1] + 250, Math.round(dr) + ' m: ' + z.texto);
    }

    // El director: el planeta y la causa los pone el, el ancla sigue al azar.
    const inc = S.nace(grande, 'restos', 0, azarCon(77), { motivo: 'La batalla sobre X ha tenido una baja.', campana: 'dir_x' });
    comprueba('con causa, la causa va tras el icono', !!inc && /^\S+ La batalla sobre X ha tenido una baja\. Una nave se ha estrellado/u.test(inc.texto),
        inc ? inc.texto : '');
    comprueba('y lleva su campaña', inc && inc.campana === 'dir_x');
    const c = grande.cities[0];
    const cerca = S.nace(grande, 'carguero', 0, azarCon(78), { cerca: { nx: c.nx, ny: c.ny, nz: c.nz } });
    const dc = cerca ? S.arco(dir(cerca), [c.nx, c.ny, c.nz], grande.radius) : -1;
    comprueba('con `cerca`, junto al sitio que se le pide', !!cerca && dc <= S.TIPOS.carguero.pueblo[1] + 600, Math.round(dc) + ' m');

    // Los del director no cuentan para el tope del tick.
    for (const lista of S._estado().values()) lista.length = 0;
    S.pon(Object.assign(S.nace(grande, 'restos', 0, azarCon(90)), { campana: 'dir_y' }));
    for (let i = 0; i < 40; i++) S.tick([grande], 1000, azarCon(500 + i));
    const enTierra = S.deLPlaneta(grande.id).filter((x) => x.medio === 'tierra');
    comprueba('el tope no cuenta los del director', enTierra.filter((x) => !x.campana).length === S.MAX_TIERRA_POR_PLANETA
        && enTierra.length === S.MAX_TIERRA_POR_PLANETA + 1, enTierra.length + ' en tierra');
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
