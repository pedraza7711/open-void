// Banderines de un circuito de carreras (CircuitoCarreras.gd): triangulos de
// tela colgados de una cuerda. UV2.x dice cuanto cuelga cada vertice (0 en la
// cuerda, 1 en la punta) y UV2.y su fase: ondean al viento.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 viento = vec3(0.6, 0.0, 0.8);
uniform float fuerza = 0.35;

void vertex() {
	float f = UV2.x;
	float ola = sin(TIME * 7.0 + UV2.y * 6.283 + VERTEX.x * 0.4) * 0.6 + sin(TIME * 11.3 + UV2.y * 3.1) * 0.4;
	VERTEX += normalize(viento) * f * fuerza * (0.6 + ola * 0.4);
	VERTEX.y += f * ola * 0.08;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	BACKLIGHT = COLOR.rgb * 0.35;
}
