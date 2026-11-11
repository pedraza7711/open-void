extends SceneTree

# DIAGNOSTICO 8: que hay exactamente donde el piloto queda flotando (suelo=false)
# al empujar hacia la pared derecha en el caso lejos+inclinado.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --headless --script tests/interior_atasco_diag.gd

const NaveInterior = preload("res://scripts/NaveInterior.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)

var _mundo: Node3D
var _interior: NaveInterior
var _pilot: CharacterBody3D
var _frames := 0
var _arrancado := false


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_mundo = Node3D.new()
	get_root().add_child(_mundo)


func _base_interior(arriba: Vector3) -> Basis:
	var eje_y := arriba.normalized()
	var bruto := Vector3.RIGHT if absf(eje_y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var eje_x := (bruto - eje_y * bruto.dot(eje_y)).normalized()
	var eje_z := eje_x.cross(eje_y).normalized()
	return Basis(eje_x, eje_y, eje_z)


func _process(_delta: float) -> bool:
	if not _arrancado:
		_arrancado = true
		_interior = NaveInterior.new()
		_mundo.add_child(_interior)
		_interior.global_transform = Transform3D(_base_interior(ARRIBA_REAL), POS_LEJOS)
		_pilot = PilotFPS.new()
		_pilot.usar_mando = true
		_mundo.add_child(_pilot)
		_interior.carga("crucero", _pilot)
		_pilot.set_planet_context(null)
		_pilot.velocity = Vector3.ZERO
		_pilot.setup_orientation(ARRIBA_REAL.normalized(), _interior.punto_entrada(), _interior.mira_entrada())
		_pilot.mando = Vector2(1.0, -1.0)
		return false
	_frames += 1
	var local: Vector3 = _interior.to_local(_pilot.global_position)
	if _frames >= 1750 and _frames <= 1770:
		print("f%d local=%s vel=%s suelo=%s colisiones=%d" % [
			_frames, local, _pilot.velocity, _pilot.is_on_floor(), _pilot.get_slide_collision_count()])
		for i in range(_pilot.get_slide_collision_count()):
			var col := _pilot.get_slide_collision(i)
			var n: Vector3 = _interior.global_transform.basis.inverse() * col.get_normal()
			var punto_local: Vector3 = _interior.to_local(col.get_position())
			print("   colision %d: normal_local=%s punto_local=%s colisiona_con=%s" % [
				i, n, punto_local, col.get_collider().name if col.get_collider() else "?"])
	if _frames >= 1770:
		quit(0)
	return false
