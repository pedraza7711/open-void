extends SceneTree

# ESTUDIO DE LAS MARAVILLAS (sin servidor ni planeta): el modelo del juego con sus materiales de
# MaravillasPlaneta.gd en un suelo liso, con sol y cielo, para afinar los shaders deprisa.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path client --script tests/maravilla_estudio.gd
#     MODELO=arco_0 (o cristales_1...)  FOTOS=<dir>  NIVEL=0|1|2  NOCHE=1
#
# Saca <modelo>_media.png, <modelo>_cerca.png y <modelo>_tarde.png (o _noche).

const MP := preload("res://scripts/MaravillasPlaneta.gd")

var _dir := ""


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_dir = OS.get_environment("FOTOS")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://maravillas")
	DirAccess.make_dir_recursive_absolute(_dir)
	_arranca.call_deferred()


func _arranca() -> void:
	var mod := OS.get_environment("MODELO")
	if mod == "":
		mod = "arco_0"
	var nivel := int(OS.get_environment("NIVEL")) if OS.get_environment("NIVEL") != "" else 0
	var ficha: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maravillas/%s.json" % mod))
	var tipo := str(ficha["tipo"])
	var raiz := Node3D.new()
	get_root().add_child(raiz)
	# Cielo y sol
	var env := Environment.new()
	var cielo := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	cielo.sky_material = ps
	env.background_mode = Environment.BG_SKY
	env.sky = cielo
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	raiz.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 3000.0
	raiz.add_child(sol)
	# Suelo
	var suelo := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6000, 6000)
	suelo.mesh = pm
	var ms := StandardMaterial3D.new()
	ms.albedo_color = Color(0.55, 0.36, 0.2) if tipo == "arco" else Color(0.12, 0.13, 0.14)
	ms.roughness = 1.0
	suelo.material_override = ms
	raiz.add_child(suelo)
	# La maravilla, con los materiales del juego
	var esc := load("res://assets/maravillas/%s.glb" % mod) as PackedScene
	var inst := esc.instantiate()
	var mallas := {}
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		mallas[String(mi.name)] = (mi as MeshInstance3D).mesh
	inst.free()
	var mv: Node3D = MP.new()
	raiz.add_child(mv)
	var modelo := Node3D.new()
	raiz.add_child(modelo)
	var k := nivel
	var roca: Mesh = mallas.get("roca_%d" % k)
	var col := load("res://assets/maravillas/%s_r%d_color.%s" % [mod, k, "jpg" if k == 0 else "png"]) as Texture2D
	var nor := load("res://assets/maravillas/%s_r%d_normal.png" % [mod, k]) as Texture2D
	var mr := MeshInstance3D.new()
	mr.mesh = roca
	mr.material_override = mv._mat_roca(tipo, col, nor, k)
	modelo.add_child(mr)
	var mc: ShaderMaterial = null
	if mallas.has("cristal_%d" % k):
		mc = ShaderMaterial.new()
		mc.shader = MP.CRISTAL_SHADER
		var cc: Array = ficha.get("color", [0.5, 0.2, 0.95])
		mc.set_shader_parameter("color_cristal", Vector3(float(cc[0]), float(cc[1]), float(cc[2])))
		var mi2 := MeshInstance3D.new()
		mi2.mesh = mallas["cristal_%d" % k]
		mi2.material_override = mc
		modelo.add_child(mi2)
	var A := float(ficha["radio"])
	var H := float(ficha["alto"])
	var c := Vector3(0, H * 0.4, 0)
	var cam := Camera3D.new()
	cam.far = 20000.0
	raiz.add_child(cam)
	var tomas := [["media", Vector3(-0.55, 0.0, 0.85) * maxf(A, H) * 1.5 + Vector3(0, H * 0.35, 0), 50.0, 32.0, 200.0],
		["cerca", Vector3(0.25, 0.0, 1.0) * maxf(A * 0.8, H * 0.9) + Vector3(0, 4, 0), 62.0, 32.0, 200.0]]
	if tipo == "cristales":
		tomas.append(["noche", Vector3(0.7, 0.0, 0.6) * maxf(A, H) * 1.2 + Vector3(0, H * 0.25, 0), 50.0, -20.0, 200.0])
	else:
		tomas.append(["tarde", Vector3(0.9, 0.0, -0.55) * maxf(A, H) * 1.4 + Vector3(0, H * 0.2, 0), 50.0, 6.0, 100.0])
	for t in tomas:
		var alt := deg_to_rad(float(t[3]))
		var rum := deg_to_rad(float(t[4]))
		var hacia := Vector3(cos(alt) * cos(rum), sin(alt), cos(alt) * sin(rum))
		sol.look_at_from_position(Vector3.ZERO, -hacia, Vector3.UP if absf(hacia.y) < 0.99 else Vector3.RIGHT)
		sol.light_energy = 1.0 if alt > 0.0 else 0.05
		env.background_energy_multiplier = 1.0 if alt > 0.0 else 0.05
		if mc:
			mc.set_shader_parameter("nocturno", 1.0 if alt < 0.0 else 0.0)
		cam.fov = float(t[2])
		cam.look_at_from_position(t[1], c, Vector3.UP)
		for i in 30:
			await process_frame
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png("%s/%s_%s.png" % [_dir, mod, t[0]])
	print("ESTUDIO hecho: ", _dir)
	quit(0)
