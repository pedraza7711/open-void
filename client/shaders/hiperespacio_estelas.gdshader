shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// ============================================================
//  ESTELAS DEL HIPERESPACIO (EfectoHiperespacio.gd)
//
//  Cada estrella es un quad con sus cuatro vertices en el mismo punto, en
//  el marco del efecto (-Z hacia el morro, la camara en el origen). Aqui se
//  abre: UV.x es 0 en la cabeza (la estrella) y 1 en la cola, que va hacia
//  atras `estira` metros -hacia la camara y mas alla-; UV.y es el lado.
//  Visto desde el origen, una linea paralela al eje es un rayo que sale del
//  punto de fuga: el estiramiento de las estrellas al saltar.
//
//  El ancho se da en pixeles (aprox.): a cualquier distancia se ve igual.
//  COLOR.r brillo de la estrella, COLOR.g azar (largo y velocidad), COLOR.b
//  tono (de blanco a azul).
// ============================================================

uniform float estira = 0.0;
uniform float avance = 0.0;
uniform float tunel = 0.0;
uniform float fondo = 2600.0;
uniform float brillo = 1.0;
uniform float ancho_px = 1.7;
uniform float rad_px = 0.0011;
uniform vec3 color_frio : source_color = vec3(0.55, 0.74, 1.0);
uniform vec3 color_blanco : source_color = vec3(0.95, 0.97, 1.0);

varying float v_t;
varying float v_lado;
varying float v_brillo;
varying vec3 v_color;

void vertex() {
	vec3 base = VERTEX;
	float azar = COLOR.g;
	// En el tunel vienen hacia la camara y al pasarla vuelven al fondo.
	if (tunel > 0.5) {
		float z = base.z + avance * (0.55 + azar * 0.9);
		base.z = mod(z + fondo, fondo + 250.0) - fondo;
	}
	float largo = max(estira * (0.65 + 0.7 * azar), 6.0);
	vec3 h = (MODELVIEW_MATRIX * vec4(base, 1.0)).xyz;
	vec3 c = (MODELVIEW_MATRIX * vec4(base + vec3(0.0, 0.0, largo), 1.0)).xyz;
	// Las colas se cortan a unos metros de la camara: por fuera del cristal de
	// la cabina. Si llegasen a la cara, se pintarian delante del tablero.
	float zc = -6.0;
	// La estrella misma ya ha pasado: fuera entera (detras de la camara).
	bool fuera = h.z > zc;
	if (c.z > zc) {
		float k = (h.z - zc) / max(h.z - c.z, 1e-4);
		c = mix(h, c, clamp(k, 0.0, 1.0));
	}
	vec3 p = mix(h, c, UV.x);
	vec3 seg = c - h;
	vec3 vista = normalize(p);
	vec3 lado = cross(length(seg) > 1e-4 ? normalize(seg) : vec3(0.0, 1.0, 0.0), vista);
	if (length(lado) < 1e-4) {
		lado = vec3(1.0, 0.0, 0.0);
	}
	lado = normalize(lado);
	float w = ancho_px * rad_px * max(-p.z, 0.5) * (0.6 + COLOR.r * 0.9);
	p += lado * w * UV.y;
	VERTEX = fuera ? vec3(0.0, 0.0, 1.0) : p;
	v_t = UV.x;
	v_lado = UV.y;
	v_brillo = fuera ? 0.0 : 0.35 + COLOR.r * 0.65;
	v_color = mix(color_blanco, color_frio, clamp(COLOR.b * 1.6 + 0.25, 0.0, 1.0));
}

void fragment() {
	float borde = 1.0 - v_lado * v_lado;
	// La cabeza, brillante; la cola se apaga hacia la camara.
	float a_lo_largo = mix(1.0, 0.25, smoothstep(0.0, 1.0, v_t));
	float a = borde * a_lo_largo * brillo * v_brillo;
	ALBEDO = v_color * 1.6;
	ALPHA = clamp(a, 0.0, 1.0);
}
