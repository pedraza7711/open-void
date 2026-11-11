extends SceneTree

# EL EFECTO DEL HIPERESPACIO, SOLO (EfectoHiperespacio.gd), PARA AFINARLO
#
#     Godot --path client --script tests/hiperespacio_fotos.gd -- <dir>
#
# Una camara en un cielo de estrellas con un planeta delante (para ver que
# el tunel lo tapa) y unas barras delante de la camara que hacen de
# montantes (para ver que las estelas quedan detras). Fotos de la entrada,
# el tunel y la salida en hiperespacio.png.

const EFECTO := preload("res://scripts/EfectoHiperespacio.gd")

var _dir := ""
var _fotos: Array = []


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	var args := OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else "user://hiperespacio"
	DirAccess.make_dir_recursive_absolute(_dir)
	_arranca.call_deferred()


func _fotogramas(n: int) -> void:
	for i in n:
		await process_frame


func _foto(nombre: String, rotulo: String) -> void:
	await RenderingServer.frame_post_draw
	var ruta := _dir.path_join(nombre + ".png")
	get_root().get_texture().get_image().save_png(ruta)
	_fotos.append([ruta, rotulo])


func _arranca() -> void:
	var raiz := Node3D.new()
	get_root().add_child(raiz)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.01, 0.03)
	e.glow_enabled = true
	env.environment = e
	raiz.add_child(env)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-30, 40, 0)
	raiz.add_child(sol)
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 150000.0
	raiz.add_child(cam)
	cam.make_current()
	# Un planeta a 3 km, delante a la izquierda.
	var pl := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 900.0
	sm.height = 1800.0
	pl.mesh = sm
	var mp := StandardMaterial3D.new()
	mp.albedo_color = Color(0.7, 0.45, 0.3)
	pl.material_override = mp
	pl.position = Vector3(-1400, 300, -3000)
	raiz.add_child(pl)
	# Montantes delante de la camara.
	for x in [-0.6, 0.6]:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, 2.0, 0.06)
		b.mesh = bm
		b.position = Vector3(x, 0.0, -1.0)
		b.rotation_degrees.z = -x * 25.0
		raiz.add_child(b)
	var ef := EFECTO.new()
	raiz.add_child(ef)
	ef.adelante = Vector3.FORWARD
	await _fotogramas(5)
	await _foto("h0", "Antes")
	ef.entrada(2.2)
	for t in [0.8, 1.5, 2.0]:
		while ef._t < t:
			await process_frame
		await _foto("h_e%d" % int(t * 10), "Entrada %.1f s" % t)
	ef.tunel()
	for t in [0.3, 1.2]:
		while ef._t < t:
			await process_frame
		await _foto("h_t%d" % int(t * 10), "Tunel %.1f s" % t)
	ef.salida(1.1)
	for t in [0.3, 0.7]:
		while ef._t < t:
			await process_frame
		await _foto("h_s%d" % int(t * 10), "Salida %.1f s" % t)
	await _hoja()
	quit(0)


func _hoja() -> void:
	var vp := get_root()
	for c in vp.get_children():
		if c is Node3D:
			c.queue_free()
	await process_frame
	var ancho := 560
	var alto := 315
	var filas := int(ceil(_fotos.size() / 2.0))
	vp.size = Vector2i(24 * 2 + ancho * 2 + 16, filas * (alto + 50) + 20)
	var fondo := ColorRect.new()
	fondo.color = Color(0.06, 0.07, 0.09)
	fondo.size = Vector2(vp.size)
	vp.add_child(fondo)
	for k in range(_fotos.size()):
		var x := 24 + (k % 2) * (ancho + 16)
		var y := 14 + (k / 2) * (alto + 50)
		var et := Label.new()
		et.text = str(_fotos[k][1])
		et.position = Vector2(x, y)
		et.add_theme_font_size_override("font_size", 22)
		fondo.add_child(et)
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(Image.load_from_file(str(_fotos[k][0])))
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = Vector2(x, y + 34)
		tr.size = Vector2(ancho, alto)
		fondo.add_child(tr)
	await _fotogramas(8)
	vp.get_texture().get_image().save_png(_dir.path_join("hiperespacio.png"))
	print("hoja ", _dir.path_join("hiperespacio.png"))
