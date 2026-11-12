extends SceneTree

# AYUDA (F12): abre Main.tscn sin servidor, comprueba que la guia se monta,
# que abre y cierra con F12 / Esc devolviendo el raton, que cada tema se
# dibuja sin BBCode roto, y saca capturas de unos cuantos temas.
#
#   godot --path client --script tests/ayuda_juego.gd
#
# NECESITA VENTANA. Las capturas salen en SALIDA (o user://ayuda).

var fallos := 0
var _dir := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_dir = OS.get_environment("SALIDA")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://ayuda")
	DirAccess.make_dir_recursive_absolute(_dir)
	_arranca.call_deferred()


func _foto(nombre: String) -> void:
	for i in 4:
		await process_frame
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))


func _tecla(k: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.pressed = true
	get_root().push_input(ev)
	await process_frame


func _arranca() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	for i in 30:
		await process_frame
	var ayuda = current_scene.get_node_or_null("AyudaJuego")
	comprueba("la ayuda esta montada", ayuda != null)
	if ayuda == null:
		quit(1)
		return
	await _foto("00_login")

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _tecla(KEY_F12)
	comprueba("F12 la abre", ayuda.abierta())
	comprueba("con el raton libre", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)

	for i in ayuda.SECCIONES.size():
		ayuda._muestra(i)
		await process_frame
		var txt: String = ayuda._texto.get_parsed_text()
		var roto := txt.contains("[b]") or txt.contains("[cell]") or txt.contains("{") or txt.contains("[url")
		# «Tus hitos» sin servidor no tiene nada que contar: solo se mira que no salga roto.
		var corto_vale: bool = str(ayuda.SECCIONES[i][1]) == ayuda.HITOS
		comprueba("tema %d se dibuja limpio" % i, (corto_vale or txt.length() > 200) and not roto, str(ayuda.SECCIONES[i][0]))
		if i in [0, 2, 6, 10, 15, 17, 26]:   # (2: la del gamepad)
			await _foto("%02d_tema" % (i + 1))

	# El tema que abre F12 en cada sitio existe (van por nombre, no por numero).
	var sin_tema := PackedStringArray()
	for sitio in ayuda.TEMA_DE_SITIO:
		var hay := false
		for sec in ayuda.SECCIONES:
			hay = hay or ayuda._sin_icono(str(sec[0])) == ayuda.TEMA_DE_SITIO[sitio]
		if not hay:
			sin_tema.append(sitio)
	comprueba("cada sitio tiene su tema de ayuda", sin_tema.is_empty(), ", ".join(sin_tema))
	# Los enlaces de wiki: ninguno sin destino (se miran todos los temas y todas las fichas).
	for f in ayuda.Wiki.FICHAS:
		ayuda._ficha_bbcode(f)
	comprueba("ningun [[enlace]] sin destino", ayuda._rotos.is_empty(), ", ".join(ayuda._rotos))
	# Nombres de antes del wipe (y de otros juegos) o cosas que ya no existen.
	var viejos := PackedStringArray()
	var todo := ""
	for sec in ayuda.SECCIONES:
		todo += str(sec[1]) + "\n"
	for f in ayuda.Wiki.FICHAS:
		todo += str(f) + "\n"
	for palabra in ["Amamake", "Aura Prime", "Jita", "puerta estelar", "puertas estelares", "Compra naves"]:
		if todo.findn(palabra) >= 0:
			viejos.append(palabra)
	comprueba("sin nombres viejos ni prohibidos", viejos.is_empty(), ", ".join(viejos))
	var mf: String = ayuda._ficha_bbcode(ayuda.Wiki.ficha("Placa de casco"))
	# «📎 En la guía» (o su traduccion, con IDIOMA=en)
	comprueba("la ficha dice en que temas de la guia sale", mf.contains("📎") and mf.contains("a:"), "")
	ayuda._muestra(0)
	var tema_av := str(ayuda._destinos[ayuda.Wiki.normaliza("Taller de fabricación")])
	ayuda._al_pulsar_enlace(tema_av)
	await process_frame
	await process_frame
	comprueba("un enlace a un apartado abre su tema", tema_av.begins_with("a:") and ayuda._actual == int(tema_av.split(":")[1]), tema_av)
	comprueba("y baja hasta el", ayuda._texto.get_v_scroll_bar().value > 0, str(ayuda._texto.get_v_scroll_bar().value))
	await _foto("90_enlace_apartado")
	ayuda._muestra(ayuda._destinos[ayuda.Wiki.normaliza("Averías y reparaciones")].to_int())
	await process_frame
	await _foto("92_tema_averias")
	ayuda._al_pulsar_enlace("w:Placa de casco")
	await process_frame
	await _foto("91_ficha_con_enlaces")
	# Un material nombrado en un tema se enlaza solo, una vez.
	ayuda._muestra(ayuda._destinos[ayuda.Wiki.normaliza("Minería")].to_int())
	await process_frame
	var crudo: String = ayuda._formatea(str(ayuda.SECCIONES[ayuda._actual][1]))
	comprueba("en Minería, Feldespato se enlaza solo una vez", crudo.count("[url=w:Feldespato]") == 1, str(crudo.count("[url=w:Feldespato]")))

	await _tecla(KEY_ESCAPE)
	comprueba("Esc la cierra", not ayuda.abierta())
	comprueba("el raton vuelve a como estaba", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	print("FALLOS: ", fallos, "   capturas en ", _dir)
	quit(1 if fallos > 0 else 0)
