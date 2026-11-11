shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// ============================================================
//  ESTELA SOBRE EL AGUA (EstelaAgua.gd)
//
//  Una cinta tendida sobre la lamina de agua por donde paso la nave. Cada
//  punto de la cinta es mas ancho cuanto mas viejo, asi que la cinta
//  entera dibuja una V abierta detras de la nave, como la estela de una
//  lancha vista desde arriba: una franja central de espuma revuelta que
//  se apaga pronto y dos brazos en los bordes que duran mas.
//
//  UV.x: -1 .. 1 a lo ancho.  UV2.x: edad del punto en segundos.
//  COLOR.a: intensidad con que se dejo ese punto (altura y velocidad).
// ============================================================

uniform float vida_centro = 7.0;
uniform float vida_brazos = 16.0;
uniform vec3 espuma : source_color = vec3(0.93, 0.97, 1.0);

varying float v_edad;
varying float v_int;
varying vec3 v_mundo;

float h3(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float ruido(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x),
		mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x),
		mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	v_edad = UV2.x;
	v_int = COLOR.a;
	v_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ax = abs(UV.x);
	float t = v_edad;
	// Coordenadas del MUNDO para el ruido: la espuma se queda donde cayo.
	// Envueltas en un periodo grande para no perder precision a 20 km.
	vec3 q = mod(v_mundo, 4096.0);
	float n1 = ruido(q / 2.2 + vec3(0.0, t * 0.15, 0.0));
	float n2 = ruido(q / 0.7);
	// Franja central: espuma revuelta, a manchas, que se apaga pronto.
	float centro = (1.0 - smoothstep(0.10, 0.55, ax)) * exp(-t / vida_centro);
	centro *= smoothstep(0.30, 0.75, n1 * 0.7 + n2 * 0.3);
	// Brazos: dos lineas finas en los bordes que se rompen en grumos.
	float brazo = exp(-pow((ax - 0.90) / 0.07, 2.0)) * exp(-t / vida_brazos);
	brazo *= 0.55 + 0.45 * n2;
	// Lineas oblicuas entre el centro y los brazos (las olas de la V).
	float olas = (1.0 - smoothstep(0.55, 0.9, ax)) * smoothstep(0.25, 0.5, ax)
		* smoothstep(0.62, 0.9, n1) * exp(-t / vida_brazos) * 0.5;
	// Recien dejada la estela no empieza de golpe bajo la nave.
	float entra = smoothstep(0.0, 0.25, t);
	float a = clamp(centro * 1.2 + brazo + olas, 0.0, 1.0) * v_int * entra;
	ALBEDO = espuma;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	ALPHA = a;
}
