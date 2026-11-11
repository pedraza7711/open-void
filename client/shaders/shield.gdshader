shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_front, shadows_disabled;

// ============================================================
//  BURBUJA DE ESCUDO
//
//  Como esfera aditiva de alpha plano, cubria la nave entera de
//  azul y anulaba su iluminacion. Un escudo debe leerse en el
//  borde y en el punto de impacto, dejando ver el casco.
//
//  cull_front dibuja la cara trasera de la esfera: el casco queda
//  siempre delante y no lo tapa la mitad frontal de la burbuja.
// ============================================================

uniform vec3 shield_color : source_color = vec3(0.10, 0.55, 1.0);
uniform float rim_power : hint_range(0.5, 10.0) = 3.5;
uniform float intensity : hint_range(0.0, 3.0) = 0.55;

// Sube a 1.0 en el momento del impacto y decae desde GDScript.
uniform float flash : hint_range(0.0, 1.0) = 0.0;

// Rejilla hexagonal tenue, visible solo cuando el escudo esta activo.
uniform float grid_scale = 14.0;
uniform float grid_strength : hint_range(0.0, 1.0) = 0.35;

varying vec3 v_local;

void vertex() {
	v_local = normalize(VERTEX);
}

void fragment() {
	// En cara trasera la normal apunta en sentido contrario a la vista.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, rim_power);

	// Patron de celdas sobre la esfera.
	vec3 g = v_local * grid_scale;
	vec3 cell = abs(fract(g) - 0.5);
	float lines = smoothstep(0.45, 0.5, max(max(cell.x, cell.y), cell.z));

	float a = rim * intensity;
	a += lines * grid_strength * flash * 0.6;
	a *= (0.25 + flash * 0.75);

	ALBEDO = shield_color;
	EMISSION = shield_color * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
