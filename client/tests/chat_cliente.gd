extends SceneTree

# EL CHAT, LADO CLIENTE (server/tests/chat_en_juego.js prueba el servidor).
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/chat_cliente.gd
#
# Sin servidor: se inyecta lo que mandaria (las señales de NetworkManager) y
# se mira que el registro lo pinte, que el historial no duplique lo ya visto,
# que avise de los privados del buzon, que el bocadillo salga sobre la nave
# de quien habla y que Intro/Esc abran y cierren el campo.
# Chat.gd usa el autoload por su nombre: se carga con load() dentro de
# _ejecuta, no con preload (ver interior_visita_ajena.gd).

var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


class NoticiasFalsas extends Node:
	var avisos: Array = []
	func anuncia(t: String) -> void:
		avisos.append(t)


class MainFalso extends Node:
	var active_ships: Dictionary = {}


func _initialize() -> void:
	_ejecuta.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _tecla(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	get_root().push_input(e)


func _ejecuta() -> void:
	var nm = get_root().get_node("NetworkManager")
	nm.piloto_nombre = "Yo"
	nm.local_player_id = "player_1"

	var noticias := NoticiasFalsas.new()
	var main := MainFalso.new()
	get_root().add_child(noticias)
	get_root().add_child(main)
	var nave := Node3D.new()
	nave.name = "NaveDeAna"
	get_root().add_child(nave)
	main.active_ships["player_2"] = nave

	var chat = load("res://scripts/Chat.gd").new()
	chat.noticias = noticias
	chat.main = main
	get_root().add_child(chat)
	await _frames(2)

	# --- en vivo ---
	nm.emit_signal("chat", {"canal": "cerca", "de": "Ana", "deId": "player_2", "texto": "¿Vas a Lirna?", "t": 1000.0})
	await _frames(1)
	var txt: String = chat._registro.get_parsed_text()
	comprueba("el mensaje sale en el registro", txt.contains("Ana") and txt.contains("¿Vas a Lirna?"), txt)
	comprueba("con su canal", txt.contains("[Cerca]"), txt)
	var bocadillo = nave.get_node_or_null("BocadilloChat")
	comprueba("bocadillo sobre la nave de quien habla", bocadillo != null and bocadillo.text == "¿Vas a Lirna?")
	# Dos seguidos: el segundo sustituye al primero, no se encima.
	nm.emit_signal("chat", {"canal": "cerca", "de": "Ana", "deId": "player_2", "texto": "Uno", "t": 1001.0})
	nm.emit_signal("chat", {"canal": "cerca", "de": "Ana", "deId": "player_2", "texto": "Dos", "t": 1002.0})
	nm.emit_signal("chat", {"canal": "cerca", "de": "Ana", "deId": "player_2", "texto": "Tres", "t": 1003.0})
	await _frames(2)
	var etiquetas := nave.get_children().filter(func(c): return c is Label3D)
	comprueba("un solo bocadillo a la vez", etiquetas.size() == 1 and etiquetas[0].text == "Tres",
		str(etiquetas.map(func(c): return c.text)))

	# --- un corchete no rompe el bbcode ---
	nm.emit_signal("chat", {"canal": "local", "de": "Beto", "deId": "player_3", "texto": "[b]hola[/b] [url=x]y[/url]", "t": 1100.0})
	await _frames(1)
	txt = chat._registro.get_parsed_text()
	comprueba("el texto se pinta tal cual, sin bbcode", txt.contains("[b]hola[/b]"), txt)

	# --- el historial no duplica lo visto en vivo, y se ordena por hora ---
	nm.emit_signal("chat_historial", {"canal": "local", "mensajes": [
		{"de": "Carla", "deId": "", "texto": "antiguo", "t": 500.0},
		{"de": "Beto", "deId": "player_3", "texto": "[b]hola[/b] [url=x]y[/url]", "t": 1100.0},
	]})
	await _frames(1)
	txt = chat._registro.get_parsed_text()
	comprueba("el historial no repite", txt.count("[b]hola[/b]") == 1, txt)
	comprueba("lo antiguo va arriba", txt.find("antiguo") < txt.find("¿Vas a Lirna?"))

	# --- buzon de privados al entrar ---
	nm.emit_signal("chat_historial", {"canal": "privado", "nuevos": 2, "de": ["Kira"], "mensajes": [
		{"canal": "privado", "de": "Kira", "para": "Yo", "texto": "¿Sigues vivo?", "t": 800.0},
		{"canal": "privado", "de": "Kira", "para": "Yo", "texto": "Te dejo la caja en el muelle", "t": 900.0},
	]})
	await _frames(1)
	comprueba("aviso de los privados nuevos", noticias.avisos.any(func(a): return a.contains("2 mensajes de Kira")), str(noticias.avisos))
	comprueba("/r respondera a Kira", chat.ultimo_privado == "Kira")
	# Un privado mio a otro se pinta como "a Fulano".
	nm.emit_signal("chat", {"canal": "privado", "de": "Yo", "para": "Kira", "texto": "Voy", "t": 1200.0, "enBuzon": true})
	await _frames(1)
	txt = chat._registro.get_parsed_text()
	comprueba("mi privado sale como 'a Kira'", txt.contains("a Kira: Voy"), txt)
	comprueba("y avisa de que espera en su buzon", txt.contains("no está conectado"), txt)

	# --- Intro abre, Esc cierra ---
	comprueba("empieza cerrado", not chat.abierto)
	_tecla(KEY_ENTER)
	await _frames(2)
	comprueba("Intro lo abre y toma el foco", chat.abierto and chat._campo.has_focus())
	_tecla(KEY_TAB)
	await _frames(2)
	comprueba("Tab cambia de canal", chat.canal == "cerca", chat.canal)
	_tecla(KEY_ESCAPE)
	await _frames(2)
	comprueba("Esc lo cierra y suelta el foco", not chat.abierto and not chat._campo.has_focus())

	# --- pulsar un nombre prepara un privado ---
	chat._al_pulsar_nombre("Ana")
	await _frames(1)
	comprueba("clic en un nombre abre '/p Ana '", chat.abierto and chat._campo.text == "/p Ana ", chat._campo.text)
	chat._cierra()

	# --- comandos locales ---
	chat._comando("/com")
	comprueba("/com sin texto cambia a comercio", chat.canal == "comercio")
	chat._comando("/p Ana")
	await _frames(1)
	comprueba("/p sin texto explica el uso", chat._registro.get_parsed_text().contains("Uso: /p Nombre mensaje"))

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
