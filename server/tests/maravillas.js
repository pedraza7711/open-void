/**
 * LAS MARAVILLAS POR PLANETA (server/maravillas.js)
 *
 *     node server/tests/maravillas.js
 *
 * En planetas donde caben (aridos y cañones: arcos; exoticos y comarcas de cristales: geodas),
 * montados como en server.js (ciudad, pueblos, ruinas y caminos antes):
 *   - el kit: hay fichas de los dos tipos y sus modelos existen en el cliente;
 *   - determinista: dos calculos desde cero dan lo mismo;
 *   - cuantas: de 1 a 3, sin dos a menos de la separacion;
 *   - el sitio: tipo que cabe alli (familia o comarca, sin nieve), sin agua bajo los pies, lejos de
 *     ciudad, pueblos y ruinas, fuera de los caminos, desnivel entre pies dentro de lo del tipo y la
 *     base bajo el suelo del centro;
 *   - un templado tiene al menos un arbol colosal y un helado un geiser (con boca, vapores y ciclo);
 *   - nombres: ninguno se repite entre los planetas probados;
 *   - coste: ms por planeta.
 */
'use strict';
const fs = require('fs');
const path = require('path');
const RAIZ = path.join(__dirname, '..');
const M = require('./_mundo');
const Maravillas = require(path.join(RAIZ, 'maravillas'));
const CaminosMundo = require(path.join(RAIZ, 'caminos_mundo'));
const Comarcas = require(path.join(RAIZ, 'comarcas'));
const Cities = require(path.join(RAIZ, 'planet_cities'));
const Puestos = require(path.join(RAIZ, 'puestos'));
const Hitos = require(path.join(RAIZ, 'hitos'));

let fallos = 0;
const ok = (c, txt) => { console.log((c ? 'OK ' : 'MAL ') + txt); if (!c) fallos++; };
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const angulo = (a, b) => Math.acos(Math.max(-1, Math.min(1, dot(a, b))));
const norm = (a) => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };

function monta(p0) {
    const q = Object.assign({}, p0);
    q.cities = M.ciudades(p0);
    q.puestos = Puestos.generaPuestos(q, q.cities, Cities.generateDeposits(q));
    q.pois = Cities.generatePOIs(q, q.puestos);
    CaminosMundo._redes.delete(q.id);
    CaminosMundo.prepara(q);
    return q;
}

// El kit
const K = Maravillas.kit();
ok((K.arco || []).length >= 1 && (K.cristales || []).length >= 1, `kit: ${(K.arco || []).length} arcos, ${(K.cristales || []).length} geodas`);
for (const t in K) {
    for (const f of K[t]) {
        const glb = path.join(RAIZ, '..', 'client', 'assets', 'maravillas', f.nombre + '.glb');
        ok(fs.existsSync(glb) && f.pies.length >= 8 && f.radio > 50, `${f.nombre}: glb, ${f.pies.length} pies, radio ${f.radio} m, alto ${f.alto} m`);
    }
}

// Los planetas: los que llevan maravillas cerca del inicio, y un templado sin ellas.
const elegidos = [];
const conCristal = (p) => (((p.perfil || {}).comarcas || {}).tipos || []).includes('cristales');
const fam = (p) => Hitos.familiaDe(p);
for (const s of M.sistemas(10)) {
    for (const p of M.planetas(s)) {
        if (p.gaseoso || fam(p) === 'gaseoso') continue;
        const f = fam(p);
        const clase = ['arido', 'canon'].includes(f) ? f : (f === 'exotico' ? 'exotico' : (conCristal(p) ? 'comarca' : (f === 'templado' ? 'templado' : (f === 'helado' ? 'helado' : (f === 'volcanico' ? 'volcanico' : null)))));
        if (clase && !elegidos.some((e) => e.clase === clase)) elegidos.push({ p, clase });
    }
    if (elegidos.length >= 7) break;
}

const nombres = [];
for (const { p: p0, clase } of elegidos) {
    const p = monta(p0);
    const R = p.radius;
    console.log(`\n== ${p.id} (${fam(p)}, ${clase}, ${Math.round(R / 1000)} km) ==`);
    const t0 = Date.now();
    const lista = Maravillas.genera(p);
    const ms = Date.now() - t0;
    ok(ms < 4000, `genera en ${ms} ms (< 4000)`);
    const otra = Maravillas.genera(monta(p0));
    ok(JSON.stringify(lista) === JSON.stringify(otra), 'determinista');
    ok(lista.length >= 1 && lista.length <= 3, `${lista.length} maravillas (1-3)`);
    for (let i = 0; i < lista.length; i++) {
        const o = lista[i];
        const d = [o.nx, o.ny, o.nz];
        const f = K[o.tipo].find((x) => x.nombre === o.modelo);
        console.log(`   ${o.nombre} (${o.modelo}, x${o.escala}, ${o.alto} m)`);
        const T = Maravillas.TIPOS[o.tipo];
        const com = Comarcas.en(p, d);
        ok(T.familias.includes(fam(p)) || T.comarcas.includes(com), `  ${o.tipo} cabe alli (familia ${fam(p)}, comarca ${com})`);
        if (o.tipo === 'geiser') {
            ok(o.boca && o.vapores && o.vapores.length && o.chorro > 100 && o.ciclo && o.ciclo.dura < o.ciclo.periodo,
                `  geiser: boca, ${o.vapores ? o.vapores.length : 0} vapores, chorro ${o.chorro} m, erupcion de ${o.ciclo && o.ciclo.dura} s cada ${o.ciclo && o.ciclo.periodo} s`);
            ok(Puestos.estiloDe(p, d) === 'nieve', '  sobre nieve');
            const e = Maravillas.erupcion(o, 1e12);
            ok(e && e.lleva >= 0 && e.lleva < o.ciclo.periodo, '  erupcion: fase calculable');
        } else {
            ok(Puestos.estiloDe(p, d) !== 'nieve', '  sin nieve');
        }
        const pis = Maravillas.pisada(p, d, f, o.giro, o.escala);
        ok(!pis.agua, '  sin agua bajo los pies');
        const rel = (pis.hi - pis.lo) / o.alto;
        ok(rel <= T.desnivel + 1e-6, `  desnivel entre pies ${(pis.hi - pis.lo).toFixed(1)} m (${(rel * 100).toFixed(1)} % de su alto, <= ${T.desnivel * 100} %)`);
        ok(o.y < 0, `  base ${o.y} m bajo el suelo del centro (el cliente pega los pies al relieve)`);
        let dmin = Infinity;
        for (const c of p.cities) dmin = Math.min(dmin, angulo(d, norm([c.nx, c.ny, c.nz])) * R - (c.cityRadius || 900));
        for (const q of p.puestos) dmin = Math.min(dmin, angulo(d, norm([q.nx, q.ny, q.nz])) * R - (q.plataformaRadio || 100));
        ok(dmin > 6000 + o.radio * 0.5, `  a ${(dmin / 1000).toFixed(1)} km del asentamiento mas cercano`);
        ok(!CaminosMundo.cerca(p, d, o.radio + 100), '  ningun camino la cruza');
        for (let j = 0; j < i; j++) {
            ok(angulo(d, [lista[j].nx, lista[j].ny, lista[j].nz]) * R >= 20000, `  a mas de 20 km de ${lista[j].nombre}`);
        }
    }
    if (clase === 'helado') ok(lista.some((o) => o.tipo === 'geiser'), '  el helado tiene su geiser');
    if (clase === 'volcanico') ok(lista.some((o) => o.tipo === 'volcan' && o.humo && o.humo.length === 6), '  el volcanico tiene su volcan (con su humo)');
    for (const o of lista) nombres.push(o.nombre);
    const kb = JSON.stringify(lista).length / 1024;
    ok(kb < 4, `${kb.toFixed(1)} KB en los datos del planeta`);
}

ok(new Set(nombres).size === nombres.length, `${nombres.length} nombres, ninguno repetido entre planetas`);
console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO BIEN');
process.exit(fallos ? 1 : 0);
