extends SceneTree

# Fotos de los trastos de azotea (CyberScape, PlanetCity._planta_azotea) con y sin ellos (NECESITA
# VENTANA). Usa el volcado de ciudades del servidor y elige la del estilo pedido:
#
#     ESTILO=cristal CIUDADES=<json> SALIDA=C:/tmp/azotea "E:/godot naves/Godot_v4.7.2-stable_win64.exe" #         --path "E:/naves mmo/client" --script tests/ciudad_azotea_fotos.gd
#
# NOCHE=1 pone la ciudad de noche. Cada toma sale dos veces: _con y _sin trastos.

# load() en marcha y no preload: PlanetCity nombra el autoload Idioma, que no existe al compilar un --script.
# Radio, semilla y mar del planeta de la ciudad: planetaR, planetaSemilla y planetaMar en el
# volcado (si faltan, los de antes del wipe).
var R := 7000.0
var SEED := 3.7
var SEA := 0.30

var _ciudad: Node3D
var _cam: Camera3D
var _tomas: Array = []
var _n := 0
var _espera := 0
var _dir := ""
var _listo := false
var holder_up := Vector3.UP


func _process(_d: float) -> bool:
	if not _listo:
		_listo = true
		_monta()
		return false
	if _ciudad._en_obra.size() > 0:
		OS.delay_msec(5)
		_ciudad._recoge_obra()
		return false
	if _tomas.is_empty():
		_prepara_tomas()
		return false
	_espera += 1
	if _espera < 10:
		return false
	if _n >= _tomas.size() * 2:
		print("fotos en ", _dir)
		quit(0)
		return true
	var t: Array = _tomas[_n / 2]
	var con := _n % 2 == 0
	if _espera == 10:
		_cam.look_at_from_position(t[1], t[2], holder_up)
		for n in _ciudad.find_children("Azotea_*", "MultiMeshInstance3D", true, false):
			(n as Node3D).visible = con
		return false
	if _espera < 16:
		return false
	get_root().get_texture().get_image().save_png(_dir.path_join("%s_%s.png" % [t[0], "con" if con else "sin"]))
	_n += 1
	_espera = 9
	return false


func _monta() -> void:
	_dir = OS.get_environment("SALIDA")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("user://azotea")
	DirAccess.make_dir_recursive_absolute(_dir)
	var noche := OS.get_environment("NOCHE") != ""
	var estilo := OS.get_environment("ESTILO")
	if estilo == "":
		estilo = "cristal"
	var datos: Dictionary = {}
	for c in JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CIUDADES"))):
		if str(c.get("estilo", "")) == estilo:
			datos = c
	if datos.is_empty():
		datos = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CIUDADES")))[0]
		datos["estilo"] = estilo
	R = float(datos.get("planetaR", R))
	SEED = float(datos.get("planetaSemilla", SEED))
	SEA = float(datos.get("planetaMar", SEA))
	var arriba_c := Vector3(datos["nx"], datos["ny"], datos["nz"]).normalized()
	var tang := arriba_c.cross(Vector3.UP if absf(arriba_c.y) < 0.9 else Vector3.RIGHT).normalized()
	# Sentido de propagacion de la luz: hacia abajo y algo de lado (dia) o hacia arriba (noche).
	var sol_dir := arriba_c if noche else (-arriba_c * 0.82 + tang * 0.5).normalized()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.03, 0.08) if noche else Color(0.55, 0.72, 0.92)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.18, 0.20, 0.32) if noche else Color(0.55, 0.60, 0.68)
	env.ambient_light_energy = 0.5 if noche else 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	get_root().add_child(we)
	var sol := DirectionalLight3D.new()
	sol.transform = Transform3D(Basis.looking_at((-arriba_c * 0.8 + tang * 0.3) if noche else sol_dir), Vector3.ZERO)
	sol.light_energy = 0.25 if noche else 2.4
	sol.shadow_enabled = true
	get_root().add_child(sol)
	_ciudad = load("res://scripts/PlanetCity.gd").new()
	get_root().add_child(_ciudad)
	_ciudad.setup(R, [datos], sol_dir, SEED, SEA)
	_cam = Camera3D.new()
	_cam.fov = 75.0
	_cam.far = 3000.0
	get_root().add_child(_cam)
	_cam.make_current()
	get_root().size = Vector2i(1600, 900)


func _prepara_tomas() -> void:
	var holder := _ciudad.get_child(0) as Node3D
	holder_up = holder.global_transform.basis.y
	# Los edificios con mas trastos encima, de los cercanos al centro.
	var cand: Array = []
	for n in _ciudad.find_children("Edificios_*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var hijos: Dictionary = mmi.get_meta("azotea", {})
		for k in hijos:
			var xf := mmi.multimesh.get_instance_transform(k)
			if Vector2(xf.origin.x, xf.origin.z).length() < 500.0:
				cand.append([(hijos[k] as Array).size(), xf, mmi.multimesh.mesh.get_aabb().end.y * xf.basis.y.length()])
	cand.sort_custom(func(a, b): return a[0] > b[0])
	print("edificios con trastos cerca del centro: ", cand.size())
	if cand.is_empty():
		quit(1)
		return
	var L := func(v: Vector3) -> Vector3: return holder.to_global(v)
	for i in range(mini(3, cand.size())):
		var xf: Transform3D = cand[i][1]
		var h: float = cand[i][2]
		var p := xf.origin
		var fuera := Vector3(p.x, 0.0, p.z).normalized()
		if fuera.length() < 0.5:
			fuera = Vector3.RIGHT
		var lat := fuera.cross(Vector3.UP)
		_tomas.append(["%d_cerca" % (i + 1), L.call(p + Vector3.UP * (h + 28.0) + fuera * 55.0 + lat * 20.0), L.call(p + Vector3.UP * (h - 6.0))])
	var c0: Transform3D = cand[0][1]
	var fuera0 := Vector3(c0.origin.x, 0.0, c0.origin.z).normalized()
	_tomas.append(["0_vista", L.call(c0.origin + Vector3.UP * (cand[0][2] + 160.0) + fuera0 * 380.0), L.call(c0.origin + Vector3.UP * (cand[0][2] * 0.6))])
