shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// ============================================================
//  BRUMA DEL CINTURON
//
//  Lienzos grandes siempre de cara a la camara, con una nube de ruido
//  dentro. Sumados a lo largo del campo dan el velo azulado por el que
//  serpentea el cinturon en las referencias. A contraluz brillan mas.
//  Se apagan al acercarse (para no atravesar un cartel plano) y donde
//  cortan una roca o una nave (particula blanda con la profundidad).
//
//  INSTANCE_CUSTOM: rgb = color, a = semilla.
// ============================================================

uniform float intensity = 0.06;
uniform vec3 sun_dir = vec3(0.0, 0.5, -1.0);
uniform float backlight = 3.0;
uniform float soft_distance = 60.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
// Ruido sin costuras precalculado (CampoAsteroides): mucho mas barato que
// un fbm por pixel en carteles que se solapan por decenas.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec4 v_custom;
varying float v_size;
varying vec3 v_center_view;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	v_size = length(MODEL_MATRIX[0].xyz);
	// Cartel: se conserva el centro y la escala de la instancia y se
	// orienta con la camara.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * v_size,
		INV_VIEW_MATRIX[1] * v_size,
		INV_VIEW_MATRIX[2] * v_size,
		MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_center_view = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	if (r > 1.0) { discard; }

	vec2 q = uv * 0.45 + vec2(v_custom.a * 3.7, v_custom.a * 1.1);
	vec2 warp = texture(noise_tex, q * 0.6 + 0.37).rg - 0.5;
	float n = texture(noise_tex, q + warp * 0.35).r;
	float cloud = smoothstep(0.32, 0.85, n) * pow(1.0 - r, 1.6);
	if (cloud < 0.004) { discard; }

	// Cerca de la camara se desvanece: dentro de la nube no hay cartel.
	float cam_d = length(v_center_view);
	float cerca = smoothstep(v_size * 0.25, v_size * 0.9, cam_d);

	// Particula blanda contra la geometria opaca.
	float z_scene = texture(depth_tex, SCREEN_UV).r;
	vec4 vpos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z_scene, 1.0);
	float d_scene = -vpos.z / vpos.w;
	float blanda = clamp((d_scene - (-VERTEX.z)) / soft_distance, 0.0, 1.0);

	vec3 world_dir = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float contraluz = pow(max(dot(world_dir, normalize(sun_dir)), 0.0), 4.0);

	ALBEDO = v_custom.rgb * cloud * cerca * blanda * intensity * (1.0 + contraluz * backlight);
}
