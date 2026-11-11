shader_type spatial;
// fog_disabled: el terreno lleva su propia bruma (perspectiva aerea, abajo),
// con altura y color del cielo; la niebla del Environment -la que pone
// LuzSitio.gd para rocas, naves y edificios- se sumaria encima.
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, fog_disabled;

#include "res://shaders/planet_terrain.gdshaderinc"
#include "res://shaders/cielo_planeta.gdshaderinc"
// El campo de nubes, para proyectar su sombra. Es el MISMO archivo que
// usa el shader que las dibuja: si cada uno llevase su copia, la sombra
// acabaria cayendo donde no hay nube en cuanto alguien retocase la
// cobertura en un solo sitio.
#include "res://shaders/cloud_field.gdshaderinc"
// Comarcas de sabana, pantano, pradera, setas y aurora (BiomasExtra.gd).
#include "res://shaders/biomas_extra.gdshaderinc"

// ============================================================
//  SUPERFICIE PLANETARIA
//
//  El relieve sale de planet_terrain.gdshaderinc, la misma funcion
//  que usa el servidor para la colision y PlanetTerrain.gd para la
//  malla de aterrizaje: se pisa exactamente lo que se dibuja.
//
//  Un solo shader sirve a la esfera lejana (que se desplaza aqui)
//  y al parche de aterrizaje (que llega ya desplazado desde
//  GDScript en doble precision).
//
//  NORMAL se escribe en el vertice, en espacio de objeto. Godot la
//  lleva a espacio de vista para el fragmento; escribirla alli
//  directamente con un vector de objeto rompe la iluminacion.
// ============================================================

uniform float planet_radius = 7000.0;
uniform float terrain_seed = 0.0;
uniform float sea_level : hint_range(0.0, 1.0) = 0.30;

uniform bool apply_displacement = true;

// Desplazamiento radial de la esfera lejana, en unidades.
//
// Mientras el parche esta activo la esfera se hundia por completo
// (visible = false) para que sus triangulos de 340 unidades no asomaran
// por encima del terreno fino. El precio era un agujero: el parche
// alcanza ~2400 unidades, pero un pico de 200 metros se ve desde 3400,
// y mas alla del borde del parche no quedaba nada que dibujar. En el
// horizonte aparecia un corte dentado contra el cielo.
//
// Con un hundimiento pequeño la esfera puede seguir dibujandose: queda
// siempre por debajo del parche, asi que no lo atraviesa, y rellena lo
// que hay mas alla de su borde.
uniform float radius_bias = 0.0;
// Transicion del parche (PlanetSurface, MORPH_S): 0 = lo que se veia antes, 1 = lo nuevo.
uniform float morph = 1.0;
uniform float normal_eps = 60.0;

// Hoyos de la esfera lejana bajo los hangares.
//
// El hangar va enterrado unos 60 bajo la cubierta y el parche se rebaja
// ahi para dejarle sitio, pero la esfera no: con solo radius_bias su
// relieve pleno quedaba por encima del suelo de la bahia donde el
// terreno es alto (Avanzada Gamma, 9 unidades) y se veia el suelo del
// planeta dentro del hangar. PlanetSurface solo manda las ciudades que
// el parche tapa enteras, asi que el hoyo nunca queda a la vista.
const int HOLLOW_MAX = 8;
uniform int hollow_count = 0;
uniform vec3 hollow_dirs[HOLLOW_MAX];
uniform float hollow_depth = 0.0;     // negativo: lo que se hunde de mas
uniform float hollow_r0 = 600.0;      // hasta aqui, hundimiento pleno
uniform float hollow_r1 = 800.0;      // y aqui ya no se toca

// --- Paleta de tierra firme, de orilla a cumbre ---
uniform vec3 shore_color : source_color = vec3(0.56, 0.50, 0.36);
uniform vec3 lowland_color : source_color = vec3(0.24, 0.31, 0.17);
uniform vec3 steppe_color : source_color = vec3(0.42, 0.38, 0.21);
uniform vec3 desert_color : source_color = vec3(0.55, 0.42, 0.24);
uniform vec3 rock_color : source_color = vec3(0.32, 0.29, 0.27);
uniform vec3 cliff_color : source_color = vec3(0.19, 0.17, 0.16);
uniform vec3 ice_color : source_color = vec3(0.72, 0.77, 0.82);
// Manchas de bosque vistas desde lejos (las copas, no los troncos).
uniform vec3 forest_color : source_color = vec3(0.085, 0.13, 0.06);
// 1 en los mundos con vegetacion: enciende el reparto prado / pasto seco /
// bosque por humedad. 0 en los volcanicos y el cañon.
uniform float flora : hint_range(0.0, 1.0) = 1.0;
// 1: el planeta tiene las comarcas de BiomasExtra.gd.
uniform float biomas_extra = 0.0;
// Los umbrales de bioma (orilla, linea de arbolado, roca, nieve) se
// ajustaron en metros para un planeta de 7000. En uno mayor el relieve
// crece con el radio, y con los mismos metros casi todo el continente
// quedaba por encima de la roca. 7000 / radio: en 7000 no cambia nada.
uniform float bioma_escala = 1.0;

// --- Oceano ---
uniform vec3 deep_water_color : source_color = vec3(0.02, 0.07, 0.19);
uniform vec3 shallow_water_color : source_color = vec3(0.06, 0.32, 0.42);
// Agua de pocos metros sobre fondo de arena: el turquesa claro de una cala.
uniform vec3 turquoise_color : source_color = vec3(0.16, 0.62, 0.62);
uniform float water_roughness : hint_range(0.0, 1.0) = 0.06;
// Luz del cielo que sale del agua con su color (emision), ver el fragmento.
uniform float mar_luz_cielo : hint_range(0.0, 2.0) = 1.0;

// --- Oleaje ---
// Tamaños FIJOS en unidades de mundo. Antes la frecuencia salia de
// grain_scale, que PlanetSurface ata a la altitud: las olas cambiaban de
// tamaño segun la altura de vuelo, que es la version en vertical del
// error de atar el ruido a la pantalla.
uniform float swell_size = 78.0;      // marejada larga
uniform float ripple_size = 13.0;     // rizado corto
// Altura de las olas EN UNIDADES DE MUNDO. Hace falta para que la
// pendiente salga adimensional: sin dividir la diferencia de alturas
// por el paso del muestreo, la perturbacion vale mas que la propia
// normal y la voltea. El agua salia con parches negros y aspecto de
// papel de aluminio arrugado.
uniform float swell_height = 2.2;
uniform float ripple_height = 0.45;
// --- Estado del mar (OlasMar.gd, que lleva la MISMA cuenta en GDScript) ---
//
// Diez olas. Ocho de MAR DE VIENTO, de 200 a 4 m, alrededor del eje del
// viento (mar_eje_w, con mar_eje_s de lateral), y dos de MAR DE FONDO, largas y
// regulares, de otra direccion (mar_eje_f): llegan de temporales lejanos aunque
// aqui haga calma. Las amplitudes (mar_amp) las calcula OlasMar.aplica() con el
// espectro JONSWAP del viento y el fetch del planeta, y cambian con el reloj;
// las direcciones son fijas por planeta (cambiarlas moveria la fase y las olas
// saldrian disparadas).
const float MAR_LAM[8] = float[8](200.0, 128.0, 80.0, 50.0, 32.0, 18.0, 9.0, 4.0);
const float MAR_DESVIO[8] = float[8](0.04, -0.16, 0.28, -0.42, 0.58, -0.78, 1.0, -1.25);
const int MAR_N = 10;
// Gerstner: Q*A = wave_steepness * MAR_CHOP * a. Con la pendiente de cada ola
// (k a) la suma no pasa de 1 (tests/olas_espectro.gd): crestas afiladas sin bucles.
const float MAR_CHOP = 1.6;
uniform float mar_viento = 10.0;         // m/s
// Amplitud de cada ola (m). Sin valor por defecto (Godot no lo admite en
// arrays): todo material de planeta pasa por OlasMar.aplica().
uniform float mar_amp[10];
uniform vec3 mar_eje_w = vec3(0.796, 0.101, 0.605);
uniform vec3 mar_eje_s = vec3(-0.605, 0.0, 0.796);
uniform vec3 mar_eje_f = vec3(-0.31, 0.90, 0.31);
// Planetas grandes: las olas se alargan con el radio (OlasMar.escala, 1 hasta
// 21 km, 2 en los gigantes). La mas larga del mar de viento y las de fondo por
// la escala; la mas corta no cambia.
uniform float mar_escala = 1.0;
// ORIGEN LOCAL DEL MAR (14/10/2026). En un planeta de 200 km las posiciones
// valen ~2e5 m y en float32 su paso minimo es de centimetros: la fase de
// una ola de 4 m pasa de 3e5 rad y lo que avanza el reloj en un fotograma
// en los rizos (0,006) era MENOR que ese paso. El agua se quedaba quieta.
// Ahora todo se cuenta desde mar_origen (un punto junto a la camara,
// redondeado: exacto en float), y la fase de las olas EN el origen la pone
// OlasMar.aplica en doble precision (mar_fase0). El ruido es periodico cada
// 289 celdas (hash13), asi que su parte del origen se reduce con mod sin
// cambiar el dibujo. Con origen 0 (esfera lejana) todo queda como antes.
uniform vec3 mar_origen = vec3(0.0);
uniform float mar_fase0[10];
// Coordenada de ruido de tamaño s para un punto relativo al origen.
vec3 mar_q(vec3 l, float s) {
	return l / s + mod(mar_origen / s, 289.0);
}
// Cuanto se exagera la pendiente de las olas en la normal. La de verdad
// (1,0) se queda corta: lo que no cabe en un pixel no se dibuja.
uniform float wave_strength : hint_range(0.0, 8.0) = 3.2;
// Pendiente de Gerstner: 0 = senoides suaves, 1 = crestas lo mas afiladas sin bucles.
uniform float wave_steepness : hint_range(0.0, 1.0) = 0.8;
// Ritmo de las rachas y de la espuma de la orilla (no el de las olas, que
// van a la velocidad real de aguas profundas).
uniform float wave_speed : hint_range(0.0, 4.0) = 1.1;

// Ola i: direccion (espacio del planeta), longitud (m) y amplitud (m).
void mar_ola(int i, out vec3 D, out float lam, out float a) {
	a = mar_amp[i];
	if (i < 8) {
		lam = MAR_LAM[i] * mix(mar_escala, 1.0, float(i) / 7.0);
		float th = MAR_DESVIO[i];
		D = normalize(mar_eje_w * cos(th) + mar_eje_s * sin(th));
	} else {
		bool primera = i == 8;
		lam = primera ? 160.0 : 110.0;
		lam *= mar_escala;
		float th = primera ? 0.0 : 0.14;
		vec3 sf = normalize(cross(mar_eje_f, mar_eje_w));
		D = normalize(mar_eje_f * cos(th) + sf * sin(th));
	}
}

// Rotura por fondo (OlasMar.rompe): con poca agua la ola no crece mas que una
// parte de la profundidad, Hs = 2,83 sqrt(sum a^2) <= 0,55 * fondo. Asi la
// orilla queda tranquila aunque mar adentro haya temporal oceanico.
float mar_rompe(float prof) {
	float s = 0.0;
	for (int i = 0; i < MAR_N; i++) {
		s += mar_amp[i] * mar_amp[i];
	}
	return clamp(0.55 * prof / max(2.83 * sqrt(s), 0.01), 0.0, 1.0);
}

uniform vec3 foam_color : source_color = vec3(0.94, 0.97, 1.0);
// Anchura de la rompiente, en unidades de profundidad normalizada.
uniform float foam_width : hint_range(0.0, 0.2) = 0.016;
// Franja litoral con lineas de espuma: alcance (m de profundidad) y velocidad.
uniform float foam_reach = 14.0;
uniform float foam_lines_speed = 0.06;

// --- Vulcanismo ---
uniform vec3 lava_color : source_color = vec3(1.0, 0.32, 0.05);
uniform float lava_activity : hint_range(0.0, 1.0) = 0.0;

uniform float snow_line : hint_range(0.0, 1.0) = 0.72;
uniform float detail_strength : hint_range(0.0, 2.0) = 0.7;
uniform float grain_scale = 260.0;

// Tamaño de un pixel a distancia unidad: 2*tan(fov/2)/alto_viewport.
// Sirve para escoger el nivel de detalle del relieve.
uniform float pixel_scale = 0.0017;

// Tamaño de celda de la malla, en unidades de mundo. El sombreado no
// puede mostrar relieve mas fino que el que la geometria representa:
// hacerlo pinta dunas donde el terreno es liso y produce tramado.
uniform float mesh_cell_size = 344.0;
// En un planeta grande el parche lleva el relieve casi exacto junto a la nave
// (PlanetSurface._celda_vertice): celda `celda_cerca` en el tercio central y
// fundida a mesh_cell_size hacia el borde. El agua/tierra de cada fragmento
// tiene que salir con la MISMA celda que la malla o la costa pintada no cae
// donde esta la orilla de la malla. celda_cerca = 0: sin zona fina.
uniform float celda_cerca = 0.0;
uniform vec3 cerca_centro = vec3(0.0, 1.0, 0.0);
uniform vec3 cerca_t = vec3(1.0, 0.0, 0.0);
uniform vec3 cerca_b = vec3(0.0, 0.0, 1.0);
uniform float cerca_medio = 0.0;
// Rejilla del parche densa en el centro (PlanetSurface.PARCHE_K; 0 = uniforme):
// la celda de cada punto es mesh_cell_size por la derivada del mapeo.
uniform float parche_k = 0.0;

// --- Detalle a ras de suelo ---
// La funcion de terreno compartida no baja de ~68 unidades de longitud
// de onda, asi que de cerca el suelo es liso. Este relieve fino vive
// solo en la normal y en el color: no altera la geometria, de modo que
// la colision del servidor sigue siendo exacta.
uniform float detail_normal_strength : hint_range(0.0, 4.0) = 0.9;
// Tamaño del rasgo fino en unidades de mundo.
uniform float detail_size = 9.0;
// Distancia (en unidades por pixel) a la que el detalle fino se apaga.
uniform float detail_fade = 90.0;

// Direccion de propagacion de la luz de la estrella. Sirve para el
// calido del terminador; LIGHT0_* solo existe en shaders de cielo.
uniform vec3 sun_direction = vec3(0.302, -0.822, 0.483);

// --- Sombras de nubes ---
// Sin ellas el suelo tiene una iluminacion plana mientras el cielo tiene
// nubes con volumen: las dos capas no se hablan. Con ellas, la sombra se
// desplaza por el terreno y aparecen claros de sol.
uniform sampler3D cloud_shape : filter_linear, repeat_enable;
uniform float cloud_shadow : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_bottom = 7300.0;
uniform float cloud_top = 7520.0;
uniform float cloud_shape_scale = 1500.0;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.55;
uniform float cloud_seed = 0.0;
uniform float cloud_wind = 5.0;
// Cuanto oscurece una sombra plena. Nunca a cero: bajo una nube sigue
// llegando luz del cielo.
uniform float cloud_shadow_floor : hint_range(0.0, 1.0) = 0.46;

// --- Luces de ciudad en el lado nocturno ---
//
// La geometria de una ciudad mide 300 unidades sobre un planeta de
// 7000: desde orbita son dos pixeles y sus ventanas encendidas no se
// ven. Aqui se pintan como un resplandor sobre el propio planeta, que
// es lo que hace que un mundo se lea como habitado desde lejos.
//
// Las direcciones llegan del servidor, las mismas que colocan las
// ciudades: no hay nada que se pueda desincronizar.
const int CITY_MAX = 8;
uniform int city_count = 0;
// xyz = direccion unitaria, w = radio del resplandor en unidades.
uniform vec4 city_lights[CITY_MAX];
uniform vec3 city_light_color : source_color = vec3(1.0, 0.78, 0.42);
uniform float city_light_energy : hint_range(0.0, 8.0) = 2.6;

// --- Perspectiva aerea ---
// Sin ella, una cordillera a seis kilometros se dibuja tan nitida y tan
// saturada como la ladera que se tiene debajo, y el terreno pierde toda
// sensacion de escala. Solo actua con la camara dentro de la atmosfera.
// Debe parecerse al cielo visto en el horizonte, que es hacia donde
// tiene que fundirse una cresta lejana. Un gris azulado de luminancia
// parecida a la del suelo iluminado no se nota, aunque la mezcla sea
// del 40%: hay que irse al azul del propio halo.
uniform vec3 haze_color : source_color = vec3(0.30, 0.52, 0.82);
// Distancia caracteristica de la bruma A RAS DE SUELO. Crece con la
// altitud porque el aire que atraviesa la vista es cada vez menos: con
// un valor fijo, o no se veia nada de bruma posado o se lavaba entera
// la aproximacion.
// 1100 servia para un velo tenue; en un planeta de 7 km el horizonte cae a
// unos cientos de metros, y con ese valor no llegaban a formarse capas de
// colinas cada vez mas palidas antes de que el relieve se acabara.
uniform float haze_distance = 600.0;
uniform float haze_distance_high = 9000.0;
uniform float haze_ceiling = 2600.0;
// Escala de altura del aire, en metros sobre el nivel del mar: cada tanto
// la densidad cae a un 37%. Es lo que deja la bruma ASENTADA en los valles
// y las cumbres asomando por encima, en vez de un velo uniforme.
uniform float haze_scale_height = 180.0;
// Los colores del cielo del planeta: los mismos que la concha de
// atmosfera, para que la bruma y el cielo salgan de la misma cuenta.
uniform vec3 atmo_color : source_color = vec3(0.22, 0.55, 1.0);
uniform vec3 sunset_color : source_color = vec3(1.0, 0.55, 0.25);
// haze_color vale esto cuando el bioma no tiñe el aire (ShipController.
// CALIMA_BASE = Color(0.30, 0.52, 0.82)): entonces la bruma es el cielo tal
// cual. OJO: en LINEAL. haze_color es source_color, asi que llega al shader
// ya convertido de sRGB; comparado con los numeros sRGB tal cual, un aire
// sin tinte se leia como "teñido de azul" al 80% y todo el terreno salia
// violaceo.
const vec3 HAZE_NEUTRO = vec3(0.0742, 0.2346, 0.6376);

// --- Malla de oceano (Gerstner completo) ---
//
// Cerca del jugador el mar deja de ser una lamina plana del parche: unas
// rejillas concentricas (OceanoGerstner.gd, de celdas de 2,5 a 160 m) usan
// ESTE MISMO shader con `oc_modo` a 1 y desplazan de verdad sus vertices
// con las olas de Gerstner. Son uniformes de INSTANCIA para compartir un
// solo material -asi el ambiente, las nubes y la calima llegan a todas las
// capas sin copiar nada- y que cada rejilla lleve su propio centro.
//   oc_modo   : 1 = es una rejilla de oceano.
//   oc_centro / oc_t / oc_b : centro (direccion unitaria) y base tangente.
//   oc_celda  : tamaño de celda en metros; las olas mas cortas que unas
//               pocas celdas se quedan solo en la normal.
//   oc_lift   : elevacion minima para que la rejilla fina gane a la basta
//               donde se solapan.
//   oc_hueco_*: cuadrado que ya cubre la rejilla interior (o, en el
//               parche, la mas exterior). Ahi no se dibuja agua.
instance uniform float oc_modo = 0.0;
instance uniform vec3 oc_centro = vec3(0.0, 1.0, 0.0);
instance uniform vec3 oc_t = vec3(1.0, 0.0, 0.0);
instance uniform vec3 oc_b = vec3(0.0, 0.0, 1.0);
instance uniform float oc_celda = 2.5;
instance uniform float oc_lift = 0.0;
// El reloj de las olas: lo pone cada fotograma RelojOlas.gd con
// OlasMar.reloj(), el MISMO que usan la nave amarizada y el piloto que nada.
// Con TIME iban desfasados (medido: 1,2 s a los 30 s de arrancar, porque
// TIME no cuenta hasta el primer fotograma dibujado y se para con la
// ventana minimizada), y con olas de 10 m eso es el piloto de pie sobre el
// agua o metido metros bajo ella.
global uniform float olas_tiempo;
// 1 mientras el piloto esta en el agua (AguaSubmarina.gd), 2 si ademas la
// camara esta bajo la ola (la lamina se ve por debajo). Con la ola
// junto a la camara NO se recorta. Ahi la vista bajo el agua ya resuelve
// que la camara quede por debajo de la ola, y el recorte hundia la lamina
// cerca y la dejaba entera lejos: buceando, un techo negro tapaba el cielo.
global uniform float olas_sin_recorte;
// LAS OLAS NO ATRAVIESAN LOS CASCOS (OceanoGerstner._cascos()). Por nave
// amarizada cercana: centro de su huella en la linea de flotacion, su
// vertical, su eje largo y los semiejes (m), en el espacio del planeta.
// Dentro de la huella el agua no sube por encima de ese plano.
uniform int casco_n = 0;
// REMANSOS (OlasMar.gd): dentro de los asentamientos del mar el oleaje se calma a 0,15
// (centro unitario en el espacio del planeta y radio en m; vuelve entero 70 m mas alla).
uniform int remanso_n = 0;
uniform vec3 remanso_c[2];
uniform float remanso_r[2];
uniform vec3 casco_p0[4];
uniform vec3 casco_u[4];
uniform vec3 casco_f[4];
uniform vec2 casco_medio[4];
instance uniform float oc_alt = 100.0;      // altura de la camara sobre el mar, en metros
uniform float oc_altura : hint_range(0.0, 1.0) = 1.0;
instance uniform vec3 oc_hueco_centro = vec3(0.0, 1.0, 0.0);
instance uniform vec3 oc_hueco_t = vec3(1.0, 0.0, 0.0);
instance uniform vec3 oc_hueco_b = vec3(0.0, 0.0, 1.0);
instance uniform float oc_hueco_medio = 0.0;
// Solo la ESFERA LEJANA: el cuadrado que ya dibuja el parche de aterrizaje
// (PlanetSurface._recorta_esfera). Dentro, la esfera no se pinta. Hundirla
// no basta: lleva en cada vertice la altura suavizada a su celda (230 m en
// un planeta de 14 km), y en un canon eso rellena las gargantas hacia su
// media y deja su malla basta decenas de metros por encima del suelo: una
// losa con textura de terreno cruzando el cielo y la nave posada
// (client/tests/asiento_real.gd: tapaba hasta el 41 % de la imagen).
// Misma parametrizacion que el parche: dir = normalize(c + t*u + b*v).
uniform float parche_medio = 0.0;     // semiancho en u, v; 0 = apagado
uniform vec3 parche_centro = vec3(0.0, 1.0, 0.0);
uniform vec3 parche_t = vec3(1.0, 0.0, 0.0);
uniform vec3 parche_b = vec3(0.0, 0.0, 1.0);
// Solo el PARCHE: hacia su borde el sombreado se funde al nivel de detalle de la
// esfera lejana (la malla pasa ahi a la de la esfera, PlanetSurface.BORDE_METROS); sin
// eso el borde se leia como una costura: terreno moteado de un lado y liso del
// otro. 0 = apagado.
uniform float borde_celda_esfera = 0.0;
uniform float borde_desde = 0.8;
uniform float borde_hasta = 0.97;

// --- Caminos entre asentamientos (CaminosPlaneta.gd, server/caminos.js) ---
// Los tramos cercanos a la camara, como segmentos entre dos direcciones del planeta, en
// grupos de CAMINO_POR_GRUPO con su circulo (centro, coseno del radio) para saltarse los
// lejanos. Se pintan en el propio terreno: nunca flotan ni se hunden, y se ven desde el aire.
const int CAMINO_MAX = 128;
const int CAMINO_POR_GRUPO = 8;
uniform int camino_n = 0;
uniform int camino_grupos = 0;
uniform vec4 camino_a[CAMINO_MAX];    // xyz: direccion; w: semiancho (m)
uniform vec4 camino_b[CAMINO_MAX];    // xyz: direccion; w: firme (0 tierra, 1 grava, 2 nieve, 3 roca)
uniform vec4 camino_grupo[16];        // xyz: centro; w: coseno del radio

varying vec3 v_unit;
varying float v_elev;
// Altura (en unidades de elevacion) de la malla TAL COMO SE DIBUJA, interpolada.
varying float v_geo;
uniform bool sin_costa_malla = false;
// La malla del parche sigue el fondo bajo el mar (PlanetSurface.FONDO_PARCHE): el agua
// la pinta SOLO el oceano (opaco, cubre todo el parche) y el parche es siempre tierra.
uniform bool parche_fondo = false;
uniform bool oceano_exacto = false;
varying float v_slope;
varying vec3 v_obj_normal;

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

// Variante de tres octavas para el relieve fino. Con las cuatro de
// fbm3 la ultima cae por debajo de dos pixeles en aproximacion y lo que
// se ve no es textura sino moteado.
float fbm3_corto(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec3(1.3, 7.1, 3.9);
		a *= 0.5;
	}
	return v;
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec3(1.3, 7.1, 3.9);
		a *= 0.5;
	}
	return v;
}

// Frecuencia a la que se puede muestrear un ruido sin que aparezca
// moteado.
//
// fbm3 encadena cuatro octavas con lacunaridad 2.07, asi que su octava
// mas fina tiene rasgos 8.9 veces menores que el tamaño pedido. Si esa
// ultima octava cae por debajo de un par de pixeles, lo que se ve no es
// textura sino ruido que centellea. Esta funcion sube el tamaño del
// rasgo lo justo para que eso no ocurra, y de paso hace que el efecto
// se disuelva con la distancia en vez de cortarse.
const float FBM3_FINEST = 8.9;

// Peso con el que se puede aplicar un ruido de un tamaño dado sin que
// produzca punteado.
//
// Lo que NO se debe hacer es cambiar la frecuencia con la distancia:
// eso ata el dibujo a la pantalla y aparece un remolino radial centrado
// en la camara, porque el tamaño del pixel crece hacia los bordes. El
// tamaño se mantiene fijo en el mundo y lo que se atenua es la amplitud,
// fundiendo hacia la media para no mover el valor promedio.
//
// El umbral se mide sobre la octava MAS FINA, que es la que centellea.
float peso_seguro(float tam, float px) {
	float rel = tam / max(px, 0.0001);
	return smoothstep(FBM3_FINEST * 1.5, FBM3_FINEST * 4.0, rel);
}

// Media de fbm3: cuatro octavas de amplitud 0.5, 0.25, 0.125 y 0.0625
// sobre un ruido de media 0.5.
const float FBM3_MEAN = 0.469;

// ¿Cae la direccion n dentro de un cuadrado de la rejilla (centro c, base
// t/b, semiancho `medio` en metros sobre la superficie)? La rejilla se
// parametriza por longitud de arco desde su centro.
bool dentro_rejilla(vec3 n, vec3 c, vec3 t, vec3 b, float medio) {
	float cs = dot(n, c);
	if (cs <= 0.0) {
		return false;
	}
	vec3 tv = n - c * cs;
	float l = length(tv);
	if (l < 0.000001) {
		return true;
	}
	float r = atan(l, cs) * planet_radius;
	return abs(dot(tv, t) / l * r) < medio && abs(dot(tv, b) / l * r) < medio;
}

void vertex() {
	vec3 n = normalize(VERTEX);
	v_unit = n;
	// Solo la rejilla de oceano lo usa (abajo): calcularlo en cada vertice del parche
	// y de la esfera costaba la funcion entera, surcos incluidos, por vertice y pase.
	v_elev = 0.0;

	vec3 gn;
	if (oc_modo > 0.5) {
		// Rejilla de oceano: el vertice llega como (x, 0, z) en metros
		// sobre la superficie, desde el centro de la rejilla.
		vec2 g = VERTEX.xz;
		float r = length(g);
		float th = r / planet_radius;
		vec3 dv = r > 0.0001 ? (oc_t * g.x + oc_b * g.y) / r : oc_t;
		vec3 n0 = normalize(oc_centro * cos(th) + dv * sin(th));
		v_unit = n0;
		v_elev = pt_elevation(n0, terrain_seed, planet_radius);
		float rs = planet_radius + PT_MIN_HEIGHT + sea_level * pt_amplitud(planet_radius);
		vec3 wp0 = n0 * planet_radius;
		vec3 wpl0 = wp0 - mar_origen;
		float lento_v = mix(1.0, 0.12, clamp(lava_activity, 0.0, 1.0));
		float t_v = olas_tiempo * wave_speed * lento_v;
		float t_g = olas_tiempo * lento_v;
		float viento_v = 0.45 + 0.75 * smoothstep(0.25, 0.75,
			vnoise(mar_q(wpl0, 520.0) + vec3(t_v * 0.015, 0.0, 0.0)));
		// Las olas mueren en la orilla: sin esto el agua se meteria en la arena.
		float prof_v = max((sea_level - v_elev) * pt_amplitud(planet_radius), 0.0);
		float orilla_v = smoothstep(1.0, 45.0, prof_v);
		float rompe_v = mar_rompe(prof_v);
		for (int ri = 0; ri < 2; ri++) {
			if (ri >= remanso_n) {
				break;
			}
			float d_rem = distance(n0, remanso_c[ri]) * planet_radius;
			rompe_v *= mix(0.15, 1.0, smoothstep(remanso_r[ri], remanso_r[ri] + 70.0, d_rem));
		}
		vec3 desp_v = vec3(0.0);
		float h_v = 0.0;
		for (int i = 0; i < MAR_N; i++) {
			vec3 D;
			float lam;
			float a;
			mar_ola(i, D, lam, a);
			// Solo las olas que la rejilla puede representar.
			float wv = smoothstep(2.5 * oc_celda, 7.0 * oc_celda, lam);
			if (wv < 0.01 || a < 0.002) {
				continue;
			}
			float k = 6.2831853 / lam;
			float om = sqrt(9.81 * k);
			// El mar de fondo va sin alabear: son crestas largas y regulares.
			float warp = i < 8 ? (vnoise(mar_q(wpl0, lam * 0.55) + vec3(float(i) * 7.3, 1.7, 3.1)) - 0.5) * (5.5 - 0.5 * float(i)) : 0.0;
			float ph = dot(wpl0, D) * k + mar_fase0[i] - om * t_g + warp + float(i) * 1.9;
			vec3 dp = D - n0 * dot(D, n0);
			// Las rachas mueven la mar de viento, no la de fondo.
			float f = wv * (i < 8 ? min(viento_v, 1.0) : 1.0) * orilla_v * rompe_v;
			// Gerstner: el punto se mueve hacia la cresta.
			desp_v += dp * (wave_steepness * MAR_CHOP * a * f * cos(ph));
			h_v += a * f * sin(ph);
		}
		if (isnan(h_v) || isinf(h_v)) { h_v = 0.0; }
		if (isnan(desp_v.x) || isnan(desp_v.y) || isnan(desp_v.z)) { desp_v = vec3(0.0); }
		// La geometria lleva la altura completa de las olas: es lo que las hace
		// verse de verdad como Gerstner en vuelo bajo, en la aproximacion y
		// vistas a ras de agua (splash, orbita...). SOLO se atenua junto al
		// propio vertice bajo la camara -no por la altitud general del vuelo-,
		// porque si la camara esta a 1,8 m de ojos justo sobre una cresta de
		// 1,5 m, esa cresta la atraviesa. Lejos de la camara, aunque se este
		// caminando por la playa, la ola de al lado se ve entera.
		//
		// Pero NO se aplana: se RECORTA por debajo de los ojos. Aplanar del todo
		// dejaba un charco plano alrededor de quien nada, que sube y baja con la
		// ola de verdad (OlasMar.gd): se le veia flotando en el aire sobre el
		// charco, o hundido bajo el. Con el recorte, nadando (ojos sobre la ola)
		// la ola de al lado se ve entera, y en la playa (ojos bajos) sigue sin
		// atravesar la camara.
		vec3 wpos0 = (MODEL_MATRIX * vec4(n0 * rs, 1.0)).xyz;
		float d_cam = distance(wpos0, CAMERA_POSITION_WORLD);
		float cerca = 1.0 - smoothstep(2.5, 14.0, d_cam);
		float escala_m = max(length(MODEL_MATRIX[0].xyz), 0.0001);
		float h_cam = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz) / escala_m - rs;
		float h_ojos = mix(h_v, min(h_v, h_cam - 0.35), cerca * step(olas_sin_recorte, 0.5));
		float k_alt = oc_altura * (1.0 - cerca);
		float ld_v = length(desp_v);
		vec3 desp_c = ld_v > 0.0001 ? desp_v * (min(ld_v, 5.0) / ld_v) : vec3(0.0);
		// Y en la orilla la lamina se hunde unos cm bajo el nivel del mar: sobre una
		// playa casi plana, unos centimetros de mas se convierten en decenas de
		// metros de agua trepando por la arena vistos a ras de suelo.
		float hunde_v = 0.05 * (1.0 - orilla_v);
		VERTEX = n0 * (rs + h_ojos * oc_altura + oc_lift * orilla_v - hunde_v) + desp_c * k_alt;
		for (int ci = 0; ci < 4; ci++) {
			if (ci >= casco_n) {
				break;
			}
			vec3 dc = VERTEX - casco_p0[ci];
			vec3 cu = casco_u[ci];
			vec3 cf = casco_f[ci];
			vec3 cr = normalize(cross(cu, cf));
			// Distancia (m) al borde de la huella, una caja con esquinas redondas
			// de 3 m; negativa dentro.
			vec2 q = abs(vec2(dot(dc, cr), dot(dc, cf))) - casco_medio[ci] + 3.0;
			float borde = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 3.0;
			// Transicion larga: con olas de metros, un borde corto deja una pared de agua.
			float dentro = 1.0 - smoothstep(-2.0, 8.0, borde);
			// Cuanto sube el agua por encima de la flotacion (con 15 cm de margen):
			// se baja por la vertical del planeta, que es como se movio al subir.
			float sobra = dot(dc, cu) + 0.15;
			if (dentro > 0.0 && sobra > 0.0) {
				VERTEX -= n0 * (sobra * dentro / max(dot(n0, cu), 0.5));
			}
		}
		gn = n0;
	} else if (apply_displacement) {
		// Esfera lejana: pocos segmentos sobre un radio enorme, asi que cada vertice
		// tiene que llevar la altura ya suavizada a la celda que le toca -no la exacta-
		// o el relieve de alto contraste (un canon, sobre todo) se interpola en zigzag
		// entre vertices en vez de en una pendiente. mesh_cell_size es el tamaño real de
		// esa malla (TAU*radio/segmentos). El parche de aterrizaje no pasa por aqui: usa
		// siempre la version exacta, la misma que la colision del servidor.
		float bias = radius_bias;
		for (int i = 0; i < HOLLOW_MAX; i++) {
			if (i >= hollow_count) {
				break;
			}
			float d = distance(n, hollow_dirs[i]) * planet_radius;
			float w = 1.0 - smoothstep(hollow_r0, hollow_r1, d);
			bias = min(bias, radius_bias + hollow_depth * w);
		}
		VERTEX = n * (pt_surface_radius_lod(n, planet_radius, terrain_seed, sea_level, mesh_cell_size) + bias);
		gn = pt_surface_normal_lod(n, planet_radius, terrain_seed, normal_eps, sea_level, mesh_cell_size);
	} else {
		// El parche llega con normales calculadas en doble precision.
		gn = normalize(NORMAL);
		// Transicion del relieve al rehacerse (PlanetSurface, MORPH_S): CUSTOM0.x es
		// cuanto hay que mover el vertice para ponerlo donde se veia el suelo antes,
		// y .yzw la normal de alli (cero si no hay).
		if (morph < 1.0) {
			VERTEX += n * CUSTOM0.x * (1.0 - morph);
			if (dot(CUSTOM0.yzw, CUSTOM0.yzw) > 0.25) {
				gn = normalize(mix(normalize(CUSTOM0.yzw), gn, morph));
			}
		}
	}

	// Escalar invariante al espacio: el fragmento no necesita la normal
	// de objeto para saber si esta en una pared o en un llano.
	v_slope = oc_modo > 0.5 ? 0.0 : 1.0 - clamp(dot(gn, n), 0.0, 1.0);
	v_obj_normal = gn;
	v_geo = (length(VERTEX) - planet_radius - PT_MIN_HEIGHT) / pt_amplitud(planet_radius);

	NORMAL = gn;
}

void fragment() {
	vec3 n = normalize(v_unit);
	float latitude = abs(n.y);
	// Las rejillas de oceano son concentricas: cada una descarta su centro, donde
	// manda la mas fina. Antes eso se decidia DESPUES de evaluar el relieve del
	// pixel, asi que cerca de la camara cada pixel de agua lo pagaba hasta cuatro
	// veces (16/10/2026).
	if (oc_modo > 0.5 && oc_hueco_medio > 0.0
			&& dentro_rejilla(n, oc_hueco_centro, oc_hueco_t, oc_hueco_b, oc_hueco_medio)) {
		discard;
	}
	// La esfera lejana tampoco: bajo el parche se descarta (parche_medio), y eso
	// tambien iba despues del relieve.
	if (parche_medio > 0.0) {
		float cs0 = dot(n, parche_centro);
		if (cs0 > 0.0 && abs(dot(n, parche_t)) < parche_medio * cs0
				&& abs(dot(n, parche_b)) < parche_medio * cs0) {
			discard;
		}
	}

	// Elevacion por fragmento, no interpolada: con vertices a 340 u de
	// distancia la costa se dibujaba escalonada, a saltos de triangulo.
	//
	// El detalle fino se atenua con la distancia: desde orbita, un
	// accidente de 170 u no llega a un pixel y produce moire. La media
	// se conserva, asi que la costa no se mueve.
	// fwidth se evalua por bloques de 2x2 pixeles. Usarlo aqui hacia
	// que el nivel de detalle saltase de bloque en bloque y, cruzando
	// los smoothstep de bioma, aparecia un tramado regular. La
	// distancia al fragmento es continua y no tiene ese problema.
	float px_size = length(VERTEX) * pixel_scale;
	float celda_malla = mesh_cell_size;
	if (parche_k > 0.001 && cerca_medio > 0.0) {
		float cs_p = dot(n, cerca_centro);
		if (cs_p > 0.0) {
			vec2 x_p = vec2(dot(n, cerca_t), dot(n, cerca_b)) / (cs_p * cerca_medio);
			if (max(abs(x_p.x), abs(x_p.y)) <= 1.0) {
				vec2 y_p = x_p * sinh(parche_k);
				vec2 s_p = log(y_p + sqrt(y_p * y_p + 1.0)) / parche_k;
				vec2 dg = parche_k * cosh(parche_k * s_p) / sinh(parche_k);
				celda_malla = mesh_cell_size * max(dg.x, dg.y);
			}
		}
	} else if (celda_cerca > 0.0 && cerca_medio > 0.0) {
		float cs_cerca = dot(n, cerca_centro);
		if (cs_cerca > 0.0) {
			float d_cerca = length(vec2(dot(n, cerca_t), dot(n, cerca_b))) / (cs_cerca * cerca_medio);
			celda_malla = mix(celda_cerca, mesh_cell_size, smoothstep(0.34, 0.66, d_cerca));
		}
	}
	if (borde_celda_esfera > 0.0 && cerca_medio > 0.0) {
		float cs_b = dot(n, cerca_centro);
		if (cs_b > 0.0) {
			float x_b = max(abs(dot(n, cerca_t)), abs(dot(n, cerca_b))) / (cs_b * cerca_medio);
			celda_malla = mix(celda_malla, max(celda_malla, borde_celda_esfera),
				smoothstep(borde_desde, borde_hasta, x_b));
		}
	}
	float lod_size = max(px_size, celda_malla);
	// Rejilla de oceano lejos de la costa: el vertice ya dice que hay fondo de sobra
	// (mas hondo que lo que puede subir el relieve en una celda, a 2,4 m/m como mucho
	// desde la v7) y no hace falta evaluar el relieve en cada pixel de agua: costaba
	// buena parte de los 12,6 ms de GPU del oceano (16/10/2026). OCEANO_EXACTO en el
	// material lo desactiva.
	float elev;
	if (oc_modo > 0.5 && !oceano_exacto
			&& (sea_level - v_elev) * pt_amplitud(planet_radius) > 20.0 + 3.0 * oc_celda) {
		elev = v_elev;
	} else {
		elev = pt_elevation_lod(n, terrain_seed, lod_size, planet_radius);
	}
	// Lo que la malla dibuja por ENCIMA del mar es tierra, diga lo que diga la costa
	// exacta. La malla esta recortada al nivel del mar, asi que en la orilla sube en
	// triangulos desde la lamina; pintandolos de agua (o descartandolos) segun la
	// costa exacta salian dientes blancos de una celda a lo largo de toda la orilla
	// (16/10/2026). SIN_COSTA_MALLA en el material lo devuelve a lo de antes.
	if (oc_modo < 0.5 && !sin_costa_malla) {
		if (parche_fondo) {
			// Nunca por debajo de la malla dibujada: continuo con la tierra (una cota
			// fija aqui dejaba bloques oscuros escalonados en la arena de la orilla).
			elev = max(elev, v_geo);
		} else {
			float sobre_mar = 0.3 / pt_amplitud(planet_radius);
			if (v_geo > sea_level + sobre_mar) {
				elev = max(elev, sea_level + sobre_mar);
			}
		}
	}
	float slope = clamp(v_slope * 3.2, 0.0, 1.0);

	// Reparto entre la malla de oceano y el parche: la malla pinta el agua
	// (y solo el agua) donde no la cubre una rejilla mas fina; el parche
	// deja de pintar agua bajo las rejillas.
	bool hay_hueco = oc_hueco_medio > 0.0
		&& dentro_rejilla(n, oc_hueco_centro, oc_hueco_t, oc_hueco_b, oc_hueco_medio);
	bool es_agua_aqui = elev <= sea_level;
	bool descarta = false;
	if (oc_modo > 0.5) {
		descarta = !es_agua_aqui || hay_hueco;
	} else {
		// El parche solo cede el agua HONDA. En la orilla (menos de 0,6 m de
		// fondo) sigue pintando la suya: la rejilla y el parche clasifican
		// tierra/agua desde puntos distintos del mismo rayo, y si los dos
		// descartan en la franja de dudas queda un hueco por el que se ve
		// la esfera lejana (una raya azul marino a lo largo de la costa).
		// Ahi las dos capas pintan el mismo agua a la misma cota.
		float fondo_m = (sea_level - elev) * pt_amplitud(planet_radius);
		descarta = es_agua_aqui && hay_hueco && fondo_m > 0.6;
	}
	if (parche_medio > 0.0) {
		float cs = dot(n, parche_centro);
		if (cs > 0.0 && abs(dot(n, parche_t)) < parche_medio * cs
				&& abs(dot(n, parche_b)) < parche_medio * cs) {
			descarta = true;
		}
	}
	if (descarta) {
		discard;
	}

	// grain_scale llega en repeticiones por radian; se convierte a tamaño
	// de rasgo para poder acotarlo igual que los demas.
	// Posicion aproximada en superficie, en unidades de mundo: permite
	// fijar el detalle en metros en vez de en el dominio de la esfera.
	vec3 wp = n * planet_radius;

	// Centro del planeta: es la traslacion del modelo tanto para la
	// esfera lejana como para el parche, que son hijos del mismo nodo.
	vec3 planet_centre = MODEL_MATRIX[3].xyz;
	float cam_alt = length(CAMERA_POSITION_WORLD - planet_centre) - planet_radius;
	// Direccion hacia la camara y su angulo con la vertical local.
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - (planet_centre + wp));
	float n_dot_v = clamp(dot(view_dir, n), 0.0, 1.0);
	// Cara al sol: la usan el agua, el terminador, la bruma y la sombra
	// de las nubes.
	vec3 to_sun_local = -normalize(sun_direction);
	float sun_face = dot(n, to_sun_local);

	// grain_scale llega en repeticiones por radian; se pasa a tamaño de
	// rasgo para poder atenuarlo como los demas.
	float grain_size = planet_radius / max(grain_scale, 1.0);
	float grain = mix(FBM3_MEAN, fbm3(wp / grain_size + terrain_seed),
		peso_seguro(grain_size, px_size));
	float mottle = (grain - 0.5) * detail_strength;

	// --- Detalle de superficie ---
	//
	// Antes se apagaba por completo pasado detail_fade (45 unidades por
	// celda), asi que en aproximacion -donde la celda del parche mide
	// ~54- el suelo quedaba liso y se leia como una acuarela. Ahora el
	// tamaño del rasgo se ata al de la celda: siempre queda algo por
	// debajo de lo que la geometria representa y por encima de un pixel,
	// de modo que hay textura a cualquier altura sin producir centelleo.
	// Este detalle vive SOLO en la normal y en el color: no desplaza un
	// solo vertice, asi que no tiene que coincidir con la malla. Su
	// criterio no es el tamaño de celda sino el de PIXEL. Atarlo a la
	// celda -como hice primero- pinta en aproximacion rasgos de 38
	// unidades cuyas octavas finas caen por debajo del pixel, y el
	// resultado no es textura sino moteado.
	// Tamaño FIJO en el mundo. Lo que varia con la distancia es solo la
	// intensidad: un bache de 9 unidades es textura de terreno cuando
	// ocupa 26 pixeles y es grano cuando ocupa 10.
	float det_size = detail_size;
	float det_freq = 1.0 / det_size;
	float det_weight = smoothstep(7.0, 22.0, det_size / max(px_size, 0.0001));
	// El moteado de gran escala si depende de la malla.
	float close = clamp(1.0 - lod_size / detail_fade, 0.0, 1.0);

	// Base tangente para el gradiente del relieve fino.
	vec3 up_ref = abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 tan_t = normalize(cross(up_ref, n));
	vec3 tan_b = cross(n, tan_t);

	// La normal se saca de UNA sola octava, no de un fbm.
	//
	// El gradiente va por diferencias finitas con un paso del orden del
	// rasgo pedido. Si el ruido tiene ademas octavas mas finas que ese
	// paso, la pendiente que sale es erratica y la superficie se cubre
	// de un "pelaje" direccional en vez de textura. Con una octava, el
	// rasgo mas fino y el paso coinciden por construccion.
	float e = det_size * 0.4;
	float h0 = vnoise(wp * det_freq);
	float ht = vnoise((wp + tan_t * e) * det_freq);
	float hb = vnoise((wp + tan_b * e) * det_freq);
	// El color si puede llevar mas octavas: no lo amplifica la luz.
	// Una sola octava tambien para el color: con tres, la mas fina cae en
	// un par de pixeles y produce punteado.
	float micro = h0;

	// Gradiente en el plano tangente -> inclinacion de la normal.
	vec3 obj_normal = normalize(v_obj_normal);
	vec3 bump = (ht - h0) * tan_t + (hb - h0) * tan_b;
	float bump_len = length(bump);
	if (bump_len > 1.2) {
		bump *= 1.2 / bump_len;
	}
	// Verificado con una prueba dedicada (client/tests/_debug_mancha.gd): en un
	// fragmento donde la normal GEOMETRICA ya esta cerca del filo del
	// autosombreado -pasa en cualquier planeta con relieve fino, mas facil de
	// ver en el cañón por su paleta de mas contraste-, el multiplicador
	// original (hasta strength*det_weight*2.5 = hasta 2.25 con los valores por
	// defecto) es tan grande que CUALQUIER perturbacion no nula basta para
	// voltear esa normal a sombra total: ni limitar su longitud a 0.85 ni
	// apagarla por pendiente evito la mancha, solo ponerla A CERO la quito.
	// La cura de verdad es no dejar que la textura, por si sola, pueda mandar
	// una normal de sol a sombra: se reduce el multiplicador entero (2.5 a
	// 0.35), que para terreno llano sigue dando grano visible pero ya no
	// alcanza para invertir una normal por muy al filo que este.
	vec3 desvio_grano = bump * detail_normal_strength * det_weight * 0.35;
	float desvio_grano_len = length(desvio_grano);
	if (desvio_grano_len > 0.35) {
		desvio_grano *= 0.35 / desvio_grano_len;
	}
	obj_normal = normalize(obj_normal - desvio_grano);

	// Ruido de escala media que rompe los bordes de bioma. Sin el, las
	// franjas de color son degradados suaves y nada queda delimitado.
	float edge_break = (mix(FBM3_MEAN, fbm3(wp / 29.0 + 19.0), peso_seguro(29.0, px_size)) - 0.5);

	// Profundidad relativa: 0 en la orilla, 1 en fosa abisal.
	float depth = clamp((sea_level - elev) / max(sea_level, 0.001), 0.0, 1.0);
	bool is_water = elev <= sea_level;

	// --- Tierra firme ---
	//
	// Los biomas se deciden por altura sobre el mar EN UNIDADES DE
	// MUNDO, no por una fraccion del rango de elevacion: asi los
	// umbrales significan algo fisico y no hay que retocarlos cada vez
	// que cambia la normalizacion de la funcion de terreno.
	float alt = (elev - sea_level) * pt_amplitud(planet_radius) * bioma_escala;

	// El borde se desplaza con ruido: una transicion recta en altura se
	// lee como degradado, una irregular se lee como frontera.
	float wobble = edge_break * 30.0;

	// --- Clima por latitud ---
	// Un cinturon arido a media latitud, como el de los desiertos
	// reales, roto con ruido para que no sea una banda de libro.
	float arid = smoothstep(0.16, 0.38, latitude) * (1.0 - smoothstep(0.40, 0.62, latitude));
	arid = clamp(arid * 1.35 + (mix(FBM3_MEAN, fbm3(wp / 83.0 + 7.0), peso_seguro(83.0, px_size)) - 0.5) * 0.9, 0.0, 1.0);
	// Hacia los polos la vegetacion cede a la tundra.
	float tundra = smoothstep(0.58, 0.82, latitude);

	// Suelo a nivel del mar segun clima.
	vec3 base = mix(lowland_color, desert_color, arid);
	base = mix(base, steppe_color, tundra);

	// La altura reseca: por encima de la linea de arbolado, estepa.
	base = mix(base, steppe_color, smoothstep(40.0, 95.0, alt + wobble));

	// --- Humedad: prado, pasto seco y bosque ---
	//
	// Lo que hace que unas colinas se lean como paisaje y no como una
	// lamina verde: el pasto se DORA en las laderas al sol y se mantiene
	// verde en las umbrias y en el fondo de los valles, y el bosque crece
	// en manchas oscuras donde hay mas agua. Visto de lejos, esas manchas
	// son lo que da escala.
	//
	// La mascara (mascara_humedad) solo usa vnoise sobre la posicion y
	// la solana, a proposito: es reproducible en GDScript para sembrar los
	// arboles de verdad justo encima de las manchas que se ven de lejos.
	float bosque_peso = 0.0;
	float templado = (1.0 - arid) * (1.0 - tundra) * flora;
	if (templado > 0.001) {
		// Solana: la ladera mira al sol mas que el suelo llano de al lado.
		vec3 n_geo = normalize(v_obj_normal);
		float solana = clamp((dot(n_geo, to_sun_local) - dot(n, to_sun_local)) * 3.0, -1.0, 1.0);
		// Coordenadas alabeadas: sin esto las manchas eran circulos lisos,
		// como charcos, en vez de bosques de borde irregular.
		vec3 q = wp / 150.0 + (vec3(vnoise(wp / 70.0 + 3.1), vnoise(wp / 70.0 + 17.9),
			vnoise(wp / 70.0 + 41.3)) - 0.5) * 1.4;
		float mancha = mix(0.5, vnoise(q + vec3(53.1, 11.7, 29.3)), peso_seguro(150.0, px_size)) * 0.60
			+ mix(0.5, vnoise(wp / 47.0 + vec3(17.3, 71.9, 5.1)), peso_seguro(47.0, px_size)) * 0.28
			+ mix(0.5, vnoise(wp / 13.0 + vec3(7.7, 2.3, 61.1)), peso_seguro(13.0, px_size)) * 0.12;
		float humedad = mancha - solana * 0.30
			+ (1.0 - smoothstep(8.0, 80.0, alt)) * 0.12
			- smoothstep(40.0, 110.0, alt) * 0.10;
		// Pasto: prado verde donde hay agua, dorado donde no. El borde se
		// rompe con el mismo ruido de siempre para que no sea una curva de
		// nivel.
		float seco = smoothstep(0.56, 0.40, humedad + edge_break * 0.10);
		vec3 pasto = mix(lowland_color, steppe_color, seco);
		// Calvas de tierra entre el pasto seco: solo de cerca (de lejos se
		// funden en la media), y solo donde el pasto esta dorado.
		float calva = smoothstep(0.60, 0.74, mix(0.5, vnoise(wp / 3.6 + vec3(21.0, 4.0, 9.0)),
			peso_seguro(3.6, px_size))) * seco;
		pasto = mix(pasto, shore_color * vec3(0.74, 0.64, 0.55), calva * 0.85);
		// Bosque: lo mas humedo, ni en pendientes fuertes ni en la orilla
		// ni por encima de la linea de arbolado.
		float bosque = smoothstep(0.600, 0.650, humedad)
			* (1.0 - smoothstep(0.30, 0.55, slope))
			* (1.0 - smoothstep(95.0, 125.0, alt + wobble))
			* smoothstep(2.0, 8.0, alt);
		// Copas: grumos oscuros y claros del tamaño de un arbol, solo de
		// cerca (de lejos se funden en la media y no centellean).
		float copas = mix(0.5, vnoise(wp / 4.0 + vec3(3.7, 9.1, 1.3)), peso_seguro(4.0, px_size)) * 0.6
			+ mix(0.5, vnoise(wp / 9.0 + vec3(8.3, 1.9, 4.4)), peso_seguro(9.0, px_size)) * 0.4;
		// Las copas no son un verde uniforme: unas mas amarillentas, otras
		// casi negras en el hueco entre arboles.
		vec3 bosque_col = mix(forest_color * 0.45, forest_color * vec3(1.55, 1.45, 1.1), copas);
		base = mix(base, mix(pasto, bosque_col, bosque), templado);
		bosque_peso = bosque * templado;
	}

	// --- Biomas extra (BiomasExtra.gd) ---
	// Sustituyen el suelo de tierra baja de su comarca. La roca de las
	// cumbres, la nieve de altura y la orilla se siguen aplicando despues,
	// asi que una sierra sigue siendo una sierra en cualquier comarca.
	float bx_charca = 0.0;
	vec3 bx_charca_col = vec3(0.0);
	// Peso de las comarcas en dunas, y su sombra (A/B de su suelo).
	float bx_dunas = 0.0;
	vec3 bx_sombra = vec3(1.0);
	float bx_duna = 0.5;
	float bx_sin_playa = 0.0;
	float bx_tapa = 0.0;
	float bx_lava = 0.0;
	vec3 bx_brillo = vec3(0.0);
	float bx_manchas = 0.5;
	if (biomas_extra > 0.5) {
		vec3 bx_a;
		vec3 bx_b;
		bx_pesos(n, terrain_seed, bx_a, bx_b);
		float bx_total = bx_a.x + bx_a.y + bx_a.z + bx_b.x + bx_b.y + bx_b.z;
		if (bx_total > 0.001) {
			float manchas = mix(0.5, vnoise(wp / 38.0 + vec3(4.1, 9.3, 2.7)), peso_seguro(38.0, px_size)) * 0.65
				+ mix(0.5, vnoise(wp / 7.0 + vec3(1.3, 5.5, 8.8)), peso_seguro(7.0, px_size)) * 0.35;
			bx_manchas = manchas;
			// Dunas: ondas largas; la cara en sombra, del color A. Las ondas
			// solo de cerca, o de lejos centellean.
			float duna = mix(0.5, sin(dot(wp, vec3(0.071, 0.013, 0.052)) + manchas * 6.0) * 0.5 + 0.5,
				peso_seguro(70.0, px_size));
			bx_duna = duna;
			// Bandas: franjas por altura, torcidas por la mancha (estratos de cañon).
			float bandas = smoothstep(0.30, 0.70, fract(alt * 0.045 + manchas * 0.9));
			vec3 cx = vec3(0.0);
			vec3 sombra = vec3(0.0);
			for (int k = 0; k < 6; k++) {
				float w = bx_peso(bx_a, bx_b, k);
				if (w < 0.0005) {
					continue;
				}
				vec4 md = bx_modo[k];
				int modo = int(md.z + 0.5);
				float t;
				if (modo == 0) {
					t = smoothstep(md.x, md.y, manchas);
				} else if (modo == 1) {
					t = clamp((manchas - md.x) / max(md.y - md.x, 0.001), 0.0, 1.0);
				} else if (modo == 2) {
					t = duna;
					bx_dunas += w;
					sombra += clamp(bx_suelo_a[k] / max(bx_suelo_b[k], vec3(0.001)), vec3(0.3), vec3(1.0)) * w;
				} else {
					t = bandas;
				}
				cx += mix(bx_suelo_a[k], bx_suelo_b[k], t) * w;
				int bits = int(md.w + 0.5);
				if ((bits & 1) != 0) {
					bx_sin_playa += w;
				}
				if ((bits & 2) != 0) {
					bx_tapa += w;
				}
				// La cantidad decide cuanto suelo cubren: 0,85 (el pantano)
				// da las charcas de siempre; menos, menos y mas pequeñas.
				float a_ch = bx_charcas[k].a;
				float m_ch = a_ch > 0.0 ? smoothstep(0.62 - 0.15 * a_ch, 0.70 - 0.15 * a_ch, manchas) : 0.0;
				bx_charca += w * m_ch;
				bx_charca_col += bx_charcas[k].rgb * w * m_ch;
				bx_lava += w * bx_emis[k].a;
				bx_brillo += bx_emis[k].rgb * w;
			}
			if (bx_dunas > 0.0005) {
				bx_sombra = sombra / bx_dunas;
			}
			if (bx_charca > 0.0005) {
				bx_charca_col /= bx_charca;
			}
			base = mix(base, cx / bx_total, bx_total);
			bosque_peso *= 1.0 - bx_total;
			// Charcas: en lo llano, en manchas, y no en las cumbres (los
			// geiseres y el azufre tienen las suyas a media ladera).
			bx_charca *= (1.0 - smoothstep(0.10, 0.25, slope)) * (1.0 - smoothstep(90.0, 120.0, alt));
		}
	}

	vec3 col = base;

	// Franja litoral estrecha. Antes abarcaba cientos de metros de
	// ladera y el planeta parecia orlado de arena.
	// En el pantano (y las comarcas sin playa) el suelo llega hasta el agua.
	col = mix(shore_color, col, max(smoothstep(1.5, 9.0, alt + wobble * 0.25), bx_sin_playa));
	// Arena mojada: mas oscura pegada al agua, que se seca con la altura.
	col *= mix(0.68, 1.0, smoothstep(0.0, 1.1, alt));

	// Roca desnuda en cotas altas.
	col = mix(col, rock_color, smoothstep(105.0, 165.0, alt + wobble));

	// Pedregal y afloramientos en manchas, no en franjas.
	float scree = smoothstep(0.55, 0.78,
		mix(FBM3_MEAN, fbm3(wp / 11.0 + 41.0), peso_seguro(11.0, px_size)));
	col = mix(col, cliff_color, scree * 0.45 * close);

	// Roca desnuda en las paredes: ni la nieve ni la arena se agarran.
	// La pendiente manda sobre la altura, que es lo que separa un
	// acantilado de una meseta a la misma cota.
	// En los mundos con vegetacion el pasto aguanta laderas bastante mas
	// empinadas antes de dejar ver la roca: con 0.10 cualquier colina salia
	// gris, y las colinas doradas de un paisaje templado desaparecian.
	float roca_desde = mix(0.10, 0.30, flora);
	col = mix(col, cliff_color, smoothstep(roca_desde, 0.70, slope) * 0.85);

	// Casquetes y cumbres. El moteado entra dentro del smoothstep para
	// que el borde de la nieve sea irregular y no un recorte limpio.
	// La cota de nieve baja con la latitud: en el ecuador solo nieva en
	// las cumbres, cerca del polo nieva al nivel del mar.
	float snow_alt = mix(210.0, -20.0, smoothstep(snow_line - 0.45, snow_line + 0.18, latitude));
	float snow = smoothstep(snow_alt, snow_alt + 45.0, alt + wobble + mottle * 30.0);
	snow *= 1.0 - smoothstep(0.25, 0.75, slope);
	// Comarcas que son su propio hielo (hielo azul, geiseres): la nieve no las tapa.
	snow *= 1.0 - bx_tapa;
	col = mix(col, ice_color, snow);
	// Las dunas de la aurora se leen por su sombra: el seno de cada ola,
	// azul verdoso. Va DESPUES de la nieve, que a esa latitud lo cubre todo
	// y dejaba un blanco liso sin un solo rasgo.
	col *= mix(vec3(1.0), mix(bx_sombra, vec3(1.0), bx_duna), bx_dunas * snow);

	col *= 1.0 + mottle * 0.24;

	// --- Textura fina, de cerca ---
	// De pie, el suelo a pocos metros era un color liso, como de plastico:
	// el detalle mas fino que tenia era de 9 m. Dos octavas de palmo y de
	// metro que solo existen donde se ven (peso_seguro): de lejos no hay
	// centelleo, de cerca el suelo tiene grano, matas y claros.
	float grano_f = mix(0.5, vnoise(wp / 0.8 + vec3(3.3, 7.1, 1.9)), peso_seguro(0.8, px_size)) * 0.45
		+ mix(0.5, vnoise(wp / 2.4 + vec3(11.1, 2.2, 5.5)), peso_seguro(2.4, px_size)) * 0.55;
	// El ruido casi nunca sale de 0.3-0.7: la amplitud tiene que ser
	// generosa para que se lea (con 0.38 no se notaba).
	col *= 1.0 + (grano_f - 0.5) * 0.85 * (1.0 - snow * 0.7);

	float rough = clamp(mix(0.94, 0.74, snow) + mottle * 0.12 + bosque_peso * 0.1, 0.2, 1.0);
	float spec = mix(0.12, 0.20, snow);
	// Agua quieta del pantano: oscura, lisa y con brillo.
	col = mix(col, bx_charca_col, bx_charca * 0.85);
	rough = mix(rough, 0.12, bx_charca);
	spec = mix(spec, 0.5, bx_charca);

	// --- Caminos ---
	// Rodadas de tierra, grava o roca alisada; donde nieva, nieve pisada. De lejos la pista no
	// baja de un pixel de ancho (se aclara su peso) para que la red se lea desde el aire.
	if (camino_n > 0 && !is_water) {
		float mejor = 1e9;
		int ib = -1;
		float tb = 0.0;
		for (int gi = 0; gi < camino_grupos; gi++) {
			if (dot(n, camino_grupo[gi].xyz) < camino_grupo[gi].w) continue;
			int i0 = gi * CAMINO_POR_GRUPO;
			int i1 = min(i0 + CAMINO_POR_GRUPO, camino_n);
			for (int i = i0; i < i1; i++) {
				vec3 ca = camino_a[i].xyz;
				vec3 cab = camino_b[i].xyz - ca;
				float l2 = dot(cab, cab);
				float t = l2 > 0.0 ? clamp(dot(n - ca, cab) / l2, 0.0, 1.0) : 0.0;
				vec3 q = n - (ca + cab * t);
				float d2 = dot(q, q);
				if (d2 < mejor) { mejor = d2; ib = i; tb = t; }
			}
		}
		if (ib >= 0) {
			float medio = camino_a[ib].w;
			float firme = camino_b[ib].w;
			vec3 ca = camino_a[ib].xyz;
			vec3 cab = camino_b[ib].xyz - ca;
			vec3 q = n - (ca + cab * tb);
			vec3 lado = normalize(cross(ca, cab));
			float lat = dot(q, lado) * planet_radius;
			float dist = sqrt(mejor) * planet_radius;
			float ancho = max(medio, px_size * 1.1);
			float borde = (vnoise(wp / 2.3 + vec3(5.1, 1.7, 9.3)) - 0.5) * 1.6 * peso_seguro(2.3, px_size);
			float cm = 1.0 - smoothstep(ancho * 0.82, ancho * 1.05 + px_size * 0.5, dist + borde * 0.6);
			cm *= clamp(medio / ancho * 1.4, 0.35, 1.0);
			// El arcen: la hierba pisada y seca a los lados (mas ancho que la pista, suave).
			float arcen = (1.0 - smoothstep(medio * 1.0, medio * 2.1, dist + borde)) * (1.0 - snow) * peso_seguro(3.0, px_size);
			col = mix(col, mix(col, vec3(0.42, 0.37, 0.24), 0.45) * 0.95, arcen * 0.8);
			if (cm > 0.001) {
				vec3 c_tierra = mix(col, vec3(0.30, 0.23, 0.15), 0.82);
				vec3 c_grava = mix(col, vec3(0.55, 0.52, 0.47), 0.8);
				vec3 c_roca = mix(col, vec3(0.19, 0.18, 0.18), 0.7);
				vec3 cf = firme < 0.5 ? c_tierra : (firme < 1.5 ? c_grava : (firme < 2.5 ? c_tierra : c_roca));
				// Nieve pisada y algo sucia donde nieva (sea cual sea el firme).
				vec3 pisada = mix(ice_color, vec3(0.60, 0.65, 0.72), 0.55);
				cf = mix(cf, pisada, snow);
				// Las rodadas: dos surcos a medio semiancho del eje y la cresta de en medio mas clara.
				float la = abs(lat);
				float fino = peso_seguro(0.7, px_size);
				float fino_r = peso_seguro(0.5, px_size * 0.35);
				float surco = exp(-pow((la - medio * 0.47) / 0.5, 2.0)) * fino_r;
				// Hierba que sobrevive en el lomo de en medio (no en la nieve ni en la grava).
				float cresta = exp(-pow(la / 0.6, 2.0)) * fino_r;
				float grano_c = mix(0.5, vnoise(wp / 0.35 + vec3(2.2, 8.4, 4.1)), fino);
				float charcos = smoothstep(0.62, 0.72, vnoise(wp / 3.1 + vec3(7.7, 1.3, 2.9))) * surco * (1.0 - snow);
				cf *= (1.0 - surco * mix(0.42, 0.3, snow)) * (0.9 + grano_c * 0.2);
				cf = mix(cf, mix(cf, col, 0.55), cresta * (firme < 0.5 ? 0.7 : 0.15) * (1.0 - snow));
				cf = mix(cf, cf * 0.55, charcos);
				col = mix(col, cf, cm);
				rough = mix(rough, mix(mix(0.95, 0.25, charcos), 0.8, snow), cm);
				spec = mix(spec, mix(0.1, 0.22, snow), cm);
			}
		}
	}
	vec3 emis = vec3(0.0);

	// --- Vulcanismo: lava en las fracturas de las cuencas ---
	float veins = smoothstep(0.50, 0.74, fbm3(n * 46.0 + terrain_seed * 2.0));
	// Las cuencas son las cotas mas bajas de TIERRA FIRME.
	//
	// La ultima parte importa: bajo el agua la altura sobre el mar es
	// negativa, asi que basin valia 1 en todo el oceano y estas vetas se
	// pintaban tambien sobre el mar de lava, sumando su emision a la que
	// ese mar ya tiene. El resultado era un rosa lavado que tapaba por
	// completo la estructura de placas y grietas.
	float basin = smoothstep(30.0, 2.0, alt) * (is_water ? 0.0 : 1.0);
	float lava = basin * veins * lava_activity * (1.0 - snow);
	// Campos de lava de una comarca: vetas a cualquier cota de tierra firme.
	lava = max(lava, veins * bx_lava * (1.0 - snow) * (is_water ? 0.0 : 1.0));
	float pulse = 0.75 + 0.25 * sin(TIME * 1.7 + elev * 40.0);
	col = mix(col, lava_color, lava);
	emis += lava_color * lava * 2.4 * pulse;
	// Brillo propio de las comarcas (cristales, selva luminosa): en sus
	// manchas y de noche, que de dia se lo come el sol.
	emis += bx_brillo * smoothstep(0.60, 0.68, bx_manchas) * smoothstep(0.10, -0.16, sun_face) * 1.1
		* (1.0 - snow) * (is_water ? 0.0 : 1.0);

	// --- Oceano ---
	if (is_water) {
		// Banquisa en las latitudes altas.
		float sea_ice = smoothstep(0.80, 0.90, latitude + mottle * 0.10);

		// Color por PROFUNDIDAD EN METROS, no por fraccion de la del mar:
		// lo que se ve desde la orilla depende de cuantos metros de agua hay
		// sobre la arena. Tres tramos: el primer metro deja ver la arena
		// mojada; hasta una docena de metros, turquesa; mas alla, el azul
		// del mar abierto.
		float prof_m = max((sea_level - elev) * pt_amplitud(planet_radius), 0.0);
		vec3 water = mix(shallow_water_color, deep_water_color, smoothstep(14.0, 70.0, prof_m));
		water = mix(turquoise_color, water, smoothstep(2.0, 16.0, prof_m + edge_break * 3.0));
		vec3 arena_mojada = shore_color * vec3(0.78, 0.86, 0.84);
		water = mix(mix(arena_mojada, turquoise_color, 0.45), water, smoothstep(0.0, 2.2, prof_m));

		// --- Oleaje ---
		//
		// Ahora perturba la NORMAL, no solo el color: es lo que hace que
		// los brillos del sol se muevan con las olas en vez de quedarse
		// pegados a una lamina lisa.
		//
		// Los liquidos lentos -la lava- usan el mismo campo a otro ritmo.
		float ritmo = wave_speed * mix(1.0, 0.12, clamp(lava_activity, 0.0, 1.0));
		float t_ola = olas_tiempo * ritmo;

		// Seis trenes de olas (ver OLAS). Cada uno es una onda que viaja con
		// la velocidad de las olas de aguas profundas -las largas corren mas-,
		// con la fase alabeada por un ruido para que no sean rayas paralelas.
		// La pendiente sale ANALITICA de la derivada de la onda: sin
		// diferencias finitas, sin pelaje, y el detalle fino se apaga por
		// pixel (peso_seguro) sin mover la costa.
		vec3 desliz_b = vec3(-t_ola * 3.1, t_ola * 0.8, t_ola * 2.3);
		// Rachas de viento: parches en calma y parches picados.
		vec3 wpl = wp - mar_origen;
		float viento = 0.45 + 0.75 * smoothstep(0.25, 0.75,
			vnoise(mar_q(wpl, 520.0) + vec3(t_ola * 0.015, 0.0, 0.0)));

		// --- Ondas de Gerstner (GPU Gems 1, cap. 1) ---
		// Cada punto de la superficie se desplaza en horizontal hacia la
		// cresta: crestas afiladas y valles anchos. Aqui no se mueve ningun
		// vertice -la colision es del servidor-, asi que se hace al reves:
		// se busca de que punto de reposo viene el que se esta dibujando
		// (una iteracion de punto fijo, wp2 = wp - desplazamiento) y se
		// evalua la normal ANALITICA alli. El efecto es el mismo: las
		// crestas se comprimen y se afilan.
		//   Q = q / (w * A * N)        (q = wave_steepness, N = numero de olas)
		//   normal = (-sum D w A cos,  1 - sum Q w A sin,  ...)
		// Si sum(Q w A) > 1 la cresta haria un bucle; con q <= 1 no puede.
		// Las olas, a la velocidad real (OlasMar.gd); t_ola sigue llevando las
		// rachas y la espuma de la orilla.
		float t_g = olas_tiempo * mix(1.0, 0.12, clamp(lava_activity, 0.0, 1.0));
		// Cuanto viento hay: espuma de cresta, rizado y aspereza salen de aqui.
		float blanco = smoothstep(4.5, 15.0, mar_viento);
		float temporal = smoothstep(14.0, 22.0, mar_viento);
		float rompe_f = mar_rompe(prof_m);
		vec3 desp = vec3(0.0);
		for (int i = 0; i < MAR_N; i++) {
			vec3 D;
			float lam;
			float a;
			mar_ola(i, D, lam, a);
			a *= rompe_f;
			float wt = peso_seguro(lam, px_size) * (i < 8 ? viento : 1.0);
			if (wt < 0.002 || a < 0.002) {
				continue;
			}
			float k = 6.2831853 / lam;
			float om = sqrt(9.81 * k);
			float warp = i < 8 ? (vnoise(mar_q(wpl, lam * 0.55) + vec3(float(i) * 7.3, 1.7, 3.1)) - 0.5) * (5.5 - 0.5 * float(i)) : 0.0;
			float ph0 = dot(wpl, D) * k + mar_fase0[i] - om * t_g + warp + float(i) * 1.9;
			vec3 dp = D - n * dot(D, n);
			desp += dp * (wave_steepness * MAR_CHOP * a * wt * cos(ph0));
		}
		vec3 wp2 = wp - desp;
		vec3 wpl2 = wpl - desp;

		float h_ola = 0.0;
		float h_tot = 0.0001;
		float jac = 0.0;          // sum(Q w A sin): >0 en las crestas
		vec3 desvio_ola = vec3(0.0);
		for (int i = 0; i < MAR_N; i++) {
			vec3 D;
			float lam;
			float a;
			mar_ola(i, D, lam, a);
			a *= rompe_f;
			float w = peso_seguro(lam, px_size);
			h_tot += a;
			if (w < 0.002 || a < 0.002) {
				h_ola += a * 0.466;
				continue;
			}
			float wt = w * (i < 8 ? viento : 1.0);
			float k = 6.2831853 / lam;
			float om = sqrt(9.81 * k);
			float warp = i < 8 ? (vnoise(mar_q(wpl, lam * 0.55) + vec3(float(i) * 7.3, 1.7, 3.1)) - 0.5) * (5.5 - 0.5 * float(i)) : 0.0;
			float ph = dot(wpl2, D) * k + mar_fase0[i] - om * t_g + warp + float(i) * 1.9;
			float sn = sin(ph);
			vec3 dp = D - n * dot(D, n);
			desvio_ola += dp * (a * wt * k * cos(ph));
			jac += wave_steepness * MAR_CHOP * k * a * wt * sn;
			float pk = exp(sn - 1.0);
			h_ola += (0.466 + (pk - 0.466) * wt) * a;
		}
		h_ola = clamp(h_ola / h_tot, 0.0, 1.0);

		// El hielo no ondea.
		float liquido = 1.0 - sea_ice;
		// Tope de seguridad: por muy picado que este el mar, la normal no
		// puede llegar a apuntar al lado contrario.
		vec3 desvio = desvio_ola * wave_strength * liquido;
		float d_len = length(desvio);
		// Saturacion SUAVE (tanh), no un recorte duro: un tope lineal hace que
		// todos los fragmentos por encima del limite caigan en el MISMO valor,
		// y con las olas mas altas eso se ve como bandas de contorno oscuras
		// en vez de oleaje. tanh se acerca al tope sin aplanarlo en un escalon.
		if (d_len > 0.0001) {
			desvio *= (0.95 * tanh(d_len / 0.95)) / d_len;
		}
		// --- Rizos capilares ---
		//
		// Las ondas mas cortas del tren de Gerstner miden 3,7 m: de cerca
		// (de pie en la orilla, posado en el agua, en vuelo rasante) cada ola
		// era una lamina LISA, como de cristal. El viento riza la superficie
		// con ondas de palmos que no mueven nada pero rompen cada reflejo en
		// mil destellos. Solo en la normal, dos octavas de ruido que corren
		// con el viento, y cada una se apaga cuando baja del tamaño en que
		// dejaria de verse (peso_seguro): de lejos no centellean.
		vec3 rizo = vec3(0.0);
		for (int o = 0; o < 2; o++) {
			float tam = o == 0 ? 1.8 : 0.7;
			float w_r = peso_seguro(tam, px_size);
			if (w_r < 0.01) {
				continue;
			}
			vec3 q_r = mar_q(wpl2, tam) + vec3(t_ola * 0.35, t_ola * 0.05, t_ola * 0.27) * (o == 0 ? 1.0 : 1.7);
			float e_r = 0.35;
			float r0 = vnoise(q_r + float(o) * 17.0);
			float rt = vnoise(q_r + tan_t * e_r + float(o) * 17.0);
			float rb = vnoise(q_r + tan_b * e_r + float(o) * 17.0);
			rizo += ((rt - r0) * tan_t + (rb - r0) * tan_b) / e_r * w_r * (o == 0 ? 0.28 : 0.16);
		}
		// Con calma el agua queda como un espejo; con temporal, toda rizada.
		desvio += rizo * clamp(viento, 0.4, 1.2) * clamp(mar_viento / 9.0, 0.2, 1.6) * liquido;

		// Componente vertical de Gerstner: baja en las crestas.
		float arriba_g = clamp(1.0 - jac * liquido, 0.3, 1.2);
		obj_normal = normalize(obj_normal * arriba_g - desvio);

		col = mix(water, ice_color * 0.94, sea_ice);
		// Las crestas cogen luz y los senos la pierden.
		col *= 1.0 + (h_ola - 0.5) * 0.45 * liquido;
		// Traslucidez: la luz atraviesa las crestas finas y las tine de
		// turquesa; solo con el sol detras de la ola.
		float sss = smoothstep(0.52, 0.80, h_ola) * clamp(sun_face * 1.4 + 0.1, 0.0, 1.0)
			* smoothstep(0.03, 0.30, depth) * liquido;
		col = mix(col, vec3(0.08, 0.48, 0.46), sss * 0.32);

		// --- Espuma ---
		//
		// Dos fuentes distintas: la rompiente de la orilla, que va y
		// viene, y la que se forma en las crestas cuando el mar esta
		// picado. Una banda fija de color en el borde no se lee como
		// espuma sino como una raya pintada.
		// Lineas de espuma que avanzan hacia la orilla (tecnica de
		// Harry Alisavakis, "Stylized water shader", pasada de Unity a
		// Godot). La profundidad no sale del buffer de profundidad de la
		// pantalla sino del propio relieve: es la misma diferencia
		// "fondo - superficie", pero en metros y sin coste.
		//   foam_diff: 0 en la orilla, 1 a foam_reach metros de ella.
		//   Una senoidal de foam_diff, corrida en el tiempo, da las lineas
		//   que entran hacia la playa; restarla multiplicada por
		//   (1 - foam_diff) las limita a la franja litoral, y comparar con
		//   un ruido las rompe en encaje.
		float depth_m = max((sea_level - elev) * pt_amplitud(planet_radius), 0.0);
		// La distancia a la orilla se mide en HORIZONTAL, no en profundidad:
		// en una playa de pendiente suave 9 m de fondo son cientos de metros
		// de espuma. La pendiente sale de dos muestras del relieve.
		float dist_h = 0.0;
		if (depth_m < 60.0) {
			float e_s = 3.0;
			float d1 = (sea_level - pt_elevation_lod(normalize(n + tan_t * (e_s / planet_radius)), terrain_seed, lod_size, planet_radius)) * pt_amplitud(planet_radius);
			float d2 = (sea_level - pt_elevation_lod(normalize(n + tan_b * (e_s / planet_radius)), terrain_seed, lod_size, planet_radius)) * pt_amplitud(planet_radius);
			float pend = max(length(vec2(d1 - depth_m, d2 - depth_m)) / e_s, 0.02);
			dist_h = depth_m / pend;
		} else {
			dist_h = 1000.0;
		}
		float foam_diff = clamp(dist_h / max(foam_reach, 0.1), 0.0, 1.0);
		// Elevada a 3: lineas finas, no bandas anchas (a ras de agua una banda
		// ancha se ve como una cinta blanca pintada).
		float lineas = pow(clamp(sin((foam_diff - t_ola * foam_lines_speed) * 25.1327), 0.0, 1.0), 10.0);
		// Encaje: ruido FINO (metro y medio y medio metro). Con el de 7 m de
		// antes, a ras de agua las lineas salian como cintas blancas lisas de
		// varios metros de ancho, pintadas encima del mar.
		float foam_tex = mix(0.5, vnoise(mar_q(wpl, 3.0) + desliz_b * 0.12), peso_seguro(3.0, px_size)) * 0.6
			+ mix(0.5, vnoise(mar_q(wpl, 1.1) - desliz_b * 0.2), peso_seguro(1.1, px_size)) * 0.4;
		// Tres capas SEPARADAS y ralas. La version con un solo umbral que
		// bajaba hacia la orilla llenaba de espuma todo lo que el ruido
		// superaba cerca de la costa: a ras de agua, manchas blancas lisas de
		// decenas de metros.
		//   encaje: unas pocas motas donde el ruido es alto, solo cerca;
		//   lineas: las que entran hacia la playa, rotas por el mismo ruido.
		float encaje = smoothstep(0.64, 0.74, foam_tex) * (1.0 - smoothstep(0.05, 0.55, foam_diff));
		float en_lineas = lineas * smoothstep(0.50, 0.62, foam_tex) * (1.0 - smoothstep(0.45, 0.95, foam_diff));
		float rompiente = max(encaje * 0.7, en_lineas);
		// La rompiente pegada a la arena: una linea FINA y brillante que sube y
		// baja por la playa (el va y viene de la ola al morir), rota por
		// ruido, y detras un velo de espuma que se deshace. Sin esto la costa
		// quedaba desnuda o con una raya uniforme.
		float borde_ruido = smoothstep(0.30, 0.70, vnoise(mar_q(wpl, 1.6) + desliz_b * 0.25));
		float vaiven = (0.5 + 0.5 * sin(t_ola * 0.9 + vnoise(mar_q(wpl, 40.0)) * 6.0)) * 0.9;
		float linea_orilla = 1.0 - smoothstep(0.0, 0.45, abs(dist_h - vaiven - 0.15));
		float velo = (1.0 - smoothstep(0.0, 2.5, dist_h)) * 0.45;
		rompiente = max(rompiente, max(linea_orilla * mix(0.55, 1.0, borde_ruido), velo * borde_ruido));

		// Espuma de cresta en mar abierto.
		// Cobertura de borregos con el viento (Monahan y O'Muircheartaigh,
		// W = 3,84e-6 U^3,41: 1 % con 10 m/s, 7 % con 18, 22 % con 25), algo
		// subida porque solo se pinta en las crestas. Baja los umbrales: con
		// temporal rompen tambien las olas medianas.
		float cob = clamp(3.84e-6 * pow(max(mar_viento, 0.0), 3.41) * 2.0, 0.0, 0.45);
		float rotura = smoothstep(0.35 - 0.3 * cob, 0.75 - 0.3 * cob, vnoise(mar_q(wpl, 16.0) + desliz_b * 0.5));
		// La espuma de cresta sale donde la normal vertical de Gerstner cae:
		// es el criterio del propio capitulo (z de la normal -> 0 en la cresta).
		// Los borregos dependen del viento: casi ninguno por debajo de 5 m/s, en
		// las rachas con brisa fresca, y en temporal por todas partes.
		float cresta = max(smoothstep(0.60 - 0.15 * cob, 0.80 - 0.15 * cob, h_ola), smoothstep(0.18 - 0.1 * cob, 0.40 - 0.1 * cob, jac))
			* rotura * smoothstep(0.02, 0.10, depth)
			* smoothstep(0.7 - 0.6 * temporal, 1.15 - 0.5 * temporal, viento) * blanco;
		// Rota en manchas: sin esto la espuma seguia la cresta de la ola de
		// 44 m como una linea continua, y de cerca salian filas regulares de
		// flechas blancas, como huellas de neumatico sobre el agua. De lejos
		// las manchas se promedian a la cobertura, no a nada.
		cresta *= mix(clamp(cob * 0.4, 0.07, 0.15), smoothstep(0.50, 0.72, vnoise(mar_q(wpl, 2.8) + desliz_b * 0.3)), peso_seguro(2.8, px_size));

		// Estrias de espuma a favor del viento: lo que distingue un temporal
		// (fuerza 8 en adelante) de un mar solo grande. Ruido estirado a lo
		// largo del viento -30 m por 1,1 m-, arrastrado por el.
		// Coordenadas con los ejes FIJOS del oleaje, como las fases de las olas.
		// Con la tangente del propio punto no sirve: wp es radial, asi que
		// dot(wp, tangente) vale ~0 en todo el planeta y el ruido solo veia el
		// desplazamiento de Gerstner (manchas que iban y venian con el tiempo).
		float estrias = 0.0;
		// Junto a los polos del eje del viento no hay direccion de viento.
		float l_ev = length(mar_eje_w - n * dot(mar_eje_w, n));
		if (temporal > 0.01 && l_ev > 0.05) {
			// A lo largo: la distancia por el eje del viento. A lo ancho: la
			// "longitud" alrededor de ese eje, llevada a un circulo de radio R
			// (sin costura). Es constante a lo largo de cada linea de viento, asi
			// que las estrias salen largas y alineadas en cualquier punto.
			vec3 eo = cross(mar_eje_w, mar_eje_s);
			float de = dot(wp2, mar_eje_w);
			vec2 q_e = vec2(dot(n, mar_eje_s), dot(n, eo));
			q_e *= planet_radius / max(length(q_e), 0.001);
			float dl = q_e.x;
			float dz = q_e.y;
			// Cuando una estria cabe en menos de un pixel, el ruido estirado se
			// convierte en bandas grises (aliasing): se funde a su media, que es
			// poca espuma repartida.
			float p_e = peso_seguro(2.5, px_size);
			// Lineas finas (1,8 m) y ESCASAS: agrupadas en franjas de unas decenas
			// de metros. Muchas lineas juntas se funden en un velo gris.
			float franja = smoothstep(0.52, 0.66, vnoise(vec3(de / 120.0 - t_g * 0.08, dl / 22.0, dz / 22.0)));
			// Ondulada (no son rayas pintadas), rota a lo largo en trozos de
			// pocos metros y con opacidad desigual.
			float onda_e = (vnoise(wp2 / 70.0 + vec3(5.1, 2.3, 7.7)) - 0.5) * 1.2;
			float ruido_e = vnoise(vec3(de / 30.0 - t_g * 0.25, dl / 1.1 + onda_e, dz / 1.1 + onda_e));
			float rotas = smoothstep(0.30, 0.70, vnoise(vec3(de / 7.0 - t_g * 0.6, dl / 4.0, dz / 4.0)));
			estrias = mix(0.02, smoothstep(0.70, 0.84, ruido_e) * franja * mix(0.15, 1.0, rotas), p_e)
				* temporal * smoothstep(0.02, 0.10, depth);
		}

		// La espuma es cosa del agua: la lava no hace rompiente blanca.
		float espuma = clamp(max(max(rompiente, cresta * mix(0.55, 0.9, temporal)), estrias * 0.42), 0.0, 1.0)
			* liquido * (1.0 - clamp(lava_activity, 0.0, 1.0));
		col = mix(col, foam_color, espuma * 0.62);

		// Reflejo del cielo.
		//
		// Sin esto el agua vista de canto se dibuja igual de oscura que
		// vista desde arriba, y el horizonte marino quedaba como una
		// franja negra. En la realidad el agua a angulo rasante refleja
		// el cielo casi por completo: es lo que la hace brillar.
		float fres = 0.02 + 0.98 * pow(1.0 - clamp(dot(view_dir, obj_normal), 0.0, 1.0), 5.0);
		// El cielo que refleja el agua es AZUL, no el color de la calima del
		// bioma: sobre un desierto la calima es tostada y el mar a ras de
		// suelo salia gris.
		// Ahora es el cielo DE VERDAD en la direccion reflejada (cp_cielo, la
		// misma cuenta que dibuja el cielo): al atardecer el mar refleja el
		// atardecer, y de noche el azul marino, no un azul de mediodia fijo.
		vec3 refl_d = reflect(-view_dir, obj_normal);
		// Algo por encima del reflejo exacto. Con mucho desvio (0.30) el agua
		// reflejaba solo el cielo alto, oscuro al atardecer, y perdia el
		// resplandor del horizonte; con poco (0.10), el agua somera de la
		// orilla reflejaba el horizonte casi blanco y salia lechosa.
		refl_d = normalize(refl_d + n * max(0.0, 0.18 - dot(refl_d, n)));
		vec3 cielo_agua = cp_cielo(refl_d, n, to_sun_local, atmo_color, sunset_color);
		// Como LUZ PROPIA, no mezclado en el albedo: el reflejo del cielo no
		// lo ilumina el sol, ES luz del cielo. Metido en el albedo, el sol lo
		// multiplicaba, y con el sol bajo -al atardecer, a contraluz- el mar
		// entero salia casi negro justo cuando mas deberia brillar.
		float k_refl = fres * 0.72 * mix(0.55, 1.0, smoothstep(0.0, 0.12, depth)) * (1.0 - sea_ice);
		col *= 1.0 - k_refl;
		vec3 refl_emis = cielo_agua * k_refl * 0.92;
		emis += refl_emis;
		// Luz del cielo que entra en el agua y sale teñida de su color. Sin
		// ella el agua solo se ilumina con el sol directo y con el ambiente del
		// juego, que esta pensado para el espacio y es muy flojo: con el sol
		// bajo, el mar perdia su color y quedaba gris azulado. Va de dia (con el
		// sol bajo todavia hay cielo), y no bajo la espuma ni donde ya refleja.
		float dia_agua = smoothstep(-0.12, 0.25, sun_face);
		emis += water * mar_luz_cielo * dia_agua * (1.0 - k_refl) * liquido * (1.0 - espuma)
			* mix(1.6, 1.0, smoothstep(0.15, 0.6, sun_face));

		// La espuma es rugosa; el agua lisa, no.
		float choppy = clamp(jac * 1.4, 0.0, 1.0);
		rough = mix(water_roughness + (h_ola - 0.5) * 0.08 + 0.07 * smoothstep(6.0, 20.0, mar_viento), 0.65, sea_ice);
		rough = mix(rough, 0.5, choppy);
		rough = mix(rough, 0.92, espuma);
		rough = mix(rough, 0.04, fres * (1.0 - sea_ice));
		spec = mix(0.85, 0.2, sea_ice);

		// Mar de lava: mismo relieve, otra sustancia.
		//
		// Un mar de lava no es naranja uniforme: se enfria en costra
		// oscura y solo brilla por las grietas. Sin esa estructura, de
		// cerca quedaba una mancha plana y quemada.
		if (lava_activity > 0.01) {
			float molten = 1.0 - sea_ice;

			// Placas de costra, con deriva lenta.
			float plate = fbm3(wp / 190.0 + vec3(TIME * 0.012, 0.0, 0.0));
			float crust = smoothstep(0.38, 0.60, plate);

			// La grieta es el BORDE entre placas: una banda estrecha
			// alrededor del umbral.
			//
			// La anchura de esa banda depende de lo deprisa que varie el
			// ruido. Con placas grandes y suaves -190 unidades- el valor
			// se queda cerca del umbral en zonas amplias en vez de
			// cruzarlo en lineas, y el mar entero acababa encendido y
			// lavado a rosa palido. Se estrecha la banda y se afina con
			// un ruido corto, que es lo que le da forma de grieta.
			float fino = fbm3(wp / 27.0 - vec3(TIME * 0.006, 0.0, 0.0));
			float crack = 1.0 - smoothstep(0.0, 0.035, abs(plate - 0.46));
			crack *= smoothstep(0.30, 0.62, fino);
			crack = max(crack, (1.0 - crust) * 0.16);

			// Basalto recien solidificado: casi negro.
			//
			// Con (0.16, 0.09, 0.07) y la estrella del juego a 2.6 de
			// energia, el resultado en pantalla era sRGB (0.68, 0.52,
			// 0.46): un salmon palido que tapaba las grietas y no se
			// parecia en nada a roca fundida enfriandose.
			vec3 crust_col = mix(vec3(0.042, 0.028, 0.024), vec3(0.016, 0.011, 0.010),
				smoothstep(0.2, 0.9, depth));
			vec3 magma = mix(crust_col, lava_color, crack);

			col = mix(col, magma, molten);
			// La lava no es un espejo: fuera el reflejo del cielo.
			emis -= refl_emis * molten;
			emis += lava_color * molten * crack
				* (1.0 - smoothstep(0.35, 0.95, depth)) * 2.0 * pulse;

			rough = mix(mix(0.85, 0.45, crack), rough, sea_ice);
			spec = mix(0.25, spec, sea_ice);
		}
	}

	// --- Calido del terminador ---
	// La luz rasante atraviesa mas atmosfera y se enrojece. Sin esto el
	// corte dia/noche es una linea gris sin ninguna gracia.
	float twilight = smoothstep(0.30, 0.0, abs(sun_face)) * step(-0.25, sun_face);
	col = mix(col, col * vec3(1.5, 0.85, 0.62), twilight * 0.55);

	// El relieve fino modula tambien el color: la luz sola no basta para
	// que una superficie se lea como arena o roca.
	col *= 1.0 + (micro - 0.5) * 0.34 * det_weight;

	// --- Luces de ciudad ---
	//
	// Solo de noche y solo de lejos: al acercarse toma el relevo la
	// geometria real de la ciudad, con sus ventanas, y sumar las dos
	// cosas dejaria una mancha de luz sobre los edificios.
	if (city_count > 0) {
		float noche = smoothstep(0.10, -0.16, sun_face);
		float lejos = smoothstep(1200.0, 3000.0, cam_alt);
		float peso_luz = noche * lejos;
		if (peso_luz > 0.002) {
			float total = 0.0;
			for (int i = 0; i < CITY_MAX; i++) {
				if (i >= city_count) { break; }
				vec3 cd = city_lights[i].xyz;
				float radio = city_lights[i].w;
				// Cuerda por el radio: a estos angulos es la distancia
				// sobre la superficie con error despreciable.
				float dist = length(n - cd) * planet_radius;
				float g = 1.0 - smoothstep(radio * 0.25, radio, dist);
				// El nucleo brilla mas que el extrarradio.
				total += g * g * (0.45 + 0.55 * g);
			}
			// Moteado: un halo liso parece una farola, no una ciudad.
			float grano_luz = 0.55 + 0.45 * fbm3(wp / 34.0 + 91.0);
			emis += city_light_color * clamp(total, 0.0, 1.6)
				* grano_luz * city_light_energy * peso_luz;
		}
	}

	// --- Sombra de las nubes ---
	//
	// Se sube desde el suelo siguiendo el rayo AL SOL hasta la mitad de
	// la losa de nubes y se mira si alli hay nube. Una sola muestra: un
	// marchado completo por fragmento de terreno costaria tanto como
	// dibujar las nubes otra vez, y para una sombra no hace falta.
	if (cloud_shadow > 0.001 && sun_face > 0.0) {
		float r_medio = (cloud_bottom + cloud_top) * 0.5;
		vec3 origen = n * (planet_radius + 120.0);
		float b_s = dot(origen, to_sun_local);
		float k_s = dot(origen, origen) - r_medio * r_medio;
		float disc_s = b_s * b_s - k_s;
		if (disc_s > 0.0) {
			vec3 rel_nube = origen + to_sun_local * (-b_s + sqrt(disc_s));
			float d_nube = cf_density(rel_nube, cloud_shape,
				cf_wind(TIME, cloud_wind), cloud_bottom, cloud_top,
				cloud_shape_scale, cloud_seed, cloud_coverage);
			// El borde de la sombra se difumina con la altura de la nube:
			// una sombra de canto dura no existe.
			float sombra = smoothstep(0.02, 0.30, d_nube);
			// Se apaga en el terminador, donde el rayo al sol es rasante
			// y la sombra se estiraria sin sentido.
			sombra *= smoothstep(0.0, 0.28, sun_face);
			col *= mix(1.0, cloud_shadow_floor, sombra * cloud_shadow);
		}
	}

	// --- Perspectiva aerea ---
	//
	// Tres cosas que la version anterior no hacia, y que son las que dan
	// el aspecto de paisaje de verdad (capas de colinas que se van
	// aclarando hasta fundirse con el cielo):
	//
	//  1. El COLOR es el del cielo detras de ese punto -cp_cielo, la misma
	//     funcion que dibuja el cielo-, no un azul fijo. Con la hora: palido
	//     al mediodia, melocoton a contraluz al atardecer, marino de noche.
	//  2. La DENSIDAD cae con la altura (exponencial, escala
	//     haze_scale_height) y se integra a lo largo del rayo: la bruma se
	//     asienta en los valles y las crestas la atraviesan. Mirando hacia
	//     abajo desde altura se cruza poco aire; esto sale solo, sin el
	//     exp(-cam_alt/700) de antes.
	//  3. Se aplica como LUZ PROPIA (emision), no mezclada en el albedo: el
	//     aire entre el ojo y una ladera en sombra sigue iluminado. Mezclada
	//     en el albedo, la sombra de la ladera oscurecia tambien la bruma y
	//     las colinas lejanas se veian sucias en vez de palidas.
	float fuera_aire = 1.0 - smoothstep(haze_ceiling * 0.6, haze_ceiling, cam_alt);
	if (fuera_aire > 0.001) {
		// VERTEX en el fragmento esta en espacio de vista: su longitud es
		// la distancia al fragmento.
		float view_dist = length(VERTEX);
		vec3 frag_w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 rd_b = (frag_w - CAMERA_POSITION_WORLD) / max(view_dist, 0.001);
		vec3 cam_up = normalize(CAMERA_POSITION_WORLD - planet_centre);

		// Alturas sobre el nivel del mar del ojo y del punto.
		float r_mar = planet_radius + PT_MIN_HEIGHT + sea_level * pt_amplitud(planet_radius);
		float H = max(haze_scale_height, 1.0);
		float hc = max(length(CAMERA_POSITION_WORLD - planet_centre) - r_mar, 0.0);
		float hf = max(length(frag_w - planet_centre) - r_mar, 0.0);
		float dc = exp(-hc / H);
		float df = exp(-hf / H);
		// Densidad MEDIA a lo largo del rayo: integral de exp(-h/H) con h
		// variando linealmente de hf a hc. Si las dos alturas casi
		// coinciden, el cociente es 0/0 y se usa la media.
		float dh = hc - hf;
		float densidad = abs(dh) > 0.5 ? H * (df - dc) / dh : 0.5 * (dc + df);
		float optica = view_dist * densidad;
		// A mas altura, el aire que atraviesa la vista se estira: la misma
		// transicion suave de siempre entre la distancia a ras de suelo y la
		// de aproximacion, para no lavar el paisaje entero desde arriba.
		float hd = mix(haze_distance, haze_distance_high,
			clamp(cam_alt / max(haze_ceiling, 1.0), 0.0, 1.0));
		float bruma = (1.0 - exp(-optica / max(hd, 1.0))) * fuera_aire;

		vec3 cielo_b = cp_cielo(rd_b, cam_up, to_sun_local, atmo_color, sunset_color);
		// El bioma tiñe el aire (desierto tostado, nieve blanca) cuando
		// haze_color se aparta del neutro. Se conserva la luminancia del
		// cielo: el tinte cambia el tono, no enciende ni apaga la bruma.
		float tinte = clamp(length(haze_color - HAZE_NEUTRO) * 2.2, 0.0, 0.8);
		vec3 tenido = haze_color * (cp_lum(cielo_b) / max(cp_lum(haze_color), 0.02));
		cielo_b = mix(cielo_b, tenido, tinte);

		col *= 1.0 - bruma;
		emis = emis * (1.0 - bruma * 0.7) + cielo_b * bruma;
		spec *= 1.0 - bruma;
	}

	// NORMAL en el fragmento se espera en espacio de VISTA. La normal
	// perturbada esta en espacio de objeto, asi que hay que llevarla.
	NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * obj_normal, 0.0)).xyz);

	ALBEDO = col;
	EMISSION = emis;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = spec;
	// El agua vista DESDE ABAJO (buceando): la lamina es un techo luminoso
	// turquesa, no la cara de arriba a oscuras. La niebla del agua la pone
	// bajo_agua.gdshader.
	// Desde abajo: con la camara bajo el agua, toda la lamina que se ve es su
	// cara inferior (lo decide AguaSubmarina.gd con la ola en la camara). Ni
	// FRONT_FACING (las rejillas del oceano tienen las caras al reves que el
	// parche) ni la normal con olas (se da la vuelta a manchas) valen.
	bool desde_abajo = olas_sin_recorte > 1.5;
	if (desde_abajo && is_water) {
		NORMAL = -NORMAL;
		ALBEDO = vec3(0.02, 0.10, 0.12);
		EMISSION = vec3(0.16, 0.48, 0.52) * (0.75 + 0.25 * clamp(-NORMAL.y, 0.0, 1.0));
		// Lo que queda POR DEBAJO de la camara no es el techo: es la cara interior
		// del mar del otro lado del planeta, que se ve mirando abajo mas alla del
		// fondo (AguaSubmarina solo lo pone cerca). Ahi, oscuridad de abismo.
		vec3 p_mundo = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		if (distance(p_mundo, MODEL_MATRIX[3].xyz) < distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz)) {
			ALBEDO = vec3(0.0);
			EMISSION = vec3(0.004, 0.02, 0.035);
			SPECULAR = 0.0;
		}
		ROUGHNESS = 0.15;
		SPECULAR = 0.6;
	}
}
