shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix;

// ============================================================
//  EL TUNEL DEL HIPERESPACIO (EfectoHiperespacio.gd)
//
//  Una esfera alrededor de la camara, vista por dentro (-Z hacia el morro).
//  Se pinta en coordenadas de tubo: el angulo alrededor del eje y la
//  "profundidad" (1/tan del angulo al eje: lo del centro esta lejos). Ruido
//  periodico en el angulo (sin costura) que corre hacia la camara: vetas
//  azules que pasan. El centro, mas claro: el fondo del tunel.
// ============================================================

uniform float opacidad = 0.0;
uniform float tiempo = 0.0;
uniform vec3 color_fondo : source_color = vec3(0.015, 0.035, 0.11);
uniform vec3 color_vetas : source_color = vec3(0.32, 0.55, 1.0);
uniform vec3 color_centro : source_color = vec3(0.75, 0.88, 1.0);

varying vec3 v_dir;

void vertex() {
	v_dir = VERTEX;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float ruido(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
				mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
				mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	vec3 d = normalize(v_dir);
	float al_eje = acos(clamp(-d.z, -1.0, 1.0));
	float prof = 1.0 / max(tan(al_eje), 0.06);
	float ang = atan(d.y, d.x);
	// Angulo en un circulo (periodico) y profundidad que corre.
	vec3 q = vec3(cos(ang) * 2.2, sin(ang) * 2.2, prof * 0.55 + tiempo * 3.2);
	float n = ruido(q * vec3(1.0, 1.0, 1.0)) * 0.6 + ruido(q * vec3(2.3, 2.3, 1.7)) * 0.3 + ruido(q * 5.1) * 0.1;
	float vetas = smoothstep(0.5, 0.85, n);
	vec3 col = mix(color_fondo, color_vetas, vetas * 0.75);
	col += color_centro * 0.55 * exp(-al_eje * 4.0);
	// Hacia atras, oscuro: no hay nada que ver alli.
	col *= mix(1.0, 0.35, smoothstep(1.6, 2.6, al_eje));
	ALBEDO = col;
	ALPHA = opacidad;
}
