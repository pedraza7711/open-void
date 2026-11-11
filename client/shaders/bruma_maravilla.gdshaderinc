// LA BRUMA DEL TERRENO PARA LAS MARAVILLAS (24/10/2026)
//
// La niebla del Environment (LuzSitio.gd) velaba el arco y la geoda mucho mas que al suelo que
// pisan: el terreno lleva su propia perspectiva aerea (planet_biomes.gdshader, fog_disabled) y la
// vegetacion la copia (vegetacion_viento.gdshader). Aqui la misma cuenta, con los parametros del
// terreno copiados por MaravillasPlaneta.gd; el shader que la incluye lleva fog_disabled.
#include "res://shaders/cielo_planeta.gdshaderinc"

uniform bool con_bruma = false;
// Cuanto vela la bruma (1: como el terreno). El volcan, oscuro y de kilometros, a 1-2 km se volvia del
// color del cielo y se leia como un monte nevado: lleva menos.
uniform float bruma_fuerza = 1.0;
uniform vec3 centro_planeta = vec3(0.0);
uniform float planet_radius = 7000.0;
uniform float r_mar = 7000.0;
uniform vec3 sun_direction = vec3(0.302, -0.822, 0.483);
uniform vec3 haze_color : source_color = vec3(0.30, 0.52, 0.82);
uniform float haze_distance = 600.0;
uniform float haze_distance_high = 9000.0;
uniform float haze_ceiling = 2600.0;
uniform float haze_scale_height = 180.0;
uniform vec3 atmo_color : source_color = vec3(0.22, 0.55, 1.0);
uniform vec3 sunset_color : source_color = vec3(1.0, 0.55, 0.25);
const vec3 HAZE_NEUTRO = vec3(0.0742, 0.2346, 0.6376);

// La bruma entre la camara y el punto (VERTEX en vista): en .rgb el color del cielo hacia alli y en
// .a cuanto tapa (0 nada). Se aplica: ALBEDO *= 1 - a; SPECULAR *= 1 - a; EMISSION = EMISSION *
// (1 - a) + rgb * a.
vec4 bruma_terreno(vec3 vertex, mat4 inv_view, vec3 cam_w) {
	if (!con_bruma) {
		return vec4(0.0);
	}
	float cam_alt = length(cam_w - centro_planeta) - planet_radius;
	float fuera_aire = 1.0 - smoothstep(haze_ceiling * 0.6, haze_ceiling, cam_alt);
	if (fuera_aire <= 0.001) {
		return vec4(0.0);
	}
	float view_dist = length(vertex);
	vec3 frag_w = (inv_view * vec4(vertex, 1.0)).xyz;
	vec3 rd_b = (frag_w - cam_w) / max(view_dist, 0.001);
	vec3 cam_up = normalize(cam_w - centro_planeta);
	float H = max(haze_scale_height, 1.0);
	float hc = max(length(cam_w - centro_planeta) - r_mar, 0.0);
	float hf = max(length(frag_w - centro_planeta) - r_mar, 0.0);
	float dc = exp(-hc / H);
	float df = exp(-hf / H);
	float dh = hc - hf;
	float densidad = abs(dh) > 0.5 ? H * (df - dc) / dh : 0.5 * (dc + df);
	float hd = mix(haze_distance, haze_distance_high, clamp(cam_alt / max(haze_ceiling, 1.0), 0.0, 1.0));
	float a = (1.0 - exp(-view_dist * densidad / max(hd, 1.0))) * fuera_aire * bruma_fuerza;
	vec3 cielo_b = cp_cielo(rd_b, cam_up, -normalize(sun_direction), atmo_color, sunset_color);
	float tinte = clamp(length(haze_color - HAZE_NEUTRO) * 2.2, 0.0, 0.8);
	vec3 tenido = haze_color * (cp_lum(cielo_b) / max(cp_lum(haze_color), 0.02));
	return vec4(mix(cielo_b, tenido, tinte), a);
}
