shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

// Un QuadMesh sin textura se dibuja como un cuadrado de borde duro.
// Esta caida radial lo convierte en una mota de polvo creible.

uniform vec4 mote_color : source_color = vec4(0.75, 0.88, 1.0, 0.5);
uniform float softness : hint_range(0.5, 8.0) = 2.6;
uniform float core : hint_range(0.0, 0.5) = 0.06;

void vertex() {
	// Billboard manual: la cara mira siempre a la camara conservando la escala.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0],
		INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0)
	);
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = pow(clamp(1.0 - d, 0.0, 1.0), softness);
	a += smoothstep(core, 0.0, d * 0.5) * 0.5; // nucleo tenue
	a *= mote_color.a * COLOR.a;

	ALBEDO = mote_color.rgb * COLOR.rgb;
	EMISSION = mote_color.rgb * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
