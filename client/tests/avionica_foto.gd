extends SceneTree

# COMO QUEDA LA AVIONICA:
#
#     SALIDA=<carpeta> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/avionica_foto.gd
#
# Sin --headless: hay que dibujar de verdad, y ademas las pantallas son
# SubViewports que en headless no se rasterizan.
#
# Los datos son de mentira PERO PLAUSIBLES, y sobre todo son los mismos
# campos que rellena ShipController._datos_avionica: si aqui se
# inventasen nombres distintos, la foto saldria perfecta y en el juego
# las pantallas estarian vacias.

const Interior = preload("res://scripts/CockpitInterior.gd")
const Avionica = preload("res://scripts/Avionica.gd")
const Camara = preload("res://scripts/CameraOrbit.gd")

var _paso := 0
var _av: Node3D = null
var _cam: Camera3D = null


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		var vp := get_root()
		vp.size = Vector2i(1600, 900)

		var mundo := Node3D.new()
		vp.add_child(mundo)

		# Las luces de Main.tscn. La cabina esta en penumbra a proposito,
		# asi que con otra luz la foto no vale para juzgar nada.
		var luz := DirectionalLight3D.new()
		luz.light_energy = 2.6
		luz.light_color = Color(1.0, 0.96, 0.89)
		mundo.add_child(luz)
		luz.rotation_degrees = Vector3(-28.0, 160.0, 0.0)

		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.10, 0.22, 0.42)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.22, 0.235, 0.27)
		e.ambient_light_energy = 0.24
		e.tonemap_mode = Environment.TONE_MAPPER_ACES
		e.tonemap_white = 6.0
		e.glow_enabled = true
		e.glow_intensity = 0.6
		e.glow_bloom = 0.05
		e.glow_hdr_threshold = 0.95
		env.environment = e
		mundo.add_child(env)

		var mi := MeshInstance3D.new()
		mi.mesh = Interior.build()
		var mats: Array = Interior.materials()
		for i in range(mi.mesh.get_surface_count()):
			mi.set_surface_override_material(i, mats[mini(i, mats.size() - 1)])
		mi.extra_cull_margin = 8.0
		mundo.add_child(mi)

		_av = Avionica.new()
		mi.add_child(_av)
		_av.monta(Interior.pantallas())

		var cam := Camera3D.new()
		cam.fov = 70.0
		cam.near = 0.02
		mundo.add_child(cam)
		cam.current = true
		_cam = cam
		# El ojo del piloto es el origen de la geometria de la cabina.
		cam.look_at_from_position(Vector3.ZERO, Vector3(0.0, -0.34, 1.0), Vector3.UP)
		return false

	if _paso == 2:
		# Un estado de vuelo cualquiera, con TODOS los campos que rellena
		# el juego: cabeceo y alabeo a la vez para ver el horizonte
		# torcido, bodega a medias y un aviso encendido.
		_av.actualiza({
			"velocidad": 74.0,
			"altura": 318.0,
			"cabeceo": 20.0,
			"alabeo": 30.0,
			"rumbo": 287.0,
			"casco": 88.0,
			"escudo": 62.0,
			"blindaje": 100.0,
			"capacitor": 41.0,
			"bodega": {"Feldespato": 120.0, "Corindón": 45.0,
				"Piroxeno": 0.0, "Agua Pesada": 210.0},
			"usado": 375.0,
			"capacidad": 500.0,
			"creditos": 18450.0,
			"sitio": "Desertico (Mesetas)",
			"objetivo": "Drone Pirata Alfa",
			"distancia": 1840.0,
			"posada": false,
			"subiendo": false,
			"posando": false,
			"puede_posar": true,
			"en_atmosfera": true,
			"perdida": false,
			"motores": true,
			# Contactos del radar, ya en coordenadas del plano del suelo
			# y normalizados al alcance, que es como los manda el juego.
			"rango": 9000.0,
			"contactos": [
				{"x": 0.20, "y": 0.55, "tipo": "ship", "sel": true, "alto": 40.0},
				{"x": -0.42, "y": 0.18, "tipo": "ship", "sel": false, "alto": -600.0},
				{"x": 0.62, "y": -0.30, "tipo": "asteroid", "sel": false, "alto": 20.0},
				{"x": 0.70, "y": -0.36, "tipo": "asteroid", "sel": false, "alto": 900.0},
				{"x": -0.15, "y": -0.62, "tipo": "station", "sel": false, "alto": 300.0},
				{"x": 0.05, "y": 0.88, "tipo": "stargate", "sel": false, "alto": 0.0},
				{"x": -0.55, "y": -0.48, "tipo": "ciudad", "sel": false, "alto": -80.0},
				{"x": 1.40, "y": 0.90, "tipo": "ciudad", "sel": false, "alto": -120.0},
				# Un evento dentro y otro lejisimos, que es lo normal: un
				# cinturon esta a decenas de kilometros.
				{"x": -0.30, "y": 0.35, "tipo": "evento", "sel": false, "alto": 200.0},
				{"x": 3.10, "y": -1.80, "tipo": "evento", "sel": false, "alto": -400.0},
			],
		})
		return false

	# Unos fotogramas para que los SubViewports se dibujen.
	if _paso < 12:
		return false

	var salida := OS.get_environment("SALIDA")
	if salida == "":
		salida = "user://avionica"
	DirAccess.make_dir_recursive_absolute(salida)

	if _paso == 12:
		get_root().get_texture().get_image().save_png(salida + "/tablero.png")
		# Segunda toma MIRANDO AL FRENTE, que es como se vuela.
		#
		# La primera mira el tablero de plano y sirve para juzgar el
		# reparto; esta sirve para juzgar si los instrumentos se leen
		# desde donde el piloto tiene de verdad la vista. Una maqueta que
		# solo se ha mirado de frente al tablero se aprueba siempre.
		_cam.look_at_from_position(Vector3.ZERO, Vector3(0.0, -0.12, 1.0), Vector3.UP)
		return false

	if _paso < 18:
		return false

	get_root().get_texture().get_image().save_png(salida + "/avionica.png")

	# Y cada lienzo por separado, magnificado. Juzgar una maqueta de
	# instrumentos en una foto en perspectiva y a contraluz es perder el
	# tiempo: los fallos de reparto -un numero que se sale del lienzo, un
	# rotulo encima de una barra- solo se ven de frente.
	for i in range(_av.get_child_count()):
		var vp := _av.get_child(i) as SubViewport
		if vp == null:
			continue
		var t := vp.get_texture().get_image()
		t.resize(t.get_width() * 3, t.get_height() * 3, Image.INTERPOLATE_NEAREST)
		t.save_png("%s/lienzo_%d.png" % [salida, i])
	print("LISTO ", ProjectSettings.globalize_path(salida))
	quit(0)
	return true
