extends SceneTree

# ¿CUÁNTO SE VEN LOS YERMONES? Cuenta de ManadasPlaneta.gd, sin juego:
#     godot --headless --path client --script tests/manadas_densidad.gd
# En varios planetas de prueba toma puntos al azar en tierra que valga para ellos y mira a qué
# distancia queda la manada más cercana (su querencia) y cuántas manadas se montarían a la vez.

const MANADAS := preload("res://scripts/ManadasPlaneta.gd")
const PUNTOS := 300


func _initialize() -> void:
	_corre.call_deferred()


func _corre() -> void:
	var tot := 0
	var a1 := 0
	var a2 := 0
	var a3 := 0
	var montadas := 0
	var max_mont := 0
	var us_prep := 0
	var n_prep := 0
	var max_prep := 0
	var t_ahora := 1234567.0
	for s in [1.3, 3.7, 8.1, 12.9]:
		var m: Node3D = MANADAS.new()
		m.setup("banco_densidad_%s" % s, 85000.0, s, 0.05, 0.7, [])
		m._apagado = true
		root.add_child(m)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(s * 1000)
		var n := 0
		while n < PUNTOS:
			var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			if not m._vale(d, false):
				continue
			n += 1
			var mejor := 1e12
			var cuantas := 0
			var paso: float = m.CELDA * 0.5
			var radio: float = m.QUITAR + m.QUERENCIA + m.CELDA * 0.5
			var celdas := {}
			var x := -radio
			while x <= radio:
				var y := -radio
				while y <= radio:
					celdas[m._celda(m._mueve_dir(d, x, y))] = true
					y += paso
				x += paso
			for c in celdas:
				var M: Dictionary = m._manada(c)
				if M.is_empty():
					continue
				var dist: float = (M["casa"] as Vector3).angle_to(d) * m.planet_radius
				mejor = minf(mejor, dist)
				if dist >= m.QUITAR + m.QUERENCIA:
					continue
				if not bool(M["lista"]):
					var t0 := Time.get_ticks_usec()
					m._prepara(M)
					var us := Time.get_ticks_usec() - t0
					us_prep += us
					n_prep += 1
					max_prep = maxi(max_prep, us)
				var ahora: float = (m._estado(M, t_ahora)["d"] as Vector3).angle_to(d) * m.planet_radius
				if ahora < m.ACTIVAR:
					cuantas += 1
			tot += 1
			montadas += cuantas
			max_mont = maxi(max_mont, cuantas)
			if mejor < 1000.0: a1 += 1
			if mejor < 2000.0: a2 += 1
			if mejor < 3000.0: a3 += 1
		m.queue_free()
	print("CELDA %.0f PROB %.2f" % [MANADAS.CELDA, MANADAS.PROB])
	print("manada a <1 km: %.0f %%   <2 km: %.0f %%   <3 km: %.0f %%" % [100.0 * a1 / tot, 100.0 * a2 / tot, 100.0 * a3 / tot])
	print("manadas montadas a la vez: media %.1f, máx %d" % [float(montadas) / tot, max_mont])
	print("preparar un lazo: media %.1f ms, máx %.1f ms" % [us_prep / 1000.0 / maxi(n_prep, 1), max_prep / 1000.0])
	quit(0)
