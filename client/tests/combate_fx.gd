extends SceneTree

# EFECTOS DE COMBATE, SIN SERVIDOR NI PARTIDA
#
#     FOTOS=<carpeta> "E:\godot naves\Godot_v4.7.2-stable_win64.exe" --path client --script tests/combate_fx.gd
#
# Monta un escenario minimo -dos naves de mentira, camara detras de la
# propia, el mismo glow que Main.tscn- y hace pasar por CombateFX y
# CombateHUD todo lo que manda el servidor en un combate: rafagas que pegan
# en el escudo y en el casco, una que falla, un misil que serpentea hasta
# una nave que se aparta, uno que viene a por ti y la explosion de una
# nave. Saca fotos en los momentos que importan y comprueba que no queda
# basura colgando al acabar.
#
# Sin FOTOS, solo comprueba.

var fallos := 0
var _fx: Node3D
var _hud: Control
var _main: Node3D
var _cam: Camera3D
var _yo: Node3D
var _enemigo: Node3D
var _fotos := ""
var _n_foto := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_fotos = OS.get_environment("FOTOS")
	if _fotos != "":
		DirAccess.make_dir_recursive_absolute(_fotos)
	create_timer(60.0).timeout.connect(func():
		print("  MAL  el banco no termino en 60 s")
		quit(1))
	_arranca.call_deferred()


func _arranca() -> void:
	_monta_escena()
	await _espera(0.5)

	print("=== RAFAGA QUE PEGA EN EL ESCUDO ===")
	_fx.rafaga(_yo, _enemigo, 18.0, 60.0, "yo")
	await _espera(0.16)
	comprueba("salen proyectiles", _fx._proyectiles.size() >= 1, str(_fx._proyectiles.size()))
	await _foto("01_rafaga_en_vuelo")
	await _espera(0.2)
	await _foto("02_rafaga_impacto_escudo")
	await _espera(0.6)
	comprueba("los proyectiles que pegan desaparecen", _fx._proyectiles.is_empty(), str(_fx._proyectiles.size()))

	print("=== RAFAGA QUE PEGA EN EL CASCO ===")
	_fx.rafaga(_yo, _enemigo, 18.0, 0.0, "yo")
	await _espera(0.36)
	await _foto("03_impacto_casco")
	await _espera(0.8)

	print("=== EL ENEMIGO FALLA ===")
	_fx.rafaga(_enemigo, _yo, 0.0, 100.0, "enemigo")
	await _espera(0.2)
	await _foto("04_fuego_enemigo_verde")
	await _espera(1.2)
	comprueba("los fallados tambien desaparecen", _fx._proyectiles.is_empty(), str(_fx._proyectiles.size()))

	print("=== MISIL QUE SERPENTEA HASTA UNA NAVE QUE SE APARTA ===")
	# A distancia de combate de verdad: el laser llega a 200, el misil a 900.
	_enemigo.position = Vector3(-60, 20, 350)
	var m := {"x": 0.0, "y": 0.0, "z": 4.0, "vx": 0.0, "vy": 0.0, "vz": 35.0}
	_fx.misil_lanzado({"id": "m1", "attackerId": "yo", "targetId": "enemigo",
		"x": m.x, "y": m.y, "z": m.z, "vx": m.vx, "vy": m.vy, "vz": m.vz, "semilla": 424242})
	comprueba("el misil se da de alta", _fx._misiles.has("m1"))
	var t := 0.0
	var pego := false
	var fotos_misil := [0.8, 1.6, 2.4]
	var vis_x_max := 0.0
	while t < 12.0:
		# Un servidor de mentira con el guiado de server/misiles.js: giro
		# limitado que crece con el tiempo, empuje hasta 150 m/s.
		t += 0.1
		var vel_obj := Vector3(22.0, 4.0, 0.0)
		_enemigo.position += vel_obj * 0.1
		var pos := Vector3(m.x, m.y, m.z)
		var v := Vector3(m.vx, m.vy, m.vz)
		var rapidez := v.length()
		var hacia: Vector3 = _enemigo.position + vel_obj * minf(4.0, _enemigo.position.distance_to(pos) / rapidez) - pos
		var k := minf(1.0, t / 3.0)
		var giro := (1.2 + (9.0 - 1.2) * k * k) * 0.1
		var dir := v.normalized()
		var ang := dir.angle_to(hacia.normalized())
		if ang > 0.0001:
			dir = dir.slerp(hacia.normalized(), minf(1.0, giro / ang))
		v = dir * minf(150.0, rapidez + 5.5)
		m.vx = v.x; m.vy = v.y; m.vz = v.z
		m.x += v.x * 0.1; m.y += v.y * 0.1; m.z += v.z * 0.1
		if Vector3(m.x, m.y, m.z).distance_to(_enemigo.position) < 12.0:
			_fx.misil_impacto({"id": "m1", "attackerId": "yo", "targetId": "enemigo", "damage": 45.0,
				"x": m.x, "y": m.y, "z": m.z, "targetShield": 0.0})
			pego = true
			break
		_fx.misiles_estado([{"id": "m1", "x": m.x, "y": m.y, "z": m.z, "vx": m.vx, "vy": m.vy, "vz": m.vz, "targetId": "enemigo"}])
		# Cinco fotogramas por paso del servidor, como a 50 fps.
		for i in 5:
			await process_frame
			if _fx._misiles.has("m1"):
				var e: Dictionary = _fx._misiles["m1"]
				vis_x_max = maxf(vis_x_max, (e["vis"] - e["base"]).length())
		if not fotos_misil.is_empty() and t >= fotos_misil[0]:
			fotos_misil.pop_front()
			await _foto("05_misil_%.1fs" % t)
	comprueba("el misil llega", pego, "%.1f s" % t)
	comprueba("y serpentea por el camino", vis_x_max > 2.0, "hasta %.1f m del rumbo" % vis_x_max)
	await _espera(0.06)
	await _foto("06_misil_impacto")
	_enemigo.position = Vector3(8, 3, 80)
	await _espera(0.35)
	await _foto("07_misil_impacto_fuego")
	comprueba("al pegar, el misil se va", not _fx._misiles.has("m1"))

	print("=== UN MISIL VIENE A POR TI ===")
	_enemigo.position = Vector3(40, 10, 160)
	_fx.misil_lanzado({"id": "m2", "attackerId": "enemigo", "targetId": "yo",
		"x": 40.0, "y": 10.0, "z": 150.0, "vx": 0.0, "vy": 0.0, "vz": -40.0, "semilla": 999})
	var p2 := Vector3(40, 10, 150)
	for i in 8:
		p2 += Vector3(-4.5, -1.0, -14.0)
		_fx.misiles_estado([{"id": "m2", "x": p2.x, "y": p2.y, "z": p2.z, "vx": -45.0, "vy": -10.0, "vz": -140.0, "targetId": "yo"}])
		await _espera(0.1)
	comprueba("el HUD lo ve venir", _fx.misiles_contra("yo").size() == 1)
	await _foto("08_misil_entrante")
	_fx.misil_impacto({"id": "m2", "attackerId": "enemigo", "targetId": "yo", "damage": 22.0,
		"x": 0.0, "y": 0.0, "z": 0.0, "targetShield": 40.0})
	await _espera(0.1)
	await _foto("09_golpe_recibido")
	await _espera(1.0)

	print("=== OBJETIVO FUERA DE PANTALLA ===")
	_enemigo.position = Vector3(260, 30, -40)
	await _espera(0.3)
	await _foto("10_cheurones_objetivo")

	print("=== UNA NAVE REVIENTA ===")
	_enemigo.position = Vector3(10, 4, 110)
	await _espera(0.2)
	var donde := _enemigo.global_position
	_enemigo.visible = false
	_fx.explosion(donde, 1.6, true)
	for k in [0.05, 0.25, 0.6, 1.3]:
		await _espera(k if k == 0.05 else k - 0.05)
		await _foto("11_explosion_%.2fs" % k)
	comprueba("salen restos volando", _fx._restos.size() >= 8, str(_fx._restos.size()))
	await _espera(5.0)
	comprueba("los restos se acaban yendo", _fx._restos.is_empty(), str(_fx._restos.size()))
	comprueba("la camara vuelve a su sitio", absf(_cam.h_offset) < 0.001 and absf(_cam.v_offset) < 0.001)

	# Todo lo efimero cuelga de CombateFX: al acabar no deben quedar mas
	# que las estelas que aun se apagan (ninguna a estas alturas).
	var colgando := _fx.get_child_count()
	comprueba("no queda basura colgando", colgando <= 2, str(colgando) + " hijos")

	print(("\n%d FALLOS" % fallos) if fallos else "\nTODO BIEN")
	quit(1 if fallos else 0)


func _monta_escena() -> void:
	var raiz := Node3D.new()
	get_root().add_child(raiz)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.012, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.27, 0.32)
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.75
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 0.95
	env.glow_hdr_scale = 2.0
	env.set_glow_level(1, 0.4)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	raiz.add_child(we)

	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 40, 0)
	sol.light_energy = 1.3
	raiz.add_child(sol)

	# Estrellas de fondo, para que el movimiento se lea.
	var estrellas := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var punto := SphereMesh.new()
	punto.radius = 0.8
	punto.height = 1.6
	var mat_e := StandardMaterial3D.new()
	mat_e.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_e.albedo_color = Color(1.4, 1.4, 1.6)
	punto.material = mat_e
	mm.mesh = punto
	mm.instance_count = 600
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 600:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		mm.set_instance_transform(i, Transform3D(Basis(), d * 1800.0))
	estrellas.multimesh = mm
	raiz.add_child(estrellas)

	_main = Node3D.new()
	_main.set_script(_script_main())
	raiz.add_child(_main)
	var contenedor := Node3D.new()
	_main.add_child(contenedor)
	_main.ships_container = contenedor

	_yo = _nave(Color(0.55, 0.6, 0.7))
	contenedor.add_child(_yo)
	_enemigo = _nave(Color(0.85, 0.5, 0.42))
	_enemigo.scale = Vector3.ONE * 2.0
	contenedor.add_child(_enemigo)
	_enemigo.position = Vector3(8, 3, 80)
	_main.active_ships = {"yo": _yo, "enemigo": _enemigo}
	_main.local_ship_node = _yo
	# Sin red: el autoload se conecta solo al servidor del juego si lo hay,
	# y el id que le diera pisaria el "yo" de este banco.
	var red := get_root().get_node("NetworkManager")
	red.set_process(false)
	red.socket.close()
	red.local_player_id = "yo"

	_cam = Camera3D.new()
	_cam.fov = 70
	raiz.add_child(_cam)
	_cam.position = Vector3(-3, 5, -18)
	_cam.look_at(Vector3(4, 2, 80))
	_cam.current = true

	_fx = load("res://scripts/CombateFX.gd").new()
	_fx.main = _main
	raiz.add_child(_fx)
	var capa := CanvasLayer.new()
	raiz.add_child(capa)
	_hud = load("res://scripts/CombateHUD.gd").new()
	_hud.fx = _fx
	capa.add_child(_hud)
	_fx.hud = _hud
	_hud.objetivo = _enemigo
	_hud.misiles = 4
	_hud.misiles_max = 6
	_hud.recarga = 0.4


## Una nave de mentira: casco en cuña, dos cañones y dos toberas. La proa
## mira a +Z.
func _nave(color: Color) -> Node3D:
	var n := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.6
	mat.roughness = 0.4
	var casco := MeshInstance3D.new()
	var prisma := PrismMesh.new()
	prisma.size = Vector3(6.0, 7.0, 1.4)
	casco.mesh = prisma
	casco.material_override = mat
	casco.rotation_degrees = Vector3(90, 0, 0)
	n.add_child(casco)
	for lado in [-1.0, 1.0]:
		var ala := MeshInstance3D.new()
		var caja := BoxMesh.new()
		caja.size = Vector3(4.0, 0.3, 2.0)
		ala.mesh = caja
		ala.material_override = mat
		ala.position = Vector3(lado * 3.5, 0, -1.5)
		n.add_child(ala)
	return n


func _script_main() -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends Node3D\nvar active_ships := {}\nvar ships_container: Node3D\nvar local_ship_node: Node3D\n"
	s.reload()
	return s


func _espera(s: float) -> void:
	await create_timer(s).timeout


func _foto(nombre: String) -> void:
	if _fotos == "":
		return
	await RenderingServer.frame_post_draw
	_n_foto += 1
	var img := get_root().get_texture().get_image()
	img.save_png(_fotos.path_join(nombre + ".png"))
