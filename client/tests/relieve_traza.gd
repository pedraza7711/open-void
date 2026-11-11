extends SceneTree

# CADA VEZ QUE SE REHACE EL PARCHE, ¿CUÁNTO SE MUEVE EL SUELO Y POR QUÉ?
#     DESIERTO=1 DESIERTO_DIR=x,y,z ALTO=12 SCRIPT=relieve_traza VENTANA=1 node server/tests/carga_cliente_real.js
# Desde que entra hasta DURA s: en cada rehecho apunta la altura de la cámara, el tamaño del parche
# viejo y del nuevo, cuánto se movió el centro, y el error del suelo DIBUJADO frente al exacto
# (PlanetTerrain) bajo la nave y a 300, 1000 y 2500 m, antes de rehacerse y al acabar la transición.
# Al final, el mayor movimiento del suelo dibujado en esos puntos y el mayor error.
# MUEVE=1: a los 40 s la cámara del modo foto sube a 400 m y vuelve a bajar a 5 m (como al
# despegar y volver a posarse), para provocar rehechos por cambio de altura.

const DIST := [0.0, 300.0, 1000.0, 2500.0]

var _main: Node
var _sup: Node
var _nd := Vector3.UP
var _pts: Array = []
var _R := 1.0


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	create_timer(400.0).timeout.connect(func(): quit(1))
	_arranca.call_deferred()


func _exacto(d: Vector3) -> float:
	return PlanetTerrain.surface_radius(d, _R, _sup.terrain_seed, _sup.sea_level)


func _errores() -> Array:
	var out: Array = []
	for p in _pts:
		var h: float = _sup.altura_vista(p)
		out.append(h - _exacto(p) if h > 0.0 else NAN)
	return out


func _txt(a: Array) -> String:
	var s := []
	for i in a.size():
		s.append("%dm:%s" % [DIST[i], "fuera" if is_nan(float(a[i])) else "%+.1f" % float(a[i])])
	return " ".join(s)


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await create_timer(0.5).timeout
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	# esperar nave y superficie
	var nave: Node3D = null
	while _sup == null:
		await process_frame
		nave = _main.get("local_ship_node")
		if nave == null:
			continue
		var mejor := INF
		for n in get_root().find_children("*", "Node3D", true, false):
			if n.has_method("altura_vista") and n.get("planet_radius") != null:
				var a: float = (n as Node3D).to_local(nave.global_position).length() - float(n.planet_radius)
				if a < mejor and a < 50000.0:
					mejor = a
					_sup = n
	_R = _sup.planet_radius
	var dura := float(OS.get_environment("DURA")) if OS.get_environment("DURA") != "" else 70.0
	var t_ini := Time.get_ticks_msec()
	var half_ant := -1.0
	var centro_ant := Vector3.ZERO
	var ultimo_err: Array = []
	var pend: Array = []          # rehechos esperando a que acabe su transición
	var peor_mov := [0.0, 0.0, 0.0, 0.0]
	var peor_err := [0.0, 0.0, 0.0, 0.0]
	var h_ant: Array = []
	var movido := false
	var foto: Node = null
	while Time.get_ticks_msec() - t_ini < int(dura * 1000.0):
		await process_frame
		var t := (Time.get_ticks_msec() - t_ini) / 1000.0
		if OS.get_environment("MUEVE") == "1" and not movido and t > 40.0:
			movido = true
			foto = _main.get_node("ModoFoto")
			foto._entra()
			await create_timer(0.5).timeout
			for alto in [400.0, 5.0]:
				var arriba := (_sup as Node3D).global_basis * _nd
				var pos := (_sup as Node3D).to_global(_nd * (_exacto(_nd) + alto))
				var mira := (_sup as Node3D).to_global((_nd + _tg() * (300.0 / _R)).normalized() * _exacto(_nd))
				foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(mira, arriba), 65.0, {})
				foto.toma_mando_desde_camara()
				print("  [%.1f s] cámara del modo foto a %d m" % [(Time.get_ticks_msec() - t_ini) / 1000.0, int(alto)])
				await create_timer(12.0).timeout
		if not _sup.get("_has_patch"):
			continue
		if _pts.is_empty():
			_nd = (_sup as Node3D).to_local(nave.global_position).normalized()
			for m in DIST:
				_pts.append((_nd + _tg() * (m / _R)).normalized())
		var half: float = _sup.get("_patch_half_size")
		var centro: Vector3 = _sup.get("_patch_center")
		var err := _errores()
		if half_ant > 0.0 and (absf(half - half_ant) > 0.5 or centro.distance_to(centro_ant) * _R > 0.5):
			var cam := root.get_viewport().get_camera_3d()
			var cl: Vector3 = (_sup as Node3D).to_local(cam.global_position)
			pend.append({"t": t, "antes": ultimo_err})
			print("  [%.1f s] REHECHO: cámara a %.0f m del suelo; parche %.0f -> %.0f m; centro movido %.0f m; error antes %s" % [
				t, cl.length() - _exacto(cl.normalized()), half_ant, half, centro.distance_to(centro_ant) * _R, _txt(ultimo_err)])
		for p in pend.duplicate():
			if t - float(p["t"]) > 1.4:
				print("  [%.1f s]   tras la transición: error %s" % [t, _txt(err)])
				pend.erase(p)
		half_ant = half
		centro_ant = centro
		ultimo_err = err
		# el resumen, sin la carga (el primer parche sale de la esfera lejana: eso es llegar)
		if t < 12.0:
			h_ant = []
			continue
		var hv: Array = []
		for i in _pts.size():
			var h: float = _sup.altura_vista(_pts[i])
			hv.append(h)
			if not is_nan(float(err[i])):
				peor_err[i] = maxf(peor_err[i], absf(float(err[i])))
			if h_ant.size() == _pts.size() and h > 0.0 and float(h_ant[i]) > 0.0:
				peor_mov[i] = maxf(peor_mov[i], absf(h - float(h_ant[i])))
		h_ant = hv
	print("  (resumen desde el segundo 12; PARCHE_K=%s SIN_PARCHE_MINIMO=%s)" % [OS.get_environment("PARCHE_K"), OS.get_environment("SIN_PARCHE_MINIMO")])
	print("  RESUMEN mayor salto del suelo dibujado por fotograma: %s" % _txt(peor_mov))
	print("  RESUMEN mayor error frente al exacto: %s" % _txt(peor_err))
	print("OK fin")
	quit(0)


func _tg() -> Vector3:
	var eje := Vector3.UP if absf(_nd.y) < 0.9 else Vector3.RIGHT
	return eje.cross(_nd).normalized()
