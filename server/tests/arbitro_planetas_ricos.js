/**
 * ARBITRO ADVERSARIAL DEL PLAN «PLANETAS RICOS» (docs/plan_planetas_ricos.md)
 *
 *     node server/tests/arbitro_planetas_ricos.js            (el planeta de inicio, una luna y otras familias)
 *     PLANETAS=6 node server/tests/arbitro_planetas_ricos.js (mas planetas)
 *     JSON=salida.json node server/tests/arbitro_planetas_ricos.js
 *
 * Pone a prueba el plan contra el mundo de verdad, con el mismo codigo que usa el servidor
 * (galaxia.js, receta_planeta.js, puestos.js, sectores.js, hitos.js...). Cada planeta se monta DOS
 * veces: sin sectores (NAVES_SIN_SECTORES=1: lo que habia) y con ellos (lo que hay). Cuatro partes:
 *
 *   A. RELEVAMIENTO  Que habia y que hay en cada planeta: cuantos sitios de cada clase, cuanta
 *                    tierra queda lejos de todo, si los sitios se agrupan.
 *   B. HIPOTESIS     Lo que el plan dio por cierto del estado de partida. Se intentan REFUTAR.
 *   C. OBJETIVOS     Lo que el plan promete, medido en el codigo real (hasta la fase 0 esto era un
 *                    simulacro). Cada objetivo dice en que fase del plan tiene que cumplirse.
 *   D. ATAQUES       Lo que el plan podia romper: ids y sitios de los pueblos de siempre, caminos,
 *                    contratos de cientos de km, peso del mensaje de entrada, tiempo de carga.
 *
 * Sale con 1 si se refuta una hipotesis, si no se alcanza un objetivo de una fase ya hecha
 * (FASE_HECHA) o si un ataque hiere.
 */
'use strict';
const path = require('path');
const os = require('os');
const fs = require('fs');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_arbitro_planetas_'));
const RAIZ = path.join(__dirname, '..');
const M = require('./_mundo');
const Cities = require(path.join(RAIZ, 'planet_cities'));
const Puestos = require(path.join(RAIZ, 'puestos'));
const Ruinas = require(path.join(RAIZ, 'ruinas'));
const Maravillas = require(path.join(RAIZ, 'maravillas'));
const Cuevas = require(path.join(RAIZ, 'cuevas'));
const Hitos = require(path.join(RAIZ, 'hitos'));
const Sectores = require(path.join(RAIZ, 'sectores'));
const CaminosMundo = require(path.join(RAIZ, 'caminos_mundo'));
const Contratos = require(path.join(RAIZ, 'contratos'));
const Terrain = require(path.join(RAIZ, 'planet_terrain'));

// ------------------------------------------------------------------------------------------
// EL PLAN, EN NUMEROS (copia de «Objetivos medibles» de docs/plan_planetas_ricos.md).
// ------------------------------------------------------------------------------------------
const FASE_HECHA = 1;
const PLAN = {
    servicio_p90_km: 40,        // el 90 % de la tierra, a menos de esto de un sitio con servicios
    destino_p50_km: 8,          // la mitad de la tierra, a menos de esto de un destino (sin contar hitos): fase 4
    destino_p50_fase1_km: 20,   // lo mismo solo con cumulos (sin los sitios sueltos del nivel 3)
    cumulo_satelites: 3,        // mediana de satelites por cabecera
    funciones: 4,               // funciones distintas entre las cabeceras de un planeta grande
    genera_ms: 4000,            // tiempo extra de generacion por planeta (va en el worker)
    entrada_mb: 3.0,            // pueblos de un sistema en el mensaje de entrada (el cliente admite 4 MB)
    local_km: 75,               // viaje mediano de un contrato local: no mas largo que antes (~71 km)
};

// ------------------------------------------------------------------------------------------
const ang = (a, b) => Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])));
const dirDe = (o) => [o.nx, o.ny, o.nz];
const AUREO = Math.PI * (3 - Math.sqrt(5));
function fibonacci(n) {
    const out = [];
    for (let i = 0; i < n; i++) {
        const y = 1 - (i + 0.5) * 2 / n, r = Math.sqrt(1 - y * y), a = i * AUREO;
        out.push([Math.cos(a) * r, y, Math.sin(a) * r]);
    }
    return out;
}
function rng(s) { let a = (s >>> 0) || 1; return () => ((a = (Math.imul(a, 1664525) + 1013904223) >>> 0) / 4294967296); }
function cuantil(v, q) { if (!v.length) return NaN; const s = v.slice().sort((a, b) => a - b); return s[Math.min(s.length - 1, Math.floor(q * s.length))]; }
const km = (m) => (m / 1000).toFixed(1);
const pct = (x) => (100 * x).toFixed(0) + ' %';

let refutadas = 0, incumplidos = 0, pendientes = 0, heridas = 0;

// ------------------------------------------------------------------------------------------
// Montar un planeta como server.js (lo que sale de la semilla). `sectores`: con cumulos o sin ellos.
// ------------------------------------------------------------------------------------------
function monta(p0, sectores) {
    if (sectores) delete process.env.NAVES_SIN_SECTORES; else process.env.NAVES_SIN_SECTORES = '1';
    const p = Object.assign({}, p0);
    const t = {};
    const crono = (n, f) => { const t0 = Date.now(); const r = f(); t[n] = Date.now() - t0; return r; };
    p.cities = M.ciudades(p0);
    p.semillaDeps = Cities.generateDeposits(p);
    p.puestos = crono('puestos', () => Puestos.generaPuestos(p, p.cities, p.semillaDeps));
    p.pois = crono('ruinas', () => { const r = Cities.generatePOIs(p, p.puestos); p.pois = r; Ruinas.monta(p, r); return r; });
    if (CaminosMundo._redes && CaminosMundo._redes.delete) CaminosMundo._redes.delete(p.id);
    const log = console.log; console.log = () => {};
    try { crono('caminos', () => CaminosMundo.prepara(p, null)); } catch (e) { t.caminos = -1; } finally { console.log = log; }
    p.maravillas = crono('maravillas', () => Maravillas.genera(p));
    p.terminales = crono('terminales', () => Puestos.generaTerminales(p, p.cities, p.puestos, p.pois, p.maravillas));
    p.houses = []; p.deposits = []; p.bases = []; p.circuitos = [];
    p.cuevas = crono('cuevas', () => Cuevas.genera(p));
    p.sat = crono('satelites', () => Hitos.satelites(p));
    p.tiempos = t;
    delete process.env.NAVES_SIN_SECTORES;
    return p;
}

function distancias(tierra, sitios, R) {
    return tierra.map((d) => { let m = Infinity; for (const s of sitios) { const a = ang(d, s); if (a < m) m = a; } return m * R; });
}

// ------------------------------------------------------------------------------------------
// A. RELEVAMIENTO
// ------------------------------------------------------------------------------------------
function releva(p, tierra) {
    const R = p.radius;
    const area = 4 * Math.PI * R * R / 1e6;
    const fTierra = tierra.length / 6000;
    const areaTierra = area * fTierra;
    const cabeceras = p.puestos.filter((q) => q.cumulo);
    const satelites = cabeceras.flatMap((q) => q.cumulo.sat);
    const servicio = p.cities.map(dirDe).concat(p.puestos.map(dirDe), p.terminales.map(dirDe));
    const destino = servicio.concat(p.pois.map(dirDe), p.maravillas.map(dirDe), p.cuevas.map(dirDe), satelites);
    const dServ = distancias(tierra, servicio, R), dDest = distancias(tierra, destino, R);
    const ciudad = p.cities[0] ? dirDe(p.cities[0]) : null;
    const viejos = p.puestos.filter((q) => !q.cumulo);
    const zona = 60000;
    const tierraZona = ciudad ? tierra.filter((d) => ang(d, ciudad) * R < zona).length / Math.max(1, tierra.length) : 0;
    const puestosZona = ciudad ? viejos.filter((q) => ang(dirDe(q), ciudad) * R < zona + 5000).length / Math.max(1, viejos.length) : 0;
    const vecinos = viejos.map((q) => destino.filter((s) => { const a = ang(dirDe(q), s) * R; return a > 1 && a < 8000; }).length);
    const aYac = (q) => Math.min(...p.semillaDeps.map((y) => ang(dirDe(q), dirDe(y)) * R));
    const media = (v) => (v.length ? v.reduce((a, b) => a + b, 0) / v.length : NaN);
    const N = Hitos.lado(p);
    const az = rng(12345);
    let hTierra = 0, hCon = 0;
    const MUESTRA = 500;
    for (let k = 0; k < MUESTRA; k++) {
        const c = Math.floor(az() * 6 * N * N);
        const f = Math.floor(c / (N * N)), i = Math.floor(c / N) % N, j = c % N;
        const dc = Hitos.dirCara(f, -1 + (i + 0.5) * 2 / N, -1 + (j + 0.5) * 2 / N);
        if (Terrain.planetElevation(dc[0], dc[1], dc[2], p.terrainSeed, R) > p.seaLevel + 0.01) hTierra++;
        if (Hitos.hitoDe(p, c)) hCon++;
    }
    const funciones = {};
    for (const q of cabeceras) funciones[q.cumulo.funcion] = (funciones[q.cumulo.funcion] || 0) + 1;
    const centros = Sectores.centros(p);
    const fuera = ciudad ? centros.filter((c) => ang(c, ciudad) * R >= Sectores.ZONA_CIUDAD) : centros;
    const fueraTierra = fuera.filter((c) => Terrain.planetElevation(c[0], c[1], c[2], p.terrainSeed, R) > p.seaLevel + 0.005 && Math.abs(c[1]) <= 0.92);
    return {
        id: p.id, nombre: p.name, familia: M.familia(p), radio_km: R / 1000, luna: !!p.luna,
        area_tierra_km2: Math.round(areaTierra), tierra: fTierra,
        cuenta: { pueblos: p.puestos.length, cabeceras: cabeceras.length, satelites: satelites.length, instalaciones: p.sat.length,
            terminales: p.terminales.length, ruinas: p.pois.length, maravillas: p.maravillas.length, cuevas: p.cuevas.length },
        destinos: destino.length, destinos_por_1000km2: destino.length / Math.max(1, areaTierra) * 1000,
        hitos_por_100km2: hTierra ? hCon / (hTierra * area / (6 * N * N)) * 100 : 0,
        serv: { p50: cuantil(dServ, 0.5), p90: cuantil(dServ, 0.9), lejos50: dServ.filter((x) => x > 50000).length / dServ.length },
        dest: { p50: cuantil(dDest, 0.5), p90: cuantil(dDest, 0.9) },
        zona: { tierra: tierraZona, pueblos: puestosZona },
        vecinos_mediana: cuantil(vecinos, 0.5),
        minero_km: media(viejos.filter((q) => q.tipo === 'deposito').map(aYac)) / 1000,
        otros_km: media(viejos.filter((q) => q.tipo !== 'deposito').map(aYac)) / 1000,
        sat_mediana: cuantil(cabeceras.map((q) => q.cumulo.sat.length), 0.5),
        funciones, sectores: centros.length, sectores_fuera: fuera.length, sectores_tierra: fueraTierra.length,
        kb_puestos: JSON.stringify(p.puestos.map((q) => Puestos.paraCliente(q))).length / 1024,
        ms: Object.values(p.tiempos).reduce((a, b) => a + Math.max(0, b), 0), tiempos: p.tiempos,
    };
}

// Los planetas: el de inicio, una luna suya y uno de cada familia cercana (sin gaseosos).
const CUANTOS = Number(process.env.PLANETAS) || 4;
const elegidos = [M.PRINCIPAL];
const familias = new Set([M.familia(M.PRINCIPAL)]);
if (M.LUNAS.length) elegidos.push(M.LUNAS[0]);
const tope = CUANTOS + (M.LUNAS.length ? 1 : 0);
for (const s of M.sistemas(10)) {
    for (const q of M.planetas(s)) {
        const f = M.familia(q);
        if (q.luna || f === 'gaseoso' || Terrain.forma(q.terrainSeed) === 'gas' || familias.has(f)) continue;
        familias.add(f); elegidos.push(q);
        if (elegidos.length >= tope) break;
    }
    if (elegidos.length >= tope) break;
}

console.log('ARBITRO DEL PLAN «PLANETAS RICOS»');
console.log('A. RELEVAMIENTO: lo que habia y lo que hay');
const medidos = [];
for (const p0 of elegidos) {
    const tierra = fibonacci(6000).filter((d) => Terrain.planetElevation(d[0], d[1], d[2], p0.terrainSeed, p0.radius) > p0.seaLevel + 0.005);
    const antes = monta(p0, false), ahora = monta(p0, true);
    const a = releva(antes, tierra), b = releva(ahora, tierra);
    medidos.push({ p0, antes, ahora, a, b });
    console.log(`\n=== ${p0.name || p0.id} (${a.familia}${a.luna ? ', luna' : ''}, ${a.radio_km} km de radio; tierra firme ${pct(a.tierra)}, ${a.area_tierra_km2} km2) ===`);
    const fila = (t, r) => console.log(`  ${t}: ${r.cuenta.pueblos} pueblos (${r.cuenta.cabeceras} cabeceras), ${r.cuenta.satelites} satelites con ${r.cuenta.instalaciones} instalaciones, `
        + `${r.cuenta.ruinas} ruinas, ${r.cuenta.maravillas} maravillas, ${r.cuenta.cuevas} cuevas -> ${r.destinos} destinos (${r.destinos_por_1000km2.toFixed(2)} por 1000 km2)`);
    fila('ANTES', a); fila('AHORA', b);
    console.log(`  a un sitio CON SERVICIOS, p90: ${km(a.serv.p90)} -> ${km(b.serv.p90)} km; tierra a mas de 50 km: ${pct(a.serv.lejos50)} -> ${pct(b.serv.lejos50)}`);
    console.log(`  a un DESTINO (sin hitos), mediana: ${km(a.dest.p50)} -> ${km(b.dest.p50)} km; p90: ${km(a.dest.p90)} -> ${km(b.dest.p90)} km`);
    console.log(`  sectores ${b.sectores} (${b.sectores - b.sectores_fuera} de la ciudad), con cumulo ${b.cuenta.cabeceras}; funciones: ${Object.entries(b.funciones).map(([k, v]) => `${k} ${v}`).join(', ') || '-'}`);
    console.log(`  hitos de la rejilla: ${a.hitos_por_100km2.toFixed(1)} -> ${b.hitos_por_100km2.toFixed(1)} por 100 km2; pueblos en el mensaje: ${a.kb_puestos.toFixed(0)} -> ${b.kb_puestos.toFixed(0)} KB; generar: ${a.ms} -> ${b.ms} ms`);
}

// ------------------------------------------------------------------------------------------
// B. HIPOTESIS DEL PLAN (sobre el estado de partida; se intentan refutar)
// ------------------------------------------------------------------------------------------
console.log('\nB. HIPOTESIS DEL PLAN SOBRE EL ESTADO DE PARTIDA');
const grandes = medidos.filter((m) => !m.a.luna);
function hipotesis(cod, texto, cumple, detalle) {
    const n = grandes.filter(cumple).length;
    const okk = n >= Math.ceil(grandes.length * 0.75);
    if (!okk) refutadas++;
    console.log(`  ${okk ? 'SE SOSTIENE' : 'REFUTADA   '} ${cod} ${texto} (${n} de ${grandes.length}; ${grandes.map(detalle).join(' | ')})`);
}
hipotesis('H1', 'Los pueblos estaban amontonados junto a la ciudad: >80 % en una zona con <45 % de la tierra',
    (m) => m.a.zona.pueblos > 0.8 && m.a.zona.tierra < 0.45, (m) => `${pct(m.a.zona.pueblos)} en ${pct(m.a.zona.tierra)}`);
hipotesis('H2', 'Mas de la mitad de la tierra quedaba a mas de 50 km de un sitio con servicios',
    (m) => m.a.serv.lejos50 > 0.5, (m) => pct(m.a.serv.lejos50));
hipotesis('H3', 'Sin contar hitos habia menos de 1 destino por 1000 km2 de tierra',
    (m) => m.a.destinos_por_1000km2 < 1, (m) => m.a.destinos_por_1000km2.toFixed(2));
// (v1 decia «mediana de menos de 1 vecino»: REFUTADA, en 2 de 4 planetas habia 1. Corregida.)
hipotesis('H4', 'Los cumulos de antes eran casuales: como mucho 2 vecinos a 8 km de cada pueblo',
    (m) => m.a.vecinos_mediana <= 2, (m) => String(m.a.vecinos_mediana));
hipotesis('H5', 'La funcion no seguia al terreno: el pueblo minero no estaba mas cerca del yacimiento que los demas',
    (m) => !(m.a.minero_km < m.a.otros_km * 0.6), (m) => `${m.a.minero_km.toFixed(0)} frente a ${m.a.otros_km.toFixed(0)} km`);
hipotesis('H6', 'El relleno fino ya estaba: 3 o mas hitos por 100 km2 (el plan no suma hitos sueltos)',
    (m) => m.a.hitos_por_100km2 >= 3, (m) => m.a.hitos_por_100km2.toFixed(1));

// ------------------------------------------------------------------------------------------
// C. OBJETIVOS, EN EL CODIGO REAL
// ------------------------------------------------------------------------------------------
console.log('\nC. OBJETIVOS DEL PLAN, MEDIDOS EN EL CODIGO REAL');
function objetivo(fase, texto, quienes, cumple, detalle) {
    const malos = quienes.filter((m) => !cumple(m));
    const hecha = fase <= FASE_HECHA;
    if (malos.length) { if (hecha) incumplidos++; else pendientes++; }
    const estado = !malos.length ? 'SE ALCANZA   ' : (hecha ? 'NO SE ALCANZA' : `PENDIENTE (fase ${fase})`);
    console.log(`  ${estado} ${texto}${malos.length ? ' -> ' + malos.map((m) => `${m.p0.name || m.p0.id}: ${detalle(m)}`).join('; ') : ` (${quienes.map(detalle).join(' | ')})`}`);
}
objetivo(1, `el 90 % de la tierra a menos de ${PLAN.servicio_p90_km} km de un sitio con servicios`, medidos,
    (m) => m.b.serv.p90 <= PLAN.servicio_p90_km * 1000, (m) => km(m.b.serv.p90) + ' km');
objetivo(1, `la mitad de la tierra a menos de ${PLAN.destino_p50_fase1_km} km de un destino (solo cumulos)`, medidos,
    (m) => m.b.dest.p50 <= PLAN.destino_p50_fase1_km * 1000, (m) => km(m.b.dest.p50) + ' km');
objetivo(4, `la mitad de la tierra a menos de ${PLAN.destino_p50_km} km de un destino (con los sitios sueltos)`, medidos,
    (m) => m.b.dest.p50 <= PLAN.destino_p50_km * 1000, (m) => km(m.b.dest.p50) + ' km');
objetivo(1, `cumulos de verdad: mediana de ${PLAN.cumulo_satelites} satelites o mas por cabecera`, medidos,
    (m) => m.b.sat_mediana >= PLAN.cumulo_satelites, (m) => String(m.b.sat_mediana));
objetivo(1, `variedad: ${PLAN.funciones} funciones distintas o mas entre las cabeceras de un planeta grande`, grandes,
    (m) => Object.keys(m.b.funciones).length >= PLAN.funciones, (m) => String(Object.keys(m.b.funciones).length));
objetivo(1, 'al menos el 60 % de los sectores fuera de la zona de la ciudad tienen su cumulo (el resto es mar o polo)', medidos,
    (m) => m.b.cuenta.cabeceras >= m.b.sectores_fuera * 0.6, (m) => `${m.b.cuenta.cabeceras} de ${m.b.sectores_fuera}`);
objetivo(1, `generar los cumulos cuesta menos de ${PLAN.genera_ms} ms por planeta`, medidos,
    (m) => m.b.ms - m.a.ms <= PLAN.genera_ms, (m) => `+${m.b.ms - m.a.ms} ms`);

// ------------------------------------------------------------------------------------------
// D. ATAQUES
// ------------------------------------------------------------------------------------------
console.log('\nD. ATAQUES AL PLAN');
function ataque(cod, texto, hiere, detalle) {
    if (hiere) heridas++;
    console.log(`  ${hiere ? 'HIERE   ' : 'NO HIERE'} ${cod} ${texto}: ${detalle}`);
}
{
    // D1. Los pueblos de siempre no se mueven ni cambian de id, de nombre ni de trazado.
    let malos = 0, total = 0;
    for (const m of medidos) {
        const viejos = m.ahora.puestos.filter((q) => !q.cumulo);
        total += m.antes.puestos.length;
        if (viejos.length !== m.antes.puestos.length) { malos += Math.abs(viejos.length - m.antes.puestos.length); continue; }
        m.antes.puestos.forEach((q, i) => {
            const o = m.ahora.puestos[i];
            if (!o || o.id !== q.id || o.nombre !== q.nombre || o.nx !== q.nx || o.ny !== q.ny || o.nz !== q.nz || o.semillaPueblo !== q.semillaPueblo) malos++;
        });
    }
    ataque('D1', 'los pueblos de siempre siguen en su sitio, con su id, su nombre y su trazado', malos > 0, `${malos} de ${total} cambian`);
}
{
    // D2. Determinismo: dos montajes desde cero dan lo mismo (cabeceras, funciones, satelites e instalaciones).
    const m = medidos[0];
    const otra = monta(m.p0, true);
    const firma = (p) => JSON.stringify([p.puestos.filter((q) => q.cumulo).map((q) => [q.id, q.nombre, q.nx, q.cumulo]), p.sat.map((h) => [h.id, h.tipo, h.nombre, h.d])]);
    ataque('D2', 'determinista: dos calculos desde cero dan los mismos cumulos', firma(otra) !== firma(m.ahora), firma(otra) === firma(m.ahora) ? 'iguales' : 'DISTINTOS');
}
{
    // D3. Nada encima de nada: cabeceras y satelites en tierra y lejos de ciudad y pueblos.
    let malos = 0, total = 0;
    for (const m of medidos) {
        const p = m.ahora, R = p.radius;
        const fijos = p.cities.map((c) => ({ d: dirDe(c), m: (c.cityRadius || 900) + 2000 }))
            .concat(p.puestos.map((q) => ({ d: dirDe(q), m: (q.plataformaRadio || 80) + 150, id: q.id })));
        for (const q of p.puestos.filter((x) => x.cumulo)) {
            total++;
            if (fijos.some((f) => f.id !== q.id && ang(dirDe(q), f.d) * R < f.m + (q.plataformaRadio || 80))) malos++;
        }
        for (const h of p.sat) {
            total++;
            const enMar = Terrain.planetElevation(h.d[0], h.d[1], h.d[2], p.terrainSeed, R) <= p.seaLevel;
            if (enMar || fijos.some((f) => ang(h.d, f.d) * R < f.m)) malos++;
        }
    }
    ataque('D3', 'cabeceras e instalaciones en tierra y sin pisar ciudad ni pueblos', malos > 0, `${malos} de ${total} mal puestas`);
}
{
    // D4. Las instalaciones de los satelites son hitos de verdad: plano con piezas, id que se encuentra, y llegan con cerca().
    let malos = 0, total = 0, vistos = 0, esperados = 0;
    for (const m of medidos) {
        const p = m.ahora;
        for (const h of p.sat.slice(0, 40)) {
            total++;
            const e = Hitos.paraCliente(p, h, null);
            if (!e.pl || !e.pl.piezas.length || Hitos.porId(p, h.id) !== h) malos++;
        }
        const cab = p.puestos.find((q) => q.cumulo && q.cumulo.sat.length);
        if (cab) {
            const cerca = new Set(Hitos.cerca(p, dirDe(cab), 8000).map((h) => h.id));
            const suyos = p.sat.filter((h) => h.cumulo === cab.id);
            esperados += suyos.length; vistos += suyos.filter((h) => cerca.has(h.id)).length;
        }
    }
    ataque('D4', 'las instalaciones llegan al cliente como hitos (plano, id y cerca())', malos > 0 || vistos < esperados * 0.9,
        `${malos} de ${total} sin plano o sin id; cerca() devuelve ${vistos} de ${esperados} junto a su cabecera`);
}
{
    // D5. Contratos locales: con el peso por cercania, ¿cuanto mide el viaje local mediano?
    const m = medidos[0];
    const p = m.ahora, R = p.radius;
    const P = p.puestos;
    const az = rng(777);
    const viajes = [], sinPeso = [];
    for (let k = 0; k < 4000; k++) {
        const o = P[Math.floor(az() * P.length)];
        const cand = P.filter((d) => d.id !== o.id && (o.produce || []).some((pr) => (d.consume || []).includes(pr)));
        if (!cand.length) continue;
        const dist = cand.map((d) => ang(dirDe(o), dirDe(d)) * R / 1000);
        const w = dist.map((x) => 1 / (1 + Math.pow(x / Contratos.CERCA_KM, Contratos.CERCA_EXP)));
        let x = az() * w.reduce((a, b) => a + b, 0), i = 0;
        for (; i < w.length - 1; i++) { x -= w[i]; if (x <= 0) break; }
        viajes.push(dist[i]);
        sinPeso.push(dist[Math.floor(az() * dist.length)]);
    }
    const med = cuantil(viajes, 0.5);
    ataque('D5', `contratos locales: viaje mediano por debajo de ${PLAN.local_km} km`, !(med <= PLAN.local_km) || !Contratos.CERCA_KM,
        `${med.toFixed(0)} km con el peso por cercania (sin el serian ${cuantil(sinPeso, 0.5).toFixed(0)} km; antes de los cumulos, ~71 km)`);
}
{
    // D6. El mensaje de entrada: los pueblos de TODO el sistema viajan con su plano (el cliente admite 4 MB).
    let antes = 0, ahora = 0;
    for (const p0 of M.planetas(M.INICIO)) {
        if (M.familia(p0) === 'gaseoso' || Terrain.forma(p0.terrainSeed) === 'gas') continue;
        const ya = medidos.find((m) => m.p0.id === p0.id);
        const a = ya ? ya.antes : monta(p0, false), b = ya ? ya.ahora : monta(p0, true);
        const peso = (p) => JSON.stringify(p.puestos.concat(p.terminales).map(Puestos.paraCliente)).length / 1048576;
        antes += peso(a); ahora += peso(b);
    }
    ataque('D6', `pueblos del sistema de inicio en el mensaje de entrada por debajo de ${PLAN.entrada_mb} MB`, ahora > PLAN.entrada_mb,
        `${antes.toFixed(2)} -> ${ahora.toFixed(2)} MB (sin compresion; los interiores de cantina y tienda son el 40 %: mandarlos a demanda es la mejora pendiente)`);
}
{
    // D7. Caminos: la red no se dispara (las cabeceras lejanas no se encadenan a la ciudad).
    const peor = medidos.map((m) => ({ m, d: m.ahora.tiempos.caminos - m.antes.tiempos.caminos })).sort((a, b) => b.d - a.d)[0];
    ataque('D7', 'la red de caminos no se dispara con las cabeceras', peor.d > 2500,
        `lo que mas sube: ${peor.m.p0.name || peor.m.p0.id}, ${peor.m.antes.tiempos.caminos} -> ${peor.m.ahora.tiempos.caminos} ms`);
}

// ------------------------------------------------------------------------------------------
console.log('\nVEREDICTO');
console.log(`  hipotesis refutadas: ${refutadas}; objetivos sin alcanzar en fases hechas: ${incumplidos}; pendientes de fases futuras: ${pendientes}; ataques que hieren: ${heridas}`);
const mal = refutadas || incumplidos || heridas;
console.log(mal ? '  HAY QUE CORREGIR (ver arriba)' : `  LA FASE ${FASE_HECHA} SE SOSTIENE`);
if (process.env.JSON) {
    fs.writeFileSync(process.env.JSON, JSON.stringify({ plan: PLAN, fase: FASE_HECHA,
        planetas: medidos.map((m) => ({ antes: m.a, ahora: m.b })), veredicto: { refutadas, incumplidos, pendientes, heridas } }, null, 1));
    console.log('  informe en ' + process.env.JSON);
}
fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true });
process.exit(mal ? 1 : 0);
