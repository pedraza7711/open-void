extends SceneTree

# EL PLANETA GENERADO EN EL JUEGO REAL
#
#     GENERADO=1 SCRIPT=planeta_generado_real VENTANA=1 FOTOS=<dir> \
#         node server/tests/carga_cliente_real.js
#
# Main.tscn de verdad contra un servidor de verdad: el piloto entra en Rens
# a 200 m sobre una ciudad de Luuman V (server.js, planet_rens_2, receta
# 63353). Comprueba que el planeta que dibuja el juego es el de la receta
# -perfil cargado, paleta en la esfera y en el parche, aire derivado en el
# ambiente de la nave- y lo fotografia como lo veria un piloto: desde la
# orbita, a 2400 m, a ras de suelo y sobre la ciudad. Sin FOTOS solo
# comprueba. Las fotos van juntas en `generado.png`, para el movil.
#
# La camara es propia: el piloto arranca de pie dentro de la nave, y desde
# la cabina no se juzga un planeta. El parche de terreno sigue a la camara
# ACTIVA (ShipController._actualiza_superficie), asi que se construye donde
# se mira.

# El planeta, su centro y su sistema los dice el lanzador (carga_cliente_real.js,
# GENERADO=1: el del sistema de inicio; GENERADO=luna: su primera luna). Los
# calcula con galaxia.js: si el juego lo pone en otro sitio, esto falla.
var ID := OS.get_environment("PLANETA_ID")
var CENTRO := _vec(OS.get_environment("PLANETA_CENTRO"))
# Desde el wipe ya no hay planetas hechos a mano con los que comparar.
var _mano := false


static func _vec(t: String) -> Vector3:
	var p := t.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2])) if p.size() == 3 else Vector3.ZERO
const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

var fallos := 0
var _red: Node
var _main: Node
var _dir := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
		quit(1))
	_dir = OS.get_environment("FOTOS")
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
	_arranca.call_deferred()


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


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


static func _c(a) -> Color:
	return Color(float(a[0]), float(a[1]), float(a[2]))


static func _igual(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 1e-4 and absf(a.g - b.g) < 1e-4 and absf(a.b - b.b) < 1e-4


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	comprueba("conecta", await _espera(func(): return _red.is_connected_to_host, 20.0))
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	comprueba("entra en la nave", await _espera(func(): return _main.get("local_ship_node") != null, 25.0))
	var sistema := OS.get_environment("PLANETA_SISTEMA")
	comprueba("en " + sistema, await _espera(func(): return _red.current_system_id == sistema, 15.0), _red.current_system_id)
	var hay := await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured, 20.0)
	comprueba("el planeta generado esta en el mundo", hay)
	if not hay:
		_fin()
		return
	var planeta: Node3D = _main.active_ships[ID]
	var nave: Node3D = _main.local_ship_node
	if _mano:
		if _dir != "":
			await _fotos(planeta, nave)
		_fin()
		return

	print("--- Es el de la receta ---")
	var perfil: Dictionary = (_red.get_planet_surface_data(ID) as Dictionary).get("perfil", {})
	comprueba("el servidor manda el perfil", not perfil.is_empty(),
		"%s/%s" % [perfil.get("familia", "?"), perfil.get("variante", "?")])
	comprueba("el planeta lo ha cargado", planeta.perfil == perfil)
	comprueba("esta donde dice server.js", planeta.global_position.distance_to(CENTRO) < 1.0,
		str(planeta.global_position))
	if perfil.is_empty():
		_fin()
		return
	var llano := _c(perfil["colores"]["lowland_color"])
	comprueba("su parche pinta con la paleta del perfil", await _espera(func():
		return planeta.planet_surface != null and planeta.planet_surface._material != null \
			and _igual(planeta.planet_surface._material.get_shader_parameter("lowland_color"), llano), 20.0))
	comprueba("el aire de la nave sale de su suelo", await _espera(func():
		return nave.ambiente != null and not nave.ambiente._paleta_planeta.is_empty() \
			and nave.ambiente._paleta_planeta == planeta.paleta_ambiente(), 20.0))

	if _dir != "":
		await _fotos(planeta, nave)
	_fin()


# --- Fotos ---

func _fotos(planeta: Node3D, nave: Node3D) -> void:
	var R: float = planeta.planet_radius
	var semilla: float = planeta.terrain_seed
	var mar: float = planeta.sea_level
	var P := planeta.global_position
	# La de la camara del juego, tal cual, antes de quitarsela.
	await _fotogramas(120)
	get_root().get_texture().get_image().save_png(_dir.path_join("0_juego.png"))

	var d := (nave.global_position - P).normalized()
	var al_sol := Vector3(0.384, 0.574, 0.723)
	var star := _main.get_node_or_null("StarLight") as DirectionalLight3D
	if star:
		al_sol = star.global_transform.basis.z.normalized()
	var suelo: float = PatchTerrain.surface_radius(d, R, semilla, mar)
	# Mirando de lado al sol: la luz cruza la vista y el relieve hace sombra.
	var lado := al_sol - d * al_sol.dot(d)
	var tang := lado.normalized().cross(d).normalized() if lado.length() > 0.05 else d.cross(Vector3.UP).normalized()
	var orb := (d * 0.85 + tang * 0.15).normalized()

	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.5
	cam.far = 150000.0
	_main.add_child(cam)
	cam.make_current()
	var tomas := [
		["a_orbita", P + orb * (R * 2.5), P, Vector3.UP],
		["b_alta", P + d * (suelo + 2400.0), P + d * suelo + tang * 3000.0, d],
		["c_baja", P + d * (suelo + 220.0) - tang * 700.0, P + d * suelo + tang * 300.0, d],
		# Desde fuera del casco y por encima de las azoteas: a 90 m y 380 de
		# lado la camara quedaba pegada a una fachada.
		["d_ciudad", P + d * (suelo + 260.0) - tang * 900.0, P + d * (suelo + 30.0), d],
	]
	for t in tomas:
		cam.look_at_from_position(t[1], t[2], t[3])
		await _fotogramas(10)
		var alt: float = (t[1] as Vector3 - P).length() - PatchTerrain.surface_radius((t[1] as Vector3 - P).normalized(), R, semilla, mar)
		if alt < 2600.0:
			var surf: Node = planeta.planet_surface
			await _espera(func(): return surf._has_patch and surf._build_task == -1 \
				and surf._sembrado_task == -1 and surf._pasto_task == -1, 30.0)
		# Niebla volumetrica y fundidos: que se asienten.
		await _fotogramas(90)
		get_root().get_texture().get_image().save_png(_dir.path_join(str(t[0]) + ".png"))
		print("  foto ", t[0], "  altitud %.0f" % alt)
	await _hoja()


func _hoja() -> void:
	var nombres := [["0_juego", "Desde la cabina, al entrar"], ["a_orbita", "Órbita"],
		["b_alta", "A 2400 m"], ["c_baja", "A 220 m"], ["d_ciudad", "Sobre la ciudad"]]
	var vp := get_root()
	_main.queue_free()
	await process_frame
	var ancho := 640
	var alto := 360
	vp.size = Vector2i(24 * 2 + ancho * 2 + 16, 3 * (alto + 54) + 20)
	var fondo := ColorRect.new()
	fondo.color = Color(0.06, 0.07, 0.09)
	fondo.size = Vector2(vp.size)
	vp.add_child(fondo)
	for k in range(nombres.size()):
		var col := k % 2
		var fila := k / 2
		var x := 24 + col * (ancho + 16)
		var y := 14 + fila * (alto + 54)
		var et := Label.new()
		et.text = OS.get_environment("PLANETA_NOMBRE") + " · " + str(nombres[k][1])
		et.position = Vector2(x, y)
		et.add_theme_font_size_override("font_size", 24)
		et.add_theme_color_override("font_color", Color(1, 1, 1))
		fondo.add_child(et)
		var im := Image.load_from_file(_dir.path_join(str(nombres[k][0]) + ".png"))
		if im == null:
			continue
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(im)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = Vector2(x, y + 36)
		tr.size = Vector2(ancho, alto)
		tr.clip_contents = true
		fondo.add_child(tr)
	await _fotogramas(12)
	vp.get_texture().get_image().save_png(_dir.path_join("generado.png"))
	print("  hoja ", _dir.path_join("generado.png"))
