extends SceneTree

# TEMBLOR DE LA CABINA EN EL JUEGO REAL
#
#     node server/tests/cabina_temblor_real.js      (VENTANA=1 para verlo)
#
# Sentado a los mandos, en vista de cabina, mide fotograma a fotograma donde
# esta la camara EN EJES DE LA NAVE (el pivote visual, que es lo que lleva
# la cabina, el asiento, el piloto y las pantallas). Lo que importa es el
# temblor: la segunda diferencia entre fotogramas (lo que no es un
# movimiento suave). Y se desglosa por culpable: inercia de la cabeza
# (Cabeceo), vibracion, asiento, mirar hacia la curva.

const MANDOS := preload("res://tests/_a_los_mandos.gd")

var _red: Node
var _main: Node
var _nave: Node3D
var _cam: Camera3D
var _fase := ""
var _m: Dictionary = {}   # fase -> Array de muestras
var _midiendo := false


var _piv99 := Transform3D()
var _piv101 := Transform3D()
var _cam101 := Vector3.ZERO
var _testigos := {}

class Testigo extends Node:
	var banco
	var cual := 99
	func _process(_d: float) -> void:
		var piv = banco._nave.get_node_or_null("VisualPivot") if banco._nave != null else null
		if piv == null:
			return
		banco._testigos[cual] = piv.global_transform
		if cual == 99:
			banco._piv99 = piv.global_transform
		else:
			banco._piv101 = piv.global_transform
			banco._cam101 = banco._cam.global_position

class Muestreador extends Node:
	var banco
	func _ready() -> void:
		process_priority = 200
	func _process(d: float) -> void:
		banco._muestra(d)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	# SIN_VSYNC=1: sin tope de fotogramas, para comparar rendimiento.
	if OS.get_environment("SIN_VSYNC") == "1":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	create_timer(200.0).timeout.connect(func():
		print("  MAL  el banco no termino")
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


func _tecla(k: Key, p: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = p
	Input.parse_input_event(e)


func _raton(dx: float, dy: float) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(dx, dy)
	e.position = Vector2(get_root().size) * 0.5
	e.global_position = e.position
	if DisplayServer.get_name() == "headless":
		_main.flight_controls._unhandled_input(e)
	else:
		get_root().push_input(e)


func _muestra(d: float) -> void:
	if not _midiendo or _nave == null:
		return
	var piv := _nave.get_node_or_null("VisualPivot") as Node3D
	if piv == null:
		return
	var inv := piv.global_transform.affine_inverse()
	var s := {
		"d": d,
		"cam": inv * _cam.global_position,
		"cam_d": _local_doble(piv.global_transform, _cam.global_position),
		"piv_loc": piv.position,
		"t150": _ang(_testigos.get(150, piv.global_transform), piv.global_transform),
		"t199": _ang(_testigos.get(199, piv.global_transform), piv.global_transform),
		"t201": _ang(_testigos.get(201, piv.global_transform), piv.global_transform),
		"d99": Vector3(rad_to_deg(_piv99.basis.get_rotation_quaternion().angle_to(piv.global_transform.basis.get_rotation_quaternion())), (_piv99.origin - piv.global_transform.origin).length(), 0),
		"d101": Vector3(rad_to_deg(_piv101.basis.get_rotation_quaternion().angle_to(piv.global_transform.basis.get_rotation_quaternion())), (_piv101.origin - piv.global_transform.origin).length(), (_cam101 - _cam.global_position).length()),
		"nave_o": _local_doble(piv.global_transform, _nave.global_position),
		"fwd": (inv.basis * -_cam.global_transform.basis.z).normalized(),
		"cab": _cam._cabeceo.desplazamiento,
		"cabg": _cam._cabeceo.giro,
		"vib": _cam._vibracion.desplazamiento,
		"curva": _cam._mira_curva,
		"asiento": _cam._asiento,
	}
	var p = _nave.get("piloto_sentado")
	if p != null and p.visible and p.get("ojos") is Vector3:
		s["ojos"] = inv * p.to_global(p.ojos)
	if not _m.has(_fase):
		_m[_fase] = []
	_m[_fase].append(s)


# p en ejes del pivote, con la resta y el giro en doble precision (los
# float de GDScript son dobles; los Vector3 no): asi lo que se mide es lo
# que de verdad estan guardados la camara y la nave, no el redondeo de esta
# misma cuenta.
static func _ang(a: Transform3D, b: Transform3D) -> Vector3:
	return Vector3(rad_to_deg(a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())), 0, 0)


static func _local_doble(t: Transform3D, p: Vector3) -> Vector3:
	var dx: float = float(p.x) - float(t.origin.x)
	var dy: float = float(p.y) - float(t.origin.y)
	var dz: float = float(p.z) - float(t.origin.z)
	var r := []
	for eje in [t.basis.x, t.basis.y, t.basis.z]:
		var l2: float = float(eje.x) * eje.x + float(eje.y) * eje.y + float(eje.z) * eje.z
		r.append((dx * eje.x + dy * eje.y + dz * eje.z) / l2)
	return Vector3(r[0], r[1], r[2])


# Temblor de una serie de Vector3/Vector2: RMS y pico de la 2a diferencia.
func _temblor(lista: Array, k: String) -> Vector2:
	var suma := 0.0
	var pico := 0.0
	var n := 0
	for i in range(2, lista.size()):
		if not (lista[i].has(k) and lista[i - 1].has(k) and lista[i - 2].has(k)):
			continue
		var dd = lista[i][k] - 2.0 * lista[i - 1][k] + lista[i - 2][k]
		var l: float = dd.length()
		suma += l * l
		pico = maxf(pico, l)
		n += 1
	return Vector2(sqrt(suma / maxf(n, 1)), pico)


func _informe() -> void:
	for f in _m.keys():
		var l: Array = _m[f]
		var dts := []
		for s in l:
			dts.append(s["d"])
		dts.sort()
		print("--- %s (%d fotogramas, delta mediana %.1f ms, max %.1f ms) ---" % [f, l.size(), dts[dts.size() / 2] * 1000.0, dts[-1] * 1000.0])
		for k in ["d99", "d101", "t150", "t199", "t201", "piv_loc", "nave_o", "cam", "cam_d", "fwd", "cab", "cabg", "vib", "curva", "asiento", "ojos"]:
			var t := _temblor(l, k)
			var u := "mrad" if k in ["fwd", "cabg", "curva"] else "mm"
			if k in ["piv_loc", "nave_o", "d99", "d101", "t150", "t199", "t201"]:
				var mx := 0.0
				for q in l:
					mx = maxf(mx, (q[k] as Vector3).length())
				print("  medida %-8s maximo %.4f m (ultimo %s)" % [k, mx, str(l[-1][k])])
			print("  medida %-8s temblor rms %7.3f %s, pico %7.3f %s" % [k, t.x * 1000.0, u, t.y * 1000.0, u])


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _dura(0.5)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	var lista := await _espera(func():
		var n = _main.get("local_ship_node")
		return n != null and n.prediccion.activa, 25.0)
	_nave = _main.get("local_ship_node")
	if not lista:
		print("  MAL  sin nave")
		quit(1)
		return
	_cam = _main.get("camera")
	print("  OK   sentado: ", await MANDOS.sienta(self, _main))
	if not _cam.cockpit_mode:
		_cam.pon_vista_cabina(true)
	await _dura(2.0)
	for c in [99, 101, 150, 199, 201, 1000]:
		var tg := Testigo.new()
		tg.banco = self
		tg.cual = c
		tg.process_priority = c
		get_root().add_child(tg)
	var mu := Muestreador.new()
	mu.banco = self
	get_root().add_child(mu)
	_midiendo = true

	_fase = "quieta"
	await _dura(3.0)
	_fase = "acelera"
	_tecla(KEY_W, true)
	await _dura(4.0)
	_fase = "crucero"
	await _dura(4.0)
	_fase = "vira"
	for i in 180:
		_raton(6.0, 0.0)
		await process_frame
	_fase = "cabecea"
	for i in 120:
		_raton(0.0, 4.0 if (i / 30) % 2 == 0 else -4.0)
		await process_frame
	_tecla(KEY_W, false)
	_fase = "frena"
	_tecla(KEY_S, true)
	await _dura(3.0)
	_tecla(KEY_S, false)
	_midiendo = false
	_informe()
	print("TODO CORRECTO")
	quit(0)
