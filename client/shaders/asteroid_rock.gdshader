shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// ============================================================
//  ROCA ASTEROIDAL PROCEDIMENTAL
//  Desplazamiento de silueta en vertex + detalle triplanar en fragment
//
//  Con `malla_horneada` la silueta ya viene hecha (asteroides de RockForm,
//  RocasMalla.ASTEROIDES_RF, semieje 0,5): no se desplaza nada, se dobla
//  para que mida lo mismo que la esfera desplazada (radio ~1), y el
//  relieve y la oclusion salen del atlas.
// ============================================================

uniform vec3 rock_color : source_color = vec3(0.30, 0.28, 0.26);
uniform vec3 crevice_color : source_color = vec3(0.05, 0.05, 0.06);
uniform vec3 ore_color : source_color = vec3(0.55, 0.45, 0.30);
uniform vec3 ore_emission : source_color = vec3(0.0, 0.0, 0.0);
uniform float ore_emission_energy : hint_range(0.0, 8.0) = 0.0;

uniform float shape_seed = 0.0;
uniform float displacement : hint_range(0.0, 1.0) = 0.42;
uniform float shape_scale : hint_range(0.2, 6.0) = 1.4;
uniform float detail_scale : hint_range(0.5, 40.0) = 9.0;
uniform float detail_strength : hint_range(0.0, 2.0) = 0.85;
uniform float ore_coverage : hint_range(0.0, 1.0) = 0.35;
uniform float rock_roughness : hint_range(0.0, 1.0) = 0.92;
uniform float rock_metallic : hint_range(0.0, 1.0) = 0.10;
uniform bool malla_horneada = false;
// Atlas de RockForm: normal en rojo y verde, oclusion en azul.
uniform sampler2D normal_atlas : hint_default_white, filter_linear_mipmap_anisotropic;

varying vec3 v_local_pos;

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

float fbm(vec3 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		if (i >= octaves) { break; }
		v += a * vnoise(p);
		p = p * 2.07 + vec3(19.3, 47.1, 8.9);
		a *= 0.5;
	}
	return v;
}

// Ruido celular invertido: produce facetas y cantos duros, no bultos blandos.
float faceted(vec3 p) {
	float n = fbm(p, 3);
	return abs(n * 2.0 - 1.0);
}

// Campo de desplazamiento de la silueta. Se evalua tambien en offsets
// tangentes para reconstruir la normal sin recurrir a un mesh pre-horneado.
float shape_field(vec3 dir) {
	vec3 sp = dir * shape_scale + vec3(shape_seed);
	float big = fbm(sp, 4);
	float chips = faceted(sp * 2.6);
	return big * 0.75 + chips * 0.25;
}

// Esfera desplazada por shape_field, con su normal reconstruida.
void desplaza(inout vec3 v, inout vec3 n) {
	vec3 dir = normalize(v);

	float h = shape_field(dir);

	// Base tangente arbitraria pero estable para las diferencias finitas.
	vec3 up = abs(dir.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 t = normalize(cross(up, dir));
	vec3 b = cross(dir, t);

	float eps = 0.035;
	float ht = shape_field(normalize(dir + t * eps));
	float hb = shape_field(normalize(dir + b * eps));

	float amp = displacement;
	v = dir * (1.0 + (h - 0.5) * amp);

	// Reconstruccion de la normal a partir del gradiente del desplazamiento.
	vec3 pt = normalize(dir + t * eps) * (1.0 + (ht - 0.5) * amp);
	vec3 pb = normalize(dir + b * eps) * (1.0 + (hb - 0.5) * amp);
	n = normalize(cross(pt - v, pb - v));
	if (dot(n, dir) < 0.0) { n = -n; }
}

void vertex() {
	if (malla_horneada) {
		VERTEX *= 2.0;
		v_local_pos = VERTEX;
	} else {
		desplaza(VERTEX, NORMAL);
		v_local_pos = VERTEX;
	}
}

void fragment() {
	vec3 p = v_local_pos * detail_scale + vec3(shape_seed * 3.7);

	// Detalle de superficie: picado y cantos.
	float grain = fbm(p, 4);
	float pits = faceted(p * 1.9);

	// Perturbacion de normal por diferencias finitas del campo de detalle.
	float e = 0.06;
	float dx = fbm(p + vec3(e, 0.0, 0.0), 3) - fbm(p - vec3(e, 0.0, 0.0), 3);
	float dy = fbm(p + vec3(0.0, e, 0.0), 3) - fbm(p - vec3(0.0, e, 0.0), 3);
	float dz = fbm(p + vec3(0.0, 0.0, e), 3) - fbm(p - vec3(0.0, 0.0, e), 3);
	// Con malla horneada se suma al atlas: el atlas da la forma de las
	// rocas y este grano el brillo aspero que se ve a pocos metros.
	vec3 bump = vec3(dx, dy, dz) * detail_strength * 3.0;
	NORMAL = normalize(NORMAL - (bump - NORMAL * dot(NORMAL, bump)));

	// Oclusion de grietas barata: las zonas hundidas se oscurecen.
	float cavity = smoothstep(0.65, 0.15, grain + pits * 0.4);

	vec3 albedo = mix(rock_color, crevice_color, cavity * 0.85);
	float occ = 1.0;
	if (malla_horneada) {
		vec3 atlas = texture(normal_atlas, UV).rgb;
		// Godot rehace el azul de la normal a partir de rojo y verde.
		NORMAL_MAP = vec3(atlas.rg, 1.0);
		occ = mix(0.3, 1.0, atlas.b);
		albedo *= 0.45 + 0.55 * occ;
	}

	// Vetas de mineral siguiendo las fracturas de la roca.
	float vein = smoothstep(1.0 - ore_coverage, 1.0 - ore_coverage + 0.12, pits);
	albedo = mix(albedo, ore_color, vein);

	ALBEDO = albedo;
	ROUGHNESS = mix(rock_roughness, rock_roughness * 0.55, vein);
	METALLIC = mix(rock_metallic, min(1.0, rock_metallic + 0.6), vein);
	EMISSION = ore_emission * ore_emission_energy * vein;
	AO = (1.0 - cavity * 0.6) * occ;
	AO_LIGHT_AFFECT = 0.7;
}
