extends Node

# ============================================================
#  PRECALENTADO DE SHADERS
#
#  El PRIMER material de cada shader lo compila: 20-200 ms en el hilo
#  principal (planet_biomes, 199 ms; fondo_marino, 70; los impostores, 32...;
#  ~850 ms entre todos, medido con tests/coste_shaders.gd). Sin esto esa
#  compilacion caia en mitad de la partida -al entrar en un sistema, al bajar
#  a un planeta, al ver el mar por primera vez- y cada una era un tiron.
#
#  Al arrancar el juego se compilan todos, UNO POR FOTOGRAMA, mientras se esta
#  en el login. Se guardan los materiales: si el Shader se liberase, el
#  siguiente load() lo volveria a compilar.
#
#  No corre en los bancos (--script), que miden tiempos: PRECALENTAR=1 lo
#  fuerza, PRECALENTAR=0 lo quita.
# ============================================================

const CARPETAS := ["res://shaders"]

var _pendientes: Array[String] = []
var _guardados: Array = []
var hecho := false
var ms_total := 0.0


func _ready() -> void:
	var forzar := OS.get_environment("PRECALENTAR")
	var en_banco := "--script" in OS.get_cmdline_args() or "-s" in OS.get_cmdline_args()
	if forzar == "0" or (en_banco and forzar != "1") or DisplayServer.get_name() == "headless":
		hecho = true
		set_process(false)
		return
	for carpeta in CARPETAS:
		var dir := DirAccess.open(carpeta)
		if dir == null:
			continue
		for f in dir.get_files():
			# En el paquete exportado los recursos van como .gdshader.remap.
			var nombre := f.trim_suffix(".remap")
			if nombre.ends_with(".gdshader"):
				_pendientes.append(carpeta + "/" + nombre)
	# Los mas caros primero: son los que mas tirones darian si no se llegase.
	for caro in ["planet_biomes", "fondo_marino", "planet_gas", "arboles_impostor",
			"vegetacion_viento", "arboles_mascara", "planet_clouds_vol", "planet_city"]:
		var ruta := "res://shaders/%s.gdshader" % caro
		if _pendientes.has(ruta):
			_pendientes.erase(ruta)
			_pendientes.push_front(ruta)


# Los StandardMaterial3D tambien compilan su shader la primera vez (~19 ms),
# uno por combinacion de opciones, y lo comparten mientras viva alguno. Estos
# son los por defecto de lo sembrado (PlanetSurface._material_mm).
func _materiales_estandar() -> void:
	for doble_cara in [true, false]:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.95
		if doble_cara:
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_guardados.append(mat)


func _process(_delta: float) -> void:
	if _pendientes.is_empty():
		if not hecho:
			var u := Time.get_ticks_usec()
			_materiales_estandar()
			ms_total += float(Time.get_ticks_usec() - u) / 1000.0
		hecho = true
		set_process(false)
		return
	var ruta: String = _pendientes.pop_front()
	var u := Time.get_ticks_usec()
	var sh := load(ruta) as Shader
	if sh != null:
		var m := ShaderMaterial.new()
		m.shader = sh
		# Pedir los uniformes termina de procesarlo (medido: sin esto, el
		# primer set_shader_parameter del juego aun costaba ~30 ms).
		sh.get_shader_uniform_list()
		_guardados.append(m)
	ms_total += float(Time.get_ticks_usec() - u) / 1000.0
