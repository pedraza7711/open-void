extends SceneTree

# LA DECORACION DE LA BAHIA DEL HANGAR (NECESITA VENTANA para las fotos):
#
#     FOTOS=<dir> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         -s res://tests/hangar_decoracion.gd
#
# Monta el hangar bajo una base ZURDA, como en una ciudad, y comprueba lo que promete
# HangarDecoracion.gd: que todo lo que pone esta dentro de la bahia y fuera de la plataforma, del pozo
# y de los pasos (terminal, ascensor del subte); luego saca fotos a la altura de los ojos.

const Hangar = preload("res://scripts/HangarCiudad.gd")

var fallos := 0
var _cam: Camera3D
var _hangar: Node3D


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	create_timer(120.0).timeout.connect(func():
		print("  MAL  el banco no termino en 120 s")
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
	_hangar.actualiza(true, 100.0)          # la plataforma abajo, en la bahia
	await _dura(0.5)
	var deco: Node3D = _hangar.get("_decoracion")
	if deco != null:
		_datos(deco)
	var dir := OS.get_environment("FOTOS")
	if dir != "" and DisplayServer.get_name() != "headless":
		await _fotos(dir)
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _datos(deco: Node3D) -> void:
	var cajas: Array = deco.huellas()
	comprueba("hay decoracion", cajas.size() > 15, str(cajas.size()))
	var mal: Array = []
	for c in cajas:
		var r: Rect2 = c[0]
		var n: String = c[1]
		# Dentro de la bahia (31 x 31), fuera del pozo y la plataforma (radio 7,6), del terminal y de la
		# alcoba del subte (pared este, z 6,7).
		if r.position.x < -15.5 or r.end.x > 15.5 or r.position.y < -15.5 or r.end.y > 15.5:
			mal.append(n + " fuera")
		var cerca := Vector2(clampf(0.0, r.position.x, r.end.x), clampf(0.0, r.position.y, r.end.y))
		if cerca.length() < 7.6:
			mal.append(n + " en la plataforma")
		if r.intersects(Rect2(3.9, 8.8, 3.6, 4.4)):
			mal.append(n + " en el terminal")
		if r.intersects(Rect2(8.0, 2.8, 7.5, 7.8)):
			mal.append(n + " en el paso al subte")
	comprueba("todo dentro de la bahia y sin tapar pasos", mal.is_empty(), str(mal.slice(0, 8)))


func _fotos(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var y := 0.95 + 1.7
	var tomas := [
		["01_esquina_no", Vector3(-10.5, y, -8.5), Vector3(0.0, 2.0, 0.0)],
		["02_esquina_se", Vector3(10.0, y, 9.0), Vector3(-2.0, 2.0, -2.0)],
		["03_pared_oeste", Vector3(0.0, y, 9.0), Vector3(-15.5, 3.0, 9.0)],
		["04_pared_norte", Vector3(-4.0, y, 0.0), Vector3(-2.0, 6.0, -15.5)],
		["05_terminal", Vector3(5.7, y, 8.2), Vector3(5.7, 1.8, 11.6)],
		["06_pared_sur", Vector3(-5.0, y, 4.0), Vector3(-5.0, 3.0, 15.5)],
		["07_arriba", Vector3(-10.0, y, 10.0), Vector3(2.0, 12.0, -4.0)],
		["08_pared_este", Vector3(-4.0, y, -4.0), Vector3(15.5, 3.0, -8.0)],
	]
	for t in tomas:
		_cam.look_at_from_position(_hangar.to_global(t[1]), _hangar.to_global(t[2]), _hangar.global_transform.basis.y)
		await _dura(0.4)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(dir.path_join(str(t[0]) + ".png"))
