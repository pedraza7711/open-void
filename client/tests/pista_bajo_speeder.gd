extends SceneTree

# ¿Queda la malla del terreno por ENCIMA del suelo que pisa el speeder en las
# pistas (CaminosPlaneta)? El jugador se veia hundido en una. Monta parches de
# verdad centrados en puntos de pista, con la camara a la altura del jinete, y
# mide en el centro y a pocos metros malla - suelo exacto (lo que pisa
# Speeder.gd: PilotFPSController._suelo_bajo -> PlanetTerrain.surface_radius).
#
#     PISTAS=<json de puntos> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/pista_bajo_speeder.gd
#
# El json: {radius, seed, sea, pts: [[x,y,z], ...]} (direcciones en el marco del planeta).

const PT = preload("res://scripts/PlanetTerrain.gd")


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	var dat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("PISTAS")))
	var radio := float(dat["radius"])
	var semilla := float(dat["seed"])
	var mar := float(dat["sea"])
	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.sea_level = mar
	get_root().add_child(surf)
	surf.setup(radio, semilla)
	var pts: Array = dat["pts"]
	var paso := maxi(1, pts.size() / int(OS.get_environment("N") if OS.get_environment("N") != "" else "40"))
	var peor := -INF
	var suma := 0.0
	var n := 0
	for i in range(0, pts.size(), paso):
		var d := Vector3(pts[i][0], pts[i][1], pts[i][2]).normalized()
		var alt := 1.6
		var horizonte := sqrt(2.0 * radio * alt + alt * alt)
		var half := clampf(maxf(horizonte * 1.25 + 150.0, surf._parche_min), 300.0, 9000.0)
		var u0 := Time.get_ticks_usec()
		surf._lanzar_construccion(d, half)
		var u1 := Time.get_ticks_usec()
		while not WorkerThreadPool.is_task_completed(surf._build_task):
			await process_frame
		var u2 := Time.get_ticks_usec()
		surf._recoger_construccion()
		var u3 := Time.get_ticks_usec()
		if i == 0:
			print("coste: lanzar %.1f ms (hilo principal), worker %.0f ms, recoger %.1f ms (hilo principal)" % [
				(u1 - u0) / 1000.0, (u2 - u1) / 1000.0, (u3 - u2) / 1000.0])
		var c: Vector3 = surf._patch_center
		var up := Vector3.UP if absf(c.y) < 0.9 else Vector3.RIGHT
		var t := up.cross(c).normalized()
		var b := c.cross(t)
		var half_angle: float = surf._patch_half_size / radio
		var step := (half_angle * 2.0) / float(surf.RESOLUTION - 1)
		var maxp := -INF
		# DESPLAZA=<m>: el speeder lejos del centro del parche (se recentra a 0,28 del
		# semiancho), en las cuatro direcciones.
		var lejos := float(OS.get_environment("DESPLAZA")) / radio
		for k in range(100):
			var off := Vector2((k % 5) - 2, ((k / 5) % 5) - 2) * 3.0 / radio
			var lado: Vector2 = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)][k / 25] * lejos
			var dir := (d + t * (off.x + lado.x) + b * (off.y + lado.y)).normalized()
			var m: Array = surf._muestra_parche(dir, surf._malla_verts, surf._malla_normals, c, t, b, half_angle, step, surf._parche_k)
			if m.is_empty():
				continue
			maxp = maxf(maxp, float(m[0]) - PT.surface_radius(dir, radio, semilla, mar))
		print("punto %4d  celda %5.2f m  malla sobre el suelo: %+.2f m" % [i, surf._job_cell_size, maxp])
		peor = maxf(peor, maxp)
		suma += maxp
		n += 1
	print("PEOR %+.2f m   media %+.2f m   (%d puntos)" % [peor, suma / maxf(n, 1), n])
	quit()
