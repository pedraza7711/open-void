shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Onda que se abre en el agua al pisarla (ReaccionesSuelo.gd). Un anillo
// que crece y se desvanece; `progreso` va de 0 a 1 en su vida y lo mueve
// el script, uno por instancia con el mismo material.
instance uniform float progreso = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = clamp(progreso, 0.0, 1.0);
	float radio = 0.15 + t * 0.8;
	float anillo = exp(-pow((r - radio) / 0.035, 2.0));
	// Un segundo anillo, mas pequeño y algo retrasado.
	float radio2 = max(t - 0.25, 0.0) * 0.8;
	float anillo2 = exp(-pow((r - radio2) / 0.03, 2.0)) * step(0.01, radio2);
	ALBEDO = vec3(0.90, 0.95, 1.0);
	ALPHA = (anillo + anillo2 * 0.6) * (1.0 - t) * 0.55 * (1.0 - smoothstep(0.9, 1.0, r));
}
