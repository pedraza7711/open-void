extends SceneTree

# INTERCAMBIO, TRASPASO DE CAJAS Y ENCARGOS, LADO CLIENTE
# (server/tests/comercio_en_juego.js prueba el servidor).
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/intercambio_cliente.gd
#
# Sin servidor: se inyecta lo que mandaria (la señal `comercio` de
# NetworkManager) y se mira que la propuesta salga en una tarjeta, que la
# ventana de dos columnas se abra con la mesa, enseñe lo que tienes sin lo
# que ya pusiste y el detalle de las cajas del otro, que [Confirmar] solo se
# pueda con los dos listos, que se cierre al acabar con lo recibido, que una
# caja tendida en mano se vea, que el chat conozca /comerciar y compañia, y
# que la terminal de contratos tenga la pestaña Encargar y marque los
# encargos de pilotos en el tablon.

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
	var intercambio: Node = null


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
		elif h is OptionButton:
			t += h.get_item_text(h.selected) + "\n"
		t += _textos(h)
	return t


func _botones(n: Node, out: Array = []) -> Array:
	for h in n.get_children():
		if h is Button:
			out.append(h)
		_botones(h, out)
	return out


func _ejecuta() -> void:
	var nm = get_root().get_node("NetworkManager")
	nm.piloto_nombre = "Yo"
	nm.local_player_id = "player_1"
	var main := MainFalso.new()
	get_root().add_child(main)
	var noticias := NoticiasFalsas.new()
	get_root().add_child(noticias)
	var chat = load("res://scripts/Chat.gd").new()
	chat.name = "Chat"
	chat.noticias = noticias
	chat.main = main
	main.add_child(chat)
	var inter = load("res://scripts/Intercambio.gd").new()
	inter.main = main
	main.add_child(inter)
	main.intercambio = inter
	await _frames(2)

	# --- la propuesta ---
	nm.emit_signal("comercio", {"type": "s_trade_propuesta", "de": "Kira", "deId": "player_7", "segundos": 60})
	await _frames(1)
	comprueba("la propuesta sale en una tarjeta", inter._tarjeta.visible and inter._tarjeta_txt.text.contains("Kira"), inter._tarjeta_txt.text)
	comprueba("con Aceptar y Rechazar", inter._tarjeta_si.text == "Aceptar" and inter._tarjeta_no.text == "Rechazar")
	inter.responde(true)
	comprueba("responder la cierra", not inter._tarjeta.visible)

	# --- la mesa abierta ---
	var vacia := {"creditos": 0, "objetos": [], "mineral": {}, "cajas": []}
	nm.emit_signal("comercio", {"type": "s_trade", "id": "T1", "estado": "abierto", "version": 1, "otro": "Kira",
		"yo": {"oferta": vacia, "listo": false, "confirma": false}, "el": {"oferta": vacia, "listo": false, "confirma": false}})
	nm.emit_signal("comercio", {"type": "s_trade_cartera", "creditos": 7400, "capacidad": 500,
		"objetos": [{"id": "botiquin", "n": 3, "nombre": "Botiquín"}], "mineral": {"Feldespato": 12},
		"cajas": [{"id": "C101", "nombre": "Componentes industriales", "categoria": "normal", "talla": "M", "kg": 124, "estado": 100}]})
	await _frames(2)
	comprueba("se abre la ventana del intercambio", inter.abierto and inter._ventana.visible)
	comprueba("con el nombre del otro", inter._titulo.text.contains("KIRA"), inter._titulo.text)
	var tengo: String = _textos(inter._col_tengo)
	comprueba("lo que tienes: créditos, objetos, mineral y cajas", tengo.contains("7.400 cr") and tengo.contains("3× Botiquín")
		and tengo.contains("12 u de Feldespato") and tengo.contains("Componentes industriales"), tengo)
	comprueba("el tope de créditos es lo que tienes", inter._creditos.max_value == 7400.0)
	# Poner un botiquin y la caja (sin servidor, la oferta local cambia).
	inter._pon_objeto("botiquin", 1)
	inter._pon_caja("C101")
	comprueba("la oferta local lleva lo puesto", inter._mi_oferta["objetos"][0]["n"] == 1 and inter._mi_oferta["cajas"] == ["C101"])
	# El servidor confirma la mesa con las dos ofertas.
	var mia := {"creditos": 0, "objetos": [{"id": "botiquin", "n": 1, "nombre": "Botiquín"}], "mineral": {},
		"cajas": [{"id": "C101", "nombre": "Componentes industriales", "categoria": "normal", "talla": "M", "kg": 124, "estado": 100}]}
	var suya := {"creditos": 2500, "objetos": [], "mineral": {"Corindón": 5},
		"cajas": [{"id": "C202", "nombre": "Feldespato refinado", "categoria": "mineral", "talla": "M", "kg": 96, "estado": 88, "unidades": 5}]}
	nm.emit_signal("comercio", {"type": "s_trade", "id": "T1", "estado": "abierto", "version": 2, "otro": "Kira",
		"yo": {"oferta": mia, "listo": false, "confirma": false}, "el": {"oferta": suya, "listo": true, "confirma": false}})
	await _frames(2)
	tengo = _textos(inter._col_tengo)
	comprueba("lo puesto ya no está en lo que tienes", tengo.contains("2× Botiquín") and not tengo.contains("[C101]"), tengo)
	var mesa: String = _textos(inter._col_mesa)
	comprueba("tu oferta con el botiquín y la caja, y para quitarlos", mesa.contains("1× Botiquín") and mesa.contains("[C101]")
		and mesa.contains("Quitar"), mesa)
	var el: String = _textos(inter._col_el)
	comprueba("la suya: créditos, mineral y la caja con su detalle", el.contains("2.500 cr") and el.contains("5 u de Corindón")
		and el.contains("Feldespato refinado") and el.contains("96 kg") and el.contains("88 %") and el.contains("5 u"), el)
	comprueba("se ve que el otro está listo", _textos(inter._col_el.get_parent().get_parent()).contains("✔ LISTO"))
	comprueba("sin los dos listos no se confirma", inter._btn_confirma.disabled)
	comprueba("y te lo dice", inter._estado.text.contains("Kira está listo"), inter._estado.text)
	nm.emit_signal("comercio", {"type": "s_trade", "id": "T1", "estado": "abierto", "version": 2, "otro": "Kira",
		"yo": {"oferta": mia, "listo": true, "confirma": false}, "el": {"oferta": suya, "listo": true, "confirma": false}})
	await _frames(1)
	comprueba("con los dos listos, Confirmar", not inter._btn_confirma.disabled and inter._estado.text.contains("confirma"), inter._estado.text)
	comprueba("y Listo pasa a poder quitarse", inter._btn_listo.text == "Ya no estoy listo", inter._btn_listo.text)
	nm.emit_signal("comercio", {"type": "s_trade_aviso", "texto": "La oferta ha cambiado: revísala antes de confirmar."})
	await _frames(1)
	comprueba("los avisos del comercio se ven", inter._aviso.visible and inter._aviso.text.contains("ha cambiado"))

	# --- cerrar ---
	nm.emit_signal("comercio", {"type": "s_trade_fin", "ok": true, "id": "T1", "motivo": "hecho",
		"texto": "Intercambio cerrado con Kira.", "recibido": suya, "dado": mia})
	await _frames(1)
	comprueba("al cerrar se va la ventana", not inter.abierto and not inter._ventana.visible)
	comprueba("y dice lo que recibes", inter._aviso.text.contains("Recibes") and inter._aviso.text.contains("2.500 cr")
		and inter._aviso.text.contains("caja C202"), inter._aviso.text)
	nm.emit_signal("comercio", {"type": "s_trade", "id": "T2", "estado": "abierto", "version": 1, "otro": "Kira",
		"yo": {"oferta": vacia, "listo": false, "confirma": false}, "el": {"oferta": vacia, "listo": false, "confirma": false}})
	await _frames(1)
	nm.emit_signal("comercio", {"type": "s_trade_fin", "ok": false, "id": "T2", "motivo": "desconectado",
		"texto": "El otro piloto se ha desconectado: no se ha movido nada."})
	await _frames(1)
	comprueba("si se corta, se cierra y lo explica", not inter.abierto and inter._aviso.text.contains("no se ha movido nada"), inter._aviso.text)

	# --- una caja en mano ---
	nm.emit_signal("comercio", {"type": "s_caja_ofrecida", "de": "Kira", "segundos": 30,
		"caja": {"id": "C303", "nombre": "Grano y semillas", "talla": "S", "kg": 40}})
	await _frames(1)
	comprueba("una caja tendida sale en la tarjeta", inter._tarjeta.visible and inter._tarjeta_txt.text.contains("te tiende una caja")
		and inter._tarjeta_txt.text.contains("Grano"), inter._tarjeta_txt.text)
	comprueba("con Cogerla", inter._tarjeta_si.text == "Cogerla")
	inter.responde(false)
	comprueba("y se cierra al responder", not inter._tarjeta.visible)
	nm.emit_signal("comercio", {"type": "s_caja_traspaso", "accion": "bodega_ajena", "ok": false, "motivo": "sin_permiso",
		"texto": "No tienes permiso para cargar en esa nave: pídeselo a su piloto."})
	await _frames(1)
	comprueba("el traspaso rechazado se explica", inter._aviso.text.contains("permiso"), inter._aviso.text)

	# --- chat ---
	chat._comando("/comerciar")
	await _frames(1)
	comprueba("/comerciar sin nombre explica el uso", chat._registro.get_parsed_text().contains("Uso: /comerciar Nombre"))
	chat._comando("/ayuda")
	await _frames(1)
	comprueba("la ayuda del chat cuenta los comandos de comercio", chat._registro.get_parsed_text().contains("/darcaja Nombre")
		and chat._registro.get_parsed_text().contains("/cargaen Nombre"))

	# --- la terminal de contratos: encargos ---
	var cp = load("res://scripts/ContratosPanel.gd").new()
	get_root().add_child(cp)
	await _frames(1)
	cp.abre(null, {"id": "P1", "nombre": "Puerto Norte", "empresa": "Logística Norte"})
	nm.emit_signal("contratos_recibidos", {"puestoId": "P1", "capacidad": {"pesoMax": 1500, "volumen": 40}, "ofertas": [
		{"id": "#E9", "deJugador": true, "clienteNombre": "Kira", "nombreProducto": "Grano y semillas", "categoria": "normal",
			"origenNombre": "Puerto Norte", "destinoNombre": "Colonia Sur", "bahia": 2, "alcance": "local", "km": 3.1,
			"nCajas": 2, "talla": "S", "kg": 80, "plazoS": 1800, "empresa": "Encargo de Kira", "pagoBase": 900,
			"requisitos": {}, "repMin": 0, "repTuya": 10},
		{"id": "#E10", "deJugador": true, "propio": true, "clienteNombre": "Yo", "nombreProducto": "Componentes industriales",
			"categoria": "normal", "origenNombre": "Puerto Norte", "destinoNombre": "Colonia Sur", "bahia": 1, "alcance": "local",
			"km": 3.1, "nCajas": 1, "talla": "M", "kg": 124, "plazoS": 1800, "empresa": "Encargo de Yo", "pagoBase": 600,
			"requisitos": {}, "repMin": 0, "repTuya": 10}]})
	await _frames(2)
	var tab: String = _textos(cp._ofertas)
	comprueba("el tablón marca los encargos de pilotos", tab.contains("👤 de Kira") and tab.contains("garantía"), tab)
	var tuyo = _botones(cp._ofertas).filter(func(b): return b.text == "Es tuyo")
	comprueba("el propio no se puede aceptar", tuyo.size() == 1 and tuyo[0].disabled)
	nm.emit_signal("comercio", {"type": "s_encargos", "puestoId": "P1", "pagoMin": 100, "cajasMax": 12, "max": 3,
		"cajas": [{"id": "C101", "nombre": "Componentes industriales", "categoria": "normal", "talla": "M", "kg": 124}],
		"destinos": [{"id": "P2", "nombre": "Colonia Sur", "alcance": "local", "km": 3.1, "sugerido": 410}],
		"mios": [{"id": "#E10", "estado": "ofertado", "nCajas": 1, "destinoNombre": "Colonia Sur", "garantia": 600}]})
	await _frames(2)
	var enc: String = _textos(cp._encargar)
	comprueba("Encargar: tus cajas para elegir", enc.contains("[C101]"), enc)
	comprueba("Encargar: destino con el pago sugerido", enc.contains("Colonia Sur") and cp._pago_sel == 410, enc)
	comprueba("Encargar: tus encargos, con Retirar", enc.contains("#E10") and enc.contains("600 cr en garantía")
		and enc.contains("Retirar"), enc)
	cp.cierra()

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
