// El material de las piezas de las bases del desierto (BaseDesierto.gd lo pone
// en lugar del StandardMaterial3D de hormigon, chapa y metal que trae el .glb).
//
// Lo que les falta a unas cajas de color liso para parecer hormigon y chapa que
// llevan años al sol y a la arena:
//   - variacion de tono triplanar (manchas grandes y grano fino), en
//     coordenadas de la PIEZA: dos modulos iguales no se manchan igual porque
//     cada uno va desplazado por su posicion en el MultiMesh;
//   - chorretones verticales en las caras de los lados;
//   - polvo: una franja al pie de cada pieza (sube irregular) y arena posada en
//     las caras que miran arriba.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(0.5, 0.46, 0.4, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D ruido : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float escala = 0.11;
uniform float variacion : hint_range(0.0, 1.0) = 0.6;
uniform float suciedad : hint_range(0.0, 1.0) = 0.55;
uniform float chorretones : hint_range(0.0, 1.0) = 0.45;
uniform vec4 color_polvo : source_color = vec4(0.56, 0.41, 0.28, 1.0);
uniform vec4 color_mugre : source_color = vec4(0.16, 0.13, 0.11, 1.0);
// Pueblos del desierto (PuebloDesierto.gd): el albedo de cada cara viene en el
// color de vertice (lineal) y la suciedad en su alfa; un solo material para
// toda la pieza (blender_pueblo_kit.py, _une_materiales).
uniform bool color_vertice = false;
// Donde empieza el polvo al pie (y de la pieza). En el mar (pueblos_mar.js) las plataformas tienen el
// origen en la CUBIERTA y el casco por debajo: ahi el pie es la linea de flotacion (salitre), -2,6.
uniform float pie_desde = 0.0;
// Bases de la nieve (pueblos_nieve.js): en vez de polvo, NIEVE posada en las caras que
// miran arriba y escarcha al pie; el alfa del color de vertice dice cuanta se le pega.
uniform bool nieve = false;
uniform vec4 color_nieve : source_color = vec4(0.80, 0.85, 0.93, 1.0);

varying vec3 p_obj;
varying vec3 n_obj;
varying vec3 desfase;
varying vec4 col_v;

void vertex() {
	p_obj = VERTEX;
	n_obj = NORMAL;
	// La posicion de la instancia (o de la pieza): cada copia, manchas distintas
	desfase = MODEL_MATRIX[3].xyz * 0.37;
	col_v = COLOR;
}

float tri(vec3 p, vec3 w, float s) {
	return texture(ruido, p.yz * s).r * w.x + texture(ruido, p.xz * s).r * w.y + texture(ruido, p.xy * s).r * w.z;
}

void fragment() {
	vec3 w = pow(abs(n_obj), vec3(4.0));
	w /= (w.x + w.y + w.z + 1e-5);
	vec3 p = p_obj + desfase;
	float grande = tri(p, w, escala);
	float fino = tri(p, w, escala * 6.0);
	vec3 base = color_vertice ? col_v.rgb : albedo.rgb;
	float suc = color_vertice ? col_v.a : suciedad;
	vec3 c = base * mix(1.0 - 0.3 * variacion, 1.0 + 0.18 * variacion, grande) * mix(0.9, 1.06, fino);
	// Chorretones: ruido estirado en vertical, solo en los lados
	float lado = 1.0 - w.y;
	float h = texture(ruido, vec2((p.x + p.z) * 0.9, p.y * 0.04)).r;
	float ch = smoothstep(0.58, 0.86, h) * chorretones * lado;
	c = mix(c, c * color_mugre.rgb * 3.0, ch * 0.55);
	// Polvo al pie (sube irregular hasta ~2,5 m) y arena posada encima
	float pie = 1.0 - smoothstep(pie_desde, pie_desde + 1.0 + grande * 2.2, p_obj.y);
	float encima = w.y * smoothstep(0.35, 0.75, grande) * step(0.0, n_obj.y);
	float polvo = clamp(pie * suc + encima * suc * 0.3, 0.0, 0.85);
	if (nieve) {
		// nieve en lo que mira arriba (a manchas) y escarcha subiendo desde el pie
		float arriba = smoothstep(0.55, 0.9, n_obj.y) * smoothstep(0.25, 0.6, grande + 0.15);
		float esc = 1.0 - smoothstep(0.0, 0.35 + grande * 1.1, p_obj.y);
		polvo = clamp(arriba * suc * 1.8 + esc * suc * 0.9, 0.0, 0.92);
		c = mix(c, color_nieve.rgb * mix(0.92, 1.04, fino), polvo);
	} else {
		c = mix(c, color_polvo.rgb * mix(0.85, 1.05, fino), polvo);
	}
	ALBEDO = c;
	ROUGHNESS = clamp(roughness + polvo * 0.2, 0.0, 1.0);
	METALLIC = metallic * (1.0 - polvo);
}
