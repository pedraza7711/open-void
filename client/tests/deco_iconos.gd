extends SceneTree

# ICONOS DEL CATALOGO DE DECORACION
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/deco_iconos.gd
#
# NECESITA VENTANA. Dibuja cada modelo de server/catalogo_decoracion.json en una
# miniatura transparente de 128x128 y la guarda en assets/decoracion/iconos/<id>.png.
# Se generan UNA vez, fuera del juego, para que las listas de la tienda y de colocar
# enseñen la pieza sin gastar nada en tiempo de ejecucion: una imagen pequena por
# pieza en vez de un modelo 3D dibujandose por cada fila.
#
# Hay que repetirlo cuando cambie un modelo o se anadan piezas nuevas (despues, con
# `godot --headless --import`, para que Godot las importe). Con la variable SOLO=id1,id2
# solo se rehacen esas.

const TAM := 128
const SALIDA := "res://assets/decoracion/iconos"

var _vp: SubViewport
var _cam: Camera3D
var _raiz: Node3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SALIDA))
	_vp = SubViewport.new()
	_vp.size = Vector2i(TAM, TAM)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(_vp)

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
	_raiz = Node3D.new()
	_vp.add_child(_raiz)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_cam.make_current()
	_hace.call_deferred()


func _hace() -> void:
	var f := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../server/catalogo_decoracion.json"), FileAccess.READ)
	var cat: Array = JSON.parse_string(f.get_as_text())["objetos"]
	var solo: PackedStringArray = OS.get_environment("SOLO").split(",", false)
	var hechos := 0
	for e in cat:
		var id := str(e["id"])
		if solo.size() > 0 and not solo.has(id):
			continue
		var ps = load(str(e["modelo"]))
		if ps == null:
			print("  sin modelo: ", id)
			continue
		var m: Node3D = (ps as PackedScene).instantiate()
		# El frente de los modelos mira a -Z: se gira para que de la cara a la camara.
		m.rotation.y = PI
		_raiz.add_child(m)
		await process_frame
		_encuadra(m)
		await process_frame
		await process_frame
		var img := _vp.get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path(SALIDA).path_join(id + ".png"))
		hechos += 1
		_raiz.remove_child(m)
		m.queue_free()
	print("iconos: ", hechos, " en ", ProjectSettings.globalize_path(SALIDA))
	quit(0)


# Pone la camara para que la pieza entera ocupe la miniatura, vista 3/4 desde arriba.
func _encuadra(m: Node3D) -> void:
	var aabb := _aabb(m, Transform3D.IDENTITY)
	var centro := aabb.get_center()
	var radio := maxf(aabb.size.length() * 0.5, 0.05)
	var dir := Vector3(0.75, 0.62, 1.0).normalized()
	var dist := radio / sin(deg_to_rad(_cam.fov * 0.5)) * 1.05
	_cam.look_at_from_position(centro + dir * dist, centro, Vector3.UP)
	_cam.near = maxf(dist - radio * 2.0, 0.01)
	_cam.far = dist + radio * 2.0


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
