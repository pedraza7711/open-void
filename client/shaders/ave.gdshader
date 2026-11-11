shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Ave de una bandada (BandadasAves.gd). La malla tiene el cuerpo en x = 0 y
// las alas hacia +-x; UV.x guarda cuanto de ala es cada vertice (0 en el
// cuerpo, 1 en la punta). Las alas baten con INSTANCE_CUSTOM:
//   x: fase propia de cada ave,  y: amplitud (0 posada),  z: frecuencia.

varying float v_ala;

void vertex() {
	v_ala = UV.x;
	float fase = INSTANCE_CUSTOM.x;
	float amp = INSTANCE_CUSTOM.y;
	float frec = INSTANCE_CUSTOM.z;
	float bate = sin(TIME * frec + fase);
	VERTEX.y += bate * amp * v_ala * abs(VERTEX.x) * 0.9;
	// Posada: alas plegadas contra el cuerpo.
	VERTEX.x *= mix(0.25, 1.0, clamp(amp * 4.0, 0.0, 1.0));
}

void fragment() {
	ALBEDO = COLOR.rgb * mix(1.0, 0.75, v_ala);
	ROUGHNESS = 0.9;
}
