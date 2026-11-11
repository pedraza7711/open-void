extends SceneTree

# Dibuja el radar con las ciudades reales del servidor y una nave
# colocada a mano, para revisarlo sin tener que volar hasta alli.

const T = preload("res://scripts/PlanetTerrain.gd")

var _radar: Control
var _wait := 0


class NaveFalsa extends Node3D:
	var is_in_atmosphere := true
	var altitude := 420
	var entity_type := "ship"
	var player_id := "yo"


class PlanetaFalso extends Node3D:
	var entity_type := "planet"
	var player_id := "planet_jita_1"
	var planet_radius := 7000.0


class MainFalso extends Node:
	var local_ship_node: Node3D = null
	var active_ships: Dictionary = {}


func _montar() -> void:
	var vp := get_root()
	vp.size = Vector2i(520, 420)

	var ciudades: Array = []
	var f := FileAccess.open(OS.get_environment("CIUDADES"), FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Array:
			ciudades = parsed
	print("[radar] ciudades: ", ciudades.size())

	# El radar lee las ciudades del autoload; se le inyectan aqui.
	# SceneTree no tiene get_node_or_null; se busca desde la raiz.
	var net = get_root().get_node_or_null("NetworkManager")
	if net:
		net.planet_cities = {"planet_jita_1": ciudades}

	var main := MainFalso.new()
	vp.add_child(main)

	var planeta := PlanetaFalso.new()
	main.add_child(planeta)
	planeta.global_position = Vector3.ZERO
	main.active_ships["planet_jita_1"] = planeta

	var nave := NaveFalsa.new()
	main.add_child(nave)
	main.local_ship_node = nave

	# Se coloca la nave a 3 km de la primera ciudad, mirando hacia ella
	# girada 40 grados: asi se ve si el rumbo del radar es correcto.
	var c: Dictionary = ciudades[0]
	var cd := Vector3(c["nx"], c["ny"], c["nz"]).normalized()
	var eje := Vector3.UP if absf(cd.y) < 0.9 else Vector3.RIGHT
	var tang := cd.cross(eje).normalized()
	var ang := 3000.0 / 7000.0
	var pos_dir := (cd * cos(ang) + tang * sin(ang)).normalized()
	nave.global_position = pos_dir * (T.surface_radius(pos_dir, 7000.0, 3.7, 0.30) + 420.0)

	# Rumbo: hacia la ciudad, girado 40 grados a la izquierda.
	var arriba := pos_dir
	var hacia := ((cd * 7218.0) - nave.global_position)
	hacia = (hacia - arriba * hacia.dot(arriba)).normalized()
	hacia = hacia.rotated(arriba, deg_to_rad(40.0))
	var der := hacia.cross(arriba).normalized()
	nave.global_transform.basis = Basis(der, arriba, hacia)

	var ctrl := Control.new()
	ctrl.size = Vector2(520, 420)
	vp.add_child(ctrl)
	var radar_script = load("res://scripts/AtmosphereRadar.gd")
	_radar = radar_script.new()
	ctrl.add_child(_radar)
	_radar.main_node = main
	_radar.position = Vector2(20, 20)
	print("[radar] nave colocada a 3000 u de ", c["name"], ", rumbo girado 40 grados")


func _process(_d: float) -> bool:
	_wait += 1
	if _wait == 1:
		# Se monta AQUI y no en _initialize: alli los nodos aun no estan
		# en el arbol y global_position devuelve la identidad.
		_montar()
		return false
	if _wait < 8:
		return false
	var img := get_root().get_texture().get_image()
	var ruta: String = OS.get_environment("SALIDA")
	img.save_png(ruta)
	print("[radar] guardado ", ruta)
	return true
