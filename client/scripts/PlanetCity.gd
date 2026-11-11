extends Node3D

# ============================================================
#  CIUDADES PLANETARIAS
#
#  Las ciudades NO se generan aqui. Vienen del servidor ya calculadas
#  (server/planet_cities.js) con su direccion, su radio y, sobre todo,
#  la cota exacta de su cubierta.
#
#  Eso es deliberado: una ciudad es una entidad discreta, asi que se
#  puede transmitir. No hace falta replicar ninguna funcion en tres
#  lenguajes ni vigilar paridad numerica, que es el problema que da el
#  relieve. La plataforma sobre la que se posa la nave y la que se ve
#  en pantalla son la misma porque las dos salen del mismo numero.
#
#  LA CIUDAD SE APOYA EN EL RELIEVE, NO LO TAPA
#
#  Solo se allana la PLATAFORMA -la losa de la pista, 170 de radio-.
#  Todo lo demas -edificios, calles, farolas- se coloca a la cota que
#  tenga el terreno debajo, cada cosa con su zocalo enterrado.
#
#  Antes la losa abarcaba la ciudad entera, 900 de radio, y por tanto
#  tenia que quedar por encima del punto mas alto en 900 unidades a la
#  redonda: las cubiertas flotaban entre 49 y 123 unidades sobre el
#  suelo del centro y la ciudad se leia como un disco pegado encima del
#  planeta. Ahora la losa flota entre 22 y 46, y fuera de ella la ciudad
#  sube y baja con las dunas.
#
#  El terreno NO se aplana. Aplanarlo obligaria a meter la lista de
#  ciudades en la funcion de relieve de los tres archivos y a vigilar su
#  paridad numerica, que es la zona de riesgo del repositorio.
#
#  Nada de esto afecta a la colision: el servidor solo considera suelo
#  posable la cubierta DENTRO del radio de pista, igual que antes. Los
#  edificios nunca han tenido colision.
#
#  TRAMA DE CALLES
#
#  Los edificios no se esparcen al azar: se levantan sobre una retícula
#  de manzanas alineadas. Esparcirlos daba un matorral de torres sin
#  huecos, y lo que hace que una ciudad se lea como ciudad -y que se
#  pueda volar por dentro- son las CALLES: cañones rectos, con las
#  fachadas enfrentadas y el suelo encendido al fondo.
# ============================================================

const TERRENO := preload("res://scripts/PlanetTerrain.gd")
const HANGAR := preload("res://scripts/HangarCiudad.gd")
const RUINAS := preload("res://scripts/RuinasPlaneta.gd")

# Lados del prisma de la plataforma. Con 900 de radio, 28 lados dejaban
# segmentos de 200 unidades y el borde se veia claramente poligonal.
const PLATFORM_SIDES := 64

# Anchura del talud que baja del borde de la losa hasta el terreno. Sin
# el, la losa termina en un canto vertical y se lee como una moneda
# apoyada de canto sobre la duna.
const TALUD := 55.0

# Cuanto se entierra el zocalo de cada edificio por debajo del terreno
# que tiene debajo. Tiene que cubrir el desnivel que hay a lo ancho de
# la parcela, o en una ladera se ve el aire por la esquina de abajo.
const ZOCALO := 26.0

# Trama urbana, en unidades de mundo. Manzana de 120 con calles de 26
# deja bloques de 94 y edificios de unos 40: la calle es lo bastante
# ancha para entrar volando y lo bastante estrecha para que las dos
# fachadas se vean a la vez.
const MANZANA := 120.0
const CALLE := 26.0

# Neon. En el alfa del color de vertice, esta banda significa "luz
# propia de color, encendida sobre todo de noche"; 1.0 sigue siendo la
# baliza que no se apaga nunca. Ver la cabecera de planet_city.gdshader.
const NEON_ALFA := 0.93
const NEON := [
	Color(0.16, 0.95, 1.00),   # cian
	Color(1.00, 0.22, 0.60),   # magenta
	Color(1.00, 0.55, 0.10),   # ambar
	Color(0.40, 1.00, 0.38),   # verde
	Color(0.58, 0.44, 1.00),   # violeta
]

# Trafico aereo: corrientes de luces por encima de las calles. Es lo que
# hace que la ciudad parezca HABITADA, y no cuesta nada: son puntos de
# luz puramente visuales, asi que no hay que replicarlos en el servidor
# ni ponerse de acuerdo con nadie sobre donde estan.
# Al 40% de lo que habia (14 x 34 = 476). Se bajan las DOS cosas: menos
# corrientes y menos luces en cada una. Recortando solo los coches, las
# catorce lineas seguian cruzando el cielo y la ciudad seguia pareciendo
# una autopista; recortando solo los carriles, los que quedaban se veian
# como collares apretados.
const CARRILES := 9
const COCHES_POR_CARRIL := 21
# Puntos por carril con los que se guarda la cota del terreno debajo.
const PERFIL_CARRIL := 24

# Mas alla de esta distancia la geometria de la ciudad se apaga y toma
# el relevo el resplandor que pinta el shader del planeta.
#
# Hace falta porque de lejos la ciudad son unos pocos pixeles de
# geometria OSCURA justo encima de su propio resplandor: desde el lado
# nocturno se veia un halo de luz con un agujero negro en medio. Con
# ciudades de 900 de radio el corte tiene que estar mucho mas lejos que
# los 3600 de cuando median 300, o se ve desaparecer de golpe.
const VISIBLE_RANGE := 9000.0

# EDIFICIOS MODELADOS. Cada ciudad tiene un ESTILO (lo manda el servidor: marmol, cristal, adobe,
# generica, basalto) y cada estilo una biblioteca de edificios hechos en Blender
# (tools/blender_ciudad.py -> assets/ciudad/<estilo>_<id>.glb + edificios.json). Se plantan con
# MultiMesh y se pintan con el mismo shader de la ciudad (llevan color de vertice: RGB fachada, alfa
# luz propia), asi que las ventanas y el neon salen del shader. Lejos, en vez del modelo se dibuja su
# silueta en cajas. Si la ciudad no trae estilo, o no hay catalogo, se levantan los prismas de siempre.
const CATALOGO_RUTA := "res://assets/ciudad/edificios.json"
# Hasta donde se dibujan los modelos, y desde donde las siluetas: se solapan para no ver saltos.
const RANGO_EDIFICIOS := 5500.0
const RANGO_SILUETAS := 5000.0
# Altura maxima de un edificio modelado, escala incluida.
const TOPE_ALTURA := 560.0

# MOBILIARIO URBANO Y PLAZAS. Cada estilo tiene su farola, banco, arboles, puesto y dos centros de
# plaza (tools/blender_ciudad_props.py -> assets/ciudad/prop_<estilo>_<id>.glb + props.json). Las
# calles llevan farolas a ambos lados con arboles y bancos de trecho en trecho, y una de cada diez
# manzanas es una PLAZA: losa, centro (fuente, templete, holo...), arboles en corona, bancos mirando
# al centro, farolas y puestos. Todo con MultiMesh; los objetos pequeños se apagan pronto.
const PROPS_RUTA := "res://assets/ciudad/props.json"
const PLAZA_PROB := 0.10
const RANGO_PROPS := 2400.0
const RANGO_CENTROS := 5200.0
# Longitud de cada tramo de calle: mas corto, menos se despega o se entierra en el relieve.
const TRAMO_CALLE := 12.0
const SEP_FAROLAS := 34.0
const SEP_ARBOLES := 68.0
const SEP_BANCOS := 102.0
# Suelo de la plaza y color (apagado) de sus filetes encendidos, por estilo.
const PLAZA_PAL := {
	"adobe": {"suelo": Color(0.165, 0.115, 0.070, 0.0), "neon": Color(0.55, 0.32, 0.10), "calzada": Color(0.115, 0.080, 0.050, 0.0), "acera": Color(0.20, 0.145, 0.09, 0.0)},
	"marmol": {"suelo": Color(0.205, 0.195, 0.170, 0.0), "neon": Color(0.55, 0.42, 0.14), "calzada": Color(0.150, 0.145, 0.130, 0.0), "acera": Color(0.245, 0.235, 0.205, 0.0)},
	"cristal": {"suelo": Color(0.075, 0.085, 0.100, 0.0), "neon": Color(0.10, 0.45, 0.52), "calzada": Color(0.050, 0.055, 0.065, 0.0), "acera": Color(0.11, 0.12, 0.14, 0.0)},
	"generica": {"suelo": Color(0.090, 0.090, 0.095, 0.0), "neon": Color(0.52, 0.26, 0.06), "calzada": Color(0.060, 0.060, 0.065, 0.0), "acera": Color(0.13, 0.125, 0.12, 0.0)},
	"basalto": {"suelo": Color(0.035, 0.030, 0.032, 0.0), "neon": Color(0.70, 0.16, 0.03), "calzada": Color(0.022, 0.020, 0.022, 0.0), "acera": Color(0.06, 0.05, 0.05, 0.0)},
}
# TRASTOS DE AZOTEA (tools/blender_ciudad_azotea.py, piezas sacadas de CyberScape Pro): cajas de
# maquinas, extractores y mastiles con baliza, plantados en los huecos planos de cada cubierta que el
# script encontro lanzando rayos sobre el modelo. Cuanto se llena cada estilo: el estilo marmol no
# lleva maquinas; el adobe, pocas y sin antenas.
const AZOTEA_RUTA := "res://assets/ciudad/azotea.json"
const AZOTEA_ESTILOS := {"cristal": 0.85, "generica": 0.9, "basalto": 0.6, "adobe": 0.3}
const RANGO_AZOTEA := 2600.0
static var _azotea_json: Dictionary = {}
static var _azotea_leida := false
var _mallas_azotea: Dictionary = {}
static var _props: Dictionary = {}
static var _props_leidos := false
var _mallas_prop: Dictionary = {}
static var _catalogo: Dictionary = {}
static var _catalogo_leido := false
var _mallas_edificio: Dictionary = {}

var planet_radius: float = 7000.0
# Semilla y nivel del mar del planeta. Hacen falta para saber a que cota
# esta el terreno debajo de cada edificio: la ciudad ya no se apoya en
# una losa plana.
var terrain_seed: float = 0.0
var sea_level: float = 0.0
# Sentido de propagacion de la luz de la estrella. Se recibe de fuera:
# buscarla en /root/Main desde aqui fallaba en cualquier contexto que no
# fuese la escena principal, y la ciudad se creia de noche siempre.
var sun_direction: Vector3 = Vector3(0.302, -0.822, 0.483)
var _built: bool = false
# Una entrada por ciudad: su MultiMesh de trafico y los carriles.
var _traficos: Array = []
var _reloj: float = 0.0
# Ciudades cuya geometria se esta construyendo en otro hilo.
var _en_obra: Array = []
# Hangares por id de ciudad. ShipController los consulta para saber
# cuanto ha bajado la plataforma bajo sus pies.
var _hangares: Dictionary = {}


# cities: lista de diccionarios o estructura con ciudades, yacimientos y ruinas.
func setup(p_radius: float, p_data, p_sun: Vector3 = Vector3.ZERO,
		p_seed: float = 0.0, p_sea: float = 0.0) -> void:
	planet_radius = p_radius
	terrain_seed = p_seed
	sea_level = p_sea
	if p_sun.length_squared() > 0.0001:
		sun_direction = p_sun.normalized()
	if _built:
		return

	var city_list: Array = []
	var deposit_list: Array = []
	var poi_list: Array = []

	if p_data is Dictionary:
		city_list = p_data.get("cities", [])
		deposit_list = p_data.get("deposits", [])
		poi_list = p_data.get("pois", [])
	elif p_data is Array:
		city_list = p_data

	for c in city_list:
		if c is Dictionary:
			_add_city(c)

	for dep in deposit_list:
		if dep is Dictionary:
			_add_deposit_marker(dep)

	for poi in poi_list:
		if poi is Dictionary:
			_add_poi_structure(poi)

	_built = true


# Se comprueba cada fotograma: es un puñado de nodos y una distancia.
func _process(delta: float) -> void:
	_recoge_obra()

	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for hijo in get_children():
		var n3 := hijo as Node3D
		if n3 == null:
			continue
		n3.visible = cam.global_position.distance_to(n3.global_position) < VISIBLE_RANGE

	_hangares_cerca(cam, delta)

	_reloj += delta
	_mueve_trafico()


# Monta y suelta los hangares segun la distancia, y les pasa si hay una
# nave posada en su ciudad.
#
# Un hangar son 375 mallas: tenerlos los cuatro montados serian 1500
# llamadas de dibujo por algo dentro de lo cual solo se puede estar en un
# sitio a la vez.
func _hangares_cerca(cam: Camera3D, delta: float) -> void:
	# Que ciudad tiene una nave posada. Se mira la del JUGADOR: el
	# servidor no manda donde estan posados los demas con ese detalle, y
	# el ascensor de una ciudad vacia tiene que estar arriba, listo.
	var ciudad_posada := ""
	var red := get_node_or_null("/root/NetworkManager")
	var main := get_node_or_null("/root/Main")
	if red != null and main != null:
		var nave = main.active_ships.get(red.local_player_id)
		# `taking_off` es lo que hace que el ascensor SUBA con la nave
		# encima. La nave sigue posada -para el servidor no se ha movido-,
		# pero la plataforma se va a la pista y la nave con ella. Sin
		# esto, al despegar la nave aparecia arriba de golpe.
		var subiendo: bool = nave != null and is_instance_valid(nave) and nave.taking_off
		if nave != null and is_instance_valid(nave) and nave.is_landed and not subiendo and not nave.guardada:
			ciudad_posada = str(nave.landed_city_id)

	for id in _hangares:
		var hg: Node3D = _hangares[id]
		if not is_instance_valid(hg):
			continue
		# Con histeresis: se monta a RANGO y se desmonta un 15 % mas lejos.
		# Sin ella, volando en torno a 2600 m de una ciudad el hangar (375
		# mallas, luces y colisiones) se montaba y desmontaba una y otra vez,
		# y cada montaje era un tiron.
		var rango: float = HANGAR.RANGO * (1.15 if hg.montado() else 1.0)
		var cerca := cam.global_position.distance_to(hg.global_position) < rango
		if cerca and not hg.montado():
			hg.monta()
		elif not cerca and hg.montado():
			hg.desmonta()
		if hg.montado():
			# Si el servidor lleva una fase en esta plataforma (aterrizar, guardar, pedir la nave), esa
			# manda; si no, el modo local de siempre.
			var fase := _fase_del_hangar(str(id), main)
			if not fase.is_empty():
				hg.pon_fase(str(fase["fase"]), (_ahora_servidor_ms() - float(fase["t0"])) / 1000.0)
			else:
				hg.suelta_fase()
			hg.actualiza(str(id) == ciudad_posada, delta)


# La fase que DIBUJA la plataforma de una ciudad: {fase, t0, nave} o vacio.
#
# 12/10/2026: cada nave lleva su propia fase (server/hangar_ciudad.js), y varias pueden estar a la vez en el
# hangar: una guardandose, otra saliendo del almacen, otra esperando a su piloto en la bahia. La plataforma que se
# ve es UNA, asi que cada jugador ve la suya:
#   1. la de su propia nave (o la de la nave en la que va de visita);
#   2. si no, la de la nave que esta ahora en la boca del pozo (posandose o subiendo), la mas reciente;
#   3. si no, la de la ultima nave que se movio en el hangar.
# Las demas naves que estan bajo la cubierta no se dibujan (ver nave_visible_en_hangar): estan en "su" bahia.
# Antes se cogia la primera nave posada que se encontrase, con su fase, y las demas bajaban igual con esa
# plataforma: naves unas encima de otras y la plataforma saltando de una a otra.
const _FASES_BOCA := ["espera", "baja", "sube"]
var _seguida: Dictionary = {}      # id de ciudad -> la nave cuya fase dibuja la plataforma

func _fase_del_hangar(id: String, main: Node) -> Dictionary:
	_seguida.erase(id)
	if main == null:
		return {}
	var red := get_node_or_null("/root/NetworkManager")
	var propia = main.active_ships.get(red.local_player_id) if red != null else null
	var de_visita = null
	var hi = main.get("current_hangar_node")
	if hi != null and is_instance_valid(hi):
		de_visita = hi.get("_nave_en_vista")
	for n in [propia, de_visita]:
		if _tiene_fase_en(n, id):
			_seguida[id] = n
			return {"fase": n.hangar_fase, "t0": n.hangar_t0, "nave": n}
	var mejor = null
	var mejor_boca := false
	for n in main.active_ships.values():
		if not _tiene_fase_en(n, id):
			continue
		var boca: bool = str(n.hangar_fase) in _FASES_BOCA
		if mejor == null or (boca and not mejor_boca) or (boca == mejor_boca and float(n.hangar_t0) > float(mejor.hangar_t0)):
			mejor = n
			mejor_boca = boca
	if mejor == null:
		return {}
	_seguida[id] = mejor
	return {"fase": mejor.hangar_fase, "t0": mejor.hangar_t0, "nave": mejor}


func _tiene_fase_en(n, id: String) -> bool:
	return n != null and is_instance_valid(n) and n.is_landed and str(n.landed_city_id) == id 		and str(n.hangar_fase) != "" and str(n.hangar_fase) != "guardada"


# Cuanto ha bajado ESTA nave en el hangar de su ciudad (unidades de mundo), por su propia fase. Cero si no esta en
# ninguna o si el hangar no esta montado.
func caida_de_nave(n: Node) -> float:
	if n == null or not _tiene_fase_en(n, str(n.landed_city_id)):
		return 0.0
	var hg = _hangares.get(str(n.landed_city_id))
	if hg == null or not is_instance_valid(hg) or not hg.montado():
		return 0.0
	return HANGAR.caida_de_fase(str(n.hangar_fase), (_ahora_servidor_ms() - float(n.hangar_t0)) / 1000.0)


# Si una nave posada en el hangar se dibuja. Las que estan bajo la cubierta y no son la que sigue la plataforma
# que ve este jugador estan en otra bahia: no se dibujan (si no, saldrian una encima de otra).
func nave_visible_en_hangar(n: Node) -> bool:
	if caida_de_nave(n) < 1.0:
		return true
	return _seguida.get(str(n.landed_city_id)) == n


func _ahora_servidor_ms() -> float:
	var red := get_node_or_null("/root/NetworkManager")
	var desfase: float = float(red.reloj_servidor_ms) if red != null else 0.0
	return Time.get_unix_time_from_system() * 1000.0 + desfase


# El nodo del hangar de una ciudad, o null. Lo pide el modo a pie, que
# necesita su vertical y su escala para colocar al piloto.
func hangar_de(id_ciudad: String) -> Node3D:
	var hg = _hangares.get(id_ciudad)
	return hg if (hg != null and is_instance_valid(hg)) else null


# Cuanto ha bajado la plataforma del hangar de una ciudad. Cero si no hay
# hangar montado alli.
func caida_hangar(id_ciudad: String) -> float:
	var hg = _hangares.get(id_ciudad)
	if hg == null or not is_instance_valid(hg) or not hg.montado():
		return 0.0
	return hg.caida()


# ------------------------------------------------------------
#  Construccion en otro hilo
# Eje por el que se mueve el ascensor de una ciudad, en coordenadas del
# mundo, o el vector cero si alli no hay hangar montado.
#
# Lo pide la nave para bajar con la plataforma. Parece un detalle y no lo
# es: la nave conserva la actitud en la que se la deje -el servidor no la
# nivela al posarse-, asi que su "arriba" no es el del hangar, y bajar 33
# unidades por un eje inclinado la desplaza de lado varias unidades sobre
# una plataforma que mide 12 de radio. Se veia deslizarse hacia un lado
# mientras bajaba.
func eje_hangar(id_ciudad: String) -> Vector3:
	var hg = _hangares.get(id_ciudad)
	if hg == null or not is_instance_valid(hg) or not hg.montado():
		return Vector3.ZERO
	return hg.global_transform.basis.y.normalized()


# ------------------------------------------------------------
#
#  Una ciudad de 900 de radio son unos mil edificios y cerca de 120.000
#  vertices. Montar sus arrays cuesta del orden de cien milisegundos, y
#  con cuatro ciudades por planeta eso es casi medio segundo de tiron al
#  llegar. Se construye en el WorkerThreadPool y solo la creacion de la
#  malla -que sube datos a la GPU- vuelve al hilo principal.
#
#  Es seguro porque la ciudad es SOLO VISUAL: lo que se pisa es la cota
#  de la cubierta, que viene del servidor, y nadie lee esta malla.

# Una ciudad liberada con su malla aun construyendose en otro hilo -al
# cambiar de sistema, o al cerrar el juego nada mas entrar- hacia que Godot
# reventara al salir (0xC0000005, sin un mensaje): la tarea seguia escribiendo
# en los datos de un nodo ya liberado. Se espera a las que queden, como hacen
# PlanetSurface, ShipAudio y ShipController.
func _exit_tree() -> void:
	for obra in _en_obra:
		WorkerThreadPool.wait_for_task_completion(obra["tarea"])
	_en_obra.clear()


func _recoge_obra() -> void:
	for k in range(_en_obra.size() - 1, -1, -1):
		var obra: Dictionary = _en_obra[k]
		if not WorkerThreadPool.is_task_completed(obra["tarea"]):
			continue
		WorkerThreadPool.wait_for_task_completion(obra["tarea"])
		var mi: MeshInstance3D = obra["nodo"]
		var m: Malla = obra["malla"]
		mi.mesh = m.hacer_malla()
		var ctx: Dictionary = obra.get("ctx", {})
		if ctx.has("arqs"):
			var sil: MeshInstance3D = obra["siluetas"]
			sil.mesh = (ctx["lejos"] as Malla).hacer_malla()
			var edif := _planta_edificios(obra["holder"], str(obra["estilo"]), ctx)
			if ctx.has("azo_inst"):
				_planta_azotea(obra["holder"], ctx, edif)
			# Los edificios que los admins hayan movido u ocultado (MapaEditado.gd).
			var me := get_node_or_null("/root/MapaEditado")
			var hid := str((obra["holder"] as Node3D).get_meta("ciudad_id", ""))
			if me != null and hid != "":
				me.reaplica.call_deferred("ciudad", hid)
			if ctx.has("props"):
				_planta_props(obra["holder"], str(obra["estilo"]), ctx)
				# Donde estan las plazas (coordenadas locales de la ciudad): lo usan los bancos de fotos.
				(obra["holder"] as Node3D).set_meta("plazas", ctx["plazas"])
		_en_obra.remove_at(k)


# Los edificios de un estilo, si esta el catalogo. Vacio = ciudad de prismas.
static func _catalogo_de(estilo: String) -> Array:
	if not _catalogo_leido:
		_catalogo_leido = true
		if FileAccess.file_exists(CATALOGO_RUTA):
			var j = JSON.parse_string(FileAccess.get_file_as_string(CATALOGO_RUTA))
			if j is Dictionary:
				_catalogo = j
	var lista = _catalogo.get(estilo, [])
	return lista if lista is Array else []


# Props de un estilo agrupados por categoria: {farola: [ids], banco: [...], arbol: [...], ...}.
static func _props_de(estilo: String) -> Dictionary:
	if not _props_leidos:
		_props_leidos = true
		if FileAccess.file_exists(PROPS_RUTA):
			var j = JSON.parse_string(FileAccess.get_file_as_string(PROPS_RUTA))
			if j is Dictionary:
				_props = j
	var lista = _props.get(estilo, [])
	var out := {}
	if lista is Array:
		for p in lista:
			var cat := str(p["cat"])
			if not out.has(cat):
				out[cat] = []
			(out[cat] as Array).append(str(p["id"]))
	return out


func _mesh_prop(estilo: String, id: String) -> Mesh:
	var clave := "prop_%s_%s" % [estilo, id]
	if _mallas_prop.has(clave):
		return _mallas_prop[clave]
	var mesh: Mesh = null
	var ruta := "res://assets/ciudad/%s.glb" % clave
	if ResourceLoader.exists(ruta):
		var ps := load(ruta) as PackedScene
		if ps != null:
			var nodo := ps.instantiate()
			var pila: Array = [nodo]
			while not pila.is_empty() and mesh == null:
				var n: Node = pila.pop_back()
				if n is MeshInstance3D:
					mesh = (n as MeshInstance3D).mesh
				pila.append_array(n.get_children())
			nodo.free()
	_mallas_prop[clave] = mesh
	return mesh


func _planta_props(holder: Node3D, estilo: String, ctx: Dictionary) -> void:
	var props: Dictionary = ctx["props"]
	var mat := _make_material()
	for clave in props.keys():
		var lista: Array = props[clave]
		var partes := str(clave).split("|")
		var mesh := _mesh_prop(estilo, partes[1])
		if mesh == null or lista.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = lista.size()
		for i in range(lista.size()):
			mm.set_instance_transform(i, lista[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Mobiliario_" + str(clave).replace("|", "_")
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if partes[0] == "centro" \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = RANGO_CENTROS if partes[0] == "centro" else RANGO_PROPS
		holder.add_child(mmi)


func _mesh_edificio(estilo: String, id: String) -> Mesh:
	var clave := "%s_%s" % [estilo, id]
	if _mallas_edificio.has(clave):
		return _mallas_edificio[clave]
	var mesh: Mesh = null
	var ruta := "res://assets/ciudad/%s.glb" % clave
	if ResourceLoader.exists(ruta):
		var ps := load(ruta) as PackedScene
		if ps != null:
			var nodo := ps.instantiate()
			var pila: Array = [nodo]
			while not pila.is_empty() and mesh == null:
				var n: Node = pila.pop_back()
				if n is MeshInstance3D:
					mesh = (n as MeshInstance3D).mesh
				pila.append_array(n.get_children())
			nodo.free()
	_mallas_edificio[clave] = mesh
	return mesh


# Un MultiMesh por tipo de edificio: cientos de torres, un punado de llamadas de dibujo.
# Devuelve el nodo de cada tipo (indice de arquetipo -> MultiMeshInstance3D).
func _planta_edificios(holder: Node3D, estilo: String, ctx: Dictionary) -> Dictionary:
	var out := {}
	var arqs: Array = ctx["arqs"]
	var inst: Dictionary = ctx["inst"]
	var mat := _make_material()
	for idx in inst.keys():
		var lista: Array = inst[idx]
		var mesh := _mesh_edificio(estilo, str(arqs[idx]["id"]))
		if mesh == null or lista.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = lista.size()
		for i in range(lista.size()):
			mm.set_instance_transform(i, lista[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Edificios_" + str(arqs[idx]["id"])
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mmi.visibility_range_end = RANGO_EDIFICIOS
		holder.add_child(mmi)
		out[idx] = mmi
	return out


static func _azotea_cat() -> Dictionary:
	if not _azotea_leida:
		_azotea_leida = true
		if FileAccess.file_exists(AZOTEA_RUTA):
			var j = JSON.parse_string(FileAccess.get_file_as_string(AZOTEA_RUTA))
			if j is Dictionary:
				_azotea_json = j
	return _azotea_json


func _mesh_azotea(id: String) -> Mesh:
	if _mallas_azotea.has(id):
		return _mallas_azotea[id]
	var mesh: Mesh = null
	var ruta := "res://assets/ciudad/azotea_%s.glb" % id
	if ResourceLoader.exists(ruta):
		var ps := load(ruta) as PackedScene
		if ps != null:
			var nodo := ps.instantiate()
			var pila: Array = [nodo]
			while not pila.is_empty() and mesh == null:
				var n: Node = pila.pop_back()
				if n is MeshInstance3D:
					mesh = (n as MeshInstance3D).mesh
				pila.append_array(n.get_children())
			nodo.free()
	_mallas_azotea[id] = mesh
	return mesh


# Un MultiMesh por pieza. Cada edificio apunta (meta "azotea") que trastos lleva encima y con que
# transformada relativa: si un admin lo mueve u oculta en el editor, MapaEditado arrastra los suyos.
func _planta_azotea(holder: Node3D, ctx: Dictionary, edif: Dictionary) -> void:
	var mat := _make_material()
	var azo: Dictionary = ctx["azo_inst"]
	for id in azo.keys():
		var lista: Array = azo[id]
		var mesh := _mesh_azotea(str(id))
		if mesh == null or lista.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = lista.size()
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Azotea_" + str(id)
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = RANGO_AZOTEA
		holder.add_child(mmi)
		for i in range(lista.size()):
			var e: Array = lista[i]
			var xf: Transform3D = e[0]
			mm.set_instance_transform(i, xf)
			var padre: MultiMeshInstance3D = edif.get(e[1])
			if padre == null:
				continue
			var k: int = e[2]
			var rel: Transform3D = e[3]
			var hijos: Dictionary = padre.get_meta("azotea", {})
			if not hijos.has(k):
				hijos[k] = []
			(hijos[k] as Array).append([mmi, i, rel])
			padre.set_meta("azotea", hijos)


func _add_city(c: Dictionary) -> void:
	var dir := Vector3(
		float(c.get("nx", 0.0)),
		float(c.get("ny", 1.0)),
		float(c.get("nz", 0.0))
	).normalized()

	var deck_r := float(c.get("deckRadius", planet_radius))
	var base_r := float(c.get("baseRadius", deck_r - 40.0))
	var city_r := float(c.get("cityRadius", 900.0))
	var pad_r := float(c.get("padRadius", 110.0))
	var plat_r := float(c.get("platformRadius", pad_r + 60.0))
	var seed_v := int(float(c.get("seed", 0.0)) * 1000.0)

	var holder := Node3D.new()
	holder.name = "Ciudad_" + str(c.get("name", "?"))
	holder.set_meta("ciudad_id", str(c.get("id", c.get("name", "?"))))
	add_child(holder)

	# La ciudad se orienta con su +Y hacia fuera del planeta: asi todo
	# lo que se construye encima se piensa en coordenadas planas.
	var up := dir
	var seed_axis := Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT
	var right := seed_axis.cross(up).normalized()
	var fwd := up.cross(right)
	holder.transform = Transform3D(Basis(right, up, fwd), dir * deck_r)

	var mi := MeshInstance3D.new()
	mi.name = "Geometria"
	mi.material_override = _make_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# Colisionador físico de la plataforma de la ciudad (para caminata en 1ª persona)
	var platform_body := StaticBody3D.new()
	platform_body.name = "PlataformaColision"
	var platform_col := CollisionShape3D.new()
	var platform_shape := CylinderShape3D.new()
	platform_shape.radius = maxf(plat_r, 220.0)
	platform_shape.height = 10.0
	platform_col.shape = platform_shape
	platform_col.position = Vector3(0, -5.0, 0)
	platform_body.add_child(platform_col)
	holder.add_child(platform_body)
	# Sin malla todavia no hay caja: sin esto el motor la da por vacia y
	# no la dibuja aunque la malla llegue despues.
	# La caja tiene que cubrir tambien lo que la ciudad BAJA siguiendo el
	# terreno: fuera de la losa los edificios se apoyan en el relieve, y
	# a 900 unidades del centro eso son facilmente 200 por debajo de la
	# cubierta. Con la caja de antes, media ciudad se culaba al mirarla
	# desde abajo.
	mi.custom_aabb = AABB(
		Vector3(-city_r, -400.0, -city_r),
		Vector3(city_r * 2.0, 1000.0, city_r * 2.0))
	holder.add_child(mi)

	var m := Malla.new()
	# Una refineria flotante de un gigante gaseoso (planet_cities.js,
	# generateGaseras): ni terreno ni calles, una plataforma colgada sobre las
	# nubes. Lo demas -hangar, torre, mercado- es el de cualquier ciudad.
	if bool(c.get("flotante", false)):
		var bajo_nubes := deck_r - float(c.get("nubesRadius", deck_r - 240.0))
		mi.custom_aabb = AABB(Vector3(-plat_r - 60.0, -bajo_nubes - 320.0, -plat_r - 60.0),
			Vector3(plat_r * 2.0 + 120.0, bajo_nubes + 460.0, plat_r * 2.0 + 120.0))
		var tarea_g := WorkerThreadPool.add_task(
			_construye_gasera.bind(m, pad_r, plat_r, bajo_nubes, seed_v))
		_en_obra.append({"tarea": tarea_g, "malla": m, "nodo": mi, "ctx": {},
			"siluetas": null, "holder": holder, "estilo": "gasera"})
		var hg_g: Node3D = HANGAR.new()
		holder.add_child(hg_g)
		hg_g.set_meta("ciudad_id", str(c.get("id", c.get("name", "?"))))
		_hangares[str(c.get("id", c.get("name", "?")))] = hg_g
		return
	var thickness := maxf(12.0, deck_r - base_r)
	# Todo lo que el hilo necesita para preguntar "que cota tiene el
	# terreno en este punto", en VALORES: el hilo no puede tocar el nodo.
	var ctx := {
		"dir": up, "der": right, "ade": fwd,
		"cubierta": deck_r, "radio": planet_radius,
		"semilla": terrain_seed, "mar": sea_level,
	}
	# Estilo con edificios modelados: el hilo llena las listas de instancias y la malla de siluetas.
	var estilo := str(c.get("estilo", ""))
	var arqs := _catalogo_de(estilo)
	var siluetas: MeshInstance3D = null
	if not arqs.is_empty():
		ctx["arqs"] = arqs
		ctx["inst"] = {}
		ctx["lejos"] = Malla.new()
		var azo := _azotea_cat()
		if AZOTEA_ESTILOS.has(estilo) and azo.has("piezas"):
			ctx["azo_piezas"] = azo["piezas"]
			ctx["azo_huecos"] = azo.get("huecos", {})
			ctx["azo_estilo"] = estilo
			ctx["azo_inst"] = {}
		var pcat := _props_de(estilo)
		if not pcat.is_empty():
			ctx["prop_cat"] = pcat
			ctx["props"] = {}
			ctx["plazas"] = []
			ctx["estilo"] = estilo
		siluetas = MeshInstance3D.new()
		siluetas.name = "Siluetas"
		siluetas.material_override = _make_material()
		siluetas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		siluetas.custom_aabb = mi.custom_aabb
		siluetas.visibility_range_begin = RANGO_SILUETAS
		holder.add_child(siluetas)
	var tarea := WorkerThreadPool.add_task(
		_construye.bind(m, city_r, pad_r, plat_r, thickness, seed_v, ctx))
	_en_obra.append({"tarea": tarea, "malla": m, "nodo": mi, "ctx": ctx,
		"siluetas": siluetas, "holder": holder, "estilo": estilo})


	_add_trafico(holder, city_r, plat_r, seed_v, ctx)
	_add_niebla(holder, city_r)

	# El hangar va en el centro de la pista, enterrado bajo la cubierta.
	# El modelo no se instancia aqui: solo el nodo que lo gobierna, que
	# lo monta y lo suelta segun la distancia.
	var hg: Node3D = HANGAR.new()
	holder.add_child(hg)
	hg.set_meta("ciudad_id", str(c.get("id", c.get("name", "?"))))
	_hangares[str(c.get("id", c.get("name", "?")))] = hg

	# Lo que los admins hayan puesto o cambiado en esta ciudad (MapaEditado.gd).
	var me := get_node_or_null("/root/MapaEditado")
	if me != null:
		var contiene := func(p: Vector3) -> bool:
			var l := holder.to_local(p)
			return Vector2(l.x, l.z).length() < city_r and absf(l.y) < 700.0
		me.registra_marco("ciudad", str(c.get("id", c.get("name", "?"))), holder, 2, contiene, HANGAR.ESCALA)


func _add_deposit_marker(dep: Dictionary) -> void:
	var dir := Vector3(
		float(dep.get("nx", 0.0)),
		float(dep.get("ny", 1.0)),
		float(dep.get("nz", 0.0))
	).normalized()

	var holder := Node3D.new()
	holder.name = "Yacimiento_" + str(dep.get("name", "Veta"))
	add_child(holder)

	var up := dir
	var seed_axis := Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT
	var right := seed_axis.cross(up).normalized()
	var fwd := up.cross(right)
	holder.transform = Transform3D(Basis(right, up, fwd), dir * (planet_radius + 15.0))



func _add_poi_structure(poi: Dictionary) -> void:
	# Desde el 19/10/2026 cada ruina trae su plano (server/ruinas.js): la monta RuinasPlaneta.gd.
	# SIN_RUINAS=1 (bancos) no las dibuja, para medir lo que cuestan.
	if poi.has("plano"):
		if OS.get_environment("SIN_RUINAS") != "":
			return
		var ruina: Node3D = RUINAS.new()
		add_child(ruina)
		ruina.monta(poi)
		return
	var dir := Vector3(
		float(poi.get("nx", 0.0)),
		float(poi.get("ny", 1.0)),
		float(poi.get("nz", 0.0))
	).normalized()

	var holder := Node3D.new()
	holder.name = "POI_" + str(poi.get("name", "Estructura"))
	add_child(holder)

	var up := dir
	var seed_axis := Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT
	var right := seed_axis.cross(up).normalized()
	var fwd := up.cross(right)
	holder.transform = Transform3D(Basis(right, up, fwd), dir * (planet_radius + 10.0))



# ------------------------------------------------------------
#  Trafico y niebla
# ------------------------------------------------------------

func _add_trafico(holder: Node3D, city_r: float, plat_r: float, seed_v: int,
		ctx: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v + 7717

	var coche := BoxMesh.new()
	coche.size = Vector3(1.8, 1.4, 7.0)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = coche
	mm.instance_count = CARRILES * COCHES_POR_CARRIL

	# Los carriles van SOBRE LAS CALLES, no en anillos. En una trama
	# rectangular una corriente circular corta las manzanas en diagonal y
	# se ve que las luces atraviesan los edificios.
	var carriles: Array = []
	var k := 0
	for l in range(CARRILES):
		var eje := l % 2                       # 0: a lo largo de X, 1: de Z
		# Una calle cualquiera de la retícula, no una posicion libre: asi
		# la corriente cae justo en el hueco entre manzanas.
		var manzana := _lado_manzana(city_r, plat_r)
		var linea := float(rng.randi_range(-6, 6)) * manzana + manzana * 0.5
		if absf(linea) > city_r - manzana:
			linea = signf(linea) * (city_r - manzana)
		# Hasta donde llega el carril. No es la media cuerda del disco:
		# el contorno de la ciudad es irregular, y con la cuerda las
		# corrientes de luces salian volando sobre terreno vacio mas
		# alla de la ultima manzana. Se recorre la calle hacia fuera y
		# se corta donde deja de haber ciudad.
		var tope_c := sqrt(maxf(city_r * city_r - linea * linea, 1.0)) - 30.0
		var media := tope_c
		for q in range(1, 17):
			var u := tope_c * float(q) / 16.0
			var ex := u if eje == 0 else linea
			var ez := linea if eje == 0 else u
			var ex2 := -u if eje == 0 else linea
			var ez2 := linea if eje == 0 else -u
			var r1 := Vector2(ex, ez)
			var r2 := Vector2(ex2, ez2)
			if r1.length() > _borde_ciudad(atan2(ez, ex), city_r, float(ctx["semilla"])) 					or r2.length() > _borde_ciudad(atan2(ez2, ex2), city_r, float(ctx["semilla"])):
				media = tope_c * float(q - 1) / 16.0
				break
		if media < 60.0:
			media = 60.0
		var sentido := 1.0 if l % 4 < 2 else -1.0
		var fases := PackedFloat32Array()
		for s_i in range(COCHES_POR_CARRIL):
			# Reparto irregular: a intervalos exactos parece un collar.
			fases.append(-media + 2.0 * media * float(s_i) / float(COCHES_POR_CARRIL)
				+ rng.randf_range(-6.0, 6.0))
		# Perfil del terreno a lo largo del carril, muestreado una vez.
		#
		# Los carriles ya no vuelan sobre una cubierta plana: el suelo
		# sube y baja, y a altura fija las luces se meterian dentro de
		# las lomas. Se guarda un perfil de 24 puntos y se interpola,
		# porque preguntarle al terreno por cada coche y por cada
		# fotograma son casi dos mil evaluaciones por fotograma.
		var perfil := PackedFloat32Array()
		for q in range(PERFIL_CARRIL):
			var u := -media + 2.0 * media * float(q) / float(PERFIL_CARRIL - 1)
			var px := u if eje == 0 else linea
			var pz := linea if eje == 0 else u
			perfil.append(_suelo(px, pz, ctx))

		carriles.append({
			"eje": eje,
			"linea": linea,
			"media": media,
			"altura": 34.0 + float(l / 2) * rng.randf_range(26.0, 44.0),
			"vel": sentido * rng.randf_range(26.0, 48.0),
			"fases": fases,
			"perfil": perfil,
		})

		# Faros delante y pilotos detras: con un solo color los dos
		# sentidos se funden en un hilo continuo y no se lee que hay dos
		# corrientes de trafico.
		var col := Color(1.9, 1.7, 1.35) if sentido > 0.0 else Color(1.9, 0.42, 0.30)
		for s_i in range(COCHES_POR_CARRIL):
			mm.set_instance_color(k, col)
			k += 1

	var nodo := MultiMeshInstance3D.new()
	nodo.name = "Trafico"
	nodo.multimesh = mm
	nodo.material_override = _material_trafico()
	# Cientos de cajas de dos metros no dan una sombra que se vea, pero
	# si cuestan en el paso de sombras.
	nodo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(nodo)

	_traficos.append({"nodo": nodo, "carriles": carriles})
	# Colocarlas ya: sin esto el primer fotograma las dibuja todas
	# amontonadas en el origen de la ciudad.
	_mueve_trafico()


# Las luces se recolocan en la CPU, no en el shader. Son unos cientos
# por ciudad y solo mientras se ve, asi que sale mas barato que llevar
# la posicion en datos de instancia, y sobre todo se puede leer y
# comprobar desde un banco de pruebas.
func _mueve_trafico() -> void:
	for t in _traficos:
		var nodo: MultiMeshInstance3D = t["nodo"]
		if not nodo.visible:
			continue
		var mm: MultiMesh = nodo.multimesh
		var carriles: Array = t["carriles"]
		var k := 0
		for c in carriles:
			var media: float = c["media"]
			var largo: float = media * 2.0
			var y: float = c["altura"]
			var linea: float = c["linea"]
			var eje: int = c["eje"]
			# El morro mira a donde va.
			var yaw: float = 0.0
			if eje == 0:
				yaw = PI * 0.5 if c["vel"] > 0.0 else -PI * 0.5
			else:
				yaw = 0.0 if c["vel"] > 0.0 else PI
			var base := Basis(Vector3.UP, yaw)
			var perfil: PackedFloat32Array = c["perfil"]
			for s_i in range(COCHES_POR_CARRIL):
				# fposmod da la vuelta al final de la calle sin que haya
				# que llevar la cuenta de cuantas vueltas lleva dada.
				var s: float = fposmod(c["fases"][s_i] + _reloj * c["vel"] + media,
					largo) - media
				# El carril acompaña al terreno: se interpola el perfil.
				var f: float = (s + media) / maxf(largo, 0.001) * float(PERFIL_CARRIL - 1)
				var i0: int = clampi(int(f), 0, PERFIL_CARRIL - 2)
				var suelo: float = lerpf(perfil[i0], perfil[i0 + 1], f - float(i0))
				var yy: float = y + suelo
				var pos := Vector3(s, yy, linea) if eje == 0 else Vector3(linea, yy, s)
				mm.set_instance_transform(k, Transform3D(base, pos))
				k += 1


func _material_trafico() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	# Sin sombrear: una luz no se ilumina, se ve. Y de noche, que es
	# cuando importa, un material normal las dejaria negras.
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	return m


# Niebla LOCAL sobre la ciudad. Va en un FogVolume y no tocando la
# niebla del entorno porque esa es global: subirla para que las torres
# se escalonen en bruma tiñe tambien el vacio y las vistas desde orbita.
#
# Solo se calcula dentro de volumetric_fog_length del entorno (260 en
# Main.tscn), asi que aparece en la aproximacion, no desde lejos.
func _add_niebla(holder: Node3D, city_r: float) -> void:
	var fv := FogVolume.new()
	fv.name = "Niebla"
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	# Pegada a la cubierta y no envolviendo la ciudad entera: mirandola
	# de lejos se atraviesan cientos de unidades de niebla y con la
	# densidad que hace falta abajo se convierte en una pared. Baja y
	# fina se cruza de canto desde fuera y a lo largo desde dentro, que
	# es lo que se busca.
	# Mas alta y bajada respecto a la cubierta: los barrios de fuera ya
	# no estan a la cota de la losa, sino donde los deja el terreno, y
	# con la caja de antes los que quedaban en un valle se salian de la
	# niebla por debajo.
	fv.size = Vector3(city_r * 2.1, 360.0, city_r * 2.1)
	fv.position = Vector3(0.0, 40.0, 0.0)
	var fm := FogMaterial.new()
	# 0.05 tragaba la ciudad entera: de dia una mancha azul, de noche un
	# bloque negro que apagaba hasta las ventanas. La niebla tiene que
	# separar los planos, no sustituirlos.
	fm.density = 0.008
	fm.albedo = Color(0.44, 0.52, 0.64)
	fm.emission = Color(0.05, 0.06, 0.10)
	fv.material = fm
	holder.add_child(fv)


# ------------------------------------------------------------
#  Geometria
# ------------------------------------------------------------

# Acumulador de malla. Es una clase y no variables del nodo porque la
# ciudad se construye en otro hilo: con estado compartido, dos ciudades
# construyendose a la vez se pisarian los arrays.
class Malla:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

	func push(pos: Vector3, nrm: Vector3, col: Color) -> int:
		var idx := v.size()
		v.append(pos)
		n.append(nrm)
		c.append(col)
		return idx

	func tri(a: int, b: int, d: int) -> void:
		i.append(a); i.append(b); i.append(d)

	func caja(centro: Vector3, tam: Vector3, col: Color) -> void:
		caja_rot(centro, tam, 0.0, col)

	# Cuadrilatero con el bobinado que Godot toma como frontal (horario visto desde fuera),
	# decidido contra la normal: asi da igual en que orden vengan las esquinas.
	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, nrm: Vector3, col: Color) -> void:
		var base := v.size()
		for p in [a, b, d, e]:
			push(p, nrm, col)
		if (b - a).cross(d - a).dot(nrm) > 0.0:
			tri(base, base + 2, base + 1)
			tri(base, base + 3, base + 2)
		else:
			tri(base, base + 1, base + 2)
			tri(base, base + 2, base + 3)

	# Prisma de calle a lo largo de X (eje 0) o de Z (eje 1): de u0 a u1, centrado a lo ancho
	# en w0. La cara de arriba es una RAMPA de y0 a y1; la de abajo, de f0 a f1.
	func rampa(eje: int, u0: float, u1: float, y0: float, y1: float, f0: float, f1: float,
			w0: float, ancho: float, col: Color) -> void:
		var wl := w0 - ancho * 0.5
		var wr := w0 + ancho * 0.5
		var A := _uyw(eje, u0, y0, wl)
		var B := _uyw(eje, u0, y0, wr)
		var C := _uyw(eje, u1, y1, wr)
		var D := _uyw(eje, u1, y1, wl)
		var Af := _uyw(eje, u0, f0, wl)
		var Bf := _uyw(eje, u0, f0, wr)
		var Cf := _uyw(eje, u1, f1, wr)
		var Df := _uyw(eje, u1, f1, wl)
		var largo := u1 - u0
		quad(A, B, C, D, _uyw(eje, -(y1 - y0), largo, 0.0).normalized(), col)
		quad(Af, Df, Cf, Bf, _uyw(eje, f1 - f0, -largo, 0.0).normalized(), col)
		quad(A, D, Df, Af, _uyw(eje, 0.0, 0.0, -1.0), col)
		quad(B, Bf, Cf, C, _uyw(eje, 0.0, 0.0, 1.0), col)
		quad(A, Af, Bf, B, _uyw(eje, -1.0, 0.0, 0.0), col)
		quad(D, C, Cf, Df, _uyw(eje, 1.0, 0.0, 0.0), col)

	static func _uyw(eje: int, u: float, y: float, w: float) -> Vector3:
		return Vector3(u, y, w) if eje == 0 else Vector3(w, y, u)

	# Caja con normales planas por cara: compartir vertices entre caras
	# daria normales promediadas y los edificios saldrian redondeados.
	func caja_rot(centro: Vector3, tam: Vector3, yaw: float, col: Color) -> void:
		var h := tam * 0.5
		var ca := cos(yaw)
		var sa := sin(yaw)

		var caras := [
			[Vector3(0, 1, 0), [Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)]],
			[Vector3(0, -1, 0), [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)]],
			[Vector3(0, 0, 1), [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
			[Vector3(0, 0, -1), [Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z)]],
			[Vector3(1, 0, 0), [Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z)]],
			[Vector3(-1, 0, 0), [Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z)]],
		]

		for cara in caras:
			var nrm: Vector3 = cara[0]
			var nr := Vector3(nrm.x * ca - nrm.z * sa, nrm.y, nrm.x * sa + nrm.z * ca)
			var base := v.size()
			for punto in cara[1]:
				var q: Vector3 = punto
				var p := Vector3(q.x * ca - q.z * sa, q.y, q.x * sa + q.z * ca)
				push(centro + p, nr, col)
			# Godot toma como cara frontal la de bobinado HORARIO vista
			# desde fuera. Con el orden natural 0-1-2 las cajas quedaban
			# del reves: se veia su interior, que es una silueta solida
			# completamente negra porque sus normales apuntan al otro lado.
			tri(base, base + 2, base + 1)
			tri(base, base + 3, base + 2)

	func hacer_malla() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_INDEX] = i
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


# Punto de entrada de la construccion. Corre EN OTRO HILO: no puede
# tocar nodos, solo llenar la malla que se le pasa.
static func _construye(m: Malla, city_r: float, pad_r: float, plat_r: float,
		thickness: float, seed_v: int, ctx: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v

	_add_platform(m, plat_r, thickness, ctx)
	_add_pad(m, pad_r)
	_add_calles(m, city_r, plat_r, rng, ctx)
	_traza_manzanas(m, city_r, plat_r, rng, ctx)
	_add_hangars(m, pad_r, rng)


# Cota del terreno en un punto de la ciudad, en el marco LOCAL de la
# ciudad: cero es la cubierta y los valores son negativos hacia abajo.
#
# Se usa la misma funcion de relieve que dibuja el planeta, asi que el
# edificio se apoya exactamente en la duna que se ve, no cerca de ella.
# Es solo visual: la colision la resuelve el servidor y solo dentro de
# la pista.
static func _suelo(x: float, z: float, ctx: Dictionary) -> float:
	var dir: Vector3 = ctx["dir"]
	var p: Vector3 = dir * float(ctx["cubierta"]) 		+ Vector3(ctx["der"]) * x + Vector3(ctx["ade"]) * z
	var n := p.normalized()
	var suelo: float = TERRENO.surface_radius(n, float(ctx["radio"]),
		float(ctx["semilla"]), float(ctx["mar"]))
	# Proyeccion sobre la vertical de la ciudad: la Y local del punto
	# del terreno que hay bajo (x, z).
	return suelo * n.dot(dir) - float(ctx["cubierta"])


# La losa: cubierta plana arriba, canto corto, y un TALUD que baja hasta
# enterrarse en el terreno real de cada lado.
#
# El talud es lo que la convierte de moneda apoyada de canto en terraza
# excavada. Su borde exterior no esta a una cota fija: sigue al terreno
# angulo a angulo, que es lo unico que hace que la union no se vea.
static func _add_platform(m: Malla, radius: float, thickness: float,
		ctx: Dictionary) -> void:
	# OJO con el alfa: en este material NO es opacidad, es cuanta luz
	# propia tiene la superficie. Dejarlo al 1.0 que Color pone por
	# defecto convertia la plataforma entera en una baliza encendida.
	var deck_col := Color(0.105, 0.100, 0.092, 0.0)
	var wall_col := Color(0.040, 0.038, 0.036, 0.0)
	# El talud es tierra removida, no hormigon: con el color del muro se
	# veia un cono negro alrededor de la losa.
	var talud_col := Color(0.085, 0.074, 0.060, 0.0)

	var ring_top: PackedInt32Array = PackedInt32Array()
	var ring_bot: PackedInt32Array = PackedInt32Array()
	var ring_pie: PackedInt32Array = PackedInt32Array()

	for k in range(PLATFORM_SIDES):
		var a := TAU * float(k) / float(PLATFORM_SIDES)
		var ca := cos(a)
		var sa := sin(a)
		var p := Vector3(ca * radius, 0.0, sa * radius)
		var q := Vector3(p.x, -thickness, p.z)
		var outward := Vector3(ca, 0.0, sa)
		ring_top.append(m.push(p, outward, wall_col))
		ring_bot.append(m.push(q, outward, wall_col))
		# Pie del talud: a TALUD unidades hacia fuera y a la cota del
		# terreno de ALLI, un poco por debajo para que quede enterrado.
		var rx := ca * (radius + TALUD)
		var rz := sa * (radius + TALUD)
		var y := _suelo(rx, rz, ctx) - 6.0
		ring_pie.append(m.push(Vector3(rx, y, rz),
			(outward + Vector3.UP).normalized(), talud_col))

	# Canto corto de la losa.
	for k in range(PLATFORM_SIDES):
		var k2 := (k + 1) % PLATFORM_SIDES
		m.tri(ring_top[k], ring_bot[k], ring_top[k2])
		m.tri(ring_top[k2], ring_bot[k], ring_bot[k2])

	# Talud, del pie del canto al terreno.
	for k in range(PLATFORM_SIDES):
		var k2 := (k + 1) % PLATFORM_SIDES
		m.tri(ring_bot[k], ring_pie[k], ring_bot[k2])
		m.tri(ring_bot[k2], ring_pie[k], ring_pie[k2])

	# Cubierta. Abanico desde el centro, con sus propias normales:
	# reutilizar las del muro dejaria la cubierta iluminada de canto.
	var centre := m.push(Vector3.ZERO, Vector3.UP, deck_col)
	var top: PackedInt32Array = PackedInt32Array()
	for k in range(PLATFORM_SIDES):
		var a := TAU * float(k) / float(PLATFORM_SIDES)
		top.append(m.push(Vector3(cos(a) * radius, 0.0, sin(a) * radius),
			Vector3.UP, deck_col))
	for k in range(PLATFORM_SIDES):
		var k2 := (k + 1) % PLATFORM_SIDES
		m.tri(centre, top[k], top[k2])


# Pista: un disco algo mas claro y un anillo de balizas encendidas.
static func _add_pad(m: Malla, pad_r: float) -> void:
	var pad_col := Color(0.070, 0.075, 0.085, 0.0)
	var mark_col := Color(0.85, 0.62, 0.15, 1.0)   # alfa 1 = emisivo

	# La pista es una CORONA, no un disco: en el centro se abre el pozo
	# del hangar, que es por donde baja la nave. Con un disco entero el
	# hangar quedaria tapado por su propia pista.
	var sides := 48
	var pozo := HANGAR.radio_pozo()
	var dentro: PackedInt32Array = PackedInt32Array()
	var ring: PackedInt32Array = PackedInt32Array()
	for k in range(sides):
		var a := TAU * float(k) / float(sides)
		dentro.append(m.push(Vector3(cos(a) * pozo, 0.6, sin(a) * pozo),
			Vector3.UP, pad_col))
		ring.append(m.push(Vector3(cos(a) * pad_r, 0.6, sin(a) * pad_r),
			Vector3.UP, pad_col))
	for k in range(sides):
		var k2 := (k + 1) % sides
		m.tri(dentro[k], ring[k], ring[k2])
		m.tri(dentro[k], ring[k2], dentro[k2])

	# Brocal encendido alrededor del pozo: marca donde hay que posarse y,
	# de noche, es lo que delata que ahi abajo hay algo.
	for k in range(sides):
		var a1 := TAU * float(k) / float(sides)
		var a2 := TAU * float(k + 1) / float(sides)
		var p1 := Vector3(cos(a1) * (pozo + 1.1), 0.0, sin(a1) * (pozo + 1.1))
		var p2 := Vector3(cos(a2) * (pozo + 1.1), 0.0, sin(a2) * (pozo + 1.1))
		m.caja_rot((p1 + p2) * 0.5 + Vector3(0.0, 0.9, 0.0),
			Vector3(p1.distance_to(p2) * 1.1, 0.7, 1.6),
			atan2(p2.z - p1.z, p2.x - p1.x), mark_col)

	# Balizas alrededor del borde.
	for k in range(12):
		var a := TAU * float(k) / 12.0
		var p := Vector3(cos(a) * (pad_r - 5.0), 0.6, sin(a) * (pad_r - 5.0))
		m.caja(p + Vector3(0.0, 2.0, 0.0), Vector3(3.0, 4.0, 3.0), mark_col)

	# Marcas de aproximacion: cuatro tramos hacia el pozo, no una cruz
	# que lo cruce. Con la cruz entera, las dos barras pasaban por encima
	# del agujero y se veian flotando sobre el hangar.
	var largo := (pad_r * 0.9 - pozo - 3.0) * 0.5
	if largo > 4.0:
		var centro_m := pozo + 3.0 + largo
		for lado in [-1.0, 1.0]:
			m.caja(Vector3(lado * centro_m, 1.2, 0.0),
				Vector3(largo * 2.0, 1.2, 7.0), mark_col)
			m.caja(Vector3(0.0, 1.2, lado * centro_m),
				Vector3(7.0, 1.2, largo * 2.0), mark_col)


# El suelo encendido: la retícula de calles, la ronda de la pista y las
# farolas. Sin esto la cubierta de noche es un agujero negro debajo de
# una pared de ventanas, y la ciudad flota.
static func _add_calles(m: Malla, city_r: float, plat_r: float,
		rng: RandomNumberGenerator, ctx: Dictionary) -> void:
	# Apagadas y estrechas a proposito. A todo color y 2,2 de ancho, la
	# reticula se comia la ciudad: parecia una rejilla de neon dibujada
	# en el suelo con edificios encima, en vez de calles alumbradas.
	var ambar := Color(0.62, 0.34, 0.10, NEON_ALFA)
	var frio := Color(0.48, 0.36, 0.17, NEON_ALFA)
	var libre := _radio_libre(plat_r)

	# Las lineas de la trama, en los dos ejes, POR PIEZAS: una losa plana
	# en cada cruce y tramos en RAMPA entre cruces (ver _cota_calle).
	#
	# Antes cada calle era una sola caja de 1800 de largo tumbada sobre
	# la cubierta; despues, cajas planas de 12 m a la cota de lo mas alto
	# bajo cada una, que en una ladera eran una escalera. Ahora la calle
	# sube y baja con el terreno sin peldaños, como una carretera.
	var manzana := _lado_manzana(city_r, plat_r)
	var ancho_c := CALLE * (manzana / MANZANA)
	var pal_c: Dictionary = PLAZA_PAL.get(str(ctx.get("estilo", "")), PLAZA_PAL["generica"])
	var n := int(ceil(city_r / manzana))
	for eje in range(2):
		for k in range(-n, n + 1):
			var linea := float(k) * manzana + manzana * 0.5
			if absf(linea) >= city_r - 10.0:
				continue
			var media := sqrt(maxf(city_r * city_r - linea * linea, 1.0)) - 12.0
			var col: Color = ambar if eje == 0 else frio
			for pieza: Array in _piezas_calle(media, manzana, ancho_c):
				var u0: float = pieza[0]
				var u1: float = pieza[1]
				if not _pieza_dibujada(eje, linea, u0, u1, city_r, libre, ctx):
					continue
				var y0 := _cota_calle(eje, linea, u0, manzana, ancho_c, ctx)
				var y1 := _cota_calle(eje, linea, u1, manzana, ancho_c, ctx)
				# La tira encendida. En el cruce las dos coinciden: la del eje Z un pelo
				# por encima, o parpadean.
				var sobre := TIRA_SOBRE_CALZADA + (0.02 if eje == 1 else 0.0)
				m.rampa(eje, u0, u1, y0 + sobre, y1 + sobre, y0 + sobre - 0.6, y1 + sobre - 0.6, linea, 2.2, col)
				if ctx.has("prop_cat"):
					# Calzada y dos aceras: la calle deja de ser un surco en la duna. El
					# cuerpo baja hasta lo mas bajo del terreno bajo la pieza.
					var fondo := _bajo_calle(eje, linea, (u0 + u1) * 0.5, manzana, ancho_c, ctx) - 1.5
					m.rampa(eje, u0, u1, y0 + CALZADA_SOBRE, y1 + CALZADA_SOBRE, fondo, fondo,
						linea, ancho_c * 0.62, pal_c["calzada"])
					for sd: float in [-1.0, 1.0]:
						m.rampa(eje, u0, u1, y0 + ACERA_SOBRE, y1 + ACERA_SOBRE, fondo, fondo,
							linea + sd * (ancho_c * 0.5 - 1.6), 3.2, pal_c["acera"])

	# Ronda alrededor de la pista. Esta si va sobre la losa, que es plana.
	var ronda := plat_r - 16.0
	var lados := 48
	for k in range(lados):
		var a1 := TAU * float(k) / float(lados)
		var a2 := TAU * float(k + 1) / float(lados)
		var p1 := Vector3(cos(a1) * ronda, 0.0, sin(a1) * ronda)
		var p2 := Vector3(cos(a2) * ronda, 0.0, sin(a2) * ronda)
		m.caja_rot((p1 + p2) * 0.5 + Vector3(0.0, 0.7, 0.0),
			Vector3(p1.distance_to(p2) * 1.05, 0.6, 1.8),
			atan2(p2.z - p1.z, p2.x - p1.x), ambar)

	# Con mobiliario modelado, las farolas y los arboles van a los lados de cada calle.
	if ctx.has("prop_cat"):
		_mobiliario_calles(city_r, plat_r, manzana, libre, rng, ctx)
		return

	# Farolas a lo largo de las calles, cada una a la cota de su terreno.
	for k in range(220):
		var a3 := rng.randf() * TAU
		var tope := _borde_ciudad(a3, city_r, ctx["semilla"])
		if tope - libre < 30.0:
			continue
		var r3 := libre + sqrt(rng.randf()) * (tope - libre - 20.0)
		var x3 := cos(a3) * r3
		var z3 := sin(a3) * r3
		var y3 := _suelo(x3, z3, ctx)
		var p3 := Vector3(x3, y3, z3)
		m.caja(p3 + Vector3(0.0, 5.0, 0.0), Vector3(0.7, 10.0, 0.7),
			Color(0.16, 0.155, 0.145, 0.0))
		m.caja(p3 + Vector3(0.0, 10.4, 0.0), Vector3(1.8, 1.2, 1.8), ambar)


# ------------------------------------------------------------
#  Cota de las calles
#
#  Antes cada tramo de 12 m era una caja plana a la cota del punto MAS ALTO bajo el: en una ladera
#  la calle era una escalera (en Jita Prime, la mitad de las uniones por encima de 1,2 m y alguna de
#  mas de 4), y en los cruces las dos calles llegaban cada una a su cota (hasta 5,9 m de pared).
#
#  Ahora cada calle es una sucesion de PIEZAS con la misma traza en todas:
#    - una LOSA PLANA en cada cruce (el cuadrado de lado ancho_calle), con la misma cota para las
#      dos calles que se cruzan;
#    - entre dos cruces, tramos de hasta TRAMO_CALLE en RAMPA entre las cotas de sus extremos.
#  Las cotas de los extremos (nodos) salen de lo mas alto del terreno en ese punto (a lo ancho de la
#  calle, o en el cuadrado del cruce), subido lo que haga falta para que el terreno de DENTRO de los
#  tramos que tocan (1/4, 1/2 y 3/4 del largo, tres puntos a lo ancho) no asome por encima de la rampa.
#  Subir un nodo no baja ninguna rampa, asi que basta una pasada.
#
#  Con eso solo, las rampas que salen de una losa llegaban al 200 %: la losa va a lo mas alto de un
#  cuadrado de 26 m, y en una ladera eso es un bancal de varios metros sobre el nodo siguiente (el
#  terreno bajo las calles no pasa del 80 %). Despues se limita la pendiente SUBIENDO nodos, que no
#  deja asomar nada: cada losa queda por encima de un cono de PENDIENTE_CALLE desde los nodos de las
#  cuatro manzanas que toca, y cada nodo por encima del cono de todos los de su manzana y de sus dos
#  losas. La pendiente de una manzana solo pasa de PENDIENTE_CALLE cuando el desnivel entre sus dos
#  losas lo exige.
#
#  La cuenta es LOCAL: un nodo solo mira su manzana y sus dos cruces. Por eso PeatonesAmbiente llama a
#  _cota_calle tal cual, sin calcular la calle entera. Todo se guarda en ctx["calles"].
# ------------------------------------------------------------

# Lo que sobresale cada cosa sobre la cota de la calle.
const CALZADA_SOBRE := 0.5
const ACERA_SOBRE := 0.75
const TIRA_SOBRE_CALZADA := 1.0
# Pendiente maxima de una calle, salvo que el desnivel entre dos cruces pida mas.
const PENDIENTE_CALLE := 0.30


# [medio lado del cruce, tramos entre dos cruces, largo de cada tramo].
static func _bloque_calle(manzana: float, ancho: float) -> Array:
	var hw := ancho * 0.5
	var tramos := maxi(1, int(ceil((manzana - 2.0 * hw) / TRAMO_CALLE)))
	return [hw, tramos, (manzana - 2.0 * hw) / float(tramos)]


# Las piezas de una calle de -media a media, recortadas a ese tramo: [[u0, u1], ...].
static func _piezas_calle(media: float, manzana: float, ancho: float) -> Array:
	var b := _bloque_calle(manzana, ancho)
	var hw: float = b[0]
	var nt: int = b[1]
	var lt: float = b[2]
	var piezas: Array = []
	var k := int(floor((-media - manzana * 0.5) / manzana))
	while true:
		var cruce := float(k) * manzana + manzana * 0.5
		if cruce - hw >= media:
			break
		var bordes: Array = [[cruce - hw, cruce + hw]]
		for i in range(nt):
			bordes.append([cruce + hw + float(i) * lt, cruce + hw + float(i + 1) * lt])
		for bd: Array in bordes:
			var a := maxf(float(bd[0]), -media)
			var z := minf(float(bd[1]), media)
			if z - a > 0.01:
				piezas.append([a, z])
		k += 1
	return piezas


# La pieza (recortada) en que cae u: [u0, u1].
static func _pieza_en(u: float, media: float, manzana: float, ancho: float) -> Array:
	var b := _bloque_calle(manzana, ancho)
	var hw: float = b[0]
	var lt: float = b[2]
	var cruce := roundf((u - manzana * 0.5) / manzana) * manzana + manzana * 0.5
	var a := 0.0
	var z := 0.0
	if absf(u - cruce) <= hw:
		a = cruce - hw
		z = cruce + hw
	else:
		if u < cruce:
			cruce -= manzana
		var i := clampi(int(floor((u - cruce - hw) / lt)), 0, int(b[1]) - 1)
		a = cruce + hw + float(i) * lt
		z = a + lt
	return [maxf(a, -media), minf(z, media)]


# Si _add_calles dibuja la pieza: se decide por su CENTRO. Dentro de la losa la calle ya la lleva la
# ronda de la pista, y sobre el talud no se construye.
static func _pieza_dibujada(eje: int, linea: float, u0: float, u1: float, city_r: float, libre: float,
		ctx: Dictionary) -> bool:
	var uc := (u0 + u1) * 0.5
	var c := Vector2(uc, linea) if eje == 0 else Vector2(linea, uc)
	var r := c.length()
	return r >= libre and r <= _borde_ciudad(atan2(c.y, c.x), city_r, ctx["semilla"])


# Cota de la calle (la de la calzada, sin CALZADA_SOBRE) en el punto u de la calle (eje, linea).
static func _cota_calle(eje: int, linea: float, u: float, manzana: float, ancho: float, ctx: Dictionary) -> float:
	var b := _bloque_calle(manzana, ancho)
	var hw: float = b[0]
	var nt: int = b[1]
	var lt: float = b[2]
	var kc := roundf((u - manzana * 0.5) / manzana)
	var cruce := kc * manzana + manzana * 0.5
	if absf(u - cruce) <= hw:
		return _cota_cruce(eje, linea, cruce, manzana, ancho, ctx)
	if u < cruce:
		kc -= 1.0
		cruce -= manzana
	var pos := (u - cruce - hw) / lt
	var i := clampi(int(floor(pos)), 0, nt - 1)
	var f := clampf(pos - float(i), 0.0, 1.0)
	var y0 := _cota_nodo_calle(eje, linea, kc, i, manzana, ancho, ctx)
	var y1 := _cota_nodo_calle(eje, linea, kc, i + 1, manzana, ancho, ctx)
	return y0 + (y1 - y0) * f


# Lo mas bajo del terreno bajo la pieza en que cae u (para el fondo de la calzada).
static func _bajo_calle(eje: int, linea: float, u: float, manzana: float, ancho: float, ctx: Dictionary) -> float:
	var b := _bloque_calle(manzana, ancho)
	var hw: float = b[0]
	var nt: int = b[1]
	var kc := roundf((u - manzana * 0.5) / manzana)
	var cruce := kc * manzana + manzana * 0.5
	if absf(u - cruce) <= hw:
		return float(_alto_cruce(eje, linea, cruce, ancho, ctx)[1])
	if u < cruce:
		kc -= 1.0
		cruce -= manzana
	var i := clampi(int(floor((u - cruce - hw) / float(b[2]))), 0, nt - 1)
	var bajo := float(_tramo_calle(eje, linea, kc, i, manzana, ancho, ctx)[1])
	for j in [i, i + 1]:
		if j > 0 and j < nt:
			bajo = minf(bajo, float(_alto_nodo_calle(eje, linea, kc, j, manzana, ancho, ctx)[1]))
		else:
			var cr := cruce + (0.0 if j == 0 else manzana)
			bajo = minf(bajo, float(_alto_cruce(eje, linea, cr, ancho, ctx)[1]))
	return bajo


static func _cache_calles(ctx: Dictionary) -> Dictionary:
	if not ctx.has("calles"):
		ctx["calles"] = {}
	return ctx["calles"]


static func _xz(eje: int, linea: float, u: float) -> Vector2:
	return Vector2(u, linea) if eje == 0 else Vector2(linea, u)


# Cota del nodo i del bloque kc de una calle (0 y nt son los bordes de los cruces kc y kc+1), con la
# pendiente ya limitada: por encima del cono de cada nodo de la manzana y de sus dos losas.
static func _cota_nodo_calle(eje: int, linea: float, kc: float, i: int, manzana: float, ancho: float,
		ctx: Dictionary) -> float:
	var b := _bloque_calle(manzana, ancho)
	var nt: int = b[1]
	var lt: float = b[2]
	if i <= 0:
		return _cota_cruce(eje, linea, kc * manzana + manzana * 0.5, manzana, ancho, ctx)
	if i >= nt:
		return _cota_cruce(eje, linea, (kc + 1.0) * manzana + manzana * 0.5, manzana, ancho, ctx)
	var cache := _cache_calles(ctx)
	var clave := "N|%d|%.3f|%d|%d" % [eje, linea, int(kc), i]
	if not cache.has(clave):
		var p := _cota_cruce(eje, linea, kc * manzana + manzana * 0.5, manzana, ancho, ctx)
		var q := _cota_cruce(eje, linea, (kc + 1.0) * manzana + manzana * 0.5, manzana, ancho, ctx)
		var pend := maxf(PENDIENTE_CALLE, absf(p - q) / (float(nt) * lt))
		var h := maxf(p - pend * float(i) * lt, q - pend * float(nt - i) * lt)
		for j in range(1, nt):
			h = maxf(h, _cota0_nodo_calle(eje, linea, kc, j, manzana, ancho, ctx) - pend * float(absi(i - j)) * lt)
		cache[clave] = h
	return cache[clave]


# Cota de partida de un nodo intermedio: lo mas alto a lo ancho, subido lo que pidan sus dos tramos.
static func _cota0_nodo_calle(eje: int, linea: float, kc: float, i: int, manzana: float, ancho: float,
		ctx: Dictionary) -> float:
	var cache := _cache_calles(ctx)
	var clave := "n|%d|%.3f|%d|%d" % [eje, linea, int(kc), i]
	if not cache.has(clave):
		var falta := maxf(float(_tramo_calle(eje, linea, kc, i - 1, manzana, ancho, ctx)[0]),
			float(_tramo_calle(eje, linea, kc, i, manzana, ancho, ctx)[0]))
		cache[clave] = float(_alto_nodo_calle(eje, linea, kc, i, manzana, ancho, ctx)[0]) + falta
	return cache[clave]


# Cota de la losa del cruce que la calle (eje, linea) tiene en u = cruce. La misma para las dos calles:
# la clave y la cuenta solo dependen del punto (x, z) del cruce.
static func _cota_cruce(eje: int, linea: float, cruce: float, manzana: float, ancho: float, ctx: Dictionary) -> float:
	var p := _xz(eje, linea, cruce)
	var cache := _cache_calles(ctx)
	var clave := "X|%.3f|%.3f" % [p.x, p.y]
	if not cache.has(clave):
		var b := _bloque_calle(manzana, ancho)
		var nt: int = b[1]
		var lt: float = b[2]
		var h := _cota0_cruce(eje, linea, cruce, manzana, ancho, ctx)
		# Por encima del cono de los nodos de las cuatro manzanas que salen del cruce.
		for e in [0, 1]:
			var lin: float = p.y if e == 0 else p.x
			var u: float = p.x if e == 0 else p.y
			var kc := roundf((u - manzana * 0.5) / manzana)
			for j in range(1, nt):
				h = maxf(h, _cota0_nodo_calle(e, lin, kc, j, manzana, ancho, ctx) - PENDIENTE_CALLE * float(j) * lt)
				h = maxf(h, _cota0_nodo_calle(e, lin, kc - 1.0, j, manzana, ancho, ctx) - PENDIENTE_CALLE * float(nt - j) * lt)
		cache[clave] = h
	return cache[clave]


# Cota de partida de la losa: lo mas alto del cuadrado, subido lo que pidan los cuatro tramos que salen.
static func _cota0_cruce(eje: int, linea: float, cruce: float, manzana: float, ancho: float, ctx: Dictionary) -> float:
	var p := _xz(eje, linea, cruce)
	var cache := _cache_calles(ctx)
	var clave := "x|%.3f|%.3f" % [p.x, p.y]
	if not cache.has(clave):
		var nt: int = _bloque_calle(manzana, ancho)[1]
		var falta := 0.0
		for e in [0, 1]:
			var lin: float = p.y if e == 0 else p.x
			var u: float = p.x if e == 0 else p.y
			var kc := roundf((u - manzana * 0.5) / manzana)
			falta = maxf(falta, float(_tramo_calle(e, lin, kc, 0, manzana, ancho, ctx)[0]))
			falta = maxf(falta, float(_tramo_calle(e, lin, kc - 1.0, nt - 1, manzana, ancho, ctx)[0]))
		cache[clave] = float(_alto_cruce(eje, linea, cruce, ancho, ctx)[0]) + falta
	return cache[clave]


# [lo mas alto, lo mas bajo] del terreno en el cuadrado del cruce (3 x 3 puntos).
static func _alto_cruce(eje: int, linea: float, cruce: float, ancho: float, ctx: Dictionary) -> Array:
	var p := _xz(eje, linea, cruce)
	var cache := _cache_calles(ctx)
	var clave := "ax|%.3f|%.3f" % [p.x, p.y]
	if not cache.has(clave):
		var lo := 1e9
		var hi := -1e9
		for a in range(-1, 2):
			for b in range(-1, 2):
				var h := _suelo(p.x + float(a) * ancho * 0.5, p.y + float(b) * ancho * 0.5, ctx)
				lo = minf(lo, h)
				hi = maxf(hi, h)
		cache[clave] = [hi, lo]
	return cache[clave]


# [lo mas alto, lo mas bajo] del terreno a lo ancho de la calle en el nodo i (0 < i < nt) del bloque kc.
static func _alto_nodo_calle(eje: int, linea: float, kc: float, i: int, manzana: float, ancho: float,
		ctx: Dictionary) -> Array:
	var cache := _cache_calles(ctx)
	var clave := "an|%d|%.3f|%d|%d" % [eje, linea, int(kc), i]
	if not cache.has(clave):
		var b := _bloque_calle(manzana, ancho)
		var u := kc * manzana + manzana * 0.5 + float(b[0]) + float(i) * float(b[2])
		var lo := 1e9
		var hi := -1e9
		for a in range(-1, 2):
			var q := _xz(eje, linea + float(a) * ancho * 0.5, u)
			var h := _suelo(q.x, q.y, ctx)
			lo = minf(lo, h)
			hi = maxf(hi, h)
		cache[clave] = [hi, lo]
	return cache[clave]


# Lo mas alto del terreno en el nodo i (sin subir): el de la calle, o el del cruce en los bordes.
static func _base_nodo_calle(eje: int, linea: float, kc: float, i: int, manzana: float, ancho: float,
		ctx: Dictionary) -> float:
	var nt: int = _bloque_calle(manzana, ancho)[1]
	if i <= 0:
		return float(_alto_cruce(eje, linea, kc * manzana + manzana * 0.5, ancho, ctx)[0])
	if i >= nt:
		return float(_alto_cruce(eje, linea, (kc + 1.0) * manzana + manzana * 0.5, ancho, ctx)[0])
	return float(_alto_nodo_calle(eje, linea, kc, i, manzana, ancho, ctx)[0])


# [cuanto hay que subir la rampa del tramo i del bloque kc (entre las cotas SIN SUBIR de sus extremos)
# para que no asome el terreno, lo mas bajo del terreno dentro del tramo]: 3 a lo largo por 3 a lo ancho.
static func _tramo_calle(eje: int, linea: float, kc: float, i: int, manzana: float, ancho: float,
		ctx: Dictionary) -> Array:
	var cache := _cache_calles(ctx)
	var clave := "t|%d|%.3f|%d|%d" % [eje, linea, int(kc), i]
	if not cache.has(clave):
		var b := _bloque_calle(manzana, ancho)
		var lt: float = b[2]
		var u0 := kc * manzana + manzana * 0.5 + float(b[0]) + float(i) * lt
		var y0 := _base_nodo_calle(eje, linea, kc, i, manzana, ancho, ctx)
		var y1 := _base_nodo_calle(eje, linea, kc, i + 1, manzana, ancho, ctx)
		var falta := 0.0
		var lo := 1e9
		for a in range(1, 4):
			var f := float(a) * 0.25
			var y := y0 + (y1 - y0) * f
			for w in range(-1, 2):
				var q := _xz(eje, linea + float(w) * ancho * 0.5, u0 + f * lt)
				var h := _suelo(q.x, q.y, ctx)
				falta = maxf(falta, h - y)
				lo = minf(lo, h)
		cache[clave] = [falta, lo]
	return cache[clave]


static func _pon_prop(ctx: Dictionary, cat: String, id: String, pos: Vector3, yaw: float, e: float = 1.0) -> void:
	if id == "":
		return
	var props: Dictionary = ctx["props"]
	var clave := cat + "|" + id
	if not props.has(clave):
		props[clave] = []
	(props[clave] as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(e, e, e)), pos))


static func _elige_prop(ctx: Dictionary, cat: String, rng: RandomNumberGenerator) -> String:
	var ids: Array = (ctx["prop_cat"] as Dictionary).get(cat, [])
	return "" if ids.is_empty() else str(ids[rng.randi() % ids.size()])


# Farolas a ambos lados de cada calle (con el brazo hacia la calzada), un arbol cada tanto y algun
# banco mirando a la calzada. Se salta los cruces y todo lo que cae fuera del contorno.
static func _mobiliario_calles(city_r: float, plat_r: float, manzana: float, libre: float,
		rng: RandomNumberGenerator, ctx: Dictionary) -> void:
	var calle := CALLE * (manzana / MANZANA)
	var lado_off := calle * 0.5 - 3.0
	var n := int(ceil(city_r / manzana))
	var semilla: float = ctx["semilla"]
	for eje in range(2):
		for k in range(-n, n + 1):
			var linea := float(k) * manzana + manzana * 0.5
			if absf(linea) >= city_r - 10.0:
				continue
			var media := sqrt(maxf(city_r * city_r - linea * linea, 1.0)) - 12.0
			var u := -media
			var contador := 0
			while u < media:
				# Distancia a la calle que cruza: sin mobiliario en mitad de un cruce.
				var f := fposmod(u - manzana * 0.5, manzana)
				var al_cruce := minf(f, manzana - f)
				if al_cruce > calle * 0.5 + 3.0:
					for side: float in [-1.0, 1.0]:
						var x: float = u if eje == 0 else linea + side * lado_off
						var z: float = linea + side * lado_off if eje == 0 else u
						var rr := Vector2(x, z)
						if rr.length() < libre or rr.length() > _borde_ciudad(atan2(z, x), city_r, semilla):
							continue
						# A la cota de la acera en ese punto de la rampa (la misma cuenta que la calzada).
						var pos := Vector3(x, _cota_calle(eje, linea, u, manzana, calle, ctx) + ACERA_SOBRE, z)
						var yaw_farola: float = (side * PI * 0.5) if eje == 0 else (0.0 if side < 0.0 else PI)
						var yaw_banco: float = (0.0 if side < 0.0 else PI) if eje == 0 else (-side * PI * 0.5)
						if contador % 2 == (0 if side < 0.0 else 1):
							_pon_prop(ctx, "farola", _elige_prop(ctx, "farola", rng), pos, yaw_farola, 1.5)
						if contador % 2 == 0 and int(u / SEP_ARBOLES) % 2 == (0 if side < 0.0 else 1):
							var lado_arbol := Vector3(0.0, 0.0, side * 3.0) if eje == 0 else Vector3(side * 3.0, 0.0, 0.0)
							_pon_prop(ctx, "arbol", _elige_prop(ctx, "arbol", rng), pos + lado_arbol,
								rng.randf() * TAU, rng.randf_range(1.2, 1.7))
						elif contador % 3 == 1 and rng.randf() < SEP_FAROLAS / SEP_BANCOS:
							var lado_banco := Vector3(0.0, 0.0, side * 2.2) if eje == 0 else Vector3(side * 2.2, 0.0, 0.0)
							_pon_prop(ctx, "banco", _elige_prop(ctx, "banco", rng), pos + lado_banco, yaw_banco, 1.6)
				u += SEP_FAROLAS
				contador += 1


# Una PLAZA en una manzana: losa a una cota, filetes encendidos en el suelo, centro grande, corona de
# arboles, bancos mirando al centro, farolas en las esquinas y puestos junto a los bordes.
static func _plaza(m: Malla, centro: Vector2, lado: float, rng: RandomNumberGenerator, ctx: Dictionary) -> void:
	var estilo := str(ctx["estilo"])
	var pal: Dictionary = PLAZA_PAL.get(estilo, PLAZA_PAL["generica"])
	var suelo_col: Color = pal["suelo"]
	var neon_col: Color = pal["neon"]
	neon_col.a = NEON_ALFA
	var mitad := lado * 0.5
	# La losa se apoya en el punto MAS ALTO de la manzana, y se entierra: en una ladera se ve como una
	# terraza, no como una plataforma flotando.
	var alto := -1e9
	for gi in range(-3, 4):
		for gj in range(-3, 4):
			alto = maxf(alto, _suelo(centro.x + float(gi) / 3.0 * mitad, centro.y + float(gj) / 3.0 * mitad, ctx))
	alto += 0.6
	m.caja(Vector3(centro.x, alto - ZOCALO * 0.5, centro.y), Vector3(lado, ZOCALO, lado), suelo_col)
	# Filete a lo largo del borde y una corona de lucecitas alrededor del centro.
	var ins := 2.5
	var y_fil := alto + 0.06
	for sgn in [-1.0, 1.0]:
		m.caja(Vector3(centro.x, y_fil, centro.y + sgn * (mitad - ins)), Vector3(lado - ins * 2.0, 0.14, 0.5), neon_col)
		m.caja(Vector3(centro.x + sgn * (mitad - ins), y_fil, centro.y), Vector3(0.5, 0.14, lado - ins * 2.0), neon_col)
	var radio_c := lado * 0.30
	var seg := 28
	for k in range(seg):
		var a1 := TAU * float(k) / float(seg)
		var a2 := TAU * float(k + 1) / float(seg)
		var p1 := Vector3(cos(a1) * radio_c, 0.0, sin(a1) * radio_c)
		var p2 := Vector3(cos(a2) * radio_c, 0.0, sin(a2) * radio_c)
		m.caja_rot(Vector3(centro.x, y_fil, centro.y) + (p1 + p2) * 0.5,
			Vector3(p1.distance_to(p2) * 1.05, 0.14, 0.5), atan2(p2.z - p1.z, p2.x - p1.x), neon_col)

	var c3 := Vector3(centro.x, alto, centro.y)
	(ctx["plazas"] as Array).append(c3)
	_pon_prop(ctx, "centro", _elige_prop(ctx, "centro", rng), c3, rng.randi() % 4 * PI * 0.5, rng.randf_range(1.15, 1.6))
	# Corona de arboles.
	var giro0 := rng.randf() * TAU
	for k in range(10):
		var a := giro0 + TAU * float(k) / 10.0
		var pr := c3 + Vector3(cos(a), 0.0, sin(a)) * mitad * 0.66
		_pon_prop(ctx, "arbol", _elige_prop(ctx, "arbol", rng), pr, rng.randf() * TAU, rng.randf_range(0.95, 1.4))
	# Bancos mirando al centro (su frente es +Z del modelo).
	for k in range(6):
		var a := giro0 + PI / 6.0 + TAU * float(k) / 6.0
		var dirc := Vector3(cos(a), 0.0, sin(a))
		_pon_prop(ctx, "banco", _elige_prop(ctx, "banco", rng), c3 + dirc * radio_c * 1.2,
			atan2(-dirc.x, -dirc.z), 1.6)
	# Farolas: las cuatro esquinas y los cuatro puntos medios de los lados, con el brazo hacia dentro.
	for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
		var pf := c3 + Vector3(d.x, 0.0, d.y) * (mitad - 5.0)
		var haz := (c3 - pf)
		# El brazo apunta a +X del modelo: se gira para que +X mire al centro.
		_pon_prop(ctx, "farola", _elige_prop(ctx, "farola", rng), pf, atan2(-haz.z, haz.x), 1.5)
	# Puestos junto a los lados, mirando al centro.
	for k in range(4):
		var sgn := 1.0 if k % 2 == 0 else -1.0
		var pos_p := c3 + (Vector3(sgn * mitad * 0.55, 0.0, (mitad - 9.0) * (1.0 if k < 2 else -1.0)))
		var hz := c3 - pos_p
		_pon_prop(ctx, "puesto", _elige_prop(ctx, "puesto", rng), pos_p, atan2(hz.x, hz.z), 1.4)


# Primer radio en el que se puede construir: fuera de la losa y fuera de
# su talud.
static func _radio_libre(plat_r: float) -> float:
	return plat_r + TALUD + 12.0


# Hasta donde llega la ciudad en una direccion dada.
#
# NO es un circulo. Recortar la trama con un radio constante deja un
# contorno de compas que se ve desde el aire como un sello estampado
# sobre el planeta: es lo primero que delata que la ciudad es un
# añadido. Tres senos de periodo distinto bastan para que el borde
# tenga entrantes y salientes, y al salir de la semilla cada ciudad
# tiene su propia forma.
static func _borde_ciudad(ang: float, city_r: float, semilla: float) -> float:
	var v := sin(ang * 2.0 + semilla) * 0.50 		+ sin(ang * 3.0 - semilla * 1.7) * 0.32 		+ sin(ang * 5.0 + semilla * 2.3) * 0.18
	return city_r * (0.86 + 0.14 * v) - 14.0


# ------------------------------------------------------------
#  Manzanas y edificios
# ------------------------------------------------------------

# Paleta de fachadas. El alfa marca cuanta ventana encendida lleva.
# La estrella del juego da 2.6 de energia: un albedo de 0.40 sale
# blanco. Estos valores estan elegidos contra ESA luz, no contra una
# de prueba, y con tonos distintos para que la ciudad no sea un solo
# material repetido cincuenta veces.
const FACHADAS := [
	Color(0.115, 0.120, 0.135, 0.55),   # pizarra
	Color(0.150, 0.130, 0.110, 0.45),   # tierra
	Color(0.095, 0.105, 0.115, 0.65),   # grafito
	Color(0.170, 0.150, 0.125, 0.35),   # arena sucia
	Color(0.090, 0.115, 0.120, 0.70),   # verdigris
	Color(0.145, 0.100, 0.085, 0.50),   # oxido
]
const ESTRUCTURA := Color(0.16, 0.155, 0.145, 0.0)


# Lado de manzana REAL para esta ciudad. Es el nominal salvo que entre
# la pista y el borde no quepan tres anillos de manzanas.
#
# Hace falta porque el tamaño de la ciudad lo manda el servidor y el
# cliente tiene que dibujar lo que le llegue. Con manzanas fijas de 120
# y una ciudad de 300 de radio, la corona edificable iba de 229 a 201
# -o sea, vacia-: el cliente pintaba las calles, las farolas y los
# hangares, y NINGUN edificio. Se vio jugando contra un servidor que
# todavia mandaba ciudades de 300.
static func _lado_manzana(city_r: float, plat_r: float) -> float:
	var libre := _radio_libre(plat_r)
	var borde := city_r - 14.0
	return minf(MANZANA, maxf(24.0, (borde - libre) / 3.0))


static func _traza_manzanas(m: Malla, city_r: float, plat_r: float,
		rng: RandomNumberGenerator, ctx: Dictionary) -> void:
	var libre := _radio_libre(plat_r)
	var borde := city_r - 14.0
	if borde - libre < 40.0:
		return
	var manzana := _lado_manzana(city_r, plat_r)
	var n := int(ceil(borde / manzana)) + 1
	var semilla := float(ctx["semilla"])

	for gj in range(-n, n + 1):
		for gi in range(-n, n + 1):
			var centro := Vector2(float(gi) * manzana, float(gj) * manzana)
			var r := centro.length()
			# Prueba HOLGADA: aqui solo se descartan las manzanas que no
			# pueden tener ninguna parcela dentro. Que la construccion
			# quepa se decide parcela a parcela, no manzana a manzana:
			# exigiendo que la manzana entera cupiera, una corona
			# estrecha se quedaba sin un solo edificio.
			if r > borde + manzana or r < libre - manzana:
				continue
			_manzana(m, centro, libre, city_r, manzana, rng, ctx, semilla)


static func _manzana(m: Malla, centro: Vector2, libre: float, city_r: float,
		manzana: float, rng: RandomNumberGenerator, ctx: Dictionary,
		semilla: float) -> void:
	var borde := _borde_ciudad(atan2(centro.y, centro.x), city_r, semilla)
	var calle := CALLE * (manzana / MANZANA)
	var mitad := manzana * 0.5 - calle * 0.5
	var r := centro.length()
	# Mas altura hacia el centro: da silueta a la ciudad.
	var cercania := 1.0 - clampf((r - libre) / maxf(1.0, borde - libre), 0.0, 1.0)

	# En cuantas parcelas se parte la manzana. Una sola parcela es una
	# torre que ocupa el bloque entero; tres por lado son casas bajas
	# apretadas. Mezclarlas es lo que da barrios distintos.
	var div := 2
	var d := rng.randf()
	if d < 0.16 + cercania * 0.18:
		div = 1
	elif d > 0.74:
		div = 3

	# Una de cada diez manzanas, si cabe entera dentro del contorno y fuera de la losa, es una plaza.
	if ctx.has("prop_cat") and cercania < 0.92 and rng.randf() < PLAZA_PROB \
			and r - mitad * 1.42 > libre and r + mitad * 1.42 < borde:
		_plaza(m, centro, mitad * 2.0, rng, ctx)
		return

	var lote := (mitad * 2.0) / float(div)
	for a in range(div):
		for b in range(div):
			# Algun solar vacio: una ciudad sin huecos parece impresa.
			if rng.randf() < 0.07:
				continue
			var p := Vector2(
				centro.x - mitad + lote * (float(a) + 0.5),
				centro.y - mitad + lote * (float(b) + 0.5))
			# Cada parcela responde de si misma: asi una manzana a medio
			# camino del borde construye la mitad que cabe en vez de
			# desaparecer entera.
			var rl := p.length()
			var media_diag := lote * 0.71
			# El borde se mide en la direccion DE LA PARCELA, no en la de
			# su manzana: con el contorno irregular una manzana a caballo
			# del borde tiene parcelas dentro y fuera.
			var tope := _borde_ciudad(atan2(p.y, p.x), city_r, semilla)
			if rl - media_diag < libre or rl + media_diag > tope:
				continue
			_edificio(m, p, lote, cercania, div, rng, ctx)


static func _edificio(m: Malla, p2: Vector2, lote: float, cercania: float,
		div: int, rng: RandomNumberGenerator, ctx: Dictionary) -> void:
	if ctx.has("arqs"):
		_edificio_modelo(p2, lote, cercania, div, rng, ctx)
		return
	# La planta llena casi la parcela: las fachadas quedan alineadas con
	# la calle, que es lo que convierte el hueco entre manzanas en un
	# cañon y no en un pasillo irregular.
	var ancho := lote * rng.randf_range(0.74, 0.94)
	var fondo := lote * rng.randf_range(0.74, 0.94)
	# El edificio arranca en el TERRENO, no en una cubierta plana. Todo
	# lo que se apila encima -retranqueos, azotea, neon- va relativo a
	# este punto, asi que basta con mover la base.
	var p := Vector3(p2.x, _suelo(p2.x, p2.y, ctx), p2.y)

	# Cuanto mas pequeña la parcela, mas baja la construccion: una torre
	# de 200 sobre una planta de 25 es una aguja.
	# Cuanto mas pequeña la parcela, mas baja la construccion. Pero no
	# TAN baja: con 0.28 los barrios de afuera se quedaban en 25 de alto
	# y desde el aire el borde de la ciudad parecia una retícula de
	# calles encendidas sin nada encima.
	var esbeltez := 1.0 if div == 1 else (0.68 if div == 2 else 0.42)
	var subida := rng.randf_range(20.0, 150.0)
	if div == 1:
		# Las manzanas de una sola parcela son las torres del centro, y
		# son las que dan la silueta. Con el mismo reparto que las demas,
		# una ciudad de 1800 de lado sin nada por encima de 330 se ve
		# desde el aire como una tortita.
		subida = rng.randf_range(60.0, 300.0)
	var alto := (rng.randf_range(34.0, 72.0) + cercania * subida) * esbeltez + 14.0
	# Un hito de vez en cuando. Sin unos pocos que descuellen, la silueta
	# es una meseta: mil torres de altura parecida se leen como un
	# cepillo, no como una ciudad.
	if div == 1 and rng.randf() < 0.10:
		alto = minf(alto * rng.randf_range(1.5, 2.1), 470.0)

	var col: Color = FACHADAS[rng.randi() % FACHADAS.size()]
	# Zocalo: un cuerpo enterrado bajo la planta baja. En una ladera el
	# terreno cae varias unidades a lo ancho de la parcela, y sin el se
	# ve el aire por la esquina de abajo del edificio.
	m.caja(p + Vector3(0.0, -ZOCALO * 0.5, 0.0),
		Vector3(ancho, ZOCALO, fondo), ESTRUCTURA)
	m.caja(p + Vector3(0.0, alto * 0.5, 0.0), Vector3(ancho, alto, fondo), col)

	# Cuerpos superiores retranqueados: dos escalones como mucho.
	# Coronar todas las torres en plano deja una silueta de sierra muy
	# regular, que es justo lo que delata lo procedural.
	var cima := alto
	var w := ancho
	var f := fondo
	if alto > 55.0:
		var h2: float = alto * rng.randf_range(0.14, 0.28)
		var e: float = rng.randf_range(0.55, 0.78)
		w *= e
		f *= e
		m.caja(p + Vector3(0.0, cima + h2 * 0.5, 0.0), Vector3(w, h2, f), col)
		cima += h2
		if rng.randf() < 0.45:
			var h3: float = h2 * rng.randf_range(0.4, 0.7)
			w *= 0.62
			f *= 0.62
			m.caja(p + Vector3(0.0, cima + h3 * 0.5, 0.0), Vector3(w, h3, f), col)
			cima += h3

	_azotea(m, p, w, f, cima, alto, rng)
	_planta_baja(m, p, ancho, fondo, rng)
	_neon(m, p, alto, ancho, fondo, div, rng)


# Un edificio MODELADO en esta parcela: se elige el que mejor cae en la altura que pedia el prisma
# (misma cuenta que arriba: mas alto hacia el centro), se escala uniformemente hasta llenar la parcela
# y se gira un numero entero de cuartos de vuelta. Escala uniforme: la rejilla de ventanas del shader
# se toma en espacio de objeto y un estiramiento la deformaria.
static func _edificio_modelo(p2: Vector2, lote: float, cercania: float, div: int,
		rng: RandomNumberGenerator, ctx: Dictionary) -> void:
	var arqs: Array = ctx["arqs"]
	var libre := lote * rng.randf_range(0.80, 0.94)
	var esbeltez := 1.0 if div == 1 else (0.68 if div == 2 else 0.42)
	var subida := rng.randf_range(20.0, 150.0)
	if div == 1:
		subida = rng.randf_range(60.0, 300.0)
	# Los modelos son mas ricos que los prismas y se pidieron ALTOS: un tercio mas de altura objetivo.
	var alto := ((rng.randf_range(34.0, 72.0) + cercania * subida) * esbeltez + 14.0) * 1.35
	var hito := div == 1 and rng.randf() < 0.14

	var idx := -1
	var total := 0.0
	var pesos: Array = []
	for i in range(arqs.size()):
		var a: Dictionary = arqs[i]
		var es_hito := str(a["id"]) == "hito"
		var w := 0.0
		if hito:
			w = 1.0 if es_hito else 0.0
		elif not es_hito:
			var e := minf(libre / maxf(float(a["w"]), float(a["d"])), TOPE_ALTURA / float(a["h"]))
			var dh := (float(a["h"]) * e - alto) / (0.45 * alto + 8.0)
			w = exp(-dh * dh)
		pesos.append(w)
		total += w
	if total <= 0.0001:
		idx = rng.randi() % arqs.size()
	else:
		var r := rng.randf() * total
		for i in range(pesos.size()):
			r -= float(pesos[i])
			if r <= 0.0 and float(pesos[i]) > 0.0:
				idx = i
				break
		if idx < 0:
			idx = pesos.size() - 1
	var arq: Dictionary = arqs[idx]
	var s := minf(libre / maxf(float(arq["w"]), float(arq["d"])), TOPE_ALTURA / float(arq["h"]))

	var giro := rng.randi() % 4
	var yaw := PI * 0.5 * float(giro)
	var pos := Vector3(p2.x, _suelo(p2.x, p2.y, ctx), p2.y)
	var b := Basis(Vector3.UP, yaw)
	var inst: Dictionary = ctx["inst"]
	if not inst.has(idx):
		inst[idx] = []
	(inst[idx] as Array).append(Transform3D(b.scaled(Vector3(s, s, s)), pos))
	if ctx.has("azo_inst"):
		_trastos_azotea(arq, idx, (inst[idx] as Array).size() - 1, pos, b, s, ctx)

	# Silueta lejana: las cajas de masa del modelo, con la misma escala y giro.
	var lejos: Malla = ctx["lejos"]
	for l in arq["lod"]:
		var centro := Vector3(float(l[0]), float(l[2]) + float(l[5]) * 0.5, -float(l[1])) * s
		var tam := Vector3(float(l[3]), float(l[5]), float(l[4])) * s
		if giro % 2 == 1:
			tam = Vector3(tam.z, tam.y, tam.x)
		lejos.caja(pos + b * centro, tam, Color(float(l[6]), float(l[7]), float(l[8]), float(l[9])))
	lejos.caja(pos + Vector3(0.0, -ZOCALO * 0.5, 0.0),
		Vector3(libre * 0.9, ZOCALO, libre * 0.9), ESTRUCTURA)


# Trastos de azotea modelados sobre un edificio modelado: en cada hueco plano de su cubierta (ver
# blender_ciudad_azotea.py) caben una o varias piezas que quepan en el radio libre. Los mastiles solo
# en la cubierta mas alta. Semilla propia (de la posicion): no altera el reparto de la ciudad.
static func _trastos_azotea(arq: Dictionary, idx: int, k: int, pos: Vector3, b: Basis, s: float,
		ctx: Dictionary) -> void:
	var estilo: String = ctx["azo_estilo"]
	var huecos: Array = (ctx["azo_huecos"] as Dictionary).get("%s_%s" % [estilo, str(arq["id"])], [])
	if huecos.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(roundi(pos.x * 10.0), roundi(pos.y * 10.0), roundi(pos.z * 10.0)))
	var lleno: float = AZOTEA_ESTILOS[estilo]
	var mastiles := estilo != "adobe"
	var piezas: Array = ctx["azo_piezas"]
	var azo: Dictionary = ctx["azo_inst"]
	for h in huecos:
		if rng.randf() > lleno:
			continue
		var radio := float(h[3]) * s
		var centro := Vector3(float(h[0]), float(h[2]), -float(h[1])) * s
		# Huecos grandes: varias piezas repartidas; pequeños, una.
		var n := clampi(int(radio / 5.0), 1, 4)
		for j in range(n):
			var quiere_mastil := mastiles and int(h[4]) == 1 and rng.randf() < 0.4
			# Los edificios van escalados (s) y un extractor de 2 m sobre una torre de 300 no se ve desde
			# la nave: crecen con la raiz de esa escala, sin pasar del doble.
			var esc := rng.randf_range(0.9, 1.3) * clampf(sqrt(s), 1.0, 2.0)
			var hueco := radio if n == 1 else radio * 0.5
			var cabe: Array = []
			for p in piezas:
				if (str(p["cat"]) == "mastil") == quiere_mastil and float(p["r"]) * esc <= hueco:
					cabe.append(p)
			if cabe.is_empty():
				continue
			var p: Dictionary = cabe[rng.randi() % cabe.size()]
			var off := Vector3.ZERO
			if n > 1:
				var a := rng.randf() * TAU
				off = Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.0, radio - hueco)
			var giro := Basis(Vector3.UP, PI * 0.5 * float(rng.randi() % 4) + rng.randf_range(-0.1, 0.1))
			var xf := Transform3D(b * giro.scaled(Vector3(esc, esc, esc)), pos + b * (centro + off))
			var id := str(p["id"])
			if not azo.has(id):
				azo[id] = []
			var xf_edif := Transform3D(b.scaled(Vector3(s, s, s)), pos)
			(azo[id] as Array).append([xf, idx, k, xf_edif.affine_inverse() * xf])


# Trastos de azotea: depositos, cajas de maquinas, antenas. De cerca es
# lo que distingue un edificio de un prisma, y de lejos rompe la linea
# recta de las coronaciones.
static func _azotea(m: Malla, p: Vector3, w: float, f: float, cima: float,
		alto: float, rng: RandomNumberGenerator) -> void:
	var trastos := rng.randi_range(1, 4)
	for k in range(trastos):
		var tw: float = w * rng.randf_range(0.12, 0.34)
		var tf: float = f * rng.randf_range(0.12, 0.34)
		var th: float = rng.randf_range(2.0, 7.0)
		var ox: float = (rng.randf() - 0.5) * (w - tw)
		var oz: float = (rng.randf() - 0.5) * (f - tf)
		m.caja(p + Vector3(ox, cima + th * 0.5, oz), Vector3(tw, th, tf), ESTRUCTURA)

	# Algo encendido en la azotea. Visto desde el aire, que es como se
	# llega, de un edificio bajo solo se ve el TEJADO: sin luces arriba
	# los barrios de las afueras se veian como calles alumbradas con
	# manchas negras entre medias.
	if rng.randf() < 0.40:
		var nc: Color = NEON[rng.randi() % NEON.size()]
		nc.a = NEON_ALFA
		m.caja(p + Vector3(0.0, cima + 0.9, 0.0),
			Vector3(w * rng.randf_range(0.35, 0.8), 1.4,
				f * rng.randf_range(0.35, 0.8)), nc)

	if alto > 70.0 and rng.randf() < 0.55:
		var ah: float = alto * rng.randf_range(0.10, 0.22)
		m.caja(p + Vector3(0.0, cima + ah * 0.5, 0.0),
			Vector3(1.6, ah, 1.6), ESTRUCTURA)
		# Baliza roja en la punta: obligatoria en cualquier cosa alta, y
		# aqui ademas es lo que puntea el cielo por encima del trafico.
		m.caja(p + Vector3(0.0, cima + ah + 2.0, 0.0),
			Vector3(3.4, 3.4, 3.4), Color(0.95, 0.30, 0.22, 1.0))


# Cinta encendida a ras de calle. En las referencias, lo que ilumina el
# suelo del cañon no son las ventanas de arriba: son los bajos.
static func _planta_baja(m: Malla, p: Vector3, ancho: float, fondo: float,
		rng: RandomNumberGenerator) -> void:
	if rng.randf() > 0.72:
		return
	var nc: Color = NEON[rng.randi() % NEON.size()]
	nc.a = NEON_ALFA
	var y: float = rng.randf_range(4.0, 8.0)
	m.caja(p + Vector3(0.0, y, 0.0),
		Vector3(ancho + 1.0, rng.randf_range(1.6, 3.0), fondo + 1.0), nc)


# Cornisas, rotulos verticales y paneles. Es lo que separa una ciudad de
# noche de un monton de cajas con las ventanas dadas: las ventanas dicen
# que hay gente dentro, el neon dice que hay calle.
#
# No hace falta material aparte: en este shader el color de vertice con
# alfa NEON_ALFA ya significa "emite su propio color".
static func _neon(m: Malla, p: Vector3, alto: float, ancho: float, fondo: float,
		div: int, rng: RandomNumberGenerator) -> void:
	if rng.randf() < 0.40:
		var nc: Color = NEON[rng.randi() % NEON.size()]
		nc.a = NEON_ALFA
		# Cornisa: un cinturon fino justo bajo la coronacion.
		m.caja(p + Vector3(0.0, alto - rng.randf_range(2.0, 6.0), 0.0),
			Vector3(ancho + 0.8, 1.5, fondo + 0.8), nc)

	if alto < 40.0:
		return

	# Rotulo vertical o panel ancho, pegado a una de las cuatro fachadas.
	for intento in range(2):
		if rng.randf() > 0.42:
			continue
		var nc2: Color = NEON[rng.randi() % NEON.size()]
		nc2.a = NEON_ALFA
		var cual := rng.randi() % 4
		var normal := Vector3(1, 0, 0)
		if cual == 1:
			normal = Vector3(-1, 0, 0)
		elif cual == 2:
			normal = Vector3(0, 0, 1)
		elif cual == 3:
			normal = Vector3(0, 0, -1)
		var media: float = (ancho if cual < 2 else fondo) * 0.5
		var transversal: float = (fondo if cual < 2 else ancho)

		var tam := Vector3.ZERO
		if rng.randf() < 0.5:
			# Rotulo vertical, como los de kanji de las referencias.
			var largo: float = alto * rng.randf_range(0.28, 0.52)
			tam = Vector3(1.2, largo, transversal * 0.22) if cual < 2 \
				else Vector3(transversal * 0.22, largo, 1.2)
		else:
			# Panel ancho: un anuncio que ocupa media fachada.
			var altoP: float = alto * rng.randf_range(0.10, 0.20)
			tam = Vector3(1.2, altoP, transversal * 0.62) if cual < 2 \
				else Vector3(transversal * 0.62, altoP, 1.2)

		var centro: float = alto * rng.randf_range(0.35, 0.78)
		m.caja(p + normal * (media + 0.8) + Vector3(0.0, centro, 0.0), tam, nc2)


# Naves de carga alrededor de la pista. Sin ellas queda un anillo de
# cubierta desnuda entre la pista y la primera manzana, y la ciudad se
# lee como una maqueta con las piezas separadas.
static func _add_hangars(m: Malla, pad_r: float, rng: RandomNumberGenerator) -> void:
	var col := Color(0.115, 0.115, 0.120, 0.20)
	for k in range(9):
		var a := TAU * float(k) / 9.0 + rng.randf() * 0.25
		var rad := pad_r + 18.0 + rng.randf() * 12.0
		var p := Vector3(cos(a) * rad, 0.0, sin(a) * rad)
		var alto := rng.randf_range(9.0, 15.0)
		m.caja_rot(p + Vector3(0.0, alto * 0.5, 0.0),
			Vector3(rng.randf_range(26.0, 46.0), alto, rng.randf_range(14.0, 22.0)),
			a + PI * 0.5, col)


# ------------------------------------------------------------
#  REFINERIA FLOTANTE (gigantes gaseosos)
#
#  Una plataforma redonda con la pista en el centro, sobre un casco en
#  cuenco del que baja un tallo hasta las nubes: es lo que la sostiene a la
#  vista, aunque para el servidor flote sin mas. Encima, tanques esfericos,
#  modulos con ventanas, la torre y tres antorchas que queman el gas que
#  sobra. Debajo cuelgan los sifones, hasta dentro de la capa de nubes.
#
#  Mismo convenio de color que la ciudad (planet_city.gdshader): el alfa es
#  la luz propia. Corre en otro hilo, como _construye.
# ------------------------------------------------------------
const QUILLA_GASERA := 90.0

static func _construye_gasera(m: Malla, pad_r: float, plat_r: float, bajo_nubes: float,
		seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	# Oscuro: sobre nubes claras un casco gris claro se pierde en ellas.
	var casco := Color(0.17, 0.18, 0.20, 0.0)
	var casco_claro := Color(0.40, 0.39, 0.37, 0.0)
	# Los tanques, naranja industrial: lo que se ve de lejos sobre el mar de nubes.
	var tanque := Color(0.80, 0.42, 0.12, 0.0)
	var oxido := Color(0.46, 0.28, 0.15, 0.0)
	var cubierta := Color(0.15, 0.16, 0.18, 0.0)
	var vivienda := Color(0.62, 0.60, 0.56, 0.32)
	var roja := Color(1.0, 0.16, 0.10, 1.0)
	var llama := Color(1.0, 0.52, 0.12, 0.95)

	# La pista y su pozo, como en una ciudad.
	_add_pad(m, pad_r)
	# La cubierta, de la pista al borde.
	_anillo(m, pad_r, plat_r, 0.4, cubierta)
	# El casco: un torno de arriba abajo, de fuera adentro. Un reborde que
	# sobresale, la falda y el cuenco que se cierra en el tallo.
	var perfil: Array = [
		Vector2(plat_r, 0.4), Vector2(plat_r + 7.0, -3.0), Vector2(plat_r + 7.0, -9.0),
		Vector2(plat_r, -14.0), Vector2(plat_r * 0.93, -30.0), Vector2(plat_r * 0.74, -52.0),
		Vector2(plat_r * 0.46, -74.0), Vector2(46.0, -QUILLA_GASERA), Vector2(20.0, -QUILLA_GASERA - 8.0),
	]
	_torno(m, perfil, 56, casco)
	# Franja de herrumbre en la falda: sin ella el casco es un cuenco liso de
	# juguete. Un pelo por fuera del casco, para que no parpadee contra el.
	_torno(m, [Vector2(plat_r * 0.93 + 0.6, -30.0), Vector2(plat_r * 0.80 + 0.6, -45.0)], 56, oxido)
	# El tallo: baja hasta bien dentro de las nubes y acaba en un bulbo.
	var fondo := -bajo_nubes - 260.0
	_cilindro(m, Vector3(0.0, fondo, 0.0), -QUILLA_GASERA - 8.0 - fondo, 18.0, 20, casco)
	_esfera(m, Vector3(0.0, fondo, 0.0), 34.0, oxido)
	for k in range(5):
		_cilindro(m, Vector3(0.0, -QUILLA_GASERA - 30.0 - 60.0 * k, 0.0), 6.0, 22.0, 20, casco_claro)

	# Los sifones: cuatro tuberias colgando del cuenco hasta las nubes, con su
	# boca abierta abajo.
	for k in range(4):
		var a := TAU * (float(k) + 0.5) / 4.0
		var p := Vector3(cos(a) * 62.0, 0.0, sin(a) * 62.0)
		var boca := -bajo_nubes - 70.0 - 40.0 * float(k % 2)
		_cilindro(m, p + Vector3(0.0, boca, 0.0), -70.0 - boca, 3.2, 10, casco_claro)
		_cilindro(m, p + Vector3(0.0, boca - 12.0, 0.0), 12.0, 8.0, 14, oxido)
		# Una luz roja por tramo: de noche es lo unico que dice que ahi cuelga algo.
		for t in range(1, 4):
			m.caja(p + Vector3(0.0, -70.0 + (boca + 70.0) * float(t) / 4.0, 0.0), Vector3(4.0, 2.0, 4.0), roja)

	# Tanques esfericos en corona, entre la pista y el borde.
	var r_tanque := (plat_r + pad_r) * 0.5
	for k in range(6):
		var a := TAU * (float(k) + 0.25) / 6.0
		var c := Vector3(cos(a) * r_tanque, 0.0, sin(a) * r_tanque)
		var rt := 11.0 + rng.randf() * 3.0
		_cilindro(m, c, rt * 0.6, rt * 0.55, 12, casco)
		_esfera(m, c + Vector3(0.0, rt * 0.6 + rt * 0.85, 0.0), rt, tanque)
		m.caja(c + Vector3(0.0, rt * 0.6 + rt * 1.85 + 0.6, 0.0), Vector3(2.0, 1.2, 2.0), roja)

	# Modulos habitables entre los tanques, con sus ventanas.
	for k in range(6):
		var a := TAU * (float(k) + 0.75) / 6.0
		var c := Vector3(cos(a) * r_tanque, 0.0, sin(a) * r_tanque)
		var alto := 10.0 + rng.randf() * 8.0
		m.caja_rot(c + Vector3(0.0, alto * 0.5, 0.0), Vector3(20.0, alto, 12.0), -a, vivienda)

	# La torre de control, en el borde, mirando a la pista.
	var at := TAU * 0.75 / 6.0 + PI
	var pt := Vector3(cos(at) * (plat_r - 14.0), 0.0, sin(at) * (plat_r - 14.0))
	m.caja_rot(pt + Vector3(0.0, 22.0, 0.0), Vector3(9.0, 44.0, 9.0), -at, casco)
	m.caja_rot(pt + Vector3(0.0, 48.0, 0.0), Vector3(17.0, 8.0, 17.0), -at, vivienda)
	m.caja(pt + Vector3(0.0, 56.0, 0.0), Vector3(1.0, 8.0, 1.0), casco)
	m.caja(pt + Vector3(0.0, 60.5, 0.0), Vector3(2.0, 1.5, 2.0), roja)

	# Tres antorchas que queman lo que sobra.
	for k in range(3):
		var a := TAU * (float(k) + 0.1) / 3.0
		var p := Vector3(cos(a) * (plat_r - 6.0), 0.0, sin(a) * (plat_r - 6.0))
		var h := 70.0 + 25.0 * float(k)
		_cilindro(m, p, h, 2.6, 10, casco)
		for t in range(1, 4):
			m.caja(p + Vector3(0.0, h * float(t) / 4.0, 0.0), Vector3(7.0, 0.8, 0.8), casco_claro)
		_cilindro(m, p + Vector3(0.0, h, 0.0), 3.0, 3.6, 10, oxido)
		# La llama: emite su propio color (alfa de neon) y es lo bastante gorda
		# para verse desde la aproximacion.
		_cilindro(m, p + Vector3(0.0, h + 3.0, 0.0), 9.0, 4.2, 8, llama)
		_cilindro(m, p + Vector3(0.0, h + 12.0, 0.0), 8.0, 2.6, 8, llama)
		_cilindro(m, p + Vector3(0.0, h + 20.0, 0.0), 5.0, 1.2, 6, llama)

	# Balizas rojas por todo el borde.
	for k in range(20):
		var a := TAU * float(k) / 20.0
		m.caja(Vector3(cos(a) * (plat_r + 6.0), 0.9, sin(a) * (plat_r + 6.0)), Vector3(2.4, 1.6, 2.4), roja)
	# Y una barandilla baja, que de cerca es lo que dice que la cubierta acaba.
	for k in range(56):
		var a1 := TAU * float(k) / 56.0
		var a2 := TAU * float(k + 1) / 56.0
		var p1 := Vector3(cos(a1), 0.0, sin(a1)) * (plat_r - 1.0)
		var p2 := Vector3(cos(a2), 0.0, sin(a2)) * (plat_r - 1.0)
		m.caja_rot((p1 + p2) * 0.5 + Vector3(0.0, 1.4, 0.0), Vector3(p1.distance_to(p2), 0.3, 0.3),
			-atan2(p2.z - p1.z, p2.x - p1.x), casco_claro)


# Corona plana a la altura y, de r0 a r1, mirando arriba.
static func _anillo(m: Malla, r0: float, r1: float, y: float, col: Color) -> void:
	var lados := 64
	for k in range(lados):
		var a1 := TAU * float(k) / float(lados)
		var a2 := TAU * float(k + 1) / float(lados)
		m.quad(Vector3(cos(a1) * r0, y, sin(a1) * r0), Vector3(cos(a1) * r1, y, sin(a1) * r1),
			Vector3(cos(a2) * r1, y, sin(a2) * r1), Vector3(cos(a2) * r0, y, sin(a2) * r0), Vector3.UP, col)


# Superficie de revolucion alrededor de +Y. El perfil va de arriba abajo y de
# fuera adentro: asi la normal hacia fuera de cada tramo es (-dy, dr).
static func _torno(m: Malla, perfil: Array, lados: int, col: Color) -> void:
	for j in range(perfil.size() - 1):
		var p0: Vector2 = perfil[j]
		var p1: Vector2 = perfil[j + 1]
		var n2 := Vector2(-(p1.y - p0.y), p1.x - p0.x).normalized()
		for k in range(lados):
			var a1 := TAU * float(k) / float(lados)
			var a2 := TAU * float(k + 1) / float(lados)
			var am := (a1 + a2) * 0.5
			var nrm := Vector3(cos(am) * n2.x, n2.y, sin(am) * n2.x).normalized()
			m.quad(Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x), Vector3(cos(a2) * p0.x, p0.y, sin(a2) * p0.x),
				Vector3(cos(a2) * p1.x, p1.y, sin(a2) * p1.x), Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x), nrm, col)


# Cilindro vertical con tapas: de `base` hacia arriba `alto` metros.
static func _cilindro(m: Malla, base: Vector3, alto: float, radio: float, lados: int, col: Color) -> void:
	var arriba := base + Vector3(0.0, alto, 0.0)
	for k in range(lados):
		var a1 := TAU * float(k) / float(lados)
		var a2 := TAU * float(k + 1) / float(lados)
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var d2 := Vector3(cos(a2), 0.0, sin(a2))
		var nrm := ((d1 + d2) * 0.5).normalized()
		m.quad(base + d1 * radio, base + d2 * radio, arriba + d2 * radio, arriba + d1 * radio, nrm, col)
		_tri_orientado(m, arriba, arriba + d1 * radio, arriba + d2 * radio, Vector3.UP, col)
		_tri_orientado(m, base, base + d2 * radio, base + d1 * radio, Vector3.DOWN, col)


# Un triangulo con el bobinado que Godot toma como frontal, decidido contra la normal.
static func _tri_orientado(m: Malla, a: Vector3, b: Vector3, d: Vector3, nrm: Vector3, col: Color) -> void:
	var base := m.v.size()
	m.push(a, nrm, col)
	m.push(b, nrm, col)
	m.push(d, nrm, col)
	if (b - a).cross(d - a).dot(nrm) > 0.0:
		m.tri(base, base + 2, base + 1)
	else:
		m.tri(base, base + 1, base + 2)


# Esfera de meridianos y paralelos, con la normal de cada vertice radial.
static func _esfera(m: Malla, c: Vector3, radio: float, col: Color) -> void:
	var anillos := 10
	var lados := 16
	for j in range(anillos):
		var t1 := PI * float(j) / float(anillos)
		var t2 := PI * float(j + 1) / float(anillos)
		for k in range(lados):
			var a1 := TAU * float(k) / float(lados)
			var a2 := TAU * float(k + 1) / float(lados)
			var n11 := Vector3(sin(t1) * cos(a1), cos(t1), sin(t1) * sin(a1))
			var n12 := Vector3(sin(t1) * cos(a2), cos(t1), sin(t1) * sin(a2))
			var n21 := Vector3(sin(t2) * cos(a1), cos(t2), sin(t2) * sin(a1))
			var n22 := Vector3(sin(t2) * cos(a2), cos(t2), sin(t2) * sin(a2))
			var nm := (n11 + n12 + n21 + n22).normalized()
			# En los polos dos esquinas coinciden: dos triangulos orientados
			# contra la normal media, en vez de un cuadrilatero degenerado.
			_tri_orientado_suave(m, c, radio, n11, n12, n22, nm, col)
			_tri_orientado_suave(m, c, radio, n11, n22, n21, nm, col)


static func _tri_orientado_suave(m: Malla, c: Vector3, radio: float, na: Vector3, nb: Vector3,
		nd: Vector3, nm: Vector3, col: Color) -> void:
	var base := m.v.size()
	m.push(c + na * radio, na, col)
	m.push(c + nb * radio, nb, col)
	m.push(c + nd * radio, nd, col)
	if (nb - na).cross(nd - na).dot(nm) > 0.0:
		m.tri(base, base + 2, base + 1)
	else:
		m.tri(base, base + 1, base + 2)


func _make_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/planet_city.gdshader")
	mat.set_shader_parameter("sun_direction", sun_direction)
	return mat
