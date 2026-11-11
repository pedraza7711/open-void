// LA GALAXIA (server/galaxia.js), sin levantar nada.
//
//     node server/tests/galaxia.js
//
// Comprueba:
//   - determinismo: la misma celda da la misma estrella y el mismo sistema;
//   - la densidad pedida, y que desde el inicio hay a donde saltar;
//   - el sistema de inicio (celda 0, 0) siempre existe (sin nucleo desde el
//     wipe del 15/10/2026);
//   - los ids: ida y vuelta, y que un id raro no revienta;
//   - la seguridad cae con la distancia;
//   - EN 1.500 SISTEMAS, cada planeta colocado cumple las tres reglas
//     (precision, estacion fuera de toda atmosfera, ningun otro de mas de 20
//     grados en su cielo), siempre hay al menos uno, y el contenido sigue a
//     la seguridad (piratas, guardia).

const G = require('../galaxia');
const Receta = require('../receta_planeta');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}

console.log('--- Determinismo e ids ---');
comprueba('misma celda, misma estrella', JSON.stringify(G.estrella(7, -3)) === JSON.stringify(G.estrella(7, -3)));
let primero = null;
for (let x = 3; x < 40 && !primero; x++) if (G.estrella(x, 5)) primero = G.idDe(x, 5);
comprueba('mismo id, mismo sistema', JSON.stringify(G.definicion(primero)) === JSON.stringify(G.definicion(primero)), primero);
comprueba('id -> celda -> id', G.idDe(G.celdaDe('G-12_7').x, G.celdaDe('G-12_7').y) === 'G-12_7');
comprueba('un id raro no existe (y no revienta)', ['', 'G', 'Gx_1', 'G1_', 'G99999999_1', null, 'planet_jita_1']
    .every((id) => G.estrellaDe(id) === null && G.definicion(id) === null));

console.log('--- El sistema de inicio (sin nucleo desde el wipe del 15/10/2026) ---');
const ini = G.estrellaDe(G.SISTEMA_INICIO);
comprueba('la celda (0, 0) siempre tiene estrella', !!ini && ini.id === G.SISTEMA_INICIO && !ini.nucleo, G.SISTEMA_INICIO);
comprueba('y su sistema se genera', !!G.definicion(G.SISTEMA_INICIO));
comprueba('no queda nucleo', Object.keys(G.NUCLEO).length === 0);
const desdeInicio = G.estrellasCerca(ini.x, ini.y, G.RANGO_SALTO).filter((e) => e.id !== G.SISTEMA_INICIO);
comprueba('desde el inicio hay a donde saltar', desdeInicio.length > 0, desdeInicio.map((e) => e.id).join(', '));

console.log('--- Densidad y seguridad ---');
let hay = 0, celdas = 0;
for (let x = -60; x < 60; x++) for (let y = -60; y < 60; y++) { celdas++; if (G.estrella(x, y)) hay++; }
comprueba('densidad', Math.abs(hay / celdas - G.DENSIDAD) < 0.01, `${(hay / celdas * 100).toFixed(1)} % de celdas con estrella`);
const segCerca = G.estrellasCerca(0.5, 0.5, 5).map((e) => e.seguridad);
const segLejos = G.estrellasCerca(30, 30, 5).map((e) => e.seguridad);
const media = (a) => a.reduce((s, v) => s + v, 0) / a.length;
comprueba('la seguridad cae con la distancia', media(segCerca) > 0.8 && media(segLejos) < 0.2,
    `cerca ${media(segCerca).toFixed(2)}, a 42 años luz ${media(segLejos).toFixed(2)}`);

console.log('--- 1.500 sistemas: colocacion y contenido (planeta principal y lunas) ---');
let malPrincipal = 0, malLuna = 0, malOrigen = 0, malCieloLuna = 0, malSolape = 0, sinPlanetas = 0, malPiratas = 0, malGuardia = 0;
let n = 0, lunas = 0, gaseosos = 0, lunaGas = 0, peorSuelo = 0, entidades = 0;
const sen = (g) => Math.sin(g * Math.PI / 180);
const ids = new Set();
const huellas = new Set();
for (let x = -40; x < 40 && n < 1500; x++) {
    for (let y = -40; y < 40 && n < 1500; y++) {
        const e = G.estrella(x, y);
        if (!e) continue;
        n++;
        const def = G.definicion(e.id);
        const ps = def.entities.filter((t) => t.type === 'planet').map((t) => {
            const r = Receta.receta(t.receta);
            return { c: [t.x, t.y, t.z], R: t.radius || r.radius, gas: r.planetType === 'gas', luna: !!t.luna };
        });
        for (const t of def.entities) { ids.add(t.id); entidades++; }
        // La huella de un sistema: sus planetas. Con la mezcla por XOR, dos
        // celdas opuestas daban exactamente el mismo sistema.
        huellas.add(def.entities.filter((t) => t.type === 'planet').map((t) => t.receta).join(',') + '|' + def.name);
        const pr = ps.filter((p) => !p.luna);
        if (pr.length !== 1) { sinPlanetas++; continue; }
        const P = pr[0];
        if (P.gas) gaseosos++;
        // El principal: 70-100 km, suelo entre ~9 y ~39 km bajo la estacion.
        const suelo = Math.hypot(...P.c) - P.R;
        peorSuelo = Math.max(peorSuelo, suelo);
        if (P.R < 70000 || P.R > 100000 || suelo < 8000 || suelo > 41000) malPrincipal++;
        for (const p of ps) {
            if (Math.hypot(...p.c) - G.concha(p.R) - G.TECHO_ATMOSFERA < G.HOLGURA_ORIGEN) malOrigen++;
            if (!p.luna) continue;
            lunas++;
            if (p.gas) lunaGas++;
            if (p.R < 35000 || p.R > 50000) malLuna++;
            // Vista desde la superficie del principal: entre 12 y 25 grados de radio.
            const s = Math.hypot(p.c[0] - P.c[0], p.c[1] - P.c[1], p.c[2] - P.c[2]);
            const seno = p.R / (s - P.R);
            if (seno < sen(G.LUNA_CIELO[0]) - 0.01 || seno > sen(G.LUNA_CIELO[1]) + 0.01) malCieloLuna++;
            for (const o of ps) {
                if (o === p || !o.luna) continue;
                const so = Math.hypot(p.c[0] - o.c[0], p.c[1] - o.c[1], p.c[2] - o.c[2]);
                if (so < G.concha(p.R) + G.concha(o.R) + 2 * G.TECHO_ATMOSFERA) malSolape++;
            }
        }
        const piratas = def.entities.filter((t) => t.faccion === 'pirata').length;
        const guardia = def.entities.some((t) => t.faccion === 'guardia');
        if (e.seguridad >= 0.9 && piratas > 1) malPiratas++;
        if (guardia !== (e.seguridad >= 0.5)) malGuardia++;
    }
}
comprueba('un planeta principal en cada sistema', sinPlanetas === 0, `${sinPlanetas} sin el`);
comprueba('el principal de 70-100 km con el suelo a 9-39 km de la estacion', malPrincipal === 0,
    `${malPrincipal} mal; el suelo mas lejano a ${(peorSuelo / 1000).toFixed(1)} km`);
comprueba('lunas de 35-50 km, nunca gaseosas', malLuna === 0 && lunaGas === 0, `${lunas} lunas`);
comprueba('cada luna, de 12 a 25 grados en el cielo del planeta', malCieloLuna === 0, `${malCieloLuna}`);
comprueba('las lunas no se pisan', malSolape === 0, `${malSolape}`);
comprueba('la estacion y la llegada fuera de toda atmosfera', malOrigen === 0, `${malOrigen}`);
comprueba('en alta seguridad como mucho un pirata', malPiratas === 0, `${malPiratas}`);
comprueba('guardia donde la seguridad llega a 0,5, y solo ahi', malGuardia === 0, `${malGuardia}`);
comprueba('los ids de las entidades no se repiten entre sistemas', ids.size === entidades, `${ids.size} distintos de ${entidades}`);
comprueba('no hay dos sistemas con los mismos planetas', huellas.size === n, `${huellas.size} distintos de ${n}`);
console.log(`  (${n} sistemas, ${(lunas / n).toFixed(2)} lunas de media, ${gaseosos} con gigante gaseoso)`);

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
