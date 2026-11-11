extends SceneTree

# EL PITIDO DE PRECAUCION DEL ATERRIZAJE:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/audio_aviso.gd
#
# El sonido esta sintetizado, asi que se puede MEDIR en vez de escuchar,
# que es lo unico que yo no puedo hacer. Se comprueba el tono, el ritmo
# de los pitidos, que sea discreto -es un aviso, no una alarma de
# incendios- y sobre todo QUE NO CHASQUEA: cortar una onda a mitad de
# ciclo es un escalon, y un escalon en el altavoz es un chasquido. Eso no
# se ve en ninguna captura ni da ningun error.

const Audio = preload("res://scripts/ShipAudio.gd")

var fallos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	# Sin meterlo en el arbol: _ready monta buses y reproductores, y aqui
	# solo hacen falta las muestras.
	var a = Audio.new()

	print("--- Sin aterrizaje automatico ---")
	a._vol_aviso = 0.0
	var mudo := a.genera_aviso(4410)
	var pico_mudo := 0.0
	for m in mudo:
		pico_mudo = maxf(pico_mudo, absf(m.x))
	comprueba("callado", pico_mudo < 0.0001, "pico %.6f" % pico_mudo)
	comprueba("pero devuelve fotogramas, no un hueco", mudo.size() == 4410,
		"%d fotogramas" % mudo.size())

	print("")
	print("--- Aterrizando ---")
	a._vol_aviso = 1.0
	a._reloj_aviso = 0.0
	a._fase_aviso = 0.0
	# Tres segundos: casi cinco periodos.
	var n := int(Audio.MUESTREO * 3.0)
	var s := a.genera_aviso(n)

	var pico := 0.0
	var suena := 0
	var salto := 0.0
	var ant := 0.0
	for i in range(n):
		var v: float = s[i].x
		pico = maxf(pico, absf(v))
		if absf(v) > 0.0005:
			suena += 1
		salto = maxf(salto, absf(v - ant))
		ant = v

	# Discreto: se tiene que oir por encima del motor sin taparlo.
	comprueba("se oye", pico > 0.03, "pico %.3f" % pico)
	comprueba("y es discreto", pico < 0.16, "pico %.3f" % pico)

	# Ritmo: pitido corto y silencio, como el de un camion.
	var ciclo: float = float(suena) / float(n)
	var esperado: float = Audio.AVISO_PULSO / Audio.AVISO_PERIODO
	comprueba("pita a intervalos, no en continuo",
		absf(ciclo - esperado) < 0.05,
		"suena el %.0f%% del tiempo, esperado %.0f%%" % [ciclo * 100.0, esperado * 100.0])
	comprueba("y no se queda mudo", ciclo > 0.2, "%.2f" % ciclo)

	# Tono. Se cuenta DENTRO de un pitido, no en toda la tanda: contando
	# cambios de signo en el conjunto, cada silencio entre pitidos cuenta
	# como un cruce de ida y otro de vuelta y el tono sale disparatado.
	# El primer intento ademas reiniciaba el signo en las muestras
	# pequeñas, que son justamente las de los cruces, y salian cero.
	var desde := int(Audio.MUESTREO * 0.05)
	var hasta := int(Audio.MUESTREO * 0.20)
	var cruces := 0
	for i in range(desde + 1, hasta):
		if (s[i].x > 0.0) != (s[i - 1].x > 0.0):
			cruces += 1
	var hz: float = float(cruces) * 0.5 / ((hasta - desde) / Audio.MUESTREO)
	comprueba("al tono previsto", absf(hz - Audio.AVISO_HZ) < 60.0,
		"%.0f Hz, previsto %.0f" % [hz, Audio.AVISO_HZ])

	# Chasquidos. Un pitido que empieza o acaba de golpe da un salto del
	# tamaño de su amplitud; con rampa, el salto mayor es el de la propia
	# onda: 2*PI*f/muestreo por la amplitud, o sea unas 0.015.
	# El factor 3 sale del tercer armonico: su pendiente es tres veces la
	# del fundamental para la misma amplitud, asi que el paso natural de
	# esta onda es mayor que el de un seno puro. Un pitido cortado en
	# seco daria un salto del tamaño del PICO, unas cuatro veces mas.
	var tope: float = pico * TAU * Audio.AVISO_HZ / Audio.MUESTREO * 3.0
	comprueba("sin chasquidos al entrar y salir", salto < tope,
		"salto maximo %.4f, tope %.4f" % [salto, tope])

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
