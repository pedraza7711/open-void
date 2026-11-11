extends SceneTree

# EL ALMACEN DEL HANGAR: la plataforma sigue las fases del servidor, las compuertas se abren y cierran,
# y el piloto a pie no cae por el hueco.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/hangar_almacen.gd

const Hangar = preload("res://scripts/HangarCiudad.gd")

var fallos := 0
var _hg: Node3D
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


func _fase(f: String, t: float, frames: int = 2) -> void:
	for i in range(frames):
		_hg.pon_fase(f, t)
		_hg.actualiza(false, 0.05)
		await process_frame


func _ejecuta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var dir := Vector3(0.31, 0.88, 0.36).normalized()
	var eje := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var der := eje.cross(dir).normalized()
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(der, dir, dir.cross(der)), dir * 7100.0)
	mundo.add_child(holder)
	var main := Node.new()
	main.name = "Main"
	get_root().add_child(main)
	_hg = Hangar.new()
	holder.add_child(_hg)
	await _frames(2)
	_hg.monta()
	await _frames(4)

	print("--- Alturas por fase ---")
	var A: float = Hangar.ELEVADOR_ARRIBA
	var B: float = Hangar.ELEVADOR_ABAJO
	var C: float = Hangar.ELEVADOR_ALMACEN
	var f := Hangar.altura_de_fase
	comprueba("espera: arriba", is_equal_approx(f.call("espera", 0.5), A))
	comprueba("baja: de la cubierta a la bahia", is_equal_approx(f.call("baja", 0.0), A) and is_equal_approx(f.call("baja", 5.0), B))
	comprueba("hunde: de la bahia al almacen", is_equal_approx(f.call("hunde", 0.0), B) and is_equal_approx(f.call("hunde", 3.5), C))
	comprueba("vuelve: vacia, del almacen a la cubierta", is_equal_approx(f.call("vuelve", 0.0), C) and is_equal_approx(f.call("vuelve", 8.5), A))
	comprueba("pedida: baja, hunde, carga y sube con la nave", is_equal_approx(f.call("pedida_baja", 5.0), B) and is_equal_approx(f.call("pedida_hunde", 3.5), C) and is_equal_approx(f.call("carga", 0.1), C) and is_equal_approx(f.call("pedida_sube", 3.5), B))
	comprueba("plataforma: en la bahia", is_equal_approx(f.call("plataforma", 99.0), B))
	comprueba("el almacen esta 14 por debajo de la bahia", is_equal_approx(B - C, 14.0))

	print("--- Compuertas ---")
	await _fase("espera", 0.5, 40)
	comprueba("con la plataforma arriba estan cerradas", _hg._abierta < 0.01, "%.2f" % _hg._abierta)
	await _fase("hunde", 1.0, 40)
	comprueba("con la plataforma bajando estan abiertas", _hg._abierta > 0.99, "%.2f" % _hg._abierta)
	comprueba("la hoja se ha deslizado hacia fuera", absf(_hg._compuertas[0]["nodo"].position.x) > 6.0)
	await _fase("vuelve", 8.5, 40)
	comprueba("cuando la plataforma vuelve a subir se cierran", _hg._abierta < 0.01, "%.2f" % _hg._abierta)
	comprueba("y la caida de la nave es cero arriba", absf(_hg.caida()) < 0.01)
	await _fase("hunde", 3.5, 40)
	comprueba("la caida en el almacen son 18 m de modelo", absf(_hg.caida() - (A - C) * Hangar.ESCALA) < 0.01, "%.2f" % _hg.caida())

	print("--- El piloto no cae por el hueco ---")
	var Piloto = load("res://scripts/PilotoAPie.gd")
	_piloto = Piloto.new()
	mundo.add_child(_piloto)
	var p0: Vector3 = _hg.to_global(Vector3(5.7, 1.0, 9.6))
	_piloto.aparece(p0, dir, _hg.to_global(Vector3(5.7, 1.0, 12.1)) - p0)
	await _frames(40)
	comprueba("de pie junto al terminal", _piloto.is_on_floor() and absf(_hg.to_local(_piloto.global_position).y - 0.95) < 0.3, "y=%.2f" % _hg.to_local(_piloto.global_position).y)
	# Camina hacia el hueco (hacia -z) con las compuertas abiertas y la plataforma abajo del todo.
	_piloto.usar_mando = true
	_piloto.mando = Vector2(0.0, 1.0)
	var mi: Vector3 = _hg.to_global(Vector3(5.7, 1.0, 2.0)) - _piloto.global_position
	var der2: Vector3 = _piloto._base_derecha()
	var ade: Vector3 = dir.cross(der2)
	var plano: Vector3 = mi - dir * mi.dot(dir)
	_piloto._yaw = atan2(plano.dot(der2), plano.dot(ade))
	await _frames(240)
	var pl: Vector3 = _hg.to_local(_piloto.global_position)
	comprueba("el borde lo detiene: no llega al hueco abierto", pl.z > 6.0 and pl.y > 0.5, "z=%.2f y=%.2f" % [pl.z, pl.y])
	_piloto.mando = Vector2.ZERO

	print("--- Con la plataforma en la bahia se cruza ---")
	var pp: Vector3 = _hg.to_global(Vector3(5.7, 1.0, 9.6))
	_piloto.aparece(pp, dir, _hg.to_global(Vector3(0.0, 1.0, 0.0)) - pp)
	_piloto.mando = Vector2.ZERO
	await _fase("plataforma", 1.0, 40)
	_piloto.usar_mando = true
	_piloto.mando = Vector2(0.0, 1.0)
	var minY := 99.0
	for i in range(300):
		var q: Vector3 = _hg.to_local(_piloto.global_position)
		var dw: Vector3 = _hg.to_global(Vector3(0.0, 1.0, 0.0)) - _piloto.global_position
		var pl2: Vector3 = dw - dir * dw.dot(dir)
		var d3: Vector3 = _piloto._base_derecha()
		_piloto._yaw = atan2(pl2.dot(d3), pl2.dot(dir.cross(d3)))
		_hg.pon_fase("plataforma", 1.0)
		_hg.actualiza(false, 0.05)
		await process_frame
		minY = minf(minY, q.y)
		if i % 30 == 0:
			print("    ", q)
	_piloto.mando = Vector2.ZERO
	var qf: Vector3 = _hg.to_local(_piloto.global_position)
	comprueba("cruza hasta la plataforma sin caer", minY > 0.4 and qf.y > 0.6 and absf(qf.z) < 5.0, "minY=%.2f fin=%s" % [minY, str(qf)])
	comprueba("la plataforma llena el hueco y las compuertas se abren", _hg._abierta > 0.99)

	print("--- Linea de tiempo completa: pedir la nave y acercarse mientras sube ---")
	var pp2: Vector3 = _hg.to_global(Vector3(5.7, 1.0, 9.6))
	_piloto.aparece(pp2, dir, _hg.to_global(Vector3(0.0, 1.0, 0.0)) - pp2)
	await _frames(20)
	var t_ini := Time.get_ticks_msec()
	var minY2 := 99.0
	var caminando := false
	var seq := ["pedida_baja", "pedida_hunde", "carga", "pedida_sube", "plataforma"]
	var acum := 0.0
	var fin := false
	var lastlog := -1
	while not fin:
		var t := float(Time.get_ticks_msec() - t_ini) / 1000.0 * 4.0    # el reloj corre a 4x igual que el motor
		var fase := "plataforma"
		var tl := t
		for f2 in seq:
			var d: float = Hangar.FASES.get(f2, 9999.0)
			if f2 == "plataforma" or tl < d:
				fase = f2
				break
			tl -= d
		_hg.pon_fase(fase, tl)
		_hg.actualiza(false, 0.016)
		if fase == "pedida_sube" and not caminando:
			caminando = true
			_piloto.usar_mando = true
			_piloto.mando = Vector2(0.0, 1.0)
		if caminando:
			var dw2: Vector3 = _hg.to_global(Vector3(0.0, 1.0, 0.0)) - _piloto.global_position
			var pl3: Vector3 = dw2 - dir * dw2.dot(dir)
			var d4: Vector3 = _piloto._base_derecha()
			_piloto._yaw = atan2(pl3.dot(d4), pl3.dot(dir.cross(d4)))
			var q2: Vector3 = _hg.to_local(_piloto.global_position)
			minY2 = minf(minY2, q2.y)
			var sec := int(t)
			if sec != lastlog:
				lastlog = sec
				print("    t=%.1f %s y_pl=%.2f piloto=%s" % [t, fase, _hg._y, str(q2)])
		if fase == "plataforma" and tl > 4.0:
			fin = true
		await process_frame
	_piloto.mando = Vector2.ZERO
	comprueba("no cae mientras la plataforma sube y despues", minY2 > 0.3, "minY=%.2f" % minY2)

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
