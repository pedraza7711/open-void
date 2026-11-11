extends SceneTree

# SE PUEDE PULSAR LA AVIONICA:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/avionica_botones.gd
#
# SIN --headless, y no por capricho: los botones se apuntan en la lista
# mientras se DIBUJAN, que es lo que garantiza que lo que se ve y lo que
# se puede pulsar sean lo mismo. Sin dibujar no hay botones que probar.
#
# Lo que se mide es la punteria -que apuntar a un boton lo señale y
# apuntar al lado no- y, sobre todo, que un boton APAGADO no se pueda
# pulsar. Eso ultimo es la diferencia entre una avionica y un adorno con
# el que se puede romper la partida: la nave no se puede apagar en vuelo,
# y el boton no puede ofrecerlo.

const Interior = preload("res://scripts/CockpitInterior.gd")
const Avionica = preload("res://scripts/Avionica.gd")

var fallos := 0
var _paso := 0
var _av: Node3D = null
var _cam: Camera3D = null
var _ultimo := ""


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	var vp := get_root()
	vp.size = Vector2i(1280, 720)

	var mundo := Node3D.new()
	vp.add_child(mundo)

	var mi := MeshInstance3D.new()
	mi.mesh = Interior.build()
	var mats: Array = Interior.materials()
	for i in range(mi.mesh.get_surface_count()):
		mi.set_surface_override_material(i, mats[mini(i, mats.size() - 1)])
	mi.extra_cull_margin = 8.0
	mundo.add_child(mi)

	_av = Avionica.new()
	mi.add_child(_av)
	_av.monta(Interior.pantallas())
	_av.pulsado.connect(func(id): _ultimo = id)
	_av.enciende(true)

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.02
	mundo.add_child(_cam)
	_cam.current = true
	_cam.look_at_from_position(Vector3.ZERO, Vector3(0.0, -0.34, 1.0), Vector3.UP)


# Apunta al centro del boton `id` de la pantalla `modo` y devuelve lo que
# queda señalado.
func apunta(modo: String, id: String) -> String:
	for b in _av.botones_de(modo):
		if str(b["id"]) != id:
			continue
		var r: Rect2 = b["rect"]
		var mundo: Vector3 = _av.punto_de(modo, r.position + r.size * 0.5)
		_av.senala(_cam.unproject_position(mundo))
		return _av.senalado()
	return "(no esta)"


func estado(posada: bool, motores: bool, puede: bool, posando: bool,
		objetivo: String) -> void:
	_av.actualiza({
		"velocidad": 40.0, "altura": 200.0, "cabeceo": 0.0, "alabeo": 0.0,
		"rumbo": 0.0, "casco": 90.0, "escudo": 90.0, "blindaje": 90.0,
		"capacitor": 90.0, "bodega": {}, "usado": 0.0, "capacidad": 500.0,
		"creditos": 0.0, "sitio": "PRUEBA", "objetivo": objetivo,
		"distancia": 100.0, "posada": posada, "subiendo": false,
		"posando": posando, "puede_posar": puede, "en_atmosfera": true,
		"perdida": false, "motores": motores, "rango": 9000.0,
		"contactos": [],
	})


func _process(_d: float) -> bool:
	_paso += 1
	# Unos fotogramas para que las pantallas se dibujen: los botones se
	# apuntan al dibujar.
	if _paso == 1:
		estado(false, true, true, false, "Pirata")
		return false
	if _paso < 6:
		return false

	if _paso == 6:
		print("--- Volando ---")
		var ids: Array = []
		for b in _av.botones_de("vuelo"):
			ids.append(str(b["id"]))
		comprueba("volando ofrece POSAR", ids.has("posar"), str(ids))
		comprueba("y no ofrece DESPEGAR", not ids.has("despegar"), str(ids))

		comprueba("apuntar a POSAR lo señala", apunta("vuelo", "posar") == "posar",
			_av.senalado())
		comprueba("apuntar a PARAR lo señala", apunta("vuelo", "parar") == "parar",
			_av.senalado())

		# Y al lado, nada. Se apunta al centro del horizonte artificial,
		# que esta en la misma pantalla y no es un boton.
		_av.senala(_cam.unproject_position(_av.punto_de("vuelo", Vector2(128.0, 56.0))))
		comprueba("apuntar a un instrumento no señala nada",
			_av.senalado() == "", _av.senalado())

		# EL BOTON APAGADO NO SE PUEDE PULSAR. Volando, apagar motores
		# esta prohibido, asi que ni siquiera entra en la lista.
		var ids_n: Array = []
		for b in _av.botones_de("nave"):
			ids_n.append(str(b["id"]))
		comprueba("volando, MOTORES no se puede pulsar",
			not ids_n.has("motores"), str(ids_n))

		# Pulsar de verdad emite el aviso.
		_ultimo = ""
		apunta("vuelo", "parar")
		_av.pulsa()
		comprueba("pulsar PARAR avisa con su id", _ultimo == "parar", _ultimo)

		# Y sin nada señalado no se emite nada: un clic en el paisaje no
		# puede disparar la ultima cosa que se toco.
		_ultimo = ""
		_av.senala(Vector2(4.0, 4.0))
		_av.pulsa()
		comprueba("un clic fuera no pulsa nada", _ultimo == "", _ultimo)

		estado(true, true, false, false, "")
		return false

	if _paso < 12:
		return false

	if _paso == 12:
		print("")
		print("--- Posada ---")
		var ids: Array = []
		for b in _av.botones_de("vuelo"):
			ids.append(str(b["id"]))
		comprueba("posada ofrece DESPEGAR", ids.has("despegar"), str(ids))
		comprueba("y ya no ofrece POSAR", not ids.has("posar"), str(ids))
		comprueba("ni PARAR, que no hay nada que parar",
			not ids.has("parar"), str(ids))

		var ids_n: Array = []
		for b in _av.botones_de("nave"):
			ids_n.append(str(b["id"]))
		comprueba("posada SI se pueden apagar los motores",
			ids_n.has("motores"), str(ids_n))

		# Sin objetivo, SOLTAR apagado.
		var ids_r: Array = []
		for b in _av.botones_de("radar"):
			ids_r.append(str(b["id"]))
		comprueba("sin objetivo no se puede soltar nada",
			not ids_r.has("soltar"), str(ids_r))

		estado(false, true, false, true, "Pirata")
		return false

	if _paso < 18:
		return false

	print("")
	print("--- Bajando en automatico ---")
	var ids: Array = []
	for b in _av.botones_de("vuelo"):
		ids.append(str(b["id"]))
	comprueba("posandose, el boton pasa a ABORTAR", ids.has("abortar"), str(ids))
	var ids_r: Array = []
	for b in _av.botones_de("radar"):
		ids_r.append(str(b["id"]))
	comprueba("con objetivo si se puede soltar", ids_r.has("soltar"), str(ids_r))

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
	return true
