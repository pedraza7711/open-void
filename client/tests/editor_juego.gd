extends SceneTree

# EL EDITOR DE MAPA EN EL JUEGO REAL (con ventana)
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=editor_juego VENTANA=1 FOTOS=<dir> \
#         node server/tests/carga_cliente_real.js
#
# Entra como admin sobre el hangar de una ciudad, abre el editor (F10) y hace lo que haria una persona:
# coloca una caja en la bahia, la arrastra con la flecha X del manipulador, la estira, le cambia el color,
# oculta una consola del hangar y la restaura, deshace, y guarda un punto. Cada cosa se comprueba cuando
# el servidor la confirma (lo que se dibuja es lo que vuelve de el).

var fallos := 0
var _red: Node
var _main: Node
var _me: Node
var _ed: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	create_timer(150.0).timeout.connect(func():
		print("  MAL  el banco no termino en 150 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _dura(seg: float) -> void:
	await _espera(func(): return false, seg)


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _marco(tipo: String) -> String:
	for k in _me.marcos():
		if str(k).begins_with(tipo + ":") and bool(_me.marcos()[k].get("listo", false)):
			return k
	return ""


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_me = get_root().get_node("MapaEditado")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	comprueba("el servidor dice que es admin", await _espera(func(): return _red.es_admin, 15.0))
	var hay := await _espera(func(): return _marco("hangar") != "" and _marco("ciudad") != "" and _marco("sistema") != "", 40.0)
	comprueba("se registran los marcos: sistema, ciudad y hangar", hay, str(_me.marcos().keys()))
	if not hay:
		_fin()
		return
	_ed = _main.find_child("EditorMapa", true, false)
	var tecla := InputEventKey.new()
	tecla.keycode = KEY_F10
	tecla.pressed = true
	Input.parse_input_event(tecla)
	comprueba("F10 abre el editor", await _espera(func(): return _ed.activo, 3.0))

	# --- Colocar una caja (forma) en la bahia del hangar, a la vista de la camara del editor ---
	var mh := _marco("hangar")
	var hang: Node3D = _me.marco(mh)["nodo"]
	var cam: Camera3D = _ed._cam
	cam.global_transform = Transform3D.IDENTITY
	cam.global_position = hang.to_global(Vector3(-4.0, 3.2, 12.0))
	cam.look_at(hang.to_global(Vector3(-4.0, 1.4, 5.0)), hang.global_transform.basis.y.normalized())
	await _dura(0.2)
	var arriba := hang.global_transform.basis.y.normalized()
	comprueba("la camara del editor queda derecha (su arriba es el del hangar)", cam.global_transform.basis.y.normalized().dot(arriba) > 0.7,
		"%.2f" % cam.global_transform.basis.y.normalized().dot(arriba))
	_ed._mira(Vector2(120, 40))
	comprueba("  y al girarla con el raton sigue derecha", absf(cam.global_transform.basis.x.normalized().dot(arriba)) < 0.01)
	var ref := mh.get_slice(":", 1)
	var pedido: int = _red.send_editor_op({"op": "crea", "obj": {"fuente": {"tipo": "forma", "ref": "caja"},
		"marco": {"tipo": "hangar", "ref": ref}, "pos": [-4.0, 1.4, 5.0], "escala": [1, 1, 1],
		"colores": {"Forma#0": {"color": [0.9, 0.3, 0.1]}}}})
	_ed._espera_id = pedido
	var ok := await _espera(func(): return not _ed._sel.is_empty(), 5.0)
	comprueba("coloca una caja en la bahia y queda elegida", ok)
	if not ok:
		_fin()
		return
	var id: String = _ed._sel["id"]
	var nodo: Node3D = _ed._sel["nodo"]
	await _dura(0.5)
	var cuerpos: Array = _me.marco(mh)["cuerpos"].get(id, [])
	comprueba("  con su colision (capa del piloto a pie)", cuerpos.size() == 1 and (cuerpos[0] as StaticBody3D).collision_layer == 4)
	await _foto("editor_1_colocada")

	# --- Elegir con el raton lo colocado (antes elegia las nubes del planeta, que rodean la camara) ---
	_ed._deselecciona()
	var centro_caja: Vector3 = nodo.global_transform * _me.caja_de(nodo).get_center()
	_ed._clic(cam.unproject_position(centro_caja), false)
	comprueba("un clic sobre la caja la elige (en la bahia)", not _ed._sel.is_empty() and str(_ed._sel.get("id", "")) == id,
		str(_ed._sel.get("tipo", "")) + " " + str(_ed._sel.get("id", _ed._sel.get("clave", ""))))
	var mc0 := ""
	for k in _me.marcos():
		if str(k) == "ciudad:" + ref:
			mc0 = k
	if mc0 != "":
		# Fuera, en la cubierta de la ciudad: un escritorio y una silla, como los puso el usuario.
		var hold: Node3D = _me.marco(mc0)["nodo"]
		var pd: int = _red.send_editor_op({"op": "crea", "obj": {"fuente": {"tipo": "deco", "ref": "escritorio"},
			"marco": {"tipo": "ciudad", "ref": ref}, "pos": [60.0, 0.0, 60.0], "escala": [3.2, 3.2, 3.2]}})
		_ed._espera_id = pd
		await _espera(func(): return not _ed._sel.is_empty() and str(_ed._sel.get("marco", "")) == mc0, 5.0)
		var id_esc: String = str(_ed._sel.get("id", ""))
		var n_esc: Node3D = _me.marco(mc0)["objetos"].get(id_esc)
		comprueba("coloca un escritorio en la ciudad", n_esc != null, id_esc)
		if n_esc != null:
			var c_esc: Vector3 = n_esc.global_transform * _me.caja_de(n_esc).get_center()
			var arriba_c := hold.global_transform.basis.y.normalized()
			cam.global_position = c_esc + arriba_c * 6.0 + hold.global_transform.basis.x.normalized() * 10.0
			cam.look_at(c_esc, arriba_c)
			await _dura(0.2)
			_ed._deselecciona()
			_ed._clic(cam.unproject_position(c_esc), false)
			comprueba("un clic sobre un escritorio en la ciudad lo elige (no las nubes)", str(_ed._sel.get("id", "")) == id_esc,
				str(_ed._sel.get("tipo", "")) + " " + str(_ed._sel.get("id", _ed._sel.get("clave", ""))))
			_ed._selecciona({"tipo": "obj", "marco": mc0, "id": id_esc, "nodo": n_esc})
			_ed._borra()
			await _dura(0.5)
		cam.global_transform = Transform3D.IDENTITY
		cam.global_position = hang.to_global(Vector3(-4.0, 3.2, 12.0))
		cam.look_at(hang.to_global(Vector3(-4.0, 1.4, 5.0)), hang.global_transform.basis.y.normalized())
		await _dura(0.2)
	_ed._selecciona({"tipo": "obj", "marco": mh, "id": id, "nodo": _me.marco(mh)["objetos"][id]})
	nodo = _ed._sel["nodo"]

	# --- Una luz colocada ilumina (en una base especular su alcance salia negativo: apagada) ---
	var pl: int = _red.send_editor_op({"op": "crea", "obj": {"fuente": {"tipo": "luz", "ref": ""},
		"marco": {"tipo": "hangar", "ref": ref}, "pos": [-8.0, 3.0, 5.0], "props": {"energia": 3.0, "alcance": 8.0}}})
	_ed._espera_id = pl
	await _espera(func(): return not _ed._sel.is_empty() and str(_ed._sel.get("id", "")) != id, 5.0)
	var id_luz := str(_ed._sel.get("id", ""))
	var n_luz = _me.marco(mh)["objetos"].get(id_luz)
	var luz: OmniLight3D = (n_luz as Node).get_node_or_null("Luz") if n_luz != null else null
	comprueba("una luz colocada ilumina (alcance positivo, a escala del hangar)", luz != null and luz.omni_range > 20.0 and luz.light_energy > 2.9,
		str(luz.omni_range) if luz != null else "sin luz")
	if n_luz != null:
		_ed._borra()
		await _dura(0.5)
	_ed._selecciona({"tipo": "obj", "marco": mh, "id": id, "nodo": _me.marco(mh)["objetos"][id]})
	nodo = _ed._sel["nodo"]

	# --- Arrastrar la flecha X del manipulador ---
	_ed._pon_modo("mover")
	await _dura(0.3)
	var g: Node3D = _ed._gizmo
	var punta: Vector3 = g.global_position + g.eje(0) * g.tam * 0.8
	var p0 := cam.unproject_position(punta)
	var x0: float = nodo.position.x
	_ed._clic(p0, false)
	comprueba("clic en la flecha X empieza a arrastrar", not _ed._arrastre.is_empty(), str(_ed._arrastre.get("asa", "")))
	var p1 := cam.unproject_position(punta + g.eje(0) * 2.0)
	for i in 10:
		_ed._arrastra(p0.lerp(p1, (i + 1) / 10.0), false)
		await process_frame
	_ed._suelta()
	await _dura(1.0)
	var dato: Dictionary = _me.marco(mh)["datos"].get(id, {})
	comprueba("  y el servidor guarda la caja movida por su eje", absf(float(dato.get("pos", [0])[0]) - x0) > 0.5,
		"x %.2f -> %.2f" % [x0, float(dato.get("pos", [0])[0])])
	await _foto("editor_2_movida")

	# --- Estirar por el inspector y cambiar el color ---
	_ed._selecciona({"tipo": "obj", "marco": mh, "id": id, "nodo": _me.marco(mh)["objetos"][id]})
	(_ed._campos["esc1"] as SpinBox).value = 3.0
	_ed._color.color = Color(0.1, 0.4, 1.0)
	_ed._cambia_color()
	await _dura(1.5)
	dato = _me.marco(mh)["datos"].get(id, {})
	comprueba("estirada a 3 de alto", absf(float(dato.get("escala", [1, 1, 1])[1]) - 3.0) < 0.01, str(dato.get("escala")))
	var col: Array = dato.get("colores", {}).get("Forma#0", {}).get("color", [0, 0, 0])
	comprueba("  y pintada de azul", float(col[2]) > 0.9 and float(col[0]) < 0.2, str(col))
	var mi := (_me.marco(mh)["objetos"][id] as Node3D).get_node("Forma") as MeshInstance3D
	var mat := mi.get_surface_override_material(0) as StandardMaterial3D
	comprueba("  el color se ve en la malla", mat != null and mat.albedo_color.b > 0.9 and mi.material_override == null
		and mi.get_active_material(0) == mat)
	await _foto("editor_3_estirada_azul")

	# --- Girada y estirada a la vez: se estira el eje DEL OBJETO (antes, el del marco) ---
	var q90 := Quaternion(Vector3.UP, PI * 0.5)
	_red.send_editor_op({"op": "edita", "id": id, "cambios": {"rot": [q90.x, q90.y, q90.z, q90.w], "escala": [3.0, 1.0, 1.0]}})
	await _dura(1.0)
	var bx: Vector3 = (_me.marco(mh)["objetos"][id] as Node3D).transform.basis.x
	comprueba("girada 90° y estirada en su X: su eje X mide 3 y apunta a -Z del marco", absf(bx.length() - 3.0) < 0.01 and bx.normalized().dot(Vector3(0, 0, -1)) > 0.99,
		str(bx))
	_ed._selecciona({"tipo": "obj", "marco": mh, "id": id, "nodo": _me.marco(mh)["objetos"][id]})
	await _dura(0.2)
	comprueba("  y el inspector la lee igual (giro 90, escala 3)", absf((_ed._campos["rot1"] as SpinBox).value - 90.0) < 0.5
		and absf((_ed._campos["esc0"] as SpinBox).value - 3.0) < 0.01)
	_red.send_editor_op({"op": "edita", "id": id, "cambios": {"rot": [0, 0, 0, 1], "escala": [1.0, 3.0, 1.0]}})
	await _dura(0.8)

	# --- Los NPC y los textos del suelo que ya estaban: se eligen con un clic y se ocultan ---
	var cam_antes := cam.global_transform
	var arriba_h := hang.global_transform.basis.y.normalized()
	cam.global_transform = Transform3D.IDENTITY
	cam.global_position = hang.to_global(Vector3(-6.6, 2.4, 7.2))          # de frente: la consola queda detras
	cam.look_at(hang.to_global(Vector3(-6.6, 1.8, 10.4)), arriba_h)
	await _dura(0.3)
	_ed._deselecciona()
	_ed._clic(cam.unproject_position(hang.to_global(Vector3(-6.6, 1.9, 10.4))), false)
	var npc = _ed._sel.get("nodo")
	comprueba("un clic en un mecanico que ya estaba lo elige entero", _ed._sel.get("tipo") == "fija" and npc != null and npc.has_method("viste_look"),
		str(_ed._sel.get("clave", "")))
	if npc != null and npc.has_method("viste_look"):
		var clave_npc: String = _ed._sel["clave"]
		_ed._borra()
		comprueba("  y se oculta", await _espera(func(): return not (npc as Node3D).visible, 4.0))
		_me._pide_todos()
		await _dura(1.0)
		comprueba("  y sigue oculto al recargar la zona (su ruta es estable)", not (npc as Node3D).visible, clave_npc)
		_red.send_editor_op({"op": "restaura_fija", "clave": clave_npc})
		await _espera(func(): return (npc as Node3D).visible, 4.0)
	cam.global_transform = Transform3D.IDENTITY
	cam.global_position = hang.to_global(Vector3(-4.2, 4.5, 6.5))           # desde el norte, sin la oficina sur delante
	cam.look_at(hang.to_global(Vector3(-4.2, 0.92, 9.6)), arriba_h)
	await _dura(0.3)
	_ed._deselecciona()
	_ed._clic(cam.unproject_position(hang.to_global(Vector3(-4.2, 0.92, 9.6))), false)
	comprueba("un clic en el «BAHÍA 07» pintado en el suelo lo elige", _ed._sel.get("nodo") is Label3D,
		str(_ed._sel.get("clave", "")))
	cam.global_transform = cam_antes
	_ed._deselecciona()

	# --- Pieza fija: ocultar una consola del hangar y restaurarla ---
	var consola := hang.get_node_or_null("Consola_05") as Node3D
	comprueba("la consola del hangar existe", consola != null)
	if consola != null:
		_ed._selecciona({"tipo": "fija", "marco": mh, "clave": mh + "/Consola_05", "nodo": consola})
		_ed._borra()
		comprueba("Supr oculta una pieza del juego", await _espera(func(): return not consola.visible, 4.0))
		_red.send_editor_op({"op": "restaura_fija", "clave": mh + "/Consola_05"})
		comprueba("  y restaurarla la devuelve", await _espera(func(): return consola.visible, 4.0))
		_red.send_editor("deshacer")
		comprueba("deshacer la restauracion la vuelve a ocultar", await _espera(func(): return not consola.visible, 4.0))
		_red.send_editor("deshacer")
		comprueba("  y deshacer otra vez la vuelve a mostrar", await _espera(func(): return consola.visible, 4.0))

	# --- Un edificio de la ciudad (instancia de un MultiMesh): moverlo, ocultarlo y restaurarlo ---
	var mc := ""
	for k in _me.marcos():
		if str(k).begins_with("ciudad:") and str(k).get_slice(":", 1) == ref:
			mc = k
	var mmi: MultiMeshInstance3D = null
	if mc != "":
		for v in (_me.marco(mc)["nodo"] as Node3D).find_children("Edificios_*", "MultiMeshInstance3D", false, false):
			if (v as MultiMeshInstance3D).multimesh != null and (v as MultiMeshInstance3D).multimesh.instance_count > 0:
				mmi = v
				break
	comprueba("la ciudad tiene edificios que se pueden elegir", mmi != null)
	if mmi != null:
		var clave_ed := "%s/%s#0" % [mc, mmi.name]
		var xf0 := mmi.multimesh.get_instance_transform(0)
		_ed._selecciona({"tipo": "fija", "marco": mc, "clave": clave_ed, "mmi": mmi, "instancia": 0})
		(_ed._campos["pos0"] as SpinBox).value = xf0.origin.x + 30.0
		await _dura(1.5)
		var fija: Dictionary = _me.marco(mc)["fijas"].get(clave_ed, {})
		comprueba("mueve un edificio de la ciudad", fija.has("pos") and absf(mmi.multimesh.get_instance_transform(0).origin.x - xf0.origin.x - 30.0) < 0.1,
			str(fija.get("pos", [])))
		_ed._borra()
		comprueba("  lo oculta", await _espera(func(): return mmi.multimesh.get_instance_transform(0).basis.get_scale().length() < 0.001, 4.0))
		_red.send_editor_op({"op": "restaura_fija", "clave": clave_ed})
		comprueba("  y lo restaura donde estaba", await _espera(func(): return mmi.multimesh.get_instance_transform(0).origin.distance_to(xf0.origin) < 0.01, 4.0))

	# --- Varios a la vez: la caja y la consola, movidas juntas por la flecha X y deshechas de una vez ---
	if consola != null:
		_ed._selecciona({"tipo": "obj", "marco": mh, "id": id, "nodo": _me.marco(mh)["objetos"][id]})
		_ed._alterna_eleccion({"tipo": "fija", "marco": mh, "clave": mh + "/Consola_05", "nodo": consola})
		comprueba("Mayús+clic suma una pieza del juego a la seleccion", _ed._elegidos().size() == 2 and not _ed._detalle.visible)
		var caja_n: Node3D = _me.marco(mh)["objetos"][id]
		var c0 := caja_n.global_position
		var k0 := consola.global_position
		_ed._pon_modo("mover")
		await _dura(0.3)
		var g2: Node3D = _ed._gizmo
		comprueba("  el manipulador va al centro del grupo", g2.global_position.distance_to((c0 + k0) * 0.5) < 0.01)
		var pt: Vector3 = g2.global_position + g2.eje(0) * g2.tam * 0.8
		var q0 := cam.unproject_position(pt)
		_ed._clic(q0, false)
		var q1 := cam.unproject_position(pt + g2.eje(0) * 1.5)
		for i in 10:
			_ed._arrastra(q0.lerp(q1, (i + 1) / 10.0), false)
			await process_frame
		_ed._suelta(q1)
		await _dura(1.0)
		var dc := (_me.marco(mh)["objetos"][id] as Node3D).global_position - c0
		var dk := consola.global_position - k0
		comprueba("  y los mueve juntos lo mismo", dc.length() > 0.5 and dc.distance_to(dk) < 0.05,
			"%s / %s" % [dc, dk])
		comprueba("  el servidor guarda los dos", (_me.marco(mh)["fijas"] as Dictionary).has(mh + "/Consola_05"))
		_red.send_editor("deshacer")
		comprueba("  y un solo deshacer los devuelve a los dos", await _espera(func():
			return consola.global_position.distance_to(k0) < 0.01 and (_me.marco(mh)["objetos"][id] as Node3D).global_position.distance_to(c0) < 0.01, 4.0))
		_ed._deselecciona()

		# --- Duplicar una pieza del juego: una copia del editor, elegida, donde estaba la original ---
		_ed._selecciona({"tipo": "fija", "marco": mh, "clave": mh + "/Consola_05", "nodo": consola})
		comprueba("una pieza del juego tiene el boton Duplicar", (_ed._campos["duplica"] as Button).visible)
		_ed._duplica()
		var dup_ok := await _espera(func(): return _ed._sel.get("tipo") == "obj", 5.0)
		comprueba("  Ctrl+D la copia y la copia queda elegida", dup_ok)
		if dup_ok:
			var id_dup: String = _ed._sel["id"]
			var d_dup: Dictionary = _me.marco(mh)["datos"][id_dup]
			var n_dup: Node3D = _ed._sel["nodo"]
			comprueba("  como fuente 'copia' de la consola", str(d_dup["fuente"]["tipo"]) == "copia" and str(d_dup["fuente"]["ref"]) == mh + "/Consola_05")
			comprueba("  con sus mallas, al lado de la original", n_dup.find_children("*", "MeshInstance3D", true, false).size() > 0
				and n_dup.global_position.distance_to(consola.global_position) < 6.0 * float(_me.marco(mh)["unidad"]),
				str(n_dup.global_position.distance_to(consola.global_position)))
			await _foto("editor_6_consola_duplicada")
			_ed._borra()
			await _espera(func(): return not _me.marco(mh)["objetos"].has(id_dup), 4.0)
	if mmi != null:
		var clave_b := "%s/%s#0" % [mc, mmi.name]
		_ed._selecciona({"tipo": "fija", "marco": mc, "clave": clave_b, "mmi": mmi, "instancia": 0})
		_ed._alterna_eleccion({"tipo": "fija", "marco": mc, "clave": "%s/%s#1" % [mc, mmi.name], "mmi": mmi, "instancia": 1})
		_ed._duplica()
		var dos := await _espera(func(): return _ed._elegidos().size() == 2 and _ed._elegidos().all(func(e): return e.get("tipo") == "obj"), 5.0)
		comprueba("duplica dos edificios de la ciudad a la vez y quedan elegidos las dos copias", dos, str(_ed._elegidos().size()))
		if dos:
			var n_b: Node3D = _ed._sel["nodo"]
			comprueba("  la copia de un edificio es su malla", n_b.find_children("*", "MeshInstance3D", true, false).size() == 1)
			_ed._borra()
			await _dura(0.8)
		_ed._deselecciona()

	# --- Un modelo grande del catalogo (una estacion) en el espacio del sistema ---
	var ms := _marco("sistema")
	var ped2: int = _red.send_editor_op({"op": "crea", "obj": {"fuente": {"tipo": "modelo", "ref": "res://assets/estacion_relay_orbital.glb"},
		"marco": {"tipo": "sistema", "ref": ms.get_slice(":", 1)}, "pos": [0.0, 500.0, -3000.0], "escala": [3.2, 3.2, 3.2]}})
	_ed._espera_id = ped2
	var hay_est := await _espera(func(): return not _ed._sel.is_empty() and str(_ed._sel.get("marco", "")) == ms, 6.0)
	comprueba("coloca una estacion del catalogo en el espacio", hay_est)
	if hay_est:
		var id_est: String = _ed._sel["id"]
		_ed._borra()
		await _espera(func(): return not _me.marco(ms)["objetos"].has(id_est), 4.0)

	# --- Taller de diseños: un farol con dos formas, guardarlo y colocarlo ---
	_ed._abre_taller()
	comprueba("abre el taller de diseños", _ed._taller != null)
	var formas: ItemList = _ed._catalogo.get_node("Formas")
	var idx_cil := -1
	var idx_esf := -1
	for i in formas.item_count:
		var ref_f := str(formas.get_item_metadata(i)["fuente"]["ref"])
		if ref_f == "cilindro":
			idx_cil = i
		elif ref_f == "esfera":
			idx_esf = i
	_ed._elige_catalogo(formas, idx_cil)
	(_ed._campos["esc0"] as SpinBox).value = 0.15
	(_ed._campos["esc1"] as SpinBox).value = 2.0
	(_ed._campos["esc2"] as SpinBox).value = 0.15
	(_ed._campos["pos1"] as SpinBox).value = 1.0
	_ed._elige_catalogo(formas, idx_esf)
	(_ed._campos["pos1"] as SpinBox).value = 2.2
	(_ed._campos["esc0"] as SpinBox).value = 0.5
	(_ed._campos["esc1"] as SpinBox).value = 0.5
	(_ed._campos["esc2"] as SpinBox).value = 0.5
	_ed._color.color = Color(1.0, 0.8, 0.3)
	(_ed._sliders["emite"] as HSlider).value = 4.0
	_ed._cambia_color()
	await _dura(0.3)
	var fs: Array = _ed.formas_del_taller()
	comprueba("  con dos formas: un poste y una bola que brilla", fs.size() == 2 and absf(float(fs[0]["escala"][1]) - 2.0) < 0.01
		and float(fs[1].get("emite", 0.0)) > 3.9, str(fs.size()))
	await _foto("editor_4_taller")
	_ed._taller_nombre.text = "Farol del banco"
	_ed._guarda_diseno()
	var hay_dis := await _espera(func(): return _ed._taller_id != "" and _red.editor_disenos.has(_ed._taller_id), 4.0)
	comprueba("guarda el diseño en «Mis diseños»", hay_dis)
	var id_dis: String = _ed._taller_id
	_ed._cierra_taller()
	if hay_dis:
		var ped3: int = _red.send_editor_op({"op": "crea", "obj": {"fuente": {"tipo": "diseno", "ref": id_dis},
			"marco": {"tipo": "hangar", "ref": ref}, "pos": [-6.0, 0.9, 5.0], "escala": [1, 1, 1]}})
		_ed._espera_id = ped3
		var puesto := await _espera(func():
			return not _ed._sel.is_empty() and _ed._sel.get("tipo") == "obj" 				and str(_me.marco(mh)["datos"].get(_ed._sel["id"], {}).get("fuente", {}).get("tipo", "")) == "diseno", 5.0)
		comprueba("  y se coloca en la bahía, igual que en el taller", puesto
			and (_ed._sel["nodo"] as Node3D).get_child_count() == 2)
		await _dura(0.4)
		await _foto("editor_5_farol_colocado")
		if puesto:
			var id_farol: String = _ed._sel["id"]
			_ed._borra()
			await _espera(func(): return not _me.marco(mh)["objetos"].has(id_farol), 4.0)
			_red.send_editor_op({"op": "diseno_borra", "id": id_dis})
			comprueba("  y el diseño se puede borrar de la biblioteca", await _espera(func(): return not _red.editor_disenos.has(id_dis), 4.0))

	# --- Punto de guardado ---
	var puntos := {"lista": []}         # una lambda no puede reasignar una variable de fuera
	_red.editor_puntos.connect(func(d): puntos["lista"] = d.get("puntos", []))
	_red.send_editor("punto_crea", {"nombre": "Banco del editor"})
	comprueba("guarda un punto con nombre", await _espera(func():
		return (puntos["lista"] as Array).any(func(p): return str(p.get("nombre")) == "Banco del editor"), 4.0))

	# --- Borrar ---
	_ed._selecciona({"tipo": "obj", "marco": mh, "id": id, "nodo": _me.marco(mh)["objetos"][id]})
	_ed._borra()
	comprueba("Supr borra lo colocado", await _espera(func(): return not _me.marco(mh)["objetos"].has(id), 4.0))
	comprueba("  y su colision", await _espera(func(): return (_me.marco(mh)["cuerpos"].get(id, []) as Array).is_empty(), 2.0))
	_ed.cierra()
	comprueba("F10 / cerrar devuelve la camara del juego", not _ed.activo and get_root().get_viewport().get_camera_3d() != cam)
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
