// EL LAGO DE LAVA DEL VOLCAN (25/10/2026)
//
// Placas de costra oscura que se mueven despacio sobre la lava, con las grietas al rojo entre ellas (Voronoi
// en el plano) y algo de resplandor en las placas. De noche brilla mucho mas. Bruma del terreno por vertice.
shader_type spatial;
render_mode cull_back, depth_draw_opaque, fog_disabled;
#include "res://shaders/bruma_maravilla.gdshaderinc"
#include "res://shaders/adapta_maravilla.gdshaderinc"

uniform float nocturno_lava = 0.0;
uniform float celda = 14.0;      // m por placa

varying vec3 p_obj;
varying vec4 v_bruma;

vec2 _h2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// x: distancia al borde de la placa; y: azar de la placa.
vec2 placas(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = _h2(n + g);
			o = 0.5 + 0.4 * sin(TIME * 0.05 + 6.2831 * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
			}
		}
	}
	float azar = _h2(n + mg).x;
	md = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 o = _h2(n + g);
			o = 0.5 + 0.4 * sin(TIME * 0.05 + 6.2831 * o);
			vec2 r = g + o - f;
			if (dot(mr - r, mr - r) > 0.00001) {
				md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return vec2(md, azar);
}

void vertex() {
	p_obj = VERTEX;
	VERTEX.y += adapta_dy(VERTEX);
	v_bruma = bruma_terreno((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec2 p = placas(p_obj.xz / celda);
	float grieta = 1.0 - smoothstep(0.0, 0.09, p.x);
	float vivo = grieta + 0.12 * p.y;
	vec4 b = v_bruma;
	ALBEDO = vec3(0.03, 0.025, 0.02) * (1.0 - b.a);
	ROUGHNESS = 0.75;
	SPECULAR = 0.2 * (1.0 - b.a);
	EMISSION = vec3(1.0, 0.36, 0.06) * vivo * mix(2.0, 9.0, nocturno_lava) * (1.0 - b.a) + b.rgb * b.a;
}
