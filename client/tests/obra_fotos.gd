extends SceneTree

# FOTOS DE LA CASA HECHA A MANO
#
#     node server/tests/obra_ejemplo.js
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/obra_fotos.gd
#
# NECESITA VENTANA: renderiza de verdad. Monta con PlanetHousing y ObraCasa
# las obras de ejemplo que valido el servidor (obra_ejemplo.json): ESTILO=obra
# (la de dos pisos, por defecto) o ESTILO=basica (el porche junto a la casa
# hecha). Antes de las fotos comprueba el suelo que dan los pisos de arriba y
# la escalera (suelo_en). Capturas en SALIDA, o en user://obra.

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
var _paso := 0
var _dir_salida := ""
var _listo := false
var _comprobado := false
var fallos := 0


class PlanetaFalso extends Node3D:
	var player_id: String = ""
	var planet_housing = null


# Para ObraModo: un piloto a pie que no hace nada.
class PilotoFalso extends Node3D:
	var is_mouse_captured := true
	func _capture_mouse(_si: bool) -> void:
		pass

var _planeta: Node3D


func _monta() -> void:
	_red = get_root().get_node_or_null("NetworkManager")
	_dir_salida = OS.get_environment("SALIDA")
	if _dir_salida == "":
		_dir_salida = ProjectSettings.globalize_path("user://obra")
	DirAccess.make_dir_recursive_absolute(_dir_salida)
	var estilo := OS.get_environment("ESTILO") if OS.get_environment("ESTILO") != "" else "obra"

	var fd := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../server/catalogo_decoracion.json"), FileAccess.READ)
	_red.parse_incoming_message(JSON.stringify({"type": "s_deco_catalog", "objetos": JSON.parse_string(fd.get_as_text())["objetos"]}))
	var ej = JSON.parse_string(FileAccess.open("res://tests/obra_ejemplo.json", FileAccess.READ).get_as_text())
	var cat: Dictionary = ej["catalogo"]
	cat["type"] = "s_obra_catalog"
	_red.parse_incoming_message(JSON.stringify(cat))
	_red.parse_incoming_message(JSON.stringify({"type": "s_housing_list", "planetCities": {PID: {"cities": [], "houses": [{
		"id": "casa_foto", "ownerName": "Tu", "mio": true, "planetId": PID, "nx": 0.0, "ny": 1.0, "nz": 0.0,
		"platformRadius": 20.0, "deckRadius": DECK, "baseRadius": DECK - 8.0, "seed": 1.0, "nivel": 1,
		"estilo": "obra" if estilo == "girada" else estilo, "rejilla": float(ej.get(estilo + "_rejilla", 0.0)),
		"objetos": ej.get(estilo + "_objetos", []), "piezas": ej[estilo]}]}}}))

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.72, 0.92)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.60, 0.68)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	get_root().add_child(we)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	sol.light_energy = 2.2
	sol.shadow_enabled = true
	get_root().add_child(sol)

	# Un suelo donde apoyar la parcela (en el juego es el terreno allanado).
	var suelo := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	suelo.mesh = pm
	var ms := StandardMaterial3D.new()
	ms.albedo_color = Color(0.42, 0.40, 0.30)
	suelo.material_override = ms
	suelo.position = Vector3(0, DECK - 0.002, 0)
	get_root().add_child(suelo)

	var planeta := PlanetaFalso.new()
	_planeta = planeta
	planeta.player_id = PID
	get_root().add_child(planeta)
	_viv = Vivienda.new()
	planeta.add_child(_viv)
	planeta.planet_housing = _viv
	_viv.planet_id = PID
	_viv.setup(R, _red.get_houses_for_planet(PID))

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 500.0
	get_root().add_child(_cam)
	_cam.make_current()
	_cam.global_position = Vector3(0.0, DECK + 5.0, 0.0)
	get_root().size = Vector2i(1600, 900)

	if estilo == "obra":
		_tomas = [
			["01_fachada", Vector3(0.0, 2.2, 17.0), Vector3(0.0, 3.0, 0.0)],
			["02_tres_cuartos", Vector3(13.0, 6.0, 14.0), Vector3(0.0, 3.0, 0.0)],
			["03_trasera", Vector3(-12.0, 5.0, -14.0), Vector3(0.0, 3.0, 0.0)],
			["04_aerea", Vector3(6.0, 22.0, 12.0), Vector3(0.0, 2.0, 0.0)],
			["05_dentro_puerta", Vector3(0.0, 1.65, 3.6), Vector3(-1.0, 1.5, -3.5)],
			["06_escalera", Vector3(-3.0, 1.65, 3.3), Vector3(1.5, 1.8, -0.3)],
			["07_arriba", Vector3(-3.4, 4.65, -0.8), Vector3(3.5, 4.3, -2.8)],
			["08_terraza", Vector3(-2.5, 4.65, 3.6), Vector3(4.0, 3.5, 9.0)],
			["09_dormitorio_arriba", Vector3(-3.6, 4.65, -1.0), Vector3(3.0, 3.5, -3.4)],
			["10_mesa_arriba", Vector3(0.2, 4.65, -2.8), Vector3(-3.2, 3.4, 0.4)],
			["11_salon_abajo", Vector3(1.5, 1.65, -3.0), Vector3(-3.0, 0.6, 2.8)],
		]
	elif estilo == "girada":
		_tomas = [
			["01_girada_aerea", Vector3(0.0, 30.0, 24.0), Vector3(0.0, 0.0, 2.0)],
			["02_girada_cenital", Vector3(0.0, 40.0, 0.5), Vector3(0.0, 0.0, 0.0)],
			["03_girada_camino", Vector3(-6.0, 1.7, 19.0), Vector3(-1.0, 0.5, 5.0)],
			["04_girada_tres_cuartos", Vector3(15.0, 7.0, 16.0), Vector3(0.0, 3.0, 2.0)],
		]
	elif estilo == "kits":
		_tomas = [
			["01_kits_aerea", Vector3(0.0, 30.0, 26.0), Vector3(0.0, 0.0, 0.0)],
			["02_kits_sur", Vector3(0.0, 4.0, 24.0), Vector3(0.0, 2.0, 0.0)],
			["03_kits_este", Vector3(24.0, 4.0, 0.0), Vector3(0.0, 2.0, 0.0)],
			["04_kits_norte", Vector3(0.0, 4.0, -24.0), Vector3(0.0, 2.0, 0.0)],
			["05_kits_oeste", Vector3(-24.0, 4.0, 0.0), Vector3(0.0, 2.0, 0.0)],
			["06_kits_cerca", Vector3(-2.0, 1.7, -8.0), Vector3(-6.0, 1.0, -2.0)],
		]
	else:
		_tomas = [
			["01_porche", Vector3(16.0, 3.5, 12.0), Vector3(6.0, 1.5, 1.0)],
			["02_porche_lado", Vector3(19.0, 2.2, -4.0), Vector3(6.0, 1.5, 2.0)],
			["03_bajo_el_porche", Vector3(10.5, 1.65, 4.5), Vector3(7.0, 1.6, -1.0)],
		]


# El modo obra con la rejilla girada: se apunta con la camara a un punto de la parcela y
# la losa suelta que se propondria cae justo ahi (en coordenadas de la rejilla), el
# fantasma se dibuja encima, y el panel dice el giro.
func _comprueba_apuntar(obra: Node3D) -> void:
	var h := obra.get_parent() as Node3D
	var piloto := PilotoFalso.new()
	get_root().add_child(piloto)
	piloto.global_position = h.to_global(Vector3(10.0, 1.7, -8.0))
	var modo: Node = load("res://scripts/ObraModo.gd").new()
	modo.setup(piloto, _planeta, null)
	get_root().add_child(modo)
	modo.camara_forzada = _cam
	var objetivo := Vector3(9.0, 0.0, -11.0)
	_cam.look_at_from_position(h.to_global(Vector3(13.0, 6.0, -4.0)), h.to_global(objetivo), Vector3.UP)
	modo.inicia_colocacion("losa_media")
	modo.giro = 0.7
	modo._actualiza_fantasma()
	var ultima: Dictionary = modo.ultima
	_comprueba("apuntando, la losa suelta se aceptaria", bool(ultima.get("ok", false)), str(ultima.get("motivo", "")))
	var pz: Dictionary = ultima.get("pieza", {})
	var esperado: Vector2 = load("res://scripts/ObraGeometria.gd").a_rejilla(objetivo.x, objetivo.z, float(obra.get("datos").get("rejilla", 0.0)))
	_comprueba("cae donde se apunta, en el marco de la rejilla", Vector2(float(pz.get("x", 1e9)), float(pz.get("z", 1e9))).distance_to(esperado) < 0.05,
		"%s frente a %s" % [Vector2(float(pz.get("x", 0)), float(pz.get("z", 0))), esperado])
	var f: Node3D = modo._fantasma
	var donde := h.to_local(f.global_position) if f != null else Vector3(1e9, 0, 0)
	_comprueba("y el fantasma se dibuja ahi", Vector2(donde.x, donde.z).distance_to(Vector2(objetivo.x, objetivo.z)) < 0.05, str(donde))
	modo.abre_paleta()
	_comprueba("el panel dice el giro de la rejilla", modo._rejilla_lbl.text.contains("-30"), modo._rejilla_lbl.text)
	modo.sale()
	modo.queue_free()
	piloto.queue_free()


func _comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if not cond:
		fallos += 1
	print(("  OK   " if cond else "  MAL  ") + nombre + ("   " + detalle if detalle != "" else ""))


func _comprueba_suelo(obra: Node3D) -> void:
	var h := obra.get_parent() as Node3D
	var en := func(x: float, y: float, z: float) -> float:
		return obra.suelo_en(h.to_global(Vector3(x, y, z)))
	if OS.get_environment("ESTILO") == "girada":
		# La obra va girada lo que dice la rejilla, y el suelo de arriba se pisa donde se ve.
		var g := float(obra.get("datos").get("rejilla", 0.0))
		_comprueba("la obra va girada lo que dice la rejilla", absf(obra.rotation.y - wrapf(g, -PI, PI)) < 1e-3,
			"%.3f / %.3f" % [obra.rotation.y, g])
		var arriba := obra.to_global(Vector3(-3.0, 3.05, -0.0))
		_comprueba("arriba se pisa a 3 m, en la rejilla girada", is_equal_approx(float(obra.suelo_en(arriba)), 3.0), str(obra.suelo_en(arriba)))
		var losas := 0
		for p in obra.get("datos").get("piezas", []):
			if str(p.get("tipo", "")).begins_with("losa"):
				losas += 1
		_comprueba("las losas sueltas estan", losas == 6, str(losas))
		_comprueba_apuntar(obra)
		return
	if OS.get_environment("ESTILO") == "kits":
		# Las piezas de los pueblos: su modelo (no la caja blanca de repuesto) y sus cajas de colision.
		var sin_modelo := 0
		for mi in obra.get_children():
			if mi is MultiMeshInstance3D and (mi as MultiMeshInstance3D).multimesh.mesh is BoxMesh:
				sin_modelo += 1
		_comprueba("todas las piezas de kit tienen su modelo", sin_modelo == 0, "%d sin modelo" % sin_modelo)
		_comprueba("y llevan colisiones", obra.get_node("Obra").get_child_count() > 15, str(obra.get_node("Obra").get_child_count()))
		return
	if OS.get_environment("ESTILO") == "basica":
		_comprueba("encima del porche se pisa a 3 m", is_equal_approx(en.call(9.0, 3.1, 1.5), 3.0), str(en.call(9.0, 3.1, 1.5)))
		_comprueba("debajo del porche no salta arriba", is_nan(en.call(9.0, 0.0, 1.5)), str(en.call(9.0, 0.0, 1.5)))
		return
	_comprueba("planta baja: lo pone el terreno (NAN)", is_nan(en.call(-3.0, 0.0, -3.0)), str(en.call(-3.0, 0.0, -3.0)))
	_comprueba("arriba se pisa a 3 m", is_equal_approx(en.call(-3.0, 3.05, -3.0), 3.0), str(en.call(-3.0, 3.05, -3.0)))
	_comprueba("desde abajo no se sube al techo", is_nan(en.call(-3.0, 1.0, -3.0)))
	# La escalera: de (1, 0) hacia -x; empieza en x = 4,5 y llega arriba en x = -1,5.
	var pie := float(en.call(4.2, 0.0, 0.0))
	var medio := float(en.call(1.5, 1.4, 0.0))
	var arriba := float(en.call(-1.4, 2.9, 0.0))
	_comprueba("al pie de la escalera casi a ras", pie >= 0.0 and pie < 0.3, str(pie))
	_comprueba("a media escalera, a media altura", absf(medio - 1.5) < 0.1, str(medio))
	_comprueba("arriba de la escalera, casi en el piso", arriba > 2.8, str(arriba))
	_comprueba("en el rellano, el piso de arriba", is_equal_approx(en.call(-3.0, 3.0, 0.0), 3.0))
	_comprueba("hay colisiones", obra.get_node("Obra").get_child_count() > 20, str(obra.get_node("Obra").get_child_count()))


func _process(_d: float) -> bool:
	if not _listo:
		_listo = true
		_monta()
		return false
	_espera += 1
	if _espera < 20:
		_viv._process(0.6)
		return false
	var h: Node3D = _viv.nodo_de_casa("casa_foto")
	if h == null:
		if _espera > 200:
			print("MAL  la casa no se construyo")
			quit(1)
			return true
		return false
	if not _comprobado:
		_comprobado = true
		_comprueba_suelo(h.get_node("ObraCasa"))
		if DisplayServer.get_name() == "headless":
			print("TODO BIEN" if fallos == 0 else "%d FALLOS" % fallos)
			quit(1 if fallos else 0)
			return true
	if _n >= _tomas.size():
		print("fotos en ", _dir_salida)
		print("TODO BIEN" if fallos == 0 else "%d FALLOS" % fallos)
		quit(1 if fallos else 0)
		return true
	# Cada toma: se coloca la camara y se espera unos fotogramas antes de capturar.
	var t: Array = _tomas[_n]
	_paso += 1
	if _paso == 1:
		_cam.look_at_from_position(h.to_global(t[1]), h.to_global(t[2]), Vector3.UP)
	elif _paso >= 8:
		_paso = 0
		var img := get_root().get_texture().get_image()
		img.save_png(_dir_salida.path_join(str(t[0]) + ".png"))
		print("  ", t[0])
		_n += 1
	return false
