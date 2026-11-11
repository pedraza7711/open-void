extends SceneTree

# LA ESTRUCTURA QUE SE OYE (EstructuraSonora.gd, 20/10/2026):
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/estructura_sonora.gd
#
# Cada sonido tiene que dispararse con SU causa, y no sin ella:
#   - crujidos: con G sostenida, no con un tiron de un instante ni en vuelo
#     tranquilo; mas con la bodega cargada; el estres del IFCS suma
#   - bataneo: unos grados ANTES de alfaPerdida (perdida aun 0), mas en la
#     perdida, nada lejos de ella, posado, en el vacio ni colgado sin aire;
#     y VibracionCabina tiembla en el mismo tramo
#   - golpe de caja: con el «¡CRASH! Carga suelta», no con el impacto del
#     casco, el aterrizaje duro, la caida o la explosion
#   - tren: motor mientras la animacion se mueve, cierre al acabar; nada al
#     aparecer la nave. Toma: con fuerza segun la velocidad de bajada
#   - hielo (20/10/2026): chisporrotea al cuajar, salta a placas al soltarse
#     (a rafagas en la reentrada, sueltas al salir del frio), nada con hielo
#     quieto ni sublimando en el vacio; con el casco helado el bataneo (y el
#     temblor) empieza antes y es mayor
#   - motores: aspero el tocado, tos el que no rinde, cada uno de su lado y
#     por su bus con panoramica; la ultima tos del que se para en marcha (no
#     al aparecer ni al encender); nada con los motores apagados. Y la cabina
#     tiembla hacia el lado del motor malo
#   - colchon de aire: retumbo y golpe de aire al entrar rasante y deprisa;
#     nada colgada despacio, posada ni lejos del suelo
# Y que suenen de verdad: por el bus "Motor", con un volumen que se oye,
# sin chasquidos al empezar o acabar y con los bucles sin costura.

const AUDIO := preload("res://scripts/ShipAudio.gd")
const ESTRUCTURA := preload("res://scripts/EstructuraSonora.gd")
const VIBRACION := preload("res://scripts/VibracionCabina.gd")
const DT := 1.0 / 60.0

var _audio
var _e
var _fallos := 0
var _hecho := false


func _comprueba(nombre: String, cond: bool, detalle := "") -> void:
	if cond:
		print("  OK   " + nombre + ("   " + detalle if detalle != "" else ""))
	else:
		print("  MAL  " + nombre + ("   " + detalle if detalle != "" else ""))
		_fallos += 1


func _initialize() -> void:
	_audio = AUDIO.new()
	get_root().add_child(_audio)


# Vuelo en atmosfera con esta telemetria.
func _vuelo(t: Dictionary, extra := {}) -> Dictionary:
	var l := {"posada": false, "atmosfera": true, "t": t, "estres": 0.0, "carga": 0.0,
		"alfa_perdida": 15.0, "tren_fuera": false, "tren_moviendo": false, "v_desc": 0.0}
	l.merge(extra, true)
	return l


func _corre(seg: float, l: Dictionary) -> void:
	for i in int(seg / DT):
		_e.paso(DT, l)


func _cuenta(que: String) -> int:
	var n := 0
	for d in _e.disparos:
		if d["que"] == que:
			n += 1
	return n


func _ultimo(que: String) -> Dictionary:
	for i in range(_e.disparos.size() - 1, -1, -1):
		if _e.disparos[i]["que"] == que:
			return _e.disparos[i]
	return {}


# Reinicia y deja pasar el silencio de inicio en vuelo tranquilo.
func _limpio() -> void:
	_e.reinicia()
	_e.nivel_bataneo = 0.0
	_corre(2.0, _vuelo({"gVer": 1.0, "vAire": 80.0, "alfa": 2.0}))
	_e.disparos.clear()


func _cuenta_lado(que: String, lado: String) -> int:
	var n := 0
	for d in _e.disparos:
		if d["que"] == que and d.get("lado", "") == lado:
			n += 1
	return n


func _media_db(que: String) -> float:
	var s := 0.0
	var n := 0
	for d in _e.disparos:
		if d["que"] == que:
			s += float(d["db"])
			n += 1
	return s / n if n else -99.0


# La telemetria `clave` de `de` a `a` en `seg`; con `cada` > 1 cambia solo
# cada tantos fotogramas (lo que llega del servidor a 10 Hz).
func _rampa(seg: float, t: Dictionary, clave: String, de: float, a: float, extra := {}, cada := 1) -> void:
	var n := int(seg / DT)
	var v := de
	for i in n:
		if i % cada == 0:
			v = lerpf(de, a, float(i + 1) / n)
		var tt := t.duplicate()
		tt[clave] = v
		_e.paso(DT, _vuelo(tt, extra))


func _alguna_voz_suena() -> AudioStreamPlayer:
	for p in _e._voces:
		if p.playing:
			return p
	return null


func _para_voces() -> void:
	for p in _e._voces:
		p.stop()


func _process(_d: float) -> bool:
	if _hecho:
		return false
	_hecho = true
	_e = _audio.estructura
	_comprueba("ShipAudio monta la estructura", _e != null)
	if _e == null:
		quit(1)
		return true
	var t0 := Time.get_ticks_msec()
	_e.espera()
	print("  (sonidos fabricados en segundo plano; espera %d ms)" % (Time.get_ticks_msec() - t0))
	_audio.pon_cabina(true)

	print("--- Sonidos fabricados ---")
	for que in ["crujido", "gemido", "golpe_carga", "toma", "desbloqueo", "cierre", "bataneo", "tren",
			"hielo_cruje", "hielo_suelta", "tos", "motor_muere", "motor_irregular", "colchon", "colchon_entra"]:
		var lista: Array = _e._sonidos.get(que, [])
		_comprueba("hay " + que, not lista.is_empty(), "%d variantes" % lista.size())
		for w in lista:
			_mide_wav(que, w)

	print("--- Buses ---")
	for p in _e._voces + [_e._bat, _e._tren]:
		if p.bus != "Motor":
			_comprueba("todo por el bus Motor", false, p.bus)
			break
	_comprueba("todo por el bus Motor", _e._voces[0].bus == "Motor" and _e._bat.bus == "Motor" and _e._tren.bus == "Motor")
	_comprueba("en cabina el bus Motor sube", AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Motor")) > 0.0)
	_comprueba("el colchon por Motor", _e._colchon.bus == "Motor")
	for lado in ["b", "e"]:
		var nombre: String = ESTRUCTURA.BUS_LADO[lado]
		var idx := AudioServer.get_bus_index(nombre)
		var pan := 0.0
		if idx >= 0 and AudioServer.get_bus_effect_count(idx) > 0 and AudioServer.get_bus_effect(idx, 0) is AudioEffectPanner:
			pan = (AudioServer.get_bus_effect(idx, 0) as AudioEffectPanner).pan
		var ok: bool = idx >= 0 and AudioServer.get_bus_send(idx) == "Motor" and (pan < -0.3 if lado == "b" else pan > 0.3) \
			and _e._bucle_lado[lado].bus == nombre and _e._voces_lado[lado][0].bus == nombre and _e._voces_lado[lado][1].bus == nombre
		_comprueba("motores de %s por %s, panoramica y a Motor" % ["babor" if lado == "b" else "estribor", nombre], ok,
			"pan %.2f, envia a %s" % [pan, AudioServer.get_bus_send(idx) if idx >= 0 else "-"])

	_prueba_crujidos()
	_prueba_bataneo()
	_prueba_vibracion()
	_prueba_caja()
	_prueba_tren()
	_prueba_toma()
	_prueba_hielo()
	_prueba_bataneo_hielo()
	_prueba_motores()
	_prueba_vibracion_motor()
	_prueba_colchon()

	print("")
	print("TODO CORRECTO" if _fallos == 0 else "%d FALLOS" % _fallos)
	quit(1 if _fallos else 0)
	return true


func _mide_wav(que: String, w: AudioStreamWAV) -> void:
	var d := w.data
	var n := d.size() / 2
	var pico := 0.0
	var paso_max := 0.0
	var ant := 0.0
	for i in n:
		var v := d.decode_s16(i * 2) / 32768.0
		pico = maxf(pico, absf(v))
		if i > 0:
			paso_max = maxf(paso_max, absf(v - ant))
		ant = v
	var primero := absf(d.decode_s16(0) / 32768.0)
	var ultimo := absf(d.decode_s16((n - 1) * 2) / 32768.0)
	var ok := pico > 0.3 and pico < 1.0
	var detalle := "%.2f s, pico %.2f" % [float(n) / w.mix_rate, pico]
	if w.loop_mode == AudioStreamWAV.LOOP_FORWARD:
		# La vuelta del bucle no puede saltar mas que la onda dentro.
		var salto := absf(d.decode_s16(0) / 32768.0 - d.decode_s16((n - 1) * 2) / 32768.0)
		ok = ok and salto <= paso_max * 1.5
		detalle += ", vuelta %.3f (paso max %.3f)" % [salto, paso_max]
	else:
		ok = ok and primero < 0.02 and ultimo < 0.02
		detalle += ", extremos %.3f / %.3f" % [primero, ultimo]
	_comprueba("  " + que + " suena, sin recorte ni chasquido", ok, detalle)


func _prueba_crujidos() -> void:
	print("--- Crujidos ---")
	_limpio()
	_corre(20.0, _vuelo({"gVer": 1.0, "gLat": 0.2, "vAire": 90.0, "alfa": 3.0}))
	_comprueba("vuelo tranquilo a 1 g: callado", _cuenta("crujido") + _cuenta("gemido") == 0, str(_e.disparos.size()))

	_limpio()
	for k in 10:
		_corre(0.2, _vuelo({"gVer": 7.0, "vAire": 90.0}))
		_corre(2.8, _vuelo({"gVer": 1.0, "vAire": 90.0}))
	_comprueba("tirones de 0,2 s a 7 g: callado (no es sostenida)", _cuenta("crujido") + _cuenta("gemido") == 0,
		"g sostenida max ~%.2f" % _e.g_sostenida)

	_limpio()
	_corre(20.0, _vuelo({"gVer": 6.0, "vAire": 90.0}))
	var a6 := _cuenta("crujido") + _cuenta("gemido")
	_comprueba("6 g sostenidas: cruje a menudo", a6 >= 10, "%d en 20 s, tension %.2f" % [a6, _e.tension])
	_comprueba("y gime alguna vez", _cuenta("gemido") >= 1, "%d gemidos" % _cuenta("gemido"))
	var p := _alguna_voz_suena()
	_comprueba("se oye: una voz sonando por Motor", p != null and p.bus == "Motor" and p.volume_db > -30.0,
		("%.1f dB" % p.volume_db) if p else "ninguna")
	_e.disparos.clear()
	_corre(4.0, _vuelo({"gVer": 1.0, "vAire": 90.0}))
	_comprueba("al soltar la G el casco se asienta (gemido)", _cuenta("gemido") >= 1, str(_e.disparos))

	_limpio()
	_corre(20.0, _vuelo({"gVer": 3.0, "vAire": 90.0}))
	var sin_carga := _cuenta("crujido") + _cuenta("gemido")
	var t_sin: float = _e.tension
	_limpio()
	_corre(20.0, _vuelo({"gVer": 3.0, "vAire": 90.0}, {"carga": 1.5}))
	var con_carga := _cuenta("crujido") + _cuenta("gemido")
	_comprueba("3 g con la bodega llena cruje mas que vacia", con_carga > sin_carga and _e.tension > t_sin + 0.2,
		"%d vs %d, tension %.2f vs %.2f" % [con_carga, sin_carga, _e.tension, t_sin])
	_limpio()
	_corre(20.0, _vuelo({"gVer": 1.0, "vAire": 90.0}, {"carga": 1.5}))
	_comprueba("bodega llena en vuelo recto: callado", _cuenta("crujido") == 0, str(_e.disparos.size()))
	_comprueba("el estres del IFCS suma tension", ESTRUCTURA.tension_casco(1.0, 0.8, 0.0) > 0.3,
		"%.2f" % ESTRUCTURA.tension_casco(1.0, 0.8, 0.0))
	_limpio()
	_corre(10.0, _vuelo({"gVer": 6.0}, {"posada": true}))
	_comprueba("posada no cruje", _cuenta("crujido") == 0)


func _prueba_bataneo() -> void:
	print("--- Bataneo ---")
	var ap := 15.0
	var casos := [
		["alfa 8, lejos de la perdida", {"alfa": 8.0, "perdida": 0.0, "vAire": 70.0}, false],
		["alfa 12,5 (2,5 antes), perdida aun 0", {"alfa": 12.5, "perdida": 0.0, "vAire": 70.0}, true],
		["alfa -13 (picando), perdida aun 0", {"alfa": -13.0, "perdida": 0.0, "vAire": 70.0}, true],
	]
	var niveles: Array = []
	for c in casos:
		_limpio()
		_corre(1.5, _vuelo(c[1]))
		niveles.append(_e.nivel_bataneo)
		var suena: bool = _e._bat.playing
		_comprueba(str(c[0]) + (": traquetea" if c[2] else ": callado"),
			(suena and _e.nivel_bataneo > 0.3 and _e._bat.volume_db > -18.0) if c[2] else (not suena and _e.nivel_bataneo < 0.01),
			"nivel %.2f, %s %.1f dB" % [_e.nivel_bataneo, "sonando" if suena else "parado", _e._bat.volume_db])
	_limpio()
	_corre(1.5, _vuelo({"alfa": 19.0, "perdida": 0.55, "vAire": 60.0}))
	_comprueba("en perdida, mas que antes de ella", _e.nivel_bataneo > float(niveles[1]) + 0.1,
		"%.2f vs %.2f" % [_e.nivel_bataneo, niveles[1]])
	_comprueba("el aviso llega antes que la perdida del IFCS",
		ESTRUCTURA.bataneo(ap - 1.0, 0.0, 70.0, ap) > 0.3, "%.2f a 1 grado" % ESTRUCTURA.bataneo(ap - 1.0, 0.0, 70.0, ap))
	for c in [["posada", {"posada": true}], ["en el vacio", {"atmosfera": false}]]:
		_limpio()
		_corre(1.5, _vuelo({"alfa": 20.0, "perdida": 1.0, "vAire": 70.0}, c[1]))
		_comprueba(str(c[0]) + ": callado", not _e._bat.playing, "nivel %.3f" % _e.nivel_bataneo)
	_limpio()
	_corre(1.5, _vuelo({"alfa": 88.0, "perdida": 1.0, "vAire": 4.0}))
	_comprueba("bajando en vertical a 4 m/s (alfa 88): callado", not _e._bat.playing, "nivel %.3f" % _e.nivel_bataneo)
	_limpio()
	_corre(0.5, _vuelo({"alfa": 8.0, "vAire": 70.0}))


# VibracionCabina con una nave de mentira: tiembla en el mismo tramo.
func _prueba_vibracion() -> void:
	print("--- VibracionCabina, antes de la perdida ---")
	var src := GDScript.new()
	src.source_code = "extends Node\nvar is_landed := false\nvar is_in_atmosphere := true\nvar current_speed := 70.0\n" \
		+ "var hull_hp := 100.0\nvar altitude := 900\nvar plasma_reentrada := 0.0\nvar prediccion = null\nvar ifcs_estado := {}\n"
	src.reload()
	var nave: Node = src.new()
	var v = VIBRACION.new()
	nave.ifcs_estado = {"alfa": 8.0, "perdida": 0.0, "vAire": 70.0}
	v.actualiza(DT, nave, false)
	var lejos: float = v.aire
	nave.ifcs_estado = {"alfa": 13.0, "perdida": 0.0, "vAire": 70.0}
	v.actualiza(DT, nave, false)
	var cerca: float = v.aire
	_comprueba("alfa 8: no tiembla por el aire", lejos < 0.01, "%.3f" % lejos)
	_comprueba("alfa 13, perdida 0: ya tiembla", cerca > 0.1, "%.3f" % cerca)
	nave.free()


func _prueba_caja() -> void:
	print("--- Golpe de caja suelta ---")
	_limpio()
	_para_voces()
	_e.al_golpe_carga({"golpes": [{"id": "C1", "v": 4.2, "daño": 6}], "rotas": []})
	_comprueba("«¡CRASH! Carga suelta»: golpe", _cuenta("golpe_carga") == 1)
	var p := _alguna_voz_suena()
	_comprueba("se oye por Motor", p != null and p.bus == "Motor" and p.volume_db > -20.0,
		("%.1f dB" % p.volume_db) if p else "ninguna")
	var fuerte: float = _ultimo("golpe_carga")["db"]
	_e.al_golpe_carga({"golpes": [{"id": "C1", "v": 0.8, "daño": 1}], "rotas": []})
	_comprueba("una caja lenta suena mas flojo", float(_ultimo("golpe_carga")["db"]) < fuerte - 4.0,
		"%.1f vs %.1f dB" % [_ultimo("golpe_carga")["db"], fuerte])
	_e.disparos.clear()
	for d in [{"golpes": [{"id": "C1", "v": 0, "daño": 9, "impacto": true}]},
			{"golpes": [{"id": "C1", "v": 3, "daño": 4, "aterrizaje": true}]},
			{"golpes": [{"id": "C1", "v": 3, "daño": 4, "caida": true}]},
			{"golpes": [], "rotas": [], "explosion": "C1"},
			{"golpes": [], "rotas": [], "fuga": {"id": "C1", "estado": 40}}]:
		_e.al_golpe_carga(d)
	_comprueba("impacto del casco, aterrizaje, caida, explosion, fuga: no es la caja suelta", _cuenta("golpe_carga") == 0,
		str(_e.disparos))
	_e.al_golpe_carga({"golpes": [{"id": "C1", "v": 0, "daño": 9, "impacto": true}, {"id": "C2", "v": 2.5, "daño": 2}]})
	_comprueba("si entre los golpes hay una caja suelta, suena", _cuenta("golpe_carga") == 1)
	_e.en_cabina = false
	_e.al_golpe_carga({"golpes": [{"id": "C1", "v": 4.2, "daño": 6}]})
	_comprueba("desde fuera, mas bajo", float(_ultimo("golpe_carga")["db"]) < fuerte - 5.0,
		"%.1f vs %.1f dB" % [_ultimo("golpe_carga")["db"], fuerte])
	_e.en_cabina = true
	var red := get_root().get_node_or_null("NetworkManager")
	if red and red.has_signal("carga_golpe"):
		_e.disparos.clear()
		red.emit_signal("carga_golpe", {"golpes": [{"id": "C1", "v": 3.0, "daño": 4}], "rotas": []})
		_comprueba("llega por la señal NetworkManager.carga_golpe", _cuenta("golpe_carga") == 1)
	else:
		print("  (sin NetworkManager en este arranque: la señal no se prueba)")


func _prueba_tren() -> void:
	print("--- Tren ---")
	# Al aparecer la nave el tren se coloca: no suena.
	_e.reinicia()
	_e.disparos.clear()
	_corre(1.0, _vuelo({}, {"posada": true, "tren_fuera": true, "tren_moviendo": true}))
	_corre(0.5, _vuelo({}, {"posada": true, "tren_fuera": true}))
	_comprueba("al aparecer la nave: ni motor ni cierre", _cuenta("tren_motor") + _cuenta("cierre") + _cuenta("toma") == 0,
		str(_e.disparos))
	_limpio()
	_corre(0.5, _vuelo({"gVer": 1.0}, {"tren_fuera": true, "tren_moviendo": true}))
	_comprueba("sale el tren: desbloqueo y motor", _cuenta("tren_motor") == 1 and _cuenta("desbloqueo") == 1)
	_comprueba("el motor suena por Motor", _e._tren.playing and _e._tren.bus == "Motor" and _e._tren.volume_db > -30.0,
		"%.1f dB, giro %.2f" % [_e._tren.volume_db, _e.tren_giro])
	var tono_sale: float = _e._tren.pitch_scale
	_corre(2.5, _vuelo({"gVer": 1.0}, {"tren_fuera": true, "tren_moviendo": true}))
	_comprueba("y sigue mientras se mueve", _e._tren.playing and _e.tren_giro > 0.99)
	_corre(0.6, _vuelo({"gVer": 1.0}, {"tren_fuera": true}))
	_comprueba("al acabar: cierre y el motor se para", _cuenta("cierre") == 1 and not _e._tren.playing,
		"giro %.2f" % _e.tren_giro)
	_corre(3.0, _vuelo({"gVer": 1.0}, {"tren_fuera": true}))
	_comprueba("quieto: nada mas", _cuenta("tren_motor") == 1 and _cuenta("cierre") == 1)
	_corre(1.0, _vuelo({"gVer": 1.0}, {"tren_fuera": false, "tren_moviendo": true}))
	_comprueba("recogerlo suena otra vez, mas grave", _cuenta("tren_motor") == 2 and _e._tren.pitch_scale < tono_sale,
		"%.2f vs %.2f" % [_e._tren.pitch_scale, tono_sale])
	_corre(0.6, _vuelo({"gVer": 1.0}))


func _prueba_toma() -> void:
	print("--- Toma de suelo ---")
	var db := {}
	for v in [0.5, 2.0, 6.0]:
		_limpio()
		_corre(1.0, _vuelo({"gVer": 1.0}, {"tren_fuera": true, "v_desc": v}))
		_corre(0.1, _vuelo({}, {"posada": true, "tren_fuera": true, "v_desc": 0.0}))
		var u := _ultimo("toma")
		_comprueba("toca suelo a %.1f m/s: golpe" % v, _cuenta("toma") == 1, ("%.1f dB" % u["db"]) if not u.is_empty() else "nada")
		db[v] = float(u.get("db", -99.0))
		if v >= 6.0:
			_comprueba("  toque duro: el casco cruje", _cuenta("crujido") + _cuenta("gemido") >= 1)
		elif v <= 2.0:
			_comprueba("  toque suave: sin crujido", _cuenta("crujido") + _cuenta("gemido") == 0)
	_comprueba("cuanto mas rapido, mas fuerte", db[0.5] < db[2.0] - 3.0 and db[2.0] < db[6.0] - 2.0, str(db))
	# La bajada cuenta aunque el ultimo instante frene (el maximo reciente).
	_limpio()
	_corre(1.0, _vuelo({"gVer": 1.0}, {"v_desc": 5.0}))
	_corre(0.1, _vuelo({"gVer": 1.0}, {"v_desc": 0.5}))
	_corre(0.1, _vuelo({}, {"posada": true}))
	_comprueba("frenar en el ultimo instante no la convierte en suave", float(_ultimo("toma").get("db", -99.0)) > db[2.0],
		"%.1f dB" % float(_ultimo("toma").get("db", -99.0)))
	_e.disparos.clear()
	_corre(2.0, _vuelo({}, {"posada": true}))
	_comprueba("posada quieta: una sola vez", _cuenta("toma") == 0)
	# La nave que aparece ya posada no "aterriza".
	_limpio()
	_e.reinicia()
	_e.disparos.clear()
	_corre(1.0, _vuelo({}, {"posada": true, "v_desc": 3.0}))
	_comprueba("la nave que aparece posada no suena", _cuenta("toma") == 0)


func _prueba_hielo() -> void:
	print("--- Hielo en el casco ---")
	var aire := {"gVer": 1.0, "vAire": 90.0, "alfa": 2.0}
	_limpio()
	_rampa(20.0, aire, "hielo", 0.0, 0.2)
	_comprueba("cuaja a 0,01/s: chisporrotea", _cuenta("hielo_cruje") >= 8 and _cuenta("hielo_suelta") == 0,
		"%d chisporroteos, %d placas, ritmo %.4f/s" % [_cuenta("hielo_cruje"), _cuenta("hielo_suelta"), _e.ritmo_hielo])
	var p := _alguna_voz_suena()
	_comprueba("  y se oye por Motor", p != null and p.bus == "Motor" and p.volume_db > -30.0, ("%.1f dB" % p.volume_db) if p else "ninguna")
	var db_fino := _media_db("hielo_cruje")
	_limpio()
	_rampa(20.0, aire, "hielo", 0.0, 0.04)
	_comprueba("cuaja despacio (0,002/s): menos y mas flojo", _cuenta("hielo_cruje") >= 1 and _cuenta("hielo_cruje") <= 6
		and _media_db("hielo_cruje") < db_fino - 2.0, "%d, %.1f vs %.1f dB" % [_cuenta("hielo_cruje"), _media_db("hielo_cruje"), db_fino])
	_limpio()
	var helado := aire.duplicate()
	helado["hielo"] = 0.5
	_corre(1.0, _vuelo(helado))
	_comprueba("el salto de 0 a 0,5 (dato nuevo) no suena", _e.disparos.is_empty(), str(_e.disparos))
	_corre(10.0, _vuelo(helado))
	_comprueba("hielo quieto: callado", _cuenta("hielo_cruje") + _cuenta("hielo_suelta") == 0, str(_e.disparos.size()))
	_corre(10.0, _vuelo(aire))
	_comprueba("sin hielo: callado", _cuenta("hielo_cruje") + _cuenta("hielo_suelta") == 0)

	# La reentrada se lo quita a 0,5/s: placas a rafagas.
	var casos := [["por fotograma", 1], ["a 10 Hz del servidor", 6]]
	var db_reentrada := 0.0
	for c in casos:
		_limpio()
		var h6 := aire.duplicate()
		h6["hielo"] = 0.6
		h6["vAire"] = 320.0
		_corre(1.0, _vuelo(h6))
		_e.disparos.clear()
		_rampa(1.2, h6, "hielo", 0.6, 0.0, {}, c[1])
		var n := _cuenta("hielo_suelta")
		_comprueba("reentrada (%s): placas a rafagas" % c[0], n >= 6 and _cuenta("hielo_cruje") == 0, "%d placas en 1,2 s" % n)
		db_reentrada = _media_db("hielo_suelta")
		_e.disparos.clear()
		h6["hielo"] = 0.0
		_corre(3.0, _vuelo(h6))
		_comprueba("  y sin hielo que perder, se acaba", _cuenta("hielo_suelta") == 0, str(_e.disparos.size()))
	_limpio()
	var h4 := aire.duplicate()
	h4["hielo"] = 0.4
	_corre(1.0, _vuelo(h4))
	_e.disparos.clear()
	_rampa(20.0, aire, "hielo", 0.4, 0.0)
	var nf := _cuenta("hielo_suelta")
	_comprueba("al salir del frio (0,02/s): placas sueltas y mas flojas", nf >= 5 and nf <= 40 and _media_db("hielo_suelta") < db_reentrada - 4.0,
		"%d en 20 s, %.1f vs %.1f dB" % [nf, _media_db("hielo_suelta"), db_reentrada])
	_limpio()
	var h3 := {"hielo": 0.3}
	_corre(1.0, _vuelo(h3, {"atmosfera": false}))
	_e.disparos.clear()
	_rampa(20.0, {}, "hielo", 0.3, 0.26, {"atmosfera": false})
	_comprueba("sublimando en el vacio (0,002/s): callado", _e.disparos.is_empty(), str(_e.disparos))


func _prueba_bataneo_hielo() -> void:
	print("--- Bataneo con el casco helado ---")
	var res := {}
	for h in [0.0, 0.8]:
		for alfa in [8.0, 12.5]:
			_limpio()
			_corre(1.5, _vuelo({"alfa": alfa, "perdida": 0.0, "vAire": 70.0, "hielo": h}))
			res["%.1f_%.1f" % [h, alfa]] = [_e.nivel_bataneo, _e._bat.playing]
	var s8: Array = res["0.0_8.0"]
	var h8: Array = res["0.8_8.0"]
	var s12: Array = res["0.0_12.5"]
	var h12: Array = res["0.8_12.5"]
	_comprueba("alfa 8 sin hielo: callado", not s8[1], "nivel %.2f" % s8[0])
	_comprueba("alfa 8 con hielo 0,8: ya traquetea (la perdida llega antes)", h8[1] and float(h8[0]) > 0.3, "nivel %.2f" % h8[0])
	_comprueba("alfa 12,5: con hielo traquetea mas", float(h12[0]) > float(s12[0]) + 0.2, "%.2f vs %.2f" % [h12[0], s12[0]])
	var nave := _nave_falsa()
	var v = VIBRACION.new()
	nave.ifcs_estado = {"alfa": 8.0, "perdida": 0.0, "vAire": 70.0, "hielo": 0.0}
	v.actualiza(DT, nave, false)
	var sin_h: float = v.aire
	nave.ifcs_estado = {"alfa": 8.0, "perdida": 0.0, "vAire": 70.0, "hielo": 0.8}
	v.actualiza(DT, nave, false)
	var con_h: float = v.aire
	nave.ifcs_estado = {"alfa": 13.0, "perdida": 0.0, "vAire": 70.0, "hielo": 0.0}
	v.actualiza(DT, nave, false)
	var a13: float = v.aire
	nave.ifcs_estado = {"alfa": 13.0, "perdida": 0.0, "vAire": 70.0, "hielo": 0.8}
	v.actualiza(DT, nave, false)
	_comprueba("cabina: alfa 8 con hielo ya tiembla, sin hielo no", sin_h < 0.01 and con_h > 0.1, "%.3f vs %.3f" % [con_h, sin_h])
	_comprueba("cabina: alfa 13 con hielo tiembla mas", v.aire > a13 + 0.1, "%.3f vs %.3f" % [v.aire, a13])
	_limpio()
	nave.free()


func _nave_falsa() -> Node:
	var src := GDScript.new()
	src.source_code = "extends Node\nvar is_landed := false\nvar is_in_atmosphere := true\nvar current_speed := 70.0\n" \
		+ "var hull_hp := 100.0\nvar altitude := 900\nvar plasma_reentrada := 0.0\nvar prediccion = null\nvar ifcs_estado := {}\n" \
		+ "var sistemas_estado = null\nvar motores_on := true\n"
	src.reload()
	return src.new()


func _piezas(cambios := {}) -> Dictionary:
	var p := {}
	for id in ["motor_1", "motor_2", "motor_3", "motor_4"]:
		p[id] = {"op": 1, "rend": 1.0}
	for id in cambios:
		p[id] = cambios[id]
	return {"piezas": p}


func _mot(cambios := {}) -> Array:
	return ESTRUCTURA.motores(_piezas(cambios))


func _prueba_motores() -> void:
	print("--- Motores tocados ---")
	var t := {"gVer": 1.0, "vAire": 90.0, "alfa": 2.0, "empAde": 0.8}
	_limpio()
	_corre(10.0, _vuelo(t, {"motores": _mot()}))
	_comprueba("motores sanos: ni tos ni aspereza", _cuenta("tos") + _cuenta("motor_muere") == 0
		and not _e._bucle_lado["b"].playing and not _e._bucle_lado["e"].playing)

	# Motor 4 (estribor exterior) tocado: aun rinde entero.
	var tocado := {"motor_4": {"op": 1, "rend": 1.0, "salud": 0.8}}
	_limpio()
	_corre(6.0, _vuelo(t, {"motores": _mot(tocado)}))
	var be: AudioStreamPlayer = _e._bucle_lado["e"]
	var db_tocado := be.volume_db
	var tono_ext := be.pitch_scale
	_comprueba("motor 4 tocado: aspero a estribor, babor callado, sin tos",
		be.playing and be.volume_db > -35.0 and not _e._bucle_lado["b"].playing and _cuenta("tos") == 0,
		"%.1f dB, babor %s" % [be.volume_db, "suena" if _e._bucle_lado["b"].playing else "callado"])
	_limpio()
	_corre(6.0, _vuelo(t, {"motores": _mot({"motor_3": {"op": 1, "rend": 1.0, "salud": 0.8}})}))
	_comprueba("  el 3 (interior) igual de tocado suena mas agudo que el 4 (exterior)", _e._bucle_lado["e"].pitch_scale > tono_ext * 1.05,
		"%.2f vs %.2f" % [_e._bucle_lado["e"].pitch_scale, tono_ext])

	# Motor 1 (babor exterior) al 30 %: rinde 0,675 y tose.
	var malo := {"motor_1": {"op": 1, "rend": 0.675, "salud": 0.3}}
	_limpio()
	_corre(20.0, _vuelo(t, {"motores": _mot(malo)}))
	var tos_b := _cuenta_lado("tos", "b")
	_comprueba("motor 1 al 30 %: tose a babor y no a estribor", tos_b >= 4 and _cuenta_lado("tos", "e") == 0,
		"%d toses a babor, %d a estribor" % [tos_b, _cuenta_lado("tos", "e")])
	_comprueba("  y suena mas aspero que el tocado", _e._bucle_lado["b"].playing and _e._bucle_lado["b"].volume_db > db_tocado + 2.0,
		"%.1f vs %.1f dB" % [_e._bucle_lado["b"].volume_db, db_tocado])
	var hay_voz := false
	for q in _e._voces_lado["b"]:
		hay_voz = hay_voz or (q.stream != null and q.bus == "MotorBabor")
	_comprueba("  la tos sale por el bus de babor", hay_voz)
	var ralenti := t.duplicate()
	ralenti["empAde"] = 0.0
	_limpio()
	_corre(20.0, _vuelo(ralenti, {"motores": _mot(malo)}))
	_comprueba("  al ralenti tose menos que con gas", _cuenta("tos") < tos_b, "%d vs %d" % [_cuenta("tos"), tos_b])

	_limpio()
	_corre(10.0, _vuelo(t, {"motores": _mot(malo), "motores_on": false}))
	_comprueba("con los motores apagados: nada", _cuenta("tos") + _cuenta("motor_muere") == 0 and not _e._bucle_lado["b"].playing)

	# El 3 se para en marcha: su ultima tos, una sola vez.
	var vivo3 := {"motor_3": {"op": 1, "rend": 0.9, "salud": 0.5}}
	var muerto3 := {"motor_3": {"op": 0, "rend": 0.0, "salud": 0.0}}
	_limpio()
	_corre(2.0, _vuelo(t, {"motores": _mot(vivo3)}))
	_e.disparos.clear()
	_corre(10.0, _vuelo(t, {"motores": _mot(muerto3)}))
	_comprueba("el motor 3 se para en marcha: se apaga una vez, a estribor", _cuenta_lado("motor_muere", "e") == 1
		and _cuenta("motor_muere") == 1, str(_e.disparos))
	_comprueba("  y parado ya no tose ni suena aspero", _cuenta("tos") == 0 and not _e._bucle_lado["e"].playing)
	_e.reinicia()
	_e.disparos.clear()
	_corre(4.0, _vuelo(t, {"motores": _mot(muerto3)}))
	_comprueba("la nave que aparece con un motor parado no suena a motor que muere", _cuenta("motor_muere") == 0)
	_limpio()
	_corre(2.0, _vuelo(t, {"motores": _mot(muerto3), "motores_on": false}))
	_corre(2.0, _vuelo(t, {"motores": _mot(muerto3)}))
	_comprueba("encender con un motor parado tampoco", _cuenta("motor_muere") == 0)
	_corre(0.5, _vuelo(t))


# La cabina tiembla hacia el lado del motor malo: media del desplazamiento
# lateral y del alabeo en 2 s.
func _vib_motor(nave: Node) -> Dictionary:
	var v = VIBRACION.new()
	var sx := 0.0
	var sz := 0.0
	var mx := 0.0
	var n := 120
	for i in n:
		v.actualiza(DT, nave, false)
		sx += v.desplazamiento.x
		sz += v.giro.z
		mx = maxf(mx, v.desplazamiento.length())
	return {"x": sx / n, "z": sz / n, "max": mx, "motor": v.motor}


func _prueba_vibracion_motor() -> void:
	print("--- VibracionCabina, motor malo ---")
	var nave := _nave_falsa()
	nave.ifcs_estado = {"alfa": 2.0, "perdida": 0.0, "vAire": 70.0, "empAde": 1.0}
	nave.sistemas_estado = _piezas()
	var sano := _vib_motor(nave)
	_comprueba("motores sanos: no tiembla", sano["max"] < 1e-5 and sano["motor"] < 0.001, "max %.6f m" % sano["max"])
	nave.sistemas_estado = _piezas({"motor_4": {"op": 0, "rend": 0.0, "salud": 0.0}})
	var m4 := _vib_motor(nave)
	_comprueba("motor 4 parado: tiembla hacia estribor", m4["motor"] > 0.3 and m4["x"] > 0.0005 and m4["z"] > 0.0,
		"motor %.2f, lateral medio %+.4f m, alabeo medio %+.5f" % [m4["motor"], m4["x"], m4["z"]])
	nave.sistemas_estado = _piezas({"motor_1": {"op": 0, "rend": 0.0, "salud": 0.0}})
	var m1 := _vib_motor(nave)
	_comprueba("motor 1 parado: hacia babor", m1["x"] < -0.0005 and m1["z"] < 0.0, "lateral medio %+.4f m" % m1["x"])
	nave.sistemas_estado = _piezas({"motor_2": {"op": 1, "rend": 1.0, "salud": 0.8}})
	var toc := _vib_motor(nave)
	_comprueba("motor 2 tocado: algo, hacia babor y menos que parado", toc["motor"] > 0.05 and toc["motor"] < m1["motor"] and toc["x"] < 0.0,
		"motor %.2f vs %.2f" % [toc["motor"], m1["motor"]])
	nave.sistemas_estado = _piezas({"motor_4": {"op": 0, "rend": 0.0, "salud": 0.0}})
	nave.ifcs_estado = {"alfa": 2.0, "perdida": 0.0, "vAire": 70.0, "empAde": 0.0}
	var ral := _vib_motor(nave)
	_comprueba("  al ralenti, menos que a fondo", ral["motor"] < m4["motor"] * 0.5, "%.2f vs %.2f" % [ral["motor"], m4["motor"]])
	nave.ifcs_estado = {"alfa": 2.0, "perdida": 0.0, "vAire": 70.0, "empAde": 1.0}
	nave.motores_on = false
	var off := _vib_motor(nave)
	_comprueba("motores apagados: nada", off["max"] < 1e-5, "max %.6f m" % off["max"])
	nave.motores_on = true
	nave.sistemas_estado = null
	for av in [5.0, -5.0]:
		nave.ifcs_estado = {"alfa": 2.0, "perdida": 0.0, "vAire": 70.0, "empAde": 1.0, "avGui": av}
		var r := _vib_motor(nave)
		_comprueba("sin sistemas, por el avGui %+.0f: hacia %s" % [av, "estribor" if av > 0 else "babor"],
			r["motor"] > 0.3 and signf(r["x"]) == signf(av), "lateral medio %+.4f m" % r["x"])
	nave.free()


func _prueba_colchon() -> void:
	print("--- Colchon de aire (efecto suelo) ---")
	var t := {"gVer": 1.0, "vAire": 80.0, "alfa": 2.0}
	_limpio()
	_rampa(1.0, t, "suelo", 0.0, 0.9)
	var bajo := t.duplicate()
	bajo["suelo"] = 0.9
	_corre(3.0, _vuelo(bajo))
	_comprueba("rasante a 80 m/s: golpe de aire al entrar y retumbo", _cuenta("colchon_entra") == 1 and _e._colchon.playing
		and _e._colchon.volume_db > -30.0, "%.1f dB, nivel %.2f" % [_e._colchon.volume_db, _e.nivel_colchon])
	_corre(5.0, _vuelo(bajo))
	_comprueba("  mientras dura, un solo golpe", _cuenta("colchon_entra") == 1)
	_corre(3.0, _vuelo(t))
	_comprueba("al subir se va", not _e._colchon.playing, "nivel %.4f" % _e.nivel_colchon)
	_corre(2.0, _vuelo(bajo))
	_comprueba("y al volver, otro golpe", _cuenta("colchon_entra") == 2)
	for c in [["colgada a 6 m/s sobre el suelo", {"gVer": 1.0, "vAire": 6.0, "suelo": 1.0}, {}],
			["posada", {"suelo": 1.0, "vAire": 0.0}, {"posada": true}],
			["en el vacio", {"suelo": 1.0, "vAire": 80.0}, {"atmosfera": false}]]:
		_limpio()
		_corre(4.0, _vuelo(c[1], c[2]))
		_comprueba(str(c[0]) + ": callado", _cuenta("colchon_entra") == 0 and not _e._colchon.playing, "nivel %.3f" % _e.nivel_colchon)
