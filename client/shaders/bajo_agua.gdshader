shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

// ============================================================
//  LA VISTA BAJO EL AGUA (AguaSubmarina.gd)
//
//  Un rectangulo pegado a la camara que cubre la pantalla. Cada pixel mira
//  si su punto en una "lente" a LENTE metros delante de la camara esta bajo
//  la ola: debajo, la escena se tiñe y se pierde en el azul con la
//  distancia; encima no se toca. Donde la lente corta la superficie sale la
//  raya de la linea de flotacion, que ondula con la ola.
//
//  La ola alrededor de la camara se aproxima por un plano: altura y
//  pendiente las calcula AguaSubmarina con OlasMar (en doble precision, a
//  partir de la posicion de la camara), asi que aqui solo hay numeros
//  pequeños -metros alrededor de la camara- y no la distancia al centro del
//  planeta, que en coma flotante de 32 bits no da para centimetros.
// ============================================================

uniform sampler2D pantalla : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D profundidad : hint_depth_texture, filter_nearest;

// Cuanto esta la superficie del agua por encima de la camara (m, + = camara bajo el agua).
uniform float prof_cam = -10.0;
// Pendiente de la ola en la camara (m por m, en ejes del mundo, tangente a la vertical).
uniform vec3 pendiente = vec3(0.0);
uniform vec3 arriba = vec3(0.0, 1.0, 0.0);
uniform vec3 color_agua : source_color = vec3(0.04, 0.33, 0.40);
uniform vec3 color_hondo : source_color = vec3(0.01, 0.08, 0.16);
uniform float densidad = 0.045;
uniform float lente = 0.3;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	vec2 ndc = SCREEN_UV * 2.0 - 1.0;
	// Direccion del pixel en el espacio de la vista, y su punto en la lente.
	vec4 vp = INV_PROJECTION_MATRIX * vec4(ndc, 1.0, 1.0);
	vec3 dir_v = vp.xyz / vp.w;
	vec3 lente_v = dir_v * (lente / max(-dir_v.z, 0.0001));
	vec3 d = mat3(INV_VIEW_MATRIX) * lente_v;            // metros desde la camara, mundo
	// Cuanto esta el punto de la lente por debajo de la ola (+ = bajo el agua).
	float bajo = prof_cam + dot(pendiente, d) - dot(d, arriba);

	// La escena tal cual y a que distancia esta.
	vec3 escena = textureLod(pantalla, SCREEN_UV, 0.0).rgb;
	float z = textureLod(profundidad, SCREEN_UV, 0.0).r;
	vec4 pv = INV_PROJECTION_MATRIX * vec4(ndc, z, 1.0);
	float dist = length(pv.xyz / pv.w);

	// Raya de la linea de flotacion: un filo plateado con algo de sombra debajo.
	float px = length(vec2(dFdx(bajo), dFdy(bajo))) + 1e-5;
	float raya = 1.0 - smoothstep(0.0, 2.5, abs(bajo) / px);

	if (bajo <= 0.0 && raya < 0.01) {
		discard;
	}
	// Mas hondo, mas oscuro: la luz se apaga al bajar.
	float hondo = clamp(max(prof_cam, 0.0) / 30.0, 0.0, 1.0);
	vec3 agua = mix(color_agua, color_hondo, hondo);
	float niebla = 1.0 - exp(-dist * densidad);
	vec3 bajo_col = mix(escena * vec3(0.55, 0.85, 0.9) * exp(-dist * 0.02), agua, niebla);
	vec3 col = bajo > 0.0 ? bajo_col : escena;
	col = mix(col, vec3(0.85, 0.95, 1.0), raya * 0.6);
	ALBEDO = col;
	ALPHA = 1.0;
}
