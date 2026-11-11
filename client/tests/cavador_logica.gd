extends SceneTree

# LA LÓGICA DE LOS CAVADORES, SIN JUEGO (CavadoresPlaneta.gd):
#     godot --headless --path client --script tests/cavador_logica.gd
# Un grupo de 3 en un planeta de prueba, a 30 fps, con un speeder falso. Comprueba:
#   - sin nada que vibre, acechan enterrados en su sitio;
#   - con el speeder parado a 60 m (prospectando), uno acude, sale a la distancia justa, se alza,
#     golpea, la pala le da y el speeder sale empujado; luego se zambulle y vuelve a su sitio;
#   - un tiro que pasa cerca: huyen todos, y al volver tardan en acudir otra vez (escarmiento);
#   - lo que el juego hace mal, a propósito: el speeder tiembla (±0,3 m por fotograma), otro pasa a
#     40 m/s, y un piloto sin colocar se queda en el origen (el centro del planeta): nada de eso
#     tiene que volverlos locos ni dar NaN.

const CAVADORES := preload("res://scripts/CavadoresPlaneta.gd")
const R := 80000.0
const DT := 1.0 / 30.0

var _fallos := 0
var m: Node3D
var speeder: SpeederFalso
var _t := 0.0


class SpeederFalso:
	extends Node3D
	var velocidad := Vector3.ZERO
	var golpes := 0
	var aturdido := 0.0

	func golpe_externo(imp: Vector3, aturdir := 1.2) -> void:
		velocidad += imp
		aturdido = maxf(aturdido, aturdir)
		golpes += 1


func _comprueba(txt: String, ok: bool) -> void:
	if not ok:
		_fallos += 1
	print(("OK " if ok else "MAL ") + txt)


func _initialize() -> void:
	_corre.call_deferred()


func _suelo(d: Vector3) -> float:
	return PlanetTerrain.surface_radius(d, R, 3.7, -1e9)


func _paso(fuentes_extra := []) -> void:
	_t += DT
	for c in m.get_children():
		if c.has_method("avance") and c.ap:
			c.ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			c.ap.advance(DT)
	# el speeder: lo que le empujen, frenado por el roce, y siempre a ras del suelo
	if speeder.is_inside_tree():
		var p := speeder.position + speeder.velocidad * DT
		var d := p.normalized()
		speeder.velocidad -= d * speeder.velocidad.dot(d) * 0.5
		speeder.velocidad *= exp(-1.5 * DT)
		speeder.position = d * (_suelo(d) + 0.45)
	var cam := (m.get("_grupos")["banco"]["nido"] as Vector3) * (R + 200.0)
	m.paso(DT, cam, m._fuentes() + fuentes_extra)


func _estados() -> Array:
	return (m.get("_grupos")["banco"]["miembros"] as Array).map(func(mb): return str(mb["estado"]))


func _corre() -> void:
	m = CAVADORES.new()
	m.setup("banco_cavador", R, 3.7, 0.05, 0.7, [])
	m._apagado = true
	root.add_child(m)
	var nido := Vector3(0.3, 0.8, 0.5).normalized()
	var G: Dictionary = m.grupo_en(nido, 3)
	var mbs: Array = G["miembros"]
	_comprueba("grupo de 3 montado", mbs.size() == 3 and m.get_child_count() == 3)
	# --- 1. nada vibra: acechan ---
	speeder = SpeederFalso.new()
	for f in 150:
		_paso()
	_comprueba("sin nada que vibre acechan (%s)" % [_estados()], _estados().all(func(e): return e == "acecha"))
	# --- 2. speeder parado a 60 m del primero, temblando ---
	var mb0: Dictionary = mbs[0]
	var tb: Array = m._tangentes(mb0["d"])
	var d_sp: Vector3 = m._mueve_dir(mb0["d"], 60.0, 5.0)
	root.add_child(speeder)
	speeder.add_to_group("speeder_montado")
	speeder.position = d_sp * (_suelo(d_sp) + 0.45)
	var vistos := {}
	var dist_al_salir := -1.0
	var peor_hondo := 0.0
	var nan := false
	var antes := speeder.position
	seed(int(OS.get_environment("SEMILLA")) if OS.get_environment("SEMILLA") != "" else 42)
	for f in 900:
		# temblor de la nave real: ±0,3 m cada fotograma ALREDEDOR de su sitio (no se va de paseo);
		# hasta el primer golpe está quieta, luego la lleva el empujón
		if speeder.golpes == 0:
			speeder.position = antes + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
		_paso()
		for mb in mbs:
			vistos[str(mb["estado"])] = true
			if str(mb["estado"]) == "sale" and dist_al_salir < 0.0:
				dist_al_salir = (mb["d"] as Vector3).angle_to(speeder.position.normalized()) * R
			var c: Node3D = mb["nodo"]
			if not c.position.is_finite():
				nan = true
			if str(mb["estado"]) in ["acecha", "acude", "vuelve", "huye"]:
				peor_hondo = maxf(peor_hondo, absf(c.position.length() - _suelo(c.position.normalized())))
		if speeder.golpes > 0 and f > 600:
			break
	_comprueba("acude, sale, se alza y golpea (%s)" % [vistos.keys()],
		vistos.has("acude") and vistos.has("sale") and vistos.has("alzado") and vistos.has("golpe"))
	_comprueba("sale con el speeder delante a la distancia justa (%.1f m)" % dist_al_salir,
		dist_al_salir >= m.SALE_DESDE - 0.8 and dist_al_salir <= m.SALE_HASTA + 0.8)
	_comprueba("la pala le da al speeder (%d golpes, aciertos %d)" % [speeder.golpes, m.cuenta["acierta"]], speeder.golpes > 0)
	_comprueba("el speeder sale empujado (%.1f m)" % speeder.position.distance_to(antes), speeder.position.distance_to(antes) > 2.0)
	_comprueba("como mucho %d atacan a la vez" % m.ATACAN_MAX, _estados().filter(func(e): return not e in ["acecha", "vuelve", "huye"]).size() <= m.ATACAN_MAX)
	_comprueba("enterrado va a ras de la arena (peor %.2f m)" % peor_hondo, peor_hondo < 0.6)
	_comprueba("sin NaN", not nan)
	# --- 3. se va el speeder: vuelven a su sitio ---
	speeder.remove_from_group("speeder_montado")
	root.remove_child(speeder)
	for f in 1800:
		_paso()
		if _estados().all(func(e): return e == "acecha"):
			break
	var lejos_casa := 0.0
	for mb in mbs:
		lejos_casa = maxf(lejos_casa, (mb["d"] as Vector3).angle_to(mb["casa"]) * R)
	_comprueba("se zambullen y vuelven a su sitio (%s, peor a %.1f m)" % [_estados(), lejos_casa],
		_estados().all(func(e): return e == "acecha") and lejos_casa < 2.0)
	# --- 4. lo que el juego hace mal: un piloto sin colocar (en el origen) y otro speeder a 40 m/s ---
	var fantasma := Node3D.new()
	root.add_child(fantasma)
	fantasma.add_to_group("piloto_a_pie")
	var rapido := SpeederFalso.new()
	root.add_child(rapido)
	rapido.add_to_group("speeder_montado")
	var d0: Vector3 = m._mueve_dir(nido, -300.0, 20.0)
	var salen_rapido := 0
	for f in 450:
		var d: Vector3 = m._mueve_dir(d0, 40.0 * f * DT, 0.0)
		rapido.position = d * (_suelo(d) + 0.45)
		_paso()
		if "sale" in _estados():
			salen_rapido += 1
	_comprueba("el piloto en el origen no cuenta (fuentes: %d)" % m._fuentes().size(), m._fuentes().size() == 1)
	_comprueba("a un speeder a 40 m/s no le da tiempo a salirle (%d fot. saliendo)" % salen_rapido, salen_rapido < 90)
	rapido.remove_from_group("speeder_montado")
	fantasma.queue_free()
	for f in 1800:
		_paso()
		if _estados().all(func(e): return e == "acecha"):
			break
	# --- 5. un tiro que pasa cerca: huyen todos y luego no acuden enseguida ---
	var c0: Node3D = mbs[0]["nodo"]
	var arriba := c0.position.normalized()
	var t0: Vector3 = tb[0]
	var a: Vector3 = c0.position + arriba * 3.0 + t0 * 20.0
	var b: Vector3 = c0.position + arriba * 0.5 - t0 * 20.0
	m.tiro(a, b)
	_comprueba("un tiro cerca: huyen los 3 (%s)" % [_estados()], _estados().all(func(e): return e == "huye"))
	for f in 1500:
		_paso()
		if _estados().all(func(e): return e == "acecha"):
			break
	_comprueba("pasado el susto vuelven (%s)" % [_estados()], _estados().all(func(e): return e == "acecha"))
	root.add_child(speeder)
	speeder.add_to_group("speeder_montado")
	speeder.position = d_sp * (_suelo(d_sp) + 0.45)
	for f in 60:
		_paso()
	_comprueba("escarmentados, no acuden enseguida (%s)" % [_estados()], not "acude" in _estados())
	print("cuenta: ", m.cuenta)
	print("FIN cavador_logica: %d fallos" % _fallos)
	quit(0 if _fallos == 0 else 1)
