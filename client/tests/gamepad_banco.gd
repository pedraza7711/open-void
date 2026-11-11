extends SceneTree

# BANCO DEL GAMEPAD, sin ventana:
#   "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client --script res://tests/gamepad_banco.gd
# Sin gamepad de verdad: los ejes y botones salen de Gamepad.prueba.
# Fase 1: zona muerta, curva, gatillos, mirada y los ejes de la nave con su signo
# (FlightControls._suma_gamepad). Fase 2: que cada boton mande la tecla de su sitio
# (Gamepad.accion / paso) y que Input la vea pulsada mientras se mantiene.

const IFCS := preload("res://scripts/IFCS.gd")

var fallos := 0


func comprueba(que: String, ok: bool, extra := "") -> void:
	print(("OK    " if ok else "FALLO ") + que + ("  " + extra if extra != "" else ""))
	if not ok:
		fallos += 1


func pulsa(botones: Array, ctx: String) -> void:
	Gamepad.prueba = {"ejes": {}, "botones": botones}
	Gamepad.marca(ctx)
	Gamepad.paso(0.016)


func _initialize() -> void:
	await process_frame
	for s in ["Gamepad", "FlightControls", "PilotFPSController", "PilotoAPie", "Speeder",
			"ArmaMano", "ArmaSuperficie", "EstacionSesion"]:
		comprueba("compila " + s, load("res://scripts/%s.gd" % s) != null)
	comprueba("autoload GamepadNodo", root.get_node_or_null("GamepadNodo") != null)
	# El nodo tambien llama a paso(): aqui se hace a mano, que no se cuele.
	root.get_node("GamepadNodo").process_mode = Node.PROCESS_MODE_DISABLED

	# ---------------------------------------------------------------- fase 1
	Gamepad.prueba = {}
	comprueba("sin gamepad: nada", Input.get_connected_joypads().size() > 0 or (not Gamepad.conectado() and Gamepad.stick_izq() == Vector2.ZERO))

	Gamepad.prueba = {"ejes": {JOY_AXIS_LEFT_X: 0.1}}
	comprueba("zona muerta tapa 0,1", Gamepad.stick_izq() == Vector2.ZERO)
	Gamepad.prueba = {"ejes": {JOY_AXIS_LEFT_X: 1.0}}
	comprueba("a tope da 1", is_equal_approx(Gamepad.stick_izq().x, 1.0))
	Gamepad.prueba = {"ejes": {JOY_AXIS_LEFT_X: 0.575}}
	var medio: float = Gamepad.stick_izq().x
	comprueba("a medias da menos de la mitad (curva)", medio > 0.2 and medio < 0.5, str(medio))
	Gamepad.prueba = {"ejes": {JOY_AXIS_LEFT_X: 0.7071, JOY_AXIS_LEFT_Y: 0.7071}}
	comprueba("diagonal a tope = 1 (zona radial)", absf(Gamepad.stick_izq().length() - 1.0) < 0.001)
	comprueba("cuadrado: diagonal da 1 y 1", (Gamepad.cuadrado(Gamepad.stick_izq()) - Vector2.ONE).length() < 0.001)

	Gamepad.prueba = {"ejes": {JOY_AXIS_TRIGGER_RIGHT: 1.0, JOY_AXIS_TRIGGER_LEFT: 0.05}}
	comprueba("gatillos RT a tope, LT en zona", is_equal_approx(Gamepad.gatillos(), 1.0))
	comprueba("RT dispara, LT no apunta", Gamepad.dispara() and not Gamepad.apunta())

	Gamepad.prueba = {"ejes": {JOY_AXIS_RIGHT_X: 1.0}}
	var giro: Vector2 = Gamepad.mirar(0.5)
	comprueba("mirar 0,5 s a tope = 1,5 rad", is_equal_approx(giro.x, 1.5), str(giro))

	pulsa([], "pie")
	pulsa([JOY_BUTTON_A], "pie")
	comprueba("salto se toma una vez", Gamepad.toma_salto() and not Gamepad.toma_salto())

	# --- la nave
	var fc = load("res://scripts/FlightControls.gd").new()
	root.add_child(fc)
	await process_frame
	Gamepad.prueba = {"ejes": {JOY_AXIS_LEFT_X: 0.7071, JOY_AXIS_LEFT_Y: -0.7071,
			JOY_AXIS_RIGHT_X: 0.7071, JOY_AXIS_RIGHT_Y: -0.7071, JOY_AXIS_TRIGGER_RIGHT: 1.0},
			"botones": [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_X]}
	var m: Dictionary = IFCS.mandos_vacios()
	fc._suma_gamepad(m)
	print("   mandos: ", m)
	comprueba("guiñada a la derecha", absf(m["guinada"] - (-1.0 if fc.INVERT_YAW else 1.0)) < 0.01)
	comprueba("empujar = morro abajo", absf(m["cabeceo"] + 1.0) < 0.01)
	comprueba("LB = alabeo como la A", m["alabeo"] == 1.0)
	comprueba("RT = adelante", m["adelante"] == 1.0)
	comprueba("stick der = lateral der. y arriba", m["lateral"] > 0.99 and m["vertical"] > 0.99)
	comprueba("X = freno, sin impulso", m["freno"] and not m["boost"])
	Gamepad.prueba["botones"] = [JOY_BUTTON_BACK, JOY_BUTTON_A]
	var m3: Dictionary = IFCS.mandos_vacios()
	fc._suma_gamepad(m3)
	comprueba("Back+A no es impulso", not m3["boost"])
	ModoFoto.activo = true
	var m2: Dictionary = IFCS.mandos_vacios()
	fc._suma_gamepad(m2)
	comprueba("modo foto: el gamepad no toca la nave", m2["guinada"] == 0.0 and m2["adelante"] == 0.0)
	ModoFoto.activo = false
	fc.queue_free()

	# ---------------------------------------------------------------- fase 2
	comprueba("nave: B = posarse (L)", Gamepad.accion(JOY_BUTTON_B, false, "nave", false, false) == KEY_L)
	comprueba("nave: Back+B = palanca (K)", Gamepad.accion(JOY_BUTTON_B, true, "nave", false, false) == KEY_K)
	comprueba("nave: X no manda tecla (es el freno mantenido)", Gamepad.accion(JOY_BUTTON_X, false, "nave", false, false) == null)
	comprueba("pie: X = usar (E)", Gamepad.accion(JOY_BUTTON_X, false, "pie", false, false) == KEY_E)
	comprueba("pie: ← = rueda (cambiar arma)", Gamepad.accion(JOY_BUTTON_DPAD_LEFT, false, "pie", false, false) == "rueda_arriba")
	comprueba("speeder: Y = bajarse (E)", Gamepad.accion(JOY_BUTTON_Y, false, "speeder", false, false) == KEY_E)
	comprueba("en cualquier sitio: Back+↑ = mapa (F4)", Gamepad.accion(JOY_BUTTON_DPAD_UP, true, "", false, false) == KEY_F4)
	comprueba("en cualquier sitio: Start = Esc", Gamepad.accion(JOY_BUTTON_START, false, "pie", false, false) == KEY_ESCAPE)
	comprueba("panel abierto: B = atras (Esc o cerrar menu), A nada", Gamepad.accion(JOY_BUTTON_B, false, "pie", true, false) == "atras"
		and Gamepad.accion(JOY_BUTTON_A, false, "pie", true, false) == null)
	comprueba("escribiendo: solo Start (Esc)", Gamepad.accion(JOY_BUTTON_X, false, "pie", false, true) == null
		and Gamepad.accion(JOY_BUTTON_START, false, "pie", false, true) == KEY_ESCAPE)
	# Ninguna tecla de la nave es de las que se leen MANTENIDAS para volar (W A S D Q E Espacio Ctrl Mayus X).
	var de_vuelo := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E, KEY_SPACE, KEY_CTRL, KEY_SHIFT, KEY_X]
	var choca := []
	for t in [Gamepad.NAVE, Gamepad.NAVE_BACK, Gamepad.SIEMPRE, Gamepad.SIEMPRE_BACK]:
		for b in t:
			if t[b] in de_vuelo:
				choca.append(t[b])
	comprueba("a los mandos ningun boton manda una tecla de vuelo", choca.is_empty(), str(choca))

	# De verdad: pulsar y soltar llega a Input.
	pulsa([], "pie")
	Gamepad.registro.clear()
	pulsa([JOY_BUTTON_X], "pie")
	await process_frame   # (Godot junta los eventos y los reparte al fotograma siguiente)
	comprueba("pulsar X a pie: E pulsada", Input.is_key_pressed(KEY_E), str(Gamepad.registro))
	pulsa([JOY_BUTTON_X], "nave")   # cambiar de sitio con el boton pulsado no suelta otra cosa
	pulsa([], "nave")
	await process_frame
	comprueba("soltar X: se suelta la MISMA E", not Input.is_key_pressed(KEY_E) and Gamepad.registro == [[KEY_E, true], [KEY_E, false]],
		str(Gamepad.registro))
	Gamepad.registro.clear()
	pulsa([JOY_BUTTON_BACK], "nave")
	pulsa([JOY_BUTTON_BACK, JOY_BUTTON_A], "nave")
	pulsa([JOY_BUTTON_BACK], "nave")
	pulsa([], "nave")
	comprueba("Back+A en la nave: V y nada mas", Gamepad.registro == [[KEY_V, true], [KEY_V, false]], str(Gamepad.registro))
	Gamepad.registro.clear()
	pulsa([JOY_BUTTON_DPAD_RIGHT], "pie")
	pulsa([], "pie")
	comprueba("→ a pie: un golpe de rueda", Gamepad.registro == [["rueda_abajo", true], ["rueda_abajo", false]], str(Gamepad.registro))

	Gamepad.prueba = {}
	print("FALLOS: %d" % fallos)
	quit(1 if fallos > 0 else 0)
