// La roca de los arcos y las agujas de un circuito de carreras
// (CircuitoCarreras.gd): proyeccion triplanar de ruido en coordenadas del
// propio modelo (no del mundo: a 7 km del centro del planeta los flotantes ya
// no dan para el detalle fino), con estratos horizontales como la arenisca y
// las zonas de arriba algo mas claras (sol y polvo).
shader_type spatial;
// Sin descarte de caras: las paredes de los desfiladeros son laminas (la
// normal se da la vuelta sola en la cara de atras).
render_mode cull_disabled;

uniform vec4 color_roca : source_color = vec4(0.62, 0.42, 0.28, 1.0);
uniform vec4 color_veta : source_color = vec4(0.45, 0.28, 0.18, 1.0);
uniform float estratos = 1.0;
uniform float semilla = 0.0;
// El rebote de la luz del sol en el suelo (la arena alumbra la roca a la
// sombra): `rebote` el color del suelo por su fuerza; `luz_dia` 0 de noche,
// 1 a pleno sol (lo pone CircuitoCarreras con la altura del sol).
uniform vec4 rebote : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float luz_dia = 1.0;

varying vec3 v_pos;
varying vec3 v_nor;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float ruido3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5, s = 0.0;
	for (int k = 0; k < 4; k++) {
		s += a * ruido3(p);
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

void vertex() {
	v_pos = VERTEX + vec3(semilla * 13.1, 0.0, semilla * 7.7);
	v_nor = NORMAL;
}

void fragment() {
	float n = fbm(v_pos * 0.35);
	float fino = fbm(v_pos * 2.1);
	// Estratos: bandas por la altura, onduladas.
	float banda = sin((v_pos.y + n * 3.0) * 1.7) * 0.5 + 0.5;
	banda = smoothstep(0.35, 0.9, banda) * estratos;
	vec3 c = mix(color_roca.rgb, color_veta.rgb, banda * 0.55 + (n - 0.5) * 0.5);
	c *= 0.82 + fino * 0.3;
	// Lo que mira arriba, mas claro.
	float arriba = clamp(v_nor.y, 0.0, 1.0);
	c = mix(c, c * 1.18, arriba * 0.6);
	ALBEDO = c;
	ROUGHNESS = 0.92;
	// Mas por abajo y de lado que por arriba (viene del suelo).
	EMISSION = c * rebote.rgb * luz_dia * (0.6 + 0.4 * (1.0 - clamp(v_nor.y, 0.0, 1.0)));
	// Algo de relieve en la luz a partir del ruido fino.
	NORMAL_MAP = normalize(vec3(fino - 0.5, n - 0.5, 1.6)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.6;
}
