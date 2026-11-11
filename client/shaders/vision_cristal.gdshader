shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// ============================================================
//  EL CRISTAL DE LA CABINA COMO VISOR: NOCTURNA Y TERMICA
//
//  Sustituye al material FL_Vidrio de la Freelancer propia. Lo que se
//  transforma es EL VIDRIO: el tablero y las pantallas, que estan
//  delante, lo tapan por profundidad y se siguen viendo normales.
//
//  Es un shader ESPACIAL a proposito (ver postproceso.gdshader): aqui
//  `hint_screen_texture` se copia antes del pase transparente y no trae
//  la atmosfera ni las nubes. A cambio hay textura de PROFUNDIDAD, y con
//  ella el relieve -normales y posicion en el mundo- sale de la geometria
//  y no de la luz: los dos modos ven el terreno aunque este en negro, que
//  es para lo que estan. El cielo se reconoce por profundidad y se pinta
//  aparte (en termica es frio; en nocturna, el resplandor de `cielo_nv`).
// ============================================================

uniform sampler2D pantalla : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D profundidad : hint_depth_texture, repeat_disable, filter_nearest;

// 0 normal, 1 nocturna, 2 termica, 3 polarizado (este solo en el barrido
// hacia o desde nocturna: fijo, lo hace vision_polarizado.gdshader). Se pasa de `modo_de` a `modo_a` con
// una franja que barre el cristal de arriba abajo (`barrido` 0 -> 1).
uniform int modo_de = 0;
uniform int modo_a = 0;
uniform float barrido : hint_range(0.0, 1.0) = 1.0;

// La vertical del sitio, en coordenadas del mundo.
uniform vec3 arriba = vec3(0.0, 1.0, 0.0);
// Brillo del cielo en nocturna: < 0, el fondo real (en el espacio, con
// sus estrellas); >= 0, un resplandor uniforme (en atmosfera, de dia
// satura y de noche es el brillo del aire).
uniform float cielo_nv = -1.0;
// Amplificacion del tubo: alta de noche, baja de dia (satura igual).
uniform float ganancia_nv = 60.0;
// La escala de la termica: que temperatura es negro y cual blanco.
uniform float termica_frio = 0.10;
uniform float termica_caliente = 0.76;
// Los YACIMIENTOS del planeta de debajo (DetectorYacimientos.gd): en termica
// sus vetas estan calientes. Cada uno, xyz la direccion desde el centro del
// planeta y w su radio angular (radio / radio del planeta); w = 0, no hay.
uniform vec3 planeta_centro = vec3(0.0);
uniform vec4 vetas[4];

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);


float azar(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float azar3(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

// Ruido de valor en 3D: la "textura" del suelo en termica, fija al
// mundo -no a la pantalla- para que las manchas no nadan al girar.
float ruido(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(azar3(i), azar3(i + vec3(1, 0, 0)), f.x),
			mix(azar3(i + vec3(0, 1, 0)), azar3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(azar3(i + vec3(0, 0, 1)), azar3(i + vec3(1, 0, 1)), f.x),
			mix(azar3(i + vec3(0, 1, 1)), azar3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

vec3 vista_en(vec2 uv, mat4 inv_proy) {
	// Sin el minimo, el cielo (0) cae en el infinito y la division da NaN.
	float d = max(texture(profundidad, uv).r, 0.0000001);
	vec4 v = inv_proy * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.xyz / v.w;
}

// Paleta "ironbow" de las camaras termicas: negro, azul, magenta, rojo,
// naranja, amarillo, blanco. En sRGB; se pasa a lineal al final.
vec3 ironbow(float t) {
	t = clamp(t, 0.0, 1.0);
	vec3 c0 = vec3(0.00, 0.00, 0.02);
	vec3 c1 = vec3(0.12, 0.02, 0.38);
	vec3 c2 = vec3(0.55, 0.04, 0.55);
	vec3 c3 = vec3(0.88, 0.22, 0.12);
	vec3 c4 = vec3(0.99, 0.60, 0.02);
	vec3 c5 = vec3(1.00, 0.92, 0.35);
	vec3 c6 = vec3(1.00, 1.00, 0.95);
	float s = t * 6.0;
	if (s < 1.0) return mix(c0, c1, s);
	if (s < 2.0) return mix(c1, c2, s - 1.0);
	if (s < 3.0) return mix(c2, c3, s - 2.0);
	if (s < 4.0) return mix(c3, c4, s - 3.0);
	if (s < 5.0) return mix(c4, c5, s - 4.0);
	return mix(c5, c6, s - 5.0);
}

vec3 a_lineal(vec3 c) {
	return pow(c, vec3(2.2));
}


void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0 / VIEWPORT_SIZE;

	// --- Lo que hay detras del cristal ---
	float d = texture(profundidad, uv).r;
	// Profundidad inversa: el cielo -nada detras- queda en 0.
	bool cielo = d <= 0.0000001;
	vec3 p = vista_en(uv, INV_PROJECTION_MATRIX);
	float dist = length(p);
	// Normal por diferencias, cogiendo en cada eje el lado mas corto:
	// en un borde (una roca contra el cielo) el otro lado salta metros y
	// daria una normal absurda que se veria como un halo.
	vec3 px_d = vista_en(uv + vec2(px.x, 0.0), INV_PROJECTION_MATRIX) - p;
	vec3 px_i = p - vista_en(uv - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	vec3 py_d = vista_en(uv + vec2(0.0, px.y), INV_PROJECTION_MATRIX) - p;
	vec3 py_i = p - vista_en(uv - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	vec3 dx = length(px_d) < length(px_i) ? px_d : px_i;
	vec3 dy = length(py_d) < length(py_i) ? py_d : py_i;
	vec3 n_vista = normalize(cross(dy, dx));
	if (dot(n_vista, p) > 0.0) {
		n_vista = -n_vista;
	}
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(n_vista, 0.0)).xyz);
	vec3 mundo = (INV_VIEW_MATRIX * vec4(p, 1.0)).xyz;
	float mira_arriba = dot(n, normalize(arriba));

	// La imagen, un poco borrosa: los dos sensores tienen menos resolucion
	// que el ojo, y un visor nitido como la escena se lee como un filtro.
	vec3 c = texture(pantalla, uv).rgb * 0.4;
	c += texture(pantalla, uv + vec2(px.x, px.y) * 1.5).rgb * 0.15;
	c += texture(pantalla, uv + vec2(-px.x, px.y) * 1.5).rgb * 0.15;
	c += texture(pantalla, uv + vec2(px.x, -px.y) * 1.5).rgb * 0.15;
	c += texture(pantalla, uv + vec2(-px.x, -px.y) * 1.5).rgb * 0.15;
	float L = dot(c, LUMA);

	float grano = azar(FRAGCOORD.xy + vec2(TIME * 61.7, TIME * 37.3)) - 0.5;
	float linea = 0.94 + 0.06 * sin(FRAGCOORD.y * 3.14159 * 0.5);

	// --- NOCTURNA: intensificador de luz ---
	// La ganancia la pone el script segun la hora (`ganancia_nv`), y NO una
	// media de la pantalla: esa media se la comian las pantallas de la
	// cabina, encendidas y delante del cristal, y de noche el terreno se
	// quedaba en negro.
	float luz = L;
	if (cielo) {
		luz = cielo_nv >= 0.0 ? cielo_nv / ganancia_nv : L;
	} else {
		// Luz residual (estrellas, aire): sin ella, en la cara oscura de un
		// planeta no hay nada que amplificar. Mas en lo que mira al cielo.
		float estelar = 0.0095 * (0.3 + 0.7 * max(mira_arriba, 0.0))
			* (0.6 + 0.8 * ruido(mundo * 0.35));
		luz += estelar * exp(-dist / 1200.0);
	}
	float ganancia = ganancia_nv;
	float v_nv = 1.0 - exp(-luz * ganancia);
	// El tubo "florece" alrededor de las luces fuertes.
	v_nv += smoothstep(0.85, 1.0, v_nv) * 0.35;
	v_nv = v_nv * linea + grano * 0.11;
	vec3 nocturna = a_lineal(vec3(0.30, 1.00, 0.36) * clamp(v_nv, 0.0, 1.4)) * 1.35;

	// --- TERMICA: calor ---
	float t;
	if (cielo) {
		// El cielo es lo mas frio de la imagen, algo menos hacia el
		// horizonte (mas aire en la linea de vision).
		vec3 rayo = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
		t = 0.06 + 0.05 * (1.0 - clamp(abs(dot(rayo, normalize(arriba))) * 3.0, 0.0, 1.0));
	} else {
		// El suelo guarda el calor del dia: templado con manchas (roca y
		// tierra no se enfrian igual), mas en lo que mira arriba.
		t = 0.30 + 0.20 * (ruido(mundo * 0.03) - 0.5) + 0.08 * (ruido(mundo * 0.21) - 0.5);
		t += 0.10 * mira_arriba;
		// Lo que da el sol ahora mismo.
		t += 0.22 * (1.0 - exp(-L * 1.6));
		// El aire se come el contraste con la distancia.
		t = mix(t, 0.17, smoothstep(250.0, 3500.0, dist));
		// Las VETAS de un yacimiento: calor que sube del subsuelo, en
		// filamentos (crestas de ruido) mas densos y calientes hacia el
		// centro. Atraviesan mejor el aire que el calor del suelo: se ven
		// desde lejos, que es para lo que se enciende el visor.
		vec3 dir_p = normalize(mundo - planeta_centro);
		for (int i = 0; i < 4; i++) {
			if (vetas[i].w <= 0.0) continue;
			float ang = acos(clamp(dot(dir_p, vetas[i].xyz), -1.0, 1.0));
			float k = 1.0 - ang / vetas[i].w;
			if (k <= -0.15) continue;
			float zona = smoothstep(-0.15, 0.35, k);
			float cresta = 1.0 - abs(ruido(mundo * 0.045) * 2.0 - 1.0);
			float fina = 1.0 - abs(ruido(mundo * 0.16 + 7.3) * 2.0 - 1.0);
			float veta = smoothstep(0.72, 0.97, cresta) + 0.5 * smoothstep(0.8, 0.98, fina) * zona;
			float calor = zona * (0.06 + 0.72 * clamp(veta, 0.0, 1.0)) + 0.10 * smoothstep(0.6, 1.0, k);
			calor *= 1.0 - 0.45 * smoothstep(1500.0, 6000.0, dist);
			t = max(t, 0.30 + calor * 0.55);
		}
	}
	// Lo que brilla por si mismo (toberas, motores, lava, focos) quema.
	float emite = smoothstep(1.4, 5.0, max(c.r, max(c.g, c.b)));
	if (emite > 0.001) {
		t = max(t, 0.62 + 0.38 * emite);
	}
	// Halo en los bordes (un salto de profundidad entre pixeles vecinos),
	// el de los microbolometros.
	if (!cielo) {
		t += 0.05 * clamp(max(length(px_d), length(px_i)) / max(dist, 1.0) * 8.0 - 0.2, 0.0, 1.0);
	}
	t = t * linea + grano * 0.03;
	// Como la camara de verdad, la paleta se estira sobre el rango que hay
	// en escena: sin esto todo el suelo caia en el mismo magenta.
	t = (t - termica_frio) / (termica_caliente - termica_frio);
	vec3 termica = a_lineal(ironbow(t)) * 1.25;

	// --- Cristal sin mas (para el barrido desde o hacia normal) ---
	vec3 normal = texture(pantalla, uv).rgb * vec3(0.93, 0.96, 1.0);

	// El polarizado, aproximado: el tinte de vision_polarizado sin la mancha.
	vec3 polar = texture(pantalla, uv).rgb * vec3(0.32, 0.30, 0.26);

	vec3 de = modo_de == 1 ? nocturna : (modo_de == 2 ? termica : (modo_de == 3 ? polar : normal));
	vec3 a = modo_a == 1 ? nocturna : (modo_a == 2 ? termica : (modo_a == 3 ? polar : normal));
	// La franja: por encima, ya el modo nuevo; en el filo, una linea que
	// brilla como un barrido de pantalla.
	float filo = uv.y - barrido;
	vec3 col = filo < 0.0 ? a : de;
	col += vec3(0.4, 0.9, 1.0) * 2.5 * exp(-abs(filo) * 180.0) * step(barrido, 0.999) * step(0.001, barrido);

	ALBEDO = col;
	ALPHA = 1.0;
}
