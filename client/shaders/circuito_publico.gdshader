// El publico de las gradas de un circuito (CircuitoCarreras.gd): figuras muy
// sencillas en un MultiMesh, cada una de su color (COLOR de la instancia). Se
// balancean siempre un poco y, cuando pasan los speeders cerca (`animo`, lo
// pone el script), saltan y levantan los brazos (los vertices con UV2.x = 1).
shader_type spatial;

uniform float animo = 0.0;

varying vec3 v_color;

void vertex() {
	float fase = float(INSTANCE_ID) * 1.7371;
	float ritmo = 2.2 + fract(fase) * 1.6;
	float bote = sin(TIME * ritmo * (1.0 + animo * 2.5) + fase * 6.283);
	VERTEX.y += (0.03 + animo * 0.22) * max(bote, 0.0);
	// Brazos: suben con el animo.
	VERTEX.y += UV2.x * animo * (0.35 + 0.15 * bote);
	VERTEX.x += sin(TIME * 1.3 + fase) * 0.02;
	v_color = COLOR.rgb;
}

void fragment() {
	// Cara y manos (UV.y > 0.8) en tono piel; el resto, la ropa.
	vec3 piel = vec3(0.72, 0.55, 0.42);
	ALBEDO = mix(v_color, piel, step(0.8, UV.y));
	ROUGHNESS = 0.9;
}
