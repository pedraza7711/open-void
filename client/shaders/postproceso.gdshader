shader_type canvas_item;
render_mode unshaded;

// ============================================================
//  FILTROS DE IMAGEN
//
//  Un solo pase sobre la pantalla ya dibujada, con cada efecto
//  conmutable por separado.
//
//  Va en un shader de CANVAS sobre un ColorRect, y NO en un shader
//  espacial sobre un quad delante de la camara.
//
//  La primera version era espacial, para poder leer la textura de
//  PROFUNDIDAD -que solo existe alli- y hacer un desenfoque de
//  movimiento por reproyeccion. Costo el cielo: en un shader espacial,
//  `hint_screen_texture` es una copia del buffer tomada ANTES del pase
//  transparente, asi que no contiene la atmosfera, las nubes ni nada
//  translucido. Al encender cualquier filtro, el cielo del planeta se
//  apagaba y quedaba negro. No es cuestion de orden de dibujado: se
//  probo con render_priority 127 y el cielo seguia sin aparecer.
//
//  En canvas la textura de pantalla es el fotograma 3D COMPLETO, ya
//  compuesto. A cambio no hay profundidad, asi que el desenfoque de
//  movimiento pasa a ser puramente de camara: se le pasan ya calculados
//  el desplazamiento, el giro y el avance del fotograma. Pierde la
//  parallax -lo cercano y lo lejano se emborronan igual- y gana no
//  romper el cielo.
//
//  El HUD vive en una CanvasLayer por encima de esta, asi que no se
//  distorsiona. Un HUD pasado por un ojo de pez no hay quien lo lea.
// ============================================================

uniform sampler2D pantalla : hint_screen_texture, repeat_disable, filter_linear;

// --- Distorsion de lente ---
// Los tres nombres -barril, ojo de pez, gran angular- son el mismo
// modelo con distintos coeficientes: r' = r * (1 + k1*r^2 + k2*r^4).
// Por eso van en un solo bloque y no en tres.
uniform bool distorsion_activa = false;
uniform float k1 = 0.0;
uniform float k2 = 0.0;
// Reencuadre. Al abombar la imagen los bordes se meten hacia dentro y
// aparecen esquinas negras; con esto se vuelve a llenar el cuadro.
uniform float zoom : hint_range(0.5, 2.0) = 1.0;   // <1 recorta, >1 abre campo

// --- Aberracion cromatica ---
uniform bool aberracion_activa = false;
uniform float aberracion : hint_range(0.0, 0.03) = 0.004;

// --- Grano ---
uniform bool grano_activo = false;
uniform float grano : hint_range(0.0, 0.4) = 0.06;

// --- Desenfoque de movimiento ---
uniform bool desenfoque_activo = false;
// Desplazamiento de la imagen entre este fotograma y el anterior, en
// unidades de UV. Sale de cuanto ha girado y se ha movido la camara: lo
// calcula PostProceso.gd, que es quien tiene las dos transformadas.
uniform vec2 mov = vec2(0.0);
// Giro alrededor del centro de la pantalla, en radianes: el alabeo.
uniform float giro = 0.0;
// Estiramiento radial: el avance hacia delante. Es lo que da las lineas
// de velocidad que salen del centro.
uniform float radial = 0.0;
const int PASOS = 8;


vec2 distorsiona(vec2 uv, float aspecto) {
	vec2 c = uv - 0.5;
	// La distorsion de una lente es RADIAL, asi que hay que medir el
	// radio en proporciones reales. Sin corregir el aspecto, el abombado
	// sale eliptico y en pantalla ancha se nota mucho.
	c.x *= aspecto;
	float r2 = dot(c, c);
	// MULTIPLICA. Dividiendo por un zoom menor que uno se ampliaba la
	// zona muestreada en vez de recortarla, y en los bordes de arriba y
	// abajo se salia de la imagen: aparecian dos bandas negras enormes
	// justo donde el reencuadre pretendia quitarlas.
	c *= (1.0 + k1 * r2 + k2 * r2 * r2) * zoom;
	c.x /= aspecto;
	return c + 0.5;
}


void fragment() {
	vec2 tam = 1.0 / SCREEN_PIXEL_SIZE;
	float aspecto = tam.x / max(tam.y, 1.0);
	vec2 uv = SCREEN_UV;

	if (distorsion_activa) {
		uv = distorsiona(uv, aspecto);
	}

	// Fuera del cuadro no hay imagen que muestrear: negro, en vez de
	// dejar que el borde se estire, que se ve como un manchon y no como
	// una lente.
	//
	// Se marca con una bandera y NO con un `return`: GLSL no admite
	// return dentro de fragment() en Godot, y el shader no compila. Un
	// shader que no compila deja la imagen intacta y sin un solo error
	// visible en el juego; aqui lo caza el banco.
	bool fuera = uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0;
	uv = clamp(uv, vec2(0.0), vec2(1.0));

	vec3 col;

	if (desenfoque_activo) {
		// Se muestrea a lo largo del camino que ha recorrido este pixel
		// entre los dos fotogramas: desplazamiento, giro alrededor del
		// centro y estiramiento radial, las tres cosas a la vez.
		float cs = cos(giro);
		float sn = sin(giro);
		vec3 suma = vec3(0.0);
		for (int i = 0; i < PASOS; i++) {
			float t = float(i) / float(PASOS - 1) - 0.5;
			vec2 c = uv - 0.5;
			c.x *= aspecto;
			float a = giro * t;
			cs = cos(a);
			sn = sin(a);
			c = vec2(c.x * cs - c.y * sn, c.x * sn + c.y * cs);
			c *= 1.0 + radial * t;
			c.x /= aspecto;
			vec2 p = clamp(c + 0.5 - mov * t, vec2(0.0), vec2(1.0));
			suma += texture(pantalla, p).rgb;
		}
		col = suma / float(PASOS);
	} else {
		col = texture(pantalla, uv).rgb;
	}

	if (aberracion_activa) {
		// Separacion RADIAL y creciente hacia el borde, como en una lente
		// real: desplazar los canales una cantidad fija deja el centro de
		// la imagen mal enfocado, que es justo donde se mira.
		vec2 c = uv - 0.5;
		vec2 desp = c * aberracion;
		col.r = texture(pantalla, clamp(uv + desp, vec2(0.0), vec2(1.0))).r;
		col.b = texture(pantalla, clamp(uv - desp, vec2(0.0), vec2(1.0))).b;
	}

	if (grano_activo) {
		// Ruido por pixel y por fotograma. Va en pixeles y no en UV para
		// que el tamaño del grano no cambie con la resolucion.
		vec2 semilla = FRAGCOORD.xy + vec2(TIME * 61.7, TIME * 37.3);
		float n = fract(sin(dot(semilla, vec2(12.9898, 78.233))) * 43758.5453);
		// Mas visible en las sombras que en las luces, como una pelicula.
		float peso = 1.0 - 0.7 * dot(col, vec3(0.299, 0.587, 0.114));
		col += (n - 0.5) * grano * peso;
	}

	COLOR = vec4(fuera ? vec3(0.0) : col, 1.0);
}
