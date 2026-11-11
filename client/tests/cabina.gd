extends SceneTree

# Encuadre desde la cabina. La posicion del ojo no se puede acertar sin
# mirarla: demasiado baja y se ve el interior del fuselaje (que con
# descarte de caras traseras es "nada"), demasiado alta y no se ve la
# nave, con lo que deja de parecer una cabina.

var _paso := 0
var _cam: Camera3D
var _nave: Node3D


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		var vp := get_root()
		vp.size = Vector2i(1280, 720)
		var mundo := Node3D.new()
		vp.add_child(mundo)

		var luz := DirectionalLight3D.new()
		luz.light_energy = 2.6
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
		env.environment = e
		mundo.add_child(env)

		_nave = load("res://scenes/Ship.tscn").instantiate()
		mundo.add_child(_nave)
		_nave.setup("prueba", "Prueba", true)
		# TREN=1 saca el tren de aterrizaje. Hay que poder mirar la cabina
		# CON el tren fuera: es el estado en el que se vuela sobre una
		# ciudad, y el banco lo probaba siempre recogido.
		var estado := {
			"x": 0.0, "y": 0.0, "z": 0.0, "rotY": 0.0, "rotX": 0.0,
			"speed": 60.0, "entityType": "ship",
		}
		if OS.get_environment("TREN") == "1":
			estado["isInAtmosphere"] = true
			estado["altitude"] = 260
		_nave.update_server_state(estado)

		# Unas referencias delante para ver adonde mira la camara.
		for i in range(9):
			var caja := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(3, 3, 3)
			caja.mesh = bm
			var mm := StandardMaterial3D.new()
			mm.albedo_color = Color(0.9, 0.45, 0.15) if i % 2 == 0 else Color(0.2, 0.7, 0.9)
			caja.set_surface_override_material(0, mm)
			mundo.add_child(caja)
			caja.global_position = Vector3(
				sin(float(i) * 0.9) * 14.0, cos(float(i) * 0.7) * 7.0,
				30.0 + float(i) * 22.0)

		_cam = load("res://scripts/CameraOrbit.gd").new()
		mundo.add_child(_cam)
		_cam.target_node = _nave
		_cam.cockpit_mode = true
		_nave.set_cockpit_view(true)
		return false

	if _paso < 90:
		return false

	var alturas: Array = [0.95]
	var idx := (_paso - 90) / 4
	if idx >= alturas.size():
		print("LISTO")
		return true
	if (_paso - 90) % 4 == 0:
		# Por defecto se usa el ojo REAL del juego, no uno fijo del banco:
		# si no, se ajusta la cabina contra un encuadre que nadie ve.
		# OJO_Y y OJO_Z lo mueven para tantear.
		var oy := OS.get_environment("OJO_Y")
		var oz := OS.get_environment("OJO_Z")
		if oy != "":
			_cam.cockpit_offset.y = float(oy)
		if oz != "":
			_cam.cockpit_offset.z = float(oz)
		print("[cabina] ojo en ", _cam.cockpit_offset)
		# MIRAR=-80 gira la vista libre para poder revisar los costados:
		# una cabina se juzga tambien mirando por la ventanilla, y este
		# banco solo miraba al frente.
		var giro := OS.get_environment("MIRAR")
		if giro != "":
			_cam._look_yaw = deg_to_rad(float(giro))
		# SIN_INTERIOR=1 apaga la cabina y deja solo el casco. Sirve para
		# saber que parte de lo que tapa la vista es cada cosa: mirando
		# la foto entera no se distingue el salpicadero del morro.
		if OS.get_environment("SIN_INTERIOR") == "1" and _nave._interior_cabina:
			_nave._interior_cabina.visible = false
		return false
	if (_paso - 90) % 4 < 3:
		return false

	var img := get_root().get_texture().get_image()
	var ruta := "%s/cabina%s%s%s_y%.2f_z%.2f.png" % [OS.get_environment("SALIDA"),
		"_solo_casco" if OS.get_environment("SIN_INTERIOR") == "1" else "",
		"_tren" if OS.get_environment("TREN") == "1" else "",
		("_mira" + OS.get_environment("MIRAR")) if OS.get_environment("MIRAR") != "" else "",
		_cam.cockpit_offset.y, _cam.cockpit_offset.z]
	img.save_png(ruta)
	print("[cabina] altura del ojo y=%.2f -> %s" % [alturas[idx], ruta])
	return false
