extends SceneTree

# COMO SE VEN LAS NAVES DE LA FLOTA:
#
#     SALIDA=<carpeta> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/flota_foto.gd
#
# Sin --headless: es una foto.
#
# Tres naves del mismo casco con tres identidades: la del jugador, un
# pirata y los dos oficios civiles. Existe para poder MIRAR lo que hoy
# distingue a un minero de algo que te va a disparar, que es el color,
# porque mallas todavia no hay. El dia que las haya, esta misma foto sirve
# para ver si la malla nueva se lee a la distancia a la que se juega.
#
# Se le pasan los mismos campos que manda el servidor -`modelo`, `oficio`,
# `isNPC`- y no otros inventados: si aqui se usaran nombres distintos, la
# foto saldria perfecta y en el juego las naves serian todas iguales.

const NAVE = preload("res://scenes/Ship.tscn")

var _paso := 0
var _camara: Camera3D = null


func _process(_d: float) -> bool:
	_paso += 1

	if _paso == 1:
		var vp := get_root()
		vp.size = Vector2i(1500, 520)

		var mundo := Node3D.new()
		vp.add_child(mundo)

		# La luz del juego, no una de prueba: con otra energia los colores
		# no valen para juzgar nada. Ya se pago una vez, ajustando la
		# paleta de las ciudades contra una luz que no era la del juego.
		var luz := DirectionalLight3D.new()
		luz.light_energy = 2.6
		luz.light_color = Color(1.0, 0.96, 0.89)
		mundo.add_child(luz)
		luz.rotation_degrees = Vector3(-24.0, 145.0, 0.0)

		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.016, 0.020, 0.035)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.25, 0.30, 0.42)
		e.ambient_light_energy = 0.24
		env.environment = e
		mundo.add_child(env)

		# Sin la nave del jugador: esa se pilota sola y se va al origen,
		# y ademas no es lo que hay que mirar. Lo que hay que mirar es si de
		# un vistazo se distingue lo que te va a disparar de lo que no.
		var quienes := [
			{"id": "pirata", "nombre": "🏴 Pirata", "local": false,
				"datos": {"entityType": "ship", "isNPC": true,
					"modelo": "pirata", "faccion": "pirata"}},
			{"id": "guardia", "nombre": "🛡 Guardia", "local": false,
				"datos": {"entityType": "ship", "isNPC": true,
					"modelo": "guardia", "faccion": "guardia"}},
			{"id": "minero", "nombre": "⛏ Minero", "local": false,
				"datos": {"entityType": "ship", "isNPC": true,
					"modelo": "minero_ligero", "oficio": "minero"}},
			{"id": "carguero", "nombre": "📦 Carguero", "local": false,
				"datos": {"entityType": "ship", "isNPC": true,
					"modelo": "carguero_pesado", "oficio": "carguero"}},
		]

		var x := -25.5
		for q in quienes:
			var n := NAVE.instantiate()
			mundo.add_child(n)
			n.position = Vector3(x, 0.0, 0.0)
			n.rotation_degrees = Vector3(0.0, 205.0, 0.0)
			n.setup(str(q["id"]), str(q["nombre"]), bool(q["local"]), q["datos"])
			# Y su SITIO por el mismo camino que en el juego: una nave que
			# no es la tuya la coloca el estado del mundo, asi que sin esto
			# las cuatro se van al origen -se apilaron en la primera foto y
			# solo se veia una.
			var d: Dictionary = (q["datos"] as Dictionary).duplicate()
			d["x"] = x
			d["y"] = 0.0
			d["z"] = 0.0
			if not bool(q["local"]):
				n.update_server_state(d)
				n.global_position = Vector3(x, 0.0, 0.0)
			x += 17.0

		_camara = Camera3D.new()
		_camara.fov = 42.0
		mundo.add_child(_camara)
		_camara.look_at_from_position(Vector3(0.0, 6.5, 38.0),
			Vector3(0.0, 0.0, 0.0), Vector3.UP)
		_camara.current = true
		return false

	# Unos fotogramas para que los materiales y las luces se asienten.
	if _paso < 14:
		return false

	var salida := OS.get_environment("SALIDA")
	if salida == "":
		salida = "user://flota"
	DirAccess.make_dir_recursive_absolute(salida)
	var img := get_root().get_texture().get_image()
	img.save_png(salida + "/flota.png")
	print("foto en ", salida, "/flota.png")
	quit(0)
	return true
