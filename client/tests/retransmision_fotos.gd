extends SceneTree

# LA TELE DE LA CANTINA, SIN SERVIDOR
#
#     node server/tests/vuelca_circuito.js            (una vez: el circuito de Jita Prime I)
#     FOTOS=<dir> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path client -s res://tests/retransmision_fotos.gd
#
# Monta RetransmisionCarrera con el circuito volcado (tests/datos/circuito_banco.json; CIRCUITO_BANCO=<json>
# para otro) y le da de comer una carrera inventada por el mismo camino que el servidor: s_carrera_evento y
# s_carrera_estado a 5 por segundo (apuestas abiertas, semaforo, carrera con un adelantamiento, meta y
# resultados). Saca la pantalla grande cada pocos segundos y los tres monitores, y comprueba que el circuito
# se monta, que hay suelo, que los pilotos aparecen y que el realizador cambia de plano.

const TELE := preload("res://scripts/RetransmisionCarrera.gd")

var fallos := 0
var _tele: Node
var _red: Node
var _fotos := ""
var _c: Dictionary = {}
var _planos: Dictionary = {}


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
		quit(1))
	_fotos = OS.get_environment("FOTOS")
	if _fotos != "":
		DirAccess.make_dir_recursive_absolute(_fotos)
	_arranca.call_deferred()


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


func _foto(nombre: String, tex: Texture2D) -> void:
	if _fotos == "" or tex == null:
		return
	await process_frame
	await process_frame
	var img := tex.get_image()
	if img:
		img.save_png(_fotos.path_join(nombre + ".png"))


func _arranca() -> void:
	var ruta := OS.get_environment("CIRCUITO_BANCO")
	if ruta == "":
		ruta = "res://tests/datos/circuito_banco.json"
	var d = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	comprueba("hay circuito volcado", d is Dictionary, ruta)
	if not (d is Dictionary):
		quit(1)
		return
	_c = d["circuito"]
	var pl: Dictionary = d["planeta"]
	var pid := str(pl["id"])
	_red = get_root().get_node("NetworkManager")
	_red.planet_cities = {pid: {"circuitos": [_c]}}
	# Lo que ve la pantalla del banco: el programa a toda ventana y los monitores encima, pequeños.
	_tele = TELE.new()
	_tele.planetas_banco = {pid: pl}
	get_root().add_child(_tele)
	var lienzo := CanvasLayer.new()
	get_root().add_child(lienzo)
	var prog := TextureRect.new()
	prog.texture = _tele.textura_programa()
	prog.set_anchors_preset(Control.PRESET_FULL_RECT)
	lienzo.add_child(prog)
	var x := 0.0
	for tex in [_tele.textura_dron(), _tele.textura_bordo(), _tele.textura_mapa()]:
		var m := TextureRect.new()
		m.texture = tex
		m.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		m.size = Vector2(240, 135)
		m.position = Vector2(1280 - 250, 230 + x)
		lienzo.add_child(m)
		x += 145.0
	_tele.al_entrar({"circuitos": [{"id": _c["id"], "nombre": _c["nombre"], "planetId": pid, "planeta": "Jita Prime I"}]})
	_tele.set_activa(true)
	await _carrera()
	print("\n" + ("Todo bien" if fallos == 0 else "%d fallo(s)" % fallos))
	quit(1 if fallos else 0)


func _estado(fase: String, quedan: float, reloj: float, pilotos: Array) -> void:
	_red.emit_signal("carrera_estado", {"type": "s_carrera_estado", "carreraId": "carrera_1", "circuitoId": _c["id"],
		"modo": "carrera", "estado": fase, "quedan": quedan * 1000.0, "reloj": reloj * 1000.0, "vueltas": 2,
		"cuota": 600, "largo": 0, "bolsa": 6200, "pilotos": pilotos})


func _carrera() -> void:
	var pl: Dictionary = _c["plano"]
	var L: float = float(pl["largo"])
	var parrilla: Array = pl["parrilla"]
	var paso: float = float(pl["paso"])
	var pil: Array = []
	var k := 0
	for r in pl["rivales"]:
		pil.append({"id": r["id"], "nombre": r["nombre"], "tipo": 0, "v0": 52.0 + k * 1.3, "d": 0.0, "lat": 0.0})
		k += 1
	pil.append({"id": "jplayer_9", "nombre": "Rayo", "tipo": 1, "v0": 55.5, "d": 0.0, "lat": 0.0})
	for i in pil.size():
		var g: Dictionary = parrilla[mini(i, parrilla.size() - 1)]
		var s := float(g["i"]) * paso
		pil[i]["d"] = (s - L if s > L * 0.5 else s) - (i - parrilla.size() + 1) * 9.0 * float(i >= parrilla.size())
		pil[i]["lat"] = float(g["lat"])
	var cuotas := {}
	for p in pil:
		cuotas[p["id"]] = snappedf(2.0 + randf() * 8.0, 0.1)
	_red.emit_signal("carrera_evento", {"circuitoId": _c["id"], "tipo": "abre", "texto": "Se abre la inscripción", "cuotas": cuotas})
	var filas := func(fase: String, reloj: float) -> Array:
		var orden := pil.duplicate()
		orden.sort_custom(func(a, b): return float(a["d"]) > float(b["d"]))
		var out: Array = []
		for p in pil:
			var vuelta := int(floor(maxf(float(p["d"]), 0.0) / L))
			out.append([p["id"], p["nombre"], p["tipo"], float(p["d"]), float(p["lat"]), float(p.get("v", 0.0)), vuelta,
				orden.find(p) + 1, "corre" if fase == "corriendo" else "parrilla", 0])
		return out
	# Apuestas abiertas: 8 s.
	var t := 0.0
	var sig_foto := 2.5
	var n_foto := 0
	while t < 8.0:
		_estado("inscripcion", 8.0 - t, 0.0, filas.call("inscripcion", 0.0))
		await _dura(0.2)
		t += 0.2
		if t >= sig_foto:
			sig_foto += 3.0
			n_foto += 1
			await _foto("%02d_apuestas" % n_foto, _tele.textura_programa())
			_anota_plano()
	comprueba("el circuito se monta", _tele.circuito_actual() == str(_c["id"]), _tele.circuito_actual())
	_red.emit_signal("carrera_evento", {"circuitoId": _c["id"], "tipo": "salida", "texto": "Pilotos a la parrilla"})
	t = 0.0
	while t < 5.0:
		_estado("salida", 5.0 - t, 0.0, filas.call("salida", 0.0))
		await _dura(0.2)
		t += 0.2
	await _foto("%02d_salida" % (n_foto + 1), _tele.textura_programa())
	_red.emit_signal("carrera_evento", {"circuitoId": _c["id"], "tipo": "verde", "texto": "¡Verde!"})
	# La carrera: 40 s (algo mas de media vuelta); a los 15 s, Rayo mete un acelerón y adelanta.
	t = 0.0
	sig_foto = 2.0
	var vistos_pilotos := 0
	while t < 40.0:
		for p in pil:
			var v := float(p["v0"]) * (0.9 + 0.1 * sin(t * 0.7 + float(p["v0"])))
			if str(p["id"]) == "jplayer_9" and t > 15.0:
				v += 9.0
			p["v"] = v
			p["d"] = float(p["d"]) + v * 0.2
			p["lat"] = lerpf(float(p["lat"]), sin(float(p["d"]) * 0.01 + float(p["v0"])) * 6.0, 0.1)
		_estado("corriendo", 0.0, t, filas.call("corriendo", t))
		await _dura(0.2)
		t += 0.2
		_anota_plano()
		var e: Dictionary = _tele._e
		if not e.is_empty():
			vistos_pilotos = maxi(vistos_pilotos, (e["pilotos"] as Dictionary).size())
		if t >= sig_foto:
			sig_foto += 3.5
			n_foto += 1
			await _foto("%02d_carrera" % (n_foto + 1), _tele.textura_programa())
	comprueba("hay suelo", is_instance_valid(_tele._suelo))
	comprueba("se ven los pilotos (tambien el jugador)", vistos_pilotos == pil.size(), "%d de %d" % [vistos_pilotos, pil.size()])
	comprueba("el realizador cambia de plano", _planos.size() >= 3, ", ".join(_planos.keys()))
	await _foto("monitor_dron", _tele.textura_dron())
	await _foto("monitor_bordo", _tele.textura_bordo())
	await _foto("monitor_mapa", _tele.textura_mapa())
	# Meta y resultados.
	_red.emit_signal("carrera_fin", {"circuitoId": _c["id"], "nombre": _c["nombre"], "modo": "carrera", "bolsa": 6200,
		"resultados": [{"pos": 1, "nombre": "Rayo", "estado": "fin", "tiempo": 101.3, "premio": 3720},
			{"pos": 2, "nombre": "Juno Teske", "estado": "fin", "tiempo": 104.9, "premio": 1550},
			{"pos": 3, "nombre": "Nia Calder", "estado": "fin", "tiempo": 105.2, "premio": 930}]})
	_red.emit_signal("cantina_premio", {"nombre": _c["nombre"], "ganador": "Rayo", "cobran": [{"nombre": "Mirona", "cantidad": 2300}]})
	_tele._sesiones.clear()
	await _dura(1.0)
	await _foto("%02d_resultados" % (n_foto + 2), _tele.textura_programa())
	# Fps del juego con la tele encendida (esta ventana pinta el programa a 30 Hz y tres monitores a 12).
	var t0 := Time.get_ticks_msec()
	var f0 := Engine.get_frames_drawn()
	await _dura(4.0)
	print("    fps con la tele: %.0f" % ((Engine.get_frames_drawn() - f0) / ((Time.get_ticks_msec() - t0) / 1000.0)))


func _anota_plano() -> void:
	var p := str(_tele._plano)
	if p != "":
		_planos[p] = true
