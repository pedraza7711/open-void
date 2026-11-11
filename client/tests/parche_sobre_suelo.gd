extends SceneTree

# ¿Cuanto queda la malla del parche POR ENCIMA del suelo del servidor? Si
# sobresale, la nave (que el servidor deja volar hasta el suelo exacto) y la
# camara se meten en lo que se ve. Pasaba en los planetas grandes junto al
# agua: celdas de ~28 m a ras de suelo y el nivel de detalle rellenando calas
# (hasta 19 m). Construye parches de verdad en Toros I (190 km, donde lo vio
# el jugador) a varias alturas y mide la zona por la que se vuela (el tercio
# central del parche), en el agua y en tierra.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/parche_sobre_suelo.gd
#
# SIN_CELDA_CERCA=1 da el antes. RADIO, SEMILLA, MAR y DIR cambian el sitio.

const PT = preload("res://scripts/PlanetTerrain.gd")


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _env(k: String, def: String) -> String:
	var v := OS.get_environment(k)
	return v if v != "" else def


func _ejecuta() -> void:
	var radio := float(_env("RADIO", "190000"))
	var semilla := float(_env("SEMILLA", "58.2"))
	var mar := float(_env("MAR", "0.343"))
	var p := _env("DIR", "0.8021,0.0010,-0.5972").split(",")
	var d := Vector3(float(p[0]), float(p[1]), float(p[2])).normalized()

	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.sea_level = mar
	get_root().add_child(surf)
	surf.setup(radio, semilla)

	var peor_total := 0.0
	for alt in [5.0, 20.0, 60.0, 150.0]:
		var horizonte := sqrt(2.0 * radio * alt + alt * alt)
		var half := clampf(horizonte * 1.25 + 150.0, 300.0, 9000.0)
		surf._lanzar_construccion(d, half)
		while not WorkerThreadPool.is_task_completed(surf._build_task):
			await process_frame
		surf._recoger_construccion()
		var verts: PackedVector3Array = surf._malla_verts
		var normals: PackedVector3Array = surf._malla_normals
		var c: Vector3 = surf._patch_center
		var up := Vector3.UP if absf(c.y) < 0.9 else Vector3.RIGHT
		var t := up.cross(c).normalized()
		var b := c.cross(t)
		var half_angle: float = surf._patch_half_size / radio
		var step := (half_angle * 2.0) / float(surf.RESOLUTION - 1)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var res := {"agua": [0, 0.0, 0, 0.0], "tierra": [0, 0.0, 0, 0.0]}
		for k in range(40000):
			# El tercio central: hasta donde se aleja la nave antes de rehacerlo.
			var u := rng.randf_range(-0.30, 0.30) * half_angle
			var v := rng.randf_range(-0.30, 0.30) * half_angle
			var dir := (c + t * u + b * v).normalized()
			var m: Array = surf._muestra_parche(dir, verts, normals, c, t, b, half_angle, step, surf._parche_k)
			if m.is_empty():
				continue
			var exacto := PT.surface_radius(dir, radio, semilla, mar)
			var sobra := float(m[0]) - exacto
			var clase := "agua" if PT.elevation(dir, semilla, radio) < mar else "tierra"
			var r: Array = res[clase]
			r[0] += 1
			r[1] = maxf(r[1], sobra)
			if sobra > 2.0:
				r[2] += 1
			r[3] += absf(sobra)
		for clase in ["agua", "tierra"]:
			var r: Array = res[clase]
			if r[0] == 0:
				continue
			print("alt %4.0f m  celda %5.1f  %-6s  n %5d  sobresale como mucho %5.1f m  >2 m: %4d  media |dif| %.2f" % [
				alt, surf._job_cell_size, clase, r[0], r[1], r[2], r[3] / float(r[0])])
			if alt <= 20.0:
				peor_total = maxf(peor_total, r[1])
	print("PEOR a ras de suelo (5-20 m): %.1f m" % peor_total)
	quit()
