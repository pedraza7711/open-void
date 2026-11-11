// EL VAPOR DEL GEISER (25/10/2026)
//
// Las particulas del vapor de las bocas y de la erupcion (GeiserMaravilla.gd): cuadros que miran a la
// camara, cada uno una bocanada deshilachada por un ruido (con su desfase por particula, para que no se
// repita el dibujo). El color y la opacidad los da la particula (COLOR: rampa de su vida). Luz del sol
// por delante y por detras (el vapor a contraluz se enciende) y la bruma del terreno por vertice.
// Cada bocanada se sombrea como una esfera (normal inventada sobre el disco): el lado del sol claro y el
// otro gris. Sin eso, el vapor blanco no se veia contra un cielo nublado blanco.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, fog_disabled;
#include "res://shaders/bruma_maravilla.gdshaderinc"

uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform vec3 color_vapor : source_color = vec3(0.93, 0.95, 0.98);
uniform float densidad = 1.0;

varying vec4 v_bruma;
varying float v_semilla;

void vertex() {
	// Mirando a la camara, con el giro de la particula (CUSTOM.x) y su tamaño (la escala de su matriz).
	mat4 mw = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float g = INSTANCE_CUSTOM.x;
	mw = mw * mat4(vec4(cos(g), -sin(g), 0.0, 0.0), vec4(sin(g), cos(g), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mw;
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_semilla = fract(float(INSTANCE_ID) * 0.6180339);
	v_bruma = bruma_terreno((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float n = texture(ruido, UV * 0.55 + vec2(v_semilla * 7.1, v_semilla * 3.3 - TIME * 0.015)).r;
	float m = texture(ruido, UV * 1.3 + vec2(v_semilla * 2.3, v_semilla * 5.9)).r;
	float r = length(c) + (n - 0.5) * 0.45 + (m - 0.5) * 0.2;
	float a = smoothstep(1.0, 0.1, r) * COLOR.a * densidad;
	// Pegadas a la camara (dentro de la columna) se apagan: no tapan la vista con un cuadro enorme y no
	// se pintan una encima de otra (eso costaba fps).
	a *= smoothstep(15.0, 90.0, length(VERTEX));
	if (a < 0.004) {
		discard;
	}
	vec2 q = c + vec2(n - 0.5, m - 0.5) * 0.5;
	NORMAL = normalize(vec3(q.x, q.y, sqrt(max(0.0, 1.0 - dot(q, q))) * 0.7 + 0.05));
	float nucleo = smoothstep(0.75, 0.0, r);
	vec4 b = v_bruma;
	ALBEDO = color_vapor * COLOR.rgb * mix(1.0, 0.8, nucleo) * (1.0 - b.a);
	BACKLIGHT = color_vapor * 0.4 * (1.0 - nucleo * 0.6) * (1.0 - b.a);
	EMISSION = b.rgb * b.a;
	ALPHA = clamp(a, 0.0, 1.0);
}
