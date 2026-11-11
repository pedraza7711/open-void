extends SceneTree

# Fotos de la Freelancer posada en terreno irregular, SIN y CON el asiento
# (scripts/AsientoNave.gd). La nave es la de verdad (Ship.tscn, el mismo
# ShipController del juego) y el suelo, la funcion de terreno exacta
# alrededor de un sitio del banco numerico (tests/asiento_nave.gd).
#
#   "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#       --script tests/asiento_fotos.gd
#
# CASOS=1,5,13 elige los sitios (numeracion de asiento_nave.gd).
# Las fotos salen en user://shots/asiento_<caso>_<antes|despues>_<toma>.png

const TERRENO = preload("res://scripts/PlanetTerrain.gd")
const R := 7000.0
const SEMILLA := 3.7
const MAR := 0.30
const LADO := 110.0
const CELDA := 0.6

var _mundo: Node3D
var _cam: Camera3D
var _planeta: Node3D
var _suelo_mi: MeshInstance3D
var _nave: Node3D
var _sol: DirectionalLight3D


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _sitios() -> Array:
	# Misma busqueda que asiento_nave.gd, con la misma semilla.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var out := []
	var intentos := 0
	while out.size() < 60 and intentos < 20000:
		intentos += 1
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		if TERRENO.elevation(d, SEMILLA) <= MAR + 0.01:
			continue
		var nrm := TERRENO.surface_normal(d, R, SEMILLA, MAR)
		var pend := acos(clampf(nrm.dot(d), -1.0, 1.0))
		if pend < 0.12 or pend > 0.45:
			continue
		var ref := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
		var morro := ref.cross(d).normalized().rotated(d, rng.randf() * TAU)
		out.append({"d": d, "morro": morro})
	return out


func _ejecuta() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	_mundo = Node3D.new()
	get_root().add_child(_mundo)
	_luces()
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.far = 20000.0
	_mundo.add_child(_cam)
	_cam.make_current()

	var gd := GDScript.new()
	gd.source_code = "extends Node3D\nvar planet_radius := 7000.0\nvar terrain_seed := 3.7\nvar sea_level := 0.30\nvar player_id := \"\"\nvar entity_type := \"planet\"\n"
	gd.reload()
	_planeta = Node3D.new()
	_planeta.set_script(gd)
	_mundo.add_child(_planeta)

	var casos := [5, 13, 34]
	var env := OS.get_environment("CASOS")
	if env != "":
		casos = Array(env.split(",")).map(func(x): return int(x))
	var sitios := _sitios()
	for caso in casos:
		await _fotografia(caso, sitios[caso - 1])
	quit()


func _fotografia(caso: int, sitio: Dictionary) -> void:
	var d: Vector3 = sitio["d"]
	var morro: Vector3 = sitio["morro"]
	var g0 := TERRENO.surface_radius(d, R, SEMILLA, MAR)
	# El sitio en el origen del mundo: el planeta, debajo.
	_planeta.global_position = -d * g0
	var lado := d.cross(morro).normalized()
	_suelo(d, morro, lado)
	_sol.global_transform = Transform3D(Basis.looking_at((-d * 0.55 + lado * 0.6 + morro * 0.35).normalized(), d), Vector3.ZERO)

	if _nave != null:
		_nave.queue_free()
		await process_frame
	_nave = (load("res://scenes/Ship.tscn") as PackedScene).instantiate()
	_mundo.add_child(_nave)
	var cab := asin(clampf(morro.y, -1.0, 1.0))
	var gui := atan2(morro.x, morro.z)
	_nave.setup("p_asiento", "Piloto", false, {"id": "p_asiento", "name": "Piloto", "entityType": "ship",
		"isNPC": false, "x": d.x * 3.0, "y": d.y * 3.0, "z": d.z * 3.0, "speed": 0.0,
		"shield": 100.0, "armor": 100.0, "hull": 100.0, "isInAtmosphere": true, "isLanded": true,
		"altitude": 0, "rotX": rad_to_deg(cab), "rotY": rad_to_deg(gui), "manualFlight": true,
		"upX": d.x, "upY": d.y, "upZ": d.z})
	_nave.set("_planeta_actitud", _planeta)
	_nave.target_position = d * 3.0
	_nave.global_position = d * 3.0
	_nave.target_rot_x = rad_to_deg(cab)
	_nave.target_rot_y = rad_to_deg(gui)
	_nave.arriba_servidor = d
	_nave.manual_flight = true
	_nave.is_landed = true
	_nave.actualiza_tren()

	# ANTES: sin asiento (como estaba).
	var guardadas: Array[Node3D] = _nave._patas_nodos.duplicate()
	_nave._patas_nodos.clear()
	for i in 150:
		await process_frame
	await _tomas(caso, "antes", d, morro, lado)
	# DESPUES: con asiento.
	_nave._patas_nodos.assign(guardadas)
	for i in 200:
		await process_frame
	var r: Dictionary = _nave._asiento_res
	print("caso %d: alza %.2f patas %s" % [caso, float(r.get("alza", 0.0)), str(r.get("patas", []))])
	await _tomas(caso, "despues", d, morro, lado)
	# El interior (HangarInterior._monta_interior): la bodega colocada con la
	# vertical del planeta (como estaba) y con el pivote de la nave (ahora).
	var NI = load("res://scripts/NaveInterior.gd")
	var piv: Transform3D = _nave.visual_pivot.global_transform.orthonormalized()
	var vieja := _t_interior(piv * NI.umbral_en_nave("scout"), d, piv.basis * NI.adelante_en_nave("scout"))
	var nueva := _t_interior(piv * NI.umbral_en_nave("scout"), piv.basis.y.normalized(),
		piv.basis * NI.adelante_en_nave("scout"))
	print("suelo de la bodega sobre el terreno, caso %d: vertical del planeta %.2f  pivote de la nave %.2f" % [
		caso, _suelo_bodega(vieja), _suelo_bodega(nueva)])
	# Despegue: todo vuelve a su sitio, sin saltos.
	var alza0: float = _nave._asiento_alza
	_nave.is_landed = false
	var salto := 0.0
	var antes: Vector3 = _nave.visual_pivot.global_position
	for i in 120:
		await process_frame
		var ahora: Vector3 = _nave.visual_pivot.global_position
		salto = maxf(salto, ahora.distance_to(antes))
		antes = ahora
	var patas_max := 0.0
	for e in _nave._patas_ext:
		patas_max = maxf(patas_max, absf(float(e)))
	print("despegue caso %d: alza %.2f -> %.3f  patas %.4f  giro %.5f  mayor salto por fotograma %.3f" % [
		caso, alza0, _nave._asiento_alza, patas_max, _nave._asiento_q.angle_to(Quaternion.IDENTITY), salto])


func _tomas(caso: int, fase: String, d: Vector3, morro: Vector3, lado: Vector3) -> void:
	# Costado a ras de suelo y tres cuartos desde arriba.
	var tomas := {
		"costado": [lado * 48.0 + d * 3.0 + morro * 2.0, d * 0.0],
		"cola": [-morro * 55.0 + lado * 18.0 + d * 6.0, d * 0.0],
		"tres_cuartos": [lado * 38.0 + morro * 34.0 + d * 20.0, d * 0.0],
		"patas": [lado * 30.0 - morro * 16.0 + d * 1.0, lado * 7.0 - morro * 6.0 - d * 2.0],
	}
	for nombre in tomas:
		var t: Array = tomas[nombre]
		var p: Vector3 = t[0]
		# Que la camara no quede enterrada.
		var dir := (p - _planeta.global_position).normalized()
		var suelo := TERRENO.surface_radius(dir, R, SEMILLA, MAR)
		var alt := (p - _planeta.global_position).length() - suelo
		if alt < 1.8:
			p += dir * (1.8 - alt)
		_cam.global_position = p
		var mira: Vector3 = t[1] if (t[1] as Vector3).length_squared() > 0.0 else d * 0.5
		_cam.look_at(mira, d)
		for i in 6:
			await process_frame
		var img := get_root().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://shots"))
		img.save_png("user://shots/asiento_%d_%s_%s.png" % [caso, fase, nombre])


func _suelo(d: Vector3, morro: Vector3, lado: Vector3) -> void:
	if _suelo_mi != null:
		_suelo_mi.queue_free()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(LADO / CELDA)
	var c := _planeta.global_position
	var pts := []
	for i in n + 1:
		var fila := []
		for j in n + 1:
			var loc := lado * (-LADO * 0.5 + i * CELDA) + morro * (-LADO * 0.5 + j * CELDA)
			var dir := (loc - c).normalized()
			fila.append(c + dir * TERRENO.surface_radius(dir, R, SEMILLA, MAR))
		pts.append(fila)
	for i in n:
		for j in n:
			var a: Vector3 = pts[i][j]
			var b: Vector3 = pts[i + 1][j]
			var cc: Vector3 = pts[i + 1][j + 1]
			var dd: Vector3 = pts[i][j + 1]
			for v in [a, cc, b, a, dd, cc]:
				st.add_vertex(v)
	st.generate_normals()
	var malla := st.commit()
	# Horario visto desde fuera; si sale al reves, se ve igual con doble cara.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.36, 0.29)
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_suelo_mi = MeshInstance3D.new()
	_suelo_mi.mesh = malla
	_suelo_mi.material_override = mat
	_mundo.add_child(_suelo_mi)


func _luces() -> void:
	# Calcadas de scenes/Main.tscn (ver planet_shots.gd).
	_sol = DirectionalLight3D.new()
	_sol.light_color = Color(1.0, 0.96, 0.89)
	_sol.light_energy = 2.6
	_sol.light_specular = 1.2
	_sol.shadow_enabled = true
	_sol.shadow_bias = 0.04
	_sol.shadow_normal_bias = 1.5
	_sol.directional_shadow_max_distance = 400.0
	_mundo.add_child(_sol)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.45, 0.55, 0.7)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.55, 0.62)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	env.environment = e
	_mundo.add_child(env)


# Misma cuenta que HangarInterior._monta_interior.
func _t_interior(pos: Vector3, arriba: Vector3, eje_x_bruto: Vector3) -> Transform3D:
	var eje_y := arriba.normalized()
	var eje_x := (eje_x_bruto - eje_y * eje_x_bruto.dot(eje_y)).normalized()
	return Transform3D(Basis(eje_x, eje_y, eje_x.cross(eje_y).normalized()), pos)


# Menor altura sobre el terreno del piso de la bodega y del pasillo (coords
# del interior: x hacia el morro desde el umbral, piso a 0,08).
func _suelo_bodega(t: Transform3D) -> float:
	var m := INF
	for i in 25:
		for j in 9:
			var p: Vector3 = t * Vector3(i * 1.0, 0.08, -3.6 + j * 0.9)
			var r := p - _planeta.global_position
			m = minf(m, r.length() - TERRENO.surface_radius(r.normalized(), R, SEMILLA, MAR))
	return m
