// LA ROCA DE LAS CUEVAS (28/10/2026), CuevasPlaneta.gd
//
// El kit cu_ trae la roca en gris en el color de vértice "Col" (lo claro y lo oscuro de cada faceta).
// Con un gris igual en todos los planetas la boca parecía pegada encima de la ladera, así que:
//   - el gris solo da la luz de cada faceta; el color es el de la roca del planeta (`tinte_roca`);
//   - las caras que miran arriba se cubren de tierra del color del suelo de alrededor (`color_suelo`)
//     y la base se empolva hasta `polvo_alto`, roto con ruido para que no haya una raya;
//   - dentro (los tramos y las salas) solo el tinte: cubre_fuerza y polvo_fuerza a 0.
//   - fuera, la boca se hunde en la ladera (`relieve`, lo que sube o baja el terreno bajo cada punto del
//     modelo): salvo alrededor de la entrada, lo que asoma por encima del suelo más de `asoma` m se
//     aplasta contra la ladera (queda una capa de roca), y el monte la tapa en vez de quedar encima como
//     un pedrusco; además, lejos de la entrada todo se hunde `hunde` m, y donde la ladera cae por debajo
//     de la base, la parte de abajo baja con ella (`pega_alto`). La colisión hace la misma cuenta (CuevasPlaneta._hunde_caras).
// Por las dos caras: en la junta de dos piezas, con el ojo en el plano, se veía por detrás de la pared.

shader_type spatial;
render_mode cull_disabled;

uniform vec3 tinte_roca : source_color = vec3(0.42, 0.38, 0.34);
uniform vec3 color_suelo : source_color = vec3(0.55, 0.42, 0.24);
uniform float gris_medio = 0.10;          // el color de vértice medio del kit (lo que vale "1")
uniform float cubre_fuerza = 0.0;         // tierra en lo que mira arriba
uniform float polvo_alto = 3.0;           // m desde la base del modelo
uniform float polvo_fuerza = 0.0;
uniform float base_y = -3.8;              // la cota más baja del modelo
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform float escala = 0.35;
uniform sampler2D relieve : filter_linear, repeat_disable;
uniform vec4 relieve_rect = vec4(0.0);    // x0, z0, x1, z1 en el modelo (todo 0: sin hundir)
uniform float entrada_x = 0.0;            // la entrada se respeta: x del umbral
uniform float asoma = 2.5;                // m de roca que quedan sobre la ladera (CuevasPlaneta.ASOMA)
uniform float hunde = 5.0;                // m que baja todo lo que está lejos de la entrada (CuevasPlaneta.HUNDE)
uniform float aplasta = 0.45;             // lo que sobra se queda en esta fracción (CuevasPlaneta.APLASTA)
uniform float pega_alto = 10.0;           // m de abajo del modelo que bajan hasta el suelo (CuevasPlaneta.PEGA_ALTO)

varying vec3 p_mod;
varying vec3 n_mod;

float suelo_bajo(vec2 xz) {
	vec2 tam = relieve_rect.zw - relieve_rect.xy;
	vec2 uv = clamp((xz - relieve_rect.xy) / tam, 0.0, 1.0);
	vec2 n = vec2(textureSize(relieve, 0));
	uv = (uv * (n - 1.0) + 0.5) / n;
	return textureLod(relieve, uv, 0.0).r;
}

// Cuánto se respeta el modelo: 1 en la entrada (el arco y la cara), 0 en el resto.
float respeta(vec3 v) {
	return (1.0 - smoothstep(8.0, 13.0, abs(v.x - entrada_x))) * (1.0 - smoothstep(5.0, 12.0, v.z));
}

void vertex() {
	if (relieve_rect.z > relieve_rect.x) {
		// lejos de la entrada todo baja (se mete bajo el monte sin perder la forma; aplastar más
		// abría un agujero), y lo que aún asoma demasiado se aplasta un poco
		// donde la ladera cae por debajo de la base del modelo (delante, cuesta abajo), lo de abajo baja
		// con ella: si no, las rocas del pie quedaban en el aire
		float bajo = min(suelo_bajo(VERTEX.xz), 0.0);
		VERTEX.y += bajo * (1.0 - smoothstep(0.0, pega_alto, VERTEX.y - base_y));
		float r = respeta(VERTEX);
		VERTEX.y -= hunde * (1.0 - r);
		float h = suelo_bajo(VERTEX.xz) + asoma;
		float sobra = VERTEX.y - h;
		if (sobra > 0.0) {
			float k = mix(aplasta, 1.0, r);
			VERTEX.y = h + sobra * k;
			NORMAL = normalize(vec3(NORMAL.x, NORMAL.y / k, NORMAL.z));
		}
	}
	p_mod = VERTEX;
	n_mod = NORMAL;
}

float triplanar(vec3 p, vec3 n, float k) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	return texture(ruido, p.yz * k).r * w.x + texture(ruido, p.xz * k).r * w.y + texture(ruido, p.xy * k).r * w.z;
}

void fragment() {
	// La normal, siempre hacia quien mira: en algunas caras de las piezas (las curvas, junto al portal)
	// viene volteada y la linterna no las alumbraba; se veían como medias lunas negras en las juntas.
	if (dot(NORMAL, VIEW) < 0.0) {
		NORMAL = -NORMAL;
	}
	vec3 n = normalize(n_mod);
	float g = triplanar(p_mod, n, escala);
	float g2 = triplanar(p_mod, n, escala * 0.21);       // manchas grandes, para romper la tierra
	vec3 luz = COLOR.rgb / gris_medio;
	vec3 roca = tinte_roca * luz * (0.75 + 0.45 * g);
	float arriba = smoothstep(0.5, 0.85, n.y) * cubre_fuerza;
	float base = (1.0 - smoothstep(0.0, polvo_alto, p_mod.y - base_y + (g2 - 0.85) * 2.5)) * polvo_fuerza;
	float tierra = smoothstep(0.3, 0.7, max(arriba, base) + (g2 - 0.85) * 0.9);
	ALBEDO = mix(roca, color_suelo * (0.8 + 0.35 * g), tierra);
	ROUGHNESS = mix(0.9, 1.0, tierra);
}
