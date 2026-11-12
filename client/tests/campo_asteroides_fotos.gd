extends SceneTree

# COMO SE VE EL CAMPO DE ASTEROIDES:
#
#     SALIDA=<carpeta> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/campo_asteroides_fotos.gd
#
# Sin --headless: es una foto. Monta el Main.tscn de verdad (cielo, luces,
# SpaceEnvironment) sin el MainManager, le pone un yacimiento como los de
# Aura Prime -cinco rocas minables con el Ship.tscn del juego- y una
# estacion, y fotografia el campo desde dentro, desde fuera, a contraluz,
# y el gran cinturon visto desde la estacion. Mide ademas cuanto tarda en
# montarse y los fotogramas por segundo de cada toma.
#
# SOLO=<prefijo> recorta las tomas.
# SECTOR=volcanico,gaseoso:neptuniano,...: planetas de mentira (lejos) de esas
# familias, para ver el cielo de ese sector (PaletaSector.gd).

const ENTIDAD_SRC := """extends Node3D
var entity_type := ""
var modelo_nave := ""
var player_id := ""
var planet_radius := 7000.0
var planet_type := "terrestrial"
var perfil := {}
"""

var _paso := 0
var _main: Node3D
var _cam: Camera3D
var _salida := ""
var _tomas: Array = []
var _toma := 0
var _espera := 0
var _t_fps := 0.0
var _n_fps := 0
var _informe: PackedStringArray = []
var _t_inicio := 0


func _process(delta: float) -> bool:
	_paso += 1
	if _paso == 1:
		_monta()
		return false
	# Los campos se montan en la primera revision del SpaceEnvironment (1 s).
	if _paso < 40 or Time.get_ticks_msec() - _t_inicio < 3000:
		return false
	return _siguiente(delta)


func _monta() -> void:
	_t_inicio = Time.get_ticks_msec()
	_salida = OS.get_environment("SALIDA")
	if _salida == "":
		_salida = "user://campo_asteroides"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_salida))
	get_root().size = Vector2i(1600, 900)

	var esc := load("res://scenes/Main.tscn") as PackedScene
	_main = esc.instantiate()
	# Sin el MainManager, pero con lo que el ShipController le pregunta.
	var stub := GDScript.new()
	stub.source_code = "extends Node3D
var active_ships := {}
"
	stub.reload()
	_main.set_script(stub)
	var hud := _main.get_node("CanvasLayer")
	hud.queue_free()
	var cam_vieja := _main.get_node("CameraOrbit")
	cam_vieja.set_script(null)
	_cam = cam_vieja as Camera3D
	_cam.far = 150000.0
	_cam.fov = 70.0

	# Entidades de mentira para el SpaceEnvironment, con las mismas
	# propiedades que lee del ShipController.
	var src := GDScript.new()
	src.source_code = ENTIDAD_SRC
	src.reload()
	var cont := _main.get_node("ShipsContainer")
	var est := Node3D.new()
	est.set_script(src)
	est.entity_type = "station"
	est.position = Vector3(0, 20, -100)
	cont.add_child(est)

	var k := 0
	for fam in OS.get_environment("SECTOR").split(",", false):
		var partes := fam.split(":")
		var pl := Node3D.new()
		pl.set_script(src)
		pl.entity_type = "planet"
		pl.planet_type = "gas" if partes[0] == "gaseoso" else "terrestrial"
		pl.perfil = {"familia": partes[0], "variante": partes[1] if partes.size() > 1 else ""}
		pl.planet_radius = 14000.0 if k == 0 else 7000.0
		pl.position = Vector3(-60000 - k * 30000, -8000, 40000)
		cont.add_child(pl)
		k += 1

	get_root().add_child(_main)
	var nave_esc := load("res://scenes/Ship.tscn") as PackedScene
	var rocas := [
		["ast_feldespato_1", "Feldespato", Vector3(60, 5, 40)],
		["ast_feldespato_2", "Feldespato", Vector3(-75, -15, 65)],
		["ast_corindon_1", "Corindón", Vector3(90, 15, -30)],
		["ast_corindon_2", "Corindón", Vector3(-95, 10, -55)],
		["ast_piroxeno_1", "Piroxeno", Vector3(120, -25, 95)],
	]
	# El yacimiento se aparta del origen para que la estacion no lo tape.
	var desvio := Vector3(1800, 0, 900)
	for r in rocas:
		var n: Node3D = nave_esc.instantiate()
		cont.add_child(n)
		n.position = r[2] + desvio
		var datos := {"entityType": "asteroid", "oreType": r[1], "oreAmount": 500, "maxOre": 500,
			"x": n.position.x, "y": n.position.y, "z": n.position.z}
		n.setup(r[0], "Roca", false, datos)
		n.update_server_state(datos)

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	var centro := Vector3(30, 0, 30) + desvio
	var sol: Vector3 = (_main.get_node("StarLight") as Node3D).global_transform.basis.z
	var sol_h := Vector3(sol.x, 0, sol.z).normalized()
	_tomas = [
		# Dentro del campo, junto a las rocas minables, mirando a contraluz.
		["01_dentro_contraluz", centro - sol_h * 160 + Vector3(0, 10, 0), centro + sol_h * 600 + Vector3(0, 60, 0)],
		# Dentro, con el sol a la espalda.
		["02_dentro_sol_espalda", centro + sol_h * 200 + Vector3(0, 20, 0), centro - sol_h * 500],
		# Entrando al campo desde fuera.
		["03_llegada_2500m", centro + Vector3(-2400, 300, -900), centro],
		# El campo entero desde lejos.
		["04_campo_entero_6km", centro + Vector3(-5000, 1800, -3500), centro],
		# Desde la estacion: el gran cinturon cruzando el cielo.
		["05_estacion_cinturon", Vector3(0, 60, -300), Vector3(18000, 2500, -14000)],
		["06_estacion_cinturon_contraluz", Vector3(0, 60, -300), sol_h * 20000 + Vector3(0, 3000, 0)],
		# Dentro del gran cinturon.
		["07_dentro_cinturon", Vector3(21000, 600, 3000), Vector3(26000, 0, -9000)],
		# El destello de lente (DestelloSol.gd): el sol desplazado del centro
		# para que los fantasmas se separen, y tapado por una roca minable.
		["08_destello_sol", Vector3(0, 60, -300), Vector3(0, 60, -300) + sol * 20000 + sol.cross(Vector3.UP).normalized() * 6000 + Vector3(0, -3500, 0)],
		["09_destello_tapado", desvio + Vector3(60, 5, 40) - sol * 60.0, desvio + Vector3(60, 5, 40) + sol * 10.0],
		# Las rocas minables de cerca, con el sol de lado (asteroides de RockForm).
		["10_minable_cerca", desvio + Vector3(60, 5, 40) + sol.cross(Vector3.UP).normalized() * 34.0 + Vector3(0, 8, 0), desvio + Vector3(60, 5, 40)],
		["11_minable_piroxeno", desvio + Vector3(120, -25, 95) + (sol + sol.cross(Vector3.UP).normalized()).normalized() * 36.0, desvio + Vector3(120, -25, 95)],
		# Un metro de grava y medianas a tiro de piedra, sol de lado.
		["12_rocas_cerca", desvio + Vector3(-300, 40, 200), desvio + Vector3(-300, 40, 200) + sol.cross(Vector3.UP).normalized() * 200.0],
	]
	var solo := OS.get_environment("SOLO")
	if solo != "":
		_tomas = _tomas.filter(func(t): return str(t[0]).begins_with(solo))


func _siguiente(delta: float) -> bool:
	if _toma >= _tomas.size():
		var f := FileAccess.open(_salida.path_join("informe.txt"), FileAccess.WRITE)
		f.store_string("\n".join(_informe))
		print("\n".join(_informe))
		print("FOTOS EN ", ProjectSettings.globalize_path(_salida))
		return true
	var t: Array = _tomas[_toma]
	if _toma == 0 and _espera == 0:
		var env := _main.get_node("SpaceEnvironment")
		if OS.get_environment("SIN_BRUMA") == "1":
			for b in env.find_children("Bruma*", "", true, false):
				b.visible = false
		_informe.append("montaje de campos: %d ms, nodos: %d" % [env.ultimo_montaje_ms, _cuenta(env)])
	if _espera == 0:
		_cam.global_position = t[1]
		_cam.look_at(t[2], Vector3.UP)
		_t_fps = 0.0
		_n_fps = 0
	_espera += 1
	if _espera > 20:
		_t_fps += delta
		_n_fps += 1
	if _espera < 80:
		return false
	var img := get_root().get_texture().get_image()
	img.save_png(_salida.path_join(str(t[0]) + ".png"))
	var fps := _n_fps / maxf(_t_fps, 0.001)
	_informe.append("%s: %.0f fps" % [t[0], fps])
	_espera = 0
	_toma += 1
	return false


func _cuenta(n: Node) -> int:
	var c := 1
	for h in n.get_children():
		c += _cuenta(h)
	return c
