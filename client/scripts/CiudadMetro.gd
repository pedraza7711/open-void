extends Node3D

# ============================================================
#  EL SUBTE DE LA CIUDAD
#
#  En la bahia del hangar hay una puerta de ascensor (una alcoba pegada al muro del este). Se abre al
#  acercarse; dentro, E baja al subte: cuatro segundos de descenso y se llega a la estacion "Hangar",
#  bajo la bahia, donde espera un tren con las puertas abiertas. Dentro del tren, E abre el menu de
#  destinos (Zona comercial, Muelles); el tren cierra puertas y VIAJA DE VERDAD por el tunel -pasando
#  por dos salas modeladas, un cavernon con un lago y un pozo con el nucleo de un reactor- y para en la
#  estacion elegida. La zona comercial es una galeria con doce tiendas por las que se entra
#  (GaleriaTiendas.gd), una fuente y seis puestos de mercado (GaleriaAmbiente.gd).
#
#  TODO VA EN EL ESPACIO DEL HANGAR. Este nodo es hijo del hangar: hereda su posicion, su vertical y su
#  escala de 1,8, asi que las medidas de aqui son las "de modelo" (una persona mide 1,8) igual que las
#  del propio hangar. Las piezas vienen de tools/blender_metro*.py.
#
#  COLISION: cajas a mano, en un nodo hermano SIN escala y con la base diestra (la de la ciudad es
#  zurda), igual que hace el hangar; las mallas concavas bajo un nodo escalado o especular no funcionan.
#
#  ES LOCAL, DE MOMENTO. El tren y el viaje los ve quien los hace; los demas ven, como siempre, el
#  avatar moviendose (su pose se manda mientras va anclado al tren).
# ============================================================

const HANGAR := preload("res://scripts/HangarCiudad.gd")
const TIENDAS := preload("res://scripts/GaleriaTiendas.gd")
const AMBIENTE := preload("res://scripts/GaleriaAmbiente.gd")
const CANTINA := preload("res://scripts/CantinaCarreras.gd")
const RUTA := "res://assets/metro/%s.glb"

# Cota del anden en el espacio del modelo (el suelo de la bahia es y=0).
# Muy hondo: el terreno de las ciudades baja hasta ~150 unidades bajo su cubierta a 700 de distancia, y el
# techo mas alto del subte (la sala del cavernon) tiene que quedar por debajo de eso, o asomaria en
# los valles. -94 de modelo son unas 200 unidades de mundo bajo la cubierta.
const Y_ANDEN := -94.0
# Origen de la alcoba de arriba (pegada al muro este de la bahia): x del muro, y del suelo, z del centro.
const ALTO_ORIGEN := Vector3(15.0, 0.95, 6.7)
# Origen de la alcoba de abajo (pegada a la pared +z de la estacion Hangar).
const BAJO_ORIGEN := Vector3(14.0, Y_ANDEN, 9.0)

const ESTACIONES := {
	"hangar": {"nombre": "Hangar", "detalle": "Bahía de naves", "x": 10.0, "modelo": "estacion"},
	"comercial": {"nombre": "Zona comercial", "detalle": "Galería con tiendas y vendedores", "x": -257.2, "modelo": "estacion_b"},
	"muelles": {"nombre": "Muelles de carga", "detalle": "Distrito industrial", "x": 277.2, "modelo": "estacion"},
}
const ORDEN := ["hangar", "comercial", "muelles"]

# LA CANTINA DE LAS CARRERAS (CantinaCarreras.gd), el "nivel -3" que anuncia la columna de la galeria: una
# sala bajo la galeria a la que se baja en un ascensor desde su esquina del fondo (la de -x). Las dos
# alcobas son como la de abajo del subte: la puerta mira a -z y el fondo queda contra la pared.
const GX_GALERIA := -257.2           # la x de la estacion comercial (ESTACIONES)
const Y_CANTINA := Y_ANDEN - 16.0
const CANT_ALTO := Vector3(GX_GALERIA - 23.8, Y_ANDEN, 37.0)
const CANT_BAJO := Vector3(GX_GALERIA - 10.0, Y_CANTINA, 34.0)
const T_ASCENSOR_CANTINA := 3.2

# Lo que hay entre estaciones, saliendo del Hangar hacia cada lado: "t" es un tramo de tunel de 10 y lo
# demas son salas de 30. Cada lado suma 240, que es lo que separa las estaciones.
# Al oeste las salas quedan lejos de la estacion comercial: los locales de la galeria salen de sus
# paredes (hasta GaleriaTiendas.FONDO_MAX) y no pueden meterse en una sala.
const OESTE := ["t", "t", "t", "t", "acuifero", "t", "t", "t", "t", "t", "cristales", "t", "t", "ciudad", "t", "t", "t", "t"]
const ESTE := ["t", "t", "t", "reactor", "t", "t", "t", "t", "t", "ciudad", "t", "t", "t", "t", "t", "cristales", "t", "t"]

const CAPA := 4                      # HANGAR.CAPA_HANGAR: la unica que mira el piloto a pie
const VEL_MEDIA := 12.0              # unidades de modelo por segundo, de media: cada tramo dura mas de 20 s
# El terminal de la bahia (Consola_06, en coordenadas del modelo): desde aqui se pide la nave guardada.
const TERMINAL := Vector3(5.7, 0.95, 10.8)
const ESPERA_PUERTAS := 1.4          # lo que tarda el tren en cerrar puertas antes de arrancar (metro.js: ESPERA_S)
const T_PUERTA := 0.8                # lo que tarda una puerta en abrirse o cerrarse
const T_DESCENSO := 6.0
const LARGO_TREN := 10.0             # medio coche

var _hg: Node3D                      # el hangar (mi padre)
var _fisica: Node3D                  # colision, sin escala y diestra
var _fisica_tren: Node3D             # la colision del tren, que se mueve con el
var _marco_tren: Node3D              # hijo de _fisica_tren: el marco de las poses de red de quien viaja
var _estado := "libre"               # libre | descenso | anden | menu | viaje
var _luces: Array = []
var _rotulos: Array = []             # los textos en 3D: se les da la vuelta si la base de la ciudad es zurda

# Puertas de ascensor (arriba y abajo) y de tren: apertura 0..1 y objetivo.
var _asc := {"alto": {"n": 0.0, "obj": 0.0, "hojas": [], "bloque": null},
	"bajo": {"n": 0.0, "obj": 0.0, "hojas": [], "bloque": null},
	"cant_alto": {"n": 0.0, "obj": 0.0, "hojas": [], "bloque": null},
	"cant_bajo": {"n": 0.0, "obj": 0.0, "hojas": [], "bloque": null}}
var _tren: Node3D
var _tren_est := "hangar"
var _tren_hojas: Array = []
var _tren_puertas := 0.0
var _tren_obj := 0.0
var _tren_bloques: Array = []
var _viaje := {}
# El viaje apuntado detras del que esta en marcha (server/metro.js, `sig`): sale en cuanto llega.
var _viaje_sig := {}
# Al llegar abajo en el ascensor: en cuanto el servidor diga donde esta el tren, se llama al Hangar.
var _autollamar := false
var _ciudad_id := ""
var _pasajero_pendiente := false     # yo he pedido el tren y espero que el servidor lo confirme
var _t_pendiente := 0.0
var _msg := ""
var _msg_t := 0.0
var _t_estado := 0.0
# Reloj del tren: monotono + un desfase con el servidor que se acerca poco a poco. El desfase de
# NetworkManager se recalcula con cada s_world_state y baila con la latencia de cada paquete;
# usado tal cual, el tren saltaba adelante y atras varias veces por segundo.
var _reloj_base := 0.0
var _reloj_listo := false

# Interfaz
var _capa: CanvasLayer
var _aviso: Label
var _fundido: ColorRect
var _menu: PanelContainer
var _fund_obj := 0.0
var _piloto: CharacterBody3D = null
var _tiendas: Node3D                 # los locales de la galeria (GaleriaTiendas.gd)
var _ambiente: Node3D                # su decoracion, puestos y gente (GaleriaAmbiente.gd)
var _cantina: Node3D                 # la cantina de las carreras, bajo la galeria (CantinaCarreras.gd)


func _ready() -> void:
	name = "Metro"
	add_to_group("metro_ciudad")
	_hg = get_parent() as Node3D


# ============================================================
#  Montaje
# ============================================================

var _pendiente := false


func monta() -> void:
	_hg = get_parent() as Node3D
	_ciudad_id = str(_hg.get_meta("ciudad_id", ""))
	_fisica = Node3D.new()
	_fisica.name = "FisicaMetro"
	_hg.get_parent().add_child(_fisica)
	_fisica_tren = Node3D.new()
	_fisica_tren.name = "FisicaTren"
	_fisica.add_child(_fisica_tren)
	# El marco en el que viajan por la red las poses de quien va en el tren (PilotoAPie._pose_en_tren): sin
	# escala y diestro, como la colision, y se mueve con el vagon. Cuelga de el los avatares de los demas.
	_marco_tren = Node3D.new()
	_marco_tren.name = "MarcoTren"
	_fisica_tren.add_child(_marco_tren)

	# Lo editado en el subte (MapaEditado.gd): unidades de modelo, como el hangar.
	var me := get_node_or_null("/root/MapaEditado")
	if me != null and _ciudad_id != "":
		var contiene := func(p: Vector3) -> bool:
			return is_inside_tree() and to_local(p).y < Y_ANDEN * 0.5
		me.registra_marco("subte", _ciudad_id, self, 4, contiene, 1.0)
	_monta_ascensor(ALTO_ORIGEN, 0.0, "alto")
	_monta_ascensor(BAJO_ORIGEN, -PI * 0.5, "bajo")
	_monta_ascensor(CANT_ALTO, -PI * 0.5, "cant_alto", "CANTINA ▼", "Abajo: Cantina · nivel -3")
	_monta_ascensor(CANT_BAJO, -PI * 0.5, "cant_bajo", "GALERÍA ▲", "Arriba: Galería comercial")
	_monta_linea()
	_monta_tren()
	_monta_interfaz()
	_conecta_red()
	# La colision espera al fotograma siguiente: necesita la transformada global del hangar, que un nodo
	# recien añadido al arbol no tiene resuelta (mismo motivo que el horneado del hangar).
	_pendiente = true


func _hornea() -> void:
	var espejo := _hg.global_transform.basis.determinant() < 0.0
	var editados := false
	for r in _rotulos:
		if not is_instance_valid(r):
			continue
		var l := r as Label3D
		# Si el editor de mapa ya le aplico un cambio (llego del servidor antes que este primer
		# fotograma), lo que se voltea es su ORIGINAL, y el cambio se vuelve a aplicar encima. Si no,
		# el volteo pisaba la escala editada y el cartel volvia a su tamaño de siempre.
		if l.has_meta("_ed_xf"):
			var ahora := l.transform
			l.transform = l.get_meta("_ed_xf")
			l.scale.x = -1.0 if espejo else 1.0
			l.set_meta("_ed_xf", l.transform)
			l.transform = ahora
			editados = true
		else:
			l.scale.x = -1.0 if espejo else 1.0
	if editados:
		var me := get_node_or_null("/root/MapaEditado")
		if me != null:
			me.reaplica("subte", _ciudad_id)
	_pon_base_fisica()
	_monta_colisiones()
	_pon_tren(_tren.position.x)
	if is_instance_valid(_cantina):
		_cantina.hornea(espejo)


# La base de la colision: misma posicion y orientacion que el hangar, pero diestra y sin escala.
## El marco del tren de la ciudad `ciudad_id` si su subte esta montado en este cliente, o null. Lo usa
## ShipController para colgar de el a los demas pilotos que viajan en el (footTren).
static func marco_tren_de(arbol: SceneTree, ciudad_id: String) -> Node3D:
	if arbol == null or ciudad_id == "":
		return null
	for m in arbol.get_nodes_in_group("metro_ciudad"):
		if is_instance_valid(m) and str(m.get("_ciudad_id")) == ciudad_id:
			var mt = m.get("_marco_tren")
			if mt is Node3D and is_instance_valid(mt) and (mt as Node3D).is_inside_tree():
				return mt
	return null


func _pon_base_fisica() -> void:
	var b := _hg.global_transform.basis.orthonormalized()
	if b.determinant() < 0.0:
		b.z = -b.z
	_fisica.global_transform = Transform3D(b, _hg.global_position)


func desmonta() -> void:
	_desconecta_red()
	_libera_piloto()
	if is_instance_valid(_fisica):
		_fisica.queue_free()
	if is_instance_valid(_capa):
		_capa.queue_free()
	queue_free()


func _pieza(nombre: String) -> Node3D:
	var ps := load(RUTA % nombre) as PackedScene
	if ps == null:
		push_warning("Metro: falta " + nombre)
		return Node3D.new()
	return ps.instantiate() as Node3D


func _pon(nombre: String, pos: Vector3, giro: float = 0.0, padre: Node3D = null) -> Node3D:
	var n := _pieza(nombre)
	n.position = pos
	n.rotation.y = giro
	# Estructura (estaciones, galeria, tuneles, salas, ascensores): su colision son cajas a mano que no
	# la siguen, asi que el editor de mapa no la deja mover (MapaEditado.ESTRUCTURA). Moviendo la galeria
	# entera se quedaban las tiendas a un lado y su suelo y sus paredes a otro.
	n.set_meta("editor_estructura", true)
	(padre if padre != null else self).add_child(n)
	return n


func _luz(padre: Node3D, pos: Vector3, alcance: float, energia: float, color: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	# El alcance va en unidades de MODELO por la escala del nodo, pero una luz no se estira con ella.
	l.omni_range = alcance * HANGAR.ESCALA
	l.light_energy = energia
	l.light_color = color
	l.shadow_enabled = false
	padre.add_child(l)
	_luces.append(l)
	return l


# Un texto en 3D. En una ciudad la base local es ZURDA (determinante -1), y un texto dentro de una base
# especular se lee al reves: se les da la vuelta al horno (`_hornea`), cuando ya se sabe.
func _rotulo(padre: Node3D, texto: String, pos: Vector3, giro_y: float, fuente: int, pixel: float,
		color: Color = Color(1.0, 1.0, 1.0), contorno: int = 8) -> Label3D:
	var r := Label3D.new()
	r.text = texto
	r.font_size = fuente
	r.pixel_size = pixel
	r.modulate = color
	r.outline_size = contorno
	r.position = pos
	r.rotation.y = giro_y
	padre.add_child(r)
	_rotulos.append(r)
	return r


func _monta_ascensor(origen: Vector3, giro: float, clave: String, grande: String = "", pequeno: String = "") -> void:
	var nodo := _pon("metro_ascensor", origen, giro)
	nodo.name = "Ascensor_" + clave
	# Hojas de la puerta (ancho a lo largo de z local; el plano de la puerta esta en x = -2,56).
	for s: float in [-1.0, 1.0]:
		var h := _pieza("metro_hoja")
		h.position = Vector3(-2.56, 0.0, s * 0.4)
		nodo.add_child(h)
		_asc[clave]["hojas"].append({"nodo": h, "signo": s})
	_asc[clave]["nodo"] = nodo
	_luz(nodo, Vector3(-1.3, 3.2, 0.0), 6.0, 2.0, Color(0.9, 0.95, 1.0))
	# Rotulos de texto.
	if grande == "":
		grande = "SUBTE" if clave == "alto" else "HANGAR ▲"
	if pequeno == "":
		pequeno = "Abajo: Subte" if clave == "alto" else "Arriba: Bahía"
	_rotulo(nodo, grande, Vector3(-2.87, 2.74, 0.0), -PI * 0.5, 96, 0.0055, Color(0.85, 1.0, 1.0))
	_rotulo(nodo, pequeno, Vector3(-0.37, 2.35, 0.0), -PI * 0.5, 48, 0.006, Color(0.8, 0.95, 1.0))


func _monta_linea() -> void:
	for id in ORDEN:
		var e: Dictionary = ESTACIONES[id]
		var x: float = e["x"]
		var est := _pon("metro_" + str(e["modelo"]), Vector3(x, Y_ANDEN, 0.0))
		est.name = "Estacion_" + id
		for dx: float in [-9.0, 0.0, 9.0]:
			_luz(est, Vector3(dx, 7.0, 0.0), 12.0, 1.4, Color(0.9, 0.95, 1.0))
		# Rotulo colgante con texto por las dos caras y las dos filas de anden.
		for sg: float in [-1.0, 1.0]:
			for cara: float in [-1.0, 1.0]:
				_rotulo(est, str(e["nombre"]).to_upper(), Vector3(0.0, 6.05, sg * 4.0 + cara * 0.09), 0.0 if cara > 0.0 else PI, 90, 0.008)
	# Galeria comercial pegada a la estacion B.
	var gal := _pon("metro_galeria", Vector3(float(ESTACIONES["comercial"]["x"]), Y_ANDEN, 0.0))
	gal.name = "Galeria"
	_luz(gal, Vector3(0.0, 9.0, 23.0), 30.0, 3.4, Color(1.0, 0.95, 0.85))
	for p: Vector3 in [Vector3(-14, 9, 17), Vector3(14, 9, 17), Vector3(-14, 9, 30), Vector3(14, 9, 30)]:
		_luz(gal, p, 18.0, 2.6, Color(1.0, 0.92, 0.8))
	# Relleno bajo, para que el suelo y lo que hay en el no queden en penumbra.
	for x: float in [-18.0, 0.0, 18.0]:
		for z: float in [13.0, 33.0]:
			_luz(gal, Vector3(x, 4.5, z), 12.0, 1.4, Color(1.0, 0.95, 0.88))
	_ambiente = AMBIENTE.new()
	_ambiente.name = "Ambiente"
	gal.add_child(_ambiente)
	_ambiente.prepara(self)
	_tiendas = TIENDAS.new()
	_tiendas.name = "Tiendas"
	gal.add_child(_tiendas)
	_tiendas.prepara(self)
	# La cantina de las carreras, debajo.
	_cantina = CANTINA.new()
	_cantina.name = "Cantina"
	_cantina.position = Vector3(GX_GALERIA, Y_CANTINA, 0.0)
	add_child(_cantina)
	_cantina.prepara(self)
	# El tramo entre estaciones: tuneles y salas, saliendo del Hangar hacia cada lado.
	var xa: float = ESTACIONES["hangar"]["x"]
	_tiende(OESTE, xa - 13.6, -1.0)
	_tiende(ESTE, xa + 13.6, 1.0)
	# Tuneles al otro lado de las estaciones de los extremos, para que la boca no de al vacio.
	_pon("metro_tunel", Vector3(float(ESTACIONES["comercial"]["x"]) - 13.6 - 5.0, Y_ANDEN, 0.0))
	_pon("metro_tunel", Vector3(float(ESTACIONES["muelles"]["x"]) + 13.6 + 5.0, Y_ANDEN, 0.0))
	_monta_roca()


# Coloca las piezas de un lado de la linea, una tras otra.
func _tiende(piezas: Array, desde: float, sentido: float) -> void:
	var cursor := desde
	var luces := {
		"acuifero": [Color(0.6, 0.85, 1.0), Color(0.3, 0.8, 0.9)],
		"reactor": [Color(1.0, 0.8, 0.55), Color(1.0, 0.5, 0.15)],
		"cristales": [Color(0.75, 0.6, 1.0), Color(0.4, 0.9, 1.0)],
		"ciudad": [Color(1.0, 0.85, 0.6), Color(1.0, 0.75, 0.45)],
	}
	for pz in piezas:
		var largo := 10.0 if pz == "t" else 30.0
		var cx := cursor + sentido * largo * 0.5
		if pz == "t":
			_pon("metro_tunel", Vector3(cx, Y_ANDEN, 0.0))
		else:
			var sala := _pon("metro_sala_" + str(pz), Vector3(cx, Y_ANDEN, 0.0))
			sala.name = "Sala_" + str(pz) + ("_O" if sentido < 0.0 else "_E")
			var col: Array = luces[pz]
			for dx: float in [-9.0, 0.0, 9.0]:
				_luz(sala, Vector3(dx, 8.0, 0.0), 34.0, 4.0, col[0])
				_luz(sala, Vector3(dx, 8.0, 14.0), 26.0, 2.5, col[0])
				_luz(sala, Vector3(dx, 8.0, -14.0), 26.0, 2.5, col[0])
			_luz(sala, Vector3(0.0, -8.0, -6.0 if pz == "reactor" else 0.0), 30.0, 5.0 if pz == "reactor" else 3.0, col[1])
		cursor += sentido * largo


# Roca maciza alrededor de todo el subte, por dentro: si en algun sitio la geometria deja un hueco, se ve
# roca oscura y no la superficie del planeta ni el cielo. Las caras van hacia dentro, asi que desde fuera
# (desde arriba, por la ciudad) no se ve nada: su techo queda muy por debajo de la bahia.
func _monta_roca() -> void:
	var caja := BoxMesh.new()
	caja.size = Vector3(660.0, 90.0, 160.0)
	caja.flip_faces = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.07, 0.065, 0.06)
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	var mi := MeshInstance3D.new()
	mi.name = "RocaMaciza"
	mi.mesh = caja
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(10.0, Y_ANDEN - 6.0, 2.0)
	add_child(mi)


func _luces_de_estaciones() -> void:
	pass


func _monta_tren() -> void:
	_tren = _pieza("metro_tren")
	_tren.name = "Tren"
	add_child(_tren)
	_luz(_tren, Vector3(0.0, 3.0, 0.0), 10.0, 2.2, Color(0.95, 0.97, 1.0))
	_luz(_tren, Vector3(-LARGO_TREN - 1.0, 0.8, 0.0), 22.0, 1.6, Color(1.0, 0.95, 0.8))
	_luz(_tren, Vector3(LARGO_TREN + 1.0, 0.8, 0.0), 22.0, 1.6, Color(1.0, 0.95, 0.8))
	# Cuatro puertas por lado, dos hojas cada una.
	for sg: float in [-1.0, 1.0]:
		for px: float in [-5.5, 5.5]:
			for s: float in [-1.0, 1.0]:
				var h := _pieza("metro_hoja")
				h.rotation.y = PI * 0.5
				h.position = Vector3(px + s * 0.4, 0.0, sg * (1.7 - 0.28))
				_tren.add_child(h)
				_tren_hojas.append({"nodo": h, "x0": px + s * 0.4, "signo": s})
	_pon_tren(float(ESTACIONES["hangar"]["x"]))
	# Cartel de destino en el frontal.
	_rotulo(_tren, "SUBTE", Vector3(LARGO_TREN - 0.3, 2.55, 0.0), -PI * 0.5, 64, 0.006)
	_monta_sonidos()


# ============================================================
#  Sonido: la marcha del tren y el ascensor
#
#  El tren lleva su propio sonido 3D (se oye dentro y, mas lejos, desde el anden cuando pasa); sube de
#  volumen y de tono con la velocidad. El ascensor zumba mientras baja o sube y da un aviso al llegar.
# ============================================================

const SON_TREN := "res://assets/sonido/subte_marcha.ogg"
const SON_ASCENSOR := "res://assets/sonido/ascensor_marcha.ogg"
const SON_LLEGA := "res://assets/sonido/ascensor_llega.ogg"
const DB_TREN := -6.0
const DB_ASCENSOR := -10.0
const DB_LLEGA := -12.0

var _son_tren: AudioStreamPlayer3D
var _son_asc: AudioStreamPlayer
var _son_llega: AudioStreamPlayer
var _vol_tren := 0.0
var _vol_asc := 0.0
var _estado_antes := ""


static func _bucle(ruta: String) -> AudioStream:
	var s = load(ruta) if ResourceLoader.exists(ruta) else null
	if s is AudioStreamOggVorbis:
		s.loop = true
	return s


func _bus() -> String:
	return "Entorno" if AudioServer.get_bus_index("Entorno") != -1 else "Master"


func _monta_sonidos() -> void:
	_son_tren = AudioStreamPlayer3D.new()
	_son_tren.stream = _bucle(SON_TREN)
	_son_tren.unit_size = 8.0
	_son_tren.max_distance = 120.0
	_son_tren.position = Vector3(0.0, 1.5, 0.0)
	_son_tren.bus = _bus()
	_tren.add_child(_son_tren)
	_son_asc = AudioStreamPlayer.new()
	_son_asc.stream = _bucle(SON_ASCENSOR)
	_son_asc.bus = _bus()
	add_child(_son_asc)
	_son_llega = AudioStreamPlayer.new()
	_son_llega.stream = load(SON_LLEGA) if ResourceLoader.exists(SON_LLEGA) else null
	_son_llega.volume_db = DB_LLEGA
	_son_llega.bus = _bus()
	add_child(_son_llega)


## 0..1: lo rapido que va el tren ahora (la derivada del smootherstep de _mueve_tren, que vale 1,875 en medio).
func _velocidad_tren() -> float:
	if _viaje.is_empty():
		return 0.0
	var t := (_ahora_ms() - float(_viaje["t0"])) / 1000.0
	if t <= 0.0:
		return 0.0
	var k := clampf(t / float(_viaje["dur"]), 0.0, 1.0)
	return 30.0 * k * k * (1.0 - k) * (1.0 - k) / 1.875


func _sonidos(delta: float) -> void:
	if _son_tren == null or not is_instance_valid(_son_tren):
		return
	# Tren: un poco de rumor ya al arrancar y al frenar, para que no aparezca de golpe.
	var v := _velocidad_tren()
	var obj := 0.0 if v <= 0.0 else clampf(0.15 + v, 0.0, 1.0)
	_vol_tren = move_toward(_vol_tren, obj, delta * 1.5)
	_pon_bucle(_son_tren, _vol_tren, DB_TREN)
	_son_tren.pitch_scale = 0.75 + 0.35 * v
	# Ascensor: mientras dura el "descenso" (bajar o subir, tambien el de la cantina).
	var en_asc := _estado == "descenso"
	_vol_asc = move_toward(_vol_asc, 1.0 if en_asc else 0.0, delta * (2.0 if en_asc else 3.0))
	_pon_bucle(_son_asc, _vol_asc, DB_ASCENSOR)
	if _estado_antes == "descenso" and not en_asc and _son_llega.stream != null:
		_son_llega.play()
	_estado_antes = _estado


func _pon_bucle(p: Node, vol: float, db: float) -> void:
	if p.stream == null:
		return
	p.volume_db = db + linear_to_db(maxf(vol, 0.0001))
	if vol > 0.003 and not p.playing:
		p.play(randf() * maxf(p.stream.get_length() - 1.0, 0.0))
	p.stream_paused = vol <= 0.003


func _pon_tren(x: float) -> void:
	_tren.position = Vector3(x, Y_ANDEN, 0.0)
	if is_instance_valid(_fisica_tren):
		_fisica_tren.position = Vector3(x * HANGAR.ESCALA, 0.0, 0.0)
	# El piloto anclado se pone en su sitio en el MISMO fotograma: si esperase a su _physics_process
	# (60 Hz, desacompasado del dibujado) la camara y el tren irian cada uno a su ritmo y el vagon
	# se veria temblar.
	if _piloto != null and is_instance_valid(_piloto) and _piloto.ancla == _tren:
		_piloto.global_position = _tren.to_global(_piloto.ancla_local)


# ============================================================
#  Colision
# ============================================================

# Modelo -> local de la base fisica. La escala del hangar va aparte: aqui son unidades de mundo.
func _a_fisica(v: Vector3) -> Vector3:
	return _fisica.to_local(_hg.to_global(v))


func _caja(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, padre: Node3D = null,
		abs_modelo: bool = true, grupo: String = "") -> StaticBody3D:
	var c := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var t := Vector3(absf(x1 - x0), absf(y1 - y0), absf(z1 - z0)) * HANGAR.ESCALA
	var cuerpo := StaticBody3D.new()
	cuerpo.collision_layer = CAPA
	cuerpo.collision_mask = 0
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = t
	forma.shape = caja
	cuerpo.add_child(forma)
	(padre if padre != null else _fisica).add_child(cuerpo)
	if abs_modelo:
		cuerpo.position = _a_fisica(c)
	else:
		# Relativa a su padre, en el espacio del modelo con la z ya invertida por la base diestra.
		cuerpo.position = Vector3(c.x, c.y, -c.z) * HANGAR.ESCALA
	if grupo != "":
		cuerpo.add_to_group(grupo)
	return cuerpo


# Un tramo de pared de a0 a a1 con puertas centradas en `huecos`: macizo entre puertas y un dintel encima
# de cada una. `caja_de(a, b, y0, y1)` pone cada trozo.
func _pared_con_huecos(a0: float, a1: float, huecos: Array, caja_de: Callable) -> void:
	var ant := a0
	var cortes := huecos.duplicate()
	cortes.sort()
	for c: float in cortes:
		if c - TIENDAS.PUERTA_A > ant:
			caja_de.call(ant, c - TIENDAS.PUERTA_A, 0.0, 11.0)
		caja_de.call(c - TIENDAS.PUERTA_A, c + TIENDAS.PUERTA_A, TIENDAS.PUERTA_H, 11.0)
		ant = c + TIENDAS.PUERTA_A
	if a1 > ant:
		caja_de.call(ant, a1, 0.0, 11.0)


# Una alcoba de ascensor con el fondo en z = b.z y la puerta mirando a -z.
func _colision_alcoba_z(b: Vector3, clave: String) -> void:
	for s: float in [-1.0, 1.0]:
		_caja(b.x + s * 1.8, b.x + s * 1.95, b.y, b.y + 3.1, b.z - 2.7, b.z)
		_caja(b.x + s * 0.8, b.x + s * 1.95, b.y, b.y + 3.1, b.z - 2.7, b.z - 2.6)
	_asc[clave]["bloque"] = _caja(b.x - 0.8, b.x + 0.8, b.y, b.y + 2.4, b.z - 2.7, b.z - 2.6)


func _monta_colisiones() -> void:
	# --- Alcoba de arriba (el muro de la bahia hace de fondo) ---
	var o := ALTO_ORIGEN
	for s: float in [-1.0, 1.0]:
		_caja(o.x - 2.7, o.x, o.y, o.y + 3.1, o.z + s * 1.8, o.z + s * 1.95)
		_caja(o.x - 2.7, o.x - 2.6, o.y, o.y + 3.1, o.z + s * 0.8, o.z + s * 1.95)
	_asc["alto"]["bloque"] = _caja(o.x - 2.7, o.x - 2.6, o.y, o.y + 2.4, o.z - 0.8, o.z + 0.8)
	# --- Alcoba de abajo: fondo en z = 9, la puerta mira a -z ---
	_colision_alcoba_z(BAJO_ORIGEN, "bajo")
	# --- Las de la cantina: igual que la de abajo ---
	_colision_alcoba_z(CANT_ALTO, "cant_alto")
	_colision_alcoba_z(CANT_BAJO, "cant_bajo")
	_cantina.colisiones()
	# --- Estaciones ---
	for id in ORDEN:
		var e: Dictionary = ESTACIONES[id]
		var x: float = e["x"]
		var abierta: bool = str(e["modelo"]) == "estacion_b"
		var y := Y_ANDEN
		for s: float in [-1.0, 1.0]:
			_caja(x - 13.0, x + 13.0, y - 0.6, y, s * 2.6, s * 9.0)                       # andenes
			if s < 0.0 or not abierta:
				_caja(x - 13.6, x + 13.6, y, y + 9.0, s * 9.0, s * 9.6)
			for cx: float in [-9.0, -3.0, 3.0, 9.0]:                                              # columnas
				_caja(x + cx - 0.4, x + cx + 0.4, y, y + 9.0, s * 5.0, s * 5.8)
		if abierta:
			_caja(x + 10.0, x + 13.6, y, y + 9.0, 9.0, 9.6)                               # pared con abertura hacia la galeria
			_caja(x - 13.6, x - 10.0, y, y + 9.0, 9.0, 9.6)
		_caja(x - 13.0, x + 13.0, y - 1.7, y - 1.1, -2.6, 2.6)                            # fondo del foso de las vias
		for sx: float in [-1.0, 1.0]:                                                             # testeros: cierran la boca del tunel
			_caja(x + sx * 13.0, x + sx * 13.6, y - 1.7, y + 9.0, -9.6, 9.6)
	# --- Galeria (pegada a la estacion B) ---
	var gx: float = ESTACIONES["comercial"]["x"]
	var gy := Y_ANDEN
	_caja(gx - 26.0, gx + 26.0, gy - 0.6, gy, 9.0, 37.0)
	# Las paredes, con el hueco de la puerta de cada local (tools/blender_metro_esc.py galeria()).
	for s: float in [-1.0, 1.0]:
		_pared_con_huecos(9.0, 37.6, TIENDAS.CENTROS_X, func(a: float, b: float, y0: float, y1: float):
			_caja(gx + s * 26.0, gx + s * 26.6, gy + y0, gy + y1, a, b))
	_pared_con_huecos(-26.0, 26.0, TIENDAS.CENTROS_Z, func(a: float, b: float, y0: float, y1: float):
		_caja(gx + a, gx + b, gy + y0, gy + y1, 37.0, 37.6))
	_tiendas.colisiones()
	_ambiente.colisiones()
	for p: Vector3 in [Vector3(-12.0, 0, 14.5), Vector3(12.0, 0, 14.5), Vector3(-14.0, 0, 31.5), Vector3(14.0, 0, 31.5), Vector3(-6.0, 0, 19.0), Vector3(6.0, 0, 19.0)]:
		_caja(gx + p.x - 1.85, gx + p.x + 1.85, gy, gy + 1.3, p.z - 0.65, p.z + 0.65)     # mostradores
		_caja(gx + p.x - 0.7, gx + p.x + 0.7, gy, gy + 0.5, p.z + 0.7, p.z + 1.3)         # y la caja de detras
	_caja(gx - 4.4, gx + 4.4, gy, gy + 0.7, 23.0 - 4.4, 23.0 + 4.4)                       # fuente
	for cx: float in [-20.0, -10.0, 10.0, 20.0]:
		for cz: float in [14.0, 30.0]:
			_caja(gx + cx - 0.55, gx + cx + 0.55, gy, gy + 11.0, cz - 0.55, cz + 0.55)
	# --- Tren: la colision se mueve con el ---
	var ty := Y_ANDEN
	var padre := _fisica_tren
	_caja(-LARGO_TREN, LARGO_TREN, ty - 0.5, ty, -1.7, 1.7, padre, false)                 # suelo
	_caja(-LARGO_TREN, LARGO_TREN, ty + 3.5, ty + 3.7, -1.7, 1.7, padre, false)           # techo
	for sg: float in [-1.0, 1.0]:
		var za := sg * 1.54
		var zb := sg * 1.7
		_caja(-LARGO_TREN, -6.3, ty, ty + 3.5, za, zb, padre, false)
		_caja(-4.7, 4.7, ty, ty + 3.5, za, zb, padre, false)
		_caja(6.3, LARGO_TREN, ty, ty + 3.5, za, zb, padre, false)
		for px: float in [-5.5, 5.5]:
			_tren_bloques.append(_caja(px - 0.8, px + 0.8, ty, ty + 2.4, za, zb, padre, false))
		for a: Vector2 in [Vector2(-9.4, -6.5), Vector2(-4.5, 4.5), Vector2(6.5, 9.4)]:            # asientos
			_caja(a.x, a.y, ty, ty + 0.55, sg * 1.0, sg * 1.5, padre, false)
	for sx: float in [-1.0, 1.0]:
		_caja(sx * LARGO_TREN, sx * (LARGO_TREN + 0.3), ty, ty + 3.5, -1.7, 1.7, padre, false)


# ============================================================
#  Interfaz
# ============================================================

func _monta_interfaz() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 30
	get_tree().root.add_child(_capa)
	_aviso = Label.new()
	_aviso.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_aviso.offset_top = -170.0
	_aviso.offset_bottom = -120.0
	_aviso.offset_left = -300.0
	_aviso.offset_right = 300.0
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.add_theme_font_size_override("font_size", 26)
	_aviso.add_theme_color_override("font_color", Color(0.85, 1.0, 1.0))
	_aviso.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_aviso.add_theme_constant_override("outline_size", 8)
	_capa.add_child(_aviso)
	_fundido = ColorRect.new()
	_fundido.color = Color(0, 0, 0, 0)
	_fundido.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fundido.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capa.add_child(_fundido)


func _pinta_menu() -> void:
	if is_instance_valid(_menu):
		_menu.queue_free()
	_menu = PanelContainer.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_menu.custom_minimum_size = Vector2(440.0, 0.0)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	_menu.add_child(caja)
	var t := Label.new()
	t.text = "🚇  Subte — ¿a dónde vamos?"
	t.add_theme_font_size_override("font_size", 24)
	caja.add_child(t)
	var sub := Label.new()
	sub.text = tr("Estás en: %s") % str(ESTACIONES[_tren_est]["nombre"])
	sub.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	caja.add_child(sub)
	var n := 1
	for id in ORDEN:
		if id == _tren_est:
			continue
		var e: Dictionary = ESTACIONES[id]
		var b := Button.new()
		b.text = tr("[%d]  %s   —   %s") % [n, e["nombre"], e["detalle"]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_elige.bind(id))
		caja.add_child(b)
		n += 1
	var c := Button.new()
	c.text = "[Esc]  Quedarme"
	c.pressed.connect(_cierra_menu)
	caja.add_child(c)
	_capa.add_child(_menu)


func _abre_menu() -> void:
	_pinta_menu()
	_estado = "menu"
	if _piloto != null:
		_piloto.usar_mando = true
		_piloto.mando = Vector2.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _cierra_menu() -> void:
	if is_instance_valid(_menu):
		_menu.queue_free()
	_menu = null
	if _estado == "menu":
		_estado = "anden"
	if _piloto != null:
		_piloto.usar_mando = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey and evento.pressed and not evento.echo):
		return
	match _estado:
		"menu":
			var destinos: Array = []
			for id in ORDEN:
				if id != _tren_est:
					destinos.append(id)
			if evento.keycode == KEY_ESCAPE:
				_cierra_menu()
				get_viewport().set_input_as_handled()
			elif evento.keycode >= KEY_1 and evento.keycode < KEY_1 + destinos.size():
				_elige(destinos[evento.keycode - KEY_1])
				get_viewport().set_input_as_handled()
		"libre", "anden":
			if evento.keycode == KEY_E:
				interactua()
				get_viewport().set_input_as_handled()


# ============================================================
#  Estado y bucle
# ============================================================

func _process(delta: float) -> void:
	if _fisica == null:
		return
	if _pendiente and is_inside_tree():
		_pendiente = false
		_hornea()
	_piloto = _busca_piloto()
	_ajusta_reloj(delta)
	_puertas(delta)
	_mueve_tren(delta)
	_sonidos(delta)
	_fundido.color.a = move_toward(_fundido.color.a, _fund_obj, delta * 2.5)
	if _piloto == null:
		_aviso.text = ""
		return
	_t_estado += delta
	var p := to_local(_piloto.global_position)
	_red_de_seguridad(p)
	match _estado:
		"libre", "anden":
			_aviso.text = _msg if _msg_t > 0.0 else _texto_aviso(p)
			_autopuertas(p)
		"descenso" when has_meta("cantina"):
			var baja := str(get_meta("cantina")) == "baja"
			_aviso.text = "Bajando a la cantina…   nivel -3" if baja else "Subiendo a la galería…"
			if _t_estado >= T_ASCENSOR_CANTINA - 0.5:
				_fund_obj = 1.0
			if _t_estado >= T_ASCENSOR_CANTINA:
				_llega_cantina()
		"descenso":
			var sube := has_meta("sube")
			_aviso.text = tr("%s…   %d m") % ["Subiendo" if sube else "Descendiendo", int(absf(Y_ANDEN) * HANGAR.ESCALA * (1.0 - clampf(_t_estado / T_DESCENSO, 0.0, 1.0) if sube else clampf(_t_estado / T_DESCENSO, 0.0, 1.0)))]
			if _t_estado >= T_DESCENSO - 0.5:
				_fund_obj = 1.0
			if _t_estado >= T_DESCENSO:
				if sube:
					_termina_subida()
				else:
					_llega_abajo()
		"menu":
			_aviso.text = ""
		"viaje":
			_aviso.text = _texto_viaje()


func _busca_piloto() -> CharacterBody3D:
	var modo := get_node_or_null("/root/Main/ModoAPie")
	if modo != null and modo.has_method("a_pie") and modo.a_pie():
		return modo.piloto
	return null


# Por si el piloto se cuela por las vias mas alla de una estacion -el
# tunel entre estaciones es solo el paseo visual del tren, sin colision
# de verdad- y se queda cayendo: aqui abajo no hay nada que lo pare hasta
# el terreno del planeta, cientos de unidades mas abajo. Igual que la red
# de seguridad de ModoAPie con la bahia: si cae por debajo del foso de
# las vias, o se aleja en x mas alla de toda estacion, vuelve de pie al
# anden mas cercano.
const FONDO_VIAS := Y_ANDEN - 1.7
const MARGEN_ESTACION := 13.6

func _red_de_seguridad(p: Vector3) -> void:
	if _piloto == null or is_instance_valid(_piloto.ancla):
		return
	# Arriba, en la bahia del hangar, no: de las caidas alli se ocupa ModoAPie. Antes esta red miraba solo
	# la x -la de la estacion Hangar cubre la mitad este de la bahia- y al caminar por la mitad oeste
	# mandaba al piloto al anden del subte.
	if p.y > Y_ANDEN * 0.5:
		return
	var dentro_de_alguna := false
	var mas_cerca := ""
	var mejor_dist := INF
	for id in ORDEN:
		var ex: float = float(ESTACIONES[id]["x"])
		if absf(p.x - ex) < MARGEN_ESTACION:
			dentro_de_alguna = true
		var d := absf(p.x - ex)
		if d < mejor_dist:
			mejor_dist = d
			mas_cerca = id
	# Tambien a salvo mientras esta en el tren, viajando por el tunel.
	var en_tren := absf(p.x - _tren.position.x) < LARGO_TREN + 1.0 and absf(p.z) < 2.0
	# Y en la galeria y sus locales, que salen mas alla del ancho de la estacion.
	var gx: float = ESTACIONES["comercial"]["x"]
	var en_galeria := absf(p.x - gx) < 26.6 + TIENDAS.FONDO_MAX and p.z > 8.0 and p.z < 37.6 + TIENDAS.FONDO_MAX \
		and p.y > Y_ANDEN - 2.0
	if en_galeria:
		return
	# Y en la cantina (bajo la galeria) y en su ascensor.
	if en_cantina(p) or (absf(p.x - CANT_BAJO.x) < 2.0 and p.z > CANT_BAJO.z - 3.0 and p.z < CANT_BAJO.z and absf(p.y - Y_CANTINA) < 4.0):
		return
	if p.y > FONDO_VIAS - 2.0 and (dentro_de_alguna or en_tren):
		return
	var e: Dictionary = ESTACIONES[mas_cerca]
	var ex: float = float(e["x"])
	var dest := to_global(Vector3(ex, Y_ANDEN + 0.05, 4.0))
	var mira := (to_global(Vector3(ex + 1.0, Y_ANDEN, 4.0)) - dest).normalized()
	_piloto.aparece(dest, _hg.global_transform.basis.y.normalized(), mira)
	_mensaje("⚠ Fuera de las vías: de vuelta al andén")


# ¿En que zona esta el piloto? Coordenadas del modelo.
func zona(p: Vector3) -> String:
	var o := ALTO_ORIGEN
	var b := BAJO_ORIGEN
	if p.y > Y_ANDEN * 0.5:
		if absf(p.x - TERMINAL.x) < 2.2 and absf(p.z - TERMINAL.z) < 2.4:
			return "terminal"
		if p.x > o.x - 2.5 and p.x < o.x - 0.1 and absf(p.z - o.z) < 1.7:
			return "alcoba_alto"
		if p.x > o.x - 6.5 and p.x < o.x - 2.4 and absf(p.z - o.z) < 3.4:
			return "puerta_alto"
		return "bahia"
	if p.z > b.z - 2.5 and p.z < b.z and absf(p.x - b.x) < 1.7 and p.y < Y_ANDEN + 6.0:
		return "alcoba_bajo"
	if p.z > b.z - 6.0 and p.z < b.z - 2.4 and absf(p.x - b.x) < 3.4 and p.y < Y_ANDEN + 6.0:
		return "puerta_bajo"
	# Los ascensores de la cantina (el de la galeria y el de la propia cantina) y la sala.
	for k in ["cant_alto", "cant_bajo"]:
		var c: Vector3 = CANT_ALTO if k == "cant_alto" else CANT_BAJO
		if absf(p.y - c.y) > 6.0:
			continue
		if p.z > c.z - 2.5 and p.z < c.z and absf(p.x - c.x) < 1.7:
			return "alcoba_" + k
		if p.z > c.z - 6.0 and p.z < c.z - 2.4 and absf(p.x - c.x) < 2.6:
			return "puerta_" + k
	if en_cantina(p):
		return "cantina"
	if absf(p.x - _tren.position.x) < LARGO_TREN - 0.4 and absf(p.z) < 1.45 and p.y < Y_ANDEN + 4.0:
		return "tren"
	return "anden"


## Si `p` (coordenadas del modelo) esta dentro de la cantina de las carreras.
func en_cantina(p: Vector3) -> bool:
	return p.y > Y_CANTINA - 1.0 and p.y < Y_CANTINA + 7.0 and absf(p.x - GX_GALERIA) < 14.5 and p.z > 9.5 and p.z < 34.5


## Si el piloto de este cliente esta en la sala de la cantina (para la ayuda F12).
func piloto_en_cantina() -> bool:
	return _fisica != null and _piloto != null and en_cantina(to_local(_piloto.global_position))


## Para la radio de ambiente (Radio.gd): "ascensor", "hangar" o "subte".
## Vacio si no hay piloto a pie por aqui.
func lugar_piloto() -> String:
	if _fisica == null or _piloto == null:
		return ""
	if _estado == "descenso":
		return "ascensor"
	match zona(to_local(_piloto.global_position)):
		"alcoba_alto", "alcoba_bajo":
			return "ascensor"
		"bahia", "terminal", "puerta_alto":
			return "hangar"
	return "subte"


func _texto_aviso(p: Vector3) -> String:
	match zona(p):
		"terminal":
			# Con la nave ya pedida, el terminal no tiene nada mas que ofrecer: se dice que hacer con ella.
			var en_curso := _texto_nave()
			return en_curso if en_curso != "" else "E — Pedir mi nave"
		"bahia":
			# La nave pedida sube a la plataforma, o ya espera: con que tecla se aborda.
			return _texto_nave()
		"alcoba_alto":
			return "E — Bajar al subte" if _asc["alto"]["n"] > 0.95 else ""
		"alcoba_bajo":
			return "E — Subir al hangar" if _asc["bajo"]["n"] > 0.95 else ""
		"alcoba_cant_alto":
			return "E — Bajar a la cantina" if _asc["cant_alto"]["n"] > 0.95 else ""
		"alcoba_cant_bajo":
			return "E — Subir a la galería" if _asc["cant_bajo"]["n"] > 0.95 else ""
		"puerta_cant_alto":
			return "Cantina · nivel -3   —   carreras en directo y apuestas"
		"cantina", "puerta_cant_bajo":
			return _cantina.aviso(p) if is_instance_valid(_cantina) else ""
		"tren":
			if _tren_est == "" or _tren_puertas < 0.9:
				return ""
			if not _viaje.is_empty():
				# Parado con la salida ya decidida (lo pidio alguien desde otra estacion).
				var falta := int(ceilf((float(_viaje["t0"]) - _ahora_ms()) / 1000.0))
				return tr("Sale hacia %s en %d s") % [str(ESTACIONES[str(_viaje["a"])]["nombre"]), maxi(falta, 0)]
			return "E — Elegir destino"
		"anden":
			if is_instance_valid(_tiendas):
				var t: String = _tiendas.aviso()
				if t != "":
					return t
			if _estacion_en(p) == "":
				return ""
			var e := _estacion_en(p)
			var d := ""
			if e == "comercial" and p.z > 9.0:
				d = "Galería comercial"
			if _viene_a(e):
				return tr("%s   —   el tren viene hacia aquí") % str(ESTACIONES[e]["nombre"])
			if _se_puede_llamar(e):
				return tr("%s   —   E: llamar al tren") % str(ESTACIONES[e]["nombre"])
			return str(ESTACIONES[e]["nombre"]) + (("   ·   " + d) if d != "" else "")
	return ""


func _texto_nave() -> String:
	var modo := get_node_or_null("/root/Main/ModoAPie")
	return modo.texto_estado() if modo != null and modo.has_method("texto_estado") else ""


func _estacion_en(p: Vector3) -> String:
	if p.y > Y_ANDEN * 0.5:
		return ""
	for id in ORDEN:
		if absf(p.x - float(ESTACIONES[id]["x"])) < 14.0 and absf(p.z) < 10.0:
			return id
	# la galeria cuenta como parte de la estacion comercial
	var gx: float = ESTACIONES["comercial"]["x"]
	if absf(p.x - gx) < 27.0 and p.z > 9.0 and p.z < 38.0:
		return "comercial"
	return ""


func _autopuertas(p: Vector3) -> void:
	var z := zona(p)
	# El ascensor de arriba se abre al acercarse (o si estas dentro) y se cierra al alejarse.
	_asc["alto"]["obj"] = 1.0 if (z == "puerta_alto" or z == "alcoba_alto") else 0.0
	_asc["bajo"]["obj"] = 1.0 if (z == "puerta_bajo" or z == "alcoba_bajo") else 0.0
	_asc["cant_alto"]["obj"] = 1.0 if (z == "puerta_cant_alto" or z == "alcoba_cant_alto") else 0.0
	_asc["cant_bajo"]["obj"] = 1.0 if (z == "puerta_cant_bajo" or z == "alcoba_cant_bajo") else 0.0
	# El tren tiene las puertas abiertas mientras esta parado en una estacion.
	if _viaje.is_empty():
		_tren_obj = 1.0


# E: la accion segun donde estes.
func interactua() -> void:
	if _piloto == null:
		return
	var p := to_local(_piloto.global_position)
	match zona(p):
		"terminal":
			var red := _red()
			if red != null and red.has_method("send_hangar_pedir") and _en_linea():
				red.send_hangar_pedir()
				_mensaje("Pidiendo tu nave...")
			else:
				_mensaje("Sin conexión con el hangar")
		"alcoba_alto":
			if _asc["alto"]["n"] > 0.95:
				_empieza_descenso()
		"alcoba_bajo":
			if _asc["bajo"]["n"] > 0.95:
				_sube_al_hangar()
		"alcoba_cant_alto":
			if _asc["cant_alto"]["n"] > 0.95:
				_ascensor_cantina(true)
		"alcoba_cant_bajo":
			if _asc["cant_bajo"]["n"] > 0.95:
				_ascensor_cantina(false)
		"cantina", "puerta_cant_bajo":
			if is_instance_valid(_cantina):
				_cantina.interactua(p)
		"tren":
			if _tren_puertas > 0.9 and _viaje.is_empty():
				_abre_menu()
			elif not _viaje.is_empty():
				_mensaje(tr("Este tren ya tiene destino: %s") % str(ESTACIONES[str(_viaje["a"])]["nombre"]))
		"anden":
			if is_instance_valid(_tiendas) and _tiendas.interactua():
				return
			var e := _estacion_en(p)
			if e != "" and _se_puede_llamar(e):
				_llama_tren(e)


# ---- ascensor ----

func _empieza_descenso() -> void:
	_asc["alto"]["obj"] = 0.0
	_estado = "descenso"
	_t_estado = 0.0
	_ancla_piloto(self, to_local(_piloto.global_position))


func _llega_abajo() -> void:
	# Aparece en la alcoba de abajo, de cara a la puerta, con la puerta ya abierta.
	var b := BAJO_ORIGEN
	_libera_piloto()
	var dest := to_global(Vector3(b.x, b.y + 0.05, b.z - 1.2))
	var mira := (to_global(Vector3(b.x, b.y, b.z - 6.0)) - dest).normalized()
	_piloto.aparece(dest, _hg.global_transform.basis.y.normalized(), mira)
	_asc["bajo"]["n"] = 1.0
	_asc["bajo"]["obj"] = 1.0
	_estado = "anden"
	_t_estado = 0.0
	_fund_obj = 0.0
	if _en_linea():
		# El tren es UNO para toda la ciudad (server/metro.js): puede estar en la galeria, donde lo dejo
		# otro jugador. Antes aqui se plantaba en el Hangar por las buenas -solo en ESTA pantalla-, y el
		# menu ofrecia destinos que el servidor rechazaba ("ya esta alli"): el subte no llevaba a ningun
		# sitio. Se pregunta donde esta de verdad y, si no esta aqui, se le llama.
		_autollamar = true
		_red().send_metro_estado()
		return
	# Sin servidor (los bancos): el tren espera en el Hangar.
	_pon_tren(float(ESTACIONES["hangar"]["x"]))
	_tren_est = "hangar"
	_tren_puertas = 1.0
	_tren_obj = 1.0


# ---- ascensor de la cantina ----

func _ascensor_cantina(baja: bool) -> void:
	_asc["cant_alto" if baja else "cant_bajo"]["obj"] = 0.0
	_estado = "descenso"
	_t_estado = 0.0
	_ancla_piloto(self, to_local(_piloto.global_position))
	set_meta("cantina", "baja" if baja else "sube")


func _llega_cantina() -> void:
	var baja := str(get_meta("cantina", "baja")) == "baja"
	remove_meta("cantina")
	var c := CANT_BAJO if baja else CANT_ALTO
	var clave := "cant_bajo" if baja else "cant_alto"
	_libera_piloto()
	var dest := to_global(Vector3(c.x, c.y + 0.05, c.z - 1.2))
	var mira := (to_global(Vector3(c.x, c.y, c.z - 6.0)) - dest).normalized()
	_piloto.aparece(dest, _hg.global_transform.basis.y.normalized(), mira)
	_asc[clave]["n"] = 1.0
	_asc[clave]["obj"] = 1.0
	_estado = "anden"
	_t_estado = 0.0
	_fund_obj = 0.0


func _sube_al_hangar() -> void:
	_asc["bajo"]["obj"] = 0.0
	_estado = "descenso"
	_t_estado = 0.0
	_ancla_piloto(self, to_local(_piloto.global_position))
	set_meta("sube", true)


# ---- tren ----
#
# El tren es UNO por ciudad y compartido: el servidor guarda de donde a donde va y cuando arranca (metro.js)
# y cada cliente calcula el movimiento como funcion del tiempo, asi que todos lo ven en el mismo sitio. Sin
# servidor (los bancos) se hace lo mismo con el reloj local.

func _red() -> Node:
	return get_node_or_null("/root/NetworkManager")


func _en_linea() -> bool:
	var red := _red()
	return red != null and _ciudad_id != "" and red.has_method("en_linea") and red.en_linea()


func _ahora_ms() -> float:
	if not _reloj_listo:
		_ajusta_reloj(0.0)
	return Time.get_ticks_usec() / 1000.0 + _reloj_base


func _ahora_servidor_ms() -> float:
	var red := _red()
	var desfase: float = float(red.get("reloj_servidor_ms")) if red != null and red.get("reloj_servidor_ms") != null else 0.0
	return Time.get_unix_time_from_system() * 1000.0 + desfase


# Una vez por fotograma: el reloj propio persigue al del servidor a un 5 % de velocidad como mucho
# (sin tirones); solo si se va mas de un segundo (reconexion, primer dato) salta de golpe.
func _ajusta_reloj(delta: float) -> void:
	var objetivo := _ahora_servidor_ms() - Time.get_ticks_usec() / 1000.0
	var error := objetivo - _reloj_base
	if not _reloj_listo or absf(error) > 1000.0:
		_reloj_base = objetivo
		_reloj_listo = true
	else:
		_reloj_base += clampf(error, -delta * 50.0, delta * 50.0)


func _conecta_red() -> void:
	var red := _red()
	if red == null or not red.has_signal("metro_tren"):
		return
	red.metro_tren.connect(_al_tren)
	red.metro_estado.connect(_al_estado)
	red.metro_result.connect(_al_resultado)
	if red.has_signal("hangar_result"):
		red.hangar_result.connect(_al_hangar)
	if _en_linea():
		red.send_metro_estado()


func _desconecta_red() -> void:
	var red := _red()
	if red == null or not red.has_signal("metro_tren"):
		return
	if red.metro_tren.is_connected(_al_tren):
		red.metro_tren.disconnect(_al_tren)
		red.metro_estado.disconnect(_al_estado)
		red.metro_result.disconnect(_al_resultado)
		if red.has_signal("hangar_result") and red.hangar_result.is_connected(_al_hangar):
			red.hangar_result.disconnect(_al_hangar)


func _llama_tren(dest: String) -> void:
	# El tren viene de donde este, sin pasajero.
	_pide_tren(dest, false)


func _elige(dest: String) -> void:
	if not ESTACIONES.has(dest) or dest == _tren_est:
		return
	if is_instance_valid(_menu):
		_menu.queue_free()
	_menu = null
	if _piloto != null:
		_piloto.usar_mando = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_pide_tren(dest, true)


func _pide_tren(dest: String, con_piloto: bool) -> void:
	_pasajero_pendiente = con_piloto
	_t_pendiente = 3.0
	if _en_linea():
		_red().send_metro_tren(dest)
		return
	# Sin servidor: el mismo calculo con el reloj de aqui.
	var x0: float = _tren.position.x
	var x1: float = ESTACIONES[dest]["x"]
	_inicia_viaje({"de": _tren_est, "a": dest, "t0": _ahora_ms() + ESPERA_PUERTAS * 1000.0,
		"dur": clampf(absf(x1 - x0) / VEL_MEDIA, 4.0, 90.0)})


# El servidor avisa de que el tren sale (para todos, tambien para quien lo pidio).
func _al_tren(d: Dictionary) -> void:
	if str(d.get("ciudadId", "")) != _ciudad_id:
		return
	# Apuntado detras del viaje en curso: sale cuando este acabe (y tras la parada).
	if bool(d.get("encolado", false)) and not _viaje.is_empty():
		_viaje_sig = d.duplicate()
		if _t_pendiente > 0.0:
			_pasajero_pendiente = false
			_t_pendiente = 0.0
			_mensaje(tr("El tren vendrá en cuanto llegue a %s") % str(ESTACIONES[str(_viaje["a"])]["nombre"]))
		return
	_viaje_sig = {}
	_inicia_viaje(d)


# ¿Viene el tren hacia la estacion `e` (en marcha o apuntado)?
func _viene_a(e: String) -> bool:
	if not _viaje.is_empty() and str(_viaje["a"]) == e:
		return true
	return not _viaje_sig.is_empty() and str(_viaje_sig.get("a", "")) == e


# ¿Tiene sentido llamarlo desde `e`? Parado en otra estacion, o en marcha sin nada apuntado detras.
func _se_puede_llamar(e: String) -> bool:
	if _viene_a(e):
		return false
	if _viaje.is_empty():
		return _tren_est != e
	return _viaje_sig.is_empty()


func _al_estado(d: Dictionary) -> void:
	if str(d.get("ciudadId", "")) != _ciudad_id:
		return
	# Yendo dentro, el mismo viaje que ya se lleva: solo se pone al dia lo apuntado. Rehacerlo soltaba el
	# ancla del pasajero y lo dejaba "viajando" para siempre al llegar.
	var v_d = d.get("viaje")
	if not _viaje.is_empty() and bool(_viaje["ancla"]) and v_d is Dictionary 			and str(v_d.get("a", "")) == str(_viaje["a"]) and absf(float(v_d.get("t0", 0.0)) - float(_viaje["t0"])) < 1.0:
		_viaje_sig = (d["sig"] as Dictionary).duplicate() if d.get("sig") is Dictionary else {}
		return
	_tren_est = str(d.get("est", "hangar"))
	if not ESTACIONES.has(_tren_est):
		_tren_est = "hangar"
	_pon_tren(float(ESTACIONES[_tren_est]["x"]))
	_viaje = {}
	_viaje_sig = {}
	_tren_obj = 1.0
	_tren_puertas = 1.0
	if d.get("sig") is Dictionary:
		_viaje_sig = (d["sig"] as Dictionary).duplicate()
	if d.get("viaje") is Dictionary:
		_inicia_viaje(d["viaje"])
		# Ya en marcha: se pone donde va ahora mismo, no donde salio.
		_mueve_tren(0.0)
	if _autollamar:
		_autollamar = false
		if _se_puede_llamar("hangar"):
			_llama_tren("hangar")
			_mensaje("Llamando al tren…")


func _al_resultado(d: Dictionary) -> void:
	if not _pasajero_pendiente and _t_pendiente <= 0.0:
		return
	if bool(d.get("ok", false)):
		return
	_pasajero_pendiente = false
	_t_pendiente = 0.0
	match str(d.get("motivo", "")):
		"tren_en_marcha":
			_mensaje("El tren está en marcha y ya tiene otra parada pedida")
		"ya_viene":
			_mensaje("El tren ya viene hacia aquí")
		"ya_esta":
			_mensaje("El tren ya está aquí")
		_:
			_mensaje("No se puede usar el subte ahora")


func _al_hangar(d: Dictionary) -> void:
	if bool(d.get("ok", false)):
		_mensaje("Tu nave sube del almacén...")
		return
	match str(d.get("motivo", "")):
		"no_tienes_nave_guardada":
			_mensaje("No tienes ninguna nave guardada aquí")
		"plataforma_ocupada":
			_mensaje("La plataforma está ocupada, espera unos segundos")
		"ya_pedida":
			_mensaje("Tu nave ya está saliendo del almacén")
		_:
			_mensaje("No se puede pedir la nave ahora")


func _mensaje(t: String) -> void:
	_msg = t
	_msg_t = 2.5


func _inicia_viaje(v: Dictionary) -> void:
	var de := str(v.get("de", _tren_est))
	var a := str(v.get("a", ""))
	if not ESTACIONES.has(a):
		return
	_viaje = {"de": de, "a": a, "x0": float(ESTACIONES[de]["x"]), "x1": float(ESTACIONES[a]["x"]),
		"t0": float(v.get("t0", _ahora_ms())), "dur": maxf(0.5, float(v.get("dur", 10.0))), "ancla": false}
	_tren_est = de
	_tren_obj = 0.0
	# Quien lo pidio va de pasajero desde ya (mira como se cierran las puertas).
	if _pasajero_pendiente and _piloto != null:
		_sube_pasajero()
	_pasajero_pendiente = false
	_t_pendiente = 0.0


func _sube_pasajero() -> void:
	if _viaje.is_empty() or bool(_viaje["ancla"]) or _piloto == null:
		return
	_viaje["ancla"] = true
	_estado = "viaje"
	_t_estado = 0.0
	_ancla_piloto(_tren, _tren.to_local(_piloto.global_position))


func _mueve_tren(delta: float) -> void:
	if _t_pendiente > 0.0:
		_t_pendiente -= delta
		if _t_pendiente <= 0.0 and _pasajero_pendiente:
			_pasajero_pendiente = false
			_mensaje("Sin respuesta del servidor")
	if _msg_t > 0.0:
		_msg_t -= delta
	if _viaje.is_empty():
		return
	var t := (_ahora_ms() - float(_viaje["t0"])) / 1000.0
	if t < -ESPERA_PUERTAS:
		# Parado en la estacion antes de un viaje apuntado: puertas abiertas, para subir y bajar.
		_tren_obj = 1.0
		return
	if t < 0.0:
		# Cerrando puertas: el tren aun no se mueve.
		_tren_obj = 0.0
		return
	# Cualquiera que este DENTRO cuando arranca se va con el (no solo quien lo pidio).
	if not bool(_viaje["ancla"]) and _piloto != null and zona(to_local(_piloto.global_position)) == "tren":
		_sube_pasajero()
	var k := clampf(t / float(_viaje["dur"]), 0.0, 1.0)
	# smootherstep: arranca y frena suave, y en medio va rapido.
	var e := k * k * k * (k * (k * 6.0 - 15.0) + 10.0)
	_pon_tren(lerpf(float(_viaje["x0"]), float(_viaje["x1"]), e))
	if k >= 1.0:
		_tren_est = str(_viaje["a"])
		var iba_anclado: bool = _viaje["ancla"]
		_viaje = {}
		_tren_obj = 1.0
		if iba_anclado and _estado == "viaje":
			_libera_piloto()
			_estado = "anden"
		# Lo apuntado mientras iba de camino sale ahora (tras la parada: ver el t < -ESPERA_PUERTAS de arriba).
		if not _viaje_sig.is_empty():
			var sig := _viaje_sig
			_viaje_sig = {}
			_inicia_viaje(sig)


func _texto_viaje() -> String:
	if _viaje.is_empty():
		return ""
	if (_ahora_ms() - float(_viaje["t0"])) < 0.0:
		return "Cerrando puertas…"
	var restante := absf(float(_viaje["x1"]) - _tren.position.x)
	return tr("Hacia %s   ·   %d m") % [str(ESTACIONES[str(_viaje["a"])]["nombre"]), int(restante * HANGAR.ESCALA)]


func _puertas(delta: float) -> void:
	for k in _asc:
		var a: Dictionary = _asc[k]
		a["n"] = move_toward(float(a["n"]), float(a["obj"]), delta / T_PUERTA)
		var s := float(a["n"])
		s = s * s * (3.0 - 2.0 * s)
		for h in a["hojas"]:
			var nodo: Node3D = h["nodo"]
			nodo.position.z = float(h["signo"]) * (0.4 + 0.8 * s)
		if is_instance_valid(a.get("bloque")):
			_habilita(a["bloque"], float(a["n"]) < 0.5)
	_tren_puertas = move_toward(_tren_puertas, _tren_obj, delta / T_PUERTA)
	var st := _tren_puertas * _tren_puertas * (3.0 - 2.0 * _tren_puertas)
	for h in _tren_hojas:
		(h["nodo"] as Node3D).position.x = float(h["x0"]) + float(h["signo"]) * 0.8 * st
	for b in _tren_bloques:
		_habilita(b, _tren_puertas < 0.5)


func _habilita(cuerpo: Node, activo: bool) -> void:
	if not is_instance_valid(cuerpo):
		return
	for c in cuerpo.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = not activo


# ---- ancla del piloto ----

func _ancla_piloto(ancla: Node3D, local: Vector3) -> void:
	if _piloto == null:
		return
	# Anclado al tren, su pose viaja en el marco del tren (PilotoAPie._pose_en_tren).
	if ancla == _tren and is_instance_valid(_marco_tren):
		_tren.set_meta("marco_red", _marco_tren)
		_tren.set_meta("subte_ciudad", _ciudad_id)
	_piloto.ancla = ancla
	_piloto.ancla_local = local


func _libera_piloto() -> void:
	var p := _piloto if _piloto != null else _busca_piloto()
	if p != null and is_instance_valid(p):
		p.ancla = null


# Lo que hace falta para subir de nuevo a la bahia: el descenso "inverso" acaba arriba.
func _termina_subida() -> void:
	var o := ALTO_ORIGEN
	_libera_piloto()
	var dest := to_global(Vector3(o.x - 1.2, o.y + 0.05, o.z))
	var mira := (to_global(Vector3(o.x - 8.0, o.y, o.z)) - dest).normalized()
	_piloto.aparece(dest, _hg.global_transform.basis.y.normalized(), mira)
	_asc["alto"]["n"] = 1.0
	_asc["alto"]["obj"] = 1.0
	_estado = "libre"
	_fund_obj = 0.0
	remove_meta("sube")
