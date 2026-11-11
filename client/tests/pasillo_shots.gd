extends SceneTree

# PASILLO DE APROXIMACION, PAPI Y LUCES DEL POZO, sin jugar:
#
#     Godot --path client --script tests/pasillo_shots.gd
#
# Una "ciudad" de mentira (suelo, torres y el nodo Ciudad_* que busca el
# pasillo), una torre falsa que dice "autorizado" y fotos desde la senda,
# por encima, por debajo y sobre el pozo. Tambien comprueba guia().
# Las fotos salen en user://shots/pasillo_*.png

const PASILLO := preload("res://scripts/PasilloAproximacion.gd")


class TorreFalsa extends Node:
	var estado := {"enZona": true, "ciudadId": "c1", "ciudad": "Prueba", "autorizado": true, "espera": false}
	func _ready() -> void:
		add_to_group("torre")
	func habla() -> bool:
		return false


var _cam: Camera3D
var _pasillo: Node
var _torre: TorreFalsa
var _ciudad: Node3D
var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_monta()
	_tanda.call_deferred()


func _monta() -> void:
	var raiz := Node3D.new()
	get_root().add_child(raiz)
	var env := Environment.new()
	var cielo := ProceduralSkyMaterial.new()
	cielo.sky_top_color = Color(0.10, 0.12, 0.25)
	cielo.sky_horizon_color = Color(0.85, 0.45, 0.30)
	cielo.ground_horizon_color = Color(0.3, 0.2, 0.2)
	var sky := Sky.new()
	sky.sky_material = cielo
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	raiz.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-8, -60, 0)
	sol.light_energy = 0.6
	sol.light_color = Color(1.0, 0.6, 0.4)
	raiz.add_child(sol)

	var suelo := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20000, 20000)
	suelo.mesh = pm
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.25, 0.22, 0.18)
	suelo.material_override = sm
	raiz.add_child(suelo)

	_ciudad = Node3D.new()
	_ciudad.name = "Ciudad_Prueba"
	_ciudad.set_meta("ciudad_id", "c1")
	raiz.add_child(_ciudad)
	# La losa y un pozo oscuro en el centro.
	var losa := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 170
	cm.bottom_radius = 170
	cm.height = 2
	losa.mesh = cm
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.4, 0.42, 0.45)
	losa.material_override = lm
	losa.position.y = -1
	_ciudad.add_child(losa)
	var pozo := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 22
	pc.bottom_radius = 22
	pc.height = 0.5
	pozo.mesh = pc
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.02, 0.02, 0.03)
	pozo.material_override = pmat
	pozo.position.y = 0.1
	_ciudad.add_child(pozo)
	# Torres alrededor, con ventanas encendidas a lo bruto.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 90:
		var a := rng.randf() * TAU
		var r := rng.randf_range(220, 900)
		var h := rng.randf_range(60, 540)
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(rng.randf_range(30, 70), h, rng.randf_range(30, 70))
		b.mesh = bm
		var mb := StandardMaterial3D.new()
		mb.albedo_color = Color(0.18, 0.19, 0.22)
		mb.emission_enabled = true
		mb.emission = Color(0.9, 0.7, 0.4) * 0.08
		b.material_override = mb
		b.position = Vector3(cos(a) * r, h * 0.5, sin(a) * r)
		_ciudad.add_child(b)

	_torre = TorreFalsa.new()
	raiz.add_child(_torre)
	_pasillo = PASILLO.new()
	raiz.add_child(_pasillo)

	_cam = Camera3D.new()
	_cam.fov = 70
	_cam.far = 30000
	raiz.add_child(_cam)
	_cam.current = true


func _mira(desde: Vector3, hacia: Vector3) -> void:
	_cam.global_transform = Transform3D.IDENTITY.translated(desde).looking_at(hacia)


func _foto(nombre: String) -> void:
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	var ruta := "user://shots/pasillo_%s.png" % nombre
	get_root().get_texture().get_image().save_png(ruta)
	print("  foto ", ProjectSettings.globalize_path(ruta))


# Un punto de la senda a `d` metros de la puerta (en el plano), mas `dy`.
func _senda(d: float, dy: float = 0.0) -> Vector3:
	return Vector3(0, PASILLO.ALTO_PUERTA + d * tan(deg_to_rad(PASILLO.PENDIENTE)) + dy, d)


func _tanda() -> void:
	await process_frame
	await process_frame
	comprueba("el pasillo esta activo", _pasillo.activo())
	var g: Dictionary = _pasillo.guia(_senda(1500))
	comprueba("en la senda: vertical ~0", absf(float(g.get("vertical", 99))) < 1.0, str(g.get("vertical")))
	comprueba("en la senda: angulo ~ pendiente", absf(float(g.get("angulo", 0)) - PASILLO.PENDIENTE) < 0.5, str(g.get("angulo")))
	g = _pasillo.guia(_senda(1500, 120) + Vector3(80, 0, 0))
	comprueba("alto y a la derecha", float(g["vertical"]) > 100 and float(g["lateral"]) > 70,
		"v=%.0f l=%.0f" % [g["vertical"], g["lateral"]])
	g = _pasillo.guia(Vector3(5, 300, 3))
	comprueba("sobre el pozo: columna", str(g.get("tramo")) == "columna")

	_mira(_senda(500, 0) + Vector3(0, 0, 0), _senda(0))
	await _foto("0_cerca")
	_mira(_senda(3300), _senda(0) * Vector3(1, 0, 1))
	await _foto("1_entrada")
	_mira(_senda(1400), Vector3(0, 0, 0))
	await _foto("2_en_senda")
	_mira(_senda(450), _senda(0) - Vector3(0, 60, 0))
	await _foto("2b_papi_en_senda")
	_mira(_senda(450, -60), _senda(0) - Vector3(0, 60, 0))
	await _foto("3_bajo")
	_mira(_senda(450, 70), _senda(0) - Vector3(0, 60, 0))
	await _foto("4_alto")
	_mira(Vector3(0, 520, 30), Vector3(0, 0, 0))
	await _foto("5_columna")
	_torre.estado["autorizado"] = false
	_torre.estado["espera"] = true
	_mira(Vector3(0, 1100, 1300), Vector3(0, 0, 0))
	await _foto("6_espera")
	_torre.estado["espera"] = false
	await _foto("7_sin_permiso")
	print("FALLOS: ", fallos)
	quit(1 if fallos else 0)
