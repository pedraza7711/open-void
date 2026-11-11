extends SceneTree

# CIELO DE CADA SECTOR: la nebulosa de fondo (nebula_sky.gdshader) con la
# paleta que le da PaletaSector.gd a varios sistemas de ejemplo. Dos tomas
# por sistema (hacia el sol y de espaldas) juntadas en una hoja rotulada.
#
#   "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#     --script tests/cielo_sectores.gd
#
# Salen en user://cielo_sectores (hoja.png y una por toma). Necesita ventana.
# El entorno y la luz son los de Main.tscn.

const Paleta = preload("res://scripts/PaletaSector.gd")

const ANCHO := 640
const ALTO := 360

# [rotulo, planetas [tipo, perfil, radio]]
const SECTORES := [
	["Jita (templado + cañon)", [["terrestrial", {}, 7000], ["canyon", {}, 7000]]],
	["Aura (volcanico)", [["volcanic", {}, 7000]]],
	["helado", [["terrestrial", {"familia": "helado"}, 14000]]],
	["arido + gas joviano", [["terrestrial", {"familia": "arido"}, 7000], ["gas", {"familia": "gaseoso", "variante": "joviano"}, 21000]]],
	["exotico + templado", [["terrestrial", {"familia": "exotico"}, 21000], ["terrestrial", {"familia": "templado"}, 7000]]],
	["neptuniano + helado", [["gas", {"familia": "gaseoso", "variante": "neptuniano"}, 14000], ["terrestrial", {"familia": "helado"}, 7000]]],
	["toxico + volcanico", [["gas", {"familia": "gaseoso", "variante": "toxico"}, 14000], ["volcanic", {"familia": "volcanico"}, 7000]]],
	["saturnino + canon", [["gas", {"familia": "gaseoso", "variante": "saturnino"}, 21000], ["canyon", {"familia": "canon"}, 7000]]],
]

var _out := "user://cielo_sectores"
var _mat: ShaderMaterial
var _env: Environment
var _cam: Camera3D
var _star: DirectionalLight3D
var _i := 0
var _toma := 0
var _espera := 0
var _fotos: Array = []   # [rotulo, Image]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	get_root().size = Vector2i(ANCHO * 2, ALTO * 2)

	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	var we_main := main.get_node("WorldEnvironment") as WorldEnvironment
	var env: Environment = we_main.environment.duplicate(true)
	var luz_main := main.get_node("StarLight") as DirectionalLight3D
	var luz_t := luz_main.transform
	var luz_c := luz_main.light_color
	var luz_e := luz_main.light_energy
	main.free()

	_mat = env.sky.sky_material as ShaderMaterial
	_env = env
	var world := Node3D.new()
	get_root().add_child(world)
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	_star = DirectionalLight3D.new()
	_star.transform = luz_t
	_star.light_color = luz_c
	_star.light_energy = luz_e
	world.add_child(_star)
	_cam = Camera3D.new()
	_cam.fov = 70.0
	world.add_child(_cam)
	_cam.make_current()
	_monta()


func _monta() -> void:
	var s: Array = SECTORES[_i]
	var pls: Array = []
	var k := 0
	for p in s[1]:
		pls.append({"tipo": p[0], "perfil": p[1], "radio": float(p[2]), "pos": Vector3(k * 9000, -6800, 4000 + k * 3000)})
		k += 1
	var pal := Paleta.calcula(pls)
	Paleta.aplica(_mat, pal, _env)
	# PARAM=nombre=valor,...: fuerza uniforms del cielo para aislar efectos.
	for par in OS.get_environment("PARAM").split(",", false):
		var kv := par.split("=")
		_mat.set_shader_parameter(kv[0], float(kv[1]))
	print("[cielo] %s -> %s / %s" % [s[0], pal["clave"], pal["secundaria"]])
	_apunta()


func _apunta() -> void:
	# Toma 0: hacia el sol, algo desviada para no taparlo con el centro.
	# Toma 1: de espaldas al sol.
	var sol := _star.transform.basis.z.normalized()
	var mira := sol.rotated(Vector3.UP, 0.35) if _toma == 0 else -sol.rotated(Vector3.UP, 0.6)
	var arriba := Vector3.UP if absf(mira.y) < 0.95 else Vector3.FORWARD
	_cam.transform = Transform3D(Basis.looking_at(mira, arriba), Vector3.ZERO)
	_espera = 12


func _process(_d: float) -> bool:
	if _espera > 0:
		_espera -= 1
		return false
	if _i >= SECTORES.size():
		_hoja()
		return true
	var img := get_root().get_texture().get_image()
	img.resize(ANCHO, ALTO, Image.INTERPOLATE_LANCZOS)
	img.save_png("%s/%02d_%d.png" % [_out, _i, _toma])
	_fotos.append([SECTORES[_i][0], img])
	_toma += 1
	if _toma > 1:
		_toma = 0
		_i += 1
		if _i < SECTORES.size():
			_monta()
		else:
			_espera = 1
		return false
	_apunta()
	return false


func _hoja() -> void:
	var filas := int(ceil(_fotos.size() / 2.0))
	var hoja := Image.create(ANCHO * 2, ALTO * filas, false, Image.FORMAT_RGBA8)
	for n in _fotos.size():
		var img: Image = _fotos[n][1]
		img.convert(Image.FORMAT_RGBA8)
		hoja.blit_rect(img, Rect2i(0, 0, ANCHO, ALTO), Vector2i((n % 2) * ANCHO, (n / 2) * ALTO))
	hoja.save_png("%s/hoja.png" % _out)
	print("[cielo] hoja: ", ProjectSettings.globalize_path("%s/hoja.png" % _out))
