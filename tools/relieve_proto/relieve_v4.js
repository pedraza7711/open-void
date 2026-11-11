// PROTOTIPO del relieve v4: CARACTER por planeta. No lo usa el juego todavia.
// Misma estructura que planetElevation() de server/planet_terrain.js (mascara
// continental + relieve), con un `est` que decide la mezcla de formas y los
// procesos: colinas, sierras, roquedo en mesetas, erosion hidraulica (fbm
// amortiguado por la pendiente), erosion eolica (yardangs y dunas), crateres
// y terrazas. Todo con sin/cos/pow/abs/sqrt/floor, como la funcion de verdad.
'use strict';
const DOMAIN = 4.2, AMP = 0.045, MIN_H = 18.0;

function gy(x, y, z) {
  return (Math.sin(x) * Math.cos(y) + Math.sin(y) * Math.cos(z) + Math.sin(z) * Math.cos(x)) / 1.5;
}
// Giroide con su gradiente (para la erosion).
function gyd(x, y, z) {
  const sx = Math.sin(x), cx = Math.cos(x), sy = Math.sin(y), cy = Math.cos(y), sz = Math.sin(z), cz = Math.cos(z);
  return [(sx * cy + sy * cz + sz * cx) / 1.5, (cx * cy - sz * sx) / 1.5, (-sx * sy + cy * cz) / 1.5, (-sy * sz + cz * cx) / 1.5];
}
function rot(x, y, z) {
  return [0.80 * y + 0.60 * z, -0.80 * x + 0.36 * y - 0.48 * z, -0.60 * x - 0.48 * y + 0.64 * z];
}
const sat = v => Math.max(0, Math.min(1, v));
const ss = (a, b, v) => { const t = sat((v - a) / (b - a)); return t * t * (3 - 2 * t); };
function terraza(x, n, d) {
  const f = x * n, i = Math.floor(f);
  let r = sat((f - i - (1 - d)) / d); r = r * r * (3 - 2 * r);
  return (i + r) / n + (1 - d) / (2 * n);
}
function cresta(g, k) { let r = 1 + k - Math.sqrt(g * g + k * k); return r * r; }

// Erosion hidraulica "de pega" (fbm de Inigo Quilez amortiguado por la
// derivada acumulada): donde las octavas grandes ya inclinan, las finas se
// apagan -laderas lisas surcadas- y en los llanos y cumbres sobreviven.
function erosionado(px, py, pz, oct, fuerza) {
  let x = px, y = py, z = pz, a = 0.5, f = 0, dx = 0, dy = 0, dz = 0, fr = 1;
  for (let i = 0; i < oct; i++) {
    const g = gyd(x + 1.3 * i, y + 2.7 * i, z + 0.9 * i);
    dx += g[1] * fr; dy += g[2] * fr; dz += g[3] * fr;
    f += a * g[0] / (1 + fuerza * (dx * dx + dy * dy + dz * dz));
    [x, y, z] = rot(x, y, z); x *= 2.03; y *= 2.03; z *= 2.03; a *= 0.5; fr *= 2.03 * 0.5;
  }
  return f; // ~[-0.7, 0.7]
}

// Crateres: lista fija sacada de la semilla con un generador EXACTO en doble
// (Park-Miller: 48271 * x < 2^47, sin redondeo en JS ni en GDScript).
function listaCrateres(semilla, n, rmin, rmax) {
  let s = (Math.floor(semilla * 1000) % 2147483646) + 1;
  const rnd = () => { s = (s * 48271) % 2147483647; return s / 2147483647; };
  const L = [];
  for (let i = 0; i < n; i++) {
    const z = rnd() * 2 - 1, ph = rnd() * Math.PI * 2, r = Math.sqrt(1 - z * z);
    const t = Math.pow(rnd(), 3.0);
    L.push({ x: r * Math.cos(ph), y: z, z: r * Math.sin(ph), rm: rmin * Math.pow(rmax / rmin, t) });
  }
  return L;
}
// Perfil de un crater en metros, d = distancia / radio.
function perfilCrater(d, rm) {
  const D = 2 * rm;
  const hondo = Math.min(rm > 900 ? 0.09 * D : 0.18 * D, 150);
  const borde = hondo * 0.28;
  if (d < 1) {
    let h = hondo * (d * d - 1) + (borde + hondo * 0) * Math.pow(d, 6) + 0;
    h = -hondo + (hondo + borde) * Math.pow(d, 2.2);
    if (rm > 900) h += hondo * 0.55 * Math.pow(sat(1 - d / 0.22), 2); // pico central
    // fondo plano en los grandes
    if (rm > 900) h = Math.max(h, -hondo * 0.8);
    return h;
  }
  const e = sat(1 - (d - 1) / 1.4);
  return borde * e * e * e;
}

function elevacion(nx, ny, nz, seed, est, R) {
  const s = seed;
  const rx = nx * DOMAIN + s, ry = ny * DOMAIN + s * 0.7, rz = nz * DOMAIN - s * 1.3;
  const px = rx + Math.sin(ry * 1.7 + 2.1) * Math.cos(rz * 1.3) * 0.80;
  const py = ry + Math.sin(rz * 1.9 + 4.3) * Math.cos(rx * 1.1) * 0.80;
  const pz = rz + Math.sin(rx * 2.3 + 1.7) * Math.cos(ry * 1.5) * 0.80;
  let mask = (Math.sin(px * 1.15) * Math.cos(pz * 0.95) + 0.55 * Math.sin(pz * 1.9 + py * 1.5) * Math.cos(px * 1.35)) / 1.55;
  mask = sat(mask * 0.5 + (est.mar_bias ?? 0.40));
  mask = mask * mask * (3 - 2 * mask); mask = mask * mask * (3 - 2 * mask);

  // Escala horizontal del caracter: un mundo de sierras grandes o de lomas menudas.
  const E = est.escala ?? 1.0;
  const qx0 = px * E, qy0 = py * E, qz0 = pz * E;
  const qx = qx0 + gy(qx0 * 3.1 + 1.7, qy0 * 3.1 + 9.2, qz0 * 3.1 + 4.4) * 0.14;
  const qy = qy0 + gy(qy0 * 3.3 + 5.1, qz0 * 3.3 + 2.8, qx0 * 3.3 + 7.6) * 0.14;
  const qz = qz0 + gy(qz0 * 2.9 + 8.3, qx0 * 2.9 + 3.9, qy0 * 2.9 + 6.1) * 0.14;
  const [ax, ay, az] = rot(qx, qy, qz), [bx, by, bz] = rot(ax, ay, az), [cx, cy, cz] = rot(bx, by, bz);

  let montes = sat((gy(qx * 1.25 + 11, qy * 1.25 + 3, qz * 1.25 + 7) + 0.10 + (est.montes_extra ?? 0)) / 0.70);
  montes = montes * montes * (3 - 2 * montes);

  const k = est.filo ?? 0.08;
  const r1 = cresta(gy(ax * 4.3 + 0.3, ay * 4.3 + 1.9, az * 4.3 + 5.2), k);
  const r2 = cresta(gy(bx * 9.1 + 4.1, by * 9.1 + 0.7, bz * 9.1 + 2.6), k);
  const r3 = cresta(gy(cx * 19.3 + 1.3, cy * 19.3 + 6.6, cz * 19.3 + 3.9), k);
  const crestas = r1 * 0.58 + r2 * r1 * 0.30 + r3 * r2 * 0.12;
  const c1 = gy(bx * 11 + 2.2, by * 11 + 5.5, bz * 11 + 0.9), c2 = gy(cx * 23 + 6.1, cy * 23 + 3.3, cz * 23 + 8.8), c3 = gy(ax * 47 + 9.4, ay * 47 + 2.8, az * 47 + 4.7);
  const colinas = 0.5 + 0.5 * (c1 * 0.58 + c2 * 0.40 + c3 * 0.24);
  const detalle = gy(cx * 71 + 3.7, cy * 71 + 8.1, cz * 71 + 1.2) * 0.6 + gy(bx * 113 + 7.9, by * 113 + 4.4, bz * 113 + 6.3) * 0.4;

  // Base de siempre (v3) y sus variantes.
  let rel = colinas * 0.70 * (1 - montes) + (crestas * 0.92 + colinas * 0.20) * montes + detalle * 0.03;

  // Erosion hidraulica: sustituye parte del relieve por el fbm erosionado,
  // que pesa mas en las sierras (es donde corre el agua con fuerza).
  const eh = est.erosion ?? 0;
  if (eh > 0) {
    const ero = 0.5 + 0.75 * erosionado(ax * 6.0 + 3.1, ay * 6.0 + 0.4, az * 6.0 + 7.7, 6, 1.6 + 2.5 * eh);
    // Cauces: el ridged INVERTIDO de una octava media, solo en laderas.
    const cau = Math.pow(Math.abs(gy(bx * 26 + 1.1, by * 26 + 4.2, bz * 26 + 8.3)), 0.6);
    const base = rel;
    rel = base * (1 - eh * 0.85) + (ero * (0.45 + 0.75 * montes)) * eh * 0.85;
    rel -= eh * 0.06 * (1 - cau) * ss(0.25, 0.6, base);
  }

  // Roquedo: mesetas en terrazas sobre un campo de dos octavas.
  const rq = est.roquedo ?? 0;
  if (rq > 0) {
    const m = gy(bx * 7.5 + 2.4, by * 7.5 + 6.1, bz * 7.5 + 0.8) * 0.7 + gy(cx * 16 + 5.5, cy * 16 + 1.4, cz * 16 + 3.3) * 0.3;
    const mesa = terraza(ss(-0.15, 0.55, m), est.peldanos ?? 4, 0.16);
    rel = rel * (1 - rq) + (0.12 + mesa * 0.78 + detalle * 0.02) * rq;
  }

  // Afilado: >1 hunde valles y afila cumbres.
  rel = Math.pow(sat(rel), est.pot ?? 1.35);

  // Terrazas en todo el relieve (estratos expuestos).
  const tz = est.terrazas ?? 0;
  if (tz > 0) rel = rel * (1 - tz) + terraza(rel, est.peldanos ?? 7, 0.25) * tz;

  // Erosion eolica: yardangs (lomos alargados con el viento) y dunas
  // asimetricas en las tierras bajas.
  const eo = est.eolica ?? 0;
  if (eo > 0) {
    const wx = 0.62, wy = 0.20, wz = 0.76; // eje del viento (unitario)
    const al = px * wx + py * wy + pz * wz;
    const st = 0.18; // estirado: compresion a lo largo del viento
    const ux = px - wx * al * (1 - st), uy = py - wy * al * (1 - st), uz = pz - wz * al * (1 - st);
    const yard = Math.pow(cresta(gy(ux * 30 + 1.0, uy * 30 + 2.0, uz * 30 + 3.0), 0.05), 1.6);
    const ph = al * 95 + gy(px * 9, py * 9, pz * 9) * 4.0;
    const w0 = 0.5 + 0.5 * Math.sin(ph + 0.9 * Math.sin(ph)); // barlovento suave, sotavento brusco
    const duna = w0 * w0;
    const bajo = 1 - ss(0.25, 0.55, rel);
    rel += eo * (yard * 0.10 * (1 - bajo * 0.5) + duna * 0.035 * bajo);
  }

  const amp = est.amp ?? 1.0;
  // Reparto entre mascara y relieve: un mundo alpino cede altura de la
  // plataforma continental a las sierras.
  let h = mask * (est.mw ?? 0.645) + rel * (0.06 + (est.rl ?? 0.38) * amp * mask);

  // Crateres (en metros, sumados encima).
  const cr = est.crateres;
  if (cr) {
    let dm = 0;
    for (const c of cr) {
      const ex = nx - c.x, ey = ny - c.y, ez = nz - c.z;
      const dd = Math.sqrt(ex * ex + ey * ey + ez * ez) * R / c.rm;
      if (dd < 2.4) dm += perfilCrater(dd, c.rm);
    }
    h += dm / (R * AMP);
  }
  return Math.max(0, Math.min(1, h));
}

module.exports = { elevacion, listaCrateres, DOMAIN, AMP, MIN_H };
