extends SceneTree

# FOTOS DE UNA CASA AMUEBLADA
#
#     node server/tests/deco_amueblada.js
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/deco_fotos.gd
#
# NECESITA VENTANA (no --headless): renderiza de verdad. Monta la casa real
# con los muebles que valido el servidor y hace unas tomas desde dentro y
# desde el jardin. Las capturas salen en SALIDA, o en user://deco si no se
# define.
#
# Sirve para juzgar lo que un banco de numeros no puede: si los muebles
# miran hacia donde deben, si el interior se ve o es un pozo negro, si algo
# atraviesa una pared, si la escala es creible.

const Vivienda := preload("res://scripts/PlanetHousing.gd")

const PID := "planet_foto"
const R := 7000.0
const DECK := R + 42.0

var _red: Node
var _viv: Node3D
var _cam: Camera3D
var _tomas: Array = []
var _n := 0
var _espera := 0
var _dir_salida := ""


class PlanetaFalso extends Node3D:
	var player_id: String = ""
	var planet_housing = null


var _listo := false


func _initialize() -> void:
	pass


func _monta() -> void:
	# SIN_SOMBRAS=1 apaga las sombras del interior, para comparar.
	Engine.set_meta("sombras_casa", OS.get_environment("SIN_SOMBRAS") == "")
	_red = get_root().get_node_or_null("NetworkManager")
	_dir_salida = OS.get_environment("SALIDA")
	if _dir_salida == "":
		_dir_salida = ProjectSettings.globalize_path("user://deco")
	DirAccess.make_dir_recursive_absolute(_dir_salida)

	var f := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../server/catalogo_decoracion.json"), FileAccess.READ)
	_red.parse_incoming_message(JSON.stringify({"type": "s_deco_catalog", "objetos": JSON.parse_string(f.get_as_text())["objetos"]}))
	var objetos = JSON.parse_string(FileAccess.open("res://tests/deco_amueblada.json", FileAccess.READ).get_as_text())
	_red.parse_incoming_message(JSON.stringify({"type": "s_housing_list", "planetCities": {PID: {"cities": [], "houses": [{
		"id": "casa_foto", "ownerName": "Tu", "mio": true, "planetId": PID, "nx": 0.0, "ny": 1.0, "nz": 0.0,
		"platformRadius": 26.0, "deckRadius": DECK, "baseRadius": DECK - 11.0, "seed": 1.0, "nivel": 1, "estilo": OS.get_environment("ESTILO") if OS.get_environment("ESTILO") != "" else "basica",
		"objetos": [] if OS.get_environment("SIN_MUEBLES") != "" else objetos}]}}}))

	# CAJAS=N: N cajas de refinado guardadas, para ver el almacen de detras de la casa.
	var n_cajas := int(OS.get_environment("CAJAS")) if OS.get_environment("CAJAS") != "" else 0
	if n_cajas > 0:
		var minerales := ["Feldespato", "Corindón", "Agua Pesada", "Piroxeno"]
		var cajas := []
		for i in range(n_cajas):
			cajas.append({"id": "k%d" % i, "talla": "M", "categoria": "mineral", "mineral": minerales[i % 4], "mia": true})
		_red.parse_incoming_message(JSON.stringify({"type": "s_casa_cajas", "op": "lista", "ok": true, "cajas": cajas, "max": 60}))

	# Cielo y luz de dia.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.72, 0.92)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.60, 0.68)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	get_root().add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	sol.light_energy = 2.2
	sol.shadow_enabled = true
	get_root().add_child(sol)

	var planeta := PlanetaFalso.new()
	planeta.player_id = PID
	get_root().add_child(planeta)
	_viv = Vivienda.new()
	planeta.add_child(_viv)
	planeta.planet_housing = _viv
	_viv.planet_id = PID
	_viv.setup(R, _red.get_houses_for_planet(PID))

	_cam = Camera3D.new()
	_cam.fov = 78.0
	_cam.far = 400.0
	get_root().add_child(_cam)
	_cam.make_current()
	_cam.global_position = Vector3(0.0, DECK + 5.0, 0.0)
	get_root().size = Vector2i(1600, 900)

	_tomas = [
		["01_puerta_hacia_dentro", Vector3(0.0, 1.65, 3.2), Vector3(-0.6, 0.9, -2.0)],
		["02_fondo_hacia_la_puerta", Vector3(0.0, 1.65, -2.6), Vector3(0.4, 1.3, 3.4)],
		["03_salon", Vector3(2.9, 1.65, 1.6), Vector3(-2.2, 0.7, -0.6)],
		["04_dormitorio", Vector3(-1.2, 1.65, 0.4), Vector3(3.3, 0.6, -2.3)],
		["05_cocina", Vector3(-1.2, 1.65, -1.6), Vector3(3.0, 0.8, 2.9)],
		["06_pared_izquierda", Vector3(2.8, 1.65, 0.5), Vector3(-4.3, 1.2, 0.0)],
		["07_techo", Vector3(0.0, 1.6, 1.0), Vector3(-1.4, 3.0, -0.4)],
		["08_jardin_desde_la_puerta", Vector3(0.0, 1.65, 4.6), Vector3(0.0, 1.3, 14.0)],
		["09_jardin_amplio", Vector3(14.0, 4.5, 22.0), Vector3(-2.0, 1.2, 6.0)],
		["10_exterior_de_la_casa", Vector3(9.0, 3.2, 12.0), Vector3(0.0, 1.6, 0.5)],
		["12_apilado_mesa", Vector3(0.6, 1.5, 2.1), Vector3(1.5, 0.9, 0.6)],
		["13_apilado_cofres", Vector3(0.2, 1.4, -0.6), Vector3(0.7, 0.7, -2.7)],
		["14_fachada", Vector3(0.0, 1.8, 10.5), Vector3(0.0, 2.0, 0.0)],
		["15_fachada_3_4", Vector3(7.5, 3.0, 9.0), Vector3(0.0, 1.9, 0.0)],
		["16_trasera", Vector3(-7.0, 3.0, -9.5), Vector3(0.0, 1.9, 0.0)],
		["17_aerea", Vector3(2.0, 12.0, 8.0), Vector3(0.0, 1.5, 0.0)],
		["11_jardin_atras", Vector3(-10.0, 3.0, -2.0), Vector3(0.0, 1.5, -12.0)],
		["18_almacen", Vector3(9.0, 5.0, -14.0), Vector3(0.0, 0.8, -7.5)],
		["19_almacen_a_pie", Vector3(-5.5, 1.65, -11.5), Vector3(0.0, 0.8, -7.0)],
	]
	# SOLO=prefijo: solo las tomas que empiezan asi (p. ej. SOLO=1 para 18/19 y las de 1x).
	var solo := OS.get_environment("SOLO")
	if solo != "":
		_tomas = _tomas.filter(func(t): return str(t[0]).begins_with(solo))


func _process(_d: float) -> bool:
	if not _listo:
		_listo = true
		_monta()
		return false
	_espera += 1
	if _espera < 20:
		_viv._process(0.6)
		return false
	if _n >= _tomas.size():
		print("fotos en ", _dir_salida)
		quit(0)
		return true
	var h: Node3D = _viv.nodo_de_casa("casa_foto")
	if h == null:
		if _espera > 200:
			print("MAL  la casa no se construyo")
			quit(1)
			return true
		return false
	var t: Array = _tomas[_n]
	if _espera % 12 == 1:
		_cam.look_at_from_position(h.to_global(t[1]), h.to_global(t[2]), Vector3.UP)
	elif _espera % 12 == 8:
		var img := get_root().get_texture().get_image()
		img.save_png(_dir_salida.path_join(str(t[0]) + ".png"))
		print("  ", t[0])
		_n += 1
	return false
