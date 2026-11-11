extends SceneTree

# EL IFCS EN EL JUEGO REAL (lado cliente)
#
#     node server/tests/ifcs_cliente_real.js
#
# (Ese script prepara el servidor en el puerto 8094 y lanza este banco con
# PILOTO=PilotoEspacio y despues PILOTO=PilotoPlaneta.)
#
# Main.tscn de verdad, teclas y raton sinteticos (Input.parse_input_event /
# push_input, lo mismo que llega de un teclado), prediccion y red reales.
# Se mide lo que notaria el jugador:
#   - RESPUESTA: cuantos fotogramas pasan desde que se pulsa hasta que la
#     nave que se ve se mueve o gira (sin prediccion serian 6-12);
#   - CORRECCIONES: cuanto tiene que corregir el servidor a la prediccion en
#     cada paquete, y cuantas veces la reajusta de golpe (deberian ser cero
#     volando libre);
#   - SUAVIDAD: la aceleracion de lo que se VE, fotograma a fotograma, no
#     puede pasar mucho de lo que dan los propulsores: un tiron de
#     correccion se veria como un pico;
#   - que las ordenes de cabina (V, B, N, G, +/-) llegan y vuelven.

const IFCS := preload("res://scripts/IFCS.gd")
const MANDOS := preload("res://tests/_a_los_mandos.gd")

var fallos := 0
var _red: Node
var _main: Node
var _nave: Node3D
var _piloto := ""

# Muestras por fotograma de lo que se ve (en doble precision).
var _muestras: Array = []
var _midiendo := false
var _correcciones: Array = []
var _saltos0 := 0
# Reloj de lo que se ve: el MISMO que usa la prediccion para avanzar (el real,
# ver PrediccionVuelo._ultimo_reloj). Medir con otro reloj -la suma de los
# delta del motor, que Godot suaviza- sacaba falsos tirones en cada paron.
var _reloj_motor := 0.0
var _peor_i := -1


class Muestreador extends Node:
	var banco
	func _ready() -> void:
		# Despues de la nave (que avanza su prediccion en su _process).
		process_priority = 100
	func _process(d: float) -> void:
		banco._muestra(d)


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_piloto = OS.get_environment("PILOTO")
	if _piloto == "":
		_piloto = "PilotoEspacio"
	Engine.max_fps = 60
	create_timer(330.0).timeout.connect(func():
		print("  MAL  el banco no termino en 330 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _dura(seg: float) -> void:
	await _espera(func(): return false, seg)


func _tecla(k: Key, pulsada: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pulsada
	# parse_input_event ya lo despacha tambien a la escena: con push_input
	# ademas, cada tecla llegaba dos veces (V activaba y desactivaba).
	Input.parse_input_event(e)


func _toque(k: Key) -> void:
	_tecla(k, true)
	await process_frame
	_tecla(k, false)


func _raton(dx: float, dy: float) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(dx, dy)
	# Con el raton capturado el puntero esta en el centro de la ventana.
	e.position = Vector2(get_root().size) * 0.5
	e.global_position = e.position
	# Sin ventana la raiz mide 64x64 y el HUD la tapa entera: la interfaz se
	# quedaba el evento y la nave no giraba. Aqui lo que se mide es el IFCS,
	# asi que el evento va directo a los mandos.
	if DisplayServer.get_name() == "headless":
		_main.flight_controls._unhandled_input(e)
	else:
		get_root().push_input(e)


func _pos_vista() -> Array:
	return _nave.prediccion.posicion_render_d()


func _muestra(d: float) -> void:
	# El instante exacto al que corresponde la posicion pintada.
	_reloj_motor = float(_nave.prediccion._ultimo_reloj) if _nave != null else _reloj_motor + d
	if not _midiendo or _nave == null or not _nave.prediccion.activa:
		return
	var pr = _nave.prediccion
	_muestras.append({"t": _reloj_motor, "p": _pos_vista(), "d": d,
		"corr": pr.ultima_correccion, "desf": pr._desfase_pos.length(), "hist": pr._hist.size(), "acum": pr._acum,
		"v": pr.velocidad().length()})


func _vel_vista() -> float:
	var n := _muestras.size()
	if n < 2:
		return 0.0
	var a: Array = _muestras[n - 2]["p"]
	var b: Array = _muestras[n - 1]["p"]
	var dt := float(_muestras[n - 1]["t"]) - float(_muestras[n - 2]["t"])
	return sqrt(pow(b[0] - a[0], 2) + pow(b[1] - a[1], 2) + pow(b[2] - a[2], 2)) / maxf(dt, 1e-4)


# Aceleracion maxima de lo que se ve, con muestras de tres fotogramas.
func _acel_vista_max(desde: int) -> float:
	var peor := 0.0
	# Sobre ventanas de DOS fotogramas (33 ms): con uno solo, los ±2 cm de
	# ruido del avance por fotograma (la fase del reloj real frente a los pasos
	# fijos) salian como ±70 m/s2 que no se ven; un tiron de verdad (una
	# correccion brusca, un tartamudeo) dura mas y sigue saliendo.
	for i in range(maxi(desde, 4), _muestras.size()):
		var p0: Array = _muestras[i - 4]["p"]
		var p1: Array = _muestras[i - 2]["p"]
		var p2: Array = _muestras[i]["p"]
		var t0 := float(_muestras[i - 4]["t"])
		var t1 := float(_muestras[i - 2]["t"])
		var t2 := float(_muestras[i]["t"])
		if t1 - t0 < 0.008 or t2 - t1 < 0.008:
			continue
		# Un fotograma atascado (la maquina cargada, p. ej. con toda la bateria
		# de bancos a la vez) deja intervalos muy desiguales, y la segunda
		# diferencia lo convierte en un pico que no es de la prediccion.
		if maxf(t1 - t0, t2 - t1) > 1.8 * minf(t1 - t0, t2 - t1):
			continue
		var acc := 0.0
		for k in range(3):
			var v1: float = (float(p1[k]) - float(p0[k])) / (t1 - t0)
			var v2: float = (float(p2[k]) - float(p1[k])) / (t2 - t1)
			acc += pow((v2 - v1) / ((t2 - t0) * 0.5), 2)
		if sqrt(acc) > peor:
			peor = sqrt(acc)
			_peor_i = i
	if OS.get_environment("DIAG") != "" and _peor_i >= 3:
		for j in range(_peor_i - 4, mini(_peor_i + 3, _muestras.size())):
			var mu: Dictionary = _muestras[j]
			var q: Array = mu["p"]
			var q0: Array = _muestras[j - 1]["p"]
			var paso := sqrt(pow(q[0] - q0[0], 2) + pow(q[1] - q0[1], 2) + pow(q[2] - q0[2], 2))
			print("  diag %d: d=%.4f avance=%.3f v=%.1f corr=%.3f desf=%.3f hist=%d acum=%.4f" % [j, mu["d"], paso, mu["v"], mu["corr"], mu["desf"], mu["hist"], mu["acum"]])
	return peor


# Con FOTOS=carpeta (y ventana), guarda lo que se ve.
func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	var m := Muestreador.new()
	m.banco = self
	get_root().add_child(m)
	# Cargar Main.tscn bloquea el hilo unos segundos y el saludo del websocket
	# caduca: el juego lo resuelve el panel de login reconectando, y aqui igual.
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	var con := await _espera(func(): return _red.is_connected_to_host, 20.0)
	comprueba("conecta", con, "estado %d cierre %d %s" % [_red.socket.get_ready_state(), _red.socket.get_close_code(), _red.socket.get_close_reason()])
	_red.send_json({"type": "c_auth", "name": _piloto, "password": "BancoIFCS123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and not n.ifcs_estado.is_empty() and n.prediccion.activa, 20.0)
	_nave = _main.get("local_ship_node")
	comprueba("la nave propia vuela con prediccion", lista, str(_nave.ifcs_estado) if _nave else "sin nave")
	if not lista:
		_fin()
		return
	# Se arranca de pie dentro de la nave: hay que sentarse para volar.
	comprueba("se sienta a los mandos", await MANDOS.sienta(self, _main))
	# El perfil de la clase llega aparte.
	await _dura(1.5)
	_midiendo = true
	# MainManager se conecto antes: cuando esto corre, la nave ya ha corregido.
	_red.world_state_updated.connect(func(_d): _correcciones.append(_nave.prediccion.ultima_correccion))
	if _piloto == "PilotoEspacio":
		await _espacio()
	else:
		await _planeta()
	_fin()


func _resumen_correcciones(desde: int, nombre: String) -> void:
	var trozo := _correcciones.slice(desde)
	var peor := 0.0
	var suma := 0.0
	for c in trozo:
		peor = maxf(peor, float(c))
		suma += float(c)
	print("  medida %s: %d paquetes, correccion media %.3f m, peor %.3f m, reajustes de golpe %d" % [nombre, trozo.size(), suma / maxf(1, trozo.size()), peor, _nave.prediccion.saltos - _saltos0])


func _espacio() -> void:
	print("--- Quieta ---")
	var c0 := _correcciones.size()
	await _dura(2.0)
	comprueba("sin mandos, quieta", _vel_vista() < 0.2, "%.2f m/s" % _vel_vista())
	# En el espacio se prueba el IFCS de siempre: con la asistencia [Y]
	# encendida (la Laborer de carguera, 20/10/2026: 1,8 g, giros lentos).
	comprueba("de serie, vuelo realista", not bool(_nave.ifcs_estado.get("asistido", true)))
	await _toque(KEY_Y)
	await _espera(func(): return bool(_nave.ifcs_estado.get("asistido", false)), 2.0)
	comprueba("Y: asistencia encendida (lo confirma el servidor)", bool(_nave.ifcs_estado.get("asistido", false)))

	print("--- W: respuesta y aceleracion ---")
	_saltos0 = _nave.prediccion.saltos
	var i0 := _muestras.size()
	_tecla(KEY_W, true)
	var fotos := 0
	while fotos < 30 and _vel_vista() < 0.2:
		await process_frame
		fotos += 1
	comprueba("responde al gas en el acto (<= 3 fotogramas)", fotos <= 3, "%d fotogramas" % fotos)
	await _dura(10.0)
	var srv_v := float(_nave.current_speed)
	comprueba("llega al tope SCM y el servidor coincide", absf(_vel_vista() - 150.0) < 3.0 and absf(srv_v - 150.0) < 3.0, "se ve %.1f, servidor %.1f m/s" % [_vel_vista(), srv_v])

	print("--- Virar a toda velocidad con el raton ---")
	var f0 := Vector3(_nave.prediccion.e["fx"], _nave.prediccion.e["fy"], _nave.prediccion.e["fz"])
	_raton(90.0, 0.0)
	await process_frame
	await process_frame
	await process_frame
	var f1 := Vector3(_nave.prediccion.e["fx"], _nave.prediccion.e["fy"], _nave.prediccion.e["fz"])
	comprueba("el morro empieza a girar en el acto", rad_to_deg(f0.angle_to(f1)) > 0.015, "%.2f° en 3 fotogramas" % rad_to_deg(f0.angle_to(f1)))
	for k in range(40):
		_raton(18.0, 0.0)
		await process_frame
	await _dura(0.3)
	var e: Dictionary = _nave.prediccion.e
	var v := Vector3(e["vx"], e["vy"], e["vz"])
	var f := Vector3(e["fx"], e["fy"], e["fz"])
	comprueba("derrapa: la trayectoria va por detras del morro", rad_to_deg(v.angle_to(f)) > 5.0, "%.0f°" % rad_to_deg(v.angle_to(f)))
	await _foto("ifcs_viraje")
	await _dura(3.0)
	_tecla(KEY_W, false)

	print("--- Soltar: frena sola ---")
	await _dura(18.0)
	comprueba("parada", _vel_vista() < 0.5 and float(_nave.current_speed) < 0.5, "se ve %.2f, servidor %.2f" % [_vel_vista(), _nave.current_speed])
	var dpos: float = _nave.global_position.distance_to(_nave.target_position)
	comprueba("parada, lo que se ve y el servidor coinciden", dpos < 0.5, "%.3f m" % dpos)
	_resumen_correcciones(c0, "vuelo libre")
	comprueba("volando libre no hay reajustes de golpe", _nave.prediccion.saltos - _saltos0 == 0)
	var acel := _acel_vista_max(i0)
	comprueba("lo que se ve no da tirones (aceleracion <= 1,5 x la de los propulsores)", acel < 18.0 * 1.5 * 1.5, "%.1f m/s² de pico" % acel)

	print("--- Lateral y freno ---")
	_tecla(KEY_E, true)
	await _dura(3.5)
	_tecla(KEY_E, false)
	var vl := _vel_vista()
	_tecla(KEY_X, true)
	await _dura(5.0)
	_tecla(KEY_X, false)
	comprueba("E desliza de lado y X frena en seco", vl > 20.0 and _vel_vista() < 0.5, "%.1f -> %.2f m/s" % [vl, _vel_vista()])

	print("--- Ordenes de cabina ---")
	await _toque(KEY_V)
	await _espera(func(): return bool(_nave.ifcs_estado.get("desacoplado", false)), 2.0)
	comprueba("V: desacoplado (lo confirma el servidor)", bool(_nave.ifcs_estado.get("desacoplado", false)))
	_tecla(KEY_W, true)
	await _dura(2.5)
	_tecla(KEY_W, false)
	await _dura(0.3)
	var vd := _vel_vista()
	await _dura(2.0)
	comprueba("desacoplado: soltar el gas conserva la velocidad", vd > 30.0 and absf(_vel_vista() - vd) < 1.0, "%.1f -> %.1f m/s" % [vd, _vel_vista()])
	for k in range(30):
		_raton(0.0, -14.0)
		await process_frame
	await _dura(0.4)
	await _foto("ifcs_desacoplado")
	_tecla(KEY_X, true)
	await _dura(7.0)
	_tecla(KEY_X, false)
	await _toque(KEY_V)
	await _espera(func(): return not bool(_nave.ifcs_estado.get("desacoplado", true)), 2.0)
	await _toque(KEY_B)
	await _espera(func(): return str(_nave.ifcs_estado.get("modo", "")) == "nav", 2.0)
	comprueba("B: modo NAV", str(_nave.ifcs_estado.get("modo", "")) == "nav", str(_nave.ifcs_estado.get("modo", "")))
	await _toque(KEY_MINUS)
	await _espera(func(): return float(_nave.ifcs_estado.get("tope", 0)) < 330.0, 2.0)
	comprueba("-: baja el limitador", float(_nave.ifcs_estado.get("tope", 0)) == 320.0, str(_nave.ifcs_estado.get("tope", 0)))
	await _toque(KEY_G)
	await _espera(func(): return not bool(_nave.ifcs_estado.get("gsafe", true)), 2.0)
	comprueba("G: G-safe apagado", not bool(_nave.ifcs_estado.get("gsafe", true)))
	await _toque(KEY_G)
	print("--- Postcombustion ---")
	_tecla(KEY_SHIFT, true)
	_tecla(KEY_W, true)
	await _dura(3.0)
	var b := float(_nave.ifcs_estado.get("boost", 1.0))
	_tecla(KEY_W, false)
	_tecla(KEY_SHIFT, false)
	comprueba("Mayus + W gasta la reserva", b < 0.9, "reserva %.2f" % b)
	await _toque(KEY_N)
	await _espera(func(): return bool(_nave.ifcs_estado.get("crucero", false)), 2.0)
	await _dura(2.0)
	comprueba("N: crucero mantiene la velocidad sin el gas", bool(_nave.ifcs_estado.get("crucero", false)) and _vel_vista() > 50.0, "%.0f m/s" % _vel_vista())
	await _toque(KEY_N)
	_tecla(KEY_X, true)
	await _dura(8.0)
	_tecla(KEY_X, false)
	_resumen_correcciones(c0, "todo el vuelo")


func _planeta() -> void:
	print("--- Flotar sobre Jita Prime ---")
	var c0 := _correcciones.size()
	_saltos0 = _nave.prediccion.saltos
	var a0 := int(_nave.altitude)
	var p0: Vector3 = _nave.global_position
	await _dura(3.0)
	comprueba("sin mandos, flota quieta (se ve y el servidor)", _nave.global_position.distance_to(p0) < 0.5 and absf(int(_nave.altitude) - a0) <= 1,
		"%.2f m, alt %d -> %d" % [_nave.global_position.distance_to(p0), a0, _nave.altitude])
	await _foto("ifcs_planeta")
	# El efecto de la fuerza G en la vista, forzando el estres un momento (con
	# el G-safe puesto no se llega a sentir con esta nave).
	# (El servidor devuelve el estres real, cero, en cada paquete: se fuerza lo
	# que enseña el HUD, que es lo que se quiere ver.)
	var hud = _main.get("ifcs_hud")
	if hud:
		# Varios fotogramas normales: justo despues de la foto anterior (un
		# paron) el suavizado salta de golpe a su valor real.
		for k in range(20):
			hud.set("_estres_visto", 0.8)
			await process_frame
		await _foto("ifcs_estres")
	print("--- Nivelar, bajar en precision y posarse ---")
	await _toque(KEY_J)
	await _espera(func(): return bool(_nave.ifcs_estado.get("nivelar", false)), 2.0)
	await _dura(3.0)
	var arriba_nave: Vector3 = _nave.prediccion.base_render().y
	var vertical: Vector3 = (_nave.global_position - _nave._busca_planeta().global_position).normalized()
	comprueba("J: nivela la nave con el sitio", rad_to_deg(arriba_nave.angle_to(vertical)) < 2.0, "%.1f°" % rad_to_deg(arriba_nave.angle_to(vertical)))
	await _toque(KEY_B)
	await _toque(KEY_B)
	await _espera(func(): return str(_nave.ifcs_estado.get("modo", "")) == "precision", 2.0)
	comprueba("modo precision", str(_nave.ifcs_estado.get("modo", "")) == "precision", str(_nave.ifcs_estado.get("modo", "")))
	var i0 := _muestras.size()
	_tecla(KEY_CTRL, true)
	var ultimo_visto := _nave.global_position
	var salto_al_posar := 0.0
	var t0 := Time.get_ticks_msec()
	var pred_antes := true
	var alt_antes := 0.0
	var v_antes := 0.0
	var t_ultimo := Time.get_ticks_msec()
	var v_baja_antes := 0.0
	while not _nave.is_landed and Time.get_ticks_msec() - t0 < 30000:
		ultimo_visto = _nave.global_position
		pred_antes = _nave.prediccion.activa
		alt_antes = float(_nave.altitude)
		v_antes = _vel_vista()
		if _nave.prediccion.activa and _nave.prediccion.t.has("vVer"):
			v_baja_antes = -float(_nave.prediccion.t["vVer"])
		t_ultimo = Time.get_ticks_msec()
		await process_frame
	_tecla(KEY_CTRL, false)
	await process_frame
	var dt_posa := (Time.get_ticks_msec() - t_ultimo) / 1000.0
	salto_al_posar = _nave.global_position.distance_to(ultimo_visto)
	comprueba("se posa", _nave.is_landed)
	# Los ultimos metros despacio (ifcs_prox_ultimos): por encima de 4 m/s el
	# sonido de la estructura lo trata como toma dura (estructura_toma_dura).
	comprueba("toca suelo despacio, no es toma dura", v_baja_antes < 4.0, "%.1f m/s de bajada al posarse" % v_baja_antes)
	# Un salto es moverse MAS de lo que llevaba la nave en ese rato: un
	# fotograma lento (cargar efectos al tocar suelo) recorre mas sin saltar.
	var normal := maxf(1.0, v_antes * dt_posa * 2.0)
	comprueba("al posarse, lo que se ve no salta", salto_al_posar < normal, "%.2f m (normal hasta %.2f) en %d ms (antes: prediccion %s, alt %.1f, %.1f m/s; suavizado %.2f s de %.2f)" % [
		salto_al_posar, normal, int(dt_posa * 1000.0), str(pred_antes), alt_antes, v_antes, float(_nave._posado_t), float(_nave._posado_dur)])
	var acel := _acel_vista_max(i0)
	comprueba("bajando, sin tirones", acel < 60.0, "%.1f m/s² de pico" % acel)
	_resumen_correcciones(c0, "bajando")
	await _dura(1.0)
	print("--- Despegar ---")
	_tecla(KEY_SPACE, true)
	await _espera(func(): return not _nave.is_landed and _nave.prediccion.activa, 5.0)
	await _dura(2.0)
	_tecla(KEY_SPACE, false)
	comprueba("despega y la prediccion vuelve", not _nave.is_landed and _nave.prediccion.activa and int(_nave.altitude) > 10, "alt %d" % _nave.altitude)
	# Realista: los mandos tardan ~0,9 s en llevarla a la velocidad pedida (cero).
	await _dura(4.0)
	comprueba("y vuelve a flotar", _vel_vista() < 1.0, "%.2f m/s" % _vel_vista())
	await _aire()


# VOLAR EN EL AIRE con la asistencia apagada (20/10/2026, server/ifcs.js):
# subir con los propulsores, acelerar hasta volar como un avion, virar
# alabeando y tirando, y forzar una perdida. Con viento y rachas de verdad: lo
# que mas importa es que la prediccion siga sin reajustes (las rachas salen
# del reloj del servidor en las dos copias).
func _aire() -> void:
	print("--- Volar en el aire (realista) ---")
	comprueba("de serie, vuelo realista", not bool(_nave.ifcs_estado.get("asistido", true)))
	await _toque(KEY_B)
	await _espera(func(): return str(_nave.ifcs_estado.get("modo", "")) == "scm", 2.0)
	_tecla(KEY_SPACE, true)
	await _dura(9.0)
	_tecla(KEY_SPACE, false)
	await _dura(3.0)
	var c0 := _correcciones.size()
	_saltos0 = _nave.prediccion.saltos
	_tecla(KEY_W, true)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 16000:
		await process_frame
	var t: Dictionary = _nave.prediccion.t
	comprueba("a toda velocidad vuela como un avion", float(t.get("aero", 0.0)) > 0.9,
		"aero %.2f, %d m/s, alt %d m, viento %.1f m/s, rachas %.1f" % [float(t.get("aero", 0.0)), int(_vel_vista()), int(_nave.altitude),
		Vector2(float(t.get("vientoAde", 0.0)), float(t.get("vientoLat", 0.0))).length(), float(t.get("rafaga", 0.0))])
	comprueba("el casco la sostiene (los propulsores verticales casi no trabajan)", absf(float(t.get("empVer", 1.0))) < 0.35,
		"empuje vertical %.2f, sustentacion %.2f g, alfa %.1f°" % [float(t.get("empVer", 0.0)), float(t.get("sust", 0.0)), float(t.get("alfa", 0.0))])
	await _foto("aire_crucero")
	_resumen_correcciones(c0, "aire: subir y crucero")
	var c_vir := _correcciones.size()

	# Virar: alabear y tirar del morro (sin nivelar, que desharia el alabeo).
	await _toque(KEY_J)
	await _espera(func(): return not bool(_nave.ifcs_estado.get("nivelar", true)), 2.0)
	var vert: Vector3 = (_nave.global_position - _nave._busca_planeta().global_position).normalized()
	var v0: Vector3 = _nave.prediccion.velocidad()
	v0 = (v0 - vert * v0.dot(vert)).normalized()
	_tecla(KEY_D, true)
	await _dura(0.9)
	_tecla(KEY_D, false)
	for k in range(150):
		_raton(0.0, -6.0)
		await process_frame
	await _foto("aire_viraje")
	# La misma maniobra desde fuera (C): la nave alabeada y el panel del IFCS.
	await _toque(KEY_C)
	for k in range(60):
		_raton(0.0, -6.0)
		await process_frame
	await _foto("aire_viraje_fuera")
	await _toque(KEY_C)
	for k in range(60):
		_raton(0.0, -6.0)
		await process_frame
	var v1: Vector3 = _nave.prediccion.velocidad()
	v1 = (v1 - vert * v1.dot(vert)).normalized()
	# A 150 m/s una carguera vira ancho: con ~40° de alabeo y 1-1,5 g son unos
	# 3°/s (g·tan φ / V). Lo que se mide es que vira, no cuanto.
	comprueba("alabeando y tirando, vira", rad_to_deg(v0.angle_to(v1)) > 8.0,
		"%.0f° de rumbo en 5 s, %d m/s, alt %d m" % [rad_to_deg(v0.angle_to(v1)), int(_vel_vista()), int(_nave.altitude)])

	_resumen_correcciones(c_vir, "aire: viraje")
	# Perdida: nivelar, quitar gas y tirar del morro a fondo.
	await _toque(KEY_J)
	_tecla(KEY_W, false)
	await _dura(5.0)
	await _toque(KEY_J)
	var c_per := _correcciones.size()
	var perd_max := 0.0
	var foto_hecha := false
	for k in range(420):
		_raton(0.0, -20.0)
		var pd := float(_nave.prediccion.t.get("perdida", 0.0))
		perd_max = maxf(perd_max, pd)
		# La foto con el aviso encendido (parpadea: 0,3 s de cada 0,5).
		if not foto_hecha and pd > 0.5 and fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.2:
			foto_hecha = true
			await _foto("aire_perdida")
		await process_frame
	comprueba("tirando a fondo, despacio, entra en perdida", perd_max > 0.5,
		"perdida %.2f, %d m/s, alt %d m" % [perd_max, int(_vel_vista()), int(_nave.altitude)])
	_resumen_correcciones(c_per, "aire: perdida")
	# Recuperar: nivelar y gas.
	await _toque(KEY_J)
	_tecla(KEY_W, true)
	await _dura(6.0)
	_tecla(KEY_W, false)
	_resumen_correcciones(c0, "en el aire")
	comprueba("con viento y rachas la prediccion no se reajusta de golpe", _nave.prediccion.saltos - _saltos0 == 0,
		"%d reajustes" % (_nave.prediccion.saltos - _saltos0))
	var trozo := _correcciones.slice(c0)
	var suma := 0.0
	for c in trozo:
		suma += float(c)
	comprueba("y corrige poco", suma / maxf(1, trozo.size()) < 0.1, "media %.3f m" % (suma / maxf(1, trozo.size())))
