extends SceneTree

# LA CANTINA DE LAS CARRERAS, SIN SERVIDOR
#
#     node server/tests/vuelca_circuito.js            (una vez: el circuito de Jita Prime I)
#     NAVES_SERVIDOR=ws://127.0.0.1:1 FOTOS=<dir> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path client -s res://tests/cantina_fotos.gd
#
# Monta el hangar y su subte bajo una base zurda (como en una ciudad), comprueba que la cantina esta
# bajo la galeria con sus dos ascensores y sus zonas (bajar, subir, maquinas, barra), enciende la tele
# con el circuito volcado y una carrera inventada (por las señales de NetworkManager, como el servidor) y
# saca fotos de la sala: la entrada, la pantalla grande, la barra con los monitores, las maquinas y el
# panel de apuestas. Mide los fps con la tele encendida.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")

var fallos := 0
var _cam: Camera3D
var _hangar: Node3D
var _metro: Node3D
var _cantina: Node3D
var _red: Node
var _c: Dictionary = {}
var _corre := false


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el banco no termino en 240 s")
		quit(1))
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
	_cam.fov = 75.0
	_cam.near = 0.05
	_cam.far = 2000.0
	mundo.add_child(_cam)
	_cam.current = true
	_arranca.call_deferred()


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


func _arranca() -> void:
	await process_frame
	_hangar.monta()
	_metro = Metro.new()
	_hangar.add_child(_metro)
	_metro.monta()
	await _dura(0.5)
	_cantina = _metro.get("_cantina")
	comprueba("el metro monta la cantina", _cantina != null)
	if _cantina == null:
		quit(1)
		return
	_zonas()
	# La tele: el circuito volcado y una carrera inventada.
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://tests/datos/circuito_banco.json"))
	_c = d["circuito"]
	var pid := str(d["planeta"]["id"])
	_red = get_root().get_node("NetworkManager")
	_red.planet_cities = {pid: {"circuitos": [_c]}}
	_cantina.dentro_banco = true
	_cantina._entra()
	var tele = _cantina.get("_tele")
	comprueba("al entrar se enciende la tele", tele != null and tele.activa)
	tele.planetas_banco = {pid: d["planeta"]}
	tele.al_entrar({"circuitos": [{"id": _c["id"], "nombre": _c["nombre"], "planetId": pid, "planeta": "Jita Prime I"}]})
	_corre = true
	_carrera()
	await _dura(4.0)
	var mats: Array = _cantina.get("_mats_pantalla")
	comprueba("las pantallas tienen imagen", mats.size() == 4 and mats.all(func(m): return (m[0] as StandardMaterial3D).albedo_texture != null))
	var tablon: Label3D = _cantina.get("_tablon")
	comprueba("el tablon tiene las cuotas", tablon != null and tablon.text.contains("x"), tablon.text.replace("\n", " | ").substr(0, 90) if tablon else "")
	if OS.get_environment("FOTOS") != "" and DisplayServer.get_name() != "headless":
		await _fotos(OS.get_environment("FOTOS"))
	_cantina.dentro_banco = false
	await _dura(0.2)
	comprueba("al salir se apaga la tele", not tele.activa)
	_corre = false
	print("\n" + ("Todo bien" if fallos == 0 else "%d fallo(s)" % fallos))
	quit(1 if fallos else 0)


func _zonas() -> void:
	var gx: float = Metro.GX_GALERIA
	var ca: Vector3 = Metro.CANT_ALTO
	var cb: Vector3 = Metro.CANT_BAJO
	comprueba("alcoba de la galeria", _metro.zona(Vector3(ca.x, ca.y + 0.1, ca.z - 1.2)) == "alcoba_cant_alto")
	comprueba("delante de su puerta", _metro.zona(Vector3(ca.x, ca.y + 0.1, ca.z - 4.0)) == "puerta_cant_alto")
	comprueba("alcoba de la cantina", _metro.zona(Vector3(cb.x, cb.y + 0.1, cb.z - 1.2)) == "alcoba_cant_bajo")
	comprueba("la sala", _metro.zona(Vector3(gx, Metro.Y_CANTINA + 0.1, 22.0)) == "cantina")
	comprueba("la galeria sigue siendo galeria", _metro.zona(Vector3(gx, Metro.Y_ANDEN + 0.1, 22.0)) == "anden")
	var o: Vector3 = _cantina.position
	var maq := Vector3(o.x + _cantina.X_MAQUINA + 1.2, o.y + 0.1, _cantina.MAQUINAS[1])
	comprueba("junto a una maquina", _cantina.aviso(maq).contains("apuestas"), _cantina.aviso(maq))
	var barra := Vector3(o.x + _cantina.X_BARRA - 1.2, o.y + 0.1, 22.0)
	comprueba("junto a la barra", _cantina.aviso(barra).contains("barra"), _cantina.aviso(barra))


func _carrera() -> void:
	var pl: Dictionary = _c["plano"]
	var L: float = float(pl["largo"])
	var pil: Array = []
	var k := 0
	for r in pl["rivales"]:
		var g: Dictionary = pl["parrilla"][k]
		var s := float(g["i"]) * float(pl["paso"])
		pil.append({"id": r["id"], "nombre": r["nombre"], "v0": 50.0 + k * 1.5, "d": s - L if s > L * 0.5 else s, "lat": float(g["lat"])})
		k += 1
	var cuotas := {}
	for p in pil:
		cuotas[p["id"]] = 2.0 + pil.find(p) * 1.7
	_red.emit_signal("carrera_evento", {"circuitoId": _c["id"], "tipo": "abre", "texto": "abre", "cuotas": cuotas})
	var t := 0.0
	while _corre:
		var fase := "inscripcion" if t < 6.0 else ("salida" if t < 9.0 else "corriendo")
		if fase == "corriendo":
			for p in pil:
				p["v"] = float(p["v0"]) * (0.9 + 0.1 * sin(t + float(p["v0"])))
				p["d"] = float(p["d"]) + float(p["v"]) * 0.2
		var orden := pil.duplicate()
		orden.sort_custom(func(a, b): return float(a["d"]) > float(b["d"]))
		var filas: Array = []
		for p in pil:
			filas.append([p["id"], p["nombre"], 0, p["d"], p["lat"], p.get("v", 0.0), 0, orden.find(p) + 1, "corre", 0])
		_red.emit_signal("carrera_estado", {"circuitoId": _c["id"], "modo": "carrera", "estado": fase,
			"quedan": maxf(0.0, (6.0 - t if fase == "inscripcion" else 9.0 - t)) * 1000.0, "reloj": maxf(0.0, t - 9.0) * 1000.0,
			"vueltas": 2, "bolsa": 4600, "pilotos": filas})
		await _dura(0.2)
		t += 0.2


func _fotos(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var ca: Vector3 = Metro.CANT_ALTO
	var cb: Vector3 = Metro.CANT_BAJO
	var gx: float = Metro.GX_GALERIA
	var y := Metro.Y_CANTINA
	# Arriba: el ascensor nuevo en la esquina del fondo de la galeria.
	_mira(Vector3(ca.x + 6.0, Metro.Y_ANDEN + 1.7, ca.z - 9.0), Vector3(ca.x, Metro.Y_ANDEN + 1.6, ca.z - 1.0))
	await _dura(0.4)
	await _foto(dir, "00_galeria_ascensor")
	# Abajo, recien salido del ascensor: la sala con la pantalla al fondo (apuestas abiertas).
	_mira(Vector3(cb.x, y + 1.7, cb.z - 3.2), Vector3(gx, y + 2.6, 10.0))
	await _dura(1.0)
	await _foto(dir, "01_entrada")
	# La pantalla grande, de frente desde los sofas.
	_mira(Vector3(gx, y + 1.6, 19.0), Vector3(gx, y + 3.2, 10.0))
	await _dura(3.5)
	await _foto(dir, "02_pantalla_salida")
	await _dura(5.0)
	await _foto(dir, "03_pantalla_carrera")
	# La barra con los monitores.
	_mira(Vector3(gx + 2.0, y + 1.7, 21.0), Vector3(gx + 10.5, y + 3.0, 22.0))
	await _dura(1.0)
	await _foto(dir, "04_barra_monitores")
	# Las maquinas y el tablon.
	_mira(Vector3(gx - 6.0, y + 1.8, 20.0), Vector3(gx - 14.0, y + 2.6, 20.0))
	await _dura(0.6)
	await _foto(dir, "05_maquinas_tablon")
	# Vista general desde la esquina de la barra.
	_mira(Vector3(gx + 12.5, y + 4.5, 32.5), Vector3(gx - 4.0, y + 1.0, 16.0))
	await _dura(0.6)
	await _foto(dir, "06_general")
	var t0 := Time.get_ticks_usec()
	var n := 0
	while Time.get_ticks_usec() - t0 < 3e6:
		await process_frame
		n += 1
	var fps := n / ((Time.get_ticks_usec() - t0) / 1e6)
	comprueba("fps en la cantina con la tele (60 es el tope de la vsync)", fps >= 50.0, "%.0f" % fps)
	# El panel de la maquina.
	_cantina._abre_panel()
	await _dura(0.8)
	await _foto(dir, "07_panel_apuestas")
	_cantina._cierra_panel()


func _mira(ojo: Vector3, al: Vector3) -> void:
	_cam.look_at_from_position(_metro.to_global(ojo), _metro.to_global(al), _hangar.global_transform.basis.y)


func _foto(dir: String, nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))
