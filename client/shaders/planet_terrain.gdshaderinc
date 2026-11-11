// ============================================================
//  TERRENO PLANETARIO - REPLICA DE server/planet_terrain.js
//
//  Se usa para la esfera lejana. La malla de aterrizaje se genera
//  en GDScript con PlanetTerrain.gd, que es la version de doble
//  precision; esta trabaja en float32, pero la diferencia sobre
//  un relieve de ~315 unidades es de milesimas.
//
//  Las tres implementaciones deben cambiarse a la vez:
//    server/planet_terrain.js
//    client/scripts/PlanetTerrain.gd
//    client/shaders/planet_terrain.gdshaderinc  (este archivo)
// ============================================================

const float PT_DOMAIN = 4.2;
const float PT_MIN_HEIGHT = 18.0;
const float PT_AMPLITUDE_RATIO = 0.045;

const float PT_MASK_NORM = 1.55;
// Sesgo del centro de la mascara. 0.50 daba un 34% de oceano: pocos
// mares y continentes pegados. 0.40 deja un 55%.
const float PT_MASK_BIAS = 0.40;
const float PT_MASK_WEIGHT = 0.645;
const float PT_RELIEF_BASE = 0.06;
const float PT_RELIEF_LAND = 0.38;

// ------------------------------------------------------------
//  RELIEVE v2 -replica de _relieve() en server/planet_terrain.js-
//  Giroides en vez de senos de onda plana. El porque, alli.
// ------------------------------------------------------------
const float PT_CRESTA_K = 0.08;
const float PT_CRESTA_MEAN = 0.39434;

// Redondeo que crece con la celda y media compensada (ver _cresta en
// server/planet_terrain.js).
float _pt_cresta_media(float k) {
	return 0.330678 + k * (0.863483 + k * (-0.889270 + k * (0.733610 + k * -0.324525)));
}

float _pt_cresta(float g, float onda, float c, float k0) {
	float k = k0;
	if (c > 7.0) {
		k = min(0.6, max(k0, 24.0 * (c - 7.0) / onda));
	}
	float r = 1.0 + k - sqrt(g * g + k * k);
	r = r * r;
	return r - (_pt_cresta_media(k) - _pt_cresta_media(k0));
}

// ------------------------------------------------------------
//  CARACTER (v4) -replica de caracter() en server/planet_terrain.js-
//  Hash de enteros de 32 bits (uint): exacto, igual que en JS y GDScript.
//  Las decisiones (arquetipo, peldaños) van con enteros; los valores
//  continuos, en float32, difieren del doble en ~1e-7 (solo dibujo).
// ------------------------------------------------------------
const float PT_H_MAX = 1.9;
const float PT_ALTO_K = 0.90;
const float PT_PICO_DESDE = 0.35;
const float PT_ROQ_TABICA = 0.70;  // v7: antes 0,16 (ver el servidor)
const float PT_TERR_TABICA = 0.60;
const float PT_ESCALON_LOD = 5.0;

struct PtCar {
	float montes;
	float pot;
	float alto;
	float filo;
	float roquedo;
	float roq_n;
	float terrazas;
	float terr_n;
	float escala;
	float warp;
	float peine;
	float micro;
	float torsion;
	float surcos;
	float erosion;
};

uint _pt_hash32(uint x) {
	x = ((x >> 16u) ^ x) * 73244475u;
	x = ((x >> 16u) ^ x) * 73244475u;
	return (x >> 16u) ^ x;
}

uint _pt_e(uint base, uint k) {
	return _pt_hash32(base * 16u + k) & 65535u;
}

float _pt_u(uint base, uint k) {
	return float(_pt_e(base, k)) / 65535.0;
}

float _pt_rango(uint base, uint k, float a, float b) {
	return a + (b - a) * _pt_u(base, k);
}

PtCar pt_caracter(float seed_value) {
	uint base = uint(round(abs(seed_value) * 10.0));
	int arq = 4;
	// v5: un 30 % va a los arquetipos de las recetas de TrueTERRAIN (5 y 6),
	// con sorteo aparte; el resto, exactamente el de la v4.
	if (_pt_e(base, 13u) < 19661u) {
		arq = _pt_e(base, 14u) < 32768u ? 5 : 6;
	} else {
		uint t = _pt_e(base, 0u);
		if (t < 15729u) { arq = 0; }
		else if (t < 31458u) { arq = 1; }
		else if (t < 44565u) { arq = 2; }
		else if (t < 55051u) { arq = 3; }
	}
	PtCar c;
	vec2 tor = vec2(0.0); vec2 sur = vec2(0.0); vec2 ero;
	// [montes, pot, alto, filo, roquedo, terrazas, escala, warp] de cada arquetipo.
	vec2 m; vec2 po; vec2 al; vec2 fi; vec2 ro; vec2 te; vec2 es; vec2 wa;
	if (arq == 0) {
		m = vec2(-0.30, -0.15); po = vec2(1.05, 1.25); al = vec2(0.00, 0.15); fi = vec2(0.12, 0.20);
		ro = vec2(0.0); te = vec2(0.0); es = vec2(1.05, 1.35); wa = vec2(0.45, 0.70);
	} else if (arq == 1) {
		m = vec2(0.20, 0.40); po = vec2(1.45, 1.75); al = vec2(0.65, 1.00); fi = vec2(0.05, 0.08);
		ro = vec2(0.0); te = vec2(0.0); es = vec2(0.80, 1.05); wa = vec2(0.55, 0.85);
	} else if (arq == 2) {
		m = vec2(-0.10, 0.10); po = vec2(1.00, 1.20); al = vec2(0.15, 0.40); fi = vec2(0.08, 0.12);
		ro = vec2(0.60, 0.90); te = vec2(0.0); es = vec2(0.90, 1.20); wa = vec2(0.45, 0.75);
	} else if (arq == 3) {
		m = vec2(0.00, 0.20); po = vec2(1.25, 1.45); al = vec2(0.25, 0.55); fi = vec2(0.07, 0.10);
		ro = vec2(0.0); te = vec2(0.45, 0.80); es = vec2(0.90, 1.15); wa = vec2(0.55, 0.85);
	} else if (arq == 4) {
		m = vec2(-0.10, 0.20); po = vec2(1.20, 1.45); al = vec2(0.10, 0.45); fi = vec2(0.07, 0.12);
		ro = vec2(0.00, 0.35); te = vec2(0.00, 0.30); es = vec2(0.90, 1.20); wa = vec2(0.50, 0.85);
	} else if (arq == 5) {
		m = vec2(0.10, 0.30); po = vec2(1.30, 1.60); al = vec2(0.30, 0.70); fi = vec2(0.05, 0.09);
		ro = vec2(0.0); te = vec2(0.0); es = vec2(0.85, 1.10); wa = vec2(0.55, 0.85);
		tor = vec2(0.45, 0.75);
	} else {
		m = vec2(-0.05, 0.15); po = vec2(1.10, 1.35); al = vec2(0.10, 0.35); fi = vec2(0.08, 0.14);
		ro = vec2(0.0); te = vec2(0.00, 0.35); es = vec2(0.90, 1.20); wa = vec2(0.50, 0.80);
		tor = vec2(0.00, 0.10); sur = vec2(0.40, 0.65);
	}
	if (arq == 0) { ero = vec2(0.45, 0.80); }
	else if (arq == 1) { ero = vec2(1.00, 1.50); }
	else if (arq == 2) { ero = vec2(0.70, 1.10); }
	else if (arq == 3) { ero = vec2(0.80, 1.20); }
	else if (arq == 4) { ero = vec2(0.60, 1.20); }
	else if (arq == 5) { ero = vec2(0.60, 1.00); }
	else { ero = vec2(1.00, 1.50); }
	c.montes = _pt_rango(base, 1u, m.x, m.y);
	c.pot = _pt_rango(base, 2u, po.x, po.y);
	c.alto = _pt_rango(base, 3u, al.x, al.y);
	c.filo = _pt_rango(base, 4u, fi.x, fi.y);
	c.roquedo = _pt_rango(base, 5u, ro.x, ro.y);
	c.roq_n = float(3u + (_pt_e(base, 6u) * 3u) / 65536u);
	c.terrazas = _pt_rango(base, 7u, te.x, te.y);
	c.terr_n = float(6u + (_pt_e(base, 8u) * 5u) / 65536u);
	c.escala = _pt_rango(base, 9u, es.x, es.y);
	c.warp = _pt_rango(base, 10u, wa.x, wa.y);
	c.peine = 0.20 + 0.25 * _pt_u(base, 11u);
	c.micro = 0.05 + 0.04 * _pt_u(base, 12u);
	c.torsion = _pt_rango(base, 16u, tor.x, tor.y);
	c.surcos = _pt_rango(base, 17u, sur.x, sur.y);
	c.erosion = _pt_rango(base, 15u, ero.x, ero.y);
	return c;
}

// El de la v3 (archipielago).
PtCar pt_caracter_neutro() {
	PtCar c;
	c.montes = 0.0; c.pot = 1.35; c.alto = 0.0; c.filo = 0.08; c.roquedo = 0.0; c.roq_n = 4.0;
	c.terrazas = 0.0; c.terr_n = 7.0; c.escala = 1.0; c.warp = 0.80; c.peine = 1.0; c.micro = 0.0;
	c.torsion = 0.0; c.surcos = 0.0; c.erosion = 0.0;
	return c;
}

float _pt_gy(float x, float y, float z) {
	return (sin(x) * cos(y) + sin(y) * cos(z) + sin(z) * cos(x)) / 1.5;
}

// Escalones: entero hasta PT_ESCALON_LOD, nada desde el doble (ver _pesoEscalon en el servidor).
float _pt_peso_escalon(float c) {
	return c > 0.0 ? clamp(2.0 - c / PT_ESCALON_LOD, 0.0, 1.0) : 1.0;
}

float _pt_peso(float lod, float c) {
	return c > 0.0 ? clamp(lod / c, 0.0, 1.0) : 1.0;
}

float _pt_terraza(float x, float n, float d) {
	float f = x * n;
	float i = floor(f);
	float r = clamp((f - i - (1.0 - d)) / d, 0.0, 1.0);
	r = r * r * (3.0 - 2.0 * r);
	return (i + r) / n + (1.0 - d) / (2.0 * n);
}

// grueso (v5): sin las octavas finas, solo para la pendiente de los surcos.
float _pt_relieve(float px0, float py0, float pz0, float c, PtCar car, bool grueso) {
	float esc = car.escala;
	float px = px0 * esc;
	float py = py0 * esc;
	float pz = pz0 * esc;
	float qx = px + _pt_gy(px * 3.1 + 1.7, py * 3.1 + 9.2, pz * 3.1 + 4.4) * 0.14;
	float qy = py + _pt_gy(py * 3.3 + 5.1, pz * 3.3 + 2.8, px * 3.3 + 7.6) * 0.14;
	float qz = pz + _pt_gy(pz * 2.9 + 8.3, px * 2.9 + 3.9, py * 2.9 + 6.1) * 0.14;
	// Torsion (v5, receta "Alien Ridges"; ver el servidor).
	if (car.torsion > 0.0) {
		float tx = _pt_gy(qx * 1.6 + 4.7, qy * 1.6 + 0.9, qz * 1.6 + 6.2);
		float ty = _pt_gy(qy * 1.7 + 2.3, qz * 1.7 + 7.4, qx * 1.7 + 1.1);
		float tz = _pt_gy(qz * 1.5 + 8.8, qx * 1.5 + 5.6, qy * 1.5 + 3.0);
		qx += tx * car.torsion; qy += ty * car.torsion; qz += tz * car.torsion;
	}
	float ax = 0.80 * qy + 0.60 * qz;
	float ay = -0.80 * qx + 0.36 * qy - 0.48 * qz;
	float az = -0.60 * qx - 0.48 * qy + 0.64 * qz;
	float bx = 0.80 * ay + 0.60 * az;
	float by = -0.80 * ax + 0.36 * ay - 0.48 * az;
	float bz = -0.60 * ax - 0.48 * ay + 0.64 * az;
	float cx = 0.80 * by + 0.60 * bz;
	float cy = -0.80 * bx + 0.36 * by - 0.48 * bz;
	float cz = -0.60 * bx - 0.48 * by + 0.64 * bz;

	// Deformacion de las octavas finas (ver server/planet_terrain.js).
	float fbx = bx; float fby = by; float fbz = bz;
	float fax = ax; float fay = ay; float faz = az;
	if (car.micro > 0.0 && !grueso) {
		float wx = _pt_gy(ax * 6.1 + 3.3, ay * 6.1 + 7.1, az * 6.1 + 1.9) * car.micro;
		float wy = _pt_gy(ay * 5.7 + 0.8, az * 5.7 + 4.6, ax * 5.7 + 9.0) * car.micro;
		float wz = _pt_gy(az * 6.4 + 6.2, ax * 6.4 + 2.5, ay * 6.4 + 5.3) * car.micro;
		cx += wx; cy += wy; cz += wz;
		fbx += wy; fby += wz; fbz += wx;
		fax += wz; fay += wx; faz += wy;
	}

	float montes = _pt_gy(qx * 1.25 + 11.0, qy * 1.25 + 3.0, qz * 1.25 + 7.0);
	montes = clamp((montes + 0.10 + car.montes) / 0.70, 0.0, 1.0);
	montes = montes * montes * (3.0 - 2.0 * montes);

	float k0 = car.filo;
	float media_k = _pt_cresta_media(k0);
	float r1g = _pt_gy(ax * 4.3 + 0.3, ay * 4.3 + 1.9, az * 4.3 + 5.2);
	float r1 = _pt_cresta(r1g, 2436.0 / esc, c, k0);
	float r2g = _pt_gy(bx * 9.1 + 4.1, by * 9.1 + 0.7, bz * 9.1 + 2.6);
	float r2 = _pt_cresta(r2g, 1151.0 / esc, c, k0);
	float r3 = media_k;
	if (!grueso) {
		float r3g = _pt_gy(cx * 19.3 + 1.3, cy * 19.3 + 6.6, cz * 19.3 + 3.9);
		r3 = _pt_cresta(r3g, 543.0 / esc, c, k0);
	}
	r2 = mix(media_k, r2, _pt_peso(290.0 / esc, c));
	r3 = mix(media_k, r3, _pt_peso(135.0 / esc, c));
	float crestas = r1 * 0.58 + r2 * r1 * 0.30 + r3 * r2 * 0.12;

	float c1 = _pt_gy(fbx * 11.0 + 2.2, fby * 11.0 + 5.5, fbz * 11.0 + 0.9) * _pt_peso(240.0 / esc, c);
	float c2 = _pt_gy(cx * 23.0 + 6.1, cy * 23.0 + 3.3, cz * 23.0 + 8.8) * _pt_peso(114.0 / esc, c);
	float c3 = grueso ? 0.0 : _pt_gy(fax * 47.0 + 9.4, fay * 47.0 + 2.8, faz * 47.0 + 4.7) * _pt_peso(56.0 / esc, c);
	float colinas = 0.5 + 0.5 * (c1 * 0.58 + c2 * 0.40 + c3 * 0.24);

	float d1 = grueso ? 0.0 : _pt_gy(cx * 71.0 + 3.7, cy * 71.0 + 8.1, cz * 71.0 + 1.2) * _pt_peso(37.0 / esc, c);
	float d2 = grueso ? 0.0 : _pt_gy(fbx * 113.0 + 7.9, fby * 113.0 + 4.4, fbz * 113.0 + 6.3) * _pt_peso(23.0 / esc, c);
	float detalle = d1 * 0.6 + d2 * 0.4;

	float relief = colinas * 0.70 * (1.0 - montes)
		+ (crestas * 0.92 + colinas * 0.20) * montes
		+ detalle * 0.03;

	// Roquedo: altiplanos en escalones con cantiles.
	if (car.roquedo > 0.0) {
		float mm = _pt_gy(bx * 7.5 + 2.4, by * 7.5 + 6.1, bz * 7.5 + 0.8) * 0.7
			+ (grueso ? 0.0 : _pt_gy(cx * 16.0 + 5.5, cy * 16.0 + 1.4, cz * 16.0 + 3.3) * 0.3 * _pt_peso(240.0 / esc, c));
		float t = clamp((mm + 0.15) / 0.70, 0.0, 1.0);
		t = t * t * (3.0 - 2.0 * t);
		float mesa = t + (_pt_terraza(t, car.roq_n, PT_ROQ_TABICA) - t) * _pt_peso_escalon(c);
		relief = relief * (1.0 - car.roquedo) + (0.12 + mesa * 0.78 + detalle * 0.02) * car.roquedo;
	}

	// Surcos (v5, receta "Hills" de TrueTERRAIN; ver el servidor).
	if (car.surcos > 0.0) {
		float s1 = media_k;
		float s2 = media_k;
		float w1 = _pt_peso(200.0 / esc, c);
		float w2 = _pt_peso(95.0 / esc, c);
		if (w1 > 0.0) { s1 = media_k + (_pt_cresta(_pt_gy(bx * 13.0 + 5.3, by * 13.0 + 2.2, bz * 13.0 + 7.1), 806.0 / esc, c, k0) - media_k) * w1; }
		if (w2 > 0.0 && !grueso) { s2 = media_k + (_pt_cresta(_pt_gy(fax * 27.6 + 1.6, fay * 27.6 + 8.4, faz * 27.6 + 3.7), 380.0 / esc, c, k0) - media_k) * w2; }
		float vs = s1 * 0.75 + s2 * 0.25;
		relief *= 1.0 + car.surcos * ((1.0 - vs) / (1.0 - media_k) - 1.0);
	}

	relief = pow(clamp(relief, 0.0, 1.0), car.pot);

	if (car.terrazas > 0.0) {
		relief += (_pt_terraza(relief, car.terr_n, PT_TERR_TABICA) - relief) * car.terrazas * _pt_peso_escalon(c);
	}
	return relief;
}

// La v3 mas las cumbres (ver _continentes en el servidor).
// Planetas grandes: por encima de PT_RELIEVE_RADIO el relieve guarda su tamaño
// en metros (ver RELIEVE_RADIO en server/planet_terrain.js).
const float PT_RELIEVE_RADIO = 21000.0;
float pt_escala_relieve(float radio) {
	return radio > PT_RELIEVE_RADIO ? radio / PT_RELIEVE_RADIO : 1.0;
}
// Amplitud del relieve en metros, con tope (ver amplitud() en el servidor).
float pt_amplitud(float radio) {
	return min(radio, PT_RELIEVE_RADIO) * PT_AMPLITUDE_RATIO;
}

// ------------------------------------------------------------
//  SURCOS POR PENDIENTE (v5) -replica de _surcos() en server/planet_terrain.js-
//  En float32: lo que se dibuja de lejos difiere del servidor en centimetros.
//  Cada octava se apaga del todo con la celda (o el pixel): la esfera lejana no
//  calcula nada de esto.
// ------------------------------------------------------------
const float PT_FE_METROS = 30.0;
const float PT_FE_GRAD_C = 140.0;
const float PT_FE_GRAD_PASO = 45.0;
const float PT_FE_PEND_MIN = 0.06;
const float PT_FE_PEND_MAX = 0.35;
const float PT_FE_TORCE = 0.3;
const float PT_FE_UMBRAL = 0.1;
const float PT_FE_ONDAS = 1.6;
// Fundido con la celda: entera hasta L/9,6 y nada desde L/4,8 (ver el servidor).
const float PT_FE_FUNDE = 6.0 * PT_FE_ONDAS;
// Surcos apagados en la v6 (ver SURCOS_ACTIVOS en el servidor).
const bool PT_SURCOS_ACTIVOS = false;
const float PT_DOS_PI = 6.283185307179586;

float _pt_fe_funde(float L, float c) {
	return c > 0.0 ? clamp(2.0 - c * PT_FE_FUNDE / L, 0.0, 1.0) : 1.0;
}

uint _pt_fe_hash(int ix, int iy, int k) {
	return _pt_hash32((uint(ix) * 73856093u) ^ (uint(iy) * 19349663u) ^ (uint(k) * 83492791u));
}

// (valor, derivada en a, derivada en b)
vec3 _pt_fe_onda(float a, float b, float dx, float dy, int k) {
	float fa0 = floor(a);
	float fb0 = floor(b);
	int ia = int(fa0);
	int ib = int(fb0);
	float fa = a - fa0;
	float fb = b - fb0;
	float va = 0.0; float da = 0.0; float db = 0.0; float wt = 0.0;
	for (int i = -1; i <= 1; i++) {
		for (int j = -1; j <= 1; j++) {
			uint h = _pt_fe_hash(ia + i, ib + j, k);
			float pa = fa - float(i) - float(h & 65535u) / 131072.0;
			float pb = fb - float(j) - float(h >> 16u) / 131072.0;
			float d = pa * pa + pb * pb;
			if (d >= 1.0) { continue; }
			float w = (1.0 - d) * (1.0 - d);
			float fase = PT_DOS_PI * PT_FE_ONDAS * (pa * dx + pb * dy);
			float sn = sin(fase);
			va += cos(fase) * w;
			da -= sn * dx * w;
			db -= sn * dy * w;
			wt += w;
		}
	}
	return vec3(va, PT_DOS_PI * PT_FE_ONDAS * da, PT_DOS_PI * PT_FE_ONDAS * db) / wt;
}

float _pt_fe_plano(float a, float b, float ga, float gb, int k, float w1, float w2) {
	float gl = sqrt(ga * ga + gb * gb);
	if (gl < 1e-9) { return 0.0; }
	float dx = -gb / gl;
	float dy = ga / gl;
	vec3 o1 = _pt_fe_onda(a / 220.0, b / 220.0, dx, dy, k);
	float r = o1.x * w1;
	if (w2 > 0.0) {
		float kd = PT_FE_TORCE * PT_FE_METROS / 220.0;
		float ta = ga + o1.y * kd;
		float tb = gb + o1.z * kd;
		float tl = sqrt(ta * ta + tb * tb);
		if (tl > 1e-9) { dx = -tb / tl; dy = ta / tl; }
		r += _pt_fe_onda(a / 70.0, b / 70.0, dx, dy, k + 1).x * 0.25 * w2;
	}
	return r;
}

float _pt_continentes(float rel, float mask, PtCar car) {
	float h = mask * PT_MASK_WEIGHT + rel * (PT_RELIEF_BASE + PT_RELIEF_LAND * mask);
	if (car.alto > 0.0) {
		float p = max(0.0, (rel - PT_PICO_DESDE) / (1.0 - PT_PICO_DESDE));
		h += car.alto * PT_ALTO_K * mask * p * sqrt(p);
	}
	return clamp(h, 0.0, PT_H_MAX);
}

// La elevacion sin los surcos (la de la v4) y la mascara continental.
vec2 _pt_elev_base(vec3 n, float seed_value, float c, float f, PtCar car, bool grueso) {
	float rx = n.x * PT_DOMAIN + seed_value;
	float ry = n.y * PT_DOMAIN + seed_value * 0.7;
	float rz = n.z * PT_DOMAIN - seed_value * 1.3;

	// Deformacion del dominio, con la fuerza del caracter (0,80 en la v3).
	float px = rx + sin(ry * 1.7 + 2.1) * cos(rz * 1.3) * car.warp;
	float py = ry + sin(rz * 1.9 + 4.3) * cos(rx * 1.1) * car.warp;
	float pz = rz + sin(rx * 2.3 + 1.7) * cos(ry * 1.5) * car.warp;

	// --- Mascara continental ---
	float mask =
		sin(px * 1.15) * cos(pz * 0.95)
		+ 0.55 * sin(pz * 1.9 + py * 1.5) * cos(px * 1.35);
	mask = mask / PT_MASK_NORM;
	mask = clamp(mask * 0.5 + PT_MASK_BIAS, 0.0, 1.0);
	mask = mask * mask * (3.0 - 2.0 * mask);
	mask = mask * mask * (3.0 - 2.0 * mask);

	// --- Relieve --- con solo parte de la deformacion (car.peine).
	float K = car.peine;
	float relief = _pt_relieve((rx + (px - rx) * K) * f, (ry + (py - ry) * K) * f, (rz + (pz - rz) * K) * f, c, car, grueso);
	return vec2(_pt_continentes(relief, mask, car), mask);
}

float _pt_surcos(vec3 n, float s, float c, PtCar car, float f, float R) {
	float w1 = _pt_fe_funde(220.0, c);
	if (w1 <= 0.0) { return 0.0; }
	float w2 = _pt_fe_funde(70.0, c);
	float e = PT_FE_GRAD_PASO / R;
	float A = pt_amplitud(R) / PT_FE_GRAD_PASO;
	float h0 = _pt_elev_base(n, s, PT_FE_GRAD_C, f, car, true).x;
	vec3 g0;
	g0.x = (_pt_elev_base(normalize(n + vec3(e, 0.0, 0.0)), s, PT_FE_GRAD_C, f, car, true).x - h0) * A;
	g0.y = (_pt_elev_base(normalize(n + vec3(0.0, e, 0.0)), s, PT_FE_GRAD_C, f, car, true).x - h0) * A;
	g0.z = (_pt_elev_base(normalize(n + vec3(0.0, 0.0, e)), s, PT_FE_GRAD_C, f, car, true).x - h0) * A;
	vec3 G = g0 - dot(g0, n) * n;
	float pend = length(G);
	float kp = clamp((pend - PT_FE_PEND_MIN) / (PT_FE_PEND_MAX - PT_FE_PEND_MIN), 0.0, 1.0);
	if (kp <= 0.0) { return 0.0; }
	kp = kp * kp * (3.0 - 2.0 * kp);
	float X = n.x * R + s * 311.7;
	float Y = n.y * R + s * 173.3;
	float Z = n.z * R + s * 529.1;
	vec3 a4 = n * n;
	a4 *= a4;
	float sum = a4.x + a4.y + a4.z;
	vec3 qv = min(vec3(1.0), vec3(length(G.yz), length(G.zx), length(G.xy)) / (0.6 * pend));
	a4 = max(vec3(0.0), a4 / sum - PT_FE_UMBRAL) * qv * qv;
	float r = 0.0;
	if (a4.x > 0.0) { r += _pt_fe_plano(Y, Z, G.y, G.z, 0, w1, w2) * a4.x; }
	if (a4.y > 0.0) { r += _pt_fe_plano(Z, X, G.z, G.x, 2, w1, w2) * a4.y; }
	if (a4.z > 0.0) { r += _pt_fe_plano(X, Y, G.x, G.y, 4, w1, w2) * a4.z; }
	return r / (a4.x + a4.y + a4.z) * kp * car.erosion * PT_FE_METROS;
}

// Continentes con caracter; c = celda o pixel (0 = exacto). Con los surcos (v5).
float _pt_elevacion_continentes(vec3 n, float seed_value, float c, float f, float radio) {
	PtCar car = pt_caracter(seed_value);
	vec2 hb = _pt_elev_base(n, seed_value, c, f, car, false);
	if (!PT_SURCOS_ACTIVOS || car.erosion <= 0.0 || hb.y <= 0.0) { return hb.x; }
	float R = radio > 0.0 ? radio : 7000.0;
	float e = _pt_surcos(n, seed_value, c, car, f, R);
	return clamp(hb.x + e * hb.y / pt_amplitud(R), 0.0, PT_H_MAX);
}

// ------------------------------------------------------------
//  FORMAS ESPECIALES, escondidas en el propio seed (ver server/planet_terrain.js):
//    [   0, 1000) continentes y oceanos   [1000, 2000) cañon
//    [2000, 3000) hielo                   [3000, 4000) archipielago
//    [4000, 5000) gas: sin suelo, una esfera lisa en la capa de nubes
//  Van DESPUES de _pt_relieve: el archipielago lo usa, y en GLSL una
//  funcion tiene que estar declarada antes de usarse.
// ------------------------------------------------------------
const float PT_CANYON_SEED_BASE = 1000.0;
const float PT_HIELO_SEED_BASE = 2000.0;
const float PT_ARCHIPIELAGO_SEED_BASE = 3000.0;
const float PT_GAS_SEED_BASE = 4000.0;
const float PT_FORMAS_FIN = 5000.0;
const float PT_GAS_CAPA = 0.5;

// Nivel de detalle (solo cliente): medias medidas con node, y a partir de
// que celda se funde cada rasgo. Ver PlanetTerrain.gd.
const float PT_CANYON_HONDO_MEAN = 0.3792;
const float PT_CANYON_HONDO_LOD = 40.0;
const float PT_CANYON_TERRAZA_LOD = 15.0;
const float PT_CANYON_PELDANOS = 6.0;
const float PT_CANYON_TABICA = 0.30;
const float PT_CANYON_GRANO1_LOD = 85.0;
const float PT_CANYON_GRANO2_LOD = 39.0;
const float PT_HIELO_PLACA = 0.42;
const float PT_HIELO_GRIETA_MEAN = 0.0411;
const float PT_HIELO_GRIETA_LOD = 8.0;
const float PT_HIELO_SASTRUGI_LOD = 37.0;

// 0 continentes, 1 cañon, 2 hielo, 3 archipielago, 4 gas.
int pt_forma(float seed_value) {
	if (seed_value >= PT_FORMAS_FIN || seed_value < PT_CANYON_SEED_BASE) { return 0; }
	if (seed_value < PT_HIELO_SEED_BASE) { return 1; }
	if (seed_value < PT_ARCHIPIELAGO_SEED_BASE) { return 2; }
	if (seed_value < PT_GAS_SEED_BASE) { return 3; }
	return 4;
}

float _pt_canyon_grieta(float px, float pz, float freqA, float freqB, float ancho, float warp, float fase, float fondo) {
	float a = px * freqA + sin(pz * freqB * 0.6 + 1.3 + fase) * warp;
	float b = pz * freqB - sin(px * freqA * 0.7 - 2.1 + fase) * warp;
	float v = abs(sin(a + b * 0.7));
	float t = min(1.0, v / ancho);
	t = max(0.0, (t - fondo) / (1.0 - fondo));
	return 1.0 - t * t * (3.0 - 2.0 * t);
}

// c = 0: exacto. c > 0: tamaño de pixel o de celda.
float pt_canyon_elevation_c(vec3 n, float seed_value, float c, float f) {
	float rx = n.x * PT_DOMAIN + seed_value;
	float ry = n.y * PT_DOMAIN + seed_value * 0.7;
	float rz = n.z * PT_DOMAIN - seed_value * 1.3;
	float px = rx + sin(ry * 1.7 + 2.1) * cos(rz * 1.3) * 0.80;
	float py = ry + sin(rz * 1.9 + 4.3) * cos(rx * 1.1) * 0.80;
	float pz = rz + sin(rx * 2.3 + 1.7) * cos(ry * 1.5) * 0.80;
	px *= f; py *= f; pz *= f;

	float mesa = sin(px * 0.55) * cos(pz * 0.62)
		+ 0.5 * sin(pz * 0.9 - py * 0.7) * cos(px * 0.8);
	mesa = mesa / 1.5;
	mesa = clamp(mesa * 0.5 + 0.55, 0.0, 1.0);
	mesa = mesa * mesa * (3.0 - 2.0 * mesa);
	mesa = mesa * mesa * (3.0 - 2.0 * mesa);

	float canonPral = _pt_canyon_grieta(px, pz, 0.85, 0.65, 0.55, 1.1, 0.0, 0.30);
	float afluente1 = _pt_canyon_grieta(px, pz, 1.7, 1.35, 0.40, 0.9, 3.3, 0.25);
	float afluente2 = _pt_canyon_grieta(px, pz, 2.6, 3.1, 0.28, 0.7, 6.6, 0.20);
	float hondo = clamp(max(canonPral, max(afluente1 * 0.85, afluente2 * 0.6)), 0.0, 1.0);
	hondo = PT_CANYON_HONDO_MEAN + (hondo - PT_CANYON_HONDO_MEAN) * _pt_peso(PT_CANYON_HONDO_LOD, c);

	float rampa = 1.0 - hondo * 0.92;
	float perfil = rampa + (_pt_terraza(rampa, PT_CANYON_PELDANOS, PT_CANYON_TABICA) - rampa)
		* _pt_peso(PT_CANYON_TERRAZA_LOD, c);

	float grano = _pt_gy(px * 31.0 + 2.9, py * 31.0 + 7.7, pz * 31.0 + 5.1) * 0.65 * _pt_peso(PT_CANYON_GRANO1_LOD, c)
		+ _pt_gy(px * 67.0 + 6.4, py * 67.0 + 1.8, pz * 67.0 + 3.3) * 0.35 * _pt_peso(PT_CANYON_GRANO2_LOD, c);

	float h = mesa * perfil;
	h += grano * (0.008 + 0.022 * hondo);
	return clamp(h, 0.03, 1.0);
}

float pt_ice_elevation_c(vec3 n, float seed_value, float c, float f) {
	float rx = n.x * PT_DOMAIN + seed_value;
	float ry = n.y * PT_DOMAIN + seed_value * 0.7;
	float rz = n.z * PT_DOMAIN - seed_value * 1.3;
	float px = rx + sin(ry * 1.7 + 2.1) * cos(rz * 1.3) * 0.80;
	float py = ry + sin(rz * 1.9 + 4.3) * cos(rx * 1.1) * 0.80;
	float pz = rz + sin(rx * 2.3 + 1.7) * cos(ry * 1.5) * 0.80;
	px *= f; py *= f; pz *= f;

	float placa = PT_HIELO_PLACA
		+ 0.07 * _pt_gy(px * 0.9 + 1.3, py * 0.9 + 4.2, pz * 0.9 + 2.7)
		+ 0.03 * _pt_gy(px * 2.7 + 5.5, py * 2.7 + 0.6, pz * 2.7 + 8.1);

	float g1 = _pt_canyon_grieta(px, pz, 2.1, 1.7, 0.050, 1.4, 0.5, 0.20);
	float g2 = _pt_canyon_grieta(pz, py, 3.3, 2.9, 0.042, 1.2, 2.2, 0.20);
	float g3 = _pt_canyon_grieta(py, px, 5.1, 4.4, 0.034, 1.0, 4.4, 0.15);
	float grieta = max(g1, max(g2 * 0.85, g3 * 0.65));
	grieta = PT_HIELO_GRIETA_MEAN + (grieta - PT_HIELO_GRIETA_MEAN) * _pt_peso(PT_HIELO_GRIETA_LOD, c);

	float sastrugi = _pt_gy(px * 70.0 + 3.1, py * 24.0 + 8.2, pz * 24.0 + 0.4) * _pt_peso(PT_HIELO_SASTRUGI_LOD, c);

	float h = placa * (1.0 - grieta * 0.88) + sastrugi * 0.005;
	return clamp(h, 0.0, 1.0);
}

float pt_archipelago_elevation_c(vec3 n, float seed_value, float c, float f) {
	float rx = n.x * PT_DOMAIN + seed_value;
	float ry = n.y * PT_DOMAIN + seed_value * 0.7;
	float rz = n.z * PT_DOMAIN - seed_value * 1.3;
	float px = rx + sin(ry * 1.7 + 2.1) * cos(rz * 1.3) * 0.80;
	float py = ry + sin(rz * 1.9 + 4.3) * cos(rx * 1.1) * 0.80;
	float pz = rz + sin(rx * 2.3 + 1.7) * cos(ry * 1.5) * 0.80;

	float m = _pt_gy(px * 1.7 + 2.0, py * 1.7 + 5.0, pz * 1.7 + 1.0) * 0.65
		+ _pt_gy(px * 3.9 + 7.3, py * 3.9 + 2.2, pz * 3.9 + 4.8) * 0.35;
	float isla = clamp((m - 0.27) / 0.40, 0.0, 1.0);
	isla = isla * isla * (3.0 - 2.0 * isla);

	float relief = _pt_relieve(px * f, py * f, pz * f, c, pt_caracter_neutro(), false);
	float h = 0.12 + isla * 0.34 + relief * (0.04 + 0.52 * isla);
	return clamp(h, 0.0, 1.0);
}

float _pt_forma_especial(vec3 n, float seed_value, float c, float f) {
	int fm = pt_forma(seed_value);
	if (fm == 1) { return pt_canyon_elevation_c(n, seed_value - PT_CANYON_SEED_BASE, c, f); }
	if (fm == 2) { return pt_ice_elevation_c(n, seed_value - PT_HIELO_SEED_BASE, c, f); }
	if (fm == 3) { return pt_archipelago_elevation_c(n, seed_value - PT_ARCHIPIELAGO_SEED_BASE, c, f); }
	return PT_GAS_CAPA;
}

// radio: solo cuenta por encima de PT_RELIEVE_RADIO (pt_escala_relieve).
float pt_elevation(vec3 n, float seed_value, float radio) {
	float f = pt_escala_relieve(radio);
	if (pt_forma(seed_value) != 0) {
		return _pt_forma_especial(n, seed_value, 0.0, f);
	}
	return _pt_elevacion_continentes(n, seed_value, 0.0, f, radio);
}

// Por debajo del nivel del mar devuelve la lamina de agua, no el fondo.
float pt_surface_radius(vec3 n, float planet_radius, float seed_value, float sea_level) {
	float h = max(pt_elevation(n, seed_value, planet_radius), sea_level);
	return planet_radius + PT_MIN_HEIGHT + h * pt_amplitud(planet_radius);
}

float pt_terrain_height(vec3 n, float planet_radius, float seed_value) {
	return PT_MIN_HEIGHT
		+ pt_elevation(n, seed_value, planet_radius) * pt_amplitud(planet_radius);
}

// Normal geometrica por diferencias finitas sobre la superficie desplazada.
vec3 pt_surface_normal(vec3 n, float planet_radius, float seed_value, float world_eps, float sea_level) {
	vec3 up = abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 t = normalize(cross(up, n));
	vec3 b = cross(n, t);

	float eps = world_eps / planet_radius;

	vec3 p0 = n * pt_surface_radius(n, planet_radius, seed_value, sea_level);
	vec3 nt = normalize(n + t * eps);
	vec3 nb = normalize(n + b * eps);
	vec3 pt = nt * pt_surface_radius(nt, planet_radius, seed_value, sea_level);
	vec3 pb = nb * pt_surface_radius(nb, planet_radius, seed_value, sea_level);

	vec3 nrm = normalize(cross(pt - p0, pb - p0));
	if (dot(nrm, n) < 0.0) { nrm = -nrm; }
	return nrm;
}


// Medias analiticas de pow(abs(sin x), p) sobre un periodo:
//   Gamma((p+1)/2) / (sqrt(pi) * Gamma(p/2 + 1))
const float PT_DUNES_MEAN = 0.5000;    // p = 2.0
const float PT_MICRO_MEAN = 0.5000;    // p = 2.0

// Longitud de onda de cada termino dividida por cuatro: por debajo de
// eso el accidente no llega a leerse y solo aporta centelleo.
const float PT_DUNES_LOD = 22.0;
const float PT_MICRO_LOD = 14.0;

// Elevacion con los terminos de alta frecuencia atenuados hacia su
// media. Vista desde orbita, un accidente de 86 u ocupa menos de un
// pixel y produce moire; atenuarlo conserva la altura promedio, y con
// ella la linea de costa, pero elimina el punteado.
//
// Solo para sombreado. La colision y la malla usan siempre pt_elevation.
float pt_elevation_lod(vec3 n, float seed_value, float px_size, float radio) {
	float f = pt_escala_relieve(radio);
	if (pt_forma(seed_value) != 0) {
		return _pt_forma_especial(n, seed_value, max(px_size, 0.001), f);
	}
	return _pt_elevacion_continentes(n, seed_value, max(px_size, 0.001), f, radio);
}

// Version de pt_surface_radius/pt_surface_normal que usa pt_elevation_lod en vez de
// pt_elevation. Solo para la ESFERA LEJANA (128-256 segmentos sobre un radio de 7000,
// celdas de cientos de unidades): desplazar sus vertices con precision total muestrea
// un relieve de alto contraste -sobre todo el de un canon, con paredes de hasta 300 u en
// unas pocas decenas de metros- a una frecuencia muy por debajo de la suya, y la
// interpolacion lineal entre vertices dibuja un serrucho en vez de una pared lisa.
// Fundir la ALTURA que se muestrea, no solo el color despues, es lo que arregla la
// malla misma. La colision y el parche de aterrizaje siguen usando siempre la version
// exacta: esta solo dibuja.
float pt_surface_radius_lod(vec3 n, float planet_radius, float seed_value, float sea_level, float px_size) {
	float h = max(pt_elevation_lod(n, seed_value, px_size, planet_radius), sea_level);
	return planet_radius + PT_MIN_HEIGHT + h * pt_amplitud(planet_radius);
}

vec3 pt_surface_normal_lod(vec3 n, float planet_radius, float seed_value, float world_eps, float sea_level, float px_size) {
	vec3 up = abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 t = normalize(cross(up, n));
	vec3 b = cross(n, t);

	float eps = world_eps / planet_radius;

	vec3 p0 = n * pt_surface_radius_lod(n, planet_radius, seed_value, sea_level, px_size);
	vec3 nt = normalize(n + t * eps);
	vec3 nb = normalize(n + b * eps);
	vec3 pt2 = nt * pt_surface_radius_lod(nt, planet_radius, seed_value, sea_level, px_size);
	vec3 pb = nb * pt_surface_radius_lod(nb, planet_radius, seed_value, sea_level, px_size);

	vec3 nrm = normalize(cross(pt2 - p0, pb - p0));
	if (dot(nrm, n) < 0.0) { nrm = -nrm; }
	return nrm;
}
