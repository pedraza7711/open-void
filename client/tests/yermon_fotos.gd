extends SceneTree

# EL YERMÓN EN GODOT, AISLADO: materiales, LOD del pelo y animaciones con el render de verdad.
#     godot --path client --script tests/yermon_fotos.gd      (con ventana: hace falta el render)
# Fotos en _fotos_yermon/godot/:
#   cerca_*: uno andando, uno pastando y uno de pelaje de nieve, a 14 m;
#   lod_*: a 60, 160 y 500 m (cambio de pelo);
#   anim_*: tira de fotogramas de cada animación;
#   video/*.png: 4 s del que anda, para ver que el pie no patina con el nodo moviéndose.

const YERMON := preload("res://scripts/Yermon.gd")
const SALIDA := "res://../_fotos_yermon/godot/"

var _cam: Camera3D
var _y: Array = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SALIDA + "video"))
	var mundo := Node3D.new()
	root.add_child(mundo)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var cielo := ProceduralSkyMaterial.new()
	cielo.sky_top_color = Color(0.32, 0.5, 0.78)
	cielo.sky_horizon_color = Color(0.75, 0.8, 0.85)
	cielo.ground_horizon_color = Color(0.55, 0.5, 0.42)
	var sky := Sky.new()
	sky.sky_material = cielo
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.ssao_enabled = true
	env.environment = e
	mundo.add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-38, 35, 0)
	sol.light_energy = 1.4
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 120.0
	mundo.add_child(sol)
	var suelo := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2000, 2000)
	suelo.mesh = pm
	var ms := StandardMaterial3D.new()
	ms.albedo_color = Color(0.42, 0.38, 0.28)
	ms.roughness = 0.95
	suelo.material_override = ms
	mundo.add_child(suelo)
	_cam = Camera3D.new()
	_cam.far = 4000.0
	mundo.add_child(_cam)
	for i in 3:
		var y: Node3D = YERMON.new()
		mundo.add_child(y)
		_y.append(y)
	_y[0].position = Vector3(-7, 0, 0)
	_y[1].position = Vector3(0, 0, 6)
	_y[1].rotation_degrees.y = 140
	_y[2].position = Vector3(7, 0, -2)
	_y[2].rotation_degrees.y = -60
	_corre.call_deferred()


func _foto(nombre: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(SALIDA + nombre + ".png"))


func _mira(desde: Vector3, hacia: Vector3) -> void:
	_cam.global_position = desde
	_cam.look_at(hacia)


func _espera(s: float) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time() if root.get_process_delta_time() > 0 else 0.016


func _corre() -> void:
	root.size = Vector2i(1280, 800)
	await _espera(0.5)
	_y[2].pon_pelaje(Color(2.3, 2.2, 2.25))
	_y[0].anima("caminar", 1.4)
	_y[1].anima("pastar")
	_y[2].anima("reposo_mirar")
	await _espera(1.0)
	_mira(Vector3(9, 4.5, 16), Vector3(0, 1.8, 1))
	await _foto("cerca_tres")
	_mira(Vector3(-13, 2.6, 6), Vector3(-7, 1.9, 0.5))
	await _foto("cerca_uno")
	_mira(Vector3(-2, 2.2, 7), Vector3(-7, 2.0, 0))
	await _foto("cerca_cara")
	for d in [60.0, 160.0, 500.0]:
		_mira(Vector3(d * 0.7, d * 0.18 + 2.0, d * 0.7), Vector3(0, 1.5, 0))
		await _foto("lod_%d" % int(d))
	if OS.get_environment("SOLO_CERCA") == "1":
		quit()
		return
	# tira de cada animación: el yermón 1 solo, de lado
	_y[0].visible = false
	_y[2].visible = false
	var y: Node3D = _y[1]
	y.rotation_degrees.y = 90
	for n in y.ap.get_animation_list():
		var a: Animation = y.ap.get_animation(n)
		y.anima(n, 1.0, 0.0)
		for k in 4:
			y.ap.seek(a.length * k / 4.0, true)
			_mira(Vector3(0, 3.0, 20), Vector3(0, 1.6, 6))
			await _foto("anim_%s_%d" % [n, k])
	# vídeo: el que anda, con el nodo avanzando a 1.4 m/s y la cámara al lado
	_y[1].visible = false
	_y[0].visible = true
	var w: Node3D = _y[0]
	w.rotation_degrees.y = 180   # mira a +Z (su -Z local es el frente)
	w.position = Vector3(0, 0, -6)
	w.anima("caminar", 1.4, 0.0)
	var dt := 1.0 / 30.0
	w.ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for f in 120:
		w.ap.advance(dt)
		w.position.z += 1.4 * dt
		_mira(Vector3(9, 2.5, w.position.z + 2), Vector3(0, 1.4, w.position.z))
		await _foto("video/%04d" % f)
	quit()
