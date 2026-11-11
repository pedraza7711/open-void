extends SceneTree

# LAS MONTAÑAS QUE CAMBIAN DE ALTURA AL ACERCARSE (PlanetSurface, MORPH_S)
#
#     NAVES_ADMINS=PilotoCarga CIUDAD=1 SCRIPT=morph_terreno_real VENTANA=1 node server/tests/carga_cliente_real.js
#
# En el juego de verdad, la camara del modo foto vuela rasante y rapida (como
# en una animatica) por el rumbo con mas relieve de alrededor, dos veces por
# el mismo camino: sin la transicion suave del parche (como antes) y con ella.
# Mide los "saltos" de la imagen (fotogramas que cambian mucho mas que sus
# vecinos) y monta un video con las dos pasadas, una encima de la otra
# (arriba antes, abajo ahora), en _capturas_director/morph/.

const SALIDA := "res://../_capturas_director/morph"
const PT := preload("res://scripts/PlanetTerrain.gd")
const VEL := 380.0          # m/s
const ALTURA := 55.0        # sobre el suelo
const DURACION := 14.0      # s por pasada
const FPS_RENDER := 30.0
const PASO_PUNTOS := 200.0


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	_arranca.call_deferred()


func _espera(s: float) -> void:
	await create_timer(s).timeout


var _main: Node
var _foto: Node
var _planeta: Node3D
var _surf: Node
var _r_cam := 0.0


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
	_foto._entra()
	await _espera(1.0)
	var nave: Node3D = _main.local_ship_node
	_planeta = _foto.planeta_cercano(nave.global_position)
	_surf = _planeta.find_child("PlanetSurface", true, false) if _planeta else null
	if _surf:
		# Las cuentas, en el marco del contenedor del planeta (el del parche).
		_planeta = _surf.get_parent()
	if _surf == null:
		print("MAL no hay PlanetSurface junto a la nave")
		quit(1)
		return
	_foto.interfaz_visible(false)

	# El rumbo con mas relieve en los proximos kilometros.
	var c_nave := _planeta.to_local(nave.global_position).normalized()
	var up_ref := Vector3.UP if absf(c_nave.y) < 0.9 else Vector3.RIGHT
	# Lejos de la ciudad (sus torres taparian el relieve).
	var c_loc := _avanza(c_nave, up_ref.cross(c_nave).normalized(), 12000.0)
	var e1 := up_ref.cross(c_loc).normalized()
	var e2 := c_loc.cross(e1)
	var mejor := 0.0
	var rumbo := e1
	for k in range(12):
		var a := TAU * k / 12.0
		var f := (e1 * cos(a) + e2 * sin(a))
		var hs := []
		for s in range(1, 30):
			hs.append(_suelo(_avanza(c_loc, f, s * 200.0)))
		var med := 0.0
		for h in hs:
			med += h
		med /= hs.size()
		var var_ := 0.0
		for h in hs:
			var_ += (h - med) * (h - med)
		if var_ > mejor:
			mejor = var_
			rumbo = f
	print("  rumbo elegido: desviacion del relieve %.0f m" % sqrt(mejor / 29.0))

	var carpeta := ProjectSettings.globalize_path(SALIDA)
	DirAccess.make_dir_recursive_absolute(carpeta)
	for f in DirAccess.get_files_at(carpeta):
		DirAccess.remove_absolute(carpeta + "/" + f)
	var PS = load("res://scripts/PlanetSurface.gd")
	# 1) JUGANDO: tiempo real, sin capturar (a los fps de verdad). Se mide la altura que
	# se DIBUJA en puntos fijos del camino que va por delante: cuanto salta de un
	# fotograma a otro.
	var med := {}
	for pasada in ["antes", "ahora"]:
		_surf._sin_morph = pasada == "antes"
		_surf._encoge_lento = pasada == "ahora"
		med[pasada] = await _vuela(c_loc, rumbo, "", false)
		var m: Array = med[pasada]
		print("  jugando %s: %.0f fps; salto mayor %.1f m; saltos de mas de 3 m: %d, de mas de 10 m: %d" % [pasada, m[0], m[1], m[2], m[3]])
	print(("OK" if med["ahora"][1] < med["antes"][1] * 0.5 else "MAL"), " jugando, los saltos del relieve se reducen a menos de la mitad")
	# 2) RENDER DE ANIMATICA: paso fijo de 1/30 s y una imagen por fotograma. Antes,
	# como era (parche a destiempo y sin transicion); ahora, en modo rodaje.
	for pasada in ["antes", "ahora"]:
		_surf._sin_morph = pasada == "antes"
		_surf._encoge_lento = pasada == "ahora"
		PS.rodaje = pasada == "ahora"
		PS.reloj_rodaje = 0.0
		med["r_" + pasada] = await _vuela(c_loc, rumbo, carpeta + "/" + pasada, true)
		var m: Array = med["r_" + pasada]
		print("  render %s: salto mayor %.1f m; saltos de mas de 3 m: %d, de mas de 10 m: %d" % [pasada, m[1], m[2], m[3]])
	PS.rodaje = false
	print(("OK" if med["r_ahora"][1] < med["r_antes"][1] * 0.1 else "MAL"), " en el render el salto mayor por fotograma baja a menos de la decima parte")

	# Video: arriba antes, abajo ahora (a la mitad de tamaño).
	var n := int(DURACION * FPS_RENDER)
	var salida := []
	var cod := OS.execute("ffmpeg", ["-y", "-loglevel", "error",
		"-framerate", str(FPS_RENDER), "-i", carpeta + "/antes_%04d.png",
		"-framerate", str(FPS_RENDER), "-i", carpeta + "/ahora_%04d.png",
		"-filter_complex", "[0:v]scale=960:-2[a];[1:v]scale=960:-2[b];[a][b]vstack",
		"-frames:v", str(n), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", carpeta + "/morph_comparado.mp4"], salida, true)
	print(("OK" if cod == 0 else "MAL"), " video: ", carpeta + "/morph_comparado.mp4 ", salida)
	_foto._sale()
	quit(0)


func _avanza(d: Vector3, rumbo: Vector3, metros: float) -> Vector3:
	var a := metros / float(_surf.planet_radius)
	var f := (rumbo - d * rumbo.dot(d)).normalized()
	return (d * cos(a) + f * sin(a)).normalized()


func _suelo(d: Vector3) -> float:
	return PT.surface_radius(d, _surf.planet_radius, _surf.terrain_seed, _surf.sea_level)


# Una pasada por el camino. Con `graba`, a paso fijo de 1/FPS_RENDER s y una imagen
# por fotograma; si no, en tiempo real. Devuelve [fps, salto mayor, saltos > 3 m,
# saltos > 10 m] de la altura dibujada en puntos fijos de delante.
func _vuela(c_loc: Vector3, rumbo: Vector3, prefijo: String, graba: bool) -> Array:
	# Al principio del camino, quieto hasta que el parche de alli este hecho.
	_r_cam = 0.0
	_coloca(c_loc, rumbo, 0.0)
	await _espera(4.0)
	var PS = load("res://scripts/PlanetSurface.gd")
	var t := 0.0
	var n := 0
	var tareas := []
	var prev := {}
	var mayor := 0.0
	var de3 := 0
	var de10 := 0
	var t_ini := Time.get_ticks_msec()
	while t < DURACION:
		await RenderingServer.frame_post_draw
		if graba:
			var img := get_root().get_texture().get_image()
			var ruta := "%s_%04d.png" % [prefijo, n]
			tareas.append(WorkerThreadPool.add_task(func(): img.save_png(ruta)))
		# Puntos fijos cada PASO_PUNTOS m por el camino y a los lados, de 150 m a 7 km por delante.
		var dist := VEL * t
		var ahora := {}
		var k0 := int(ceil((dist + 150.0) / PASO_PUNTOS))
		var k1 := int(floor((dist + 7000.0) / PASO_PUNTOS))
		var lado := rumbo.cross(c_loc).normalized()
		for k in range(k0, k1 + 1):
			for l in [-1, 0, 1]:
				var d := _avanza(c_loc, rumbo, k * PASO_PUNTOS)
				if l != 0:
					d = _avanza(d, lado * l, 700.0)
				var h: float = _surf.altura_vista(d)
				if h <= 0.0:
					continue
				var clave: int = k * 3 + l
				ahora[clave] = h
				if prev.has(clave):
					var salto := absf(h - float(prev[clave]))
					mayor = maxf(mayor, salto)
					if salto > 3.0:
						de3 += 1
					if salto > 10.0:
						de10 += 1
		prev = ahora
		n += 1
		if graba:
			t = n / FPS_RENDER
			PS.reloj_rodaje = t
		else:
			t = float(Time.get_ticks_msec() - t_ini) / 1000.0
		_coloca(c_loc, rumbo, VEL * t)
	for id in tareas:
		WorkerThreadPool.wait_for_task_completion(id)
	var fps := n / maxf(float(Time.get_ticks_msec() - t_ini) / 1000.0, 0.01)
	return [fps, mayor, de3, de10]


# La camara a `dist` metros del inicio por el rumbo, ALTURA sobre lo mas alto
# del suelo de los proximos 400 m (sin chocar), mirando adelante y algo abajo.
func _coloca(c_loc: Vector3, rumbo: Vector3, dist: float) -> void:
	var d := _avanza(c_loc, rumbo, dist)
	var techo := 0.0
	for s in range(0, 5):
		techo = maxf(techo, _suelo(_avanza(c_loc, rumbo, dist + s * 100.0)))
	# Suave (si no, la camara da saltos al cambiar de cima y la imagen tambien).
	var objetivo := techo + ALTURA
	_r_cam = objetivo if _r_cam <= 0.0 else maxf(lerpf(_r_cam, objetivo, 0.06), _suelo(d) + 15.0)
	var p_loc := d * _r_cam
	var d2 := _avanza(c_loc, rumbo, dist + 10.0)
	var fwd_loc := (d2 - d).normalized()
	var pos := _planeta.to_global(p_loc)
	var arriba := (_planeta.global_basis * d).normalized()
	var fwd := (_planeta.global_basis * fwd_loc).normalized()
	var mira := pos + fwd * 100.0 - arriba * 9.0
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(mira, arriba), 70.0, {})
	# Que el mando del modo foto no la devuelva a donde estaba.
	_foto.toma_mando_desde_camara()
