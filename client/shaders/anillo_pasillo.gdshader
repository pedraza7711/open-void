shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// ============================================================
//  ANILLOS DEL PASILLO DE APROXIMACION (PasilloAproximacion.gd)
//
//  Aros de luz en el aire que marcan la senda hasta la plataforma. Un
//  pulso los recorre hacia la ciudad, como las luces de entrada de una
//  pista, para que se lea hacia donde va la senda desde lejos.
//
//  Se apagan al acercarse: atravesarlos no deslumbra ni tapa la cabina.
// ============================================================

uniform vec3 color : source_color = vec3(0.30, 1.0, 0.75);
uniform float fuerza = 1.6;
// Velocidad del pulso (recorridos por segundo).
uniform float ritmo = 0.45;
// 0..1 a lo largo de la senda: el pulso los enciende en orden.
instance uniform float fase = 0.0;
// 1 encendido; 0.25 en espera (ambar y quieto lo pone el script).
instance uniform float encendido = 1.0;

void fragment() {
	float dist = length(VERTEX);
	float cerca = smoothstep(18.0, 120.0, dist);
	float pulso = fract(TIME * ritmo - fase);
	pulso = smoothstep(0.0, 0.08, pulso) * (1.0 - smoothstep(0.08, 0.30, pulso));
	// Lejos los aros se quedan finos y la suma de pixeles los apaga: se
	// refuerzan con la distancia para que la senda se lea desde la entrada.
	float lejos = 1.0 + smoothstep(600.0, 4000.0, dist) * 2.0;
	vec3 c = color * fuerza * (0.35 + 1.4 * pulso) * cerca * lejos * encendido;
	ALBEDO = c;
}
