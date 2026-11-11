shader_type canvas_item;
render_mode unshaded;

// ============================================================
//  GOTAS EN LA CRISTALERA
//
//  Agua sobre el cristal de la cabina: gotas que hacen de lente sobre
//  la imagen que hay detras y que resbalan hacia atras con el aire.
//
//  Va en una CanvasLayer por debajo de la del HUD, igual que los
//  filtros: asi el HUD no se moja -un HUD con gotas encima no hay quien
//  lo lea- y, sobre todo, la textura de pantalla contiene el fotograma
//  3D COMPLETO. En un shader espacial esa textura se copia ANTES del
//  pase transparente, y dentro de cada gota se habria visto un cielo
//  negro sin atmosfera ni nubes.
//
//  El alfa es la COBERTURA de gota, no 1: fuera de las gotas no se pinta
//  nada y la escena pasa intacta.
// ============================================================

uniform sampler2D pantalla : hint_screen_texture, repeat_disable, filter_linear;

// 0 seco, 1 empapado.
uniform float mojado : hint_range(0.0, 1.0) = 0.0;
// Cuantas celdas de reticula caben a lo alto. Mas celdas, gotas mas
// pequenas y mas numerosas.
uniform float escala = 10.0;
// Cuantas celdas llegan a tener gota con el cristal empapado. La
// primera version las encendia TODAS y el resultado era una malla
// regular de circulos identicos: se leia como una textura, no como
// agua. Lo que hace que parezca lluvia es que sean pocas y desiguales.
uniform float poblacion : hint_range(0.0, 1.0) = 0.30;
// Aumento de la lente. Negativo porque una gota INVIERTE lo que hay
// detras, que es lo que la delata como agua y no como suciedad.
uniform float aumento = -1.7;
// Velocidad a la que las gotas resbalan hacia arriba de la pantalla,
// que es hacia atras en el sentido de la marcha.
uniform float arrastre : hint_range(0.0, 2.0) = 1.0;

// --- Lo que deja el bioma en el cristal (SalpicaduraAgua.set_cristal) ---
// Escarcha que crece desde los bordes (aurora, nieve), una pelicula de
// polvo (sabana, desierto) y esporas que brillan (bosque de setas).
uniform float escarcha : hint_range(0.0, 1.0) = 0.0;
uniform float polvo : hint_range(0.0, 1.0) = 0.0;
uniform float esporas : hint_range(0.0, 1.0) = 0.0;
uniform vec3 color_polvo : source_color = vec3(0.78, 0.64, 0.42);


float h21(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

float vr(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

float fbm2(vec2 p) {
	return vr(p) * 0.5 + vr(p * 2.1 + 7.3) * 0.3 + vr(p * 4.3 + 1.9) * 0.2;
}


void fragment() {
	vec2 tam = 1.0 / SCREEN_PIXEL_SIZE;
	float aspecto = tam.x / max(tam.y, 1.0);
	vec2 escalas = vec2(escala * aspecto, escala);
	vec2 g = SCREEN_UV * escalas;
	vec2 celda = floor(g);

	// Se recorre el vecindario de 3x3 y no solo la celda propia: una
	// gota nace dentro de su celda pero se sale de ella, y sin mirar a
	// las vecinas quedaria cortada por una reticula recta.
	float cobertura = 0.0;
	vec2 centro_mejor = vec2(0.0);
	vec2 rel_mejor = vec2(0.0);

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = celda + vec2(float(i), float(j));
			float ha = h21(c);
			float hb = h21(c + 17.0);
			float hc = h21(c + 43.0);

			// Cada gota tiene su propio umbral: al secarse no se
			// encogen todas a la vez, van desapareciendo por sorteo.
			// Un desvanecimiento uniforme se lee como que baja el
			// brillo de la pantalla, no como que el cristal se seca.
			if (hc > mojado * poblacion) {
				continue;
			}

			// Resbalan hacia arriba, cada una a su ritmo. Las gordas
			// corren mas que las finas, como en un cristal real.
			float y = fract(hb + TIME * (0.010 + 0.070 * hb) * arrastre);
			vec2 centro = c + vec2(0.15 + 0.7 * ha, y);
			// Radios muy desiguales: gotas todas del mismo tamano se
			// leen como una retícula por regulares que sean sus sitios.
			float radio = 0.09 + 0.30 * hb * hb;

			// Alargada en vertical: una gota que resbala deja cola.
			vec2 d = (g - centro) / vec2(1.0, 1.35);
			float m = 1.0 - smoothstep(radio * 0.62, radio, length(d));
			if (m > cobertura) {
				cobertura = m;
				centro_mejor = centro;
				rel_mejor = (g - centro) / radio;
			}
		}
	}

	// La gota es una lente: invierte y aumenta lo que hay detras. Un
	// simple desplazamiento del muestreo solo produce un borron, que se
	// lee como suciedad en el objetivo y no como agua.
	vec2 centro_uv = centro_mejor / escalas;
	float dentro = smoothstep(0.0, 0.55, cobertura);
	vec2 uv = clamp(mix(SCREEN_UV, centro_uv + (SCREEN_UV - centro_uv) * aumento, dentro),
		vec2(0.0), vec2(1.0));
	vec3 col = texture(pantalla, uv).rgb;

	// Reflejo especular: un punto claro descentrado, no un anillo
	// completo. Es lo que delata una gota; con el filo entero iluminado
	// las gotas salian como aros y parecian burbujas de jabon.
	float brillo = 1.0 - smoothstep(0.10, 0.55, length(rel_mejor - vec2(-0.34, -0.34)));
	col += vec3(0.55, 0.62, 0.72) * brillo * dentro * 0.55;
	// Y un borde oscuro fino, que es la sombra del menisco.
	float menisco = smoothstep(0.72, 0.97, length(rel_mejor)) * (1.0 - smoothstep(0.97, 1.05, length(rel_mejor)));
	col *= 1.0 - menisco * 0.35 * dentro;

	// --- Pelicula del bioma ---
	vec2 q = SCREEN_UV * vec2(aspecto, 1.0);
	vec3 pelicula = vec3(0.0);
	float a_pel = 0.0;
	if (escarcha > 0.001) {
		// Desde los bordes hacia dentro, con frente irregular y agujas de
		// hielo. Detras de la escarcha la imagen se ve borrosa.
		vec2 b = min(SCREEN_UV, 1.0 - SCREEN_UV);
		float borde = min(b.x * aspecto, b.y);
		float frente = escarcha * 0.24 * (0.7 + 0.6 * fbm2(q * 5.0));
		float hielo = 1.0 - smoothstep(frente * 0.55, frente, borde);
		float agujas = smoothstep(0.55, 0.75, fbm2(q * 38.0)) * 0.6 + fbm2(q * 120.0) * 0.4;
		float a_h = hielo * (0.45 + 0.45 * agujas);
		vec2 px = SCREEN_PIXEL_SIZE * 6.0;
		vec3 borroso = (texture(pantalla, SCREEN_UV + vec2(px.x, 0)).rgb + texture(pantalla, SCREEN_UV - vec2(px.x, 0)).rgb
			+ texture(pantalla, SCREEN_UV + vec2(0, px.y)).rgb + texture(pantalla, SCREEN_UV - vec2(0, px.y)).rgb) * 0.25;
		vec3 c_h = mix(borroso, vec3(0.86, 0.93, 1.0), 0.55 + 0.35 * agujas);
		pelicula = c_h;
		a_pel = a_h;
	}
	if (polvo > 0.001) {
		// Velo de polvo a manchas y motas mas oscuras.
		float velo = polvo * (0.14 + 0.22 * fbm2(q * 3.0));
		// Motas sueltas y de tamaño desigual: con muchas y en reticula fina el
		// cristal parecia un monitor con grano, no un cristal sucio.
		vec2 cm = q * 140.0;
		vec2 cmi = floor(cm);
		float dm = length(fract(cm) - vec2(0.5)) / (0.15 + 0.3 * h21(cmi + 5.0));
		float motas = step(0.992 - polvo * 0.012, h21(cmi)) * (1.0 - smoothstep(0.6, 1.0, dm)) * polvo * 0.6;
		float a_p = clamp(velo + motas, 0.0, 1.0);
		vec3 c_p = mix(color_polvo, color_polvo * 0.55, motas / max(a_p, 0.001));
		pelicula = mix(pelicula, c_p, a_p / max(a_pel + a_p, 0.001));
		a_pel = max(a_pel, a_p);
	}
	if (esporas > 0.001) {
		// Puntos naranjas pegados al cristal que brillan algo.
		vec2 cs = q * 70.0;
		vec2 ci = floor(cs);
		float hay = step(1.0 - esporas * 0.06, h21(ci + 3.1));
		float d = length(fract(cs) - vec2(0.3 + 0.4 * h21(ci), 0.3 + 0.4 * h21(ci + 9.0)));
		float punto = hay * (1.0 - smoothstep(0.05, 0.16, d));
		pelicula = mix(pelicula, vec3(1.6, 0.75, 0.25), punto);
		a_pel = max(a_pel, punto * 0.9);
	}
	// Las gotas mandan sobre la pelicula (el agua la lava).
	// El color de la pelicula va TAL CUAL con su alfa: mezclarlo antes con la
	// escena lo aplicaba dos veces (alfa al cuadrado) y el polvo no se veia.
	vec3 base_pel = a_pel > 0.001 ? pelicula : col;
	col = mix(base_pel, col, dentro);
	COLOR = vec4(col, max(cobertura, a_pel));
}
