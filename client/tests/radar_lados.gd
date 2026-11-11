extends SceneTree

# Comprueba el sentido del radar sin ambiguedad: se orienta la nave de
# forma que la ciudad quede EXACTAMENTE al frente, a la derecha y a la
# izquierda, y se leen las coordenadas que calcula el radar.
#
#   x > 0  debe significar "a la derecha en pantalla"
#   y > 0  debe significar "por delante"

const T = preload("res://scripts/PlanetTerrain.gd")

var _wait := 0
var _radar: Control
var _nave: Node3D
var _arriba: Vector3
var _hacia_ciudad: Vector3

class NaveFalsa extends Node3D:
	var is_in_atmosphere := true
	var altitude := 420
	var entity_type := "ship"

class PlanetaFalso extends Node3D:
	var entity_type := "planet"
	var player_id := "planet_jita_1"
	var planet_radius := 7000.0

class MainFalso extends Node:
	var local_ship_node: Node3D = null
	var active_ships: Dictionary = {}


func _montar() -> void:
	var ciudades: Array = []
	var f := FileAccess.open(OS.get_environment("CIUDADES"), FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Array:
			ciudades = parsed
	# Solo la primera: asi no hay duda de que blip se esta leyendo.
	ciudades = [ciudades[0]]

	var net = get_root().get_node_or_null("NetworkManager")
	if net:
		net.planet_cities = {"planet_jita_1": ciudades}

	var main := MainFalso.new()
	get_root().add_child(main)
	var planeta := PlanetaFalso.new()
	main.add_child(planeta)
	planeta.global_position = Vector3.ZERO
	main.active_ships["planet_jita_1"] = planeta

	_nave = NaveFalsa.new()
	main.add_child(_nave)
	main.local_ship_node = _nave

	var c: Dictionary = ciudades[0]
	var cd := Vector3(c["nx"], c["ny"], c["nz"]).normalized()
	var eje := Vector3.UP if absf(cd.y) < 0.9 else Vector3.RIGHT
	var tang := cd.cross(eje).normalized()
	var ang := 3000.0 / 7000.0
	var pos_dir := (cd * cos(ang) + tang * sin(ang)).normalized()
	_nave.global_position = pos_dir * (T.surface_radius(pos_dir, 7000.0, 3.7, 0.30) + 420.0)

	_arriba = pos_dir
	var v := (cd * float(c["deckRadius"])) - _nave.global_position
	_hacia_ciudad = (v - _arriba * v.dot(_arriba)).normalized()

	var ctrl := Control.new()
	get_root().add_child(ctrl)
	_radar = load("res://scripts/AtmosphereRadar.gd").new()
	ctrl.add_child(_radar)
	_radar.main_node = main


func _orienta(morro: Vector3) -> void:
	var der := morro.cross(_arriba).normalized()
	_nave.global_transform.basis = Basis(der, _arriba, morro)


func _lee(etiqueta: String, esperado: String) -> void:
	_radar._recalcular(_nave)
	var d: Dictionary = _radar._ciudades[0]
	var x: float = d["x"]
	var y: float = d["y"]
	var lado := "DERECHA" if x > 200.0 else ("IZQUIERDA" if x < -200.0 else "centrada")
	var frente := "DELANTE" if y > 200.0 else ("DETRAS" if y < -200.0 else "de costado")
	var ok := "OK" if (lado == esperado or frente == esperado) else "MAL"
	print("%-28s x=%8.1f  y=%8.1f  -> %s / %s   [%s, esperado %s]"
		% [etiqueta, x, y, lado, frente, ok, esperado])


func _process(_d: float) -> bool:
	_wait += 1
	if _wait == 1:
		_montar()
		return false
	if _wait < 3:
		return false

	# La ciudad al frente.
	_orienta(_hacia_ciudad)
	_lee("morro hacia la ciudad", "DELANTE")

	# La ciudad a la derecha: se busca el morro cuyo "derecha" apunte a
	# la ciudad. Con der = morro x arriba, sale morro = arriba x der.
	_orienta(_arriba.cross(_hacia_ciudad).normalized())
	_lee("ciudad a la derecha", "DERECHA")

	# Y el opuesto.
	_orienta(-_arriba.cross(_hacia_ciudad).normalized())
	_lee("ciudad a la izquierda", "IZQUIERDA")
	return true
