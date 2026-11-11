extends SceneTree

# LO QUE SE PEGA AL CRISTAL (cristal_cabina.gdshader), sin jugar:
#
#     Godot --path client --script tests/cristal_efectos.gd
#
# Monta la Freelancer sobre un suelo con cielo y sol, una "nave" de mentira
# con lo que SalpicaduraAgua le pide (es_freelancer, nomad_root,
# is_in_atmosphere) y fotografia desde el asiento y desde fuera cada
# efecto: gotas, escarcha, polvo, esporas y destello del sol.
# Las fotos salen en user://shots/cristal_*.png

const SALPICADURA := preload("res://scripts/SalpicaduraAgua.gd")


class NaveFalsa extends Node3D:
	var es_freelancer := true
	var nomad_root: Node3D = null
	var is_in_atmosphere := true
	var _en_cabina := true
	var salpicadura: Node3D = null
	var altitude := 420
	var arriba_servidor := Vector3.UP


class MainFalso extends Node3D:
	var active_ships := {}


class TorreFalsa extends Node:
	var estado := {"enZona": true, "ciudad": "Jita Prime Alfa", "autorizado": true}
	func _ready() -> void:
		add_to_group("torre")
	func habla() -> bool:
		return false


var _nave: NaveFalsa
var _salpica: Node3D
var _cam: Camera3D
var _sol: DirectionalLight3D
var _velo: MeshInstance3D = null


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_monta()
	_tanda.call_deferred()


func _monta() -> void:
	var main := MainFalso.new()
	main.name = "Main"
	get_root().add_child(main)

	var env := Environment.new()
	var cielo := ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = cielo
	# CLARO=1: cielo casi blanco, como entre nubes (para ver si el HUD se lee).
	if OS.get_environment("CLARO") != "":
		cielo.sky_top_color = Color(0.85, 0.88, 0.9)
		cielo.sky_horizon_color = Color(0.95, 0.95, 0.95)
		cielo.sky_energy_multiplier = 1.0
		# Un velo de "nubes" lejano con la prioridad de las del planeta
		# (render_priority 1, ShipController): si el cristal se pinta antes,
		# el velo tapa el HUD.
		var velo := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(3000, 1200)
		velo.mesh = qm
		var vm := StandardMaterial3D.new()
		vm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		vm.albedo_color = Color(0.9, 0.92, 0.95, 0.85)
		vm.cull_mode = BaseMaterial3D.CULL_DISABLED
		vm.render_priority = 1
		velo.material_override = vm
		velo.position = Vector3(0, 300, 700)
		_velo = velo
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	main.add_child(we)
	if _velo != null:
		main.add_child(_velo)

	_sol = DirectionalLight3D.new()
	_sol.name = "StarLight"
	_sol.shadow_enabled = true
	main.add_child(_sol)

	var suelo := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	suelo.mesh = pm
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.32, 0.36, 0.22)
	suelo.material_override = sm
	suelo.position.y = -40.0
	main.add_child(suelo)
	# Unos bloques en el horizonte, para que se vea la lente de las gotas.
	for i in 14:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(30, 40 + 25 * (i % 4), 30)
		b.mesh = bm
		var mb := StandardMaterial3D.new()
		mb.albedo_color = Color.from_hsv(float(i) / 14.0, 0.5, 0.8)
		b.material_override = mb
		b.position = Vector3(-300 + i * 45, -20, 260 + (i % 3) * 40)
		main.add_child(b)

	_nave = NaveFalsa.new()
	main.add_child(_nave)
	var inst := (load("res://assets/naves/freelancer_max.glb") as PackedScene).instantiate() as Node3D
	inst.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)),
		Vector3(0.0, -3.0, 0.0))
	_nave.add_child(inst)
	_nave.nomad_root = inst

	_salpica = SALPICADURA.new()
	_nave.add_child(_salpica)
	_nave.salpicadura = _salpica
	main.active_ships["yo"] = _nave
	get_root().get_node("NetworkManager").local_player_id = "yo"
	if OS.get_environment("HUD") != "":
		main.add_child(TorreFalsa.new())
		main.add_child(load("res://scripts/HudCristal.gd").new())

	_cam = Camera3D.new()
	_cam.fov = 75.0
	_cam.near = 0.05
	main.add_child(_cam)
	_cam.current = true


func _asiento(pitch: float = -6.0, yaw: float = 0.0) -> void:
	# Mirando al morro (+Z de la nave).
	_cam.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(pitch), PI + deg_to_rad(yaw), 0.0)),
		Vector3(0.0, 0.9, 13.75))


func _fuera() -> void:
	_cam.global_transform = Transform3D.IDENTITY.translated(Vector3(9.0, 4.5, 26.0)).looking_at(Vector3(0, 1.5, 15.5))


func _estado(mojado: float, escarcha: float, polvo: float, esporas: float, destello: float = 0.0) -> void:
	_salpica.set_salpicadura(mojado, Vector3.UP, true, true)
	_salpica._escarcha = escarcha
	_salpica._obj_escarcha = escarcha
	_salpica._polvo = polvo
	_salpica._obj_polvo = polvo
	_salpica._esporas = esporas
	_salpica._obj_esporas = esporas
	_salpica.set_destello(destello, _sol.global_transform.basis.z)


func _foto(nombre: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	var ruta := "user://shots/cristal_%s.png" % nombre
	get_root().get_texture().get_image().save_png(ruta)
	print("  foto ", ProjectSettings.globalize_path(ruta))


func _tanda() -> void:
	# Sol alto a la espalda-izquierda para las tomas normales.
	_sol.rotation_degrees = Vector3(-50, 150, 0)
	await process_frame
	_asiento()
	_estado(0.0, 0.0, 0.0, 0.0)
	await _foto("0_limpio")
	if OS.get_environment("HUD") != "":
		# Morro algo arriba y alabeado, para que el horizonte se vea girado.
		_nave.rotation_degrees = Vector3(-6, 0, 12)
		_asiento()
		_cam.global_transform = _nave.global_transform * Transform3D(Basis.from_euler(Vector3(deg_to_rad(-10), PI, 0)), Vector3(0, 0.9, 13.75))
		await _foto("8_hud")
		_estado(0.0, 0.5, 0.3, 0.0)
		await _foto("8_hud_sucio")
		_estado(0.0, 0.0, 0.0, 0.0)
		_salpica.set_plasma(1.0)
		await _foto("9_plasma")
		quit()
		return
	print("  cristal encontrado: ", _salpica.tiene_cristal())
	_estado(1.0, 0.0, 0.0, 0.0)
	await _foto("1_gotas")
	_estado(0.0, 1.0, 0.0, 0.0)
	await _foto("2_escarcha")
	_estado(0.0, 0.0, 1.0, 0.0)
	await _foto("3_polvo")
	_estado(0.0, 0.0, 0.0, 1.0)
	await _foto("4_esporas")
	# Sol de cara, bajo: destello y polvo a contraluz.
	_sol.rotation_degrees = Vector3(-14, 0, 0)
	_asiento(-2.0, 0.0)
	_estado(0.0, 0.0, 0.6, 0.0, 1.0)
	await _foto("5_destello_polvo")
	_sol.rotation_degrees = Vector3(-50, 150, 0)
	_asiento(-4.0, 40.0)
	_estado(0.6, 0.6, 0.0, 0.0)
	await _foto("6_lateral_mixto")
	# Escarcha fina: tiene que ir pegada a los marcos, no en mitad del panel.
	_estado(0.0, 0.25, 0.0, 0.0)
	await _foto("6b_lateral_escarcha_fina")
	_fuera()
	_estado(0.8, 0.7, 0.4, 0.0)
	await _foto("7_desde_fuera")
	quit()
