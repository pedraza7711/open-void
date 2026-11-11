extends SubViewportContainer

# VISTA PREVIA 3D DE UNA PIEZA
#
# UN solo visor, con UN solo modelo, girando sobre su eje: el de la fila elegida. No hay
# un visor por fila -con cientos de piezas seria imposible-: las filas usan miniaturas
# (DecoIconos) y este visor solo enseña la pieza que se esta mirando.
#
# Coste: una ventana pequena que se redibuja a 30 fotogramas por segundo, y solo mientras
# esta visible y tiene un modelo. Al esconder el panel o cambiar de pieza no queda nada
# funcionando.

const TAM := 200
const FPS := 30.0
const VUELTA := 0.9        # radianes por segundo

var _vp: SubViewport
var _pivote: Node3D
var _cam: Camera3D
var _modelo: Node3D = null
var _resto := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(TAM, TAM)
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.size = Vector2i(TAM, TAM)
	_vp.transparent_bg = true
	# Fondo transparente: sin FSR ni FXAA de serie (project.godot), que lo dejan opaco.
	_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_vp.scaling_3d_scale = 1.0
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	# Se redibuja a mano, a 30 Hz, solo cuando hace falta.
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.74, 0.80)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	sol.light_energy = 1.6
	_vp.add_child(sol)
	_pivote = Node3D.new()
	_vp.add_child(_pivote)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_cam.make_current()
	visible = false


# Enseña el modelo de esa ruta (res://...glb), o esconde el visor si no hay.
func muestra(ruta: String) -> void:
	_quita()
	if ruta == "" or not ResourceLoader.exists(ruta):
		visible = false
		return
	var ps = load(ruta)
	if not (ps is PackedScene):
		visible = false
		return
	_modelo = (ps as PackedScene).instantiate()
	_pivote.rotation = Vector3.ZERO
	_pivote.add_child(_modelo)
	# El pivote gira sobre el centro de la pieza, no sobre su origen.
	var aabb := _aabb(_modelo, Transform3D.IDENTITY)
	_modelo.position = -aabb.get_center()
	var radio := maxf(aabb.size.length() * 0.5, 0.05)
	var dist := radio / sin(deg_to_rad(_cam.fov * 0.5)) * 1.08
	_cam.look_at_from_position(Vector3(0.0, radio * 0.55, dist), Vector3.ZERO, Vector3.UP)
	_cam.near = maxf(dist - radio * 2.0, 0.01)
	_cam.far = dist + radio * 2.0
	# El frente mira a la camara al empezar.
	_pivote.rotation.y = PI
	visible = true
	_resto = 0.0
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func limpia() -> void:
	_quita()
	visible = false


func _quita() -> void:
	if _modelo != null and is_instance_valid(_modelo):
		_pivote.remove_child(_modelo)
		_modelo.queue_free()
	_modelo = null


func _process(delta: float) -> void:
	if _modelo == null or not is_visible_in_tree():
		return
	_pivote.rotate_y(delta * VUELTA)
	_resto += delta
	if _resto >= 1.0 / FPS:
		_resto = 0.0
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _aabb(n: Node, xf: Transform3D) -> AABB:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	var total := AABB()
	var hay := false
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		total = t * (n as MeshInstance3D).mesh.get_aabb()
		hay = true
	for c in n.get_children():
		var a := _aabb(c, t)
		if a.size != Vector3.ZERO:
			total = a if not hay else total.merge(a)
			hay = true
	return total
