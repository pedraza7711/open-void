// ============================================================
//  COLOR DEL CIELO VISTO DESDE DENTRO DE LA ATMOSFERA
//
//  Una sola funcion para DOS consumidores:
//
//    - atmosphere.gdshader: el cielo que se ve posado o volando bajo.
//    - planet_biomes.gdshader: la BRUMA del terreno (perspectiva aerea).
//
//  Tiene que ser la misma a proposito. Lo que hace que una cordillera
//  lejana "se vaya" en capas de siluetas, como en un paisaje de verdad, es
//  que su color tienda EXACTAMENTE al del cielo que tiene detras. Con un
//  color de bruma fijo -un azul elegido a mano- y un cielo calculado por
//  otro lado, la cresta nunca se fundia: quedaba una linea dura contra el
//  horizonte, y el cielo era un azul saturado casi plano de arriba abajo.
//
//  Lo que modela, en el orden en que se nota:
//
//    1. Horizonte palido y cenit profundo (el aire rasante es mucho mas
//       largo: satura hacia blanco azulado).
//    2. La hora: el sol esta fijo, asi que la "hora" es la ALTURA DEL SOL
//       sobre la vertical del sitio. Al mediodia, azul limpio; cerca del
//       terminador, horizonte melocoton hacia el sol y rosado del lado
//       contrario; de noche, azul marino oscuro.
//    3. Resplandor alrededor del sol (dispersion hacia delante): la bruma a
//       contraluz se ilumina y las colinas quedan recortadas en capas.
//
//  Todo en color LINEAL y en la misma escala de radiancia que el terreno
//  iluminado (ACES, blanco 6): del orden de 0.3-1.0 de dia.
// ============================================================

float cp_lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Cuanto de "hora dorada" hay con el sol a esta altura sobre el horizonte
// (seno de la elevacion). Maximo con el sol rozando el horizonte.
float cp_dorado(float sol_alto) {
	return smoothstep(-0.14, 0.02, sol_alto) * (1.0 - smoothstep(0.04, 0.38, sol_alto));
}

// Cuanto dia hay: 0 de noche cerrada, 1 con el sol bien arriba.
float cp_dia(float sol_alto) {
	return smoothstep(-0.22, 0.12, sol_alto);
}

// rd: direccion de la mirada (normalizada). up: vertical del observador.
// to_sun: direccion HACIA el sol. atmo/sunset: los colores del planeta
// (los mismos que ya recibia la concha de atmosfera).
vec3 cp_cielo_pintado(vec3 rd, vec3 up, vec3 to_sun, vec3 atmo, vec3 sunset) {
	float sol_alto = dot(up, to_sun);
	float dia = cp_dia(sol_alto);
	float dorado = cp_dorado(sol_alto);

	// 1 mirando al horizonte, 0 al cenit. Por debajo del horizonte cuenta
	// como horizonte: es lo que queda detras de una cresta lejana.
	float h = clamp(dot(rd, up), 0.0, 1.0);
	float horiz = pow(1.0 - h, 4.0);

	// --- Mediodia ---
	vec3 cenit = atmo * 0.62;
	// Horizonte palido: el mismo tono, muy lavado hacia blanco.
	vec3 horizonte = mix(atmo, vec3(1.0), 0.58) * 0.95;

	// --- Hora dorada ---
	// Acimut respecto del sol, solo en el plano del horizonte: el tono
	// calido abraza el horizonte del lado del sol, no un circulo alrededor.
	vec3 rd_h = rd - up * dot(rd, up);
	vec3 sol_h = to_sun - up * sol_alto;
	float hacia_sol_h = 0.5 + 0.5 * dot(normalize(rd_h + up * 1e-4), normalize(sol_h + up * 1e-4));
	vec3 melocoton = mix(sunset, vec3(1.0, 0.80, 0.62), 0.45);
	// Del lado contrario al sol, el horizonte queda rosado-malva.
	vec3 malva = vec3(0.80, 0.62, 0.60);
	vec3 horizonte_dorado = mix(malva, melocoton, smoothstep(0.1, 0.95, hacia_sol_h)) * 0.95;
	vec3 cenit_dorado = mix(atmo * 0.42, vec3(0.42, 0.40, 0.55), 0.35);

	horizonte = mix(horizonte, horizonte_dorado, dorado);
	cenit = mix(cenit, cenit_dorado, dorado);

	vec3 c = mix(cenit, horizonte, horiz);

	// --- Resplandor del sol (dispersion hacia delante) ---
	float mu = max(dot(rd, to_sun), 0.0);
	float halo = pow(mu, 8.0) * 0.22 + pow(mu, 64.0) * 1.0;
	c += mix(vec3(1.0, 0.95, 0.85), melocoton, dorado) * halo * dia;

	// --- Noche ---
	vec3 noche = mix(vec3(0.010, 0.016, 0.034), vec3(0.020, 0.032, 0.062), horiz);
	return mix(noche, c, dia);
}


// ============================================================
//  CIELO FISICO (13/10/2026)
//
//  Ideas y formulas tomadas del modelo de Physical Atmosphere 2 (addon de
//  Blender, GPL: aqui no hay codigo suyo, solo la fisica):
//
//    - Dispersion simple de Rayleigh y Mie (fase de Cornette-Shanks), con
//      la transmitancia de cada canal hacia el sol y hacia el ojo: el
//      atardecer rojo y el horizonte blanco salen del aire que se cruza,
//      no de colores pintados.
//    - Masa de aire esferica de Chapman (aproximacion de Schuler), la misma
//      del modelo de fuera: incluye la sombra del planeta en el crepusculo.
//    - Dispersion MULTIPLE con la transmision de dos flujos (Eddington):
//      lo que llega difuso es 1 / (1 + 0,75 (1 - g) tau) menos el directo,
//      mas la luz que devuelve el suelo (albedo). Sin ella el cenit salia
//      gris y el lado contrario al sol, negro.
//    - Coseno solar suavizado: la luz difusa sigue llegando un poco
//      despues de que el sol cruce el horizonte (crepusculo).
//
//  SIN BUCLES DE MARCHA: lo evalua el terreno en cada pixel (bruma y
//  reflejo del agua), asi que la integral en altura va por cuadratura de
//  Gauss-Laguerre de 3 nodos, que es exacta para el perfil exponencial.
//
//  Geometria de la TIERRA (radio / altura de escala ~800 en Rayleigh y
//  4000 en Mie), no la del planeta del juego: con su atmosfera gruesa en
//  proporcion (radio/altura 36) el crepusculo duraba hasta 35 grados bajo
//  el horizonte. Lo que el ojo espera de un cielo es el de aqui.
//
//  Calibrado contra el cielo pintado (cp_brillo): al mediodia el cenit da
//  (0,17, 0,29, 0,48) frente a (0,03, 0,16, 0,62), menos saturado, y el
//  horizonte un blanco azulado algo mas brillante (0,95, 1,23, 1,45). Replica en Python para tocar numeros sin
//  Godot: tools/cielo_fisico.py (la misma cuenta, linea a linea).
//  Medido con tests/coste_render.gd: cuesta lo mismo que el pintado, pero
//  NUNCA dentro de un bucle de marcha (las nubes lo calculan una vez por
//  pixel): ahi dentro costaba +6 ms en orbita aunque se reutilizase.
// ============================================================

// Encendido por defecto; false vuelve al cielo pintado (cp_cielo_pintado).
uniform bool cp_fisico = true;
// El aire del planeta (los mismos numeros que la atmosfera vista desde
// fuera: ShipController.aire_de). Por defecto, los de un planeta templado.
uniform float cp_rayleigh = 0.22;
uniform float cp_aerosoles = 0.02;
uniform float cp_ozono = 1.0;
uniform float cp_mie_g = 0.76;
// Luz que devuelve el suelo hacia el cielo.
uniform float cp_albedo = 0.3;
// Escala de radiancia: la del terreno iluminado (ACES, blanco 6).
uniform float cp_brillo = 16.0;

const float CP_XR = 800.0;
const float CP_XM = 4000.0;
// Gauss-Laguerre: integral de exp(-x) f(x) en [0, inf) con tres nodos.
const vec3 CP_GL_X = vec3(0.41577456, 2.29428036, 6.28994508);
const vec3 CP_GL_W = vec3(0.71109301, 0.27851773, 0.01038926);

// Masa de aire relativa desde la altura h (en alturas de escala), coseno
// cenital mu, planeta de radio X (en alturas de escala). Schuler (2012).
float cp_chapman(float X, float h, float mu) {
	float c = sqrt(X + h);
	if (mu >= 0.0) {
		return c / (c * mu + 1.0) * exp(-h);
	}
	float x0 = sqrt(max(1.0 - mu * mu, 0.0)) * (X + h);
	float c0 = sqrt(x0);
	return 2.0 * c0 * exp(min(X - x0, 80.0)) - c / (1.0 - c * mu) * exp(-h);
}

vec3 cp_cielo_fisico(vec3 rd, vec3 up, vec3 to_sun, vec3 atmo) {
	// Espesores opticos al cenit. El reparto de Rayleigh por canal sale del
	// color del cielo del planeta, como en la vista de fuera.
	vec3 tono = pow(max(atmo, vec3(0.002)), vec3(0.55));
	tono /= max(tono.r, max(tono.g, tono.b));
	vec3 tR = tono * cp_rayleigh;
	vec3 tO = vec3(0.0196, 0.0568, 0.0026) * cp_ozono * 0.27;
	float tMs = cp_aerosoles;
	float tMe = tMs * 1.11;

	// Por debajo del horizonte cuenta como horizonte: es lo que queda detras
	// de una cresta lejana (la bruma del terreno pide esas direcciones).
	float muv = max(dot(rd, up), 0.0);
	float mus = dot(up, to_sun);
	float cth = dot(rd, to_sun);
	float g = cp_mie_g;
	float pR = 3.0 / (16.0 * PI) * (1.0 + cth * cth);
	float pM = 3.0 / (8.0 * PI) * ((1.0 - g * g) * (1.0 + cth * cth))
		/ ((2.0 + g * g) * pow(max(1.0 + g * g - 2.0 * g * cth, 1e-4), 1.5));

	float chR0 = cp_chapman(CP_XR, 0.0, muv);
	float chM0 = cp_chapman(CP_XM, 0.0, muv);
	// Coseno solar suavizado (~0,05 con el sol en el horizonte).
	float s_mu = 0.5 * (mus + sqrt(mus * mus + 0.01));
	// Lo que llega al SUELO (directo + difuso) para el rebote del albedo.
	float sR0 = cp_chapman(CP_XR, 0.0, mus);
	float sM0 = cp_chapman(CP_XM, 0.0, mus);
	vec3 T0 = exp(-(tO * sR0 + (tMe - tMs) * sM0))
		/ (1.0 + 0.75 * (1.0 - g * 0.5) * (tR * sR0 + tMs * sM0));

	// Transporte SATURADO: la cuadratura por alturas reparte la luz entre
	// las capas (A / Bw es la fuente media que ve el ojo) y el total sale de
	// la ley de Beer sobre la columna entera, (1 - e^-tau) / tau. Mirando
	// casi en horizontal la columna es enorme y, sin esto, la extincion se
	// comia el azul y el horizonte salia tostado: en un camino tan largo la
	// luz tiende a la FUENTE (blanca, del color del sol), no a negro.
	vec3 A = vec3(0.0);
	vec3 Bw = vec3(0.0);
	vec3 S = vec3(0.0);
	for (int k = 0; k < 6; k++) {
		// Tres capas para el Rayleigh y tres para el Mie, cada una con su
		// propia altura de escala; la otra especie se mide a esa altura.
		bool es_r = k < 3;
		int j = k % 3;
		float x = CP_GL_X[j];
		float hR = es_r ? x : x * (CP_XR / CP_XM);
		float hM = es_r ? x * (CP_XM / CP_XR) : x;
		float cvR = chR0 - cp_chapman(CP_XR, hR, muv);
		float cvM = chM0 - cp_chapman(CP_XM, hM, muv);
		float csR = cp_chapman(CP_XR, hR, mus);
		float csM = cp_chapman(CP_XM, hM, mus);
		vec3 Tv = exp(-((tR + tO) * cvR + tMe * cvM));
		vec3 Td = exp(-((tR + tO) * csR + tMe * csM));
		vec3 tss = tR * csR + tMs * csM;
		vec3 tab = tO * csR + (tMe - tMs) * csM;
		vec3 ge = g * tMs * csM / max(tss, vec3(1e-6));
		vec3 Tt = exp(-tab) / (1.0 + 0.75 * (1.0 - ge) * tss);
		vec3 F = (max(Tt - Td, vec3(0.0)) + cp_albedo * T0) * s_mu;
		vec3 sc = es_r ? tR * (CP_GL_W[j] * chR0) : vec3(tMs * CP_GL_W[j] * chM0);
		float ph = es_r ? pR : pM;
		A += sc * Tv * (ph * Td + F / (2.0 * PI));
		Bw += sc * Tv;
		S += sc;
	}
	vec3 tv = (tR + tO) * chR0 + tMe * chM0;
	vec3 L = A / max(Bw, vec3(1e-9)) * S / max(tv, vec3(1e-6)) * (1.0 - exp(-tv));
	return L * cp_brillo;
}

vec3 cp_cielo(vec3 rd, vec3 up, vec3 to_sun, vec3 atmo, vec3 sunset) {
	if (!cp_fisico) {
		return cp_cielo_pintado(rd, up, to_sun, atmo, sunset);
	}
	// El fondo de la noche (resplandor del aire y estrellas): el mismo del
	// cielo pintado, que el fisico no tiene.
	float horiz = pow(1.0 - clamp(dot(rd, up), 0.0, 1.0), 4.0);
	vec3 noche = mix(vec3(0.010, 0.016, 0.034), vec3(0.020, 0.032, 0.062), horiz);
	return cp_cielo_fisico(rd, up, to_sun, atmo) + noche;
}
