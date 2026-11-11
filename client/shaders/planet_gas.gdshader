shader_type spatial;

// ============================================================
//  GIGANTE GASEOSO (receta_planeta.js, recetaGas)
//
//  No hay suelo: el planeta entero es una capa de nubes en bandas de
//  latitud. Las bandas se retuercen con turbulencia y FLUYEN en sentidos
//  alternos (rotacion diferencial: cada banda gira a su ritmo), y unas
//  pocas tormentas ovaladas giran sobre si mismas.
//
//  Es puramente visual -el servidor trata la capa de nubes como una
//  esfera lisa (planet_terrain.js, forma 'gas')-, asi que aqui SI vale el
//  ruido por hash: no hay paridad que guardar.
//
//  Lo fino se atenua con el tamaño del PIXEL en el mundo, no con
//  fwidth: fwidth va por bloques de 2x2 y daria tramado (ver la skill).
// ============================================================

render_mode blend_mix, cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec3 banda_0 : source_color = vec3(0.93, 0.88, 0.76);
uniform vec3 banda_1 : source_color = vec3(0.84, 0.70, 0.52);
uniform vec3 banda_2 : source_color = vec3(0.66, 0.46, 0.32);
uniform vec3 banda_3 : source_color = vec3(0.48, 0.32, 0.24);
uniform vec3 tormenta_color : source_color = vec3(0.78, 0.34, 0.22);
uniform vec3 atmo_color : source_color = vec3(0.86, 0.72, 0.52);
uniform float num_bandas = 11.0;
uniform float turbulencia : hint_range(0.0, 1.0) = 0.6;
uniform int tormentas = 2;
uniform float fase = 1.0;
uniform float planet_radius = 14000.0;
// Radianes por segundo del flujo de las bandas. Lento: un gaseoso de verdad
// tarda horas en dar la vuelta; aqui se nota mirando un rato, no de golpe.
uniform float flujo = 0.0016;
// 2*tan(fov/2)/alto_viewport, como en planet_biomes: tamaño de un pixel a
// distancia 1. Lo pone quien monta el material.
uniform float pixel_scale = 0.0017;

varying vec3 v_obj;

float hash13(vec3 p) {
	// Indice envuelto sobre un periodo entero: con coordenadas grandes el
	// hash en float32 se rompia en parches de bordes rectos (skill).
	p = mod(p, 289.0);
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = hash13(i);
	float b = hash13(i + vec3(1.0, 0.0, 0.0));
	float c = hash13(i + vec3(0.0, 1.0, 0.0));
	float d = hash13(i + vec3(1.0, 1.0, 0.0));
	float e = hash13(i + vec3(0.0, 0.0, 1.0));
	float f1 = hash13(i + vec3(1.0, 0.0, 1.0));
	float g = hash13(i + vec3(0.0, 1.0, 1.0));
	float h = hash13(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(a, b, u.x), mix(c, d, u.x), u.y),
		mix(mix(e, f1, u.x), mix(g, h, u.x), u.y), u.z);
}

// fbm con las octavas finas atenuadas hacia su media (0,5) cuando no caben
// en un pixel. `escala_px` es el tamaño del pixel en unidades de `p`.
float fbm(vec3 p, float escala_px) {
	float s = 0.0;
	float amp = 0.5;
	float onda = 1.0;
	// 9 octavas: con 6 la mas fina median ~130 m en un gaseoso de 14 km y,
	// volando cerca de las nubes, todo se veia emborronado. Las que no caben
	// en un pixel se funden a su media y no cuestan centelleo.
	for (int k = 0; k < 9; k++) {
		float w = clamp(onda / max(escala_px * 4.0, 1e-5), 0.0, 1.0);
		s += mix(0.5, vnoise(p), w) * amp;
		p = p * 2.03 + vec3(1.7, 9.2, 4.1);
		amp *= 0.5;
		onda *= 0.4926;
	}
	return s / 0.998046875;
}

vec3 gira_y(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}

void vertex() {
	v_obj = normalize(VERTEX);
}

void fragment() {
	vec3 n = normalize(v_obj);
	float dist = length(VERTEX);
	// Tamaño del pixel sobre la esfera unidad.
	float px = pixel_scale * dist / planet_radius;

	// Rotacion diferencial: cada banda gira a su ritmo y en su sentido.
	float lat = n.y;
	float vel = sin(lat * num_bandas * 1.5708 + fase) * (0.6 + 0.4 * cos(lat * 3.1));
	vec3 q = gira_y(n, TIME * flujo * vel);

	// Turbulencia: el ruido retuerce la latitud (remolinos en el borde
	// entre bandas) y algo la longitud.
	float t1 = fbm(q * 3.0 + vec3(fase), px * 3.0);
	float t2 = fbm(q * 9.0 + vec3(5.2, fase, 1.3), px * 9.0);
	float lat_d = lat + (t1 - 0.5) * 0.16 * turbulencia + (t2 - 0.5) * 0.05 * turbulencia;

	// Perfil de bandas: dos armonicos para que no sean todas iguales.
	float b = sin(lat_d * num_bandas * 3.14159 + fase) * 0.7
		+ sin(lat_d * num_bandas * 1.31 * 3.14159 + fase * 1.7) * 0.3;
	b = b * 0.5 + 0.5;
	vec3 col = mix(banda_3, banda_2, smoothstep(0.0, 0.35, b));
	col = mix(col, banda_1, smoothstep(0.35, 0.65, b));
	col = mix(col, banda_0, smoothstep(0.65, 1.0, b));
	// Vetas finas a lo largo de las bandas.
	float vetas = fbm(vec3(q.x * 2.0, lat_d * 60.0, q.z * 2.0) + vec3(fase), px * 60.0);
	col *= 0.86 + 0.28 * vetas;
	// Copos: textura de nube a escala de decenas de metros. Desde orbita se
	// funde a su media (fbm la atenua con el pixel); volando cerca de la capa
	// es lo que impide que se lea como plastico liso.
	float copos = fbm(q * 220.0 + vec3(fase * 3.0, 2.7, 8.1), px * 220.0);
	// Con contraste: el ruido suave a +-14 % no se distinguia de un degradado.
	// Desde lejos copos vale ~0,5 (fundido) y esto da 0,5: el color medio no cambia.
	col *= 0.82 + 0.36 * smoothstep(0.30, 0.70, copos);

	// Tormentas ovaladas (dos veces mas anchas que altas), con espiral.
	for (int k = 0; k < 6; k++) {
		if (k >= tormentas) { break; }
		float fk = float(k);
		float clat = sin(fase * 1.7 + fk * 2.3) * 0.55;
		float clon = fase * 3.1 + fk * 1.9 + TIME * flujo * 0.4;
		vec3 c = vec3(cos(clon) * sqrt(1.0 - clat * clat), clat, sin(clon) * sqrt(1.0 - clat * clat));
		float r = 0.10 + 0.07 * fract(sin(fase * 12.9 + fk * 7.7) * 437.58);
		vec3 d = n - c;
		vec3 este = normalize(cross(vec3(0.0, 1.0, 0.0), c));
		vec3 norte = cross(c, este);
		vec2 l = vec2(dot(d, este) / (r * 2.0), dot(d, norte) / r);
		float e = length(l);
		if (e < 1.0) {
			float ang = atan(l.y, l.x) + e * 6.0 - TIME * 0.05;
			float espiral = 0.5 + 0.5 * sin(ang * 2.0 + e * 8.0);
			float borde = 1.0 - smoothstep(0.55, 1.0, e);
			vec3 tc = mix(tormenta_color * 0.75, tormenta_color * 1.15, espiral);
			col = mix(col, tc, borde * 0.9);
		}
	}

	// Oscurecimiento del limbo: la luz atraviesa mas gas en el borde.
	float mu = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	col *= mix(0.70, 1.0, pow(mu, 0.45));
	// Y el borde se tiñe del color de su atmosfera.
	col = mix(col, atmo_color, (1.0 - mu) * 0.25);

	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.08;
}
