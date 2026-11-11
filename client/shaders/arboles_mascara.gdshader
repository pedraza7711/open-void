shader_type canvas_item;
render_mode blend_disabled;

// ============================================================
//  MASCARA DE LOS ARBOLES LEJANOS, una vez por parche
//
//  Se dibuja en un SubViewport (ImpostoresArboles._lanza_mascara) cada vez
//  que el parche se rehace. Cada texel es un punto de la malla del parche
//  (la misma proyeccion tangente: UV 0..1 recorre la rejilla de 0 a res-1)
//  y guarda lo que la siembra cercana decide por SITIO, no por arbol:
//
//    r: probabilidad de arbol en una celda de 36 m2 (bosque * 0,9, o la de
//       un arbol suelto en el pasto); 0 donde no puede haber ninguno.
//    g: probabilidad de que sea pino (altura, solana).
//    b: probabilidad de que una copa redonda sea de otoño (las manchas).
//    a: tamaño del arbol respecto del de siempre, / 4 (comarcas: 0,25 = igual).
//
//  Lo que es POR ARBOL (si cae aqui, tamaño, especie, giro) lo decide el
//  shader de los carteles con el hash de su celda.
// ============================================================

#include "res://shaders/bosque_mascara.gdshaderinc"
#include "res://shaders/biomas_extra.gdshaderinc"

uniform sampler2D parche : filter_nearest, repeat_disable;
uniform int parche_res = 256;
uniform vec3 parche_c = vec3(0.0, 1.0, 0.0);
uniform vec3 parche_t = vec3(1.0, 0.0, 0.0);
uniform vec3 parche_b = vec3(0.0, 0.0, 1.0);
uniform float parche_half = 0.1;
uniform float parche_step = 0.001;
uniform float parche_k = 0.0;
// Rejilla del parche densa en el centro (PlanetSurface.PARCHE_K): fraccion del
// semiancho -> posicion lineal en [-1, 1], y al reves. k = 0: uniforme.
float parche_ginv(float x, float k) {
	if (k <= 0.001) { return x; }
	float y = x * sinh(k);
	return log(y + sqrt(y * y + 1.0)) / k;
}
float parche_g(float s, float k) {
	return k <= 0.001 ? s : sinh(k * s) / sinh(k);
}

uniform float planet_radius = 7000.0;
uniform float terrain_seed = 0.0;
uniform float r_mar = 7000.0;
uniform float escala_bioma = 1.0;
uniform float flora = 1.0;
uniform vec3 sun_direction = vec3(0.302, -0.822, 0.483);
uniform bool biomas_extra = false;
uniform vec4 vedas[24];
uniform int n_vedas = 0;
// La pista de los circuitos de carreras: polilinea de direcciones con su
// semiancho en w (w < 0 corta la linea). Ver PlanetSurface.set_corredores.
uniform vec4 corredor[160];
uniform int n_corredor = 0;
// Arboles de cada comarca del planeta, por hueco (ImpostoresArboles._arboles_comarca):
// (densidad, arboleda, tamaño, tipo: 0 ninguno / 1 copa / 2 pino / 3 otoño),
// el ruido de sus arboledas (escala, desde, hasta) con su desplazamiento, y
// el tramo de altura en que se acaban (desde, hasta; 0 = nunca). Lo mismo que
// PlanetSurface._bx_especie: cerca y lejos, el mismo arbol en la misma celda.
uniform vec4 imp_bx[6];
uniform vec4 imp_bx_ruido[6];
uniform vec3 imp_bx_off[6];
uniform vec4 imp_bx_alt[6];

void fragment() {
	float lim = float(parche_res - 1);
	float fi = clamp(UV.x * lim, 0.0, lim - 0.001);
	float fj = clamp(UV.y * lim, 0.0, lim - 0.001);
	vec3 dir = normalize(parche_c + parche_t * (parche_half * parche_g(fi * parche_step / parche_half - 1.0, parche_k))
		+ parche_b * (parche_half * parche_g(fj * parche_step / parche_half - 1.0, parche_k)));
	// El suelo dibujado, sobre el mismo triangulo (PlanetSurface._muestra_parche).
	int i0 = int(fi);
	int j0 = int(fj);
	float ai = fi - float(i0);
	float aj = fj - float(j0);
	vec4 p00 = texelFetch(parche, ivec2(i0, j0), 0);
	vec4 p10 = texelFetch(parche, ivec2(i0 + 1, j0), 0);
	vec4 p01 = texelFetch(parche, ivec2(i0, j0 + 1), 0);
	vec4 p11 = texelFetch(parche, ivec2(i0 + 1, j0 + 1), 0);
	float r = (ai + aj <= 1.0)
		? p00.a + (p10.a - p00.a) * ai + (p01.a - p00.a) * aj
		: p11.a + (p01.a - p11.a) * (1.0 - ai) + (p10.a - p11.a) * (1.0 - aj);
	vec3 nrm = normalize(mix(mix(p00.rgb, p10.rgb, ai), mix(p01.rgb, p11.rgb, ai), aj));

	float alt = (r - r_mar) * escala_bioma;
	float slope = clamp((1.0 - clamp(dot(nrm, dir), 0.0, 1.0)) * 3.2, 0.0, 1.0);
	bool ok = alt >= 2.0 && alt <= 130.0 && slope <= 0.55;
	if (ok) {
		for (int k = 0; k < 24; k++) {
			if (k >= n_vedas) {
				break;
			}
			if (distance(dir, vedas[k].xyz) * planet_radius < vedas[k].w + 40.0) {
				ok = false;
				break;
			}
		}
	}
	if (ok) {
		for (int k = 0; k < 159; k++) {
			if (k + 1 >= n_corredor) {
				break;
			}
			vec4 a = corredor[k];
			vec4 b = corredor[k + 1];
			if (a.w <= 0.0 || b.w <= 0.0) {
				continue;
			}
			vec3 ab = b.xyz - a.xyz;
			float h = clamp(dot(dir - a.xyz, ab) / max(dot(ab, ab), 1e-12), 0.0, 1.0);
			if (distance(dir, a.xyz + ab * h) * planet_radius < a.w + 12.0) {
				ok = false;
				break;
			}
		}
	}
	// Donde manda una comarca, su flora. Hasta el 19/10/2026 de lejos no
	// salia nada (y en un planeta todo comarcas no habia arboles lejanos).
	float prob_bx = -1.0;
	int tipo_bx = 0;
	float tam_bx = 1.0;
	if (ok && biomas_extra) {
		vec3 bx_a;
		vec3 bx_b;
		bx_pesos(dir, terrain_seed, bx_a, bx_b);
		float w[6] = float[6](bx_a.x, bx_a.y, bx_a.z, bx_b.x, bx_b.y, bx_b.z);
		int dom = -1;
		float wm = 0.5;
		for (int k = 0; k < 6; k++) {
			if (w[k] > wm) {
				wm = w[k];
				dom = k;
			}
		}
		if (dom >= 0) {
			ok = false;
			prob_bx = 0.0;
			vec4 e = imp_bx[dom];
			tipo_bx = int(e.w + 0.5);
			if (tipo_bx > 0) {
				vec4 rz = imp_bx_ruido[dom];
				float g = rz.x > 0.0
					? smoothstep(rz.y, rz.z, vnoise(dir * planet_radius / rz.x + imp_bx_off[dom])) : 0.0;
				float p = e.x + e.y * g;
				vec4 ab = imp_bx_alt[dom];
				if (ab.y > 0.0) {
					p *= 1.0 - smoothstep(ab.x, ab.y, alt);
				}
				prob_bx = min(p, 0.9);
				tam_bx = e.z;
			}
		}
	}
	float temp = ok ? bm_templado(dir, planet_radius, flora) : 0.0;
	vec3 to_sun = -normalize(sun_direction);
	float sol = clamp((dot(nrm, to_sun) - dot(dir, to_sun)) * 3.0, -1.0, 1.0);
	float prob = 0.0;
	bool suelto = false;
	if (ok && temp >= 0.05) {
		float hum = bm_humedad(dir, planet_radius, alt, sol);
		float bq = bm_bosque(dir, planet_radius, alt, slope, hum) * temp;
		prob = bq * 0.9;
		if (bq < 0.05 && hum > 0.50 && hum < 0.60) {
			prob = 0.035 * temp;
			suelto = true;
		}
	}
	float p_pino = clamp(0.30 + smoothstep(25.0, 90.0, alt) * 0.55 - sol * 0.25, 0.0, 1.0);
	if (suelto) {
		p_pino *= 0.25;
	}
	float otono = smoothstep(0.62, 0.78,
		vnoise(dir * planet_radius / 60.0 + vec3(17.0, 3.0, 11.0))) * 0.75;
	if (prob_bx >= 0.0) {
		COLOR = vec4(prob_bx, tipo_bx == 2 ? 1.0 : 0.0, tipo_bx == 3 ? 1.0 : 0.0, clamp(tam_bx * 0.25, 0.0, 1.0));
	} else {
		COLOR = vec4(prob, p_pino, otono, 0.25);
	}
}
