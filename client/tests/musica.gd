extends SceneTree

# La musica de fondo:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/musica.gd
#
# Un archivo de audio es de lo mas facil de romper en silencio. Si el
# .import no se genero, si la ruta cambia, si el bucle no se activa o si
# el bus se queda silenciado, el juego arranca igual y sin un solo error
# por consola: simplemente no suena. Y "no suena" es indistinguible de
# "tengo los altavoces bajados", asi que nadie lo reporta.
#
# El bucle en concreto no se nota probando: la pieza dura casi tres
# minutos, y sin `loop` el juego se queda mudo a partir de ahi.

const Musica = preload("res://scripts/MusicaFondo.gd")

var fallos := 0
var _m: Node = null
var _paso := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	# Se parte de los ajustes por defecto: si una tanda anterior dejo la
	# musica silenciada en user://musica.cfg, el banco mediria eso.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Musica.AJUSTES))
	_m = Musica.new()
	get_root().add_child(_m)


func _process(delta: float) -> bool:
	# El _ready del nodo corre al entrar en el arbol, que en un banco de
	# SceneTree no ha pasado todavia cuando termina _initialize.
	_paso += 1
	if _paso < 2:
		return false

	print("--- El archivo ---")
	comprueba("existe la pista", ResourceLoader.exists(Musica.PISTA), Musica.PISTA)
	var flujo = load(Musica.PISTA)
	comprueba("carga como audio", flujo is AudioStream,
		str(flujo.get_class()) if flujo else "null")
	if flujo is AudioStreamMP3:
		comprueba("suena en bucle", flujo.loop,
			"sin esto el juego se queda mudo a los %.1f minutos" % (flujo.get_length() / 60.0))
		print("       duracion: %.1f s" % flujo.get_length())

	print("")
	print("--- El reproductor ---")
	var rep: AudioStreamPlayer = _m.get_node_or_null("AudioStreamPlayer")
	if rep == null:
		for h in _m.get_children():
			if h is AudioStreamPlayer:
				rep = h
	comprueba("hay reproductor", rep != null)
	if rep:
		comprueba("esta sonando", rep.playing)
		comprueba("va por el bus de musica", rep.bus == "Musica", rep.bus)

	var bus := AudioServer.get_bus_index("Musica")
	comprueba("existe el bus Musica", bus != -1)
	if bus != -1:
		comprueba("el bus manda al maestro",
			AudioServer.get_bus_send(bus) == "Master",
			AudioServer.get_bus_send(bus))

	print("")
	print("--- El fundido de entrada ---")
	# Arranca en silencio y sube sola. Sin comprobarlo, un fundido que se
	# quedase a medias dejaria la musica inaudible para siempre.
	var al_empezar := AudioServer.get_bus_volume_db(bus)
	# Con margen: el nodo lleva ya un par de fotogramas reales en el
	# arbol cuando se mide, asi que ha empezado a subir. Lo que se
	# comprueba es que ARRANCA en silencio, no que siga alli.
	comprueba("empieza en silencio", al_empezar <= Musica.VOLUMEN_MINIMO + 3.0,
		"%.1f dB" % al_empezar)
	_corre(3.0)
	var tras_fundir := AudioServer.get_bus_volume_db(bus)
	comprueba("llega a su volumen", absf(tras_fundir - _m.volumen) < 0.5,
		"%.1f dB, esperado %.1f" % [tras_fundir, _m.volumen])
	comprueba("y el bus no queda silenciado", not AudioServer.is_bus_mute(bus))

	print("")
	print("--- Silenciar y agachar ---")
	_m.silencia(true)
	_corre(3.0)
	comprueba("silenciada baja del todo",
		AudioServer.get_bus_volume_db(bus) <= Musica.VOLUMEN_MINIMO + 0.01,
		"%.1f dB" % AudioServer.get_bus_volume_db(bus))
	_m.silencia(false)
	_corre(3.0)
	_m.agacha(true)
	_corre(3.0)
	var agachada := AudioServer.get_bus_volume_db(bus)
	comprueba("agachada baja pero se sigue oyendo",
		absf(agachada - (_m.volumen + Musica.AGACHE_DB)) < 0.5,
		"%.1f dB" % agachada)

	print("")
	print("--- Los ajustes se guardan ---")
	_m.sube(-6.0)
	var cfg := ConfigFile.new()
	comprueba("se escribe el archivo de ajustes", cfg.load(Musica.AJUSTES) == OK)
	comprueba("guarda el volumen",
		absf(float(cfg.get_value("musica", "volumen", 0.0)) - _m.volumen) < 0.01,
		"%.1f dB" % float(cfg.get_value("musica", "volumen", 0.0)))

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
	return true


# El fundido va por segundos, no por fotogramas: un banco sin ventana no
# tiene fotogramas de 16 ms, asi que se le da el tiempo a mano.
func _corre(segundos: float) -> void:
	var paso := 0.05
	for i in range(int(segundos / paso)):
		_m._process(paso)
