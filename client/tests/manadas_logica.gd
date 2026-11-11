extends SceneTree

# LA LÓGICA DE LAS MANADAS, SIN JUEGO (ManadasPlaneta.gd):
#     godot --headless --path client --script tests/manadas_logica.gd
# Monta una manada en un planeta de prueba, la mueve a 30 fps con el reloj y comprueba:
#   - parada y en marcha, cada miembro se queda cerca de su sitio (y anda cuando la manada anda);
#   - con una amenaza a 15 m huyen al galope y, pasado el susto, vuelven y se calman;
#   - el horario es el mismo en dos nodos distintos (lo que ve otro cliente).

const MANADAS := preload("res://scripts/ManadasPlaneta.gd")

var _fallos := 0


func _comprueba(txt: String, ok: bool) -> void:
	if not ok:
		_fallos += 1
	print(("OK " if ok else "MAL ") + txt)


func _initialize() -> void:
	_corre.call_deferred()


func _nueva() -> Node3D:
	var m: Node3D = MANADAS.new()
	m.setup("banco_manadas", 80000.0, 3.7, 0.05, 0.7, [])
	m._apagado = true      # sin _process: el banco lo mueve a mano
	root.add_child(m)
	return m


func _corre() -> void:
	var m := _nueva()
	var otra := _nueva()
	# la primera celda con manada, buscando por un meridiano
	var M: Dictionary = {}
	for k in 400:
		var d := Vector3(cos(k * 0.05), 0.3, sin(k * 0.05)).normalized()
		M = m._manada(m._celda(d))
		if not M.is_empty():
			break
	_comprueba("hay alguna manada", not M.is_empty())
	if M.is_empty():
		quit(1)
		return
	m._prepara(M)
	var M2: Dictionary = otra._manada(otra._celda(M["casa"]))
	otra._prepara(M2)
	var iguales := true
	for k in 20:
		var t := 1000.0 + k * 137.0
		if not (m._estado(M, t)["d"] as Vector3).is_equal_approx(otra._estado(M2, t)["d"]):
			iguales = false
	_comprueba("dos clientes ven la manada en el mismo sitio (%d paradas, ciclo de %.0f s, %d miembros)" % [
		(M["tramos"] as Array).size() / 2, M["periodo"], (M["miembros"] as Array).size()], iguales)
	# un instante en que la manada anda y le quedan 60 s
	var t0 := 0.0
	for k in 4000:
		var e: Dictionary = m._estado(M, k * 5.0)
		if bool(e["anda"]) and float(e["dentro"]) > 30.0 and float(e["dur"]) - float(e["dentro"]) > 90.0:
			t0 = k * 5.0
			break
	m._monta(M, t0)
	var lejos := Vector3(0, 0, 0)    # cámara en el centro del planeta: nada asusta
	var dt := 1.0 / 30.0
	var peor := 0.0
	var andando := 0
	for f in 600:
		m._mueve_manada(M, t0 + f * dt, dt, lejos, [])
		if f > 200:
			var E: Dictionary = m._estado(M, t0 + f * dt)
			for mb in M["miembros"]:
				peor = maxf(peor, (mb["d"] as Vector3).angle_to(m._sitio(M, E, mb)) * m.planet_radius)
				if f == 599 and mb["nodo"].anim == "caminar":
					andando += 1
	_comprueba("en marcha cada uno va cerca de su hueco (peor %.1f m)" % peor, peor < 8.0)
	_comprueba("en marcha van andando (%d de %d)" % [andando, (M["miembros"] as Array).size()], andando == (M["miembros"] as Array).size())
	if andando != (M["miembros"] as Array).size():
		for mb in M["miembros"]:
			print("   escala %.2f  anim %s  v=%.2f" % [mb["escala"], mb["nodo"].anim, (mb["v"] as Vector3).length()])
	# susto: la amenaza a 15 m del primero, durante 1 s
	var t1 := t0 + 600 * dt
	var mb0: Dictionary = M["miembros"][0]
	var tb: Array = m._tangentes(mb0["d"])
	var amenaza: Vector3 = ((mb0["d"] as Vector3) + (tb[0] as Vector3) * (15.0 / m.planet_radius)).normalized() * (mb0["h"] + 1.7)
	var galopan := 0
	var max_v := 0.0
	for f in 1500:
		var am: Array = [amenaza] if f < 30 else []
		m._mueve_manada(M, t1 + f * dt, dt, lejos, am)
		if f == 60:
			for mb in M["miembros"]:
				if mb["nodo"].anim == "galope":
					galopan += 1
		if f < 400:
			max_v = maxf(max_v, (mb0["v"] as Vector3).length())
		if f % 150 == 0:
			var E: Dictionary = m._estado(M, t1 + f * dt)
			print("   t=%4.1f s  primero: a %.1f m de su sitio, v=%.2f, %s, t_susto=%.1f" % [f * dt,
				(mb0["d"] as Vector3).angle_to(m._sitio(M, E, mb0)) * m.planet_radius,
				(mb0["v"] as Vector3).length(), mb0["nodo"].anim, mb0["t_susto"]])
	_comprueba("con una amenaza a 15 m galopan (%d, punta de %.1f m/s)" % [galopan, max_v], galopan > 0 and max_v > 6.0)
	var E2: Dictionary = m._estado(M, t1 + 1500 * dt)
	var vuelta: float = (mb0["d"] as Vector3).angle_to(m._sitio(M, E2, mb0)) * m.planet_radius
	_comprueba("pasado el susto vuelve a su sitio (a %.1f m, %s)" % [vuelta, mb0["nodo"].anim], vuelta < 10.0)
	print("FIN manadas_logica: %d fallos" % _fallos)
	quit(0 if _fallos == 0 else 1)
