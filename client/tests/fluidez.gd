extends SceneTree

# ¿Se mueve la nave con paso constante?
#
# El servidor manda posiciones 10 veces por segundo y el cliente las
# persigue con un lerp exponencial. Si el paso por fotograma oscila, la
# nave da tirones aunque el juego vaya a 60 fps: es lo que se mide aqui.

const FPS := 60.0
const DT_SERVIDOR := 0.1

var _nave: Node3D
var _paso := 0
var _t := 0.0
var _t_ultimo_paquete := -1.0
var _pos_servidor := Vector3.ZERO
var _vel := 0.0
var _prev := Vector3.ZERO
var _pasos: Array = []
var _dts: Array = []


func _process(_d: float) -> bool:
	var dt_real: float = _d
	if _paso == 0:
		var mundo := Node3D.new()
		get_root().add_child(mundo)
		_nave = load("res://scenes/Ship.tscn").instantiate()
		mundo.add_child(_nave)
		_nave.setup("p", "P", true)
		_paso = 1
		return false

	# El reloj tiene que ser el MISMO que usa el cliente para interpolar.
	# Alimentando los paquetes en tiempo simulado y midiendo un codigo que
	# usa Time.get_ticks_msec, la prueba no mide nada real.
	_t = float(Time.get_ticks_msec()) / 1000.0
	if _t_ultimo_paquete < 0.0:
		_t_ultimo_paquete = _t - DT_SERVIDOR

	# --- Servidor: acelera de 0 a 90 y manda su posicion a 10 Hz ---
	if _t - _t_ultimo_paquete >= DT_SERVIDOR:
		var n := int((_t - _t_ultimo_paquete) / DT_SERVIDOR)
		for i in range(n):
			_vel = minf(90.0, _vel + 70.0 * DT_SERVIDOR)
			_pos_servidor.z += _vel * DT_SERVIDOR
		_t_ultimo_paquete += float(n) * DT_SERVIDOR
		_nave.update_server_state({
			"x": _pos_servidor.x, "y": _pos_servidor.y, "z": _pos_servidor.z,
			"rotY": 0.0, "rotX": 0.0, "speed": _vel, "entityType": "ship",
		})

	# El _process de la nave corre solo; aqui solo se lee el resultado.
	if _paso > 60 and dt_real > 0.0001:
		# VELOCIDAD, no distancia por fotograma: si el banco entrega los
		# fotogramas a intervalos irregulares, la distancia varia aunque
		# el movimiento sea perfectamente uniforme. Lo que tiene que ser
		# constante es la velocidad.
		_pasos.append(_nave.global_position.distance_to(_prev) / dt_real)
		_dts.append(dt_real)
	_prev = _nave.global_position
	_paso += 1

	if _paso < 700:
		return false

	# --- Analisis: en velocidad de crucero el paso deberia ser constante ---
	var cola: Array = _pasos.slice(_pasos.size() - 200, _pasos.size())
	var media := 0.0
	for v in cola:
		media += v
	media /= float(cola.size())
	var lo := 1e9
	var hi := -1e9
	for v in cola:
		lo = minf(lo, v); hi = maxf(hi, v)

	var dt_lo := 1e9
	var dt_hi := -1e9
	for v in _dts.slice(_dts.size() - 200, _dts.size()):
		dt_lo = minf(dt_lo, v); dt_hi = maxf(dt_hi, v)

	print("velocidad instantanea en crucero (deberia ser 90 u/s constante):")
	print("  media  = %.2f u/s" % media)
	print("  minimo = %.2f u/s" % lo)
	print("  maximo = %.2f u/s" % hi)
	print("  variacion = %.1f %% de la media" % (100.0 * (hi - lo) / maxf(media, 0.0001)))
	print("  (ritmo de fotograma del banco: %.1f - %.1f ms)" % [dt_lo * 1000.0, dt_hi * 1000.0])

	# Retraso respecto al servidor.
	print("retraso frente al servidor: %.2f u" % _pos_servidor.distance_to(_nave.global_position))
	return true
