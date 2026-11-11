shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// ============================================================
//  ATMOSFERA - HALO DESDE FUERA, CIELO DESDE DENTRO
//
//  La version anterior usaba Fresnel sobre la normal de la concha y
//  se desvanecia al entrar en ella: posado en el planeta se veia el
//  espacio directamente, sin cielo.
//
//  Aqui se integra el camino optico del rayo de vision a traves de la
//  capa de aire, recortado por el propio planeta. De ese calculo salen
//  las dos cosas con el mismo material:
//
//    - Desde fuera: el camino es largo en el limbo -> halo en el borde.
//    - Desde dentro: el camino es corto mirando arriba y largo hacia
//      el horizonte -> cielo que aclara al bajar la vista.
//
//  Con cull_disabled se dibujan las dos caras de la concha, pero solo
//  se emite en una segun donde este la camara, o el halo se sumaria
//  dos veces en el anillo exterior.
// ============================================================

uniform vec3 atmo_color : source_color = vec3(0.22, 0.55, 1.0);
uniform vec3 sunset_color : source_color = vec3(1.0, 0.55, 0.25);
uniform float rim_power : hint_range(0.5, 12.0) = 3.2;
uniform float intensity : hint_range(0.0, 4.0) = 1.1;
uniform float sun_boost : hint_range(0.0, 4.0) = 1.6;
// Altura de la concha.
//
// Con 7560 el cielo solo llegaba a 448 unidades sobre el mar, mientras
// que el servidor considera atmosfera hasta 600 sobre el TERRENO. Entre
// medias se volaba con el cielo negro encima y el HUD diciendo que
// estabas dentro. Con 7950 hay 838 de cielo y el tramo queda cubierto.
uniform float shell_radius = 7950.0;
uniform float surface_radius = 7277.0;

// Densidad del aire. Hacen falta dos valores porque el mismo numero
// servia a dos trabajos incompatibles: con el necesario para que desde
// el suelo haya cielo, visto desde orbita el camino optico por el centro
// del disco daba alfa 0.39 de azul aditivo sobre TODO el planeta, y los
// continentes desaparecian bajo una canica lavada. Medido, no supuesto.
// Recalculada al subir la concha: el camino optico por el centro del
// disco crece con ella, asi que para que el planeta se vea igual desde
// orbita la densidad tiene que bajar. Con 7950 y 1.15 el alfa en el
// centro es 0.124, frente a 0.125 con 7560 y 1.6.
uniform float density : hint_range(0.1, 8.0) = 1.15;
uniform float density_inside : hint_range(0.1, 16.0) = 4.0;

// Tope de opacidad. En vista rasante desde orbita baja el camino optico
// satura y, con mezcla aditiva, la atmosfera se convertia en un muro de
// color liso que tapaba el planeta entero.
// Con 0.72 y density_inside alto, TODO el cielo visible desde el suelo
// saturaba en el tope y salia de un azul plano, sin gradiente del cenit
// al horizonte. El tope existe para el limbo visto desde orbita, asi
// que hay uno por cada caso.
uniform float max_opacity : hint_range(0.1, 1.0) = 0.72;
uniform float max_opacity_inside : hint_range(0.1, 1.0) = 0.95;

// ------------------------------------------------------------
//  MODELO FISICO (solo la vista desde FUERA de la concha)
//
//  Dispersion simple de Rayleigh y Mie con absorcion de ozono, integrada
//  por el rayo de vision; la profundidad optica hacia el sol sale de la
//  aproximacion de Schuler a la funcion de Chapman (sin tablas). Lo que
//  antes se pintaba -el rojo del terminador, el limbo, el halo al mirar
//  hacia el sol- sale aqui de la luz que cruza mas o menos aire.
//
//  Los parametros no van en metros sino en ESPESOR OPTICO AL CENIT, que
//  es lo que se ve: asi valen igual para un planeta de 7 km que de 21 km.
//  El color de Rayleigh se deriva de atmo_color (el cielo del perfil): la
//  luz dispersada sale de ese color y la que atraviesa, del complementario.
//  Un cielo azul da atardeceres rojos; uno ocre, atardeceres azulados.
// ------------------------------------------------------------
uniform bool fisica = true;
// Espesor optico al cenit del canal que mas dispersa (la Tierra: ~0,27).
uniform float rayleigh_espesor : hint_range(0.0, 3.0) = 0.22;
// Polvo, humo y sal: espesor optico al cenit de los aerosoles.
uniform float aerosoles : hint_range(0.0, 2.0) = 0.02;
uniform float mie_g : hint_range(0.0, 0.95) = 0.76;
// Ozono: absorbe el naranja y deja el crepusculo azul profundo. 1 = Tierra.
uniform float ozono : hint_range(0.0, 4.0) = 1.0;
// Altura de escala, como fraccion del grosor de la concha.
uniform float escala_rayleigh : hint_range(0.02, 0.5) = 0.30;
uniform float escala_mie : hint_range(0.01, 0.3) = 0.08;
// Aproximacion barata de la dispersion multiple: rellena la cara de
// sombra del terminador y evita que el limbo se corte en seco.
uniform float multiple : hint_range(0.0, 2.0) = 0.25;
// Calibrado midiendo el centro del disco desde orbita: con 24 el color del
// suelo se lavaba hacia blanco (Iska II, de (230,116,62) a (245,224,207)).
// Con 8 el halo se ve algo mas y el centro de Iska queda en (232,147,104).
uniform float brillo_sol : hint_range(0.0, 200.0) = 8.0;

// LIGHT0_* solo existe en shaders de tipo sky, asi que la direccion de
// la estrella se inyecta desde GDScript (sentido de propagacion).
uniform vec3 sun_direction = vec3(0.302, -0.822, 0.483);

// El cielo desde DENTRO sale de la misma funcion que la bruma del terreno
// (ver cielo_planeta.gdshaderinc): una cresta lejana tiene que fundirse
// exactamente en este color.
#include "res://shaders/cielo_planeta.gdshaderinc"

// Aurora: cuanto pesa la comarca de aurora (BiomasExtra.gd) bajo la camara.
// Solo se ve de noche en el sitio; de dia la tapa el cielo.
uniform float aurora_fuerza : hint_range(0.0, 1.0) = 0.0;
uniform vec3 aurora_bajo : source_color = vec3(0.15, 1.0, 0.55);
uniform vec3 aurora_alto : source_color = vec3(0.55, 0.25, 0.95);

// Cortinas de aurora vistas desde dentro. El rayo se corta con varias
// capas horizontales (de 1800 a 3600 m sobre la camara) y en cada una se
// mira si cae sobre una "cortina": una linea sinuosa en el plano, fija en
// el MUNDO -coordenadas del punto, no de la camara- para que al caminar las
// cortinas se queden en su sitio en vez de seguirte. Las lineas ondulan y
// se desplazan despacio con TIME; abajo verdes, arriba violaceas.
vec3 aurora(vec3 rd, vec3 up, vec3 cam_rel, vec2 frag) {
	float sube = dot(rd, up);
	if (sube < 0.02) {
		return vec3(0.0);
	}
	// Base tangente fija: el eje Z del mundo nunca es vertical donde hay
	// aurora (los casquetes estan en +-Y).
	vec3 tx = normalize(cross(up, vec3(0.0, 0.0, 1.0)));
	vec3 tz = cross(tx, up);
	vec3 acc = vec3(0.0);
	// Con 8 capas cada una dibujaba su propia linea y la cortina salia en
	// franjas paralelas, como una tabla de lavar. Mas capas y un desfase
	// distinto por pixel funden las lineas en una sola cortina continua.
	const int CAPAS = 24;
	float jit = fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
	for (int i = 0; i < CAPAS; i++) {
		float f = (float(i) + jit) / float(CAPAS);
		float h = mix(1800.0, 3600.0, f);
		vec3 p = cam_rel + rd * (h / sube);
		float x = dot(p, tx);
		float z = dot(p, tz);
		float onda = sin(z / 1300.0 + TIME * 0.07) * 1.7 + sin(z / 470.0 - TIME * 0.11) * 0.45;
		float d = sin(x / 900.0 + onda + TIME * 0.03);
		// Cortina fina y nitida abajo, mas difusa al subir.
		float ancho = mix(60.0, 14.0, f);
		float cortina = exp(-d * d * ancho);
		// Brillo que recorre la cortina.
		cortina *= 0.55 + 0.45 * sin(z / 260.0 + TIME * 0.6 + x / 2100.0);
		// Base nitida, techo que se apaga.
		float perfil = smoothstep(0.0, 0.12, f) * (1.0 - smoothstep(0.55, 1.0, f));
		acc += mix(aurora_bajo, aurora_alto, smoothstep(0.25, 0.9, f)) * cortina * perfil;
	}
	// Cerca del horizonte las capas se alejan mucho: se apaga en vez de
	// amontonarse en una franja.
	return acc * (2.4 / float(CAPAS)) * smoothstep(0.02, 0.18, sube);
}

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_center;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_center = MODEL_MATRIX[3].xyz;
}

// Interseccion rayo-esfera. Devuelve (t_entrada, t_salida); si no hay
// corte, x > y.
vec2 ray_sphere(vec3 ro, vec3 rd, vec3 c, float r) {
	vec3 oc = ro - c;
	float b = dot(oc, rd);
	float k = dot(oc, oc) - r * r;
	float disc = b * b - k;
	if (disc < 0.0) { return vec2(1.0, -1.0); }
	float s = sqrt(disc);
	return vec2(-b - s, -b + s);
}

// Schuler (2012), aproximacion a la funcion de Chapman: camino optico
// relativo desde una altura h (en alturas de escala) hacia una direccion
// de coseno cenital mu, sobre un planeta de radio X (en alturas de escala).
// Bajo el horizonte cuenta el aire del otro lado y el planeta, que da la
// sombra del propio planeta sin trazarla.
float chapman(float X, float h, float mu) {
	float c = sqrt(X + h);
	if (mu >= 0.0) {
		return c / (c * mu + 1.0) * exp(-h);
	}
	float x0 = sqrt(max(1.0 - mu * mu, 0.0)) * (X + h);
	float c0 = sqrt(x0);
	return 2.0 * c0 * exp(min(X - x0, 80.0)) - c / (1.0 - c * mu) * exp(-h);
}

// Integral de la densidad normalizada exp(-h/H) desde el radio r hacia el sol.
float hacia_sol(float r, float mu, float H) {
	return H * chapman(surface_radius / H, max(r - surface_radius, 0.0) / H, mu);
}

vec3 dispersion(vec3 ro, vec3 rd, vec3 c, float t0, float t1, vec3 to_sun, vec2 frag) {
	const int PASOS = 32;
	float grosor = shell_radius - surface_radius;
	float HR = grosor * escala_rayleigh;
	float HM = grosor * escala_mie;
	// Color de Rayleigh desde el cielo del perfil. La potencia acerca el
	// azul por defecto a la proporcion real (5,8 : 13,5 : 33,1).
	vec3 tono = pow(max(atmo_color, vec3(0.002)), vec3(0.55));
	tono /= max(tono.r, max(tono.g, tono.b));
	vec3 bR = tono * (rayleigh_espesor / HR);
	// Ozono de la Tierra respecto al Rayleigh azul (0,65 : 1,88 : 0,085 frente a 33,1).
	vec3 bO = vec3(0.0196, 0.0568, 0.0026) * ozono * (0.27 / HR);
	float bMs = aerosoles / HM;
	float bMe = bMs * 1.11;

	float mu = dot(rd, to_sun);
	float fR = 3.0 / (16.0 * PI) * (1.0 + mu * mu);
	float g = mie_g;
	float fM = 3.0 / (8.0 * PI) * ((1.0 - g * g) * (1.0 + mu * mu))
		/ ((2.0 + g * g) * pow(max(1.0 + g * g - 2.0 * g * mu, 1e-4), 1.5));

	float topeR = exp(-grosor / HR);
	float topeM = exp(-grosor / HM);
	float ds = (t1 - t0) / float(PASOS);
	float jit = fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715))));
	float odR = 0.0;
	float odM = 0.0;
	vec3 sumR = vec3(0.0);
	vec3 sumM = vec3(0.0);
	vec3 ms = vec3(0.0);
	for (int i = 0; i < PASOS; i++) {
		vec3 p = ro + rd * (t0 + (float(i) + jit) * ds) - c;
		float r = length(p);
		float h = r - surface_radius;
		// Densidad que llega a CERO en la concha: con la exponencial sola
		// quedaba un 4 % del aire del suelo en el borde y el halo terminaba
		// en una linea recta contra el espacio, vista rasante desde fuera.
		float dR = max(exp(-h / HR) - topeR, 0.0) * ds / (1.0 - topeR);
		float dM = max(exp(-h / HM) - topeM, 0.0) * ds / (1.0 - topeM);
		float vR = odR + dR * 0.5;
		float vM = odM + dM * 0.5;
		odR += dR;
		odM += dM;
		float muS = dot(p / r, to_sun);
		float sR = hacia_sol(r, muS, HR);
		float sM = hacia_sol(r, muS, HM);
		vec3 T = exp(-((bR + bO) * (vR + sR) + bMe * (vM + sM)));
		sumR += T * dR;
		sumM += T * dM;
		// Luz que ya rebotó: atraviesa menos aire efectivo hacia el sol.
		vec3 Tm = exp(-((bR + bO) * (vR + sR * 0.3) + bMe * (vM + sM * 0.3)));
		ms += Tm * (bR * dR + bMs * dM);
	}
	vec3 L = sumR * bR * fR + sumM * bMs * fM + ms * multiple / (4.0 * PI);
	return L * brillo_sol;
}

void fragment() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 rd = normalize(v_world_pos - cam);
	float cam_dist = length(cam - v_center);
	bool cam_inside = cam_dist < shell_radius;

	// Una sola cara por pixel: la lejana si estamos dentro, la cercana
	// si estamos fuera.
	bool front_face = dot(v_world_normal, -rd) > 0.0;
	if (cam_inside == front_face) {
		ALPHA = 0.0;
		ALBEDO = vec3(0.0);
		EMISSION = vec3(0.0);
	} else {
		// --- Tramo del rayo dentro de la capa de aire ---
		vec2 sh = ray_sphere(cam, rd, v_center, shell_radius);
		float t_start = max(sh.x, 0.0);
		float t_end = sh.y;

		// El planeta corta el rayo solo cuando se mira desde fuera.
		//
		// Desde dentro no se recorta: el terreno real ya oculta el cielo
		// por el bufer de profundidad, y es mucho mas preciso que una
		// esfera. Recortar aqui con la cima maxima del relieve dejaba una
		// franja negra entre el horizonte real y el de esa esfera.
		if (!cam_inside) {
			vec2 pl = ray_sphere(cam, rd, v_center, surface_radius);
			if (pl.y > 0.0 && pl.x < pl.y) {
				t_end = min(t_end, max(pl.x, 0.0));
			}
		}

		float path = max(0.0, t_end - t_start);

		// Normalizado por la cuerda rasante, que es el camino mas largo
		// posible sin atravesar el planeta.
		float max_path = 2.0 * sqrt(max(1.0,
			shell_radius * shell_radius - surface_radius * surface_radius));
		float optical = path / max_path;

		// Ley de Beer: satura en vez de crecer sin limite.
		float dens = cam_inside ? density_inside : density;
		float a = 1.0 - exp(-optical * dens);

		if (cam_inside) {
			// Desde dentro: el color es el del cielo del sitio, y el camino
			// optico solo decide cuanto cielo hay -pleno a ras de suelo,
			// cada vez menos al subir, hasta el negro del espacio-. Con la
			// cuenta de fuera (a ~0.37 al cenit posado) el cenit salia
			// apagado dos veces: por el camino corto y por el propio tono.
			vec3 up_cam = normalize(cam - v_center);
			vec3 cielo = cp_cielo(rd, up_cam, -normalize(sun_direction), atmo_color, sunset_color);
			float a_in = clamp(1.0 - exp(-optical * density_inside * 3.0), 0.0, 1.0);
			ALBEDO = cielo;
			EMISSION = vec3(0.0);
			ALPHA = a_in;
			// En la parte alta de la concha el cielo se funde con el modelo
			// fisico, que en el borde coincide con la vista de fuera: sin esto,
			// cruzar la concha era un salto de un cielo blanquecino a un halo
			// oscuro (igual con el halo pintado de antes). Empieza por encima
			// de las nubes, asi que abajo -donde la bruma del terreno tiene que
			// casar con el horizonte- no cambia nada.
			float alto_fis = fisica ? smoothstep(0.45, 0.97,
				(cam_dist - surface_radius) / (shell_radius - surface_radius)) : 0.0;
			if (alto_fis > 0.001) {
				float t_fin = sh.y;
				vec2 pl_in = ray_sphere(cam, rd, v_center, surface_radius);
				if (pl_in.y > 0.0 && pl_in.x < pl_in.y) {
					t_fin = min(t_fin, max(pl_in.x, 0.0));
				}
				vec3 fis = dispersion(cam, rd, v_center, 0.0, t_fin,
					-normalize(sun_direction), FRAGCOORD.xy);
				ALBEDO = mix(cielo * a_in, fis, alto_fis);
				ALPHA = 1.0;
			}
			if (aurora_fuerza > 0.001) {
				// Solo de noche en el sitio (mismo criterio que el cielo).
				vec3 to_sun_a = -normalize(sun_direction);
				float noche_a = 1.0 - cp_dia(dot(up_cam, to_sun_a));
				if (noche_a > 0.001) {
					vec3 au = aurora(rd, up_cam, cam - v_center, FRAGCOORD.xy) * aurora_fuerza * noche_a;
					// Mezcla aditiva: lo que se suma es ALBEDO * ALPHA. Se
					// pasa todo a ALBEDO con ALPHA 1 para poder sumar la aurora.
					ALBEDO = ALBEDO * ALPHA + au;
					ALPHA = 1.0;
				}
			}
		} else if (fisica) {
			// Mezcla aditiva: se suma ALBEDO * ALPHA.
			ALBEDO = dispersion(cam, rd, v_center, t_start, t_start + path,
				-normalize(sun_direction), FRAGCOORD.xy);
			EMISSION = vec3(0.0);
			ALPHA = 1.0;
		} else {
		// --- Iluminacion en el punto medio del tramo ---
		vec3 mid = cam + rd * (t_start + path * 0.5);
		vec3 mid_n = normalize(mid - v_center);
		vec3 to_sun = -normalize(sun_direction);
		float sun_face = dot(mid_n, to_sun);

		// El lado nocturno se apaga; el terminador se enrojece porque la
		// luz rasante recorre mas aire.
		float lit = smoothstep(-0.35, 0.35, sun_face);
		float twilight = pow(1.0 - abs(clamp(sun_face, -1.0, 1.0)), 4.0);
		vec3 col = mix(atmo_color, sunset_color, twilight * 0.75);

		// Halo alrededor de la estrella al mirar hacia ella.
		float toward_sun = max(0.0, dot(rd, to_sun));
		float glow = pow(toward_sun, 8.0) * sun_boost;

		a *= intensity * mix(0.06, 1.0, lit) * (1.0 + glow);
		a = min(a, (cam_inside ? max_opacity_inside : max_opacity) * (1.0 + glow));

		ALBEDO = col;
		EMISSION = col * a;
		ALPHA = clamp(a, 0.0, 1.0);
		}
	}
}
