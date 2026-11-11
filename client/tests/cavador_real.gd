extends SceneTree

# LOS CAVADORES DE DUNAS EN EL JUEGO DE VERDAD (CavadoresPlaneta.gd, Cavador.gd)
#
#     NAVES_ADMINS=PilotoCarga PUEBLO=1 DESIERTO=1 SCRIPT=cavador_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Entra junto a un pueblo del desierto (planeta árido o de cañones), abre el modo foto (admin) y:
#   1. comprueba que el planeta tiene cavadores y cuenta los nidos a menos de 6 km;
#   2. planta un grupo de 3 a 80 m de la nave: fotos enterrados (solo asoma la quilla);
#   3. un speeder falso parado a 45 m (vibra): vídeo de la secuencia acude, sale, alzado, golpe,
#      y un tiro cerca al final (respingo y zambullida). Fotos de cada fase.
#      El vídeo se graba en memoria y se escribe al final (FOTOS/video/*.png; VIDEO=0 lo quita);
#   4. nidos de yacimiento: los del planeta (cuántos tienen guardianes) y uno de prueba con 4 cristales
#      a 120-200 m: cada guardián tiene que quedar junto a su cristal;
#   5. el radar del speeder (PantallaSpeederLienzo) pintado con lo que hay: FOTOS/05_radar.png;
#   6. fps a 35 m del grupo con cavadores y sin ellos.

var _main: Node
var _foto: Node
var _cav: Node
var _cont: Node3D
var _dir := ""
var _fallos := 0
var _cuadros: Array[Image] = []


class SpeederFalso:
	extends Node3D
	var velocidad := Vector3.ZERO
	var golpes := 0
	var cav: Node = null

	# lo que los demás sistemas (mapa, salvamento, señales) le piden al speeder montado
	func morro_mundo() -> Vector3:
		return -global_basis.z

	func _busca_planeta() -> Node3D:
		return get_parent() as Node3D

	func golpe_externo(imp: Vector3, _aturdir := 1.2) -> void:
		velocidad += get_parent().global_basis.inverse() * imp
		golpes += 1

	func _process(delta: float) -> void:
		if velocidad.length() < 0.01:
			return
		var p := position + velocidad * delta
		var d := p.normalized()
		velocidad -= d * velocidad.dot(d) * 0.5
		velocidad *= exp(-1.5 * delta)
		position = d * (cav._suelo(d) + 0.45)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_dir = OS.get_environment("FOTOS")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("res://../_fotos_cavador/juego")
	DirAccess.make_dir_recursive_absolute(_dir + "/video")
	create_timer(600.0).timeout.connect(func():
		print("MAL el banco no termino en 600 s")
		quit(1))
	_arranca.call_deferred()


func _espera(s: float) -> void:
	await create_timer(s).timeout


func _comprueba(txt: String, ok: bool) -> void:
	if not ok:
		_fallos += 1
	print(("OK " if ok else "MAL ") + txt)


func _shot(nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("%s/%s.png" % [_dir, nombre])


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _espera(0.5)
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	await _espera(25.0)
	if not bool(red.get("es_admin")) and red.has_method("send_editor"):
		red.send_editor("soy_admin")
		await _espera(2.0)
	_foto = _main.get_node("ModoFoto")
	var nave: Node3D = _main.local_ship_node
	var planeta: Node3D = _foto.planeta_cercano(nave.global_position)
	_cav = planeta.find_child("Cavadores", true, false) if planeta else null
	_comprueba("hay CavadoresPlaneta en el planeta (%s)" % OS.get_environment("PLANETA_NOMBRE"), _cav != null)
	if _cav == null:
		quit(1)
		return
	_cont = _cav.get_parent()
	var nd: Vector3 = _cont.to_local(nave.global_position).normalized()

	# 1. cuántos nidos hay cerca (determinista: del hash del planeta)
	var nidos := 0
	var celdas := {}
	var R: float = _cav.planet_radius
	var x := -6000.0
	while x <= 6000.0:
		var y := -6000.0
		while y <= 6000.0:
			celdas[_cav._celda(_cav._mueve_dir(nd, x, y))] = true
			y += 1500.0
		x += 1500.0
	var t_pre := Time.get_ticks_msec()
	for c in celdas:
		var G: Dictionary = _cav._grupo(c)
		if not G.is_empty() and (G["nido"] as Vector3).angle_to(nd) * R < 6000.0:
			nidos += 1
	print("  %d nidos a menos de 6 km (%d celdas en %d ms)" % [nidos, celdas.size(), Time.get_ticks_msec() - t_pre])

	# 2. un grupo a 80 m de la nave
	var tb: Array = _tangentes(nd)
	var d_nido: Vector3 = _cav._mueve_dir(nd, 80.0, 0.0)
	var G: Dictionary = _cav.grupo_en(d_nido, 3)
	var mb0: Dictionary = G["miembros"][0]
	_foto._entra()
	await _espera(1.0)
	_foto.interfaz_visible(false)
	var dc: Vector3 = mb0["d"]
	_camara(dc, (tb[0] as Vector3), 30.0, 6.0, dc)
	await _espera(3.0)
	# 3 del grupo puesto a mano, más los de algún nido de verdad que caiga cerca
	_comprueba("se monta el grupo (%d montados)" % _cav.montados().size(), _cav.montados().size() >= 3)
	await _shot("01_acechando_30m")
	_camara(dc, (tb[0] as Vector3), 9.0, 1.6, dc)
	await _espera(1.0)
	await _shot("02_acechando_cerca")

	# 4. nidos de yacimiento: los del planeta y uno de prueba cerca
	var reales: Array = _cav._grupos_yacimiento()
	print("  yacimientos de tierra: %d; con guardianes: %d (%s)" % [
		red.get_deposits_for_planet(_cav.planet_id).filter(func(y): return not bool(y.get("marino", false))).size(),
		reales.size(), ", ".join(reales.map(func(g): return "%d en %s" % [(g["miembros"] as Array).size(), g["clave"]]))])
	var afl: Array = []
	for i in 4:
		var ang := 0.6 + i * 1.3
		afl.append(_dic_dir(_cav._mueve_dir(dc, cos(ang) * (120.0 + 25.0 * i), sin(ang) * (120.0 + 25.0 * i)), i))
	var dep := {"id": "banco_yac", "nx": dc.x, "ny": dc.y, "nz": dc.z, "afloramientos": afl}
	var GY: Dictionary = _cav.grupo_de_yacimiento(dep)
	var junto := true
	for m in GY.get("miembros", []):
		var a_cristal: float = (m["casa"] as Vector3).angle_to(m["cristal"]) * R
		if a_cristal > 10.0:
			junto = false
	_comprueba("nido de yacimiento: %d guardianes, cada uno junto a su cristal" % (GY.get("miembros", []) as Array).size(),
		not GY.is_empty() and junto)
	if not GY.is_empty():
		_cav._grupos[GY["clave"]] = GY
		_cav._monta(GY)
	var lienzo := _monta_radar()

	# 3. el speeder falso, parado a 45 m: la secuencia entera, en vídeo
	var sp := SpeederFalso.new()
	sp.cav = _cav
	_cont.add_child(sp)
	var d_sp: Vector3 = _cav._mueve_dir(dc, 0.0, 45.0)
	sp.position = d_sp * (_cav._suelo(d_sp) + 0.45)
	sp.add_to_group("speeder_montado")
	var malla := MeshInstance3D.new()
	var caja := BoxMesh.new()
	caja.size = Vector3(1.6, 1.0, 4.0)
	malla.mesh = caja
	sp.add_child(malla)
	# cámara de lado, a medio camino entre el nido y el speeder
	var medio: Vector3 = dc.slerp(d_sp, 0.62).normalized()
	var lado: Vector3 = (tb[0] as Vector3)
	_camara(medio, lado, 26.0, 4.5, medio)
	var video := OS.get_environment("VIDEO") != "0"
	var vistos := {}
	var fotos := {"sale": 30, "alzado": 40, "golpe": 17}   # foto N fotogramas después de empezar
	var foto_en := {}
	var tiro_hecho := false
	var t_golpe := -1.0
	var t_ini := Time.get_ticks_msec()
	var f := 0
	var cam_p := Vector3.INF
	var cam_m := Vector3.ZERO
	while (Time.get_ticks_msec() - t_ini) / 1000.0 < 60.0:
		await process_frame
		f += 1
		# la cámara sigue de lado al que ataca (a 15 m, suavizada)
		for m in G["miembros"]:
			if not str(m["estado"]) in ["acecha", "vuelve"]:
				var dm: Vector3 = m["d"]
				var fw: Vector3 = _cav._fwd(dm, float(m["rumbo"]))
				var lado_m: Vector3 = fw.cross(dm).normalized()
				var dp: Vector3 = (dm + (lado_m * 15.0 + fw * 4.0) / R).normalized()
				var objetivo := _cont.to_global(dp * (_suelo(dp) + 3.5))
				var mira := _cont.to_global((dm + fw * (3.5 / R)).normalized() * (_suelo(dm) + 1.3))
				cam_p = objetivo if cam_p == Vector3.INF else cam_p.lerp(objetivo, 0.04)
				cam_m = mira if cam_m == Vector3.ZERO else cam_m.lerp(mira, 0.08)
				_foto.pon_camara(Transform3D(Basis.IDENTITY, cam_p).looking_at(cam_m, _cont.global_basis * dm), 60.0, {})
				_foto.toma_mando_desde_camara()
				break
		for m in _cav.montados():
			vistos[m["estado"]] = true
			if fotos.has(m["estado"]) and not foto_en.has(m["estado"]):
				foto_en[m["estado"]] = f + int(fotos[m["estado"]])
		for k in foto_en.keys():
			if foto_en[k] == f:
				get_root().get_texture().get_image().save_png("%s/03_%s.png" % [_dir, k])
		# el radar del speeder, con lo que oye desde donde está el speeder
		lienzo.datos = _radar_datos(sp, afl)
		lienzo.queue_redraw()
		if vistos.has("acude") and not vistos.has("radar"):
			vistos["radar"] = true
			await RenderingServer.frame_post_draw
			(lienzo.get_parent() as SubViewport).get_texture().get_image().save_png("%s/05_radar.png" % _dir)
		if sp.golpes > 0 and t_golpe < 0.0:
			t_golpe = f
		# un tiro cerca del que está fuera, un rato después del golpe
		if t_golpe >= 0.0 and not tiro_hecho and f - t_golpe > 70:
			tiro_hecho = true
			for m in G["miembros"]:
				if str(m["estado"]) in ["alzado", "golpe"]:
					var p: Vector3 = _cont.to_global((m["d"] as Vector3) * float(m["h"]))
					var arriba := _cont.global_basis * (m["d"] as Vector3)
					_cav.tiro(p + arriba * 2.5 + _cont.global_basis * lado * 20.0, p + arriba * 1.0 - _cont.global_basis * lado * 20.0)
		if video and f % 2 == 0 and _cuadros.size() < 900:
			_cuadros.append(get_root().get_texture().get_image())
		if tiro_hecho and _cav.montados().all(func(m): return m["estado"] in ["acecha", "huye", "vuelve"]) and f - t_golpe > 200:
			break
		if f > 3000:
			break
	print("  estados vistos: %s  cuenta: %s" % [vistos.keys(), _cav.cuenta])
	_comprueba("acude, sale, se alza y golpea", vistos.has("acude") and vistos.has("sale") and vistos.has("alzado") and vistos.has("golpe"))
	_comprueba("la pala le da al speeder (%d)" % sp.golpes, sp.golpes > 0)
	_comprueba("un tiro cerca: se encoge y huye", vistos.has("respingo") and vistos.has("huye"))
	await _shot("04_despues")

	# 4. fps con y sin
	sp.remove_from_group("speeder_montado")
	sp.queue_free()
	_camara(dc, lado, 35.0, 5.0, dc)
	await _espera(3.0)
	var con := await _fps(4.0)
	_cav._quita_todos()
	_cav._apagado = true
	await _espera(1.0)
	var sin := await _fps(4.0)
	print("  fps a 35 m: con cavadores %.1f, sin %.1f" % [con, sin])
	_comprueba("los cavadores cuestan menos de un 15 %% (%.1f -> %.1f fps)" % [sin, con], con >= sin * 0.85)
	for i in _cuadros.size():
		_cuadros[i].save_png("%s/video/%04d.png" % [_dir, i])
	print("FIN cavador_real: %d fallos (%d cuadros de vídeo)" % [_fallos, _cuadros.size()])
	quit(0 if _fallos == 0 else 1)


func _dic_dir(d: Vector3, i: int) -> Dictionary:
	return {"i": i, "nx": d.x, "ny": d.y, "nz": d.z}


func _monta_radar() -> Control:
	var vp := SubViewport.new()
	vp.size = Vector2i(560, 400)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var l: Control = load("res://scripts/PantallaSpeederLienzo.gd").new()
	l.size = Vector2(560, 400)
	vp.add_child(l)
	return l


## Lo mismo que PantallaSpeeder._datos para los cavadores y los cristales, desde el speeder falso.
func _radar_datos(sp: Node3D, afl: Array) -> Dictionary:
	var arriba := (sp.global_position - _cont.global_position).normalized()
	var morro := (_cont.global_basis * (_tangentes(_cont.to_local(sp.global_position).normalized())[1] as Vector3)).normalized()
	morro = (morro - arriba * morro.dot(arriba)).normalized()
	var der := morro.cross(arriba).normalized()
	var a_plano := func(p: Vector3) -> Vector2:
		var v := p - sp.global_position
		return Vector2(v.dot(der), v.dot(morro))
	var cont: Array = []
	var cavador := {}
	for cv in get_nodes_in_group("cavador"):
		var qc: Vector2 = a_plano.call((cv as Node3D).global_position)
		var ataca := not str(cv.estado) in ["acecha", "vuelve", "huye"]
		cont.append({"p": qc, "tipo": "cavador", "ataca": ataca, "guarda": bool(cv.guarda)})
		if ataca and (cavador.is_empty() or qc.length() < float(cavador["dist"])):
			cavador = {"dist": qc.length()}
	for a in afl:
		var n := Vector3(float(a["nx"]), float(a["ny"]), float(a["nz"]))
		cont.append({"p": a_plano.call(_cont.to_global(n * _suelo(n))), "tipo": "cristal", "col": Color(1.0, 0.62, 0.25)})
	return {"rango": 750.0, "contactos": cont, "rumbo": 0.0, "kmh": 0.0, "cavador": cavador}


func _tangentes(d: Vector3) -> Array:
	var eje := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var t := eje.cross(d).normalized()
	return [t, d.cross(t)]


func _fps(s: float) -> float:
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < int(s * 1e6):
		await process_frame
		n += 1
	return n / s


func _suelo(d: Vector3) -> float:
	return maxf(_cav._suelo(d), PlanetTerrain.surface_radius(d, _cav.planet_radius, _cav.terrain_seed, _cav.sea_level))


## Cámara a `lejos` m de d hacia `lado`, a `alto` m del suelo, mirando a `mira_d`.
func _camara(d: Vector3, lado: Vector3, lejos: float, alto: float, mira_d: Vector3) -> void:
	var R: float = _cav.planet_radius
	var dp := (d + lado * (lejos / R)).normalized()
	var pos := _cont.to_global(dp * (_suelo(dp) + alto))
	var mira := _cont.to_global(mira_d * (_suelo(mira_d) + 1.2))
	var arriba := (_cont.global_basis * d).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(mira, arriba), 60.0, {})
	_foto.toma_mando_desde_camara()
