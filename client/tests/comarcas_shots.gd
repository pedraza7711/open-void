extends SceneTree

# Banco de fotos de las COMARCAS (BiomasExtra.gd) en Rens VI tal como lo
# define el servidor: radio 21000, semilla 19.4, mar 0.35.
#
# Cada comarca se BUSCA barriendo la esfera (iluminada, tierra firme, con
# la comarca mandando de verdad), no se lleva escrita: si cambia el
# reparto, el banco sigue encontrandolas.
#
# Mismo montaje de luz y entorno que planet_shots.gd (calcado de Main.tscn).
#
#   SOLO=<prefijo>  solo las tomas que empiezan asi (p.ej. SOLO=setas)
#   SIN_EXTRA=1     el mismo planeta SIN comarcas, para el antes/despues
#   NOCHE=1         cada comarca en la cara NOCTURNA (la estrella esta fija:
#                   la noche es un sitio, no una hora), mas una toma al cielo
#   SIN_NOCHE_VIVA=1 apaga brillo, luciernagas y aurora (el antes de NOCHE=1)
#   REACCIONES=1    el suelo reacciona: polvo bajo una nave que flota, hierba
#                   apartada por el piloto y por el chorro, huellas, ondas.
#                   Nave y planeta de mentira con lo que leen SonidoAmbiente y
#                   ReaccionesSuelo; las pisadas se emiten a mano (sin fisica
#                   no hay is_on_floor).
#   RASANTE=1       (con REACCIONES=1) vuelo rasante sobre el mar: cola de
#                   agua, rebufo y estela, con la nave moviendose de verdad
#                   (persecucion, de lado, cenital, lento, alto, cono).
#   CLIMA=1         fuerza el episodio de clima de cada comarca (tormenta,
#                   llovizna, ventisca) en las tomas de comarca
#   CRISTAL=1       pone escarcha / polvo / esporas en el cristal de cabina
#                   sobre la toma a ras de suelo de su comarca
#   COSTA=1         (con REACCIONES=1) rociones en una orilla iluminada
#   VUELO2=1        (con RASANTE=1 REACCIONES=1) vortices en un giro cerrado,
#                   bandadas sobre la sabana, sombra de apoyo y rayos de sol

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const BX = preload("res://scripts/BiomasExtra.gd")
const Ambiente = preload("res://scripts/AmbientePlaneta.gd")

# RADIO=<m>: otro tamaño de planeta (el centro sigue en el origen, asi que
# la camara en el suelo queda a RADIO del centro del mapa: prueba tambien la
# precision de las coordenadas).
var R := float(OS.get_environment("RADIO")) if OS.get_environment("RADIO") != "" else 21000.0
const SEED := 19.4
const SEA := 0.35
var K := R / 7000.0

var _extra := true
var _reac := false
var _nave_falsa: Node3D = null
var _piloto_falso: CharacterBody3D = null
var _sonido: Node = null
var _reacciones: Node = null
# Fotograma en que el parche y la siembra quedaron listos en la toma
# actual (-1: aun no). Las pisadas se cuentan desde ahi: emitidas antes, las
# ondas (1,4 s) ya habian desaparecido cuando se hacia la foto.
var _listo_desde := -1
var _rasante := false
var _clima := false
var _cristal := false
var _costa := false
var _salpica: Node = null
var _rompiente: Node = null
var _vuelo2 := false
var _estrella: DirectionalLight3D = null
var _extras: Dictionary = {}
var _estela: Node = null
var _t_vuelo := 0.0
var _noche := false
var _viva := true
var _out_dir := "user://shots_comarcas"
var _shots := []
var _idx := 0
var _wait := 0
var _cam: Camera3D
var _surface: Node3D
var _far: MeshInstance3D
var _atmo_mat: ShaderMaterial
var _atmo_base: Color
var _ambiente: Node3D
var _luz: Node = null
var _amb_por_toma: Dictionary = {}
var _filtrado := false


func _initialize() -> void:
	_extra = OS.get_environment("SIN_EXTRA") != "1"
	# COMARCAS=<json de perfil.comarcas>: las de una receta (con RADIO, el
	# reparto de su tamaño) en vez de las cinco de siempre.
	if OS.get_environment("COMARCAS") != "":
		BX.registra(SEED, R, JSON.parse_string(OS.get_environment("COMARCAS")))
	_noche = OS.get_environment("NOCHE") == "1"
	_reac = OS.get_environment("REACCIONES") == "1"
	_rasante = _reac and OS.get_environment("RASANTE") == "1"
	_clima = OS.get_environment("CLIMA") == "1"
	_cristal = OS.get_environment("CRISTAL") == "1"
	_costa = _reac and OS.get_environment("COSTA") == "1"
	_vuelo2 = _rasante and OS.get_environment("VUELO2") == "1"
	_viva = OS.get_environment("SIN_NOCHE_VIVA") != "1"
	if not _extra:
		_out_dir = "user://shots_comarcas_sin"
	if _noche:
		_out_dir = "user://shots_comarcas_noche" + ("" if _viva else "_sin")
	if _reac:
		_out_dir = "user://shots_reacciones"
	if _rasante:
		_out_dir = "user://shots_rasante"
	if _vuelo2:
		_out_dir = "user://shots_vuelo2"
	if _clima:
		_out_dir = "user://shots_clima"
	if _cristal:
		_out_dir = "user://shots_cristal"
	if _costa:
		_out_dir = "user://shots_costa"
	# SALIDA=<carpeta de user://>: para no pisar una tanda con otra.
	if OS.get_environment("SALIDA") != "":
		_out_dir = "user://" + OS.get_environment("SALIDA")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var vp := get_root()
	vp.size = Vector2i(1280, 720)

	var world := Node3D.new()
	vp.add_child(world)

	var star := DirectionalLight3D.new()
	star.name = "StarLight"
	star.light_color = Color(1.0, 0.96, 0.89)
	star.light_energy = 2.6
	star.light_specular = 1.2
	star.shadow_enabled = true
	star.shadow_bias = 0.04
	star.shadow_normal_bias = 1.5
	star.directional_shadow_max_distance = 400.0
	star.light_volumetric_fog_energy = 0.5
	world.add_child(star)
	star.rotation_degrees = Vector3(-35.0, 28.0, 0.0)
	_estrella = star
	var sun_dir: Vector3 = -Basis.from_euler(star.rotation).z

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
	e.tonemap_white = 6.0
	e.glow_enabled = true
	e.glow_normalized = true
	e.glow_intensity = 0.75
	e.glow_strength = 1.0
	e.glow_bloom = 0.05
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.glow_hdr_threshold = 0.95
	e.glow_hdr_scale = 2.0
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

	_luz = load("res://scripts/LuzSitio.gd").new()
	_luz.automatico = false
	world.add_child(_luz)
	_luz.configura(star, fill, rim, e)

	# --- Cuerpo ---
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
	mat.set_shader_parameter("normal_eps", 90.0 * K)
	mat.set_shader_parameter("grain_scale", 260.0)
	mat.set_shader_parameter("mesh_cell_size", TAU * R / 384.0)
	mi.material_override = mat
	world.add_child(mi)
	_far = mi

	# --- Atmosfera (las mismas cuentas que ShipController, a escala) ---
	var at := MeshInstance3D.new()
	var as_ := SphereMesh.new()
	as_.radius = 7950.0 * K
	as_.height = 15900.0 * K
	as_.radial_segments = 64
	as_.rings = 32
	at.mesh = as_
	at.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var am := ShaderMaterial.new()
	am.shader = load("res://shaders/atmosphere.gdshader")
	var cielo_b: Array = load("res://scripts/ShipController.gd").colores_cielo("terrestrial")
	am.set_shader_parameter("atmo_color", cielo_b[0])
	am.set_shader_parameter("sunset_color", cielo_b[1])
	am.set_shader_parameter("rim_power", 5.5)
	am.set_shader_parameter("intensity", 1.15)
	am.set_shader_parameter("density", 1.15)
	am.set_shader_parameter("density_inside", 4.0)
	am.set_shader_parameter("sun_boost", 1.6)
	am.set_shader_parameter("shell_radius", 7950.0 * K)
	am.set_shader_parameter("surface_radius", 7150.0 * K)
	am.set_shader_parameter("sun_direction", sun_dir)
	at.material_override = am
	world.add_child(at)
	_atmo_mat = am
	_atmo_base = cielo_b[0]

	# --- Parche ---
	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.sea_level = SEA
	surf.biomas_extra = _extra
	world.add_child(surf)
	surf.setup(R, SEED)
	surf.far_sphere = mi
	if surf._material:
		_profile(surf._material, sun_dir)
		surf._material.set_shader_parameter("apply_displacement", false)
	_surface = surf

	_ambiente = Ambiente.new()
	world.add_child(_ambiente)
	_ambiente.dir_sol = -sun_dir.normalized()
	if _clima:
		_ambiente.clima_forzado = 1.0
	if _cristal:
		_salpica = load("res://scripts/SalpicaduraAgua.gd").new()
		world.add_child(_salpica)
	if _reac:
		_monta_reacciones(world)

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 400000.0
	_cam.near = 0.5
	# CAM_FAR=<m>: el alcance de la camara del piloto a pie, para comprobar
	# que llega a la cara lejana de la concha de atmosfera (con 4000 el
	# cielo salia negro cerca del horizonte en un planeta de 21 km).
	if OS.get_environment("CAM_FAR") != "":
		_cam.far = float(OS.get_environment("CAM_FAR"))
	world.add_child(_cam)
	var vh := float(vp.size.y)
	var px := 2.0 * tan(deg_to_rad(_cam.fov) * 0.5) / vh
	mat.set_shader_parameter("pixel_scale", px)
	surf._material.set_shader_parameter("pixel_scale", px)

	_busca_tomas(sun_dir)


func _profile(mat: ShaderMaterial, sun_dir: Vector3) -> void:
	mat.set_shader_parameter("planet_radius", R)
	var cielo_p: Array = load("res://scripts/ShipController.gd").colores_cielo("terrestrial")
	mat.set_shader_parameter("atmo_color", cielo_p[0])
	mat.set_shader_parameter("sunset_color", cielo_p[1])
	mat.set_shader_parameter("terrain_seed", SEED)
	load("res://scripts/OlasMar.gd").aplica(mat, SEED, R)
	mat.set_shader_parameter("sea_level", SEA)
	mat.set_shader_parameter("detail_strength", 1.0)
	mat.set_shader_parameter("sun_direction", sun_dir)
	mat.set_shader_parameter("biomas_extra", 1.0 if _extra else 0.0)
	BX.aplica(mat, SEED)
	mat.set_shader_parameter("bioma_escala", 7000.0 / R)
	var paleta: Dictionary = load("res://scripts/ShipController.gd").paleta_suelo("terrestrial")
	for clave in paleta:
		mat.set_shader_parameter(clave, paleta[clave])


# Para cada comarca, el sitio iluminado donde mas manda, en tierra firme
# sin ser cumbre. Las alturas, medidas como en un planeta de 7000.
func _busca_tomas(sun_dir: Vector3) -> void:
	var to_sun := -sun_dir.normalized()
	var r_mar: float = R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO
	var n_pts := 60000
	var mejor := {}
	for t in range(BX.NT):
		mejor[t] = {"v": -1.0, "n": Vector3.UP}
	for i in range(n_pts):
		var z := 1.0 - 2.0 * (float(i) + 0.5) / float(n_pts)
		var rr := sqrt(maxf(0.0, 1.0 - z * z))
		var a := float(i) * 2.399963
		var n := Vector3(rr * cos(a), z, rr * sin(a))
		var luz: float = n.dot(to_sun)
		if _noche:
			# Noche cerrada: bien lejos del terminador.
			luz = -luz
		if luz < 0.40:
			continue
		var w: PackedFloat32Array = BX.pesos(n, SEED)
		var t := -1
		for k in range(BX.NT):
			if w[k] > 0.85:
				t = k
		if t < 0:
			continue
		var alt := (PatchTerrain.surface_radius(n, R, SEED, SEA) - r_mar) / K
		# Ni en la nieve, salvo las comarcas que viven en ella: la nieve tapa
		# el suelo de las demas y la foto no enseña nada.
		if not BX.def(t).get("nieve", false) and float(Ambiente.clasifica(n, SEED, SEA, R, 0.70, true)["nieve"]) > 0.3:
			continue
		var lo := 3.0 if t == BX.PANTANO else 10.0
		var hi := 35.0 if t == BX.PANTANO else 85.0
		if alt < lo or alt > hi:
			continue
		var v := luz - absf(alt - (lo + hi) * 0.5) / 200.0
		if v > float(mejor[t]["v"]):
			mejor[t] = {"v": v, "n": n}

	if _vuelo2:
		_tomas_vuelo2(to_sun)
		return
	if _rasante:
		_tomas_rasante(to_sun)
		return
	if _costa:
		_tomas_costa(to_sun)
		return
	# Toma de orbita para ver el reparto entero.
	var d0: Vector3 = mejor[BX.SETAS]["n"] if float(mejor[BX.SETAS]["v"]) > 0.0 else to_sun
	_shots.append(["00_orbita", (d0 + to_sun * 0.6).normalized() * (R * 2.6), Vector3.ZERO, null])

	for t in range(BX.NT):
		var m: Dictionary = mejor[t]
		var nombre: String = BX.CLAVES[t]
		if not BX.config(SEED).tiene(t):
			continue
		if float(m["v"]) < 0.0:
			print("[banco] sin sitio para ", nombre)
			continue
		var n: Vector3 = m["n"]
		print("[banco] %s en (%.4f, %.4f, %.4f)" % [nombre, n.x, n.y, n.z])
		var suelo: float = PatchTerrain.surface_radius(n, R, SEED, SEA)
		# Mirando de espaldas al sol: el paisaje iluminado de frente.
		var sol_h := to_sun - n * to_sun.dot(n)
		if sol_h.length() < 0.01:
			sol_h = n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT)
		var fwd := -sol_h.normalized()
		var lado := n.cross(fwd).normalized()
		var fwd_l := (fwd + lado * 0.6).normalized()
		var casos := [["1_aprox", 600.0, 2600.0, 0.55], ["2_bajo", 70.0, 900.0, 0.12],
			["3_suelo", 2.2, 300.0, 0.012]]
		if _reac:
			casos = []
			_tomas_reacciones(nombre, n, suelo, fwd, lado)
		for c in casos:
			var alt: float = c[1]
			var pos: Vector3 = n * (suelo + alt)
			var mira: Vector3 = pos + fwd_l * float(c[2]) - n * (float(c[2]) * float(c[3]) + alt * 0.3)
			var clave := "%s_%s" % [nombre, c[0]]
			_shots.append([clave, pos, mira, n])
			var pesos: Dictionary = Ambiente.clasifica_comarca(n, SEED, SEA, R, 0.70, _extra)
			_amb_por_toma[clave] = {"pesos": pesos, "alt": alt, "arriba": n}
		if _noche:
			# Al cielo, 35 grados sobre el horizonte: donde va la aurora.
			var pos_c: Vector3 = n * (suelo + 2.2)
			var clave_c := "%s_4_cielo" % nombre
			_shots.append([clave_c, pos_c, pos_c + fwd_l * 100.0 + n * 70.0, n])
			_amb_por_toma[clave_c] = {"pesos": Ambiente.clasifica_comarca(n, SEED, SEA, R, 0.70, _extra),
				"alt": 2.2, "arriba": n}


func _process(_delta: float) -> bool:
	if _vuelo2 and _idx < _shots.size():
		return _paso_vuelo2(_delta)
	if _rasante and _idx < _shots.size() and _shots[_idx].size() > 4 \
			and (_shots[_idx][4] as Dictionary).has("vuelo"):
		return _paso_vuelo(_delta)
	if not _filtrado:
		_filtrado = true
		var pref := OS.get_environment("SOLO")
		if pref != "":
			var quedan: Array = []
			for s in _shots:
				if str(s[0]).begins_with(pref):
					quedan.append(s)
			_shots = quedan
	if _idx >= _shots.size():
		print("LISTO ", ProjectSettings.globalize_path(_out_dir))
		return true

	var shot: Array = _shots[_idx]
	if _reac and shot.size() > 4:
		if _wait == 0:
			_listo_desde = -1
		var listo: bool = _surface._has_patch and _surface._sembrado_task == -1 \
			and _surface._pasto_task == -1 and _surface._build_task == -1
		if listo and _listo_desde < 0 and _wait > 5:
			_listo_desde = _wait
		_escena_reaccion(shot[4], _wait, _wait - _listo_desde if _listo_desde >= 0 else -1)
		# SIN_PISA=1: la misma toma sin hierba apartada, para el antes.
		if OS.get_environment("SIN_PISA") == "1" and _surface._mm_pasto:
			(_surface._mm_pasto.material_override as ShaderMaterial).set_shader_parameter("pisable", false)
	if _wait == 0:
		var pos: Vector3 = shot[1]
		var look: Vector3 = shot[2]
		var up := pos.normalized()
		if absf((look - pos).normalized().dot(up)) > 0.999:
			up = Vector3.RIGHT
		_cam.look_at_from_position(pos, look, up)
		var nombre: String = shot[0]
		if _amb_por_toma.has(nombre):
			var a: Dictionary = _amb_por_toma[nombre]
			_ambiente.set_ambiente(a["pesos"], float(a["alt"]), a["arriba"], false, true)
		else:
			_ambiente.apaga()

	if _amb_por_toma.has(shot[0]):
		var c_cal: Color = Color(0.30, 0.52, 0.82).lerp(_ambiente.calima(), _ambiente.fuerza() * 0.8)
		_surface.set_calima(c_cal)
		(_far.material_override as ShaderMaterial).set_shader_parameter("haze_color", c_cal)
		# Lo mismo que ShipController.tinta_bruma.
		_surface.set_bruma(_ambiente.bruma_distancia(), _ambiente.bruma_altura())
		# Lo mismo que ShipController.actualiza_ambiente con LuzSitio.
		if _luz:
			_luz.espesor = _ambiente.espesor()
			_luz.color_denso = _ambiente.color_denso()
		print("   bruma del bioma: espesor=%.2f distancia=%.0f color=%s" % [_ambiente.espesor(), _ambiente.bruma_distancia(), str(_ambiente.color_denso())])
		var cielo: Color = _ambiente.cielo()
		_atmo_mat.set_shader_parameter("atmo_color",
			_atmo_base.lerp(Color(cielo.r, cielo.g, cielo.b), clampf(cielo.a * _ambiente.fuerza(), 0.0, 1.0)))
		# Lo mismo que ShipController.tinta_aurora.
		_atmo_mat.set_shader_parameter("aurora_fuerza", _ambiente.aurora() if _viva else 0.0)
		if not _viva:
			_ambiente._luciernagas.emitting = false
			_ambiente._luciernagas.amount_ratio = 0.0
			for c_bx in _surface._mm_bx:
				var mi_bx: MultiMeshInstance3D = _surface._mm_bx[c_bx]
				var m_bx := mi_bx.material_override as ShaderMaterial
				if m_bx:
					m_bx.set_shader_parameter("brillo_noche", 0.0)
	else:
		_atmo_mat.set_shader_parameter("atmo_color", _atmo_base)

	if _cristal and _salpica:
		var nom: String = shot[0]
		_salpica._en_cabina = nom.ends_with("3_suelo")
		_salpica._escarcha = 1.0 if nom.begins_with("aurora") else 0.0
		_salpica._polvo = 1.0 if nom.begins_with("sabana") else 0.0
		_salpica._esporas = 1.0 if nom.begins_with("setas") else 0.0
		_salpica._obj_escarcha = _salpica._escarcha
		_salpica._obj_polvo = _salpica._polvo
		_salpica._obj_esporas = _salpica._esporas
		# El pantano, mojado y algo de polvo: que las gotas lavan el polvo.
		# Solo el pantano mojado: el cristal tarda en secarse y sin esto las
		# tomas siguientes salian con gotas.
		var moja := 0.7 if nom.begins_with("pantano") else 0.0
		_salpica._mojado = moja
		_salpica._objetivo = moja
	if _luz:
		_luz.actualiza(_cam.global_position, Vector3.ZERO, R, "terrestrial", SEA)
	for m in _surface._mats_sembrado:
		m.set_shader_parameter("fundido_entrada", 0.001)
	_surface._vel_camara = 0.0
	_surface._fade_fin = 0.0
	_surface.update_for_viewer(_cam.global_position)

	_wait += 1
	var alt_aqui: float = _cam.global_position.length() - PatchTerrain.surface_radius(
		_cam.global_position.normalized(), R, SEED, SEA)
	var necesita_parche: bool = alt_aqui < 2600.0
	var minimo := 60
	if _reac and shot.size() > 4:
		minimo = int((shot[4] as Dictionary).get("min", 60))
		if _listo_desde < 0 or _wait - _listo_desde < minimo:
			return false
	if _wait < minimo or (necesita_parche and not _surface._has_patch and _wait < 600):
		return false
	if necesita_parche and (_surface._sembrado_task != -1 or _surface._build_task != -1 \
			or _surface._pasto_task != -1) and _wait < 1500:
		return false
	# Unos fotogramas mas tras la siembra, para la niebla temporal.
	if necesita_parche and _wait < 90:
		return false

	var img := get_root().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out_dir, shot[0]])
	var cuenta := ""
	for c in _surface._mm_bx:
		cuenta += " %s=%d" % [c, (_surface._mm_bx[c] as MultiMeshInstance3D).multimesh.instance_count]
	print("[foto] %s  altitud=%.1f  siembra=%.0f ms %s" % [shot[0], alt_aqui, _surface.arb_ms, cuenta])
	if _clima:
		print("   clima: tormenta=%.2f llovizna=%.2f ventisca=%.2f bruma=%.0f material=%s" % [_ambiente.tormenta(), _ambiente.llovizna(), _ambiente.ventisca(), _ambiente.bruma_distancia(), str(_surface._material.get_shader_parameter("haze_distance"))])
	if _rompiente:
		print("   costa: puntos=%d rociones=%d particulas_vivas?" % [_rompiente._puntos.size(), _rompiente.rociones])
	_idx += 1
	_wait = 0
	return false


# ------------------------------------------------------------
#  REACCIONES=1
# ------------------------------------------------------------

const SRC_PLANETA := """extends Node3D
var terrain_seed := 19.4
var sea_level := 0.35
var planet_radius := 0.0
var biomas_extra := true
var planet_type := "terrestrial"
var planet_surface: Node3D = null
"""

const SRC_NAVE := """extends Node3D
var is_landed := false
var is_in_atmosphere := true
var altitude := 0
var current_speed := 0.0
var town_city_id := ""
var landed_city_id := ""
var _en_cabina := false
var ambiente: Node3D = null
var en_nube := 0.0
var ifcs_estado := {}
var planeta: Node3D = null
func _busca_planeta() -> Node3D:
	return planeta
func _a_cubierto() -> float:
	return 0.0
"""


func _nuevo(src: String) -> Object:
	var g := GDScript.new()
	g.source_code = src
	g.reload()
	return g.new()


func _monta_reacciones(world: Node3D) -> void:
	var planeta: Node3D = _nuevo(SRC_PLANETA)
	planeta.planet_surface = _surface
	planeta.planet_radius = R
	world.add_child(planeta)
	_nave_falsa = _nuevo(SRC_NAVE)
	_nave_falsa.ambiente = _ambiente
	_nave_falsa.planeta = planeta
	world.add_child(_nave_falsa)
	# Un casco de referencia, para leer el tamaño del polvo.
	var casco := MeshInstance3D.new()
	var caja := BoxMesh.new()
	caja.size = Vector3(14.0, 4.0, 30.0)
	casco.mesh = caja
	_nave_falsa.add_child(casco)
	_piloto_falso = CharacterBody3D.new()
	_piloto_falso.add_to_group("piloto_a_pie")
	var cuerpo := MeshInstance3D.new()
	var capsula := CapsuleMesh.new()
	capsula.radius = 0.3
	capsula.height = 1.8
	cuerpo.mesh = capsula
	cuerpo.position = Vector3(0.0, 0.9, 0.0)
	_piloto_falso.add_child(cuerpo)
	world.add_child(_piloto_falso)
	_piloto_falso.visible = false
	_sonido = load("res://scripts/SonidoAmbiente.gd").new()
	world.add_child(_sonido)
	_sonido.configura(_nave_falsa)
	_reacciones = load("res://scripts/ReaccionesSuelo.gd").new()
	world.add_child(_reacciones)
	_reacciones.configura(_nave_falsa, _sonido)
	_estela = load("res://scripts/EstelaAgua.gd").new()
	world.add_child(_estela)
	_estela.configura(_nave_falsa)
	_rompiente = load("res://scripts/RompienteCosta.gd").new()
	world.add_child(_rompiente)
	_rompiente.configura(_nave_falsa)
	for par in [["vortices", "res://scripts/VorticesAla.gd"], ["sombra", "res://scripts/SombraNave.gd"],
			["aves", "res://scripts/BandadasAves.gd"], ["rayos", "res://scripts/RayosSol.gd"]]:
		var nodo = load(par[1]).new()
		world.add_child(nodo)
		nodo.configura(_nave_falsa)
		if "estrella" in nodo:
			nodo.estrella = _estrella
		_extras[par[0]] = nodo


func _base_en(n: Vector3, adelante: Vector3) -> Basis:
	var z := -adelante.normalized()
	var x := n.cross(z).normalized()
	return Basis(x, n, x.cross(n))


func _tomas_reacciones(nombre: String, n: Vector3, suelo: float, fwd: Vector3, lado: Vector3) -> void:
	var p0 := n * suelo
	var pesos: Dictionary = Ambiente.clasifica_comarca(n, SEED, SEA, R, 0.70, _extra)
	# Polvo: nave flotando a 9 m, vista de lado.
	var clave := "%s_5_polvo" % nombre
	_shots.append([clave, p0 + lado * 60.0 + n * 16.0, p0 + n * 4.0, n,
		{"nave": p0 + n * 9.0, "fwd": fwd, "min": 260}])
	_amb_por_toma[clave] = {"pesos": pesos, "alt": 16.0, "arriba": n}
	# Hierba: piloto de pie y la nave flotando a 7 m al lado.
	if nombre == "pradera" or nombre == "sabana" or nombre == "setas":
		# Vista casi cenital: el piloto en el centro y la nave a su lado, con el
		# borde de su chorro rozandole.
		clave = "%s_6_hierba" % nombre
		var pil := p0 + fwd * 3.0
		_shots.append([clave, pil - fwd * 3.0 + n * 7.0, pil + lado * 3.0, n,
			{"nave": pil + lado * 13.0 + n * 6.0, "piloto": pil, "fwd": fwd, "min": 90}])
		_amb_por_toma[clave] = {"pesos": pesos, "alt": 7.0, "arriba": n}
	# Huellas: doce pasos en linea, vistos desde atras.
	if nombre == "aurora":
		clave = "%s_7_huellas" % nombre
		var pasos: Array = []
		for i in range(14):
			var lado_p := lado * (0.13 if i % 2 == 0 else -0.13)
			pasos.append([p0 + fwd * (float(i) * 0.75) + lado_p, n, "nieve", fwd])
		_shots.append([clave, p0 - fwd * 1.2 + n * 1.7, p0 + fwd * 3.0, n,
			{"pasos": pasos, "piloto": p0 + fwd * 10.5, "fwd": fwd, "min": 70}])
		_amb_por_toma[clave] = {"pesos": pesos, "alt": 2.0, "arriba": n}
	# Ondas: pisadas en el agua del pantano, vistas desde arriba.
	if nombre == "pantano":
		clave = "%s_8_ondas" % nombre
		var pasos_a: Array = []
		for i in range(4):
			pasos_a.append([p0 + fwd * (float(i) * 0.7), n, "agua", fwd])
		_shots.append([clave, p0 - fwd * 2.0 + n * 3.0, p0 + fwd * 1.5, n,
			{"pasos": pasos_a, "piloto": p0 + fwd * 2.1, "fwd": fwd, "min": 30, "cada": 6}])
		_amb_por_toma[clave] = {"pesos": pesos, "alt": 3.0, "arriba": n}


func _escena_reaccion(e: Dictionary, paso: int, listo: int) -> void:
	var fwd: Vector3 = e.get("fwd", Vector3.FORWARD)
	if paso == 0:
		if e.has("nave"):
			var pn: Vector3 = e["nave"]
			_nave_falsa.global_transform = Transform3D(_base_en(pn.normalized(), fwd), pn)
			_nave_falsa.visible = true
			_nave_falsa.is_in_atmosphere = true
		else:
			# Lejos y posada: ni polvo ni hierba aplastada.
			_nave_falsa.global_position = _cam.global_position.normalized() * (R + 5000.0)
			_nave_falsa.visible = false
		if e.has("piloto"):
			var pp: Vector3 = e["piloto"]
			_piloto_falso.global_transform = Transform3D(_base_en(pp.normalized(), fwd), pp)
			_piloto_falso.up_direction = pp.normalized()
			_piloto_falso.visible = true
		else:
			_piloto_falso.visible = false
	# Pisadas, una cada `cada` fotogramas.
	var pasos: Array = e.get("pasos", [])
	var cada: int = int(e.get("cada", 3))
	if listo >= 0 and listo % cada == 0 and listo / cada < pasos.size():
		var ps: Array = pasos[listo / cada]
		_sonido.pisada.emit(ps[0], ps[1], ps[2], ps[3])


# ------------------------------------------------------------
#  RASANTE=1
# ------------------------------------------------------------

# Mar abierto, iluminado, con 1500 m de agua por delante.
func _tomas_rasante(to_sun: Vector3) -> void:
	var mejor := Vector3.ZERO
	var mejor_v := -1e9
	var n_pts := 40000
	for i in range(n_pts):
		var z := 1.0 - 2.0 * (float(i) + 0.5) / float(n_pts)
		var rr := sqrt(maxf(0.0, 1.0 - z * z))
		var a := float(i) * 2.399963
		var n := Vector3(rr * cos(a), z, rr * sin(a))
		var luz: float = n.dot(to_sun)
		if luz < 0.55 or absf(n.y) > 0.7:
			continue
		if PatchTerrain.elevation(n, SEED, R) > SEA - 0.06:
			continue
		var sol_h := (to_sun - n * to_sun.dot(n)).normalized()
		var fwd := n.cross(sol_h).normalized()
		var libre := true
		for k in range(1, 7):
			var m := (n + fwd * (float(k) * 250.0 / R)).normalized()
			if PatchTerrain.elevation(m, SEED, R) > SEA - 0.03:
				libre = false
				break
		if not libre:
			continue
		if luz > mejor_v:
			mejor_v = luz
			mejor = n
	if mejor == Vector3.ZERO:
		print("[banco] sin mar para el rasante")
		return
	var n0 := mejor
	var sol_h0 := (to_sun - n0 * to_sun.dot(n0)).normalized()
	var fwd0 := n0.cross(sol_h0).normalized()
	print("[banco] rasante en (%.4f, %.4f, %.4f)" % [n0.x, n0.y, n0.z])
	var casos := [
		["r1_persecucion", 150.0, 8.0, "detras", 4.0],
		["r2_lateral", 150.0, 8.0, "lado", 4.5],
		["r3_cenital", 150.0, 8.0, "arriba", 7.0],
		["r4_lento", 45.0, 6.0, "detras", 4.0],
		["r5_alto", 150.0, 26.0, "detras", 4.0],
		["r6_cabina", 150.0, 8.0, "cabina", 3.0],
		["r7_cono", 250.0, 10.0, "lado_cerca", 3.0],
	]
	for c in casos:
		_shots.append([c[0], n0 * R, n0 * R, n0,
			{"vuelo": true, "n0": n0, "fwd": fwd0, "v": c[1], "h": c[2], "cam": c[3], "t": c[4]}])


func _paso_vuelo(delta: float) -> bool:
	var shot: Array = _shots[_idx]
	var e: Dictionary = shot[4]
	var n0: Vector3 = e["n0"]
	var fwd0: Vector3 = e["fwd"]
	var r_mar: float = R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO
	var h: float = e["h"]
	var v: float = e["v"]
	if _wait == 0:
		_t_vuelo = 0.0
		_estela._puntos.clear()
		_piloto_falso.visible = false
		_nave_falsa.visible = true
		_nave_falsa.is_in_atmosphere = true
		_nave_falsa.is_landed = false
		_nave_falsa.current_speed = v
		_ambiente.set_ambiente(Ambiente.clasifica_comarca(n0, SEED, SEA, R, 0.70, _extra), h, n0, false, true)
	# Los primeros fotogramas parado sobre el punto de salida, para que el
	# parche y el mar esten dibujados antes de arrancar.
	var arranca: bool = _wait > 40 and _surface._has_patch
	if arranca:
		_t_vuelo += minf(delta, 1.0 / 30.0)
	var recorrido := v * _t_vuelo
	var ang := recorrido / r_mar
	var n := (n0 * cos(ang) + fwd0 * sin(ang)).normalized()
	var fwd := (fwd0 * cos(ang) - n0 * sin(ang)).normalized()
	var pos := n * (r_mar + h)
	var x := n.cross(-fwd).normalized()
	_nave_falsa.global_transform = Transform3D(Basis(x, n, fwd), pos)
	# Camara
	var cam_pos := pos
	var mira := pos
	match str(e["cam"]):
		"detras":
			cam_pos = pos - fwd * 70.0 + n * 20.0
			mira = pos + fwd * 30.0
		"lado":
			# Fija a un lado del punto donde la nave pasa a los 3 s.
			var ang_c := v * 3.0 / r_mar
			var nc := (n0 * cos(ang_c) + fwd0 * sin(ang_c)).normalized()
			var lado := nc.cross(fwd0).normalized()
			cam_pos = nc * (r_mar + 28.0) + lado * 170.0
			mira = nc * (r_mar + 10.0) - (fwd0 * cos(ang_c) - n0 * sin(ang_c)) * 40.0
		"arriba":
			var ang_c2 := v * 4.0 / r_mar
			var nc2 := (n0 * cos(ang_c2) + fwd0 * sin(ang_c2)).normalized()
			cam_pos = nc2 * (r_mar + 380.0) - fwd0 * 120.0
			mira = nc2 * r_mar
		"lado_cerca":
			# Acompañando de lado, a 45 m: para el cono de vapor.
			var lado2 := n.cross(fwd).normalized()
			cam_pos = pos + lado2 * 45.0 + n * 6.0 - fwd * 10.0
			mira = pos - fwd * 2.0
		"cabina":
			cam_pos = pos + fwd * 6.0 + n * 1.5
			mira = pos + fwd * 120.0 - n * 18.0
	# Para aislar defectos: apagar una capa cada vez.
	if OS.get_environment("SIN_REBUFO") == "1":
		_estela._rebufo.visible = false
	if OS.get_environment("SIN_POLVO") == "1":
		_reacciones._polvo.emitting = false
		_reacciones._polvo.visible = false
	if OS.get_environment("SIN_COLA") == "1":
		_estela._cola.visible = false
		_estela._velo.visible = false
	var up := cam_pos.normalized()
	if absf((mira - cam_pos).normalized().dot(up)) > 0.995:
		up = fwd
	_cam.look_at_from_position(cam_pos, mira, up)
	var c_cal: Color = Color(0.30, 0.52, 0.82).lerp(_ambiente.calima(), _ambiente.fuerza() * 0.8)
	_surface.set_calima(c_cal)
	if _luz:
		_luz.actualiza(_cam.global_position, Vector3.ZERO, R, "terrestrial", SEA)
	for m in _surface._mats_sembrado:
		m.set_shader_parameter("fundido_entrada", 0.001)
	_surface.update_for_viewer(_cam.global_position)
	_wait += 1
	if _t_vuelo < float(e["t"]) and _wait < 3000:
		return false
	var img := get_root().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out_dir, shot[0]])
	print("[foto] %s  v=%.0f h=%.0f  cola=%.2f rebufo=%.2f estela=%.2f cono=%.2f puntos=%d" % [
		shot[0], v, h, _estela.intensidad_cola, _estela.intensidad_rebufo,
		_estela.intensidad_estela, _estela.intensidad_cono, _estela._puntos.size()])
	_idx += 1
	_wait = 0
	return false


# ------------------------------------------------------------
#  COSTA=1
# ------------------------------------------------------------

# Una orilla iluminada: la camara a 3 m sobre el agua, mirando a tierra.
func _tomas_costa(to_sun: Vector3) -> void:
	var r_mar: float = R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO
	var n_pts := 60000
	var mejor := Vector3.ZERO
	var tierra := Vector3.ZERO
	var mejor_v := -1e9
	for i in range(n_pts):
		var z := 1.0 - 2.0 * (float(i) + 0.5) / float(n_pts)
		var rr := sqrt(maxf(0.0, 1.0 - z * z))
		var a := float(i) * 2.399963
		var n := Vector3(rr * cos(a), z, rr * sin(a))
		var luz: float = n.dot(to_sun)
		if luz < 0.5 or absf(n.y) > 0.7:
			continue
		var e := PatchTerrain.elevation(n, SEED, R)
		# Agua poco honda con tierra cerca.
		if e > SEA - 0.003 or e < SEA - 0.02:
			continue
		var t := (Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).cross(n).normalized()
		var b := n.cross(t)
		for k in range(8):
			var ang := TAU * float(k) / 8.0
			var d := t * cos(ang) + b * sin(ang)
			var m := (n + d * (60.0 / R)).normalized()
			if PatchTerrain.elevation(m, SEED, R) > SEA + 0.004:
				if luz > mejor_v:
					mejor_v = luz
					mejor = n
					tierra = d
				break
	if mejor == Vector3.ZERO:
		print("[banco] sin costa")
		return
	print("[banco] costa en (%.4f, %.4f, %.4f)" % [mejor.x, mejor.y, mejor.z])
	var pos := mejor * (r_mar + 3.0) - tierra * 25.0
	_shots.append(["c1_costa", pos, mejor * r_mar + tierra * 45.0 + mejor * 2.0, mejor,
		{"costa": true, "fwd": tierra, "min": 360}])
	_amb_por_toma["c1_costa"] = {"pesos": Ambiente.clasifica_comarca(mejor, SEED, SEA, R, 0.70, _extra),
		"alt": 3.0, "arriba": mejor}
	_shots.append(["c2_costa_alta", mejor * (r_mar + 40.0) - tierra * 80.0, mejor * r_mar + tierra * 30.0, mejor,
		{"costa": true, "fwd": tierra, "min": 360}])
	_amb_por_toma["c2_costa_alta"] = {"pesos": Ambiente.clasifica_comarca(mejor, SEED, SEA, R, 0.70, _extra),
		"alt": 40.0, "arriba": mejor}


# ------------------------------------------------------------
#  VUELO2=1
# ------------------------------------------------------------

func _tomas_vuelo2(to_sun: Vector3) -> void:
	# Mar abierto iluminado (para el giro y los rayos) y sabana iluminada.
	var mar_n := Vector3.ZERO
	var sab_n := Vector3.ZERO
	var r_mar: float = R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO
	for i in range(40000):
		var z := 1.0 - 2.0 * (float(i) + 0.5) / 40000.0
		var rr := sqrt(maxf(0.0, 1.0 - z * z))
		var a := float(i) * 2.399963
		var n := Vector3(rr * cos(a), z, rr * sin(a))
		if n.dot(to_sun) < 0.6 or absf(n.y) > 0.7:
			continue
		var e := PatchTerrain.elevation(n, SEED, R)
		if mar_n == Vector3.ZERO and e < SEA - 0.06:
			mar_n = n
		if sab_n == Vector3.ZERO and BX.pesos(n, SEED)[BX.SABANA] > 0.95:
			var alt := (PatchTerrain.surface_radius(n, R, SEED, SEA) - r_mar) / K
			if alt > 10.0 and alt < 60.0:
				sab_n = n
	print("[banco] vuelo2: mar ", mar_n, " sabana ", sab_n)
	var sol_h := func(n: Vector3) -> Vector3:
		return (to_sun - n * to_sun.dot(n)).normalized()
	if mar_n != Vector3.ZERO:
		var f := mar_n.cross(sol_h.call(mar_n)).normalized()
		_shots.append(["v1_giro_vortices", Vector3.ZERO, Vector3.ZERO, mar_n,
			{"n0": mar_n, "fwd": f, "v": 170.0, "h": 25.0, "giro": 380.0, "cam": "fuera_giro", "t": 3.5}])
		# Alta: la camara se pone entre la nave y el lado opuesto al sol, y con
		# el sol alto, a 40 m quedaba bajo el agua.
		_shots.append(["v4_rayos", Vector3.ZERO, Vector3.ZERO, mar_n,
			{"n0": mar_n, "fwd": f, "v": 60.0, "h": 160.0, "cam": "contra_sol", "t": 2.0}])
		_shots.append(["v5_destello_cabina", Vector3.ZERO, Vector3.ZERO, mar_n,
			{"n0": mar_n, "fwd": f, "v": 60.0, "h": 40.0, "cam": "cabina_sol", "t": 2.0, "cabina": true}])
	if sab_n != Vector3.ZERO:
		var f2 := sab_n.cross(sol_h.call(sab_n)).normalized()
		_shots.append(["v2_aves", Vector3.ZERO, Vector3.ZERO, sab_n,
			{"n0": sab_n, "fwd": f2, "v": 85.0, "h": 30.0, "cam": "detras_alto", "t": 3.6, "suelo": true}])
		_shots.append(["v3_sombra", Vector3.ZERO, Vector3.ZERO, sab_n,
			{"n0": sab_n, "fwd": f2, "v": 90.0, "h": 260.0, "cam": "sombra", "t": 2.0, "suelo": true}])


func _paso_vuelo2(delta: float) -> bool:
	var shot: Array = _shots[_idx]
	var e: Dictionary = shot[4]
	var n0: Vector3 = e["n0"]
	var v: float = e["v"]
	var h: float = e["h"]
	var dt := minf(delta, 1.0 / 30.0)
	if _wait == 0:
		_t_vuelo = 0.0
		e["_n"] = n0
		e["_f"] = e["fwd"]
		_nave_falsa.visible = true
		_nave_falsa.is_in_atmosphere = true
		_nave_falsa.is_landed = false
		_nave_falsa.current_speed = v
		_nave_falsa._en_cabina = bool(e.get("cabina", false))
		_piloto_falso.visible = false
		_ambiente.set_ambiente(Ambiente.clasifica_comarca(n0, SEED, SEA, R, 0.70, _extra), h, n0, false, true)
		var vt = _extras["vortices"]
		vt._puntos = [[], []]
	var arranca: bool = _wait > 40 and _surface._has_patch
	var n: Vector3 = e["_n"]
	var f: Vector3 = e["_f"]
	if arranca:
		_t_vuelo += dt
		if e.has("giro"):
			f = f.rotated(n, v / float(e["giro"]) * dt)
		var p_n := (n * R + f * v * dt).normalized()
		f = (f - p_n * f.dot(p_n)).normalized()
		n = p_n
		e["_n"] = n
		e["_f"] = f
	var suelo: float = PatchTerrain.surface_radius(n, R, SEED, SEA) if e.has("suelo") \
		else R + PatchTerrain.MIN_HEIGHT + SEA * R * PatchTerrain.AMPLITUDE_RATIO
	var pos := n * (suelo + h)
	var x := n.cross(-f).normalized()
	_nave_falsa.global_transform = Transform3D(Basis(x, n, f), pos)
	_nave_falsa.altitude = int(pos.length() - PatchTerrain.surface_radius(n, R, SEED, SEA))
	var al_sol := _estrella.global_transform.basis.z.normalized()
	if OS.get_environment("SOMBRA_ROJA") == "1":
		_extras["sombra"]._decal.texture_albedo = null
	var cam_pos := pos - f * 60.0 + n * 18.0
	var mira := pos + f * 20.0
	match str(e["cam"]):
		"fuera_giro":
			var dentro := n.cross(f).normalized()
			cam_pos = pos - f * 55.0 - dentro * 35.0 + n * 12.0
			mira = pos - f * 10.0
		"detras_alto":
			cam_pos = pos - f * 70.0 + n * 35.0
			mira = pos + f * 110.0 - n * 30.0
		"sombra":
			cam_pos = pos - f * 45.0 + n * 15.0
			mira = pos - al_sol * 300.0
		"contra_sol":
			cam_pos = pos - al_sol * 70.0 + n * 2.0
			mira = pos
		"cabina_sol":
			cam_pos = pos + n * 1.5
			mira = pos + al_sol * 100.0
	var up := cam_pos.normalized()
	if absf((mira - cam_pos).normalized().dot(up)) > 0.995:
		up = f
	_cam.look_at_from_position(cam_pos, mira, up)
	if _luz:
		_luz.actualiza(_cam.global_position, Vector3.ZERO, R, "terrestrial", SEA)
	for m in _surface._mats_sembrado:
		m.set_shader_parameter("fundido_entrada", 0.001)
	_surface.update_for_viewer(_cam.global_position)
	_wait += 1
	if _t_vuelo < float(e["t"]) and _wait < 3000:
		return false
	var img := get_root().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out_dir, shot[0]])
	var dec = _extras["sombra"]._decal
	if OS.get_environment("SOMBRA_ROJA") == "1":
		print("   sombra: visible=%s pos=%s detras=%s pantalla=%s tam=%s mod=%s" % [str(dec.visible), str(dec.global_position), str(_cam.is_position_behind(dec.global_position)), str(_cam.unproject_position(dec.global_position)), str(dec.size), str(dec.modulate)])
	print("[foto] %s  vortices=%.2f aves_espantadas=%d bandadas=%d sombra=%.2f rayos=%.2f destello=%.2f" % [
		shot[0], _extras["vortices"].intensidad, _extras["aves"].espantadas, _extras["aves"]._bandadas.size(),
		_extras["sombra"].opacidad, _extras["rayos"].fuerza, _extras["rayos"].destello])
	_idx += 1
	_wait = 0
	return false

