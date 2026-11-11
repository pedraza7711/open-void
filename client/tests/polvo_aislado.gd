extends SceneTree

# Polvo de ReaccionesSuelo aislado: fondo negro, una camara a 40 m y el
# emisor de la nave. Cuenta los pixeles que pinta, para saber si cada
# bocanada tiene el tamaño pedido (6-14 m) o sale como una mota.
#   MODO=sin_curva   quita la curva de escala, para descartarla

var _r: Node3D
var _cam: Camera3D
var _n := 0


func _initialize() -> void:
	var vp := get_root()
	vp.size = Vector2i(800, 450)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.3, 0.3, 0.3)
	env.environment = e
	vp.add_child(env)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-50, 30, 0)
	vp.add_child(luz)
	_r = load("res://scripts/ReaccionesSuelo.gd").new()
	vp.add_child(_r)
	_cam = Camera3D.new()
	_cam.fov = 70.0
	vp.add_child(_cam)


func _process(_d: float) -> bool:
	_n += 1
	if _n == 2:
		_cam.look_at_from_position(Vector3(0, 8, 40), Vector3(0, 4, 0), Vector3.UP)
		var p: GPUParticles3D = _r._polvo
		p.global_transform = Transform3D(Basis(), Vector3.ZERO)
		var m := p.process_material as ParticleProcessMaterial
		m.color = Color(1, 1, 1, 0.8)
		if OS.get_environment("MODO") == "sin_curva":
			m.scale_curve = null
		if OS.get_environment("MODO") == "escala1":
			m.scale_min = 1.0
			m.scale_max = 1.0
		p.amount_ratio = 1.0
		p.emitting = true
		print("scale_min=", m.scale_min, " max=", m.scale_max)
	if _n < 240:
		return false
	var img := get_root().get_texture().get_image()
	var claros := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).get_luminance() > 0.08:
				claros += 1
	print("pixeles con polvo: %.1f %%" % (100.0 * claros / float((img.get_width() / 2) * (img.get_height() / 2))))
	img.save_png("user://polvo_aislado_%s.png" % OS.get_environment("MODO"))
	return true
