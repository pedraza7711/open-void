// ============================================================
//  MASCARA DE BOSQUE para los arboles lejanos
//
//  Copia de la cuenta de planet_biomes.gdshader ("Humedad: prado, pasto
//  seco y bosque"), igual que Bosques.gd, que la usa la siembra cercana. Si
//  se toca alli, tocarlo aqui y en Bosques.gd.
//
//  La usa arboles_mascara.gdshader, que la evalua UNA vez por texel de la
//  malla del parche cuando el parche se rehace. Evaluada en el shader de
//  los carteles costaba 3-6 ms por fotograma: cada vertice de cada cartel
//  repetia unos 120 hashes.
// ============================================================

float hash13(vec3 p3) {
	p3 = p3 - floor(p3 / 289.0) * 289.0;
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash13(i), hash13(i + vec3(1,0,0)), f.x),
			mix(hash13(i + vec3(0,1,0)), hash13(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0,0,1)), hash13(i + vec3(1,0,1)), f.x),
			mix(hash13(i + vec3(0,1,1)), hash13(i + vec3(1,1,1)), f.x), f.y), f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec3(1.3, 7.1, 3.9);
		a *= 0.5;
	}
	return v;
}

// Bosques.templado
float bm_templado(vec3 n, float radio, float flora) {
	vec3 wp = n * radio;
	float lat = abs(n.y);
	float arid = smoothstep(0.16, 0.38, lat) * (1.0 - smoothstep(0.40, 0.62, lat));
	arid = clamp(arid * 1.35 + (fbm3(wp / 83.0 + 7.0) - 0.5) * 0.9, 0.0, 1.0);
	float tundra = smoothstep(0.58, 0.82, lat);
	return (1.0 - arid) * (1.0 - tundra) * flora;
}

// Bosques.humedad
float bm_humedad(vec3 n, float radio, float alt, float solana) {
	vec3 wp = n * radio;
	vec3 w70 = wp / 70.0;
	vec3 q = wp / 150.0 + (vec3(vnoise(w70 + 3.1), vnoise(w70 + 17.9), vnoise(w70 + 41.3)) - 0.5) * 1.4;
	float mancha = vnoise(q + vec3(53.1, 11.7, 29.3)) * 0.60
		+ vnoise(wp / 47.0 + vec3(17.3, 71.9, 5.1)) * 0.28
		+ vnoise(wp / 13.0 + vec3(7.7, 2.3, 61.1)) * 0.12;
	return mancha - solana * 0.30
		+ (1.0 - smoothstep(8.0, 80.0, alt)) * 0.12
		- smoothstep(40.0, 110.0, alt) * 0.10;
}

// Bosques.bosque, sin el corte de altura y pendiente (va antes).
float bm_bosque(vec3 n, float radio, float alt, float slope, float hum) {
	float wobble = (fbm3(n * radio / 29.0 + 19.0) - 0.5) * 30.0;
	return smoothstep(0.600, 0.650, hum)
		* (1.0 - smoothstep(0.30, 0.55, slope))
		* (1.0 - smoothstep(95.0, 125.0, alt + wobble))
		* smoothstep(2.0, 8.0, alt);
}
