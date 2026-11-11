// LA MARAVILLA PEGADA AL SUELO (24/10/2026)
//
// El modelo se hizo sobre un llano. MaravillasPlaneta._rejilla mide en otro hilo el relieve alrededor
// en una rejilla alineada con el modelo (en el rectangulo relieve_rect: x0, z0, x1, z1, en unidades del
// modelo; lo que sube o baja cada punto respecto del centro) y la pasa como textura: aqui la parte de
// abajo (hasta relieve_alto) sube o baja con ella y lo de arriba se queda rigido. La misma cuenta hace
// la colision (MaravillasPlaneta._adapta_caras).

uniform sampler2D relieve : filter_linear, repeat_disable;
uniform vec4 relieve_rect = vec4(0.0);   // x0, z0, x1, z1 (todo 0: sin relieve)
uniform float relieve_alto = 10.0;       // hasta esta altura del modelo se pega al suelo

float adapta_dy(vec3 v) {
	vec2 tam = relieve_rect.zw - relieve_rect.xy;
	if (tam.x <= 0.0 || v.y >= relieve_alto) {
		return 0.0;
	}
	float w = 1.0 - smoothstep(relieve_alto * 0.35, relieve_alto, v.y);
	vec2 uv = clamp((v.xz - relieve_rect.xy) / tam, 0.0, 1.0);
	// Los puntos de la rejilla van en las esquinas (i / (N - 1)); los texeles, en sus centros.
	vec2 n = vec2(textureSize(relieve, 0));
	uv = (uv * (n - 1.0) + 0.5) / n;
	return textureLod(relieve, uv, 0.0).r * w;
}
