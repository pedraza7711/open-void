// Mapas de relieve sombreado de los caracteres del prototipo.
//   node tools/relieve_proto/mapas.js <dir_salida>
'use strict';
const { elevacion, listaCrateres, AMP, MIN_H } = require('./relieve_v4');
const { guarda } = require('./png');
const path = require('path');
const SAL = process.argv[2] || '.';
const R = 7000, SEA = 0.30, SEED = 3.7;

const PRESETS = {
  '0_actual': {},
  '1_colinas_erosion': { erosion: 1.0, escala: 1.0, pot: 1.2, mw: 0.55, rl: 0.55, montes_extra: -0.15 },
  '2_alpino': { erosion: 1.0, montes_extra: 0.35, pot: 1.6, mw: 0.42, rl: 0.75, filo: 0.04 },
  '3_mesetas': { roquedo: 0.85, peldanos: 4, pot: 1.0, amp: 1.0 },
  '4_eolico': { eolica: 1.0, pot: 1.6, amp: 0.8, montes_extra: -0.1 },
  '5_crateres': { crateres: listaCrateres(SEED, 500, 40, 1600), pot: 1.2, amp: 0.45, montes_extra: -0.3, mar: 0.0 },
  '6_estratos': { terrazas: 0.75, peldanos: 9, erosion: 0.5, pot: 1.3 },
};

function color(h, sea) {
  if (sea > 0 && h <= sea) { const t = h / sea; return [20 + 40 * t, 60 + 70 * t, 110 + 60 * t]; }
  const t = Math.max(0, (h - sea) / (1 - sea));
  const st = [[0, [150, 160, 100]], [0.15, [120, 140, 80]], [0.35, [170, 150, 105]], [0.6, [140, 125, 110]], [1, [235, 235, 235]]];
  for (let i = 1; i < st.length; i++) if (t <= st[i][0]) {
    const u = (t - st[i - 1][0]) / (st[i][0] - st[i - 1][0]); const a = st[i - 1][1], b = st[i][1];
    return a.map((v, k) => v + (b[k] - v) * u);
  }
  return [235, 235, 235];
}
function radio(n, est) { const h = elevacion(n[0], n[1], n[2], SEED, est, R); return { r: R + MIN_H + Math.max(h, est.mar ?? SEA) * R * AMP, h, sea: est.mar ?? SEA }; }
const norm = v => { const l = Math.hypot(...v); return v.map(x => x / l); };

// Parche plano de `lado` metros alrededor de n0.
function parche(n0, est, lado, W) {
  const e1 = norm([n0[2], 0, -n0[0]]), e2 = norm([n0[1] * e1[2] - n0[2] * e1[1], n0[2] * e1[0] - n0[0] * e1[2], n0[0] * e1[1] - n0[1] * e1[0]]);
  const H = new Float64Array(W * W), HH = new Float64Array(W * W);
  for (let j = 0; j < W; j++) for (let i = 0; i < W; i++) {
    const u = (i / (W - 1) - 0.5) * lado / R, v = (j / (W - 1) - 0.5) * lado / R;
    const n = norm([n0[0] + e1[0] * u + e2[0] * v, n0[1] + e1[1] * u + e2[1] * v, n0[2] + e1[2] * u + e2[2] * v]);
    const q = radio(n, est); H[j * W + i] = q.r; HH[j * W + i] = q.h;
  }
  const px = lado / (W - 1), rgb = Buffer.alloc(W * W * 3);
  const L = norm([-0.6, 0.55, 0.6]);
  for (let j = 0; j < W; j++) for (let i = 0; i < W; i++) {
    const a = H[j * W + Math.max(0, i - 1)], b = H[j * W + Math.min(W - 1, i + 1)];
    const c = H[Math.max(0, j - 1) * W + i], d = H[Math.min(W - 1, j + 1) * W + i];
    const nn = norm([-(b - a) / (2 * px), -(d - c) / (2 * px), 1]);
    const sh = Math.max(0, nn[0] * L[0] + nn[1] * L[1] + nn[2] * L[2]);
    const col = color(HH[j * W + i], est.mar ?? SEA), k = 0.25 + 0.95 * sh;
    for (let t = 0; t < 3; t++) rgb[(j * W + i) * 3 + t] = Math.max(0, Math.min(255, col[t] * k));
  }
  return rgb;
}
// Mapa global equirectangular.
function globo(est, W, Hh) {
  const rgb = Buffer.alloc(W * Hh * 3), H = new Float64Array(W * Hh), HH = new Float64Array(W * Hh);
  for (let j = 0; j < Hh; j++) for (let i = 0; i < W; i++) {
    const lat = (0.5 - (j + 0.5) / Hh) * Math.PI, lon = ((i + 0.5) / W) * 2 * Math.PI;
    const q = radio([Math.cos(lat) * Math.cos(lon), Math.sin(lat), Math.cos(lat) * Math.sin(lon)], est);
    H[j * W + i] = q.r; HH[j * W + i] = q.h;
  }
  const px = 2 * Math.PI * R / W;
  for (let j = 0; j < Hh; j++) for (let i = 0; i < W; i++) {
    const a = H[j * W + (i + W - 1) % W], b = H[j * W + (i + 1) % W];
    const c = H[Math.max(0, j - 1) * W + i], d = H[Math.min(Hh - 1, j + 1) * W + i];
    const cl = Math.max(0.2, Math.cos((0.5 - (j + 0.5) / Hh) * Math.PI));
    const nn = norm([-(b - a) / (2 * px * cl), -(d - c) / (2 * px), 1]);
    const sh = Math.max(0, -0.6 * nn[0] + 0.55 * nn[1] + 0.6 * nn[2]);
    const col = color(HH[j * W + i], est.mar ?? SEA), k = 0.3 + 0.9 * sh;
    for (let t = 0; t < 3; t++) rgb[(j * W + i) * 3 + t] = Math.max(0, Math.min(255, col[t] * k));
  }
  return rgb;
}
// Un punto de tierra adentro, igual para todos (con la mascara de siempre).
function puntoTierra() {
  let mejor = null, mp = -1;
  for (let j = 0; j < 60; j++) for (let i = 0; i < 120; i++) {
    const lat = (0.5 - (j + 0.5) / 60) * Math.PI * 0.7, lon = (i / 120) * 2 * Math.PI;
    const n = [Math.cos(lat) * Math.cos(lon), Math.sin(lat), Math.cos(lat) * Math.sin(lon)];
    const h = elevacion(n[0], n[1], n[2], SEED, {}, R);
    const p = -Math.abs(h - 0.55);
    if (p > mp) { mp = p; mejor = n; }
  }
  return mejor;
}
const n0 = puntoTierra();
const solo = process.env.SOLO ? process.env.SOLO.split(',') : null;
for (const [nombre, est] of Object.entries(PRESETS)) {
  if (solo && !solo.some(s => nombre.startsWith(s))) continue;
  const t0 = Date.now();
  guarda(path.join(SAL, nombre + '_globo.png'), 480, 240, globo(est, 480, 240));
  guarda(path.join(SAL, nombre + '_16km.png'), 360, 360, parche(n0, est, 16000, 360));
  guarda(path.join(SAL, nombre + '_4km.png'), 360, 360, parche(n0, est, 4000, 360));
  console.log(nombre, (Date.now() - t0) + ' ms');
}
