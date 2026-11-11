extends Node3D
## LAS MARAVILLAS DE UN PLANETA (24/10/2026): las formaciones unicas que se ven desde muy lejos.
##
## server/maravillas.js elige de 1 a 3 por planeta (arcos de roca gigantes en desiertos y cañones,
## geodas de cristales en los exoticos y en las comarcas de cristales) y van en los datos del planeta,
## como los circuitos. Los modelos son pocos y de calidad, aprobados por el usuario
## (blender/maravillas.py) y horneados al juego (blender/maravillas_juego.py): cada uno trae tres
## niveles de roca con sus texturas (color y normal de objeto) y, la geoda, tres de cristal.
##
## Desde el 25/10/2026 tambien el arbol colosal (templados: copa de tarjetas) y el geiser gigante
## (helados: sinter o hielo horneado con su brillo, las pozas de colores y el vapor y la erupcion de
## GeiserMaravilla.gd, a la vez para todos por el reloj del servidor).
##
## Aqui se cargan EN OTRO HILO al acercarse (nada de tirones al entrar en el planeta), se montan en su
## marco (el de los hitos: Basis(ex, n, ez), origen en el suelo del centro) con el giro, la escala y
## la cota del servidor, y cada nivel se ve en su tramo de distancia (CERCA, MEDIA, LEJOS). De cerca
## llevan colision; la geoda brilla de noche y tiñe el suelo. SIN_MARAVILLAS=1 no monta nada.
##
## SE ADAPTAN AL SUELO: el modelo se hizo sobre un llano y el sitio nunca lo es del todo. En otro hilo
## se mide el relieve alrededor en una rejilla (una textura pequeña) y el shader de vertices sube o baja
## la parte de abajo de cada malla (hasta ADAPTA_ALTO m) con el; lo de arriba se queda rigido. Los pies
## del arco y las esquirlas del campo de la geoda pisan el suelo, sin flotar ni enterrarse de mas, y sin
## rehacer mallas en el hilo del juego (eso eran 65 ms de tiron).

const DIR := "res://assets/maravillas/"
const PT := preload("res://scripts/PlanetTerrain.gd")
const ROCA_SHADER := preload("res://shaders/maravilla_roca.gdshader")
const CRISTAL_SHADER := preload("res://shaders/maravilla_cristal.gdshader")
const HOJAS_SHADER := preload("res://shaders/maravilla_hojas.gdshader")
# La tarjeta de hojas propia (blender/arboles_propios.py); ARBOLES=rei, la del paquete.
const HOJAS_TEX := "res://assets/vegetacion/hojas_tarjeta.png"
const HOJAS_TEX_REI := "res://assets/vegetacion/hojas_estilizadas.png"
const POZA_SHADER := preload("res://shaders/maravilla_poza.gdshader")
const LAVA_SHADER := preload("res://shaders/maravilla_lava.gdshader")
const VAPOR_SHADER := preload("res://shaders/maravilla_vapor.gdshader")
const GEISER := preload("res://scripts/GeiserMaravilla.gd")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")
const MONTA := 85000.0          # m: mas cerca empieza a cargarse
const DESMONTA := 100000.0
const CERCA := 1700.0           # hasta aqui el nivel 0
const MEDIA := 9000.0           # hasta aqui el nivel 1; despues el 2
const LEJOS := 80000.0
const COLISION := 2500.0        # m: mas cerca se le pone colision
const LUCES := 4000.0
# Lo que se copia del material del terreno para la bruma (como PlanetSurface.BRUMA_DEL_TERRENO).
const BRUMA := ["haze_color", "haze_distance", "haze_distance_high", "haze_ceiling", "haze_scale_height",
	"atmo_color", "sunset_color", "sun_direction", "cp_fisico", "cp_rayleigh", "cp_aerosoles", "cp_ozono"]
const REJILLA := 41             # puntos por lado de la rejilla de relieve que se mide al montar
const ADAPTA_ALTO := {"arco": 14.0, "cristales": 9.0, "arbol": 10.0, "geiser": 12.0, "volcan": 45.0}   # m de abajo que siguen al relieve

var planet_id := ""
var planet_radius := 7000.0
var surface: Node = null           # PlanetSurface del mismo planeta (colores del suelo)
var lista: Array = []              # las maravillas tal como llegan (s_planet_surface -> maravillas)

var _montadas: Dictionary = {}     # id -> {nodo, modelo, mats_cristal, luces, colision}
var _cargando: Dictionary = {}     # id -> [rutas pedidas]
var _adaptando: Dictionary = {}    # id -> [tarea, trabajo, recursos]
var _t_sol := 0.0
var _t_bruma := 0.0
var _noche := 0.0
var _apagado := OS.get_environment("SIN_MARAVILLAS") == "1"
var ms_hilo_principal := 0.0
var ms_pasos: Array = []           # lo que tardo cada paso del montaje (bancos)       # el paso mas largo del montaje en el hilo del juego (bancos)

static var _detalle: Texture2D = null


func setup(radio: float, maravillas: Array) -> void:
	planet_radius = radio
	lista = maravillas.filter(func(m): return m is Dictionary)
	_precalienta()


## La primera vez que se crea un material con cada shader, Godot lo compila (~20 ms cada uno): se hace
## aqui, al crear el planeta (que ya es un momento de carga), y no a 85 km de la maravilla en pleno vuelo.
static var _calientes: Array = []

static func _precalienta() -> void:
	if not _calientes.is_empty():
		return
	for sh in [ROCA_SHADER, CRISTAL_SHADER, HOJAS_SHADER, POZA_SHADER, VAPOR_SHADER, LAVA_SHADER]:
		var m := ShaderMaterial.new()
		m.shader = sh
		_calientes.append(m)
	_calientes.append(ParticleProcessMaterial.new())


## Las que hay montadas (para las señales y los bancos): id -> la maravilla.
func montadas() -> Dictionary:
	var out := {}
	for m in lista:
		if _montadas.has(str(m.get("id", ""))):
			out[str(m.get("id", ""))] = m
	return out


func _process(delta: float) -> void:
	if _apagado or lista.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := to_local(cam.global_position)
	for m in lista:
		var id := str(m.get("id", ""))
		var base := _base(m)
		var dist := p.distance_to(base)
		if _montadas.has(id):
			if dist > DESMONTA:
				_desmonta(id)
			else:
				_sigue_niveles(id)
				_cerca(id, m, dist)
		elif _cargando.has(id):
			_sigue_carga(id, m)
		elif _adaptando.has(id):
			_sigue_adapta(id, m)
		elif dist < MONTA:
			_pide(id, m)
	_noche_y_luces(delta, p)
	_bruma(delta)


func _base(m: Dictionary) -> Vector3:
	var n := Vector3(float(m.get("nx", 0)), float(m.get("ny", 1)), float(m.get("nz", 0))).normalized()
	return n * (float(m.get("r0", planet_radius)) + float(m.get("y", 0.0)))


# ------------------------------------------------------------ carga en otro hilo

func _rutas(m: Dictionary) -> Array:
	var mod := str(m.get("modelo", ""))
	var r := [DIR + mod + ".glb"]
	for k in 3:
		r.append(DIR + "%s_r%d_color.%s" % [mod, k, "jpg" if k == 0 else "png"])
		r.append(DIR + "%s_r%d_normal.png" % [mod, k])
	if str(m.get("tipo", "")) in ["geiser", "volcan"]:
		# Lo mojado y el hielo liso (brillo) o la lava viva, detras de las siete de siempre.
		for k in 3:
			r.append(DIR + "%s_r%d_brillo.png" % [mod, k])
	return r


func _pide(id: String, m: Dictionary) -> void:
	var rutas := _rutas(m)
	for r in rutas:
		if not ResourceLoader.exists(r):
			push_warning("[Maravillas] falta %s" % r)
			_cargando.erase(id)
			lista.erase(m)
			return
		ResourceLoader.load_threaded_request(r, "", true)
	_cargando[id] = rutas


func _sigue_carga(id: String, m: Dictionary) -> void:
	var rutas: Array = _cargando[id]
	for r in rutas:
		var st := ResourceLoader.load_threaded_get_status(r)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			push_warning("[Maravillas] no carga %s" % r)
			_cargando.erase(id)
			lista.erase(m)
			return
	var res: Array = []
	for r in rutas:
		res.append(ResourceLoader.load_threaded_get(r))
	_cargando.erase(id)
	if not (res[0] is PackedScene):
		lista.erase(m)
		return
	var trabajo := {"m": m, "R": planet_radius,
		"semilla": float(surface.get("terrain_seed")) if surface else 0.0,
		"mar": float(surface.get("sea_level")) if surface else 0.0}
	_adaptando[id] = [WorkerThreadPool.add_task(_rejilla.bind(trabajo), false, "maravilla"), trabajo, res]


func _sigue_adapta(id: String, m: Dictionary) -> void:
	var e: Array = _adaptando[id]
	if not WorkerThreadPool.is_task_completed(e[0]):
		return
	WorkerThreadPool.wait_for_task_completion(e[0])
	_adaptando.erase(id)
	var t0 := Time.get_ticks_usec()
	var trabajo: Dictionary = e[1]
	var img := Image.create_from_data(int(trabajo["n"]), int(trabajo["n"]), false, Image.FORMAT_RF, (trabajo["h"] as PackedFloat32Array).to_byte_array())
	var relieve := ImageTexture.create_from_image(img)
	var inst := (e[2][0] as PackedScene).instantiate()
	var mallas := {}
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		mallas[String(mi.name)] = (mi as MeshInstance3D).mesh
	inst.free()
	_monta(id, m, e[2], mallas, relieve, trabajo)
	ms_hilo_principal = maxf(ms_hilo_principal, (Time.get_ticks_usec() - t0) / 1000.0)
	ms_pasos.append("monta %.1f" % ((Time.get_ticks_usec() - t0) / 1000.0))


## En otro hilo: el relieve alrededor, en una rejilla alineada con el MODELO (sus ejes y su escala),
## como lo que sube o baja cada punto respecto del centro, en unidades del modelo. El shader de
## vertices (adapta_maravilla.gdshaderinc) lo lee para pegar la parte de abajo al suelo.
static func _rejilla(t: Dictionary) -> void:
	var m: Dictionary = t["m"]
	var n := Vector3(float(m.get("nx", 0)), float(m.get("ny", 1)), float(m.get("nz", 0))).normalized()
	var exa: Array = m.get("ex", [1, 0, 0])
	var eza: Array = m.get("ez", [0, 0, 1])
	var ex := Vector3(float(exa[0]), float(exa[1]), float(exa[2]))
	var ez := Vector3(float(eza[0]), float(eza[1]), float(eza[2]))
	var R: float = t["R"]
	var r0 := float(m.get("r0", R))
	var semilla: float = t["semilla"]
	var mar: float = t["mar"]
	var s := maxf(float(m.get("escala", 1.0)), 0.01)
	var giro := Basis(Vector3.UP, float(m.get("giro", 0.0)))
	# Media anchura de la rejilla, en unidades del modelo.
	var lado := (float(m.get("radio", 200.0)) * 1.15 + 20.0) / s
	var o := n * r0
	var N := REJILLA
	var h := PackedFloat32Array()
	h.resize(N * N)
	for j in N:
		for i in N:
			var p := giro * Vector3(-lado + 2.0 * lado * i / (N - 1), 0.0, -lado + 2.0 * lado * j / (N - 1)) * s
			var d := (o + ex * p.x + ez * p.z).normalized()
			h[j * N + i] = (d * PT.surface_radius(d, R, semilla, mar) - o).dot(n)
	var h0 := h[(N >> 1) * N + (N >> 1)]
	for k in h.size():
		h[k] = (h[k] - h0) / s
	t["h"] = h
	t["n"] = N
	t["rect"] = Vector4(-lado, -lado, lado, lado)
	t["alto"] = float(ADAPTA_ALTO.get(str(m.get("tipo", "")), 10.0)) / s


## Lo que la rejilla sube o baja el punto (x, z) del modelo (la cuenta del shader, en la CPU).
static func _desplaza(t: Dictionary, x: float, y: float, z: float) -> float:
	var h: PackedFloat32Array = t["h"]
	var N: int = t["n"]
	var r: Vector4 = t["rect"]
	var alto: float = t["alto"]
	if y >= alto:
		return 0.0
	var w := 1.0 - smoothstep(alto * 0.35, alto, y)
	var fx := clampf((x - r.x) / (r.z - r.x) * (N - 1), 0.0, N - 1.001)
	var fz := clampf((z - r.y) / (r.w - r.y) * (N - 1), 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var a := lerpf(h[j * N + i], h[j * N + i + 1], fx - i)
	var b := lerpf(h[(j + 1) * N + i], h[(j + 1) * N + i + 1], fx - i)
	return lerpf(a, b, fz - j) * w


## La cuenta del shader (adapta_maravilla.gdshaderinc) para la colision: los mismos triangulos, pegados.
static func _adapta_caras(caras: PackedVector3Array, t: Dictionary) -> PackedVector3Array:
	for k in caras.size():
		var v := caras[k]
		v.y += _desplaza(t, v.x, v.y, v.z)
		caras[k] = v
	return caras


# ------------------------------------------------------------ montaje

func _monta(id: String, m: Dictionary, res: Array, mallas: Dictionary, relieve: Texture2D, rejilla: Dictionary) -> void:
	var n := Vector3(float(m.get("nx", 0)), float(m.get("ny", 1)), float(m.get("nz", 0))).normalized()
	var ex: Array = m.get("ex", [1, 0, 0])
	var ez: Array = m.get("ez", [0, 0, 1])
	var nodo := Node3D.new()
	nodo.name = "Maravilla_" + id.get_slice("_m", 1)
	nodo.transform = Transform3D(Basis(Vector3(float(ex[0]), float(ex[1]), float(ex[2])), n,
		Vector3(float(ez[0]), float(ez[1]), float(ez[2]))), n * float(m.get("r0", planet_radius)))
	add_child(nodo)
	var modelo := Node3D.new()
	modelo.name = "Modelo"
	var s := float(m.get("escala", 1.0))
	modelo.transform = Transform3D(Basis(Vector3.UP, float(m.get("giro", 0.0))).scaled(Vector3(s, s, s)),
		Vector3(0.0, float(m.get("y", 0.0)), 0.0))
	nodo.add_child(modelo)
	var tipo := str(m.get("tipo", ""))
	var col_cristal := Vector3(0.5, 0.2, 0.95)
	var cc: Array = m.get("color", [])
	if cc.size() >= 3:
		col_cristal = Vector3(float(cc[0]), float(cc[1]), float(cc[2]))
	# El cristal: un material para los tres niveles (cada material nuevo son ~7 ms del hilo del juego).
	var mc: ShaderMaterial = null
	if mallas.has("cristal_0"):
		mc = ShaderMaterial.new()
		mc.shader = CRISTAL_SHADER
		mc.set_shader_parameter("color_cristal", col_cristal)
		mc.set_shader_parameter("nocturno", _noche)
		_relieve(mc, relieve, rejilla)
	var luces: Array = []
	var resplandor: Decal = null
	if tipo == "cristales":
		# El suelo no recibe luces puntuales (lo pinta el shader del terreno): el resplandor de la noche
		# se proyecta con un decal, una mancha del color del cristal que se apaga hacia fuera.
		var r := float(m.get("radio", 300.0)) / maxf(s, 0.01)
		resplandor = Decal.new()
		resplandor.size = Vector3(r * 1.5, 80.0, r * 1.5)
		resplandor.position = Vector3(0, 20.0, 0)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(0, 0, 0, 1))
		g.add_point(0.35, Color(0.45, 0.45, 0.45, 1))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		gt.width = 256
		gt.height = 256
		resplandor.texture_emission = gt
		resplandor.modulate = Color(col_cristal.x, col_cristal.y, col_cristal.z)
		resplandor.emission_energy = 0.0
		resplandor.albedo_mix = 0.0
		resplandor.upper_fade = 0.2
		resplandor.lower_fade = 0.2
		resplandor.distance_fade_enabled = true
		resplandor.distance_fade_begin = LUCES - 800.0
		resplandor.distance_fade_length = 800.0
		modelo.add_child(resplandor)
		var alto := float(m.get("alto", 150.0)) / maxf(s, 0.01)
		for k in 4:
			var a := TAU * k / 4.0 + 0.4
			var luz := OmniLight3D.new()
			luz.position = Vector3(cos(a) * alto * 0.7, alto * 0.08, sin(a) * alto * 0.7)
			luz.light_color = Color(col_cristal.x, col_cristal.y, col_cristal.z)
			luz.omni_range = alto * 1.3
			luz.omni_attenuation = 1.0
			luz.light_energy = 8.0
			luz.shadow_enabled = false
			luz.distance_fade_enabled = true
			luz.distance_fade_begin = LUCES - 800.0
			luz.distance_fade_length = 800.0
			luz.visible = _noche > 0.5
			modelo.add_child(luz)
			luces.append(luz)
	# Los niveles, de uno en uno en los fotogramas siguientes (_sigue_niveles): primero el de lejos,
	# que es el que se ve al montarse (a 85 km), y el de cerca el ultimo.
	var mats0: Array = []
	if mc:
		mats0.append(mc)
	_montadas[id] = {"nodo": nodo, "modelo": modelo, "mallas": mallas, "mats_cristal": [mc] if mc else [],
		"mats": mats0, "mat_hojas": null, "luces": luces, "resplandor": resplandor, "colision": null, "rejilla": rejilla,
		"tarea_col": -1, "niveles": (["copa"] if mallas.has("hojas_0") else []) + (["agua"] if mallas.has("agua_0") else [])
			+ (["lago"] if mallas.has("lago_0") else []) + [2, 1, 0]
			+ (["geiser"] if tipo == "geiser" else (["humo"] if tipo == "volcan" else [])), "res": res, "tipo": tipo,
		"relieve": relieve, "m": m, "mat_agua": null, "mats_lava": []}
	if tipo in ["geiser", "volcan"]:
		if surface:
			_montadas[id]["suelo"] = _suelo_en(n)
		else:
			print("  [Maravillas] geiser sin PlanetSurface: sin color de suelo")
	_t_bruma = 0.0
	print("[Maravillas] %s: %s (%s, x%.2f)" % [planet_id, str(m.get("nombre", id)), str(m.get("modelo", "")), s])


## Un nivel mas de la maravilla `id` (su roca con su material y su cristal con el compartido).
func _sigue_niveles(id: String) -> void:
	var e: Dictionary = _montadas[id]
	var pend: Array = e["niveles"]
	if pend.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var paso = pend.pop_front()
	if paso is String:
		# Los materiales de la copa y de las pozas, y el vapor del geiser, cada uno en su propio
		# fotograma (cada material nuevo cuesta lo suyo).
		if paso == "copa":
			e["mat_hojas"] = _mat_hojas(e["relieve"], e["rejilla"])
			(e["mats"] as Array).append(e["mat_hojas"])
		elif paso == "agua":
			var ma := ShaderMaterial.new()
			ma.shader = POZA_SHADER
			ma.set_shader_parameter("detalle", _textura_detalle())
			_relieve(ma, e["relieve"], e["rejilla"])
			e["mat_agua"] = ma
			(e["mats"] as Array).append(ma)
		elif paso == "lago":
			var ml := ShaderMaterial.new()
			ml.shader = LAVA_SHADER
			_relieve(ml, e["relieve"], e["rejilla"])
			ml.set_shader_parameter("nocturno_lava", _noche)
			ml.set_shader_parameter("bruma_fuerza", 0.5)
			(e["mats"] as Array).append(ml)
			(e["mats_lava"] as Array).append(ml)
			# Una sola malla, a todas las distancias (es pequeña y es lo que mas se ve de noche).
			_pon(e["modelo"], "lago_0", e["mallas"]["lago_0"], ml, [0.0, LEJOS], 0)
		elif paso == "humo":
			var mh := ShaderMaterial.new()
			mh.shader = VAPOR_SHADER
			mh.set_shader_parameter("ruido", GEISER.ruido())
			mh.set_shader_parameter("color_vapor", Color(0.62, 0.6, 0.58))
			mh.render_priority = 5
			mh.set_shader_parameter("bruma_fuerza", 0.5)
			(e["mats"] as Array).append(mh)
			var gv := GEISER.new()
			gv.name = "Humo"
			(e["modelo"] as Node3D).add_child(gv)
			gv.monta_volcan(e["m"], mh)
			e["geiser"] = gv
			# Luces de la lava (de noche encienden el humo y el suelo de alrededor).
			for l in (e["m"] as Dictionary).get("luces", []):
				var luz := OmniLight3D.new()
				luz.position = Vector3(float(l[0]), float(l[1]), float(l[2]))
				luz.light_color = Color(1.0, 0.45, 0.15)
				luz.omni_range = float(l[3]) * 1.6
				luz.omni_attenuation = 1.2
				luz.light_energy = 6.0
				luz.shadow_enabled = false
				luz.distance_fade_enabled = true
				luz.distance_fade_begin = LUCES * 2.0
				luz.distance_fade_length = 1500.0
				luz.visible = _noche > 0.4
				(e["modelo"] as Node3D).add_child(luz)
				(e["luces"] as Array).append(luz)
		elif paso == "geiser":
			var mv := ShaderMaterial.new()
			mv.shader = VAPOR_SHADER
			mv.set_shader_parameter("ruido", GEISER.ruido())
			# Despues de las nubes y la atmosfera del planeta (prioridad 1): el vapor no escribe
			# profundidad y, dibujado antes, le caia encima toda la bruma del cielo (no se veia la columna).
			mv.render_priority = 5
			(e["mats"] as Array).append(mv)
			var gz := GEISER.new()
			gz.name = "Geiser"
			(e["modelo"] as Node3D).add_child(gz)
			gz.monta(e["m"], mv)
			e["geiser"] = gz
		ms_hilo_principal = maxf(ms_hilo_principal, (Time.get_ticks_usec() - t0) / 1000.0)
		ms_pasos.append("%s %.1f" % [paso, (Time.get_ticks_usec() - t0) / 1000.0])
		return
	var k: int = paso
	# Lo grande (el volcan, kilometros) cambia de nivel mas lejos: a 1,7 km se le veia el de media.
	var f := clampf(float((e["m"] as Dictionary).get("radio", 300.0)) / 500.0, 1.0, 3.0)
	var tramos := [[0.0, CERCA * f], [CERCA * f, MEDIA * f], [MEDIA * f, LEJOS]]
	var mallas: Dictionary = e["mallas"]
	var res: Array = e["res"]
	var modelo: Node3D = e["modelo"]
	var roca: Mesh = mallas.get("roca_%d" % k)
	if roca:
		var mat := _mat_roca(str(e["tipo"]), res[1 + k * 2] as Texture2D, res[2 + k * 2] as Texture2D, k)
		if res.size() > 7 + k:
			mat.set_shader_parameter("tex_brillo", res[7 + k])
			if str(e["tipo"]) == "volcan":
				mat.set_shader_parameter("lava_fuerza", 1.0)
				mat.set_shader_parameter("nocturno_lava", _noche)
				(e["mats_lava"] as Array).append(mat)
			else:
				mat.set_shader_parameter("brillo_fuerza", 1.0)
		if e.has("suelo"):
			# El geiser: el pie se funde con el suelo de verdad del sitio y, si alli no hay nieve, lo
			# nevado del modelo toma ese color.
			mat.set_shader_parameter("color_suelo", e["suelo"][0])
			mat.set_shader_parameter("nieve_a", Color(0.58, 0.56, 0.52))
			mat.set_shader_parameter("nieve_fuerza", e["suelo"][1])
		_relieve(mat, e["relieve"], e["rejilla"])
		(e["mats"] as Array).append(mat)
		_pon(modelo, "roca_%d" % k, roca, mat, tramos[k], k)
	var cris: Mesh = mallas.get("cristal_%d" % k)
	if cris and not (e["mats_cristal"] as Array).is_empty():
		_pon(modelo, "cristal_%d" % k, cris, e["mats_cristal"][0], tramos[k], k)
	var agu: Mesh = mallas.get("agua_%d" % k)
	if agu and e.get("mat_agua") != null:
		_pon(modelo, "agua_%d" % k, agu, e["mat_agua"], tramos[k], k)
	var hoj: Mesh = mallas.get("hojas_%d" % k)
	if hoj and e.get("mat_hojas") != null:
		_pon(modelo, "hojas_%d" % k, hoj, e["mat_hojas"], tramos[k], k)
	_t_bruma = 0.0
	ms_hilo_principal = maxf(ms_hilo_principal, (Time.get_ticks_usec() - t0) / 1000.0)
	ms_pasos.append("nivel %d %.1f" % [k, (Time.get_ticks_usec() - t0) / 1000.0])


## El color del suelo en `n` y cuanta falta hace quitar la nieve del modelo (1 - nieve del sitio; donde
## no hay nieve lo nevado pasa a sinter gris, que casa con cualquier suelo), con la
## misma clasificacion que pinta el terreno (AmbientePlaneta.clasifica, como las piedras sembradas).
func _suelo_en(n: Vector3) -> Array:
	var b: Dictionary = AMBIENTE.clasifica(n, float(surface.get("terrain_seed")), float(surface.get("sea_level")),
		planet_radius, float(surface.get("_sem_linea_nieve")), bool(surface.get("biomas_extra")))
	var w_nieve := float(b.get("nieve", 0.0))
	var c: Color = (surface.get("_col_llano") as Color).lerp(surface.get("_col_desierto") as Color, float(b.get("desierto", 0.0))) 		.lerp(surface.get("_col_roca") as Color, float(b.get("roca", 0.0)) * 0.5).lerp(surface.get("_col_hielo") as Color, w_nieve)
	print("  [Maravillas] suelo del geiser: %s (nieve %.2f, desierto %.2f, roca %.2f)" % [c, w_nieve, float(b.get("desierto", 0.0)), float(b.get("roca", 0.0))])
	return [c, 1.0 - smoothstep(0.0, 0.3, w_nieve)]


## La copa del arbol: un material para sus tres niveles, con el verde del bosque del planeta.
func _mat_hojas(relieve: Texture2D, rejilla: Dictionary) -> ShaderMaterial:
	var mh := ShaderMaterial.new()
	mh.shader = HOJAS_SHADER
	mh.set_shader_parameter("hojas_tex", load(HOJAS_TEX_REI if OS.get_environment("ARBOLES") == "rei" else HOJAS_TEX))
	if surface and surface.get("_prep_ctx") is Dictionary and (surface.get("_prep_ctx") as Dictionary).has("copa"):
		mh.set_shader_parameter("tinte_copa", surface.get("_prep_ctx")["copa"])
	else:
		mh.set_shader_parameter("tinte_fuerza", 0.0)
	_relieve(mh, relieve, rejilla)
	return mh


func _pon(padre: Node3D, nombre: String, malla: Mesh, mat: Material, tramo: Array, k: int) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nombre
	mi.mesh = malla
	mi.material_override = mat
	mi.visibility_range_begin = float(tramo[0])
	mi.visibility_range_end = float(tramo[1])
	mi.visibility_range_begin_margin = 0.0 if k == 0 else float(tramo[0]) * 0.08
	mi.visibility_range_end_margin = float(tramo[1]) * 0.08
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	# El shader sube o baja la parte de abajo unos metros (el relieve): que no se recorte por la caja.
	mi.extra_cull_margin = 40.0
	# La sombra de lejos no se ve: solo los dos primeros niveles la echan.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(mi)


func _mat_roca(tipo: String, color: Texture2D, normal: Texture2D, k: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ROCA_SHADER
	mat.set_shader_parameter("tex_color", color)
	mat.set_shader_parameter("tex_normal", normal)
	mat.set_shader_parameter("detalle", _textura_detalle())
	var suelo := Color(0.55, 0.42, 0.24)
	var tinte := Color(0.6, 0.35, 0.2)
	var fuerza := 0.0
	if surface and tipo == "volcan":
		# La ceniza del pie se funde con el suelo del sitio (como el geiser); sin el tono de Blender, algo
		# mas oscura.
		mat.set_shader_parameter("albedo", 0.42)
		mat.set_shader_parameter("polvo_alto", 14.0)
		mat.set_shader_parameter("polvo_fuerza", 0.35)
		mat.set_shader_parameter("contraste", 1.18)
		mat.set_shader_parameter("saturacion", 0.9)
		mat.set_shader_parameter("bruma_fuerza", 0.5)
	elif surface and tipo == "geiser":
		# El sinter y el hielo se funden por el pie con la nieve del planeta.
		suelo = (surface.get("_col_hielo") as Color).lerp(Color(0.86, 0.89, 0.94), 0.4)
		mat.set_shader_parameter("polvo_alto", 1.6)
		mat.set_shader_parameter("polvo_fuerza", 0.5)
		# Sin el tono de Blender (AgX y -0,6 de exposicion) el sinter salia casi blanco.
		mat.set_shader_parameter("albedo", 0.8)
		mat.set_shader_parameter("contraste", 1.08)
		mat.set_shader_parameter("saturacion", 1.3)
	elif surface and tipo == "arbol":
		suelo = (surface.get("_col_llano") as Color).lerp(surface.get("_col_roca") as Color, 0.3)
		mat.set_shader_parameter("polvo_alto", 2.0)
		mat.set_shader_parameter("polvo_fuerza", 0.2)
		mat.set_shader_parameter("contraste", 1.08)
	elif surface:
		if tipo == "arco":
			# La arenisca toma el color del desierto del planeta (sin perder sus estratos).
			suelo = surface.get("_col_desierto")
			tinte = suelo
			fuerza = 0.4
			mat.set_shader_parameter("contraste", 1.15)
			mat.set_shader_parameter("saturacion", 1.2)
		else:
			suelo = (surface.get("_col_llano") as Color).lerp(surface.get("_col_roca") as Color, 0.5)
	if tipo == "cristales":
		# La roca de la geoda es baja y oscura: con el polvo de los arcos quedaba gris claro.
		mat.set_shader_parameter("polvo_alto", 1.2)
		mat.set_shader_parameter("polvo_fuerza", 0.35)
		mat.set_shader_parameter("contraste", 1.25)
	mat.set_shader_parameter("color_suelo", suelo)
	mat.set_shader_parameter("tinte", tinte)
	mat.set_shader_parameter("tinte_fuerza", fuerza)
	# El grano solo en el nivel de cerca (los otros se ven a mas de un km).
	mat.set_shader_parameter("fuerza_detalle", 0.55 if k == 0 else 0.0)
	return mat


static func _textura_detalle() -> Texture2D:
	if _detalle:
		return _detalle
	var ruido := FastNoiseLite.new()
	ruido.noise_type = FastNoiseLite.TYPE_CELLULAR
	ruido.frequency = 0.012
	ruido.fractal_type = FastNoiseLite.FRACTAL_FBM
	ruido.fractal_octaves = 4
	ruido.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = 6.0
	t.generate_mipmaps = true
	t.noise = ruido
	_detalle = t
	return t


func _relieve(mat: ShaderMaterial, relieve: Texture2D, r: Dictionary) -> void:
	mat.set_shader_parameter("relieve", relieve)
	mat.set_shader_parameter("relieve_rect", r["rect"])
	mat.set_shader_parameter("relieve_alto", float(r["alto"]))


## De cerca, colision: los triangulos de la media (roca y cristal), pegados al relieve como en el
## shader. Se pegan en otro hilo; aqui solo se sacan y se ponen.
func _cerca(id: String, m: Dictionary, dist: float) -> void:
	var e: Dictionary = _montadas[id]
	if e["colision"] != null or dist >= COLISION:
		return
	if int(e["tarea_col"]) < 0:
		var caras := PackedVector3Array()
		var mallas: Dictionary = e["mallas"]
		for nom in ["roca_1", "cristal_1"]:
			var malla: Mesh = mallas.get(nom)
			if malla:
				caras.append_array(malla.get_faces())
		e["caras"] = caras
		e["tarea_col"] = WorkerThreadPool.add_task(func(): e["caras"] = _adapta_caras(e["caras"], e["rejilla"]),
			false, "maravilla_colision")
		return
	if not WorkerThreadPool.is_task_completed(int(e["tarea_col"])):
		return
	WorkerThreadPool.wait_for_task_completion(int(e["tarea_col"]))
	var forma := ConcavePolygonShape3D.new()
	forma.set_faces(e["caras"])
	e.erase("caras")
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Roca"
	var cs := CollisionShape3D.new()
	cs.shape = forma
	cuerpo.add_child(cs)
	(e["modelo"] as Node3D).add_child(cuerpo)
	e["colision"] = cuerpo


func _desmonta(id: String) -> void:
	var e: Dictionary = _montadas[id]
	_montadas.erase(id)
	if is_instance_valid(e["nodo"]):
		(e["nodo"] as Node).queue_free()


# ------------------------------------------------------------ noche

func _noche_y_luces(delta: float, cam_local: Vector3) -> void:
	_t_sol -= delta
	if _t_sol > 0.0:
		return
	_t_sol = 1.0
	var sol := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	if sol == null or _montadas.is_empty():
		return
	for id in _montadas:
		var e: Dictionary = _montadas[id]
		var nodo: Node3D = e["nodo"]
		# La noche del SITIO de la maravilla (no la de la camara): asi se ve brillar desde el dia.
		var arriba := (global_transform.basis * nodo.position.normalized()).normalized()
		var alto_sol := arriba.dot(sol.global_transform.basis.z.normalized())
		var noche := 1.0 - smoothstep(-0.12, 0.10, alto_sol)
		for mc in e["mats_cristal"]:
			(mc as ShaderMaterial).set_shader_parameter("nocturno", noche)
		for ml in e.get("mats_lava", []):
			(ml as ShaderMaterial).set_shader_parameter("nocturno_lava", noche)
		for luz in e["luces"]:
			(luz as Light3D).visible = noche > 0.4
		if e["resplandor"]:
			(e["resplandor"] as Decal).emission_energy = 1.6 * noche
		_noche = noche


## La bruma del terreno en sus materiales (fog_disabled: la del Environment los velaba mucho mas que al
## suelo). Los parametros cambian con el tiempo y el clima: se copian cada medio segundo; el centro
## del planeta, cada fotograma (se mueve con su orbita).
func _bruma(delta: float) -> void:
	if _montadas.is_empty():
		return
	var centro := global_position
	_t_bruma -= delta
	var copia := {}
	if _t_bruma <= 0.0 and surface and surface.get("_material") is ShaderMaterial:
		_t_bruma = 0.5
		var mt := surface.get("_material") as ShaderMaterial
		for k in BRUMA:
			var v = mt.get_shader_parameter(k)
			if v != null:
				copia[k] = v
		var mar := float(surface.get("sea_level"))
		copia["r_mar"] = planet_radius + PT.MIN_HEIGHT + mar * PT.amplitud(planet_radius)
		copia["planet_radius"] = planet_radius
		copia["con_bruma"] = true
	for id in _montadas:
		for mt in _montadas[id]["mats"]:
			var sm := mt as ShaderMaterial
			sm.set_shader_parameter("centro_planeta", centro)
			for k in copia:
				sm.set_shader_parameter(k, copia[k])
