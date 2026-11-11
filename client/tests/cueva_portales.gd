extends SceneTree

# ¿Casan los portales de las piezas del kit de cuevas? Sin ventana:
#     godot --headless --path client --script tests/cueva_portales.gd
# Para cada pieza mide la pared por dentro en su entrada (z = 0) y en su salida (la de cuevas_kit.json):
# en 24 direcciones alrededor del centro de la bóveda, a qué distancia está la roca (normalizada a la
# elipse del portal: 1 = justo en el portal). Si la salida de una pieza y la entrada de otra difieren,
# en la junta queda un escalón (y la linterna deja detrás una sombra negra).

const KIT := "res://assets/cuevas/kit.json"
const SECTORES := 24
const ANCHO := 2.6
const ALTO := 2.9
const ZC := 1.6
const RODAJA := 0.5


func _initialize() -> void:
	var kit = JSON.parse_string(FileAccess.get_file_as_string(KIT))
	var piezas := ["cu_recto", "cu_curva_i", "cu_curva_d", "cu_bajada", "cu_estrecho", "cu_sala", "cu_sala_lado", "cu_guarida"]
	var perfiles := {}
	for n in piezas:
		var esc: PackedScene = load("res://assets/cuevas/%s.glb" % n)
		var nodo: Node3D = esc.instantiate()
		var caras := PackedVector3Array()
		for mi in nodo.find_children("*", "MeshInstance3D", true, false):
			var t: Transform3D = (mi as MeshInstance3D).transform
			for v in (mi as MeshInstance3D).mesh.get_faces():
				caras.append(t * v)
		var ent := _perfil(caras, Transform3D.IDENTITY)
		var sal: Array = (kit["salidas"] as Dictionary).get(n, [])
		var p_sal := []
		if not sal.is_empty():
			var s: Array = sal[0]
			var T := Transform3D(Basis(Vector3.UP, deg_to_rad(float(s[3]))), Vector3(float(s[0]), float(s[1]), float(s[2])))
			p_sal = _perfil(caras, T)
		perfiles[n] = [ent, p_sal]
		print("%-13s entrada %s" % [n, _txt(ent)])
		if not p_sal.is_empty():
			print("%-13s salida  %s" % ["", _txt(p_sal)])
		nodo.free()
	# los peores pares salida -> entrada
	print("--- diferencia salida de A -> entrada de B (máximo de |A - B| en unidades de portal, x2,75 m aprox.)")
	for a in piezas:
		if (perfiles[a][1] as Array).is_empty():
			continue
		for b in piezas:
			var d := 0.0
			for k in SECTORES:
				var x: float = perfiles[a][1][k]
				var y: float = perfiles[b][0][k]
				if x > 0 and y > 0:
					d = maxf(d, absf(x - y))
			print("  %s -> %s: %.2f" % [a, b, d])
	quit()


## Distancia de la pared (normalizada a la elipse) en cada sector, en la rodaja |z| < RODAJA del marco T.
func _perfil(caras: PackedVector3Array, T: Transform3D) -> Array:
	var inv := T.affine_inverse()
	var mejor := []
	mejor.resize(SECTORES)
	mejor.fill(-1.0)
	for v in caras:
		var l := inv * v
		if absf(l.z) > RODAJA:
			continue
		var x := l.x / ANCHO
		var y := (l.y - ZC) / ALTO
		var r := sqrt(x * x + y * y)
		if r < 0.3 or r > 2.0 or l.y < 0.2:
			continue
		var k := int(fposmod(atan2(y, x), TAU) / TAU * SECTORES) % SECTORES
		if mejor[k] < 0 or r < mejor[k]:
			mejor[k] = r
	return mejor


func _txt(p: Array) -> String:
	return " ".join(p.map(func(x): return "%.2f" % x if x > 0 else " -- "))
