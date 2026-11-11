extends SceneTree

# FPS Y TIRONES EN EL SITIO DEL JUGADOR (16/10/2026)
#
#     SITIO=G0_0:planet_G0_0_1:0.769821,-0.072478,0.634132 SCRIPT=fps_sitio_real VENTANA=1 \
#         FOTOS=<dir> node server/tests/carga_cliente_real.js
#
# Main.tscn de verdad. Sin sincronia vertical ni tope de fps (con ella todo
# sale a 16,67 ms y no se mide nada). Dos partes:
#   - QUIETO: cuatro direcciones, ALTO_Q (100) m sobre el suelo, 240 fotogramas
#     cada una: media, p95 y peor del fotograma, y CPU/GPU de render.
#   - VUELO: VUELO_S (20) s a VEL (150) m/s y ALTO_V (40) m sobre el suelo,
#     siguiendo el relieve: media, p99, peor y fotogramas de mas de 33/50 ms
#     (los tirones), y cuantos parches se rehicieron.
# OCULTA=<nombre>,<nombre>: quita esas mallas (layers = 0) para repartir el coste.
# Escribe <FOTOS>/fps.txt con el resumen.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")

var _red: Node
var _main: Node
var _dir := ""
var _txt := PackedStringArray()
var _marcas := {}


class Marca extends Node:
	var clave := ""
	var dic: Dictionary
	func _process(_d: float) -> void:
		dic[clave] = Time.get_ticks_usec()


func _initialize() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	create_timer(400.0).timeout.connect(func():
		print("  MAL  el banco no termino en 400 s")
		quit(1))
	if OS.get_environment("SITIO") != "":
		ID = OS.get_environment("SITIO").split(":")[1]
	_dir = OS.get_environment("FOTOS")
	DirAccess.make_dir_recursive_absolute(_dir)
	_arranca.call_deferred()


func _env(k: String, def: float) -> float:
	return float(OS.get_environment(k)) if OS.get_environment(k) != "" else def


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _fotogramas(n: int) -> void:
	for i in range(n):
		await process_frame


func _linea(s: String) -> void:
	_txt.append(s)


func _pct(arr: Array, p: float) -> float:
	var a := arr.duplicate()
	a.sort()
	return float(a[clampi(int(p * (a.size() - 1)), 0, a.size() - 1)])


func _media(arr: Array) -> float:
	var s := 0.0
	for x in arr:
		s += float(x)
	return s / maxf(1.0, float(arr.size()))


func _pon_marcas() -> void:
	if _marcas.has("puestas"):
		return
	_marcas["puestas"] = true
	var m0 := Marca.new()
	m0.clave = "p0"; m0.dic = _marcas; m0.process_priority = -1000000
	get_root().add_child(m0)
	var m1 := Marca.new()
	m1.clave = "p1"; m1.dic = _marcas; m1.process_priority = 1000000
	get_root().add_child(m1)
	RenderingServer.frame_pre_draw.connect(func(): _marcas["d0"] = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func(): _marcas["d1"] = Time.get_ticks_usec())


func _mide_vista(vp: RID, n: int) -> String:
	_pon_marcas()
	var ft := []
	var gpu := []
	var pr := []
	var dib := []
	var t0 := Time.get_ticks_usec()
	for i in range(n):
		await process_frame
		var t1 := Time.get_ticks_usec()
		ft.append((t1 - t0) / 1000.0)
		t0 = t1
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		if _marcas.has("d1") and _marcas.has("p1"):
			pr.append((int(_marcas["p1"]) - int(_marcas["p0"])) / 1000.0)
			dib.append((int(_marcas["d1"]) - int(_marcas["d0"])) / 1000.0)
	return "media %5.2f ms (%3.0f fps)  p95 %5.2f  GPU %5.2f | _process %5.2f  dibujo %5.2f  fisica %5.2f" % [
		_media(ft), 1000.0 / _media(ft), _pct(ft, 0.95), _media(gpu), _pct(pr, 0.5), _pct(dib, 0.5),
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0] + "  | fis. activos %d  pares %d  islas %d" % [
		int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
		int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)),
		int(Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT))]


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	await _espera(func(): return _main.get("local_ship_node") != null, 25.0)
	var hay := await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured, 20.0)
	if not hay:
		print("  MAL  no aparece el planeta")
		quit(1)
		return
	var planeta: Node3D = _main.active_ships[ID]
	var nave: Node3D = _main.local_ship_node
	var R: float = planeta.planet_radius
	var P := planeta.global_position
	var seed_v: float = planeta.terrain_seed
	var mar: float = planeta.sea_level
	await _fotogramas(60)
	var d := (nave.global_position - P).normalized()
	var arriba0 := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var t := arriba0.cross(d).normalized()
	var b := d.cross(t)

	# SENTADO=1: el piloto se sienta a los mandos como un jugador (asi se vuela de
	# verdad; de pie dentro, su fisica cuesta ~3 ms por paso).
	if OS.get_environment("SENTADO") == "1":
		var MANDOS = load("res://tests/_a_los_mandos.gd")
		var ok_s = await MANDOS.sienta(self, _main)
		print("  sentado a los mandos: ", ok_s)
		await _fotogramas(30)
	for nom in OS.get_environment("OCULTA").split(",", false):
		for n in _main.find_children(nom, "Node3D", true, false):
			(n as Node3D).visible = false
			if n is VisualInstance3D:
				(n as VisualInstance3D).layers = 0
			print("  oculto ", n.get_path())

	# Interruptores de efectos: SIN_SSAO, SIN_NIEBLA_VOL, SIN_GLOW, SIN_SOMBRAS, MSAA=<0|1|2|3>, ESCALA=<0.5-1>.
	for we in _main.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (we as WorldEnvironment).environment
		if OS.get_environment("SIN_SSAO") == "1": env.ssao_enabled = false
		if OS.get_environment("SIN_NIEBLA_VOL") == "1": env.volumetric_fog_enabled = false
		if OS.get_environment("SIN_GLOW") == "1": env.glow_enabled = false
	if OS.get_environment("SIN_SOMBRAS") == "1":
		for l in _main.find_children("*", "DirectionalLight3D", true, false):
			(l as DirectionalLight3D).shadow_enabled = false
	# SSAO_CALIDAD=<0..4>: calidad del SSAO (0 muy baja), a media resolucion.
	if OS.get_environment("SSAO_CALIDAD") != "":
		RenderingServer.environment_set_ssao_quality(int(OS.get_environment("SSAO_CALIDAD")) as RenderingServer.EnvironmentSSAOQuality, true, 0.5, 2, 50.0, 300.0)
	# NUBES_PASOS=<n>: pasos de marcha de las nubes volumetricas (48 de serie).
	if OS.get_environment("NUBES_PASOS") != "":
		for nc in _main.find_children("Clouds", "MeshInstance3D", true, false):
			var mc = (nc as MeshInstance3D).material_override
			if mc is ShaderMaterial:
				(mc as ShaderMaterial).set_shader_parameter("steps", int(OS.get_environment("NUBES_PASOS")))
	# SOMBRA_DIST=<m>: alcance de las sombras del sol (400 de serie).
	if OS.get_environment("SOMBRA_DIST") != "":
		for l in _main.find_children("*", "DirectionalLight3D", true, false):
			(l as DirectionalLight3D).directional_shadow_max_distance = float(OS.get_environment("SOMBRA_DIST"))
	if OS.get_environment("MSAA") != "":
		get_root().msaa_3d = int(OS.get_environment("MSAA")) as Viewport.MSAA
	# ESCALA fija la escala: avisa a la resolucion dinamica (ESCALA_FIJA) para que no la mueva.
	if OS.get_environment("ESCALA") != "":
		get_root().scaling_3d_scale = float(OS.get_environment("ESCALA"))
		get_root().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	print("  ventana ", get_root().size, "  msaa ", get_root().msaa_3d, "  escala 3d ", get_root().scaling_3d_scale)
	# LISTA=1: nombres de lo que se dibuja bajo el planeta (para OCULTA).
	if OS.get_environment("LISTA") == "1":
		var vistos := {}
		for g in planeta.find_children("*", "GeometryInstance3D", true, false):
			if (g as GeometryInstance3D).is_visible_in_tree():
				var clave := String(g.name).rstrip("0123456789_") + " (" + g.get_class() + ") en " + String(g.get_parent().name)
				vistos[clave] = int(vistos.get(clave, 0)) + 1
		for k in vistos:
			print("  DIBUJA ", k, " x", vistos[k])
	# PARA=<ruta>,<ruta>: congela esas ramas (process_mode DISABLED), para buscar
	# que script da los tirones. RAMAS=1 lista las ramas de Main.
	if OS.get_environment("RAMAS") == "1":
		for c in _main.get_children():
			print("  RAMA ", c.name, " (", c.get_class(), ") hijos ", c.get_child_count())
		for c in nave.get_children():
			print("  RAMA nave/", c.name, " (", c.get_class(), ")")
	# Entidades de ShipsContainer: LISTA_NAVES=1 las enumera; PARA_NAVE=<i> congela la i.
	var sc := _main.get_node_or_null("ShipsContainer")
	if sc != null:
		var ii := 0
		for e in sc.get_children():
			if OS.get_environment("LISTA_NAVES") == "1":
				print("  ENTIDAD %d %s tipo %s hijos %d" % [ii, e.name, str(e.get("entity_type")), e.get_child_count()])
			if OS.get_environment("PARA_NAVE") == str(ii):
				e.process_mode = Node.PROCESS_MODE_DISABLED
				print("  congelada entidad ", ii, " ", e.name, " ", e.get("entity_type"))
			ii += 1
	for ruta in OS.get_environment("PARA").split(",", false):
		var nodo := _main.get_node_or_null(ruta)
		if nodo == null:
			for x in _main.find_children(ruta, "", true, false):
				x.process_mode = Node.PROCESS_MODE_DISABLED
				print("  congelado ", x.get_path())
		else:
			nodo.process_mode = Node.PROCESS_MODE_DISABLED
			print("  congelado ", nodo.get_path())
	if OS.get_environment("SIN_FISICA") == "1":
		PhysicsServer3D.set_active(false)
	# NAVE=1: mide primero la vista de DENTRO (la camara del juego: el piloto en la
	# nave) y luego una de FUERA mirando la nave a 20 m; y termina (para comparar
	# SIN_TEXTURAS_NAVE=1 con y sin).
	if OS.get_environment("NAVE") == "1":
		var vp0 := get_root().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp0, true)
		var cam_juego := get_root().get_viewport().get_camera_3d()
		print("  camara del juego: ", cam_juego.get_path() if cam_juego else "ninguna")
		await _fotogramas(120)
		var we_n := _main.get_node_or_null("WorldEnvironment") as WorldEnvironment
		print("  SSAO sentado: ", we_n.environment.ssao_enabled if we_n else "?", "  hangar ", _main.get("current_hangar_node"))
		var r_in := await _mide_vista(vp0, 300)
		_linea("NAVE dentro: " + r_in)
		r_in += "  escala %.2f" % get_root().scaling_3d_scale
		print("  NAVE dentro: ", r_in)
		if _dir != "":
			get_root().get_texture().get_image().save_png(_dir.path_join("nave_dentro.png"))
		var cf := Camera3D.new()
		cf.fov = 70.0
		cf.far = 150000.0
		_main.add_child(cf)
		cf.make_current()
		var np := nave.global_position
		var arriba_n := (np - P).normalized()
		var lado_n := arriba_n.cross(Vector3.UP if absf(arriba_n.y) < 0.9 else Vector3.RIGHT).normalized()
		cf.look_at_from_position(np + lado_n * 18.0 + arriba_n * 8.0, np, arriba_n)
		await _fotogramas(120)
		var r_out := await _mide_vista(vp0, 300)
		_linea("NAVE fuera: " + r_out)
		r_out += "  escala %.2f" % get_root().scaling_3d_scale
		print("  NAVE fuera: ", r_out)
		if _dir != "":
			get_root().get_texture().get_image().save_png(_dir.path_join("nave_fuera.png"))
			var fn := FileAccess.open(_dir.path_join("fps.txt"), FileAccess.WRITE)
			fn.store_string("\n".join(_txt) + "\n")
			fn.close()
		quit(0)
		return
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.5
	cam.far = 150000.0
	_main.add_child(cam)
	cam.make_current()
	var vp := get_root().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var surf: Node = planeta.planet_surface

	# PANEL_VIDEO=1: abre las opciones de video (F9) con el contador, foto, y
	# mide cada perfil en la misma vista.
	if OS.get_environment("PANEL_VIDEO") == "1":
		var pa := P + d * (PatchTerrain.surface_radius(d, R, seed_v, mar) + 100.0)
		cam.look_at_from_position(pa, pa + t * 400.0 - d * 40.0, d)
		await _fotogramas(20)
		await _espera(func(): return surf._has_patch and surf._build_task == -1, 30.0)
		var ov = _main.get_node("OpcionesVideo")
		ov._pon("contador", true)
		ov.alterna()
		await _fotogramas(60)
		get_root().get_texture().get_image().save_png(_dir.path_join("panel.png"))
		ov.alterna()
		for perfil in OS.get_environment("PERFILES").split(",") if OS.get_environment("PERFILES") != "" else ["Bajo", "Medio", "Alto", "Ultra"]:
			if perfil != "Nada":
				ov._perfil(perfil)
			print("  ", perfil, " ", ov.v)
			await _fotogramas(150)
			var r_p := await _mide_vista(vp, 180)
			_linea("PERFIL %s: %s  escala %.2f" % [perfil, r_p, get_root().scaling_3d_scale])
			get_root().get_texture().get_image().save_png(_dir.path_join("perfil_%s.png" % perfil))
		var fp := FileAccess.open(_dir.path_join("fps.txt"), FileAccess.WRITE)
		fp.store_string("
".join(_txt) + "
")
		fp.close()
		quit(0)
		return

	# NUBE=1: la camara DENTRO de la losa de nubes (a media altura), 4 fotos
	# alrededor con sus fps, y termina.
	if OS.get_environment("NUBE") == "1":
		var hn: float = planeta.nubes_base() + _env("NUBE_DH", 0.5 * (planeta.nubes_techo() - planeta.nubes_base()))
		var pn := P + d * hn
		print("  nubes ", planeta.nubes_base(), " - ", planeta.nubes_techo(), "  R ", R)
		for k in range(4):
			var dk := t * cos(k * PI * 0.5) + b * sin(k * PI * 0.5)
			cam.look_at_from_position(pn, pn + dk * 400.0 - d * _env("NUBE_BAJA", 60.0), d)
			await _fotogramas(60)
			var r_n := await _mide_vista(vp, 120)
			_linea("NUBE %d: %s  escala %.2f" % [k, r_n, get_root().scaling_3d_scale])
			get_root().get_texture().get_image().save_png(_dir.path_join("nube_%d.png" % k))
		var fn := FileAccess.open(_dir.path_join("fps.txt"), FileAccess.WRITE)
		fn.store_string("
".join(_txt) + "
")
		fn.close()
		quit(0)
		return

	# ATLAS=1: guarda el atlas de arboles lejanos y una foto mirando al bosque, y termina.
	if OS.get_environment("ATLAS") == "1":
		var pa := P + d * (PatchTerrain.surface_radius(d, R, seed_v, mar) + _env("ALTO_Q", 170.0))
		cam.look_at_from_position(pa, pa + t * 400.0 - d * 120.0, d)
		await _fotogramas(20)
		await _espera(func(): return surf._has_patch and surf._build_task == -1, 30.0)
		await _fotogramas(300)
		var imp = surf._impostores
		if imp != null and imp.atlas_color != null:
			var at: Image = imp.atlas_color.duplicate()
			at.clear_mipmaps()
			at.save_png(_dir.path_join("atlas.png"))
		print("  impostores: ", imp, " escala ", get_root().scaling_3d_scale)
		get_root().get_texture().get_image().save_png(_dir.path_join("bosque.png"))
		for k in range(4):
			var dk := t * cos(k * PI * 0.5) + b * sin(k * PI * 0.5)
			cam.look_at_from_position(pa, pa + dk * 400.0 - d * 250.0, d)
			await _fotogramas(90)
			get_root().get_texture().get_image().save_png(_dir.path_join("bosque_%d.png" % k))
		# Hacia el bosque de bosque_1, desde mas cerca y mas bajo.
		var dist := [400.0, 900.0, 1500.0]
		for j in range(dist.size()):
			var dj := (d + b * (float(dist[j]) / R)).normalized()
			var pj := P + dj * (PatchTerrain.surface_radius(dj, R, seed_v, mar) + 60.0)
			cam.look_at_from_position(pj, pj + (b + t * 0.25).normalized() * 500.0 - dj * 60.0, dj)
			await _fotogramas(30)
			await _espera(func(): return surf._has_patch and surf._build_task == -1, 30.0)
			await _fotogramas(150)
			get_root().get_texture().get_image().save_png(_dir.path_join("cerca_%d.png" % j))
		quit(0)
		return

	# --- QUIETO ---
	var alto_q := _env("ALTO_Q", 100.0)
	var pos := P + d * (PatchTerrain.surface_radius(d, R, seed_v, mar) + alto_q)
	# RAPIDO=1: una sola direccion y sin vuelo (para repartir el coste).
	var rapido := OS.get_environment("RAPIDO") == "1"
	for k in range(0 if OS.get_environment("SOLO_VUELO") == "1" else (1 if rapido else 4)):
		var a := k * PI * 0.5
		var dir := t * cos(a) + b * sin(a)
		cam.look_at_from_position(pos, pos + dir * 400.0 - d * 40.0, d)
		await _fotogramas(20)
		await _espera(func(): return surf._has_patch and surf._build_task == -1, 30.0)
		await _fotogramas(120)
		var ft := []
		var cpu := []
		var gpu := []
		var t0 := Time.get_ticks_usec()
		for i in range(240):
			await process_frame
			var t1 := Time.get_ticks_usec()
			ft.append((t1 - t0) / 1000.0)
			t0 = t1
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		var we0 := _main.get_node_or_null("WorldEnvironment") as WorldEnvironment
		var metro0 := get_root().get_tree().get_first_node_in_group("metro_ciudad")
		print("  SSAO ", we0.environment.ssao_enabled if we0 else "?", "  hangar ", _main.get("current_hangar_node"), "  metro ", (metro0.lugar_piloto() if metro0 and metro0.has_method("lugar_piloto") else "-"), "  camara ", get_root().get_viewport().get_camera_3d().get_path())
		var l := "QUIETO %3d°  fotograma media %5.2f ms (%3.0f fps)  p95 %5.2f  peor %6.2f  | render CPU %5.2f  GPU %5.2f" % [
			k * 90, _media(ft), 1000.0 / _media(ft), _pct(ft, 0.95), _pct(ft, 1.0), _media(cpu), _media(gpu)]
		l += "  escala %.2f" % get_root().scaling_3d_scale
		print("  ", l)
		_linea(l)
		if _dir != "":
			get_root().get_texture().get_image().save_png(_dir.path_join("q_%03d.png" % (k * 90)))

	if rapido:
		quit(0)
		return
	# CRONO_NODOS=1: a estos nodos de la nave se les quita el _process y lo llama
	# el banco cronometrado (ms por fotograma de cada uno).
	var cron_nodos := []
	var cron_ms := {}
	if OS.get_environment("CRONO_ENTIDADES") == "1":
		for c in _main.get_node("ShipsContainer").get_children():
			if c.has_method("_process") and c.is_processing():
				c.set_process(false)
				cron_nodos.append(c)
				cron_ms[String(c.name) + " " + str(c.get("entity_type"))] = 0.0
	if OS.get_environment("CRONO_NODOS") == "1":
		for c in nave.get_children():
			if c.has_method("_process") and c.is_processing():
				c.set_process(false)
				cron_nodos.append(c)
				cron_ms[String(c.name)] = 0.0
	var PFC = load("res://scripts/PilotFPSController.gd")
	PFC.cronometro = true
	PFC.crono = {"total": 0, "slide": 0, "n": 0}
	# --- VUELO ---
	# Marcas: inicio y fin de los _process de todos los nodos, y el dibujado.
	var m0 := Marca.new()
	m0.clave = "p0"; m0.dic = _marcas; m0.process_priority = -1000000
	get_root().add_child(m0)
	var m1 := Marca.new()
	m1.clave = "p1"; m1.dic = _marcas; m1.process_priority = 1000000
	get_root().add_child(m1)
	RenderingServer.frame_pre_draw.connect(func(): _marcas["d0"] = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func(): _marcas["d1"] = Time.get_ticks_usec())
	var fases := []
	var t_planeta := []
	var t_fauna := []
	var vel := _env("VEL", 150.0)
	var alto_v := _env("ALTO_V", 40.0)
	var dur := _env("VUELO_S", 20.0)
	var rumbo := t
	var n := d
	var ft2 := []
	var tirones := []
	var gpu2 := []
	var rehechos := 0
	var tarea_prev: int = surf._build_task
	var reloj := 0.0
	var t0v := Time.get_ticks_usec()
	var alt_suave := alto_v
	while reloj < dur:
		await process_frame
		var t1 := Time.get_ticks_usec()
		var dt := (t1 - t0v) / 1000000.0
		t0v = t1
		reloj += dt
		ft2.append(dt * 1000.0)
		for c in cron_nodos:
			if is_instance_valid(c):
				var tc := Time.get_ticks_usec()
				c._process(dt)
				var kc := String(c.name)
				if not cron_ms.has(kc):
					kc += " " + str(c.get("entity_type"))
				cron_ms[kc] += (Time.get_ticks_usec() - tc) / 1000.0
		var pu2: Dictionary = surf.perfil_ultimo
		if pu2.has("total"):
			t_planeta.append(float(pu2["total"]))
			t_fauna.append(float(pu2.get("fauna", 0.0)))
		if _marcas.has("d1"):
			fases.append([dt * 1000.0, (int(_marcas["p1"]) - int(_marcas["p0"])) / 1000.0, (int(_marcas["d1"]) - int(_marcas["d0"])) / 1000.0])
		if dt * 1000.0 > 40.0:
			var pu: Dictionary = surf.perfil_ultimo
			var partes := []
			var suma := 0.0
			for sec in pu:
				suma += float(pu[sec])
				if float(pu[sec]) > 2.0:
					partes.append("%s %.1f" % [sec, float(pu[sec])])
			tirones.append("%.0f ms: planeta %.1f [%s]  GPU %.1f" % [dt * 1000.0, suma, ", ".join(partes),
				RenderingServer.viewport_get_measured_render_time_gpu(vp)])
		surf.perfil_ultimo = {}
		gpu2.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		if surf._build_task != tarea_prev and surf._build_task != -1:
			rehechos += 1
		tarea_prev = surf._build_task
		# Avance por la superficie (rumbo fijo, transporte paralelo).
		n = (n + rumbo * (vel * minf(dt, 0.1) / R)).normalized()
		rumbo = (rumbo - n * rumbo.dot(n)).normalized()
		var suelo := PatchTerrain.surface_radius(n, R, seed_v, mar)
		var p := P + n * (suelo + alto_v)
		cam.look_at_from_position(p, p + rumbo * 300.0 - n * 30.0, n)
	var tir33 := 0
	var tir50 := 0
	for x in ft2:
		if float(x) > 33.3:
			tir33 += 1
		if float(x) > 50.0:
			tir50 += 1
	var lv := "VUELO %3.0f m/s a %3.0f m: %d fotogramas, media %5.2f ms (%3.0f fps)  p99 %6.2f  peor %6.2f  >33 ms: %d  >50 ms: %d  GPU %5.2f  parches rehechos %d" % [
		vel, alto_v, ft2.size(), _media(ft2), 1000.0 / _media(ft2), _pct(ft2, 0.99), _pct(ft2, 1.0), tir33, tir50, _media(gpu2), rehechos]
	lv += "  escala final %.2f" % get_root().scaling_3d_scale
	print("  ", lv)
	_linea(lv)
	if OS.get_environment("SECUENCIA") == "1":
		var sq := PackedStringArray()
		for i in range(100, mini(220, ft2.size())):
			sq.append("%.0f/%.0f" % [float(ft2[i]), float(gpu2[i])])
		print("  SECUENCIA ", " ".join(sq))
	var np := []
	var nd := []
	var resto := []
	for f in fases:
		if float(f[0]) < 30.0:
			np.append(f[1]); nd.append(f[2]); resto.append(float(f[0]) - float(f[1]) - float(f[2]))
	if not np.is_empty():
		print("  FASES normales (mediana): _process %.1f  dibujo %.1f  resto %.1f" % [_pct(np, 0.5), _pct(nd, 0.5), _pct(resto, 0.5)])
	if not t_planeta.is_empty():
		print("  PLANETA por fotograma: superficie mediana %.2f  p95 %.2f | fauna mediana %.2f  p95 %.2f" % [_pct(t_planeta, 0.5), _pct(t_planeta, 0.95), _pct(t_fauna, 0.5), _pct(t_fauna, 0.95)])
	var cr: Dictionary = PFC.crono
	if int(cr["n"]) > 0:
		print("  PILOTO fisica por paso: total %.2f ms  move_and_slide %.2f ms  (%d pasos)" % [float(cr["total"]) / cr["n"] / 1000.0, float(cr["slide"]) / cr["n"] / 1000.0, cr["n"]])
	if not cron_ms.is_empty():
		var claves := cron_ms.keys()
		claves.sort_custom(func(x, y): return cron_ms[x] > cron_ms[y])
		for k in claves:
			print("  NODO %-22s %.3f ms/fotograma" % [k, cron_ms[k] / maxf(1.0, float(ft2.size()))])
	var n_t := 0
	for f in fases:
		if float(f[0]) > 40.0 and n_t < 25:
			n_t += 1
			print("  FASES fotograma %.0f ms: _process %.1f  dibujo %.1f  resto %.1f" % [f[0], f[1], f[2], float(f[0]) - float(f[1]) - float(f[2])])
	for x in tirones.slice(0, 40):
		print("  TIRON ", x)
		_linea("TIRON " + str(x))
	if _dir != "":
		var f := FileAccess.open(_dir.path_join("fps.txt"), FileAccess.WRITE)
		f.store_string("\n".join(_txt) + "\n")
		f.close()
	quit(0)
