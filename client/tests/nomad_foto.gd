extends SceneTree

# Foto de la nave TAL COMO LA MONTA EL JUEGO, con la luz de Main.tscn.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/nomad_foto.gd
#
# Sin --headless: hace falta ventana para que el render devuelva pixeles.
#
# El banco nomad_en_juego.gd dice que el modelo esta montado y que el tren
# obedece; eso no dice nada de si se VE bien. La escala, la orientacion
# respecto a la camara de persecucion y como responde la pintura a la luz
# del juego -que no es la del estudio de Blender- solo se juzgan mirando.

const SALIDA := "E:/naves mmo/blender/"

var _cam: Camera3D
var _nave: Node3D
var _paso := 0
var _mundo: Node3D


func _initialize() -> void:
	var vp := get_root()
	vp.size = Vector2i(1400, 800)

	var mundo := Node3D.new()
	vp.add_child(mundo)

	# Luz calcada de Main.tscn: la nave se juzga con la luz que tendra.
	var sol := DirectionalLight3D.new()
	sol.light_color = Color(1.0, 0.96, 0.89)
	sol.light_energy = 2.6
	sol.light_specular = 1.2
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-35.0, 28.0, 0.0)

	var relleno := DirectionalLight3D.new()
	relleno.light_color = Color(0.34, 0.40, 0.52)
	relleno.light_energy = 0.30
	mundo.add_child(relleno)
	relleno.rotation_degrees = Vector3(45.0, 210.0, 0.0)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.014, 0.022)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.22, 0.235, 0.27)
	e.ambient_light_energy = 0.24
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	env.environment = e
	mundo.add_child(env)

	_mundo = mundo

	_cam = Camera3D.new()
	mundo.add_child(_cam)
	# Detras, arriba y a un lado: aproximadamente donde vive la camara de
	# persecucion, para ver lo que se ve jugando.
	# look_at() exige estar dentro del arbol, y en _initialize todavia no
	# lo esta: la version con look_at dejaba la camara mirando al vacio.
	_cam.look_at_from_position(Vector3(6.2, 3.4, -9.0), Vector3(0, 0, 0.4), Vector3.UP)
	_cam.fov = 55.0


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		# La nave se crea AQUI y no en _initialize: alli los nodos aun no
		# estan dentro del arbol, los @onready siguen a null y setup() no
		# monta nada. La primera version de este banco fotografio por eso
		# la nave vieja de primitivas y parecia que el modelo no entraba.
		_nave = (load("res://scenes/Ship.tscn") as PackedScene).instantiate()
		_mundo.add_child(_nave)
		_nave.setup("p1", "Piloto", true, {"entityType": "ship", "isNPC": false})
		return false
	# Un par de fotogramas de margen: la primera imagen sale antes de que
	# el motor haya terminado de subir mallas y materiales a la GPU.
	if _paso == 4:
		_guarda("nomad_juego_recogido.png")
		var ap: AnimationPlayer = _nave.tren_animador
		if ap:
			var clip: Animation = ap.get_animation(_nave._anim_tren)
			ap.play(_nave._anim_tren)
			ap.seek(clip.length, true)
			ap.pause()
	elif _paso == 7:
		_guarda("nomad_juego_tren.png")
		# Y de frente, para ver la cabina y la simetria.
		_cam.position = Vector3(0.0, 1.6, 11.0)
		_cam.look_at(Vector3(0, 0.1, 0), Vector3.UP)
	elif _paso == 10:
		_guarda("nomad_juego_frente.png")
		quit(0)
	return false


func _guarda(nombre: String) -> void:
	var img := get_root().get_texture().get_image()
	img.save_png(SALIDA + nombre)
	print("  guardada ", nombre)
