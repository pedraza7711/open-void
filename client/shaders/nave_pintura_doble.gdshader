shader_type spatial;
render_mode cull_disabled;

// La pintura de la Freelancer a dos caras: para las piezas que NaveInterior
// construye sin cuidar el sentido de giro (el hueco de la puerta, rellenos).
#include "res://shaders/nave_pintura.gdshaderinc"
