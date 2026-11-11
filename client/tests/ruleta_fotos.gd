extends SceneTree

# LA RULETA DE LA CANTINA, SIN SERVIDOR
#
#     NAVES_SERVIDOR=ws://127.0.0.1:1 FOTOS=<dir> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path client -s res://tests/ruleta_fotos.gd
#
# 1) El paño (RuletaPano): que cada sitio da la apuesta que toca (pleno, caballo, cuadro, transversal,
#    seisena, los del cero, docenas, columnas, suertes).
# 2) La mesa en la cantina (bajo la base zurda de una ciudad), alimentada con s_ruleta inventados por
#    las señales de NetworkManager como los manda el servidor: apuestas con fichas, «no va más» con la
#    bola girando hasta el numero y el resultado; comprueba que la bola acaba en su casilla del cilindro
#    y saca fotos de la mesa, del cilindro y del panel.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")
const PANO := preload("res://scripts/RuletaPano.gd")

var fallos := 0
var _cam: Camera3D
var _hangar: Node3D
var _metro: Node3D
var _cantina: Node3D
var _red: Node


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	create_timer(200.0).timeout.connect(func():
		print("  MAL  el banco no termino")
		quit(1))
	_pano()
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


func _pano() -> void:
	var casos := [
		[Vector2(6.5, 1.5), "pleno", [17]], [Vector2(6.95, 1.5), "caballo", [17, 20]], [Vector2(6.05, 1.5), "caballo", [14, 17]],
		[Vector2(6.5, 1.05), "caballo", [17, 18]], [Vector2(6.5, 1.95), "caballo", [16, 17]], [Vector2(6.95, 1.05), "cuadro", [17, 18, 20, 21]],
		[Vector2(6.5, 2.95), "transversal", [16, 17, 18]], [Vector2(6.95, 2.95), "seisena", [16, 17, 18, 19, 20, 21]],
		[Vector2(1.05, 2.5), "caballo", [0, 1]], [Vector2(1.05, 0.5), "caballo", [0, 3]], [Vector2(1.05, 2.02), "transversal", [0, 1, 2]],
		[Vector2(1.05, 1.02), "transversal", [0, 2, 3]], [Vector2(1.05, 2.98), "cuatro", [0, 1, 2, 3]], [Vector2(0.5, 1.5), "pleno", [0]],
		[Vector2(12.5, 0.5), "pleno", [36]], [Vector2(12.95, 0.5), "pleno", [36]], [Vector2(6.0, 3.4), "docena", [2]],
		[Vector2(13.5, 0.5), "columna", [3]], [Vector2(13.5, 2.5), "columna", [1]], [Vector2(6.0, 4.2), "rojo", []],
		[Vector2(1.5, 4.2), "falta", []], [Vector2(12.5, 4.2), "pasa", []],
	]
	var mal: Array = []
	for c in casos:
		var a := PANO.apuesta_en(c[0])
		if a.is_empty() or str(a["tipo"]) != c[1] or (a["numeros"] as Array).map(func(n): return int(n)) != c[2]:
			mal.append("%s -> %s (quería %s %s)" % [str(c[0]), str(a), c[1], str(c[2])])
	comprueba("cada sitio del paño es la apuesta que toca (%d casos)" % casos.size(), mal.is_empty(), "; ".join(mal))
	# Todos los numeros del paño y del cilindro, una vez.
	var vistos := {}
	for n in 37:
		var a2 := PANO.apuesta_en(PANO.casilla(n).get_center())
		vistos[int(a2["numeros"][0])] = true
	comprueba("el centro de cada casilla es su pleno", vistos.size() == 37)
	comprueba("el cilindro dibujado tiene 37 numeros", PANO.CILINDRO.size() == 37)


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


func _estado(d: Dictionary) -> void:
	var base := {"type": "s_ruleta", "ronda": 3, "historial": [32, 5, 0, 17, 22], "credits": 4210, "puesto": 0,
		"topes": {"min": 10, "dentro": 1000, "fuera": 5000, "ronda": 20000}, "apuestas": []}
	base.merge(d, true)
	_red.emit_signal("ruleta", base)


func _arranca() -> void:
	await process_frame
	_hangar.monta()
	_metro = Metro.new()
	_hangar.add_child(_metro)
	_metro.monta()
	await _dura(0.5)
	_cantina = _metro.get("_cantina")
	_red = get_root().get_node("NetworkManager")
	var mesa: Node3D = _cantina.get("ruleta")
	comprueba("la cantina tiene su mesa de ruleta", mesa != null)
	if mesa == null:
		quit(1)
		return
	_cantina.dentro_banco = true
	_cantina._entra()
	comprueba("al entrar se activa la mesa", mesa.activa)
	var o: Vector3 = _cantina.position
	var junto := Vector3(o.x + mesa.position.x, o.y + 0.1, mesa.position.z - mesa.FONDO * 0.5 - 0.8)
	comprueba("junto a la mesa: 'E — Jugar a la ruleta'", _cantina.aviso(junto).contains("ruleta"), _cantina.aviso(junto))
	var fichas := [
		{"tipo": "pleno", "numeros": [17], "cantidad": 100, "mia": true},
		{"tipo": "caballo", "numeros": [0, 3], "cantidad": 50, "mia": true},
		{"tipo": "cuadro", "numeros": [25, 26, 28, 29], "cantidad": 20, "mia": false, "nombre": "Fausta"},
		{"tipo": "rojo", "numeros": [], "cantidad": 500, "mia": true},
		{"tipo": "docena", "numeros": [3], "cantidad": 300, "mia": false, "nombre": "Fausta"},
		{"tipo": "transversal", "numeros": [10, 11, 12], "cantidad": 25, "mia": false},
		{"tipo": "columna", "numeros": [2], "cantidad": 1500, "mia": true},
	]
	_estado({"fase": "apuestas", "quedan": 21000, "apuestas": fichas, "puesto": 2150})
	var dir := OS.get_environment("FOTOS")
	var fotos := dir != "" and DisplayServer.get_name() != "headless"
	if fotos:
		DirAccess.make_dir_recursive_absolute(dir)
	var cm := func(local: Vector3) -> Vector3:
		return _metro.to_global(o + local)
	var m: Vector3 = mesa.position
	_cam.look_at_from_position(cm.call(m + Vector3(-0.6, 2.3, -2.8)), cm.call(m + Vector3(0.0, 0.9, 0.0)), _hangar.global_transform.basis.y)
	await _dura(1.0)
	if fotos:
		await _foto(dir, "01_mesa_apuestas")
	# No va mas: la bola, hacia el 26.
	_estado({"fase": "girando", "quedan": 9000, "numero": 26, "giro": {"dura": 9000, "pasado": 0}, "apuestas": fichas, "puesto": 2150})
	var rueda: Vector3 = m + Vector3(mesa.X_RUEDA, 0.9, 0.0)
	_cam.look_at_from_position(cm.call(rueda + Vector3(-0.5, 1.0, -0.9)), cm.call(rueda), _hangar.global_transform.basis.y)
	await _dura(3.0)
	if fotos:
		await _foto(dir, "02_bola_girando")
	await _dura(6.5)
	# La bola, en la casilla del 26: el angulo de la bola respecto al plato es el de su sector.
	var bola: Node3D = mesa.get("_bola")
	var k := PANO.CILINDRO.find(26)
	var th := atan2(bola.position.z, bola.position.x)
	var esperado := k * TAU / 37.0 - float(mesa.get("_alfa"))
	var dif := absf(wrapf(th - esperado, -PI, PI))
	comprueba("la bola acaba en la casilla del 26", dif < 0.05 and absf(Vector2(bola.position.x, bola.position.z).length() - mesa.R_CASILLA) < 0.01,
		"desvio %.3f rad" % dif)
	_estado({"fase": "resultado", "quedan": 6000, "numero": 26, "historial": [26, 32, 5, 0, 17, 22], "apuestas": fichas, "puesto": 2150})
	await _dura(0.6)
	if fotos:
		await _foto(dir, "03_resultado_cilindro")
		_cam.look_at_from_position(cm.call(m + Vector3(-0.6, 2.3, -2.8)), cm.call(m + Vector3(0.0, 0.9, 0.0)), _hangar.global_transform.basis.y)
		await _dura(0.5)
		await _foto(dir, "04_resultado_mesa")
	# Lo tuyo de cada giro: gana con el 26 (vecinos: cuadro 25/26/28/29 x2) y pierde en el siguiente.
	_red.emit_signal("ruleta_resultado", {"numero": 26, "color": "negro", "apostado": 2150, "vuelve": 2550, "neto": 400,
		"apuestas": [{"tipo": "pleno", "numeros": [17], "cantidad": 100, "vuelve": 0},
			{"tipo": "rojo", "numeros": [], "cantidad": 500, "vuelve": 0},
			{"tipo": "columna", "numeros": [2], "cantidad": 1500, "vuelve": 0},
			{"tipo": "cuadro", "numeros": [25, 26, 28, 29], "cantidad": 50, "vuelve": 450},
			{"tipo": "pleno", "numeros": [26], "cantidad": 60, "vuelve": 2160}], "credits": 4610})
	await _dura(0.3)
	var pn = mesa.panel
	comprueba("tras ganar se ve cuanto: +400", pn._resultado.visible and pn._resultado_grande.text.contains("+400"), pn._resultado_grande.text)
	comprueba("  y que aciertos", pn._resultado_txt.text.contains("Pleno 26: +2.100") and pn._resultado_txt.text.contains("Cuadro"),
		pn._resultado_txt.text.replace("\n", " | "))
	if fotos:
		_cam.look_at_from_position(cm.call(m + Vector3(-0.6, 2.3, -2.8)), cm.call(m + Vector3(0.0, 0.9, 0.0)), _hangar.global_transform.basis.y)
		await _dura(0.3)
		await _foto(dir, "04b_cartel_gana")
	_red.emit_signal("ruleta_resultado", {"numero": 0, "color": "verde", "apostado": 1000, "vuelve": 250, "neto": -750,
		"apuestas": [{"tipo": "rojo", "numeros": [], "cantidad": 500, "vuelve": 250}, {"tipo": "pleno", "numeros": [7], "cantidad": 500, "vuelve": 0}],
		"credits": 3860})
	await _dura(0.3)
	comprueba("tras perder: −750, la mitad devuelta por la partage y la sesion en −350",
		pn._resultado_grande.text.contains("750") and pn._resultado_txt.text.contains("partage") and pn._resultado_txt.text.contains("−350")
		and pn.sesion_tiradas == 2, pn._resultado_txt.text.replace("\n", " | "))
	if fotos:
		await _foto(dir, "04c_cartel_pierde")
	# El panel.
	_estado({"fase": "apuestas", "quedan": 25000, "historial": [26, 32, 5, 0, 17, 22], "apuestas": fichas, "puesto": 2150})
	mesa.panel.abre()
	await _dura(0.5)
	comprueba("E abre el panel de la ruleta", mesa.panel.abierto)
	if fotos:
		_cam.look_at_from_position(cm.call(m + Vector3(0.0, 1.8, -2.4)), cm.call(m + Vector3(0.6, 1.4, 0.5)), _hangar.global_transform.basis.y)
		await _dura(0.4)
		await _foto(dir, "05_panel")
	mesa.panel.cierra()
	_cantina.dentro_banco = false
	await _dura(0.2)
	comprueba("al salir se desactiva", not mesa.activa)
	print("\n" + ("Todo bien" if fallos == 0 else "%d fallo(s)" % fallos))
	quit(1 if fallos else 0)


func _foto(dir: String, nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))
