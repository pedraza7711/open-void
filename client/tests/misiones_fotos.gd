extends SceneTree

# LAS MISIONES DE GRUPO EN EL JUEGO REAL, EN FOTOS. No prueba nada: saca capturas.
#
#     VECINO=1 ESCUADRON=1 MISIONES=1 SCRIPT=misiones_fotos VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra como PilotoCarga en el espacio de Jita con la Freelancer de "Vecino"
# a 34 m (server/tests/_companero_cabina.js), que le mete en su escuadron y
# pide escolta. Delante flota un contenedor de Vecino; a 900 m, uno suyo.
# Fotos:
#   contenedor.png    el contenedor de Vecino flotando, con su baliza y el
#                     marcador del GPS del tuyo; BOTIN en la vista general
#   botin_ajeno.png   BOTIN sobre el de Vecino: llevartelo cerrado o la clave
#   llevado.png       te lo llevas (Jita: criminal) y [F7] lo cuenta
#   escoltas.png      [F7] escoltas: Vecino busca escolta
#   escolta_hud.png   aceptada: la linea del HUD y el marcador de Vecino
#   convoy.png        la terminal de un puesto con un convoy y la casilla
#                     "para el escuadron"
#   ayuda.png         la ayuda F12, seccion de misiones de grupo

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var _salida := ""


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_salida = OS.get_environment("FOTOS")
	if _salida == "":
		_salida = "user://misiones_fotos"
	DirAccess.make_dir_recursive_absolute(_salida)
	_arranca.call_deferred()


func _espera(s: float) -> void:
	await create_timer(s).timeout


func _foto(nombre: String) -> void:
	await process_frame
	await process_frame
	get_root().get_texture().get_image().save_png(_salida + "/" + nombre)
	print("  foto: ", _salida + "/" + nombre)


func _hasta(cond: Callable, s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < s * 1000.0:
		await process_frame
	return cond.call()


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	await _espera(0.5)
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})

	var mis: Node = main.get("misiones")
	var esc: Node = main.get("escuadron")
	if mis == null or esc == null:
		print("  MAL  falta Misiones.gd o Escuadron.gd en la escena")
		quit(1)
		return
	if not await MANDOS.sienta(self, main):
		print("  MAL  no se sienta a los mandos")

	# El escuadron de Vecino.
	if await _hasta(func(): return esc._inv.visible, 25.0):
		esc.responde(true)
	else:
		print("  MAL  no llega la invitacion de Vecino")

	# El contenedor de Vecino, delante.
	# (Las lambdas copian las variables: el id va en un diccionario.)
	var hallado := {"id": ""}
	await _hasta(func():
		for id in main.active_ships:
			var n = main.active_ships[id]
			if is_instance_valid(n) and str(n.get("entity_type")) == "contenedor" and str(n.get("ship_name")).contains("Vecino"):
				hallado["id"] = id
		return hallado["id"] != "", 15.0)
	var cont_id: String = hallado["id"]
	if cont_id == "":
		print("  MAL  no se ve el contenedor de Vecino")
	await _hasta(func(): return not (mis.conts.get("mios", []) as Array).is_empty(), 10.0)
	# Mirarlo: la camara exterior, apuntando al contenedor.
	var cam = main.get("camera")
	if cam != null and cont_id != "":
		main.lock_target_by_id(cont_id)
	await _espera(2.5)
	await _foto("contenedor.png")

	mis.botin(cont_id)
	await _espera(0.8)
	await _foto("botin_ajeno.png")

	red.send_json({"type": "c_loot_container", "id": cont_id})
	await _hasta(func(): return not (mis.conts.get("llevo", []) as Array).is_empty(), 10.0)
	mis.abre_panel(0)
	await _espera(1.2)
	await _foto("llevado.png")

	mis.abre_panel(1)
	await _hasta(func(): return (mis.escoltas.get("publicadas", []) as Array).any(func(e): return str(e.get("mercante", "")) == "Vecino"), 20.0)
	mis._pinta_escoltas()
	await _espera(0.8)
	await _foto("escoltas.png")
	var sid := ""
	for e in mis.escoltas.get("publicadas", []):
		if str(e.get("mercante", "")) == "Vecino":
			sid = str(e.get("id", ""))
	if sid != "":
		red.send_json({"type": "c_escolta_acepta", "id": sid})
	else:
		print("  MAL  Vecino no ha pedido escolta")
	mis.cierra_panel()
	await _hasta(func(): return mis.escolta_activa is Dictionary, 10.0)
	await _espera(3.0)
	await _foto("escolta_hud.png")

	# La terminal de un puesto con un convoy (el tablon de verdad del servidor).
	var puesto_id := OS.get_environment("PUESTO_ID")
	red.send_json({"type": "c_prueba_oferta", "puestoId": puesto_id, "convoy": true})
	await _espera(0.6)
	var cp: Node = main.get("contratos_panel")
	if cp != null and puesto_id != "":
		cp.para_escuadron = true
		cp.abre(null, {"id": puesto_id, "nombre": "Puerto Industrial 01", "empresa": "Logística"})
		await _espera(2.0)
		await _foto("convoy.png")
		cp.cierra()

	# El carguero partido del desguace a dos, en Jita Prime: la nave se va
	# encima y una camara libre lo mira desde un costado.
	# Varios, y el que mas de cara al sol: de noche no se ve nada.
	var sol := Vector3(0, 1, 0)
	var luz := main.get_node_or_null("StarLight") as Node3D
	if luz != null:
		sol = luz.global_transform.basis.z.normalized()
	for k in 8:
		red.send_json({"type": "c_prueba_salvamento", "planetId": (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1"), "tipo": "carguero"})
		await _espera(0.4)
	await _espera(1.5)
	var inc := {}
	var mejor := -2.0
	for x in red.salvamento:
		if x is Dictionary and str(x.get("tipo", "")) == "carguero":
			var dn := Vector3(float(x["nx"]), float(x["ny"]), float(x["nz"])).normalized().dot(sol)
			if dn > mejor:
				mejor = dn
				inc = x
	print("  carguero de cara al sol: ", mejor)
	var planeta = main.active_ships.get((OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1"))
	if not inc.is_empty() and planeta != null:
		var n := Vector3(float(inc["nx"]), float(inc["ny"]), float(inc["nz"])).normalized()
		var salv: Node = main.get_node_or_null("Salvamento")
		var c: Vector3 = planeta.global_position
		var r_suelo: float = salv._suelo(planeta, n) if salv != null else 7000.0
		var p := c + n * (r_suelo + 300.0)
		red.send_json({"type": "c_prueba_tp", "x": p.x, "y": p.y, "z": p.z})
		await _espera(8.0)
		var h := Vector3(float(inc.get("hx", 0)), float(inc.get("hy", 0)), float(inc.get("hz", 1)))
		h = (h - n * h.dot(n)).normalized()
		var lado := n.cross(h).normalized()
		var centro: Vector3 = c + n * r_suelo
		var cam3 := Camera3D.new()
		cam3.far = 20000.0
		main.add_child(cam3)
		cam3.global_position = centro + n * 38.0 + lado * 70.0 - h * 25.0
		cam3.look_at(centro + n * 3.0, n)
		cam3.make_current()
		await _espera(4.0)
		await _foto("carguero.png")
		cam3.queue_free()
	else:
		print("  MAL  no aparece el carguero")

	var ayuda: Node = main.get_node_or_null("AyudaJuego")
	if ayuda:
		var i := 0
		for k in ayuda.SECCIONES.size():
			if str(ayuda.SECCIONES[k][0]).contains("Misiones"):
				i = k
		ayuda.abre(i)
		await _espera(1.0)
		await _foto("ayuda.png")
		ayuda.cierra()

	print("TODO CORRECTO")
	quit(0)
