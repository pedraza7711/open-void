// Mapas de relieve sombreado con la funcion REAL del servidor (planet_terrain.js):
// planeta entero, 16 km y 4 km de cada semilla, y una hoja con todas.
//   node tools/relieve_proto/mapas_v4.js <dir> <semilla:mar,semilla:mar,...> [NEUTRO=1]
'use strict';
const path = require('path');
const T = require('../../server/planet_terrain.js');
const { guarda } = require('./png');
const SAL = process.argv[2] || '.';
const LISTA = (process.argv[3] || '3.7:0.30').split(',').map(x => x.split(':').map(Number));
const R = 7000;
const neutro = process.env.NEUTRO === '1';
const elev = (n, sd) => neutro && T.forma(sd) === 'normal'
    ? T._elevacionContinentes(n[0], n[1], n[2], sd, 0, T.CARACTER_NEUTRO) : T.planetElevation(n[0], n[1], n[2], sd);

function color(h, sea) {
    if (sea > 0 && h <= sea) { const t = h / sea; return [20 + 40 * t, 60 + 70 * t, 110 + 60 * t]; }
    const t = Math.max(0, (h - sea) / (1.0 - sea));
    const st = [[0, [150, 160, 100]], [0.15, [120, 140, 80]], [0.35, [170, 150, 105]], [0.6, [140, 125, 110]], [0.85, [235, 235, 235]], [2, [255, 255, 255]]];
    for (let i = 1; i < st.length; i++) if (t <= st[i][0]) {
        const u = (t - st[i - 1][0]) / (st[i][0] - st[i - 1][0]); const a = st[i - 1][1], b = st[i][1];
        return a.map((v, k) => v + (b[k] - v) * u);
    }
    return [255, 255, 255];
}
const norm = v => { const l = Math.hypot(...v); return v.map(x => x / l); };
function sombrea(H, HH, W, Hh, pxX, pxY, sea, envolver) {
    const rgb = Buffer.alloc(W * Hh * 3), L = norm([-0.6, 0.55, 0.6]);
    for (let j = 0; j < Hh; j++) for (let i = 0; i < W; i++) {
        const il = envolver ? (i + W - 1) % W : Math.max(0, i - 1), ir = envolver ? (i + 1) % W : Math.min(W - 1, i + 1);
        const a = H[j * W + il], b = H[j * W + ir], c = H[Math.max(0, j - 1) * W + i], d = H[Math.min(Hh - 1, j + 1) * W + i];
        const nn = norm([-(b - a) / (2 * pxX(j)), -(d - c) / (2 * pxY), 1]);
        const sh = Math.max(0, nn[0] * L[0] + nn[1] * L[1] + nn[2] * L[2]);
        const col = color(HH[j * W + i], sea), k = 0.25 + 0.95 * sh;
        for (let t = 0; t < 3; t++) rgb[(j * W + i) * 3 + t] = Math.max(0, Math.min(255, col[t] * k));
    }
    return rgb;
}
function rad(h, sea) { return R + T.MIN_HEIGHT + Math.max(h, sea) * R * T.AMPLITUDE_RATIO; }
function globo(sd, sea, W, Hh) {
    const H = new Float64Array(W * Hh), HH = new Float64Array(W * Hh);
    for (let j = 0; j < Hh; j++) for (let i = 0; i < W; i++) {
        const lat = (0.5 - (j + 0.5) / Hh) * Math.PI, lon = ((i + 0.5) / W) * 2 * Math.PI;
        const h = elev([Math.cos(lat) * Math.cos(lon), Math.sin(lat), Math.cos(lat) * Math.sin(lon)], sd);
        H[j * W + i] = rad(h, sea); HH[j * W + i] = h;
    }
    const px = 2 * Math.PI * R / W;
    return sombrea(H, HH, W, Hh, j => px * Math.max(0.2, Math.cos((0.5 - (j + 0.5) / Hh) * Math.PI)), px, sea, true);
}
function parche(sd, sea, n0, lado, W) {
    const e1 = norm([n0[2], 0, -n0[0]]), e2 = norm([n0[1] * e1[2] - n0[2] * e1[1], n0[2] * e1[0] - n0[0] * e1[2], n0[0] * e1[1] - n0[1] * e1[0]]);
    const H = new Float64Array(W * W), HH = new Float64Array(W * W);
    for (let j = 0; j < W; j++) for (let i = 0; i < W; i++) {
        const u = (i / (W - 1) - 0.5) * lado / R, v = (j / (W - 1) - 0.5) * lado / R;
        const n = norm([n0[0] + e1[0] * u + e2[0] * v, n0[1] + e1[1] * u + e2[1] * v, n0[2] + e1[2] * u + e2[2] * v]);
        const h = elev(n, sd); H[j * W + i] = rad(h, sea); HH[j * W + i] = h;
    }
    const px = lado / (W - 1);
    return sombrea(H, HH, W, W, () => px, px, sea, false);
}
// El punto de tierra mas alta de una rejilla gruesa (donde se ve el caracter).
function puntoAlto(sd, sea) {
    let mejor = null, mp = -1;
    for (let j = 0; j < 50; j++) for (let i = 0; i < 100; i++) {
        const lat = (0.5 - (j + 0.5) / 50) * Math.PI * 0.75, lon = (i / 100) * 2 * Math.PI;
        const n = [Math.cos(lat) * Math.cos(lon), Math.sin(lat), Math.cos(lat) * Math.sin(lon)];
        const h = elev(n, sd);
        if (h > mp) { mp = h; mejor = n; }
    }
    return mejor;
}
const resumen = [];
for (const [sd, sea] of LISTA) {
    const t0 = Date.now();
    const n0 = puntoAlto(sd, sea);
    const id = String(sd).replace('.', '_');
    guarda(path.join(SAL, id + '_globo.png'), 480, 240, globo(sd, sea, 480, 240));
    guarda(path.join(SAL, id + '_16km.png'), 360, 360, parche(sd, sea, n0, 16000, 360));
    guarda(path.join(SAL, id + '_4km.png'), 360, 360, parche(sd, sea, n0, 4000, 360));
    const c = T.forma(sd) === 'normal' ? T.caracter(sd) : null;
    // Altura maxima y tierra por encima del mar, con una rejilla global.
    let hmax = 0, tierra = 0, tot = 0;
    for (let j = 0; j < 120; j++) for (let i = 0; i < 240; i++) {
        const lat = (0.5 - (j + 0.5) / 120) * Math.PI, lon = (i / 240) * 2 * Math.PI, cl = Math.cos(lat);
        const h = elev([cl * Math.cos(lon), Math.sin(lat), cl * Math.sin(lon)], sd);
        hmax = Math.max(hmax, h); tot += cl; if (h > sea) tierra += cl;
    }
    const etiqueta = (c ? (neutro ? 'v3' : T.NOMBRES_ARQUETIPO[c.arquetipo]) : T.forma(sd)) + '  ·  semilla ' + sd
        + '  ·  cumbre ' + Math.round((hmax - sea) * R * T.AMPLITUDE_RATIO) + ' m  ·  tierra ' + Math.round(100 * tierra / tot) + ' %';
    resumen.push(id + '=' + etiqueta);
    console.log(etiqueta, (Date.now() - t0) + ' ms');
}
require('fs').writeFileSync(path.join(SAL, 'etiquetas.txt'), resumen.join('|'));
