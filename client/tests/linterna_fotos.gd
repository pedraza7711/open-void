extends SceneTree

# LINTERNA DEL PILOTO (LinternaPiloto.gd): un cuarto a oscuras con unas
# cajas, el piloto a pie de campo abierto (PilotFPSController) y dos fotos,
# apagada y encendida. Comprueba ademas que la L la alterna.
#
#     godot --path client --script res://tests/linterna_fotos.gd
#
# Las fotos van a FOTOS (o user://shots).

const PILOTO := preload("res://scripts/PilotFPSController.gd")
const LINTERNA := preload("res://scripts/LinternaPiloto.gd")

var fallos := 0


func comprueba(n: String, c: bool) -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_arranca.call_deferred()


func _caja(padre: Node3D, pos: Vector3, tam: Vector3, color: Color) -> void:
	var cuerpo := StaticBody3D.new()
	var malla := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	bm.material = mat
	malla.mesh = bm
	cuerpo.add_child(malla)
	var forma := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = tam
	forma.shape = bs
	cuerpo.add_child(forma)
	cuerpo.position = pos
	padre.add_child(cuerpo)


func _foto(nombre: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("FOTOS")
	if dir == "":
		dir = ProjectSettings.globalize_path("user://shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var ruta := dir.path_join("linterna_%s.png" % nombre)
	get_root().get_texture().get_image().save_png(ruta)
	print("  foto ", ruta)


func _arranca() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var amb := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.005, 0.006, 0.01)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.03, 0.035, 0.05)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	amb.environment = env
	mundo.add_child(amb)

	_caja(mundo, Vector3(0, -0.5, 0), Vector3(40, 1, 40), Color(0.35, 0.33, 0.3))
	_caja(mundo, Vector3(0, 3, -12), Vector3(20, 6, 1), Color(0.5, 0.48, 0.45))
	_caja(mundo, Vector3(-2, 0.6, -6), Vector3(1.2, 1.2, 1.2), Color(0.7, 0.3, 0.2))
	_caja(mundo, Vector3(1.8, 0.9, -8), Vector3(1.4, 1.8, 1.4), Color(0.25, 0.45, 0.7))
	_caja(mundo, Vector3(0.3, 0.4, -4), Vector3(0.8, 0.8, 0.8), Color(0.8, 0.75, 0.3))

	var p := PILOTO.new()
	p.usar_mando = true
	mundo.add_child(p)
	p.setup_orientation(Vector3.UP, Vector3(0, 0, 2), Vector3(0, 0, -10))
	p.pitch = -0.12
	p._update_rotations()

	var l = p.linterna
	comprueba("el piloto lleva linterna", l != null)
	comprueba("arranca apagada", not l.encendida())
	await _foto("apagada")

	var ev := InputEventKey.new()
	ev.keycode = KEY_L
	ev.pressed = true
	Input.parse_input_event(ev)
	for i in 3:
		await process_frame
	comprueba("la L la enciende", l.encendida())
	await _foto("encendida")

	p.vista.alterna()
	await _foto("tercera")
	p.vista.alterna()

	# LA DE OTRO JUGADOR: un avatar de pie con el haz que le pinta
	# ShipController (crea_foco + xf_remoto), visto de lado y con la propia
	# apagada.
	l.alterna()
	var otro := Node3D.new()
	mundo.add_child(otro)
	otro.position = Vector3(-3.0, 0.0, -1.0)
	otro.rotation.y = deg_to_rad(-20.0)
	var malla = preload("res://scripts/AvatarPersonaje.gd").new()
	otro.add_child(malla)
	var foco: SpotLight3D = LINTERNA.crea_foco(1.0, false)
	otro.add_child(foco)
	foco.transform = LINTERNA.xf_remoto(1.0, -0.15)
	if malla.has_method("mueve_estimado"):
		malla.mueve_estimado(Vector3.ZERO, 0.1)
	p.setup_orientation(Vector3.UP, Vector3(5.5, 0, 0.5), Vector3(-1.5, 0.8, -4.5))
	p.pitch = -0.1
	p._update_rotations()
	await _foto("otro_jugador")

	print("FALLOS: ", fallos)
	quit(1 if fallos else 0)
