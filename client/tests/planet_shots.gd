extends SceneTree

# Banco de fotos del planeta: orbita, aproximacion y posado.
# La skill exige mirar las tres distancias porque los defectos son
# distintos en cada una.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

const R := 7000.0
# Semilla y nivel del mar configurables: mezclar la semilla terrestre con
# el perfil volcanico no es una configuracion que exista en el juego, y
# revisar el mar de lava con ella no prueba nada.
var SEED := 3.7
var SEA := 0.30

var _out_dir := "user://shots"
var _shots := []
var _idx := 0
var _wait := 0
var _cam: Camera3D
var _surface: Node3D
var _fauna: Node3D
var _far: MeshInstance3D
var _clouds: MeshInstance3D
var _atmo: MeshInstance3D
var _ciudades: Array = []
# Nodo que agrupa las ciudades y las dos elegidas para las tomas (mejor y peor iluminada): las plazas
# se conocen cuando el hilo termina de construirlas, asi que sus tomas se añaden al final.
var _nodo_ciudades: Node3D = null
var _ciudad_dia := ""
var _ciudad_noche := ""
var _plazas_hechas := false
var _lluvia: Node3D = null
var _ambiente: Node3D = null
var _salpica: Node3D = null
# Por cada toma de ambiente: pesos del bioma y si hay salpicadura.
var _amb_por_toma: Dictionary = {}
var _filtrado := false
var _luz: Node = null
var _doble_pendiente := false
var _siembra_lista_ms := 0
# MEDIR=1: media del tiempo de GPU en 120 fotogramas antes de cada foto (uno
# solo varia hasta 2 ms de una vez a otra).
var _med_n := 0
var _med_acum := 0.0
var _med_ms := -1.0
var _doble_hasta := 0
var _post: Node3D = null
var _filtro := ""


func _initialize() -> void:
	if OS.get_environment("VOLCANICO") == "1":
		# Aura IV, tal como lo define el servidor.
		SEED = 11.9
		SEA = 0.14
	if OS.get_environment("CANYON") == "1":
		# Kaisu, tal como lo define el servidor (planet_jita_2).
		SEED = 1005.4
		SEA = 0.0
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var vp := get_root()
	vp.size = Vector2i(1280, 800)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)

	var world := Node3D.new()
	vp.add_child(world)

	# --- Luz de la estrella ---
	# Iluminacion COPIADA de scenes/Main.tscn. Antes el banco usaba
	# energia 1.6 y ambiente 0.5, valores que el juego no tiene: ajustar
	# la paleta de la ciudad contra esa luz habria dado un resultado
	# equivocado en el juego real.
	var star := DirectionalLight3D.new()
	star.name = "StarLight"
	star.light_color = Color(1.0, 0.96, 0.89)
	star.light_energy = 2.6
	star.light_specular = 1.2
	star.shadow_enabled = true
	star.shadow_bias = 0.04
	star.shadow_normal_bias = 1.5
	star.directional_shadow_max_distance = 400.0
	# SIN_SOMBRA=1: para aislar si un defecto es del mapa de sombras.
	if OS.get_environment("SIN_SOMBRA") == "1":
		star.shadow_enabled = false
	# Aportacion a la NIEBLA VOLUMETRICA. Es un parametro aparte de
	# light_energy, y el juego lo baja a la mitad. Sin copiarlo, el banco
	# iluminaba la niebla al doble que el juego: la del bioma se veia
	# perfectamente aqui y en la partida no aparecia.
	star.light_volumetric_fog_energy = 0.5
	world.add_child(star)
	star.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	# SOL_SOBRE=dia|noche: el sol alto sobre la PRIMERA ciudad (o justo debajo de ella), para juzgar
	# plazas y calles a mediodia y a medianoche y no en el crepusculo al que cae la luz fija de arriba.
	var sol_sobre := OS.get_environment("SOL_SOBRE")
	if sol_sobre != "" and OS.get_environment("CIUDADES") != "":
		var lista = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CIUDADES")))
		if lista is Array and lista.size() > 0:
			var cu := Vector3(lista[0]["nx"], lista[0]["ny"], lista[0]["nz"]).normalized()
			var tg := cu.cross(Vector3.UP if absf(cu.y) < 0.9 else Vector3.RIGHT).normalized()
			var haz := (-cu * 0.85 + tg * 0.5).normalized() if sol_sobre == "dia" else (cu * 0.85 + tg * 0.5).normalized()
			star.transform = Transform3D(Basis.looking_at(haz, tg.cross(haz).normalized()), Vector3.ZERO)
	var sun_dir: Vector3 = -Basis.from_euler(star.rotation).z
	print("[sol] direccion=", sun_dir)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.34, 0.40, 0.52)
	fill.light_energy = 0.30
	fill.light_specular = 0.3
	world.add_child(fill)
	fill.rotation_degrees = Vector3(45.0, 210.0, 0.0)
	fill.light_volumetric_fog_energy = 1.0

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.48, 0.64, 0.86)
	rim.light_energy = 0.55
	rim.light_specular = 0.8
	world.add_child(rim)
	rim.rotation_degrees = Vector3(-20.0, 120.0, 0.0)
	rim.light_volumetric_fog_energy = 0.3

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.012, 0.02)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.22, 0.235, 0.27)
	e.ambient_light_energy = 0.24
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	# TONO=agx: prueba de otra curva de tono, sin tocar el juego.
	if OS.get_environment("TONO") == "agx":
		e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_white = 6.0
	# Resplandor y niebla volumetrica, tambien calcados de Main.tscn.
	# Sin ellos el banco no puede juzgar nada que emita luz: las luces de
	# la ciudad y del trafico se veian como pegatinas planas, y los
	# FogVolume locales no se dibujaban en absoluto.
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
	e.set_glow_level(7, 0.0)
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
	world.add_child(env)

	# La MISMA luz del sitio que el juego (LuzSitio.gd), movida a mano en
	# cada toma: sin ella el banco fotografiaba el relleno azul del espacio
	# sobre el paisaje, que en el juego ya no existe a ras de suelo.
	if OS.get_environment("SIN_LUZ_SITIO") != "1":
		_luz = load("res://scripts/LuzSitio.gd").new()
		_luz.automatico = false
		world.add_child(_luz)
		_luz.configura(star, fill, rim, e)

	# --- Cuerpo del planeta ---
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = R
	sph.height = R * 2.0
	sph.radial_segments = 384
	sph.rings = 192
	mi.mesh = sph
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/planet_biomes.gdshader")
	_profile(mat, sun_dir)
	mat.set_shader_parameter("apply_displacement", true)
	mat.set_shader_parameter("normal_eps", 90.0)
	mat.set_shader_parameter("grain_scale", 260.0)
	mat.set_shader_parameter("mesh_cell_size", TAU * R / 384.0)
	mi.material_override = mat
	world.add_child(mi)
	_far = mi

	# --- Nubes ---
	var cl := MeshInstance3D.new()
	var cs := SphereMesh.new()
	cs.radius = 7400.0
	cs.height = 14800.0
	cs.radial_segments = 96
	cs.rings = 48
	cl.mesh = cs
	cl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cm := ShaderMaterial.new()
	if OS.get_environment("VOLUMETRICAS") == "1":
		# Los parametros de cada shader van SEPARADOS. Antes habia un
		# bloque comun despues del if que volvia a fijar coverage,
		# cloud_color y shadow_color: el banco decia estar probando unos
		# valores y estaba probando otros.
		cm.shader = load("res://shaders/planet_clouds_vol.gdshader")
		# Como en el juego (ShipController): siempre despues de la atmosfera.
		cm.render_priority = 1
		var Nubes = load("res://scripts/CloudNoise.gd")
		cm.set_shader_parameter("shape_noise", Nubes.shape_texture())
		cm.set_shader_parameter("detail_noise", Nubes.detail_texture())
		cm.set_shader_parameter("cloud_bottom", 7300.0)
		cm.set_shader_parameter("cloud_top", 7520.0)
		cm.set_shader_parameter("seed_offset", SEED * 2.3)
		cm.set_shader_parameter("cloud_color", Color(1.0, 0.99, 0.97))
		cm.set_shader_parameter("shadow_color", Color(0.42, 0.48, 0.60))
		cm.set_shader_parameter("sun_tint", Color(1.0, 0.95, 0.86))
		cm.set_shader_parameter("coverage", 0.55)
		cm.set_shader_parameter("density_scale", 1.15)
		cm.set_shader_parameter("ambient_strength", 0.62)
		var cielo_n: Array = load("res://scripts/ShipController.gd").colores_cielo(_tipo())
		cm.set_shader_parameter("atmo_color", cielo_n[0])
		cm.set_shader_parameter("sunset_color", cielo_n[1])
		cm.set_shader_parameter("cp_fisico", OS.get_environment("SIN_CIELO_FISICO") != "1")
		cm.set_shader_parameter("sea_radius", R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO)
		var cob := OS.get_environment("COBERTURA")
		if cob != "":
			cm.set_shader_parameter("coverage", float(cob))
		var pasos := OS.get_environment("PASOS")
		if pasos != "":
			cm.set_shader_parameter("steps", int(pasos))
		cs.radius = 7520.0
		cs.height = 15040.0
	else:
		cm.shader = load("res://shaders/planet_clouds.gdshader")
		cm.set_shader_parameter("seed_offset", SEED * 2.3)
		cm.set_shader_parameter("shell_radius", 7400.0)
		cm.set_shader_parameter("approach_fade", 1400.0)
		cm.set_shader_parameter("cloud_color", Color(0.95, 0.96, 0.98))
		cm.set_shader_parameter("shadow_color", Color(0.42, 0.47, 0.58))
		cm.set_shader_parameter("coverage", 0.45)
		cm.set_shader_parameter("density", 1.45)
		cm.set_shader_parameter("banding", 0.45)
		cm.set_shader_parameter("debug_view", int(OS.get_environment("DEBUG_NUBE")))
	cm.set_shader_parameter("sun_direction", sun_dir)
	cl.material_override = cm
	world.add_child(cl)
	_clouds = cl

	# --- Atmosfera ---
	var at := MeshInstance3D.new()
	var as_ := SphereMesh.new()
	as_.radius = 7950.0
	as_.height = 15900.0
	as_.radial_segments = 64
	as_.rings = 32
	at.mesh = as_
	at.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var am := ShaderMaterial.new()
	am.shader = load("res://shaders/atmosphere.gdshader")
	var cielo_b: Array = load("res://scripts/ShipController.gd").colores_cielo(_tipo())
	am.set_shader_parameter("atmo_color", cielo_b[0])
	am.set_shader_parameter("sunset_color", cielo_b[1])
	am.set_shader_parameter("cp_fisico", OS.get_environment("SIN_CIELO_FISICO") != "1")
	am.set_shader_parameter("rim_power", 5.5)
	am.set_shader_parameter("intensity", 1.15)
	am.set_shader_parameter("density", 1.15)
	am.set_shader_parameter("density_inside", 4.0)
	am.set_shader_parameter("sun_boost", 1.6)
	am.set_shader_parameter("shell_radius", 7950.0)
	am.set_shader_parameter("surface_radius", 7150.0)
	am.set_shader_parameter("sun_direction", sun_dir)
	at.material_override = am
	world.add_child(at)
	_atmo = at

	# --- Parche de aterrizaje ---
	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.sea_level = SEA
	world.add_child(surf)
	surf.setup(R, SEED)
	surf.far_sphere = mi
	# El parche recibe la MISMA paleta que la esfera lejana. En el juego
	# se la pasa apply_planet_profile; aqui hay que hacerlo a mano, o el
	# parche dibuja con los colores por defecto del shader y revisar un
	# planeta volcanico sobre el te enseña agua azul.
	if surf._material:
		_profile(surf._material, sun_dir)
		surf._material.set_shader_parameter("apply_displacement", false)
	_surface = surf

	# --- Fauna (banco): mismo hookup que ShipController, para poder
	# fotografiar como quedan los bichos sin tener que jugar.
	var fauna: Node3D = load("res://scripts/PlanetFauna.gd").new()
	fauna.sea_level = SEA
	fauna.linea_nieve = 0.70
	world.add_child(fauna)
	fauna.setup(R, SEED)
	_fauna = fauna

	# --- Ciudades ---
	# Se leen del volcado del servidor: son exactamente los numeros que
	# el servidor usa como suelo posable, asi que lo que se ve aqui es
	# lo que se pisa.
	var ruta := OS.get_environment("CIUDADES")
	if ruta != "":
		var f := FileAccess.open(ruta, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Array and parsed.size() > 0:
				var nodo_ciudades: Node3D = load("res://scripts/PlanetCity.gd").new()
				world.add_child(nodo_ciudades)
				nodo_ciudades.setup(R, parsed, sun_dir, SEED, SEA)
				_nodo_ciudades = nodo_ciudades
				_ciudades = parsed
				# El parche tiene que hundirse bajo cada ciudad para
				# dejarle sitio al hangar. Sin esta linea la toma
				# 62_hangar_dentro sale con el terreno cruzando la bahia,
				# que es exactamente el fallo que hubo que cazar.
				surf.set_ciudades(parsed)
				# LLUVIA=1: aguacero fijo sobre la ciudad. En el juego la
				# intensidad la decide ShipController con el estado de la
				# nave; aqui se fuerza al maximo, que es lo que hay que
				# poder mirar.
				if OS.get_environment("LLUVIA") == "1" and parsed.size() > 0:
					_lluvia = load("res://scripts/LluviaCiudad.gd").new()
					world.add_child(_lluvia)
				print("[banco] %d ciudades cargadas" % parsed.size())

	# --- Camara ---
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 150000.0
	_cam.near = float(OS.get_environment("NEAR")) if OS.get_environment("NEAR") != "" else 0.5
	world.add_child(_cam)

	var vh := float(vp.size.y)
	mat.set_shader_parameter("pixel_scale", 2.0 * tan(deg_to_rad(_cam.fov) * 0.5) / vh)

	# Direccion de referencia: una zona de tierra firme iluminada.
	# Direccion elegida por muestreo: tierra firme a 80 u sobre el mar,
	# bien iluminada. Apuntar "a ojo" caia en el oceano o en el lado
	# nocturno, y las tomas rasantes salian negras.
	var d := Vector3(-0.2756, 0.4933, 0.8251).normalized()
	var ground: float = PatchTerrain.surface_radius(d, R, SEED, SEA)

	var layers := OS.get_environment("CAPAS")
	if layers == "cuerpo":
		_clouds.visible = false
		_atmo.visible = false
		_out_dir = "user://shots_cuerpo"
	elif layers == "nubes":
		_atmo.visible = false
		_out_dir = "user://shots_nubes"
	DirAccess.make_dir_recursive_absolute(_out_dir)

	# nombre, posicion, punto de mira
	_shots = [
		["01_orbita", d * (R * 2.4), Vector3.ZERO],
		["02_alta", d * (R + 2400.0), Vector3.ZERO],
		["03_aproximacion", d * (R + 700.0), Vector3.ZERO],
		["04_baja", d * (ground + 220.0), Vector3.ZERO],
		["05_posado", d * (ground + 22.0), Vector3.ZERO],
	]

	# Costa iluminada, para revisar oleaje y espuma. La direccion sale de
	# un muestreo: apuntar a ojo caia en mar abierto o en el lado oscuro.
	var dc := Vector3(0.6154, -0.0173, 0.7881).normalized()
	if OS.get_environment("VOLCANICO") == "1":
		# Bien dentro del mar de lava de Aura IV, no en su orilla.
		dc = Vector3(0.6836, 0.4254, 0.5930).normalized()
	var suelo_c: float = PatchTerrain.surface_radius(dc, R, SEED, SEA)
	var eje_c := Vector3.UP if absf(dc.y) < 0.9 else Vector3.RIGHT
	var lado_c := dc.cross(eje_c).normalized()
	_shots.append(["20_costa_baja", dc * (suelo_c + 45.0),
		dc * suelo_c + lado_c * 700.0])
	_shots.append(["21_costa_alta", dc * (suelo_c + 260.0),
		dc * suelo_c + lado_c * 900.0])

	# A pie en la orilla: se busca sobre el terreno el punto donde el suelo
	# cruza el nivel del mar y se pone la camara a 1,8 m, mirando a lo largo
	# de la costa y hacia el mar. Es donde se vieron las rayas de la costa.
	var prev_alto := false
	for pd in range(0, 1400, 2):
		var dd := (dc * R + lado_c * float(pd)).normalized()
		var alto := PatchTerrain.elevation(dd, SEED) > SEA
		if pd > 0 and alto != prev_alto:
			var orilla := (dc * R + lado_c * float(pd)).normalized()
			var sr: float = PatchTerrain.surface_radius(orilla, R, SEED, SEA)
			var tang := orilla.cross(lado_c).normalized()
			# hacia el MAR: la orilla es un cruce; si despues del cruce es tierra,
			# el mar queda atras.
			var mar := (-lado_c if alto else lado_c)
			for cfg in [["22_orilla_pie", 4.0, 1.8], ["23_orilla_agua", -25.0, 1.8], ["24_agua_lejos", -70.0, 2.0]]:
				# distancia positiva = hacia tierra, negativa = hacia el mar
				var pos_o := (orilla * R - mar * float(cfg[1])).normalized() * (sr + float(cfg[2]))
				_shots.append([cfg[0], pos_o, pos_o + (-mar) * 40.0 + tang * 30.0 - orilla * 1.2])
			break
		prev_alto = alto

	# Mirando ARRIBA desde varias alturas. Es donde se veia el cielo
	# negro: la concha de atmosfera se quedaba corta frente a los 600
	# que el servidor considera atmosfera.
	var suelo_a: float = PatchTerrain.surface_radius(d, R, SEED, SEA)
	var eje_a := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var tang_a := d.cross(eje_a).normalized()
	for alt in [180.0, 420.0, 590.0]:
		_shots.append(["30_cielo_%d" % int(alt), d * (suelo_a + alt),
			d * (suelo_a + alt) + d * 400.0 + tang_a * 190.0])

	# Dentro de un bosque (los arboles de la coleccion low-poly). Se busca
	# alrededor de d la mancha mas densa con la MISMA mascara que la siembra
	# (Bosques.gd); a ojo caia en pasto o en el mar.
	var Bosq = load("res://scripts/Bosques.gd")
	var flora_b = mat.get_shader_parameter("flora")
	var flora_v: float = float(flora_b) if flora_b != null else 1.0
	var r_mar_b := R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO
	var eje_b := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var tb := d.cross(eje_b).normalized()
	var bb := d.cross(tb)
	var mejor_b := 0.0
	var dir_b := Vector3.ZERO
	for jb in range(-30, 31):
		for ib in range(-30, 31):
			var nb := (d * R + tb * (ib * 100.0) + bb * (jb * 100.0)).normalized()
			var alt_b: float = PatchTerrain.surface_radius(nb, R, SEED, SEA) - r_mar_b
			var nrm_b: Vector3 = PatchTerrain.surface_normal_lod(nb, R, SEED, SEA, 0.0)
			var sl_b: float = Bosq.pendiente(nrm_b, nb)
			# Solana 0,3: la peor ladera razonable. Con 0 elegia sitios que, con el
			# sol de verdad, la siembra dejaba en pasto.
			var hum_b: float = Bosq.humedad(nb, R, alt_b, 0.3)
			var v_b: float = Bosq.bosque(nb, R, alt_b, sl_b, hum_b) * Bosq.templado(nb, R, flora_v)
			if v_b > mejor_b:
				mejor_b = v_b
				dir_b = nb
	if dir_b != Vector3.ZERO:
		print("[banco] bosque en %s (densidad %.2f)" % [dir_b, mejor_b])
		var sb: float = PatchTerrain.surface_radius(dir_b, R, SEED, SEA)
		var tb2 := dir_b.cross(eje_b).normalized()
		var d_pie := (dir_b * R - tb2 * 30.0).normalized()
		var p_pie := d_pie * (PatchTerrain.surface_radius(d_pie, R, SEED, SEA) + 1.8)
		# Mirando hacia FUERA del punto de mas densidad: la mancha se alarga por
		# ese lado (medido: mirando al centro, el arbol mas cercano quedaba a
		# la espalda, a 4,6 m).
		_shots.append(["40_bosque_pie", p_pie, p_pie - tb2 * 40.0 + d_pie * 3.0])
		var p_borde := (dir_b * R - tb2 * 140.0).normalized()
		var s_borde: float = PatchTerrain.surface_radius(p_borde, R, SEED, SEA)
		_shots.append(["41_bosque_cerca", p_borde * (s_borde + 25.0), dir_b * (sb + 4.0)])
		var p_aire := (dir_b * R - tb2 * 320.0).normalized()
		_shots.append(["42_bosque_aereo", p_aire * (sb + 160.0), dir_b * sb])
		# Arboles lejanos (ImpostoresArboles): el bosque visto desde 0,5-1,8 km.
		# El cuarto campo fuerza mirar al punto indicado aunque SOLO deje la
		# toma entre las primeras (ver _process).
		for lj in [["43_lejos_rasante", 700.0, 30.0, 0.0], ["44_lejos_400", 1300.0, 400.0, 0.0],
				["45_lejos_1200", 1500.0, 1200.0, 0.0]]:
			var p_lj := (dir_b * R - tb2 * float(lj[1])).normalized()
			var s_lj: float = PatchTerrain.surface_radius(p_lj, R, SEED, SEA)
			_shots.append([lj[0], p_lj * (s_lj + float(lj[2])), dir_b * (sb + 20.0), true])

	# Lado nocturno sobre una ciudad, para ver sus luces. La direccion se
	# elige de las propias ciudades: la que este mas de espaldas al sol.
	if _ciudades.size() > 0:
		var peor := 0
		var peor_luz := 2.0
		for k in range(_ciudades.size()):
			var cc: Dictionary = _ciudades[k]
			var ccd := Vector3(cc["nx"], cc["ny"], cc["nz"]).normalized()
			var lz: float = ccd.dot(-sun_dir)
			if lz < peor_luz:
				peor_luz = lz
				peor = k
		var cn: Dictionary = _ciudades[peor]
		_ciudad_noche = str(cn["name"])
		var cnd := Vector3(cn["nx"], cn["ny"], cn["nz"]).normalized()
		print("[banco] ciudad nocturna: %s (iluminacion %.2f)" % [cn["name"], peor_luz])
		for h in [2000.0, 6000.0]:
			_shots.append(["40_noche_%d" % int(h),
				cnd * (R + h), Vector3.ZERO])

		# Y de cerca, que es donde se juzga el aspecto nocturno: desde
		# 6000 la ciudad son cuarenta pixeles y cualquier cosa parece
		# bien. Estas dos son las tomas que hay que mirar.
		var deck_n: float = float(cn["deckRadius"])
		# Las distancias van EN FUNCION del radio de la ciudad. Fijas,
		# al triplicar la ciudad las tomas quedaban dentro de ella.
		var rc_n: float = float(cn.get("cityRadius", 900.0))
		var eje_cn := Vector3.UP if absf(cnd.y) < 0.9 else Vector3.RIGHT
		var lado_cn := cnd.cross(eje_cn).normalized()
		_shots.append(["41_noche_oblicua",
			cnd * (deck_n + rc_n * 0.6) + lado_cn * rc_n * 1.55, cnd * deck_n])
		# A 150 del centro la camara caia DENTRO de la primera fila de
		# edificios -empiezan en 144- y la foto era una ventana gigante.
		# Dentro de la pista (radio 110) esta garantizado que hay hueco.
		_shots.append(["42_noche_pista",
			cnd * (deck_n + 26.0) + lado_cn * 70.0, cnd * deck_n])
		# Sobre la ciudad, mirando a lo largo de una calle. La camara se
		# pone EN la calle, no donde caiga: hay que reconstruir la misma
		# base local que usa PlanetCity -si no, se acaba dentro de un
		# edificio y la foto es una ventana gigante-.
		var eje_l := Vector3.UP if absf(cnd.y) < 0.9 else Vector3.RIGHT
		var der_l := eje_l.cross(cnd).normalized()
		var fwd_l := cnd.cross(der_l)
		# MANZANA * 0.5: el eje de la primera calle.
		var calle := fwd_l * 60.0
		_shots.append(["44_noche_calle",
			cnd * (deck_n + 30.0) + der_l * (rc_n * 0.55) + calle,
			cnd * (deck_n + 34.0) - der_l * (rc_n * 0.9) + calle])
		# Entre las torres, a la altura a la que vuela el trafico.
		# Mirando A LO LARGO de la ciudad, no contra la primera torre:
		# la version anterior dejaba la camara pegada a una fachada y la
		# foto era un rectangulo oscuro con seis ventanas.
		var trav_cn := cnd.cross(lado_cn).normalized()
		_shots.append(["43_noche_entre_torres",
			cnd * (deck_n + 140.0) + lado_cn * 95.0,
			cnd * (deck_n + 100.0) - lado_cn * rc_n])

	# Tomas DENTRO de la losa de nubes (7300-7520), mirando al horizonte.
	# Es donde aparece el corte recto que hay que reproducir.
	var eje_n := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var horiz := d.cross(eje_n).normalized()
	for caso in [["10_bajo_nubes", 7270.0], ["11_en_nubes", 7360.0],
			["12_alto_nubes", 7470.0], ["13_sobre_nubes", 7600.0]]:
		var rr: float = caso[1]
		_shots.append([caso[0], d * rr, d * rr + horiz * 3000.0 - d * 120.0])

	# Tomas sobre la primera ciudad, que es lo que se quiere revisar.
	if _ciudades.size() > 0:
		# La ciudad mejor iluminada: mirar una en la cara nocturna solo
		# ensena las luces, y hay que revisar tambien el volumen de dia.
		var mejor := 0
		var mejor_luz := -2.0
		for k in range(_ciudades.size()):
			var cc: Dictionary = _ciudades[k]
			var ccd := Vector3(cc["nx"], cc["ny"], cc["nz"]).normalized()
			var luz: float = ccd.dot(-sun_dir)
			if luz > mejor_luz:
				mejor_luz = luz
				mejor = k
		print("[banco] ciudad elegida: %s (iluminacion %.2f)" % [_ciudades[mejor]["name"], mejor_luz])
		var c: Dictionary = _ciudades[mejor]
		_ciudad_dia = str(c["name"])
		var cd := Vector3(c["nx"], c["ny"], c["nz"]).normalized()
		var deck: float = float(c["deckRadius"])
		var rc: float = float(c.get("cityRadius", 900.0))
		_shots.append(["06_ciudad_aire", cd * (deck + rc * 3.0), cd * deck])
		# Oblicua: es la que ensena el volumen de los edificios. Mirando
		# de plano desde arriba solo se ven los tejados.
		var eje := Vector3.UP if absf(cd.y) < 0.9 else Vector3.RIGHT
		var costado := cd.cross(eje).normalized()
		_shots.append(["07_ciudad_cerca",
			cd * (deck + rc * 0.6) + costado * rc * 1.55, cd * deck])
		# Posado en la pista: a ras de cubierta, mirando al horizonte.
		var seed_v := Vector3.UP if absf(cd.y) < 0.9 else Vector3.RIGHT
		var lado := cd.cross(seed_v).normalized()
		_shots.append(["08_en_pista",
			cd * (deck + 26.0) + lado * 150.0, cd * deck])

		# Fachadas A PLENA LUZ, desde la calle. El banco tenia tomas
		# nocturnas de cerca -41 a 44- y ninguna diurna de cerca, y por
		# ese hueco se colo que los edificios no tuvieran ventanas de
		# dia: la retícula solo existia cuando emitia luz, asi que a
		# mediodia cada torre era un prisma de un solo color. De noche
		# estaba perfecto y en las fotos de dia la ciudad se veia a
		# cuarenta pixeles, donde no se nota.
		var eje_d := Vector3.UP if absf(cd.y) < 0.9 else Vector3.RIGHT
		var der_d := eje_d.cross(cd).normalized()
		var fwd_d := cd.cross(der_d)
		# El hangar, que ocupa el centro de la pista. Tres distancias:
		# desde el aire se juzga si el pozo se integra con la cubierta,
		# a ras se juzga el brocal, y dentro el interior.
		_shots.append(["60_hangar_aire", cd * (deck + 90.0) + lado * 70.0,
			cd * deck])
		# El hangar mide 18,6 de alto por su escala: a 2,5 son 46,5, con la
		# cubierta arriba y el suelo de la bahia abajo. Las tomas van en
		# unidades de MUNDO dentro de ese hueco. Multiplicar tambien la
		# profundidad por la escala dejo la camara 75 por debajo de la
		# cubierta, o sea bajo el suelo: la foto salio negra.
		var alto_h: float = load("res://scripts/HangarCiudad.gd").CIMA_MODELO 			* load("res://scripts/HangarCiudad.gd").ESCALA
		# A ras de cubierta la camara se plantaba encima de una marca de
		# aproximacion -7 de ancho por 1,2 de alto- y la foto era una cuña
		# blanca. Se sube por encima de ellas.
		_shots.append(["61_hangar_brocal", cd * (deck + 15.0) + lado * 52.0,
			cd * (deck - 8.0)])
		_shots.append(["62_hangar_dentro",
			cd * (deck - alto_h * 0.68) + lado * 26.0,
			cd * (deck - alto_h * 0.94)])

		_shots.append(["09_dia_calle",
			cd * (deck + 34.0) + der_d * (rc * 0.5) + fwd_d * 60.0,
			cd * (deck + 90.0) - der_d * (rc * 0.9) + fwd_d * 60.0])

	if OS.get_environment("AMBIENTE") == "1":
		_monta_ambiente(world, sun_dir)

	# PAISAJE=1: solo tomas de paisaje a ras de suelo, a varias horas.
	if OS.get_environment("PAISAJE") == "1":
		_shots = []
		_tomas_paisaje(sun_dir)
	# GIRO_NUBES=1: vuelta entera de la camara en un sitio de tarde, mirando
	# un poco por encima del horizonte. Caza un tono de nube que dependa del
	# rumbo de la mirada y no del sitio de la nube.
	if OS.get_environment("GIRO_NUBES") == "1":
		_shots = []
		_tomas_giro_nubes(sun_dir)
	# ROCAS=1: una ladera rocosa iluminada, a pie y a poca altura (las rocas
	# sembradas: RockForm, o el icosaedro de antes con SIN_ROCKFORM=1).
	if OS.get_environment("ROCAS") == "1":
		_shots = []
		_tomas_rocas(sun_dir)
	# MAR=1: solo tomas de mar abierto a varias horas y alturas.
	if OS.get_environment("MAR") == "1":
		_shots = []
		_tomas_mar(sun_dir)

	# FILTRO=<clave>: enciende uno de los filtros de imagen (F10) sobre
	# la escena COMPLETA -atmosfera, nubes y niebla volumetrica-. El
	# banco tests/filtros.gd solo tiene cajas opacas y un velo, y hay
	# fallos de un shader de pantalla que solo aparecen con las capas de
	# verdad del planeta.
	var filtro := OS.get_environment("FILTRO")
	if filtro != "":
		_post = load("res://scripts/PostProceso.gd").new()
		world.add_child(_post)
		_filtro = filtro
		_out_dir = "user://shots_filtro"
		DirAccess.make_dir_recursive_absolute(_out_dir)


# Tomas de PAISAJE: lo que se ve de pie o volando bajo, a distintas horas.
#
# El sol del sistema esta fijo, asi que la "hora" es el sitio: se barre la
# esfera buscando tierra firme con el sol a cada altura pedida sobre el
# horizonte (seno de la elevacion). En cada sitio, dos miradas: HACIA el
# sol (contraluz, donde las colinas quedan en capas de siluetas) y DE
# ESPALDAS (el paisaje iluminado de frente).
func _tomas_paisaje(sun_dir: Vector3) -> void:
	var to_sun := -sun_dir.normalized()
	var horas := [["mediodia", 0.75], ["tarde", 0.30], ["dorada", 0.08], ["ocaso", -0.03], ["noche", -0.35]]
	var r_mar: float = R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO
	for hora in horas:
		var objetivo: float = hora[1]
		var mejor_n := Vector3.ZERO
		var mejor_v := -1e9
		var pasos := 90
		for i in range(pasos):
			var y := -1.0 + 2.0 * (float(i) + 0.5) / float(pasos)
			var rr := sqrt(maxf(0.0, 1.0 - y * y))
			for j in range(pasos * 2):
				var a := TAU * float(j) / float(pasos * 2)
				var n := Vector3(rr * cos(a), y, rr * sin(a))
				var sa: float = n.dot(to_sun)
				if absf(sa - objetivo) > 0.03:
					continue
				var alto: float = PatchTerrain.surface_radius(n, R, SEED, SEA) - r_mar
				# Colinas: tierra firme bien por encima del mar, ni cumbre
				# nevada ni orilla. Se prefiere lo que tiene relieve delante.
				if alto < 25.0 or alto > 140.0:
					continue
				# Mejor pradera que nieve o roca: es el paisaje que se juzga.
				var comarca: Dictionary = load("res://scripts/AmbientePlaneta.gd").clasifica_comarca(n, SEED, SEA, R, 0.70)
				var v := -absf(alto - 70.0) + float(comarca.get("verde", 0.0)) * 200.0 - float(comarca.get("nieve", 0.0)) * 300.0
				if v > mejor_v:
					mejor_v = v
					mejor_n = n
		if mejor_n == Vector3.ZERO:
			print("[banco] sin sitio para la hora ", hora[0])
			continue
		var suelo: float = PatchTerrain.surface_radius(mejor_n, R, SEED, SEA)
		# Direccion horizontal hacia el sol en ese sitio.
		var sol_h := (to_sun - mejor_n * to_sun.dot(mejor_n))
		if sol_h.length() < 0.01:
			sol_h = mejor_n.cross(Vector3.UP if absf(mejor_n.y) < 0.9 else Vector3.RIGHT)
		sol_h = sol_h.normalized()
		for mira in [["contraluz", 1.0], ["espaldas", -1.0]]:
			for alt in [2.0, 8.0, 60.0]:
				var pos: Vector3 = mejor_n * (suelo + alt)
				var dir: Vector3 = sol_h * float(mira[1])
				# Un poco por debajo del horizonte: el horizonte de un planeta
				# de 7 km cae enseguida.
				var mirar: Vector3 = pos + dir * 400.0 - mejor_n * (18.0 + alt * 0.35)
				_shots.append(["8_%s_%s_%d" % [hora[0], mira[0], int(alt)], pos, mirar, true])


func _tomas_rocas(sun_dir: Vector3) -> void:
	var to_sun := -sun_dir.normalized()
	var r_mar: float = R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO
	var Amb = load("res://scripts/AmbientePlaneta.gd")
	var cands: Array = []
	for i in range(110):
		var y := -1.0 + 2.0 * (float(i) + 0.5) / 110.0
		var rr := sqrt(maxf(0.0, 1.0 - y * y))
		for j in range(220):
			var a := TAU * float(j) / 220.0
			var n := Vector3(rr * cos(a), y, rr * sin(a))
			var luz := n.dot(to_sun)
			if luz < 0.45 or luz > 0.85:
				continue
			var alto: float = PatchTerrain.surface_radius(n, R, SEED, SEA) - r_mar
			if alto < 20.0:
				continue
			var nr: Vector3 = PatchTerrain.surface_normal_lod(n, R, SEED, SEA, 4.0)
			var pend := 1.0 - nr.dot(n)
			var com: Dictionary = Amb.clasifica_comarca(n, SEED, SEA, R, 0.70)
			if float(com.get("nieve", 0.0)) > 0.3:
				continue
			cands.append([-absf(pend - 0.06) * 12.0 + float(com.get("roca", 0.0)) + float(com.get("desierto", 0.0)) * 0.3, n, nr])
	cands.sort_custom(func(x, z): return x[0] > z[0])
	var hechos := 0
	for cd in cands:
		if hechos >= 2:
			break
		var n: Vector3 = cd[1]
		var nr: Vector3 = cd[2]
		var suelo: float = PatchTerrain.surface_radius(n, R, SEED, SEA)
		# Ladera abajo: horizontal hacia donde cae el terreno.
		var abajo := nr - n * nr.dot(n)
		if abajo.length() < 0.001:
			abajo = n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT)
		abajo = abajo.normalized()
		var lado := n.cross(abajo).normalized()
		print("[banco] rocas %d en (%.4f, %.4f, %.4f), nota %.2f, pendiente %.3f" % [hechos, n.x, n.y, n.z, float(cd[0]), 1.0 - nr.dot(n)])
		for caso in [["5m_abajo", 5.0, abajo, 0.5], ["5m_lado", 5.0, lado, 0.4], ["12m_abajo", 12.0, abajo, 0.9], ["5m_arriba", 5.0, -abajo, -0.6]]:
			var alt: float = caso[1]
			var pos := n * (suelo + alt)
			var dir: Vector3 = caso[2]
			_shots.append(["70_rocas%d_%s" % [hechos, caso[0]], pos, pos + dir * 60.0 - n * (alt * float(caso[3]) + 2.0), true])
		hechos += 1


func _tomas_giro_nubes(sun_dir: Vector3) -> void:
	var to_sun := -sun_dir.normalized()
	var r_mar: float = R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO
	var mejor_n := Vector3.ZERO
	var mejor_v := -1e9
	for i in range(90):
		var y := -1.0 + 2.0 * (float(i) + 0.5) / 90.0
		var rr := sqrt(maxf(0.0, 1.0 - y * y))
		for j in range(180):
			var a := TAU * float(j) / 180.0
			var n := Vector3(rr * cos(a), y, rr * sin(a))
			if absf(n.dot(to_sun) - 0.45) > 0.03:
				continue
			var alto: float = PatchTerrain.surface_radius(n, R, SEED, SEA) - r_mar
			if alto < 20.0:
				continue
			var v := -absf(alto - 60.0)
			if v > mejor_v:
				mejor_v = v
				mejor_n = n
	# Con AMBIENTE=1, en el desierto y con su niebla y su calima puestas.
	var amb = _amb_por_toma.get("50_desierto_rasante")
	if amb != null:
		mejor_n = amb["arriba"]
	var suelo: float = PatchTerrain.surface_radius(mejor_n, R, SEED, SEA)
	var sol_h := (to_sun - mejor_n * to_sun.dot(mejor_n)).normalized()
	var lado := mejor_n.cross(sol_h).normalized()
	var pos: Vector3 = mejor_n * (suelo + 25.0)
	for k in range(12):
		var ang := TAU * float(k) / 12.0
		var dir: Vector3 = sol_h * cos(ang) + lado * sin(ang)
		_shots.append(["G_%03d" % int(round(rad_to_deg(ang))), pos, pos + dir * 400.0 + mejor_n * 60.0, true])
		if amb != null:
			var a2: Dictionary = amb.duplicate()
			a2["alt"] = 25.0
			_amb_por_toma["G_%03d" % int(round(rad_to_deg(ang)))] = a2


# Tomas de MAR ABIERTO: mismo criterio que las de paisaje (la hora es el
# sitio), pero buscando agua de al menos 30 m de fondo y sin tierra cerca.
func _tomas_mar(sun_dir: Vector3) -> void:
	var to_sun := -sun_dir.normalized()
	var horas := [["mediodia", 0.75], ["tarde", 0.30], ["dorada", 0.08], ["noche", -0.35]]
	var amp := R * PatchTerrain.AMPLITUDE_RATIO
	for hora in horas:
		var objetivo: float = hora[1]
		var mejor_n := Vector3.ZERO
		var mejor_v := -1e9
		var pasos := 90
		for i in range(pasos):
			var y := -1.0 + 2.0 * (float(i) + 0.5) / float(pasos)
			var rr := sqrt(maxf(0.0, 1.0 - y * y))
			for j in range(pasos * 2):
				var a := TAU * float(j) / float(pasos * 2)
				var n := Vector3(rr * cos(a), y, rr * sin(a))
				if absf(n.dot(to_sun) - objetivo) > 0.03 or absf(n.y) > 0.75:
					continue
				var fondo: float = (SEA - PatchTerrain.elevation(n, SEED)) * amp
				if fondo < 30.0:
					continue
				var v := -absf(fondo - 60.0)
				if v > mejor_v:
					mejor_v = v
					mejor_n = n
		if mejor_n == Vector3.ZERO:
			print("[banco] sin mar para la hora ", hora[0])
			continue
		var r_mar: float = PatchTerrain.surface_radius(mejor_n, R, SEED, SEA)
		var sol_h := (to_sun - mejor_n * to_sun.dot(mejor_n))
		if sol_h.length() < 0.01:
			sol_h = mejor_n.cross(Vector3.UP if absf(mejor_n.y) < 0.9 else Vector3.RIGHT)
		sol_h = sol_h.normalized()
		for mira in [["contraluz", 1.0], ["espaldas", -1.0]]:
			for alt in [2.0, 20.0, 120.0]:
				var pos: Vector3 = mejor_n * (r_mar + alt)
				var dir: Vector3 = sol_h * float(mira[1])
				var mirar: Vector3 = pos + dir * 400.0 - mejor_n * (10.0 + alt * 0.6)
				_shots.append(["9_%s_%s_%d" % [hora[0], mira[0], int(alt)], pos, mirar, true])


# AMBIENTE=1: niebla y particulas del bioma, y una pasada rasante sobre
# el agua con salpicadura.
#
# Las direcciones NO estan escritas a mano: se buscan barriendo la
# esfera, porque cada mundo tiene sus desiertos donde los tiene y una
# direccion fija que valga para Jita cae en el oceano de Aura. Y se
# exige ademas que el sitio este ILUMINADO: una niebla naranja
# fotografiada en la cara nocturna es un rectangulo negro.
func _monta_ambiente(world: Node3D, sun_dir: Vector3) -> void:
	var Ambiente = load("res://scripts/AmbientePlaneta.gd")
	_ambiente = Ambiente.new()
	world.add_child(_ambiente)
	_salpica = load("res://scripts/SalpicaduraAgua.gd").new()
	world.add_child(_salpica)

	var linea: float = 0.80 if OS.get_environment("VOLCANICO") == "1" else 0.70
	var volcanico := OS.get_environment("VOLCANICO") == "1"

	var mejor := {"nieve": {"v": -1.0, "n": Vector3.UP},
		"desierto": {"v": -1.0, "n": Vector3.UP},
		"agua": {"v": -1.0, "n": Vector3.UP},
		"verde": {"v": -1.0, "n": Vector3.UP}}
	var pasos := 70
	for i in range(pasos):
		var y := -1.0 + 2.0 * (float(i) + 0.5) / float(pasos)
		var rr := sqrt(maxf(0.0, 1.0 - y * y))
		for j in range(pasos * 2):
			var a := TAU * float(j) / float(pasos * 2)
			var n := Vector3(rr * cos(a), y, rr * sin(a))
			# El sol viene EN la direccion sun_dir, asi que un punto
			# esta iluminado cuando su normal se opone a ella.
			var luz: float = n.dot(-sun_dir)
			if luz < 0.35:
				continue
			var p: Dictionary = Ambiente.clasifica_comarca(n, SEED, SEA, R, linea)
			for k in mejor:
				var v: float = float(p[k]) * luz
				if v > float(mejor[k]["v"]):
					mejor[k] = {"v": v, "n": n, "pesos": p}

	for k in ["nieve", "desierto", "agua", "verde"]:
		var m: Dictionary = mejor[k]
		if float(m["v"]) < 0.0:
			print("[banco] sin sitio iluminado de ", k)
			continue
		var n: Vector3 = m["n"]
		var suelo: float = PatchTerrain.surface_radius(n, R, SEED, SEA)
		var eje := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
		var fwd := n.cross(eje).normalized()
		print("[banco] %s en (%.4f, %.4f, %.4f), luz %.2f" % [k, n.x, n.y, n.z, float(m["v"])])

		# Rasante y a media altura: la niebla se juzga mirando AL
		# HORIZONTE, que es donde se acumula el camino optico. De frente
		# al suelo apenas se atraviesa aire y no se ve nada.
		for caso in [["50_%s_rasante" % k, 26.0], ["51_%s_media" % k, 130.0]]:
			var alt: float = caso[1]
			var pos := n * (suelo + alt)
			_shots.append([caso[0], pos, pos + fwd * 2200.0 - n * (alt * 0.55)])
			_amb_por_toma[caso[0]] = {"pesos": m["pesos"], "arriba": n,
				"volcanico": volcanico, "salpica": 0.0, "alt": alt}

		# Y una desde arriba, para ver la calima del bioma teñir el
		# paisaje entero en aproximacion.
		var nombre := "52_%s_aproximacion" % k
		# Se mira al SUELO por delante, no al horizonte: apuntando a 3000
		# u la toma salia encuadrando el limbo del planeta y el espacio,
		# donde no hay ni bioma ni calima que juzgar.
		# 250 u, no 900. La losa de nubes va de 7300 a 7520 y el suelo de
		# estos biomas anda por 7160: a 900 la camara sale POR ENCIMA de
		# las nubes y la foto es un mar de algodon, sin bioma ni calima
		# que juzgar.
		_shots.append([nombre, n * (suelo + 250.0), n * suelo + fwd * 700.0])
		_amb_por_toma[nombre] = {"pesos": m["pesos"], "arriba": n,
			"volcanico": volcanico, "salpica": 0.0, "alt": 250.0}

	# Rasante sobre el agua, con salpicadura: es la unica toma en que la
	# espuma y las gotas del cristal tienen sentido.
	var ma: Dictionary = mejor["agua"]
	if float(ma["v"]) >= 0.0:
		var na: Vector3 = ma["n"]
		var suelo_a2: float = PatchTerrain.surface_radius(na, R, SEED, SEA)
		var eje_a2 := Vector3.UP if absf(na.y) < 0.9 else Vector3.RIGHT
		var fwd_a := na.cross(eje_a2).normalized()
		var pos_a := na * (suelo_a2 + 12.0)
		_shots.append(["53_agua_salpicadura", pos_a, pos_a + fwd_a * 2200.0 - na * 5.0])
		_amb_por_toma["53_agua_salpicadura"] = {"pesos": ma["pesos"], "arriba": na,
			"volcanico": volcanico, "salpica": 1.0, "alt": 12.0}

	# TEMPORAL: mismo sitio que el rasante de pradera, pero con el radio
	# de aparicion de la fauna reducido a unos pocos metros -solo para
	# esta verificacion- asi seguro que cae dentro del encuadre.
	var mv: Dictionary = mejor["verde"]
	if float(mv["v"]) >= 0.0:
		var nv: Vector3 = mv["n"]
		var suelo_v: float = PatchTerrain.surface_radius(nv, R, SEED, SEA)
		var eje_v := Vector3.UP if absf(nv.y) < 0.9 else Vector3.RIGHT
		var fwd_v := nv.cross(eje_v).normalized()
		var pos_v := nv * (suelo_v + 6.0)
		_shots.append(["99_fauna_cerca", pos_v, pos_v + fwd_v * 15.0 - nv * 3.0])

# Tiñe las DOS capas del planeta: el parche cercano y la esfera lejana.
# Son materiales distintos con el mismo shader, y teñir solo uno deja
# ver el relevo entre ambas como una linea de color.
func _calima(c: Color) -> void:
	if _surface and _surface.has_method("set_calima"):
		_surface.set_calima(c)
	if _far:
		var m := _far.material_override as ShaderMaterial
		if m:
			m.set_shader_parameter("haze_color", c)


func _tipo() -> String:
	if OS.get_environment("VOLCANICO") == "1":
		return "volcanic"
	if OS.get_environment("CANYON") == "1":
		return "canyon"
	return "terrestrial"


func _profile(mat: ShaderMaterial, sun_dir: Vector3) -> void:
	mat.set_shader_parameter("planet_radius", R)
	# Los colores del cielo, de la MISMA funcion que usa el juego: la bruma
	# del terreno sale de ellos.
	var cielo_p: Array = load("res://scripts/ShipController.gd").colores_cielo(_tipo())
	mat.set_shader_parameter("atmo_color", cielo_p[0])
	mat.set_shader_parameter("sunset_color", cielo_p[1])
	mat.set_shader_parameter("cp_fisico", OS.get_environment("SIN_CIELO_FISICO") != "1")
	mat.set_shader_parameter("terrain_seed", SEED)
	load("res://scripts/OlasMar.gd").aplica(mat, SEED, R)
	mat.set_shader_parameter("sea_level", SEA)
	mat.set_shader_parameter("detail_strength", 1.0)
	mat.set_shader_parameter("sun_direction", sun_dir)
	# Sombras de nubes: los mismos numeros que usa la capa que las dibuja.
	if OS.get_environment("VOLUMETRICAS") == "1":
		var NubesTex = load("res://scripts/CloudNoise.gd")
		mat.set_shader_parameter("cloud_shape", NubesTex.shape_texture())
		mat.set_shader_parameter("cloud_shadow", 0.85)
		mat.set_shader_parameter("cloud_bottom", 7300.0)
		mat.set_shader_parameter("cloud_top", 7520.0)
		mat.set_shader_parameter("cloud_shape_scale", 1500.0)
		# La MISMA cobertura que la capa que dibuja las nubes: si difieren,
		# la sombra cae donde no hay nube y la prueba enseña un fallo que
		# no existe en el juego.
		var cob_t := OS.get_environment("COBERTURA")
		mat.set_shader_parameter("cloud_coverage",
			float(cob_t) if cob_t != "" else 0.55)
		mat.set_shader_parameter("cloud_seed", SEED * 2.3)
		# Luces de ciudad, leidas del mismo volcado del servidor.
		var ruta_c := OS.get_environment("CIUDADES")
		if ruta_c != "":
			var fc := FileAccess.open(ruta_c, FileAccess.READ)
			if fc:
				var lista_c = JSON.parse_string(fc.get_as_text())
				if lista_c is Array:
					var luces_t: Array[Plane] = []
					for c in lista_c:
						var dv := Vector3(c["nx"], c["ny"], c["nz"]).normalized()
						luces_t.append(Plane(dv, float(c["cityRadius"]) * 2.4))
					mat.set_shader_parameter("city_count", luces_t.size())
					mat.set_shader_parameter("city_lights", luces_t)
		mat.set_shader_parameter("cloud_shadow_floor",
			0.0 if OS.get_environment("SOMBRA_DURA") == "1" else 0.46)
	# La paleta del suelo, de la MISMA funcion que usa el juego. La copia a
	# mano que habia aqui se quedo atras: el planeta volcanico salia con
	# praderas verdes.
	var paleta: Dictionary = load("res://scripts/ShipController.gd").paleta_suelo(_tipo())
	for clave in paleta:
		mat.set_shader_parameter(clave, paleta[clave])


# Tomas de plaza y de calle de la ciudad de dia y de la de noche, con el terreno del planeta.
func _anade_tomas_plaza() -> void:
	for par in [["dia", _ciudad_dia], ["noche", _ciudad_noche]]:
		var holder := _nodo_ciudades.get_node_or_null("Ciudad_" + str(par[1])) as Node3D
		if holder == null or not holder.has_meta("plazas"):
			continue
		var plazas: Array = holder.get_meta("plazas")
		if plazas.is_empty():
			continue
		var mejor: Vector3 = plazas[0]
		for p in plazas:
			if Vector2(p.x, p.z).length() < Vector2(mejor.x, mejor.z).length():
				mejor = p
		var dc := Vector2(mejor.x, mejor.z).normalized()
		var fuera := Vector3(dc.x, 0.0, dc.y)
		var lat := Vector3(-dc.y, 0.0, dc.x)
		var arriba := Vector3.UP
		var t: String = par[0]
		_shots.append(["7_plaza_%s_suelo" % t, holder.to_global(mejor + lat * 46.0 + arriba * 3.0 + fuera * 6.0), holder.to_global(mejor + arriba * 5.0)])
		_shots.append(["7_plaza_%s_centro" % t, holder.to_global(mejor + lat * 26.0 + arriba * 4.0), holder.to_global(mejor + arriba * 6.0)])
		_shots.append(["7_plaza_%s_aerea" % t, holder.to_global(mejor + fuera * 260.0 + arriba * 230.0), holder.to_global(mejor + arriba * 4.0)])
		_shots.append(["7_calle_%s" % t, holder.to_global(Vector3(270.0, 4.0, 60.0)), holder.to_global(Vector3(500.0, 6.0, 60.0))])
		_shots.append(["7_calle_%s_alta" % t, holder.to_global(Vector3(280.0, 30.0, 80.0)), holder.to_global(Vector3(480.0, 2.0, 60.0))])


func _process(_delta: float) -> bool:
	# SOLO=<prefijo>: recorta la lista a las tomas que interesan. La
	# tanda completa son cuarenta fotos y varios minutos; revisando un
	# solo efecto, esperar a las otras treinta y cinco no aporta nada.
	if not _filtrado:
		_filtrado = true
		var pref := OS.get_environment("SOLO")
		if pref != "":
			var quedan: Array = []
			for s in _shots:
				if str(s[0]).begins_with(pref):
					quedan.append(s)
			_shots = quedan
			print("[banco] SOLO=%s -> %d tomas" % [pref, _shots.size()])

	if _post and _filtro != "" and not _post.get("_encendido_banco"):
		# Se enciende una vez, cuando el panel ya existe.
		_post.activa(_filtro, true)
		_post.set("_encendido_banco", true)

	if _idx >= _shots.size() and not _plazas_hechas and _nodo_ciudades != null:
		_plazas_hechas = true
		# Esperar a que las ciudades terminen de construirse (ya lo habran hecho tras tantas tomas).
		_anade_tomas_plaza()
	if _idx >= _shots.size():
		print("LISTO ", ProjectSettings.globalize_path(_out_dir))
		return true

	var shot: Array = _shots[_idx]
	if _wait == 0:
		var pos: Vector3 = shot[1]
		var look: Vector3 = shot[2]
		# Vertical local del punto. Se guarda aparte: el guard contra el
		# look_at degenerado la sobrescribia y las tomas rasantes acababan
		# apuntando al espacio, saliendo negras.
		var radial := pos.normalized()
		if _idx >= 5 or shot.size() > 3:   # ciudades, nubes, paisaje: se mira al punto indicado
			# Tomas de ciudad: se mira al punto indicado, con la vertical
			# local como arriba.
			var radial2 := pos.normalized()
			_cam.look_at_from_position(pos, look, radial2)
		elif _idx >= 3:
			# Rasante: horizonte por delante, no el centro del planeta.
			var seed_v := Vector3.UP if absf(radial.y) < 0.9 else Vector3.RIGHT
			var fwd := radial.cross(seed_v).normalized()
			var tilt: float = -0.12 if _idx == 4 else -0.35
			_cam.look_at_from_position(pos, pos + fwd + radial * tilt, radial)
		else:
			var up := radial
			var dir := (look - pos).normalized()
			if absf(dir.dot(up)) > 0.999:
				up = Vector3.RIGHT if absf(radial.x) < 0.9 else Vector3.FORWARD
			_cam.look_at_from_position(pos, look, up)
	# La lluvia cae hacia el centro del planeta, asi que su vertical
	# depende de DONDE este la camara: se refresca en cada toma.
	if _lluvia:
		# Aguacero fijo, PERO respetando los techos, con la misma regla
		# que usa el juego (ShipController._a_cubierto). Forzarlo a 1 sin
		# mas -que era lo que habia- daba una foto con lluvia dentro del
		# hangar tanto si el codigo lo arreglaba como si no.
		var f := 1.0
		if _ciudades.size() > 0:
			for cc in _ciudades:
				var ccd := Vector3(cc["nx"], cc["ny"], cc["nz"]).normalized()
				# Solo la ciudad bajo la camara.
				if ccd.dot(_cam.global_position.normalized()) < 0.999:
					continue
				var cubierta: float = float(cc["deckRadius"])
				f = minf(f, 1.0 - clampf(
					(cubierta - _cam.global_position.length()) / 6.0, 0.0, 1.0))
		_lluvia.set_lluvia(f, _cam.global_position.normalized(), true)

	# Ambiente del bioma. `inmediato` salta el suavizado de 3,5 s: sin
	# el, la foto se dispara con la niebla al 5% y sale despejado.
	if _ambiente:
		var nombre: String = shot[0]
		if _amb_por_toma.has(nombre):
			var a: Dictionary = _amb_por_toma[nombre]
			# La ALTITUD de la toma, no cero. Pasando cero, la toma de
			# aproximacion a 900 u salia con el ambiente a plena carga:
			# el cielo entero marron y la arena volando a esa altura,
			# que es justo lo que el techo de altitud existe para evitar.
			_ambiente.set_ambiente(a["pesos"], float(a["alt"]), a["arriba"],
				a["volcanico"], true)
			# La calima del shader de biomas, igual que hace
			# ShipController.tinta_calima en el juego. Es la mitad de
			# largo alcance del efecto: sin ella el banco solo probaba
			# la niebla cercana y la de aproximacion no se veia.
			_calima(Color(0.30, 0.52, 0.82).lerp(
				_ambiente.calima(), _ambiente.fuerza() * 0.8))
			if _salpica:
				# `en_cabina` a cierto: es la unica forma de ver las
				# gotas del cristal en un banco que no monta la cabina.
				_salpica.set_salpicadura(float(a["salpica"]),
					a["arriba"], float(a["salpica"]) > 0.0, true)
		else:
			_ambiente.apaga()
			if _salpica:
				_salpica.set_salpicadura(0.0, _cam.global_position.normalized(), false, true)

	if _luz:
		_luz.actualiza(_cam.global_position, Vector3.ZERO, R, _tipo(), SEA)

	# El banco se TELETRANSPORTA de toma en toma: con el fundido de entrada
	# de lo sembrado (0,8 s) la foto saldria con todo a medio aparecer. En el
	# juego se llega volando y el fundido es justo lo que se quiere.
	for m in _surface._mats_sembrado:
		m.set_shader_parameter("fundido_entrada", 0.001)
	# Y el salto de una toma a otra no es velocidad: sin esto el fundido por
	# distancia se acortaba como si se volara a 400 m/s.
	_surface._vel_camara = 0.0
	_surface._fade_fin = 0.0
	# Lo mismo con el borde de los arboles lejanos, que crece a 200 m/s.
	if _surface.get("_impostores"):
		_surface._impostores._fuera_fin = 0.0

	# El parche se construye en segundo plano, asi que hay que dejarle
	# fotogramas para llegar. Se le pregunta cada uno.
	_surface.update_for_viewer(_cam.global_position)
	if _fauna:
		# Banco sin Node.process, asi que no hay delta real: un valor fijo
		# alcanza para que la fauna se coloque y ande un poco antes de la foto.
		_fauna.update_for_viewer(_cam.global_position, 1.0 / 60.0)
	# TEMPORAL: para verificar el aspecto de la fauna sin rocas ni
	# vegetacion estorbando en la misma foto.
	if OS.get_environment("SOLO_FAUNA") == "1" and _surface:
		if _surface._mm_roca: _surface._mm_roca.visible = false
		if _surface._mm_veg: _surface._mm_veg.visible = false

	_wait += 1
	var alt_aqui: float = _cam.global_position.length() - PatchTerrain.surface_radius(
		_cam.global_position.normalized(), R, SEED, SEA)
	var necesita_parche: bool = alt_aqui < 2600.0
	# Con lluvia hacen falta muchos mas fotogramas. Las gotas viven en
	# espacio de MUNDO, asi que cada vez que este banco teletransporta la
	# camara a la toma siguiente deja atras toda la lluvia ya emitida y
	# el volumen hay que volver a llenarlo. En el juego no pasa: alli la
	# camara se mueve seguida. Con 6 fotogramas salian cuatro gotas y
	# parecia que la lluvia no funcionaba.
	var minimo := 130 if _lluvia else 6
	# La niebla volumetrica es TEMPORAL: reproyecta el fotograma
	# anterior. Teletransportar la camara la deja llena de la niebla del
	# sitio anterior, y con seis fotogramas la foto sale con el color del
	# bioma de la toma de antes.
	if _ambiente:
		minimo = maxi(minimo, 50)
	if _wait < minimo or (necesita_parche and not _surface._has_patch and _wait < 400):
		return false
	# Los arboles se siembran en una tarea aparte, DESPUES del parche: sin
	# esperarla, la foto salia sin bosque aunque en el juego lo hubiera.
	if necesita_parche and (_surface._sembrado_task != -1 or _surface._build_task != -1 or _surface._pasto_task != -1) and _wait < 900:
		_siembra_lista_ms = 0
		return false
	# Y lo recien sembrado entra fundiendose (fundido_entrada, 0,8 s): con la
	# foto en el mismo fotograma de la siembra, los arboles cercanos -los del
	# ultimo lote- salian invisibles. Medido: nacimiento 4,0 y reloj 4,0.
	if necesita_parche and _wait < 900:
		if _siembra_lista_ms == 0:
			_siembra_lista_ms = Time.get_ticks_msec()
		if Time.get_ticks_msec() - _siembra_lista_ms < 1100:
			return false

	if OS.get_environment("MEDIR") == "1" and _med_n < 120:
		if _med_n >= 20:
			_med_acum += RenderingServer.viewport_get_measured_render_time_gpu(get_root().get_viewport_rid())
		_med_n += 1
		if _med_n == 120:
			_med_ms = _med_acum / 100.0
		return false
	# Diagnostico del parche: sin esto una foto negra no dice si falla
	# la malla, la camara o el material.
	var patch := _surface.get_child(0) as MeshInstance3D
	var nverts := 0
	if patch and patch.mesh:
		nverts = patch.mesh.get_surface_count()
		if nverts > 0:
			nverts = patch.mesh.surface_get_array_len(0)
	print("   parche visible=%s verts=%d  esfera visible=%s  cam=%.1f  mira=%s" % [
		str(patch.visible if patch else false), nverts,
		str(_far.visible), _cam.global_position.length(),
		str(-_cam.global_transform.basis.z)])

	var img := get_root().get_texture().get_image()
	var path := "%s/%s.png" % [_out_dir, shot[0]]
	# DOBLE=1: una segunda foto del MISMO encuadre 1,5 s despues, para ver
	# que se mueve solo (viento en arboles y pasto, olas).
	if OS.get_environment("DOBLE") == "1":
		if not _doble_pendiente:
			img.save_png(path)
			_doble_pendiente = true
			_doble_hasta = Time.get_ticks_msec() + 1500
			return false
		if Time.get_ticks_msec() < _doble_hasta:
			return false
		_doble_pendiente = false
		path = "%s/%s_b.png" % [_out_dir, shot[0]]
	img.save_png(path)
	var alt: float = _cam.global_position.length() - PatchTerrain.surface_radius(
		_cam.global_position.normalized(), R, SEED, SEA)
	print("[foto] %s  altitud=%.1f" % [shot[0], alt])
	if _med_ms >= 0.0:
		print("   GPU media %.2f ms (100 fotogramas)" % _med_ms)
	_med_n = 0
	_med_acum = 0.0
	_med_ms = -1.0
	var imp = _surface.get("_impostores")
	if imp:
		print("   lejanos: listo=%s caras=%d %d bloques, borde %.0f m, horneado %.0f ms" % [str(imp.listo), imp.caras_activas, imp.bloques_usados, imp._fuera_fin, imp.ms_horneado])
		if OS.get_environment("IMPOSTORES_PARAMS") == "1":
			for pn in ["n_pino", "esp_pino", "n_fron", "esp_fron", "n_otono", "n_grupo_pino", "grupo_pino", "esp_lado", "atlas_rows"]:
				print("   param ", pn, " = ", imp._mat.get_shader_parameter(pn))
		if imp.atlas_color and not FileAccess.file_exists("%s/atlas_lejanos.png" % _out_dir):
			var at: Image = imp.atlas_color.duplicate()
			at.clear_mipmaps()
			at.save_png("%s/atlas_lejanos.png" % _out_dir)
			print("   atlas %s, pixel centro casilla 0: %s" % [at.get_size(), at.get_pixel(64, 100)])
	if _surface._mm_pino:
		var n_esp := 0
		var d_min := INF
		var hacia := 0.0
		for c_esp in _surface._clases_especie:
			var mm_e: MultiMesh = (_surface._mm_bx[c_esp] as MultiMeshInstance3D).multimesh
			n_esp += mm_e.instance_count
			for ie in range(mm_e.instance_count):
				var pe: Vector3 = (_surface as Node3D).to_global(mm_e.get_instance_transform(ie).origin)
				var de := pe.distance_to(_cam.global_position)
				if de < d_min:
					d_min = de
					hacia = (pe - _cam.global_position).normalized().dot(-_cam.global_transform.basis.z)
		if shot[0].begins_with("40") and n_esp > 0:
			print("   arbol mas cercano a %.1f m (coseno con la mirada %.2f)" % [d_min, hacia])
		var n_arbusto := 0
		for c_arb in _surface._clases_arbusto:
			n_arbusto += (_surface._mm_bx[c_arb] as MultiMeshInstance3D).multimesh.instance_count
		print("   arboles: %d pinos + %d frondosos + %d de la coleccion + %d arbustos, siembra %.0f ms, GPU %.2f ms/fotograma" % [
			_surface._mm_pino.multimesh.instance_count,
			_surface._mm_frondoso.multimesh.instance_count, n_esp, n_arbusto, _surface.arb_ms,
			RenderingServer.viewport_get_measured_render_time_gpu(get_root().get_viewport_rid())])
	_idx += 1
	_wait = 0
	_siembra_lista_ms = 0
	return false
