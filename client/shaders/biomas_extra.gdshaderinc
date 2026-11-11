// ============================================================
//  BIOMAS EXTRA (regiones) - copia de scripts/BiomasExtra.gd
//
//  Cambiar una sin la otra separa el color del suelo de la niebla y de
//  lo que se siembra encima. Ver la explicacion en BiomasExtra.gd.
// ============================================================

// El reparto de cada planeta (BiomasExtra.aplica). Los valores por
// defecto son el reparto de siempre: las cinco, 48 regiones. Ojo: los
// colores (arrays, sin valor por defecto) solo los pone aplica().
uniform int bx_n = 48;
uniform float bx_k = 180.0;
uniform float bx_f = 1.0;
// Ocho huecos en dos ivec4 (Godot no da valor por defecto a un array uniform).
uniform ivec4 bx_lista_a = ivec4(0, 1, 2, 3);
uniform ivec4 bx_lista_b = ivec4(0);
uniform int bx_lista_n = 4;
// Hueco de la comarca de los polos, o -1.
uniform int bx_polar = 4;
uniform int bx_s = 0;
uniform int bx_libre = 20;
uniform float bx_alcance = 0.5115;
// Por hueco (ComarcasCatalogo): suelo de A a B, en lineal y ya girado;
// modo = (mancha lo, mancha hi, 0 suave / 1 lineal / 2 dunas / 3 bandas,
// bits: 1 sin playa, 2 tapa la nieve); charca = (color, cantidad);
// emis = (brillo, lava).
uniform vec3 bx_suelo_a[6];
uniform vec3 bx_suelo_b[6];
uniform vec4 bx_modo[6];
uniform vec4 bx_charcas[6];
uniform vec4 bx_emis[6];

// Los colores sueltos se escriben en sRGB, como los de la paleta del
// planeta, y se pasan a lineal aqui.
vec3 bx_srgb(vec3 c) {
	return pow(c, vec3(2.2));
}

// Peso del hueco k (0..5) en los dos vec3 de bx_pesos.
float bx_peso(vec3 a, vec3 b, int k) {
	vec3 v = k < 3 ? a : b;
	int j = k % 3;
	return j == 0 ? v.x : (j == 1 ? v.y : v.z);
}

vec3 bx_centro(int i, float semilla) {
	float fi = float(i);
	float z = 1.0 - 2.0 * (fi + 0.5) / float(bx_n);
	float r = sqrt(max(1.0 - z * z, 0.0));
	float a = fi * 2.399963 + semilla * 1.7;
	return vec3(r * cos(a), z, r * sin(a));
}

// Mezcla entera, la de BiomasExtra._mezcla (46337^2 cabe en 32 bits).
int bx_mezcla(int i, int s) {
	int h = (i * 7919 + s * 104729 + 12345) % 46337;
	h = (h * h + 7) % 46337;
	return (h * 31 + i) % 46337;
}

int bx_hueco(int k) {
	ivec4 v = k < 4 ? bx_lista_a : bx_lista_b;
	int j = k % 4;
	return j == 0 ? v.x : (j == 1 ? v.y : (j == 2 ? v.z : v.w));
}

// Hueco (0..5) de cada centro, o -1 (BiomasExtra.hueco).
int bx_tipo(int i, vec3 c) {
	int h = bx_mezcla(i, bx_s);
	if (h % 100 < bx_libre) {
		return -1;
	}
	int h2 = h / 100;
	if (abs(c.y) > 0.62) {
		return (bx_polar >= 0 && h2 % 2 == 0) ? bx_polar : -1;
	}
	if (bx_lista_n <= 0) {
		return -1;
	}
	return bx_hueco(h2 % bx_lista_n);
}

vec3 bx_alabeo(vec3 n, float semilla) {
	float f = bx_f;
	vec3 q = n + vec3(sin(n.y * 9.0 * f + semilla), sin(n.z * 11.0 * f + semilla * 1.3),
		sin(n.x * 10.0 * f + semilla * 0.7)) * (0.06 / f)
		+ vec3(sin(n.z * 31.0 * f + semilla * 2.1), sin(n.x * 29.0 * f + semilla * 0.4),
		sin(n.y * 33.0 * f + semilla * 1.9)) * (0.018 / f);
	return normalize(q);
}

// a = huecos 0-2, b = huecos 3-5.
// Solo los centros del tramo de la espiral cercano en y (BiomasExtra.tramo),
// y la softmax en una pasada.
void bx_pesos(vec3 n, float semilla, out vec3 a, out vec3 b) {
	vec3 q = bx_alabeo(n, semilla);
	float fn = float(bx_n);
	float z_alto = min(q.y + bx_alcance, 1.0);
	float z_bajo = max(q.y - bx_alcance, -1.0);
	int i0 = max(int(floor((fn * (1.0 - z_alto) - 1.0) * 0.5)), 0);
	int i1 = min(int(ceil((fn * (1.0 - z_bajo) - 1.0) * 0.5)), bx_n - 1);
	a = vec3(0.0);
	b = vec3(0.0);
	float tot = 0.0;
	float dmax = -2.0;
	for (int i = i0; i <= i1; i++) {
		vec3 c = bx_centro(i, semilla);
		float d = dot(q, c);
		if (d > dmax) {
			float esc = exp((dmax - d) * bx_k);
			tot *= esc;
			a *= esc;
			b *= esc;
			dmax = d;
		}
		float e = exp((d - dmax) * bx_k);
		tot += e;
		int t = bx_tipo(i, c);
		if (t == 0) { a.x += e; }
		else if (t == 1) { a.y += e; }
		else if (t == 2) { a.z += e; }
		else if (t == 3) { b.x += e; }
		else if (t == 4) { b.y += e; }
		else if (t == 5) { b.z += e; }
	}
	if (tot > 0.0) {
		a /= tot;
		b /= tot;
	}
}
