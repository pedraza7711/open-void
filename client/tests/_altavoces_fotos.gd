extends SceneTree

# FOTOS DE LOS ALTAVOCES DE LA RADIO (necesita ventana)
#
#     FOTOS=<dir> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path client -s res://tests/_altavoces_fotos.gd
#
# Monta el hangar y su galeria como galeria_tiendas.gd y saca una foto de
# cada AltavozRadio desde unos metros delante, para ver que no ha quedado
# dentro de una pared ni flotando en medio de nada.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")

var _cam: Camera3D
var _hangar: Node3D


func _initialize() -> void:
	get_root().size = Vector2i(960, 540)
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.02, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.3, 0.32, 0.36)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = e
	mundo.add_child(we)
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	mundo.add_child(holder)
	_hangar = Hangar.new()
	holder.add_child(_hangar)
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.05
	mundo.add_child(_cam)
	_cam.current = true
	_arranca.call_deferred()


func _arranca() -> void:
	await process_frame
	_hangar.monta()
	var metro := Metro.new()
	_hangar.add_child(metro)
	metro.monta()
	for i in 20:
		await process_frame
	var dir := OS.get_environment("FOTOS")
	var n := 0
	var todos: Array = []
	var pila: Array = [_hangar]
	while not pila.is_empty():
		var nodo: Node = pila.pop_back()
		if nodo.get_script() == preload("res://scripts/AltavozRadio.gd"):
			todos.append(nodo)
		pila.append_array(nodo.get_children(true))
	for a in todos:
		var al: Node3D = a
		var frente := al.global_transform.basis.z.normalized()
		var arriba := _hangar.global_transform.basis.y.normalized()
		_cam.look_at_from_position(al.global_position + frente * 7.0 + arriba * 0.5, al.global_position, arriba)
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(dir.path_join("altavoz_%d_%s.png" % [n, al.get_parent().name]))
		print("altavoz ", n, " en ", al.get_parent().name, " ", al.global_position)
		n += 1
	print("TOTAL ", n)
	quit(0)
