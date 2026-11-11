extends Node3D

# ============================================================
#  LOS LOCALES DE LA GALERIA COMERCIAL DEL SUBTE
#
#  Doce tiendas por las que se entra, detras de las doce fachadas de la galeria (tools/blender_metro_esc.py
#  galeria(): seis en la pared del fondo y tres en cada lateral, cada una con su puerta). Aqui se vende todo
#  lo que se puede comprar a pie: la ropa (por prenda o por conjunto, en tres tiendas con maniquies), los
#  adornos de la casa (seis tiendas) y los de la nave (tres). TODO esta expuesto: cada pieza del catalogo
#  de decoracion en su local -en el suelo, en las gondolas o colgada de la pared o del techo- y cada
#  conjunto de ropa en un maniqui. Atiende un vendedor detras del mostrador.
#
#  E sobre una pieza la ofrece en la tienda de decoracion (DecoTienda.abre_local), E sobre un maniqui abre
#  el probador de tienda con ese conjunto puesto (MenuAtuendo.abre_tienda) y E sobre el vendedor ensena
#  todo lo del local. Comprar lo decide el servidor, como siempre.
#
#  PUERTAS Y RENDIMIENTO. Cada local tiene una puerta corredera de dos hojas que tapa el hueco: desde la
#  galeria no se ve dentro. Al acercarse a unos pasos de la puerta (CARGA) se carga lo de dentro -cientos de
#  modelos, maniquies, carteles-, con los .glb en otro hilo y unos pocos por fotograma; la puerta se abre
#  (ABRE) solo cuando ya esta todo, asi nunca se ve un local vacio; y al irse se cierra y se suelta todo,
#  luces incluidas (SUELTA). La cascara (suelo, paredes, techo, mostrador) esta siempre. Los maniquies
#  llevan la animacion parada.
#
#  ESPACIO. Hijo del nodo "Galeria" del metro: unidades de modelo (una persona mide 1,8), y cada local en
#  su propio marco: x a lo ancho, la puerta en z = 0 (la cara de fuera de la pared de la galeria) y el
#  local hacia -z. La colision la pone el metro (CiudadMetro._caja) en su base fisica.
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const HANGAR := preload("res://scripts/HangarCiudad.gd")
const ALTAVOZ := preload("res://scripts/AltavozRadio.gd")

# Lo mismo que en tools/blender_metro_esc.py.
const CENTROS_Z := [-20.0, -12.0, -4.0, 4.0, 12.0, 20.0]     # x del centro de las fachadas del fondo
const CENTROS_X := [15.0, 23.0, 31.0]                         # z del centro de las laterales
const PUERTA_A := 1.6                                         # medio ancho del hueco de la puerta
const PUERTA_H := 3.4
const X_GAL := 26.6                                           # cara de fuera de las paredes laterales
const Z_GAL := 37.6                                           # y de la del fondo

const ANCHO := 7.6                   # interior de cada local (las fachadas estan cada 8)
const ALTO := 4.6
const FONDO_MIN := 8.0
const FONDO_MAX := 28.0              # hasta donde puede llegar un local (CiudadMetro deja sitio)
# Y segun la pared: detras del lateral derecho empieza el tunel del oeste (CiudadMetro.OESTE).
const FONDO_FACHADA := {"fondo": 28.0, "izq": 28.0, "der": 20.0}
const PASILLO := 0.75                # medio ancho del pasillo central, de la puerta al mostrador
const LADO := ANCHO * 0.5 - 0.1 - PASILLO   # ancho de cada lado del pasillo
const HUECO := 0.25                  # entre piezas de una misma fila
const CALLE := 0.9                   # entre filas
const ENTRADA := 1.4                 # suelo libre nada mas entrar
const ZONA_MOSTRADOR := 2.6          # del mostrador a la pared del fondo
# Las gondolas (estanterias exentas): cinco baldas.
const GONDOLA_ANCHO := 2.8
const GONDOLA_FONDO := 0.55
const BALDAS := [0.12, 0.72, 1.32, 1.92, 2.52]
const BALDA_LIBRE := 0.52            # lo que cabe entre balda y balda
const MANIQUI_PASO := 0.9
const MANIQUI_FONDO := 0.8

const CARGA := 3.5                   # a esta distancia de la puerta se carga lo de dentro
const ABRE := 2.0                    # a esta se abre (si ya esta cargado)
const SUELTA := 6.0                  # y a esta, con la puerta ya cerrada, se suelta
const T_PUERTA := 0.6                # lo que tarda en abrirse o cerrarse
const Y_PUERTA := 0.3                # la puerta, en medio del grosor de la pared de la galeria
const CAPA_METRO := 4                # CiudadMetro.CAPA: la capa de la colision del metro
const ALCANCE := 3.0                 # desde el piloto hasta lo que se quiere tocar con E
const PRESUPUESTO_MS := 4.0          # por fotograma, instanciando

# Que vende cada fachada. "cats" son ambito:categoria del catalogo de decoracion; lo que no este en
# ninguna va a la ultima tienda de su ambito ("resto").
const TABLA := [
	{"fachada": "fondo", "k": 0, "nombre": "Jardín y Exterior", "tipo": "deco", "color": Color(0.35, 0.75, 0.4),
		"cats": ["exterior:*"], "tope": 2.2, "vendedor": ["Tavo", "Guardabosques"]},
	{"fachada": "fondo", "k": 1, "nombre": "Armería y Uniformes", "tipo": "ropa", "color": Color(0.85, 0.3, 0.25),
		"estilo": "militar", "vendedor": ["Kessa", "Femenino_Oficial_Seguridad"]},
	{"fachada": "fondo", "k": 2, "nombre": "Túnicas y Órdenes", "tipo": "ropa", "color": Color(0.6, 0.45, 0.9),
		"estilo": "mistico", "vendedor": ["Maese Orun", "Sabio_Consular"]},
	{"fachada": "fondo", "k": 3, "nombre": "Ropa de Viaje", "tipo": "ropa", "color": Color(0.95, 0.7, 0.3),
		"estilo": "viaje", "vendedor": ["Lía", "Femenino_Mercader"]},
	{"fachada": "fondo", "k": 4, "nombre": "Estilos del Hogar", "tipo": "deco", "color": Color(0.8, 0.6, 0.45),
		"cats": ["interior:elegante", "interior:moderno", "interior:rustico", "ambos:rustico"], "vendedor": ["Doña Irma", "Femenino_Dama_Aristocrata"]},
	{"fachada": "fondo", "k": 5, "nombre": "Muebles y Descanso", "tipo": "deco", "color": Color(0.45, 0.6, 0.85),
		"cats": ["interior:dormitorio", "interior:salon", "interior:bano", "interior:almacenaje", "ambos:almacenaje"], "vendedor": ["Brun", "Colono"]},
	{"fachada": "izq", "k": 0, "nombre": "Tecnología y Luz", "tipo": "deco", "color": Color(0.3, 0.8, 0.95),
		"cats": ["interior:tecnologia", "interior:hologramas", "interior:iluminacion", "ambos:iluminacion", "ambos:tecnologia_pequena",
			"ambos:droides", "interior:taller", "interior:gimnasio", "interior:juegos"], "vendedor": ["Tek-Ana", "Femenino_Tecnico"]},
	{"fachada": "izq", "k": 1, "nombre": "Arte, Trofeos y Plantas", "tipo": "deco", "color": Color(0.9, 0.5, 0.7),
		"cats": ["interior:arte", "ambos:arte", "interior:trofeos", "ambos:trofeos", "interior:adornos", "interior:plantas", "ambos:plantas",
			"interior:veterano", "ambos:veterano", "interior:miniaturas", "ambos:tematico", "ambos:arquitectura"], "resto": "casa",
		"vendedor": ["Osk", "Buscador_Reliquias"]},
	{"fachada": "izq", "k": 2, "nombre": "Cocina y Detalles", "tipo": "deco", "color": Color(0.95, 0.85, 0.4),
		"cats": ["interior:cocina", "interior:cantina", "ambos:vajilla", "ambos:escritorio", "ambos:adornos_pequenos", "ambos:juegos_pequenos",
			"ambos:herramientas_pequenas"], "vendedor": ["Pim", "Camarero_Cantina"]},
	{"fachada": "der", "k": 0, "nombre": "Nave: Puente y Sistemas", "tipo": "deco", "color": Color(0.3, 0.9, 0.8),
		"cats": ["nave:nave_puente", "nave:nave_tecnologia", "nave:nave_luces", "nave:nave_droides"], "vendedor": ["Vex", "Ingeniero_Droides"]},
	{"fachada": "der", "k": 1, "nombre": "Nave: Camarote y Ocio", "tipo": "deco", "color": Color(0.75, 0.55, 0.95),
		"cats": ["nave:nave_camarote", "nave:nave_ocio", "nave:nave_mascotas", "nave:nave_plantas", "nave:nave_trofeos"], "vendedor": ["Rina", "Femenino_Piloto_Carreras"]},
	{"fachada": "der", "k": 2, "nombre": "Nave: Bodega y Servicios", "tipo": "deco", "color": Color(0.95, 0.55, 0.3),
		"cats": ["nave:nave_pasaje", "nave:nave_bodega", "nave:nave_cocina", "nave:nave_enfermeria", "nave:nave_pasillo"], "resto": "nave",
		"vendedor": ["Gorm", "Minero_Asteroides"]},
]

const LEMAS := ["Todo para el exterior", "Uniformes y blindajes", "Tradición y misterio", "Para cada planeta",
	"Elegante · Moderno · Rústico", "Descansa como en casa", "Luz, hologramas y juegos", "Trofeos, arte y jardín",
	"Cocina y pequeños detalles", "Sistemas y puente", "Tu camarote a bordo", "Bodega y servicios"]

# La ropa, por estilos. Lo que no este en ninguna lista va a "viaje".
const ESTILOS := {
	"militar": ["Soldado_Republica", "Agente_Imperial", "Cazarrecompensas", "Soldado_Imperial", "Comando_Pesado", "Merodeador",
		"Francotirador", "Operativo_Imperial", "Mercenario_Clan", "Pistolero", "Guardia_Ceremonial", "Piloto_Imperial",
		"Almirante_Imperial", "Comandante_Republica", "Artillero", "Cyborg_Mercenario", "Oficial_Seguridad", "Soldado_Nieve",
		"Comando_Sombra", "Guardaespaldas", "Paladin_Blindado", "Gladiador_Arena", "Boxeador_Arena"],
	"mistico": ["Caballero_Guardian", "Sabio_Consular", "Inquisidor_Oscuro", "Guerrero_Oscuro", "Sombra_Consular", "Asesino_Oscuro",
		"Monje_Templo", "Caballero_Gris", "Chaman_Tribal", "Hechicera_Oscura", "Espia_Sombra", "Ronin_Estelar", "Sacerdote_Solar",
		"Monje_Guerrero", "Heraldo_Real", "Caballero_Dragon", "Druida_Bosque", "Oraculo_Ciego", "Noble", "Diplomatico_Republica",
		"Senador_Imperial", "Dama_Aristocrata"],
}

var _metro: Node3D
var _tiendas: Array = []             # un Dictionary por local (ver _nueva_tienda)
var _mat := {}
var _colisiones_pedidas := false
var _ventana: Node = null            # la ventana de compra abierta desde aqui
var _cargas := {}                    # ruta .glb -> true mientras se carga en otro hilo
# Para los bancos sin piloto: un punto de la galeria que hace de piloto (null = nadie).
var foco = null


# ============================================================
#  Montaje
# ============================================================

func prepara(metro: Node3D) -> void:
	_metro = metro
	_materiales()
	for def in TABLA:
		_tiendas.append(_nueva_tienda(def))
	for i in _tiendas.size():
		_rotulo_fachada(_tiendas[i])
		_escaparates(_tiendas[i], LEMAS[i] if i < LEMAS.size() else "")
		_monta_puerta(_tiendas[i])
	_distribuye_todo()
	# La radio del mundo, como hilo musical de la galeria (AltavozRadio.gd):
	# dos altavoces de pie a los lados de la fuente (x = 0, z = 23), mirando
	# a la entrada.
	for x in [-5.5, 5.5]:
		var altavoz := ALTAVOZ.new()
		altavoz.name = "AltavozRadio"
		altavoz.position = Vector3(x, 2.3, 17.5)
		altavoz.rotation.y = PI
		altavoz.con_pie = true
		altavoz.alcance = 30.0
		add_child(altavoz)
	var red := get_node_or_null("/root/NetworkManager")
	if red != null:
		if red.has_signal("deco_catalogo_recibido"):
			red.deco_catalogo_recibido.connect(_al_cambiar_catalogo)
		if red.has_signal("ropa_cambio"):
			red.ropa_cambio.connect(_al_cambiar_catalogo)


func _nueva_tienda(def: Dictionary) -> Dictionary:
	var k: int = def["k"]
	var puerta := Vector3.ZERO
	var giro := 0.0
	match str(def["fachada"]):
		"fondo":
			puerta = Vector3(CENTROS_Z[k], 0.0, Z_GAL)
			giro = PI                         # -z del local -> +z de la galeria
		"izq":
			puerta = Vector3(-X_GAL, 0.0, CENTROS_X[k])
			giro = PI * 0.5                   # -z del local -> -x
		"der":
			puerta = Vector3(X_GAL, 0.0, CENTROS_X[k])
			giro = -PI * 0.5                  # -z del local -> +x
	var nodo := Node3D.new()
	nodo.name = "Local_%s_%d" % [def["fachada"], k]
	nodo.position = puerta
	nodo.rotation.y = giro
	add_child(nodo)
	return {"def": def, "nombre": str(def["nombre"]), "tipo": str(def["tipo"]), "nodo": nodo, "fondo": FONDO_MIN,
		"piezas": [], "maniquies": [], "objetivos": [], "conjuntos": [], "ids": [],
		"cascara": null, "contenido": null, "cola": [], "cuerpos": [], "vendedor": null,
		"puerta": 0.0, "hojas": [], "bloque": null, "luces": []}


func _materiales() -> void:
	var m := func(c: Color, rugo: float = 0.8, metal: float = 0.0, emite: float = 0.0) -> StandardMaterial3D:
		var s := StandardMaterial3D.new()
		s.albedo_color = c
		s.roughness = rugo
		s.metallic = metal
		if emite > 0.0:
			s.emission_enabled = true
			s.emission = c
			s.emission_energy_multiplier = emite
		return s
	_mat["suelo"] = m.call(Color(0.5, 0.5, 0.52), 0.55)
	_mat["techo"] = m.call(Color(0.55, 0.56, 0.58), 0.9)
	_mat["metal"] = m.call(Color(0.45, 0.47, 0.5), 0.35, 0.7)
	_mat["oscuro"] = m.call(Color(0.12, 0.12, 0.14), 0.5, 0.4)
	_mat["madera"] = m.call(Color(0.42, 0.28, 0.17), 0.6)
	_mat["peana"] = m.call(Color(0.85, 0.85, 0.83), 0.4)
	_mat["luz"] = m.call(Color(1.0, 0.96, 0.88), 0.5, 0.0, 2.2)


func _mat_color(c: Color, emite: float = 0.0) -> StandardMaterial3D:
	var clave := "c%s_%.1f" % [c.to_html(false), emite]
	if not _mat.has(clave):
		var s := StandardMaterial3D.new()
		s.albedo_color = c
		s.roughness = 0.7
		if emite > 0.0:
			s.emission_enabled = true
			s.emission = c
			s.emission_energy_multiplier = emite
		_mat[clave] = s
	return _mat[clave]


# El catalogo llega (o cambia) despues de montar: se rehace todo lo que depende de el.
# (Tambien llega al comprar ropa: si nada cambia de sitio, no se toca nada.)
func _al_cambiar_catalogo() -> void:
	if _distribuye_todo() and _colisiones_pedidas:
		colisiones()


func _firma(t: Dictionary) -> String:
	var s := "%.2f|" % float(t["fondo"])
	for p in t["piezas"]:
		s += "%s@%s;" % [p.get("id", "g"), p["pos"]]
	for m in t["maniquies"]:
		s += "%s;" % m["conjunto"]
	return s


# ============================================================
#  Catalogos
# ============================================================

func _red() -> Node:
	return get_node_or_null("/root/NetworkManager")


# El de decoracion, del servidor; sin el (los bancos sin red) se lee del repositorio.
func _catalogo_deco() -> Array:
	var red := _red()
	if red != null and red.get("deco_lista") is Array and not (red.deco_lista as Array).is_empty():
		return red.deco_lista
	var ruta := ProjectSettings.globalize_path("res://").path_join("../server/catalogo_decoracion.json")
	if not FileAccess.file_exists(ruta):
		return []
	var datos = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	return datos.get("objetos", []) if datos is Dictionary else []


func _deco(id: String) -> Dictionary:
	var red := _red()
	if red != null and red.get("deco_catalogo") is Dictionary and (red.deco_catalogo as Dictionary).has(id):
		return red.deco_catalogo[id]
	for e in _catalogo_deco():
		if str(e.get("id", "")) == id:
			return e
	return {}


func _conjuntos_ropa() -> Array:
	var red := _red()
	if red != null and red.get("ropa_catalogo") is Dictionary and (red.ropa_catalogo as Dictionary).has("conjuntos"):
		var lista: Array = (red.ropa_catalogo["conjuntos"] as Dictionary).keys()
		lista.sort()
		return lista
	return Array(AVATAR.atuendos("Masculino"))


func _precio_conjunto(n: String) -> int:
	var red := _red()
	if red != null and red.get("ropa_catalogo") is Dictionary:
		var c: Dictionary = red.ropa_catalogo.get("conjuntos", {}).get(n, {})
		return int(c.get("precio", -1))
	return -1


# ============================================================
#  Distribucion: donde va cada cosa (sin cargar nada)
# ============================================================

# Devuelve si ha cambiado algun local (y entonces hay que rehacer la colision).
func _distribuye_todo() -> bool:
	# Reparto del catalogo de decoracion entre las tiendas.
	var por_tienda: Array = []
	var resto := {}
	for i in _tiendas.size():
		por_tienda.append([])
		if _tiendas[i]["def"].has("resto"):
			resto[str(_tiendas[i]["def"]["resto"])] = i
	for e in _catalogo_deco():
		var clave := "%s:%s" % [e.get("ambito", ""), e.get("categoria", "")]
		var destino := -1
		for i in _tiendas.size():
			for c in _tiendas[i]["def"].get("cats", []):
				if c == clave or (str(c).ends_with(":*") and clave.begins_with(str(c).trim_suffix("*"))):
					destino = i
					break
			if destino >= 0:
				break
		if destino < 0:
			destino = int(resto.get("nave" if str(e.get("ambito", "")) == "nave" else "casa", -1))
		if destino >= 0:
			por_tienda[destino].append(e)
	# La ropa, por estilos.
	var ropa := {"militar": [], "mistico": [], "viaje": []}
	for n in _conjuntos_ropa():
		var estilo := "viaje"
		for s in ESTILOS:
			if n in ESTILOS[s]:
				estilo = s
		ropa[estilo].append(n)
	var cambio := false
	for i in _tiendas.size():
		var t: Dictionary = _tiendas[i]
		var antes := _firma(t)
		if t["tipo"] == "ropa":
			t["conjuntos"] = ropa[str(t["def"]["estilo"])]
			_distribuye_ropa(t)
		else:
			_distribuye_deco(t, por_tienda[i])
		if t["cascara"] == null or _firma(t) != antes:
			cambio = true
			_levanta_cascara(t)
			if t["contenido"] != null:
				_descarga(t)
	return cambio


func _distribuye_ropa(t: Dictionary) -> void:
	var lista: Array = t["conjuntos"]
	var por_lado := int(floor((LADO + 0.05) / MANIQUI_PASO))
	var filas := int(ceil(float(lista.size()) / float(por_lado * 2)))
	var maniquies: Array = []
	var objetivos: Array = []
	for i in lista.size():
		var fila := i / (por_lado * 2)
		var resto_i := i % (por_lado * 2)
		var lado := -1.0 if resto_i < por_lado else 1.0
		var col := resto_i % por_lado
		var x := lado * (PASILLO + MANIQUI_PASO * (col + 0.5))
		var d := ENTRADA + fila * (MANIQUI_FONDO + CALLE) + MANIQUI_FONDO * 0.5
		var n := str(lista[i])
		var cuerpo := "Femenino" if i % 2 == 1 else "Masculino"
		maniquies.append({"conjunto": n, "cuerpo": cuerpo, "pos": Vector3(x, 0.0, -d)})
		var precio := _precio_conjunto(n)
		objetivos.append({"tipo": "conjunto", "id": n, "nombre": n.replace("_", " "), "precio": precio,
			"pos": Vector3(x, 1.0, -d), "radio": 0.45})
	t["maniquies"] = maniquies
	t["piezas"] = []
	t["ids"] = []
	t["fondo"] = clampf(ENTRADA + filas * (MANIQUI_FONDO + CALLE) + ZONA_MOSTRADOR, FONDO_MIN, _fondo_max(t))
	objetivos.append(_objetivo_vendedor(t))
	t["objetivos"] = objetivos


func _fondo_max(t: Dictionary) -> float:
	return float(FONDO_FACHADA[str(t["def"]["fachada"])])


func _objetivo_vendedor(t: Dictionary) -> Dictionary:
	var v: Array = t["def"]["vendedor"]
	return {"tipo": "vendedor", "id": str(v[0]), "nombre": str(v[0]),
		"pos": Vector3(0.0, 1.3, -(float(t["fondo"]) - 0.8)), "radio": 0.6}


# Lo que va en una gondola, lo que va en la pared y lo que va en el suelo.
func _distribuye_deco(t: Dictionary, items: Array) -> void:
	items = items.duplicate()
	items.sort_custom(func(a, b): return str(a.get("categoria", "")) + str(a.get("nombre", "")) < str(b.get("categoria", "")) + str(b.get("nombre", "")))
	var pared: Array = []
	var techo: Array = []
	var estante: Array = []
	var suelo: Array = []
	for e in items:
		var an := float(e["ancho"])
		var fo := float(e["fondo"])
		var al := float(e["alto"])
		match str(e.get("montaje", "suelo")):
			"pared":
				pared.append(e)
			"techo":
				techo.append(e)
			_:
				if al <= BALDA_LIBRE and fo <= GONDOLA_FONDO and an <= 1.4:
					estante.append(e)
				else:
					suelo.append(e)
	var piezas: Array = []
	# 1. Las gondolas, llenas balda a balda.
	var gondolas: Array = []
	var g: Dictionary = {}
	var balda := 0
	var usado := 0.0
	for e in estante:
		var an := float(e["ancho"])
		if g.is_empty() or usado + an > GONDOLA_ANCHO - 0.1:
			if not g.is_empty():
				balda += 1
			usado = 0.0
			if g.is_empty() or balda >= BALDAS.size():
				g = {"w": GONDOLA_ANCHO + 0.1, "f": GONDOLA_FONDO, "gondola": true, "items": []}
				gondolas.append(g)
				balda = 0
		g["items"].append({"e": e, "x": -GONDOLA_ANCHO * 0.5 + 0.05 + usado + an * 0.5, "y": BALDAS[balda]})
		usado += an + 0.1
	# 2. Lo del suelo, en filas a los dos lados del pasillo central; mira a la puerta, o al pasillo si
	# es demasiado ancho; y si no cabe de ninguna forma, se expone a escala (maqueta).
	var bultos: Array = []
	var tope := float(t["def"].get("tope", 99.0))       # lo mas grande que se expone a tamaño real
	for e in suelo:
		var an := float(e["ancho"])
		var fo := float(e["fondo"])
		var al := float(e["alto"])
		var s := 1.0
		var girado := false
		if an > LADO:
			if fo <= LADO:
				girado = true                 # lo largo, hacia el fondo, mirando al pasillo
			else:
				s = LADO / minf(an, fo)       # no cabe de ninguna forma: a escala
				girado = an > fo
		var prof := an if girado else fo
		s = minf(s, 3.2 / prof)
		s = minf(s, tope / maxf(an, fo))
		if al > 0.0:
			s = minf(s, (ALTO - 0.5) / al)
		var w := (fo if girado else an) * s
		var f := prof * s
		bultos.append({"e": e, "w": w, "f": f, "s": s, "girado": girado})
	bultos.append_array(gondolas)
	bultos.sort_custom(func(a, b): return float(a["f"]) > float(b["f"]))
	var filas: Array = []                 # {f, resto: [izq, der], cosas}
	for b in bultos:
		var sitio := false
		for fila in filas:
			if float(b["f"]) > float(fila["f"]) + 0.01:
				continue
			for lado in 2:
				if float(fila["resto"][lado]) >= float(b["w"]):
					fila["cosas"].append({"b": b, "lado": lado, "x": LADO - float(fila["resto"][lado])})
					fila["resto"][lado] = float(fila["resto"][lado]) - float(b["w"]) - HUECO
					sitio = true
					break
			if sitio:
				break
		if not sitio:
			filas.append({"f": b["f"], "resto": [LADO - float(b["w"]) - HUECO, LADO], "cosas": [{"b": b, "lado": 0, "x": 0.0}]})
	var objetivos: Array = []
	var d := ENTRADA
	for fila in filas:
		for c in fila["cosas"]:
			var b: Dictionary = c["b"]
			var signo := -1.0 if int(c["lado"]) == 0 else 1.0
			var cx := signo * (PASILLO + float(c["x"]) + float(b["w"]) * 0.5)
			var cz := -(d + float(b["f"]) * 0.5)
			if b.has("gondola"):
				piezas.append({"modo": "gondola", "pos": Vector3(cx, 0.0, cz)})
				for it in b["items"]:
					var e: Dictionary = it["e"]
					var p := Vector3(cx + float(it["x"]), float(it["y"]), cz)
					piezas.append(_pieza(e, "estante", p, PI, 1.0))
					var o := _objetivo_deco(e, p + Vector3(0.0, float(e["alto"]) * 0.5, 0.0), 1.0)
					o["canto"] = Vector3(p.x, p.y - 0.05, cz + GONDOLA_FONDO * 0.5 + 0.012)
					objetivos.append(o)
			else:
				var e: Dictionary = b["e"]
				# Mirando a la puerta; girado, mirando al pasillo.
				var giro := PI
				if bool(b["girado"]):
					giro = -PI * 0.5 if signo < 0.0 else PI * 0.5
				var p := Vector3(cx, 0.1, cz)
				piezas.append(_pieza(e, "suelo", p, giro, float(b["s"]), Vector2(float(b["w"]), float(b["f"]))))
				objetivos.append(_objetivo_deco(e, p + Vector3(0.0, float(e["alto"]) * float(b["s"]) * 0.5, 0.0), float(b["s"])))
		d += float(fila["f"]) + CALLE
	var maximo := _fondo_max(t)
	var fondo := clampf(d - CALLE + 0.8 + ZONA_MOSTRADOR, FONDO_MIN, maximo)
	if d - CALLE + 0.8 + ZONA_MOSTRADOR > maximo:
		push_warning("GaleriaTiendas: «%s» no cabe (%.1f de fondo)" % [t["nombre"], d + ZONA_MOSTRADOR])
	t["fondo"] = fondo
	# 3. Las paredes: la del fondo (tras el vendedor), las laterales por encima de todo y la de la puerta.
	var tramos: Array = [
		# origen, direccion a lo largo, normal hacia dentro, largo, y de abajo, alto libre
		{"o": Vector3(-ANCHO * 0.5 + 0.3, 0.0, -fondo), "t": Vector3(1, 0, 0), "n": Vector3(0, 0, 1), "largo": ANCHO - 0.6, "y": 1.5, "h": ALTO - 1.7},
		{"o": Vector3(-ANCHO * 0.5, 0.0, -0.8), "t": Vector3(0, 0, -1), "n": Vector3(1, 0, 0), "largo": fondo - 1.2, "y": 2.95, "h": ALTO - 3.1},
		{"o": Vector3(ANCHO * 0.5, 0.0, -0.8), "t": Vector3(0, 0, -1), "n": Vector3(-1, 0, 0), "largo": fondo - 1.2, "y": 2.95, "h": ALTO - 3.1},
		{"o": Vector3(-ANCHO * 0.5 + 0.2, 0.0, 0.0), "t": Vector3(1, 0, 0), "n": Vector3(0, 0, -1), "largo": ANCHO * 0.5 - PUERTA_A - 0.5, "y": 1.0, "h": 2.3},
		{"o": Vector3(PUERTA_A + 0.3, 0.0, 0.0), "t": Vector3(1, 0, 0), "n": Vector3(0, 0, -1), "largo": ANCHO * 0.5 - PUERTA_A - 0.5, "y": 1.0, "h": 2.3},
	]
	var tramo := 0
	var a := 0.0
	for e in pared:
		var h := float(e["alto"]) - float(e.get("elevacion", 0.0))
		var an := float(e["ancho"])
		while tramo < tramos.size():
			var tr: Dictionary = tramos[tramo]
			var s := minf(1.0, float(tr["h"]) / maxf(h, 0.01))
			if a + an * s <= float(tr["largo"]):
				break
			tramo += 1
			a = 0.0
		if tramo >= tramos.size():
			tramo = 0                      # no deberia pasar: a la del fondo, aunque se solape
		var tr: Dictionary = tramos[tramo]
		var s := minf(1.0, float(tr["h"]) / maxf(h, 0.01))
		var n: Vector3 = tr["n"]
		var p: Vector3 = tr["o"] + tr["t"] * (a + an * s * 0.5)
		p.y = float(tr["y"])
		var pz := _pieza(e, "pared", p, atan2(-n.x, -n.z), s)
		pz["normal"] = n
		piezas.append(pz)
		objetivos.append(_objetivo_deco(e, p + Vector3(0.0, h * s * 0.5, 0.0) + n * float(e["fondo"]) * s * 0.5, s))
		a += an * s + 0.25
	# 4. Lo del techo, colgado sobre el pasillo central.
	var paso := minf(1.6, (fondo - ZONA_MOSTRADOR - ENTRADA - 0.6) / maxf(techo.size(), 1))
	for i in techo.size():
		var e: Dictionary = techo[i]
		var p := Vector3(0.0, ALTO, -(ENTRADA + 0.6 + (i + 0.5) * paso))
		piezas.append(_pieza(e, "techo", p, PI, 1.0))
		var o := _objetivo_deco(e, p - Vector3(0.0, 0.4, 0.0), 1.0)
		o["solo_precio"] = true
		objetivos.append(o)
	t["piezas"] = piezas
	t["maniquies"] = []
	var ids: Array = []
	for e in items:
		ids.append(str(e["id"]))
	t["ids"] = ids
	objetivos.append(_objetivo_vendedor(t))
	t["objetivos"] = objetivos


func _pieza(e: Dictionary, modo: String, pos: Vector3, giro: float, escala: float, huella := Vector2.ZERO) -> Dictionary:
	return {"modo": modo, "id": str(e["id"]), "modelo": str(e.get("modelo", "")), "pos": pos, "giro": giro,
		"escala": escala, "alto": float(e["alto"]) * escala, "huella": huella}


func _objetivo_deco(e: Dictionary, centro: Vector3, s: float) -> Dictionary:
	var r := maxf(float(e["ancho"]), float(e["alto"]) - float(e.get("elevacion", 0.0))) * s * 0.5
	return {"tipo": "deco", "id": str(e["id"]), "nombre": str(e.get("nombre", e["id"])), "pos": centro,
		"radio": clampf(r, 0.12, 1.2), "maqueta": s < 0.9}


# ============================================================
#  La cascara (siempre)
# ============================================================

func _levanta_cascara(t: Dictionary) -> void:
	if t["cascara"] != null and is_instance_valid(t["cascara"]):
		t["cascara"].queue_free()
	var c := Node3D.new()
	c.name = "Cascara"
	t["nodo"].add_child(c)
	t["cascara"] = c
	var D: float = t["fondo"]
	var W := ANCHO * 0.5
	var color: Color = t["def"]["color"]
	var pared := _mat_color(color.lerp(Color(0.92, 0.92, 0.9), 0.78))
	_bloque(c, -W - 0.15, W + 0.15, -0.3, 0.0, -D - 0.15, 0.6, _mat["suelo"])                 # suelo (y el umbral)
	_bloque(c, -W - 0.15, W + 0.15, ALTO, ALTO + 0.2, -D - 0.15, 0.0, _mat["techo"])           # techo
	_bloque(c, -W - 0.15, -W, 0.0, ALTO, -D, 0.0, pared)                                       # paredes
	_bloque(c, W, W + 0.15, 0.0, ALTO, -D, 0.0, pared)
	_bloque(c, -W - 0.15, W + 0.15, 0.0, ALTO, -D - 0.15, -D, pared)
	# Zocalo y una franja del color de la tienda.
	for s in [-1.0, 1.0]:
		_bloque(c, s * W - s * 0.03, s * W, 0.0, 0.15, -D, 0.0, _mat["oscuro"])
		_bloque(c, s * W - s * 0.02, s * W, 2.75, 2.85, -D, 0.0, _mat_color(color, 0.6))
	_bloque(c, -W, W, 2.75, 2.85, -D, -D + 0.02, _mat_color(color, 0.6))
	# Paneles de luz en el techo.
	var n := int(max(2, floor(D / 3.0)))
	for i in n:
		var z := -(D * (i + 0.5) / n)
		_bloque(c, -1.2, 1.2, ALTO - 0.04, ALTO, z - 0.6, z + 0.6, _mat["luz"])
	# Mostrador y el vendedor detras.
	_bloque(c, -1.9, 1.9, 0.0, 1.0, -(D - 1.6), -(D - 2.4) + 0.0, _mat["madera"])
	_bloque(c, -1.95, 1.95, 1.0, 1.06, -(D - 1.55), -(D - 2.45), _mat_color(color))
	_bloque(c, -1.9, 1.9, 0.1, 0.9, -(D - 2.4) + 0.01, -(D - 2.4) + 0.03, _mat_color(color, 0.8))
	# Luces: el alcance en unidades de modelo, como las del metro.
	var luces := int(ceil(D / 5.0))
	t["luces"] = []
	for i in luces:
		var l: OmniLight3D = _metro._luz(c, Vector3(0.0, ALTO - 0.4, -D * (i + 0.5) / luces), 8.5, 2.6, Color(1.0, 0.97, 0.92))
		l.visible = t["contenido"] != null
		t["luces"].append(l)
	# Rotulo tras el mostrador.
	_etiqueta(c, t["nombre"].to_upper(), Vector3(0.0, 1.2 if t["tipo"] == "ropa" else 1.05, -(D - 2.4) + 0.05), 0.0, 48, 0.006,
		color.lightened(0.3))


func _bloque(padre: Node3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(absf(x1 - x0), absf(y1 - y0), absf(z1 - z0))
	mi.mesh = b
	mi.material_override = mat
	mi.position = Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(mi)
	return mi


# El nombre de la tienda sobre la fachada, en el panel de color (ver blender_metro_esc.py).
func _rotulo_fachada(t: Dictionary) -> void:
	var def: Dictionary = t["def"]
	var k: int = def["k"]
	var pos := Vector3.ZERO
	var giro := 0.0
	match str(def["fachada"]):
		"fondo":
			pos = Vector3(CENTROS_Z[k], 5.0, 36.86)
			giro = PI
		"izq":
			pos = Vector3(-25.72, 5.0, CENTROS_X[k])
			giro = PI * 0.5
		"der":
			pos = Vector3(25.72, 5.0, CENTROS_X[k])
			giro = -PI * 0.5
	var r: Label3D = _metro._rotulo(self, t["nombre"].to_upper(), pos, giro, 64, 0.0062, Color(0.05, 0.05, 0.07), 0)
	r.shaded = false


# Un texto; los que se crean despues del horneado del metro se voltean aqui si la base es zurda.
func _etiqueta(padre: Node3D, texto: String, pos: Vector3, giro: float, fuente: int, pixel: float,
		color := Color(1, 1, 1), cerca := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = texto
	l.font_size = fuente
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 6
	l.position = pos
	l.rotation.y = giro
	if cerca > 0.0:
		# Solo de cerca: con cientos de precios, de lejos serian ruido. `cerca` va en unidades de modelo
		# y la distancia de visibilidad en las de mundo (el metro esta escalado).
		l.visibility_range_end = cerca * HANGAR.ESCALA
		l.visibility_range_end_margin = 1.0
	padre.add_child(l)
	# Antes del horneado del metro, lo voltea el (con los suyos); despues, aqui.
	if not _colisiones_pedidas:
		_metro._rotulos.append(l)
	elif global_transform.basis.determinant() < 0.0:
		l.scale.x = -1.0
	return l


# ============================================================
#  Colision (la pone el metro, en su base fisica)
# ============================================================

func colisiones() -> void:
	_colisiones_pedidas = true
	for t in _tiendas:
		for c in t["cuerpos"]:
			if is_instance_valid(c):
				c.queue_free()
		t["cuerpos"] = []
		var D: float = t["fondo"]
		var W := ANCHO * 0.5
		_caja(t, -W - 0.15, W + 0.15, -0.6, 0.0, -D - 0.15, 0.6)                    # suelo
		_caja(t, -W - 0.15, W + 0.15, ALTO, ALTO + 0.3, -D - 0.15, 0.6)            # techo
		_caja(t, -W - 0.4, -W, 0.0, ALTO, -D - 0.15, 0.0)
		_caja(t, W, W + 0.4, 0.0, ALTO, -D - 0.15, 0.0)
		_caja(t, -W - 0.4, W + 0.4, 0.0, ALTO, -D - 0.4, -D)
		_caja(t, -1.95, 1.95, 0.0, 1.06, -(D - 1.55), -(D - 2.45))                 # mostrador
		for p in t["piezas"]:
			match str(p["modo"]):
				"gondola":
					var c: Vector3 = p["pos"]
					_caja(t, c.x - GONDOLA_ANCHO * 0.5, c.x + GONDOLA_ANCHO * 0.5, 0.0, 2.6, c.z - GONDOLA_FONDO * 0.5, c.z + GONDOLA_FONDO * 0.5)
				"suelo":
					var c: Vector3 = p["pos"]
					var h: Vector2 = p["huella"]
					_caja(t, c.x - h.x * 0.5, c.x + h.x * 0.5, 0.0, clampf(float(p["alto"]), 0.3, 2.2), c.z - h.y * 0.5, c.z + h.y * 0.5)
		for m in t["maniquies"]:
			var c: Vector3 = m["pos"]
			_caja(t, c.x - 0.3, c.x + 0.3, 0.0, 1.9, c.z - 0.3, c.z + 0.3)
		_caja(t, -0.4, 0.4, 0.0, 1.9, -(D - 0.4), -(D - 1.2))                       # el vendedor
		t["bloque"] = _caja(t, -PUERTA_A, PUERTA_A, 0.0, PUERTA_H, Y_PUERTA - 0.2, Y_PUERTA + 0.2)   # la puerta
		_pinta_puerta(t)


# Caja en el marco del local -> caja del metro, en coordenadas absolutas del modelo.
func _caja(t: Dictionary, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> Node:
	var xf: Transform3D = t["nodo"].transform
	var gal := get_parent() as Node3D
	var a := Vector3(INF, INF, INF)
	var b := -a
	for px in [x0, x1]:
		for pz in [z0, z1]:
			var g: Vector3 = gal.position + xf * Vector3(px, 0.0, pz)
			a = Vector3(minf(a.x, g.x), 0.0, minf(a.z, g.z))
			b = Vector3(maxf(b.x, g.x), 0.0, maxf(b.z, g.z))
	var y := gal.position.y
	var cuerpo: Node = _metro._caja(a.x, b.x, y + y0, y + y1, a.z, b.z)
	t["cuerpos"].append(cuerpo)
	return cuerpo


# ============================================================
#  Carga y descarga del contenido
# ============================================================

func _process(delta: float) -> void:
	if _metro == null:
		return
	_vigila_ventana()
	var p = _pos_piloto()
	var t0 := Time.get_ticks_usec()
	for t in _tiendas:
		var en_el: bool = p != null and dentro(t, p)
		var dp: float = distancia_puerta(t, p) if p != null else INF
		if t["contenido"] == null and (en_el or dp < CARGA):
			_carga(t)
		var abre: bool = t["contenido"] != null and cargada(t) and (en_el or dp < ABRE)
		var antes: float = t["puerta"]
		t["puerta"] = move_toward(antes, 1.0 if abre else 0.0, delta / T_PUERTA)
		if t["puerta"] != antes:
			_pinta_puerta(t)
		if t["contenido"] != null and not en_el and dp > SUELTA and float(t["puerta"]) <= 0.0:
			_descarga(t)
	for t in _tiendas:
		if t["contenido"] != null:
			_avanza(t, t0)


# Distancia en planta del punto (coordenadas de la galeria) a la puerta de un local.
func distancia_puerta(t: Dictionary, p: Vector3) -> float:
	var l: Vector3 = (t["nodo"] as Node3D).transform.affine_inverse() * p
	if absf(l.y) > 6.0:
		return INF
	return Vector2(l.x, l.z - Y_PUERTA).length()


# Las hojas donde toca y, abierta, la colision fuera.
func _pinta_puerta(t: Dictionary) -> void:
	var n: float = t["puerta"]
	var suave := n * n * (3.0 - 2.0 * n)
	for h in t["hojas"]:
		(h["nodo"] as Node3D).position.x = float(h["signo"]) * PUERTA_A * suave
	if t["bloque"] != null and is_instance_valid(t["bloque"]):
		(t["bloque"] as CollisionObject3D).collision_layer = 0 if n > 0.6 else CAPA_METRO


# Dos hojas opacas que se esconden dentro de la pared, con una franja del color de la tienda.
func _monta_puerta(t: Dictionary) -> void:
	var color: Color = t["def"]["color"]
	var chapa := _mat_color(Color(0.2, 0.21, 0.24))
	var franja := _mat_color(color, 1.6)
	var p := Node3D.new()
	p.name = "Puerta"
	t["nodo"].add_child(p)
	for s: float in [-1.0, 1.0]:
		var hoja := Node3D.new()
		p.add_child(hoja)
		var c := s * PUERTA_A * 0.5
		_bloque(hoja, c - PUERTA_A * 0.5 + 0.01, c + PUERTA_A * 0.5 - 0.01, 0.0, PUERTA_H, Y_PUERTA - 0.05, Y_PUERTA + 0.05, chapa)
		# El canto que se junta con la otra hoja, y dos lineas horizontales, por las dos caras.
		_bloque(hoja, s * 0.02, s * 0.1, 0.1, PUERTA_H - 0.1, Y_PUERTA - 0.07, Y_PUERTA + 0.07, franja)
		for y in [1.1, 2.4]:
			_bloque(hoja, c - PUERTA_A * 0.4, c + PUERTA_A * 0.4, y, y + 0.05, Y_PUERTA - 0.06, Y_PUERTA + 0.06, franja)
		t["hojas"].append({"nodo": hoja, "signo": s})


# Los escaparates, iluminados del color de la tienda: el lema a un lado y "ABIERTO" al otro. Van entre la
# pared y el cristal de la fachada (tools/blender_metro_esc.py), en la cara de la galeria (z > 0.6).
func _escaparates(t: Dictionary, lema: String) -> void:
	var color: Color = t["def"]["color"]
	var luz := _mat_color(color.lerp(Color(1.0, 1.0, 1.0), 0.55), 0.7)
	for s: float in [-1.0, 1.0]:
		var x0 := s * (PUERTA_A + 0.2)
		var x1 := s * 2.8
		_bloque(t["nodo"], minf(x0, x1), maxf(x0, x1), 0.2, PUERTA_H, 0.605, 0.62, luz)
		var cx := (x0 + x1) * 0.5
		if s < 0.0:
			var l := _etiqueta(t["nodo"], lema, Vector3(cx, 1.9, 0.63), 0.0, 40, 0.0042, Color(0.08, 0.08, 0.1))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.width = 220.0
			l.outline_size = 0
			l.shaded = false
		else:
			var l := _etiqueta(t["nodo"], "ABIERTO", Vector3(cx, 2.3, 0.63), 0.0, 44, 0.004, Color(0.0, 0.42, 0.14))
			l.outline_size = 0
			l.shaded = false


# Donde esta el piloto, en coordenadas de la galeria (null sin piloto).
func _pos_piloto():
	var piloto = _metro.get("_piloto")
	if piloto == null or not is_instance_valid(piloto):
		return foco
	return global_transform.affine_inverse() * (piloto as Node3D).global_position


# Distancia en planta del punto al rectangulo del local (0 dentro).
func _distancia(t: Dictionary, p: Vector3) -> float:
	var l: Vector3 = (t["nodo"] as Node3D).transform.affine_inverse() * p
	if absf(l.y) > 12.0:
		return INF
	var dx := maxf(absf(l.x) - ANCHO * 0.5, 0.0)
	var dz := maxf(maxf(l.z - 0.0, -float(t["fondo"]) - l.z), 0.0)
	return Vector2(dx, dz).length()


func dentro(t: Dictionary, p: Vector3) -> bool:
	var l: Vector3 = (t["nodo"] as Node3D).transform.affine_inverse() * p
	return absf(l.x) < ANCHO * 0.5 and l.z < 0.0 and l.z > -float(t["fondo"]) and absf(l.y) < ALTO


func _carga(t: Dictionary) -> void:
	var c := Node3D.new()
	c.name = "Contenido"
	t["nodo"].add_child(c)
	t["contenido"] = c
	for l in t["luces"]:
		if is_instance_valid(l):
			l.visible = true
	var cola: Array = []
	for p in t["piezas"]:
		if p["modo"] == "gondola":
			_gondola(c, p["pos"], t["def"]["color"])
		else:
			var ruta: String = p["modelo"]
			if ruta != "" and not ResourceLoader.has_cached(ruta) and not _cargas.has(ruta):
				if ResourceLoader.load_threaded_request(ruta) == OK:
					_cargas[ruta] = true
			cola.append(p)
			if p["modo"] == "suelo":
				var h: Vector2 = p["huella"]
				var pos: Vector3 = p["pos"]
				_bloque(c, pos.x - h.x * 0.5 - 0.05, pos.x + h.x * 0.5 + 0.05, 0.0, 0.1, pos.z - h.y * 0.5 - 0.05, pos.z + h.y * 0.5 + 0.05, _mat["peana"])
	for m in t["maniquies"]:
		var pos: Vector3 = m["pos"]
		var pe := MeshInstance3D.new()
		var cil := CylinderMesh.new()
		cil.top_radius = 0.36
		cil.bottom_radius = 0.4
		cil.height = 0.12
		pe.mesh = cil
		pe.material_override = _mat["peana"]
		pe.position = pos + Vector3(0.0, 0.06, 0.0)
		pe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.add_child(pe)
		cola.append(m)
	cola.append({"modo": "vendedor"})
	t["cola"] = cola
	# Los precios y nombres, ya (son solo texto).
	for o in t["objetivos"]:
		_cartel(c, t, o)


func _descarga(t: Dictionary) -> void:
	if t["contenido"] != null and is_instance_valid(t["contenido"]):
		t["contenido"].queue_free()
	for l in t["luces"]:
		if is_instance_valid(l):
			l.visible = false
	t["contenido"] = null
	t["cola"] = []
	t["vendedor"] = null
	t["editado_aplicado"] = false


# Instancia lo pendiente de un local, sin pasarse del presupuesto del fotograma.
func _avanza(t: Dictionary, t0: int) -> void:
	var cola: Array = t["cola"]
	# Terminado de cargar: lo que los admins hayan cambiado dentro (MapaEditado.gd) se aplica ahora, que
	# el contenido se crea de nuevo cada vez que se entra.
	if cola.is_empty() and not bool(t.get("editado_aplicado", false)):
		t["editado_aplicado"] = true
		var me := get_node_or_null("/root/MapaEditado")
		if me != null and str(_metro.get("_ciudad_id")) != "":
			me.reaplica("subte", str(_metro.get("_ciudad_id")))
		return
	var i := 0
	while i < cola.size():
		if Time.get_ticks_usec() - t0 > PRESUPUESTO_MS * 1000.0:
			return
		var p: Dictionary = cola[i]
		if p.has("conjunto"):
			_maniqui(t, p)
		elif p["modo"] == "vendedor":
			_vendedor(t)
		else:
			var ruta: String = p["modelo"]
			var escena: PackedScene = null
			if _cargas.has(ruta):
				var estado := ResourceLoader.load_threaded_get_status(ruta)
				if estado == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					i += 1
					continue
				_cargas.erase(ruta)
				if estado == ResourceLoader.THREAD_LOAD_LOADED:
					escena = ResourceLoader.load_threaded_get(ruta) as PackedScene
			elif ruta != "":
				escena = load(ruta) as PackedScene
			if escena != null:
				_pon_pieza(t, p, escena)
		cola.remove_at(i)


func _pon_pieza(t: Dictionary, p: Dictionary, escena: PackedScene) -> void:
	var n := escena.instantiate() as Node3D
	if n == null:
		return
	n.name = "Pieza_" + str(p["id"])
	n.set_meta("deco_id", p["id"])
	var s: float = p["escala"]
	n.scale = Vector3.ONE * s
	n.rotation.y = p["giro"]
	n.position = p["pos"]
	t["contenido"].add_child(n)
	match str(p["modo"]):
		"pared":
			# El modelo esta pensado con el origen en la pared a su altura de siempre: aqui su parte de
			# abajo va a la cota del tramo.
			var caja := _caja_de(n)
			if caja.size != Vector3.ZERO:
				n.position.y = float(p["pos"].y) - (caja.position.y - n.position.y)
		"techo":
			var caja := _caja_de(n)
			if caja.size != Vector3.ZERO:
				n.position.y -= caja.end.y - ALTO + 0.02
		"estante":
			# Apoyado en la balda: por si el origen no esta en la base.
			var caja := _caja_de(n)
			if caja.size != Vector3.ZERO:
				n.position.y += float(p["pos"].y) + 0.02 - caja.position.y
	for mi in n.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# La caja de un nodo ya colocado, en el marco del local.
func _caja_de(n: Node3D) -> AABB:
	var caja := AABB()
	var primero := true
	var base := (n.get_parent() as Node3D).global_transform.affine_inverse()
	for v in n.find_children("*", "VisualInstance3D", true, false):
		var vi := v as VisualInstance3D
		var a: AABB = (base * vi.global_transform) * vi.get_aabb()
		caja = a if primero else caja.merge(a)
		primero = false
	return caja


func _gondola(c: Node3D, pos: Vector3, color: Color) -> void:
	var w := GONDOLA_ANCHO * 0.5
	var f := GONDOLA_FONDO * 0.5
	_metro._luz(c, pos + Vector3(0.0, 1.5, 1.1), 2.6, 1.3, Color(1.0, 0.97, 0.92))
	_bloque(c, pos.x - w, pos.x + w, 0.0, 0.1, pos.z - f, pos.z + f, _mat["oscuro"])
	_bloque(c, pos.x - w, pos.x + w, 0.1, BALDAS[-1] + 0.02, pos.z - f, pos.z - f + 0.04, _mat_color(color.lerp(Color(0.9, 0.9, 0.9), 0.6)))
	for s in [-1.0, 1.0]:
		_bloque(c, pos.x + s * w - s * 0.04, pos.x + s * w, 0.0, BALDAS[-1] + 0.02, pos.z - f, pos.z + f, _mat["metal"])
	for y in BALDAS:
		_bloque(c, pos.x - w, pos.x + w, y - 0.03, y, pos.z - f, pos.z + f, _mat["metal"])
		_bloque(c, pos.x - w, pos.x + w, y - 0.07, y, pos.z + f - 0.01, pos.z + f + 0.005, _mat_color(color, 0.4))


func _maniqui(t: Dictionary, m: Dictionary) -> void:
	var av = AVATAR.new()
	av.name = "Maniqui_" + str(m["conjunto"])
	var n := AVATAR.con_cuerpo(str(m["conjunto"]), str(m["cuerpo"]))
	if not ResourceLoader.exists("%s/%s_%s.tres" % [AVATAR.CARPETA_CONJUNTOS, m["cuerpo"], m["conjunto"]]):
		n = str(m["conjunto"])
	av.viste(n)
	av.position = m["pos"] + Vector3(0.0, 0.12, 0.0)
	av.rotation.y = PI                    # el frente del avatar es su -z: mira a la puerta
	t["contenido"].add_child(av)
	# Quieto: la pose de espera, parada en un punto distinto para cada uno.
	if av.animador != null:
		av.animador.play("Idle")
		av.animador.seek(fmod(float(m["pos"].x * 7.0 + m["pos"].z * 3.0), 1.5) + 1.6, true)
		av.animador.pause()


func _vendedor(t: Dictionary) -> void:
	var v: Array = t["def"]["vendedor"]
	var av = AVATAR.new()
	av.name = "Vendedor"
	var n := str(v[1])
	if not ResourceLoader.exists("%s/%s_%s.tres" % [AVATAR.CARPETA_CONJUNTOS, AVATAR.cuerpo_de(n), AVATAR.sin_cuerpo(n)]):
		n = "Mercader"
	av.viste(n)
	var D: float = t["fondo"]
	av.position = Vector3(0.0, 0.0, -(D - 0.8))
	av.rotation.y = PI
	t["contenido"].add_child(av)
	t["vendedor"] = av


# El precio y el nombre de cada cosa, delante de ella. Los que flotan miran de frente a la camara
# (BILLBOARD_ENABLED): en una ciudad la vertical es la del planeta, no la y del mundo, y con
# BILLBOARD_FIXED_Y salian torcidos.
func _cartel(c: Node3D, t: Dictionary, o: Dictionary) -> void:
	var pos: Vector3 = o["pos"]
	match str(o["tipo"]):
		"deco":
			var e := _deco(str(o["id"]))
			var precio := int(e.get("precio", -1))
			var cifra := (Idioma.t("%s cr") % _miles(precio)) if precio >= 0 else ""
			if o.has("canto"):
				# En la gondola, solo el precio en el canto de la balda: el nombre lo dice el aviso al
				# apuntar (con decenas de piezas juntas, los nombres flotando no se leen).
				if cifra != "":
					_etiqueta(c, cifra, o["canto"], 0.0, 22, 0.0022, Color(1.0, 1.0, 1.0), 3.0)
				return
			var texto := cifra if bool(o.get("solo_precio", false)) else str(o["nombre"]) + ("\n" + cifra if cifra != "" else "")
			if bool(o.get("maqueta", false)):
				texto += "  (maqueta)"
			var l := _etiqueta(c, texto, pos + Vector3(0.0, float(o["radio"]) + 0.12, 0.0), 0.0, 26, 0.0032, Color(1.0, 0.95, 0.8), 4.5)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		"conjunto":
			var precio := int(o.get("precio", -1))
			var texto := str(o["nombre"]) + (Idioma.t("\n%s cr") % _miles(precio) if precio >= 0 else "")
			if precio == 0:
				texto = str(o["nombre"]) + Idioma.t("\nGratis")
			var l := _etiqueta(c, texto, Vector3(pos.x, 2.15, pos.z), 0.0, 24, 0.003, Color(1.0, 0.95, 0.8), 2.6)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		"vendedor":
			var l := _etiqueta(c, Idioma.t("%s\n%s") % [o["nombre"], t["nombre"]], Vector3(pos.x, 2.25, pos.z), 0.0, 36, 0.0045,
				(t["def"]["color"] as Color).lightened(0.4), 9.0)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED


static func _miles(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "." + out
	return ("-" if n < 0 else "") + out


# ============================================================
#  Apuntar y comprar
# ============================================================

# Lo que el piloto tiene delante y a mano: {tienda, objetivo} o {}.
func apuntado() -> Dictionary:
	var p = _pos_piloto()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if p == null or cam == null:
		return {}
	var inv := global_transform.affine_inverse()
	var co: Vector3 = inv * cam.global_position
	var cd: Vector3 = (inv.basis * -cam.global_transform.basis.z).normalized()
	var mejor := {}
	var mejor_r := 1.0
	for t in _tiendas:
		if t["contenido"] == null or _distancia(t, p) > ALCANCE:
			continue
		if float(t["puerta"]) < 0.5 and not dentro(t, p):
			continue
		var xf: Transform3D = (t["nodo"] as Node3D).transform
		for o in t["objetivos"]:
			var pg: Vector3 = xf * (o["pos"] as Vector3)
			if Vector2(pg.x - p.x, pg.z - p.z).length() > ALCANCE:
				continue
			var v := pg - co
			var dist := v.length()
			if dist < 0.05:
				continue
			var ang := acos(clampf(v.normalized().dot(cd), -1.0, 1.0))
			var r := ang / (atan((float(o["radio"]) + 0.1) / dist) + 0.04)
			if r < mejor_r:
				mejor_r = r
				mejor = {"tienda": t, "objetivo": o}
	return mejor


func tienda_en(p: Vector3) -> Dictionary:
	for t in _tiendas:
		if dentro(t, p):
			return t
	return {}


func aviso() -> String:
	if _ventana_abierta():
		return ""
	var a := apuntado()
	if not a.is_empty():
		var o: Dictionary = a["objetivo"]
		match str(o["tipo"]):
			"deco":
				var e := _deco(str(o["id"]))
				var txt := Idioma.t("E — %s") % o["nombre"]
				if e.has("precio"):
					txt += Idioma.t("   ·   %s cr") % _miles(int(e["precio"]))
				var red := _red()
				var tengo := int(red.deco_inventario.get(str(o["id"]), 0)) if red != null and red.get("deco_inventario") is Dictionary else 0
				if tengo > 0:
					txt += Idioma.t("   (tienes %d)") % tengo
				return txt
			"conjunto":
				return Idioma.t("E — Probarse «%s»") % o["nombre"]
			"vendedor":
				return Idioma.t("E — Hablar con %s (%s)") % [o["nombre"], a["tienda"]["nombre"]]
	var p = _pos_piloto()
	if p != null:
		var t: Dictionary = tienda_en(p)
		if not t.is_empty():
			return str(t["nombre"])
	return ""


# E. Devuelve true si la ha usado (tambien con una ventana abierta: que no la use nadie mas).
func interactua() -> bool:
	if _ventana_abierta():
		return true
	var a := apuntado()
	if a.is_empty():
		return false
	var t: Dictionary = a["tienda"]
	var o: Dictionary = a["objetivo"]
	match str(o["tipo"]):
		"deco":
			return _abre_deco(t, str(o["id"]))
		"conjunto":
			return _abre_ropa(t, str(o["id"]))
		"vendedor":
			if t["tipo"] == "ropa":
				return _abre_ropa(t, "")
			if t["vendedor"] != null and is_instance_valid(t["vendedor"]):
				t["vendedor"].accion("Saludar")
			return _abre_deco(t, "")
	return false


func _abre_deco(t: Dictionary, id: String) -> bool:
	var main := get_node_or_null("/root/Main")
	var tienda = main.get("deco_tienda") if main != null else null
	if tienda == null or not tienda.has_method("abre_local"):
		return false
	tienda.abre_local(t["ids"], id, t["nombre"])
	_abre_ventana(tienda)
	return true


func _abre_ropa(t: Dictionary, conjunto: String) -> bool:
	var main := get_node_or_null("/root/Main")
	var menu = main.find_child("MenuAtuendo", true, false) if main != null else null
	if menu == null:
		return false
	menu.abre_tienda(t["conjuntos"], conjunto, t["nombre"].to_upper())
	_abre_ventana(menu)
	return true


func _abre_ventana(v: Node) -> void:
	_ventana = v
	var piloto = _metro.get("_piloto")
	if piloto != null and is_instance_valid(piloto):
		piloto.usar_mando = true
		piloto.mando = Vector2.ZERO


func _ventana_abierta() -> bool:
	if _ventana == null or not is_instance_valid(_ventana):
		return false
	if _ventana.has_method("abierto"):
		return _ventana.abierto()
	return (_ventana as CanvasItem).visible


# Al cerrarse la ventana, el piloto vuelve a moverse y a mirar con el raton.
func _vigila_ventana() -> void:
	if _ventana == null or _ventana_abierta():
		return
	_ventana = null
	var piloto = _metro.get("_piloto")
	if piloto != null and is_instance_valid(piloto):
		piloto.usar_mando = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------
#  Para los bancos
# ------------------------------------------------------------

func tiendas() -> Array:
	return _tiendas


func cargada(t: Dictionary) -> bool:
	return t["contenido"] != null and (t["cola"] as Array).is_empty()
