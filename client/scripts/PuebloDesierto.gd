extends Node3D

# ============================================================
#  PUEBLO DEL DESIERTO
#
#  Monta el pueblo de un puesto de carga de un planeta arido o de cañones.
#  El plano lo genera el servidor (server/pueblos.js) y llega dentro del
#  puesto (`plano`); aqui solo se dibuja y se anima. Las piezas son las de
#  tools/blender_pueblo_kit.py (res://assets/pueblo) y sus cajas solidas y
#  anclas salen de kit.json, la copia de server/pueblo_kit.json.
#
#  Este nodo es hijo del holder de PuestosCarga (marco local del puesto:
#  origen a la cota del allanado, y arriba). NO hay losa: la plaza la allana
#  el terreno (PlanetSurface._nivela_casas, con los mismos datos que el
#  servidor) y cada pieza ya trae su altura y su zocalo.
#
#  Lo que dibuja:
#   - las piezas, una MultiMesh por modelo, con el material de polvo de las
#     bases (base_desierto.gdshader): manchas, chorretones y arena al pie;
#   - zocalos de barro donde el terreno baja bajo una casa;
#   - la tierra pisada de la plaza y las calles (mas oscura que la arena);
#   - cables, guirnaldas de farolillos y lonas tendidas de lado a lado;
#   - las balizas de la pista y la luz de estado de cada bahia (las anima
#     PuestosCarga: metas "balizas" y "luces_bahia" del holder);
#   - luces calidas de noche (de dia no se notan y cuestan);
#   - la vida: puesteros tras sus puestos, gente paseando por la calle
#     mayor y trineos de carga yendo y viniendo. Solo cerca de la camara.
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const LOCAL := preload("res://scripts/LocalPueblo.gd")
const RUTA := "res://assets/pueblo/"
const KIT := "res://assets/pueblo/kit.json"
# Las bases polares de los planetas helados (server/pueblos_nieve.js): piezas pn_ con su
# propio kit (tools/blender_pueblo_nieve_kit.py). Este mismo script las monta.
const RUTA_NIEVE := "res://assets/pueblo_nieve/"
const KIT_NIEVE := "res://assets/pueblo_nieve/kit.json"
# Los pueblos de los planetas templados (server/pueblos_templado.js, 16/10/2026): piezas pt_
# (tools/blender_pueblo_templado_kit.py), en tres maneras segun el sitio (bosque, costa, ladera).
const RUTA_TEMPLADO := "res://assets/pueblo_templado/"
const KIT_TEMPLADO := "res://assets/pueblo_templado/kit.json"
# Los pueblos de los planetas exoticos (server/pueblos_exotico.js, 17/10/2026): piezas pe_
# (tools/blender_pueblo_exotico_kit.py), el pantano alienigena de setas luminosas.
const RUTA_EXOTICO := "res://assets/pueblo_exotico/"
const KIT_EXOTICO := "res://assets/pueblo_exotico/kit.json"
# Los asentamientos del mar (server/pueblos_mar.js, 17/10/2026): piezas pm_ (tools/blender_pueblo_mar_kit.py),
# plataformas flotantes con islas hexagonales, pasarelas, mercados y puertos.
const RUTA_MAR := "res://assets/pueblo_mar/"
const KIT_MAR := "res://assets/pueblo_mar/kit.json"
# Las terminales de viajeros (server/terminales.js, 03/11/2026): piezas tp_ (tools/blender_pueblo_terminal_kit.py),
# con la vegetacion de los otros kits y, en el mar, sus islas y barcos.
const RUTA_TERMINAL := "res://assets/terminal/"
const KIT_TERMINAL := "res://assets/terminal/kit.json"
const VIAJERO := preload("res://scripts/ViajeroSentado.gd")
# La gente que espera sentada en una terminal (anclas `sentado`: bancos, salas, domos)
const MAX_SENTADOS := 10
# Cada cuanto se pide el tablon de la terminal para sus pantallas de salidas (s)
const PIDE_TABLON_S := 20.0
# Las ruinas (RuinasPlaneta.gd, server/ruinas.js): mismo cargador de kits, prefijo ru_
const RUTA_RUINAS := "res://assets/ruinas/"
const KIT_RUINAS := "res://assets/ruinas/kit.json"
# Los hitos de entre punto y punto (HitosPlaneta.gd, server/hitos.js, 23/10/2026): ocho kits, uno por
# familia, cada uno con su prefijo (tools/blender_hitos_<familia>_kit.py).
const RUTA_HITOS := "res://assets/hitos/"
# El kit de los caminos y las caravanas (tools/blender_caminos_kit.py, CaminosPlaneta.gd).
const RUTA_CAMINOS := "res://assets/caminos/"
const HITOS := {"hn_": "naufragios", "ha_": "antenas", "hc_": "campamentos", "hm_": "mineria",
	"hx_": "antiguos", "hg_": "geologia", "hv_": "militar", "hs_": "ciencia", "hf_": "funcional"}
# Lo que flota y se mece con el mar (los barcos atracados o fondeados)
const FLOTA := ["pm_barca", "pm_lancha", "pm_remolcador", "pm_carguero"]
const SHADER := "res://shaders/base_desierto.gdshader"

# Piezas pequeñas: se dejan de dibujar lejos.
const LEJOS_ATREZO := 650.0
const ATREZO := ["pb_cajas", "pb_barriles", "pb_bidones", "pb_cofres", "pb_trineo", "pb_parabolica", "pb_antena",
	"pb_panel_solar", "pb_molino", "pb_tanque_techo", "pb_cajas_techo", "pb_farola", "pb_escombros",
	"pb_banco", "pb_alfombra", "pb_dig_", "pb_cartel", "pb_generador", "pb_arbusto", "pb_ranura", "pb_bahia",
	"pb_poste_baliza", "pb_puesto_",
	"pn_cajas", "pn_bidones", "pn_deposito", "pn_generador", "pn_farola", "pn_dig_", "pn_ranura", "pn_bahia",
	"pn_cristales", "pn_trineo", "pn_motos", "pn_paneles", "pn_mastil", "pn_rover",
	"pt_cajas", "pt_barriles", "pt_banco", "pt_lena", "pt_huerto", "pt_farola", "pt_baliza", "pt_dig_", "pt_ranura",
	"pt_bahia", "pt_generador", "pt_carro", "pt_rover", "pt_barca", "pt_lancha", "pt_paneles", "pt_mastil", "pt_arbusto",
	"pe_cajas", "pe_barriles", "pe_banco", "pe_cultivo", "pe_farol", "pe_baliza", "pe_dig_", "pe_ranura", "pe_bahia",
	"pe_generador", "pe_carro", "pe_rover", "pe_paneles", "pe_mastil", "pe_setas_", "pe_planta", "pe_hoja", "pe_juncos",
	"pe_nenufares", "pe_roca_c",
	"pm_cajas", "pm_barriles", "pm_banco", "pm_farola", "pm_baliza", "pm_dig_", "pm_ranura", "pm_bahia", "pm_generador",
	"pm_carro", "pm_salvavidas", "pm_terraza", "pm_parterre", "pm_carretilla", "pm_puesto_", "pm_carpa_", "pm_baranda",
	"pm_paneles", "pm_cinta", "pm_contenedor", "pm_barca", "pm_lancha"]
const MAX_LUCES := 20
# La vida del pueblo: cuando la camara esta a menos de esto (m) del centro.
const VIDA_CERCA := 230.0
const VIDA_LEJOS := 280.0
const MAX_PASEANTES := 6
const MAX_PUESTEROS := 8
# Cada persona (cuerpo con esqueleto y ropa) cuesta: mas alla de esto (m) de la
# camara se oculta y no se anima. Medido: 26 personas animadas costaban 20 fps.
const VE_GENTE := 48.0
# A partir de aqui (m) ya no proyectan sombra (cuatro cascadas por cuerpo).
const SOMBRA_GENTE := 22.0
const ATUENDOS := ["Nomada_Desierto", "Mercader", "Colono", "Carronero", "Contrabandista", "Tecnico",
	"Explorador", "Camarero_Cantina", "Minero_Asteroides"]
# En la nieve, ropa de abrigo
const ATUENDOS_NIEVE := ["Explorador_Hielo", "Soldado_Nieve", "Tecnico", "Minero_Asteroides", "Ingeniero_Droides",
	"Medico_Campana", "Piloto", "Colono"]
# En los templados, ropa de diario
const ATUENDOS_TEMPLADO := ["Colono", "Mercader", "Tecnico", "Explorador", "Piloto", "Camarero_Cantina",
	"Minero_Asteroides", "Ingeniero_Droides"]
# Cuantos respiraderos echan vaho a la vez (los mas cerca del centro)
const MAX_VAHOS := 10
# Lo pequeño de la nieve no proyecta sombra (no se nota y cuesta: hay muchas piezas)
const SIN_SOMBRA_NIEVE := ["pn_farola_baja", "pn_cajas", "pn_bidones", "pn_cristales", "pn_pasarela", "pn_deposito",
	"pn_generador", "pn_trineo", "pn_motos", "pn_paneles", "pn_mastil", "pn_farola",
	"pt_baliza", "pt_cajas", "pt_barriles", "pt_banco", "pt_lena", "pt_huerto", "pt_generador", "pt_carro", "pt_farola",
	"pt_barca", "pt_arbusto", "pt_muelle", "pt_pista",
	"pe_baliza", "pe_cajas", "pe_barriles", "pe_banco", "pe_cultivo", "pe_generador", "pe_carro", "pe_farol",
	"pe_setas_", "pe_planta", "pe_hoja", "pe_juncos", "pe_nenufares", "pe_pasarela", "pe_pista", "pe_charca",
		"pm_baliza", "pm_cajas", "pm_barriles", "pm_banco", "pm_salvavidas", "pm_dig_", "pm_ranura", "pm_bahia", "pm_baranda",
		"pm_pasarela", "pm_central", "pm_hex", "pm_muelle", "pm_parterre", "pm_cesped", "pm_terraza", "pm_barca", "pm_lancha"]
# Los arboles y las rocas de los pueblos, de lejos sueltos (los del planeta siguen)
const ARBOLES_PUEBLO := ["pn_pino", "pn_arbol", "pn_cristales", "pt_pino", "pt_abedul", "pt_frondoso", "pt_palmera",
	"pt_roca", "pe_cipres", "pe_pino", "pe_paraguas", "pe_seta_", "pe_cristal", "pe_roca", "pm_palmera"]
const LEJOS_ARBOLES := 900.0

# Que materiales del kit pasan al shader de polvo: [factor de albedo, suciedad, chorretones].
# Con el sol del juego un albedo de 0,5 ya sale blanco.
const SUCIOS := {
	"pb_adobe_blanco": [0.72, 0.5, 0.35], "pb_adobe_terracota": [0.74, 0.45, 0.4], "pb_adobe_ocre": [0.74, 0.45, 0.35],
	"pb_desconchon_b": [0.9, 0.25, 0.1], "pb_desconchon_t": [0.9, 0.25, 0.1], "pb_revoque_t": [0.85, 0.3, 0.1],
	"pb_piedra": [0.8, 0.55, 0.2], "pb_piedra_osc": [0.85, 0.5, 0.15],
	"pb_madera": [0.9, 0.3, 0.2], "pb_madera_osc": [0.95, 0.25, 0.2], "pb_madera_clara": [0.85, 0.35, 0.2],
	"pb_hormigon": [0.78, 0.45, 0.25], "pb_hormigon_osc": [0.85, 0.4, 0.2],
	"pb_metal": [0.75, 0.35, 0.3], "pb_metal_osc": [1.0, 0.25, 0.2], "pb_tubo": [0.9, 0.3, 0.35], "pb_oxido": [0.9, 0.3, 0.2],
	"pb_gris_tec": [0.75, 0.35, 0.3], "pb_blanco_tec": [0.68, 0.35, 0.3], "pb_naranja_tec": [0.8, 0.35, 0.3],
	"pb_verde_mil": [0.85, 0.35, 0.25],
	"pb_lona_crema": [0.72, 0.3, 0.12], "pb_lona_roja": [0.72, 0.3, 0.12], "pb_lona_azul": [0.72, 0.3, 0.12],
	"pb_lona_amarilla": [0.72, 0.3, 0.12], "pb_lona_naranja": [0.72, 0.3, 0.12], "pb_lona_verde": [0.72, 0.3, 0.12],
	"pb_lona_rosa": [0.72, 0.3, 0.12], "pb_lona_parda": [0.72, 0.3, 0.12],
	"pb_pintura": [0.8, 0.45, 0.0], "pb_pintura_blanca": [0.75, 0.45, 0.0],
	"pb_barro_cocido": [0.85, 0.3, 0.1],
	"pn_zocalo": [0.85, 0.35, 0.1],
	"pt_zocalo": [0.85, 0.4, 0.15],
	"pe_zocalo": [0.85, 0.4, 0.15],
}
const COLOR_LONA := {"roja": Color(0.62, 0.2, 0.14), "azul": Color(0.15, 0.38, 0.52),
	"amarilla": Color(0.78, 0.58, 0.13), "naranja": Color(0.76, 0.37, 0.13)}
const COLOR_FAROL := [Color(1.0, 0.25, 0.1), Color(1.0, 0.6, 0.12), Color(0.25, 0.55, 1.0), Color(1.0, 0.4, 0.1)]

# Color de los kits: desde el 04/11/2026 los scripts de Blender (blender_pueblo_kit.py, material())
# pasan a lineal el color sRGB que se escribe, y el glb llega bien. Antes se parcheaba aqui al
# cargar (COLOR_SRGB, 17/10/2026); los glb de antes estan en _copias/color_srgb_antes_2026-11-04.

static var _kit: Dictionary = {}
static var _mallas: Dictionary = {}
static var _shader: Shader = null
static var _ruido: NoiseTexture2D = null
static var _mats: Dictionary = {}

var plano: Dictionary = {}
## El puesto del que es este pueblo (lo pone PuestosCarga): para la cantina y la tienda.
var puesto_id := ""
var nombre_pueblo := ""
## La cantina y la tienda, que se visitan por dentro (LocalPueblo.gd).
var locales: Array = []
# Las piezas que son cantina o tienda (y sus variantes: pb_cantina_b...).
static var LOCALES: RegEx = null
# Las balizas de la pista y las luces de bahia (n -> MeshInstance3D): PuestosCarga.
var balizas: Array = []
var luces_bahia: Dictionary = {}
var _suelo: Callable
var _luces: Array = []
var _luciernagas: GPUParticles3D = null
var _de_dia := true
var _t := 0.0
var _t_sol := 0.0
# Vida
var _vida_on := false
var _gente: Array = []        # [{nodo, av, tipo, ...}]
var _trineos: Array = []      # [{nodo, ruta, largo, s, vel}]
var _precarga: Dictionary = {}  # ruta -> recurso (o null mientras carga)
var _listos: Array = []       # atuendos con la ropa ya cargada
var _pide_ropa := false
var _cola: Array = []         # gente por crear (una por cuadro)
# Los barcos que se mecen: [MultiMesh, indice, transform de reposo, fase]
var _flotan: Array = []


# ------------------------------------------------------------
#  Datos del kit
# ------------------------------------------------------------

static func kit() -> Dictionary:
	if _kit.is_empty():
		# los cuatro kits juntos: los prefijos (pb_, pn_, pt_, pe_) no se pisan
		var rutas := [KIT, KIT_NIEVE, KIT_TEMPLADO, KIT_EXOTICO, KIT_MAR, KIT_TERMINAL, KIT_RUINAS, RUTA_CAMINOS + "kit.json"]
		for fam in HITOS.values():
			rutas.append(RUTA_HITOS + fam + "/kit.json")
		for ruta in rutas:
			var f := FileAccess.open(ruta, FileAccess.READ)
			if f == null:
				continue
			var j = JSON.parse_string(f.get_as_text())
			if not (j is Dictionary):
				continue
			for k in j.keys():
				if k == "interior" and _kit.has(k) and _kit[k] is Dictionary and j[k] is Dictionary:
					# los kits de interior (pbi_, pti_): se juntan enganches y tenibles
					var a: Dictionary = _kit[k]
					var b: Dictionary = j[k]
					(a.get_or_add("enganche", {}) as Dictionary).merge(b.get("enganche", {}), true)
					var ten: Array = a.get_or_add("tenibles", [])
					for t in b.get("tenibles", []):
						if not t in ten:
							ten.append(t)
				elif _kit.has(k) and _kit[k] is Dictionary and j[k] is Dictionary:
					(_kit[k] as Dictionary).merge(j[k], true)
				else:
					_kit[k] = j[k]
	return _kit


static func malla(nombre: String) -> Mesh:
	if _mallas.has(nombre):
		return _mallas[nombre]
	var m: Mesh = null
	# pt_ y su interior pti_, en la carpeta del templado
	var ruta := (RUTA_NIEVE if nombre.begins_with("pn_") else (RUTA_TEMPLADO if nombre.begins_with("pt") else
		(RUTA_EXOTICO if nombre.begins_with("pe") else (RUTA_MAR if nombre.begins_with("pm_") else RUTA)))) + nombre + ".glb"
	if nombre.begins_with("ru_"):
		ruta = RUTA_RUINAS + nombre + ".glb"
	elif nombre.begins_with("tp_"):
		ruta = RUTA_TERMINAL + nombre + ".glb"
	elif nombre.begins_with("cm_"):
		ruta = RUTA_CAMINOS + nombre + ".glb"
	elif HITOS.has(nombre.substr(0, 3)):
		ruta = RUTA_HITOS + HITOS[nombre.substr(0, 3)] + "/" + nombre + ".glb"
	if ResourceLoader.exists(ruta):
		var esc = load(ruta)
		if esc is PackedScene:
			var inst: Node = (esc as PackedScene).instantiate()
			var mi := _primera_malla(inst)
			if mi and mi.mesh is ArrayMesh:
				m = _con_polvo(mi.mesh as ArrayMesh)
			elif mi:
				m = mi.mesh
			inst.free()
	_mallas[nombre] = m
	return m


static func _primera_malla(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for h in n.get_children():
		var r := _primera_malla(h)
		if r:
			return r
	return null


## de_kit: el material viene de un .glb de los kits (los zocalos lo hacen aqui y van con false;
## solo separa la cache).
static func material_polvo(orig: StandardMaterial3D, de_kit := true) -> Material:
	var nm := orig.resource_name
	if not SUCIOS.has(nm) and nm != "pb_barro" and nm != "pn_unido" and nm != "pn_unido_dentro" and nm != "pt_unido" and nm != "pe_unido" \
			and nm != "pm_unido" and nm != "ru_unido" and nm != "ht_unido" and nm != "tp_unido":
		return null
	var clave := nm if de_kit else nm + "#"
	if _mats.has(clave):
		return _mats[clave]
	if nm == "pn_unido_dentro":
		# Dentro de la cantina y la tienda de la nieve: ni nieve ni polvo al pie (el suelo es de
		# tablas); el color tal cual del vertice (lineal).
		var md := StandardMaterial3D.new()
		md.resource_name = nm
		md.vertex_color_use_as_albedo = true
		md.roughness = 0.85
		_mats[clave] = md
		return md
	if _shader == null:
		_shader = load(SHADER)
		_ruido = NoiseTexture2D.new()
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.012
		fn.fractal_octaves = 4
		_ruido.noise = fn
		_ruido.seamless = true
		_ruido.width = 256
		_ruido.height = 256
		_ruido.generate_mipmaps = true
	var cfg: Array = SUCIOS.get(nm, [1.0, 0.4, 0.3])
	var sm := ShaderMaterial.new()
	sm.resource_name = nm
	sm.shader = _shader
	var c := orig.albedo_color
	sm.set_shader_parameter("albedo", Color(c.r * cfg[0], c.g * cfg[0], c.b * cfg[0]))
	sm.set_shader_parameter("roughness", orig.roughness)
	sm.set_shader_parameter("metallic", orig.metallic)
	sm.set_shader_parameter("ruido", _ruido)
	sm.set_shader_parameter("suciedad", cfg[1])
	sm.set_shader_parameter("chorretones", cfg[2])
	# El barro tiene mas variacion de tono que el hormigon de las bases
	if nm.begins_with("pb_adobe"):
		sm.set_shader_parameter("variacion", 0.75)
	# El material unico del kit: color y suciedad por vertice
	if nm.begins_with("pn_"):
		sm.set_shader_parameter("nieve", true)
		sm.set_shader_parameter("variacion", 0.25)
		sm.set_shader_parameter("chorretones", 0.15)
	if nm == "pb_barro" or nm == "pn_unido" or nm == "pt_unido" or nm == "pe_unido" or nm == "pm_unido" or nm == "ru_unido" \
			or nm == "ht_unido" or nm == "tp_unido":
		sm.set_shader_parameter("color_vertice", true)
		sm.set_shader_parameter("roughness", 0.9)
		sm.set_shader_parameter("metallic", 0.0)
		sm.set_shader_parameter("variacion", 0.65)
		sm.set_shader_parameter("chorretones", 0.3)
	# Los templados: barro y musgo al pie en vez de arena, y menos chorreton (llueve y se lava)
	if nm.begins_with("pt_"):
		sm.set_shader_parameter("color_polvo", Color(0.30, 0.26, 0.18))
		sm.set_shader_parameter("variacion", 0.45)
		sm.set_shader_parameter("chorretones", 0.2)
	# Los exoticos: barro oscuro de pantano al pie
	if nm.begins_with("pe_"):
		sm.set_shader_parameter("color_polvo", Color(0.20, 0.17, 0.13))
		sm.set_shader_parameter("variacion", 0.4)
		sm.set_shader_parameter("chorretones", 0.25)
	# Las ruinas: tierra parda al pie y chorretones de oxido y de lluvia de años
	if nm == "ru_unido" or nm == "ht_unido":
		sm.set_shader_parameter("color_polvo", Color(0.30, 0.26, 0.20))
		sm.set_shader_parameter("variacion", 0.55)
		sm.set_shader_parameter("chorretones", 0.45)
	# Las terminales: recien pintadas, polvo gris claro al pie y casi sin chorretones
	if nm == "tp_unido":
		sm.set_shader_parameter("color_polvo", Color(0.58, 0.57, 0.54))
		sm.set_shader_parameter("variacion", 0.22)
		sm.set_shader_parameter("chorretones", 0.1)
	# El mar: salitre claro al pie y casi sin chorretones (todo esta recien pintado)
	if nm.begins_with("pm_"):
		sm.set_shader_parameter("color_polvo", Color(0.66, 0.68, 0.66))
		sm.set_shader_parameter("variacion", 0.25)
		sm.set_shader_parameter("chorretones", 0.12)
		sm.set_shader_parameter("pie_desde", -2.6)
	_mats[clave] = sm
	return sm


static func _con_polvo(am: ArrayMesh) -> ArrayMesh:
	var copia := am.duplicate() as ArrayMesh
	for s in range(copia.get_surface_count()):
		var mat := am.surface_get_material(s)
		if mat is StandardMaterial3D:
			var sm := material_polvo(mat as StandardMaterial3D)
			if sm:
				copia.surface_set_material(s, sm)
	return copia


static func transform_pieza(p: Dictionary) -> Transform3D:
	var s := float(p.get("s", 1.0))
	var b := Basis(Vector3.UP, -giro_de(p))
	# los tramos de tunel suben o bajan entre sus cupulas
	if p.has("inc"):
		b = b * Basis(Vector3.RIGHT, -float(p["inc"]))
	return Transform3D(b.scaled(Vector3(s, s, s)),
		Vector3(float(p.get("x", 0.0)), float(p.get("y", 0.0)), float(p.get("z", 0.0))))


## El giro de una pieza (rad, N->E): `a` si lo trae (giro libre, bases de la nieve), si no sus cuartos `r`.
static func giro_de(p: Dictionary) -> float:
	if p.has("a"):
		return float(p["a"])
	return float(int(p.get("r", 0))) * PI * 0.5


static func _rq(x: float, z: float, r: int) -> Vector2:
	for _i in range(((r % 4) + 4) % 4):
		var t := x
		x = -z
		z = t
	return Vector2(x, z)


## Las cajas solidas de una pieza puesta (la misma cuenta que Pueblos.cajasDe):
## [centro, medidas, giro] en el marco del pueblo (medidas en los ejes de la pieza,
## que va girada `giro` rad; en las de cuartos de vuelta ya vienen alineadas y giro 0).
static func cajas_de(p: Dictionary) -> Array:
	var out := []
	var s := float(p.get("s", 1.0))
	var n := str(p.get("n", ""))
	var c0 := Vector3(float(p.get("x", 0.0)), float(p.get("y", 0.0)), float(p.get("z", 0.0)))
	var cim := float(p.get("cim", 0.0))
	var h: Array = (kit().get("huellas", {}) as Dictionary).get(n, [2, 2])
	if p.has("a"):
		var a := float(p["a"])
		var bas := Basis(Vector3.UP, -a)
		if cim > 0.0:
			out.append([c0 + Vector3(0.0, -cim * 0.5, 0.0), Vector3(float(h[0]) * s, cim, float(h[1]) * s), a])
		for c in (kit().get("piezas", {}) as Dictionary).get(n, []):
			var l := bas * Vector3(float(c[0]) * s, float(c[1]) * s, float(c[2]) * s)
			out.append([c0 + l, Vector3(float(c[3]) * s, float(c[4]) * s, float(c[5]) * s), a])
		return out
	var r := int(p.get("r", 0)) % 4
	if cim > 0.0:
		var w := (float(h[1]) if r % 2 == 1 else float(h[0])) * s
		var d := (float(h[0]) if r % 2 == 1 else float(h[1])) * s
		out.append([c0 + Vector3(0.0, -cim * 0.5, 0.0), Vector3(w, cim, d), 0.0])
	for c in (kit().get("piezas", {}) as Dictionary).get(n, []):
		var q := _rq(float(c[0]) * s, float(c[2]) * s, r)
		var sx := float(c[3])
		var sz := float(c[5])
		if r % 2 == 1:
			var t := sx
			sx = sz
			sz = t
		out.append([c0 + Vector3(q.x, float(c[1]) * s, q.y), Vector3(sx * s, float(c[4]) * s, sz * s), 0.0])
	return out


# ------------------------------------------------------------
#  Montaje
# ------------------------------------------------------------

## Monta el plano. `suelo(x, z)` da la cota local del terreno (ya allanado):
## la usan la tierra pisada y la vida.
# Los sitios de las anclas `sentado` que ya ocupa gente de la terminal (los demas, libres para
# los viajeros que esperan embarcar: ViajerosCabina, fase 3 de pasajeros).
var _sentados_vecinos: Array = []

## Los sitios para sentarse libres al aire libre (bancos, asientos, marquesinas; no dentro de las
## salas: de alli no se sale andando en linea recta): [x, y, z, giro] en el marco del pueblo.
func sitios_libres() -> Array:
	var out: Array = []
	for s in (plano.get("vida", {}) as Dictionary).get("sentados", []):
		if not s in _sentados_vecinos and (s as Array).size() > 4 and int(s[4]) == 1:
			out.append(s)
	return out


## La altura del suelo del pueblo en (x, z), o NAN.
func suelo_en(x: float, z: float) -> float:
	return float(_suelo.call(x, z)) if _suelo.is_valid() else NAN


func monta(p_plano: Dictionary, suelo: Callable) -> void:
	add_to_group("pueblos_montados")
	plano = p_plano
	_suelo = suelo
	name = "Pueblo"
	_monta_piezas()
	_monta_zocalos()
	_monta_colision()
	_monta_pisada()
	_monta_cables()
	_monta_balizas()
	_monta_luces()
	_monta_vaho()
	if es_exotico():
		_monta_luciernagas()
	if es_terminal():
		_monta_pantallas()
	if OS.get_environment("SIN_LOCALES") == "":
		_monta_locales()


## La cantina y la tienda: huecas en el kit, con la sala y lo de dentro en LocalPueblo.gd.
func _monta_locales() -> void:
	if LOCALES == null:
		LOCALES = RegEx.create_from_string("^p[bntem]_(cantina|tienda)(_[a-z])?$")
	for p in plano.get("piezas", []):
		if p is Dictionary and LOCALES.search(str(p.get("n", ""))) != null:
			var l: Node3D = LOCAL.new()
			l.puesto_id = puesto_id
			l.nombre_pueblo = nombre_pueblo
			add_child(l)
			l.monta(p, self)
			locales.append(l)


func _es_atrezo(n: String) -> bool:
	for a in ATREZO:
		if n.begins_with(a):
			return true
	return false


func _monta_piezas() -> void:
	var grupos: Dictionary = {}
	for p in plano.get("piezas", []):
		if p is Dictionary:
			var n := str(p.get("n", ""))
			if not grupos.has(n):
				grupos[n] = []
			grupos[n].append(transform_pieza(p))
	for n in grupos.keys():
		var m := malla(n)
		if m == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		var lista: Array = grupos[n]
		mm.instance_count = lista.size()
		var flota := FLOTA.any(func(q): return n.begins_with(q))
		for i in range(lista.size()):
			mm.set_instance_transform(i, lista[i])
			if flota:
				_flotan.append([mm, i, lista[i], randf() * TAU])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = n
		mmi.multimesh = mm
		if _es_atrezo(n):
			mmi.visibility_range_end = LEJOS_ATREZO
			mmi.visibility_range_end_margin = 80.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			# las piezas pequeñas no proyectan sombra: no se nota y cuesta
			if n.begins_with("pb_dig_") or n.begins_with("pb_ranura") or n.begins_with("pb_bahia") \
					or n.begins_with("pn_dig_") or n.begins_with("pn_ranura") or n.begins_with("pn_bahia") \
					or n.begins_with("pt_dig_") or n.begins_with("pt_ranura") or n.begins_with("pt_bahia") \
					or n.begins_with("pe_dig_") or n.begins_with("pe_ranura") or n.begins_with("pe_bahia"):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if n == "pb_pista" or n == "pn_pista" or SIN_SOMBRA_NIEVE.any(func(q): return n.begins_with(q)):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# los pinos y las rocas, de lejos sueltos (los del planeta siguen)
		if ARBOLES_PUEBLO.any(func(q): return n.begins_with(q)):
			mmi.visibility_range_end = LEJOS_ARBOLES
			mmi.visibility_range_end_margin = 60.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if OS.get_environment("PUEBLO_SIN_SOMBRA") != "":
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi, true)


## Zocalos de barro donde el terreno baja bajo una casa: una caja de la huella,
## de la pieza hacia abajo, un pelo mas estrecha para no asomar por las esquinas.
func _monta_zocalos() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hay := false
	var huellas: Dictionary = kit().get("huellas", {})
	for p in plano.get("piezas", []):
		if not (p is Dictionary) or float(p.get("cim", 0.0)) <= 0.0:
			continue
		var h: Array = huellas.get(str(p.get("n", "")), [2, 2])
		var w := float(h[0]) * 0.97
		var d := float(h[1]) * 0.97
		var c := Vector3(float(p.get("x", 0.0)), float(p.get("y", 0.0)), float(p.get("z", 0.0)))
		_caja(st, Vector3(-w * 0.5, -float(p.get("cim", 0.0)), -d * 0.5), Vector3(w * 0.5, 0.05, d * 0.5),
			Transform3D(Basis(Vector3.UP, -giro_de(p)), c))
		hay = true
	if not hay:
		return
	st.generate_normals()
	var m := st.commit()
	var base := StandardMaterial3D.new()
	if es_nieve():
		base.resource_name = "pn_zocalo"
		base.albedo_color = Color(0.32, 0.34, 0.38)
	elif es_templado():
		base.resource_name = "pt_zocalo"
		base.albedo_color = Color(0.42, 0.41, 0.40)
	elif es_exotico():
		base.resource_name = "pe_zocalo"
		base.albedo_color = Color(0.22, 0.23, 0.25)
	else:
		base.resource_name = "pb_piedra_osc"
		base.albedo_color = Color(0.5, 0.4, 0.3)
	base.roughness = 0.95
	m.surface_set_material(0, material_polvo(base, false))
	var zm := MeshInstance3D.new()
	zm.name = "Zocalos"
	zm.mesh = m
	add_child(zm)


static func _caja(st: SurfaceTool, a: Vector3, b: Vector3, tr := Transform3D.IDENTITY) -> void:
	var v := [tr * Vector3(a.x, a.y, a.z), tr * Vector3(b.x, a.y, a.z), tr * Vector3(b.x, a.y, b.z), tr * Vector3(a.x, a.y, b.z),
		tr * Vector3(a.x, b.y, a.z), tr * Vector3(b.x, b.y, a.z), tr * Vector3(b.x, b.y, b.z), tr * Vector3(a.x, b.y, b.z)]
	for q in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7]]:
		st.add_vertex(v[q[0]])
		st.add_vertex(v[q[1]])
		st.add_vertex(v[q[2]])
		st.add_vertex(v[q[0]])
		st.add_vertex(v[q[2]])
		st.add_vertex(v[q[3]])


func _monta_colision() -> void:
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Estructura"
	for p in plano.get("piezas", []):
		if not (p is Dictionary):
			continue
		for c in cajas_de(p):
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(maxf(c[1].x, 0.05), maxf(c[1].y, 0.05), maxf(c[1].z, 0.05))
			cs.shape = box
			cs.position = c[0]
			if float(c[2]) != 0.0:
				cs.basis = Basis(Vector3.UP, -float(c[2]))
			cuerpo.add_child(cs)
	add_child(cuerpo)


## Tierra pisada: una rejilla de 1,5 m sobre el terreno en cada rectangulo de
## `suelos`, que se funde con la arena por los bordes (alfa por vertice).
func _monta_pisada() -> void:
	var suelos: Array = plano.get("suelos", [])
	if suelos.is_empty() or not _suelo.is_valid():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ruido := FastNoiseLite.new()
	ruido.seed = int(plano.get("semilla", 1)) % 10000
	ruido.frequency = 0.09
	var paso := 1.5
	for s in suelos:
		var cx := float(s[0])
		var cz := float(s[1])
		var w := float(s[2])
		var d := float(s[3])
		# (las de la nieve pueden ir giradas: el corro de la plataforma)
		var gs := float(s[4]) if s.size() > 4 else 0.0
		var bs := Basis(Vector3.UP, -gs)
		var nx := maxi(2, int(ceil(w / paso)))
		var nz := maxi(2, int(ceil(d / paso)))
		var pts: Array = []
		for j in range(nz + 1):
			var fila: Array = []
			for i in range(nx + 1):
				var x := cx - w * 0.5 + w * float(i) / float(nx)
				var z := cz - d * 0.5 + d * float(j) / float(nz)
				var borde := minf(minf(x - (cx - w * 0.5), (cx + w * 0.5) - x), minf(z - (cz - d * 0.5), (cz + d * 0.5) - z))
				var a := clampf(borde / 3.0 + ruido.get_noise_2d(x, z) * 0.7, 0.0, 1.0) * 0.6
				if gs != 0.0:
					var q := bs * Vector3(x - cx, 0.0, z - cz)
					x = cx + q.x
					z = cz + q.z
				fila.append([Vector3(x, float(_suelo.call(x, z)) + 0.12, z), a])
			pts.append(fila)
		for j in range(nz):
			for i in range(nx):
				var q := [pts[j][i], pts[j][i + 1], pts[j + 1][i + 1], pts[j + 1][i]]
				for k in [0, 2, 1, 0, 3, 2]:
					var v: Array = q[k]
					st.set_color(Color(1, 1, 1, float(v[1])))
					st.set_normal(Vector3.UP)
					st.add_vertex(v[0])
	var mat := StandardMaterial3D.new()
	# tierra pisada en el desierto; nieve pisada y sucia en la nieve
	mat.albedo_color = Color(0.50, 0.55, 0.64) if es_nieve() else (Color(0.36, 0.27, 0.17) if es_templado() else
		(Color(0.25, 0.19, 0.13) if es_exotico() else Color(0.40, 0.28, 0.17)))
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = -1
	var mi := MeshInstance3D.new()
	mi.name = "TierraPisada"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 1500.0
	add_child(mi)


## Cables, guirnaldas de farolillos y lonas tendidas: catenarias entre dos anclas.
func _monta_cables() -> void:
	var cables: Array = plano.get("cables", [])
	if cables.is_empty():
		return
	var st_c := SurfaceTool.new()
	st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_f := SurfaceTool.new()
	st_f.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l := SurfaceTool.new()
	st_l.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hay_c := false
	var hay_f := false
	var hay_l := false
	for c in cables:
		var a := Vector3(float(c["a"][0]), float(c["a"][1]), float(c["a"][2]))
		var b := Vector3(float(c["b"][0]), float(c["b"][1]), float(c["b"][2]))
		var caida := float(c.get("caida", 1.0))
		var pts: Array = []
		for j in range(17):
			var f := float(j) / 16.0
			pts.append(a.lerp(b, f) - Vector3(0.0, caida * 4.0 * f * (1.0 - f), 0.0))
		var tipo := str(c.get("t", "cable"))
		if tipo == "lona":
			var col: Color = COLOR_LONA.get(str(c.get("c", "")), Color(0.7, 0.6, 0.4))
			var lado := (b - a).cross(Vector3.UP).normalized() * 0.7
			for j in range(16):
				var p0: Vector3 = pts[j]
				var p1: Vector3 = pts[j + 1]
				st_l.set_color(col)
				for v in [p0 - lado, p1 - lado, p1 + lado, p0 - lado, p1 + lado, p0 + lado]:
					st_l.add_vertex(v)
			hay_l = true
			continue
		for j in range(16):
			_tubo(st_c, pts[j], pts[j + 1], 0.022)
		hay_c = true
		if tipo == "guirnalda":
			for j in range(1, 16, 2):
				var p: Vector3 = pts[j]
				var col2: Color = COLOR_FAROL[(j / 2) % COLOR_FAROL.size()]
				st_f.set_color(col2)
				_tubo(st_f, p, p - Vector3(0, 0.12, 0), 0.008)
				_farolillo(st_f, p - Vector3(0, 0.38, 0), col2)
				hay_f = true
	if hay_c:
		var mc := StandardMaterial3D.new()
		mc.albedo_color = Color(0.05, 0.05, 0.05)
		mc.roughness = 0.8
		_anade_malla("Cables", st_c, mc, 700.0)
	if hay_f:
		var mf := StandardMaterial3D.new()
		mf.vertex_color_use_as_albedo = true
		mf.emission_enabled = true
		mf.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mf.emission = Color(1, 1, 1)
		mf.emission_energy_multiplier = 1.4
		mf.roughness = 0.5
		_anade_malla("Farolillos", st_f, mf, 700.0)
	if hay_l:
		var ml := StandardMaterial3D.new()
		ml.vertex_color_use_as_albedo = true
		ml.cull_mode = BaseMaterial3D.CULL_DISABLED
		ml.roughness = 0.95
		_anade_malla("Lonas", st_l, ml, 900.0)


func _anade_malla(nombre: String, st: SurfaceTool, mat: Material, lejos: float) -> void:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = nombre
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.visibility_range_end = lejos
	add_child(mi)


static func _tubo(st: SurfaceTool, p0: Vector3, p1: Vector3, r: float) -> void:
	var d := p1 - p0
	if d.length() < 0.001:
		return
	var u := d.normalized()
	var aux := Vector3.UP if absf(u.y) < 0.9 else Vector3.RIGHT
	var v1 := u.cross(aux).normalized() * r
	var v2 := u.cross(v1).normalized() * r
	var ar := [v1, v2, -v1, -v2]
	for k in range(4):
		var a: Vector3 = ar[k]
		var b: Vector3 = ar[(k + 1) % 4]
		for v in [p0 + a, p1 + a, p1 + b, p0 + a, p1 + b, p0 + b]:
			st.add_vertex(v)


## Farolillo de papel: un octaedro estirado con tapas oscuras (del color, que el
## material hace brillar).
static func _farolillo(st: SurfaceTool, c: Vector3, col: Color) -> void:
	var h := 0.24
	var r := 0.14
	var anillo: Array = []
	for k in range(6):
		var t := TAU * float(k) / 6.0
		anillo.append(c + Vector3(cos(t) * r, 0.0, sin(t) * r))
	var arriba := c + Vector3(0, h, 0)
	var abajo := c - Vector3(0, h, 0)
	st.set_color(col)
	for k in range(6):
		var a: Vector3 = anillo[k]
		var b: Vector3 = anillo[(k + 1) % 6]
		for v in [arriba, b, a, abajo, a, b]:
			st.add_vertex(v)


## ¿Es una base polar (pueblos_nieve.js)?
func es_nieve() -> bool:
	return str(plano.get("estilo", "")) == "nieve"


## ¿Es un pueblo templado (pueblos_templado.js)?
func es_templado() -> bool:
	return str(plano.get("estilo", "")) == "templado"


## ¿Es un asentamiento del mar (pueblos_mar.js), o una terminal flotante?
func es_mar() -> bool:
	return str(plano.get("estilo", "")) == "mar" or str(plano.get("variante", "")) == "mar"


## ¿Es una terminal de viajeros (terminales.js)?
func es_terminal() -> bool:
	return str(plano.get("estilo", "")) == "terminal"


## ¿Es un pueblo exotico, de pantano (pueblos_exotico.js)?
func es_exotico() -> bool:
	return str(plano.get("estilo", "")) == "exotico"


static var _mat_vaho: StandardMaterial3D = null

## Vaho de los respiraderos, generadores y escapes (anclas `humo` del kit de la nieve): unas
## pocas bocanadas blancas que suben y se deshacen. Solo los mas cerca del centro, y de cerca.
func _monta_vaho() -> void:
	var hs: Array = (plano.get("humos", []) as Array).duplicate()
	if hs.is_empty() or OS.get_environment("PUEBLO_SIN_VAHO") != "":
		return
	hs.sort_custom(func(a, b): return Vector2(a[0], a[2]).length() < Vector2(b[0], b[2]).length())
	if _mat_vaho == null:
		_mat_vaho = StandardMaterial3D.new()
		_mat_vaho.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_mat_vaho.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_vaho.vertex_color_use_as_albedo = true
		_mat_vaho.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_vaho.cull_mode = BaseMaterial3D.CULL_DISABLED
		var rg := Gradient.new()
		rg.set_color(0, Color(1, 1, 1, 1))
		rg.set_color(1, Color(1, 1, 1, 0))
		var tx := GradientTexture2D.new()
		tx.gradient = rg
		tx.fill = GradientTexture2D.FILL_RADIAL
		tx.fill_from = Vector2(0.5, 0.5)
		tx.fill_to = Vector2(1.0, 0.5)
		_mat_vaho.albedo_texture = tx
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.material = _mat_vaho
	for h in hs.slice(0, MAX_VAHOS):
		var p := GPUParticles3D.new()
		p.name = "Vaho"
		p.position = Vector3(float(h[0]), float(h[1]), float(h[2]))
		p.amount = 10
		p.lifetime = 4.5
		p.preprocess = 4.5
		p.local_coords = true
		p.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 14, 12))
		p.visibility_range_end = 260.0
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 10.0
		pm.initial_velocity_min = 0.8
		pm.initial_velocity_max = 1.5
		pm.gravity = Vector3(0.35, 0.25, 0.1)
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.15
		pm.scale_min = 0.7
		pm.scale_max = 1.1
		var curva := Curve.new()
		curva.add_point(Vector2(0.0, 0.4))
		curva.add_point(Vector2(1.0, 3.0))
		var ct := CurveTexture.new()
		ct.curve = curva
		pm.scale_curve = ct
		var grad := Gradient.new()
		grad.set_color(0, Color(0.95, 0.97, 1.0, 0.0))
		grad.set_color(1, Color(0.95, 0.97, 1.0, 0.0))
		grad.add_point(0.12, Color(0.95, 0.97, 1.0, 0.45))
		grad.add_point(0.55, Color(0.92, 0.95, 1.0, 0.2))
		var gt := GradientTexture1D.new()
		gt.gradient = grad
		pm.color_ramp = gt
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		p.process_material = pm
		p.draw_pass_1 = q
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)


## Luciernagas del pantano (laminas 6, 10 y 12): puntitos verdes y ambar que flotan
## despacio por la plaza y entre las setas. Un solo emisor; solo de cerca.
func _monta_luciernagas() -> void:
	if OS.get_environment("PUEBLO_SIN_LUCIERNAGAS") != "":
		return
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	var rg := Gradient.new()
	rg.set_color(0, Color(1, 1, 1, 1))
	rg.set_color(1, Color(1, 1, 1, 0))
	var tx := GradientTexture2D.new()
	tx.gradient = rg
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(0.5, 0.5)
	tx.fill_to = Vector2(1.0, 0.5)
	mat.albedo_texture = tx
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	q.material = mat
	var p := GPUParticles3D.new()
	p.name = "Luciernagas"
	p.position = Vector3(0.0, float((plano.get("pista", {}) as Dictionary).get("centro", [0, 0, 0])[1]) + 2.5, 0.0)
	p.amount = 140
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.local_coords = true
	p.visibility_aabb = AABB(Vector3(-60, -4, -60), Vector3(120, 12, 120))
	p.visibility_range_end = 220.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_radius = 46.0
	pm.emission_ring_inner_radius = 21.0
	pm.emission_ring_height = 3.5
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.45
	pm.gravity = Vector3.ZERO
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_speed_random = 0.4
	var grad := Gradient.new()
	grad.set_color(0, Color(0.7, 1.0, 0.35, 0.0))
	grad.set_color(1, Color(1.0, 0.8, 0.3, 0.0))
	grad.add_point(0.2, Color(0.75, 1.0, 0.4, 1.0))
	grad.add_point(0.5, Color(0.6, 1.0, 0.5, 0.25))
	grad.add_point(0.75, Color(1.0, 0.85, 0.35, 1.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (solo de noche: de dia parecen motas de polvo; las enciende _mira_el_sol)
	p.emitting = false
	p.visible = false
	_luciernagas = p
	add_child(p)


## Las balizas de la pista (las enciende PuestosCarga en corro) y la luz de
## estado de cada bahia (marca_bahia).
func _monta_balizas() -> void:
	var esfera := SphereMesh.new()
	esfera.radius = 0.13
	esfera.height = 0.2
	esfera.radial_segments = 10
	esfera.rings = 5
	var apagada := StandardMaterial3D.new()
	apagada.albedo_color = Color(0.25, 0.05, 0.04)
	esfera.material = apagada
	for b in plano.get("balizas", []):
		var mi := MeshInstance3D.new()
		mi.mesh = esfera
		mi.position = Vector3(float(b[0]), float(b[1]), float(b[2]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		balizas.append(mi)
	var cubo := BoxMesh.new()
	cubo.size = Vector3(0.26, 0.4, 0.26)
	var ambar := StandardMaterial3D.new()
	ambar.albedo_color = Color(1.0, 0.55, 0.1)
	ambar.emission_enabled = true
	ambar.emission = Color(1.0, 0.55, 0.1)
	ambar.emission_energy_multiplier = 4.0
	cubo.material = ambar
	var lb: Array = plano.get("lucesBahia", [])
	for i in range(lb.size()):
		var l: Array = lb[i]
		var mi2 := MeshInstance3D.new()
		mi2.mesh = cubo
		mi2.position = Vector3(float(l[0]), float(l[1]), float(l[2]))
		add_child(mi2)
		luces_bahia[i + 1] = mi2


## Luces calidas (sin sombra), las mas cercanas al centro primero. Solo de noche.
func _monta_luces() -> void:
	var luces: Array = (plano.get("luces", []) as Array).duplicate()
	luces.sort_custom(func(a, b): return Vector2(a[0], a[2]).length() < Vector2(b[0], b[2]).length())
	for i in range(mini(luces.size(), MAX_LUCES)):
		var l: Array = luces[i]
		var luz := OmniLight3D.new()
		luz.position = Vector3(float(l[0]), float(l[1]), float(l[2]))
		luz.light_color = Color(float(l[3]), float(l[4]), float(l[5]))
		luz.omni_range = float(l[6])
		luz.omni_attenuation = 1.3
		luz.light_energy = 1.5
		luz.shadow_enabled = false
		luz.distance_fade_enabled = true
		luz.distance_fade_begin = 350.0
		luz.distance_fade_length = 100.0
		luz.visible = false
		add_child(luz)
		_luces.append(luz)


# ------------------------------------------------------------
#  Cada cuadro: luces de noche y la vida
# ------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	_t_sol -= delta
	if _t_sol <= 0.0:
		_t_sol = 1.0
		_mira_el_sol()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(global_position)
	if not _vida_on and d < VIDA_CERCA and Engine.get_meta("peatones_ambiente", true) and OS.get_environment("PUEBLO_SIN_VIDA") == "":
		_vida_on = true
		_empieza_vida()
	elif _vida_on and d > VIDA_LEJOS:
		_vida_on = false
		_acaba_vida()
	# Los barcos atracados se mecen (de cerca: son pocos y es una transformada por barco)
	if not _flotan.is_empty() and d < 600.0:
		for f in _flotan:
			var tr: Transform3D = f[2]
			var fase: float = f[3]
			var b := tr.basis * Basis(Vector3.FORWARD, sin(_t * 0.7 + fase) * 0.035) * Basis(Vector3.RIGHT, sin(_t * 0.53 + fase * 1.7) * 0.02)
			(f[0] as MultiMesh).set_instance_transform(f[1], Transform3D(b, tr.origin + Vector3(0.0, sin(_t * 0.9 + fase) * 0.12, 0.0)))
	if es_terminal():
		_pide_pantallas(delta, d)
	if _vida_on:
		_atiende_ropa()
		if not _cola.is_empty():
			_crea_persona(_cola.pop_front())
		_mueve_vida(delta, cam)


func _mira_el_sol() -> void:
	var sol := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	if sol == null:
		return
	var arriba := global_transform.basis.y.normalized()
	var de_dia := arriba.dot(sol.global_transform.basis.z.normalized()) > 0.08
	if de_dia == _de_dia and not _luces.is_empty() and _luces[0].visible != de_dia:
		return
	_de_dia = de_dia
	if is_instance_valid(_luciernagas):
		_luciernagas.emitting = not de_dia
		_luciernagas.visible = not de_dia
	for l in _luces:
		if is_instance_valid(l):
			(l as Light3D).visible = not de_dia


func _empieza_vida() -> void:
	# La ropa, en segundo plano (como PeatonesAmbiente): solo sale quien ya
	# tiene la ropa cargada.
	if not _pide_ropa:
		_pide_ropa = true
		for a in (ATUENDOS_NIEVE if es_nieve() else (ATUENDOS_TEMPLADO if es_templado() or es_exotico() or es_mar() or es_terminal() else ATUENDOS)):
			for cuerpo in AVATAR.CUERPOS:
				var ruta := "%s/%s_%s.tres" % [AVATAR.CARPETA_CONJUNTOS, cuerpo, a]
				if not ResourceLoader.exists(ruta):
					continue
				var conj = load(ruta)
				if conj == null:
					continue
				var rutas: Array = [AVATAR.MODELO % cuerpo]
				for item in conj.items:
					if item != null and str(item.escena_suelta) != "":
						rutas.append(str(item.escena_suelta))
				_precarga[AVATAR.con_cuerpo(a, cuerpo)] = rutas
				for r in rutas:
					if ResourceLoader.exists(r):
						ResourceLoader.load_threaded_request(r)
	var vida: Dictionary = plano.get("vida", {})
	# Los puesteros mas cerca del centro de la plaza y de la calle (por donde se anda)
	var pst: Array = (vida.get("puesteros", []) as Array).duplicate()
	pst.sort_custom(func(a, b): return absf(float(a[0])) + absf(float(a[2]) - 30.0) < absf(float(b[0])) + absf(float(b[2]) - 30.0))
	# El de la tienda lo pone su LocalPueblo (el chatarrero, que atiende)
	var de_tienda: Array = []
	for l in locales:
		if is_instance_valid(l) and l.tipo == "tienda":
			de_tienda.append(l.transform * l.sitio_chatarrero())
	pst = pst.filter(func(p): return de_tienda.all(func(q): return Vector2(float(p[0]) - q.x, float(p[2]) - q.z).length() > 0.6))
	for p in pst.slice(0, MAX_PUESTEROS):
		_cola.append({"tipo": "puestero", "p": p})
	var rutas_v: Array = vida.get("rutas", [])
	if not rutas_v.is_empty():
		# (en la nieve hay menos sitio por donde pasear: la plataforma y el corro)
		for i in range(4 if es_nieve() or es_templado() or es_exotico() else (5 if es_mar() else MAX_PASEANTES)):
			_cola.append({"tipo": "paseante", "ruta": rutas_v[i % rutas_v.size()], "s": randf()})
	# En las terminales: gente que espera sentada en los bancos, las salas y los domos
	var sts: Array = (vida.get("sentados", []) as Array).duplicate()
	sts.shuffle()
	for s in sts.slice(0, MAX_SENTADOS):
		_cola.append({"tipo": "sentado", "p": s})
		_sentados_vecinos.append(s)
	for t in vida.get("trineos", []):
		_crea_trineo(t)
	# En el mar: lanchas que salen y entran por los canales, y drones de reparto entre las islas
	for t in vida.get("barcos", []):
		_crea_trineo(t, "barco")
	for t in vida.get("drones", []):
		_crea_trineo(t, "dron")


var _cargados: Dictionary = {}

func _atiende_ropa() -> void:
	for nombre in _precarga.keys():
		var listo := true
		for r in _precarga[nombre]:
			if _cargados.has(r):
				continue
			var e := ResourceLoader.load_threaded_get_status(r)
			if e == ResourceLoader.THREAD_LOAD_LOADED:
				_cargados[r] = ResourceLoader.load_threaded_get(r)
			elif e == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				listo = false
			else:
				_cargados[r] = null
		if listo:
			_listos.append(nombre)
			_precarga.erase(nombre)


func _crea_persona(e: Dictionary) -> void:
	if e["tipo"] == "sentado":
		_crea_sentado(e)
		return
	if _listos.is_empty():
		_cola.push_front(e)
		return
	var raiz := Node3D.new()
	raiz.name = "Vecino"
	add_child(raiz)
	var av = AVATAR.new()
	av.name = "Cuerpo"
	av.viste(_listos[randi() % _listos.size()])
	raiz.add_child(av)
	e["nodo"] = raiz
	e["av"] = av
	if e["tipo"] == "puestero":
		var p: Array = e["p"]
		var giro := -(float(p[4]) if p.size() > 4 else float(p[3]) * PI * 0.5)
		raiz.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		raiz.basis = Basis(Vector3.UP, giro)
		e["gesto"] = randf_range(4.0, 14.0)
	else:
		var ruta: Array = e["ruta"]
		var largo := 0.0
		for k in range(ruta.size() - 1):
			largo += _v(ruta[k]).distance_to(_v(ruta[k + 1]))
		e["largo"] = largo
		e["s"] = float(e.get("s", 0.0)) * largo
		e["sentido"] = 1.0 if randf() < 0.5 else -1.0
		# (a mas de 1,2 la toma de andar iria a mas de 1,6x y los pies patinarian: AvatarPersonaje.PASO_CAMINAR)
		e["vel"] = randf_range(0.8, 1.2)
		e["lateral"] = randf_range(-1.6, 1.6)
		e["pausa"] = 0.0
	_gente.append(e)


# Alguien esperando sentado (ViajeroSentado: la pose de los viajeros, con su ropa y su cara).
func _crea_sentado(e: Dictionary) -> void:
	var p: Array = e["p"]
	var v = VIAJERO.new()
	add_child(v)
	v.monta("%s:%d:%d" % [puesto_id, int(float(p[0]) * 10.0), int(float(p[2]) * 10.0)], ["apurado", "miedoso", "turista", "tolerante"][randi() % 4], "")
	v.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	v.basis = Basis(Vector3.UP, -float(p[3]))
	var piso := 0.0 if es_mar() or not _suelo.is_valid() else float(_suelo.call(v.position.x, v.position.z))
	v.alto = clampf(v.position.y - piso, 0.35, 0.75)
	v.confort = randf_range(55.0, 100.0)
	e["nodo"] = v
	e["av"] = v
	_gente.append(e)


static func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Punto a `s` metros por la polilinea `ruta`, y su direccion.
static func _sobre(ruta: Array, s: float) -> Array:
	for k in range(ruta.size() - 1):
		var a := _v(ruta[k])
		var b := _v(ruta[k + 1])
		var l := a.distance_to(b)
		if s <= l or k == ruta.size() - 2:
			var f := clampf(s / maxf(l, 0.001), 0.0, 1.0)
			return [a.lerp(b, f), (b - a).normalized()]
		s -= l
	return [_v(ruta[0]), Vector3.FORWARD]


func _mueve_vida(delta: float, cam: Camera3D) -> void:
	var cam_l := to_local(cam.global_position)
	for e in _gente:
		if not is_instance_valid(e.get("nodo")):
			continue
		var av = e["av"]
		var nodo0: Node3D = e["nodo"]
		# Lejos de la camara: oculto y quieto (el paseante sigue andando por su ruta)
		var cerca := nodo0.position.distance_to(cam_l) < VE_GENTE
		if nodo0.visible != cerca:
			nodo0.visible = cerca
			nodo0.process_mode = Node.PROCESS_MODE_INHERIT if cerca else Node.PROCESS_MODE_DISABLED
		var con_sombra := nodo0.position.distance_to(cam_l) < SOMBRA_GENTE
		if bool(e.get("sombra", true)) != con_sombra:
			e["sombra"] = con_sombra
			for gi in nodo0.find_children("*", "GeometryInstance3D", true, false):
				(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if con_sombra 					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if e["tipo"] == "sentado":
			continue
		if not cerca:
			if e["tipo"] != "puestero" and float(e.get("pausa", 0.0)) <= 0.0:
				e["s"] = fposmod(float(e["s"]) + float(e["vel"]) * float(e["sentido"]) * delta, maxf(float(e["largo"]), 1.0))
				nodo0.position = (_sobre(e["ruta"], float(e["s"]))[0] as Vector3)
			continue
		if e["tipo"] == "puestero":
			e["gesto"] = float(e["gesto"]) - delta
			if float(e["gesto"]) <= 0.0:
				e["gesto"] = randf_range(6.0, 16.0)
				av.accion(["Encogerse_Hombros", "Interactuar", "Saludar"][randi() % 3])
			av.mueve(Vector3.ZERO, true, false, delta)
			continue
		var andando := true
		if float(e["pausa"]) > 0.0:
			e["pausa"] = float(e["pausa"]) - delta
			andando = false
		else:
			e["s"] = float(e["s"]) + float(e["vel"]) * float(e["sentido"]) * delta
			if float(e["s"]) >= float(e["largo"]) or float(e["s"]) <= 0.0:
				e["s"] = clampf(float(e["s"]), 0.0, float(e["largo"]))
				e["sentido"] = -float(e["sentido"])
				e["pausa"] = randf_range(1.0, 5.0)
			elif randf() < delta * 0.02:
				e["pausa"] = randf_range(3.0, 7.0)
		var r := _sobre(e["ruta"], float(e["s"]))
		var adelante: Vector3 = r[1] * float(e["sentido"])
		var lado := adelante.cross(Vector3.UP).normalized()
		var pos: Vector3 = (r[0] as Vector3) + lado * float(e["lateral"]) * (0.4 if es_mar() else 1.0)
		# (en el mar la ruta ya va a la altura de la cubierta: por las pasarelas, el suelo seria el agua)
		if _suelo.is_valid() and not es_mar():
			pos.y = float(_suelo.call(pos.x, pos.z))
		var nodo: Node3D = e["nodo"]
		nodo.position = pos
		if adelante.length() > 0.1:
			nodo.basis = nodo.basis.slerp(Basis.looking_at(Vector3(adelante.x, 0.0, adelante.z).normalized(), Vector3.UP), 1.0 - exp(-6.0 * delta))
		av.mueve(Vector3(0.0, 0.0, -float(e["vel"])) if andando else Vector3.ZERO, true, false, delta)
	for t in _trineos:
		var nodo: Node3D = t["nodo"]
		if not is_instance_valid(nodo):
			continue
		if float(t["pausa"]) > 0.0:
			t["pausa"] = float(t["pausa"]) - delta
		else:
			t["s"] = float(t["s"]) + float(t["vel"]) * delta
			if float(t["s"]) >= float(t["largo"]):
				t["s"] = 0.0 if t["vuelta"] else float(t["largo"])
				if not t["vuelta"]:
					t["ruta"] = (t["ruta"] as Array).duplicate()
					(t["ruta"] as Array).reverse()
					t["s"] = 0.0
				t["pausa"] = randf_range(4.0, 10.0)
		var r := _sobre(t["ruta"], float(t["s"]))
		var pos: Vector3 = r[0]
		var clase := str(t.get("clase", ""))
		if clase == "barco":
			pos.y += sin(_t * 0.9 + float(t["fase"])) * 0.1
		elif clase == "dron":
			pos.y += sin(_t * 1.6 + float(t["fase"])) * 0.25
		elif clase == "robot":
			if _suelo.is_valid() and not es_mar():
				pos.y = float(_suelo.call(pos.x, pos.z))
		elif es_mar():
			pos.y += 0.06 + sin(_t * 2.1 + float(t["fase"])) * 0.05
		elif _suelo.is_valid():
			pos.y = float(_suelo.call(pos.x, pos.z)) + 0.06 + sin(_t * 2.1 + float(t["fase"])) * 0.05
		var dir: Vector3 = r[1]
		nodo.position = pos
		if dir.length() > 0.1:
			nodo.basis = nodo.basis.slerp(Basis.looking_at(Vector3(dir.x, 0.0, dir.z).normalized(), Vector3.UP), 1.0 - exp(-3.0 * delta))


func _crea_trineo(t: Dictionary, clase := "") -> void:
	var m := malla(str(t.get("n", "pn_trineo_cajas" if es_nieve() else ("pt_carro_cajas" if es_templado() else ("pe_carro_cajas" if es_exotico() else "pb_trineo_cajas")))))
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.name = "Trineo"
	mi.visibility_range_end = 400.0
	add_child(mi)
	var ruta: Array = t.get("ruta", [])
	if ruta.size() < 2:
		mi.queue_free()
		return
	var largo := 0.0
	for k in range(ruta.size() - 1):
		largo += _v(ruta[k]).distance_to(_v(ruta[k + 1]))
	var cerrada := _v(ruta[0]).distance_to(_v(ruta[ruta.size() - 1])) < 3.0
	_trineos.append({"nodo": mi, "ruta": ruta.duplicate(), "largo": largo, "s": randf() * largo, "vel": randf_range(2.2, 3.2),
		"pausa": 0.0, "vuelta": cerrada, "fase": randf() * TAU, "clase": clase})
	# los robots de servicio de las terminales: a paso de persona y sin traqueteo
	if str(t.get("n", "")).begins_with("tp_robot"):
		_trineos[-1]["clase"] = "robot"
		_trineos[-1]["vel"] = randf_range(0.9, 1.3)
		mi.visibility_range_end = 120.0
	if clase == "barco":
		_trineos[-1]["vel"] = randf_range(5.0, 7.5)
		mi.visibility_range_end = 900.0
	elif clase == "dron":
		_trineos[-1]["vel"] = randf_range(6.0, 9.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _acaba_vida() -> void:
	for e in _gente:
		if is_instance_valid(e.get("nodo")):
			(e["nodo"] as Node).queue_free()
	_gente.clear()
	_cola.clear()
	for t in _trineos:
		if is_instance_valid(t.get("nodo")):
			(t["nodo"] as Node).queue_free()
	_trineos.clear()


# ------------------------------------------------------------
#  Las pantallas de SALIDAS de una terminal de viajeros
# ------------------------------------------------------------

var _pantallas: Array = []          # Label3D, uno por ancla `pantalla`
var _ofertas: Array = []
var _pide_t := 0.0

## Un rotulo de texto verde sobre cada pantalla del kit (anclas `pantalla`: centro, ancho, alto, giro).
## Lo que dicen sale del tablon de la terminal (NetworkManager.viajeros_tablon), que se pide de cerca.
func _monta_pantallas() -> void:
	for a in plano.get("pantallas", []):
		var w := float(a[3])
		var h := float(a[4])
		var l := Label3D.new()
		l.name = "Salidas"
		l.position = Vector3(float(a[0]), float(a[1]), float(a[2]))
		# el frente de la pantalla es -Z de la pieza girada; el del rotulo, +Z
		l.basis = Basis(Vector3.UP, -float(a[5]) + PI)
		l.modulate = Color(0.45, 1.0, 0.55)
		l.outline_size = 0
		l.shaded = false
		l.double_sided = false
		l.no_depth_test = false
		l.font_size = 48
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.visibility_range_end = 90.0
		l.set_meta("w", w)
		l.set_meta("h", h)
		add_child(l)
		_pantallas.append(l)
	if _pantallas.is_empty():
		return
	# El autoload por su ruta (no por su nombre global: en los bancos con --script no compila).
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		red.viajeros_tablon.connect(_al_tablon)
	_escribe_pantallas()
	set_process(true)


func _al_tablon(d: Dictionary) -> void:
	if str(d.get("puestoId", "")) != puesto_id:
		return
	_ofertas = d.get("ofertas", [])
	_escribe_pantallas()


func _escribe_pantallas() -> void:
	for l in _pantallas:
		if not is_instance_valid(l):
			continue
		var w: float = l.get_meta("w")
		var h: float = l.get_meta("h")
		# cuantas lineas caben (cartel bajo: 2; panel: 4; el grande del vestibulo: 5)
		var n := clampi(int(h / 0.18), 1, 6)
		var lineas := PackedStringArray(["SALIDAS"])
		var ancho := 28 if w > 2.5 else 18
		for o in _ofertas.slice(0, n - 1):
			var dest := str(o.get("destinoNombre", "")).to_upper()
			var cola := Idioma.t("  %d km") % int(round(float(o.get("km", 0))))
			lineas.append(dest.substr(0, ancho - cola.length()).rpad(ancho - cola.length()) + cola)
		if _ofertas.is_empty():
			lineas.append("SIN SALIDAS AHORA" if n > 1 else "")
		l.text = "\n".join(lineas)
		# el texto ocupa el alto de la pantalla (48 px de letra y ~1,2 de interlineado)
		l.pixel_size = minf(h / (float(lineas.size()) * 48.0 * 1.25), w / (float(ancho) * 48.0 * 0.62))
		l.position.x = l.position.x
		l.offset = Vector2(-w * 0.46 / l.pixel_size, h * 0.42 / l.pixel_size)


## (desde _process) De cerca, el tablon de la terminal cada PIDE_TABLON_S.
func _pide_pantallas(delta: float, d: float) -> void:
	if _pantallas.is_empty() or d > VIDA_CERCA:
		return
	_pide_t -= delta
	if _pide_t <= 0.0:
		_pide_t = PIDE_TABLON_S
		var red := get_node_or_null("/root/NetworkManager")
		if red and red.is_connected_to_host and puesto_id != "":
			red.send_viajeros_pide(puesto_id)
