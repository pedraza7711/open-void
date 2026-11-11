// LA COPA DEL ARBOL COLOSAL (25/10/2026)
//
// Tarjetas con la mascara de hojas de los arboles del juego (hojas_tarjeta.png de blender/arboles_propios.py, en rojo), la
// normal del racimo (esferica: la copa se ilumina como un volumen) y el color por esquina del modelo
// (blender/maravillas.py, copa). Aqui: el verde del bosque del planeta (el mismo que tiñe sus arboles),
// un vaiven suave que crece con la altura, algo de luz que pasa a contraluz, y la bruma del terreno.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, fog_disabled, diffuse_burley;
#include "res://shaders/bruma_maravilla.gdshaderinc"
#include "res://shaders/adapta_maravilla.gdshaderinc"

uniform sampler2D hojas_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec3 tinte_copa : source_color = vec3(0.30, 0.50, 0.14);   // el color de bosque del planeta
uniform float tinte_fuerza = 0.7;
uniform float viento = 1.0;

varying vec3 vcol;
varying vec4 v_bruma;

void vertex() {
	vcol = COLOR.rgb;
	float h = max(VERTEX.y - 25.0, 0.0);
	float fase = dot(VERTEX, vec3(0.031, 0.017, 0.027));
	VERTEX.x += sin(TIME * 0.7 + fase) * h * 0.004 * viento;
	VERTEX.z += cos(TIME * 0.55 + fase * 1.3) * h * 0.003 * viento;
	VERTEX.y += adapta_dy(VERTEX);
	v_bruma = bruma_terreno((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX, CAMERA_POSITION_WORLD);
}

void fragment() {
	if (texture(hojas_tex, UV).r < 0.5) {
		discard;
	}
	// El tono del bosque del planeta con la luz y la sombra de cada racimo.
	const vec3 LUM = vec3(0.299, 0.587, 0.114);
	float l = dot(vcol, LUM);
	vec3 c = mix(vcol, tinte_copa * (l / max(dot(tinte_copa, LUM), 0.02)), tinte_fuerza);
	vec4 b = v_bruma;
	ALBEDO = c * (1.0 - b.a);
	BACKLIGHT = c * 0.55 * (1.0 - b.a);
	ROUGHNESS = 0.75;
	SPECULAR = 0.2 * (1.0 - b.a);
	EMISSION = b.rgb * b.a;
}
