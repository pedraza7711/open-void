extends Node

# ============================================================
#  TOMAS DEL DIRECTOR: GRABAR ACTORES Y REPETIRLOS
#
#  Fase 2 del modo director (DirectorModo.gd). El mundo es un multijugador en
#  vivo: la nave de uno se mueve, los demas van y vienen. Para que un plano
#  salga igual en cada ensayo y en el render, se GRABA lo que hacen los
#  actores y, al reproducir, unas COPIAS lo repiten.
#
#  GRABAR: fuera del modo foto, un admin pulsa Ctrl+Mayus+R y juega con
#  normalidad. Se graban su nave, su piloto (si va a pie) y, si se pide, las
#  naves y pilotos de alrededor: posicion, giro, si se ven y la animacion que
#  llevan, 30 veces por segundo, en el marco del planeta. Si la animatica ya
#  tenia tomas, se repiten mientras se graba la nueva: se puede volar al lado
#  de uno mismo (por capas).
#
#  COPIAS: un duplicado de lo que se ve del actor (sin sus scripts, sin
#  colision, sin camaras ni sonido), puesto donde diga la toma. Mientras el
#  director reproduce o se ensaya en el modo foto, los originales se esconden
#  para que no salgan dos veces. Si el actor ya no existe (se desconecto), no
#  hay de donde copiarlo y se avisa.
# ============================================================

const C := preload("res://scripts/AnimaticaCurva.gd")
const NAVE_FX := preload("res://scripts/DirectorNaveFx.gd")

const HZ := 30.0
const RADIO_OTROS := 1500.0

var _main: Node = null
var _foto: Node = null

var _toma: Dictionary = {}       # la que se esta grabando
var _t := 0.0
var _t0_reloj := 0.0             # reloj real (s) al empezar la toma
var _t_ultima := -1.0
var _t_busca := 0.0
var _fuentes := {}               # id -> Node3D que se graba
var _con_otros := false
var _an: Dictionary = {}         # la animatica cuyas tomas se repiten mientras se graba

var _copias := {}                # "k:id" -> Node3D
# En el proceso de rodaje (RodajeRender.gd) "yo" no es este jugador sino el admin, que alli es
# otro piloto: id de actor -> id de su nave en active_ships.
var alias := {}
var _escondidos := {}            # Node3D original -> true
var _aviso_falta := {}

var _capa: CanvasLayer = null
var _rotulo: Label = null


func setup(main: Node, foto: Node) -> void:
	_main = main
	_foto = foto


func _ready() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 60
	add_child(_capa)
	_rotulo = Label.new()
	_rotulo.position = Vector2(20, 16)
	_rotulo.add_theme_font_size_override("font_size", 18)
	_rotulo.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
	_rotulo.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_rotulo.add_theme_constant_override("outline_size", 6)
	_rotulo.visible = false
	_capa.add_child(_rotulo)
	set_process(false)


# ------------------------------------------------------------
#  Anclas y fuentes
# ------------------------------------------------------------

func _planeta(pid: String) -> Node3D:
	if _main != null and "active_ships" in _main and _main.active_ships.has(pid) and is_instance_valid(_main.active_ships[pid]):
		return _main.active_ships[pid] as Node3D
	return null


func marco_ancla(ancla: String):
	if ancla.begins_with("planeta:"):
		var p := _planeta(ancla.substr(8))
		return Transform3D(p.global_basis.orthonormalized(), p.global_position) if p else null
	return Transform3D.IDENTITY


# El nodo vivo de un actor: el original del que se graba y se copia.
func fuente(id: String) -> Node3D:
	if alias.has(id):
		id = str(alias[id])
	elif id == "yo_nave":
		var n = _main.get("local_ship_node") if _main else null
		return n as Node3D if is_instance_valid(n) else null
	if id == "yo_piloto":
		for p in get_tree().get_nodes_in_group("piloto_a_pie"):
			if is_instance_valid(p) and (p as Node).is_inside_tree():
				return p as Node3D
		return null
	if _main != null and "active_ships" in _main and _main.active_ships.has(id) and is_instance_valid(_main.active_ships[id]):
		return _main.active_ships[id] as Node3D
	return null


func _nombre_de(id: String, n: Node3D) -> String:
	if id == "yo_nave":
		return "Mi nave"
	if id == "yo_piloto":
		return "Mi piloto"
	var lbl = n.get("name_label") if n else null
	return (lbl as Label3D).text if lbl is Label3D and (lbl as Label3D).text != "" else id


static func animador(n: Node) -> AnimationPlayer:
	return n.find_child("AnimationPlayer", true, false) as AnimationPlayer if n else null


# ------------------------------------------------------------
#  Grabar
# ------------------------------------------------------------

func grabando() -> bool:
	return not _toma.is_empty()


# Empieza una toma nueva de `an`. Las tomas que ya tenia se repiten mientras tanto.
func empieza(an: Dictionary, con_otros: bool) -> void:
	_an = an
	_con_otros = con_otros
	var yo := fuente("yo_nave")
	if yo == null:
		yo = fuente("yo_piloto")
	var ancla := "espacio"
	if yo != null and _foto != null:
		var p: Node3D = _foto.planeta_cercano(yo.global_position)
		if p != null and "player_id" in p and yo.global_position.distance_to(p.global_position) < 400000.0:
			ancla = "planeta:" + str(p.get("player_id"))
	_toma = {"nombre": "Toma %d" % ((an.get("tomas", []) as Array).size() + 1), "ancla": ancla, "inicio": 0.0, "actores": {}}
	_fuentes.clear()
	_t = 0.0
	_t0_reloj = _reloj_de_la_nave()
	_t_ultima = -1.0
	_t_busca = 0.0
	_busca_fuentes()
	# La primera muestra, en el segundo 0: la toma empieza aqui, no en el primer fotograma.
	_t_ultima = 0.0
	_muestrea()
	_rotulo.visible = true
	set_process(true)


# Termina y devuelve la toma (vacia si no se grabo nada), ya metida en la animatica.
func termina() -> Dictionary:
	var toma := _toma
	_toma = {}
	_rotulo.visible = false
	quita()
	set_process(false)
	for id in (toma.get("actores", {}) as Dictionary).keys():
		if ((toma["actores"][id]["muestras"]) as Array).size() < 2:
			toma["actores"].erase(id)
	if not toma.is_empty() and not (toma["actores"] as Dictionary).is_empty():
		if not _an.has("tomas"):
			_an["tomas"] = []
		(_an["tomas"] as Array).append(toma)
		return toma
	return {}


func _busca_fuentes() -> void:
	for id in ["yo_nave", "yo_piloto"]:
		if not _fuentes.has(id) and fuente(id) != null:
			_fuentes[id] = fuente(id)
	if not _con_otros or _main == null or not ("active_ships" in _main):
		return
	var yo := fuente("yo_piloto")
	if yo == null:
		yo = fuente("yo_nave")
	if yo == null:
		return
	for id in _main.active_ships:
		var n = _main.active_ships[id]
		if _fuentes.has(str(id)) or not is_instance_valid(n) or n == fuente("yo_nave"):
			continue
		if not (str(n.get("entity_type")) in ["ship", "npc"]):
			continue
		if (n as Node3D).global_position.distance_to(yo.global_position) < RADIO_OTROS:
			_fuentes[str(id)] = n


func _muestrea() -> void:
	var m = marco_ancla(str(_toma["ancla"]))
	if m == null:
		return
	var inv := (m as Transform3D).affine_inverse()
	for id in _fuentes:
		var n = _fuentes[id]
		if not is_instance_valid(n):
			continue
		var nodo := n as Node3D
		if not _toma["actores"].has(id):
			_toma["actores"][id] = {"nombre": _nombre_de(id, nodo), "tipo": "piloto" if id == "yo_piloto" else "nave",
				"anims": [], "muestras": []}
		var ac: Dictionary = _toma["actores"][id]
		var ap := animador(nodo)
		var ai := -1
		var apos := 0.0
		if ap != null and ap.current_animation != "":
			var nombre := str(ap.current_animation)
			ai = (ac["anims"] as Array).find(nombre)
			if ai < 0:
				(ac["anims"] as Array).append(nombre)
				ai = (ac["anims"] as Array).size() - 1
			apos = ap.current_animation_position
		# La raiz de una nave solo gira con el rumbo; el cabeceo y el alabeo van en su VisualPivot.
		var vp = null
		var piv = nodo.get("visual_pivot")
		if piv is Node3D and is_instance_valid(piv):
			vp = (nodo.global_basis.orthonormalized().inverse() * (piv as Node3D).global_basis.orthonormalized()).get_rotation_quaternion()
		(ac["muestras"] as Array).append(C.muestra(_t, inv * nodo.global_transform, nodo.is_visible_in_tree(), ai, apos, vp))


# El instante de lo que se ve de mi nave, en el reloj REAL: la prediccion del vuelo avanza
# con el reloj real, no con el delta del motor (que Godot suaviza). Con el delta, a 25 fps
# cada muestra caia unos ms antes o despues de donde estaba la nave y la copia iba a
# tirones (16 % de vaiven en la velocidad). Sin prediccion (posado, a pie), el reloj ahora.
func _reloj_de_la_nave() -> float:
	var yo := fuente("yo_nave")
	var pred = yo.get("prediccion") if yo != null else null
	if pred != null and bool(pred.get("activa")) and float(pred.get("_ultimo_reloj")) > 0.0:
		return float(pred.get("_ultimo_reloj"))
	return Time.get_ticks_usec() / 1e6


func _process(delta: float) -> void:
	if not grabando():
		return
	_t = maxf(_t, _reloj_de_la_nave() - _t0_reloj)
	_t_busca -= delta
	if _t_busca <= 0.0:
		_t_busca = 0.5
		_busca_fuentes()
	if _t - _t_ultima >= 1.0 / HZ - 1e-4:
		_t_ultima = _t
		_muestrea()
	# Las tomas de antes, repitiendose alrededor (sin esconder a nadie: el que graba se ve).
	pon(_an, _t, false)
	_rotulo.text = "● GRABANDO %s · %.1f s · %d actores   (Ctrl+Mayús+R para parar)" % [str(_toma["nombre"]), _t, (_toma["actores"] as Dictionary).size()]


# ------------------------------------------------------------
#  Copias
# ------------------------------------------------------------

# Pone todas las copias de las tomas de `an` en el instante t de la animatica. Con
# `esconde`, los originales se ocultan (no deben salir dos veces en el plano).
func pon(an: Dictionary, t: float, esconde: bool = true) -> void:
	var tomas: Array = an.get("tomas", [])
	var vivas := {}
	for k in range(tomas.size()):
		var toma: Dictionary = tomas[k]
		var m = marco_ancla(str(toma.get("ancla", "espacio")))
		if m == null:
			continue
		var tl := t - float(toma.get("inicio", 0.0))
		for id in toma["actores"]:
			var clave := "%d:%s" % [k, id]
			var ac: Dictionary = toma["actores"][id]
			var pose := C.pose_actor(ac, tl)
			var copia := copia_de(k, str(id), toma)
			if copia == null:
				continue
			vivas[clave] = true
			# El original de un actor de una toma no debe salir: la toma manda, aunque a esta
			# hora el actor todavia no hubiera aparecido.
			if esconde:
				var orig := fuente(str(ac.get("fuente", id)))
				if orig != null and orig.visible and not _escondidos.has(orig):
					_escondidos[orig] = true
					orig.visible = false
			if pose.is_empty():
				copia.visible = false
				continue
			copia.visible = bool(pose["visible"])
			copia.global_transform = (m as Transform3D) * (pose["xf"] as Transform3D)
			pon_actitud(copia, pose, m as Transform3D, str(toma.get("ancla", "")).begins_with("planeta:"))
			var ap := animador(copia)
			if ap != null and str(pose["anim"]) != "" and ap.has_animation(str(pose["anim"])):
				if ap.current_animation != str(pose["anim"]):
					ap.current_animation = str(pose["anim"])
				var largo := ap.get_animation(str(pose["anim"])).length
				ap.seek(fposmod(float(pose["anim_pos"]), maxf(largo, 0.001)), true)
	# Copias de tomas que ya no estan (borradas).
	for clave in _copias.keys():
		if not vivas.has(clave):
			if is_instance_valid(_copias[clave]):
				_copias[clave].queue_free()
			_copias.erase(clave)


# El cabeceo y el alabeo de la copia de una nave, que van en su VisualPivot. Sin esto la
# copia se queda con la actitud que tuviera el original al copiarse: en el render, la
# nave del admin tal como este alli, y salia de morro.
# Las tomas de antes del 25/10 no la grabaron: la nave va nivelada con la vertical del
# planeta y con el rumbo de la raiz.
static func pon_actitud(copia: Node3D, pose: Dictionary, marco: Transform3D, en_planeta: bool) -> void:
	var piv := copia.get_node_or_null("VisualPivot") as Node3D
	if piv == null:
		return
	if pose.has("vp"):
		piv.basis = pose["vp"]
		return
	if not en_planeta:
		return
	var arriba := copia.global_position - marco.origin
	if arriba.length_squared() < 1.0:
		return
	arriba = arriba.normalized()
	var morro := copia.global_basis.z
	morro = morro - arriba * morro.dot(arriba)
	if morro.length_squared() < 0.000001:
		return
	morro = morro.normalized()
	piv.global_transform = Transform3D(Basis(arriba.cross(morro).normalized(), arriba, morro), piv.global_position)


# La copia de un actor de la toma k (se crea la primera vez), o null si no hay original.
func copia_de(k: int, id: String, toma: Dictionary = {}) -> Node3D:
	var clave := "%d:%s" % [k, id]
	if _copias.has(clave) and is_instance_valid(_copias[clave]):
		return _copias[clave]
	# "fuente": de que nave se copia (varios actores pueden salir de la misma: tres cazas piratas
	# copiados de uno); si no, el propio id.
	var src := id
	if not toma.is_empty():
		src = str((toma.get("actores", {}) as Dictionary).get(id, {}).get("fuente", id))
	var orig := fuente(src)
	if orig == null:
		if not _aviso_falta.has(clave) and _foto:
			_aviso_falta[clave] = true
			var nombre := str(toma.get("actores", {}).get(id, {}).get("nombre", id)) if not toma.is_empty() else id
			_foto.avisa("No está %s para copiarlo: no sale en la toma" % nombre, 4.0)
		return null
	var c := clona(orig)
	(_main if _main else get_tree().current_scene).add_child(c)
	_copias[clave] = c
	# Una nave: lo que deja a su paso (agua, polvo, vortices), como la de otro jugador.
	if "is_in_atmosphere" in orig:
		var fx := NAVE_FX.new()
		fx.configura(c)
		# la copia va desactivada (PROCESS_MODE_DISABLED): esto tiene que correr
		fx.process_mode = Node.PROCESS_MODE_ALWAYS
		c.add_child(fx)
	return c


# Lo que se ve de un nodo, sin nada que haga cosas: sin scripts, colision, camaras,
# sonido ni interfaz. Las animaciones se quedan, quietas (las mueve pon()).
static func clona(orig: Node3D) -> Node3D:
	# Sin banderas: ni scripts, ni señales, ni grupos, ni volver a instanciar su escena (que
	# le devolveria el script y arrancaria como una nave de verdad).
	var c := orig.duplicate(0) as Node3D
	c.name = "Copia_" + str(orig.name)
	c.process_mode = Node.PROCESS_MODE_DISABLED
	_limpia(c)
	c.visible = true
	return c


static func _limpia(n: Node) -> void:
	for h in n.get_children():
		if h is Camera3D or h is AudioStreamPlayer3D or h is AudioStreamPlayer or h is CanvasLayer or h is Control \
				or h is Label3D or h is RemoteTransform3D:
			n.remove_child(h)
			h.free()
			continue
		if h is CollisionObject3D:
			(h as CollisionObject3D).collision_layer = 0
			(h as CollisionObject3D).collision_mask = 0
		if h is CollisionShape3D:
			(h as CollisionShape3D).disabled = true
		if h is AnimationPlayer:
			(h as AnimationPlayer).callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_limpia(h)
	if n is CollisionObject3D:
		(n as CollisionObject3D).collision_layer = 0
		(n as CollisionObject3D).collision_mask = 0


# Quita todas las copias y devuelve los originales.
func quita() -> void:
	for clave in _copias:
		if is_instance_valid(_copias[clave]):
			_copias[clave].queue_free()
	_copias.clear()
	for o in _escondidos:
		if is_instance_valid(o):
			(o as Node3D).visible = true
	_escondidos.clear()
	_aviso_falta.clear()


# Lo que dura la toma mas larga (contando su inicio).
static func fin_de_tomas(an: Dictionary) -> float:
	var fin := 0.0
	for toma in an.get("tomas", []):
		fin = maxf(fin, float(toma.get("inicio", 0.0)) + C.duracion_toma(toma))
	return fin
