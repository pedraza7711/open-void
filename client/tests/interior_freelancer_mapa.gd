extends SceneTree

# Mapa de paso del interior de la Freelancer, en texto: monta la copia
# FISICA (NaveInterior.carga) y prueba una capsula del tamaño del piloto en
# cada celda de 0,25 m. Sirve para ver por donde se puede caminar.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/interior_freelancer_mapa.gd
#
#   .  libre sobre el piso de la bodega (y ~0,08)
#   :  libre sobre el piso alto (pasillo y cabina, y ~0,9)
#   #  algo en medio (pared, mueble)
#   (espacio) sin suelo debajo
# Filas: x del interior (0 en el umbral, 34 en la cabina). Columnas: z.

const NAVE_INTERIOR := preload("res://scripts/NaveInterior.gd")
# Centro de la capsula sobre el piso. Con 1,25 la base queda a 0,6: se ven
# paredes y muebles altos. Con 1,0 (ALTO=1) queda a 0,35: tambien mesas y taburetes.
var ALTURA_CAPSULA := 1.25
var _n := 0
var _int: Node3D
var _piloto: CharacterBody3D


var _fin_perfil := -1.0
func xx_fin(desde: float) -> float:
	if _fin_perfil < 0.0:
		_fin_perfil = desde + 4.0
	return _fin_perfil


func _process(_d: float) -> bool:
	_n += 1
	if _n == 1:
		if OS.get_environment("BAJO") == "1":
			ALTURA_CAPSULA = 1.0
		_int = NAVE_INTERIOR.new()
		get_root().add_child(_int)
		_piloto = CharacterBody3D.new()
		get_root().add_child(_piloto)
		_int.carga("scout", _piloto)
		return false
	if _n < 4:
		return false
	var espacio := _int.get_world_3d().direct_space_state
	var capsula := CapsuleShape3D.new()
	capsula.radius = 0.35
	capsula.height = 1.3
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsula
	q.collision_mask = NAVE_INTERIOR.CAPA_INTERIOR
	var rayo := PhysicsRayQueryParameters3D.new()
	rayo.collision_mask = NAVE_INTERIOR.CAPA_INTERIOR
	var x := 0.0
	while x <= 34.0:
		var fila := "%5.2f " % x
		var z := -4.0
		while z <= 4.0:
			rayo.from = _int.to_global(Vector3(x, 3.0, z))
			rayo.to = _int.to_global(Vector3(x, -1.0, z))
			var r := espacio.intersect_ray(rayo)
			if r.is_empty():
				fila += " "
			else:
				var yp: float = _int.to_local(r.position).y
				q.transform = Transform3D(Basis(), _int.to_global(Vector3(x, yp + ALTURA_CAPSULA, z)))
				var choca := not espacio.intersect_shape(q, 1).is_empty()
				fila += "#" if choca else (":" if yp > 0.5 else ".")
			z += 0.25
		print(fila)
		x += 0.25
	# Perfil del suelo a lo largo de x, en tres carriles.
	for zc in [-0.5, 0.0, 0.5]:
		_fin_perfil = -1.0
		var linea := "z=%4.1f " % zc
		var xx := float(OS.get_environment("DESDE")) if OS.get_environment("DESDE") != "" else 19.0
		while xx <= xx_fin(xx):
			rayo.from = _int.to_global(Vector3(xx, 3.0, zc))
			rayo.to = _int.to_global(Vector3(xx, -1.0, zc))
			var r2 := espacio.intersect_ray(rayo)
			linea += " %.2f" % (_int.to_local(r2.position).y if not r2.is_empty() else -9.0)
			xx += 0.1
		print(linea)
	# Sonda con la capsula REAL del piloto (r 0,4, 1,8) por la puerta de la cabina.
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	var qs := PhysicsShapeQueryParameters3D.new()
	qs.shape = cap
	qs.collision_mask = NAVE_INTERIOR.CAPA_INTERIOR
	var xs := 25.6
	while xs <= 27.2:
		rayo.from = _int.to_global(Vector3(xs, 2.0, 0.0))
		rayo.to = _int.to_global(Vector3(xs, -1.0, 0.0))
		var rp := espacio.intersect_ray(rayo)
		var yp: float = _int.to_local(rp.position).y if not rp.is_empty() else 0.0
		qs.transform = Transform3D(Basis(), _int.to_global(Vector3(xs, yp + 0.95, 0.0)))
		var toques := espacio.get_rest_info(qs)
		var puntos := espacio.collide_shape(qs, 4)
		var txt := ""
		for pt in puntos:
			txt += " %s" % _int.to_local(pt)
		print("sonda x=%.2f piso=%.2f toca=%s%s" % [xs, yp, not toques.is_empty(), txt])
		xs += 0.1

	# Techo sobre el centro, de x=19 a 24: rayo hacia arriba desde el piso.
	var techo := "techo "
	var xt := float(OS.get_environment("DESDE")) if OS.get_environment("DESDE") != "" else 19.0
	var xt_fin := xt + 5.0
	while xt <= xt_fin:
		rayo.from = _int.to_global(Vector3(xt, 1.0, 0.0))
		rayo.to = _int.to_global(Vector3(xt, 6.0, 0.0))
		var rt := espacio.intersect_ray(rayo)
		techo += " %.1f:%.2f" % [xt, _int.to_local(rt.position).y if not rt.is_empty() else 99.0]
		xt += 0.1
	print(techo)
	quit(0)
	return false
