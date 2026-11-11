extends Node

# ============================================================
#  LOS VIAJEROS EN LA NAVE (fase 2): cuerpos sentados en sus plazas
#
#  Sienta un ViajeroSentado por cada viajero a bordo, en la plaza que le
#  dio el servidor (`plaza`, "<pieza>:<n>", de s_viajeros.asientos), y le
#  pasa lo que necesita para estar vivo: su confort, las G de la nave en
#  los ejes de su asiento y los eventos (quejas, aplausos, golpes).
#
#  DONDE: las plazas vienen en coordenadas del INTERIOR (origen en el
#  umbral de la rampa, +x al morro, +z a estribor; deco_nave.js). Ese
#  marco existe en dos sitios:
#    - dentro de la nave, a pie: la copia que se ve del interior, donde
#      DecoNave cuelga los muebles (DecoNave.raiz()); los asientos ya los
#      pinta DecoNave;
#    - fuera, o a los mandos: el casco de la nave (su visual_pivot) con
#      NaveInterior.marco_en_nave; aqui se pintan tambien los asientos
#      (DecoNave no existe), para la camara del pasaje (pagina PASAJE de la
#      cabina) y para quien mire por la rampa.
#  Los cuerpos no cuelgan de ninguno de los dos: van en un nodo propio
#  (_cont) que lleva pegado un RemoteTransform3D puesto en el marco que toque.
#  Asi no hay desfase con la nave en vuelo, al pasar de uno a otro no se
#  rehace nada, y si DecoNave borra su copia al salir solo se va el remoto.
#
#  DE QUIEN: los de mi nave (NetworkManager.viajeros_activos) o, si voy de
#  pasajero en la de otro, los de la suya (s_viajeros_cabina).
#
#  LAS VOCES: lo que dicen (quejas, sustos, aplausos, la charla a pie) esta
#  grabado con F5 en cuatro voces (server/viajeros_voces/genera.js); cada
#  viajero habla con una de su cuerpo. Dentro de la nave suena desde su
#  asiento; a los mandos, por el intercomunicador (bus "Intercom", con
#  filtro de radio) y sin pisar a la IA de a bordo ni a la torre.
# ============================================================

const VIAJERO := preload("res://scripts/ViajeroSentado.gd")
const NAVE_INTERIOR := preload("res://scripts/NaveInterior.gd")

# Lo que dura s_viajeros_cabina sin renovarse (llega cada 3 s).
const CABINA_CADUCA_MS := 9000
# Mas lejos de esto (camara a nave) no se ven: van dentro de un casco opaco.
const LEJOS := 60.0
# Suavizado de las G cuando se deducen de la posicion (nave ajena).
const G_SUAVE := 4.0
# ANDAR (fase 3, docs/pasajeros_fase3.md): el recorrido en el marco del interior (+x al morro, +z a
# estribor, el umbral en el origen). La rampa de la Laborer baja hasta el suelo a 6,1 m del umbral y
# su pie esta a 7,7 (NaveInterior.INTEGRADOS: pie_rampa); el suelo de fuera, 1,3 m bajo el umbral.
# La fila se forma detras del pie, en la linea de la rampa.
const Y_FUERA := -1.30
const PIE_X := -7.7
const CONTACTO_X := -6.1
const SUELO_DENTRO := 0.08
const GIRO_S := 0.4
var _dt := 0.016

var _cont: Node3D = null              # el marco del interior
var _remoto: RemoteTransform3D = null # lo lleva a donde este el marco
var _padre_marco: Node3D = null
var _asientos: Node3D = null          # los asientos pintados aqui (fuera de DecoNave)
var _cuerpos := {}                    # aspecto -> ViajeroSentado
var _piezas := {}                     # id de pieza -> nodo del asiento
var _nave: Node3D = null
var _t := 0.0
var _g := Vector3.ZERO                # en el marco del interior
var _pos_antes := Vector3.INF
var _vel_antes := Vector3.INF
var _vel_suave := Vector3.ZERO
var _escenas := {}
# LA CAMARA DEL PASAJE (pagina PASAJE de la cabina): en el techo, mirando a
# los viajeros. Solo pinta mientras alguien la pide (MFDLienzo, cada
# fotograma que la dibuja), y entonces a cada fotograma: a 10 imagenes por
# segundo, contra las 30 de la pantalla, se veia a tirones. Para que no
# cueste de mas, como mucho a 640 x 400.
const CAMARA_MAX := Vector2i(640, 400)
var _vp: SubViewport = null
var _cam: Camera3D = null
# La camara va pegada al marco del pasaje (como los cuerpos): colocada a
# mano cada fotograma iba uno por detras de la nave y en vuelo temblaba.
var _cam_remoto: RemoteTransform3D = null
var _pedida_ms := -100000
var activa := false

const VOCES_DIR := "res://assets/sonido/viajeros/"
# Lo que espera una frase a que se calle la IA o la torre antes de perderse.
const VOZ_CADUCA := 4.0
var _voces := {}                      # "voz|texto" -> archivo
var _dir := VOCES_DIR                 # la carpeta de las voces del idioma elegido
var _voces_de := {"Masculino": [], "Femenino": []}
var _voz_pendiente := {}              # {cuerpo, texto, hasta}
var _sonando: Node = null
var _intercom: AudioStreamPlayer = null


func _ready() -> void:
	name = "ViajerosCabina"
	add_to_group("viajeros_cabina")
	_cont = Node3D.new()
	_cont.name = "Pasaje"
	_asientos = Node3D.new()
	_asientos.name = "AsientosPasaje"
	_cont.add_child(_asientos)
	_cont.visible = false
	add_child(_cont)
	NetworkManager.viajeros_evento.connect(_al_evento)
	_vp = SubViewport.new()
	_vp.name = "CamaraPasaje"
	_vp.size = Vector2i(640, 400)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.fov = 78.0
	_cam.near = 0.05
	_cam.far = 60.0
	_vp.add_child(_cam)
	_cam_remoto = RemoteTransform3D.new()
	_cam_remoto.name = "CamaraPasajeAqui"
	_cont.add_child(_cam_remoto)
	_cam_remoto.remote_path = _cam_remoto.get_path_to(_cam)
	_carga_voces()
	Idioma.cambiado.connect(_carga_voces)
	_intercom = AudioStreamPlayer.new()
	_intercom.name = "Intercom"
	_intercom.bus = _bus_intercom()
	_intercom.volume_db = -3.0
	add_child(_intercom)


func _carga_voces(_codigo := "") -> void:
	# En otro idioma, sus voces (server/viajeros_voces/genera.js con IDIOMA=en): los
	# textos llegan ya traducidos (Idioma.traduce_mensaje) y se buscan en su indice.
	_dir = VOCES_DIR
	if Idioma.actual != Idioma.BASE and FileAccess.file_exists(VOCES_DIR + Idioma.actual + "/indice.json"):
		_dir = VOCES_DIR + Idioma.actual + "/"
	_voces.clear()
	var f := FileAccess.open(_dir + "indice.json", FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary):
		return
	for cuerpo in ["Masculino", "Femenino"]:
		_voces_de[cuerpo] = (d.get("voces", {}) as Dictionary).get(cuerpo, [])
	for x in d.get("frases", []):
		_voces[str(x.get("voz", "")) + "|" + str(x.get("texto", ""))] = str(x.get("archivo", ""))


# Un bus de radio para el intercomunicador: sin graves ni agudos.
static func _bus_intercom() -> String:
	var idx := AudioServer.get_bus_index("Intercom")
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Intercom")
		AudioServer.set_bus_send(idx, "Master")
		var alto := AudioEffectHighPassFilter.new()
		alto.cutoff_hz = 420.0
		var bajo := AudioEffectLowPassFilter.new()
		bajo.cutoff_hz = 3600.0
		var sucio := AudioEffectDistortion.new()
		sucio.mode = AudioEffectDistortion.MODE_CLIP
		sucio.drive = 0.12
		sucio.post_gain = -3.0
		AudioServer.add_bus_effect(idx, alto)
		AudioServer.add_bus_effect(idx, bajo)
		AudioServer.add_bus_effect(idx, sucio)
	return "Intercom"


## La voz de un viajero: una de las de su cuerpo, por su semilla.
func voz_de(cuerpo: Node3D) -> String:
	var cu := str(cuerpo.avatar.cuerpo) if cuerpo.avatar != null and str(cuerpo.avatar.cuerpo) != "" else "Masculino"
	var l: Array = _voces_de.get(cu, [])
	if l.is_empty():
		return ""
	# Con su propia semilla: la del aspecto ya decide el cuerpo y saldrian atados.
	# (Los bits bajos del hash de un texto salen casi siempre impares: se usan los de arriba.)
	return str(l[((hash(cuerpo.aspecto + "/voz") >> 8) & 0xffff) % l.size()])


## Que diga `texto` con su voz, si esta grabado. Devuelve el archivo o "".
func di(cuerpo: Node3D, texto: String) -> String:
	var archivo: String = _voces.get(voz_de(cuerpo) + "|" + texto, "")
	if archivo == "" or not ResourceLoader.exists(_dir + archivo):
		return ""
	_voz_pendiente = {"cuerpo": cuerpo, "archivo": archivo, "hasta": _t + VOZ_CADUCA}
	return archivo


func _hablando() -> bool:
	if is_instance_valid(_sonando) and _sonando.playing:
		return true
	return _intercom.playing


# Suelta la frase pendiente cuando se puede: dentro, en 3D desde su asiento;
# a los mandos, por el intercomunicador cuando callen la IA y la torre.
func _voz(delta: float) -> void:
	if _voz_pendiente.is_empty():
		return
	if _t > float(_voz_pendiente["hasta"]) or not is_instance_valid(_voz_pendiente["cuerpo"]):
		_voz_pendiente = {}
		return
	if _hablando():
		return
	var cuerpo: Node3D = _voz_pendiente["cuerpo"]
	var stream := load(_dir + str(_voz_pendiente["archivo"])) as AudioStream
	if stream == null:
		_voz_pendiente = {}
		return
	var dentro: bool = marco_padre() != null and _nave != null and marco_padre() != _nave.get("visual_pivot")
	if dentro:
		var p := AudioStreamPlayer3D.new()
		p.stream = stream
		p.unit_size = 3.0
		p.position = Vector3(0.0, 0.65, 0.0)
		cuerpo.add_child(p)
		p.finished.connect(p.queue_free)
		p.play()
		_sonando = p
	else:
		var ia := get_tree().get_first_node_in_group("ia_nave")
		var torre := get_tree().get_first_node_in_group("torre")
		if (ia != null and ia.diciendo() != "") or (torre != null and torre.habla()):
			return
		_intercom.stream = stream
		_intercom.play()
	_voz_pendiente = {}


## La pide la pagina PASAJE cada vez que se dibuja (con el tamaño en que la pinta).
func pide_camara(tam: Vector2) -> void:
	_pedida_ms = Time.get_ticks_msec()
	var k := minf(1.0, minf(CAMARA_MAX.x / maxf(tam.x, 1.0), CAMARA_MAX.y / maxf(tam.y, 1.0)))
	var quiero := Vector2i(clampi(int(tam.x * k), 160, CAMARA_MAX.x), clampi(int(tam.y * k), 100, CAMARA_MAX.y))
	if _vp.size != quiero:
		_vp.size = quiero


func textura_camara() -> Texture2D:
	return _vp.get_texture() if _vp != null else null


## Donde sale cada viajero en la imagen (0..1) con su nombre y confort.
func etiquetas_camara() -> Array:
	var out: Array = []
	if not activa or _cam == null or not _cam.is_inside_tree():
		return out
	var tam := Vector2(_vp.size)
	for c in _cuerpos.values():
		var cabeza: Vector3 = c.global_transform * Vector3(0.0, 0.85, 0.0)
		if _cam.is_position_behind(cabeza):
			continue
		out.append({"p": _cam.unproject_position(cabeza) / tam, "nombre": c.nombre, "confort": c.confort})
	return out


# En el techo, del lado de proa del grupo y sobre el pasillo, mirando a todos.
func _mueve_camara(delta: float) -> void:
	activa = Time.get_ticks_msec() - _pedida_ms < 600 and not _cuerpos.is_empty() and _cont.is_inside_tree()
	if not activa:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var centro := Vector3.ZERO
	for c in _cuerpos.values():
		centro += (c as Node3D).position
	centro /= float(_cuerpos.size())
	# Sobre el pasillo (z 0), algo a proa del grupo y a media altura del techo.
	var ojo := Vector3(centro.x + 1.7, 2.35, centro.z * 0.25)
	var mira := centro + Vector3(0.0, 0.55, 0.0)
	_cam_remoto.transform = Transform3D(Basis.IDENTITY, ojo).looking_at(mira, Vector3.UP)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## Los viajeros sentados ahora (para la pagina PASAJE y [E] a pie).
func cuerpos() -> Array:
	return _cuerpos.values()


## El marco del interior (o null si no hay nadie a bordo).
func marco() -> Node3D:
	return _cont if _nave != null else null


## Donde va el marco ahora: el casco de la nave o la copia de DecoNave.
func marco_padre() -> Node3D:
	return _padre_marco if is_instance_valid(_padre_marco) and is_instance_valid(_remoto) else null


## El viajero al que apunta un rayo (o, d) a menos de `alcance` m: su
## aspecto, o "". Para HangarInterior (apuntar y [E] a pie).
func viajero_en_rayo(o: Vector3, d: Vector3, alcance: float) -> String:
	var mejor := ""
	var mejor_t := alcance
	for asp in _cuerpos:
		var c: Node3D = _cuerpos[asp]
		if not c.is_visible_in_tree():
			continue
		# Del pecho a la cabeza: un tubo de 0,3 m de radio.
		for alto in [0.25, 0.5]:
			var p: Vector3 = c.global_transform * Vector3(0.0, alto, 0.0)
			var t := (p - o).dot(d)
			if t < 0.0 or t > mejor_t:
				continue
			if (o + d * t).distance_to(p) < 0.3:
				mejor = asp
				mejor_t = t
	return mejor


func nombre_de(asp: String) -> String:
	var v := _datos_de(asp)
	return str(v.get("nombre", "viajero"))


func _datos_de(asp: String) -> Dictionary:
	var f := _fuente()
	for c in f.get("activos", []):
		for v in c.get("viajeros", []):
			if str(v.get("aspecto", "")) == asp:
				return v
	return {}


## Hablar con un viajero: dice quien es, que quiere y como lo lleva.
func habla(asp: String) -> void:
	var v := _datos_de(asp)
	if v.is_empty():
		return
	var cuerpo = _cuerpos.get(asp)
	if cuerpo != null:
		cuerpo.se_queja()   # levanta la cabeza: te mira
	var texto := str(v.get("charla", ""))
	if texto == "":
		texto = "Hola."
	var info := tr("%s, %s · %s · confort %d") % [str(v.get("tipoNombre", v.get("tipo", ""))), str(v.get("deseo", "")).to_lower(),
		tr("va a ") + str(v.get("destinoNombre", "")), int(v.get("confort", 100))]
	if cuerpo != null:
		di(cuerpo, texto)
	NetworkManager.viajeros_evento.emit({"tipo": "charla", "nombre": str(v.get("nombre", "")), "viajeroTipo": str(v.get("tipo", "")),
		"texto": texto, "info": info, "aspecto": asp})


func _main() -> Node:
	return get_node_or_null("/root/Main")


# Lo que hay que sentar: [{datos del viajero, plaza}], la nave y sus asientos.
func _fuente() -> Dictionary:
	var main := _main()
	if main == null:
		return {}
	var activos: Array = NetworkManager.viajeros_activos
	if _hay_a_bordo(activos):
		return {"nave": main.get("local_ship_node"), "activos": activos,
			"asientos": NetworkManager.viajeros_asientos, "piezas": NetworkManager.viajeros_piezas,
			"id": NetworkManager.local_player_id}
	var cab: Dictionary = NetworkManager.viajeros_cabina
	if not cab.is_empty() and Time.get_ticks_msec() - int(cab.get("t", 0)) < CABINA_CADUCA_MS:
		var naves: Dictionary = main.get("active_ships") if main.get("active_ships") else {}
		var host = naves.get(str(cab.get("shipId", "")))
		if host != null and is_instance_valid(host) and _hay_a_bordo(cab.get("activos", [])):
			return {"nave": host, "activos": cab.get("activos", []), "asientos": cab.get("asientos", []),
				"piezas": cab.get("piezas", []), "id": str(cab.get("shipId", ""))}
	return {}


static func _hay_a_bordo(activos: Array) -> bool:
	for c in activos:
		for v in c.get("viajeros", []):
			if str(v.get("estado", "")) in ["a_bordo", "embarcando", "desembarcando"] and str(v.get("plaza", "")) != "":
				return true
	return false


func _process(delta: float) -> void:
	_t += delta
	_dt = delta
	var f := _fuente()
	if f.is_empty() or f.get("nave") == null or not is_instance_valid(f["nave"]):
		_vacia()
		return
	var nave: Node3D = f["nave"]
	_nave = nave
	if not _coloca_marco(nave, str(f.get("id", ""))):
		_cont.visible = false
		return
	_sincroniza(f)
	_mide_g(nave, delta)
	_mueve_camara(delta)
	_voz(delta)
	# Visibles solo de cerca (dentro, por la rampa o con la camara del pasaje).
	var cam := get_viewport().get_camera_3d()
	var cerca := cam != null and cam.global_position.distance_to(_cont.global_position) < LEJOS
	if activa:
		cerca = true
	_cont.visible = cerca


func _vacia() -> void:
	for k in _cuerpos.keys():
		(_cuerpos[k] as Node).queue_free()
	_cuerpos.clear()
	for k in _piezas.keys():
		(_piezas[k] as Node).queue_free()
	_piezas.clear()
	if is_instance_valid(_remoto):
		_remoto.queue_free()
	_remoto = null
	_padre_marco = null
	_cont.visible = false
	_nave = null


# Dentro de la nave, en la copia de DecoNave; si no, en el casco. Devuelve
# si hay donde ponerlos.
func _coloca_marco(nave: Node3D, id: String) -> bool:
	var padre: Node3D = null
	var en_deco := false
	for d in get_tree().get_nodes_in_group("deco_nave"):
		if str(d.get("ship_id")) == id and d.has_method("raiz") and d.raiz() != null:
			padre = d.raiz()
			en_deco = true
	var t := Transform3D.IDENTITY
	if padre == null:
		padre = nave.get("visual_pivot") as Node3D
		var clase := str(nave.get("ship_model")) if nave.get("ship_model") != null else "scout"
		t = NAVE_INTERIOR.marco_en_nave(clase)
	if padre == null:
		return false
	if not is_instance_valid(_remoto) or _padre_marco != padre:
		if is_instance_valid(_remoto):
			_remoto.queue_free()
		_remoto = RemoteTransform3D.new()
		_remoto.name = "MarcoViajeros"
		padre.add_child(_remoto)
		_remoto.remote_path = _remoto.get_path_to(_cont)
		_padre_marco = padre
		_cont.global_transform = padre.global_transform * t
	_remoto.transform = t
	# Dentro, los asientos son los de DecoNave.
	_asientos.visible = not en_deco
	return true


func _sincroniza(f: Dictionary) -> void:
	var plazas := {}
	for p in f.get("asientos", []):
		plazas[str(p.get("id", ""))] = p
	var cat: Dictionary = NetworkManager.deco_catalogo if NetworkManager.get("deco_catalogo") != null else {}
	# Los asientos (solo se ven fuera de DecoNave).
	var vistas := {}
	for o in f.get("piezas", []):
		var id := str(o.get("id", ""))
		vistas[id] = true
		var n: Node3D = _piezas.get(id)
		if n == null or not is_instance_valid(n) or str(n.get_meta("tipo", "")) != str(o.get("tipo", "")):
			if n != null and is_instance_valid(n):
				n.queue_free()
			n = _modelo(cat.get(str(o.get("tipo", "")), {}))
			n.set_meta("tipo", str(o.get("tipo", "")))
			_asientos.add_child(n)
			_piezas[id] = n
		n.transform = Transform3D(Basis(Vector3.UP, float(o.get("giro", 0.0))),
			Vector3(float(o.get("x", 0.0)), float(o.get("y", 0.0)), float(o.get("z", 0.0))))
	for id in _piezas.keys():
		if not vistas.has(id):
			(_piezas[id] as Node).queue_free()
			_piezas.erase(id)
	# Los viajeros.
	var vivos := {}
	for c in f.get("activos", []):
		for v in c.get("viajeros", []):
			var estado := str(v.get("estado", ""))
			if not estado in ["a_bordo", "embarcando", "desembarcando"]:
				continue
			var p: Dictionary = plazas.get(str(v.get("plaza", "")), {})
			var asp := str(v.get("aspecto", ""))
			if p.is_empty() or asp == "":
				continue
			vivos[asp] = true
			var cuerpo = _cuerpos.get(asp)
			if cuerpo == null or not is_instance_valid(cuerpo):
				cuerpo = VIAJERO.new()
				_cont.add_child(cuerpo)
				cuerpo.monta(asp, str(v.get("tipo", "")), str(v.get("nombre", "")))
				_cuerpos[asp] = cuerpo
			_sienta(cuerpo, p, cat)
			cuerpo.confort = float(v.get("confort", 100))
			# Subiendo o bajando andando (fase 3): lo coloca el reloj del servidor
			if estado != "a_bordo" and v.get("anda") is Dictionary:
				_anda(cuerpo, v["anda"], _dt, str(c.get("origen", "")))
			else:
				cuerpo.pon_modo("sentado")
				cuerpo.levanta = 0.0
			# En la ventanilla (fase 4): se gira hacia ese lado del casco (babor = -X de la nave)
			var w = c.get("ventanilla")
			var lado_w := str(w.get("lado", "")) if w is Dictionary and bool(v.get("ventanilla", false)) else ""
			# (en el marco del interior +z es estribor: babor, -z)
			cuerpo.ventana = Vector3.ZERO if lado_w == "" else (Vector3.BACK if lado_w == "estribor" else Vector3.FORWARD)
			cuerpo.set_meta("contrato", str(c.get("id", "")))
	for asp in _cuerpos.keys():
		if not vivos.has(asp):
			(_cuerpos[asp] as Node).queue_free()
			_cuerpos.erase(asp)


# ------------------------------------------------------------
#  ANDAR (fase 3): la fila, la rampa, la bodega y el asiento
# ------------------------------------------------------------

## El recorrido entero de un viajero (de la fila al hueco de delante de su asiento), en el marco
## del interior, con la altura de los pies: la fila, el pie de la rampa, la rampa y el camino del
## servidor (camino_nave.js).
static func ruta_andando(an: Dictionary) -> PackedVector3Array:
	var r := PackedVector3Array()
	r.append(Vector3(PIE_X - float(an.get("fuera", 6.0)), Y_FUERA, 0.0))
	r.append(Vector3(PIE_X, Y_FUERA, 0.0))
	r.append(Vector3(CONTACTO_X, Y_FUERA, 0.0))
	r.append(Vector3(0.0, SUELO_DENTRO, 0.0))
	for q in an.get("camino", []):
		r.append(Vector3(float(q[0]), SUELO_DENTRO, float(q[1])))
	return r


static func largo_de(r: PackedVector3Array) -> float:
	var s := 0.0
	for i in range(1, r.size()):
		s += r[i].distance_to(r[i - 1])
	return s


## El punto a `s` metros de la ruta y la direccion del tramo.
static func sobre_ruta(r: PackedVector3Array, s: float) -> Array:
	for i in range(1, r.size()):
		var l := r[i].distance_to(r[i - 1])
		if s <= l or i == r.size() - 1:
			var f := clampf(s / maxf(l, 1e-4), 0.0, 1.0)
			return [r[i - 1].lerp(r[i], f), (r[i] - r[i - 1]).normalized()]
		s -= l
	return [r[r.size() - 1], Vector3.RIGHT]


# Arrancar y pararse en ACELERA s (sin el paso de golpe, los pies patinan: arbitro_andar_viajeros.gd).
const ACELERA := 0.7

## Lo andado a los `t` s de arrancar un tramo de `L` m a `vel` (con su arranque y su frenada) y la
## velocidad de ese momento: [s, v]. El tramo dura L / vel + ACELERA.
static func andado(t: float, L: float, vel: float) -> Array:
	var T := minf(ACELERA, L / vel)
	var total := L / vel + T
	if t <= 0.0:
		return [0.0, 0.0]
	if t >= total:
		return [L, 0.0]
	if t < T:
		return [vel * t * t / (2.0 * T), vel * t / T]
	if t > total - T:
		var q := total - t
		return [L - vel * q * q / (2.0 * T), vel * q / T]
	return [vel * (t - T * 0.5), vel]


static func _mira(dir: Vector3) -> Basis:
	var h := Vector3(dir.x, 0.0, dir.z)
	if h.length() < 1e-4:
		return Basis()
	return Basis.looking_at(h.normalized(), Vector3.UP)


## Coloca a un viajero que sube o baja segun lo que lleva andando (v.anda del servidor: tiempos en
## ms del reloj del servidor). Subiendo: espera en la fila, anda, se gira de espaldas al asiento y
## se sienta (levanta de 1 a 0). Bajando: se levanta, se gira y anda hasta la fila de fuera.
## En una terminal (an.banco): el sitio libre (ancla `sentado` del pueblo) del que sale el viajero `k`,
## en el marco del interior: [transform de la cadera (frente -Z), alto de la cadera al suelo], o [].
## Los mas cercanos al pie de la rampa, por orden de fila.
func _banco_de(origen: String, k: int, elegido: Array = []) -> Array:
	var pb: Node3D = null
	for n in get_tree().get_nodes_in_group("pueblos_montados"):
		if str(n.get("puesto_id")) == origen and is_instance_valid(n) and n.is_inside_tree():
			pb = n
	if pb == null or not pb.has_method("sitios_libres"):
		return []
	# (en cada fotograma: el pueblo se coloca despues de montarse, y la nave se mueve un poco)
	var a_int := _cont.global_transform.affine_inverse() * pb.global_transform
	var p: Array = elegido
	if p.is_empty():
		var pie := Vector3(PIE_X, Y_FUERA, 0.0)
		var sitios: Array = pb.sitios_libres()
		sitios.sort_custom(func(a, b): return (a_int * Vector3(float(a[0]), float(a[1]), float(a[2]))).distance_to(pie) 			< (a_int * Vector3(float(b[0]), float(b[1]), float(b[2]))).distance_to(pie))
		if sitios.is_empty():
			return []
		p = sitios[k % sitios.size()]
	var piso: float = pb.suelo_en(float(p[0]), float(p[2]))
	var alto := clampf(float(p[1]) - piso, 0.35, 0.75) if not is_nan(piso) else 0.45
	var t := a_int * Transform3D(Basis(Vector3.UP, -float(p[3])), Vector3(float(p[0]), float(p[1]), float(p[2])))
	return [t, alto, p, pb]


## Fuera de la nave, en una terminal: la altura del suelo del pueblo bajo `pos` (marco del interior),
## o pos.y si no se sabe. (La plataforma esta 0,3 m mas alta que la plaza.)
func _suelo_fuera(bc: Array, pos: Vector3) -> float:
	if bc.size() < 4 or not is_instance_valid(bc[3]):
		return pos.y
	var pb: Node3D = bc[3]
	var a_int := _cont.global_transform.affine_inverse() * pb.global_transform
	var l := a_int.affine_inverse() * pos
	var y: float = pb.suelo_en(l.x, l.z)
	if is_nan(y):
		return pos.y
	return (a_int * Vector3(l.x, y, l.z)).y


func _anda(cuerpo: Node3D, an: Dictionary, delta: float, origen: String = "") -> void:
	var asiento: Transform3D = cuerpo.transform     # (_sienta acaba de ponerlo en su plaza)
	# En una terminal sale de un banco: se levanta antes de echar a andar (an.desdeMs ya lo descuenta)
	if bool(an.get("sube", true)) and bool(an.get("banco", false)):
		# (el sitio se elige una vez; donde queda en el marco, en cada fotograma)
		var bc: Array = _banco_de(origen, int(an.get("k", 0)), cuerpo.get_meta("banco_sitio", []))
		if not bc.is_empty():
			cuerpo.set_meta("banco_sitio", bc[2])
		cuerpo.set_meta("banco", bc)
		if not bc.is_empty():
			if _anda_banco(cuerpo, an, delta, bc[0], float(bc[1])):
				return
	var de_pie: Vector3 = asiento * Vector3(0.0, -float(cuerpo.alto), cuerpo.DE_PIE_Z)
	var frente := -asiento.basis.z
	var ahora := Time.get_unix_time_from_system() * 1000.0 + float(NetworkManager.reloj_servidor_ms)
	var t := (ahora - float(an.get("desdeMs", ahora))) / 1000.0
	var vel := Ajustes.f("viajeros_andar_vel", 1.0)
	var ruta := ruta_andando(an)
	var L := largo_de(ruta)
	# Saliendo de un banco: el recorrido empieza delante del banco, y el paso se ajusta para llegar a la
	# hora del servidor (que conto `an.fuera` de fuera)
	var bc2: Array = cuerpo.get_meta("banco", []) if bool(an.get("banco", false)) and bool(an.get("sube", true)) else []
	if not bc2.is_empty():
		var pie_b: Vector3 = (bc2[0] as Transform3D) * Vector3(0.0, -float(bc2[1]), cuerpo.DE_PIE_Z)
		var r2 := PackedVector3Array([pie_b])
		r2.append_array(ruta.slice(1))
		vel *= clampf(largo_de(r2) / maxf(1.0, L), 0.6, 1.8)
		ruta = r2
		L = largo_de(ruta)
	var dura := L / vel + minf(ACELERA, L / vel)
	if bool(an.get("sube", true)):
		if t < dura:
			var sv: Array = andado(t, L, vel)
			var pd: Array = sobre_ruta(ruta, sv[0])
			# por fuera, en una terminal, pisando la plaza (y no a la altura de la plataforma)
			if not bc2.is_empty() and (pd[0] as Vector3).x < CONTACTO_X - 0.05:
				pd[0] = Vector3(pd[0].x, _suelo_fuera(bc2, pd[0]), pd[0].z)
			cuerpo.pon_modo("andando")
			cuerpo.levanta = 1.0
			var b := _mira(pd[1] if t > 0.0 else Vector3.RIGHT)
			# (el giro, suave desde el del fotograma anterior: _sienta acaba de pisar el transform)
			var antes: Basis = cuerpo.get_meta("b_anda", b)
			b = antes.slerp(b, 1.0 - exp(-8.0 * delta)) if t > 0.0 else b
			cuerpo.set_meta("b_anda", b)
			cuerpo.transform = Transform3D(b, pd[0])
			cuerpo.anda(Vector3(0, 0, -float(sv[1])), delta)
			return
		var tt := t - dura
		var sentarse := Ajustes.f("viajeros_sentarse_s", 1.4)
		if tt < GIRO_S:
			# de pie delante del asiento, girandose hasta darle la espalda
			var ultimo: Vector3 = sobre_ruta(ruta, L)[1]
			cuerpo.pon_modo("andando")
			cuerpo.transform = Transform3D(_mira(ultimo).slerp(_mira(frente), smoothstep(0.0, 1.0, tt / GIRO_S)), de_pie)
			cuerpo.anda(Vector3.ZERO, delta)
			return
		cuerpo.pon_modo("sentado")
		cuerpo.transform = asiento
		cuerpo.levanta = 1.0 - smoothstep(0.0, 1.0, (tt - GIRO_S) / maxf(0.1, sentarse - GIRO_S))
		return
	# Bajando
	var lev := Ajustes.f("viajeros_levantarse_s", 2.0)
	var vuelta := PackedVector3Array()
	for i in range(ruta.size() - 1, -1, -1):
		vuelta.append(ruta[i])
	if t < lev - GIRO_S:
		cuerpo.pon_modo("sentado")
		cuerpo.transform = asiento
		cuerpo.levanta = smoothstep(0.0, 1.0, t / maxf(0.1, lev - GIRO_S))
		return
	if t < lev:
		cuerpo.pon_modo("andando")
		var bg := _mira(frente).slerp(_mira(sobre_ruta(vuelta, 0.0)[1]), smoothstep(0.0, 1.0, (t - (lev - GIRO_S)) / GIRO_S))
		cuerpo.set_meta("b_anda", bg)
		cuerpo.transform = Transform3D(bg, de_pie)
		cuerpo.anda(Vector3.ZERO, delta)
		return
	var sv2: Array = andado(t - lev, L, vel)
	var pd2: Array = sobre_ruta(vuelta, sv2[0])
	cuerpo.pon_modo("andando")
	var antes2: Basis = cuerpo.get_meta("b_anda", _mira(pd2[1]))
	var b2 := antes2.slerp(_mira(pd2[1]), 1.0 - exp(-8.0 * delta))
	cuerpo.set_meta("b_anda", b2)
	cuerpo.transform = Transform3D(b2, pd2[0])
	cuerpo.anda(Vector3(0, 0, -float(sv2[1])), delta)


## Antes de echar a andar desde un banco (t < 0): sentado en el, levantandose y girandose hacia la
## rampa. Devuelve true si ya lo ha colocado (si no, a andar).
func _anda_banco(cuerpo: Node3D, an: Dictionary, delta: float, banco: Transform3D, alto: float) -> bool:
	var ahora := Time.get_unix_time_from_system() * 1000.0 + float(NetworkManager.reloj_servidor_ms)
	var t := (ahora - float(an.get("desdeMs", ahora))) / 1000.0
	if t >= 0.0:
		return false
	var lev := Ajustes.f("viajeros_levantarse_s", 2.0)
	var de_pie: Vector3 = banco * Vector3(0.0, -alto, cuerpo.DE_PIE_Z)
	if t < -GIRO_S:
		cuerpo.pon_modo("sentado")
		cuerpo.transform = banco
		cuerpo.alto = alto
		cuerpo.mano_izq = Vector3.INF
		cuerpo.mano_der = Vector3.INF
		cuerpo.levanta = smoothstep(0.0, 1.0, (t + lev) / maxf(0.1, lev - GIRO_S))
		return true
	# de pie delante del banco, girandose hacia la rampa
	var hacia := Vector3(PIE_X - float(an.get("fuera", 6.0)), Y_FUERA, 0.0) - de_pie
	var b := _mira(-banco.basis.z).slerp(_mira(hacia), smoothstep(0.0, 1.0, (t + GIRO_S) / GIRO_S))
	cuerpo.set_meta("b_anda", b)
	cuerpo.pon_modo("andando")
	cuerpo.transform = Transform3D(b, de_pie)
	cuerpo.anda(Vector3.ZERO, delta)
	return true


# En su plaza, mirando al frente del asiento, con los reposabrazos a mano.
func _sienta(cuerpo: Node3D, p: Dictionary, cat: Dictionary) -> void:
	var giro := float(p.get("giro", 0.0))
	var b := Basis(Vector3.UP, giro)
	var cadera := Vector3(float(p.get("x", 0.0)), float(p.get("y", 0.0)), float(p.get("z", 0.0)))
	cuerpo.transform = Transform3D(b, cadera)
	# Las alturas de la plaza son de la pieza, y la pieza esta en el suelo.
	var pieza_y := 0.08
	var e: Dictionary = {}
	for o in NetworkManager.viajeros_piezas + (NetworkManager.viajeros_cabina.get("piezas", []) as Array):
		if str(o.get("id", "")) == str(p.get("pieza", "")):
			pieza_y = float(o.get("y", 0.08))
			e = cat.get(str(o.get("tipo", "")), {})
	cuerpo.alto = cadera.y - pieza_y
	var n := int(str(p.get("id", "")).get_slice(":", 1))
	var manos: Array = e.get("manos", [])
	var plazas: Array = e.get("plazas", [])
	if n < manos.size() and n < plazas.size():
		var q: Array = plazas[n]
		var base := Vector3(float(q[0]), float(q[1]), float(q[2]))
		var mi: Array = manos[n][0]
		var md: Array = manos[n][1]
		cuerpo.mano_izq = Vector3(float(mi[0]), float(mi[1]), float(mi[2])) - base
		cuerpo.mano_der = Vector3(float(md[0]), float(md[1]), float(md[2])) - base
	else:
		cuerpo.mano_izq = Vector3.INF
		cuerpo.mano_der = Vector3.INF


func _modelo(e: Dictionary) -> Node3D:
	var ruta := str(e.get("modelo", ""))
	if ruta != "" and not _escenas.has(ruta):
		_escenas[ruta] = load(ruta) if ResourceLoader.exists(ruta) else null
	var esc: PackedScene = _escenas.get(ruta)
	if esc != null:
		return esc.instantiate() as Node3D
	return Node3D.new()


# Las G de la nave (lo que siente el que va dentro, sin la gravedad), en el
# marco del interior: las del IFCS si es la mia; si no, de su movimiento.
func _mide_g(nave: Node3D, delta: float) -> void:
	var g := Vector3.ZERO
	var ifcs = nave.get("ifcs_estado")
	var pred = nave.get("prediccion")
	var t: Dictionary = {}
	if pred != null and pred.get("activa") and not (pred.t as Dictionary).is_empty():
		t = pred.t
	elif ifcs is Dictionary:
		t = ifcs
	if not t.is_empty() and t.has("gAde"):
		# +x al morro, +z a estribor (la derecha del piloto).
		g = Vector3(float(t.get("gAde", 0.0)), float(t.get("gVer", 1.0)) - 1.0, float(t.get("gLat", 0.0)))
	elif delta > 0.0:
		var pos := nave.global_position
		if _pos_antes != Vector3.INF:
			var v := (pos - _pos_antes) / delta
			if _vel_antes != Vector3.INF:
				var a := (v - _vel_antes) / delta
				var m := _cont.global_transform.basis.inverse()
				_vel_suave = _vel_suave.lerp(m * a / 9.81, 1.0 - exp(-G_SUAVE * delta))
				g = _vel_suave.limit_length(3.0)
			_vel_antes = v
		_pos_antes = pos
	_g = _g.lerp(g, 1.0 - exp(-10.0 * delta))
	for cuerpo in _cuerpos.values():
		# En los ejes del asiento: lo que tira hacia su derecha y hacia atras.
		cuerpo.g = cuerpo.transform.basis.inverse() * _g


func _al_evento(e: Dictionary) -> void:
	var tipo := str(e.get("tipo", ""))
	var contrato := str(e.get("contrato", ""))
	var habla: Node3D = null
	for cuerpo in _cuerpos.values():
		var suyo := str(cuerpo.get_meta("contrato", "")) == contrato
		var el_mismo: bool = suyo and cuerpo.aspecto == "%s:%d" % [contrato, int(e.get("v", -1))]
		match tipo:
			"aplauso":
				if suyo:
					cuerpo.aplaude()
					habla = cuerpo if habla == null else habla
			"aterrizaje_duro":
				cuerpo.sacude(1.5)
				if suyo and habla == null:
					habla = cuerpo
			"curvatura", "salto":
				cuerpo.sacude(0.8 if tipo == "curvatura" else 1.2)
				if el_mismo:
					habla = cuerpo
			"maravilla":
				# Lo dice el turista (el evento no dice quien).
				if suyo and cuerpo.tipo == "turista":
					habla = cuerpo
			"queja", "lento", "desvio_no", "urgencia_tarde", "ventanilla_miedo":
				if el_mismo:
					cuerpo.se_queja()
					habla = cuerpo
			# Lo que pasa en ruta (fase 4): lo dice quien lo pide (las frases con un pueblo dentro no estan grabadas)
			"desvio", "ventanilla", "ventanilla_vuelven", "ventanilla_fin", "rumor":
				if el_mismo:
					habla = cuerpo
	var texto := str(e.get("texto", ""))
	# La urgencia aceptada: contesta otro del pasaje
	if tipo == "desvio_si" and e.get("otro") is Dictionary:
		var o: Dictionary = e["otro"]
		texto = str(o.get("texto", ""))
		for cuerpo in _cuerpos.values():
			if cuerpo.aspecto == "%s:%d" % [contrato, int(o.get("v", -1))]:
				habla = cuerpo
	if habla != null and texto != "":
		di(habla, texto)
