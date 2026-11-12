extends SceneTree

# MISIONES DE GRUPO, LADO CLIENTE (fase 4 del multijugador)
# (server/tests/misiones_en_juego.js prueba el servidor).
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/misiones_cliente.gd
#
# Sin servidor: se inyecta lo que mandaria (la señal `misiones` y las de
# contratos y escuadron de NetworkManager) y se mira que:
#  - [F7] enseñe tus contenedores (clave, GPS, vida) y los ajenos que llevas
#    (cerrados, con Soltar y la clave), y la linea del HUD lo resuma;
#  - BOTIN sobre uno ajeno ofrezca llevarselo cerrado o probar la clave, y
#    sobre uno abierto deje elegir mineral (hasta lo que cabe) y cajas;
#  - el tablon de escoltas tenga Aceptar, lo tuyo no, y la escolta en
#    marcha salga en el HUD;
#  - el chat conozca /contenedores /escoltas /soltar /clave;
#  - la terminal marque los convoyes, deje aceptar para el escuadron y
#    enseñe el reparto, y el recibo tenga TU PARTE;
#  - el desguace a dos diga que falta;
#  - el contenedor se pinte en el mundo (caja naranja con baliza).

var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" and not c else ""])


class NoticiasFalsas extends Node:
	var avisos: Array = []
	func anuncia(t: String) -> void:
		avisos.append(t)


class MainFalso extends Node:
	var active_ships: Dictionary = {}
	var local_ship_node: Node3D = null
	var current_locked_target_id := ""
	var btn_formacion: Button = null
	var escuadron: Node = null
	var misiones: Node = null
	var avisos: Array = []
	func avisa(t: String) -> void:
		avisos.append(t)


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
		elif h is Label or h is Button or h is CheckBox:
			t += h.text + "\n"
		elif h is OptionButton and h.selected >= 0:
			t += h.get_item_text(h.selected) + "\n"
		elif h is LineEdit:
			t += "[" + h.placeholder_text + "]\n"
		t += _textos(h)
	return t


func _botones(n: Node, out: Array = []) -> Array:
	for h in n.get_children():
		if h is Button:
			out.append(h)
		_botones(h, out)
	return out


func _spins(n: Node, out: Array = []) -> Array:
	for h in n.get_children():
		if h is SpinBox:
			out.append(h)
		_spins(h, out)
	return out


func _ejecuta() -> void:
	var nm = get_root().get_node("NetworkManager")
	nm.piloto_nombre = "Yo"
	nm.local_player_id = "player_1"
	nm.current_system_id = "Jita"
	var main := MainFalso.new()
	get_root().add_child(main)
	var nave := Node3D.new()
	main.add_child(nave)
	main.local_ship_node = nave
	var noticias := NoticiasFalsas.new()
	get_root().add_child(noticias)
	var chat = load("res://scripts/Chat.gd").new()
	chat.name = "Chat"
	chat.noticias = noticias
	chat.main = main
	main.add_child(chat)
	var mis = load("res://scripts/Misiones.gd").new()
	mis.main = main
	mis.noticias = noticias
	main.add_child(mis)
	main.misiones = mis
	await _frames(2)

	# --- contenedores ---
	nm.emit_signal("misiones", {"type": "s_contenedores", "refugio": false,
		"mios": [{"id": "K901", "clave": "4821-QX", "mineral": {"Feldespato": 30}, "cajas": 1, "restanteMs": 5400000,
			"estado": "flotando", "sistema": "Jita", "x": 1500, "y": 0, "z": 0},
			{"id": "K902", "clave": "1111-AB", "mineral": {"Corindón": 4}, "cajas": 0, "restanteMs": 3600000, "estado": "robado"}],
		"llevo": [{"id": "K77", "dueño": "Kira", "mio": false, "abierto": false, "nCajas": 2, "estado": "a_bordo"}]})
	mis.abre_panel(0)
	await _frames(2)
	var t: String = _textos(mis._col_conts)
	comprueba("F7: tu contenedor con su clave, el GPS y la vida", t.contains("K901") and t.contains("4821-QX")
		and t.contains("flotando en Jita") and t.contains("30 u de Feldespato") and t.contains("1 h 30 min"), t)
	comprueba("...a qué distancia está", t.contains("a 1.5 km"), t)
	comprueba("el robado: sin GPS", t.contains("K902") and t.contains("EN MANOS DE ALGUIEN"), t)
	comprueba("el ajeno que llevas: cerrado, con la clave y Soltar", t.contains("K77 de Kira") and t.contains("cerrado con clave")
		and t.contains("Soltar") and t.contains("[Clave]"), t)
	for i in 25:
		await process_frame
	comprueba("la línea del HUD lo resume", mis._estado.text.contains("1 contenedor tuyo flotando")
		and mis._estado.text.contains("en manos de otro") and mis._estado.text.contains("aduana"), mis._estado.text)
	mis.cierra_panel()

	# BOTIN sobre uno ajeno: no se manda nada hasta decidir.
	mis.botin("cont_K55")
	await _frames(1)
	var v: String = _textos(mis._ventana)
	comprueba("uno ajeno: llevártelo cerrado o probar la clave", mis._ventana.visible and v.contains("Llevármelo (cerrado)")
		and v.contains("Abrir con la clave") and v.contains("alta seguridad"), v)
	mis.cierra_ventana()
	# El tuyo, abierto: elegir.
	mis.botin("cont_K901")
	nm.emit_signal("misiones", {"type": "s_contenedor", "libre": 20, "contenedor": {"id": "K901", "mio": true, "abierto": true,
		"dueño": "Yo", "restanteMs": 5400000, "mineral": {"Feldespato": 30, "Corindón": 4},
		"cajas": [{"id": "C1", "nombre": "Feldespato refinado", "talla": "M", "kg": 96, "valor": 0}]}})
	await _frames(2)
	v = _textos(mis._ventana)
	var sp: Array = _spins(mis._ventana)
	var vs := []
	for s in sp:
		vs.append(int(s.value))
	comprueba("el tuyo: mineral con lo que cabe y las cajas para marcar", v.contains("Tu contenedor K901") and v.contains("Feldespato (30 u)")
		and v.contains("[C1]") and v.contains("Pasar a la bodega") and vs.has(20) and vs.has(4), v + str(vs))
	nm.emit_signal("misiones", {"type": "s_contenedor_result", "accion": "saca", "ok": true, "vacio": true,
		"texto": "Pasas a la bodega 34 u de mineral. El contenedor queda vacío y desaparece."})
	await _frames(1)
	comprueba("vacío, la ventana se cierra y lo dice", not mis._ventana.visible and mis._aviso.text.contains("desaparece"), mis._aviso.text)
	nm.emit_signal("misiones", {"type": "s_contenedor_aviso", "texto": "📦 Alguien ha recogido tu contenedor K901."})
	await _frames(1)
	comprueba("los avisos del contenedor salen en las noticias", noticias.avisos.any(func(a): return a.contains("recogido tu contenedor")))

	# --- escoltas ---
	nm.emit_signal("misiones", {"type": "s_escoltas", "pagoMin": 200, "valorCarga": 4200,
		"destinos": [{"id": "P2", "nombre": "Granja Sur", "sistema": "Jita", "sistemaNombre": "Jita"}],
		"publicadas": [{"id": "S1", "mercante": "Ana", "sistema": "Jita", "sistemaNombre": "Jita", "destinoNombre": "Granja Sur",
			"pago": 1200, "valorCarga": 4000, "estado": "publicada", "mio": false},
			{"id": "S2", "mercante": "Yo", "sistema": "Jita", "sistemaNombre": "Jita", "destinoNombre": "Puerto", "pago": 500,
			"valorCarga": 4200, "estado": "publicada", "mio": true}],
		"mias": [{"id": "S3", "mercante": "Yo", "escolta": "Beto", "destinoNombre": "Puerto", "pago": 800, "estado": "en_curso",
			"mio": true, "escolto": false}]})
	mis.abre_panel(1)
	await _frames(2)
	var te: String = _textos(mis._col_escoltas)
	comprueba("escoltas: tu carga, el destino y Publicar", te.contains("4.200 cr") and te.contains("Jita · Granja Sur") and te.contains("Publicar"), te)
	comprueba("las publicadas, con Aceptar (y la tuya no)", te.contains("Ana · Jita → Granja Sur") and te.contains("1.200 cr")
		and _botones(mis._col_escoltas).any(func(b): return b.text == "Aceptar" and not b.disabled)
		and _botones(mis._col_escoltas).any(func(b): return b.text == "Es tuya" and b.disabled), te)
	comprueba("la tuya en marcha, con Cancelar", te.contains("Te escolta Beto") and te.contains("en marcha")
		and te.contains("Cancelar (cobra el 30 %)"), te)
	mis.cierra_panel()
	nm.emit_signal("misiones", {"type": "s_escolta", "activa": {"id": "S1", "papel": "escolta", "destinoNombre": "Granja Sur",
		"pago": 1200, "fraccion": 1.0, "otro": {"nombre": "Ana", "id": "player_9", "sistema": "Jita", "x": 0, "y": 0, "z": 500}}})
	for i in 25:
		await process_frame
	comprueba("la escolta en marcha sale en el HUD", mis._estado.text.contains("Escoltas a Ana hasta Granja Sur")
		and mis._estado.text.contains("100 %"), mis._estado.text)

	# --- chat ---
	chat._comando("/escoltas")
	await _frames(1)
	comprueba("/escoltas abre F7 en su pestaña", mis.panel_abierto and mis._tabs.current_tab == 1)
	mis.cierra_panel()
	chat._comando("/soltar")
	await _frames(1)
	comprueba("/soltar sin id explica el uso", chat._registro.get_parsed_text().contains("Uso: /soltar K123"))
	chat._comando("/ayuda")
	await _frames(1)
	comprueba("la ayuda del chat cuenta los comandos de misiones", chat._registro.get_parsed_text().contains("/clave K123 1234-AB")
		and chat._registro.get_parsed_text().contains("/contenedores"))

	# --- la terminal: convoy y escuadron ---
	var cp = load("res://scripts/ContratosPanel.gd").new()
	get_root().add_child(cp)
	await _frames(1)
	cp.abre(null, {"id": "P1", "nombre": "Puerto Norte", "empresa": "Logística Norte"})
	var oferta_convoy := {"id": "#88", "convoy": true, "minPilotos": 2, "nombreProducto": "Componentes industriales", "categoria": "normal",
		"origenNombre": "Puerto Norte", "destinoNombre": "Colonia Sur", "bahia": 2, "alcance": "local", "km": 3.1,
		"nCajas": 20, "talla": "M", "kg": 1900, "plazoS": 3600, "empresa": "Logística Norte", "pagoBase": 6400,
		"requisitos": {}, "repMin": 0, "repTuya": 10}
	nm.emit_signal("contratos_recibidos", {"puestoId": "P1", "capacidad": {"pesoMax": 1500, "volumen": 40}, "ofertas": [oferta_convoy]})
	await _frames(2)
	var tab: String = _textos(cp._ofertas)
	comprueba("el convoy se marca y, sin escuadrón, no se acepta", tab.contains("🚚 CONVOY") and
		_botones(cp._ofertas).any(func(b): return b.text == "Solo escuadrón" and b.disabled), tab)
	nm.emit_signal("grupo", {"id": "G1", "lider": "Yo", "formacion": false, "max": 5,
		"miembros": [{"nombre": "Yo", "lider": true, "conectado": true}, {"nombre": "Kira", "lider": false, "conectado": true}]})
	nm.emit_signal("contratos_recibidos", {"puestoId": "P1", "capacidad": {"pesoMax": 1500, "volumen": 40}, "ofertas": [oferta_convoy]})
	await _frames(2)
	tab = _textos(cp._ofertas)
	comprueba("en escuadrón: casilla, reparto y Aceptar (escuadrón), aunque pese más que tu nave", tab.contains("Aceptar para el escuadrón (2 pilotos)")
		and tab.contains("Paga a partes iguales")
		and _botones(cp._ofertas).any(func(b): return b.text == "Aceptar (escuadrón)" and not b.disabled), tab)
	nm.mis_contratos = [{"id": "#88", "convoy": true, "nombreProducto": "Componentes industriales", "categoria": "normal",
		"origenNombre": "Puerto Norte", "destinoNombre": "Colonia Sur", "bahia": 2, "plazoS": 3600, "usadoS": 60,
		"responsable": "Kira", "escuadron": {"reparto": "cajas", "miembros": [{"nombre": "Yo", "cajas": 1}, {"nombre": "Kira", "cajas": 2}]}}]
	cp._pinta_mios()
	await _frames(1)
	var mios: String = _textos(cp._mios)
	comprueba("mis contratos: quién va, cuántas lleva cada uno y el reparto", mios.contains("Yo (1), Kira (2)") and mios.contains("por cajas")
		and mios.contains("responsable Kira"), mios)
	comprueba("el líder puede cambiar el reparto; abandonar, solo quien lo aceptó", mios.contains("A partes iguales")
		and not mios.contains("Abandonar"), mios)
	var rec = cp.texto_recibo({"lineas": [{"concepto": "Pago base", "importe": 6400}], "total": 6400, "reputacion": 3, "tuParte": 2133,
		"escuadron": {"reparto": "cajas", "partes": [{"nombre": "Yo", "cajas": 1, "creditos": 2133}, {"nombre": "Kira", "cajas": 2, "creditos": 4267}]}}, false)
	var tr: String = _textos(rec)
	comprueba("el recibo con el reparto y TU PARTE", tr.contains("Reparto del escuadrón (por cajas)") and tr.contains("Kira (2 cajas)")
		and tr.contains("TU PARTE") and tr.contains("2.133 cr"), tr)
	rec.free()
	cp.cierra()

	# --- desguace a dos ---
	var Salv = load("res://scripts/Salvamento.gd")
	comprueba("cortando: falta quien sostenga", Salv.texto_espera({"rol": "corta"}).contains("SOSTENGA"))
	comprueba("sosteniendo: falta quien corte", Salv.texto_espera({"rol": "sostiene"}).contains("CORTE"))
	comprueba("solo no se puede", Salv.texto_espera({"rol": "sostiene", "solo": true}).contains("otro piloto"))

	# --- el contenedor en el mundo ---
	var esc: PackedScene = load("res://scenes/Ship.tscn")
	var nodo = esc.instantiate()
	get_root().add_child(nodo)
	nodo.setup("cont_K1", "📦 Contenedor de Kira", false, {"entityType": "contenedor", "x": 0, "y": 0, "z": 0})
	nodo.update_server_state({"id": "cont_K1", "name": "📦 Contenedor de Kira", "entityType": "contenedor", "x": 0, "y": 0, "z": 0,
		"rotY": 0, "rotX": 0, "speed": 0, "shield": 0, "armor": 0, "hull": 100})
	await _frames(3)
	comprueba("se pinta: caja naranja con baliza", nodo.find_child("ContenedorBotin", true, false) != null)
	var etiqueta = nodo.get("name_label")
	comprueba("con su nombre y cómo se saquea", etiqueta != null and str(etiqueta.text).contains("Contenedor de Kira")
		and str(etiqueta.text).contains("BOTÍN"), str(etiqueta.text) if etiqueta != null else "sin etiqueta")
	nodo.queue_free()

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
