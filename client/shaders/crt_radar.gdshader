shader_type spatial;
render_mode unshaded, cull_back;

// ============================================================
//  LA PANTALLITA DE TUBO DEL RACIMO (radar de proximidad)
//
//  Fosforo verde: dos anillos, la cruz, el barrido que gira y deja
//  rastro, algun eco que se enciende al pasarle el barrido, lineas de
//  barrido del tubo y las esquinas oscuras de un cristal abombado. Va por
//  UV (Racimo_Tubo es una lamina con UV de 0 a 1). `encendida` = 0 la
//  deja negra (avionica apagada: el tubo es de la avionica, los relojes no).
// ============================================================

uniform float encendida = 1.0;
uniform vec3 fosforo : source_color = vec3(0.35, 1.0, 0.45);
uniform float vueltas_por_s = 0.33;
uniform float brillo = 2.2;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	// Cristal abombado: un poco de barril.
	vec2 c = uv * 2.0 - 1.0;
	c.x *= 4.0 / 3.0;
	c *= 1.0 + 0.06 * dot(c, c);
	float r = length(c);
	float ang = atan(c.y, c.x);
	float barrido = fract(TIME * vueltas_por_s);
	// Lo que va detras del barrido: 0 justo en el, 1 a una vuelta.
	float detras = fract(barrido - (ang / 6.28318 + 0.5));
	float l = 0.0;
	// anillos y cruz
	l += 0.35 * (1.0 - smoothstep(0.0, 0.012, abs(r - 0.33)));
	l += 0.35 * (1.0 - smoothstep(0.0, 0.012, abs(r - 0.66)));
	l += 0.25 * (1.0 - smoothstep(0.0, 0.008, min(abs(c.x), abs(c.y)))) * step(r, 0.95);
	// el barrido con su estela de fosforo
	l += step(r, 0.95) * (0.9 * exp(-detras * 14.0) + 0.12 * exp(-detras * 3.0));
	// ecos: se encienden al pasar el barrido y se apagan despacio
	for (int k = 0; k < 6; k++) {
		vec2 p = vec2(hash(vec2(float(k), 1.3)), hash(vec2(float(k), 7.9))) * 1.4 - 0.7;
		float pa = atan(p.y, p.x);
		float pd = fract(barrido - (pa / 6.28318 + 0.5));
		float d = length(c - p);
		l += (1.0 - smoothstep(0.015, 0.035, d)) * exp(-pd * 2.5) * 1.4;
	}
	// lineas del tubo y ruido
	l *= 0.82 + 0.18 * sin(uv.y * 380.0);
	l += 0.04 * hash(uv * 400.0 + vec2(TIME * 13.0));
	// esquinas oscuras
	float vi = smoothstep(1.35, 0.7, length((uv * 2.0 - 1.0) * vec2(1.0, 1.1)));
	vec3 col = fosforo * (0.04 + l) * vi * brillo * encendida;
	ALBEDO = col;
}
