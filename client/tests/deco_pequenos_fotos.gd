extends SceneTree

# HOJAS DE CONTACTO DE LAS PIEZAS PEQUENAS
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/deco_pequenos_fotos.gd
#
# NECESITA VENTANA. Pone las piezas de las categorias pequenas en cuadricula, cada una
# con su etiqueta, y hace una toma por hoja en SALIDA (o user://deco). Sirve para juzgar
# a ojo lo que un banco de medidas no ve: si se reconoce lo que es, si algo sale hueco o
# torcido, si los colores dicen lo que deben.

const CATEGORIAS := ["vajilla", "escritorio", "adornos_pequenos", "juegos_pequenos",
	"tecnologia_pequena", "herramientas_pequenas", "plantas", "iluminacion"]
const COLUMNAS := 6
const FILAS := 4
const PASO := 0.42

var _cam: Camera3D
var _hojas: Array = []
var _n := 0
var _espera := 0
var _dir := ""
var _raiz: Node3D


func _initialize() -> void:
	_dir = OS.get_environment("SALIDA")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://deco")
	DirAccess.make_dir_recursive_absolute(_dir)
	get_root().size = Vector2i(1800, 1000)

	var f := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../server/catalogo_decoracion.json"), FileAccess.READ)
	var cat: Array = JSON.parse_string(f.get_as_text())["objetos"]
	var piezas: Array = []
	for e in cat:
		if CATEGORIAS.has(str(e["categoria"])) and float(e["ancho"]) < 0.45 and float(e["alto"]) < 0.45 and int(cat.find(e)) >= 150:
			piezas.append(e)
	var por_hoja := COLUMNAS * FILAS
	var i := 0
	while i < piezas.size():
		_hojas.append(piezas.slice(i, i + por_hoja))
		i += por_hoja
	print("piezas: ", piezas.size(), " en ", _hojas.size(), " hojas")

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.20, 0.23, 0.28)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.72)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	get_root().add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-50.0, 25.0, 0.0)
	sol.light_energy = 2.0
	sol.shadow_enabled = true
	get_root().add_child(sol)

	_raiz = Node3D.new()
	get_root().add_child(_raiz)
	_cam = Camera3D.new()
	_cam.fov = 38.0
	_cam.far = 50.0
	get_root().add_child(_cam)
	_cam.make_current()


func _monta(hoja: Array) -> void:
	for h in _raiz.get_children():
		h.queue_free()
	# Mesa de exposicion: una losa clara donde se ve la silueta de cada cosa.
	var suelo := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(COLUMNAS * PASO + 0.4, 0.02, FILAS * PASO + 0.4)
	suelo.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.70, 0.66)
	suelo.material_override = mat
	suelo.position = Vector3(0, -0.01, 0)
	_raiz.add_child(suelo)
	for k in range(hoja.size()):
		var e: Dictionary = hoja[k]
		var col := k % COLUMNAS
		var fila := k / COLUMNAS
		var x := (col - (COLUMNAS - 1) / 2.0) * PASO
		var z := (fila - (FILAS - 1) / 2.0) * PASO
		var ps = load(str(e["modelo"]))
		if ps != null:
			var m: Node3D = (ps as PackedScene).instantiate()
			m.position = Vector3(x, 0.0, z)
			# El frente de los modelos mira a -Z: se giran para que den la cara a la camara.
			m.rotation.y = PI
			_raiz.add_child(m)
		var et := Label3D.new()
		et.text = str(e["nombre"])
		et.font_size = 36
		et.pixel_size = 0.0011
		et.outline_size = 10
		et.modulate = Color(1, 1, 0.85)
		et.position = Vector3(x, 0.0015, z + PASO * 0.42)
		et.rotation_degrees = Vector3(-90, 0, 0)
		_raiz.add_child(et)
	_cam.look_at_from_position(Vector3(0.0, 1.55, 1.85), Vector3(0.0, 0.0, 0.05), Vector3.UP)


func _process(_d: float) -> bool:
	_espera += 1
	if _n >= _hojas.size():
		print("hojas en ", _dir)
		quit(0)
		return true
	if _espera == 2:
		_monta(_hojas[_n])
	elif _espera == 14:
		get_root().get_texture().get_image().save_png(_dir.path_join("pequenos_%02d.png" % (_n + 1)))
		print("  hoja ", _n + 1)
		_n += 1
		_espera = 0
	return false
