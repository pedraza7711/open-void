shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, fog_disabled;

// ============================================================
//  ARBOLES LEJANOS (impostores) - ver scripts/ImpostoresArboles.gd
//
//  Los arboles de verdad (PlanetSurface, vegetacion_viento.gdshader) solo
//  llegan a unos cientos de metros: los siembra la CPU y cada uno tiene
//  cientos de triangulos. Mas alla, un cartel de dos triangulos con la foto
//  de su especie, colocado aqui:
//
//    - Donde: una reticula fija del mundo sobre las caras de un cubo
//      (proyeccion tangente: celdas casi iguales en todo el planeta).
//      INSTANCE_ID es el bloque relativo a la camara; el contenido de cada
//      celda depende solo de la celda, asi que al moverse nada salta.
//    - Si hay arbol: la mascara (arboles_mascara.gdshader), horneada una
//      vez por parche con la MISMA cuenta de bosque que pinta el terreno.
//    - A que altura: el suelo que se DIBUJA, leido de la malla del parche
//      (textura parche: normal en rgb, radio en a), sobre el mismo
//      triangulo que pinta la GPU (como PlanetSurface._muestra_parche).
//    - Que especie y que tamaño: las reglas de la siembra cercana, con el
//      hash de la celda.
//    - La bruma: la MISMA perspectiva aerea que el terreno. Sin ella, a un
//      kilometro el suelo es casi color de cielo y los arboles serian
//      puntos negros encima.
// ============================================================

#include "res://shaders/cielo_planeta.gdshaderinc"

// --- Fotos de las especies (ImpostoresArboles.hornea) ---
// Color: el de vertice de la malla, en sRGB tal cual (sin source_color: se
// pasa a lineal aqui DESPUES de aplicar el tono de la instancia, igual que
// vegetacion_viento). Normal: en la base de la camara del horneado.
uniform sampler2D atlas_color : filter_linear_mipmap, repeat_disable;
uniform sampler2D atlas_normal : filter_linear_mipmap, repeat_disable;
uniform int atlas_cols = 8;
uniform int atlas_rows = 3;
// Lado de la casilla en alturas del arbol (la malla mide 1 de alto).
uniform float esp_lado[40];
uniform int esp_pino[16];
uniform int n_pino = 0;
uniform int esp_fron[16];
uniform int n_fron = 0;
uniform int esp_otono[16];
uniform int n_otono = 0;
// Grupos de ARBOLES_GRUPO arboles en una sola foto (segundo nivel, lejos).
uniform int grupo_pino[8];
uniform int n_grupo_pino = 0;
uniform int grupo_fron[8];
uniform int n_grupo_fron = 0;
uniform int grupo_otono[8];
uniform int n_grupo_otono = 0;
const float ARBOLES_GRUPO = 4.0;
// Nivel 3 (de 2 a 4 km): la misma foto de grupo en celdas de 24 m, mas ancha y
// algo mas alta. Cubre ANCHO_N3 * ALTO_N3 veces lo de un grupo del nivel 2.
const float ANCHO_N3 = 2.0;
const float ALTO_N3 = 1.25;

// --- Malla del parche y su mascara de bosque ---
uniform sampler2D parche : filter_nearest, repeat_disable;
uniform sampler2D mascara : filter_linear, repeat_disable;
uniform int parche_res = 256;
uniform vec3 parche_c = vec3(0.0, 1.0, 0.0);
uniform vec3 parche_t = vec3(1.0, 0.0, 0.0);
uniform vec3 parche_b = vec3(0.0, 0.0, 1.0);
uniform float parche_half = 0.1;
uniform float parche_step = 0.001;
uniform float parche_k = 0.0;
// Rejilla del parche densa en el centro (PlanetSurface.PARCHE_K): fraccion del
// semiancho -> posicion lineal en [-1, 1], y al reves. k = 0: uniforme.
float parche_ginv(float x, float k) {
	if (k <= 0.001) { return x; }
	float y = x * sinh(k);
	return log(y + sqrt(y * y + 1.0)) / k;
}
float parche_g(float s, float k) {
	return k <= 0.001 ? s : sinh(k * s) / sinh(k);
}
// La mascara del parche ANTERIOR y su base, mientras se funde con la nueva
// (ImpostoresArboles._cambia_juego): con un cambio de golpe, los arboles cuya
// probabilidad cruzaba su umbral aparecian o se iban todos en un fotograma.
uniform sampler2D mascara_vieja : filter_linear, repeat_disable;
uniform vec3 vieja_c = vec3(0.0, 1.0, 0.0);
uniform vec3 vieja_t = vec3(1.0, 0.0, 0.0);
uniform vec3 vieja_b = vec3(0.0, 0.0, 1.0);
uniform float vieja_half = 0.1;
uniform float vieja_step = 0.001;
uniform float mezcla_mascara = 1.0;
// Factor de densidad, el mismo que la siembra cercana (DENSIDAD_ARBOL).
uniform float densidad_arboles = 1.0;

// --- Reticula: cara del cubo y celda de la camara ---
// Por NODO (hasta tres, uno por cara del cubo que toque el anillo): el
// material es uno solo.
instance uniform vec3 cara_f = vec3(0.0, 1.0, 0.0);
instance uniform vec3 cara_u = vec3(1.0, 0.0, 0.0);
instance uniform vec3 cara_v = vec3(0.0, 0.0, 1.0);
instance uniform int cara_id = 0;
instance uniform ivec2 celda_cam = ivec2(0);
// Rectangulo de celdas de ESTA cara que cubre el anillo: primera celda y
// bloques por fila. Cada instancia del MultiMesh es un bloque de 4x4
// celdas (16 carteles en la malla, VERTEX.z = indice dentro del bloque):
// con una instancia por arbol, el bufer de transformadas pesaba 35 MB.
instance uniform ivec2 celda0 = ivec2(0);
instance uniform int ancho_bloques = 1;
// Lo que mide como minimo una celda en esta cara cerca de la camara (m):
// descarta bloques enteros fuera del anillo antes de calcular nada.
instance uniform float paso_min = 4.0;
// 1: un arbol por celda de 6 m. 2: lejos, un GRUPO de cuatro por celda de
// 12 m: la misma densidad con la cuarta parte de vertices, que es lo que
// cuesta (medido: 0,68 ms de 1,1 eran solo lanzar vertices vacios). 3: aun
// mas lejos, grupos en celdas de 24 m (ANCHO_N3).
instance uniform int nivel = 1;
// Radio HORIZONTAL que cubre este nodo, y el hueco de dentro (niveles 2 y 3): el
// anillo se mide en distancia a la camara, asi que desde 1200 m de altura
// nada a menos de 1200 m puede estar dentro.
instance uniform float radio_h = 1800.0;
instance uniform float radio_h_in = 0.0;
// Paso de la reticula en la coordenada de cara (x en [-1, 1]).
uniform float delta = 0.001;

// --- Camara y fundidos (en metros, distancia al pie del arbol) ---
uniform vec3 cam_local = vec3(0.0);
// Relevo con los arboles de verdad: el mismo tramo en el que ellos se van.
uniform float dentro_ini = 0.0;
uniform float dentro_fin = 0.0;
// 0..1: cuanto del hueco de los arboles de verdad se respeta. Al llegar el
// primer lote los cercanos entran en 0,8 s; el hueco se abre igual de despacio.
uniform float dentro_mezcla = 1.0;
uniform float fuera_ini = 1400.0;
uniform float fuera_fin = 1800.0;
// Relevo entre niveles: el 1 se va y el 2 entra entre 0,8 y 1 de esto (0: solo el 1).
uniform float corte_nivel = 0.0;
// Lo mismo entre el 2 y el 3 (0: no hay 3).
uniform float corte_nivel2 = 0.0;
// Cuanto se refuerza la cobertura de los arboles lejanos (1: nada).
uniform float cuerpo_lejos = 2.2;

uniform float planet_radius = 7000.0;
uniform float r_mar = 7000.0;
uniform vec3 sun_direction = vec3(0.302, -0.822, 0.483);
uniform float hundido = 0.35;
// Depuracion (IMPOSTORES_DEPURA): 1 = un cartel magenta en cada celda del
// anillo, sin mascara; 2 = ademas sin parche (a 300 m fijos); 3 = la
// mascara en color (rojo = probabilidad); 4 = lo de siempre en magenta y sin
// bruma; 5 = solo el coste de los vertices (no se dibuja nada); 6 = solo el
// coste fijo de cada vertice; 7 = colores de verdad sin bruma; 8 = magenta
// plano (emision, sin luz ni bruma) para que un banco cuente pixeles.
uniform int depura = 0;

// --- Bruma (copiada del material del terreno cada fotograma) ---
uniform vec3 haze_color : source_color = vec3(0.30, 0.52, 0.82);
uniform float haze_distance = 600.0;
uniform float haze_distance_high = 9000.0;
uniform float haze_ceiling = 2600.0;
uniform float haze_scale_height = 180.0;
uniform vec3 atmo_color : source_color = vec3(0.22, 0.55, 1.0);
uniform vec3 sunset_color : source_color = vec3(1.0, 0.55, 0.25);
const vec3 HAZE_NEUTRO = vec3(0.0742, 0.2346, 0.6376);

varying float v_vis;
varying vec3 v_tinte;
varying vec3 v_r;
varying vec3 v_u;
varying vec3 v_f;
varying float v_semilla;

// Hash entero para la reticula: indices exactos, sin perder precision con
// coordenadas grandes como el hash de seno.
uint pcg(uint v) {
	uint s = v * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return (w >> 22u) ^ w;
}

float h_celda(ivec2 c, uint sal) {
	uint h = pcg(uint(c.x + 1048576) ^ pcg(uint(c.y + 1048576) ^ pcg(uint(cara_id) * 977u + uint(nivel) * 131u + sal)));
	return float(h >> 8u) / 16777216.0;
}

// Probabilidad de que una celda de este nivel tenga cartel, para que salgan
// los mismos arboles por metro cuadrado (p: la de un arbol en 6 m). En el 3
// no llega a 1 en bosque cerrado: lo que falta lo pone el cartel mas grande.
float prob_celda(float p, int nv) {
	if (nv == 3) {
		return min(1.0, p * 16.0 / (ARBOLES_GRUPO * ANCHO_N3 * ALTO_N3));
	}
	return nv == 2 ? min(1.0, p * 4.0 / ARBOLES_GRUPO) : p;
}

vec3 srgb_a_lineal(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void vertex() {
	int sub = int(VERTEX.z + 0.5);
	ivec2 base = celda0 + ivec2(INSTANCE_ID % ancho_bloques, INSTANCE_ID / ancho_bloques) * 4;
	ivec2 ij = base + ivec2(sub % 4, sub / 4);
	v_vis = 0.0;
	v_tinte = vec3(1.0);
	v_r = vec3(1.0, 0.0, 0.0);
	v_u = vec3(0.0, 1.0, 0.0);
	v_f = vec3(0.0, 0.0, 1.0);
	v_semilla = 0.0;
	vec3 salida = vec3(0.0);

	// Lo mas barato primero. Un bloque entero fuera del circulo: sin un
	// solo hash (la rejilla es cuadrada y el anillo, redondo).
	vec2 rel = (vec2(base - celda_cam) + 2.0) * paso_min;
	// depura 6: solo el coste fijo de cada vertice, sin calcular nada.
	float holgura = 4.0 * 1.42 * paso_min;
	bool ok = depura != 6 && dot(rel, rel) < (radio_h + holgura) * (radio_h + holgura);
	if (radio_h_in > 0.0) {
		// Bloque entero dentro del hueco que cubre el nivel 1.
		vec2 lejano = abs(rel) + 2.0 * paso_min;
		ok = ok && dot(lejano, lejano) > radio_h_in * radio_h_in;
	}
	float delta_n = delta * (nivel == 3 ? 4.0 : float(nivel));
	float h1 = 1.0;
	vec2 xy = vec2(0.0);
	if (ok) {
		h1 = h_celda(ij, 37u);
		ok = depura == 1 || depura == 2 || depura == 3 || nivel >= 2 || h1 < 0.9;
	}
	if (ok) {
		vec2 jit = vec2(h_celda(ij, 11u), h_celda(ij, 23u)) - 0.5;
		xy = (vec2(ij) + 0.5 + jit * 0.9) * delta_n;
		if (abs(xy.x) > 1.0 || abs(xy.y) > 1.0) {
			ok = false;   // es de otra cara: la dibuja el nodo de esa cara
		}
	}
	vec3 dir = cara_f;
	float area = 1.0;
	if (ok) {
		vec2 ab = tan(xy * 0.78539816);
		dir = normalize(cara_f + ab.x * cara_u + ab.y * cara_v);
		// Area de la celda respecto de la del centro de la cara: la
		// densidad por metro cuadrado no depende del sitio.
		area = (1.0 + ab.x * ab.x) * (1.0 + ab.y * ab.y) / pow(1.0 + ab.x * ab.x + ab.y * ab.y, 1.5);
		// Cerca de la camara: el anillo, en linea recta sobre la esfera.
		float lejos = distance(dir, normalize(cam_local)) * planet_radius;
		if (lejos > fuera_fin || (depura == 0 && nivel == 1 && h1 > 0.9 * area * densidad_arboles)) {
			ok = false;
		}
	}

	// Suelo dibujado: el triangulo de la malla del parche.
	float r = planet_radius + 300.0;
	vec2 uv_m = vec2(0.0);
	if (ok && depura != 2) {
		float dd = dot(dir, parche_c);
		float fi = (parche_ginv(dot(dir, parche_t) / max(dd, 1e-6) / parche_half, parche_k) + 1.0) * parche_half / parche_step;
		float fj = (parche_ginv(dot(dir, parche_b) / max(dd, 1e-6) / parche_half, parche_k) + 1.0) * parche_half / parche_step;
		float lim = float(parche_res - 1);
		if (dd <= 0.0 || fi < 0.0 || fj < 0.0 || fi >= lim || fj >= lim) {
			ok = false;
		} else {
			int i0 = int(fi);
			int j0 = int(fj);
			float ai = fi - float(i0);
			float aj = fj - float(j0);
			float r00 = texelFetch(parche, ivec2(i0, j0), 0).a;
			float r10 = texelFetch(parche, ivec2(i0 + 1, j0), 0).a;
			float r01 = texelFetch(parche, ivec2(i0, j0 + 1), 0).a;
			if (ai + aj <= 1.0) {
				r = r00 + (r10 - r00) * ai + (r01 - r00) * aj;
			} else {
				float r11 = texelFetch(parche, ivec2(i0 + 1, j0 + 1), 0).a;
				r = r11 + (r01 - r11) * (1.0 - ai) + (r10 - r11) * (1.0 - aj);
			}
			uv_m = vec2(fi, fj) / lim;
		}
	}

	// Distancia y fundidos: nada que hacer fuera del anillo.
	vec3 pie = dir * (r - hundido);
	float vis = 0.0;
	if (ok) {
		float d = length(pie - cam_local);
		vis = (dentro_fin > 0.0 ? mix(1.0, smoothstep(dentro_ini, dentro_fin, d), dentro_mezcla) : 1.0)
			* (1.0 - smoothstep(fuera_ini, fuera_fin, d));
		if (corte_nivel > 0.0) {
			float k2 = smoothstep(corte_nivel * 0.8, corte_nivel, d);
			vis *= nivel >= 2 ? k2 : 1.0 - k2;
		}
		if (corte_nivel2 > 0.0 && nivel >= 2) {
			float k3 = smoothstep(corte_nivel2 * 0.8, corte_nivel2, d);
			vis *= nivel == 3 ? k3 : 1.0 - k3;
		}
		if (depura == 2) {
			vis = 1.0;
		}
		if (vis <= 0.001) {
			ok = false;
		}
	}

	// La mascara: probabilidad de arbol, de pino y de otoño en este sitio.
	vec4 m = vec4(1.0, 0.5, 0.0, 0.25);
	if (ok && depura != 1 && depura != 2) {
		m = textureLod(mascara, uv_m, 0.0);
		if (depura == 3) {
			v_tinte = vec3(m.r, m.g * 0.3, m.b) + 0.15;
		} else {
			bool en_nueva = h1 <= prob_celda(m.r * area * densidad_arboles, nivel);
			float presente = en_nueva ? 1.0 : 0.0;
			if (mezcla_mascara < 1.0) {
				// El mismo sitio en la mascara vieja (con su base).
				float dv = dot(dir, vieja_c);
				float vi = (parche_ginv(dot(dir, vieja_t) / max(dv, 1e-6) / vieja_half, parche_k) + 1.0) * vieja_half / vieja_step;
				float vj = (parche_ginv(dot(dir, vieja_b) / max(dv, 1e-6) / vieja_half, parche_k) + 1.0) * vieja_half / vieja_step;
				float lim_v = float(parche_res - 1);
				vec4 mv = m;
				if (dv > 0.0 && vi >= 0.0 && vj >= 0.0 && vi < lim_v && vj < lim_v) {
					mv = textureLod(mascara_vieja, vec2(vi, vj) / lim_v, 0.0);
				}
				bool en_vieja = h1 <= prob_celda(mv.r * area * densidad_arboles, nivel);
				presente = mix(en_vieja ? 1.0 : 0.0, presente, mezcla_mascara);
				if (!en_nueva) {
					m = mv;
				}
			}
			if (presente <= 0.001) {
				ok = false;
			}
			vis *= presente;
		}
	}

	if (ok) {
		float h2 = h_celda(ij, 41u);
		float h3 = h_celda(ij, 53u);
		float h4 = h_celda(ij, 67u);
		float h5 = h_celda(ij, 71u);
		float h6 = h_celda(ij, 89u);
		bool es_pino = h3 < m.g;
		float alto = es_pino ? mix(9.0, 15.0, h2) : mix(6.0, 10.5, h2);
		// Tamaño de los arboles de comarca (mascara: a * 4; 1 en el bosque de siempre).
		alto *= m.a * 4.0;
		float ancho = alto * mix(0.88, 1.12, h4);
		int esp = -1;
		if (nivel >= 2) {
			// Los grupos se hornean con arboles de 1 de alto: el tamaño,
			// como el de un arbol suelto.
			if (es_pino && n_grupo_pino > 0) {
				esp = grupo_pino[min(int(h5 * float(n_grupo_pino)), n_grupo_pino - 1)];
			} else if (!es_pino && n_grupo_otono > 0 && h6 < m.b) {
				esp = grupo_otono[min(int(h5 * float(n_grupo_otono)), n_grupo_otono - 1)];
			} else if (!es_pino && n_grupo_fron > 0) {
				esp = grupo_fron[min(int(h5 * float(n_grupo_fron)), n_grupo_fron - 1)];
			}
			ancho = alto;
			if (nivel == 3) {
				ancho = alto * ANCHO_N3;
				alto *= ALTO_N3;
			}
		} else if (es_pino) {
			if (n_pino > 0) {
				esp = esp_pino[min(int(h5 * float(n_pino)), n_pino - 1)];
			}
		} else if (n_otono > 0 && h6 < m.b) {
			esp = esp_otono[min(int(h5 * float(n_otono)), n_otono - 1)];
		} else if (n_fron > 0) {
			esp = esp_fron[min(int(h5 * float(n_fron)), n_fron - 1)];
		}
		if (esp < 0) {
			esp = 0;
			ok = depura > 0;
		}
		if (depura != 3) {
			float v = mix(0.80, 1.15, h2);
			v_tinte = vec3(v * mix(0.95, 1.08, h3), v, v * 0.92);
		}
		v_semilla = h4 * 61.0;

		// Cartel de cara a la camara, con su vertical lo mas cerca posible
		// de la vertical del sitio: de lado es un arbol de pie; desde
		// arriba se inclina hacia atras en vez de quedarse de canto.
		float lado = esp_lado[esp];
		vec3 f = normalize(cam_local - (pie + dir * alto * 0.5));
		vec3 rr = cross(dir, f);
		if (dot(rr, rr) < 1e-6) {
			rr = cross(parche_t, f);
		}
		rr = normalize(rr);
		vec3 uu = normalize(cross(f, rr));
		if (ok) {
			salida = pie + rr * (VERTEX.x * ancho * lado) + uu * (VERTEX.y * alto * lado);
		}
		NORMAL = f;
		int col = esp % atlas_cols;
		int fila = esp / atlas_cols;
		UV = (vec2(float(col), float(fila)) + vec2(VERTEX.x + 0.5, 1.0 - VERTEX.y))
			/ vec2(float(atlas_cols), float(atlas_rows));
		v_vis = vis;
		v_r = normalize((MODELVIEW_MATRIX * vec4(rr, 0.0)).xyz);
		v_u = normalize((MODELVIEW_MATRIX * vec4(uu, 0.0)).xyz);
		v_f = normalize((MODELVIEW_MATRIX * vec4(f, 0.0)).xyz);
	}
	// Sin arbol: se colapsa y ni se rasteriza.
	VERTEX = (depura == 5 || depura == 6) ? vec3(0.0) : salida;
}

void fragment() {
	vec4 c = texture(atlas_color, UV);
	if (depura > 0 && depura < 4) {
		c = depura == 3 ? vec4(1.0) : vec4(1.0, 0.0, 1.0, 1.0);
	}
	// Cobertura por tramado (como el fundido de vegetacion_viento): en las
	// mipmaps lejanas el alfa es la FRACCION cubierta, y el tramado la
	// conserva; un corte en 0,5 adelgazaria los arboles con la distancia.
	// Lejos (19/10/2026) la cobertura se refuerza: un arbol de 2-3 px salia
	// como motas sueltas del tramado y la bruma se lo comia; asi el bosque
	// lejano se lee como mancha. SIN_CUERPO_LEJOS=1 lo quita (ImpostoresArboles).
	float a = min(c.a * mix(1.0, cuerpo_lejos, smoothstep(900.0, 2600.0, length(VERTEX))), 1.0) * v_vis;
	float umbral = fract(52.9829189 * fract(dot(FRAGCOORD.xy + vec2(v_semilla), vec2(0.06711056, 0.00583715))));
	if (umbral >= a) {
		discard;
	}
	vec3 n = texture(atlas_normal, UV).xyz * 2.0 - 1.0;
	NORMAL = normalize(v_r * n.x + v_u * n.y + v_f * n.z);
	vec3 col = srgb_a_lineal(clamp(c.rgb * v_tinte, vec3(0.0), vec3(1.0)));
	float spec = 0.25;
	vec3 emis = vec3(0.0);

	// --- Perspectiva aerea: la del terreno (planet_biomes.gdshader) ---
	vec3 planet_centre = MODEL_MATRIX[3].xyz;
	float cam_alt = length(CAMERA_POSITION_WORLD - planet_centre) - planet_radius;
	float fuera_aire = 1.0 - smoothstep(haze_ceiling * 0.6, haze_ceiling, cam_alt);
	if (fuera_aire > 0.001 && depura < 4) {
		float view_dist = length(VERTEX);
		vec3 frag_w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 rd_b = (frag_w - CAMERA_POSITION_WORLD) / max(view_dist, 0.001);
		vec3 cam_up = normalize(CAMERA_POSITION_WORLD - planet_centre);
		float H = max(haze_scale_height, 1.0);
		float hc = max(length(CAMERA_POSITION_WORLD - planet_centre) - r_mar, 0.0);
		float hf = max(length(frag_w - planet_centre) - r_mar, 0.0);
		float dc = exp(-hc / H);
		float df = exp(-hf / H);
		float dh = hc - hf;
		float densidad = abs(dh) > 0.5 ? H * (df - dc) / dh : 0.5 * (dc + df);
		float optica = view_dist * densidad;
		float hd = mix(haze_distance, haze_distance_high,
			clamp(cam_alt / max(haze_ceiling, 1.0), 0.0, 1.0));
		float bruma = (1.0 - exp(-optica / max(hd, 1.0))) * fuera_aire;
		vec3 to_sun_l = -normalize(sun_direction);
		vec3 cielo_b = cp_cielo(rd_b, cam_up, to_sun_l, atmo_color, sunset_color);
		float tinte = clamp(length(haze_color - HAZE_NEUTRO) * 2.2, 0.0, 0.8);
		vec3 tenido = haze_color * (cp_lum(cielo_b) / max(cp_lum(haze_color), 0.02));
		cielo_b = mix(cielo_b, tenido, tinte);
		col *= 1.0 - bruma;
		emis = cielo_b * bruma;
		spec *= 1.0 - bruma;
	}
	if (depura == 4) {
		col = vec3(1.0, 0.0, 1.0);
	}
	if (depura == 8) {
		col = vec3(0.0);
		emis = vec3(1.0, 0.0, 1.0);
		spec = 0.0;
	}
	ALBEDO = col;
	EMISSION = emis;
	ROUGHNESS = 0.92;
	SPECULAR = spec;
}
