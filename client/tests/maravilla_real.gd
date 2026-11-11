extends SceneTree

# LAS MARAVILLAS EN EL JUEGO DE VERDAD (server/maravillas.js, MaravillasPlaneta.gd)
#
#     NAVES_ADMINS=PilotoCarga MARAVILLA=arco SCRIPT=maravilla_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#     (MARAVILLA=cristales: la geoda)
#
# Entra a 7 km de la maravilla, abre el modo foto (admin) y:
#   1. espera a que se cargue y se adapte al relieve en otro hilo y se monte (tiempo y peor fotograma);
#   2. con el sol a media mañana detras de la camara: fotos a 6 km, 2,5 km, media distancia (la de las
#      hojas de Blender), cerca y a ras de suelo junto al pie (con la colision ya puesta);
#   3. la luz que mas le favorece: atardecer rasante (arco), noche (geoda: brillo y luces) o la erupcion
#      (geiser: se fuerza el ciclo para no esperarla; de cerca y a 6 km);
#   4. una vuelta alrededor (FOTOS/video/*.jpg; VIDEO=0 la quita);
#   5. fps a 900 m con ella y sin ella.

const PT := preload("res://scripts/PlanetTerrain.gd")
const ESCENARIO := preload("res://scripts/DirectorEscenario.gd")
const GEISER := preload("res://scripts/GeiserMaravilla.gd")

var _main: Node
var _foto: Node
var _mv: Node
var _cont: Node3D
var _planeta: Node3D
var _esc: Node
var _m: Dictionary = {}
var _dir := ""
var _fallos := 0
var _R := 1.0
var _n := Vector3.UP
var _ex := Vector3.RIGHT
var _ez := Vector3.BACK
var _base := Vector3.ZERO
var _alto := 100.0
var _radio := 200.0
var _nubes := -1.0      # cobertura de nubes forzada (-1: la del planeta)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_dir = OS.get_environment("FOTOS")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("res://../_capturas_director/maravillas")
	DirAccess.make_dir_recursive_absolute(_dir)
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
	_planeta = _foto.planeta_cercano(nave.global_position)
	_mv = _planeta.find_child("Maravillas", true, false) if _planeta else null
	_comprueba("hay MaravillasPlaneta en el planeta", _mv != null)
	if _mv == null:
		quit(1)
		return
	_cont = _mv.get_parent()
	var id := OS.get_environment("MARAVILLA_ID")
	for m in _mv.lista:
		if str(m.get("id", "")) == id:
			_m = m
	_comprueba("llega la maravilla %s en los datos del planeta (%d en total)" % [id, _mv.lista.size()], not _m.is_empty())
	if _m.is_empty():
		quit(1)
		return
	print("  %s: %s, x%.2f, %d m de alto, %d m de radio" % [_m.get("nombre"), _m.get("modelo"), float(_m.get("escala")),
		int(_m.get("alto")), int(_m.get("radio"))])
	# 1. carga en otro hilo
	var t1 := Time.get_ticks_msec()
	var peor := 0.0
	var antes := Time.get_ticks_usec()
	while not _mv.montadas().has(id) and Time.get_ticks_msec() - t1 < 60000:
		await process_frame
		var ahora := Time.get_ticks_usec()
		peor = maxf(peor, (ahora - antes) / 1000.0)
		antes = ahora
	_comprueba("se carga y se monta en %.1f s (peor fotograma %.0f ms)" % [(Time.get_ticks_msec() - t1) / 1000.0, peor],
		_mv.montadas().has(id))
	if not _mv.montadas().has(id):
		quit(1)
		return
	var ms_hilo: float = _mv.ms_hilo_principal
	_comprueba("el montaje para el juego %.1f ms como mucho (lo demas, en otro hilo)" % ms_hilo, ms_hilo < 30.0)
	print("  pasos del montaje: " + ", ".join(PackedStringArray(_mv.ms_pasos)))
	_n = Vector3(float(_m["nx"]), float(_m["ny"]), float(_m["nz"])).normalized()
	_ex = Vector3(float(_m["ex"][0]), float(_m["ex"][1]), float(_m["ex"][2]))
	_ez = Vector3(float(_m["ez"][0]), float(_m["ez"][1]), float(_m["ez"][2]))
	_R = float(_mv.planet_radius)
	_base = _n * (float(_m["r0"]) + float(_m["y"]))
	_alto = float(_m["alto"])
	_radio = float(_m["radio"])
	_esc = ESCENARIO.new()
	_main.add_child(_esc)
	_esc.setup(_main, _foto)
	_foto._entra()
	await _espera(1.0)
	_foto.interfaz_visible(false)
	var tipo := str(_m.get("tipo", ""))
	if tipo == "geiser":
		# El vapor blanco contra un cielo cubierto blanco no se lee: cielo casi despejado para las fotos.
		_nubes = 0.15
	# 2. de dia, con el sol detras de la camara (rumbo de la camara + 35 grados)
	# De frente al vano (el +Z del modelo girado), algo de tres cuartos.
	var giro := float(_m.get("giro", 0.0))
	var az := atan2(cos(giro), sin(giro)) + 0.35
	_sol(az + 0.6, 32.0)
	var grande := maxf(_radio, _alto)
	# De lejos, por el rumbo con menos relieve delante (que no la tape una loma).
	var az_lejos := az
	var menos := INF
	for da in [0.0, 0.7, -0.7, 1.4, -1.4]:
		var tapa := _tapa(az + da, 6000.0)
		if tapa < menos:
			menos = tapa
			az_lejos = az + da
	_camara(az_lejos, 6000.0, maxf(500.0, menos + 250.0), 30.0)
	await _espera(5.0)
	await _shot("1_lejos_6km")
	for t in [[2500.0, 380.0, 40.0, "2_aire_2km"],
			[grande * 1.5, _alto * 0.35, 50.0, "3_media"],
			[_radio * 1.2 if tipo == "volcan" else maxf(_radio * 0.75, _alto * 0.9), 10.0, 60.0, "4_cerca"]]:
		_camara(az, float(t[0]), float(t[1]), float(t[2]))
		await _espera(5.0 if float(t[0]) > 3000.0 else 4.0)
		await _shot(str(t[3]))
	# a ras de suelo junto al pie, mirando arriba
	# (El volcan, con laderas de kilometro: al pie de verdad, no dentro de la ladera.)
	_camara(az + 0.25, _radio * (1.12 if tipo == "volcan" else 0.95) + 15.0, 1.8, 75.0, 0.62)
	await _espera(4.0)
	await _shot("5_suelo")
	var e: Dictionary = _mv._montadas.get(id, {})
	_comprueba("de cerca lleva colision", e.get("colision") != null)
	# 3. la luz que mas le favorece
	if tipo == "volcan":
		# De noche: la lava viva, el lago y las luces que encienden el humo. Por el lado de la colada viva
		# (la luz mas alejada del centro es la de su frente).
		var az_n := az + 0.9
		var lejos_l := 0.0
		for l in _m.get("luces", []):
			var p := Basis(Vector3.UP, float(_m.get("giro", 0.0))) * Vector3(float(l[0]), 0.0, float(l[2]))
			if p.length() > lejos_l:
				lejos_l = p.length()
				az_n = atan2(p.z, p.x)
		_sol(az + 0.6, -22.0)
		_camara(az_n, _radio * 2.0, _alto * 1.1, 50.0)
		await _espera(4.0)
		await _shot("6_noche")
		_camara(az_n + 0.35, _radio * 1.3, 8.0, 65.0, 0.5)
		await _espera(3.0)
		await _shot("7_noche_suelo")
		var encendidas := 0
		for l in e.get("luces", []):
			if (l as Light3D).visible:
				encendidas += 1
		_comprueba("de noche la lava enciende %d luces" % encendidas, encendidas > 0)
	elif tipo == "cristales":
		_sol(az + 0.6, -22.0)
		_camara(az + 0.9, 700.0, 80.0, 55.0)
		await _espera(4.0)
		await _shot("6_noche")
		_camara(az + 0.3, _radio * 1.3 + 60.0, 6.0, 65.0, 0.45)
		await _espera(3.0)
		await _shot("7_noche_suelo")
		var encendidas := 0
		for l in e.get("luces", []):
			if (l as Light3D).visible:
				encendidas += 1
		_comprueba("de noche brilla: %d luces encendidas" % encendidas, encendidas > 0)
	elif tipo == "geiser":
		var ch := float(_m.get("chorro", 150.0)) * float(_m.get("escala", 1.0))
		_sol(az + 0.9, 16.0)
		var gz: Node = e.get("geiser")
		if gz:
			gz.forzar_desde = Time.get_unix_time_from_system() - 1.0
		_camara(az + 0.4, ch * 2.4, 30.0, 50.0, ch * 0.45 / _alto)
		await _espera(14.0)
		_comprueba("el geiser esta en erupcion (fuerza %.2f)" % (float(gz.fuerza) if gz else -1.0), gz != null and bool(gz.activa))
		if gz:
			for gp in gz.get_children():
				if gp is GPUParticles3D:
					print("  particulas %s: emite %s, %d, ratio %.2f, caja %s, vista %s" % [gp.name, gp.emitting, gp.amount,
						gp.amount_ratio, gp.capture_aabb(), gp.is_visible_in_tree()])
		await _shot("6_erupcion")
		# De lejos (3 km: en una luna pequeña, a 6 km queda bajo el horizonte).
		_camara(az + 0.4, 3000.0, maxf(200.0, _tapa(az + 0.4, 3000.0) + 120.0), 35.0, ch * 0.4 / _alto)
		await _espera(4.0)
		await _shot("7_erupcion_3km")
	else:
		_sol(az + 0.7, 7.0)
		_camara(az, 700.0, 60.0, 50.0)
		await _espera(4.0)
		await _shot("6_atardecer")
		_camara(az + 1.5, 700.0, 60.0, 50.0)
		await _espera(3.0)
		await _shot("7_atardecer_lado")
	# 4. la vuelta (de dia)
	_sol(az + 0.6, 30.0)
	if OS.get_environment("VIDEO") != "0":
		if tipo == "geiser":
			# La vuelta, en plena erupcion.
			(e.get("geiser") as Node).set("forzar_desde", Time.get_unix_time_from_system() - 1.0)
			await _espera(12.0)
		var dir_v := _dir + "/video"
		DirAccess.make_dir_recursive_absolute(dir_v)
		for f in 90:
			var a := az + TAU * f / 90.0
			_camara(a, maxf(_radio, _alto) * 2.4 + 200.0, _alto * 0.45, 50.0)
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var img := get_root().get_texture().get_image()
			img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
			img.save_jpg("%s/f%04d.jpg" % [dir_v, f], 0.88)
	# 5. fps a 900 m (el geiser, en plena erupcion: las particulas son lo que cuesta)
	if tipo == "geiser":
		(e.get("geiser") as Node).set("forzar_desde", Time.get_unix_time_from_system() - 8.0)
	_camara(az, 900.0, 110.0, 55.0)
	await _espera(3.0)
	var con := await _fps(4.0)
	_mv.visible = false
	await _espera(1.0)
	var sin := await _fps(4.0)
	_mv.visible = true
	print("  fps a 900 m: con la maravilla %.1f, sin ella %.1f" % [con, sin])
	_comprueba("la maravilla cuesta poco (menos de un 6 %% de fps)", con >= sin * 0.94)
	_esc.restaura()
	print("FALLOS: %d" % _fallos)
	print("RESULTADO: " + ("OK" if _fallos == 0 else "MAL"))
	quit(0 if _fallos == 0 else 1)


## Lo que mas sube el relieve entre la camara (a `lejos` m por el rumbo `a`) y la maravilla, sobre el
## suelo de la camara: a esa altura (mas un margen) se la ve por encima de las lomas.
func _tapa(a: float, lejos: float) -> float:
	var h := _ex * cos(a) + _ez * sin(a)
	var dc := (_n + h * (lejos / _R)).normalized()
	var s0 := _suelo(dc)
	var peor := 0.0
	for i in range(1, 24):
		var f := float(i) / 24.0
		var d := (_n + h * (lejos * (1.0 - f) / _R)).normalized()
		# Lo que sube de mas, visto desde la camara (la linea baja hacia la base): cuanto habria que subir.
		peor = maxf(peor, (_suelo(d) - s0) / maxf(1.0 - f, 0.05) * 0.5)
	return peor


func _suelo(d: Vector3) -> float:
	var s: Node = _cont.get_node_or_null("PlanetSurface")
	return PT.surface_radius(d, _R, float(s.get("terrain_seed")) if s else 0.0, float(s.get("sea_level")) if s else 0.0)


## Camara a `lejos` m de la maravilla por el rumbo `a` (radianes, desde ex hacia ez), a `alto` m del
## suelo, mirando a una altura `mira` (fraccion de la suya) de su centro.
func _camara(a: float, lejos: float, alto: float, fov: float, mira: float = 0.4) -> void:
	var h := _ex * cos(a) + _ez * sin(a)
	var dc := (_n + h * (lejos / _R)).normalized()
	var pos := _cont.to_global(dc * (_suelo(dc) + alto))
	var obj := _cont.to_global(_base + _n * _alto * mira)
	var arriba := (_cont.global_basis * dc).normalized()
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(obj, arriba), fov, {})
	_foto.toma_mando_desde_camara()


## El sol a `altura` grados viniendo del rumbo `a` (como en _camara) visto desde la maravilla.
func _sol(a: float, altura: float) -> void:
	var p := _planeta
	var up_w := (_cont.global_basis * _n).normalized()
	var h_w := (_cont.global_basis * (_ex * cos(a) + _ez * sin(a))).normalized()
	var eje := p.global_basis.y
	var norte := (eje - up_w * eje.dot(up_w))
	if norte.length() < 1e-3:
		norte = up_w.cross(Vector3.RIGHT if absf(up_w.x) < 0.9 else Vector3.FORWARD)
	norte = norte.normalized()
	var este := norte.cross(up_w).normalized()
	var rumbo := rad_to_deg(atan2(h_w.dot(este), h_w.dot(norte)))
	var ref_g := _cont.to_global(_base)
	var ref := p.global_basis.orthonormalized().inverse() * (ref_g - p.global_position)
	var pid := ""
	for k in _main.active_ships:
		if _main.active_ships[k] == p:
			pid = str(k)
	_esc.aplica({"sol": {"activo": true, "ancla": "planeta:" + pid, "ref": [ref.x, ref.y, ref.z],
		"altura": altura, "rumbo": rumbo}, "nubes": _nubes}, true)


func _fps(s: float) -> float:
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < int(s * 1e6):
		await process_frame
		n += 1
	return n / s
