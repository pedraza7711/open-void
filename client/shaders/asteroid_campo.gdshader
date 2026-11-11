shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// ============================================================
//  ROCAS DEL CAMPO DE ASTEROIDES (decorado, miles por MultiMesh)
//
//  La silueta ya viene horneada en la malla (RocasMalla.gd), asi que
//  aqui no hay desplazamiento de vertices: solo el detalle de la
//  superficie y la CALIMA. Es la calima la que vende la escala en las
//  referencias: las rocas cercanas son siluetas negras y las lejanas se
//  van aclarando hacia el azul del polvo del cinturon, mas cuanto mas
//  se mira hacia la estrella (el polvo brilla a contraluz).
//
//  INSTANCE_CUSTOM: rgb = tinte de la roca, a = semilla.
//
//  Con `horneada` (asteroides de RockForm, RocasMalla.ASTEROIDES_RF) el
//  relieve y la oclusion vienen del atlas: se salta el relieve de ruido,
//  que es lo caro.
// ============================================================

uniform vec3 crevice_color : source_color = vec3(0.025, 0.028, 0.036);
uniform float detail_scale = 6.0;
uniform float detail_strength = 0.8;
uniform float rock_roughness = 0.93;

uniform vec3 haze_color : source_color = vec3(0.32, 0.46, 0.66);
uniform float haze_density = 0.00035;
uniform float haze_max = 0.6;
uniform float haze_energy = 0.38;
// Direccion HACIA la estrella, en mundo.
uniform vec3 sun_dir = vec3(0.0, 0.5, -1.0);
uniform float backlight = 1.0;
uniform float spin = 0.03;
uniform bool horneada = false;
// Grano de ruido tambien sobre el atlas: para las capas grandes, que son
// pocas pero llenan la pantalla de cerca.
uniform bool grano_extra = false;
// Atlas de RockForm: normal en rojo y verde, oclusion en azul.
uniform sampler2D normal_atlas : hint_default_white, filter_linear_mipmap_anisotropic;

varying vec3 v_obj;
varying vec4 v_custom;
varying vec3 v_eje;
varying float v_ang;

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
		mix(mix(hash13(i), hash13(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash13(i + vec3(0.0, 1.0, 0.0)), hash13(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0.0, 0.0, 1.0)), hash13(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash13(i + vec3(0.0, 1.0, 1.0)), hash13(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec3(19.3, 47.1, 8.9);
		a *= 0.5;
	}
	return v;
}

// Rodrigues: gira v alrededor del eje unitario k.
vec3 gira(vec3 v, vec3 k, float a) {
	float c = cos(a);
	float s = sin(a);
	return v * c + cross(k, v) * s + k * dot(k, v) * (1.0 - c);
}

void vertex() {
	v_obj = VERTEX;
	v_custom = INSTANCE_CUSTOM;
	// Volteo lento, cada roca con su eje y su ritmo. Sin esto un campo de
	// veinte mil piedras parece una foto.
	float h = INSTANCE_CUSTOM.a;
	vec3 eje = normalize(vec3(fract(h * 7.31) - 0.5, fract(h * 3.17) - 0.5, fract(h * 5.93) - 0.5) + vec3(1e-3));
	float a = TIME * spin * (0.4 + fract(h * 11.7) * 1.2) * (fract(h * 2.3) < 0.5 ? -1.0 : 1.0) + h * 40.0;
	VERTEX = gira(VERTEX, eje, a);
	NORMAL = gira(NORMAL, eje, a);
	TANGENT = gira(TANGENT, eje, a);
	BINORMAL = gira(BINORMAL, eje, a);
	v_eje = eje;
	v_ang = a;
}

void fragment() {
	vec3 p = v_obj * detail_scale + vec3(v_custom.a * 97.0);

	float grain = fbm3(p);
	float pits = abs(fbm3(p * 1.9 + 7.0) * 2.0 - 1.0);
	float cavity = smoothstep(0.62, 0.12, grain + pits * 0.35);
	vec3 albedo;
	float ao = 1.0 - cavity * 0.55;

	if (horneada) {
		vec3 atlas = texture(normal_atlas, UV).rgb;
		// Godot rehace el azul de la normal a partir de rojo y verde.
		NORMAL_MAP = vec3(atlas.rg, 1.0);
		float occ = mix(0.3, 1.0, atlas.b);
		albedo = mix(v_custom.rgb, crevice_color, cavity * (grano_extra ? 0.8 : 0.45)) * (0.45 + 0.55 * occ);
		ao = occ;
	} else {
		albedo = mix(v_custom.rgb, crevice_color, cavity * 0.8);
	}
	if (!horneada || grano_extra) {
		// Relieve barato: gradiente del mismo ruido en tres muestras.
		float e = 0.08;
		float gx = fbm3(p + vec3(e, 0.0, 0.0)) - grain;
		float gy = fbm3(p + vec3(0.0, e, 0.0)) - grain;
		float gz = fbm3(p + vec3(0.0, 0.0, e)) - grain;
		// A vista sin arrastrar la escala de la instancia (una roca de 300 m
		// no debe tener un relieve 300 veces mas fuerte).
		vec3 g = gira(vec3(gx, gy, gz), normalize(v_eje), v_ang);
		vec3 gv = mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * g);
		vec3 bump = gv / max(length(gv), 1e-6) * length(g) * detail_strength * 9.0;
		NORMAL = normalize(NORMAL - (bump - NORMAL * dot(NORMAL, bump)));
	}

	// Calima: exponencial con la distancia, reforzada a contraluz.
	float dist = length(VERTEX);
	float haze = haze_max * (1.0 - exp(-dist * haze_density));
	vec3 world_dir = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float contraluz = pow(max(dot(world_dir, normalize(sun_dir)), 0.0), 6.0);
	vec3 bruma = haze_color * haze_energy * (1.0 + contraluz * backlight);

	ALBEDO = albedo * (1.0 - haze);
	ROUGHNESS = rock_roughness;
	METALLIC = 0.04;
	SPECULAR = 0.35 * (1.0 - haze);
	EMISSION = bruma * haze;
	AO = ao;
	AO_LIGHT_AFFECT = 0.6;
}
