/**
 * ÁRBITRO ADVERSARIAL DE LOS VIAJEROS (economía y confort)
 *
 *     node server/tests/arbitro_viajeros.js
 *     VERBOSO=1 node server/tests/arbitro_viajeros.js     (cada viaje, uno a uno)
 *
 * No comprueba que el código haga lo que dice (eso es tests/viajeros.js):
 * intenta ROMPER el diseño. Juega cientos de viajes con el módulo de verdad
 * (viajeros.js: aceptar, embarcar, las G de cada subpaso, la curvatura, el
 * aterrizaje y la liquidación) y con varias maneras de pilotar y de abusar,
 * y falla si alguna sale mejor de lo que debe.
 *
 * ECONOMÍA. Créditos netos por minuto real (pago + fianza devuelta − fianza −
 * tasa), con este modelo de tiempo, que es una suposición y se dice:
 *   - viajeros: 90 s de terminal, caminar, subir y despegar, más el vuelo, más
 *     30 s de aterrizar; el vuelo a mano a ~200 m/s, o con curvatura 60 s de
 *     subir y bajar más el tramo a ~5,4 km/s (441 km en 81 s, planetas-grandes);
 *   - carga: lo mismo más 150 s de cargar y descargar las cajas a mano; pago
 *     con la fórmula de contratos.js para un encargo menor de 600 kg con los
 *     bonos de rápida, intacta y amarrada (+16 %).
 * Falla si: los tramos cortos rinden más por minuto que los medios; aceptar y
 * abandonar no pierde; llenar la nave de tranquilos rinde más que llevar lo que
 * sale; los viajeros (bien hechos) salen de ±25 % de la carga por minuto.
 *
 * CONFORT. Perfiles de vuelo sintéticos: suave, con cuidado y con viento
 * (rachas), temerario (giros de 2-3 g, aterrizaje duro) y "con curvatura".
 * Falla si: el miedoso no es el que más sufre; al apurado no le conviene la
 * curvatura; el vuelo con cuidado y viento queda por debajo de 3,5 estrellas
 * de media (frustrante); el temerario saca más de 2,5 (no castiga); con el
 * anuncio bien usado no se nota mejora.
 */
const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_arbitro_viajeros_'));
const V = require('../viajeros');
const Ajustes = require('../ajustes');
const Contratos = require('../contratos');

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log(`  ${c ? 'OK ' : 'MAL'}  ${n}   ${d}`); };
const VERBOSO = !!process.env.VERBOSO;

// Azar con semilla: el árbitro da siempre lo mismo.
let semilla = 12345;
const rnd = () => { semilla = (semilla * 1664525 + 1013904223) >>> 0; return semilla / 4294967296; };
Math.random = rnd;
const gauss = () => { let s = 0; for (let k = 0; k < 6; k++) s += rnd(); return (s - 3) / 1.0; };

// Un planeta de 80 km con pueblos a distancias variadas desde A y una maravilla.
const R = 80000;
function dir(km, az) {
    const a = km * 1000 / R; const b = az * Math.PI / 180;
    return { nx: Math.sin(a) * Math.cos(b), ny: Math.cos(a), nz: Math.sin(a) * Math.sin(b) };
}
const planeta = { id: 'p1', radius: R, maravillas: [Object.assign({ id: 'm', nombre: 'El Arco', tipo: 'arco', radio: 400 }, dir(35, 0))] };
const pueblo = (id, km, az) => ({ puesto: Object.assign({ id, nombre: id, empresaId: '' }, dir(km, az)), planeta });
const puestos = [pueblo('A', 0, 0), pueblo('C18', 18, 40), pueblo('C22', 22, 200), pueblo('M60', 60, 0), pueblo('M75', 75, 120),
    pueblo('M50', 50, 260), pueblo('L130', 130, 80)];
const mundo = { puestos };
const origen = puestos[0];

// ------------------------------------------------------------ perfiles de vuelo (muestras del IFCS, 10 por tick)
const PERFILES = {
    suave: () => ({ ade: 0.05 * gauss(), lat: 0.08 * gauss(), ver: 1 + 0.06 * gauss() }),
    // Con cuidado, pero con viento: rachas que dan picos de 0,5-0,9 g de vez en cuando.
    cuidadoso_viento: () => {
        const racha = rnd() < 0.004 ? 0.5 + rnd() * 0.4 : 0;
        return { ade: 0.12 * gauss(), lat: 0.18 * gauss() + (rnd() < 0.5 ? racha : -racha) * 0.5, ver: 1 + 0.15 * gauss() + racha };
    },
    // Rapido y brusco: va bien casi todo el rato, pero cada 15 s mete un giro de 1,2 g de 3 s.
    brusco: (t) => (t % 15 >= 12
        ? { ade: 0.2 * gauss(), lat: 1.2 + 0.2 * gauss(), ver: 1 + 0.4 * Math.abs(gauss()) }
        : { ade: 0.12 * gauss(), lat: 0.18 * gauss(), ver: 1 + 0.12 * gauss() }),
    temerario: (t) => {
        const fase = Math.floor(t / 4) % 3;   // giros fuertes a ratos
        return { ade: 0.4 * gauss(), lat: fase === 0 ? 2.2 + 0.4 * gauss() : 0.3 * gauss(), ver: 1 + (fase === 1 ? 1.8 : 0.3) * Math.abs(gauss()) };
    },
};
const ATERRIZAJE = { suave: 0.5, cuidadoso_viento: 1.2, brusco: 1.6, temerario: 3.6 };

/**
 * Un viaje entero con el módulo de verdad: acepta, embarca, vuela `perfil`
 * (a mano o con curvatura), aterriza y baja. Devuelve { neto, minutos, recibo }.
 */
let n = 0;
function viaje(o, perfil, { curvatura = false, anuncio = false, maravilla = false, clase = 'banco', token = 'tk' + (n++) } = {}) {
    const ship = { token, name: token, credits: 1e6 };
    V._ponOferta('A', o);
    const r = V.acepta(o.id, ship, { plazas: 16 });
    if (!r.ok) throw new Error('no acepta: ' + r.motivo);
    const antes = 1e6;
    V.sumaTiempo(token, 90);
    V.embarca(token, 'A');
    // La plaza (fase 2): banco, butaca o butaca acolchada.
    for (const v of V.activo(o.id).viajeros) v.clase = clase;
    // Con turista, el rodeo por la maravilla: 20 s mas, y 15 s bajo y despacio a su lado.
    const rodeo = maravilla && !curvatura ? 20 : 0;
    const vueloS = (curvatura ? 60 + o.km / 5.4 : o.km * 1000 / 200) + rodeo;
    if (curvatura) V.curvatura(token);
    const pasos = Math.round(vueloS * 10);
    for (let k = 0; k < pasos; k++) {
        const t = k / 10;
        // A mitad de la curvatura no hay G (no pasa por el IFCS): solo el subir y el bajar.
        const enCurva = curvatura && t > 30 && t < vueloS - 30;
        if (!enCurva) {
            // El anuncio "bien usado": justo antes de los tramos con golpes.
            if (anuncio && perfil === 'brusco' && t % 15 >= 10 && t % 15 < 10.1) V.anuncia(token, k * 100);
            const ms = [];
            for (let j = 0; j < 10; j++) ms.push(PERFILES[perfil](t + j * 0.01));
            V.paso(token, ms, 0.01);
        }
        if (k % 10 === 0) {
            const mirando = rodeo > 0 && t >= vueloS / 2 && t < vueloS / 2 + 15;
            V.tick(token, { volando: true, warp: enCurva, alt: 400, vel: enCurva ? 5400 : (mirando ? 100 : 200), cerca: () => mirando }, 1, null, k * 100);
            V.sumaTiempo(token, 1);
        }
    }
    V.aterrizaje(token, ATERRIZAJE[perfil]);
    V.sumaTiempo(token, 30);
    const fin = V.desembarca(token, o.destino, ship);
    const rec = fin.liquidados[0].recibo;
    const minutos = (90 + vueloS + 30) / 60;
    if (VERBOSO) console.log(`      ${o.km} km ${perfil}${curvatura ? ' +curva' : ''}: ${rec.resenas.map((x) => `${x.tipo[0]}${x.estrellas}`).join(' ')} → ${Math.round(ship.credits - antes)} cr`);
    return { neto: ship.credits - antes, minutos, recibo: rec };
}

/** Una oferta de verdad (el generador del tablón) hacia `destinoId`; con `tipos`, esos viajeros. */
function oferta(destinoId, tipos = null) {
    for (let k = 0; k < 400; k++) {
        const o = V._nuevaOferta(mundo, origen, rnd, 1e9 + (n++) * 3.7e6);
        if (!o || o.destino !== destinoId) continue;
        if (tipos) {
            o.viajeros = tipos.map((tipo, i) => ({ nombre: 'X' + i, tipo, kg: 95,
                pago: tipo === 'tolerante' ? Math.round(V.pagoDe(o.km) * Ajustes.valor('viajeros_tarifa_tranquilo')) : V.pagoDe(o.km),
                plazoV: tipo === 'apurado' ? Math.round(o.plazoS * Ajustes.valor('viajeros_plazo_apurado')) : o.plazoS }));
            o.pagoBase = o.viajeros.reduce((t, v) => t + v.pago, 0);
        }
        return o;
    }
    throw new Error('sin oferta a ' + destinoId);
}

const media = (l) => l.reduce((a, b) => a + b, 0) / Math.max(1, l.length);
const porMin = (l) => media(l.map((x) => x.neto / x.minutos));

// ------------------------------------------------------------ confort
console.log('--- Confort: quién sufre qué ---');
const mezcla = ['apurado', 'miedoso', 'turista', 'tolerante'];
const resultados = {};
for (const perfil of Object.keys(PERFILES)) {
    const est = { apurado: [], miedoso: [], turista: [], tolerante: [] };
    const conf = { apurado: [], miedoso: [], turista: [], tolerante: [] };
    for (let k = 0; k < 6; k++) {
        const r = viaje(oferta('M60', mezcla), perfil);
        for (const x of r.recibo.resenas) { est[x.tipo].push(x.estrellas); conf[x.tipo].push(x.confort); }
    }
    resultados[perfil] = { est, conf };
    console.log(`     ${perfil.padEnd(17)} confort ${mezcla.map((t) => `${t} ${media(conf[t]).toFixed(0)}`).join(' · ')}   estrellas ${media(Object.values(est).flat()).toFixed(2)}`);
}
for (const perfil of ['cuidadoso_viento', 'brusco', 'temerario']) {
    const c = resultados[perfil].conf;
    comprueba(`${perfil}: el miedoso es el que más sufre`, mezcla.every((t) => t === 'miedoso' || media(c.miedoso) <= media(c[t])),
        mezcla.map((t) => `${t} ${media(c[t]).toFixed(0)}`).join(', '));
}
const estCuid = media(Object.values(resultados.cuidadoso_viento.est).flat());
comprueba('con cuidado y viento no es frustrante (≥ 3,5 estrellas de media)', estCuid >= 3.5, estCuid.toFixed(2));
const estTem = media(Object.values(resultados.temerario.est).flat());
comprueba('el temerario no sale bien parado (≤ 2,5 estrellas)', estTem <= 2.5, estTem.toFixed(2));
const cb = resultados.brusco.conf;
comprueba('rápido y brusco: el apurado lo aguanta, el miedoso no', media(cb.apurado) >= 60 && media(cb.miedoso) <= 50,
    `apurado ${media(cb.apurado).toFixed(0)} · miedoso ${media(cb.miedoso).toFixed(0)}`);
comprueba('suave saca más que con viento, y este más que temerario',
    media(Object.values(resultados.suave.est).flat()) >= estCuid && estCuid > estTem);

console.log('--- El apurado, el miedoso y la curvatura ---');
const apManual = viaje(oferta('M60', ['apurado']), 'cuidadoso_viento');
const apCurva = viaje(oferta('M60', ['apurado']), 'cuidadoso_viento', { curvatura: true });
comprueba('al apurado le conviene la curvatura', apCurva.neto > apManual.neto && apCurva.recibo.resenas[0].deseo === true,
    `a mano ${Math.round(apManual.neto)} cr (${apManual.recibo.resenas[0].deseo ? 'llega' : 'tarde para él'}) · curvatura ${Math.round(apCurva.neto)} cr`);
const miManual = viaje(oferta('M60', ['miedoso']), 'suave');
const miCurva = viaje(oferta('M60', ['miedoso']), 'suave', { curvatura: true });
comprueba('al miedoso no: con curvatura cobra menos por minuto que la diferencia de tiempo justifica... o pierde su deseo',
    miCurva.recibo.resenas[0].confort < miManual.recibo.resenas[0].confort && miCurva.recibo.resenas[0].deseo !== true || miCurva.neto < miManual.neto,
    `a mano ${Math.round(miManual.neto)} cr, confort ${miManual.recibo.resenas[0].confort} · curvatura ${Math.round(miCurva.neto)} cr, confort ${miCurva.recibo.resenas[0].confort}`);
const choque = ['apurado', 'miedoso'];
const chM = viaje(oferta('M60', choque), 'suave');
const chC = viaje(oferta('M60', choque), 'suave', { curvatura: true });
comprueba('apurado + miedoso: ninguna de las dos maneras los contenta a los dos', !chM.recibo.resenas.every((x) => x.deseo) && !chC.recibo.resenas.every((x) => x.deseo),
    `a mano ${chM.recibo.resenas.map((x) => x.tipo + (x.deseo ? '✓' : '✗')).join(' ')} · curvatura ${chC.recibo.resenas.map((x) => x.tipo + (x.deseo ? '✓' : '✗')).join(' ')}`);

console.log('--- Cada mezcla tiene su mejor manera (por minuto) ---');
// Si la curvatura ganara siempre, "lento y cómodo" no sería nunca una decisión.
const mejor = {};
for (const tipo of mezcla) {
    const o1 = oferta('M60', [tipo, tipo]);
    const o2 = JSON.parse(JSON.stringify(o1)); o2.id += 'b';
    const mano = viaje(o1, 'cuidadoso_viento', { maravilla: tipo === 'turista' });
    const curva = viaje(o2, 'cuidadoso_viento', { curvatura: true });
    mejor[tipo] = { mano: mano.neto / mano.minutos, curva: curva.neto / curva.minutos };
    console.log(`     ${tipo.padEnd(10)} a mano ${mejor[tipo].mano.toFixed(0)}/min · curvatura ${mejor[tipo].curva.toFixed(0)}/min`);
}
comprueba('con apurados, la curvatura', mejor.apurado.curva > mejor.apurado.mano);
comprueba('con miedosos, a mano', mejor.miedoso.mano > mejor.miedoso.curva);
comprueba('con turistas, a mano y por la maravilla', mejor.turista.mano > mejor.turista.curva);

console.log('--- El anuncio ---');
const sinA = viaje(oferta('M60', ['apurado', 'tolerante']), 'brusco');
const conA = viaje(oferta('M60', ['apurado', 'tolerante']), 'brusco', { anuncio: true });
comprueba('anunciar antes de los golpes se nota', media(conA.recibo.resenas.map((x) => x.confort)) > media(sinA.recibo.resenas.map((x) => x.confort)),
    `sin anuncio ${media(sinA.recibo.resenas.map((x) => x.confort)).toFixed(0)} · con anuncio ${media(conA.recibo.resenas.map((x) => x.confort)).toFixed(0)}`);

// ------------------------------------------------------------ economia
console.log('--- Economía (créditos netos por minuto) ---');
const bien = (dest) => viaje(oferta(dest), 'cuidadoso_viento', { curvatura: true });
const cortos = [];
const medios = [];
for (let k = 0; k < 12; k++) { cortos.push(bien(k % 2 ? 'C18' : 'C22')); medios.push(bien(['M60', 'M75', 'M50'][k % 3])); }
const largos = [];
for (let k = 0; k < 4; k++) largos.push(bien('L130'));
console.log(`     cortos ${porMin(cortos).toFixed(0)}/min · medios ${porMin(medios).toFixed(0)}/min · largos ${porMin(largos).toFixed(0)}/min`);
comprueba('los tramos cortos rinden menos por minuto que los medios', porMin(cortos) < porMin(medios) * 0.75,
    `${porMin(cortos).toFixed(0)} frente a ${porMin(medios).toFixed(0)}`);

// Llenar la nave de tranquilos (lo fácil) frente a llevar lo que sale.
const faciles = [];
for (let k = 0; k < 8; k++) faciles.push(viaje(oferta('M60', ['tolerante', 'tolerante', 'tolerante', 'tolerante']), 'cuidadoso_viento', { curvatura: true }));
const reales = [];
for (let k = 0; k < 8; k++) {
    const o = oferta('M60');
    // Lo que sale, pero con 4 viajeros para comparar a igual ocupación.
    while (o.viajeros.length < 4) o.viajeros.push(Object.assign({}, o.viajeros[0], { nombre: 'Extra' + o.viajeros.length }));
    o.pagoBase = o.viajeros.reduce((s, v) => s + v.pago, 0);
    // El piloto elige como volarlo: a mano o con curvatura, lo que mejor le salga a esa mezcla.
    const copia = JSON.parse(JSON.stringify(o));
    copia.id = o.id + 'b';
    const a = viaje(o, 'cuidadoso_viento', { maravilla: o.viajeros.some((v) => v.tipo === 'turista') });
    const b = viaje(copia, 'cuidadoso_viento', { curvatura: true });
    reales.push(a.neto / a.minutos > b.neto / b.minutos ? a : b);
}
comprueba('cuatro tranquilos no rinden más que lo que sale (los deseos pagan)', porMin(faciles) <= porMin(reales) * 1.05,
    `tranquilos ${porMin(faciles).toFixed(0)} · mezcla ${porMin(reales).toFixed(0)}`);

// Aceptar y abandonar: tapar el tablón tiene que costar.
const o = oferta('M60');
const s = { token: 'abandona', name: 'x', credits: 1e6 };
V._ponOferta('A', o);
V.acepta(o.id, s, { plazas: 16 });
V.abandona(o.id, s);
comprueba('aceptar y abandonar pierde dinero', s.credits < 1e6, `${Math.round(s.credits - 1e6)} cr`);

// Frente a la carga: un encargo menor de 600 kg con buenos bonos, mismas distancias.
const cargaPorMin = media(medios.map((x) => {
    const km = x.recibo.km;
    const pago = (250 + 600 * (0.35 + km * 0.11) * Contratos.TARIFA.normal) * 1.16;
    const min = (90 + 150 + 60 + km / 5.4 + 30) / 60;
    return pago / min;
}));
const ratio = porMin(medios) / cargaPorMin;
comprueba('los viajeros rinden como la carga (±25 %)', ratio >= 0.75 && ratio <= 1.25,
    `viajeros ${porMin(medios).toFixed(0)}/min · carga ${cargaPorMin.toFixed(0)}/min · ×${ratio.toFixed(2)}`);

// ------------------------------------------------------------ los asientos (fase 2)
console.log('--- La clase del asiento ---');
// Una butaca mejor amortigua las G y la acolchada paga mas: que valga la pena
// comprarlas, pero que no cambien la decision de fondo (curvatura o a mano).
const Deco = require('../decoracion');
const porClase = { banco: {}, butaca: {}, acolchada: {} };
const clon = (o, k) => Object.assign(JSON.parse(JSON.stringify(o)), { id: o.id + k });
for (const tipo of ['apurado', 'miedoso', 'turista']) {
    // La MISMA oferta en las tres clases: que solo cambie el asiento.
    const base = oferta('M60', [tipo, tipo]);
    for (const clase of ['banco', 'butaca', 'acolchada']) {
        const mano = viaje(clon(base, clase + 'm'), 'cuidadoso_viento', { maravilla: tipo === 'turista', clase });
        const curva = viaje(clon(base, clase + 'c'), 'cuidadoso_viento', { curvatura: true, clase });
        const brusco = viaje(clon(base, clase + 'b'), 'brusco', { clase });
        porClase[clase][tipo] = { mano: mano.neto / mano.minutos, curva: curva.neto / curva.minutos, neto: mano.neto,
            confortBrusco: media(brusco.recibo.resenas.map((x) => x.confort)), netoBrusco: brusco.neto };
    }
}
for (const clase of ['banco', 'butaca', 'acolchada']) {
    const c = porClase[clase];
    console.log(`     ${clase.padEnd(10)} miedoso a mano ${c.miedoso.mano.toFixed(0)}/min · curvatura ${c.miedoso.curva.toFixed(0)}/min · `
        + `turista ${c.turista.mano.toFixed(0)} / ${c.turista.curva.toFixed(0)} · apurado ${c.apurado.mano.toFixed(0)} / ${c.apurado.curva.toFixed(0)}`
        + ` · apurado volando brusco: confort ${c.apurado.confortBrusco.toFixed(0)}`);
    comprueba(`${clase}: con miedosos y turistas sigue siendo mejor a mano`, c.miedoso.mano > c.miedoso.curva && c.turista.mano > c.turista.curva);
    comprueba(`${clase}: con apurados, la curvatura`, c.apurado.curva > c.apurado.mano);
}
// (Con el apurado: volando brusco el miedoso acaba en 0 en cualquier asiento.)
comprueba('volando brusco, la butaca cuida más que el banco, y la acolchada más que la butaca',
    porClase.banco.apurado.confortBrusco < porClase.butaca.apurado.confortBrusco
    && porClase.butaca.apurado.confortBrusco < porClase.acolchada.apurado.confortBrusco,
    ['banco', 'butaca', 'acolchada'].map((k) => porClase[k].apurado.confortBrusco.toFixed(1)).join(' · '));
// Lo que gana cada asiento por viajero y viaje frente al banco, y en cuantos
// viajes se paga (el banco cuenta media pieza por plaza).
const mitadBanco = Deco.deCatalogo('ps_banco_pasaje').precio / 2;
for (const [clase, id, como] of [['acolchada', 'ps_butaca_acolchada', 'neto'], ['butaca', 'ps_butaca', 'netoBrusco']]) {
    const extra = media(['apurado', 'miedoso', 'turista'].map((t) => (porClase[clase][t][como] - porClase.banco[t][como]) / 2));
    const viajes = (Deco.deCatalogo(id).precio - mitadBanco) / Math.max(1, extra);
    console.log(`     ${clase}: +${extra.toFixed(0)} cr por viajero y viaje (${como === 'neto' ? 'volando con cuidado' : 'volando brusco'}): se paga en ${viajes.toFixed(1)} viajes`);
    if (clase === 'acolchada') {
        comprueba('la butaca acolchada se paga sola, pero no en dos viajes (entre 4 y 40)', viajes >= 4 && viajes <= 40, `${viajes.toFixed(1)} viajes`);
    } else {
        comprueba('la butaca se paga si se vuela con prisa (en menos de 40 viajes)', viajes <= 40, `${viajes.toFixed(1)} viajes`);
    }
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
