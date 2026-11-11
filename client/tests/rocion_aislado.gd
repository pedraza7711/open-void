extends SceneTree

# Una rafaga de RompienteCosta aislada: fondo negro, un planeta de mentira
# 21 km por debajo y un rocion delante de la camara. Cuenta pixeles para
# saber si las rafagas llegan a dibujarse.

const SRC_PLANETA := """extends Node3D
var terrain_seed := 19.4
var sea_level := 0.35
var planet_radius := 21000.0
var planet_type := "terrestrial"
"""

var _r: Node3D
var _planeta: Node3D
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
	e.ambient_light_color = Color(0.4, 0.4, 0.4)
	env.environment = e
	vp.add_child(env)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-50, 30, 0)
	vp.add_child(luz)
	var g := GDScript.new()
	g.source_code = SRC_PLANETA
	g.reload()
	_planeta = g.new()
	vp.add_child(_planeta)
	_r = load("res://scripts/RompienteCosta.gd").new()
	vp.add_child(_r)
	_cam = Camera3D.new()
	vp.add_child(_cam)


func _process(_d: float) -> bool:
	_n += 1
	if _n == 2:
		_planeta.global_position = Vector3(0, -21000, 0)
		_cam.look_at_from_position(Vector3(0, 3, 25), Vector3(0, 2, 0), Vector3.UP)
	if _n >= 5 and _n % 20 == 5:
		_r._rocion(Vector3(0, 0, 0), Vector3(0, 0, -1), _planeta)
	if _n < 80:
		return false
	var img := get_root().get_texture().get_image()
	var claros := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).get_luminance() > 0.08:
				claros += 1
	print("pixeles con rocio: %.1f %%  (rociones %d)" % [100.0 * claros / float((img.get_width() / 2) * (img.get_height() / 2)), _r.rociones])
	img.save_png("user://rocion_aislado.png")
	return true
