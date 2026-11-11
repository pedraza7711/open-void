shader_type sky;

// ============================================================
//  CIELO PROFUNDO ESTILO EVE ONLINE
//  Nebulosa volumétrica por domain-warping + campo estelar
// ============================================================

uniform vec3 deep_space_color : source_color = vec3(0.004, 0.008, 0.020);
uniform vec3 nebula_cold : source_color = vec3(0.08, 0.28, 0.62);   // Azul frio dominante
uniform vec3 nebula_cyan : source_color = vec3(0.20, 0.62, 0.78);   // Cian de realce
uniform vec3 nebula_violet : source_color = vec3(0.34, 0.16, 0.48); // Violeta profundo
uniform vec3 nebula_warm : source_color = vec3(0.62, 0.34, 0.18);   // Naranja tenue lejano

uniform float nebula_intensity = 1.0;
uniform float nebula_scale = 1.35;
uniform float nebula_contrast = 1.8;

uniform float star_intensity = 1.0;
uniform float dust_lane_strength = 0.65;
uniform float sun_glow_strength = 0.45;

// Lo que cambia de un sector a otro (scripts/PaletaSector.gd): por donde
// cae la nebulosa, en que plano del cielo se concentra y cuanta bruma
// tiñe el vacio entre nubes.
uniform vec3 nebula_offset = vec3(0.0);
uniform vec3 band_axis = vec3(0.0, 1.0, 0.0);
uniform float band_width = 0.65;
uniform float haze_strength = 1.0;
// La estrella ilumina la nebulosa que tiene cerca: un resplandor ancho
// del color de realce alrededor del sol.
uniform float nebula_sun_glow = 0.6;

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash13(i + vec3(0.0, 0.0, 0.0)), hash13(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash13(i + vec3(0.0, 1.0, 0.0)), hash13(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0.0, 0.0, 1.0)), hash13(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash13(i + vec3(0.0, 1.0, 1.0)), hash13(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

float fbm4(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec3(37.1, 11.7, 53.3);
		a *= 0.5;
	}
	return v;
}

float fbm6(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 6; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec3(37.1, 11.7, 53.3);
		a *= 0.5;
	}
	return v;
}

// Campo estelar: celdas cubicas con una estrella puntual en posicion aleatoria.
vec3 starfield(vec3 dir, float grid, float threshold, float sharpness, float bright) {
	vec3 p = dir * grid;
	vec3 cell = floor(p);
	vec3 f = fract(p);
	vec3 acc = vec3(0.0);

	// Muestreamos las celdas vecinas para que las estrellas no se corten en los bordes.
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 off = vec3(float(x), float(y), float(z));
				vec3 c = cell + off;
				float h = hash13(c);
				if (h < threshold) { continue; }

				vec3 jitter = vec3(hash13(c + 17.3), hash13(c + 41.7), hash13(c + 83.1));
				float d = length(f - off - jitter);
				float star = pow(max(0.0, 1.0 - d), sharpness);

				// Temperatura de color por estrella: de azul-blanco a ambar.
				float temp = hash13(c + 7.77);
				vec3 tint = mix(vec3(0.70, 0.82, 1.0), vec3(1.0, 0.86, 0.68), temp * temp);
				float mag = mix(0.25, 1.0, hash13(c + 3.21));

				acc += tint * star * mag * bright;
			}
		}
	}
	return acc;
}

void sky() {
	vec3 dir = normalize(EYEDIR);

	// ---- Nebulosa: domain warping de iq para conseguir filamentos y velos ----
	vec3 p = dir * nebula_scale + nebula_offset;

	vec3 q = vec3(
		fbm4(p),
		fbm4(p + vec3(5.2, 1.3, 2.8)),
		fbm4(p + vec3(1.7, 9.2, 3.4))
	);

	vec3 r = vec3(
		fbm4(p + 3.2 * q + vec3(1.7, 9.2, 4.1)),
		fbm4(p + 3.2 * q + vec3(8.3, 2.8, 1.9)),
		fbm4(p + 3.2 * q + vec3(3.9, 6.4, 7.2))
	);

	float f = fbm6(p + 3.6 * r);
	f = pow(clamp(f, 0.0, 1.0), nebula_contrast);

	// Mezcla cromatica guiada por los campos de deformacion.
	vec3 neb = mix(nebula_cold, nebula_cyan, clamp(q.x * 1.6, 0.0, 1.0));
	neb = mix(neb, nebula_violet, clamp(r.y * 1.3, 0.0, 1.0));
	neb = mix(neb, nebula_warm, clamp(pow(r.z, 2.2) * 0.9, 0.0, 1.0));

	// Carriles de polvo oscuro que recortan la nebulosa (clave para que no parezca sopa).
	float lanes = fbm4(p * 2.1 + 13.7);
	float lane_mask = smoothstep(0.28, 0.72, lanes);
	float nebula_mask = f * mix(1.0 - dust_lane_strength, 1.0, lane_mask);

	// Banda: la nebulosa se concentra en un plano del cielo (el suyo en cada
	// sector) y se abre a cielo limpio lejos de el. El borde se deshilacha
	// con ruido para que no sea una franja recta.
	float lat = abs(dot(dir, normalize(band_axis)));
	float band = 1.0 - smoothstep(band_width * 0.35, band_width, lat + (q.y - 0.5) * 0.35);
	nebula_mask *= mix(0.22, 1.25, band);

	// Bruma de fondo muy suave: el vacio del sector tiene el tinte de su
	// nebulosa, no negro neutro.
	float haze = fbm4(p * 0.55 + 7.3);
	vec3 haze_col = mix(nebula_cold, nebula_violet, 0.4) * (0.05 + 0.08 * band) * haze * haze_strength;

	// La estrella enciende la nebulosa cercana.
	float sun_near = 0.0;
	if (LIGHT0_ENABLED) {
		sun_near = pow(max(0.0, dot(dir, LIGHT0_DIRECTION)), 6.0);
	}
	vec3 lit = neb * (1.0 + sun_near * 2.2 * nebula_sun_glow);

	vec3 color = deep_space_color + haze_col + lit * nebula_mask * nebula_intensity;
	color += nebula_cyan * sun_near * sun_near * 0.10 * nebula_sun_glow * (0.4 + f);

	// ---- Estrellas: tres capas de densidad/brillo distintos ----
	vec3 stars = vec3(0.0);
	stars += starfield(dir, 180.0, 0.972, 42.0, 1.00);
	stars += starfield(dir, 420.0, 0.986, 60.0, 0.55);
	stars += starfield(dir,  70.0, 0.988, 26.0, 1.70);

	// La nebulosa densa oculta parcialmente las estrellas detras de ella.
	stars *= mix(1.0, 0.25, clamp(nebula_mask * 1.4, 0.0, 1.0));
	color += stars * star_intensity;

	// ---- Halo de la estrella principal del sistema ----
	if (LIGHT0_ENABLED) {
		float sun_d = max(0.0, dot(dir, LIGHT0_DIRECTION));
		float halo = pow(sun_d, 8000.0) * 8.0 + pow(sun_d, 1500.0) * 0.25;
		color += LIGHT0_COLOR * halo * sun_glow_strength * LIGHT0_ENERGY;
	}

	COLOR = color;
}
