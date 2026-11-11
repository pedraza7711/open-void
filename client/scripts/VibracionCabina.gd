extends RefCounted

# ============================================================
#  VIBRACION DE CABINA
#
#  Sentado a los mandos la cabeza no esta en un tripode. Lo que se siente:
#    - la reentrada: el plasma al cruzar la atmosfera
#    - el vuelo rasante: por debajo de ~20 m y rapido
#    - golpes: al tocar suelo y al encajar un impacto en el casco
#    - el aire (20/10/2026, IFCS en la atmosfera): la turbulencia, el
#      derrape y, sobre todo, la PERDIDA (el casco sacude antes de caer:
#      desde unos grados antes de alfaPerdida, ver EstructuraSonora; con
#      el casco helado empieza antes y sacude mas)
#    - un motor muerto o tocado: pulsos hacia el lado del motor malo, no un
#      temblor parejo (de Main.sistemas_estado; si no llega, del `avGui`
#      del IFCS, la guinada que mete el empuje torcido)
#  El resto del vuelo (motores, crucero, postcombustion) va sin temblor.
#  Los golpes de las rachas que mueven la nave de verdad los pone el IFCS;
#  esto es lo fino que la fisica no lleva (decenas de Hz).
#
#  Solo desplaza y gira un poco la camara de cabina (CameraOrbit): unos
#  milimetros y unas decimas de grado. Lo justo para sentirse, no para
#  marear. Dos frecuencias mezcladas: un temblor rapido (la estructura) y
#  un balanceo lento (el aire).
# ============================================================

# Amplitudes a intensidad 1.
const DESPLAZA := 0.018
const GIRA := 0.006
# Altura (m) por debajo de la cual el vuelo rapido cuenta como rasante.
const RASANTE_ALT := 20.0
# Cuanto tiembla por el aire (turbulencia, derrape, perdida), a 1.
const AIRE := 1.0
# El bataneo de ANTES de la perdida (los ultimos grados de alfa): lo mismo
# que oye EstructuraSonora, para que el aviso se sienta ademas de oirse.
const PRE_PERDIDA := 0.45
const ESTRUCTURA := preload("res://scripts/EstructuraSonora.gd")
# Cuanto tiembla un motor muerto o tocado, a 1 (x).
const MOTOR := 0.8
# Cuanto mas tiembla antes de la perdida con el casco helado a tope (x 1 + hielo * esto).
const HIELO := 0.8
# avGui (grados/s2) que cuenta como un motor muerto a fondo, sin sistemas.
const AV_GUI_REF := 6.0

var desplazamiento := Vector3.ZERO   # derecha, arriba, adelante (ejes de la nave)
var giro := Vector3.ZERO             # cabeceo, guiñada, alabeo (radianes)
var intensidad := 0.0
# 0..1: cuanto se esta volando RASANTE (cerca del suelo y rapido). Lo lee
# la camara para abrir el campo de vision y temblar tambien en persecucion.
var rasante := 0.0
# 0..~1,5: cuanto tiembla por el aire (lo leen el sonido y los bancos).
var aire := 0.0
# 0..~1,5: lo que tiembla por un motor malo, y de que lado (-1 babor, +1 estribor).
var motor := 0.0
var motor_lado := 0.0

var _t := 0.0
var _golpe := 0.0
var _posada_ant := true
var _casco_ant := -1.0


# `nave` es el ShipController; `postcombustion` si el piloto la pisa.
func actualiza(delta: float, nave: Node, postcombustion: bool) -> void:
	if delta <= 0.0 or nave == null:
		return
	_t += delta
	var posada: bool = nave.get("is_landed") == true
	var atmosfera: bool = nave.get("is_in_atmosphere") == true
	var vel := absf(_num(nave.get("current_speed")))
	var casco := _num(nave.get("hull_hp"), 100.0)

	# Golpes: tocar suelo, y cada impacto en el casco.
	if posada and not _posada_ant:
		_golpe = maxf(_golpe, 1.0)
	_posada_ant = posada
	if _casco_ant >= 0.0 and casco < _casco_ant - 0.5:
		_golpe = maxf(_golpe, clampf((_casco_ant - casco) / 8.0, 0.5, 1.6))
	_casco_ant = casco
	_golpe = maxf(0.0, _golpe - delta * 2.6)

	# Solo tiembla en dos casos (el resto del vuelo va fino):
	#   - la reentrada: los segundos de plasma al entrar en la atmosfera
	#   - el vuelo rasante: por debajo de ~20 m y deprisa
	var objetivo := 0.0
	var reentrada := clampf(_num(nave.get("plasma_reentrada")), 0.0, 1.0)
	objetivo += reentrada * 1.0
	# Rasante: el aire pegado al suelo es turbulento y el suelo pasa a toda
	# velocidad. Lleno por debajo de RASANTE_ALT, nada por encima de 1,5x.
	var alt := _num(nave.get("altitude"), 9999.0)
	var r_alt := Ajustes.f("cam_vibracion_rasante_alt", RASANTE_ALT)
	var cerca := clampf((r_alt * 1.5 - alt) / (r_alt * 0.5), 0.0, 1.0) if atmosfera and not posada else 0.0
	var r_obj := cerca * clampf((vel - 60.0) / 140.0, 0.0, 1.0)
	rasante = lerpf(rasante, r_obj, 1.0 - exp(-3.0 * delta))
	objetivo += rasante * 0.7
	# El aire, de la telemetria del IFCS (la prediccion si vuela; si no, el servidor).
	aire = 0.0
	if atmosfera and not posada:
		var t: Dictionary = _telemetria(nave)
		var v_aire := _num(t.get("vAire"))
		var raf := clampf(_num(t.get("rafaga")) / 3.0, 0.0, 1.5) * clampf(v_aire / 90.0, 0.15, 1.2)
		var perd := _num(t.get("perdida")) * clampf(v_aire / 35.0, 0.3, 1.0)
		var derr := clampf((absf(_num(t.get("beta"))) - 4.0) / 12.0, 0.0, 1.0) * clampf(v_aire / 60.0, 0.0, 1.0)
		# Con el casco helado la perdida llega antes (como en el IFCS) y sacude mas.
		var hielo := clampf(_num(t.get("hielo")), 0.0, 1.0)
		var pre := ESTRUCTURA.bataneo_previo(absf(_num(t.get("alfa"))), ESTRUCTURA.alfa_perdida_hielo(ESTRUCTURA.alfa_perdida(nave), hielo)) \
			* (1.0 - clampf(_num(t.get("perdida")), 0.0, 1.0)) * ESTRUCTURA.factor_aire(v_aire) \
			* (1.0 + hielo * Ajustes.f("cam_vibracion_hielo", HIELO))
		aire = raf * 0.45 + perd * 1.3 + derr * 0.5 + pre * Ajustes.f("cam_vibracion_bataneo", PRE_PERDIDA)
	objetivo += aire * Ajustes.f("cam_vibracion_aire", AIRE)
	intensidad = lerpf(intensidad, objetivo, 1.0 - exp(-4.0 * delta))
	_motor_malo(delta, nave, posada)

	var i := intensidad + _golpe * 1.8
	# Temblor rapido (~17-23 Hz) y balanceo lento (~2-4 Hz), con
	# frecuencias que no se repiten juntas para que no se note el ciclo.
	var rapido := Vector3(sin(_t * 113.0) + 0.6 * sin(_t * 71.3 + 1.7),
		sin(_t * 131.0 + 0.4) + 0.5 * sin(_t * 89.9 + 2.9),
		sin(_t * 97.0 + 2.1) * 0.6)
	var lento := Vector3(sin(_t * 14.1 + 0.3), sin(_t * 19.7 + 1.1), sin(_t * 23.3 + 2.4))
	var lenta_i := intensidad * (0.6 if atmosfera else 0.2)
	desplazamiento = (rapido * 0.4 * i + lento * lenta_i) * Ajustes.f("cam_vibracion_cabina", DESPLAZA)
	giro = (Vector3(rapido.y, rapido.x, rapido.z) * 0.35 * i + lento * lenta_i) * Ajustes.f("cam_vibracion_giro", GIRA)
	var k_m := motor * Ajustes.f("cam_vibracion_motor", MOTOR)
	if k_m > 0.0001:
		# Pulsos (~11 Hz, con su vaiven) que empujan hacia el lado del motor
		# malo y ladean hacia el: siempre del mismo signo, no un temblor parejo.
		var pulso := maxf(0.0, sin(_t * 71.0) + 0.5 * sin(_t * 43.7 + 1.3) + 0.35 * sin(_t * 9.1))
		var parejo := sin(_t * 83.0 + 0.7)
		var sube := sin(_t * 61.0 + 2.2)
		desplazamiento += Vector3(motor_lado * pulso * 0.6 + parejo * 0.15, sube * 0.25, 0.0) 			* k_m * Ajustes.f("cam_vibracion_cabina", DESPLAZA)
		giro += Vector3(sube * 0.15, 0.0, motor_lado * pulso * 0.5) * k_m * Ajustes.f("cam_vibracion_giro", GIRA)


# Un motor muerto o tocado: cuanto y de que lado. De los sistemas (cada motor
# con su salud) y, si no llegan, de la guinada que mete el empuje torcido.
func _motor_malo(delta: float, nave: Node, posada: bool) -> void:
	var obj := 0.0
	var lado := motor_lado
	if nave.get("motores_on") != false:
		var t: Dictionary = _telemetria(nave)
		var gas := 0.0 if posada else clampf(_num(t.get("empAde")), 0.0, 1.0)
		var lista: Array = ESTRUCTURA.motores(ESTRUCTURA.sistemas(nave))
		if not lista.is_empty():
			var l: Dictionary = ESTRUCTURA.lados_motor(lista)
			# El que falta empuja poco al ralenti; el tocado vibra tambien parado.
			var wb := float(l["b"]["falta"]) * lerpf(0.15, 1.0, gas) + float(l["b"]["mal"]) * 0.6 * lerpf(0.35, 1.0, gas)
			var we := float(l["e"]["falta"]) * lerpf(0.15, 1.0, gas) + float(l["e"]["mal"]) * 0.6 * lerpf(0.35, 1.0, gas)
			if wb + we > 0.001:
				lado = (we - wb) / (wb + we)
				obj = clampf(maxf(wb, we), 0.0, 1.5)
		else:
			# avGui positivo = morro a estribor: falta empuje a estribor.
			var av := _num(t.get("avGui"))
			if absf(av) > 0.2:
				lado = signf(av)
				obj = clampf(absf(av) / AV_GUI_REF, 0.0, 1.2)
	motor = lerpf(motor, obj, 1.0 - exp(-4.0 * delta))
	motor_lado = lado


static func _telemetria(nave: Node) -> Dictionary:
	var p = nave.get("prediccion")
	if p != null and bool(p.get("activa")) and p.get("t") is Dictionary and not (p.get("t") as Dictionary).is_empty():
		return p.get("t")
	var i = nave.get("ifcs_estado")
	return i if i is Dictionary else {}


static func _num(v, defecto := 0.0) -> float:
	return float(v) if v is float or v is int else defecto
