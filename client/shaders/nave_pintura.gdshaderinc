
// ============================================================
//  PINTURA DE LA FREELANCER (la de Blender, hecha en el juego)
//
//  El generador (generar_freelancer_max.py, pintura()) pinta el casco y el
//  interior con nodos: juntas de paneles, suciedad, rugosidad que cambia y
//  el relieve de las juntas. glTF no guarda nodos, asi que al exportar se
//  quedaba un color plano y la cabina parecia de plastico. Este shader
//  hace lo mismo con la posicion DEL OBJETO (la del .glb, en metros): las
//  juntas no resbalan al moverse la nave y no hace falta UV.
//
//  Juntas: rejilla 3D de placas, cada fila desplazada (como ladrillos), en
//  dos tamaños; en cada cara solo cuentan los ejes que corren por ella (la
//  normal dice cuales), si no una cara pegada a un plano de la rejilla
//  saldria entera de junta. El relieve sale de la derivada en pantalla de
//  la altura de la junta (bump sin textura).
//  Lo pone PinturaNave.gd al importar el .glb, por nombre de material.
// ============================================================

// Lineal, como en Blender (PinturaNave.gd lo da en sRGB y Godot lo convierte).
uniform vec3 color = vec3(0.2);
uniform float rugosidad = 0.5;
uniform float metal = 0.0;
// Placas por metro (la escala del Voronoi de Blender) y grosor de la junta.
uniform float paneles = 1.6;
uniform float linea = 0.012;
uniform float suciedad = 0.25;
uniform float relieve = 0.25;
uniform float barniz = 0.0;
// Rayas finas en la rugosidad (rozaduras de uso) y tejido (cojines, mantas).
uniform float rozaduras = 0.35;
uniform float tejido = 0.0;
// 0 = sin juntas (piezas lisas: cojines, palancas).
uniform float con_juntas = 1.0;

varying vec3 p_obj;
varying vec3 n_obj;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float ruido(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
				mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
				mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 x) {
	float s = 0.0, a = 0.5;
	for (int k = 0; k < 5; k++) {
		s += a * ruido(x);
		x = x * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}

// Distancia (en metros) a la junta mas cercana de una rejilla de `escala`
// placas por metro, contando solo los ejes que corren por la cara.
float junta(vec3 p, vec3 n, float escala) {
	vec3 q = p * escala;
	// Filas desplazadas: cada placa media placa corrida respecto a la de al lado.
	q.x += 0.5 * floor(q.y) + 0.37 * floor(q.z);
	q.z += 0.5 * floor(q.y * 0.5 + 0.25);
	vec3 d = abs(fract(q) - 0.5);
	d = (0.5 - d) / escala;
	vec3 an = abs(n);
	float r = 1e3;
	if (an.x < 0.75) r = min(r, d.x);
	if (an.y < 0.75) r = min(r, d.y);
	if (an.z < 0.75) r = min(r, d.z);
	return r;
}

void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
}

void fragment() {
	vec3 n = normalize(n_obj);
	float j = 0.0;
	if (con_juntas > 0.5) {
		// Placas grandes (0,6 de la escala de Blender: con la de Blender, en
		// el forro curvo salian trozos pequeños y parecia alicatado) y la
		// subdivision fina solo en una de cada tres.
		float esc = paneles * 0.6;
		float a = 1.0 - smoothstep(0.0, linea, junta(p_obj, n, esc));
		vec3 celda_j = floor(p_obj * esc + vec3(0.5 * floor(p_obj.y * esc), 0.0, 0.0));
		float sub = step(0.66, hash3(celda_j + vec3(7.1)));
		float b = 1.0 - smoothstep(0.0, linea * 0.7, junta(p_obj + vec3(0.31, 0.17, 0.53), n, esc * 2.0));
		j = max(a, b * 0.3 * sub);
	}
	// Suciedad: manchas grandes, mas hacia abajo (y del .glb es arriba).
	float r = fbm(p_obj * 2.5);
	float sucio = smoothstep(0.42, 0.72, r) * suciedad;
	sucio += suciedad * 0.35 * smoothstep(0.2, -0.6, n.y) * fbm(p_obj * 7.0);
	sucio = clamp(sucio, 0.0, 1.0);
	vec3 c = mix(color, color * 0.35, sucio);
	// Variacion de tono entre placas, muy poca: que no parezcan la misma pieza.
	vec3 celda = floor(p_obj * paneles * 0.6 + vec3(0.5 * floor(p_obj.y * paneles * 0.6), 0.0, 0.0));
	c *= 0.94 + 0.12 * hash3(celda);
	if (tejido > 0.0) {
		vec3 t = p_obj * 260.0;
		float trama = 0.5 + 0.5 * sin(t.x + t.y) * sin(t.z - t.y);
		c *= 1.0 - tejido * 0.25 * trama;
	}
	c = mix(c, color * 0.3, j * 0.6);
	ALBEDO = c;
	// Rugosidad: la del ruido, rozaduras finas (rayas largas en una direccion).
	float rz = ruido(vec3(p_obj.x * 3.0, p_obj.y * 90.0, p_obj.z * 3.0) + vec3(p_obj.z * 40.0, 0.0, 0.0));
	float roza = smoothstep(0.78, 0.95, rz) * rozaduras;
	ROUGHNESS = clamp(rugosidad + 0.3 * r - roza * 0.35 + sucio * 0.2 + tejido * 0.25, 0.04, 1.0);
	METALLIC = metal * (1.0 - sucio * 0.6);
	CLEARCOAT = barniz * (1.0 - sucio);
	CLEARCOAT_ROUGHNESS = 0.15;
	// Relieve de las juntas (la junta es un surco): bump con derivadas.
	float h = (1.0 - j) * relieve * 0.02;
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	if (abs(det) > 1e-12) {
		vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
		NORMAL = normalize(abs(det) * NORMAL - grad);
	}
	AO = 1.0 - j * 0.6;
	AO_LIGHT_AFFECT = 0.3;
}
