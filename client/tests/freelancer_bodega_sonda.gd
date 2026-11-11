extends SceneTree

# Sonda de la bodega de la Freelancer: suelo y techo en una rejilla sobre la
# zona de carga de bodegas.json (scout), para dimensionar `r` y `alto`.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/freelancer_bodega_sonda.gd
#
# Cada celda: techo libre sobre el suelo (en m), o "--" sin suelo.

const NAVE_INTERIOR := preload("res://scripts/NaveInterior.gd")
var _n := 0
var _int: Node3D


func _process(_d: float) -> bool:
	_n += 1
	if _n == 1:
		_int = NAVE_INTERIOR.new()
		get_root().add_child(_int)
		var piloto := CharacterBody3D.new()
		get_root().add_child(piloto)
		_int.carga("scout", piloto)
		return false
	if _n < 4:
		return false
	var espacio := _int.get_world_3d().direct_space_state
	var rayo := PhysicsRayQueryParameters3D.new()
	rayo.collision_mask = NAVE_INTERIOR.CAPA_INTERIOR
	var cab := "  x\\z  "
	var z := -4.0
	while z <= 4.01:
		cab += "%5.1f" % z
		z += 0.5
	print(cab)
	var x := -0.5
	while x <= 13.01:
		var fila := "%5.1f  " % x
		z = -4.0
		while z <= 4.01:
			rayo.from = _int.to_global(Vector3(x, 1.2, z))
			rayo.to = _int.to_global(Vector3(x, -1.0, z))
			var suelo := espacio.intersect_ray(rayo)
			if suelo.is_empty():
				fila += "   --"
			else:
				var ys: float = _int.to_local(suelo.position).y
				rayo.from = _int.to_global(Vector3(x, ys + 0.05, z))
				rayo.to = _int.to_global(Vector3(x, ys + 6.0, z))
				var techo := espacio.intersect_ray(rayo)
				var alto: float = (_int.to_local(techo.position).y - ys) if not techo.is_empty() else 9.9
				fila += "%5.2f" % alto if absf(ys - 0.08) < 0.1 else "  s%.1f" % ys
			z += 0.5
		print(fila)
		x += 0.5
	quit(0)
	return false
