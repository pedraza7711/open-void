shader_type canvas_item;

// MONITOR DE TELE VIEJA para la camara ventral (CamaraAterrizaje.gd): la
// imagen de la camara pasa por aqui antes de llegar a la MFD. Lineas de
// barrido, grano, una franja que sube despacio, filas que tiemblan de
// lado, colores corridos y, de vez en cuando, un tiron de interferencia.
// Tiene que seguir leyendose para aterrizar: todo flojo salvo los tirones,
// que duran una fraccion de segundo.

uniform sampler2D imagen : filter_linear, repeat_disable;
// 0 limpio, 1 de serie, 2 muy sucia.
uniform float fuerza : hint_range(0.0, 2.0) = 1.4;
// Lineas de barrido en todo el alto.
uniform float lineas = 220.0;

float azar(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float ruido(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(azar(vec2(i, 0.0)), azar(vec2(i + 1.0, 0.0)), smoothstep(0.0, 1.0, f));
}

void fragment() {
	vec2 uv = UV;
	float t = TIME;

	// El tiron: cada pocos segundos, un cuarto de segundo de imagen rota.
	float tiron = step(0.93, ruido(t * 1.7)) * fuerza;
	// Filas que se corren de lado: un temblor fino siempre y, en el tiron,
	// bandas enteras desplazadas.
	float fila = floor(uv.y * lineas);
	float temblor = (azar(vec2(fila, floor(t * 30.0))) - 0.5) * 0.0025 * fuerza;
	float banda = step(0.75, azar(vec2(floor(uv.y * 14.0), floor(t * 20.0)))) * tiron;
	uv.x += temblor + banda * (azar(vec2(fila * 0.1, t)) - 0.5) * 0.08;
	// Y la imagen entera da un saltito vertical en el tiron.
	uv.y = fract(uv.y + tiron * (ruido(t * 40.0) - 0.5) * 0.04);

	// Colores corridos: rojo y azul algo separados del verde.
	float corre = (0.0018 + tiron * 0.006) * fuerza;
	vec3 c;
	c.r = texture(imagen, uv + vec2(corre, 0.0)).r;
	c.g = texture(imagen, uv).g;
	c.b = texture(imagen, uv - vec2(corre, 0.0)).b;

	// Algo desteñida y fria, como un tubo gastado.
	float gris = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(gris) * vec3(0.92, 1.0, 1.04), 0.35 * min(fuerza, 1.0));

	// Lineas de barrido.
	float barrido = 0.5 + 0.5 * sin(UV.y * lineas * 3.14159 * 2.0);
	c *= 1.0 - 0.18 * fuerza * (1.0 - barrido);
	// La franja que sube despacio.
	float franja = smoothstep(0.0, 0.08, abs(fract(UV.y + t * 0.07) - 0.5) - 0.42);
	c *= 1.0 - 0.10 * fuerza * (1.0 - franja);
	// Grano, mas fuerte en el tiron (nieve).
	float grano = azar(UV * vec2(431.0, 293.0) + fract(t * 7.3));
	c += (grano - 0.5) * (0.07 + tiron * 0.35) * fuerza;
	// Esquinas oscuras.
	vec2 d = UV - 0.5;
	c *= 1.0 - dot(d, d) * 0.9 * min(fuerza, 1.2);

	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
