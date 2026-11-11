extends Node
const OpcionesVideo = preload("res://scripts/OpcionesVideo.gd")

# SSAO SOLO A PIE (16/10/2026)
#
# Con el SSAO encendido Godot hace un pase previo de normales que ejecuta OTRA
# VEZ el shader de cada material opaco. El del planeta (terreno y oceano) es
# carisimo por pixel: medido en el sitio de inicio a 1920x1080, el SSAO costaba
# 12,5 ms de GPU (42 -> 29,7), y bajarle la calidad no cambiaba nada. Volando
# sobre el planeta apenas se nota; donde se ve es en interiores (hangar de la
# ciudad, nave por dentro). A pie por el planeta, al aire libre, va apagado. EstacionSesion pone su
# propio entorno y no pasa por aqui.
#
# SSAO_SIEMPRE=1 lo deja como antes (encendido siempre).

var _main: Node
var _env: Environment
var _t := 0.0
var _siempre := OS.get_environment("SSAO_SIEMPRE") == "1"

# RESOLUCION DINAMICA (16/10/2026, objetivo 60 fps): cada medio segundo mira el
# tiempo de GPU del fotograma y mueve la escala 3D (FSR) entre ESCALA_MIN y 1:
# baja si pasa de GPU_ALTO ms, sube si queda por debajo de GPU_BAJO. Dentro de
# la nave va a resolucion completa; volando sobre el planeta baja lo justo.
# ESCALA_FIJA=<x> la clava (bancos); CALIDAD_ALTA=1 la deja en 1.
const ESCALA_MIN := 0.65
const GPU_ALTO := 15.5
const GPU_BAJO := 12.5
var _dinamica := OS.get_environment("ESCALA_FIJA") == "" and OS.get_environment("CALIDAD_ALTA") != "1"
var _t_escala := 0.0
var _gpu_suma := 0.0
var _gpu_n := 0


func setup(main: Node, env: Environment) -> void:
	_main = main
	_env = env
	# Calidad de serie (16/10/2026, objetivo 60 fps a 1920x1080): sin MSAA (queda el
	# FXAA), escala 3D 75 % con FSR (project.godot), nubes a 20 pasos y sombras a
	# 200 m. CALIDAD_ALTA=1 vuelve a lo de antes (MSAA 4x, escala 1, 48, 400 m).
	if OS.get_environment("CALIDAD_ALTA") == "1":
		var vp := main.get_viewport()
		vp.msaa_3d = Viewport.MSAA_4X
		vp.scaling_3d_scale = 1.0
		for l in main.find_children("*", "DirectionalLight3D", true, false):
			if (l as DirectionalLight3D).shadow_enabled:
				(l as DirectionalLight3D).directional_shadow_max_distance = 400.0
		# Los pasos de las nubes los pone ShipController al crear su material.


func _process(delta: float) -> void:
	_escala_dinamica(delta)
	if _env == null or _siempre:
		return
	# Opciones de video (F9): siempre o nunca, sin mirar donde se esta.
	if OpcionesVideo.ssao_modo != "auto":
		var quiero := OpcionesVideo.ssao_modo == "siempre"
		if _env.ssao_enabled != quiero:
			_env.ssao_enabled = quiero
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	var a_pie := false
	if _main.get("current_hangar_node") != null:
		a_pie = true
	# El metro de la ciudad (subte, ascensor). ModoAPie.a_pie() no sirve: es
	# cierto en cualquier sitio a pie, tambien al aire libre.
	var metro := get_tree().get_first_node_in_group("metro_ciudad")
	if metro != null and metro.has_method("lugar_piloto") and str(metro.lugar_piloto()) != "":
		a_pie = true
	# Dentro de la nave: la camara activa es la del interior (HangarInterior).
	# NO basta con is_on_foot: tambien vale a pie por el planeta, al aire libre,
	# y ahi el SSAO cuesta lo mismo que volando.
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var hi = _main.get_node_or_null("HangarInterior")
		if hi != null and hi.is_ancestor_of(cam):
			a_pie = true
	if _env.ssao_enabled != a_pie:
		_env.ssao_enabled = a_pie


func _escala_dinamica(delta: float) -> void:
	if not _dinamica or _main == null or not OpcionesVideo.res_dinamica:
		return
	var vp := _main.get_viewport()
	var rid := vp.get_viewport_rid()
	if _t_escala == 0.0:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	_gpu_suma += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	_gpu_n += 1
	_t_escala += delta
	if _t_escala < 0.5:
		return
	var gpu := _gpu_suma / maxf(1.0, float(_gpu_n))
	_t_escala = 0.0001
	_gpu_suma = 0.0
	_gpu_n = 0
	# Los limites y el objetivo, de las opciones de video (F9); de serie,
	# ESCALA_MIN..1 y GPU_ALTO/GPU_BAJO (60 fps).
	var e := vp.scaling_3d_scale
	var e_min := OpcionesVideo.escala_min
	var e_max := OpcionesVideo.escala_max
	if gpu > OpcionesVideo.gpu_alto() and e > e_min:
		vp.scaling_3d_scale = maxf(e_min, e - 0.05)
	elif gpu < OpcionesVideo.gpu_bajo() and e < e_max:
		vp.scaling_3d_scale = minf(e_max, e + 0.05)
