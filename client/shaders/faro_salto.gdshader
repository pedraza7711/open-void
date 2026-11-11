shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// ============================================================
//  LA ESTRELLA DE DESTINO DEL SALTO (MotorSalto.gd)
//
//  Un quad de cara a la camara, lejos, en la direccion de la estrella:
//  un punto brillante con cuatro rayos y un aro que late mientras el motor
//  carga y se queda fijo cuando esta listo (mas vivo con el morro dentro).
// ============================================================

uniform vec3 color : source_color = vec3(1.0);
uniform float listo = 0.0;
uniform float alineado = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = TIME;
	float nucleo = exp(-r * r * 140.0) * 2.4 + exp(-r * 9.0) * 0.45;
	float rayos = (exp(-abs(p.x) * 60.0) * exp(-abs(p.y) * 3.2) + exp(-abs(p.y) * 60.0) * exp(-abs(p.x) * 3.2)) * 0.55;
	float late = mix(0.5 + 0.5 * sin(t * 5.0), 1.0, listo);
	float aro_r = mix(0.62 + 0.08 * fract(t * 0.8), 0.6, listo);
	float aro = exp(-pow((r - aro_r) * 38.0, 2.0)) * (0.35 + 0.5 * alineado) * late;
	vec3 c = color * (nucleo + rayos) + mix(vec3(1.0, 0.7, 0.25), vec3(0.4, 1.0, 0.55), listo) * aro;
	ALBEDO = c;
	ALPHA = clamp(max(max(nucleo, rayos), aro) * smoothstep(1.0, 0.85, r), 0.0, 1.0);
}
