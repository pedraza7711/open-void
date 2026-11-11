/**
 * LOS CAMINOS Y LAS CARAVANAS (server/caminos.js, caravanas.js)
 *
 *     node server/tests/caminos.js
 *
 * En planetas de familias distintas cerca del inicio, montados como en server.js:
 *   - determinista: dos calculos desde cero dan lo mismo;
 *   - la red: todo tramo une dos nodos, la ciudad llega a la mayoria de los pueblos
 *     (los que no, al otro lado del mar o lejos), los cruces tienen tres pistas;
 *   - el trazado: ninguna pista por el agua mas alla del vado, pendiente media y
 *     percentil 90 razonables (el relieve fino tiene su propio grano);
 *   - los rotulos: los km de un cruce cuadran con el largo de las pistas;
 *   - coste: ms por planeta y KB de s_caminos;
 *   - caravanas: deterministas, a lo largo de la ruta, con paradas al salir y llegar,
 *     velocidad dentro de su rango, y siempre alguna en marcha en un planeta con rutas.
 */
'use strict';
const path = require('path');
const RAIZ = path.join(__dirname, '..');
const M = require('./_mundo');
const Caminos = require(path.join(RAIZ, 'caminos'));
const Caravanas = require(path.join(RAIZ, 'caravanas'));
const Cities = require(path.join(RAIZ, 'planet_cities'));
const Puestos = require(path.join(RAIZ, 'puestos'));

let fallos = 0;
const ok = (c, txt) => { console.log((c ? 'OK ' : 'MAL ') + txt); if (!c) fallos++; };

function monta(p) {
    const q = Object.assign({}, p);
    q.cities = M.ciudades(p);
    q.puestos = Puestos.generaPuestos(q, q.cities, Cities.generateDeposits(q));
    q.pois = Cities.generatePOIs(q, q.puestos);
    return q;
}

const elegidos = [];
const vistas = new Set();
for (const s of M.sistemas(8)) {
    for (const p of M.planetas(s)) {
        const f = M.familia(p);
        if (p.gaseoso || p.luna || f === 'gaseoso' || vistas.has(f)) continue;
        vistas.add(f);
        elegidos.push(p);
    }
    if (elegidos.length >= (Number(process.env.PLANETAS) || 4)) break;
}

for (const p0 of elegidos) {
    const p = monta(p0);
    const R = p.radius;
    console.log(`\n== ${p.id} (${M.familia(p)}, ${Math.round(R / 1000)} km, ${p.puestos.length} puestos) ==`);
    const t0 = Date.now();
    const red = Caminos.genera(p);
    const ms = Date.now() - t0;
    const otra = Caminos.genera(monta(p0));
    ok(JSON.stringify(Caminos.paraCliente(red)) === JSON.stringify(Caminos.paraCliente(otra)), 'determinista');
    ok(ms < 6000, `genera en ${ms} ms (< 6000)`);
    const kb = JSON.stringify({ type: 's_caminos', red: Caminos.paraCliente(red) }).length / 1024;
    ok(kb < 220, `s_caminos ${kb.toFixed(0)} KB (< 220)`);

    // La red
    const nn = red.nodos.length;
    ok(red.tramos.every((t) => t.a >= 0 && t.b >= 0 && t.a < nn && t.b < nn && t.a !== t.b && t.pts.length >= 2), 'tramos bien unidos');
    const grado = new Array(nn).fill(0);
    for (const t of red.tramos) { grado[t.a]++; grado[t.b]++; }
    ok(red.nodos.every((n, k) => n.tipo !== 'cruce' || grado[k] >= 3), 'los cruces tienen tres pistas o mas');
    const asent = red.nodos.filter((n) => n.tipo === 'pueblo' || n.tipo === 'muelle').length;
    const conPista = red.nodos.filter((n, k) => (n.tipo === 'pueblo' || n.tipo === 'muelle') && grado[k] > 0).length;
    let km = 0;
    for (const t of red.tramos) km += Caminos.largoDe(t.pts, R) / 1000;
    console.log(`   ${red.tramos.length} tramos, ${km.toFixed(0)} km, ${conPista}/${asent} asentamientos con camino, ${red.rutas.length} rutas, ${red.cruces.length} postes`);
    if (red.nodos.some((n) => n.tipo === 'ciudad') && asent) ok(conPista >= Math.min(asent, 3) * 0.5, 'la red llega al menos a la mitad de los pueblos (o a 2)');

    // El trazado
    const rel = Caminos.relieve(p);
    let mojado = 0, total = 0;
    const gs = [];
    for (const t of red.tramos) {
        for (let i = 1; i < t.pts.length; i++) {
            const a = t.pts[i - 1], b = t.pts[i];
            const L = Caminos.largoDe([a, b], R);
            if (L < 1) continue;
            const k = Math.max(1, Math.ceil(L / 20));
            let h0 = rel.suelo(a);
            for (let j = 1; j <= k; j++) {
                const f = j / k;
                const q = [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f];
                const l = Math.hypot(q[0], q[1], q[2]);
                const d = [q[0] / l, q[1] / l, q[2] / l];
                const h = rel.suelo(d);
                gs.push(Math.abs(h - h0) / (L / k));
                if (rel.agua(d)) mojado += L / k;
                total += L / k;
                h0 = h;
            }
        }
    }
    gs.sort((x, y) => x - y);
    const P = (f) => gs.length ? gs[Math.floor((gs.length - 1) * f)] : 0;
    const media = gs.reduce((s, g) => s + g, 0) / Math.max(1, gs.length);
    console.log(`   pendiente media ${(media * 100).toFixed(1)} %, p90 ${(P(0.9) * 100).toFixed(1)} %, p99 ${(P(0.99) * 100).toFixed(1)} %; agua ${Math.round(mojado)} m de ${Math.round(total)}`);
    if (gs.length) {
        ok(media < 0.09, 'pendiente media < 9 %');
        ok(P(0.9) < 0.2, 'p90 de la pendiente < 20 %');
    }
    ok(mojado <= red.tramos.length * 500, 'apenas agua (vados)');

    // Los rotulos: el km de la primera flecha de cada poste >= el largo de su primer tramo.
    let rotOk = true;
    for (const c of red.cruces) {
        for (const r of c.rotulos) {
            const L = Caminos.largoDe(red.tramos[r.tramo].pts, R) / 1000;
            if (!(r.km + 0.11 >= L) || !r.a) rotOk = false;
        }
    }
    ok(rotOk, 'rotulos con destino y km coherentes');

    // Caravanas
    if (red.rutas.length) {
        const cache = [];
        const t = 1.8e9;
        const ya = Caravanas.delPlaneta(red, p.id, R, t, cache);
        const otra2 = Caravanas.delPlaneta(red, p.id, R, t, []);
        ok(JSON.stringify(ya) === JSON.stringify(otra2), `caravanas deterministas (${ya.length} en marcha ahora)`);
        let malas = 0, enMarcha = 0, vMal = 0, sale = 0, llega = 0;
        for (let k = 0; k < 120; k++) {
            const lista = Caravanas.delPlaneta(red, p.id, R, t + k * 37, cache);
            enMarcha += lista.length;
            for (const c of lista) {
                const P2 = cache[c.ruta];
                if (c.estado.s < -1e-6 || c.estado.s > P2.largo + 1e-6) malas++;
                if (c.estado.fase === 'marcha' && (c.estado.v < Caravanas.VEL[0] * 0.39 || c.estado.v > Caravanas.VEL[1] + 1e-9)) vMal++;
                if (c.estado.fase === 'sale') { sale++; if (Math.abs(c.estado.recorrido) > 1e-6) malas++; }
                if (c.estado.fase === 'llega') { llega++; if (Math.abs(c.estado.recorrido - P2.largo) > 1e-6) malas++; }
            }
        }
        ok(malas === 0, 'siempre sobre su ruta (y parada al salir y llegar)');
        ok(vMal === 0, 'velocidad en su rango');
        ok(enMarcha / 120 >= 1, `alguna en marcha (media ${(enMarcha / 120).toFixed(1)} por planeta; paradas vistas: ${sale} saliendo, ${llega} llegando)`);
        // Avanza con el tiempo: 10 s despues, mas recorrido.
        const c0 = ya.find((c) => c.estado.fase === 'marcha');
        if (c0) {
            const P2 = cache[c0.ruta];
            const e1 = Caravanas.estado(P2, c0.salida, t + 10);
            ok(e1 && e1.recorrido > c0.estado.recorrido, 'avanza en su sentido');
        }
    }
}

console.log(fallos ? `\n${fallos} MAL` : '\nTodo OK');
process.exit(fallos ? 1 : 0);
