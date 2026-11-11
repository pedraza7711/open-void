// ============================================================
//  CAMPO DE NUBES - FUNCION COMPARTIDA
//
//  La usan dos shaders:
//
//    planet_clouds_vol.gdshader  dibuja las nubes
//    planet_biomes.gdshader      proyecta su sombra en el suelo
//
//  Va en un include por la misma razon que el terreno: si cada uno
//  llevase su copia, la sombra acabaria cayendo donde no hay nube en
//  cuanto alguien retocase la cobertura en un solo sitio.
//
//  A diferencia del terreno, aqui NO hay paridad con el servidor que
//  mantener: las nubes son puramente esteticas.
// ============================================================


// Cobertura: donde hay nubes y donde hay claros.
//
// Procedural y no por textura A PROPOSITO. Una textura 3D de 64 celdas
// se repetiria unas setenta veces alrededor del planeta y el patron se
// veria desde orbita. Esto son cuatro senos deformados: no se repite y
// cuesta menos que una muestra.
float cf_coverage(vec3 n, float seed_offset, float coverage) {
	vec3 q = n * 3.1 + vec3(seed_offset);
	q += vec3(
		sin(q.y * 1.7 + 2.1) * cos(q.z * 1.3),
		sin(q.z * 1.9 + 4.3) * cos(q.x * 1.1),
		sin(q.x * 2.3 + 1.7) * cos(q.y * 1.5)) * 0.7;

	float f = sin(q.x * 1.4) * cos(q.z * 1.2)
		+ 0.5 * sin(q.z * 2.7 + q.y * 2.1) * cos(q.x * 2.3);
	f = clamp(f / 1.5 * 0.5 + 0.5, 0.0, 1.0);

	// Bandas de circulacion: mas nubes a media latitud. Suaves, no
	// dominantes: con un contraste fuerte el planeta salia con dos
	// franjas de nubes y el resto despejado.
	float banda = 0.80 + 0.20 * sin(n.y * 5.4 + 1.1);
	return clamp(f * banda * 1.25 + (coverage - 0.5) * 1.4, 0.0, 1.0);
}


// Deriva de la capa. Compartida para que la sombra se mueva con la nube.
vec3 cf_wind(float tiempo, float wind_speed) {
	return vec3(tiempo * wind_speed, 0.0, tiempo * wind_speed * 0.6);
}


// Tiempo LOCAL, en metros: donde se agrupan las nubes dentro de la
// cobertura del planeta. 0 = claro, 1 = cielo cargado.
//
// La cobertura de arriba va en la DIRECCION y su dibujo mide un tercio
// del planeta: en uno de 7 km son manchas de 10 km, pero en un gigante de
// 200 km son cientos de km de lo mismo, y desde el aire se veia una
// alfombra uniforme de copos iguales hasta el horizonte. Esto añade
// sistemas de 8-30 km, igual en cualquier planeta: claros, bancos sueltos
// y frentes cerrados. Dos muestras de la textura de forma a escalas
// grandes y giradas, que no dejan ver su repeticion.
float cf_tiempo(vec3 rel, sampler3D shape_noise, vec3 viento) {
	float a = texture(shape_noise, (rel.yzx + viento * 0.3) / 27000.0).r;
	float b = texture(shape_noise, (rel.zxy * 0.83 + viento * 0.6) / 9300.0).r;
	return smoothstep(0.30, 0.70, a * 0.62 + b * 0.38);
}


// Densidad SIN erosion: la forma gruesa de la nube.
//
// La erosion de detalle solo hace falta para dibujar el borde de cerca;
// para saber si un punto del suelo esta a la sombra sobra, y ahorra la
// mitad de las muestras.
//
// rel: posicion relativa al centro del planeta.
float cf_density(vec3 rel, sampler3D shape_noise, vec3 viento,
		float cloud_bottom, float cloud_top, float shape_scale,
		float seed_offset, float coverage) {
	float r = length(rel);
	float h = (r - cloud_bottom) / max(cloud_top - cloud_bottom, 1.0);
	if (h < 0.0 || h > 1.0) { return 0.0; }

	vec3 n = rel / r;
	float cov = cf_coverage(n, seed_offset, coverage);
	if (cov <= 0.01) { return 0.0; }
	float w = cf_tiempo(rel, shape_noise, viento);
	// Centrado en 0,5: la cobertura media del planeta no cambia.
	cov = clamp(cov + (w - 0.5) * 0.9, 0.0, 1.0);
	if (cov <= 0.01) { return 0.0; }

	// Perfil vertical: base plana y cima redondeada, que es la silueta
	// del cumulo. La cima sube con el tiempo local: en los claros, copos
	// bajos y chatos; en los frentes, torres. Con una sola altura todas
	// las nubes salian cortadas por el mismo techo.
	float cima = mix(0.55, 1.0, w);
	float grad = smoothstep(0.0, 0.14, h) * (1.0 - smoothstep(cima * 0.5, cima, h));

	float base = texture(shape_noise, (rel + viento) / shape_scale).r;
	// Segunda escala, girada, para romper la repeticion de la textura.
	float base2 = texture(shape_noise,
		(rel.zxy * 0.41 + viento * 0.5) / (shape_scale * 0.37)).r;
	base = base * 0.68 + base2 * 0.32;

	// La cobertura REESCALA el ruido, no se le resta despues: restando,
	// hacen falta valores de base altisimos y el cielo sale despejado.
	float d = clamp((base - (1.0 - cov)) / max(cov, 0.001), 0.0, 1.0);
	return d * grad;
}
