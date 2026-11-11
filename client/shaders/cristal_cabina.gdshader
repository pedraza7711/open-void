shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// ============================================================
//  LO QUE SE PEGA AL CRISTAL DE LA CABINA
//
//  Gotas, escarcha, polvo, esporas y el destello del sol, pintados SOBRE
//  la cupula de la Freelancer (material_overlay de Freelancer_Cristales),
//  no sobre la camara. Asi se quedan en el vidrio: el tablero y los
//  montantes los tapan, la escarcha crece desde los marcos, las gotas
//  resbalan por la superficie hacia atras y todo se ve tambien desde fuera.
//
//  Coordenadas de superficie horneadas por SalpicaduraAgua._hornea():
//    UV  = (arco desde el montante central, avance a lo largo de la nave),
//          las dos en METROS: las gotas tienen el mismo tamano en toda la
//          cupula.
//    UV2 = (t, 1): el parametro de la superelipse con el que el generador
//          coloca los montantes (grados). Con el se sabe donde esta cada
//          marco.
//
//  Ojo con la textura de pantalla: en un shader espacial se copia ANTES
//  del pase transparente y no trae la atmosfera ni las nubes. Dentro de
//  una gota el cielo saldria negro; por eso, donde la profundidad dice
//  "cielo", se pone `color_cielo`, y el suelo se funde hacia el mismo
//  color con la distancia (la bruma que le falta).
//
//  Mezcla premultiplicada: la pelicula tapa con su alfa y el destello se
//  SUMA sin tapar nada.
// ============================================================

uniform sampler2D pantalla : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D profundidad : hint_depth_texture, repeat_disable, filter_nearest;

// 0 seco, 1 empapado.
uniform float mojado : hint_range(0.0, 1.0) = 0.0;
// Tamano de la celda de las gotas, en metros de cristal.
uniform float celda = 0.11;
// Cuantas celdas llegan a tener gota con el cristal empapado: pocas y
// desiguales, o se lee como una textura y no como agua.
uniform float poblacion : hint_range(0.0, 1.0) = 0.30;
// Aumento de la lente. Negativo: una gota INVIERTE lo que hay detras.
uniform float aumento = -1.7;
// Velocidad a la que resbalan hacia atras.
uniform float arrastre : hint_range(0.0, 2.0) = 1.0;

uniform float escarcha : hint_range(0.0, 1.0) = 0.0;
uniform float polvo : hint_range(0.0, 1.0) = 0.0;
uniform float esporas : hint_range(0.0, 1.0) = 0.0;
uniform vec3 color_polvo : source_color = vec3(0.78, 0.64, 0.42);

// Destello del sol en el cristal (RayosSol.gd), 0..1.
uniform float destello : hint_range(0.0, 1.0) = 0.0;
// Hacia el sol, en el mundo.
uniform vec3 dir_sol = vec3(0.0, 1.0, 0.0);
uniform vec3 color_sol : source_color = vec3(1.0, 0.92, 0.78);
// Cuanto sol llega (0 de noche o con el sol bajo el horizonte).
uniform float sol : hint_range(0.0, 1.0) = 1.0;
// Luz con la que se ve lo que hay pegado al cristal (dia ~1, noche baja).
uniform float luz = 1.0;
// Lo que se ve por las gotas donde la textura de pantalla trae "cielo":
// < 0 en ninguna componente -> se usa; x < 0 -> el fondo real (espacio).
uniform vec4 color_cielo = vec4(-1.0, 0.0, 0.0, 0.0);
uniform vec3 arriba = vec3(0.0, 1.0, 0.0);

// Plasma de la reentrada (ShipController, _reentry_timer), 0..1.
uniform float plasma : hint_range(0.0, 1.0) = 0.0;
// Calor del casco (ShipController.calor_casco), 0..1: los marcos al rojo,
// que siguen brillando cuando el plasma ya se ha ido.
uniform float calor : hint_range(0.0, 1.0) = 0.0;

// --- HUD (HudCristal.gd) ---
// Textura en angulos respecto al morro: x guinada, y cabeceo. hud_der,
// hud_arr y hud_ade son derecha, arriba y morro de la nave en el mundo.
// Tres vectores y no una mat3: asi no hay duda de filas o columnas (con
// la nave casi sin girar, una matriz traspuesta ni se notaba).
uniform sampler2D hud_tex : hint_default_transparent, filter_linear, repeat_disable;
uniform float hud_fuerza = 0.0;
uniform vec3 hud_der = vec3(1.0, 0.0, 0.0);
uniform vec3 hud_arr = vec3(0.0, 1.0, 0.0);
uniform vec3 hud_ade = vec3(0.0, 0.0, 1.0);
uniform vec3 hud_campo = vec3(80.0, 50.0, -8.0);   // campo h, campo v, centro v (grados)

// Marcos de la cupula (generar_freelancer_max.py): montantes a lo largo
// (parametro t) y arcos de traves (avance, en metros).
const float MONTANTES[5] = float[](-9.0, 38.0, 90.0, 142.0, 189.0);
const float ARCOS[3] = float[](12.4, 15.6, 18.75);
// Radio medio de la seccion: pasa grados de t a metros de cristal.
const float RADIO = 2.45;

varying vec2 sup;
varying float t_sup;
// 1 en la cupula horneada; 0 en el resto (el cristal de la torreta).
varying float horneado;


float h21(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

float vr(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

float fbm2(vec2 p) {
	return vr(p) * 0.5 + vr(p * 2.1 + 7.3) * 0.3 + vr(p * 4.3 + 1.9) * 0.2;
}


void vertex() {
	sup = UV;
	t_sup = UV2.x;
	horneado = UV2.y;
}


// Lo que se ve a traves de un punto de la pantalla, con el cielo y la
// bruma que la textura de pantalla no trae.
vec3 detras(vec2 uv, mat4 inv_proy) {
	vec3 c = texture(pantalla, uv).rgb;
	if (color_cielo.x < 0.0) {
		return c;
	}
	float d = texture(profundidad, uv).r;
	if (d <= 0.0000001) {
		return color_cielo.rgb;
	}
	vec4 v = inv_proy * vec4(uv * 2.0 - 1.0, d, 1.0);
	float dist = length(v.xyz / v.w);
	return mix(c, color_cielo.rgb, smoothstep(300.0, 7000.0, dist) * 0.85);
}


void fragment() {
	if (horneado < 0.5) {
		discard;
	}
	vec2 p = sup;
	vec3 rayo = normalize((INV_VIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).xyz);
	vec3 al_sol = normalize(dir_sol);
	float hacia_sol = max(dot(rayo, al_sol), 0.0);

	// --- GOTAS ---
	// La reticula es de la superficie: x a lo ancho, y a lo largo de la
	// nave. Resbalan hacia -y, que es hacia atras con el aire.
	vec2 g = p / celda;
	vec2 celda_i = floor(g);
	float cobertura = 0.0;
	vec2 centro_mejor = vec2(0.0);
	vec2 rel_mejor = vec2(0.0);
	if (mojado > 0.001) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 c = celda_i + vec2(float(i), float(j));
				float ha = h21(c);
				float hb = h21(c + 17.0);
				float hc = h21(c + 43.0);
				// Cada gota con su umbral: al secarse van desapareciendo por
				// sorteo, no menguan todas a la vez.
				if (hc > mojado * poblacion) {
					continue;
				}
				float y = 1.0 - fract(hb + TIME * (0.010 + 0.070 * hb) * arrastre);
				vec2 centro = c + vec2(0.15 + 0.7 * ha, y);
				float radio = 0.09 + 0.30 * hb * hb;
				// Alargada en el sentido en que resbala: deja cola.
				vec2 d = (g - centro) / vec2(1.0, 1.35);
				float m = 1.0 - smoothstep(radio * 0.62, radio, length(d));
				if (m > cobertura) {
					cobertura = m;
					centro_mejor = centro;
					rel_mejor = (g - centro) / radio;
				}
			}
		}
	}
	float dentro = smoothstep(0.0, 0.55, cobertura);

	vec3 col_gota = vec3(0.0);
	if (dentro > 0.001) {
		// La gota es una lente que invierte lo que hay detras. El
		// desplazamiento se calcula en metros de cristal y se pasa a
		// pixeles con las derivadas de la superficie en pantalla.
		vec2 dp = (g - centro_mejor) * celda * (aumento - 1.0);
		mat2 jac = mat2(dFdx(p), dFdy(p));
		vec2 dpx = abs(determinant(jac)) > 1e-12 ? inverse(jac) * dp : vec2(0.0);
		vec2 uv = clamp(SCREEN_UV + dpx / VIEWPORT_SIZE, vec2(0.0), vec2(1.0));
		col_gota = detras(uv, INV_PROJECTION_MATRIX);
		// Reflejo descentrado (no un anillo: saldrian burbujas de jabon) y la
		// sombra fina del menisco.
		float brillo = 1.0 - smoothstep(0.10, 0.55, length(rel_mejor - vec2(-0.34, 0.34)));
		col_gota += vec3(0.55, 0.62, 0.72) * brillo * 0.55 * luz;
		col_gota += color_sol * brillo * pow(hacia_sol, 4.0) * sol * 0.8;
		float r = length(rel_mejor);
		float menisco = smoothstep(0.72, 0.97, r) * (1.0 - smoothstep(0.97, 1.05, r));
		col_gota *= 1.0 - menisco * 0.35;
	}

	// --- PELICULA DEL BIOMA ---
	vec3 pelicula = vec3(0.0);
	float a_pel = 0.0;
	// Luz que da a lo pegado al cristal: la del sitio y, mirando hacia el
	// sol, la que atraviesa la capa (contraluz: el polvo se enciende).
	vec3 ilum = vec3(luz) + color_sol * pow(hacia_sol, 6.0) * sol * 2.2;
	if (escarcha > 0.001) {
		// Desde los MARCOS hacia el centro de cada panel, con frente
		// irregular y agujas de hielo.
		float borde = 1e6;
		for (int k = 0; k < 5; k++) {
			borde = min(borde, abs(t_sup - MONTANTES[k]) * 0.017453 * RADIO);
		}
		for (int k = 0; k < 3; k++) {
			borde = min(borde, abs(p.y - ARCOS[k]));
		}
		float frente = escarcha * 0.42 * (0.6 + 0.8 * fbm2(p * 2.6));
		float hielo = 1.0 - smoothstep(frente * 0.55, frente, borde);
		float agujas = smoothstep(0.55, 0.75, fbm2(p * 22.0)) * 0.6 + fbm2(p * 70.0) * 0.4;
		float a_h = hielo * (0.45 + 0.45 * agujas);
		pelicula = vec3(0.86, 0.93, 1.0) * (0.75 + 0.35 * agujas) * ilum;
		a_pel = a_h;
	}
	if (polvo > 0.001) {
		float velo = polvo * (0.14 + 0.22 * fbm2(p * 1.6));
		// Motas sueltas y desiguales, no grano de monitor.
		vec2 cm = p * 75.0;
		vec2 cmi = floor(cm);
		float dm = length(fract(cm) - vec2(0.5)) / (0.15 + 0.3 * h21(cmi + 5.0));
		float motas = step(0.992 - polvo * 0.012, h21(cmi)) * (1.0 - smoothstep(0.6, 1.0, dm)) * polvo * 0.6;
		float a_p = clamp(velo + motas, 0.0, 1.0);
		vec3 c_p = mix(color_polvo, color_polvo * 0.55, motas / max(a_p, 0.001)) * ilum;
		pelicula = mix(pelicula, c_p, a_p / max(a_pel + a_p, 0.001));
		a_pel = max(a_pel, a_p);
	}
	if (esporas > 0.001) {
		// Puntos naranjas que brillan por si mismos (bioluminiscentes).
		// Tamanos desiguales y un halo: puntos todos iguales y de un pixel
		// se perdian como polvo de estrellas.
		vec2 cs = p * 16.0;
		vec2 ci = floor(cs);
		float hay = step(1.0 - esporas * 0.16, h21(ci + 3.1));
		float d = length(fract(cs) - vec2(0.3 + 0.4 * h21(ci), 0.3 + 0.4 * h21(ci + 9.0)));
		float rs = 0.05 + 0.09 * h21(ci + 21.0);
		float punto = hay * ((1.0 - smoothstep(rs * 0.5, rs, d)) + 0.35 * (1.0 - smoothstep(rs, rs * 2.6, d)));
		punto = min(punto, 1.0);
		pelicula = mix(pelicula, vec3(1.6, 0.75, 0.25) * 1.6, punto);
		a_pel = max(a_pel, punto * 0.9);
	}

	// Las gotas mandan sobre la pelicula (el agua la lava).
	float alfa = mix(a_pel, 1.0, dentro);
	vec3 premul = mix(pelicula * a_pel, col_gota, dentro);

	// --- PLASMA DE REENTRADA ---
	// Vetas incandescentes que corren por el cristal hacia atras, mas
	// fuertes en el morro, que es lo que da contra el aire.
	if (plasma > 0.001) {
		float frente = smoothstep(13.5, 18.6, p.y);
		// Estiradas en el sentido del aire (y) y finas de traves (x): vetas,
		// no manchas. Al cubo, para que quede mas cristal que fuego.
		float vetas = fbm2(vec2(p.x * 11.0, p.y * 0.45 + TIME * 4.0));
		float finas = fbm2(vec2(p.x * 26.0 + 3.0, p.y * 0.9 + TIME * 7.0));
		float k = plasma * (0.25 + 0.75 * frente) * pow(clamp(vetas * 0.75 + finas * 0.45, 0.0, 1.0), 3.0);
		vec3 c_pl = mix(vec3(1.0, 0.38, 0.10), vec3(0.95, 0.55, 1.0), smoothstep(0.5, 0.8, finas)) * 1.1;
		premul += c_pl * k + vec3(1.0, 0.45, 0.2) * plasma * 0.06 * (0.4 + frente);
		alfa = max(alfa, k * 0.35);
	}
	// --- MARCOS AL ROJO ---
	// El cristal junto a los montantes y arcos coge el color del metal
	// caliente: rojo oscuro que sube a naranja, mas en el morro.
	if (calor > 0.001) {
		float borde_c = 1e6;
		for (int k = 0; k < 5; k++) {
			borde_c = min(borde_c, abs(t_sup - MONTANTES[k]) * 0.017453 * RADIO);
		}
		for (int k = 0; k < 3; k++) {
			borde_c = min(borde_c, abs(p.y - ARCOS[k]));
		}
		float frente_c = smoothstep(11.0, 18.6, p.y);
		float ancho = 0.05 + 0.16 * calor;
		float rojo = (1.0 - smoothstep(0.0, ancho, borde_c)) * calor * (0.45 + 0.55 * frente_c) * horneado;
		rojo *= 0.8 + 0.4 * fbm2(vec2(p.x * 6.0, p.y * 2.0 - TIME * 0.6));
		vec3 c_rojo = mix(vec3(0.55, 0.05, 0.01), vec3(1.0, 0.45, 0.12), clamp(rojo * 1.6, 0.0, 1.0));
		premul += c_rojo * rojo * 1.3;
		alfa = max(alfa, rojo * 0.25);
	}

	// --- HUD ---
	// Colimado: depende solo de la DIRECCION del rayo, no de donde este el
	// ojo. Va debajo de la pelicula (la escarcha y el polvo lo tapan) y el
	// sol de cara lo lava.
	if (hud_fuerza > 0.001) {
		vec3 l = vec3(dot(rayo, hud_der), dot(rayo, hud_arr), dot(rayo, hud_ade));
		if (l.z > 0.02) {
			float gu = degrees(atan(l.x, l.z));
			float ca = degrees(atan(l.y, length(l.xz)));
			vec2 uv = vec2(0.5 + gu / hud_campo.x, 0.5 - (ca - hud_campo.z) / hud_campo.y);
			if (uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
				vec4 h = texture(hud_tex, uv);
				float borde = smoothstep(0.0, 0.04, min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)));
				float lavado = 1.0 - 0.7 * pow(hacia_sol, 10.0) * sol;
				float pasa = hud_fuerza * borde * lavado * (1.0 - a_pel * 0.85) * (1.0 - dentro * 0.5);
				float cob = h.a * pasa;
				vec3 luz_hud = h.rgb * cob;
				// De noche baja el brillo, como el control automatico de un HUD.
				premul += luz_hud * 1.6 * mix(0.35, 1.0, luz);
				// Solo sumado, contra un cielo claro el verde se iba a blanco
				// y se confundia con las nubes: el trazo tapa parte del fondo
				// para que el fosforo mande sobre el azul.
				alfa = max(alfa, cob * 0.95 * mix(0.3, 1.0, luz));
				// Halo oscuro alrededor de cada trazo (el alfa de los vecinos):
				// contra nubes blancas el verde fino no se leia; con un ribete
				// que oscurece el fondo, si. Solo de dia, de noche sobra.
				vec2 px = 3.0 / vec2(textureSize(hud_tex, 0));
				float halo = 0.0;
				halo = max(halo, texture(hud_tex, uv + vec2(px.x, 0.0)).a);
				halo = max(halo, texture(hud_tex, uv - vec2(px.x, 0.0)).a);
				halo = max(halo, texture(hud_tex, uv + vec2(0.0, px.y)).a);
				halo = max(halo, texture(hud_tex, uv - vec2(0.0, px.y)).a);
				halo = max(halo, texture(hud_tex, uv + px * 0.7).a);
				halo = max(halo, texture(hud_tex, uv - px * 0.7).a);
				halo = max(halo, texture(hud_tex, uv + vec2(px.x, -px.y) * 0.7).a);
				halo = max(halo, texture(hud_tex, uv + vec2(-px.x, px.y) * 0.7).a);
				alfa = max(alfa, halo * pasa * 0.75 * luz);
			}
		}
	}

	// --- DESTELLO DEL SOL ---
	// Velo calido alrededor del sol y aranazos finos en arco, CENTRADOS en
	// el sol: asi brillan los aranazos de un cristal de verdad, y al mover
	// la cabeza el brillo corre por ellos.
	if (destello > 0.001) {
		float r = acos(clamp(dot(rayo, al_sol), -1.0, 1.0)) / 1.2;
		vec3 e1 = cross(al_sol, normalize(arriba));
		e1 = length(e1) > 0.01 ? normalize(e1) : vec3(1.0, 0.0, 0.0);
		vec3 e2 = cross(al_sol, e1);
		float az = atan(dot(rayo, e2), dot(rayo, e1));
		vec3 suma = color_sol * exp(-r * 4.0) * 0.18;
		float arcos = pow(abs(sin(r * 140.0 + h21(floor(p / 0.25)) * 6.0)), 60.0);
		float trozos = step(0.82, h21(floor(vec2(az * 7.0, r * 9.0))));
		float anillo = smoothstep(0.08, 0.18, r) * (1.0 - smoothstep(0.45, 0.7, r));
		suma += color_sol * arcos * trozos * anillo * 0.22;
		// El polvo y la escarcha tambien se encienden con el sol de cara.
		suma += color_sol * a_pel * exp(-r * 2.5) * 0.35;
		premul += suma * destello * 2.0;
	}

	ALBEDO = premul;
	ALPHA = clamp(alfa, 0.0, 1.0);
}
