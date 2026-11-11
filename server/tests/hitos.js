/**
 * LOS HITOS (server/hitos.js): reparto, sitio, determinismo, variedad y coste.
 *
 *     node server/tests/hitos.js
 *
 * En tres planetas de familias distintas (templado/arido/helado... los que haya cerca del inicio),
 * montados como en server.js (ciudades, pueblos, ruinas):
 *   - la rejilla: clave -> direccion -> clave vuelve a la misma celda;
 *   - densidad: hitos por cada 100 km2 de tierra (una muestra de celdas al azar);
 *   - ninguno en el mar, en ladera fuerte, ni cerca de ciudad, pueblo o ruina;
 *   - determinista: dos calculos desde cero dan lo mismo (tipo, nombre, plano);
 *   - variedad: tipos distintos y planos distintos en los 100 primeros de una zona;
 *   - coste de cerca(): ms y KB de lo que se enviaria (s_hitos) con los planos.
 */
'use strict';
const path = require('path');
const RAIZ = path.join(__dirname, '..');
const M = require('./_mundo');
const Hitos = require(path.join(RAIZ, 'hitos'));
const Tipos = require(path.join(RAIZ, 'hitos_tipos'));
const Cities = require(path.join(RAIZ, 'planet_cities'));
const Puestos = require(path.join(RAIZ, 'puestos'));
const Ruinas = require(path.join(RAIZ, 'ruinas'));
const Terrain = require(path.join(RAIZ, 'planet_terrain'));
const Mar = require(path.join(RAIZ, 'mar'));

let fallos = 0;
const ok = (c, txt) => { console.log((c ? 'OK ' : 'MAL ') + txt); if (!c) fallos++; };

function monta(p) {
    const q = Object.assign({}, p);
    q.cities = M.ciudades(p);
    q.puestos = Puestos.generaPuestos(q, q.cities, Cities.generateDeposits(q));
    q.pois = Cities.generatePOIs(q, q.puestos);
    Ruinas.monta(q, q.pois);
    q.deposits = [];
    q.bases = [];
    q.circuitos = [];
    q.houses = [];
    return q;
}

// Planetas de familias distintas (sin gaseosos).
const elegidos = [];
const vistas = new Set();
for (const s of M.sistemas(8)) {
    for (const p of M.planetas(s)) {
        const f = M.familia(p);
        if (p.gaseoso || p.luna || f === 'gaseoso') continue;
        if (vistas.has(f)) continue;
        vistas.add(f);
        elegidos.push(p);
        if (elegidos.length >= 4) break;
    }
    if (elegidos.length >= 4) break;
}
ok(elegidos.length >= 3, `planetas de familias distintas: ${elegidos.map((p) => `${p.id} (${M.familia(p)}, ${Math.round(p.radius / 1000)} km)`).join(', ')}`);

const ang = (a, b) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));

for (const p0 of elegidos) {
    const p = monta(p0);
    const R = p.radius;
    const N = Hitos.lado(p);
    console.log(`--- ${p.id}: ${M.familia(p0)}, radio ${Math.round(R)} m, ${N}x${N}x6 celdas de ~${Math.round(Math.PI / 2 * R / N)} m`);

    // Rejilla: ida y vuelta.
    let malas = 0;
    for (let k = 0; k < 2000; k++) {
        const c = Math.floor(Math.random() * 6 * N * N);
        const f = Math.floor(c / (N * N)), i = Math.floor(c / N) % N, j = c % N;
        const d = Hitos.dirCara(f, -1 + (i + 0.5) * 2 / N, -1 + (j + 0.5) * 2 / N);
        if (Hitos.claveDe(p, d) !== c) malas++;
    }
    ok(malas === 0, `la rejilla vuelve a su celda (${malas} de 2000 mal)`);

    // Densidad y sitio, en una muestra de celdas.
    const t0 = Date.now();
    let tierra = 0, con = 0, malSitio = 0;
    const tipos = {};
    const muestra = 3000;
    const az = (() => { let a = 12345; return () => ((a = (a * 1103515245 + 12345) >>> 0) / 4294967296); })();
    for (let k = 0; k < muestra; k++) {
        const c = Math.floor(az() * 6 * N * N);
        const f = Math.floor(c / (N * N)), i = Math.floor(c / N) % N, j = c % N;
        const dc = Hitos.dirCara(f, -1 + (i + 0.5) * 2 / N, -1 + (j + 0.5) * 2 / N);
        if (Terrain.planetElevation(dc[0], dc[1], dc[2], p.terrainSeed, R) > p.seaLevel + 0.01) tierra++;
        const h = Hitos.hitoDe(p, c);
        if (!h) continue;
        con++;
        tipos[h.tipo] = (tipos[h.tipo] || 0) + 1;
        const d = h.d;
        const enMar = Mar.esMar(p, d) || Terrain.planetElevation(d[0], d[1], d[2], p.terrainSeed, R) <= p.seaLevel;
        const cerca = p.cities.some((ci) => ang(d, [ci.nx, ci.ny, ci.nz]) * R < (ci.cityRadius || 1500) + 1000)
            || p.puestos.some((pu) => ang(d, [pu.nx, pu.ny, pu.nz]) * R < (pu.plataformaRadio || 80) + 200)
            || p.pois.some((po) => ang(d, [po.nx, po.ny, po.nz]) * R < 300);
        if (enMar || cerca) malSitio++;
    }
    const ms = (Date.now() - t0) / muestra;
    const areaCelda = (4 * Math.PI * R * R) / (6 * N * N) / 1e6;
    const porCien = tierra ? (con / (tierra * areaCelda)) * 100 : 0;
    const total = Math.round(con / muestra * 6 * N * N);
    ok(con > 0 && porCien > 3 && porCien < 12, `densidad: ${porCien.toFixed(1)} hitos por 100 km2 de tierra (~${total} en el planeta; ${(100 * con / Math.max(tierra, 1)).toFixed(0)} % de las celdas de tierra)`);
    ok(malSitio === 0, `ninguno en el mar ni junto a ciudad, pueblo o ruina (${malSitio} mal)`);
    ok(ms < 8, `coste por celda: ${ms.toFixed(2)} ms`);
    const nt = Object.keys(tipos).length;
    const top = Object.entries(tipos).sort((a, b) => b[1] - a[1]).slice(0, 6).map(([t, n]) => `${t} ${n}`).join(', ');
    ok(nt >= 15, `${nt} tipos distintos de ${Object.keys(Tipos.TIPOS).length} (los que mas: ${top})`);

    // Una zona: cerca() alrededor de un hito cualquiera de la muestra (tierra seguro), con planos.
    let zona = null;
    for (let c = 0; c < 6 * N * N && !zona; c += 97) { const h = Hitos.hitoDe(p, c); if (h) zona = h.d; }
    const t1 = Date.now();
    const lista = Hitos.cerca(p, zona);
    const env = lista.map((h) => Hitos.paraCliente(p, h, null));
    const ms2 = Date.now() - t1;
    const kb = JSON.stringify(env).length / 1024;
    ok(lista.length >= 5, `cerca(): ${lista.length} hitos a menos de 12 km`);
    ok(ms2 < 1500, `cerca() con planos en ${ms2} ms; s_hitos pesaria ${kb.toFixed(1)} KB`);
    const vacios = env.filter((h) => !h.pl.piezas.length).length;
    ok(vacios === 0, `todos con piezas (${vacios} vacios; media ${(env.reduce((s, h) => s + h.pl.piezas.length, 0) / Math.max(env.length, 1)).toFixed(1)} piezas)`);
    const firmas = new Set(env.map((h) => JSON.stringify(h.pl.piezas.map((x) => x.n).sort())));
    ok(firmas.size >= env.length * 0.85, `planos distintos: ${firmas.size} de ${env.length}`);
    const nombres = new Set(env.map((h) => h.nm));
    ok(nombres.size === env.length, `nombres sin repetir en la zona: ${nombres.size} de ${env.length} (p. ej. ${env.slice(0, 3).map((h) => '«' + h.nm + '»').join(', ')})`);

    // Determinismo: desde cero.
    const q = monta(p0);
    const otra = Hitos.cerca(q, zona).map((h) => Hitos.paraCliente(q, h, null));
    ok(JSON.stringify(otra) === JSON.stringify(env), 'determinista: dos calculos desde cero dan lo mismo');

    // Lo que nace o se muda encima lo tapa (y al irse vuelve), sin mover el hito.
    if (lista.length) {
        const hx = lista[0];
        p.bases = [{ nx: hx.d[0], ny: hx.d[1], nz: hx.d[2], plataformaRadio: 120, talud: 30 }];
        const tapado = !Hitos.cerca(p, zona).some((x) => x.id === hx.id);
        p.bases = [];
        p.houses = [{ nx: hx.d[0], ny: hx.d[1], nz: hx.d[2], deckRadius: 20 }];
        const tapadoCasa = !Hitos.cerca(p, zona).some((x) => x.id === hx.id);
        p.houses = [];
        const vuelve = Hitos.cerca(p, zona).some((x) => x.id === hx.id);
        ok(tapado && tapadoCasa && vuelve, 'una base o una casa encima lo tapan; al irse, vuelve en el mismo sitio');
        ok(Hitos.porId(p, 'planet_otro_h' + hx.clave) === null && Hitos.porId(p, hx.id + 'x') === null, 'porId no acepta ids de otro planeta ni falsos');
    }
    // porId
    if (lista.length) ok(Hitos.porId(p, lista[0].id) === lista[0], `porId encuentra ${lista[0].id}`);
}

console.log(fallos ? `FALLOS: ${fallos}` : 'TODO OK');
process.exit(fallos ? 1 : 0);
