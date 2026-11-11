shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// ============================================================
//  LUCES DE SEÑAL: PAPI Y BORDE DEL POZO (PasilloAproximacion.gd)
//
//  Un punto de luz que siempre mira a la camara y tiene un tamaño ANGULAR
//  casi fijo: se ve igual desde la entrada del pasillo, a cuatro
//  kilometros, que encima de la plataforma. Una luz de tamaño fijo en
//  metros desaparece a cien metros.
//
//  PAPI (`papi` = 1): la luz es blanca si la camara se ve por ENCIMA de
//  `umbral` grados desde el punto de mira de la senda y roja si por debajo.
//  Con cuatro luces de umbrales escalonados se lee la senda como en una
//  pista de verdad: dos blancas y dos rojas, en senda; todas blancas, alto;
//  todas rojas, bajo. Se ve solo desde el lado de la aproximacion.
// ============================================================

// Tamaño: radianes de pantalla, y un minimo en metros para de cerca.
uniform float tam_ang = 0.024;
uniform float tam_min = 1.6;
instance uniform vec4 color : source_color = vec4(1.0);
instance uniform float papi = 0.0;
instance uniform float umbral = 20.0;
// Parpadeo: 0 fijo; > 0 ciclos por segundo.
instance uniform float parpadeo = 0.0;
instance uniform float desfase = 0.0;
// El punto de mira de la senda y su vertical, en el mundo (solo PAPI).
uniform vec3 mira = vec3(0.0);
uniform vec3 arriba = vec3(0.0, 1.0, 0.0);
// Hacia donde queda la aproximacion vista desde la plataforma (horizontal).
uniform vec3 hacia_entrada = vec3(0.0, 0.0, 1.0);

varying vec3 tinte;

void vertex() {
	vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float d = length(c.xyz);
	float s = max(tam_min, d * tam_ang);
	c.xy += VERTEX.xy * s;
	POSITION = PROJECTION_MATRIX * c;

	tinte = color.rgb * color.a;
	if (papi > 0.5) {
		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		vec3 v = cam - mira;
		float elev = degrees(asin(clamp(dot(normalize(v), normalize(arriba)), -1.0, 1.0)));
		vec3 hz = v - normalize(arriba) * dot(v, normalize(arriba));
		float de_cara = smoothstep(-0.2, 0.3, dot(normalize(hz), normalize(hacia_entrada)));
		tinte = (elev > umbral ? vec3(1.0, 0.95, 0.88) * 3.0 : vec3(1.0, 0.08, 0.04) * 3.2) * de_cara;
	}
	if (parpadeo > 0.0) {
		tinte *= step(0.45, fract(TIME * parpadeo + desfase));
	}
}

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float nucleo = 1.0 - smoothstep(0.0, 0.35, r);
	float halo = (1.0 - smoothstep(0.2, 1.0, r)) * 0.35;
	ALBEDO = tinte * (nucleo + halo);
}
