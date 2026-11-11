extends SceneTree

# Lo que cuesta en el hilo principal preparar la vegetacion de un planeta
# (PlanetSurface._prepara_arboles: mallas de especies teñidas, MultiMesh,
# impostores), que antes caia entera en el fotograma en que se cruzaban los
# 2600 m de altura al bajar.
#     godot --path client --script tests/coste_preparacion.gd   (con ventana)
# Mide el PEOR fotograma desde que se empieza a preparar hasta que todo esta
# listo, bajando desde 6000 m en 6 s.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const R := 7000.0
const SEED := 3.7
const SEA := 0.30


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_corre.call_deferred()


func _corre() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var cam := Camera3D.new()
	mundo.add_child(cam)
	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.sea_level = SEA
	mundo.add_child(surf)
	surf.setup(R, SEED)
	var mat: ShaderMaterial = surf._material
	mat.set_shader_parameter("planet_radius", R)
	mat.set_shader_parameter("terrain_seed", SEED)
	mat.set_shader_parameter("sea_level", SEA)
	mat.set_shader_parameter("sun_direction", Vector3(0.302, -0.822, 0.483))
	var paleta: Dictionary = load("res://scripts/ShipController.gd").paleta_suelo("terrestrial")
	for k in paleta:
		mat.set_shader_parameter(k, paleta[k])
	var d0 := Vector3(-0.2756, 0.4933, 0.8251).normalized()
	var suelo := PatchTerrain.surface_radius(d0, R, SEED, SEA)
	for _i in range(30):
		await process_frame
	# Con PRECALENTAR=1, como en el juego: se baja con los shaders ya compilados.
	var pre := get_root().get_node_or_null("Precalentado")
	if pre != null and OS.get_environment("PRECALENTAR") == "1":
		while not pre.hecho:
			await process_frame
		print("precalentado: %.0f ms repartidos" % pre.ms_total)
	var peor := 0.0
	var lentos := 0
	var n := 0
	var t0 := Time.get_ticks_msec()
	var u_prev := Time.get_ticks_usec()
	var listo_t := -1.0
	while true:
		var t := float(Time.get_ticks_msec() - t0) / 1000.0
		if t > 9.0:
			break
		var alt := maxf(6000.0 - t * 1000.0, 300.0)
		var pos := d0 * (suelo + alt)
		cam.position = pos
		cam.look_at(d0 * suelo, d0.cross(Vector3.RIGHT).normalized())
		surf.update_for_viewer(pos)
		await process_frame
		var u := Time.get_ticks_usec()
		var ms := float(u - u_prev) / 1000.0
		u_prev = u
		if n > 0:
			peor = maxf(peor, ms)
			if ms > 25.0:
				lentos += 1
				print("  fotograma de %.1f ms a %.0f m" % [ms, alt])
		n += 1
		if listo_t < 0.0 and surf._impostores != null and surf._impostores.listo:
			listo_t = t
	print("peor fotograma %.1f ms, %d de mas de 25 ms, impostores listos a los %.1f s" % [peor, lentos, listo_t])
	print("perfil: ", surf.perfil)
	print("pasos: ", surf.perfil_pasos)
	for l in surf.traza_pasos:
		if l.contains("dentro") or not l.ends_with(" 0.0"):
			print("   ", l)
	quit()
