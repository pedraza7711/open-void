shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, unshaded;

// Hilo de condensacion de una punta de ala (VorticesAla.gd).
// UV.x: -1..1 a lo ancho.  UV.y: edad / vida (0 recien salido, 1 se va).
// COLOR.a: intensidad con la que se dejo ese punto.

float h11(float x) { return fract(sin(x * 127.1) * 43758.5453); }

void fragment() {
	float ancho = 1.0 - smoothstep(0.2, 1.0, abs(UV.x));
	// Deshilachado: a trozos a lo largo, que se van rompiendo con la edad.
	float trozo = h11(floor(UV.y * 40.0 + TIME * 2.0));
	float roto = mix(1.0, smoothstep(0.25, 0.6, trozo), smoothstep(0.1, 0.7, UV.y));
	float vida = 1.0 - smoothstep(0.25, 1.0, UV.y);
	// Nace fino: los primeros metros, casi nada.
	float nace = smoothstep(0.0, 0.05, UV.y);
	ALBEDO = vec3(0.92, 0.95, 0.98);
	ALPHA = ancho * vida * nace * roto * COLOR.a * 0.55;
}
