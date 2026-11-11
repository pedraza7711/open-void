extends SceneTree

# Banco de los peatones de ambiente (scripts/PeatonesAmbiente.gd).
#
# Monta Jita Prime con sus CIUDADES DE VERDAD (las del servidor, volcadas
# a un json) y el parche de terreno, y mide contra lo que se DIBUJA, no
# contra la misma cuenta que usa el modulo:
#
#   - CALLE: la cota de cada peaton contra un rayo lanzado sobre la malla
#     construida de la ciudad (calzada, aceras y losa), y que ningun
#     peaton atraviese un edificio o un mueble (cajas de las instancias de
#     los MultiMesh de la ciudad).
#   - RONDA: sobre la losa (cota 0) y dentro de la plataforma.
#   - CAMPO: sobre el relieve exacto y nunca en el agua.
#   - Todos: aparecen a mas de 120 m.
#
#   node -e "const C=require('./server/planet_cities.js'); require('fs').writeFileSync('ciudades.json', JSON.stringify(C.generateCities({radius:7000,terrainSeed:3.7,seaLevel:0.30,planetType:'terrestrial'})))"
#   CIUDADES=ciudades.json godot --path client --script tests/peatones_ambiente.gd
#
# ROMPE=1 sube a todos los peatones 1,5 m: el banco tiene que fallar.
# FOTO=1 (con ventana) saca capturas en .../shots/peatones_*.png.

const DT := 1.0 / 30.0
const R := 7000.0
const SEED := 3.7
const SEA := 0.30

var _main: Node3D
var _planeta: Node3D
var _cam: Camera3D
var _peatones: Node3D
var _surf: Node3D
var _ciudades_nodo: Node3D
var _ciudades: Array = []
var _fallos := 0
var _fase := 0
var _cuadros := 0
var _espera := 0
var _fotos: Array = []
var _foto_i := 0
var _cajas := {}
var _formas := {}
var _nombres_cajas := {}
var _caja_persona := BoxShape3D.new()   # id de ciudad -> [AABB en coordenadas de la ciudad]


func _initialize() -> void:
	var lista = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CIUDADES")))
	if not (lista is Array) or lista.is_empty():
		print("Falta CIUDADES=<json>")
		quit(2)
		return
	_ciudades = lista

	var main_src := GDScript.new()
	main_src.source_code = "extends Node3D\nvar active_ships := {}\n"
	main_src.reload()
	_main = Node3D.new()
	_main.set_script(main_src)
	root.add_child(_main)

	var pl_src := GDScript.new()
	pl_src.source_code = "extends Node3D\nvar entity_type := \"planet\"\nvar planet_radius := 7000.0\nvar terrain_seed := 3.7\nvar sea_level := 0.30\nvar player_id := \"planet_jita_1\"\n"
	pl_src.reload()
	_planeta = Node3D.new()
	_planeta.set_script(pl_src)
	_main.add_child(_planeta)
	_main.active_ships["planet_jita_1"] = _planeta

	var sun_dir := Vector3(0.3, 0.8, 0.2).normalized()
	var sol := DirectionalLight3D.new()
	sol.light_energy = 2.6
	sol.shadow_enabled = true
	_main.add_child(sol)
	sol.look_at_from_position(Vector3.ZERO, -sun_dir, Vector3.UP if absf(sun_dir.y) < 0.99 else Vector3.RIGHT)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.50, 0.66, 0.88)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.7, 0.85)
	env.ambient_light_energy = 0.45
	we.environment = env
	_main.add_child(we)

	_surf = load("res://scripts/PlanetSurface.gd").new()
	_surf.sea_level = SEA
	_planeta.add_child(_surf)
	_surf.setup(R, SEED)
	_surf.set_ciudades(_ciudades)

	_ciudades_nodo = load("res://scripts/PlanetCity.gd").new()
	_planeta.add_child(_ciudades_nodo)
	_ciudades_nodo.setup(R, _ciudades, sun_dir, SEED, SEA)

	_cam = Camera3D.new()
	_cam.far = 20000.0
	_cam.near = 0.1
	_cam.fov = 65.0
	_main.add_child(_cam)
	_cam.make_current()

	_peatones = load("res://scripts/PeatonesAmbiente.gd").new()
	_main.add_child(_peatones)
	_peatones.set_process(false)
	_peatones.suaviza_altura = false


func _red() -> Node:
	return root.get_node_or_null("NetworkManager")


func _fija_red() -> void:
	# El autoload podria conectarse a un servidor y pisar las ciudades.
	var red := _red()
	if red:
		red.planet_cities["planet_jita_1"] = {"cities": _ciudades}


# --- Marco de una ciudad (el de PlanetCity._add_city) ---
func _marco(c: Dictionary) -> Transform3D:
	var up := Vector3(float(c["nx"]), float(c["ny"]), float(c["nz"])).normalized()
	var eje := Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT
	var der := eje.cross(up).normalized()
	var ade := up.cross(der)
	return Transform3D(Basis(der, up, ade), up * float(c["deckRadius"]))


func _holder(c: Dictionary) -> Node3D:
	for h in _ciudades_nodo.get_children():
		if str(h.get_meta("ciudad_id", "")) == str(c.get("id", c.get("name", "?"))):
			return h
	return null


func _prepara_colision(c: Dictionary) -> void:
	"""Cuerpo de colision con la malla construida de la ciudad, para los rayos,
	y las cajas de cada instancia de edificio y mueble."""
	var h := _holder(c)
	var geo := h.get_node("Geometria") as MeshInstance3D
	var body := StaticBody3D.new()
	body.collision_layer = 1 << 19
	var cs := CollisionShape3D.new()
	cs.shape = geo.mesh.create_trimesh_shape()
	body.add_child(cs)
	h.add_child(body)
	var cajas: Array = []
	var cuerpos := StaticBody3D.new()
	cuerpos.collision_layer = 1 << 20
	h.add_child(cuerpos)
	for mmi in h.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := (mmi as MultiMeshInstance3D).multimesh
		if mm == null or mm.mesh == null:
			continue
		if not _formas.has(mm.mesh):
			_formas[mm.mesh] = mm.mesh.create_trimesh_shape()
		for i in mm.instance_count:
			var cs2 := CollisionShape3D.new()
			cs2.shape = _formas[mm.mesh]
			cs2.transform = (mmi as Node3D).transform * mm.get_instance_transform(i)
			cuerpos.add_child(cs2)
		var caja := mm.mesh.get_aabb()
		var rel := (mmi as Node3D).transform
		for i in mm.instance_count:
			var a: AABB = (rel * mm.get_instance_transform(i)) * caja
			cajas.append(a.grow(-0.15))
			_nombres_cajas[cajas.size() - 1] = str(mmi.name)
	_cajas[str(c.get("id", ""))] = cajas
	if OS.get_environment("DEBUG") == "1":
		var muebles := 0
		for mmi in h.find_children("Mobiliario_*", "MultiMeshInstance3D", true, false):
			muebles += (mmi as MultiMeshInstance3D).multimesh.instance_count
		print("colision %s: %d formas de edificios y muebles, %d muebles" % [str(c.get("name", "?")), cuerpos.get_child_count(), muebles])


func _suelo_dibujado(c: Dictionary, local: Vector3) -> float:
	var h := _holder(c)
	var desde := h.to_global(Vector3(local.x, local.y + 60.0, local.z))
	var hasta := h.to_global(Vector3(local.x, local.y - 60.0, local.z))
	var q := PhysicsRayQueryParameters3D.create(desde, hasta, 1 << 19)
	var r := (root.get_world_3d().direct_space_state).intersect_ray(q)
	if r.is_empty():
		return NAN
	return h.to_local(r["position"]).y


func _camara_en_calle(c: Dictionary, k: int, u: float, eje: int, alto: float) -> void:
	var city_r := float(c["cityRadius"])
	var plat_r := float(c.get("platformRadius", 170.0))
	var pc: GDScript = load("res://scripts/PlanetCity.gd")
	var m: float = pc._lado_manzana(city_r, plat_r)
	var linea := float(k) * m + m * 0.5
	var x := u if eje == 0 else linea
	var z := linea if eje == 0 else u
	var xf := _marco(c)
	var ctx := {"dir": xf.basis.y, "der": xf.basis.x, "ade": xf.basis.z, "cubierta": float(c["deckRadius"]),
		"radio": R, "semilla": SEED, "mar": SEA}
	var y: float = pc._suelo(x, z, ctx) + 30.0
	var ojo := xf * Vector3(x, y + alto, z)
	var mira := xf * Vector3(x + (8.0 if eje == 0 else 0.0), y + alto, z + (8.0 if eje == 1 else 0.0))
	_cam.global_transform = Transform3D(Basis.looking_at(mira - ojo, xf.basis.y), ojo)


func _mide(etiqueta: String, modo: String, c: Dictionary, rompe: bool, segundos: float) -> void:
	_fija_red()
	var grupos: Array = _peatones.get("_grupos")
	if not _peatones.fuerza_grupo(modo, "Colono"):
		print("---  %-34s sin ruta desde aqui" % etiqueta)
		return
	var g: Dictionary = grupos[grupos.size() - 1]
	if OS.get_environment("ROMPE") == "2" and modo == "calle":
		g["carril"] = 11.4 * signf(float(g["carril"]))   # a la acera: farolas, arboles, bancos
	elif OS.get_environment("ROMPE") == "3" and modo == "calle":
		var cc_r: float = float(g["ciudad"]["calle"])
		g["carril"] = (cc_r * 0.5 - 3.0) * signf(float(g["carril"]))   # justo por la fila de farolas
	var cam := _cam
	var err_max := 0.0
	var choques := 0
	var agua := 0
	var fuera := 0
	var d_ini := INF
	var d_min := INF
	var pasos := 0
	var muestras := 0
	var peor := ""
	var visto_ini := false
	var vivo := true
	var xf_c := _marco(c) if not c.is_empty() else Transform3D()
	var cajas: Array = _cajas.get(str(c.get("id", "")), [])
	while pasos < int(segundos / DT):
		vivo = _peatones._mueve(g, DT, cam)
		pasos += 1
		if not vivo:
			break
		for mb in g["miembros"]:
			var nodo: Node3D = mb["nodo"]
			if rompe:
				nodo.global_position += nodo.global_transform.basis.y * 1.5
			var p := nodo.global_position
			var d := p.distance_to(cam.global_position)
			if pasos == 1:
				d_ini = minf(d_ini, d)
				if cam.is_position_in_frustum(p):
					visto_ini = true
			d_min = minf(d_min, d)
			if pasos % 3 != 0:
				continue
			muestras += 1
			if modo == "campo":
				var n := p.normalized()
				var h := PlanetTerrain.surface_radius(n, R, SEED, SEA)
				err_max = maxf(err_max, absf(p.length() - h))
				if h <= R + PlanetTerrain.MIN_HEIGHT + SEA * R * PlanetTerrain.AMPLITUDE_RATIO + 0.3:
					agua += 1
			else:
				var l := xf_c.affine_inverse() * p
				if modo == "ronda" and Vector2(l.x, l.z).length() > float(c.get("platformRadius", 170.0)) - 2.0:
					fuera += 1
				if true:
					# En el borde entre dos cajas de tramo (milimetros) vale cualquiera de las dos.
					var s := _suelo_dibujado(c, l)
					for dd in [Vector3(0.08, 0, 0), Vector3(-0.08, 0, 0), Vector3(0, 0, 0.08), Vector3(0, 0, -0.08)]:
						var s2 := _suelo_dibujado(c, l + dd)
						if not is_nan(s2) and (is_nan(s) or absf(l.y - s2) < absf(l.y - s)):
							s = s2
					if is_nan(s):
						if fuera == 0 and OS.get_environment("DEBUG") == "1":
							print("     fuera en ", l, " carril ", g["carril"], " calle ", g["ciudad"].get("calle"))
						fuera += 1
					else:
						if absf(l.y - s) > err_max:
							peor = "local=(%.1f, %.2f, %.1f) dibujado %.2f s=%.1f" % [l.x, l.y, l.z, s, float(g["s"])]
						err_max = maxf(err_max, absf(l.y - s))
				var pie := Vector3(l.x, l.y + 0.9, l.z)
				# Un cuerpo de persona (0,5 x 1,5 x 0,5, de 0,25 a 1,75 sobre el suelo)
				# contra la malla de verdad de cada edificio y mueble.
				_caja_persona.size = Vector3(0.5, 1.5, 0.5)
				var qs := PhysicsShapeQueryParameters3D.new()
				qs.shape = _caja_persona
				qs.collision_mask = 1 << 20
				qs.transform = Transform3D(nodo.global_transform.basis, p + nodo.global_transform.basis.y * 1.0)
				var toca := root.get_world_3d().direct_space_state.intersect_shape(qs, 1)
				if not toca.is_empty():
					if choques == 0 and OS.get_environment("DEBUG") == "1":
						print("     choque en ", pie)
					choques += 1
	if vivo:
		_peatones._borra(g)
	grupos.erase(g)
	var bien := (d_ini >= 120.0 or (d_ini >= 45.0 and not visto_ini)) and err_max < 0.35 and choques == 0 and agua == 0 and fuera == 0 and muestras > 0
	if not bien:
		_fallos += 1
		if peor != "" and OS.get_environment("DEBUG") == "1":
			print("     peor: ", peor, "  carril ", g.get("carril"))
	print("%s %-34s n=%d %5.0fs aparece %4.0f m, mas cerca %5.1f m, cota max %5.2f m, choques %d, agua %d, fuera %d" % [
		"BIEN" if bien else "MAL ", etiqueta + (" (fuera de vista)" if d_ini < 120.0 else ""), (g["miembros"] as Array).size(), pasos * DT, d_ini, d_min,
		err_max, choques, agua, fuera])


func _process(_delta: float) -> bool:
	_cuadros += 1
	_fija_red()
	match _fase:
		0:
			# Esperar a que las ciudades esten construidas (van en hilos).
			if _cuadros > 600 or (_ciudades_nodo.get("_en_obra") as Array).is_empty():
				for c in _ciudades:
					if _holder(c) != null and (_holder(c).get_node("Geometria") as MeshInstance3D).mesh != null:
						_prepara_colision(c)
				_fase = 1
				_espera = 3
		1:
			_espera -= 1
			if _espera > 0:
				return false
			if OS.get_environment("ESTADISTICA") == "1":
				_estadistica()
				quit(0)
				return true
			if OS.get_environment("SONDA") != "":
				_sonda()
				quit(0)
				return true
			var rompe := OS.get_environment("ROMPE") == "1"  # ROMPE=2: ver _mide
			seed(4321)
			var pc: GDScript = load("res://scripts/PlanetCity.gd")
			for c in _ciudades:
				var estilo := str(c.get("estilo", ""))
				var aceras: bool = not pc._catalogo_de(estilo).is_empty() and not pc._props_de(estilo).is_empty()
				print("ciudad %s (%s) aceras=%s" % [c["name"], estilo, aceras])
				for caso in [[2, 0.0, 0], [-3, 40.0, 1], [3, -60.0, 0], [-2, 30.0, 1]]:
					_camara_en_calle(c, caso[0], caso[2] * 0.0 + float(caso[1]), caso[2], 1.7)
					# Se baja la camara a la calle real (el suelo a +30 era para no quedar enterrada).
					var l := _marco(c).affine_inverse() * _cam.global_position
					var s := _suelo_dibujado(c, l)
					if not is_nan(s):
						_cam.global_position = _marco(c) * Vector3(l.x, s + 1.7, l.z)
					for k in 2:
						_mide("calle %s k=%d" % [str(c["name"]), int(caso[0])], "calle", c, rompe, 240.0)
				# En la pista.
				var xf := _marco(c)
				_cam.global_transform = Transform3D(Basis.looking_at(xf.basis.x, xf.basis.y), xf * Vector3(60.0, 1.7, 0.0))
				for k in 2:
					_mide("ronda %s" % str(c["name"]), "ronda", c, rompe, 200.0)
			# Campo: lejos de las ciudades.
			for n in _sitios_campo(4):
				var h := PlanetTerrain.surface_radius(n, R, SEED, SEA)
				_cam.global_transform = Transform3D(Basis.looking_at(n.cross(Vector3.RIGHT), n), n * (h + 1.7))
				for k in 3:
					_mide("campo %s" % str(n), "campo", {}, rompe, 240.0)
			# Coste de guion: 3 grupos de 5 en la calle mas llana medida.
			var c_cost: Dictionary = _ciudades[1]
			_camara_en_calle(c_cost, 2, 0.0, 0, 1.7)
			var grupos_c: Array = _peatones.get("_grupos")
			var hechos := 0
			for intento in 40:
				if hechos >= 3:
					break
				if _peatones.fuerza_grupo("calle", "Colono"):
					var gg: Dictionary = grupos_c[grupos_c.size() - 1]
					if (gg["miembros"] as Array).size() == 5:
						hechos += 1
					else:
						_peatones._borra(gg)
						grupos_c.erase(gg)
			var t0 := Time.get_ticks_usec()
			for k in 300:
				for gg in grupos_c:
					_peatones._mueve(gg, 1.0 / 60.0, _cam)
			print("coste de mover %d personas: %.3f ms por fotograma" % [_peatones.num_personas(), float(Time.get_ticks_usec() - t0) / 300000.0])
			for gg in grupos_c:
				_peatones._borra(gg)
			grupos_c.clear()
			print("PEATONES AMBIENTE: ", "TODO CORRECTO" if _fallos == 0 else "%d FALLOS" % _fallos)
			if OS.get_environment("FOTO") != "1":
				quit(1 if _fallos > 0 else 0)
				return true
			_prepara_fotos()
			_fase = 2
		2:
			_foto()
	return false


# ------------------------------------------------------------
#  Fotos
# ------------------------------------------------------------

func _prepara_fotos() -> void:
	# [nombre, modo, ciudad o {}, colocar camara]
	var c0: Dictionary = _ciudades[0]
	var c1: Dictionary = _ciudades[min(1, _ciudades.size() - 1)]
	_fotos = [["calle_a", "calle", c1, [2, 0.0, 0]], ["calle_b", "calle", c1, [-3, 40.0, 1]], ["calle_c", "calle", c0, [3, -60.0, 0]],
		["ronda", "ronda", c0, 0], ["campo", "campo", {}, 0]]
	_foto_i = 0
	_espera = 0


var _grupo_foto = null
var _estado_foto := 0


func _foto() -> void:
	if _foto_i >= _fotos.size():
		quit(0)
		return
	var f: Array = _fotos[_foto_i]
	var c: Dictionary = f[2]
	match _estado_foto:
		0:
			for g in (_peatones.get("_grupos") as Array):
				_peatones._borra(g)
			(_peatones.get("_grupos") as Array).clear()
			if f[1] == "calle":
				_camara_en_calle(c, int(f[3][0]), float(f[3][1]), int(f[3][2]), 1.7)
				var l := _marco(c).affine_inverse() * _cam.global_position
				var s := _suelo_dibujado(c, l)
				if not is_nan(s):
					_cam.global_position = _marco(c) * Vector3(l.x, s + 1.7, l.z)
			elif f[1] == "ronda":
				var xf := _marco(c)
				var rr := float(c.get("platformRadius", 170.0)) - 14.0
				_cam.global_transform = Transform3D(Basis.looking_at(xf.basis.z, xf.basis.y), xf * Vector3(rr, 1.7, 0.0))
			else:
				var n: Vector3 = _sitios_campo(1)[0]
				var h := PlanetTerrain.surface_radius(n, R, SEED, SEA)
				_cam.global_transform = Transform3D(Basis.looking_at(n.cross(Vector3.RIGHT), n), n * (h + 1.7))
			seed(77 + _foto_i)
			var ok := false
			for intento in 12:
				if _peatones.fuerza_grupo(f[1]):
					ok = true
					break
			if not ok:
				print("foto %s: sin ruta" % f[0])
				_foto_i += 1
				return
			_grupo_foto = (_peatones.get("_grupos") as Array)[0]
			# Avanza (sin dibujar) hasta lo mas cerca que pasa, o a 12 m.
			var d_min := INF
			for i in 30 * 400:
				if not _peatones._mueve(_grupo_foto, DT, _cam):
					break
				var d: float = (_grupo_foto["miembros"][0]["nodo"] as Node3D).global_position.distance_to(_cam.global_position)
				if d < 12.0 or (d > d_min + 0.5 and d_min < 80.0):
					break
				d_min = minf(d_min, d)
			_estado_foto = 1
			_espera = 0
		1:
			# La camara mira al grupo, y se deja correr unos cuadros (patch, animacion).
			var centro := Vector3.ZERO
			for mb in _grupo_foto["miembros"]:
				centro += (mb["nodo"] as Node3D).global_position
			centro /= float((_grupo_foto["miembros"] as Array).size())
			var up := (_cam.global_position - _planeta.global_position).normalized()
			_cam.global_transform = Transform3D(Basis.looking_at(centro + up * 0.9 - _cam.global_position, up), _cam.global_position)
			_surf.update_for_viewer(_surf.to_local(_cam.global_position))
			_peatones._mueve(_grupo_foto, 1.0 / 60.0, _cam)
			_espera += 1
			if _espera == 89:
				for mb in _grupo_foto["miembros"]:
					var nd: Node3D = mb["nodo"]
					var geos := nd.find_children("*", "GeometryInstance3D", true, false)
					var vis := 0
					for gg in geos:
						if (gg as GeometryInstance3D).is_visible_in_tree():
							vis += 1
					var cam_l := _cam.global_transform.affine_inverse() * nd.global_position
					print("  miembro a ", nd.global_position.distance_to(_cam.global_position), " m, en camara ", cam_l, " geos ", geos.size(), " visibles ", vis, " en arbol ", nd.is_inside_tree(), " aabb ", (geos[0] as GeometryInstance3D).get_aabb() if geos.size() > 0 else "-")
			if _espera > 90:
				var img := root.get_viewport().get_texture().get_image()
				var dir_shots := OS.get_user_data_dir() + "/shots"
				DirAccess.make_dir_recursive_absolute(dir_shots)
				img.save_png(dir_shots + "/peatones_%s.png" % f[0])
				print("foto: peatones_%s.png" % f[0])
				_estado_foto = 0
				_foto_i += 1


func _sonda() -> void:
	var partes := OS.get_environment("SONDA").split(",")
	var c: Dictionary = _ciudades[int(partes[0])]
	var x := float(partes[1])
	var z := float(partes[2])
	_fija_red()
	_peatones.set("_planeta", _planeta)
	_peatones._lee_sitios()
	var cc: Dictionary = (_peatones.get("_ciudades") as Array)[int(partes[0])]
	var pc: GDScript = load("res://scripts/PlanetCity.gd")
	print("manzana ", cc["manzana"], " calle ", cc["calle"], " libre ", cc["libre"])
	print("terreno ", pc._suelo(x, z, cc["ctx"]))
	print("altura_calle ", _peatones._altura_calle(cc, Vector2(x, z), {"eje": 1, "linea": 0.0}, cc["aceras"]))
	for dz in [-0.6, -0.4, -0.2, 0.0, 0.2, 0.4, 0.6]:
		print("  dz ", dz, " -> ", _peatones._altura_calle(cc, Vector2(x, z + dz), {"eje": 1, "linea": 0.0}, cc["aceras"]))
	for eje in [0, 1]:
		var cd: Vector2 = _peatones._cota_de(cc, eje, Vector2(x, z))
		print("eje ", eje, " dist/cota ", cd)
	# Todos los cortes del rayo, de arriba abajo.
	var h := _holder(c)
	var y := 200.0
	var excl: Array = []
	for i in 6:
		var q := PhysicsRayQueryParameters3D.create(h.to_global(Vector3(x, y, z)), h.to_global(Vector3(x, -400.0, z)), 1 << 19)
		var r := root.get_world_3d().direct_space_state.intersect_ray(q)
		if r.is_empty():
			break
		var l := h.to_local(r["position"])
		print("corte y=", l.y, " normal ", h.global_transform.basis.inverse() * (r["normal"] as Vector3))
		var fi := int(r.get("face_index", -1))
		var geo := h.get_node("Geometria") as MeshInstance3D
		var arr := geo.mesh.surface_get_arrays(0)
		var idx = arr[Mesh.ARRAY_INDEX]
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cols = arr[Mesh.ARRAY_COLOR]
		if fi >= 0:
			var i0: int = idx[fi * 3] if idx != null else fi * 3
			print("   tri ", vs[i0], " col ", cols[i0] if cols != null else "-")
			# La caja entera: vertices con el mismo color cerca.
			var lo := Vector3(INF, INF, INF)
			var hi := -lo
			for k in vs.size():
				if cols[k] == cols[i0] and vs[k].distance_to(vs[i0]) < 40.0:
					lo = lo.min(vs[k]); hi = hi.max(vs[k])
			print("   caja del mismo color cerca: ", lo, " .. ", hi)
		y = l.y - 0.05


func _sitios_campo(cuantos: int) -> Array:
	"""Direcciones en tierra firme, llanas y lejos de las ciudades."""
	var sitios: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var mar := R + PlanetTerrain.MIN_HEIGHT + SEA * R * PlanetTerrain.AMPLITUDE_RATIO
	while sitios.size() < cuantos:
		var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var h := PlanetTerrain.surface_radius(n, R, SEED, SEA)
		if h < mar + 15.0:
			continue
		var lejos := true
		for c in _ciudades:
			var nc := Vector3(float(c["nx"]), float(c["ny"]), float(c["nz"])).normalized()
			if n.dot(nc) > cos(1400.0 / R):
				lejos = false
		if lejos:
			sitios.append(n)
	return sitios


func _estadistica() -> void:
	"""Lo transitable que es la reticula: el salto vertical en cada UNION de
	dos tramos contiguos (justo antes y justo despues del nodo), la pendiente
	de cada tramo, el desnivel entre las dos calzadas en cada cruce, y la
	cuenta de la calzada contra un rayo sobre la malla dibujada."""
	_fija_red()
	_peatones.set("_planeta", _planeta)
	_peatones._lee_sitios()
	var pc: GDScript = load("res://scripts/PlanetCity.gd")
	var errores := 0
	for cc in (_peatones.get("_ciudades") as Array):
		var m: float = cc["manzana"]
		var city_r: float = cc["city_r"]
		var hist := [0, 0, 0, 0, 0]   # <0.6, <1.2, <2, <4, >=4
		var total := 0
		var pend: Array = []
		var pend_t: Array = []
		var cruces: Array = []
		var rayo_max := 0.0
		var rayos := 0
		var n := int(ceil(city_r / m))
		var c_json: Dictionary = {}
		for cj in _ciudades:
			if str(cj.get("id", cj.get("name", "?"))) == str(cc["id"]):
				c_json = cj
		for eje in [0, 1]:
			for k in range(-n, n + 1):
				var linea := float(k) * m + m * 0.5
				if absf(linea) >= city_r - 10.0:
					continue
				var media := sqrt(maxf(city_r * city_r - linea * linea, 1.0)) - 12.0
				var piezas: Array = pc._piezas_calle(media, m, cc["calle"])
				for t in piezas.size():
					var u0: float = piezas[t][0]
					var u1: float = piezas[t][1]
					var u := (u0 + u1) * 0.5
					var seg := u1 - u0
					if not _peatones._tramo_dibujado(cc, eje, linea, u) or seg < 0.1:
						continue
					pend.append(absf(_peatones._cota(cc, eje, linea, u1 - 0.01) - _peatones._cota(cc, eje, linea, u0 + 0.01)) / (seg - 0.02))
					var q0: Vector2 = _peatones._punto(eje, linea, u0)
					var q1: Vector2 = _peatones._punto(eje, linea, u1)
					pend_t.append(absf(pc._suelo(q1.x, q1.y, cc["ctx"]) - pc._suelo(q0.x, q0.y, cc["ctx"])) / seg)
					# Union con la pieza siguiente, si tambien se dibuja.
					if t + 1 < piezas.size() and _peatones._tramo_dibujado(cc, eje, linea, (float(piezas[t + 1][0]) + float(piezas[t + 1][1])) * 0.5):
						var d := absf(_peatones._cota(cc, eje, linea, u1 + 0.01) - _peatones._cota(cc, eje, linea, u1 - 0.01))
						total += 1
						hist[0 if d < 0.6 else (1 if d < 1.2 else (2 if d < 2.0 else (3 if d < 4.0 else 4)))] += 1
					# Cruce con la calle del otro eje que pase por esta pieza.
					var j := roundf((u - m * 0.5) / m) * m + m * 0.5
					if eje == 0 and j >= u0 and j <= u1 and _peatones._tramo_dibujado(cc, 1 - eje, j, linea):
						cruces.append(absf(_peatones._cota(cc, eje, linea, j) - _peatones._cota(cc, 1 - eje, j, linea)))
					# La calzada calculada contra la dibujada (a un 30 % de la pieza, a 3 m del eje).
					if t % 3 == 0 and not c_json.is_empty():
						var uu := u0 + seg * 0.3
						var p2: Vector2 = _peatones._punto(eje, linea, uu) + (Vector2(0.0, 3.0) if eje == 0 else Vector2(3.0, 0.0))
						var esperado: float = _peatones._altura_calle(cc, p2, {"eje": eje, "linea": linea}, cc["aceras"])
						var dib := _suelo_dibujado(c_json, Vector3(p2.x, esperado, p2.y))
						if not is_nan(dib):
							rayos += 1
							rayo_max = maxf(rayo_max, absf(dib - esperado))
		pend.sort()
		cruces.sort()
		pend_t.sort()
		var pc_p := func(a: Array, q: float) -> float: return 0.0 if a.is_empty() else float(a[mini(a.size() - 1, int(q * a.size()))])
		print("%s: %d uniones; <0.6 m %d%%, 0.6-1.2 %d%%, 1.2-2 %d%%, 2-4 %d%%, >4 %d%%" % [cc["id"], total,
			100 * hist[0] / max(total, 1), 100 * hist[1] / max(total, 1), 100 * hist[2] / max(total, 1),
			100 * hist[3] / max(total, 1), 100 * hist[4] / max(total, 1)])
		print("    pendiente de los tramos: mediana %.0f%%, p90 %.0f%%, p99 %.0f%%, max %.0f%%" % [
			100.0 * pc_p.call(pend, 0.5), 100.0 * pc_p.call(pend, 0.9), 100.0 * pc_p.call(pend, 0.99), 100.0 * pc_p.call(pend, 1.0)])
		print("    pendiente del terreno bajo ellos: mediana %.0f%%, p90 %.0f%%, p99 %.0f%%, max %.0f%%" % [
			100.0 * pc_p.call(pend_t, 0.5), 100.0 * pc_p.call(pend_t, 0.9), 100.0 * pc_p.call(pend_t, 0.99), 100.0 * pc_p.call(pend_t, 1.0)])
		print("    desnivel en los cruces (%d): mediana %.2f m, p90 %.2f m, max %.2f m" % [cruces.size(),
			pc_p.call(cruces, 0.5), pc_p.call(cruces, 0.9), pc_p.call(cruces, 1.0)])
		print("    calzada calculada contra la dibujada: %d rayos, peor %.3f m" % [rayos, rayo_max])
		if rayos == 0 or rayo_max > 0.05:
			errores += 1
	print("ESTADISTICA: ", "la cuenta casa con la malla" if errores == 0 else "%d CIUDADES NO CASAN" % errores)
