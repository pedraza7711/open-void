class_name Ajustes
extends RefCounted

# ============================================================
#  AJUSTES DEL JUEGO (los del mando de eventos)
#
#  Numeros afinables -velocidades, daños, tiempos, volumenes...- que el
#  admin cambia desde el mando (pestaña "Ajustes del juego"). El catalogo,
#  con su explicacion y su valor de fabrica, esta en server/ajustes/; el
#  servidor los manda en s_init y, si cambian con el juego en marcha, en
#  s_ajustes.
#
#  Uso:  Ajustes.f("radio_estatica", ESTATICA)    (decimal)
#        Ajustes.i("speeder_cristales", CRISTALES) (entero)
#  El segundo valor es el de fabrica, que suele ser la constante de
#  siempre: vale mientras no llegue nada del servidor (los bancos sin
#  servidor, o un servidor viejo que no conoce ese ajuste).
#
#  Es una clase estatica y no un autoload para que la puedan usar tambien
#  las funciones estaticas y los bancos que cargan un script suelto.
#  Quien tenga que rehacer algo al cambiar un ajuste compara `version`.
#
#  No confundir con los ajustes del piloto (volumen de su radio, F10...):
#  esos son de cada uno y se guardan en su ordenador.
# ============================================================

static var valores: Dictionary = {}
## Lo que el JUGADOR ha puesto en su panel de opciones (OpcionesControles.gd): manda sobre lo
## del servidor. Solo para los numeros que son cosa de cada uno (el gamepad).
static var jugador: Dictionary = {}
# Sube cada vez que llegan valores distintos.
static var version := 0


static func f(id: String, defecto: float) -> float:
	var x: Variant = jugador.get(id, valores.get(id, null))
	return float(x) if (x is float or x is int) else defecto


static func i(id: String, defecto: int) -> int:
	var x: Variant = jugador.get(id, valores.get(id, null))
	return int(round(float(x))) if (x is float or x is int) else defecto


static func b(id: String, defecto: bool) -> bool:
	var x: Variant = valores.get(id, null)
	return bool(x) if x is bool else defecto


static func pon(nuevos: Variant) -> void:
	if not (nuevos is Dictionary) or nuevos == valores:
		return
	valores = (nuevos as Dictionary).duplicate()
	version += 1
