extends SceneTree

# Un planeta GENERADO (server/receta_planeta.js) pintado por el juego:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/perfil_planeta.gd
#
# El perfil NO se escribe a mano aqui: se le pide al codigo del servidor
# con node (paraCliente(receta(63353)), Luuman V, el de Rens), y se mete en
# NetworkManager como lo haria s_system_changed. Luego se configura un
# planeta de verdad (Ship.tscn) y se mira que lo que se dibuja sale del
# perfil en TODAS las capas -cuerpo, parche de superficie, nubes, atmosfera,
# sombra de nubes- y en lo que se deriva fuera del shader -linea de nieve,
# color del aire, el ambiente de la nave del jugador-.
#
# Y el caso que no debe cambiar: un planeta hecho a mano, sin perfil, sigue
# exactamente con las tablas de su tipo.

const ESCENA := "res://scenes/Ship.tscn"
const Ambiente = preload("res://scripts/AmbientePlaneta.gd")
const SEMILLA := 63353

var fallos := 0
var _paso := 0
var _gen: Node3D = null
var _mano: Node3D = null
var _canon: Node3D = null
var _nave: Node3D = null
var _perfil: Dictionary = {}


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _perfil_del_servidor() -> Dictionary:
	var receta := ProjectSettings.globalize_path("res://").path_join("../server/receta_planeta.js")
	var js := "const R=require(process.argv[1]);process.stdout.write(JSON.stringify(R.paraCliente(R.receta(%d))))" % SEMILLA
	var salida: Array = []
	var cod := OS.execute("node", ["-e", js, receta], salida, true)
	if cod != 0 or salida.is_empty():
		print("no se pudo pedir el perfil a node: ", salida)
		return {}
	var d = JSON.parse_string(str(salida[0]))
	return d if d is Dictionary else {}


func _planeta(raiz: Node3D, escena: PackedScene, id: String, tipo: String, semilla: float, mar: float) -> Node3D:
	var p: Node3D = escena.instantiate()
	p.name = id
	raiz.add_child(p)
	p.player_id = id
	p.entity_type = "planet"
	p.terrain_seed = semilla
	p.sea_level = mar
	p.planet_radius = 7000.0
	p.planet_type = tipo
	return p


func _initialize() -> void:
	_perfil = _perfil_del_servidor()
	var escena: PackedScene = load(ESCENA)
	var raiz := Node3D.new()
	get_root().add_child(raiz)
	_gen = _planeta(raiz, escena, "planet_gen", "terrestrial", 29.4, 0.292)
	_mano = _planeta(raiz, escena, "planet_mano", "terrestrial", 3.7, 0.30)
	_canon = _planeta(raiz, escena, "planet_canon", "canyon", 1005.4, 0.0)
	_nave = escena.instantiate()
	_nave.name = "Nave"
	raiz.add_child(_nave)
	_nave.setup("player_1", "PRUEBA", true)


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		# Lo que dejaria s_system_changed: el perfil solo en el generado.
		var net := get_root().get_node("NetworkManager")
		net.planet_cities = {
			"planet_gen": {"cities": [], "perfil": _perfil},
			"planet_mano": {"cities": []},
			"planet_canon": {"cities": []},
		}
		for p in [_gen, _mano, _canon]:
			p.configure_as_planet()
		return false
	if _paso < 4:
		return false
	_comprueba_todo()
	# Un error de script corta _comprueba_todo a medias y sin esto el banco
	# decia TODO CORRECTO con la mitad de las comprobaciones sin hacer.
	if not _terminado:
		comprueba("las comprobaciones llegan hasta el final", false, "un error de script las corto")
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
	return true


var _terminado := false


# Un parametro sin fijar vuelve null: float(null) no existe y cortaria el banco.
static func _num(v) -> float:
	return float(v) if (v is float or v is int) else NAN


static func _c(a) -> Color:
	return Color(float(a[0]), float(a[1]), float(a[2]))


# Color con el brillo quitado: r, g, b divididos por su suma.
static func _croma(c: Color) -> Vector3:
	var t := maxf(c.r + c.g + c.b, 0.001)
	return Vector3(c.r, c.g, c.b) / t


static func _igual(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 1e-4 and absf(a.g - b.g) < 1e-4 and absf(a.b - b.b) < 1e-4


func _cuerpo(p: Node3D) -> ShaderMaterial:
	var cont: Node = p.visual_pivot.get_node("PlanetMesh")
	for h in cont.get_children():
		if h is MeshInstance3D and h.name != "Clouds" and h.name != "Atmosphere":
			return h.material_override
	return null


func _nubes(p: Node3D) -> ShaderMaterial:
	return (p.visual_pivot.get_node("PlanetMesh/Clouds") as MeshInstance3D).material_override


func _comprueba_todo() -> void:
	print("--- El perfil llega ---")
	comprueba("node da el perfil de la receta", not _perfil.is_empty())
	if _perfil.is_empty():
		return
	comprueba("el planeta generado lo carga", not _gen.perfil.is_empty())
	comprueba("el hecho a mano no tiene", _mano.perfil.is_empty())

	var col: Dictionary = _perfil["colores"]
	var llano := _c(col["lowland_color"])
	var cielo := _c(_perfil["cielo"][0])
	var nb: Dictionary = _perfil["nubes"]

	print("--- Todas las capas del generado salen del perfil ---")
	var cuerpo := _cuerpo(_gen)
	comprueba("cuerpo: el llano es el del perfil", cuerpo != null and _igual(cuerpo.get_shader_parameter("lowland_color"), llano))
	comprueba("cuerpo: el agua tambien", cuerpo != null and _igual(cuerpo.get_shader_parameter("shallow_water_color"), _c(col["shallow_water_color"])))
	comprueba("cuerpo: la nieve es la del perfil", cuerpo != null and absf(float(cuerpo.get_shader_parameter("snow_line")) - float(_perfil["snowLine"])) < 1e-5)
	comprueba("cuerpo: el cielo de la bruma es el del perfil", cuerpo != null and _igual(cuerpo.get_shader_parameter("atmo_color"), cielo))
	comprueba("cuerpo: la sombra de nubes usa su cobertura", cuerpo != null and absf(float(cuerpo.get_shader_parameter("cloud_coverage")) - float(nb["cobertura"])) < 1e-5)
	var parche: ShaderMaterial = _gen.planet_surface._material if _gen.planet_surface else null
	comprueba("parche de superficie: mismo llano que la esfera", parche != null and _igual(parche.get_shader_parameter("lowland_color"), llano))
	comprueba("parche: la vegetacion se tiñe con el (bosque)", parche != null and _igual(parche.get_shader_parameter("forest_color"), _c(col["forest_color"])))
	var nubes := _nubes(_gen)
	comprueba("nubes: cobertura del perfil", absf(float(nubes.get_shader_parameter("coverage")) - float(nb["cobertura"])) < 1e-5)
	comprueba("nubes: color del perfil", _igual(nubes.get_shader_parameter("cloud_color"), _c(nb["color"])))
	comprueba("nubes: su bruma con el cielo del perfil", _igual(nubes.get_shader_parameter("atmo_color"), cielo))
	comprueba("atmosfera: cielo del perfil", _gen._atmo_mat != null and _igual(_gen._atmo_mat.get_shader_parameter("atmo_color"), cielo))
	comprueba("atmosfera: atardecer del perfil", _gen._atmo_mat != null and _igual(_gen._atmo_mat.get_shader_parameter("sunset_color"), _c(_perfil["cielo"][1])))
	comprueba("el tinte del cielo parte del cielo del perfil", _igual(_gen._atmo_color_base, cielo))
	# El aire del halo fisico: el de la receta en el generado, el de su tipo
	# en los hechos a mano (ShipController.AIRE_TIPO).
	var aire_p: Dictionary = _perfil.get("aire", {})
	comprueba("atmosfera: el aire viene en el perfil", aire_p.has("espesor") and aire_p.has("aerosoles") and aire_p.has("ozono"))
	comprueba("atmosfera: espesor, aerosoles y ozono del perfil", _gen._atmo_mat != null
		and absf(_num(_gen._atmo_mat.get_shader_parameter("rayleigh_espesor")) - float(aire_p.get("espesor", -1))) < 1e-5
		and absf(_num(_gen._atmo_mat.get_shader_parameter("aerosoles")) - float(aire_p.get("aerosoles", -1))) < 1e-5
		and absf(_num(_gen._atmo_mat.get_shader_parameter("ozono")) - float(aire_p.get("ozono", -1))) < 1e-5)
	var SCs = load("res://scripts/ShipController.gd")
	comprueba("atmosfera: el hecho a mano lleva el aire de su tipo", _mano._atmo_mat != null
		and absf(_num(_mano._atmo_mat.get_shader_parameter("aerosoles")) - float(SCs.AIRE_TIPO["default"]["aerosoles"])) < 1e-5)
	comprueba("atmosfera: el cañon a mano lleva el aire de cañon", _canon._atmo_mat != null
		and absf(_num(_canon._atmo_mat.get_shader_parameter("aerosoles")) - float(SCs.AIRE_TIPO["canyon"]["aerosoles"])) < 1e-5)

	print("--- Lo que se deriva fuera del shader ---")
	comprueba("linea de nieve = la del shader", absf(_gen.linea_nieve() - float(_perfil["snowLine"])) < 1e-5,
		"%.3f" % _gen.linea_nieve())
	var amb: Dictionary = _gen.paleta_ambiente()
	var verde_mano: Color = Ambiente.PALETA["verde"]["niebla"]
	var verde_gen: Color = amb["verde"]["niebla"] if amb.has("verde") else verde_mano
	# Cromaticidades, no tonos sueltos: la primera version giraba el tono y
	# daba niebla AMARILLA sobre un bosque rosa; "ha cambiado de tono" lo
	# daba por bueno. Lo que hay que pedir es que se PAREZCA a su suelo.
	# La medida: la niebla de serie guarda una distancia DISEÑADA con su
	# propio suelo de serie (es verde azulada, no verde). La del generado
	# tiene que quedar a esa misma distancia de SU suelo, no mas lejos; y
	# desde luego mas cerca de el que la niebla de serie.
	var llano_serie: Color = load("res://scripts/ShipController.gd").paleta_suelo("terrestrial")["lowland_color"]
	var diseno := _croma(verde_mano).distance_to(_croma(llano_serie))
	var a_su_suelo := _croma(verde_gen).distance_to(_croma(llano))
	var la_de_serie := _croma(verde_mano).distance_to(_croma(llano))
	comprueba("la niebla del bosque queda de su bosque lo que la de serie del suyo",
		a_su_suelo <= diseno * 1.15 and a_su_suelo < la_de_serie,
		"%.3f (de serie: %.3f del suyo, %.3f de este)" % [a_su_suelo, diseno, la_de_serie])
	var calima_mano: Color = Ambiente.PALETA["verde"]["calima"]
	var calima_gen: Color = amb["verde"]["calima"] if amb.has("verde") else calima_mano
	comprueba("la calima del bosque sigue a su bosque",
		_croma(calima_gen).distance_to(_croma(llano)) < _croma(calima_mano).distance_to(_croma(llano)),
		"%.3f frente a %.3f" % [_croma(calima_gen).distance_to(_croma(llano)), _croma(calima_mano).distance_to(_croma(llano))])
	# La calima es un TINTE sobre el cielo del planeta (planet_biomes.gdshader,
	# HAZE_NEUTRO): si solo cambia el cielo, no debe moverse, o el cambio de
	# cielo se aplicaria dos veces. La niebla cercana si lo sigue un poco.
	var solo_cielo: Dictionary = Ambiente.deriva_paleta(load("res://scripts/ShipController.gd").paleta_suelo("terrestrial"),
		load("res://scripts/ShipController.gd").paleta_suelo("terrestrial"), false, cielo, Color(0.22, 0.55, 1.0))
	var c_quieta: Color = solo_cielo["verde"]["calima"]
	comprueba("si solo cambia el cielo, la calima no se mueve",
		_igual(c_quieta, calima_mano), "%s frente a %s" % [c_quieta, calima_mano])
	comprueba("y la niebla cercana si lo nota",
		not _igual(solo_cielo["verde"]["niebla"], verde_mano))
	comprueba("y conserva la densidad del bioma", amb.has("verde") and float(amb["verde"]["densidad"]) == float(Ambiente.PALETA["verde"]["densidad"]))

	# La nave del jugador sobre el planeta generado: el ambiente usa su aire.
	_nave._planeta_actitud = _gen
	_nave.is_in_atmosphere = true
	_nave.arriba_servidor = Vector3(0.3, 0.8, 0.5).normalized()
	_nave.altitude = 40
	_nave._t_ambiente = 0.0
	_nave.actualiza_ambiente(0.1)
	comprueba("el ambiente de la nave recibe el aire del planeta",
		_nave.ambiente != null and _nave.ambiente._paleta_planeta == amb)

	print("--- Sin perfil, todo como siempre ---")
	var SC = load("res://scripts/ShipController.gd")
	var base: Dictionary = SC.paleta_suelo("terrestrial")
	var igual := true
	for k in base:
		if typeof(base[k]) == TYPE_COLOR:
			igual = igual and _igual(_mano.paleta()[k], base[k])
		else:
			igual = igual and float(_mano.paleta()[k]) == float(base[k])
	comprueba("hecho a mano: paleta = la de su tipo", igual)
	comprueba("hecho a mano: cielo = el de su tipo", _igual(_mano.cielo()[0], SC.colores_cielo("terrestrial")[0]))
	comprueba("hecho a mano: nubes de siempre", float(_mano.nubes()["cobertura"]) == 0.55)
	comprueba("hecho a mano: sin aire derivado", _mano.paleta_ambiente().is_empty())
	var cuerpo_m := _cuerpo(_mano)
	comprueba("hecho a mano: su esfera con la paleta de su tipo",
		cuerpo_m != null and _igual(cuerpo_m.get_shader_parameter("lowland_color"), base["lowland_color"]))
	comprueba("cañon: la linea de nieve es la del shader (1,3), no 0,70",
		absf(_canon.linea_nieve() - 1.3) < 1e-5, "%.2f" % _canon.linea_nieve())

	print("--- La derivacion del aire con la paleta de serie no mueve nada ---")
	var ident: Dictionary = Ambiente.deriva_paleta(base, base, false)
	var maximo := 0.0
	for bioma in ident:
		for campo in ["niebla", "calima"]:
			var a: Color = ident[bioma][campo]
			var b: Color = Ambiente.PALETA[bioma][campo]
			maximo = maxf(maximo, maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))))
	comprueba("identidad: sale PALETA exacta", ident.size() == 5 and maximo < 1e-3, "error %.5f" % maximo)
	var volc: Dictionary = Ambiente.deriva_paleta(SC.paleta_suelo("volcanic"), SC.paleta_suelo("volcanic"), true)
	comprueba("volcanico: el aire del mar sigue siendo el de la lava", not volc.has("agua"))
	_terminado = true
