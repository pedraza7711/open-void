extends SceneTree

# FOTOS DE LAS LIBREAS (con ventana). Naves posadas en fila, cada una con la
# librea que le llega del "servidor" (update_server_state con "pintura"), y
# el panel del astillero abierto.
#
#     node -e "console.log(JSON.stringify(require('./server/pinturas.js').catalogoParaCliente()))" > cat.json
#     CATALOGO=cat.json FOTOS=<dir> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/pintura_fotos.gd
#
#   01..03_fila   cuatro naves por foto (la primera de la 01, de serie)
#   04_cerca      una de cerca, de tres cuartos
#   05_panel      el panel de pintura del astillero
#   06_franja_matricula  la franja del ala y la matricula, de cerca

var _cam: Camera3D
var _naves: Array = []


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	get_root().size = Vector2i(1600, 900)
	_arranca.call_deferred()


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	await RenderingServer.frame_post_draw
	if dir != "":
		get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))
	print("  foto ", nombre)


func _datos(id: String, x: float, pintura: String) -> Dictionary:
	return {"id": id, "name": id, "entityType": "ship", "isNPC": false, "x": x, "y": 0.0, "z": 0.0,
		"speed": 0.0, "isLanded": true, "isOnFoot": true, "isInAtmosphere": true, "altitude": 0,
		"pintura": pintura, "shipModel": "scout", "matricula": "CL-%04d" % (abs(hash(id)) % 10000)}


func _escena() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.light_energy = 2.0
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 400.0
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-38, 140, 0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.6, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.78)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	mundo.add_child(we)
	var suelo := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(800, 800)
	suelo.mesh = plano
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.37, 0.35)
	suelo.material_override = mat
	suelo.position.y = -3.0
	mundo.add_child(suelo)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	_cam.far = 5000.0
	mundo.add_child(_cam)
	_cam.current = true


func _fila(ids: Array) -> void:
	for n in _naves:
		n.queue_free()
	_naves.clear()
	await process_frame
	for i in ids.size():
		var nid := "n%d_%s" % [i, ids[i]]
		var n: Node3D = (load("res://scenes/Ship.tscn") as PackedScene).instantiate()
		get_root().add_child(n)
		var d := _datos(nid, i * 34.0, ids[i])
		n.setup(nid, nid, false, d)
		n.update_server_state(d)
		n.global_position = Vector3(i * 34.0, 0.0, 0.0)
		_naves.append(n)


func _arranca() -> void:
	var red = get_root().get_node("NetworkManager")
	var ruta := OS.get_environment("CATALOGO")
	var cat = JSON.parse_string(FileAccess.get_file_as_string(ruta)) if ruta != "" else null
	if not (cat is Dictionary):
		print("  MAL  sin CATALOGO")
		quit(1)
		return
	PinturaNave.catalogo = cat
	red.pinturas_catalogo.emit()
	_escena()
	var ids: Array = [""]
	ids.append_array(cat.keys())
	var grupos := [ids.slice(0, 4), ids.slice(4, 8), ids.slice(8, 12)]
	for g in grupos.size():
		await _fila(grupos[g])
		var ancho: float = (grupos[g].size() - 1) * 34.0
		_cam.look_at_from_position(Vector3(ancho * 0.5 - 30.0, 30.0, 95.0), Vector3(ancho * 0.5, -2.0, 0.0))
		await _dura(3.5)
		await _foto("%02d_fila_%s" % [g + 1, "_".join(grupos[g].map(func(x): return x if x != "" else "serie"))])
	await _fila([ids[ids.size() - 3]])
	_cam.look_at_from_position(Vector3(-32.0, 9.0, 34.0), Vector3(0.0, -1.0, 0.0))
	await _dura(3.0)
	await _foto("04_cerca_" + str(ids[ids.size() - 3]))
	# La franja del ala y la matricula del costado (17/10/2026).
	await _fila(["bengala" if cat.has("bengala") else ids[1]])
	_cam.look_at_from_position(Vector3(-34.0, 9.0, 6.0), Vector3(-12.0, 2.0, -3.0))
	await _dura(3.0)
	await _foto("06_franja_matricula")

	red.pinturas_inventario = [cat.keys()[0], cat.keys()[3]]
	red.pintura_puesta = cat.keys()[3]
	var panel: Control = load("res://scripts/PinturaPanel.gd").new()
	var capa := CanvasLayer.new()
	get_root().add_child(capa)
	capa.add_child(panel)
	await process_frame
	panel.abre(7200)
	panel._elige(cat.keys()[6])
	await _dura(2.0)
	await _foto("05_panel")
	print("TODO CORRECTO")
	quit(0)
