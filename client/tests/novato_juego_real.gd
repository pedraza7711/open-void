extends SceneTree

# LAS AYUDAS AL PILOTO NUEVO EN EL JUEGO REAL (lado cliente)
#
#     node server/tests/novato_cliente_real.js      (VENTANA=1 FOTOS=<dir> para verlo)
#
# Main.tscn de verdad contra un servidor con las ayudas encendidas:
#   - la cuenta nueva ve el recuadro del primer dia, en el paso 1;
#   - sentarse a los mandos y escanear (lo que solo sabe el cliente) avanzan la guia;
#   - al morir sale el aviso de que conserva la carga;
#   - el chat se abre en el canal Ayuda;
#   - F12 abre «Primeros pasos» en el espacio, y «Tus hitos» se pinta;
#   - la wiki busca el material mas cercano y el casco recibe el rumbo;
#   - el taller encuentra la ayuda para abrir la wiki.

var fallos := 0
var _red: Node
var _main: Node
var _fotos := ""
var guia: Node = null


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	_fotos = OS.get_environment("FOTOS")
	if _fotos != "":
		DirAccess.make_dir_recursive_absolute(_fotos)
	create_timer(170.0).timeout.connect(func():
		print("  MAL  el banco no termino en 170 s")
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
	if _fotos == "":
		return
	await _dura(0.4)
	get_root().get_texture().get_image().save_png(_fotos.path_join(nombre + ".png"))
	print("  FOTO ", nombre)


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	var nombre := OS.get_environment("NOMBRE")
	if nombre == "":
		nombre = "Novel" + str(randi() % 100000)
	_red.send_json({"type": "c_auth", "name": nombre, "password": "BancoNovato123"})
	comprueba("entra en la nave", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))

	guia = _main.get("guia_novato")
	comprueba("MainManager monta la guía", guia != null)
	if guia == null:
		_fin()
		return

	print("--- El primer día ---")
	comprueba("llega la guía activa", await _espera(func(): return str(guia.estado.get("guia", "")) == "activa", 10.0))
	comprueba("el recuadro se ve, en el paso 1", guia._guia.visible and guia._cabecera.text.contains("paso 1 de 7"), guia._cabecera.text)
	comprueba("con su título y sus teclas", guia._titulo.text == "Siéntate a los mandos" and guia._texto.text.contains("bgcolor"), guia._titulo.text)
	await _dura(1.5)
	await _foto("1_guia_paso1")

	_main.undock_from_hangar()
	comprueba("sentarse a los mandos avanza al paso 2", await _espera(func(): return str(guia.estado.get("paso", "")) == "primer_vuelo", 8.0),
		str(guia.estado.get("paso", "")))
	comprueba("el recuadro lo dice", guia._cabecera.text.contains("paso 2 de 7") and guia._titulo.text == "Enciende y despega", guia._titulo.text)
	_main.activar_escaneo()
	var escaneado := func():
		for p in guia.estado.get("pasos", []):
			if str(p.get("id", "")) == "escaner":
				return bool(p.get("hecho", false))
		return false
	comprueba("escanear marca su paso", await _espera(escaneado, 8.0))

	print("--- El chat ---")
	var chat: Node = null
	for n in _main.get_children():
		if n.get_script() and str(n.get_script().resource_path).ends_with("Chat.gd"):
			chat = n
	if chat == null:
		chat = get_root().find_child("Chat", true, false)
	comprueba("el chat se abre en el canal Ayuda", chat != null and str(chat.get("canal")) == "ayuda", str(chat.get("canal")) if chat else "sin chat")

	# SIN_ATAJOS=1: contra el servidor de verdad, que no tiene los atajos de los bancos
	# (dar mineral, matar): la muerte se salta (la prueba novato_en_juego.js).
	if OS.get_environment("SIN_ATAJOS") == "1":
		await _foto("2_guia_paso2")
		await _ayuda_y_wiki()
		return
	print("--- Morir protegido ---")
	_red.send_json({"type": "c_prueba_dote", "mineral": {"Feldespato": 6}})
	await _dura(0.8)
	_red.send_json({"type": "c_test_kill"})
	comprueba("sale el aviso de la muerte", await _espera(func(): return guia._aviso.visible and guia._aviso_titulo.text.contains("derribado"), 8.0),
		guia._aviso_titulo.text)
	comprueba("diciendo que conserva la carga", guia._aviso_texto.text.contains("conservas tu carga"))
	await _foto("2_aviso_muerte")
	guia._aviso_queda = 0.0
	await _espera(func(): return not guia._aviso.visible, 3.0)
	# Reaparicion.
	await _dura(9.0)
	await _ayuda_y_wiki()


func _ayuda_y_wiki() -> void:
	print("--- La ayuda (F12) ---")
	var ayuda: Node = get_first_node_in_group("ayuda_juego")
	comprueba("la ayuda está en su grupo (el taller la encuentra así)", ayuda != null)
	if ayuda == null:
		_fin()
		return
	# De pie dentro de la nave, F12 abre «Refinería y cajas» (el sitio manda).
	if str(_main.contexto_ayuda()) == "nave":
		ayuda.abre()
		comprueba("de pie dentro de la nave, F12 abre «Refinería y cajas»", ayuda._actual == 7, str(ayuda._actual))
		ayuda.cierra()
	# A los mandos, en el espacio.
	_main.undock_from_hangar()
	await _dura(0.5)
	comprueba("contexto: en el espacio", str(_main.contexto_ayuda()) == "espacio", str(_main.contexto_ayuda()))
	ayuda.abre()
	comprueba("F12 abre «Primeros pasos» al piloto nuevo en el espacio", ayuda._actual == 0, str(ayuda._actual))
	comprueba("que explica el primer día", ayuda._texto.get_parsed_text().contains("Tu primer día"))
	ayuda._muestra(ayuda._idx("@HITOS"))
	var hitos_txt: String = ayuda._texto.get_parsed_text()
	comprueba("«Tus hitos» lista los 23", hitos_txt.contains("de 23 hitos") and hitos_txt.contains("Casa propia"), hitos_txt.substr(0, 80).replace("\n", " / "))
	comprueba("con la protección del novato", hitos_txt.contains("Eres piloto nuevo"))
	await _foto("3_hitos")
	ayuda.cierra()
	ayuda.abre()
	comprueba("al volver a abrir en el mismo sitio, sigue en el tema que dejó", ayuda._en("@HITOS"))

	print("--- La wiki: buscar el más cercano ---")
	ayuda.abre_wiki("Feldespato")
	comprueba("la ficha de Feldespato tiene el botón de buscar", ayuda._texto.get_parsed_text().contains("Buscar el más cercano"))
	await _foto("4_wiki_buscar")
	ayuda._al_pulsar_enlace("b:Feldespato")
	comprueba("al pulsarlo se cierra la ayuda", not ayuda.abierta())
	comprueba("y el casco recibe el rumbo", await _espera(func(): return str(_main.ruta_id) == "material:Feldespato" and _main.ruta_pos != Vector3.INF, 8.0),
		str(_main.ruta_nombre))
	comprueba("con un aviso de a dónde va", await _espera(func(): return guia._aviso.visible and guia._aviso_titulo.text.contains("Rumbo a"), 6.0),
		guia._aviso_titulo.text)
	await _foto("5_rumbo")

	print("--- Ocultar y recuperar la guía ---")
	_red.send_json({"type": "c_novato_guia", "accion": "ocultar"})
	comprueba("oculta: queda el botón 🧭 Guía", await _espera(func(): return not guia._guia.visible and guia._chip.visible, 6.0))
	guia._chip.pressed.emit()
	comprueba("y vuelve con él", await _espera(func(): return guia._guia.visible, 6.0))

	_fin()
