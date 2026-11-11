shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// ============================================================
//  CIUDAD PLANETARIA
//
//  Un solo material para toda la ciudad. El color de vertice lleva la
//  fachada en RGB y, en el ALFA, cuanta luz propia tiene esa superficie:
//
//    alfa = 0        estructura muerta (mastiles, faldon)
//    0.05 .. 0.85    fachada con ventanas, que se encienden de noche
//    0.88 .. 0.99    neon: emite su PROPIO color, fuerte de noche y
//                    apagado a media asta de dia, como un rotulo real
//    alfa = 1        baliza, encendida siempre
//
//  Asi la ciudad se lee de dia como volumen y de noche como un racimo
//  de luces, que es lo que la hace visible en aproximacion.
// ============================================================

// Sentido de propagacion de la luz de la estrella, igual que en el
// resto de shaders del planeta.
uniform vec3 sun_direction = vec3(0.302, -0.822, 0.483);

uniform vec3 window_color : source_color = vec3(1.0, 0.82, 0.48);
// No todas las ventanas de una ciudad tienen la misma bombilla. Mezclar
// unos cuantos frios entre el ambar es lo que impide que la fachada se
// lea como un unico material repetido, y es lo que hace que de lejos la
// mancha de luz tenga temperatura en vez de un solo tono.
uniform vec3 window_cold : source_color = vec3(0.72, 0.86, 1.0);
uniform vec3 window_cyan : source_color = vec3(0.30, 0.95, 0.92);
uniform float window_energy : hint_range(0.0, 8.0) = 2.6;
// El neon y las balizas emiten su PROPIO color, asi que llevan su
// propia energia. Compartir la de las ventanas los saturaba: un cian de
// (0.16, 0.95, 1.0) multiplicado por 3 y luego por 2.6 se sale de rango
// en los tres canales y el resplandor lo devolvia BLANCO. Un rotulo de
// neon que sale blanco no es un rotulo de neon.
uniform float neon_energy : hint_range(0.0, 6.0) = 1.4;
uniform float beacon_energy : hint_range(0.0, 8.0) = 2.6;

// Tamaño de ventana en unidades de mundo. Son metros: con 4.5 cada
// ventana medía cuatro metros y medio y de cerca la fachada se veia
// como un tablero de cuadros gigantes.
uniform float window_size = 3.0;

// La reticula de ventanas se dibuja en el espacio del OBJETO, no en el
// del mundo.
//
// Una ciudad se orienta con su +Y hacia fuera del planeta, asi que su
// base local es un plano tangente cualquiera: sus fachadas no estan
// alineadas con los ejes del mundo salvo por casualidad. Tomando la
// coordenada de la reticula en el mundo, las filas y columnas caian
// oblicuas sobre la pared y TODAS las ventanas salian torcidas. En
// espacio de objeto los muros SI son planos X o Z por construccion.
varying vec3 v_local;
varying vec3 v_lnormal;
varying vec3 v_up;
varying float v_glow;
varying vec3 v_face;

void vertex() {
	// Con la escala de la instancia: los edificios modelados se plantan escalados, y sin esto sus
	// ventanas crecian con ellos. Los prismas de la ciudad no llevan escala (vale 1).
	v_local = VERTEX * length(MODEL_MATRIX[0].xyz);
	v_lnormal = normalize(NORMAL);
	// Vertical local de la ciudad, en el mundo: es el eje +Y de su
	// propio nodo, y hace falta para saber si es de dia o de noche.
	v_up = normalize((MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	v_glow = COLOR.a;
	v_face = COLOR.rgb;
}

void fragment() {
	vec3 col = v_face;

	// --- Rejilla de ventanas ---
	//
	// La coordenada se toma sobre el plano de la FACHADA, no en 3D. Con
	// un hash de la celda tridimensional el patron es la seccion de unos
	// cubos, y en la pared se ve como manchas irregulares en vez de
	// ventanas: filas y columnas es justo lo que lo hace legible.
	vec3 nw = normalize(v_lnormal);
	vec3 an = abs(nw);
	vec2 uv;
	if (an.y > an.x && an.y > an.z) {
		uv = v_local.xz;          // superficie horizontal
	} else if (an.x > an.z) {
		uv = vec2(v_local.z, v_local.y);
	} else {
		uv = vec2(v_local.x, v_local.y);
	}

	// Solo en las paredes: una cubierta llena de ventanas se lee como un
	// tablero de ajedrez visto desde arriba. En espacio de objeto la
	// vertical de la ciudad es exactamente +Y.
	float verticalidad = 1.0 - abs(nw.y);

	vec2 g = uv / max(window_size, 0.01);
	vec2 celda = floor(g);
	vec2 f = fract(g);

	// Marco alrededor de cada ventana: sin el, las encendidas contiguas
	// se funden en un bloque de luz. El borde va SUAVE: con un escalon
	// puro, de cerca -tres metros de ventana a veinte de distancia- cada
	// una se ve como una pegatina de papel pegada a la pared.
	vec2 dc = abs(f - vec2(0.5));
	float marco = smoothstep(0.40, 0.27, dc.x) * smoothstep(0.38, 0.25, dc.y);

	float h = fract(sin(dot(celda, vec2(12.9898, 78.233))
		+ dot(nw, vec3(3.1, 7.7, 5.3))) * 43758.5453);
	// No todas las encendidas dan la misma luz: con una sola intensidad
	// la fachada es un codigo de barras de dos valores, y de lejos se
	// promedia a un gris uniforme en vez de a un centelleo.
	float brillo = 0.55 + 0.45 * fract(h * 31.7);
	float rejilla = step(0.42, h) * marco * verticalidad * brillo;

	// El CRISTAL: todas las ventanas, encendidas o no. Es lo que hace
	// que un edificio se lea como edificio a plena luz del dia, cuando
	// nada emite. Sin esto la fachada diurna era un prisma de color liso
	// y las ventanas solo existian de noche.
	// Solo en fachadas (alfa > 0) y no en el neon: la estructura muerta y las cupulas van lisas.
	float cristal = marco * verticalidad * step(0.02, v_glow) * (1.0 - step(0.88, v_glow));

	// --- Dia y noche ---
	float sun_face = dot(v_up, -normalize(sun_direction));
	// Las luces entran antes de que caiga el sol del todo y se apagan
	// ya bien entrado el dia.
	float noche = smoothstep(0.18, -0.12, sun_face);

	// Las balizas (alfa 1) no dependen de la hora.
	float baliza = step(0.995, v_glow);
	// Neon: por debajo de la baliza, por encima de cualquier fachada.
	float neon = step(0.88, v_glow) * (1.0 - baliza);
	// Un rotulo no se apaga de dia, solo deja de notarse.
	float neon_luz = neon * mix(0.30, 1.0, noche);

	// Las ventanas encendidas NO se apagan del todo de dia. Con el
	// factor de noche a secas quedaban a cero y, como el albedo tampoco
	// distinguia el cristal, un edificio a mediodia era un prisma de un
	// solo color. Una ciudad habitada tiene luces encendidas tambien de
	// dia; lo que pasa es que apenas se notan contra el sol.
	float ventanas = v_glow * rejilla * mix(0.16, 1.0, noche)
		* (1.0 - step(0.88, v_glow));

	// Tinte de esta ventana en concreto. Sale del mismo hash de la celda
	// que decide si esta encendida, asi que no cuesta nada.
	float ht = fract(h * 7.31);
	vec3 tinte = window_color;
	if (ht > 0.84) {
		tinte = window_cold;
	} else if (ht > 0.70) {
		tinte = window_cyan;
	}

	// Cada clase de luz con su color y su energia, sumadas. Antes salia
	// de un unico mix por una energia comun, y eso obliga a que subir
	// las ventanas suba tambien el neon.
	EMISSION = tinte * window_energy * ventanas
		+ v_face * neon_energy * neon_luz
		+ v_face * beacon_energy * baliza;

	// El albedo de lo que emite se hunde: un tubo de neon cian con
	// albedo cian sale de dia como una tira de plastico azul claro, no
	// como un tubo apagado.
	float propio = max(neon, baliza);
	vec3 base = col;
	// Cristal oscuro y algo mas frio que el muro, solo en las paredes de
	// fachada. Es lo que dibuja la retícula de ventanas a plena luz.
	base = mix(base, base * vec3(0.42, 0.46, 0.55), cristal * 0.85);
	ALBEDO = mix(base, base * 0.18, propio);
	ROUGHNESS = mix(0.85, 0.35, v_glow * 0.5);
	METALLIC = 0.0;
	SPECULAR = 0.35;
}
