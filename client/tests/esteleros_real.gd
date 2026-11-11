extends SceneTree

# LOS ESTELEROS EN EL JUEGO DE VERDAD (EsteleroBandada.gd, Estelero.gd)
#
#     NAVES_ADMINS=PilotoCarga MAR=1 ALTO=150 ESTELERO_YA=1 SCRIPT=esteleros_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Con Main.tscn y la red de verdad: se sienta a los mandos, acelera con W hasta unos 180 km/h a
# 150 m del mar (de día) y espera a la bandada. Comprueba que se ponen a la par a la vista de la
# cabina, saca fotos desde la cabina y una tira de fotogramas (FOTOS/video), mide los fps con
# ellos y sin ellos, y al final acelera para ver que se despiden.

const MANDOS := preload("res://tests/_a_los_mandos.gd")
const ALTURA := 150.0     # m sobre el mar (en el desierto las lomas se comían al banco)

var _main: Node
var _nave: Node3D
var _band: Node
var _dir := ""
var _fallos := 0


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_dir = OS.get_environment("FOTOS")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("res://../_fotos_estelero/juego")
	DirAccess.make_dir_recursive_absolute(_dir + "/video")
	create_timer(420.0).timeout.connect(func():
		print("MAL el banco no termino en 420 s")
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


var _pulsadas := {}
var _vz := 0.0
var _alt_antes := 150.0
var _t_alt := 0.0


func _tecla(k: Key, pulsada: bool) -> void:
	if bool(_pulsadas.get(k, false)) == pulsada:
		return
	_pulsadas[k] = pulsada
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = pulsada
	Input.parse_input_event(e)


func _tecla_w(pulsada: bool) -> void:
	_tecla(KEY_W, pulsada)


func _vel() -> float:
	return float(_nave.get("current_speed"))


## Mantiene la velocidad entre a y b pulsando y soltando W, y la altura en ALTURA con la
## barra y Ctrl (el IFCS conserva la velocidad vertical al soltar).
func _sostiene(a: float, b: float) -> void:
	var v := _vel()
	if v < a:
		_tecla_w(true)
	elif v > b:
		_tecla_w(false)
	# el IFCS conserva la velocidad vertical al soltar: se sube o baja hasta ALTURA y se frena
	var alt := float(_nave.get("altitude"))
	var ahora := Time.get_ticks_msec() / 1000.0
	if ahora - _t_alt > 0.25:
		_vz = (alt - _alt_antes) / (ahora - _t_alt)
		_alt_antes = alt
		_t_alt = ahora
	# por debajo sube siempre; por encima solo frena la subida (la altura llega a saltos)
	_tecla(KEY_SPACE, alt < ALTURA or _vz < -3.0)
	_tecla(KEY_CTRL, alt > ALTURA + 40.0 and _vz > -2.0)


func _fps(segundos: float) -> float:
	var n := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < segundos * 1000.0:
		_sostiene(44.0, 56.0)
		await process_frame
		n += 1
	return n / segundos


var _dt_antes := 0.016


## Temblor: cuánto se aparta la aceleración de cada fotograma de la media del último cuarto de
## segundo (los cambios de velocidad de verdad, como soltar el acelerador, no cuentan).
## [media y máx de la cámara, media y máx de las aves] en m/s².
func _sacudidas(segundos: float, cam: Camera3D) -> Array:
	var pos := {}        # -2 cámara, -1 ancla, k aves: últimas 3 [posición, paso]
	var acs := {}        # aceleraciones recientes
	var st := {-2: [0.0, 0.0, 0], -1: [0.0, 0.0, 0], 0: [0.0, 0.0, 0]}
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < segundos * 1000.0:
		_sostiene(44.0, 56.0)
		await process_frame
		# process_frame llega ANTES de que los nodos se muevan: lo que se movieron desde la última
		# muestra va con el paso del fotograma anterior
		var dt := _dt_antes
		_dt_antes = maxf(0.001, get_root().get_process_delta_time())
		var ahora := {-2: cam.global_position, -1: _band.get("_ancla")}
		for a in _band.estado_aves():
			ahora[a["k"]] = a["pos"]
		for k in ahora:
			var h: Array = pos.get(k, [])
			h.append([ahora[k], dt])
			if h.size() > 3: h.pop_front()
			pos[k] = h
			if h.size() < 3:
				continue
			var v1: Vector3 = (h[1][0] - h[0][0]) / float(h[1][1])
			var v2: Vector3 = (h[2][0] - h[1][0]) / float(h[2][1])
			var ac: Vector3 = (v2 - v1) / float(h[2][1])
			var lista: Array = acs.get(k, [])
			if lista.size() >= 6:
				var media := Vector3.ZERO
				for x in lista:
					media += x
				media /= lista.size()
				var tem := (ac - media).length()
				var g: Array = st[clampi(k, -2, 0)]
				g[0] += tem
				g[1] = maxf(g[1], tem)
				g[2] += 1
			lista.append(ac)
			if lista.size() > 12: lista.pop_front()
			acs[k] = lista
	var c: Array = st[-2]
	var q: Array = st[-1]
	var b: Array = st[0]
	print("  temblor del ancla: media %.1f máx %.1f m/s²" % [q[0] / maxf(1, q[2]), q[1]])
	return [c[0] / maxf(1, c[2]), c[1], b[0] / maxf(1, b[2]), b[1]]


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
	await _espera(20.0)
	_nave = _main.local_ship_node
	_comprueba("a los mandos", await MANDOS.sienta(self, _main))
	_band = _nave.get_node_or_null("Esteleros")
	_comprueba("la nave lleva EsteleroBandada", _band != null)
	if _band == null:
		quit(1)
		return
	var amb = _nave.get("ambiente")
	print("  altura %s m, noche %.2f, tipo %s" % [_nave.get("altitude"),
		amb.noche() if amb != null else -1.0, _nave.get("planet_type")])

	# a unos 180 km/h
	t0 = Time.get_ticks_msec()
	while _vel() < 44.0 and Time.get_ticks_msec() - t0 < 40000:
		_sostiene(44.0, 56.0)
		await process_frame
	print("  velocidad %.1f m/s en %.1f s, altura %s m" % [_vel(), (Time.get_ticks_msec() - t0) / 1000.0, _nave.get("altitude")])
	_comprueba("acelera a mas de 160 km/h", _vel() >= 44.0)
	var fps_sin := await _fps(3.0)

	# llega la bandada y se pone a la par
	t0 = Time.get_ticks_msec()
	var vio_llegar := false
	var t_log := 0
	while _band.estado != "a_la_par" and Time.get_ticks_msec() - t0 < 90000:
		_sostiene(44.0, 56.0)
		if Time.get_ticks_msec() - t_log > 1000:
			t_log = Time.get_ticks_msec()
			print("  t=%.0f alt=%s vcab=%.1f cur=%.1f estado=%s fuera=%.1f" % [(t_log - t0) / 1000.0, _nave.get("altitude"),
				_nave.velocidad_cabina().length(), _vel(), _band.estado, _band.get("_fuera")])
		if _band.estado == "llegan" and not vio_llegar:
			vio_llegar = true
			print("  sale la bandada: %d esteleros" % _band.aves.size())
			await _shot("01_llegan")
		await process_frame
	_comprueba("salen esteleros", _band.bandadas > 0)
	_comprueba("se ponen a la par (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0), _band.estado == "a_la_par")
	if _band.estado != "a_la_par":
		print("  estado %s (%s), velocidad %.1f, altura %s" % [_band.estado, _band.motivo, _vel(), _nave.get("altitude")])
		_tecla_w(false)
		quit(1)
		return

	# fotos desde la cabina
	var cam := get_root().get_viewport().get_camera_3d()
	var morro: Vector3 = _nave.morro_mundo()
	print("  camara mira·morro %.2f, velocidad·morro %.2f, camara a %.1f m de la nave" % [(-cam.global_basis.z).dot(morro),
		_nave.velocidad_cabina().normalized().dot(morro), cam.global_position.distance_to(_nave.global_position)])
	var cerca := INF
	var visibles := 0
	for i in 6:
		for k in 60:
			_sostiene(44.0, 56.0)
			await process_frame
		await _shot("%02d_cabina" % (i + 2))
		for a in _band.estado_aves():
			var p: Vector3 = a["pos"]
			cerca = minf(cerca, p.distance_to(cam.global_position))
			if not cam.is_position_behind(p) and Rect2(Vector2.ZERO, Vector2(get_root().size)).has_point(cam.unproject_position(p)):
				visibles += 1
		var adl: Vector3 = _band.get("_ancla") - cam.global_position
		print("    ancla - cabina: delante %.1f, arriba %.1f m; ancla_v %.1f, v cab %.1f" % [adl.dot(_nave.morro_mundo()), adl.dot(cam.global_basis.y), (_band.get("_ancla_v") as Vector3).length(), _nave.velocidad_cabina().length()])
		print("  foto %d [%s %s, %.0f m/s, alt %s]: %s" % [i + 2, _band.estado, _band.motivo, _vel(), _nave.get("altitude"), ", ".join(_band.estado_aves().map(func(a): return "%s %.0fm" % [a["anim"], (a["pos"] as Vector3).distance_to(cam.global_position)]))])
	_comprueba("el más cercano a %.1f m de la cabina" % cerca, cerca > 8.0 and cerca < 22.0)     # al meter gas el más cercano se queda algo atrás
	_comprueba("se ven desde la cabina (%d avistamientos en 6 fotos)" % visibles, visibles >= 6)
	# ¿copian la turbulencia de la nave? Aceleración de fotograma a fotograma en el mundo de cada
	# ave y de la cámara de cabina (que sí la lleva) durante 4 s
	await _fps(1.5)     # el guardado de la última foto es un tirón
	var sac := await _sacudidas(4.0, cam)
	print("  temblor (aceleración fuera de su media de 0,25 s): cámara media %.1f máx %.1f, aves media %.1f máx %.1f m/s²" % sac)
	_comprueba("las aves no copian el temblor de la nave (media %.1f m/s², la cámara %.1f)" % [sac[2], sac[0]], sac[2] < 6.0 and sac[2] < sac[0] * 0.05)
	# tira de 4 s, un fotograma de cada dos: las imágenes se guardan en memoria y se escriben al
	# final (guardar un PNG congela el juego y cada fotograma del vídeo salía tras un tirón)
	var tira := []
	var t_tira := Time.get_ticks_msec()
	var peor_paso := 0.0
	while Time.get_ticks_msec() - t_tira < 4000:
		_sostiene(44.0, 56.0)
		await process_frame
		peor_paso = maxf(peor_paso, get_root().get_process_delta_time())
		_sostiene(44.0, 56.0)
		await RenderingServer.frame_post_draw
		tira.append(get_root().get_texture().get_image())
	var fps_tira := tira.size() / ((Time.get_ticks_msec() - t_tira) / 1000.0)
	print("  vídeo: %d fotogramas a %.1f fps, el paso más largo %.0f ms" % [tira.size(), fps_tira, peor_paso * 1000.0])
	for f in tira.size():
		(tira[f] as Image).save_png("%s/video/%04d.png" % [_dir, f])
	FileAccess.open(_dir + "/video/fps.txt", FileAccess.WRITE).store_string("%.2f" % fps_tira)
	await _fps(1.5)     # el guardado es un tirón
	var fps_con := await _fps(3.0)
	print("  fps sin esteleros %.0f, con esteleros %.0f" % [fps_sin, fps_con])
	_comprueba("cuestan menos del 10 %% de fps (%.0f -> %.0f)" % [fps_sin, fps_con], fps_con > fps_sin * 0.9)

	# acelera: se despiden
	t0 = Time.get_ticks_msec()
	_tecla_w(true)
	_tecla(KEY_SHIFT, true)
	while _band.estado != "se_van" and _band.estado != "nada" and Time.get_ticks_msec() - t0 < 30000:
		_sostiene(999.0, 9999.0)
		await process_frame
	print("  a %.1f m/s: %s" % [_vel(), _band.estado])
	_comprueba("al acelerar se despiden", _band.estado == "se_van" or _band.estado == "nada" or _vel() < 70.0)
	await _espera(1.5)
	await _shot("09_se_van")
	_tecla_w(false)
	_tecla(KEY_SHIFT, false)
	print("FALLOS %d" % _fallos)
	quit(1 if _fallos > 0 else 0)
