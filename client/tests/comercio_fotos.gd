extends SceneTree

# EL COMERCIO ENTRE PILOTOS EN EL JUEGO REAL, EN FOTOS. No prueba nada: saca capturas.
#
#     VECINO=1 COMERCIO=1 SCRIPT=comercio_fotos VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra como PilotoCarga en el espacio de Jita con la Freelancer de "Vecino"
# a 34 m (server/tests/_companero_cabina.js), que le propone un intercambio,
# pone 600 cr y una caja de Feldespato refinado, se pone Listo cuando el piloto
# lo esta y confirma despues de el. Fotos:
#   propuesta.png   la tarjeta "Vecino te propone un intercambio"
#   objetivo.png    Vecino fijado: su ficha con Comerciar, y Comerciar en el objetivo
#   mesa.png        la ventana: lo que tienes, tu oferta y la de Vecino
#   listos.png      los dos listos, Confirmar encendido
#   confirmado.png  has confirmado, esperando a Vecino
#   hecho.png       intercambio cerrado: lo que recibes
#   ayuda.png       la ayuda F12, seccion de comercio

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var _salida := ""


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_salida = OS.get_environment("FOTOS")
	if _salida == "":
		_salida = "user://comercio_fotos"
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

	var inter: Node = main.get("intercambio")
	var esc: Node = main.get("escuadron")
	if inter == null or esc == null:
		print("  MAL  falta Intercambio.gd o Escuadron.gd en la escena")
		quit(1)
		return
	if not await MANDOS.sienta(self, main):
		print("  MAL  no se sienta a los mandos")

	# La propuesta de Vecino.
	if not await _hasta(func(): return inter._tarjeta.visible, 30.0):
		print("  MAL  no llega la propuesta")
	await _espera(0.8)
	await _foto("propuesta.png")

	# Fijar su nave: ficha con Comerciar y el boton en el objetivo.
	var vecino_id := ""
	for id in main.active_ships:
		var n = main.active_ships[id]
		if is_instance_valid(n) and str(n.get("ship_name")) == "Vecino":
			vecino_id = id
	if vecino_id != "":
		main.lock_target_by_id(vecino_id)
		await _hasta(func(): return esc._ficha_panel.visible, 6.0)
		await _espera(1.0)
		await _foto("objetivo.png")
	else:
		print("  MAL  no se ve la nave del vecino")

	# Aceptar: se abre la mesa.
	inter.responde(true)
	if not await _hasta(func(): return inter.abierto and not inter.cartera.is_empty(), 10.0):
		print("  MAL  no se abre la mesa")
	await _espera(1.0)
	# Lo que pone el piloto: 2.500 cr, 6 de Feldespato, un botiquin y su caja.
	inter._creditos.value = 2500
	inter._mi_oferta["creditos"] = 2500
	inter._mi_oferta["mineral"] = {"Feldespato": 6}
	inter._mi_oferta["objetos"] = [{"id": "botiquin", "n": 1}]
	for c in inter.cartera.get("cajas", []):
		inter._mi_oferta["cajas"].append(str(c.get("id", "")))
	inter._manda_oferta()
	# Y lo de Vecino: su caja.
	await _hasta(func(): return not inter.trato.get("el", {}).get("oferta", {}).get("cajas", []).is_empty(), 15.0)
	await _espera(1.5)
	await _foto("mesa.png")

	# Listo; Vecino se pone listo detras.
	red.send_json({"type": "c_trade_listo", "si": true})
	await _hasta(func(): return bool(inter.trato.get("el", {}).get("listo", false)), 10.0)
	await _espera(1.0)
	await _foto("listos.png")

	red.send_json({"type": "c_trade_confirma", "version": int(inter.trato.get("version", -1))})
	await _hasta(func(): return bool(inter.trato.get("yo", {}).get("confirma", false)), 5.0)
	await _espera(0.5)
	await _foto("confirmado.png")

	if not await _hasta(func(): return not inter.abierto and inter._aviso.visible and inter._aviso.text.contains("Recibes"), 15.0):
		print("  MAL  no se cierra el intercambio: ", inter._aviso.text)
	await _espera(0.8)
	await _foto("hecho.png")
	print("  aviso: ", inter._aviso.text)

	var ayuda: Node = main.get_node_or_null("AyudaJuego")
	if ayuda:
		var i := 0
		for k in ayuda.SECCIONES.size():
			if str(ayuda.SECCIONES[k][0]).contains("Comercio"):
				i = k
		ayuda.abre(i)
		await _espera(1.0)
		await _foto("ayuda.png")
		ayuda.cierra()

	print("TODO CORRECTO")
	quit(0)
