shader_type canvas_item;
render_mode blend_add, unshaded;

// ============================================================
//  DESTELLO DE LENTE DEL SOL (DestelloSol.gd)
//
//  Lo que deja el sol en la optica al mirarlo desde el espacio:
//    - nucleo y estrella de puntas pegados al disco,
//    - la raya horizontal larga (anamorfica), del color del sector,
//    - un halo en anillo con un leve corrimiento de color,
//    - fantasmas: discos y aros sobre la linea sol -> centro de pantalla.
//
//  Si algo tapa el sol (el marco de la cabina, una roca, un planeta) el
//  destello se apaga: se mira en la propia imagen si el disco sigue
//  brillando donde deberia estar.
//
//  Mezcla aditiva: lo que se pinta se SUMA a la imagen.
// ============================================================

uniform sampler2D pantalla : hint_screen_texture, filter_linear;
uniform vec2 sol_uv = vec2(0.5, 0.5);
uniform float fuerza : hint_range(0.0, 2.0) = 0.0;
uniform vec3 color_sol : source_color = vec3(1.0, 0.95, 0.88);
// Color del sector (realce de la nebulosa, PaletaSector.gd).
uniform vec3 tinte : source_color = vec3(0.35, 0.65, 1.0);

float lum_max(vec3 c) {
	return max(c.r, max(c.g, c.b));
}

// Fantasma: disco suave (aro > 0: solo el borde) en p, de radio s.
float fantasma(vec2 uv, vec2 p, float s, float aro, float aspecto) {
	float r = length((uv - p) * vec2(aspecto, 1.0));
	float disco = 1.0 - smoothstep(s * 0.7, s, r);
	float borde = exp(-pow((r - s * 0.92) / (s * 0.08), 2.0));
	return mix(disco * (0.55 + 0.45 * r / s), borde, aro);
}

void fragment() {
	vec2 tam = 1.0 / SCREEN_PIXEL_SIZE;
	float aspecto = tam.x / max(tam.y, 1.0);

	// ---- Cuanto del disco se ve: 13 muestras en un circulo de ~4 px ----
	float vis = 0.0;
	vec2 px = SCREEN_PIXEL_SIZE * 4.0;
	vis += smoothstep(0.80, 0.97, lum_max(texture(pantalla, sol_uv).rgb));
	for (int i = 0; i < 12; i++) {
		float a = float(i) * 0.5236;
		vec2 o = vec2(cos(a), sin(a)) * px * (i % 2 == 0 ? 1.0 : 0.5);
		vis += smoothstep(0.80, 0.97, lum_max(texture(pantalla, sol_uv + o).rgb));
	}
	vis /= 13.0;
	float k = fuerza * vis;
	if (k < 0.002) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		vec2 d = (SCREEN_UV - sol_uv) * vec2(aspecto, 1.0);
		float r = length(d);
		vec3 col_raya = mix(color_sol, tinte, 0.65);
		vec3 suma = vec3(0.0);

		// Nucleo y resplandor corto.
		suma += color_sol * (exp(-r * 22.0) * 0.55 + exp(-r * 6.0) * 0.10);

		// Estrella de 6 puntas, finas, que se apagan pronto.
		float ang = atan(d.y, d.x);
		float puntas = pow(abs(cos(ang * 3.0)), 60.0) + 0.5 * pow(abs(cos(ang * 3.0 + 0.52)), 120.0);
		suma += color_sol * puntas * exp(-r * 7.0) * 0.30;

		// Raya anamorfica: una ancha y tenue y otra fina y brillante.
		float raya = exp(-abs(d.y) * 160.0) * exp(-abs(d.x) * 1.3) * 0.38
				+ exp(-abs(d.y) * 900.0) * exp(-abs(d.x) * 3.5) * 0.55;
		suma += col_raya * raya;

		// Halo en anillo, con el rojo algo mas abierto que el azul.
		vec3 halo = vec3(
			exp(-pow((r - 0.335) * 30.0, 2.0)),
			exp(-pow((r - 0.320) * 30.0, 2.0)),
			exp(-pow((r - 0.305) * 30.0, 2.0)));
		suma += halo * mix(vec3(1.0), tinte, 0.5) * 0.045;

		// Fantasmas sobre la linea que pasa por el centro de la pantalla.
		vec2 eje = vec2(0.5) - sol_uv;
		vec3 calido = vec3(1.0, 0.62, 0.30);
		vec3 verde = vec3(0.45, 1.0, 0.55);
		suma += tinte  * fantasma(SCREEN_UV, sol_uv + eje * 0.45, 0.035, 0.0, aspecto) * 0.07;
		suma += calido * fantasma(SCREEN_UV, sol_uv + eje * 0.80, 0.020, 0.0, aspecto) * 0.09;
		suma += tinte  * fantasma(SCREEN_UV, sol_uv + eje * 1.30, 0.090, 0.0, aspecto) * 0.035;
		suma += verde  * fantasma(SCREEN_UV, sol_uv + eje * 1.55, 0.050, 1.0, aspecto) * 0.06;
		suma += calido * fantasma(SCREEN_UV, sol_uv + eje * 2.10, 0.150, 1.0, aspecto) * 0.035;
		suma += tinte  * fantasma(SCREEN_UV, sol_uv + eje * 2.40, 0.030, 0.0, aspecto) * 0.06;

		COLOR = vec4(suma * k, 1.0);
	}
}
