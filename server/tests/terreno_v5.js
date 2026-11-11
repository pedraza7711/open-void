// Terreno v5 (15/10/2026): surcos por pendiente y recetas de TrueTERRAIN.
//
//  1. Un planeta que conserva su arquetipo de la v4, con el sello apagado
//     (erosion = 0, sin surcos), tiene que dar EXACTAMENTE la v4 (_copias/terreno_v4_2026-10-15).
//     Si no, la v5 ha cambiado algo mas que lo que dicen sus parametros.
//  2. Los parametros de la v4 de esos planetas no cambian (sorteo aparte).
//  3. Reparto: ~30 % de planetas en los arquetipos nuevos.
//  4. Los surcos por pendiente: media ~0, sin costuras.
//
//     node server/tests/terreno_v5.js
const path = require('path');
const T = require('../planet_terrain.js');
const V4 = require(path.join(__dirname, '..', '..', '_copias', 'terreno_v4_2026-10-15', 'planet_terrain.js'));
let fallos = 0;
const mal = (m) => { console.log('FALLA: ' + m); fallos++; };
let s = 7;
const r = () => { s = (s * 48271) % 2147483647; return s / 2147483647; };

// 1 y 2
let mx = 0, comparados = 0, camposMal = 0;
const CAMPOS = ['arquetipo', 'montes', 'pot', 'alto', 'filo', 'roquedo', 'roqPeldanos', 'terrazas', 'terrPeldanos', 'escala', 'warp', 'peine', 'micro'];
for (let b = 10; b <= 900; b++) {
    const sd = b / 10, c5 = T.caracter(sd);
    if (c5.arquetipo >= T.ARQUETIPOS.length) continue;
    const c4 = V4.caracter(sd);
    for (const k of CAMPOS) if (c4[k] !== c5[k]) camposMal++;
    if (b % 9) continue;
    const sinSello = Object.assign({}, c5, { erosion: 0 });
    for (let i = 0; i < 300; i++) {
        const z = r() * 2 - 1, a = r() * 6.283185, q = Math.sqrt(1 - z * z);
        const n = [q * Math.cos(a), z, q * Math.sin(a)];
        for (const R of [7000, 200000]) {
            const f = T.escalaRelieve(R);
            const v5 = T._elevacionContinentes(n[0], n[1], n[2], sd, 0, sinSello, f, R);
            const v4 = V4.planetElevation(n[0], n[1], n[2], sd, R);
            mx = Math.max(mx, Math.abs(v5 - v4)); comparados++;
        }
    }
}
console.log('v5 sin sello frente a la v4: %d puntos, diferencia maxima %s', comparados, mx);
if (mx > 1e-12) mal('la v5 sin sello no da la v4');
console.log('parametros de la v4 cambiados en planetas que conservan arquetipo: %d', camposMal);
if (camposMal) mal('el sorteo de la v5 ha movido parametros de la v4');

// 3
const cuenta = new Array(T.NOMBRES_ARQUETIPO.length).fill(0);
let total = 0;
for (let b = 10; b <= 9000; b++) { cuenta[T.caracter(b / 10).arquetipo]++; total++; }
console.log('reparto:', T.NOMBRES_ARQUETIPO.map((nm, i) => nm + ' ' + (100 * cuenta[i] / total).toFixed(1) + '%').join(', '));
const nuevos = (cuenta[5] + cuenta[6]) / total;
if (nuevos < 0.27 || nuevos > 0.33) mal('los arquetipos nuevos no rondan el 30 %: ' + nuevos);

// 4. Surcos: media ~0 donde los hay, y SIN COSTURAS. Una costura es un salto
//    que no mengua al acercar los puntos: se mide la mayor pendiente a 2 cm a
//    lo largo de meridianos que cruzan la latitud de 64 grados y las zonas de
//    mezcla del triplanar. Un surco empinado de verdad no pasa de unos m/m.
const car = T.caracter(87.7);
let sm = 0, s2 = 0, n = 0;
for (let i = 0; i < 20000; i++) {
    const z = r() * 2 - 1, a = r() * 6.283185, q = Math.sqrt(1 - z * z);
    const v = T._surcos(q * Math.cos(a), z, q * Math.sin(a), 87.7, 0, car, 1, 7000);
    if (v !== 0) { sm += v; s2 += v * v; n++; }
}
const media = sm / n, rms = Math.sqrt(s2 / n);
console.log('surcos: en %s%% de los puntos, media %s m, rms %s m', (100 * n / 20000).toFixed(1), media.toFixed(2), rms.toFixed(2));
if (Math.abs(media) > 0.25 * rms) mal('los surcos no tienen media ~0');
if (rms < 1.5) mal('los surcos casi no existen');
let peor = 0, donde = null;
for (const [cx, cz] of [[0.6, 0.8], [0.8, -0.6], [-0.3, 0.95], [0.999, 0.04]]) {
    for (let k = 0; k < 30000; k++) {
        const t = -1.55 + 3.1 * k / 30000, t2 = t + 0.02 / 7000;
        const v = T._surcos(Math.cos(t) * cx, Math.sin(t), Math.cos(t) * cz, 87.7, 0, car, 1, 7000);
        const w = T._surcos(Math.cos(t2) * cx, Math.sin(t2), Math.cos(t2) * cz, 87.7, 0, car, 1, 7000);
        const g = Math.abs(w - v) / 0.02;
        if (g > peor) { peor = g; donde = [cx, cz, t.toFixed(5)]; }
    }
}
console.log('mayor pendiente de los surcos a 2 cm: %s m/m en %j', peor.toFixed(2), donde);
if (peor > 8.0) mal('costura en los surcos');

console.log(fallos ? 'FALLOS: ' + fallos : 'TODO CORRECTO');
process.exit(fallos ? 1 : 0);
