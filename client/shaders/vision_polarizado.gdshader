shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled;

// ============================================================
//  EL CRISTAL DE LA CABINA, POLARIZADO (tercer modo del visor)
//
//  A diferencia de nocturna y termica (vision_cristal.gdshader), este
//  modo NO rehace la imagen: MULTIPLICA lo que ya hay detras. Asi la
//  atmosfera y las nubes -transparentes, que la textura de pantalla de
//  vision_cristal no trae- siguen ahi, solo que filtradas. El cristal es
//  lo mas cercano a la camara y se pinta el ultimo de los transparentes.
//
//  Tres cosas, como un visor electrocromico:
//   - un tinte neutro, algo bronce, de gafas de sol (deja pasar ~30 %:
//     dejando pasar la mitad, el tonemapping se comia la diferencia en
//     lo brillante y el cielo apenas cambiaba);
//   - una MANCHA alrededor del sol que se oscurece mucho mas (el cristal
//     se "tinta" donde le da el sol de frente);
//   - el efecto del polarizador sobre el cielo: el aire dispersado sale
//     polarizado y el cielo se oscurece mas a 90 grados del sol.
//  Y una franja de parasol arriba, como los parabrisas.
// ============================================================

uniform sampler2D profundidad : hint_depth_texture, repeat_disable, filter_nearest;

// Hacia el sol, en coordenadas del mundo (Vector3.ZERO: no hay sol).
uniform vec3 sol = vec3(0.0);
// 1 dentro de una atmosfera (hay cielo dispersado que polarizar).
uniform float en_atmosfera = 1.0;
// Lo que deja pasar el cristal en general, y en el centro de la mancha.
uniform vec3 tinte = vec3(0.32, 0.30, 0.26);
uniform float minimo_sol = 0.02;
// La franja que barre el cristal al cambiar de modo (`barrido` 0 -> 1).
// `entrando` 1: por encima de la franja ya esta polarizado; 0, al reves.
uniform float barrido : hint_range(0.0, 1.0) = 1.0;
uniform float entrando = 1.0;


void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 rayo = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	bool cielo = texture(profundidad, uv).r <= 0.0000001;

	vec3 f = tinte;
	if (dot(sol, sol) > 0.5) {
		float c = dot(rayo, normalize(sol));
		// La mancha: un nucleo muy oscuro y un halo ancho y suave.
		float nucleo = pow(max(c, 0.0), 900.0);
		float halo = pow(max(c, 0.0), 24.0);
		float baja = mix(1.0, minimo_sol / max(tinte.g, 0.01), nucleo);
		baja *= 1.0 - 0.45 * halo;
		f *= baja;
		// El polarizador: el cielo a 90 grados del sol, mas oscuro y
		// mas profundo de color (se va mas el rojo que el azul).
		if (cielo) {
			float s2 = 1.0 - c * c;
			f *= mix(vec3(1.0), vec3(0.50, 0.60, 0.80), s2 * en_atmosfera);
		}
	}
	// Parasol: el borde de arriba del cristal, algo mas tintado.
	f *= mix(1.0, 0.72, smoothstep(0.30, 0.0, uv.y));

	// El cambio de modo: por encima de la franja el modo nuevo, y en el
	// filo una linea oscura (multiplicando no se puede hacer brillar).
	float filo = uv.y - barrido;
	bool polar = (filo < 0.0) == (entrando > 0.5);
	vec3 col = polar ? f : vec3(1.0);
	col *= 1.0 - 0.6 * exp(-abs(filo) * 180.0) * step(barrido, 0.999) * step(0.001, barrido);

	ALBEDO = col;
}
