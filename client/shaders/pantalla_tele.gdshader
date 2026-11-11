shader_type spatial;
render_mode unshaded, cull_disabled;

// EL CRISTAL DE LAS PANTALLAS DE LA CABINA (Avionica.gd), con un toque de
// tele vieja: la version suave de tele_vieja.gdshader (la de la camara
// ventral). Aqui NADA mueve la imagen -ni temblor de filas ni colores
// corridos-: las letras tienen que leerse igual que sin filtro. Solo
// oscurece y aclara encima: barrido, grano, una franja que sube despacio,
// un parpadeo leve y las esquinas algo apagadas. Va en el cristal 3D y no
// en el lienzo, asi que el grano se mueve a cada fotograma aunque la MFD
// solo se redibuje a 30 Hz.

uniform sampler2D imagen_lineal : filter_linear, repeat_disable;
uniform sampler2D imagen_pixel : filter_nearest, repeat_disable;
// Las de fosforo (AvionicaLienzo) van sin filtrar: pixeles gordos.
uniform bool pixelada = false;
uniform float brillo = 1.05;
// 0 limpio, 1 de serie.
uniform float fuerza : hint_range(0.0, 2.0) = 1.0;
// Lineas de barrido en todo el alto del cristal.
uniform float lineas = 180.0;

float azar(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float ruido(float x) {
	float i = floor(x);
	return mix(azar(vec2(i, 0.0)), azar(vec2(i + 1.0, 0.0)), smoothstep(0.0, 1.0, fract(x)));
}

void fragment() {
	vec3 c = pixelada ? texture(imagen_pixel, UV).rgb : texture(imagen_lineal, UV).rgb;
	float t = TIME;

	// Barrido. Se apaga solo cuando las lineas quedan mas finas que un
	// pixel de la vista (de lejos o muy de lado): si no, salen aguas.
	float fase = UV.y * lineas;
	float denso = fwidth(fase);
	float barrido = 0.5 + 0.5 * sin(fase * 6.28318);
	float k_barrido = 0.07 * fuerza * (1.0 - smoothstep(0.35, 0.7, denso));
	c *= 1.0 - k_barrido * (1.0 - barrido);
	// La franja que sube despacio.
	float franja = smoothstep(0.0, 0.1, abs(fract(UV.y + t * 0.05) - 0.5) - 0.4);
	c *= 1.0 - 0.05 * fuerza * (1.0 - franja);
	// Un parpadeo leve y, de vez en cuando, un bajon de un instante.
	float bajon = step(0.96, ruido(t * 1.3));
	c *= 1.0 - (0.015 * ruido(t * 55.0) + 0.06 * bajon) * fuerza;
	// Grano fino (mas en el bajon), flojo en el fondo negro: ahi, con mas,
	// parecia que nevaba dentro de la pantalla.
	float luz = dot(c, vec3(0.299, 0.587, 0.114));
	float grano = azar(floor(UV * vec2(420.0, 260.0)) + fract(t * 9.7));
	c += (grano - 0.5) * (0.012 + 0.03 * luz + 0.05 * bajon) * fuerza;
	// Esquinas algo apagadas.
	vec2 d = UV - 0.5;
	c *= 1.0 - dot(d, d) * 0.45 * fuerza;

	c = max(c, vec3(0.0));
	ALBEDO = c;
	EMISSION = c * brillo;
}
