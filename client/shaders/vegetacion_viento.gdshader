shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, fog_disabled;

// ============================================================
//  VEGETACION CON VIENTO (arboles y pasto sembrados por MultiMesh)
//
//  Sustituye al StandardMaterial de antes con lo mismo -color de vertice
//  por color de instancia, en sRGB (ver PlanetSurface._crea_multimesh)-
//  mas un balanceo:
//
//    - Crece con el CUADRADO de la altura dentro de la malla (las mallas
//      miden 1 de alto): el pie no se mueve, la copa si. Asi el tronco no
//      "patina" sobre el suelo.
//    - Dos senos de periodo distinto, desfasados por la posicion de cada
//      instancia: no hay dos arboles que se muevan a la vez, y el vaiven no
//      se lee como un metronomo.
//    - Un ruido lento de rachas modula la amplitud: a ratos calma, a
//      ratos se mueve todo el bosque un poco mas.
//
//  El desplazamiento va en coordenadas de la MALLA (antes de la escala de
//  la instancia), asi que `amplitud` es una fraccion de la altura: 0.02 son
//  24 cm en la punta de un pino de 12 m. La direccion la pone el giro
//  aleatorio de cada instancia.
// ============================================================

uniform float amplitud = 0.02;
uniform float velocidad = 1.0;
// Rugosidad del material; el pasto algo mas brillante que las copas.
uniform float rugosidad : hint_range(0.0, 1.0) = 0.92;
// Pasto: todas las hojas con la normal de la vertical de la instancia, como
// el suelo que tienen debajo. Asi la mata se ilumina igual que el terreno y
// se funde con el; con la normal de cada hoja, la mitad de las hojas
// quedaban de espaldas al sol -y oscuras- segun hacia donde se mirase.
uniform bool normal_arriba = false;

// Rocas de RockForm: el detalle de la roca en alta, horneado en un atlas de
// normales (VegetacionMallas.ROCAS_NORMAL). El resto de mallas no lo usa.
uniform bool usa_normal = false;
uniform sampler2D mapa_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;

// Arboles estilizados (VegetacionMallas.malla_estilizada): las copas son
// tarjetas recortadas por una mascara de hojas. Solo cuenta donde UV.x >= 0
// (el tronco va con UV -1: opaco). Las hojas traen la normal ESFERICA de la
// copa: no se le da la vuelta en la cara trasera, o media copa sale oscura.
uniform bool usa_hojas = false;
uniform sampler2D textura_hojas : hint_default_white, filter_linear_mipmap, repeat_disable;

// --- Aparicion sin saltos ---
//
// Lo sembrado se rehace cada tantos metros alrededor de quien mira. Sin
// esto, cada lote nuevo aparecia DE GOLPE -arboles, piedras, matas- y al
// volar bajo se notaba muchisimo. Dos fundidos, los dos por tramado
// (descartando pixeles con un patron fino, sin transparencia ni orden de
// dibujado):
//   - por DISTANCIA a la camara, entre fade_ini y fade_fin: el borde del
//     lote nunca se ve como un corte;
//   - por EDAD de la instancia: INSTANCE_CUSTOM.x guarda el instante en que
//     aparecio (en el reloj de `ahora`), y entra en `fundido_entrada` s;
//     INSTANCE_CUSTOM.y, si no es 0, el instante en que dejo de estar en el
//     lote: sale en el mismo tiempo en vez de desaparecer de golpe.
uniform float fade_ini = 1.0e6;
uniform float fade_fin = 2.0e6;
uniform float ahora = 0.0;
uniform float fundido_entrada = 0.8;
// Rocas: las pequeñas se van antes que las grandes. Con > 0, una instancia
// de ancho `tam` (escala horizontal) se funde entre 0,72 y 1 de
// tam * fade_por_tamano, sin pasar de fade_fin: una piedra de 1 m se va a
// ~100 m, donde ocupa pocos pixeles, y un peñasco de 4 m llega al borde del
// lote. Asi no "aparecen" todas a la vez en el mismo anillo y se dibujan
// menos vertices lejos.
uniform float fade_por_tamano = 0.0;

// Bioluminiscencia (setas, puntas de los sauces). La MASCARA va en el alfa
// del color de vertice de la malla: solo las mallas que la rellenan a
// proposito encienden esto, el resto deja brillo_noche en 0. Brilla de
// noche en el sitio: la vertical de la instancia contra el sol.
uniform vec3 brillo_color : source_color = vec3(1.0, 0.5, 0.15);
uniform float brillo_noche = 0.0;
uniform float brillo_dia = 0.0;
uniform vec3 to_sol = vec3(0.0, 1.0, 0.0);

// Pisadores (ReaccionesSuelo.gd): xyz en el mundo, w = radio. Solo en los
// materiales con `pisable` (pasto, flores, girasoles, juncos).
uniform bool pisable = false;
uniform int pisa_n = 0;
uniform vec4 pisa[4];
uniform float pisa_f[4];


// --- Perspectiva aerea: la MISMA que el terreno (planet_biomes) ---
// La niebla de profundidad del motor no llegaba a este material: con ella
// multiplicada por cien, una roca a 30 m seguia con todo su relieve, y las
// lejanas quedaban como manchas negras nitidas sobre un suelo ya fundido
// con el cielo (se vio sobre la nieve, 10/10/2026). Como los impostores:
// fog_disabled y la bruma del terreno, con sus parametros copiados cada
// fotograma (PlanetSurface._actualiza_reloj). El MultiMesh cuelga del
// centro del planeta: NODE_POSITION_WORLD es ese centro.
#include "res://shaders/cielo_planeta.gdshaderinc"
uniform bool con_bruma = false;
uniform float planet_radius = 7000.0;
uniform float r_mar = 7000.0;
uniform vec3 sun_direction = vec3(0.302, -0.822, 0.483);
uniform vec3 haze_color : source_color = vec3(0.30, 0.52, 0.82);
uniform float haze_distance = 600.0;
uniform float haze_distance_high = 9000.0;
uniform float haze_ceiling = 2600.0;
uniform float haze_scale_height = 180.0;
uniform vec3 atmo_color : source_color = vec3(0.22, 0.55, 1.0);
uniform vec3 sunset_color : source_color = vec3(1.0, 0.55, 0.25);
const vec3 HAZE_NEUTRO = vec3(0.0742, 0.2346, 0.6376);

varying vec3 v_arriba;
varying float v_vis;
varying float v_noche;

vec3 srgb_a_lineal(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void vertex() {
	float dist_inst = length(MODELVIEW_MATRIX[3].xyz);
	if (fade_por_tamano > 0.0) {
		float tam = length(MODEL_MATRIX[0].xyz);
		dist_inst *= max(1.0, fade_fin / max(tam * fade_por_tamano, 1.0));
	}
	float nac = INSTANCE_CUSTOM.x;
	float entra = nac <= 0.0 ? 1.0 : smoothstep(0.0, fundido_entrada, ahora - nac);
	float muere = INSTANCE_CUSTOM.y;
	float sale = muere <= 0.0 ? 1.0 : 1.0 - smoothstep(0.0, fundido_entrada, ahora - muere);
	v_vis = (1.0 - smoothstep(fade_ini, fade_fin, dist_inst)) * entra * sale;
	float h = max(VERTEX.y, 0.0);
	vec3 base = MODEL_MATRIX[3].xyz;
	float fase = dot(base, vec3(0.131, 0.071, 0.113));
	float t = TIME * velocidad;
	float racha = 0.55 + 0.45 * sin(t * 0.23 + fase * 0.05) * sin(t * 0.37 + 1.7);
	float sx = sin(t * 1.30 + fase) * 0.70 + sin(t * 2.90 + fase * 1.7) * 0.30;
	float sz = cos(t * 1.07 + fase * 1.3) * 0.55;
	float k = amplitud * racha * h * h;
	v_arriba = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 arriba_w = normalize((MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_noche = 1.0 - smoothstep(-0.20, 0.08, dot(arriba_w, normalize(to_sol)));
	VERTEX.x += sx * k;
	VERTEX.z += sz * k;

	// --- Lo que pisa: la hierba se aparta (ReaccionesSuelo.gd) ---
	// Cada pisador es un punto del MUNDO con su radio; con fuerza > 1 es el
	// chorro de una nave y ademas ondea. El empuje se calcula en el mundo y
	// se pasa a los ejes de la instancia proyectando sobre sus columnas
	// (sin invertir la matriz por vertice).
	if (pisable && h > 0.0) {
		vec3 empuje = vec3(0.0);
		float aplasta = 0.0;
		for (int i = 0; i < 4; i++) {
			if (i >= pisa_n) {
				break;
			}
			vec3 d = base - pisa[i].xyz;
			float sobre = dot(d, arriba_w);
			vec3 dh = d - arriba_w * sobre;
			float dist = length(dh);
			float r = pisa[i].w;
			float kp = (1.0 - smoothstep(r * 0.35, r, dist))
				* (1.0 - smoothstep(r * 0.8, r * 2.0, abs(sobre)));
			float f = pisa_f[i];
			if (f > 1.0) {
				// Chorro: ondea en vez de quedarse tumbada.
				kp *= 0.7 + 0.3 * sin(TIME * 11.0 + dist * 0.9);
			}
			empuje += (dh / max(dist, 0.001)) * kp * min(f, 1.0);
			aplasta = max(aplasta, kp * min(f, 1.0));
		}
		if (aplasta > 0.001) {
			vec3 cx = MODEL_MATRIX[0].xyz;
			vec3 cz = MODEL_MATRIX[2].xyz;
			vec2 emp_l = vec2(dot(empuje, cx) / dot(cx, cx), dot(empuje, cz) / dot(cz, cz));
			// La punta se va hacia fuera y abajo; la base no se mueve.
			float alto_w = length(MODEL_MATRIX[1].xyz);
			VERTEX.x += emp_l.x * h * alto_w * 0.9;
			VERTEX.z += emp_l.y * h * alto_w * 0.9;
			VERTEX.y *= 1.0 - 0.55 * aplasta;
		}
	}
	// Del todo invisible: se colapsa, y ni se rasteriza.
	if (v_vis <= 0.001) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (v_vis < 0.999) {
		// Ruido de gradiente entrelazado (Jimenez): fino y sin patron visible.
		float umbral = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (umbral > v_vis) {
			discard;
		}
	}
	if (usa_hojas && UV.x >= 0.0) {
		if (texture(textura_hojas, UV).r < 0.5) {
			discard;
		}
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
	}
	// COLOR ya es color de vertice por color de instancia.
	ALBEDO = srgb_a_lineal(clamp(COLOR.rgb, vec3(0.0), vec3(1.0)));
	ROUGHNESS = rugosidad;
	if (normal_arriba) {
		NORMAL = v_arriba;
	}
	if (usa_normal) {
		NORMAL_MAP = texture(mapa_normal, UV).rgb;
	}
	SPECULAR = 0.25;
	vec3 emis = vec3(0.0);
	if (brillo_noche > 0.0) {
		emis = brillo_color * COLOR.a * mix(brillo_dia, brillo_noche, v_noche);
	}
	if (con_bruma) {
		vec3 planet_centre = NODE_POSITION_WORLD;
		float cam_alt = length(CAMERA_POSITION_WORLD - planet_centre) - planet_radius;
		float fuera_aire = 1.0 - smoothstep(haze_ceiling * 0.6, haze_ceiling, cam_alt);
		if (fuera_aire > 0.001) {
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
			float hd = mix(haze_distance, haze_distance_high,
				clamp(cam_alt / max(haze_ceiling, 1.0), 0.0, 1.0));
			float bruma = (1.0 - exp(-view_dist * densidad / max(hd, 1.0))) * fuera_aire;
			vec3 cielo_b = cp_cielo(rd_b, cam_up, -normalize(sun_direction), atmo_color, sunset_color);
			float tinte = clamp(length(haze_color - HAZE_NEUTRO) * 2.2, 0.0, 0.8);
			vec3 tenido = haze_color * (cp_lum(cielo_b) / max(cp_lum(haze_color), 0.02));
			cielo_b = mix(cielo_b, tenido, tinte);
			ALBEDO *= 1.0 - bruma;
			SPECULAR *= 1.0 - bruma;
			emis = emis * (1.0 - bruma) + cielo_b * bruma;
		}
	}
	EMISSION = emis;
}
