extends SceneTree

# EL INTERIOR DE UNA NAVE, DE VERDAD: un piloto que entra por la escotilla, camina
# hasta el fondo (cabina) sin atravesar paredes ni caer por el suelo, y vuelve a
# salir por donde entro.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/interior_nave.gd

const NaveInterior = preload("res://scripts/NaveInterior.gd")
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

var fallos := 0
var _mundo: Node3D
var _interior: NaveInterior
var _piloto: CharacterBody3D


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


func _initialize() -> void:
	Engine.time_scale = 4.0
	_ejecuta.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


# Autopiloto sencillo: mira hacia el destino (proyectado en el plano XZ, que es el
# suelo de este interior) y camina hacia el, con un tope de tiempo.
func _camina_a(destino: Vector3, max_s: float = 20.0) -> bool:
	var t0 := Time.get_ticks_msec()
	var ok := false
	while float(Time.get_ticks_msec() - t0) / 1000.0 < max_s:
		var p := _piloto.global_position
		var d := Vector2(destino.x - p.x, destino.z - p.z)
		if d.length() < 0.4:
			ok = true
			break
		var fwd: Vector3 = destino - p
		fwd.y = 0.0
		# Con up_direction = UP y la referencia de partida de setup_orientation(),
		# facing_fwd = (sin(yaw), 0, -cos(yaw)) -ver _update_rotations()-: se
		# despeja el yaw absoluto que apunta a `fwd` en vez de ir integrando.
		_piloto.yaw = atan2(fwd.x, -fwd.z)
		_piloto._update_rotations()
		_piloto.usar_mando = true
		_piloto.mando = Vector2(0.0, -1.0)
		await process_frame
	_piloto.mando = Vector2.ZERO
	await _frames(6)
	return ok


func _ejecuta() -> void:
	_mundo = Node3D.new()
	get_root().add_child(_mundo)

	_interior = NaveInterior.new()
	_mundo.add_child(_interior)
	await _frames(2)

	_piloto = PilotFPS.new()
	_mundo.add_child(_piloto)
	await _frames(2)

	var cargado := _interior.carga("crucero", _piloto)
	comprueba("el interior del crucero existe y se carga", cargado)
	if not cargado:
		print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
		quit(1)
		return

	var cerca_salida := [false]
	_interior.cerca_de_salida_cambio.connect(func(c): cerca_salida[0] = c)

	_piloto.set_planet_context(null)
	_piloto.setup_orientation(Vector3.UP, _interior.punto_entrada(), _interior.mira_entrada())
	await _frames(20)

	comprueba("aparece de pie, sin caer por el suelo",
		absf(_piloto.global_position.y - _interior.punto_entrada().y) < 0.5,
		"y=%.2f" % _piloto.global_position.y)

	print("--- Recorrido de proa a popa ---")
	var ok := await _camina_a(_interior.to_global(Vector3(8.0, 0.0, 0.0)))
	comprueba("cruza el vestibulo y entra en el pasillo", ok,
		"x=%.2f" % _piloto.global_position.x)

	# La sala comun ya NO tiene la mesa clavada en el centro: al rehacer el
	# interior, el sofa y la mesa baja se fueron al lado -z y las taquillas y el
	# ventanal al +z, dejando libre toda la banda central. El rodeo por z=-2.2
	# que habia aqui pasaba justo por donde ahora esta el sofa.
	ok = await _camina_a(_interior.to_global(Vector3(12.5, 0.0, 0.0)))
	ok = ok and await _camina_a(_interior.to_global(Vector3(15.2, 0.0, 0.0)))
	comprueba("llega a la sala comun", ok, "x=%.2f" % _piloto.global_position.x)

	# 18.3, no 18.5: la consola de la cabina esta ahi mismo (colision real,
	# normal -X en x~18.54, confirmado con interior_atasco_cabina.gd). Con
	# el margen de seguridad mas grande (safe_margin, ver PilotFPSController.gd)
	# el piloto se frena unos centimetros antes de la consola de lo que se
	# frenaba con el margen viejo -correcto, no un atasco-, y 18.5 quedaba
	# justo al filo del umbral de 0.4 m de _camina_a(). No es "caminar mas",
	# es no atravesar el tablero.
	ok = await _camina_a(_interior.to_global(Vector3(18.3, 0.0, 0.0)))
	comprueba("llega a la cabina, junto a la consola", ok, "x=%.2f" % _piloto.global_position.x)
	comprueba("sigue sobre el suelo del interior (no ha caido)",
		_piloto.global_position.y > _interior.punto_entrada().y - 0.5,
		"y=%.2f" % _piloto.global_position.y)

	print("--- Intenta atravesar la pared de la ventana (no debe poder) ---")
	var x_antes: float = _piloto.global_position.x
	ok = await _camina_a(_interior.to_global(Vector3(25.0, 0.0, 0.0)), 6.0)
	comprueba("la pared del fondo lo detiene: no sale por la proa",
		_piloto.global_position.x < _interior.to_global(Vector3(20.6, 0.0, 0.0)).x,
		"x=%.2f" % _piloto.global_position.x)

	print("--- Vuelta a la escotilla ---")
	# Por el mismo centro despejado que a la ida. Se conserva el punto de
	# recentrado ANTES del embudo de entrada a la sala (x:10.0-10.6, solo +-1.2
	# de ancho alli): si no, la linea recta al umbral corta esa pared en diagonal.
	ok = await _camina_a(_interior.to_global(Vector3(14.5, 0.0, 0.0)))
	ok = ok and await _camina_a(_interior.to_global(Vector3(10.8, 0.0, 0.0)))
	ok = ok and await _camina_a(_interior.punto_salida())
	comprueba("vuelve caminando hasta el umbral", ok, "x=%.2f" % _piloto.global_position.x)
	await _frames(4)
	comprueba("la zona de salida se activa cerca del umbral", cerca_salida[0])

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
