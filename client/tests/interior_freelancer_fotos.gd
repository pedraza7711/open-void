extends SceneTree

# Fotos del interior de la Freelancer, desde la camara que ve el jugador
# (la espejo de HangarInterior), entrando por el camino real del juego:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/interior_freelancer_fotos.gd
#
# Salen en user://freelancer:
#   30_bodega        recien entrado por la rampa, mirando al morro
#   30b/30c          la puerta del mamparo de la bodega, por los dos lados
#   30d_compartimentos  el frigorifico y el de contencion, al fondo
#   31_tripulacion   literas, cocina y mesa
#   32_pasillo       el pasillo con la puerta de la cabina abierta
#   32b_puerta_cabina  la puerta de la cabina, abierta al cargar (NaveInterior "puertas")
#   33_cabina        los dos asientos y la cupula
#   34_taquilla      la taquilla del capitan abierta
#   35_tercera       en tercera persona (P), en la bodega

var fallos := 0
var _hangar: Node3D
var _piloto: CharacterBody3D
var _interior: Node3D


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	get_root().size = Vector2i(1280, 720)
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.light_energy = 2.0
	sol.shadow_enabled = true
	mundo.add_child(sol)
	sol.rotation_degrees = Vector3(-50, 30, 0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.65, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.48, 0.55)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	mundo.add_child(we)

	var guion := GDScript.new()
	guion.source_code = """
extends Node3D
var ship_model: String = "scout"
var is_landed: bool = true
var taking_off: bool = false
var guardada: bool = false
var arriba_servidor: Vector3 = Vector3.UP
"""
	guion.reload()
	var nave := Node3D.new()
	nave.set_script(guion)
	mundo.add_child(nave)
	nave.global_position = Vector3(0, 3, 0)
	await process_frame

	# Sin servidor: la distribucion de las bodegas, del archivo (para que la
	# bodega dibuje sus compartimentos).
	var red = get_root().get_node("NetworkManager")
	red.bodegas = JSON.parse_string(FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://").path_join("../server/bodegas.json")))
	_hangar = load("res://scripts/HangarInterior.gd").new()
	_hangar.setup("Prueba", nave, null, true)
	mundo.add_child(_hangar)
	await process_frame
	await process_frame
	if not _hangar._dentro_de_nave:
		_hangar._entra_a_nave(nave)
		await process_frame
	_interior = _hangar._nave_interior
	_piloto = _hangar.fps_pilot
	_piloto.usar_mando = true
	for i in 30:
		await process_frame

	await _foto_en("30_bodega", Vector3(1.5, 0.1, 0.0), Vector3(10.0, 1.2, 0.0))
	await _foto_en("30d_compartimentos", Vector3(6.5, 0.1, 0.0), Vector3(12.3, 1.2, 0.0))
	await _foto_en("30b_puerta_bodega", Vector3(9.5, 0.1, 0.4), Vector3(13.7, 2.9, 0.0))
	await _foto_en("30c_puerta_desde_tripulacion", Vector3(17.5, 0.1, 0.0), Vector3(13.7, 2.6, 0.0))
	await _foto_en("31_tripulacion", Vector3(14.6, 0.1, 1.2), Vector3(19.0, 0.8, -1.5))
	await _foto_en("31b_escalon_pasillo", Vector3(17.8, 0.1, 0.6), Vector3(21.5, 0.5, 0.0))
	await _foto_en("32c_escalon_cabina", Vector3(23.6, 0.9, 0.3), Vector3(26.4, 0.9, 0.0))
	await _foto_en("32a_puerta_cerrada", Vector3(20.0, 0.1, 0.0), Vector3(26.5, 1.9, 0.0))
	await _foto_en("32_pasillo", Vector3(22.5, 0.9, 0.0), Vector3(30.0, 1.9, 0.0))
	await _foto_en("32b_puerta_cabina", Vector3(24.8, 0.9, 0.3), Vector3(30.0, 2.0, 0.0))
	await _foto_en("33_cabina", Vector3(28.6, 1.1, 0.0), Vector3(34.0, 1.8, 0.0))
	# La taquilla del capitan, abierta.
	var c: Dictionary = _hangar._compartimentos[0]
	await _foto_en("_", c["donde"] + Vector3(0, 0.1, 0), c["donde"] + Vector3(0, 1.4, -1.5), false)
	_hangar._busca_compartimento()
	_hangar._on_pilot_interact()
	for i in 200:
		await process_frame
	await _foto_en("34_taquilla", c["donde"] + Vector3(-1.0, 0.1, 0.9), c["donde"] + Vector3(0.4, 1.4, -1.2))
	# Tercera persona, en la bodega.
	_piloto.vista.alterna()
	await _foto_en("35_tercera", Vector3(4.0, 0.1, 0.0), Vector3(10.0, 1.2, 0.0))
	quit(0)


# Planta al piloto en `donde` (coordenadas del interior) mirando a `mira`, y
# saca la foto desde la camara que ve el jugador.
func _foto_en(nombre: String, donde: Vector3, mira: Vector3, guardar := true) -> void:
	_piloto.velocity = Vector3.ZERO
	_piloto.setup_orientation(_interior.global_transform.basis.y, _interior.to_global(donde),
		_interior.to_global(Vector3(mira.x, donde.y, mira.z)))
	var al_ojo: Vector3 = _interior.to_global(mira) - _piloto.camera.global_position
	_piloto.pitch = asin(clampf(al_ojo.normalized().dot(_interior.global_transform.basis.y), -1.0, 1.0))
	_piloto._update_rotations()
	for i in 20:
		await process_frame
	_hangar._copia_camara()
	await RenderingServer.frame_post_draw
	if guardar:
		get_root().get_texture().get_image().save_png("user://freelancer/%s.png" % nombre)
		print("foto ", nombre)
