shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// ============================================================
//  CASCO DE NAVE
//
//  La geometria es primitiva (prismas y cajas), asi que el detalle
//  tiene que venir del shader: rejilla de paneles con juntas, variacion
//  de brillo panel a panel, suciedad y un contraluz de Fresnel que
//  recorta la silueta contra la nebulosa.
// ============================================================

uniform vec3 hull_color : source_color = vec3(0.16, 0.17, 0.19);
uniform vec3 joint_color : source_color = vec3(0.03, 0.03, 0.04);
uniform vec3 rim_color : source_color = vec3(0.30, 0.68, 1.0);
uniform vec3 accent_color : source_color = vec3(0.15, 0.75, 1.0);

uniform float rim_power : hint_range(0.5, 8.0) = 3.0;
uniform float rim_strength : hint_range(0.0, 4.0) = 1.1;

uniform float panel_scale : hint_range(0.1, 20.0) = 0.8;
uniform float joint_width : hint_range(0.005, 0.2) = 0.018;
uniform float panel_variation : hint_range(0.0, 1.0) = 0.12;

uniform float grime : hint_range(0.0, 1.0) = 0.45;
uniform float hull_metallic : hint_range(0.0, 1.0) = 0.85;
uniform float hull_roughness : hint_range(0.0, 1.0) = 0.42;
// El reflejo especular del cielo no lo escala ambient_light_energy:
// en un cielo de nebulosa brillante convierte el casco en un espejo azul.
uniform float hull_specular : hint_range(0.0, 1.0) = 0.18;

// Franja emisiva de identificacion (bandas luminosas del fuselaje).
uniform float accent_energy : hint_range(0.0, 8.0) = 1.6;
uniform float accent_coverage : hint_range(0.0, 0.5) = 0.06;

varying vec3 v_pos;
varying vec3 v_obj_normal;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash13(i + vec3(0.0, 0.0, 0.0)), hash13(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash13(i + vec3(0.0, 1.0, 0.0)), hash13(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0.0, 0.0, 1.0)), hash13(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash13(i + vec3(0.0, 1.0, 1.0)), hash13(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.11 + vec3(23.1, 7.7, 41.3);
		a *= 0.5;
	}
	return v;
}

// Proyeccion planar segun el eje dominante de la normal: sobre cajas y
// prismas da paneles rectos y alineados, sin costuras visibles.
vec2 planar_uv(vec3 p, vec3 n) {
	vec3 an = abs(n);
	if (an.x >= an.y && an.x >= an.z) { return p.zy; }
	if (an.y >= an.z) { return p.xz; }
	return p.xy;
}

void vertex() {
	v_pos = VERTEX;
	v_obj_normal = NORMAL;
}

void fragment() {
	vec2 uv = planar_uv(v_pos * panel_scale, v_obj_normal);

	// --- Rejilla principal de paneles ---
	vec2 cell = floor(uv);
	vec2 f = abs(fract(uv) - 0.5);
	float joint = smoothstep(0.5 - joint_width * 2.0, 0.5, max(f.x, f.y));

	// --- Rejilla secundaria mas fina (remaches y subpaneles) ---
	vec2 uv2 = uv * 3.0;
	vec2 f2 = abs(fract(uv2) - 0.5);
	float joint2 = smoothstep(0.5 - joint_width, 0.5, max(f2.x, f2.y)) * 0.35;

	// Cada panel se fabrica por separado: brillo y rugosidad varian.
	float pv = hash21(cell);
	vec3 albedo = hull_color * (1.0 + (pv - 0.5) * panel_variation);

	// Suciedad y decoloracion acumuladas.
	float dirt = fbm3(v_pos * 6.0);
	albedo *= mix(1.0, 0.62 + dirt * 0.5, grime);

	albedo = mix(albedo, joint_color, clamp(joint + joint2, 0.0, 1.0));

	// --- Franja emisiva: linea estrecha en el centro de algunos paneles ---
	float band = 1.0 - smoothstep(0.0, accent_coverage, abs(fract(uv.y) - 0.5));
	float stripe = band * step(0.82, pv);

	// --- Contraluz de borde ---
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);

	ALBEDO = albedo;
	METALLIC = hull_metallic * (1.0 - joint * 0.5);
	ROUGHNESS = clamp(hull_roughness + (pv - 0.5) * 0.25 + joint * 0.3, 0.05, 1.0);
	SPECULAR = hull_specular;
	EMISSION = rim_color * fres * rim_strength + accent_color * stripe * accent_energy;
	AO = 1.0 - clamp(joint + joint2, 0.0, 1.0) * 0.55;
	AO_LIGHT_AFFECT = 0.8;
}
