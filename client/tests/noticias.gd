extends SceneTree

# EL TITULAR SE VE, Y SE VE UN RATO:
#
#     SALIDA=<carpeta> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/noticias.gd
#
# Sin --headless si se quiere la foto; las comprobaciones valen igual en
# headless.
#
# Una noticia llega UNA VEZ, al dispararse el evento. Si el panel se
# comiera la segunda mientras enseña la primera, el jugador se perderia
# eventos enteros sin que nada fallase: por eso lo que se mide es la
# COLA, no que el texto aparezca.

const Noticias = preload("res://scripts/Noticias.gd")

var fallos := 0
var _paso := 0
var _n: CanvasLayer = null


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_n = Noticias.new()
	get_root().add_child(_n)


func _process(_d: float) -> bool:
	_paso += 1
	if _paso < 3:
		return false

	if _paso == 3:
		comprueba("sin noticias no hay panel", _n.en_pantalla() == "")
		_n.anuncia("Veta abundante de Pyroxeres cerca de Refinería Beta.")
		_n.anuncia("Segunda noticia, que no puede perderse.")
		return false

	if _paso == 4:
		var t: String = _n.en_pantalla()
		comprueba("la primera se enseña", t.contains("Pyroxeres"), t)
		comprueba("y no la segunda todavia",
			not t.contains("Segunda"), t)
		# Se agota el tiempo de la primera a mano.
		_n._queda = 0.001
		return false

	if _paso == 5:
		# Un par de vueltas para que pase de una a otra.
		_n._process(0.1)
		_n._process(0.1)
		var t: String = _n.en_pantalla()
		comprueba("la segunda NO se pierde, sale despues",
			t.contains("Segunda"), t)
		comprueba("una noticia vacia no ocupa turno",
			_verifica_vacia())
		# Para la foto se pone una noticia fresca y se le dan fotogramas
		# de VERDAD: el panel entra con fundido, y capturando en el mismo
		# paso en que se llama a _process a mano sale transparente.
		_n._cola.clear()
		_n._queda = 0.0
		_n.anuncia("Un prospector informa de una veta abundante de Pyroxeres "
			+ "cerca de Refinería Beta. El precio del Pyroxeres se desploma en la zona.")
		return false

	if _paso < 9:
		return false

	if _paso == 9 and OS.get_environment("SALIDA") != "":
		var salida := OS.get_environment("SALIDA")
		DirAccess.make_dir_recursive_absolute(salida)
		get_root().get_texture().get_image().save_png(salida + "/noticia.png")
		print("[foto] ", salida, "/noticia.png")
		return false

	if _paso < 11:
		return false

	if _paso == 11:
		print("")
		print("--- La lista de eventos abiertos ---")
		# El titular pasa en dieciseis segundos; la lista se queda. Sin
		# ella el evento existe solo en el instante en que se anuncia.
		var lejos := {"tipo": "descubrimiento", "recurso": "Pyroxeres",
			"ciudad": "Refinería Beta", "x": 0.0, "y": 0.0, "z": 4000.0}
		var cerca := {"tipo": "escasez", "recurso": "Agua Pesada",
			"ciudad": "Puerto Delta", "x": 300.0, "y": 0.0, "z": 0.0}
		# Nave en el origen mirando a +Z, su derecha +X, su arriba +Y.
		_n.pon_eventos([lejos, cerca], Vector3.ZERO,
			Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))
		var lineas := _lineas()
		comprueba("aparecen los dos eventos", lineas.size() == 2,
			str(lineas.size()))
		comprueba("el de delante dice que esta delante",
			lineas.size() > 0 and lineas[0].contains("delante"),
			lineas[0] if lineas.size() > 0 else "")
		comprueba("y en kilometros", lineas.size() > 0 and lineas[0].contains("4.0 km"),
			lineas[0] if lineas.size() > 0 else "")
		comprueba("el de la derecha manda girar a la derecha",
			lineas.size() > 1 and lineas[1].contains("→"),
			lineas[1] if lineas.size() > 1 else "")
		comprueba("y distingue escasez de hallazgo",
			lineas.size() > 1 and lineas[1].contains("💰")
				and lineas[0].contains("⛏"),
			str(lineas))

		# La flecha va en ejes de la VISTA. Girando la nave, el mismo
		# sitio tiene que mandar al otro lado: si se calculara con un eje
		# fijo del mundo, no cambiaria y mandaria al piloto al reves.
		_n.pon_eventos([cerca], Vector3.ZERO,
			Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 1, 0))
		var giradas := _lineas()
		comprueba("con la nave girada, la flecha cambia de lado",
			giradas.size() > 0 and giradas[0].contains("←"),
			giradas[0] if giradas.size() > 0 else "")

		# Una BATALLA se lee distinto: no tiene porcentaje, tiene dos
		# bandos y dos fuerzas. La suma no dice nada -no distingue "van
		# empatados" de "uno ya perdio"- asi que se enseñan los dos.
		var combate := {
			"id": "b1", "tipo": "batalla", "recurso": "Pyroxeres",
			"ciudad": "Astillero Gamma", "x": 0.0, "y": 0.0, "z": 3000.0,
			"faccionA": "guardia", "faccionB": "pirata",
			"fuerzaA": 2100, "fuerzaB": 1400, "restante": 3500,
		}
		_n.pon_eventos([combate], Vector3.ZERO,
			Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))
		var bat := _lineas()
		comprueba("una batalla sale en la lista", bat.size() == 1)
		comprueba("  con los dos bandos y sus dos fuerzas",
			bat.size() > 0 and bat[0].contains("Guardia 2100 - 1400 Piratas"),
			bat[0] if bat.size() > 0 else "")
		comprueba("  y sin hablar de vetas ni de porcentajes",
			bat.size() > 0 and not bat[0].contains("%"),
			bat[0] if bat.size() > 0 else "")

		# Sin eventos, la lista desaparece: un panel vacio en pantalla es
		# ruido.
		_n.pon_eventos([], Vector3.ZERO, Vector3(0, 0, 1),
			Vector3(1, 0, 0), Vector3(0, 1, 0))
		comprueba("sin eventos no hay lista", _lineas().is_empty())

		# Y para la foto: titular fresco Y lista, que es como se ve
		# jugando. La foto anterior enseña solo el titular; esta enseña
		# las dos cosas juntas, que es lo que hay que juzgar.
		_n._cola.clear()
		_n._queda = 0.0
		_n.anuncia("Escasez de Agua Pesada en Puerto Delta. "
			+ "Pagan muy por encima de lo normal a quien lleve carga.")
		_n.pon_eventos([lejos, cerca], Vector3.ZERO,
			Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))
		return false

	if _paso < 14:
		return false

	if _paso == 14 and OS.get_environment("SALIDA") != "":
		var salida2 := OS.get_environment("SALIDA")
		get_root().get_texture().get_image().save_png(salida2 + "/noticia_lista.png")
		print("[foto] ", salida2, "/noticia_lista.png")
		return false

	if _paso < 16:
		return false

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
	return true


func _verifica_vacia() -> bool:
	var antes: String = _n.en_pantalla()
	_n.anuncia("   ")
	_n._queda = 0.001
	_n._process(0.1)
	_n._process(0.1)
	# Con la cola vacia se apaga; lo que no puede es enseñar un hueco.
	return _n.en_pantalla() == "" or _n.en_pantalla() != antes


func _lineas() -> Array:
	var out: Array = []
	if not _n._lista_panel.visible:
		return out
	for hijo in _n._lista.get_children():
		if hijo is Label:
			out.append(hijo.text)
	return out
