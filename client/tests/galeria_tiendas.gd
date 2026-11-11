extends SceneTree

# LOS LOCALES DE LA GALERIA COMERCIAL DEL SUBTE
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client -s res://tests/galeria_tiendas.gd
#     FOTOS=<dir> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path client -s res://tests/galeria_tiendas.gd
#
# Monta el hangar y su subte (bajo una base zurda, como en una ciudad) y comprueba lo que promete
# GaleriaTiendas.gd: que TODO el catalogo de decoracion esta expuesto en algun local, y una sola vez; que
# cada conjunto de ropa tiene su maniqui; que nada se sale de su local ni se pisa con otra cosa; que el
# pasillo central queda libre de la puerta al mostrador; y que al acercarse se carga lo de dentro y al
# irse se suelta. Con ventana (FOTOS) saca una foto desde la puerta de cada local y mide los fps dentro.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")
const T := preload("res://scripts/GaleriaTiendas.gd")

var fallos := 0
var _cam: Camera3D
var _hangar: Node3D
var _metro: Node3D
var _tiendas: Node3D


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	create_timer(240.0).timeout.connect(func():
		print("  MAL  el banco no termino en 240 s")
		quit(1))
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.02, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.25, 0.27, 0.32)
	e.ambient_light_energy = 0.35
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	e.glow_intensity = 0.4
	var we := WorldEnvironment.new()
	we.environment = e
	mundo.add_child(we)
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	mundo.add_child(holder)
	_hangar = Hangar.new()
	holder.add_child(_hangar)
	_cam = Camera3D.new()
	_cam.fov = 75.0
	_cam.near = 0.05
	_cam.far = 2000.0
	mundo.add_child(_cam)
	_cam.current = true
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _dura(seg: float) -> void:
	await _espera(func(): return false, seg)


func _arranca() -> void:
	await process_frame
	_hangar.monta()
	_metro = Metro.new()
	_hangar.add_child(_metro)
	_metro.monta()
	await _dura(0.3)
	_tiendas = _metro.get("_tiendas")
	comprueba("el metro monta los locales", _tiendas != null)
	if _tiendas == null:
		_fin()
		return
	_datos()
	await _carga_y_descarga()
	if OS.get_environment("FOTOS") != "" and DisplayServer.get_name() != "headless":
		await _fotos(OS.get_environment("FOTOS"))
	_fin()


# ------------------------------------------------------------
#  Lo expuesto
# ------------------------------------------------------------

func _datos() -> void:
	var lista: Array = _tiendas.tiendas()
	comprueba("doce locales", lista.size() == 12, str(lista.size()))
	# Todo el catalogo de decoracion, una vez.
	var cat: Array = _tiendas._catalogo_deco()
	var vistos := {}
	var repetidos: Array = []
	for t in lista:
		for p in t["piezas"]:
			if p["modo"] == "gondola":
				continue
			if vistos.has(p["id"]):
				repetidos.append(p["id"])
			vistos[p["id"]] = t["nombre"]
	var faltan: Array = []
	for e in cat:
		if not vistos.has(str(e["id"])):
			faltan.append(str(e["id"]))
	comprueba("todo el catalogo de decoracion expuesto", faltan.is_empty() and cat.size() > 400,
		"%d piezas de %d; faltan %s" % [vistos.size(), cat.size(), str(faltan.slice(0, 8))])
	comprueba("  y cada pieza una sola vez", repetidos.is_empty(), str(repetidos.slice(0, 8)))
	# Cada conjunto de ropa en un maniqui.
	var conjuntos: Array = _tiendas._conjuntos_ropa()
	var en_maniqui := {}
	for t in lista:
		for m in t["maniquies"]:
			en_maniqui[m["conjunto"]] = true
	comprueba("un maniqui por conjunto de ropa", en_maniqui.size() == conjuntos.size() and conjuntos.size() > 60,
		"%d de %d" % [en_maniqui.size(), conjuntos.size()])
	# Nada fuera de su local, nada encima de otra cosa, el pasillo libre.
	var fuera: Array = []
	var pisados: Array = []
	var en_pasillo: Array = []
	for t in lista:
		var D: float = t["fondo"]
		var cajas: Array = []
		for p in t["piezas"]:
			if not (p["modo"] in ["suelo", "gondola"]):
				continue
			var c: Vector3 = p["pos"]
			var h: Vector2 = p["huella"] if p["modo"] == "suelo" else Vector2(T.GONDOLA_ANCHO, T.GONDOLA_FONDO)
			var r := Rect2(c.x - h.x * 0.5, c.z - h.y * 0.5, h.x, h.y)
			cajas.append([r, str(p.get("id", "gondola"))])
		for m in t["maniquies"]:
			var c: Vector3 = m["pos"]
			cajas.append([Rect2(c.x - 0.3, c.z - 0.3, 0.6, 0.6), str(m["conjunto"])])
		for i in cajas.size():
			var r: Rect2 = cajas[i][0]
			if r.position.x < -T.ANCHO * 0.5 or r.end.x > T.ANCHO * 0.5 or r.end.y > 0.0 or r.position.y < -(D - T.ZONA_MOSTRADOR):
				fuera.append("%s/%s" % [t["nombre"], cajas[i][1]])
			if r.position.x < T.PASILLO - 0.01 and r.end.x > -T.PASILLO + 0.01:
				en_pasillo.append("%s/%s" % [t["nombre"], cajas[i][1]])
			for j in range(i + 1, cajas.size()):
				if r.grow(-0.01).intersects(cajas[j][0]):
					pisados.append("%s: %s/%s" % [t["nombre"], cajas[i][1], cajas[j][1]])
		print("     %-26s fondo %5.1f   %3d piezas   %2d maniquies" % [t["nombre"], D, t["piezas"].size(), t["maniquies"].size()])
		comprueba("  «%s» cabe (fondo <= %.0f)" % [t["nombre"], t_max(t)], D <= t_max(t), "%.1f" % D)
	comprueba("nada se sale de su local", fuera.is_empty(), str(fuera.slice(0, 6)))
	comprueba("nada se pisa", pisados.is_empty(), str(pisados.slice(0, 6)))
	comprueba("el pasillo central, libre", en_pasillo.is_empty(), str(en_pasillo.slice(0, 6)))
	# Todo lo que se puede tocar con E tiene un sitio dentro de su local.
	var mal: Array = []
	for t in lista:
		for o in t["objetivos"]:
			var p: Vector3 = o["pos"]
			if absf(p.x) > T.ANCHO * 0.5 or p.z > 0.05 or p.z < -float(t["fondo"]) or p.y < 0.0 or p.y > T.ALTO:
				mal.append("%s/%s" % [t["nombre"], o["id"]])
	comprueba("lo que se toca con E esta dentro de su local", mal.is_empty(), str(mal.slice(0, 6)))


# ------------------------------------------------------------
#  Cargar al acercarse, soltar al irse
# ------------------------------------------------------------

func _carga_y_descarga() -> void:
	var lista: Array = _tiendas.tiendas()
	var t: Dictionary = lista[9]                       # la primera de nave
	var nodo: Node3D = t["nodo"]
	var fuera: Vector3 = nodo.basis * Vector3(0.0, 0.0, 1.0)
	_tiendas.foco = nodo.position + fuera * 12.0
	await _dura(0.3)
	comprueba("de lejos, el local esta cerrado y sin cargar", t["contenido"] == null and float(t["puerta"]) == 0.0)
	_tiendas.foco = nodo.position + fuera * 3.0
	var ok := await _espera(func(): return _tiendas.cargada(t), 60.0)
	comprueba("a unos pasos de la puerta se carga el local", ok, t["nombre"])
	comprueba("  pero la puerta sigue cerrada", float(t["puerta"]) == 0.0)
	var piezas := 0
	if t["contenido"] != null:
		for n in (t["contenido"] as Node3D).get_children():
			if n.has_meta("deco_id"):
				piezas += 1
	var esperadas := 0
	for p in t["piezas"]:
		if p["modo"] != "gondola":
			esperadas += 1
	comprueba("  con todas sus piezas", piezas == esperadas, "%d de %d" % [piezas, esperadas])
	comprueba("  y su vendedor", t["vendedor"] != null)
	var lejos := 0
	for otra in lista:
		if otra["contenido"] != null and _tiendas.distancia_puerta(otra, _tiendas.foco) > T.CARGA:
			lejos += 1
	comprueba("  y solo ese", lejos == 0)
	_tiendas.foco = nodo.position + fuera * 1.2
	ok = await _espera(func(): return float(t["puerta"]) >= 1.0, 3.0)
	comprueba("al llegar a la puerta, se abre", ok)
	comprueba("  y deja pasar", t["bloque"] != null and (t["bloque"] as CollisionObject3D).collision_layer == 0)
	_tiendas.foco = Vector3(0.0, 0.0, -200.0)
	ok = await _espera(func(): return float(t["puerta"]) <= 0.0, 3.0)
	comprueba("al irse se cierra", ok and (t["bloque"] as CollisionObject3D).collision_layer != 0)
	await _dura(0.2)
	var cargadas := 0
	for otra in lista:
		if otra["contenido"] != null:
			cargadas += 1
	comprueba("al irse se suelta", cargadas == 0, str(cargadas))


# ------------------------------------------------------------
#  Fotos
# ------------------------------------------------------------

func _fotos(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var gal: Node3D = _tiendas.get_parent()
	# La galeria, con las fachadas nuevas.
	_mira(gal, Vector3(0.0, 1.8, 12.0), Vector3(0.0, 3.0, 36.0))
	await _dura(0.5)
	await _foto(dir, "00_galeria_fondo")
	_mira(gal, Vector3(10.0, 1.8, 23.0), Vector3(-26.0, 3.0, 23.0))
	await _dura(0.3)
	await _foto(dir, "00_galeria_izquierda")
	_mira(gal, Vector3(-3.0, 1.7, 10.5), Vector3(2.0, 6.0, 23.0))
	await _dura(0.3)
	await _foto(dir, "00_galeria_holograma")
	_mira(gal, Vector3(-10.0, 1.7, 11.0), Vector3(-12.0, 1.2, 14.5))
	await _dura(0.3)
	await _foto(dir, "00_galeria_puesto")
	_mira(gal, Vector3(-4.0, 1.7, 30.0), Vector3(-4.0, 1.8, 37.0))
	await _dura(0.3)
	await _foto(dir, "00_galeria_puerta_cerrada")
	var peor := 1000.0
	var lista: Array = _tiendas.tiendas()
	for i in lista.size():
		var t: Dictionary = lista[i]
		var nodo: Node3D = t["nodo"]
		_tiendas.foco = nodo.position + nodo.basis * Vector3(0.0, 0.0, -2.0)
		await _espera(func(): return _tiendas.cargada(t), 60.0)
		await _dura(0.4)
		# Desde la puerta, mirando al fondo.
		var ojo := nodo.position + nodo.basis * Vector3(0.0, 1.7, 1.6)
		var al := nodo.position + nodo.basis * Vector3(0.0, 1.2, -float(t["fondo"]))
		_mira(gal, ojo, al)
		await _dura(0.3)
		var fps := await _mide_fps(1.0)
		peor = minf(peor, fps)
		await _foto(dir, "%02d_%s" % [i + 1, str(t["nombre"]).to_lower().replace(" ", "_").replace(":", "").replace(",", "")])
		# Y de cerca, a un lado del pasillo.
		ojo = nodo.position + nodo.basis * Vector3(0.0, 1.6, -float(t["fondo"]) * 0.45)
		al = nodo.position + nodo.basis * Vector3(-3.0, 1.0, -float(t["fondo"]) * 0.45 - 1.0)
		_mira(gal, ojo, al)
		await _dura(0.2)
		await _foto(dir, "%02d_%s_b" % [i + 1, "detalle"])
	comprueba("fps dentro de los locales (el peor; 60 es el tope de la vsync)", peor >= 55.0, "%.0f" % peor)


func _mira(gal: Node3D, ojo: Vector3, al: Vector3) -> void:
	_cam.look_at_from_position(gal.to_global(ojo), gal.to_global(al), _hangar.global_transform.basis.y)


func _mide_fps(seg: float) -> float:
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < seg * 1e6:
		await process_frame
		n += 1
	return n / ((Time.get_ticks_usec() - t0) / 1e6)


func _foto(dir: String, nombre: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func t_max(t: Dictionary) -> float:
	return float(T.FONDO_FACHADA[str(t["def"]["fachada"])])


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
