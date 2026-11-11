extends SceneTree

# COMO SE VEN LAS BASES DEL DESIERTO, sin planeta ni servidor:
#
#     cd "E:/naves mmo/server" && node -e "const B=require('./bases.js');const o=[];for(let s=1;s<=8;s++)o.push(B.genera(s*7919+3,{arquetipo:B.LISTA_ARQUETIPOS[(s-1)%4]}));require('fs').writeFileSync('../client/tests/_bases_banco.json',JSON.stringify(o))"
#     SALIDA=<carpeta> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/base_desierto_fotos.gd
#
# Sin --headless: es una foto. Monta cada plano de tests/_bases_banco.json
# con BaseDesierto.monta_plano sobre un llano de arena, con sol de tarde y
# cielo de desierto, y lo fotografia: vista de pajaro, a ras de suelo desde
# fuera del muro (lo que ve el francotirador) y desde el patio. Mide de paso
# cuanto tarda en montarse cada base.
#
# SOLO=<n> fotografia solo la base n (0..7). TOMAS=pajaro,lejos,... elige tomas.

const BASE := preload("res://scripts/BaseDesierto.gd")

var _paso := 0
var _salida := ""
var _planos: Array = []
var _cola: Array = []   # [indice, toma]
var _actual := -1
var _nodo: Node3D
var _cam: Camera3D
var _espera := 0
var _informe: PackedStringArray = []


func _process(_delta: float) -> bool:
	_paso += 1
	if _paso == 1:
		_monta()
		return false
	if _espera > 0:
		_espera -= 1
		return false
	if _cola.is_empty():
		_informe.append("fin")
		var f := FileAccess.open(_salida.path_join("informe.txt"), FileAccess.WRITE)
		f.store_string("\n".join(_informe))
		print("\n".join(_informe))
		return true
	# Captura la toma preparada en la vuelta anterior
	if _paso > 3 and has_meta("pendiente"):
		var nombre: String = get_meta("pendiente")
		var img := get_root().get_texture().get_image()
		img.save_png(_salida.path_join(nombre + ".png"))
		remove_meta("pendiente")
	var t: Array = _cola.pop_front()
	_prepara(int(t[0]), str(t[1]))
	set_meta("pendiente", "base%d_%s" % [int(t[0]), str(t[1])])
	_espera = 30
	if _cola.is_empty():
		_cola.append([-1, "fin"])
	return false


func _monta() -> void:
	_salida = OS.get_environment("SALIDA")
	if _salida == "":
		_salida = "user://bases"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_salida))
	get_root().size = Vector2i(1600, 900)
	var f := FileAccess.open("res://tests/_bases_banco.json", FileAccess.READ)
	_planos = JSON.parse_string(f.get_as_text())
	var raiz := Node3D.new()
	get_root().add_child(raiz)
	# Cielo de desierto y sol bajo
	var env := Environment.new()
	var cielo := ProceduralSkyMaterial.new()
	cielo.sky_top_color = Color(0.42, 0.55, 0.72)
	cielo.sky_horizon_color = Color(0.86, 0.72, 0.58)
	cielo.ground_horizon_color = Color(0.7, 0.55, 0.42)
	cielo.ground_bottom_color = Color(0.45, 0.33, 0.24)
	var sky := Sky.new()
	sky.sky_material = cielo
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.7, 0.55)
	env.fog_density = 0.0009
	env.ssao_enabled = true
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	raiz.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-32, -40, 0)
	sol.light_energy = 2.2
	sol.light_color = Color(1.0, 0.9, 0.78)
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 900.0
	raiz.add_child(sol)
	# Llano de arena
	var suelo := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6000, 6000)
	suelo.mesh = pm
	var ms := StandardMaterial3D.new()
	ms.albedo_color = Color(0.62, 0.44, 0.29)
	ms.roughness = 1.0
	suelo.material_override = ms
	suelo.position.y = -0.05
	raiz.add_child(suelo)
	_cam = Camera3D.new()
	_cam.far = 20000.0
	_cam.fov = 60.0
	raiz.add_child(_cam)
	_cam.current = true
	var solo := OS.get_environment("SOLO")
	var tomas := OS.get_environment("TOMAS").split(",", false)
	if tomas.is_empty():
		tomas = PackedStringArray(["pajaro", "lejos", "francotirador", "patio", "compuerta"])
	for i in range(_planos.size()):
		if solo != "" and str(i) != solo:
			continue
		for t in tomas:
			_cola.append([i, t])
	set_meta("raiz", raiz)


func _prepara(i: int, toma: String) -> void:
	if i < 0:
		return
	if i != _actual:
		if _nodo:
			_nodo.queue_free()
		var t0 := Time.get_ticks_usec()
		_nodo = BASE.monta_plano(_planos[i])
		(get_meta("raiz") as Node3D).add_child(_nodo)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		_actual = i
		var p: Dictionary = _planos[i]
		_informe.append("base %d %s %s: %d piezas, montada en %.1f ms" % [i, p.get("arquetipo", ""), p.get("faccion", ""),
			(p.get("piezas", []) as Array).size(), ms])
	var p: Dictionary = _planos[i]
	var muro: Dictionary = p.get("muro", {})
	var mx := float(muro.get("mx", 80))
	var mz := float(muro.get("mz", 80))
	var pu: Dictionary = p.get("puerta", {})
	var puerta := Vector3(float(pu.get("x", 0)), 0, float(pu.get("z", 0)))
	match toma:
		"pajaro":
			_cam.position = Vector3(mx * 1.7, maxf(mx, mz) * 1.25, mz * 1.9)
			_cam.look_at(Vector3(0, 8, 0))
		"lejos":
			_cam.position = Vector3(-mx * 3.2, 60, -mz * 2.6)
			_cam.look_at(Vector3(0, 20, 0))
		"francotirador":
			_cam.position = Vector3(mx + 160, 4, -mz * 0.3)
			_cam.look_at(Vector3(0, 6, 0))
			_cam.fov = 22.0
		"patio":
			_cam.position = puerta + Vector3(18, 1.7, 26)
			_cam.look_at(Vector3(0, 12, 0))
		"compuerta":
			var lado := int(pu.get("lado", 0))
			var dir: Vector3 = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][lado]
			_cam.position = puerta + dir * 14.0 + Vector3(0, 2.2, 0)
			_cam.look_at(puerta + Vector3(0, 2.5, 0))
	if toma != "francotirador":
		_cam.fov = 60.0
