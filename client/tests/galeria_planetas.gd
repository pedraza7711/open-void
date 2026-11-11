extends SceneTree

# GALERIA DE PLANETAS: cada receta de server/receta_planeta.js fotografiada
# desde la orbita, desde 2400 m y a ras de suelo, y juntadas en hojas
# rotuladas para mirarlas en el movil.
#
#   node -e "const {receta}=require('./server/receta_planeta');require('fs').writeFileSync('recetas.json',JSON.stringify([...Array(12)].map((_,i)=>receta(i*7919+1))))"
#   RECETAS=recetas.json "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#     --path "E:/naves mmo/client" --script tests/galeria_planetas.gd
#
# Las fotos salen en user://galeria (una por toma y las hojas `hoja_N.png`).
# SOLO=1,7 fotografia solo esas recetas; SIN_NUBES=1 quita la capa de nubes.
#
# El radio se fuerza a 7000: nubes, atmosfera y bancos estan calibrados para
# ese tamaño, y lo que se juzga aqui es la variedad de aspecto, no la escala.
# La luz y el entorno son copia de planet_shots.gd (que a su vez copia
# Main.tscn): ajustar colores contra otra luz no sirve de nada.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const BX = preload("res://scripts/BiomasExtra.gd")

const R := 7000.0
const POR_HOJA := 6
const ANCHO_MINI := 400
const ALTO_MINI := 225

var _out := "user://galeria"
# ORBITA=1: solo tomas desde fuera de la atmosfera (dia, terminador, limbo,
# contraluz y rasante), para juzgar el halo. FISICA=0: el halo pintado de antes.
# SALIDA=<dir de user://> para no pisar otra tanda.
var _recetas: Array = []
var _i := 0                 # receta en curso
var _toma := 0              # toma en curso dentro de la receta
var _tomas: Array = []      # [nombre, pos, mira, arriba]
var _wait := 0
var _estado := "montar"     # montar -> fotos -> limpiar -> ... -> hojas
var _hoja := 0
var _hoja_paso := 0

var _world: Node3D
var _star: DirectionalLight3D
var _cam: Camera3D
var _luz: Node = null
var _sun_dir := Vector3.ZERO
var _planeta: Node3D = null
var _surface: Node3D = null
var _far: MeshInstance3D = null


# El parche pide la paleta a su "dueño" igual que en el juego
# (ShipController.apply_planet_profile). Leerla despues de setup() daba
# rocas y matas con los tintes por defecto.
class Dueno extends Node:
	var aplica: Callable
	func apply_planet_profile(mat: ShaderMaterial) -> void:
		aplica.call(mat)


func _initialize() -> void:
	var ruta := OS.get_environment("RECETAS")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(ruta)) if ruta != "" else null
	if not (parsed is Array) or parsed.is_empty():
		push_error("RECETAS=<json con un array de recetas> es obligatorio")
		quit(1)
		return
	_recetas = parsed
	# SOLO=1,7: solo esas recetas (indice desde 0), para mirar un caso.
	var solo := OS.get_environment("SOLO")
	if solo != "":
		var quedan: Array = []
		for k in solo.split(","):
			quedan.append(_recetas[int(k)])
		_recetas = quedan
	print("[galeria] %d recetas" % _recetas.size())
	if OS.get_environment("SALIDA") != "":
		_out = "user://" + OS.get_environment("SALIDA")
	DirAccess.make_dir_recursive_absolute(_out)

	var vp := get_root()
	vp.size = Vector2i(1280, 800)
	_world = Node3D.new()
	vp.add_child(_world)

	# --- Luz: calcada de planet_shots.gd / Main.tscn ---
	_star = DirectionalLight3D.new()
	_star.name = "StarLight"
	_star.light_color = Color(1.0, 0.96, 0.89)
	_star.light_energy = 2.6
	_star.light_specular = 1.2
	_star.shadow_enabled = true
	_star.shadow_bias = 0.04
	_star.shadow_normal_bias = 1.5
	_star.directional_shadow_max_distance = 400.0
	_star.light_volumetric_fog_energy = 0.5
	_world.add_child(_star)
	_star.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	_sun_dir = -Basis.from_euler(_star.rotation).z

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.34, 0.40, 0.52)
	fill.light_energy = 0.30
	fill.light_specular = 0.3
	fill.light_volumetric_fog_energy = 1.0
	_world.add_child(fill)
	fill.rotation_degrees = Vector3(45.0, 210.0, 0.0)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.48, 0.64, 0.86)
	rim.light_energy = 0.55
	rim.light_specular = 0.8
	rim.light_volumetric_fog_energy = 0.3
	_world.add_child(rim)
	rim.rotation_degrees = Vector3(-20.0, 120.0, 0.0)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.012, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.22, 0.235, 0.27)
	e.ambient_light_energy = 0.24
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	e.glow_enabled = true
	e.glow_normalized = true
	e.glow_intensity = 0.75
	e.glow_strength = 1.0
	e.glow_bloom = 0.05
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.glow_hdr_threshold = 0.95
	e.glow_hdr_scale = 2.0
	e.set_glow_level(1, 0.4)
	e.set_glow_level(2, 0.8)
	e.set_glow_level(3, 1.0)
	e.set_glow_level(4, 1.0)
	e.set_glow_level(5, 0.5)
	e.set_glow_level(6, 0.15)
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.0006
	e.volumetric_fog_albedo = Color(0.35, 0.52, 0.85)
	e.volumetric_fog_emission = Color(0.02, 0.06, 0.16)
	e.volumetric_fog_emission_energy = 0.05
	e.volumetric_fog_anisotropy = 0.82
	e.volumetric_fog_length = 260.0
	e.volumetric_fog_detail_spread = 2.0
	e.volumetric_fog_gi_inject = 0.0
	e.volumetric_fog_ambient_inject = 0.0
	env.environment = e
	_world.add_child(env)

	_luz = load("res://scripts/LuzSitio.gd").new()
	_luz.automatico = false
	_world.add_child(_luz)
	_luz.configura(_star, fill, rim, e)

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 150000.0
	_cam.near = 0.5
	_world.add_child(_cam)


func _rec() -> Dictionary:
	return _recetas[_i]


# ShipController, cargado en marcha: nombra el autoload NetworkManager y un
# preload desde --script no compila (ver la skill planetas-procedurales).
# Sus funciones estaticas *_de son las que el juego usa para pintar un
# planeta generado: la receta tiene las mismas claves que el perfil que
# manda el servidor (receta_planeta.paraCliente), asi que pasa tal cual.
var SC = null


func _sc():
	if SC == null:
		SC = load("res://scripts/ShipController.gd")
	return SC


func _cielo() -> Array:
	return _sc().cielo_de(str(_rec()["planetType"]), _rec())


func _nubes() -> Dictionary:
	return _sc().nubes_de(str(_rec()["planetType"]), _rec())


# Lo que el juego pone en apply_planet_profile, por las mismas funciones.
func _perfil(mat: ShaderMaterial) -> void:
	var r := _rec()
	var cielo := _cielo()
	mat.set_shader_parameter("planet_radius", R)
	mat.set_shader_parameter("atmo_color", cielo[0])
	mat.set_shader_parameter("sunset_color", cielo[1])
	mat.set_shader_parameter("terrain_seed", float(r["terrainSeed"]))
	load("res://scripts/OlasMar.gd").aplica(mat, float(r["terrainSeed"]), R)
	mat.set_shader_parameter("sea_level", float(r["seaLevel"]))
	mat.set_shader_parameter("detail_strength", 1.0)
	mat.set_shader_parameter("biomas_extra", 1.0 if r["biomasExtra"] else 0.0)
	# Las comarcas, con el radio DE VERDAD del planeta: el reparto sobre la
	# esfera (cuantas regiones, cuales) es el del juego aunque se pinte a 7000.
	if r.get("comarcas") is Dictionary:
		BX.registra(float(r["terrainSeed"]), float(r.get("radius", R)), r["comarcas"])
	BX.aplica(mat, float(r["terrainSeed"]))
	mat.set_shader_parameter("bioma_escala", 1.0)
	mat.set_shader_parameter("sun_direction", _sun_dir)
	mat.set_shader_parameter("pixel_scale", 2.0 * tan(deg_to_rad(_cam.fov) * 0.5) / 800.0)
	var Nubes = load("res://scripts/CloudNoise.gd")
	mat.set_shader_parameter("cloud_shape", Nubes.shape_texture())
	mat.set_shader_parameter("cloud_shadow", 0.85)
	mat.set_shader_parameter("cloud_bottom", 7300.0)
	mat.set_shader_parameter("cloud_top", 7520.0)
	mat.set_shader_parameter("cloud_shape_scale", 1500.0)
	mat.set_shader_parameter("cloud_seed", float(r["terrainSeed"]) * 2.3)
	mat.set_shader_parameter("cloud_coverage", float(_nubes()["cobertura"]))
	var pal: Dictionary = _sc().paleta_de(str(r["planetType"]), r)
	for clave in pal:
		mat.set_shader_parameter(clave, pal[clave])


func _monta() -> void:
	var r := _rec()
	var semilla := float(r["terrainSeed"])
	var mar := float(r["seaLevel"])
	_planeta = Node3D.new()
	_world.add_child(_planeta)

	# --- Cuerpo ---
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	# Un gaseoso se dibuja en su capa de nubes, como en el juego.
	var r_cuerpo: float = _sc().radio_gas(R) if str(r["planetType"]) == "gas" else R
	sph.radius = r_cuerpo
	sph.height = r_cuerpo * 2.0
	sph.radial_segments = 384
	sph.rings = 192
	mi.mesh = sph
	var mat := ShaderMaterial.new()
	# Un gaseoso, por las mismas funciones que el juego (ShipController.aplica_gas):
	# sin relieve, sin capa de nubes y sin parche de superficie.
	var gas := str(r["planetType"]) == "gas"
	if gas:
		mat.shader = load("res://shaders/planet_gas.gdshader")
		_sc().aplica_gas(mat, _sc().gas_de(r), _cielo(), R)
		mat.set_shader_parameter("pixel_scale", 2.0 * tan(deg_to_rad(_cam.fov) * 0.5) / 800.0)
	else:
		mat.shader = load("res://shaders/planet_biomes.gdshader")
		_perfil(mat)
		mat.set_shader_parameter("apply_displacement", true)
		mat.set_shader_parameter("normal_eps", 90.0)
		mat.set_shader_parameter("grain_scale", 260.0)
		mat.set_shader_parameter("mesh_cell_size", TAU * R / 384.0)
	mi.material_override = mat
	_planeta.add_child(mi)
	_far = mi

	# --- Nubes volumetricas ---
	var cl := MeshInstance3D.new()
	var cs := SphereMesh.new()
	cs.radius = 7520.0
	cs.height = 15040.0
	cs.radial_segments = 96
	cs.rings = 48
	cl.mesh = cs
	cl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cm := ShaderMaterial.new()
	cm.shader = load("res://shaders/planet_clouds_vol.gdshader")
	# Como en el juego (ShipController): siempre despues de la atmosfera.
	cm.render_priority = 1
	var Nubes = load("res://scripts/CloudNoise.gd")
	cm.set_shader_parameter("shape_noise", Nubes.shape_texture())
	cm.set_shader_parameter("detail_noise", Nubes.detail_texture())
	cm.set_shader_parameter("cloud_bottom", 7300.0)
	cm.set_shader_parameter("cloud_top", 7520.0)
	cm.set_shader_parameter("seed_offset", semilla * 2.3)
	var nb := _nubes()
	cm.set_shader_parameter("cloud_color", nb["color"])
	cm.set_shader_parameter("shadow_color", nb["sombra"])
	cm.set_shader_parameter("sun_tint", nb["sol"])
	cm.set_shader_parameter("coverage", nb["cobertura"])
	cm.set_shader_parameter("density_scale", nb["densidad"])
	cm.set_shader_parameter("ambient_strength", nb["ambiente"])
	var cielo := _cielo()
	cm.set_shader_parameter("atmo_color", cielo[0])
	cm.set_shader_parameter("sunset_color", cielo[1])
	cm.set_shader_parameter("sea_radius", R + PatchTerrain.MIN_HEIGHT + mar * R * PatchTerrain.AMPLITUDE_RATIO)
	cm.set_shader_parameter("sun_direction", _sun_dir)
	cl.material_override = cm
	_planeta.add_child(cl)
	# SIN_NUBES=1: para saber si un blanco es nube o es suelo.
	if OS.get_environment("SIN_NUBES") == "1" or gas:
		cl.visible = false

	# --- Atmosfera ---
	var at := MeshInstance3D.new()
	var as_ := SphereMesh.new()
	var concha: float = r_cuerpo * 1.035 if str(r["planetType"]) == "gas" else 7950.0
	var suelo_atmo: float = r_cuerpo if str(r["planetType"]) == "gas" else 7150.0
	as_.radius = concha
	as_.height = concha * 2.0
	as_.radial_segments = 64
	as_.rings = 32
	at.mesh = as_
	at.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var am := ShaderMaterial.new()
	am.shader = load("res://shaders/atmosphere.gdshader")
	am.set_shader_parameter("atmo_color", cielo[0])
	am.set_shader_parameter("sunset_color", cielo[1])
	am.set_shader_parameter("rim_power", 5.5)
	am.set_shader_parameter("intensity", 1.15)
	am.set_shader_parameter("density", 1.15)
	am.set_shader_parameter("density_inside", 4.0)
	am.set_shader_parameter("sun_boost", 1.6)
	am.set_shader_parameter("shell_radius", concha)
	am.set_shader_parameter("surface_radius", suelo_atmo)
	am.set_shader_parameter("sun_direction", _sun_dir)
	am.set_shader_parameter("fisica", OS.get_environment("FISICA") != "0")
	# El aire de la receta, por la misma funcion que el juego. SIN_AIRE=1:
	# los valores por defecto del shader, para ver que aporta la receta.
	if OS.get_environment("SIN_AIRE") != "1":
		var aire: Dictionary = _sc().aire_de(str(r["planetType"]), r)
		for k in aire:
			am.set_shader_parameter(k, aire[k])
	# ATMO='{"brillo_sol": 6}': para ajustar el modelo fisico sin tocar el shader.
	var ajuste = JSON.parse_string(OS.get_environment("ATMO")) if OS.get_environment("ATMO") != "" else null
	if ajuste is Dictionary:
		for k in ajuste:
			am.set_shader_parameter(k, ajuste[k])
	at.material_override = am
	_planeta.add_child(at)

	# --- Parche de superficie, con la paleta puesta ANTES de setup() ---
	_surface = null
	_tomas = _elige_tomas(semilla, mar)
	if gas:
		print("[galeria] %d/%d  %s  (gaseoso %s)" % [_i + 1, _recetas.size(), r["nombre"], r["variante"]])
		return
	var dueno := Dueno.new()
	dueno.aplica = _perfil
	_planeta.add_child(dueno)
	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.planet_owner = dueno
	surf.sea_level = mar
	surf.biomas_extra = bool(r["biomasExtra"])
	_planeta.add_child(surf)
	surf.setup(R, semilla)
	surf.far_sphere = mi
	if surf._material:
		surf._material.set_shader_parameter("apply_displacement", false)
	_surface = surf

	print("[galeria] %d/%d  %s  (%s, %s, seed %.1f, mar %.2f)" % [
		_i + 1, _recetas.size(), r["nombre"], r["familia"], r["planetType"], semilla, mar])


# Tierra firme iluminada con el sol a media altura: con el sol cenital todo
# se ve plano y en el terminador todo negro. Se busca, no se escribe: cada
# receta tiene la tierra donde la tiene.
func _elige_tomas(semilla: float, mar: float) -> Array:
	var to_sun := -_sun_dir
	var mejor := to_sun
	var mejor_p := -INF
	var n := 1500
	# GIRO=1 LUZ=<seno de la altura del sol>: vuelta de camara a 25 m, para
	# cazar un tono de nube que dependa del rumbo de la mirada.
	var giro := OS.get_environment("GIRO") == "1"
	var luz_obj := float(OS.get_environment("LUZ")) if OS.get_environment("LUZ") != "" else 0.75
	var luz_min := luz_obj - 0.05 if giro else 0.45
	var luz_max := luz_obj + 0.05 if giro else 2.0
	for k in range(n):
		var z := 1.0 - 2.0 * (k + 0.5) / n
		var rr := sqrt(maxf(1.0 - z * z, 0.0))
		var a := k * 2.399963
		var d := Vector3(rr * cos(a), z, rr * sin(a))
		var luz := d.dot(to_sun)
		if luz < luz_min or luz > luz_max:
			continue
		# Lejos de los polos: el sol del banco viene del norte, y sin este
		# limite la toma caia en el casquete y un templado parecia helado.
		if absf(d.y) > 0.5:
			continue
		var sobre := PatchTerrain.elevation(d, semilla) - mar
		if sobre < 0.04:
			continue
		# Cerca de 0,75 de luz, y tierra adentro: pegado a la costa la toma
		# baja era toda mar.
		var p := -absf(luz - luz_obj) * 2.0 - absf(sobre - 0.22)
		if p > mejor_p:
			mejor_p = p
			mejor = d
	var dt := mejor
	var suelo: float = PatchTerrain.surface_radius(dt, R, semilla, mar)
	var eje := Vector3.UP if absf(dt.y) < 0.9 else Vector3.RIGHT
	var tang := dt.cross(eje).normalized()
	# Mirando de lado al sol: la luz cruza la vista y las lomas hacen sombra.
	var hacia := (to_sun - dt * to_sun.dot(dt))
	if hacia.length() > 0.05:
		tang = hacia.normalized().cross(dt).normalized()
	var orb := (dt * 0.85 + tang * 0.15).normalized()
	if giro:
		var sol_h := hacia.normalized()
		var lado := dt.cross(sol_h).normalized()
		var pos := dt * (suelo + 25.0)
		var giradas: Array = []
		for k in range(6):
			var ang := TAU * float(k) / 6.0
			var dir := sol_h * cos(ang) + lado * sin(ang)
			giradas.append(["g_%03d" % int(round(rad_to_deg(ang))), pos, pos + dir * 400.0 + dt * 50.0, dt])
		return giradas
	if OS.get_environment("ORBITA") == "1":
		return _tomas_orbita(dt, to_sun)
	if OS.get_environment("RELIEVE") == "1":
		return _tomas_relieve(semilla, mar, to_sun)
	return [
		["a_orbita", orb * (R * 2.5), Vector3.ZERO, Vector3.UP],
		["b_alta", dt * (suelo + 2400.0), dt * suelo + tang * 3000.0, dt],
		["c_baja", dt * (suelo + 220.0), dt * suelo + tang * 900.0, dt],
	]


# RELIEVE=1 (15/10/2026, surcos de erosion y recetas de TrueTERRAIN): tomas
# sobre LADERAS de montaña con el sol de lado, que es donde se ven los surcos.
# Busca tierra alta (elevacion sobre el mar 0,30-0,75) con pendiente, de dia.
func _tomas_relieve(semilla: float, mar: float, to_sun: Vector3) -> Array:
	var mejor := to_sun
	var mejor_p := -INF
	var n := 6000
	for k in range(n):
		var z := 1.0 - 2.0 * (k + 0.5) / n
		var rr := sqrt(maxf(1.0 - z * z, 0.0))
		var a := k * 2.399963
		var d := Vector3(rr * cos(a), z, rr * sin(a))
		var luz := d.dot(to_sun)
		if luz < 0.45 or absf(d.y) > 0.6:
			continue
		var sobre := PatchTerrain.elevation(d, semilla, R) - mar
		if sobre < 0.30 or sobre > 0.75:
			continue
		var eje := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
		var t := d.cross(eje).normalized()
		var b := d.cross(t)
		var e := 60.0 / R
		var gx := PatchTerrain.elevation((d + t * e).normalized(), semilla, R) - PatchTerrain.elevation((d - t * e).normalized(), semilla, R)
		var gy := PatchTerrain.elevation((d + b * e).normalized(), semilla, R) - PatchTerrain.elevation((d - b * e).normalized(), semilla, R)
		var p := sqrt(gx * gx + gy * gy) * 10.0 - absf(luz - 0.7)
		if p > mejor_p:
			mejor_p = p
			mejor = d
	# RELIEVE_SITIOS=<json>: si existe, el sitio de cada receta se lee de ahi
	# (para el antes/despues con la otra version del terreno); si no, se guarda.
	var ruta_sitios := OS.get_environment("RELIEVE_SITIOS")
	var sitios := {}
	if ruta_sitios != "" and FileAccess.file_exists(ruta_sitios):
		sitios = JSON.parse_string(FileAccess.get_file_as_string(ruta_sitios))
	var clave := str(_i)
	if sitios.has(clave):
		var v: Array = sitios[clave]
		mejor = Vector3(v[0], v[1], v[2])
	elif ruta_sitios != "":
		sitios[clave] = [mejor.x, mejor.y, mejor.z]
		var f := FileAccess.open(ruta_sitios, FileAccess.WRITE)
		f.store_string(JSON.stringify(sitios))
		f.close()
	var dt := mejor
	var suelo: float = PatchTerrain.surface_radius(dt, R, semilla, mar)
	var hacia := (to_sun - dt * to_sun.dot(dt))
	var sol_h := hacia.normalized() if hacia.length() > 0.05 else dt.cross(Vector3.UP).normalized()
	# De lado al sol: la luz rasante saca los surcos.
	var lado := dt.cross(sol_h).normalized()
	var tomas: Array = []
	for alto: float in [600.0, 150.0, 40.0, 4.0]:
		# La camara se aparta de lado y queda a `alto` sobre SU suelo, mirando
		# al punto elegido.
		var atras: float = alto * 1.6 + 30.0
		# Del lado del SOL, mirando a la ladera iluminada: a la sombra solo hay
		# luz ambiente y los surcos no se leen.
		var dc: Vector3 = (dt + (sol_h * 0.8 - lado * 0.6) * (atras / R)).normalized()
		var pos: Vector3 = dc * (PatchTerrain.surface_radius(dc, R, semilla, mar) + alto)
		var mira: Vector3 = dt * suelo
		tomas.append(["r_%04d" % int(alto), pos, mira, dc])
	return tomas


# Vistas desde fuera de la concha (7950). El sol del banco es fijo: se mueve
# la camara alrededor del planeta para ver cada fase.
func _tomas_orbita(dt: Vector3, to_sun: Vector3) -> Array:
	var eje := to_sun.cross(Vector3.UP).normalized()
	if eje.length() < 0.1:
		eje = Vector3.RIGHT
	# Direccion perpendicular al sol: ahi el terminador cruza el disco por el medio.
	var lado := eje.cross(to_sun).normalized()
	var gibosa := (to_sun * 0.8 + lado * 0.6).normalized()
	var media := (to_sun * 0.05 + lado).normalized()
	var contra := (-to_sun * 0.97 + lado * 0.24).normalized()
	# Limbo: camara cerca, mirando al borde del disco sobre el terminador.
	var cerca := media * (R * 1.32)
	var borde := (to_sun * 0.25 + eje).normalized() * 7950.0
	# Rasante: justo fuera de la concha, sobre el lado de dia, mirando al
	# horizonte con el sol bajo delante.
	var sitio := (to_sun * 0.35 + lado * 0.94).normalized()
	var alto := sitio * 8300.0
	var horizonte := (to_sun - sitio * to_sun.dot(sitio)).normalized()
	return [
		["o1_dia", gibosa * (R * 2.6), Vector3.ZERO, Vector3.UP],
		["o2_terminador", media * (R * 2.6), Vector3.ZERO, Vector3.UP],
		["o3_limbo", cerca, borde, media],
		["o4_contraluz", contra * (R * 2.9), Vector3.ZERO, Vector3.UP],
		["o5_rasante", alto, alto + horizonte * 6000.0 - sitio * 900.0, sitio],
		# Justo dentro y justo fuera de la concha: no debe haber salto al cruzarla.
		["o5b_media", sitio * 7700.0, sitio * 7700.0 + horizonte * 6000.0 - sitio * 600.0, sitio],
		["o6_dentro", sitio * 7930.0, sitio * 7930.0 + horizonte * 6000.0 - sitio * 700.0, sitio],
		["o7_fuera", sitio * 7970.0, sitio * 7970.0 + horizonte * 6000.0 - sitio * 700.0, sitio],
	]


func _process(_delta: float) -> bool:
	match _estado:
		"montar":
			_monta()
			_toma = 0
			_wait = 0
			_estado = "fotos"
		"fotos":
			if _toma >= _tomas.size():
				_estado = "limpiar"
				return false
			if _foto():
				_toma += 1
				_wait = 0
		"limpiar":
			# Las tareas del parche corren en otros hilos: liberar el nodo con
			# una a medias revienta. Se espera a que no quede ninguna.
			if _surface:
				_surface.update_for_viewer(_cam.global_position)
				if _surface._sembrado_task != -1 or _surface._build_task != -1 or _surface._pasto_task != -1:
					return false
			_planeta.queue_free()
			_planeta = null
			_i += 1
			_estado = "hojas" if _i >= _recetas.size() else "montar"
		"hojas":
			return _hojas()
	return false


func _foto() -> bool:
	var t: Array = _tomas[_toma]
	var pos: Vector3 = t[1]
	if _wait == 0:
		_cam.look_at_from_position(pos, t[2], t[3])
	var r := _rec()
	var semilla := float(r["terrainSeed"])
	var mar := float(r["seaLevel"])
	_luz.actualiza(_cam.global_position, Vector3.ZERO, R, str(r["planetType"]), mar, _cielo())
	if _surface:
		for m in _surface._mats_sembrado:
			m.set_shader_parameter("fundido_entrada", 0.001)
		_surface._vel_camara = 0.0
		_surface._fade_fin = 0.0
		_surface.update_for_viewer(_cam.global_position)
	_wait += 1
	var alt: float = pos.length() - PatchTerrain.surface_radius(pos.normalized(), R, semilla, mar)
	var necesita_parche := alt < 2600.0 and _surface != null
	if _wait < 6 or (necesita_parche and not _surface._has_patch and _wait < 400):
		return false
	if necesita_parche and (_surface._sembrado_task != -1 or _surface._build_task != -1 or _surface._pasto_task != -1) and _wait < 900:
		return false
	# La niebla volumetrica reproyecta el fotograma anterior: unos cuantos
	# mas para que no arrastre el planeta de antes.
	if _wait < 40:
		return false
	var img := get_root().get_texture().get_image()
	img.save_png("%s/%02d_%s.png" % [_out, _i, t[0]])
	return true


# Hojas: POR_HOJA planetas por imagen, una fila cada uno con su rotulo.
func _hojas() -> bool:
	var total_hojas := int(ceil(float(_recetas.size()) / POR_HOJA))
	if _hoja >= total_hojas:
		print("LISTO ", ProjectSettings.globalize_path(_out))
		return true
	var vp := get_root()
	_hoja_paso += 1
	if _hoja_paso == 1:
		if is_instance_valid(_world):
			_world.queue_free()
		for c in vp.get_children():
			if c is Control:
				c.queue_free()
		var primero := _hoja * POR_HOJA
		var cuantos := mini(POR_HOJA, _recetas.size() - primero)
		var fila := 44 + ALTO_MINI + 18
		var alto := cuantos * fila + 20
		var n_tomas := _tomas.size()
		vp.size = Vector2i(24 * 2 + ANCHO_MINI * n_tomas + 16 * (n_tomas - 1), alto)
		var fondo := ColorRect.new()
		fondo.color = Color(0.06, 0.07, 0.09)
		fondo.size = Vector2(vp.size)
		vp.add_child(fondo)
		for k in range(cuantos):
			var i := primero + k
			var r: Dictionary = _recetas[i]
			var y := 14 + k * fila
			var et := Label.new()
			et.text = "%s  ·  %s / %s  ·  mar %.2f  ·  semilla %d%s" % [r["nombre"], r["familia"], r.get("variante", ""),
				float(r["seaLevel"]), int(r["semilla"]), _rotulo_comarcas(r)]
			et.position = Vector2(24, y)
			et.add_theme_font_size_override("font_size", 26)
			et.add_theme_color_override("font_color", Color(1, 1, 1))
			fondo.add_child(et)
			var nombres: Array = []
			for t in _tomas:
				nombres.append(t[0])
			for j in range(nombres.size()):
				var ruta := "%s/%02d_%s.png" % [_out, i, nombres[j]]
				var im := Image.load_from_file(ruta)
				if im == null:
					continue
				var tr := TextureRect.new()
				tr.texture = ImageTexture.create_from_image(im)
				# expand_mode ANTES que size: si no, el tamaño minimo es el de la
				# textura y la miniatura se pinta a 1280 de ancho.
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.position = Vector2(24 + j * (ANCHO_MINI + 16), y + 40)
				tr.size = Vector2(ANCHO_MINI, ALTO_MINI)
				tr.clip_contents = true
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
				fondo.add_child(tr)
	if _hoja_paso == 12:
		var img := vp.get_texture().get_image()
		img.save_png("%s/hoja_%d.png" % [_out, _hoja + 1])
		print("[galeria] hoja_%d.png" % (_hoja + 1))
		_hoja += 1
		_hoja_paso = 0
	return false


static func _rotulo_comarcas(r: Dictionary) -> String:
	if not r["biomasExtra"]:
		return ""
	var c = r.get("comarcas")
	if not (c is Dictionary):
		return "  ·  comarcas"
	var vistos: Array = []
	for t in c["tipos"]:
		if not vistos.has(t):
			vistos.append(t)
	if c.get("polar") != null:
		vistos.append("polos: " + str(c["polar"]))
	return "  ·  " + ", ".join(vistos)
