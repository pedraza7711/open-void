shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled,
	diffuse_lambert, specular_disabled, fog_disabled;

// ============================================================
//  CAPA DE NUBES
//
//  Concha independiente sobre la superficie. Aporta lo que mas
//  distingue a un mundo vivo de una bola de roca: bandas, remolinos
//  y un borde de nubes que no coincide con el de los continentes.
//
//  La cobertura se genera por domain warping para que las nubes
//  formen filamentos y frentes en lugar de manchas redondas.
// ============================================================

uniform vec3 cloud_color : source_color = vec3(0.95, 0.96, 0.98);
uniform vec3 shadow_color : source_color = vec3(0.42, 0.47, 0.58);

uniform float coverage : hint_range(0.0, 1.0) = 0.46;
uniform float density : hint_range(0.0, 3.0) = 1.5;
uniform float cloud_scale = 3.4;
uniform float drift_speed = 0.004;

// Bandas latitudinales tipo circulacion atmosferica.
uniform float banding : hint_range(0.0, 1.0) = 0.45;
uniform float band_frequency = 7.0;

uniform float seed_offset = 0.0;
// Depuracion: 1 = pinta la cobertura cruda, 2 = el alfa final.
uniform int debug_view = 0;
uniform vec3 sun_direction = vec3(0.302, -0.822, 0.483);

// La capa se disuelve cuando la camara se acerca a ella, por cualquiera
// de sus dos lados. Una concha de nubes vista desde 300 unidades no se
// lee como nubes: se lee como niebla plana que lava el terreno entero,
// que es justo lo que pasaba en la aproximacion.
uniform float shell_radius = 7420.0;
uniform float approach_fade = 1400.0;

varying vec3 v_unit;
varying vec3 v_world;
varying vec3 v_center;

float hash13(vec3 p3) {
	// La entrada se envuelve sobre un periodo entero ANTES de mezclar.
	//
	// Sin esto, las llamadas con coordenadas grandes -las olas usan
	// n*20000, el detalle fino wp*0.12 sobre wp=n*7000- entran aqui con
	// valores de miles, y en float32 la mezcla pierde tanta resolucion
	// que el ruido se rompe en parches de bordes rectos. Medido en el
	// cielo: un salto de 0.047 entre pixeles contiguos, frente a 0.0008
	// de la misma formula en doble precision.
	//
	// Envolver un indice de reticula ENTERO no rompe la continuidad: la
	// celda [288,289] interpola hash(288)->hash(0) y la celda [289,290]
	// interpola hash(0)->hash(1), asi que en x=289 ambas coinciden. El
	// ruido pasa a ser periodico cada 289 celdas, distancia muy superior
	// a cualquier detalle que se aprecie en pantalla.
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

// Los desplazamientos por octava son PEQUEÑOS a proposito.
//
// Con vec3(31.7, 13.1, 57.3) la coordenada llegaba a ~1140 en la quinta
// octava y, en float32, hash13 pierde alli tanta resolucion que el campo
// se rompe: aparecia un parche de bordes rectos en el cielo, con un
// salto medido de 0.047 de un pixel al siguiente. La misma funcion en
// doble precision da un salto maximo de 0.0008, asi que la culpa no era
// de la formula sino del tamaño de la coordenada. Con estos valores el
// maximo baja a ~75 y el campo se mantiene continuo.
float fbm(vec3 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 6; i++) {
		if (i >= octaves) { break; }
		v += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 4.3);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_unit = normalize(VERTEX);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_center = MODEL_MATRIX[3].xyz;
}

void fragment() {
	vec3 n = normalize(v_unit);

	// Rotacion lenta de la capa: las nubes no van solidarias al suelo.
	float t = TIME * drift_speed;
	float ca = cos(t);
	float sa = sin(t);
	// La semilla se envuelve en [0,1): desplazar una reticula de celda
	// unidad mas alla de eso no aporta variedad y solo agranda la
	// coordenada, que es justo lo que rompe el hash en float32.
	float sw = fract(seed_offset * 0.31830989);
	vec3 p = vec3(n.x * ca - n.z * sa, n.y, n.x * sa + n.z * ca) * cloud_scale
		+ vec3(sw, fract(sw + 0.37), fract(sw + 0.71));

	// Domain warping: convierte manchas redondas en frentes y filamentos.
	vec3 q = vec3(fbm(p, 3), fbm(p + vec3(4.1, 1.7, 9.2), 3), fbm(p + vec3(7.3, 2.9, 3.1), 3));
	float f = fbm(p + 2.6 * q, 5);

	// Bandas de circulacion: mas nubes en ciertas latitudes.
	float band = 0.5 + 0.5 * sin(n.y * band_frequency + fbm(p * 0.7, 2) * 2.0);
	f = mix(f, f * (0.55 + 0.75 * band), banding);

	float a = smoothstep(1.0 - coverage, 1.0 - coverage + 0.22, f) * density;
	a = clamp(a, 0.0, 1.0);

	// Autosombreado: los bordes finos se ven mas claros que el nucleo.
	float thickness = smoothstep(0.0, 0.55, a);
	vec3 col = mix(cloud_color, shadow_color, (1.0 - thickness) * 0.35);

	// Realce calido en el terminador, igual que en la superficie.
	float sun_face = dot(n, -normalize(sun_direction));
	float twilight = smoothstep(0.28, 0.0, abs(sun_face)) * step(-0.2, sun_face);
	col = mix(col, col * vec3(1.55, 0.88, 0.66), twilight * 0.6);

	// Disolucion al acercarse a la capa.
	float cam_dist = length(CAMERA_POSITION_WORLD - v_center);
	a *= smoothstep(0.0, approach_fade, abs(cam_dist - shell_radius));

	if (debug_view == 6) {
		float v = fbm(p, 5);            // 5 octavas, sin deformar
		ALBEDO = vec3(v);
		ALPHA = 1.0;
	} else if (debug_view == 7) {
		float v = fbm(p + 2.6 * q, 3);  // deformado, solo 3 octavas
		ALBEDO = vec3(v);
		ALPHA = 1.0;
	} else if (debug_view == 3) {
		float v = vnoise(p);
		ALBEDO = vec3(v);
		ALPHA = 1.0;
	} else if (debug_view == 4) {
		float v = fbm(p, 3);
		ALBEDO = vec3(v);
		ALPHA = 1.0;
	} else if (debug_view == 5) {
		ALBEDO = q;
		ALPHA = 1.0;
	} else if (debug_view == 1) {
		ALBEDO = vec3(f, f, f);
		ALPHA = 1.0;
	} else if (debug_view == 2) {
		ALBEDO = vec3(a, a, a);
		ALPHA = 1.0;
	} else {
		ALBEDO = col;
		ALPHA = a;
	}
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
