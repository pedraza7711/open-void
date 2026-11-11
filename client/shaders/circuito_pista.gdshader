// La huella de la pista de un circuito de carreras (CircuitoCarreras.gd): una
// cinta pegada al terreno, del color del suelo pisado, con las rodadas de los
// repulsores a lo largo y los bordes fundidos. No escribe profundidad y se
// adelanta un poco hacia la camara (en el espacio de vista) para no pelearse
// con la malla del terreno, que cambia de detalle con la distancia.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;

uniform vec4 color_pista : source_color = vec4(0.42, 0.31, 0.21, 1.0);
uniform vec4 color_rodada : source_color = vec4(0.30, 0.22, 0.15, 1.0);
uniform float opacidad = 0.55;
// Lo que se adelanta hacia la camara: una parte de la distancia y unos metros.
uniform float adelanta_frac = 0.004;
uniform float adelanta_m = 0.35;

varying float v_lado;   // 0..1 de borde a borde
varying float v_largo;  // metros a lo largo

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_lado = UV.x;
	v_largo = UV.y;
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(vp.xyz);
	vp.xyz *= max(0.0, 1.0 - adelanta_frac - adelanta_m / max(d, 1.0));
	POSITION = PROJECTION_MATRIX * vp;
}

void fragment() {
	// Rodadas: franjas finas a lo largo, que se cortan y vuelven.
	float x = v_lado * 26.0;
	float franjas = smoothstep(0.55, 0.95, ruido(vec2(x * 3.0, v_largo * 0.04)));
	float manchas = ruido(vec2(v_lado * 6.0, v_largo * 0.12));
	vec3 c = mix(color_pista.rgb, color_rodada.rgb, franjas * 0.7 + manchas * 0.25);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	// Bordes fundidos con un poco de ruido (no una linea recta).
	float borde = min(v_lado, 1.0 - v_lado);
	float corte = 0.12 + ruido(vec2(v_largo * 0.08, v_lado * 4.0)) * 0.1;
	ALPHA = opacidad * smoothstep(0.0, corte, borde) * (0.75 + manchas * 0.25);
}
