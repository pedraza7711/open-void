extends SceneTree

# Aisla el atasco nuevo de interior_nave.gd: caminar derecho de x=15.2 a
# x=18.5 (sala -> cabina) se quedaba en x=18.08 incluso con mucho tiempo de
# sobra. Replica exactamente _camina_a() de interior_nave.gd pero con log
# fotograma a fotograma y detalle de colisiones, para encontrar el punto
# exacto del atasco.

const PilotFPS = preload("res://scripts/PilotFPSController.gd")
const NaveInterior = preload("res://scripts/NaveInterior.gd")

var _mundo: Node3D
var _interior: NaveInterior
var _piloto: CharacterBody3D
var _frames := 0
var _arrancado := false
var _x_max := -1e9
var _quieto := 0


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	_mundo = Node3D.new()
	get_root().add_child(_mundo)
	_interior = NaveInterior.new()
	_mundo.add_child(_interior)
	await process_frame
	_piloto = PilotFPS.new()
	_mundo.add_child(_piloto)
	await process_frame
	_interior.carga("crucero", _piloto)
	_piloto.set_planet_context(null)
	_piloto.setup_orientation(Vector3.UP, _interior.to_global(Vector3(15.2, 0.0, 0.0)), _interior.to_global(Vector3(18.5, 0.0, 0.0)))
	_piloto.usar_mando = true
	_piloto.mando = Vector2(0.0, -1.0)

	for i in range(2400):
		await process_frame
		_frames += 1
		var local: Vector3 = _interior.to_local(_piloto.global_position)
		if local.x > _x_max + 0.01:
			_x_max = local.x
			_quieto = 0
		else:
			_quieto += 1
			if _quieto == 60:
				print("ATASCADO en x=%.3f y=%.3f z=%.3f tras 60 fotogramas (f%d)" % [local.x, local.y, local.z, _frames])
				var n := _piloto.get_slide_collision_count()
				for k in range(n):
					var col := _piloto.get_slide_collision(k)
					var nl: Vector3 = _interior.global_transform.basis.inverse() * col.get_normal()
					var pl: Vector3 = _interior.to_local(col.get_position())
					var quien: String = col.get_collider().name if col.get_collider() else "?"
					print("  colision %d: %s normal_local=%s punto_local=%s" % [k, quien, nl, pl])
			if _quieto > 60 and _quieto % 120 == 0:
				print("  sigue atascado en x=%.3f (%d fotogramas)" % [local.x, _quieto])
		if _frames % 300 == 0:
			print("f%04d local=%s suelo=%s vel=%s" % [_frames, local, _piloto.is_on_floor(), _piloto.velocity])
		if local.x >= 18.4:
			print("LLEGO a x=%.3f en el fotograma %d" % [local.x, _frames])
			break
	quit(0)
