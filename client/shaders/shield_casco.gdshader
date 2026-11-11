shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled;

// ============================================================
//  ESCUDO CON LA FORMA DE LA NAVE
//
//  Sustituye a la burbuja esferica: cada malla del casco se dibuja
//  otra vez con este material, hinchada `grosor` metros a lo largo
//  de su normal. Asi el escudo es una piel de energia pegada al
//  casco que se lee en el contorno (fresnel) y destella al encajar
//  un golpe.
//
//  El grosor va en metros: se divide por la escala del nodo para
//  que una pieza escalada x5 no salga con una piel cinco veces mas
//  gorda que el resto.
// ============================================================

uniform vec3 shield_color : source_color = vec3(0.10, 0.55, 1.0);
uniform float rim_power : hint_range(0.5, 10.0) = 2.2;
uniform float intensity : hint_range(0.0, 3.0) = 0.9;
uniform float grosor = 0.35;

// Sube a 1.0 en el momento del impacto y decae desde GDScript.
uniform float flash : hint_range(0.0, 1.0) = 0.0;

// Rejilla de celdas en metros, fija al casco (no resbala al moverse).
uniform float celda = 0.9;
uniform float grid_strength : hint_range(0.0, 1.0) = 0.5;

varying vec3 v_obj;

void vertex() {
	float esc = max(length(MODEL_MATRIX[0].xyz), 0.0001);
	VERTEX += NORMAL * (grosor / esc);
	v_obj = VERTEX * esc;
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, rim_power);

	vec3 g = v_obj / celda;
	vec3 c = abs(fract(g) - 0.5);
	float lineas = smoothstep(0.43, 0.5, max(max(c.x, c.y), c.z));

	// Un velo tenue en toda la piel, el contorno fuerte y la rejilla
	// solo mientras dura el destello.
	float a = (0.08 + rim) * intensity;
	a += lineas * grid_strength * flash;
	a *= flash;

	ALBEDO = shield_color;
	EMISSION = shield_color * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
