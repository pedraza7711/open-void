shader_type canvas_item;
render_mode blend_add, unshaded;

// ============================================================
//  RAYOS DE SOL Y DESTELLO EN EL CRISTAL (RayosSol.gd)
//
//  Rayos: desde cada pixel se marcha hacia el sol en pantalla sumando lo
//  que hay de MUY brillante por el camino (el disco del sol, el cielo entre
//  nubes). Donde una nube o una cresta lo tapa no suma: de ahi salen los
//  haces entre las nubes. Es el "god rays" de pantalla de toda la vida.
//
//  Destello (solo en cabina): un velo calido y arañazos finos del cristal
//  que se encienden al mirar hacia el sol.
//
//  Mezcla aditiva: lo que se pinta se SUMA a la imagen.
// ============================================================

uniform sampler2D pantalla : hint_screen_texture, filter_linear;
uniform vec2 sol_uv = vec2(0.5, 0.5);
uniform float fuerza : hint_range(0.0, 2.0) = 0.0;
uniform float destello : hint_range(0.0, 1.0) = 0.0;
uniform vec3 color_sol : source_color = vec3(1.0, 0.92, 0.78);

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

void fragment() {
	vec2 tam = 1.0 / SCREEN_PIXEL_SIZE;
	float aspecto = tam.x / max(tam.y, 1.0);
	vec3 suma = vec3(0.0);
	if (fuerza > 0.001) {
		const int PASOS = 28;
		vec2 paso = (sol_uv - SCREEN_UV) / float(PASOS) * 0.85;
		vec2 uv = SCREEN_UV;
		float caida = 1.0;
		float acc = 0.0;
		// Desfase por pixel: sin el, los pasos se ven como anillos.
		uv += paso * h21(FRAGCOORD.xy);
		for (int i = 0; i < PASOS; i++) {
			uv += paso;
			if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
				break;
			}
			vec3 c = texture(pantalla, uv).rgb;
			float lum = dot(c, vec3(0.299, 0.587, 0.114));
			acc += smoothstep(0.78, 1.0, lum) * caida;
			caida *= 0.93;
		}
		// Los rayos se apagan lejos del sol.
		vec2 d = (SCREEN_UV - sol_uv) * vec2(aspecto, 1.0);
		float cerca = exp(-length(d) * 1.4);
		suma += color_sol * acc / float(PASOS) * fuerza * 0.9 * cerca;
	}
	if (destello > 0.001) {
		vec2 d = (SCREEN_UV - sol_uv) * vec2(aspecto, 1.0);
		float r = length(d);
		// Velo calido alrededor del sol.
		suma += color_sol * exp(-r * 4.0) * destello * 0.18;
		// Arañazos del cristal: arcos finos centrados en el sol, como los que
		// deja un paño sobre una cristalera, rotos en trozos.
		float arcos = pow(abs(sin(r * 140.0 + h21(floor(SCREEN_UV * vec2(9.0, 5.0))) * 6.0)), 60.0);
		// Pocos trozos y solo en un anillo: con muchos el cristal parecia una
		// diana.
		float trozos = step(0.82, h21(floor(vec2(atan(d.y, d.x) * 7.0, r * 9.0))));
		float anillo = smoothstep(0.08, 0.18, r) * (1.0 - smoothstep(0.45, 0.7, r));
		suma += color_sol * arcos * trozos * anillo * destello * 0.30;
	}
	COLOR = vec4(suma, 1.0);
}
