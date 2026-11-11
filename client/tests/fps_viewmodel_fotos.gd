extends SceneTree

# COMO SE VE EL FPS (brazos del personaje con su ropa y las armas):
#
#     SALIDA=<carpeta> [ATUENDO=<nombre>] [ARMAS=pistola_ligera,...] [TOMAS=reposo,...] \
#         "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" --script tests/fps_viewmodel_fotos.gd
#
# Sin --headless: son fotos. Una camara en una sala con luz y una pared delante
# (a 0,6 m: el arma no tiene que atravesarla) y el ViewModel colgado de ella.
# Por arma: reposo, apuntando, en mitad del disparo, en mitad de la recarga
# (con la celula en la mano) y corriendo. ATUENDO cambia la ropa: los brazos
# tienen que llevar la del personaje.

const VM := preload("res://scripts/fps/ViewModel.gd")

var _salida := ""
var _cam: Camera3D
var _vm: Node3D
var _piloto: Node


func _initialize() -> void:
	_salida = OS.get_environment("SALIDA")
	if _salida == "":
		_salida = "user://fps"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_salida))
	_arranca.call_deferred()


func _fotogramas(n: int) -> void:
	for i in range(n):
		await process_frame


func _arranca() -> void:
	get_root().size = Vector2i(1600, 900)
	var raiz := Node3D.new()
	get_root().add_child(raiz)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.34, 0.36)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.58)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	raiz.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-40, 30, 0)
	sol.light_energy = 1.6
	sol.shadow_enabled = true
	raiz.add_child(sol)
	var foco := OmniLight3D.new()
	foco.position = Vector3(0.6, 1.2, -0.4)
	foco.omni_range = 4.0
	foco.light_energy = 1.2
	raiz.add_child(foco)
	# Suelo y una pared delante, a 0,6 m
	for d in [[Vector3(0, -1.6, -2), Vector3(8, 0.1, 8)], [Vector3(0, 0, -0.6 - 0.05), Vector3(4, 4, 0.1)]]:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = d[1]
		m.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.46, 0.48)
		m.material_override = mat
		m.position = d[0]
		raiz.add_child(m)
	if OS.get_environment("SIN_PARED") == "1":
		raiz.get_child(raiz.get_child_count() - 1).queue_free()
	_cam = Camera3D.new()
	_cam.fov = 80.0
	_cam.near = 0.05
	raiz.add_child(_cam)
	_cam.current = true
	var src := GDScript.new()
	src.source_code = "extends Node\nvar zoom_fov := 1.0\n"
	src.reload()
	_piloto = Node.new()
	_piloto.set_script(src)
	raiz.add_child(_piloto)
	var red := get_root().get_node_or_null("NetworkManager")
	if red and OS.get_environment("ATUENDO") != "":
		red.atuendo = OS.get_environment("ATUENDO")
		red.look = ""   # el look guardado manda sobre el atuendo
	_vm = VM.new()
	_vm.monta(_cam, 1, _piloto)
	await _fotogramas(20)
	print("atuendo del avatar: ", _vm._avatar.atuendo, " cuerpo ", _vm._avatar.cuerpo, " ropa: ", _vm._ropa.map(func(m): return String(m.name)))
	var armas := OS.get_environment("ARMAS").split(",", false)
	if armas.is_empty():
		armas = PackedStringArray(["pistola_ligera", "blaster", "rifle_pulsos", "rifle_precision"])
	var tomas := OS.get_environment("TOMAS").split(",", false)
	if tomas.is_empty():
		tomas = PackedStringArray(["reposo", "apuntar", "disparo", "recarga", "correr"])
	var informe := PackedStringArray()
	for a in armas:
		_vm.muestra_arma(a)
		await _fotogramas(40)
		for t in tomas:
			_vm.apuntando = false
			match t:
				"reposo":
					await _fotogramas(20)
				"apuntar":
					_vm.apuntando = true
					await _fotogramas(45)
				"disparo":
					_vm.dispara()
					await _fotogramas(2)
				"recarga":
					var d: float = float((_vm.datos.get("armas", {}).get(a, {}) as Dictionary).get("recarga", {}).get("duracion", 1.5))
					_vm.recarga(d)
					# En mitad: con la celula nueva llegando en la mano
					var r: Dictionary = (_vm.datos.get("armas", {}).get(a, {}) as Dictionary).get("recarga", {})
					var t_foto := (float(r.get("nuevo", 0.7)) + float(r.get("entra", 1.0))) * 0.5
					await create_timer(t_foto).timeout
				"correr":
					for i in range(40):
						_vm.movimiento(Vector3(0, 0, -7.0), true, true)
						await process_frame
			var img := get_root().get_texture().get_image()
			img.save_png(_salida.path_join("%s_%s.png" % [a, t]))
			informe.append("%s_%s" % [a, t])
			_vm.movimiento(Vector3.ZERO, true, false)
			await _fotogramas(30)
	print("fotos: ", ", ".join(informe))
	quit()
