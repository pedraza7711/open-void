shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// ============================================================
//  REBUFO SOBRE EL AGUA (EstelaAgua.gd)
//
//  Lo que el chorro hace en la lamina bajo la nave, como el de un
//  helicoptero en las fotos de rescate: un anillo de agua oscurecida y
//  rizada, con rayas blancas que salen hacia fuera. Un quad en la lamina;
//  `fuerza` lo enciende y `tiempo` lo anima (lo lleva el script, para que
//  no dependa del TIME del motor).
// ============================================================

uniform float fuerza = 0.0;
uniform float tiempo = 0.0;
uniform vec3 agua_oscura : source_color = vec3(0.04, 0.10, 0.14);
uniform vec3 espuma : source_color = vec3(0.92, 0.96, 1.0);

float h2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float ruido(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	// Anillo: el chorro golpea en el centro y empuja hacia fuera.
	float anillo = smoothstep(0.05, 0.35, r) * (1.0 - smoothstep(0.70, 1.0, r));
	// Manchas de agua rizada que se alejan del centro, NO rayos: cualquier
	// patron en coordenadas polares (angulo, radio) sale en rayos y el anillo
	// se leia como el estallido de una explosion o un sol de dibujo. El ruido
	// va en coordenadas cartesianas, desplazado hacia fuera con el tiempo.
	vec2 fuera = p / max(r, 0.001);
	float grumo = ruido(p * 7.0 - fuera * tiempo * 1.6);
	float fino = ruido(p * 19.0 - fuera * tiempo * 2.4);
	float rayas = smoothstep(0.62, 0.88, grumo * 0.65 + fino * 0.35);
	float oscuro = anillo * (0.6 + 0.4 * ruido(p * 3.0 + vec2(tiempo * 0.1, 0.0)));
	vec3 col = mix(agua_oscura, espuma, clamp(rayas * 1.4, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = mix(0.25, 0.8, rayas);
	ALPHA = clamp(oscuro * 0.35 + rayas * anillo * 0.5, 0.0, 1.0) * fuerza;
}
