extends Node

# ============================================================
#  MUSICA DE FONDO
#
#  Va en su PROPIO bus, no en el maestro. El motor y el viento
#  (ShipAudio) son continuos y ocupan el mismo sitio del espectro: sin
#  un bus aparte no hay forma de bajar la musica sin bajar tambien la
#  nave, y acaba pasando que se apaga todo.
#
#  Ademas el bus permite AGACHARLA en los momentos en que hace falta oir
#  la nave -reentrada, combate- sin tocar el reproductor ni cortar la
#  pieza.
#
#  El volumen y el silencio se guardan en user://musica.cfg. Es un
#  ajuste de gusto: tener que volver a ponerlo en cada arranque acaba
#  con que la gente lo deje apagado.
# ============================================================

const PISTA := "res://assets/musica/espacio_retro_80.mp3"
const AJUSTES := "user://musica.cfg"

# Volumen por defecto, en decibelios. La pieza esta bien nivelada y a
# 0 dB tapa el motor: -14 la deja debajo, que es donde tiene que estar
# una musica de fondo.
const VOLUMEN_POR_DEFECTO := -14.0
const VOLUMEN_MINIMO := -40.0
const VOLUMEN_MAXIMO := 0.0

# Cuanto tarda en entrar al arrancar y en subir o bajar al agacharla.
# Un corte seco se oye como un fallo del juego.
const FUNDIDO := 1.8

# Cuanto se agacha cuando algo tiene que oirse por encima.
const AGACHE_DB := -12.0

var _reproductor: AudioStreamPlayer
var _bus := -1
var volumen: float = VOLUMEN_POR_DEFECTO
var silenciada: bool = false

var _agachada: bool = false
# Cedida a la radio de la nave (Radio.gd): dos musicas a la vez son ruido.
var _cedida: bool = false
# Volumen que se esta aplicando ahora mismo, para poder fundir.
var _actual: float = VOLUMEN_MINIMO


func _ready() -> void:
	name = "MusicaFondo"
	# Sigue sonando con el juego en pausa: una pantalla de muerte en
	# silencio absoluto se lee como que el juego se ha colgado.
	process_mode = Node.PROCESS_MODE_ALWAYS

	_bus = _crea_bus()
	_carga()

	var stream := load(PISTA)
	if stream == null:
		push_warning("MusicaFondo: no se pudo cargar " + PISTA)
		return
	# En bucle. Un AudioStreamPlayer no repite por su cuenta: sin esto la
	# musica suena una vez y el juego se queda mudo a los tres minutos,
	# que es un fallo que no se nota probando treinta segundos.
	if stream is AudioStreamMP3:
		stream.loop = true

	_reproductor = AudioStreamPlayer.new()
	_reproductor.stream = stream
	_reproductor.bus = AudioServer.get_bus_name(_bus)
	_reproductor.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_reproductor)
	_reproductor.play()

	# Entra fundiendo desde el silencio.
	_actual = VOLUMEN_MINIMO
	AudioServer.set_bus_volume_db(_bus, _actual)


func _crea_bus() -> int:
	var idx := AudioServer.get_bus_index("Musica")
	if idx != -1:
		return idx
	idx = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, "Musica")
	AudioServer.set_bus_send(idx, "Master")
	return idx


func _process(delta: float) -> void:
	if _bus < 0:
		return
	var objetivo := VOLUMEN_MINIMO
	if not silenciada and not _cedida:
		objetivo = volumen + (Ajustes.f("musica_agache_db", AGACHE_DB) if _agachada else 0.0)
	# El fundido va en decibelios por segundo, no por fotograma: un banco
	# sin ventana no tiene fotogramas de 16 ms.
	var paso := (VOLUMEN_MAXIMO - VOLUMEN_MINIMO) / Ajustes.f("musica_fundido_s", FUNDIDO) * delta
	_actual = move_toward(_actual, objetivo, paso)
	AudioServer.set_bus_volume_db(_bus, _actual)
	# Por debajo del minimo no se oye nada: se silencia el bus entero
	# para no gastar en decodificar y mezclar una pista inaudible.
	AudioServer.set_bus_mute(_bus, _actual <= VOLUMEN_MINIMO + 0.01)


# Agacha la musica mientras haga falta oir otra cosa.
func agacha(si: bool) -> void:
	_agachada = si


# Se calla del todo (con fundido) mientras suena la radio de la nave. No
# se guarda: es un estado del momento, no un ajuste.
func cede(si: bool) -> void:
	_cedida = si


func silencia(si: bool) -> void:
	silenciada = si
	_guarda()


func alterna() -> void:
	silencia(not silenciada)


func sube(db: float) -> void:
	volumen = clampf(volumen + db, VOLUMEN_MINIMO, VOLUMEN_MAXIMO)
	if volumen > VOLUMEN_MINIMO:
		silenciada = false
	_guarda()


func _unhandled_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey and evento.pressed and not evento.echo):
		return
	match evento.keycode:
		KEY_M:
			alterna()
			get_viewport().set_input_as_handled()
		KEY_BRACKETLEFT:
			sube(-3.0)
			get_viewport().set_input_as_handled()
		KEY_BRACKETRIGHT:
			sube(3.0)
			get_viewport().set_input_as_handled()


func _guarda() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("musica", "volumen", volumen)
	cfg.set_value("musica", "silenciada", silenciada)
	cfg.save(AJUSTES)


func _carga() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(AJUSTES) != OK:
		return
	volumen = clampf(float(cfg.get_value("musica", "volumen", VOLUMEN_POR_DEFECTO)),
		VOLUMEN_MINIMO, VOLUMEN_MAXIMO)
	silenciada = bool(cfg.get_value("musica", "silenciada", false))
