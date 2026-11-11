extends SceneTree

# El piloto tiene que pisar la plataforma que VE:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/hangar_plataforma.gd
#
# La colision del hangar se hornea en espacio de mundo, una sola vez, al
# montarlo. La plataforma del ascensor se mueve, asi que su colision vive
# en un nodo aparte que se desplaza con ella... y ahi esta el problema: el
# desplazamiento se calculaba dando por hecho que en el momento del
# horneado el ascensor estaba ABAJO. En el juego no lo esta: el hangar se
# monta al acercarse volando, con el ascensor arriba esperando la nave.
#
# El caso que importa es justo ese, el del juego: montar con el ascensor
# ARRIBA y bajarlo despues. Lo que se mide es la cota a la que se queda el
# piloto comparada con la cara superior de la plataforma DIBUJADA.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Piloto = preload("res://scripts/PilotoAPie.gd")

# Cara superior del cuerpo de la plataforma respecto al nodo del ascensor.
const CARA := 0.65

var fallos := 0
var _casos: Array = ["monta_arriba_y_baja", "monta_abajo_y_sube"]
var _idx := -1
var _fase := ""
var _reloj := 0
var _mundo: Node3D = null
var _hangar: Node3D = null
var _piloto: CharacterBody3D = null
var _arriba: Vector3 = Vector3.UP


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	_mundo = Node3D.new()
	get_root().add_child(_mundo)


func _process(_d: float) -> bool:
	_reloj += 1

	if _fase == "":
		_idx += 1
		if _idx >= _casos.size():
			print("")
			print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
			quit(0 if fallos == 0 else 1)
			return true
		_prepara(_casos[_idx])
		_fase = "mueve"
		_reloj = 0
		return false

	if _fase == "mueve":
		# El ascensor tarda RECORRIDO_S; se le dan de sobra. El estado se
		# le pasa a mano, que es lo que hace la ciudad cada fotograma.
		var posada: bool = _casos[_idx] == "monta_arriba_y_baja"
		_hangar.actualiza(posada, 1.0 / 60.0)
		if _reloj < 480:
			return false
		# Y se suelta al piloto sobre el centro de la plataforma.
		var y_dibujada: float = _hangar._elevador.position.y
		var cara_mundo: float = (y_dibujada + CARA) * Hangar.ESCALA
		_piloto = Piloto.new()
		_mundo.add_child(_piloto)
		_piloto.aparece(_hangar.global_position + _arriba * (cara_mundo + 5.0),
			_arriba, Vector3.RIGHT)
		_fase = "cae"
		_reloj = 0
		return false

	if _fase == "cae":
		if _reloj < 120:
			return false
		var y_dibujada: float = _hangar._elevador.position.y
		var cara_mundo: float = (y_dibujada + CARA) * Hangar.ESCALA
		var altura: float = (_piloto.global_position - _hangar.global_position).dot(_arriba)
		comprueba("se apoya donde se dibuja la plataforma",
			absf(altura - cara_mundo) < 0.6,
			"pisa a %.2f, la plataforma esta a %.2f" % [altura, cara_mundo])
		comprueba("y esta de pie sobre algo", _piloto.is_on_floor())
		_limpia()
		_fase = ""
		return false

	return false


func _prepara(caso: String) -> void:
	print("")
	print("--- ", caso, " ---")
	# Vertical inclinada y base ZURDA, como la de una ciudad de verdad.
	_arriba = Vector3(0.42, 0.68, -0.60).normalized()
	var eje := Vector3.UP if absf(_arriba.y) < 0.9 else Vector3.RIGHT
	var der := eje.cross(_arriba).normalized()
	var soporte := Node3D.new()
	_mundo.add_child(soporte)
	soporte.transform = Transform3D(Basis(der, _arriba, _arriba.cross(der)), Vector3.ZERO)

	_hangar = Hangar.new()
	soporte.add_child(_hangar)
	# El estado del ascensor ANTES de montar: es lo que decide en que
	# posicion se hornea su colision.
	if caso == "monta_abajo_y_sube":
		_hangar._pos = 1.0
		_hangar._objetivo = 1.0
	_hangar.monta()


func _limpia() -> void:
	if is_instance_valid(_piloto):
		_piloto.queue_free()
	if is_instance_valid(_hangar) and _hangar.get_parent():
		_hangar.get_parent().queue_free()
	_piloto = null
	_hangar = null
