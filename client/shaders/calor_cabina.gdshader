shader_type canvas_item;

// ============================================================
//  CALOR DE LA REENTRADA EN LA CABINA (CalorCabina.gd)
//
//  Sobre la imagen ya hecha: calima que tiembla subiendo, bordes al rojo
//  y el color entero calentandose. `calor` es lo caliente del casco (lento),
//  `plasma` el roce de ahora (rapido) y `parpadeo` el latido del fuego.
// ============================================================

uniform sampler2D pantalla : hint_screen_texture, repeat_disable, filter_linear;
uniform float calor : hint_range(0.0, 1.0) = 0.0;
uniform float plasma : hint_range(0.0, 1.0) = 0.0;
uniform float parpadeo = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspecto = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;

	// --- Calima ---
	// Celdas altas y estrechas que suben: el aire caliente asciende. Mas
	// fuerte abajo (tablero) y en los lados (montantes), casi nada arriba
	// en el centro, que es por donde se mira.
	vec2 q = vec2(uv.x * aspecto * 7.0, uv.y * 4.0 + TIME * 1.7);
	float n1 = ruido(q) + 0.5 * ruido(q * 2.3 + vec2(5.2, TIME * 1.1));
	float n2 = ruido(q + vec2(17.0, 3.0)) + 0.5 * ruido(q * 2.1 + vec2(1.7, TIME * 1.3));
	float abajo = smoothstep(0.25, 1.0, uv.y);
	float lados = smoothstep(0.25, 0.5, abs(uv.x - 0.5));
	float zona = clamp(0.25 + abajo * 0.8 + lados * 0.5, 0.0, 1.0);
	float fuerza = (calor * 0.0045 + plasma * 0.0035) * zona;
	vec2 desv = (vec2(n1, n2) - 0.75) * fuerza;
	vec3 c = texture(pantalla, uv + desv).rgb;

	// --- Color caliente ---
	// Menos azul, algo mas de rojo: la cabina a 50 grados.
	vec3 caliente = c * vec3(1.10, 0.96, 0.78) + vec3(0.025, 0.006, 0.0);
	c = mix(c, caliente, clamp(calor * 0.9 + plasma * 0.3, 0.0, 1.0));

	// --- Brasa en los bordes ---
	vec2 d = (uv - 0.5) * vec2(aspecto, 1.0) / max(aspecto, 1.0);
	float vin = smoothstep(0.32, 0.78, length(d * vec2(1.0, 1.35)));
	// Lenguas que suben por los bordes, no un marco liso.
	float lenguas = ruido(vec2(uv.x * 9.0, uv.y * 3.0 + TIME * 2.4)) * 0.6 + 0.6;
	float brasa = vin * lenguas * (calor * 0.55 + plasma * 0.45 * parpadeo);
	vec3 col_brasa = mix(vec3(0.85, 0.12, 0.02), vec3(1.0, 0.55, 0.15), lenguas - 0.6);
	c = mix(c, c * 0.6 + col_brasa, clamp(brasa, 0.0, 0.85));

	// --- Resplandor del plasma por la cupula ---
	// Llega de arriba y delante: un velo naranja que late.
	float arriba = 1.0 - smoothstep(0.0, 0.55, uv.y);
	c += vec3(1.0, 0.42, 0.12) * plasma * parpadeo * (0.02 + 0.05 * arriba);

	COLOR = vec4(c, 1.0);
}
