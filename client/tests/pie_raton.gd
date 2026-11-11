extends SceneTree

# EL RATON MIRA HACIA DONDE SE MUEVE:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/pie_raton.gd
#
# Suena a tonteria y es justo la clase de cosa que no da ningun error, no
# se ve en ninguna captura y hace el modo a pie injugable: el piloto
# giraba al reves, raton a la derecha y la vista a la izquierda.
#
# Se llama a `gira()` y no al manejador de entrada: el manejador exige el
# raton capturado, y un banco sin ventana no puede capturarlo.
#
# Se comprueba contra la base de la CAMARA, no contra un eje del mundo:
# "a la derecha" depende de hacia donde se mire, y el hangar puede estar
# en cualquier punto de la esfera. El lado se mide con el vector derecha
# de ANTES del giro, que es la derecha que tiene el jugador delante.
#
# Y todo desde _process, no desde _initialize: un nodo añadido en
# _initialize todavia no esta en el arbol, su _ready no ha corrido -o
# sea que la camara no existe- y `global_basis` devuelve la identidad
# soltando un error por llamada. El primer intento de este banco medio
# ceros y se quedo colgado.

const Piloto = preload("res://scripts/PilotoAPie.gd")

# Verticales de prueba: la comoda y dos torcidas.
const VERTICALES := [
	Vector3(0.0, 1.0, 0.0),
	Vector3(0.82, 0.31, -0.48),
	Vector3(-0.35, -0.62, 0.70),
]

var fallos := 0
var _mundo: Node3D = null
var _paso := 0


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
	_paso += 1
	if _paso < 2:
		return false

	for v in VERTICALES:
		var arriba: Vector3 = v.normalized()
		print("")
		print("--- vertical (%.2f, %.2f, %.2f) ---" % [arriba.x, arriba.y, arriba.z])

		var p: CharacterBody3D = Piloto.new()
		_mundo.add_child(p)
		var eje := Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT
		var der0 := eje.cross(arriba).normalized()
		p.aparece(Vector3.ZERO, arriba, arriba.cross(der0))

		var mira0: Vector3 = -p.global_basis.z
		var derecha0: Vector3 = p.global_basis.x

		p.gira(Vector2(40.0, 0.0))
		p._orienta()
		var mira1: Vector3 = -p.global_basis.z
		comprueba("raton a la DERECHA, mira a la derecha",
			mira1.dot(derecha0) > 0.05,
			"la vista se ha ido %.3f hacia su derecha" % mira1.dot(derecha0))
		comprueba("y sin salirse del plano del suelo",
			absf(mira1.dot(arriba)) < 0.001,
			"componente vertical %.4f" % mira1.dot(arriba))

		p.gira(Vector2(-40.0, 0.0))
		p._orienta()
		comprueba("y volviendo, recupera el rumbo",
			(-p.global_basis.z).distance_to(mira0) < 0.001)

		p.gira(Vector2(-40.0, 0.0))
		p._orienta()
		var mira2: Vector3 = -p.global_basis.z
		comprueba("raton a la IZQUIERDA, mira a la izquierda",
			mira2.dot(derecha0) < -0.05,
			"la vista se ha ido %.3f hacia su derecha" % mira2.dot(derecha0))

		# Cabeceo: va en la CAMARA, no en el cuerpo, o la capsula dejaria
		# de estar de pie.
		p.gira(Vector2(0.0, 60.0))
		p._orienta()
		var cam: Vector3 = -p.camara.global_basis.z
		comprueba("raton ABAJO, mira abajo", cam.dot(arriba) < -0.05,
			"componente vertical de la mirada %.3f" % cam.dot(arriba))
		p.gira(Vector2(0.0, -120.0))
		p._orienta()
		cam = -p.camara.global_basis.z
		comprueba("raton ARRIBA, mira arriba", cam.dot(arriba) > 0.05,
			"componente vertical de la mirada %.3f" % cam.dot(arriba))
		comprueba("y el cuerpo sigue de pie",
			absf(p.global_basis.y.dot(arriba) - 1.0) < 0.001,
			"arriba del cuerpo por %.4f" % p.global_basis.y.dot(arriba))

		p.queue_free()

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
	return true
