shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_burley;

// ============================================================
//  CONO DE VAPOR (EstelaAgua.gd)
//
//  El anillo de niebla que envuelve a un avion muy rapido en aire humedo,
//  el que sale en las fotos de pasadas bajas sobre el mar. Un cono abierto
//  hacia atras, alrededor del centro de la nave: se dibuja mas denso en el
//  canto (Fresnel), deshilachado con ruido que corre hacia atras, y
//  parpadea, que es como se ve de verdad: aparece y desaparece en
//  fracciones de segundo segun la presion.
//
//  UV.y: 0 en la boca estrecha (delante), 1 en la ancha (detras).
// ============================================================

uniform float fuerza = 0.0;
uniform float tiempo = 0.0;

float h2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float ruido(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	// Canto: el cono se lee por su silueta, no por la cara que mira.
	float canto = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	// Base alta: con 0,25 de base el cono solo se veia por el canto y se leia
	// como una lamina transparente.
	canto = 0.6 + 0.4 * pow(canto, 1.5);
	// Delante nace fino; detras se deshace.
	// El collar: denso hacia el borde trasero (la boca ancha), como en las
	// fotos, y se deshilacha justo despues.
	float largo = smoothstep(0.05, 0.55, UV.y) * (1.0 - smoothstep(0.82, 1.0, UV.y));
	// Hebras que corren hacia atras alrededor del cono.
	float hebras = ruido(vec2(UV.x * 26.0, UV.y * 3.0 - tiempo * 6.0)) * 0.6
		+ ruido(vec2(UV.x * 61.0, UV.y * 7.0 - tiempo * 11.0)) * 0.4;
	float hilo = 0.45 + 0.55 * smoothstep(0.30, 0.8, hebras);
	ALBEDO = vec3(0.95, 0.97, 1.0);
	ROUGHNESS = 1.0;
	ALPHA = clamp(canto * largo * hilo * fuerza * 2.0, 0.0, 1.0);
}
