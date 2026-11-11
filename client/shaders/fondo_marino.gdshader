shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// ============================================================
//  EL FONDO DEL MAR (AguaSubmarina.gd)
//
//  El planeta no tiene fondo marino: su malla se queda en el nivel del mar
//  donde hay agua (pt_surface_radius usa max(elevacion, mar)) y la
//  profundidad solo se pinta en el color. Para bucear hace falta el fondo de
//  verdad: una rejilla que sigue a la camara, como las del oceano
//  (OceanoGerstner.gd), con la altura REAL del terreno (pt_elevation, sin el
//  tope del mar). Donde el terreno sale del agua se descarta: ahi manda la
//  malla del planeta.
//
//  Arena con ondulaciones y las redes de luz (causticas) que dibujan las
//  olas al enfocar el sol, animadas con el mismo reloj que las olas.
// ============================================================

#include "res://shaders/planet_terrain.gdshaderinc"

uniform float planet_radius = 7000.0;
uniform float terrain_seed = 0.0;
uniform float sea_level = 0.30;
// Centro de la rejilla (direccion unitaria en el espacio del planeta) y su base.
uniform vec3 fm_centro = vec3(0.0, 1.0, 0.0);
uniform vec3 fm_t = vec3(1.0, 0.0, 0.0);
uniform vec3 fm_b = vec3(0.0, 0.0, 1.0);
uniform vec3 arena : source_color = vec3(0.76, 0.70, 0.55);
uniform vec3 arena_oscura : source_color = vec3(0.52, 0.50, 0.40);
uniform float causticas = 1.0;
global uniform float olas_tiempo;

varying float v_prof;
varying vec3 v_wp;

float h13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vn(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h13(i), h13(i + vec3(1, 0, 0)), f.x),
			mix(h13(i + vec3(0, 1, 0)), h13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h13(i + vec3(0, 0, 1)), h13(i + vec3(1, 0, 1)), f.x),
			mix(h13(i + vec3(0, 1, 1)), h13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Red de causticas: dos capas de celdas de Voronoi que se mueven, del borde
// de cada celda sale la linea brillante.
float voronoi_borde(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(h13(vec3(i + g, 1.7)), h13(vec3(i + g, 9.2)));
			o = 0.5 + 0.45 * sin(olas_tiempo * 0.9 + 6.2831 * o);
			float d = length(g + o - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return d2 - d1;
}

void vertex() {
	vec2 g = VERTEX.xz;
	float r = length(g);
	float th = r / planet_radius;
	vec3 dv = r > 0.0001 ? (fm_t * g.x + fm_b * g.y) / r : fm_t;
	vec3 n0 = normalize(fm_centro * cos(th) + dv * sin(th));
	float e = pt_elevation(n0, terrain_seed, planet_radius);
	float rr = planet_radius + PT_MIN_HEIGHT + e * pt_amplitud(planet_radius);
	// Profundidad (m) bajo el nivel del mar; negativa en tierra (se descarta).
	v_prof = (sea_level - e) * pt_amplitud(planet_radius);
	VERTEX = n0 * rr;
	// Normal por diferencias finitas a ~1 m.
	float paso = 1.2 / planet_radius;
	vec3 a = normalize(n0 + fm_t * paso);
	vec3 b = normalize(n0 + fm_b * paso);
	vec3 pa = a * (planet_radius + PT_MIN_HEIGHT + pt_elevation(a, terrain_seed, planet_radius) * pt_amplitud(planet_radius));
	vec3 pb = b * (planet_radius + PT_MIN_HEIGHT + pt_elevation(b, terrain_seed, planet_radius) * pt_amplitud(planet_radius));
	vec3 nn = normalize(cross(pb - VERTEX, pa - VERTEX));
	if (dot(nn, n0) < 0.0) {
		nn = -nn;
	}
	NORMAL = nn;
	v_wp = n0 * planet_radius;
}

void fragment() {
	if (v_prof < 0.05) {
		discard;
	}
	// Ondulaciones de la arena y manchas mas oscuras (algas, piedras).
	float onda = sin(dot(v_wp, vec3(0.9, 0.2, 0.4)) * 2.1 + vn(v_wp * 0.35) * 5.0);
	float mancha = smoothstep(0.55, 0.8, vn(v_wp * 0.08));
	vec3 col = mix(arena, arena_oscura, mancha * 0.7) * (0.92 + 0.08 * onda);
	// Causticas: hilos finos y ondulados, la suma de dos redes que se mueven
	// a distinto paso; mas fuertes cerca de la superficie, se apagan al bajar.
	vec2 q = v_wp.xz * 0.9 + v_wp.y * 0.6;
	q += 0.35 * sin(q.yx * 1.3 + olas_tiempo * vec2(0.7, 0.9));
	float c1 = voronoi_borde(q);
	float c2 = voronoi_borde(q * 1.31 + vec2(3.1, 7.7));
	float red = (1.0 - smoothstep(0.0, 0.07, c1)) * 0.6 + (1.0 - smoothstep(0.0, 0.06, c2)) * 0.4;
	red *= red;
	float fuerza = causticas * exp(-v_prof / 14.0) * (0.6 + 0.4 * vn(v_wp * 0.15 + olas_tiempo * 0.05));
	// El agua se come la luz del sol: a 10 m queda la mitad y abajo del todo,
	// casi nada (y lo que queda, azulado).
	col *= mix(vec3(0.45, 0.68, 0.75), vec3(1.0), exp(-v_prof / 10.0)) * exp(-v_prof / 25.0);
	ALBEDO = col;
	EMISSION = vec3(0.7, 0.95, 1.0) * red * fuerza * 0.4;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
