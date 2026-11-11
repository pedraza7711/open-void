extends SceneTree

# Banco del trafico ambiental (scripts/TraficoAmbiental.gd).
#
# Monta un planeta de mentira (Jita Prime: radio 7000, semilla 3.7, mar
# 0.30) con la camara a ras de suelo y en orbita, fuerza formaciones de
# cada tipo y las vuela con pasos de 1/60 s midiendo:
#
#   - a que distancia de la camara aparecen y desaparecen (>= 4 km),
#   - la holgura minima sobre el terreno EXACTO (PlanetTerrain.surface_radius),
#   - que la base de cada nave sea una rotacion (det 1),
#   - que la formacion termine.
#
# ROMPE=1 hunde la altura de crucero a -50 m: el banco tiene que fallar.
# FOTO=1 saca capturas en .../shots/trafico_*.png.
#
#   "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" --script tests/trafico_ambiental.gd

const DT := 1.0 / 60.0

var _main: Node3D
var _planeta: Node3D
var _cam: Camera3D
var _trafico: Node3D
var _fallos := 0
var _fase := 0
var _cuadros := 0
var _foto_dt := 0


func _initialize() -> void:
	var main_src := GDScript.new()
	main_src.source_code = "extends Node3D\nvar active_ships := {}\n"
	main_src.reload()
	_main = Node3D.new()
	_main.set_script(main_src)
	_main.name = "Main"
	root.add_child(_main)

	var pl_src := GDScript.new()
	pl_src.source_code = "extends Node3D\nvar entity_type := \"planet\"\nvar planet_radius := 7000.0\nvar terrain_seed := 3.7\nvar sea_level := 0.30\nvar player_id := \"planet_jita_1\"\n"
	pl_src.reload()
	_planeta = Node3D.new()
	_planeta.set_script(pl_src)
	_main.add_child(_planeta)
	_main.active_ships["planet_jita_1"] = _planeta

	# Suelo de referencia para la foto: una esfera verde al radio medio.
	var esfera := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 7060.0
	sm.height = 14120.0
	sm.radial_segments = 256
	sm.rings = 128
	esfera.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.36, 0.22)
	esfera.material_override = mat
	_planeta.add_child(esfera)

	var sol := DirectionalLight3D.new()
	sol.light_energy = 2.6
	sol.shadow_enabled = true
	sol.rotation_degrees = Vector3(-50, 30, 0)
	_main.add_child(sol)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.62, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.7, 0.85)
	env.ambient_light_energy = 0.5
	we.environment = env
	_main.add_child(we)

	_cam = Camera3D.new()
	_cam.far = 30000.0
	_cam.near = 0.5
	_main.add_child(_cam)
	_cam.make_current()

	_trafico = load("res://scripts/TraficoAmbiental.gd").new()
	_main.add_child(_trafico)
	_trafico.set_process(false)


func _coloca_camara(dir: Vector3, altura_suelo: float) -> void:
	dir = dir.normalized()
	var suelo := PlanetTerrain.surface_radius(dir, 7000.0, 3.7, 0.30)
	var pos := dir * (suelo + altura_suelo)
	var adelante := dir.cross(Vector3.RIGHT).normalized()
	_cam.global_transform = Transform3D(Basis.looking_at(adelante, dir), pos)


func _mide(etiqueta: String, tipo: String, rompe: bool) -> void:
	var formaciones: Array = _trafico.get("_formaciones")
	var antes := formaciones.size()
	if not _trafico.fuerza_formacion(tipo):
		print("MAL  ", etiqueta, ": no se pudo crear la formacion")
		_fallos += 1
		return
	var f: Dictionary = formaciones[formaciones.size() - 1]
	if rompe:
		if f["banda"] == "atmos":
			f["h"] = -50.0
		else:
			f["rc"] = 6900.0
	var cam_pos := _cam.global_position
	var naves: int = (f["naves"] as Array).size()
	var holgura_min := INF
	var dist_ini := INF
	var dist_fin := INF
	var dist_min := INF
	var det_peor := 0.0
	var pasos := 0
	var vivo := true
	while vivo and pasos < 60 * 600:
		vivo = _trafico._mueve(f, DT, cam_pos)
		pasos += 1
		if not vivo:
			break
		for nave in f["naves"]:
			var nodo: Node3D = nave["nodo"]
			var p := nodo.global_position
			var d := p.distance_to(cam_pos)
			if pasos == 1:
				dist_ini = minf(dist_ini, d)
			dist_min = minf(dist_min, d)
			dist_fin = d if pasos > 1 else dist_fin
			var suelo := PlanetTerrain.surface_radius(p.normalized(), 7000.0, 3.7, 0.30)
			holgura_min = minf(holgura_min, p.length() - suelo)
			det_peor = maxf(det_peor, absf(nodo.global_transform.basis.determinant() - 1.0))
	if vivo:
		formaciones.erase(f)
	else:
		_trafico._borra(f)
		formaciones.erase(f)
	var bien := not vivo and dist_ini >= 3900.0 and dist_fin >= 3900.0 and holgura_min > 40.0 and det_peor < 1e-4
	if not bien:
		_fallos += 1
	print("%s %-28s naves=%d  t=%5.1fs  aparece a %5.0f m  se va a %5.0f m  paso mas cerca %5.0f m  holgura min %6.1f m  det %.6f" % [
		"BIEN" if bien else "MAL ", etiqueta, naves, pasos * DT, dist_ini, dist_fin, dist_min, holgura_min, det_peor])


func _process(_delta: float) -> bool:
	_cuadros += 1
	if _cuadros < 3:
		return false
	match _fase:
		0:
			var rompe := OS.get_environment("ROMPE") == "1"
			seed(12345)
			var sitios := [Vector3(0.3, 0.8, 0.2), Vector3(-0.6, 0.2, 0.7), Vector3(0.1, -0.4, -0.9)]
			for s in sitios:
				_coloca_camara(s, 30.0)
				for tipo in ["convoy", "v", "pareja"]:
					for k in 3:
						_mide("atmos %s %s" % [tipo, str(s)], tipo, rompe)
			for s in sitios:
				_coloca_camara(s, 2500.0)
				for tipo in ["convoy", "v", "pareja"]:
					_mide("orbita %s %s" % [tipo, str(s)], tipo, rompe)
			print("TRAFICO AMBIENTAL: ", "TODO CORRECTO" if _fallos == 0 else "%d FALLOS" % _fallos)
			if OS.get_environment("FOTO") != "1":
				quit(1 if _fallos > 0 else 0)
				return true
			_fase = 1
		1:
			# Foto: una escuadrilla en V vista desde el suelo, cuando pasa
			# mas cerca.
			_coloca_camara(Vector3(0.3, 0.8, 0.2), 30.0)
			seed(7)
			_trafico.fuerza_formacion("v")
			_fase = 2
		2:
			var formaciones: Array = _trafico.get("_formaciones")
			if formaciones.is_empty():
				quit(0)
				return true
			var f: Dictionary = formaciones[0]
			var mejor := INF
			# Avanza hasta el punto de paso.
			while true:
				if not _trafico._mueve(f, DT, _cam.global_position):
					break
				var d: float = (f["naves"][0]["nodo"] as Node3D).global_position.distance_to(_cam.global_position)
				if d > mejor + 1.0:
					break
				mejor = d
			var lider: Node3D = f["naves"][0]["nodo"]
			var dir := _cam.global_position.normalized()
			_cam.global_transform = Transform3D(Basis.looking_at(lider.global_position - _cam.global_position, dir), _cam.global_position)
			_cam.fov = 40.0
			_fase = 3
			_foto_dt = 0
		3:
			_foto_dt += 1
			if _foto_dt > 8:
				var img := root.get_viewport().get_texture().get_image()
				var dir_shots := OS.get_user_data_dir() + "/shots"
				DirAccess.make_dir_recursive_absolute(dir_shots)
				img.save_png(dir_shots + "/trafico_v.png")
				print("foto: ", dir_shots + "/trafico_v.png")
				# Toma de cerca: detras y a un lado del lider, mirando a la formacion.
				var f: Dictionary = (_trafico.get("_formaciones") as Array)[0]
				var lider: Node3D = f["naves"][0]["nodo"]
				var b := lider.global_transform.basis
				var ojo := lider.global_position - b.z * 140.0 + b.x * 70.0 + b.y * 30.0
				_cam.global_transform = Transform3D(Basis.looking_at(lider.global_position - b.z * 40.0 - ojo, b.y), ojo)
				_cam.fov = 60.0
				_fase = 4
				_foto_dt = 0
		4:
			_foto_dt += 1
			if _foto_dt > 8:
				var img2 := root.get_viewport().get_texture().get_image()
				img2.save_png(OS.get_user_data_dir() + "/shots/trafico_cerca.png")
				quit(0)
				return true
	return false
