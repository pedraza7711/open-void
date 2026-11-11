// LAS POZAS DEL GEISER (25/10/2026)
//
// Agua caliente quieta: el color por vertice viene de la hondura (blender/maravillas.py,
// agua_por_niveles): en la poza prismatica, los anillos naranja, amarillo, verde y azul hondo; en las
// terrazas, el turquesa. Casi espejo, con unas ondas lentas que mueve el calor y algo de luz propia
// para que el color se lea bajo el reflejo del cielo (como en Blender). Bruma del terreno por vertice.
shader_type spatial;
render_mode cull_back, depth_draw_opaque, fog_disabled;
#include "res://shaders/bruma_maravilla.gdshaderinc"
#include "res://shaders/adapta_maravilla.gdshaderinc"

uniform sampler2D detalle : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float luz_propia = 0.1;
uniform float ondas = 0.05;

varying vec3 vcol;
varying vec3 p_obj;
varying vec4 v_bruma;

void vertex() {
	// El color del glb llega en sRGB (como en los kits de los pueblos): a lineal, o sale blanquecino.
	vec3 c = COLOR.rgb;
	vcol = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
	p_obj = VERTEX;
	VERTEX.y += adapta_dy(VERTEX);
	v_bruma = bruma_terreno((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec2 a = texture(detalle, p_obj.xz / 9.0 + vec2(TIME * 0.011, TIME * 0.007)).xy * 2.0 - 1.0;
	vec2 b = texture(detalle, p_obj.xz / 23.0 - vec2(TIME * 0.006, -TIME * 0.009)).xy * 2.0 - 1.0;
	vec2 n = (a + b) * ondas;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n.x, 1.0, n.y, 0.0)).xyz);
	vec4 br = v_bruma;
	ALBEDO = vcol * (1.0 - br.a);
	ROUGHNESS = 0.07;
	METALLIC = 0.0;
	SPECULAR = 0.4 * (1.0 - br.a);
	EMISSION = vcol * luz_propia * (1.0 - br.a) + br.rgb * br.a;
}
