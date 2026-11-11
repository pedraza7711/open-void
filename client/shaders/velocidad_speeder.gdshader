shader_type canvas_item;

// SENSACION DE VELOCIDAD DEL SPEEDER (primera persona, Speeder.gd)
//
// Todo crece con `fuerza` (0 parado, 1 a 200 km/h) y deja el centro limpio,
// que es donde se mira al conducir:
//  - desenfoque radial: los bordes se estiran hacia fuera (zoom blur);
//  - aberracion cromatica en la periferia (rojo y azul se separan);
//  - lineas de velocidad: estelas finas que salen del centro hacia el borde;
//  - viñeta: el borde se oscurece un poco, el tunel de la velocidad.

uniform sampler2D pantalla : hint_screen_texture, filter_linear_mipmap;
uniform float fuerza : hint_range(0.0, 1.0) = 0.0;
// Punto de fuga: donde cae en pantalla la direccion de marcha (Speeder.gd lo
// mueve al girar la cabeza; mirando al frente, algo por encima del centro).
uniform vec2 fuga = vec2(0.5, 0.46);
uniform float lineas : hint_range(0.0, 1.0) = 1.0;

const int MUESTRAS = 14;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspecto = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 d = uv - fuga;
	vec2 da = d * vec2(aspecto, 1.0);
	float r = length(da);
	// Donde actua: nada en el centro, de lleno en el borde.
	float borde = smoothstep(0.12, 0.75, r) * fuerza;

	// Desenfoque radial con aberracion: cada canal se estira un poco distinto.
	vec3 col = vec3(0.0);
	float largo = 0.075 * borde;
	for (int i = 0; i < MUESTRAS; i++) {
		float t = float(i) / float(MUESTRAS - 1);
		// Con el punto de fuga fuera de pantalla (mirando de lado) `d` es largo:
		// se limita para que la estela no se dispare.
		vec2 paso = d / max(length(d), 0.001) * min(length(d), 0.6) * largo * t;
		col.r += textureLod(pantalla, uv - paso * 1.12, 0.0).r;
		col.g += textureLod(pantalla, uv - paso, 0.0).g;
		col.b += textureLod(pantalla, uv - paso * 0.88, 0.0).b;
	}
	col /= float(MUESTRAS);

	// Lineas de velocidad: el angulo se parte en 220 sectores; en algunos
	// (al azar) corre un trazo que sale hacia el borde, cada uno a su ritmo.
	float a = atan(da.y, da.x) / 6.2831853 + 0.5;
	float celda = a * 220.0;
	float id = floor(celda);
	float rnd = hash(id);
	float hay = step(0.72, rnd);
	float fino = smoothstep(0.5, 0.18, abs(fract(celda) - 0.5));
	float corre = fract(r * (2.0 + rnd * 2.0) - TIME * (1.6 + rnd * 2.4) + rnd * 7.0);
	float trazo = smoothstep(0.0, 0.05, corre) * smoothstep(0.32, 0.1, corre);
	float linea = hay * fino * trazo * smoothstep(0.22, 0.8, r) * fuerza * fuerza * lineas;
	// Siempre aclaran (mezclar con un blanco fijo las oscurecia sobre el cielo).
	col = mix(col, col * 1.3 + vec3(0.2, 0.22, 0.25), linea * 0.6);

	// Viñeta.
	col *= 1.0 - fuerza * 0.38 * smoothstep(0.35, 1.0, r);
	COLOR = vec4(col, 1.0);
}
