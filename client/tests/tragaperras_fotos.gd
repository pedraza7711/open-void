extends SceneTree

# LAS TRAGAPERRAS DE LA CANTINA, SIN SERVIDOR
#
#     NAVES_SERVIDOR=ws://127.0.0.1:1 FOTOS=<dir> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path client -s res://tests/tragaperras_fotos.gd
#
# 1) Las 20 lineas del cliente (TragaperrasSimbolos.LINEAS) son las del servidor (server/tragaperras.js).
# 2) Las maquinas en la cantina (bajo la base zurda de una ciudad), alimentadas con mensajes inventados
#    por las señales de NetworkManager, como los manda el servidor: [E] delante abre el panel, TIRAR
#    echa a girar los rodillos, y al llegar el resultado se paran EXACTAMENTE en lo que dice; el cartel
#    dice cuanto se gana o se pierde y como va la sesion; las gratis se tiran solas; otro piloto
#    tirando en otra maquina se ve girar. Saca fotos de la fila de maquinas, de una pantalla girando y
#    con premio, del panel y de la tabla de premios.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")
const SIM := preload("res://scripts/TragaperrasSimbolos.gd")

var fallos := 0
var _cam: Camera3D
var _hangar: Node3D
var _metro: Node3D
var _cantina: Node3D
var _red: Node
var _enviados: Array = []


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	create_timer(200.0).timeout.connect(func():
		print("  MAL  el banco no termino")
		quit(1))
	_lineas()
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.02, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.25, 0.27, 0.32)
	e.ambient_light_energy = 0.35
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	e.glow_intensity = 0.4
	var we := WorldEnvironment.new()
	we.environment = e
	mundo.add_child(we)
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	mundo.add_child(holder)
	_hangar = Hangar.new()
	holder.add_child(_hangar)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.near = 0.03
	_cam.far = 500.0
	mundo.add_child(_cam)
	_cam.current = true
	_arranca.call_deferred()


func _lineas() -> void:
	var f := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../server/tragaperras.js"), FileAccess.READ)
	if f == null:
		comprueba("se lee server/tragaperras.js", false)
		return
	var txt := f.get_as_text()
	var i0 := txt.find("const LINEAS = [")
	var i1 := txt.find("];", i0)
	var re := RegEx.new()
	re.compile("\\[(\\d), (\\d), (\\d), (\\d), (\\d)\\]")
	var del_servidor: Array = []
	for m in re.search_all(txt.substr(i0, i1 - i0)):
		del_servidor.append([int(m.get_string(1)), int(m.get_string(2)), int(m.get_string(3)), int(m.get_string(4)), int(m.get_string(5))])
	comprueba("las 20 lineas del cliente son las del servidor", del_servidor.size() == 20 and str(del_servidor) == str(SIM.LINEAS))


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


## Lo que se ve en los rodillos de una maquina parada: [5][3].
func _visto(m: Node3D) -> Array:
	var out: Array = []
	for r in 5:
		var col: Array = []
		for f in 3:
			col.append(str(m.cintas[r][posmod(int(round(float(m.pos[r]))) + 2 - f, m.LARGO_CINTA)]))
		out.append(col)
	return out


func _arranca() -> void:
	await process_frame
	_hangar.monta()
	_metro = Metro.new()
	_hangar.add_child(_metro)
	_metro.monta()
	await _dura(0.5)
	_cantina = _metro.get("_cantina")
	_red = get_root().get_node("NetworkManager")
	var maquinas: Array = _cantina.get("tragaperras")
	comprueba("la cantina tiene 5 tragaperras", maquinas.size() == 5)
	if maquinas.size() < 5:
		quit(1)
		return
	var panel = _cantina.get("traga_panel")
	_cantina.dentro_banco = true
	_cantina._entra()
	comprueba("al entrar se encienden", maquinas.all(func(m): return m.activa))
	var o: Vector3 = _cantina.position
	var m2: Node3D = maquinas[1]
	var delante := Vector3(o.x + m2.position.x, o.y + 0.1, m2.position.z + 1.0)
	comprueba("delante de una: 'E — Jugar a la tragaperras'", _cantina.aviso(delante).contains("tragaperras"), _cantina.aviso(delante))
	var lejos := Vector3(o.x + m2.position.x + 0.7, o.y + 0.1, m2.position.z + 1.0)
	comprueba("  y entre dos no", not _cantina.aviso(lejos).contains("tragaperras"), _cantina.aviso(lejos))
	_red.emit_signal("tragaperras_info", {"maquina": 1, "tabla": {"chatarra": [5, 15, 50], "cristal": [5, 20, 80], "asteroide": [10, 25, 100],
		"planeta": [10, 40, 150], "cometa": [15, 60, 250], "nave": [20, 100, 500], "estrella": [30, 150, 1000], "agujero": [50, 300, 2500]},
		"scatterPaga": [2, 10, 50], "scatterGratis": [10, 15, 25], "gratisMult": 2, "topes": {"min": 1, "max": 50}, "rtp": 95,
		"bote": 12480, "gratis": null, "credits": 5000})
	comprueba("el bote llega a todas las maquinas", maquinas.all(func(m): return m.bote == 12480))
	var dir := OS.get_environment("FOTOS")
	var fotos := dir != "" and DisplayServer.get_name() != "headless"
	if fotos:
		DirAccess.make_dir_recursive_absolute(dir)
	var cm := func(local: Vector3) -> Vector3:
		return _metro.to_global(o + local)
	var arriba: Vector3 = _hangar.global_transform.basis.y
	var cx := (float(maquinas[0].position.x) + float(maquinas[4].position.x)) * 0.5
	var zt: float = maquinas[0].position.z
	_cam.look_at_from_position(cm.call(Vector3(cx - 1.5, 1.9, zt + 5.5)), cm.call(Vector3(cx, 1.3, zt)), arriba)
	await _dura(1.0)
	if fotos:
		await _foto(dir, "01_fila_tragaperras")
	# Tirar: los rodillos giran en el acto.
	panel.abre(m2)
	comprueba("E abre el panel de esa maquina", panel.abierto and panel.maquina == m2)
	panel._elige_apuesta(5)
	panel._elige_lineas(20)
	panel.tirar()
	comprueba("TIRAR echa a girar los rodillos", m2.girando())
	_cam.look_at_from_position(cm.call(m2.position + Vector3(0.15, 1.65, 1.05)), cm.call(m2.position + Vector3(0.0, 1.42, 0.0)), arriba)
	panel.cierra()
	await _dura(0.4)
	if fotos:
		await _foto(dir, "02_rodillos_girando")
	# El resultado: tres estrellas en la linea 1 (la del medio), un comodin, y tres nebulosas.
	var rod := [["nave", "estrella", "chatarra"], ["cristal", "agujero", "nebulosa"], ["planeta", "estrella", "asteroide"],
		["nebulosa", "chatarra", "cometa"], ["cristal", "planeta", "nebulosa"]]
	_red.emit_signal("tragaperras_resultado", {"maquina": 1, "rodillos": rod, "ganadoras": [{"linea": 1, "simbolo": "estrella", "n": 3,
		"premio": 150, "celdas": [1, 1, 1]}], "scatter": {"n": 3, "premio": 200, "gratis": 10, "celdas": [[1, 2], [3, 0], [4, 2]]},
		"premio": 350, "apostado": 100, "neto": 250, "apuesta": 5, "lineas": 20, "enGratis": false,
		"gratis": {"ganadas": 10, "quedan": 10, "total": 10, "mult": 2, "apuesta": 5, "lineas": 20, "ganado": 0},
		"bote": 12481, "boteGanado": 0, "credits": 5250})
	comprueba("  y sigue girando un rato aunque llegue el resultado", m2.girando())
	await _dura(2.6)
	comprueba("los rodillos se paran", not m2.girando())
	comprueba("  exactamente en lo que dijo el servidor", str(_visto(m2)) == str(rod), str(_visto(m2)))
	comprueba("el cartel dice cuanto gana: +250 y las gratis", panel._resultado.visible and panel._resultado_grande.text.contains("+250")
		and panel._resultado_txt.text.contains("Estrella") and panel._resultado_txt.text.contains("10 gratis"),
		panel._resultado_grande.text + " | " + panel._resultado_txt.text.replace("\n", " | "))
	comprueba("  y la sesion: +250 en 1 tirada", panel._resultado_txt.text.contains("+250 CR en 1 tirada"))
	comprueba("la pantalla dice las gratis", m2.rotulo_abajo.contains("GRATIS"), m2.rotulo_abajo)
	await _dura(0.3)
	if fotos:
		await _foto(dir, "03_premio_pantalla")
	# Las gratis se tiran solas con el panel abierto.
	panel.abre(m2)
	await _dura(0.2)
	panel._auto_t = 0.3
	await _dura(0.6)
	comprueba("con gratis pendientes la siguiente se tira sola", m2.girando() and panel._btn_tirar.text.contains("GRATIS"), panel._btn_tirar.text)
	var rod2 := [["chatarra", "cristal", "nave"], ["cometa", "chatarra", "planeta"], ["asteroide", "nave", "cristal"],
		["estrella", "planeta", "chatarra"], ["cristal", "cometa", "asteroide"]]
	_red.emit_signal("tragaperras_resultado", {"maquina": 1, "rodillos": rod2, "ganadoras": [], "scatter": null, "premio": 0, "apostado": 0,
		"neto": 0, "apuesta": 5, "lineas": 20, "enGratis": true,
		"gratis": {"ganadas": 0, "quedan": 9, "total": 10, "mult": 2, "apuesta": 5, "lineas": 20, "ganado": 0}, "bote": 12481, "boteGanado": 0,
		"credits": 5250})
	await _dura(2.4)
	comprueba("la gratis sin premio: ni gana ni pierde, y quedan 9", str(_visto(m2)) == str(rod2) and panel._resultado_txt.text.contains("quedan 9"),
		panel._resultado_grande.text + " | " + panel._resultado_txt.text.replace("\n", " | "))
	# Se acaban las gratis (el servidor dice que no quedan) y una tirada pagada que pierde.
	panel._auto_t = -1.0
	await _dura(0.1)
	if m2.girando():
		_red.emit_signal("tragaperras_resultado", {"maquina": 1, "rodillos": rod2, "ganadoras": [], "scatter": null, "premio": 0, "apostado": 0,
			"neto": 0, "apuesta": 5, "lineas": 20, "enGratis": true,
			"gratis": {"ganadas": 0, "quedan": 0, "total": 10, "mult": 2, "apuesta": 5, "lineas": 20, "ganado": 0}, "bote": 12481,
			"boteGanado": 0, "credits": 5250})
		await _dura(2.4)
	panel._gratis = {}
	panel._elige_apuesta(2)
	panel._elige_lineas(10)
	panel.tirar()
	_red.emit_signal("tragaperras_resultado", {"maquina": 1, "rodillos": rod2, "ganadoras": [], "scatter": null, "premio": 0, "apostado": 20,
		"neto": -20, "apuesta": 2, "lineas": 10, "enGratis": false, "gratis": null, "bote": 12482, "boteGanado": 0, "credits": 5230})
	await _dura(2.4)
	comprueba("tras perder: −20 y la sesion baja", panel._resultado_grande.text.contains("PIERDES") and panel._resultado_grande.text.contains("20")
		and panel._resultado_txt.text.contains("Apostaste 20 CR"), panel._resultado_grande.text + " | " + panel._resultado_txt.text.replace("\n", " | "))
	var tiradas_antes: int = panel.sesion_tiradas
	comprueba("  la sesion cuenta todas las tiradas", panel.sesion_neto == 230, "neto %d en %d" % [panel.sesion_neto, tiradas_antes])
	# El servidor no deja: los rodillos se paran y se dice por que.
	panel.tirar()
	_red.emit_signal("tragaperras_respuesta", {"ok": false, "motivo": "sin_creditos", "credits": 3})
	await _dura(0.1)
	comprueba("si el servidor no deja, se paran y se dice por que", not m2.girando() and panel._msg.text.contains("No te llega"), panel._msg.text)
	# Otro piloto en la maquina 4.
	panel.cierra()
	var m4: Node3D = maquinas[3]
	_red.emit_signal("tragaperras_vista", {"maquina": 3, "rodillos": rod, "premio": 350, "nombre": "Fausta", "bote": 12490, "boteGanado": 0})
	await _dura(0.2)
	var av: String = _cantina.aviso(Vector3(o.x + m4.position.x, o.y + 0.1, m4.position.z + 1.0))
	comprueba("se ve girar la maquina de otro", m4.girando() and av.contains("Fausta"), av)
	panel.abre(m2)
	# La foto del panel abierto.
	_cam.look_at_from_position(cm.call(m2.position + Vector3(0.0, 1.75, 1.3)), cm.call(m2.position + Vector3(0.0, 1.5, 0.0)), arriba)
	panel._mio = {}
	panel._elige_apuesta(5)
	panel._elige_lineas(20)
	panel.tirar()
	_red.emit_signal("tragaperras_resultado", {"maquina": 1, "rodillos": [["nave", "nave", "chatarra"], ["cristal", "nave", "agujero"],
		["planeta", "nave", "asteroide"], ["nave", "chatarra", "cometa"], ["cristal", "planeta", "nebulosa"]],
		"ganadoras": [{"linea": 1, "simbolo": "nave", "n": 3, "premio": 100}, {"linea": 8, "simbolo": "nave", "n": 4, "premio": 500}],
		"scatter": null, "premio": 600, "apostado": 100, "neto": 500, "apuesta": 5, "lineas": 20, "enGratis": false, "gratis": null,
		"bote": 12491, "boteGanado": 0, "credits": 5730})
	await _dura(3.2)
	if fotos:
		await _foto(dir, "04_panel_premio")
	panel._btn_tabla.button_pressed = true
	await _dura(0.3)
	comprueba("la tabla de premios se abre", panel._tabla.visible)
	if fotos:
		await _foto(dir, "05_tabla_premios")
	panel._btn_tabla.button_pressed = false
	panel.cierra()
	if fotos:
		_cam.look_at_from_position(cm.call(Vector3(cx + 2.5, 1.7, zt + 4.2)), cm.call(Vector3(cx - 0.5, 1.2, zt)), arriba)
		await _dura(0.6)
		await _foto(dir, "06_fila_desde_la_barra")
	_cantina.dentro_banco = false
	await _dura(0.2)
	comprueba("al salir se apagan y se cierra el panel", maquinas.all(func(m): return not m.activa) and not panel.abierto)
	print("\n" + ("Todo bien" if fallos == 0 else "%d fallo(s)" % fallos))
	quit(1 if fallos else 0)


func _foto(dir: String, nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))
