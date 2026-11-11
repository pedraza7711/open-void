extends SceneTree

# Estudio de arboles: un bosquecillo con los de un glb a la izquierda y otro
# a la derecha, a la luz de la tarde, para comparar (los de Rei y los propios
# de blender/arboles_propios.py). Con ventana:
#     godot --path client --script tests/arboles_estudio.gd
# Fotos en SALIDA (o user://arboles_estudio). COPA=r,g,b: color de bosque.

const VegMallas = preload("res://scripts/VegetacionMallas.gd")
const A := "res://assets/vegetacion/arboles_estilizados.glb"
const B := "res://assets/vegetacion/arboles_propios.glb"
const HOJAS_A := "res://assets/vegetacion/hojas_estilizadas.png"
const HOJAS_B := "res://assets/vegetacion/hojas_propias.png"

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D hojas : source_color, filter_linear_mipmap;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	if (UV.x >= 0.0) {
		if (texture(hojas, UV).r < 0.5) { discard; }
		if (!FRONT_FACING) { NORMAL = -NORMAL; }
	}
}
"""


func _initialize() -> void:
	_corre.call_deferred()


func _mallas(ruta: String) -> Dictionary:
	var out := {}
	var raiz := (load(ruta) as PackedScene).instantiate()
	var pila: Array = [raiz]
	while not pila.is_empty():
		var n: Node = pila.pop_back()
		pila.append_array(n.get_children())
		if n is MeshInstance3D and not String(n.name).ends_with("_sombra"):
			out[String(n.name)] = (n as MeshInstance3D).mesh
	raiz.free()
	return out


func _bosque(raiz: Node3D, ruta: String, hojas: String, x0: float, copa: Color) -> void:
	var mallas := _mallas(ruta)
	var nombres := mallas.keys()
	nombres.sort()
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADER
	mat.set_shader_parameter("hojas", load(hojas))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var hechas := {}
	for i in range(140):
		var n: String = nombres[rng.randi() % nombres.size()]
		if n.contains("_comarca_"):
			continue
		if not hechas.has(n):
			var m := VegMallas.malla_estilizada(mallas[n], copa)
			m.surface_set_material(0, mat)
			hechas[n] = m
		var mi := MeshInstance3D.new()
		mi.mesh = hechas[n]
		var alto := rng.randf_range(1.2, 2.2) if n.contains("_arbusto_") else rng.randf_range(8.0, 14.0)
		mi.scale = Vector3.ONE * alto
		mi.rotation.y = rng.randf() * TAU
		mi.position = Vector3(x0 + rng.randf_range(-28, 28), 0, rng.randf_range(-10, -70))
		raiz.add_child(mi)


func _corre() -> void:
	var raiz := Node3D.new()
	root.add_child(raiz)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	raiz.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-35, 140, 0)
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 200.0
	raiz.add_child(sol)
	var suelo := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	var ms := StandardMaterial3D.new()
	ms.albedo_color = Color(0.32, 0.4, 0.18)
	pm.material = ms
	suelo.mesh = pm
	raiz.add_child(suelo)
	var c := OS.get_environment("COPA").split(",")
	var copa := Color(0.24, 0.42, 0.13) if c.size() < 3 else Color(float(c[0]), float(c[1]), float(c[2]))
	_bosque(raiz, A, HOJAS_A, -32.0, copa)
	_bosque(raiz, B, HOJAS_B, 32.0, copa)
	var cam := Camera3D.new()
	raiz.add_child(cam)
	cam.current = true
	cam.fov = 70
	var salida := OS.get_environment("SALIDA")
	if salida == "":
		salida = ProjectSettings.globalize_path("user://arboles_estudio")
	DirAccess.make_dir_recursive_absolute(salida)
	for toma in [["pie", Vector3(0, 1.8, 18), Vector3(0, 5, -40)],
			["alto", Vector3(0, 45, 40), Vector3(0, 0, -40)],
			["cerca_a", Vector3(-32, 3, 0), Vector3(-32, 6, -30)],
			["cerca_b", Vector3(32, 3, 0), Vector3(32, 6, -30)]]:
		cam.position = toma[1]
		cam.look_at(toma[2])
		for k in range(8):
			await process_frame
		root.get_viewport().get_texture().get_image().save_png(salida + "/" + toma[0] + ".png")
	print("fotos en ", salida)
	quit()
