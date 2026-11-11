extends SceneTree

# ============================================================
#  EL ARBITRO DEL VUELO CON RATON (puntero estilo X4)
#
#      godot --headless --path client --script tests/arbitro_vuelo_raton.gd
#      (RAPIDO=1 para menos repeticiones)
#
#  Un banco ADVERSARIAL: en vez de comprobar que cada linea hace lo que dice,
#  pone un piloto-bot con mano humana (reaccion, velocidad de muñeca, pulso
#  que tiembla) a volar la Laborer con el IFCS de verdad (IFCS.gd, el mismo
#  que la prediccion) a traves del FlightControls.gd de verdad (los mismos
#  InputEventMouseMotion que mandaria Windows), y busca lo que un jugador
#  notaria y le haria decir "esto esta roto" o "esto es incomodo":
#
#    MAPA        la direccion es la que se espera, no hay saltos al salir de
#                la zona muerta, crece sin escalones, es simetrico, y la
#                esquina (diagonal) da todo lo que la nave tiene en los dos
#                ejes, como la esquina de una palanca.
#    RECORRIDO   lo que hay que mover el raton para girar a tope no depende
#                de la resolucion de la pantalla y cae en lo comodo para una
#                muñeca (1,5-5 cm a 800 ppp). Comparado con la palanca
#                antigua, mucho menos ratón para el mismo giro.
#    PILOTAR     giros de 90 y 180 grados: llega, no se pasa de largo y se
#                queda quieto; sigue un blanco que se mueve; y para el giro
#                en cuanto se vuelve al centro, sin deriva con el pulso.
#    TRAMPAS     nada deja la nave girando sola: perder el foco de la
#                ventana, abrir un panel, el modo foto, Tab, levantarse del
#                asiento; mirar con el boton derecho no mueve el puntero.
#
#  Cada prueba dice OK o MAL con su numero, y al final un veredicto. Sale con
#  1 si hay algun MAL.
# ============================================================

const IFCS := preload("res://scripts/IFCS.gd")
const DT := 1.0 / 60.0
const REACCION := 0.20         # s: lo que tarda la mano en responder a lo que ve
const MANO_VEL := 4000.0       # cuentas/s: lo mas rapido que se mueve la muñeca
const MANO_DECIDE := 0.10      # s: cada cuanto corrige el bot donde quiere la mano
const PULSO := 3.0             # cuentas: temblor fijo al colocar la mano
const PULSO_REL := 0.05        # y el que crece con lo que se mueve (Fitts)
const PPP := 800.0             # ppp de un raton normal
const CM_MIN := 1.5
const CM_MAX := 5.0

var fallos := 0
var fc: Node
var azar := RandomNumberGenerator.new()
var _signo_gui := 1.0
var _signo_cab := 1.0
var rapido := OS.get_environment("RAPIDO") != ""


func comprueba(grupo: String, nombre: String, ok: bool, detalle: String = "") -> void:
	if not ok:
		fallos += 1
	print("  %s  [%s] %s%s" % ["OK " if ok else "MAL", grupo, nombre, ("   " + detalle) if detalle != "" else ""])


func _initialize() -> void:
	_corre.call_deferred()


func _corre() -> void:
	azar.seed = 7
	fc = load("res://scripts/FlightControls.gd").new()
	root.add_child(fc)
	await process_frame
	fc.set_process(false)

	_mapa()
	_recorrido()
	_pilotar()
	await _trampas()

	print("\n== Veredicto ==")
	print("  %s" % ("APROBADO: 0 fallos" if fallos == 0 else "%d MAL" % fallos))
	quit(1 if fallos else 0)


# ------------------------------------------------------------ utilidades

func _modo(x4: bool) -> void:
	Ajustes.valores["raton_vuelo_x4"] = 1 if x4 else 0
	_reinicia()


func _reinicia() -> void:
	fc.set_flight_enabled(false)
	fc.set_flight_enabled(true)
	fc.set_process(false)
	fc._set_capture(true)
	fc._process(DT)


func _mueve(dx: float, dy: float) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = Vector2(dx, dy)
	fc._unhandled_input(ev)


func _ejes() -> Vector2:
	fc._process(DT)
	return Vector2(float(fc.mandos["guinada"]), float(fc.mandos["cabeceo"]))


# Lleva la mano (sin pulso) a un sitio desde el centro y lee los ejes.
func _en(cuentas: Vector2) -> Vector2:
	_reinicia()
	_mueve(cuentas.x, cuentas.y)
	return _ejes()


func _cuentas_a_tope(dir: Vector2) -> int:
	_reinicia()
	for n in range(1, 20001):
		_mueve(dir.x, dir.y)
		var e := _ejes()
		if maxf(absf(e.x), absf(e.y)) >= 0.999:
			return n
	return 99999


# ------------------------------------------------------------ 1. MAPA

func _mapa() -> void:
	print("\n== Mapa del puntero ==")
	_modo(true)
	var cnt := _cuentas_a_tope(Vector2.RIGHT)
	var r := float(cnt)
	var der := _en(Vector2(r, 0))
	var arr := _en(Vector2(0, -r))
	comprueba("mapa", "ratón a la derecha = guiñada a tope", der.x > 0.99 and absf(der.y) < 0.01, str(der))
	comprueba("mapa", "ratón arriba = cabeceo a tope (morro arriba)", arr.y > 0.99 and absf(arr.x) < 0.01, str(arr))
	var izq := _en(Vector2(-r * 0.5, 0))
	var de5 := _en(Vector2(r * 0.5, 0))
	comprueba("mapa", "simétrico izquierda/derecha", absf(izq.x + de5.x) < 0.001, "%.3f / %.3f" % [izq.x, de5.x])

	# Sin saltos y sin escalones: barrido de cuenta en cuenta.
	var ant := 0.0
	var salto := 0.0
	var baja := false
	var primera := -1.0
	for n in range(0, int(r) + 1):
		var e := _en(Vector2(n, 0))
		salto = maxf(salto, e.x - ant)
		if e.x < ant - 1e-6:
			baja = true
		if primera < 0.0 and e.x > 0.0:
			primera = e.x
		ant = e.x
	comprueba("mapa", "crece sin bajar nunca", not baja)
	comprueba("mapa", "sin saltos: ninguna cuenta sube más del 2 %", salto <= 0.02, "salto máx %.3f" % salto)
	var giro_gui := float(IFCS.PERFIL_BASE["giro"]["guinada"])
	comprueba("mapa", "el primer giro tras la zona muerta es fino (< 0,3 °/s)", primera * giro_gui < 0.3,
		"%.3f °/s" % (primera * giro_gui))

	# La zona muerta existe (con la mano casi en el centro no gira).
	var cerca := _en(Vector2(r * 0.02, r * 0.02))
	comprueba("mapa", "zona muerta: a un 2 % del borde no gira", cerca.length() == 0.0, str(cerca))

	# La esquina: como la esquina de una palanca, a tope en los dos ejes.
	var esq := _en(Vector2(r, -r) * 2.0)
	comprueba("mapa", "esquina (diagonal a tope) = ≥ 95 % en los dos ejes", absf(esq.x) >= 0.95 and absf(esq.y) >= 0.95,
		"guiñada %.2f cabeceo %.2f" % [esq.x, esq.y])

	# Lo que sobra por fuera del borde se tira: volver es inmediato.
	_reinicia()
	_mueve(r * 5.0, 0)
	_mueve(-r, 0)
	var vuelta := _ejes()
	comprueba("mapa", "pasarse del borde no obliga a volver de más", vuelta.length() == 0.0, str(vuelta))


# ------------------------------------------------------------ 2. RECORRIDO

func _recorrido() -> void:
	print("\n== Recorrido de ratón ==")
	_modo(true)
	var medidas := []
	var altos := []
	for alto in [720, 1080, 2160]:
		root.size = Vector2i(int(alto * 16 / 9), alto)
		altos.append(int(root.get_visible_rect().size.y))
		medidas.append(_cuentas_a_tope(Vector2.RIGHT))
	root.size = Vector2i(1920, 1080)
	var mn := float(medidas.min())
	var mx := float(medidas.max())
	if altos[0] != altos[2]:
		comprueba("recorrido", "a tope cuesta lo mismo a 720p, 1080p y 4K (±10 %)", mx <= mn * 1.1,
			"cuentas: %s" % str(medidas))
	else:
		# Si la ventana no cambia de tamaño (sin ventana, o fija), se mira que el codigo no use la
		# pantalla para el recorrido (el dibujo si puede).
		var src: String = (load("res://scripts/FlightControls.gd") as Script).source_code
		var i := src.find("func _unhandled_input")
		var j := src.find("func _set_capture")
		var cuerpo := src.substr(i, j - i)
		comprueba("recorrido", "el recorrido no depende de la pantalla (la ventana no cambia de tamaño: mirado en el código)",
			cuerpo.find("_radio_x4") < 0 and cuerpo.find("get_visible_rect") < 0)
	var cm := float(medidas[1]) / PPP * 2.54
	comprueba("recorrido", "a tope con %.1f-%.1f cm de ratón a 800 ppp" % [CM_MIN, CM_MAX], cm >= CM_MIN and cm <= CM_MAX,
		"%.2f cm (%d cuentas)" % [cm, medidas[1]])


# ------------------------------------------------------------ 3. PILOTAR

class Vuelo:
	var e: Dictionary
	var cfg: Dictionary
	var perfil: Dictionary
	var env: Dictionary

	func _init() -> void:
		e = IFCS.estado_nuevo(0, 0, 0, 0, 0, -1, 0, 1, 0)
		cfg = IFCS.config_nueva()
		perfil = IFCS.perfil_de({})
		env = {"gx": 0.0, "gy": 0.0, "gz": 0.0, "densidad": 0.0, "carga": 0.0, "alt": -1.0, "t": 0.0}

	func f() -> Vector3:
		return Vector3(e["fx"], e["fy"], e["fz"]).normalized()

	func u() -> Vector3:
		return Vector3(e["ux"], e["uy"], e["uz"]).normalized()

	# Error hacia D en el marco de la nave, en grados: (derecha, arriba).
	func error(d: Vector3) -> Vector2:
		var fw := f()
		var up := u()
		var rt := fw.cross(up)
		var x := d.dot(fw)
		return Vector2(rad_to_deg(atan2(d.dot(rt), x)), rad_to_deg(atan2(d.dot(up), x)))

	func paso(m: Dictionary) -> void:
		IFCS.paso(e, m, cfg, perfil, env, DT, null)


static func dir_de(guinada_deg: float, cabeceo_deg: float) -> Vector3:
	var a := deg_to_rad(guinada_deg)
	var b := deg_to_rad(cabeceo_deg)
	return Vector3(sin(a) * cos(b), sin(b), -cos(a) * cos(b))


# El bot: ve el error con retraso, decide cuanto quiere girar (un piloto que
# anticipa el frenado), y mueve la mano hacia donde cree que da ese giro, con
# muñeca limitada y pulso. Con la palanca antigua, ademas, tiene que seguir
# moviendo el raton para que la palanca no vuelva sola al centro: la mejor
# version posible de ese piloto (sabe exactamente donde esta la palanca).
class Bot:
	var x4: bool
	var ideal := false               # sin mano: pide el giro directamente
	var m_ideal: Dictionary = IFCS.mandos_vacios()
	var historia: Array = []
	var mano := Vector2.ZERO         # donde esta la mano (cuentas, desde el centro)
	var objetivo := Vector2.ZERO
	var t_decide := 0.0
	var recorrido := 0.0
	var cuentas_tope := 600.0
	var zm := 0.06
	var curva := 1.6
	var azar: RandomNumberGenerator
	var arb

	func quiero(err: Vector2, derr: Vector2) -> Vector2:
		var gg := float(IFCS.PERFIL_BASE["giro"]["guinada"])
		var gc := float(IFCS.PERFIL_BASE["giro"]["cabeceo"])
		var k := 1.6
		var td := 0.45
		return Vector2(clampf(k * (err.x + td * derr.x) / gg, -1, 1), clampf(k * (err.y + td * derr.y) / gc, -1, 1))

	func paso(err_ahora: Vector2, dt: float) -> void:
		historia.append(err_ahora)
		var n := int(round(REACCION / dt))
		var i := maxi(0, historia.size() - 1 - n)
		var err: Vector2 = historia[i]
		var errp: Vector2 = historia[maxi(0, i - 6)]
		var derr := (err - errp) / (6.0 * dt)
		var q := quiero(err, derr)
		q = Vector2(q.x * arb._signo_gui, q.y * arb._signo_cab)
		var fc = arb.fc
		if ideal:
			m_ideal = IFCS.mandos_vacios()
			m_ideal["guinada"] = q.x
			m_ideal["cabeceo"] = q.y
			return
		if x4:
			# Donde hay que dejar la mano para ese giro (lo que un piloto
			# aprende mirando el puntero).
			t_decide -= dt
			if t_decide <= 0.0:
				t_decide = MANO_DECIDE
				# Con la esquina cuadrada el borde da el maximo de los dos ejes.
				var k := minf(maxf(absf(q.x), absf(q.y)), 1.0)
				var quiero_mano := Vector2.ZERO
				if k > 0.01:
					var d := Vector2(q.x, -q.y).normalized()
					quiero_mano = d * cuentas_tope * (zm + (1.0 - zm) * pow(k, 1.0 / curva))
				var mov := (quiero_mano - mano).length()
				var s := PULSO + PULSO_REL * mov
				objetivo = quiero_mano + Vector2(azar.randfn(0, s), azar.randfn(0, s))
			var paso_mano := (objetivo - mano).limit_length(MANO_VEL * dt)
			mano += paso_mano
			recorrido += paso_mano.length()
			arb._mueve(paso_mano.x, paso_mano.y)
		else:
			var c := clampf(Ajustes.f("raton_vuelo_centra", 9.0) * dt, 0.0, 1.0)
			var sens := Ajustes.f("raton_vuelo", 0.0065)
			var ahora := Vector2(float(fc._yaw), float(fc._pitch))
			var falta := Vector2(q.x / maxf(1.0 - c, 0.01) - ahora.x, q.y / maxf(1.0 - c, 0.01) - ahora.y)
			# El signo del cabeceo: subir el raton (y negativa) sube la palanca.
			var cuentas := Vector2(falta.x / sens, -falta.y / sens)
			var s := PULSO_REL * cuentas.length()
			cuentas += Vector2(azar.randfn(0, s), azar.randfn(0, s))
			cuentas = cuentas.limit_length(MANO_VEL * dt)
			recorrido += cuentas.length()
			arb._mueve(cuentas.x, cuentas.y)


func _bot(x4: bool) -> Bot:
	_modo(x4)
	var b := Bot.new()
	b.x4 = x4
	b.azar = azar
	b.arb = self
	b.cuentas_tope = float(_cuentas_a_tope(Vector2.RIGHT))
	_reinicia()
	return b


# Un giro hasta un rumbo fijo. Devuelve [segundos hasta quedarse a < 1° medio
# segundo, pasada maxima en grados, cuentas de raton, quieto al final].
func _giro(x4: bool, guinada: float, cabeceo: float) -> Array:
	var b := _bot(x4)
	var v := Vuelo.new()
	var d := dir_de(guinada, cabeceo)
	var dentro := 0.0
	var llega := -1.0
	var pasada := 0.0
	var signo := signf(guinada) if guinada != 0.0 else signf(cabeceo)
	var t := 0.0
	while t < 30.0:
		var err := v.error(d)
		b.paso(err, DT)
		fc._process(DT)
		v.paso(fc.mandos)
		t += DT
		var err2 := v.error(d)
		var eje := err2.x if guinada != 0.0 else err2.y
		if signo * eje < 0.0:
			pasada = maxf(pasada, absf(eje))
		if v.f().angle_to(d) < deg_to_rad(1.0):
			dentro += DT
			if dentro >= 0.5 and llega < 0.0:
				llega = t - 0.5
		else:
			dentro = 0.0
		if llega >= 0.0 and t > llega + 3.0:
			break
	var quieto := rad_to_deg(v.f().angle_to(d))
	return [llega, pasada, b.recorrido, quieto]


func _pilotar() -> void:
	print("\n== Pilotar ==")
	# Signos: probar en que sentido gira cada eje antes de dejarle el bot.
	for eje in ["gui", "cab"]:
		_modo(true)
		var v := Vuelo.new()
		var tope := _cuentas_a_tope(Vector2.RIGHT if eje == "gui" else Vector2.UP)
		for i in 60:
			fc._process(DT)
			v.paso(fc.mandos)
		var err := v.error(dir_de(0, 0))
		# La nave se ha ido a la derecha: el rumbo de partida queda a la
		# izquierda (error negativo).
		if eje == "gui":
			comprueba("pilotar", "puntero a la derecha: la nave gira a la derecha", err.x < -1.0, "%.1f°" % -err.x)
			_signo_gui = 1.0 if err.x < 0.0 else -1.0
		else:
			comprueba("pilotar", "puntero arriba: el morro sube", err.y < -1.0, "%.1f°" % -err.y)
			_signo_cab = 1.0 if err.y < 0.0 else -1.0
		if tope > 20000:
			_signo_cab = 1.0

	for caso in [[90.0, 0.0, "90° de guiñada"], [-120.0, 0.0, "120° de guiñada a la izquierda"], [0.0, 60.0, "60° de cabeceo"]]:
		var n := 1 if rapido else 3
		var x4s := []
		var vjs := []
		for i in n:
			x4s.append(_giro(true, caso[0], caso[1]))
			vjs.append(_giro(false, caso[0], caso[1]))
		var med := func(l: Array, k: int) -> float:
			var s := 0.0
			for x in l:
				s += float(x[k]) if float(x[k]) >= 0.0 else 99.0
			return s / l.size()
		var tx: float = med.call(x4s, 0)
		var tv: float = med.call(vjs, 0)
		var px: float = med.call(x4s, 1)
		var cx: float = med.call(x4s, 2)
		var cv: float = med.call(vjs, 2)
		var qx: float = med.call(x4s, 3)
		comprueba("pilotar", "%s: llega y se queda (< 1°)" % caso[2], tx < 30.0 and qx < 1.0,
			"%.1f s, al final a %.2f°" % [tx, qx])
		comprueba("pilotar", "%s: no tarda más que con la palanca antigua (+15 %%)" % caso[2], tx <= tv * 1.15,
			"X4 %.1f s, palanca %.1f s" % [tx, tv])
		comprueba("pilotar", "%s: no se pasa de largo más de 3°" % caso[2], px <= 3.0, "%.1f°" % px)
		comprueba("pilotar", "%s: un tercio del ratón o menos que la palanca" % caso[2], cx <= cv / 3.0,
			"X4 %.1f cm, palanca %.1f cm" % [cx / PPP * 2.54, cv / PPP * 2.54])

	# Seguir un blanco que se mueve (un caza que cruza).
	var res := {}
	for modo in ["x4", "palanca", "ideal"]:
		var b := _bot(modo != "palanca")
		b.ideal = modo == "ideal"
		var v := Vuelo.new()
		var suma := 0.0
		var cuenta := 0
		var t := 0.0
		var dur := 12.0 if rapido else 20.0
		while t < dur:
			var a := 6.0 * t + 8.0 * sin(0.6 * t)
			var c := 7.0 * sin(0.45 * t)
			var d := dir_de(a, c)
			b.paso(v.error(d), DT)
			fc._process(DT)
			v.paso(b.m_ideal if b.ideal else fc.mandos)
			t += DT
			if t > 3.0:
				var ang := rad_to_deg(v.f().angle_to(d))
				suma += ang * ang
				cuenta += 1
		res[modo] = [sqrt(suma / cuenta), b.recorrido]
	comprueba("pilotar", "seguir un blanco: no peor que la palanca (+20 %)", res["x4"][0] <= res["palanca"][0] * 1.2,
		"error X4 %.2f°, palanca %.2f°" % [res["x4"][0], res["palanca"][0]])
	# El suelo: un piloto sin mano, con la misma reaccion. Lo que pase de ahi
	# es culpa del raton.
	comprueba("pilotar", "seguir un blanco: el ratón cuesta < 25 % sobre un piloto sin mano",
		res["x4"][0] <= res["ideal"][0] * 1.25, "X4 %.2f°, sin mano %.2f°" % [res["x4"][0], res["ideal"][0]])

	# Parar: de girar a tope a volver al centro con el pulso de una mano.
	_modo(true)
	var tope := float(_cuentas_a_tope(Vector2.RIGHT))
	var derivas := []
	for i in (5 if rapido else 20):
		_reinicia()
		_mueve(tope, 0)
		_ejes()
		_mueve(-tope + azar.randfn(0, PULSO + PULSO_REL * tope), azar.randfn(0, PULSO + PULSO_REL * tope))
		var e := _ejes()
		derivas.append(e.length() * float(IFCS.PERFIL_BASE["giro"]["guinada"]))
	derivas.sort()
	var p90: float = derivas[int(derivas.size() * 0.9) - 1] if derivas.size() > 1 else derivas[0]
	comprueba("pilotar", "volver al centro a ojo para el giro (90 % de las veces < 0,5 °/s)", p90 < 0.5,
		"deriva p90 %.2f °/s" % p90)


# ------------------------------------------------------------ 4. TRAMPAS

func _girando() -> bool:
	return _ejes().length() > 0.0


func _a_tope() -> void:
	_reinicia()
	_mueve(5000, 0)


func _trampas() -> void:
	print("\n== Trampas ==")
	_modo(true)

	_a_tope()
	fc.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var fuera := _girando()
	fc.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	comprueba("trampas", "perder el foco de la ventana para el giro", not fuera)
	comprueba("trampas", "y al volver a la ventana no arranca girando", not _girando())

	_a_tope()
	var panel := Control.new()
	panel.add_to_group(UIStyle.GRUPO_MODAL)
	root.add_child(panel)
	var con_panel := _girando()
	panel.queue_free()
	await process_frame
	comprueba("trampas", "con un panel abierto no gira", not con_panel)
	comprueba("trampas", "al cerrar el panel no arranca girando", not _girando())

	_a_tope()
	ModoFoto.activo = true
	var en_foto := _girando()
	ModoFoto.activo = false
	comprueba("trampas", "en el modo foto no gira", not en_foto)
	comprueba("trampas", "al salir del modo foto no arranca girando", not _girando())

	_a_tope()
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	fc._unhandled_input(tab)
	var suelto := _girando()
	fc._unhandled_input(tab)
	comprueba("trampas", "Tab (soltar el ratón) para el giro", not suelto)
	comprueba("trampas", "al recoger el ratón con Tab no arranca girando", not _girando())

	_a_tope()
	fc.set_flight_enabled(false)
	fc.set_flight_enabled(true)
	fc.set_process(false)
	comprueba("trampas", "levantarse y volver al asiento no arranca girando", not _girando())

	# El circulo solo se ve con la nave en las manos.
	_reinicia()
	_ejes()
	var dib: CanvasItem = fc._dibujo_puntero
	comprueba("trampas", "a los mandos se ve el círculo", dib.visible)
	fc.set_flight_enabled(false)
	comprueba("trampas", "al levantarse (a pie, hangar, estación) el círculo desaparece", not dib.visible)
	fc.set_flight_enabled(true)
	fc.set_process(false)
	fc._set_capture(false)
	comprueba("trampas", "con el ratón suelto (Tab) no se ve el círculo", not dib.visible)
	fc._set_capture(true)
	var panel2 := Control.new()
	panel2.add_to_group(UIStyle.GRUPO_MODAL)
	root.add_child(panel2)
	_ejes()
	comprueba("trampas", "con un panel abierto no se ve el círculo", not dib.visible)
	panel2.queue_free()
	await process_frame
	ModoFoto.activo = true
	_ejes()
	comprueba("trampas", "en el modo foto no se ve el círculo", not dib.visible)
	ModoFoto.activo = false
	_ejes()

	# Mirar con el boton derecho: el raton gira la camara, no el puntero.
	_reinicia()
	var der := InputEventMouseButton.new()
	der.button_index = MOUSE_BUTTON_RIGHT
	der.pressed = true
	Input.parse_input_event(der)
	Input.flush_buffered_events()
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_mueve(400, 0)
		var mirando := _girando()
		var suelta := InputEventMouseButton.new()
		suelta.button_index = MOUSE_BUTTON_RIGHT
		suelta.pressed = false
		Input.parse_input_event(suelta)
		Input.flush_buffered_events()
		comprueba("trampas", "mirando con el botón derecho no gira", not mirando)
		comprueba("trampas", "y al soltarlo el puntero sigue donde estaba (no se movió)", not _girando())
	else:
		print("  --   [trampas] botón derecho: sin ventana no se puede simular (sin probar)")
