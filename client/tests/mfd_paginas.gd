extends SceneTree

# LAS PANTALLAS DE LA FREELANCER, PAGINA A PAGINA (con ventana: se dibujan)
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/mfd_paginas.gd
#
# Monta la avionica con las seis pantallas de CabinaFreelancer, le da un
# estado de nave completo (contactos, destinos, registro, cajas, contratos)
# y recorre todas las paginas de todas las pantallas: que cada una dibuje
# sus botones, que las pestañas cambien de pagina y que cada boton de accion
# suba con su id. Con FOTOS=<dir> guarda el lienzo de cada pagina.

const AVIONICA := preload("res://scripts/Avionica.gd")
const CABINA := preload("res://scripts/CabinaFreelancer.gd")

var fallos := 0
var _pulsados: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_e.call_deferred()


func _datos() -> Dictionary:
	return {
		"velocidad": 84.0, "altura": 312.0, "cabeceo": 6.0, "alabeo": -12.0, "rumbo": 47.0,
		"casco": 92.0, "escudo": 64.0, "blindaje": 100.0, "capacitor": 18.0,
		"bodega": {"Feldespato": 120, "Corindón": 40}, "usado": 310.0, "capacidad": 500.0, "creditos": 1254300,
		"sitio": "Desértico (Mesetas)", "objetivo": "Mercante Kaan", "objetivo_id": "n1", "objetivo_tipo": "ship",
		"distancia": 1840.0, "posada": false, "subiendo": false, "posando": false, "puede_posar": true,
		"en_atmosfera": true, "perdida": false, "motores": true, "g": 1.4,
		"ifcs": {"modo": "scm", "desacoplado": false, "gsafe": true, "crucero": true, "nivelar": false,
			"tope": 170.0, "limitador": 120.0, "boost": 0.7},
		"avionica": true, "luces_cabina": true, "luces_trip": false, "luces_bodega": true,
		"puerta_cabina": false, "rampa_cerrada": false, "nave": "Freelancer de Prueba", "hora": "21:47",
		"contactos": [{"x": 0.3, "y": 0.4, "tipo": "ship", "sel": true, "alto": 0.0},
			{"x": -0.5, "y": 0.1, "tipo": "ciudad", "sel": false, "alto": -400.0},
			{"x": 0.1, "y": -0.6, "tipo": "asteroid", "sel": false, "alto": 0.0},
			{"x": 2.0, "y": 3.0, "tipo": "evento", "sel": false, "alto": 0.0}],
		"rango": 9000.0,
		"lista_contactos": [
			{"id": "n1", "nombre": "Mercante Kaan", "dist": 1840.0, "tipo": "ship", "color": Color(0.65, 0.65, 0.65)},
			{"id": "n2", "nombre": "Pirata Voss", "dist": 2300.0, "tipo": "ship", "color": Color(1, 0.4, 0.35)},
			{"id": "a1", "nombre": "Asteroide Feldespato", "dist": 4100.0, "tipo": "asteroid", "color": Color.WHITE}],
		"destinos": [
			{"id": "p:1", "nombre": "Puerto Industrial 01", "tipo": "puesto", "dist": 3200.0, "rumbo_rel": 30.0},
			{"id": "c:1", "nombre": "Colonia Vega", "tipo": "ciudad", "dist": 18500.0, "rumbo_rel": -110.0},
			{"id": "e:1", "nombre": "Convoy atacado", "tipo": "evento", "dist": 42000.0, "rumbo_rel": 170.0}],
		"ruta": "c:1",
		"registro": [{"hora": "21:46:10", "texto": "🛬 POSADO en Puerto Industrial 01", "color": Color.WHITE},
			{"hora": "21:40:02", "texto": "Noticia: convoy atacado en el cinturón", "color": Color(0.4, 0.95, 0.5)}],
		"te_fijan": ["Pirata Voss"],
		"contratos": [{"texto": "📦 C-12 · Recoger 2/6 en Puerto Industrial 04   ⏱ 12:30", "color": Color.WHITE}],
		"eventos": [
			{"id": "e:ev1", "nombre": "Estación abandonada N2", "dist": 4200.0, "rumbo_rel": 35.0,
				"evento": {"tipo": "derelicto", "ciudad": "Refinería Gamma", "planeta": "Kelrium IV", "nivel": 2}},
			{"id": "e:ev2", "nombre": "Escasez de Feldespato", "dist": 820.0, "rumbo_rel": -3.0,
				"evento": {"tipo": "escasez", "ciudad": "Refinería Gamma", "planeta": "Toroslu VI", "resto": 0.6}},
			{"id": "e:ev3", "nombre": "Combate", "dist": 15300.0, "rumbo_rel": -120.0,
				"evento": {"tipo": "batalla", "ciudad": "Puerto Alfa", "planeta": "Toroslu VI", "fuerzaA": 3, "fuerzaB": 4}},
			{"id": "e:ev4", "nombre": "Convoy de Piroxeno", "otro_sistema": "Kapra Mayor",
				"evento": {"tipo": "convoy", "ciudad": "Astillero Alfa", "planeta": "Rosros VII"}}],
		"cajas": [{"producto": "componentes", "talla": "L", "kg": 420, "contratoId": "C-12", "amarrada": true},
			{"producto": "alimentos", "talla": "M", "kg": 180, "contratoId": "C-12"}],
		"peso": 600.0, "peso_max": 2000.0, "escaner_recarga": 0.0, "escaneando": false, "disparando": false,
		# El cuadro (pagina CUADRO): el plano de verdad y una nave tocada, con
		# el escudo abierto en su disyuntor y los cañones subidos de prioridad.
		"sistemas_plano": JSON.parse_string(FileAccess.open("E:/naves mmo/naves/sistemas/plano.json", FileAccess.READ).get_as_text()),
		"sistemas": _estado_sistemas(),
	}


func _estado_sistemas() -> Dictionary:
	var plano: Dictionary = JSON.parse_string(FileAccess.open("E:/naves mmo/naves/sistemas/plano.json", FileAccess.READ).get_as_text())
	var piezas := {}
	for p in plano["piezas"]:
		if not p.has("requiereModulo"):
			piezas[p["id"]] = {"op": 1, "rend": 1}
	piezas["escudo_gen"] = {"op": 0, "rend": 0, "falta": ["potencia"]}
	piezas["condensador"] = {"op": 0, "rend": 0, "recortada": 1}
	piezas["curvatura"] = {"op": 1, "rend": 0.62, "salud": 0.4}
	piezas["salto"] = {"op": 0, "rend": 0, "falta": ["potencia"]}
	return {"piezas": piezas, "lineas": {"cuadro.barras~salto.pot": "cortada"},
		"balance": {"potencia": {"genera": 520.0, "demanda": 498.0}, "auxiliar": {"genera": 6.0, "demanda": 4.1}},
		"cuadro": {"abiertos": ["cuadro.barras~escudo_gen.pot"], "prioridades": {"canon_b": 2}}}


func _e() -> void:
	get_root().size = Vector2i(1280, 720)
	var raiz := Node3D.new()
	get_root().add_child(raiz)
	var cam := Camera3D.new()
	raiz.add_child(cam)
	# La radio del mundo, con una noticia sonando: la pagina RADIO la lee.
	var radio: Node = load("res://scripts/Radio.gd").new()
	raiz.add_child(radio)
	radio._seg = {"id": "s9", "tipo": "voz", "clase": "noticia", "duracion": 20000,
		"inicio": radio.ahora_servidor_ms() - 8000.0,
		"texto": "Última hora en Radio Red Estelar. Les informamos de que la Guardia estelar y los piratas intercambian fuego sobre Refinería Alfa. Se ruega a los pilotos que no tengan especial interés en convertirse en chatarra que elijan otra ruta."}
	var av: Node3D = AVIONICA.new()
	raiz.add_child(av)
	av.monta(CABINA.sitios_pantallas())
	av.enciende(true)
	av.pulsado.connect(func(id): _pulsados.append(id))
	var datos := _datos()
	for i in 3:
		av.actualiza(datos)
		await process_frame
	var dir := OS.get_environment("FOTOS")
	for c in av._cristales:
		var l: Control = c["lienzo"]
		var paginas: Array = l.paginas()
		for p in paginas.size():
			l.pagina = p
			l._arranque = 0.0
			av._t_mfd = 0.0
			av.actualiza(datos)
			await process_frame
			await RenderingServer.frame_post_draw
			await process_frame
			var ids: Array = l.botones.map(func(b): return str(b["id"]))
			var accion := ids.filter(func(i): return not str(i).begins_with("tab:"))
			print("  MEDIDA   %s/%s: %d botones %s" % [l.modo, paginas[p], ids.size(), accion])
			if paginas.size() > 1:
				comprueba("%s/%s tiene pestañas para las otras paginas" % [l.modo, paginas[p]],
					ids.filter(func(i): return str(i).begins_with("tab:")).size() == paginas.size() - 1)
			if dir != "" and DisplayServer.get_name() != "headless":
				var vp := l.get_parent() as SubViewport
				vp.get_texture().get_image().save_png(dir.path_join("mfd_%s_%s.png" % [l.modo, str(paginas[p]).to_lower()]))
	# El cuadro: un disyuntor por ramal montado y prioridades donde se puede.
	var sis: Control = av._cristales.filter(func(c): return c["lienzo"].modo == "sistemas")[0]["lienzo"]
	sis.pagina = sis.paginas().find("CUADRO")
	sis._arranque = 0.0
	av._t_mfd = 0.0
	av.actualiza(datos)
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	var ids_c: Array = sis.botones.map(func(b): return str(b["id"]))
	comprueba("CUADRO tiene el disyuntor del escudo", ids_c.has("dis:cuadro.barras~escudo_gen.pot"), str(ids_c))
	comprueba("y botones de prioridad", ids_c.filter(func(i): return str(i).begins_with("pri:")).size() >= 2)
	comprueba("lo vital no tiene botones de prioridad", not ids_c.any(func(i): return str(i).begins_with("pri:soporte_vital|")))
	# Pulsar: una pestaña cambia de pagina sin subir; un boton de accion sube.
	var piloto: Control = av._cristales.filter(func(c): return c["lienzo"].modo == "piloto")[0]["lienzo"]
	piloto.pagina = 0
	av._t_mfd = 0.0
	av.actualiza(datos)
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	var r_tab: Rect2 = piloto.botones.filter(func(b): return b["id"] == "tab:1")[0]["rect"]
	av._pon_senalado("tab:1", piloto, r_tab.get_center())
	av.pulsa()
	comprueba("la pestaña IFCS cambia de pagina", piloto.pagina == 1)
	comprueba("y no sube como accion", _pulsados.is_empty(), str(_pulsados))
	av._t_mfd = 0.0
	av.actualiza(datos)
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	var ids2: Array = piloto.botones.map(func(b): return str(b["id"]))
	for esperado in ["modo:precision", "modo:scm", "modo:nav", "ifcs:desacoplado", "ifcs:gsafe", "ifcs:crucero",
			"ifcs:nivelar", "limitador:menos", "limitador:mas", "posar", "parar"]:
		comprueba("IFCS ofrece " + esperado, ids2.has(esperado))
	av._pon_senalado("ifcs:crucero", piloto, Vector2.ZERO)
	av.pulsa()
	comprueba("un boton de accion sube con su id", _pulsados == ["ifcs:crucero"], str(_pulsados))
	# Apagada: negra y sin botones.
	datos["avionica"] = false
	av._t_mfd = 0.0
	av.actualiza(datos)
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	comprueba("con la avionica apagada no hay botones", piloto.botones.is_empty())
	datos["avionica"] = true
	av._t_mfd = 0.0
	av.actualiza(datos)
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	comprueba("al encenderla arranca (pantalla de arranque, sin botones)", piloto._arranque > 0.0 and piloto.botones.is_empty())
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
