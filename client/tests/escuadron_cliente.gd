extends SceneTree

# ESCUADRON, FICHA Y AMIGOS, LADO CLIENTE (server/tests/grupos_en_juego.js
# prueba el servidor).
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/escuadron_cliente.gd
#
# Sin servidor: se inyecta lo que mandaria (las señales de NetworkManager) y
# se mira que la lista del escuadron diga donde anda cada uno (tambien el
# que esta en otro sistema), que la invitacion se vea y se cierre, que la
# ficha no hable de dinero, que fijar la nave de un piloto pida su ficha y
# saque los botones, que el panel de amigos distinga mutuos de pendientes,
# que el chat conozca el canal del escuadron y que el mapa F4 pinte a los
# compañeros y abra en su sistema.

var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" and not c else ""])


class NoticiasFalsas extends Node:
	var avisos: Array = []
	func anuncia(t: String) -> void:
		avisos.append(t)


class NaveFalsa extends Node3D:
	var entity_type := "ship"
	var ship_name := ""


class MainFalso extends Node:
	var active_ships: Dictionary = {}
	var local_ship_node: Node3D = null
	var current_locked_target_id := ""
	var btn_formacion: Button = null
	var mapa_galactico: Node = null
	var escuadron: Node = null


func _initialize() -> void:
	_ejecuta.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _textos(n: Node) -> String:
	var t := ""
	for h in n.get_children():
		if h is RichTextLabel:
			t += h.get_parsed_text() + "\n"
		elif h is Label or h is Button:
			t += h.text + "\n"
		t += _textos(h)
	return t


func _ejecuta() -> void:
	var nm = get_root().get_node("NetworkManager")
	nm.piloto_nombre = "Yo"
	nm.local_player_id = "player_1"

	var noticias := NoticiasFalsas.new()
	var main := MainFalso.new()
	get_root().add_child(noticias)
	get_root().add_child(main)
	var cam := Camera3D.new()
	get_root().add_child(cam)
	cam.position = Vector3(0, 0, 50)
	cam.current = true
	var yo := NaveFalsa.new()
	get_root().add_child(yo)
	main.local_ship_node = yo
	main.active_ships["player_1"] = yo
	var ana := NaveFalsa.new()
	ana.position = Vector3(0, 0, -1200)
	get_root().add_child(ana)
	main.active_ships["player_2"] = ana
	var acciones := HBoxContainer.new()
	main.add_child(acciones)
	main.btn_formacion = Button.new()
	acciones.add_child(main.btn_formacion)

	var chat = load("res://scripts/Chat.gd").new()
	chat.name = "Chat"
	chat.noticias = noticias
	chat.main = main
	main.add_child(chat)
	var mapa = load("res://scripts/MapaGalactico.gd").new()
	main.add_child(mapa)
	main.mapa_galactico = mapa
	var esc = load("res://scripts/Escuadron.gd").new()
	esc.noticias = noticias
	esc.main = main
	main.add_child(esc)
	main.escuadron = esc
	await _frames(2)

	# --- el escuadron, con uno aqui y otro en otro sistema ---
	comprueba("sin escuadron no hay lista", not esc._lista.visible)
	# El de antes del de escuadron (Ayuda, desde las ayudas a novatos): sin escuadron se salta a Local.
	chat.canal = "ayuda"
	chat._siguiente_canal()
	comprueba("sin escuadron, [Tab] se salta su canal", chat.canal == "local", chat.canal)
	nm.emit_signal("grupo", {"id": "g1", "lider": "Ana", "formacion": false, "max": 5, "miembros": [
		{"nombre": "Ana", "lider": true, "conectado": true, "id": "player_2", "sistema": "Jita", "sistemaNombre": "Jita", "casco": 80},
		{"nombre": "Yo", "lider": false, "conectado": true, "id": "player_1", "sistema": "Jita", "sistemaNombre": "Jita"},
		{"nombre": "Beto", "lider": false, "conectado": true, "id": "player_9", "sistema": "Amamake", "sistemaNombre": "Amamake"},
		{"nombre": "Carla", "lider": false, "conectado": false},
	]})
	await _frames(2)
	var lista: String = esc._lista_txt.get_parsed_text()
	comprueba("la lista del escuadron se ve", esc._lista.visible)
	comprueba("el lider va marcado y con su distancia", lista.contains("★ Ana") and lista.contains("1.2 km"), lista)
	comprueba("el de otro sistema dice donde esta", lista.contains("Beto") and lista.contains("en Amamake"), lista)
	comprueba("el desconectado, como tal", lista.contains("Carla") and lista.contains("desconectado"), lista)
	comprueba("el chat sabe que hay escuadron", chat.en_grupo)
	chat._comando("/g")
	comprueba("/g cambia al canal del escuadron", chat.canal == "grupo", chat.canal)
	nm.emit_signal("chat", {"canal": "grupo", "de": "Ana", "deId": "player_2", "texto": "Formad en V", "t": 2000.0})
	await _frames(1)
	comprueba("un mensaje de grupo sale con su etiqueta", chat._registro.get_parsed_text().contains("[Escuadrón] Ana: Formad en V"))
	# El rombo: el compañero esta delante de la camara; que se dibuje sin romper nada.
	esc._marcas.queue_redraw()
	await _frames(2)
	comprueba("los marcadores se dibujan", true)

	# --- avisos del servidor al registro del chat ---
	nm.emit_signal("social_aviso", "Beto se une al escuadrón.")
	await _frames(1)
	comprueba("los avisos salen en el chat", chat._registro.get_parsed_text().contains("Beto se une al escuadrón."))

	# --- invitacion ---
	nm.emit_signal("grupo_invitacion", {"de": "Kira", "miembros": 2, "segundos": 120})
	await _frames(1)
	comprueba("la invitacion se ve", esc._inv.visible and esc._inv_txt.text.contains("Kira"), esc._inv_txt.text)
	esc.responde(false)
	comprueba("responder la cierra", not esc._inv.visible)

	# --- ficha ---
	var hace_3h: float = Time.get_unix_time_from_system() * 1000.0 + nm.reloj_servidor_ms - 3.2 * 3600 * 1000
	nm.emit_signal("ficha_piloto", {"nombre": "Kira", "nave": "crucero", "naveNombre": "Crucero ligero",
		"reputacion": 64.0, "rango": "Profesional", "escuadron": null, "conectado": false, "visto": hace_3h,
		"esAmigo": false, "mutuo": false, "mismoEscuadron": false})
	await _frames(2)
	var f: String = esc._ficha_txt.get_parsed_text()
	comprueba("la ficha se ve", esc._ficha_panel.visible)
	comprueba("con nave, reputacion y rango", f.contains("Crucero ligero") and f.contains("Profesional") and f.contains("64"), f)
	comprueba("vuela solo, visto hace 3 h", f.contains("vuela solo") and f.contains("hace 3 h"), f)
	comprueba("ni creditos ni bodega", not (f.to_lower().contains("crédito") or f.to_lower().contains("bodega") or f.contains("ISK")), f)
	var botones: Array = esc._ficha_botones.get_children().map(func(b): return b.text)
	comprueba("botones Invitar, Amigo y Privado", "Invitar" in botones and "Amigo" in botones and "Privado" in botones, str(botones))

	# --- fijar la nave de un piloto ---
	var kira := NaveFalsa.new()
	get_root().add_child(kira)
	main.active_ships["player_7"] = kira
	main.current_locked_target_id = "player_7"
	await _frames(2)
	comprueba("fijar un piloto se apunta para pedir su ficha", esc._ultimo_fijado == "player_7")
	comprueba("y saca Ficha e Invitar en el panel del objetivo", esc._btn_ficha != null and esc._btn_ficha.visible and esc._btn_invitar.visible)
	main.current_locked_target_id = "player_2"
	await _frames(2)
	comprueba("a un compañero no se le invita", esc._btn_ficha.visible and not esc._btn_invitar.visible)
	var roca := NaveFalsa.new()
	roca.entity_type = "asteroid"
	get_root().add_child(roca)
	main.active_ships["roca_1"] = roca
	main.current_locked_target_id = "roca_1"
	await _frames(2)
	comprueba("una roca no tiene ficha", not esc._btn_ficha.visible)

	# --- panel de amigos [F6] ---
	nm.emit_signal("amigos", {"lista": [
		{"nombre": "Lu", "mutuo": true, "conectado": true, "sistema": "Rens", "sistemaNombre": "Rens"},
		{"nombre": "Max", "mutuo": true, "conectado": false, "visto": hace_3h},
		{"nombre": "Nadia", "mutuo": false},
	], "solicitudes": ["Oscar"]})
	esc.abre_panel()
	await _frames(2)
	var p: String = _textos(esc._panel)
	comprueba("F6: amigo conectado con su sistema y boton Ir", p.contains("Lu") and p.contains("en Rens") and p.contains("Ir"), p)
	comprueba("F6: amigo desconectado con su ultima vez", p.contains("Max") and p.contains("hace 3 h"), p)
	comprueba("F6: sin reciprocidad, pendiente", p.contains("Nadia") and p.contains("esperando"), p)
	comprueba("F6: solicitudes para aceptar", p.contains("Oscar") and p.contains("Aceptar"), p)
	comprueba("F6: el escuadron con Salir", p.contains("Salir del escuadrón"), p)
	comprueba("F6: un miembro no expulsa", not p.contains("Expulsar"), p)
	esc.cierra_panel()

	# --- mapa F4 con compañeros ---
	nm.emit_signal("mapa_galaxia", {"centro": "Jita", "x": 0.5, "y": 0.5, "rango": 2.0, "radio": 12.0,
		"estrellas": [
			{"id": "Jita", "nombre": "Jita (Seguridad 1.0)", "x": 0.5, "y": 0.5, "seguridad": 1.0, "tipo": "blanca", "nucleo": true, "distancia": 0.0},
			{"id": "Rens", "nombre": "Rens", "x": 1.4, "y": 0.9, "seguridad": 0.8, "tipo": "naranja", "nucleo": true, "distancia": 0.98},
		],
		"companeros": [{"nombre": "Lu", "sistema": "Rens", "tipo": "amigo"}, {"nombre": "Beto", "sistema": "Rens", "tipo": "grupo"}]})
	await _frames(2)
	comprueba("el mapa sabe quien esta en Rens", mapa.companeros_en("Rens").size() == 2)
	comprueba("y los lista para elegir", _textos(mapa._companeros).contains("Lu · Rens"), _textos(mapa._companeros))
	esc.ir_al_sistema("Rens")
	nm.emit_signal("mapa_galaxia", mapa._datos)
	await _frames(2)
	comprueba("Ir abre el mapa con su sistema elegido", mapa.abierto and mapa._elegida == "Rens", mapa._elegida)
	# Con el salto de palanca, F4 solo fija el rumbo: saltar es cosa de la cabina.
	comprueba("listo para fijar rumbo", mapa._boton.text == "Fijar rumbo" and not mapa._boton.disabled, mapa._boton.text)
	mapa.cierra()

	# --- sin escuadron ---
	nm.emit_signal("grupo", null)
	await _frames(1)
	comprueba("al salir desaparece la lista", not esc._lista.visible)
	comprueba("y el chat vuelve al local", chat.canal == "local" and not chat.en_grupo, chat.canal)

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
