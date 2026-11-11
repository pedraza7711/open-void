// LOS CRISTALES DE LAS GEODAS (24/10/2026)
//
// La version de Blender lleva refraccion por trazado de rayos. Aqui: lo que hay DETRAS (la copia de
// la pantalla de lo opaco: terreno, roca, cielo) desviado por la normal de cada faceta y filtrado por
// el color del cristal como si la luz lo atravesara (mas espesor de frente, mas color), un nucleo que
// se ve a otra profundidad (se mueve distinto al girar: parece dentro), bandas de crecimiento, el
// brillo propio que sube hacia la punta y que de noche manda, y el reflejo del cielo y el sol en las
// facetas (barniz, Fresnel). ALPHA = 1: no se ve a traves de verdad, asi el orden entre caras da
// igual; va en la pasada transparente solo para poder leer la pantalla.
// El color por vertice (blender/maravillas_juego.py): R altura relativa (0 base, 1 punta de la
// mayor), G vetas, B azar de la cara (cada faceta su tono).
shader_type spatial;
render_mode cull_back, depth_draw_always, fog_disabled;
#include "res://shaders/bruma_maravilla.gdshaderinc"
#include "res://shaders/adapta_maravilla.gdshaderinc"

uniform sampler2D pantalla : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec3 color_cristal = vec3(0.5, 0.2, 0.95);   // lineal (el de la ficha)
uniform float nocturno = 0.0;                         // 0 de dia, 1 de noche
uniform float brillo_dia = 0.18;
uniform float brillo_noche = 2.6;
uniform float desvio = 0.05;                         // cuanto tuerce la faceta lo de detras
uniform float espesor = 3.4;                         // cuanto color coge la luz al atravesarlo

varying vec3 vcol;
varying vec3 p_obj;
varying vec3 v_obj;     // la direccion de la vista en espacio de objeto
varying vec4 v_bruma;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float ruido3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i + vec3(0, 0, 0)), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	vcol = COLOR.rgb;
	p_obj = VERTEX;
	VERTEX.y += adapta_dy(VERTEX);
	vec3 cam_obj = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
	v_obj = VERTEX - cam_obj;
	v_bruma = bruma_terreno((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, INV_VIEW_MATRIX, CAMERA_POSITION_WORLD);
}

void fragment() {
	vec3 c = color_cristal;
	float cara = vcol.b;
	float de_frente = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - de_frente, 4.0);
	// Lo de detras, torcido por la faceta y algo borroso (el cristal no es un vidrio de ventana).
	vec2 uv = SCREEN_UV - NORMAL.xy * desvio * (0.6 + 0.8 * cara);
	vec3 fondo = textureLod(pantalla, uv, 2.0).rgb;
	// Filtro del color: lo que atraviesa mas cristal (de frente) sale mas teñido y mas oscuro.
	vec3 filtro = pow(clamp(c, 0.001, 1.0), vec3(espesor * (0.55 + 0.6 * de_frente)));
	// Cada faceta su tono, con mucho contraste (unas de un azul profundo, otras claras).
	float tono = 0.12 + 1.15 * cara * cara;
	vec3 pasa = fondo * filtro * tono;
	// El nucleo, a otra profundidad: ruido leido mas alla de la superficie, en la direccion de la vista.
	vec3 vd = normalize(v_obj);
	float nucleo = ruido3((p_obj + vd * 9.0) * 0.06) * 0.7 + ruido3((p_obj + vd * 22.0) * 0.13) * 0.3;
	nucleo = smoothstep(0.35, 0.85, nucleo);
	// Bandas de crecimiento: capas finas a lo largo del cristal, torcidas por las vetas.
	float bandas = smoothstep(0.55, 0.9, ruido3(vec3(p_obj.x * 0.02, p_obj.y * 0.35 + vcol.g * 3.0, p_obj.z * 0.02)));
	float punta = clamp(vcol.r, 0.0, 1.0);
	float dentro = (0.2 + punta * 0.8 + bandas * 0.35 + nucleo * 0.6) * (0.55 + 0.6 * cara);
	vec3 claro = min(c * 1.15 + 0.08, vec3(1.0));
	vec3 brillo = mix(c, claro, bandas * 0.4 + nucleo * 0.2) * dentro * mix(brillo_dia, brillo_noche, nocturno);
	// Algo de difusa saturada: las facetas al sol se aclaran y las de sombra se quedan hondas.
	ALBEDO = pow(c, vec3(2.2)) * 0.3 * tono;
	ROUGHNESS = 0.04 + 0.1 * cara;
	SPECULAR = 0.6;
	CLEARCOAT = 0.45;
	CLEARCOAT_ROUGHNESS = 0.03;
	vec4 b = v_bruma;
	ALBEDO *= 1.0 - b.a;
	SPECULAR *= 1.0 - b.a;
	// Lo de detras ya viene con su bruma (es la pantalla): solo se vela lo propio del cristal.
	EMISSION = pasa * 0.6 * (1.0 - fres * 0.7) + brillo * (1.0 - b.a) + b.rgb * b.a * 0.5;
	ALPHA = 1.0;
}
