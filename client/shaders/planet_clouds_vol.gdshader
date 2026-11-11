shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

// ============================================================
//  NUBES VOLUMETRICAS
//
//  La capa anterior era una concha con una textura de alfa: plana por
//  construccion, sin espesor, y habia que disolverla al acercarse
//  porque de cerca se leia como niebla pintada. Esta atraviesa de
//  verdad una losa de aire entre dos radios y acumula densidad paso a
//  paso, asi que tiene volumen, se ilumina por dentro y se puede
//  atravesar volando.
//
//  ESTRUCTURA DEL MARCHADO
//
//    1. Se corta el rayo de vision contra las dos esferas que limitan
//       la losa y se queda el tramo util.
//    2. Se recorta por el terreno usando el bufer de profundidad: sin
//       eso las nubes se dibujarian por delante de una montaña que
//       esta mas cerca que ellas.
//    3. Se avanza acumulando densidad y, en cada muestra con nube, se
//       da un segundo marchado corto HACIA EL SOL para saber cuanta
//       luz llega. Eso es lo que separa el lado iluminado del oscuro
//       y lo que hace que una nube parezca un volumen y no una mancha.
//
//  El ruido viene de texturas 3D (NoiseTexture3D). Aqui si se puede:
//  las nubes son puramente esteticas y no las replica el servidor, asi
//  que no hay ninguna paridad que mantener. Muestrear una textura es
//  mucho mas barato que evaluar un fbm por paso, y aqui hay decenas de
//  pasos por pixel.
// ============================================================

#include "res://shaders/cloud_field.gdshaderinc"
#include "res://shaders/cielo_planeta.gdshaderinc"

uniform sampler3D shape_noise : filter_linear, repeat_enable;
uniform sampler3D detail_noise : filter_linear, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

// Radios de la losa de nubes, desde el centro del planeta.
uniform float cloud_bottom = 7300.0;
uniform float cloud_top = 7520.0;

// Tamaño de los rasgos, en unidades de mundo.
uniform float shape_scale = 1500.0;
uniform float detail_scale = 130.0;

uniform float coverage : hint_range(0.0, 1.0) = 0.55;
uniform float density_scale : hint_range(0.0, 4.0) = 1.15;
uniform float erosion : hint_range(0.0, 1.0) = 0.35;

// Absorcion: cuanta luz se come la nube por unidad de camino.
uniform float absorption : hint_range(0.0, 0.1) = 0.020;
uniform float light_absorption : hint_range(0.0, 0.2) = 0.035;

uniform vec3 cloud_color : source_color = vec3(1.0, 0.99, 0.97);
uniform vec3 shadow_color : source_color = vec3(0.42, 0.48, 0.60);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.95, 0.86);
// Brillo directo y dispersion multiple. Una nube real refleja el 70-80%
// de la luz que recibe: sin un termino ambiente generoso, todo lo que no
// mira al sol sale gris sucio.
uniform float sun_intensity : hint_range(0.0, 4.0) = 1.5;
uniform float ambient_strength : hint_range(0.0, 2.0) = 0.62;

// Direccion de PROPAGACION de la luz, igual que en el resto de capas.
uniform vec3 sun_direction = vec3(0.302, -0.822, 0.483);

// El cielo del planeta (cielo_planeta.gdshaderinc): de el salen el color
// del sol segun su altura en cada punto de la nube, la luz AMBIENTE (el
// propio cielo alumbrando la nube por todos lados) y la bruma hacia el
// horizonte. Con los colores fijos de antes, al atardecer las nubes salian
// como manchas negras en vez de rosadas, y de noche como bancos negros.
uniform vec3 atmo_color : source_color = vec3(0.22, 0.55, 1.0);
uniform vec3 sunset_color : source_color = vec3(1.0, 0.55, 0.25);
// Radio del nivel del mar y bruma, con la misma cuenta que el terreno
// (planet_biomes.gdshader) pero MAS LIGERA: la del terreno esta pensada para
// colinas a cientos de metros, y aplicada tal cual a nubes a varios
// kilometros las borraba contra el cielo. Una nube real a 3 km se ve
// perfectamente; solo las del horizonte se funden.
uniform float sea_radius = 7112.0;
uniform float haze_distance = 2400.0;
uniform float haze_scale_height = 180.0;

uniform float seed_offset = 0.0;
uniform float wind_speed = 5.0;

// Pasos del marchado principal y del de luz. Son el mando de calidad
// contra coste: todo el gasto del shader esta aqui.
// 16/10/2026: 48 -> 20 por rendimiento (objetivo 60 fps); CALIDAD_ALTA=1 vuelve a 48.
uniform int steps : hint_range(8, 128) = 20;
uniform int light_steps : hint_range(1, 12) = 5;

// Distancia a partir de la cual no se marcha: mas alla la losa ocupa
// menos de un pixel y solo cuesta tiempo.
uniform float max_march_distance = 26000.0;

varying vec3 v_world_pos;
varying vec3 v_center;
varying vec3 v_world_normal;


void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_center = MODEL_MATRIX[3].xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}


// Interseccion rayo-esfera. Devuelve (entrada, salida); si x > y no hay.
vec2 ray_sphere(vec3 ro, vec3 rd, vec3 c, float r) {
	vec3 oc = ro - c;
	float b = dot(oc, rd);
	float k = dot(oc, oc) - r * r;
	float disc = b * b - k;
	if (disc < 0.0) { return vec2(1.0, -1.0); }
	float s = sqrt(disc);
	return vec2(-b - s, -b + s);
}


// Densidad de nube en un punto del mundo.
float cloud_density(vec3 p, float lod) {
	vec3 rel = p - v_center;
	vec3 viento = cf_wind(TIME, wind_speed);

	// Forma gruesa: la MISMA funcion que usa el terreno para proyectar
	// la sombra, asi que sombra y nube no pueden separarse.
	float d = cf_density(rel, shape_noise, viento,
		cloud_bottom, cloud_top, shape_scale, seed_offset, coverage);
	if (d <= 0.0) { return 0.0; }

	// La erosion solo se calcula donde ya HAY nube: es la mitad del
	// coste del shader y en el aire vacio no aporta nada. Y solo para
	// dibujar: la sombra no la necesita.
	if (lod < 0.5) {
		float r = length(rel);
		float h = (r - cloud_bottom) / max(cloud_top - cloud_bottom, 1.0);
		float det = texture(detail_noise, (rel + viento * 2.0) / detail_scale).r;
		// Mas erosion arriba: las cimas se deshilachan, las bases no.
		d -= det * erosion * (0.35 + 0.65 * h);
	}

	return max(d, 0.0) * density_scale;
}


// Fase de Henyey-Greenstein: la luz se dispersa sobre todo hacia
// delante, y por eso una nube mirando al sol brilla en el borde.
float hg(float cos_a, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (4.0 * 3.14159265 * pow(1.0 + g2 - 2.0 * g * cos_a, 1.5));
}


// Cuanta luz del sol llega a este punto: se marcha hacia el sol y se
// acumula la densidad que hay por el camino.
float light_march(vec3 p, vec3 to_sun) {
	float paso = (cloud_top - cloud_bottom) / float(light_steps) * 0.9;
	float acumulado = 0.0;
	vec3 q = p;
	for (int i = 0; i < light_steps; i++) {
		q += to_sun * paso;
		// Con nivel de detalle 1 no se muestrea la erosion: para saber
		// cuanta sombra hay basta la forma gruesa.
		acumulado += cloud_density(q, 1.0) * paso;
		// Pasos crecientes: lo lejano importa cada vez menos.
		paso *= 1.45;
	}
	return exp(-acumulado * light_absorption);
}


// Marcha UN tramo del rayo acumulando luz y transmitancia.
//
// Esta extraido a funcion porque la losa de nubes es un ANILLO: un rayo
// que apunta poco por debajo de la horizontal se hunde bajo la base y,
// con la curvatura del planeta, vuelve a asomar por encima de ella mas
// lejos. Son dos tramos, no uno.
void marcha_tramo(vec3 cam, vec3 rd, float ini, float fin, int pasos,
		float jitter, vec3 to_sun, float fase, vec3 cielo_amb,
		inout float transmitancia, inout vec3 luz, inout float d_primera) {
	if (fin <= ini || pasos <= 0) { return; }
	float paso = (fin - ini) / float(pasos);
	float t = ini + paso * jitter;
	// Rayos que recorren la losa de lado (dentro de ella o rozando su base o
	// su techo): pasos iguales eran de hasta 1 km y la nube salia como arena
	// (16/10/2026). Ahi los pasos crecen desde la entrada (u^2): finos en la
	// parte cercana, largos a lo lejos, donde la bruma ya lo tapa.
	bool cuadratico = fin - ini > 3000.0;
	float largo = fin - ini;

	for (int i = 0; i < pasos; i++) {
		if (transmitancia < 0.02) { return; }
		if (cuadratico) {
			float u = (float(i) + jitter) / float(pasos);
			t = ini + largo * u * u;
			paso = largo * (2.0 * u + 1.0 / float(pasos)) / float(pasos);
		}
		vec3 p = cam + rd * t;
		float d = cloud_density(p, 0.0);
		if (d > 0.001) {
			// ¿Esta el sol sobre el horizonte AQUI?
			//
			// El marchado hacia el sol solo mira si hay mas nube por el
			// camino, no si el planeta esta en medio. Sin esta
			// comprobacion, las nubes del lado nocturno recibian luz
			// plena y el hemisferio a oscuras salia cubierto de nubes
			// blancas, tapando ademas las luces de las ciudades.
			vec3 rel_p = p - v_center;
			vec3 n_p = normalize(rel_p);
			float sol_alto = dot(n_p, to_sun);
			float dia = smoothstep(-0.14, 0.12, sol_alto);

			float sol = light_march(p, to_sun) * dia;
			// Efecto "polvo": los bordes finos se ven mas brillantes que
			// el nucleo porque la luz los atraviesa.
			float polvo = 1.0 - exp(-d * paso * 2.4);

			// El sol que llega aqui se tiñe como el del suelo: dorado y
			// luego rosado rozando el horizonte (LuzSitio.gd hace lo mismo
			// con la luz de la escena).
			vec3 sol_col = mix(sun_tint, mix(sunset_color, vec3(1.0, 0.80, 0.62), 0.35),
				cp_dorado(sol_alto));
			vec3 directa = cloud_color * sol_col * sol * fase * sun_intensity;
			// Ambiente: el cielo de este sitio (cenit y horizonte), no un
			// gris fijo. Es lo que da a la cara en sombra de una nube el azul
			// del mediodia, el malva del atardecer o el marino de la noche.
			vec3 ambiente = cielo_amb * cloud_color * ambient_strength * 1.1;
			vec3 color = (directa + ambiente) * mix(0.72, 1.0, polvo);
			// Distancia de la primera nube que se cruza (para la bruma).
			if (d_primera < 0.0) {
				d_primera = t;
			}

			float dt = exp(-d * absorption * paso);
			luz += color * transmitancia * (1.0 - dt);
			transmitancia *= dt;
		}
		t += paso;
	}
}


void fragment() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 rd = normalize(v_world_pos - cam);
	float cam_r = length(cam - v_center);

	// Una sola cara por pixel. Con cull_disabled se dibujan las dos y el
	// marchado se haria dos veces sobre el mismo rayo.
	bool front_face = dot(v_world_normal, -rd) > 0.0;
	bool cam_inside = cam_r < cloud_top;
	if (cam_inside == front_face) {
		ALBEDO = vec3(0.0);
		ALPHA = 0.0;
	} else {
		vec2 t_top = ray_sphere(cam, rd, v_center, cloud_top);
		vec2 t_bot = ray_sphere(cam, rd, v_center, cloud_bottom);
		bool corta_base = t_bot.x <= t_bot.y;

		// --- Tramos utiles del rayo dentro del anillo ---
		float ini[2];
		float fin_[2];
		int n_tramos = 0;

		if (t_top.x > t_top.y) {
			// No toca la losa en absoluto.
			n_tramos = 0;
		} else if (cam_r > cloud_bottom) {
			// Por encima de la base: se entra por arriba (o ya se esta
			// dentro) y la esfera interior parte el recorrido en dos.
			float entrada = max(t_top.x, 0.0);
			if (corta_base && t_bot.x > entrada) {
				ini[0] = entrada;   fin_[0] = t_bot.x;
				ini[1] = t_bot.y;   fin_[1] = t_top.y;
				n_tramos = 2;
			} else {
				ini[0] = entrada;   fin_[0] = t_top.y;
				n_tramos = 1;
			}
		} else {
			// Por debajo de la base: el tramo empieza al salir de la
			// esfera interior.
			ini[0] = max(t_bot.y, 0.0);   fin_[0] = t_top.y;
			n_tramos = 1;
		}

		// --- Recorte por el terreno y por la distancia maxima ---
		// Sin lo primero, una nube a diez kilometros se dibuja por
		// delante de la montaña que se tiene a doscientos metros.
		float tope = max_march_distance;
		float prof = texture(depth_texture, SCREEN_UV).r;
		if (prof > 0.00001) {
			vec4 vista = INV_PROJECTION_MATRIX * vec4(
				SCREEN_UV * 2.0 - 1.0, prof, 1.0);
			tope = min(tope, length(vista.xyz / vista.w));
		}

		float largo_total = 0.0;
		for (int k = 0; k < n_tramos; k++) {
			fin_[k] = min(fin_[k], tope);
			ini[k] = min(ini[k], fin_[k]);
			largo_total += fin_[k] - ini[k];
		}

		if (largo_total <= 0.5) {
			ALBEDO = vec3(0.0);
			ALPHA = 0.0;
		} else {
			vec3 to_sun = -normalize(sun_direction);
			float cos_a = dot(rd, to_sun);
			// La fase MODULA el brillo, no lo sustituye: multiplicando
			// por ella sin mas, de espaldas al sol las nubes salian gris
			// sucio en vez de blancas.
			float fase = 0.75 + mix(hg(cos_a, 0.76), hg(cos_a, -0.22), 0.42) * 9.0;

			// Desplazamiento por pixel: sin el, los pasos del marchado se
			// ven como anillos concentricos alrededor de la camara.
			bool cerca_losa = cam_r > cloud_bottom - 1000.0 && cam_r < cloud_top + 1000.0;
			float jitter = fract(sin(dot(SCREEN_UV, vec2(12.9898, 78.233)))
				* 43758.5453);

			float transmitancia = 1.0;
			vec3 luz = vec3(0.0);
			float d_primera = -1.0;

			// El cielo de ambiente (cenit y horizonte del sitio), UNA vez por
			// pixel, en el centro del primer tramo: cambia muy despacio a lo
			// largo del rayo. Dentro del bucle de marcha, el cielo fisico
			// (cp_cielo, 13/10/2026) costaba +6 ms en orbita aunque se
			// reutilizase: solo con estar alli el bucle se hacia pesado.
			vec3 p_amb = cam + rd * (0.5 * (ini[0] + fin_[0]));
			vec3 n_amb = normalize(p_amb - v_center);
			vec3 h_amb = normalize(cross(n_amb, abs(n_amb.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
			vec3 cielo_amb = 0.5 * (cp_cielo(n_amb, n_amb, to_sun, atmo_color, sunset_color)
				+ cp_cielo(h_amb, n_amb, to_sun, atmo_color, sunset_color));

			// El presupuesto de pasos se reparte entre los tramos segun
			// su longitud: el coste no depende de cuantos haya.
			for (int k = 0; k < n_tramos; k++) {
				float largo = fin_[k] - ini[k];
				if (largo <= 0.5) { continue; }
				int pasos = int(max(4.0, float(steps) * largo / largo_total));
				// Cerca de la losa, el doble: es cuando la nube llena la pantalla.
				if (cerca_losa) { pasos *= 2; }
				marcha_tramo(cam, rd, ini[k], fin_[k], pasos, jitter,
					to_sun, fase, cielo_amb, transmitancia, luz, d_primera);
			}

			float alfa = clamp(1.0 - transmitancia, 0.0, 1.0);
			vec3 col_nube = alfa > 0.0001 ? luz / alfa : vec3(0.0);

			// --- Bruma hacia el horizonte ---
			// La misma cuenta que el terreno: aire mas denso cuanto mas
			// bajo, integrado entre el ojo y la nube. Una nube a diez
			// kilometros se funde en el horizonte en vez de recortarse como
			// una franja oscura contra el.
			if (d_primera > 0.0) {
				vec3 up_cam = normalize(cam - v_center);
				vec3 p_n = cam + rd * d_primera;
				float H = max(haze_scale_height, 1.0);
				float hc = max(cam_r - sea_radius, 0.0);
				float hf = max(length(p_n - v_center) - sea_radius, 0.0);
				float dc = exp(-hc / H);
				float df = exp(-hf / H);
				float dh = hc - hf;
				float densidad = abs(dh) > 0.5 ? H * (df - dc) / dh : 0.5 * (dc + df);
				float bruma = 1.0 - exp(-d_primera * densidad / max(haze_distance, 1.0));
				// Hacia arriba, sin aire casi que cruzar, las nubes siguen
				// nitidas; la bruma entra hacia el horizonte.
				bruma *= 1.0 - smoothstep(0.0, 0.35, dot(rd, up_cam));
				vec3 cielo_h = cp_cielo(rd, up_cam, to_sun, atmo_color, sunset_color);
				// Con el cielo fisico las nubes lejanas (decenas de km, de canto)
				// tienen que fundirse casi del todo con el horizonte: con el tope
				// de 0,7 quedaban como una franja beige con el borde recto.
				col_nube = mix(col_nube, cielo_h, clamp(bruma, 0.0, cp_fisico ? 0.95 : 0.7));
			}
			ALBEDO = col_nube;
			ALPHA = alfa;
		}
	}
}
