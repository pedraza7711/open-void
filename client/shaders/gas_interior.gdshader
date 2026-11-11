shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

// ============================================================
//  DENTRO DE UN GIGANTE GASEOSO (GasInterior.gd)
//
//  La esfera del gaseoso (planet_gas.gdshader) se ve desde fuera; desde
//  dentro, con cull_back, no se ve nada y bajo las nubes quedaba el espacio
//  negro. Esta es una concha justo por debajo de la capa de nubes, vista
//  POR DENTRO (cull_front), que pinta niebla sobre todo lo que hay delante:
//  lee la profundidad de la escena y, cuanto mas lejos esta lo que hay en
//  cada pixel, mas niebla. Lo que no tiene nada detras (el cielo) se queda
//  en niebla entera.
//
//  Sin prueba de profundidad: tiene que pintar ENCIMA de la nave y de la
//  refineria, no quedar tapada por ellas. Por eso solo se enciende con la
//  camara dentro (`dentro`), o desde fuera taparia el planeta entero.
// ============================================================

uniform sampler2D profundidad : hint_depth_texture, filter_nearest;
uniform vec3 color_arriba : source_color = vec3(0.86, 0.74, 0.56);
uniform vec3 color_abajo : source_color = vec3(0.30, 0.20, 0.13);
// Vertical local (hacia fuera del planeta) en espacio de VISTA.
uniform vec3 arriba_vista = vec3(0.0, 1.0, 0.0);
// Niebla por metro: sube con la profundidad (GasInterior.gd).
uniform float densidad = 0.002;
// 0 fuera de las nubes, 1 dentro; en medio se funde.
uniform float dentro : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float z = texture(profundidad, SCREEN_UV).x;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	v.xyz /= v.w;
	// Lo que hay en el pixel, o la propia concha si no hay nada mas cerca.
	float d = min(length(v.xyz), length(VERTEX));
	float niebla = 1.0 - exp(-d * densidad);
	vec3 dir = normalize(VERTEX);
	// Mirando arriba entra la luz filtrada; mirando abajo, el abismo.
	float h = dot(dir, normalize(arriba_vista)) * 0.5 + 0.5;
	ALBEDO = mix(color_abajo, color_arriba, smoothstep(0.0, 1.0, h));
	ALPHA = clamp(niebla, 0.0, 1.0) * dentro;
}
