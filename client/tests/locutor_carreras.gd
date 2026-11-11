extends SceneTree

# EL LOCUTOR DE LAS CARRERAS DE LA CANTINA, SIN SERVIDOR
#
#     node server/tests/vuelca_circuito.js                (una vez: el circuito de Jita Prime I)
#     node server/locutor_carreras/genera.js              (una vez: las frases grabadas con F5)
#     NAVES_SERVIDOR=ws://127.0.0.1:1 "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client -s res://tests/locutor_carreras.gd
#
# Con ventana y GRABA=<archivo.wav> graba lo que se oye en la sala (el locutor y una musica en el bus
# de la radio, para oir como baja), y con FOTOS=<dir> saca una foto de la tele en cada frase.
#
# Monta la cantina como cantina_fotos.gd, con una radio falsa, y le pasa una carrera guionizada por las
# señales de NetworkManager, como el servidor: se abren las apuestas, salida, verde, un adelantamiento
# por el segundo puesto, un jugador que se pone lider, un piloto de la casa que le recupera la cabeza,
# ultima vuelta, meta y premio. Comprueba que el locutor dice la frase de cada momento -con el nombre
# del piloto si es de la casa y sin nombre si es el jugador-, que nunca se pisan, que la radio baja
# mientras habla y vuelve despues, y que al salir de la sala se calla.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")

const RADIO_FALSA := """extends Node
var en_nave := false
var agachada := false
var agachada_locutor := false
var veces_agachada := 0
var _antes := false
func marca_altavoz(_a, _b): pass
func stream_actual(): return null
func segmento(): return {}
func posicion(): return 0.0
func _process(delta):
	if agachada_locutor and not _antes:
		veces_agachada += 1
	_antes = agachada_locutor
	var bus := AudioServer.get_bus_index("Radio")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, move_toward(AudioServer.get_bus_volume_db(bus), -14.0 if agachada_locutor else -4.0, 40.0 * delta))
"""

var fallos := 0
var _cam: Camera3D
var _hangar: Node3D
var _metro: Node3D
var _cantina: Node3D
var _locutor: Node
var _radio: Node
var _red: Node
var _c: Dictionary = {}
var _cid := ""
var _ids: Array = []
var _nombres := {}
var _fotos := ""
var _grabador: AudioEffectRecord = null
var _fotos_hechas := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
		quit(1))
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.02, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.25, 0.27, 0.32)
	e.ambient_light_energy = 0.35
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = e
	mundo.add_child(we)
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	mundo.add_child(holder)
	_hangar = Hangar.new()
	holder.add_child(_hangar)
	_cam = Camera3D.new()
	_cam.fov = 75.0
	_cam.near = 0.05
	_cam.far = 2000.0
	mundo.add_child(_cam)
	_cam.current = true
	# La radio falsa: lo justo para la cantina (su altavoz) y para ver si el locutor la baja.
	var gs := GDScript.new()
	gs.source_code = RADIO_FALSA
	gs.reload()
	_radio = Node.new()
	_radio.set_script(gs)
	_radio.add_to_group("radio")
	get_root().add_child(_radio)
	_arranca.call_deferred()


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


func _arranca() -> void:
	await process_frame
	_hangar.monta()
	_metro = Metro.new()
	_hangar.add_child(_metro)
	_metro.monta()
	await _dura(0.5)
	_cantina = _metro.get("_cantina")
	_locutor = _cantina.get("locutor") if _cantina != null else null
	comprueba("la cantina tiene su locutor", _locutor != null)
	if _locutor == null:
		quit(1)
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://tests/datos/circuito_banco.json"))
	_c = d["circuito"]
	_cid = str(_c["id"])
	var pid := str(d["planeta"]["id"])
	for r in _c["plano"]["rivales"]:
		_ids.append(str(r["id"]))
		_nombres[str(r["id"])] = str(r["nombre"])
	# El jugador, el cuarto: a el le toca la cuota mas alta y ponerse lider un rato.
	_ids.insert(3, "jbanco")
	_nombres["jbanco"] = "PilotoCarga"
	comprueba("indice cargado: frases de cada momento", _locutor.frases_de("apertura") > 0 and _locutor.frases_de("gana") > 0
		and _locutor.frases_de("premio_uno") > 0, "%d de apertura, %d de meta" % [_locutor.frases_de("apertura"), _locutor.frases_de("gana")])
	comprueba("tiene grabados a los pilotos de la casa", _ids.all(func(i): return i == "jbanco" or _locutor.conoce(_nombres[i])),
		", ".join(_ids.map(func(i): return _nombres[i])))
	comprueba("al jugador no lo conoce", not _locutor.conoce("PilotoCarga"))
	comprueba("callado antes de entrar", not _locutor.activo)
	_red = get_root().get_node("NetworkManager")
	_red.planet_cities = {pid: {"circuitos": [_c]}}
	var mira_y: float = Metro.Y_CANTINA
	_cam.look_at_from_position(_metro.to_global(Vector3(Metro.GX_GALERIA, mira_y + 1.6, 19.0)),
		_metro.to_global(Vector3(Metro.GX_GALERIA, mira_y + 3.2, 10.0)), _hangar.global_transform.basis.y)
	_fotos = OS.get_environment("FOTOS") if DisplayServer.get_name() != "headless" else ""
	if _fotos != "":
		DirAccess.make_dir_recursive_absolute(_fotos)
	_prepara_grabacion()
	_cantina.dentro_banco = true
	await _dura(0.3)
	comprueba("al entrar en la sala se enciende", _locutor.activo)
	var tele = _cantina.get("_tele")
	tele.planetas_banco = {pid: d["planeta"]}
	tele.al_entrar({"circuitos": [{"id": _cid, "nombre": _c["nombre"], "planetId": pid, "planeta": "Jita Prime I"}]})
	await _carrera()
	_revisa()
	# Fuera de la sala: se calla en el acto.
	_locutor.di("relleno")
	_cantina.dentro_banco = false
	await _dura(0.3)
	comprueba("al salir de la sala se calla y suelta la radio", not _locutor.activo and not _locutor.habla()
		and not _radio.agachada_locutor)
	comprueba("fuera no acepta frases", not _locutor.di("relleno"))
	_termina_grabacion()
	print("\n" + ("Todo bien" if fallos == 0 else "%d fallo(s)" % fallos))
	quit(1 if fallos else 0)


## Una carrera de dos vueltas, en tiempo real (el locutor necesita su tiempo para hablar).
func _carrera() -> void:
	var cuotas := {}
	var k := 0
	for id in _ids:
		cuotas[id] = [3.1, 1.6, 6.4, 12.5, 5.2, 8.3, 9.1, 7.7][k % 8]
		k += 1
	_red.emit_signal("carrera_evento", {"circuitoId": _cid, "carreraId": "banco1", "tipo": "abre", "texto": "abre", "cuotas": cuotas,
		"cantina": true})
	var fav := _nombres[_ids[1]] as String
	var alta := _nombres[_ids[3]] as String
	print("  (favorito %s, cuota mas alta %s)" % [fav, alta])
	var L: float = float(_c["plano"]["largo"])
	var INSCRIPCION := 22.0
	var SALIDA := 5.0
	var vueltas := 2
	var t := 0.0
	var verde := INSCRIPCION + SALIDA
	var avisado := {}
	var metas := {}
	var fin_premio := -1.0
	var muestras := 0
	var agachada_hablando := 0
	while true:
		var fase := "inscripcion" if t < INSCRIPCION else ("salida" if t < verde else "corriendo")
		var tv := t - verde
		if fase == "salida" and not avisado.has("salida"):
			avisado["salida"] = true
			_red.emit_signal("carrera_evento", {"circuitoId": _cid, "carreraId": "banco1", "tipo": "salida", "texto": "Pilotos a la parrilla"})
		if fase == "corriendo" and not avisado.has("verde"):
			avisado["verde"] = true
			_red.emit_signal("carrera_evento", {"circuitoId": _cid, "carreraId": "banco1", "tipo": "verde", "texto": "¡Verde! ¡Arrancan!"})
		# El orden, por tramos: el 3º pasa al 2º; el jugador se pone primero; el de la casa le recupera la cabeza.
		var orden: Array = [_ids[0], _ids[1], _ids[2], _ids[3]]
		if tv >= 12.0:
			orden = [_ids[0], _ids[2], _ids[1], _ids[3]]
		if tv >= 26.0:
			orden = [_ids[3], _ids[0], _ids[2], _ids[1]]
		if tv >= 40.0:
			orden = [_ids[0], _ids[3], _ids[2], _ids[1]]
		orden.append_array(_ids.slice(4))
		var lider_vuelta := 1 if tv >= 50.0 else 0
		var filas: Array = []
		for id in _ids:
			var pos: int = orden.find(id) + 1
			var dd := maxf(tv, 0.0) * 48.0 - pos * 9.0
			var est := "corre"
			var tiempo := 0.0
			# La meta: el lider a los 62 s, los demas uno por segundo.
			if tv >= 62.0 + (pos - 1):
				est = "fin"
				tiempo = 62.0 + pos
				if not metas.has(id):
					metas[id] = true
					_red.emit_signal("carrera_evento", {"circuitoId": _cid, "carreraId": "banco1", "tipo": "meta",
						"texto": "%s cruza la meta: 1:0%d.4" % [_nombres[id], pos]})
			filas.append([id, _nombres[id], 1 if id == "jbanco" else 0, dd, 0.0, 48.0 if fase == "corriendo" else 0.0,
				lider_vuelta if pos == 1 else 0, pos, est, tiempo])
		var todos_fin := metas.size() == _ids.size()
		_red.emit_signal("carrera_estado", {"circuitoId": _cid, "carreraId": "banco1", "modo": "carrera",
			"estado": "fin" if todos_fin else fase, "quedan": maxf(0.0, (INSCRIPCION - t if fase == "inscripcion" else verde - t)) * 1000.0,
			"reloj": maxf(0.0, tv) * 1000.0, "vueltas": vueltas, "bolsa": 4600, "pilotos": filas})
		if todos_fin and fin_premio < 0.0:
			fin_premio = t
			_red.emit_signal("cantina_premio", {"circuitoId": _cid, "nombre": _c["nombre"], "ganador": _nombres[_ids[0]],
				"cobran": [{"nombre": "PilotoCarga", "cantidad": 460}]})
		if _locutor.habla():
			muestras += 1
			if _radio.agachada_locutor:
				agachada_hablando += 1
		await _foto_si_habla()
		await _dura(0.2)
		t += 0.2
		# Se acaba cuando ha dicho lo del premio y ha terminado de hablar (o, como mucho, 40 s despues).
		if fin_premio >= 0.0 and ((not _locutor.habla() and _dijo("premio_uno")) or t - fin_premio > 40.0):
			break
	await _dura(0.6)
	comprueba("la radio baja mientras habla", muestras > 0 and agachada_hablando >= muestras * 0.95,
		"%d de %d muestras" % [agachada_hablando, muestras])
	comprueba("y vuelve cuando calla", not _radio.agachada_locutor)


func _dijo(evento: String, piloto: String = "*") -> bool:
	for x in _locutor.dicho:
		if str(x["evento"]) == evento and (piloto == "*" or str(x["piloto"]) == piloto):
			return true
	return false


func _revisa() -> void:
	var dicho: Array = _locutor.dicho
	print("\n  Lo que ha dicho el locutor:")
	var t0: float = float(dicho[0]["t0"]) if not dicho.is_empty() else 0.0
	for x in dicho:
		print("   %6.1f-%6.1f s  [%s%s] %s" % [float(x["t0"]) - t0, float(x["t1"]) - t0, x["evento"],
			(" · " + str(x["piloto"])) if str(x["piloto"]) != "" else "", x["texto"]])
	print("")
	var fav := _nombres[_ids[1]] as String
	var alta := _nombres[_ids[3]] as String
	comprueba("apuestas abiertas", _dijo("apertura"))
	comprueba("el favorito, con su nombre", _dijo("favorito", fav), fav)
	comprueba("la cuota mas alta: el jugador, sin nombre", _dijo("cuota_alta_jugador"), alta)
	comprueba("la salida", _dijo("salida"))
	comprueba("el verde", _dijo("verde"))
	comprueba("el adelantamiento por el segundo puesto", _dijo("adelanta", _nombres[_ids[2]]), _nombres[_ids[2]])
	comprueba("el jugador lider, sin nombre", _dijo("lider_generico"))
	comprueba("el de la casa recupera la cabeza", _dijo("lider", _nombres[_ids[0]]), _nombres[_ids[0]])
	comprueba("ultima vuelta del lider", _dijo("ultima", _nombres[_ids[0]]))
	comprueba("gana, con su nombre (una sola vez)", dicho.filter(func(x): return str(x["evento"]).begins_with("gana")).size() == 1
		and _dijo("gana", _nombres[_ids[0]]))
	comprueba("quien cobra", _dijo("premio_uno"))
	var pisa := 0
	for i in range(1, dicho.size()):
		if float(dicho[i]["t0"]) < float(dicho[i - 1]["t1"]) - 0.01:
			pisa += 1
	comprueba("nunca se pisan dos frases", pisa == 0 and dicho.size() >= 10, "%d frases, %d solapes" % [dicho.size(), pisa])
	var repetidas := 0
	for i in range(1, dicho.size()):
		if dicho[i]["texto"] == dicho[i - 1]["texto"]:
			repetidas += 1
	comprueba("no repite la misma frase seguida", repetidas == 0)


func _foto_si_habla() -> void:
	if _fotos == "" or _locutor.dicho.size() <= _fotos_hechas:
		return
	_fotos_hechas = _locutor.dicho.size()
	await _dura(1.2)
	await RenderingServer.frame_post_draw
	var x: Dictionary = _locutor.dicho[_fotos_hechas - 1]
	get_root().get_texture().get_image().save_png(_fotos.path_join("%02d_%s.png" % [_fotos_hechas, x["evento"]]))


## GRABA=<archivo.wav>: lo que llega al bus Master (el locutor en la sala y una musica en el bus de la radio).
func _prepara_grabacion() -> void:
	var ruta := OS.get_environment("GRABA")
	if ruta == "" or DisplayServer.get_name() == "headless":
		return
	if AudioServer.get_bus_index("Radio") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Radio")
		AudioServer.set_bus_send(idx, "Master")
	var musica := AudioStreamPlayer.new()
	var m = load("res://assets/musica/espacio_retro_80.mp3")
	if m is AudioStreamMP3:
		(m as AudioStreamMP3).loop = true
	musica.stream = m
	musica.bus = "Radio"
	musica.volume_db = -8.0
	get_root().add_child(musica)
	musica.play()
	_grabador = AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, _grabador)
	_grabador.set_recording_active(true)


func _termina_grabacion() -> void:
	if _grabador == null:
		return
	_grabador.set_recording_active(false)
	var w := _grabador.get_recording()
	if w != null:
		w.save_to_wav(OS.get_environment("GRABA"))
		print("  grabado en ", OS.get_environment("GRABA"), " (%.0f s)" % w.get_length())
