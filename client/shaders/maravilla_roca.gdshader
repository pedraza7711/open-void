// LA ROCA DE LAS MARAVILLAS (24/10/2026): arcos, afloramientos de las geodas...
//
// Va horneada desde la alta de Blender (blender/maravillas_juego.py), con dos texturas por nivel:
//   - tex_color: estratos, barniz, cavidad y la oclusion de la propia baja;
//   - tex_normal: la normal de la alta en espacio de OBJETO, ya con los ejes de Godot. No depende de
//     las tangentes de cada nivel, y por eso los tres niveles comparten shader.
// Encima: grano de piedra en triplanar que solo se ve de cerca (la textura de cerca da ~10 cm por
// texel), el tinte del planeta (la misma roca, del color de su desierto) y el polvo del suelo que
// sube por el pie y la funde con el terreno.
shader_type spatial;
render_mode cull_back, depth_draw_opaque, fog_disabled;
#include "res://shaders/bruma_maravilla.gdshaderinc"
#include "res://shaders/adapta_maravilla.gdshaderinc"

uniform sampler2D tex_color : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_normal : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detalle : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Lo que brilla (el sinter mojado y el hielo liso del geiser): baja la rugosidad. Negro: nada.
uniform sampler2D tex_brillo : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float brillo_fuerza = 0.0;
// La nieve horneada (blanca azulada, poco saturada) se tiñe del suelo de verdad del sitio cuando alli
// no hay nieve (el geiser en una tundra parda): 0 la deja como esta.
uniform vec3 nieve_a : source_color = vec3(0.8, 0.85, 0.92);
uniform float nieve_fuerza = 0.0;
uniform float albedo = 1.0;              // el geiser, mas claro que la roca, se oscurece un poco
// La lava viva del volcan: tex_brillo es entonces su mascara (horneada del atributo "Lava") y aqui se le
// ponen las grietas al rojo entre las placas de costra (Voronoi en el plano, celdas de ~8 m) y lo fundido
// del todo en el cauce y el frente. De noche brilla mucho mas.
uniform float lava_fuerza = 0.0;
uniform float nocturno_lava = 0.0;
uniform vec3 tinte : source_color = vec3(0.6, 0.35, 0.2);
uniform vec3 tinte_ref : source_color = vec3(0.52, 0.32, 0.18);   // el color de la roca horneada
uniform float tinte_fuerza = 0.0;
// El velo de la atmosfera del planeta lo aclara todo: un poco mas de contraste y color que en
// Blender para que la arenisca siga leyendose roja y con sus estratos.
uniform float contraste = 1.0;
uniform float saturacion = 1.0;
uniform vec3 color_suelo : source_color = vec3(0.55, 0.42, 0.24);
uniform float polvo_alto = 5.0;          // m (del modelo) que sube el polvo desde la base
uniform float polvo_fuerza = 0.75;
uniform float escala_detalle = 2.6;      // m por repeticion del grano
uniform float fuerza_detalle = 0.55;
uniform float detalle_lejos = 220.0;     // m: mas lejos el grano no se ve

varying vec3 p_obj;
varying vec4 v_bruma;

void vertex() {
	p_obj = VERTEX;
	VERTEX.y += adapta_dy(VERTEX);
	// La bruma, por vertice: es suave, y por pixel el cielo fisico costaba fps con el arco en pantalla.
	v_bruma = bruma_terreno((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX, CAMERA_POSITION_WORLD);
}

vec2 _h2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Distancia al borde de la celda de Voronoi mas cercana (las grietas entre placas).
float borde_voronoi(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + _h2(n + g) - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
			}
		}
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 r = g + _h2(n + g) - f;
			if (dot(mr - r, mr - r) > 0.00001) {
				md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return md;
}

vec2 dn(vec2 uv) {
	return texture(detalle, uv).xy * 2.0 - 1.0;
}

void fragment() {
	vec3 c = texture(tex_color, UV).rgb;
	vec3 no = normalize(texture(tex_normal, UV).rgb * 2.0 - 1.0);
	float dist = length(VERTEX);
	float cerca = 1.0 - smoothstep(detalle_lejos * 0.5, detalle_lejos, dist);
	if (cerca > 0.001) {
		// Grano en triplanar (dos escalas): se suma a la normal de objeto por el plano de cada eje.
		vec3 w = pow(abs(no), vec3(4.0));
		w /= (w.x + w.y + w.z);
		vec3 p = p_obj / escala_detalle;
		vec2 gx = dn(p.zy) + dn(p.zy * 0.27 + 0.31) * 0.6;
		vec2 gy = dn(p.xz) + dn(p.xz * 0.27 + 0.57) * 0.6;
		vec2 gz = dn(p.xy) + dn(p.xy * 0.27 + 0.13) * 0.6;
		vec3 pert = vec3(0.0, gx.y, gx.x) * w.x + vec3(gy.x, 0.0, gy.y) * w.y + vec3(gz.x, gz.y, 0.0) * w.z;
		no = normalize(no + pert * fuerza_detalle * cerca);
		float g = texture(detalle, p.xz * 0.5 * w.y + p.zy * 0.5 * w.x + p.xy * 0.5 * w.z).z;
		c *= mix(1.0, 0.86 + 0.28 * g, cerca);
	}
	// La nieve horneada, antes del contraste (despues los blancos ya estan saturados a 1).
	if (nieve_fuerza > 0.0) {
		float l0 = dot(c, vec3(0.299, 0.587, 0.114));
		float sat = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
		float nieve = smoothstep(0.55, 0.72, l0) * smoothstep(0.0, 0.04, c.b - c.r) * (1.0 - smoothstep(0.14, 0.24, sat));
		c = mix(c, nieve_a * (0.75 + 0.35 * l0), nieve * nieve_fuerza);
	}
	c *= albedo;
	// El tinte del planeta: corre el tono de la roca hacia el de su desierto sin apagarla (cociente
	// entre los dos colores, a igual luminancia).
	vec3 k = tinte / max(tinte_ref, vec3(0.02));
	k /= max(dot(k, vec3(0.299, 0.587, 0.114)), 0.02);
	c = mix(c, clamp(c * k, 0.0, 1.0), tinte_fuerza);
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = clamp(mix(vec3(l), c, saturacion), 0.0, 1.0);
	c = clamp(pow(c, vec3(contraste)) * pow(0.25, 1.0 - contraste), 0.0, 1.0);
	l = dot(c, vec3(0.299, 0.587, 0.114));
	// Polvo al pie: el color del suelo sube un poco por la base, con un borde irregular.
	float borde = texture(detalle, p_obj.xz / 31.0).x * 2.0 - 1.0;
	float polvo = 1.0 - smoothstep(0.0, polvo_alto, p_obj.y + borde * polvo_alto * 0.5);
	polvo *= smoothstep(-0.2, 0.6, no.y) * 0.5 + 0.5;
	c = mix(c, color_suelo * (0.85 + 0.3 * l), polvo * polvo_fuerza);
	vec4 b = v_bruma;
	ALBEDO = c * (1.0 - b.a);
	float br = texture(tex_brillo, UV).r * brillo_fuerza * (1.0 - polvo * polvo_fuerza);
	vec3 lava = vec3(0.0);
	if (lava_fuerza > 0.0) {
		float m = texture(tex_brillo, UV).r;
		if (m > 0.02) {
			float grieta = 1.0 - smoothstep(0.0, 0.07, borde_voronoi(p_obj.xz / 8.0));
			float g = max(grieta * m, smoothstep(0.55, 0.95, m));
			// De lejos las grietas (de un metro) no llegan al pixel: la colada brilla como una mancha.
			g = mix(g, m * 0.55, smoothstep(250.0, 1500.0, dist));
			lava = vec3(1.0, 0.33, 0.05) * g * mix(1.5, 16.0, nocturno_lava) * lava_fuerza;
		}
	}
	ROUGHNESS = mix(0.93, 0.14, br);
	SPECULAR = mix(0.35, 0.6, br) * (1.0 - b.a);
	EMISSION = b.rgb * b.a + lava * (1.0 - b.a);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(no, 0.0)).xyz);
}
