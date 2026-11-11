extends Node

# ============================================================
#  A PIE JUNTO A UNA BASE DEL DESIERTO: EL ARMA, LOS GUARDIAS Y EL HUD
#
#  Lo monta HangarInterior en cada desembarco sobre un planeta. Casi siempre
#  esta dormido: se despierta cuando el servidor dice que el piloto ha
#  entrado en la zona de una base (s_base_zona, a menos de 1,5 km; ver
#  server/juego/bases.js) y entonces:
#
#    - cuelga el ArmaMano (con su FPS) de la camara del PilotFPSController de
#      superficie, en la capa visual NORMAL (no la de las estaciones), con la
#      base como marco: lo que se le dice al servidor va en coordenadas de la
#      base (el holder de BaseDesierto, que es justo ese marco);
#    - monta los guardias de fuera (GuardiasBase) en el holder de la base;
#    - pone un HUD de combate: vida, municion, avisos, la alarma y "has caido".
#
#  Clic izquierdo dispara, boton derecho apunta (con el rifle de precision, la
#  mira), R recarga, Q botiquin, 1/2/3/4 o la rueda cambian de arma y E
#  recoge una mochila del suelo. En el speeder o dentro de la nave, el arma
#  se guarda. Al salir de la zona se desmonta todo.
# ============================================================

const ARMA := preload("res://scripts/ArmaMano.gd")
const GUARDIAS := preload("res://scripts/GuardiasBase.gd")
const INDICADOR := preload("res://scripts/fps/IndicadorDano.gd")
const ALCANCE_BOLSA := 2.8
# Hasta donde de la compuerta del heroe se ofrece entrar (el servidor acepta 6).
const ALCANCE_COMPUERTA := 4.5

var hangar: Node = null           # HangarInterior
## El modo director (escenario "guardias"): sin piloto ni arma propia, solo lo que se ve de la base
## (guardias, sus tiros, la alarma, el rojo al recibir) con lo que manda el guion.
var sin_piloto := false
var base_id := ""
var nombre_base := ""
var holder: Node3D = null
var guardias: Node3D = null
var arma: Node3D = null
var salud := 100
var caido := false
var alarma := false

var _piloto: CharacterBody3D = null
var _hud: CanvasLayer = null
var _vida: ProgressBar
var _vida_txt: Label
var _municion: Label
var _aviso: Label
var _t_aviso := 0.0
var _pie: Label
var _alarma_txt: Label
var _rojo: ColorRect
var _acierto: Label
var _caida: Label
var _clic_antes := false
var _bolsa_mirada := ""
var _en_compuerta := false
var _pendiente: Dictionary = {}   # lo que llego antes de que la base estuviera montada
var _conexiones: Array = []
var _indicador: CanvasLayer
var _marca_voz: AudioStreamPlayer


func setup(p_hangar: Node) -> void:
	hangar = p_hangar


func _ready() -> void:
	name = "ArmaSuperficie"
	_conexiones = [
		[NetworkManager.base_zona, _al_zona], [NetworkManager.base_estado, _al_estado],
		[NetworkManager.base_cae, _al_cae], [NetworkManager.base_bolsas, _al_bolsas],
		[NetworkManager.base_alarma, _al_alarma], [NetworkManager.mano_estado, _al_estado_mano],
		[NetworkManager.mano_disparo, _al_disparo], [NetworkManager.pie_salud, _al_salud],
		[NetworkManager.pie_muerto, _al_caer], [NetworkManager.estacion_denegada, _al_negar],
		[NetworkManager.base_limpia, _al_limpia], [NetworkManager.npc_grito, _al_grito],
	]
	for par in _conexiones:
		par[0].connect(par[1])


func _exit_tree() -> void:
	for par in _conexiones:
		if par[0].is_connected(par[1]):
			par[0].disconnect(par[1])
	_desmonta()


func activo() -> bool:
	return base_id != ""


# ------------------------------------------------------------
#  Entrar y salir de la zona
# ------------------------------------------------------------

func _al_zona(d: Dictionary) -> void:
	if bool(d.get("dentro", false)):
		base_id = str(d.get("baseId", ""))
		nombre_base = str(d.get("nombre", ""))
		salud = int(d.get("salud", 100))
		caido = false
		_pendiente = d
		_monta_hud()
		_pinta_vida()
		avisa(tr("⚠ Zona de ") + nombre_base + tr(" · arma en la mano"))
		_asegura_montado()
	elif str(d.get("baseId", "")) == base_id:
		if caido:
			return
		_desmonta()
		base_id = ""


## La base puede tardar en montarse (o remontarse): se reintenta cada fotograma.
func _asegura_montado() -> bool:
	if base_id == "":
		return false
	if holder == null or not is_instance_valid(holder):
		holder = null
		for b in get_tree().get_nodes_in_group("bases_desierto"):
			var n: Node3D = b.nodo_de(base_id)
			if n:
				holder = n
				if guardias and is_instance_valid(guardias):
					guardias.queue_free()
				guardias = GUARDIAS.new()
				guardias.plano = (b.datos_de(base_id).get("plano", {}) as Dictionary)
				holder.add_child(guardias)
				break
		if holder == null:
			return false
		if not _pendiente.is_empty():
			guardias.pon_guardias(_pendiente.get("guardias", []))
			guardias.pon_bolsas(_pendiente.get("bolsas", []))
			_al_alarma({"baseId": base_id, "alarma": bool(_pendiente.get("alarma", false))})
			_pendiente = {}
	if sin_piloto:
		return true
	var p: CharacterBody3D = hangar.get("fps_pilot") if hangar else null
	if p == null or not is_instance_valid(p):
		return false
	if arma == null or not is_instance_valid(arma) or p != _piloto:
		if arma and is_instance_valid(arma):
			arma.queue_free()
		_piloto = p
		arma = ARMA.new()
		arma.capa_visual = 1
		arma.mascara_rayo = 1
		arma.mascara_pared = 1
		# A decenas de km del origen: el FPS en su propio mundo, o tiembla.
		arma.vm_aparte = true
		arma.estacion = holder
		arma.camara = p.camera
		p.camera.add_child(arma)
		NetworkManager.pide_inventario()
	arma.estacion = holder
	return true


func _desmonta() -> void:
	NetworkManager.arma_pie = ""
	if arma and is_instance_valid(arma):
		arma.queue_free()
	arma = null
	if guardias and is_instance_valid(guardias):
		guardias.queue_free()
	guardias = null
	holder = null
	if _hud and is_instance_valid(_hud):
		_hud.queue_free()
	_hud = null
	alarma = false


# ------------------------------------------------------------
#  HUD
# ------------------------------------------------------------

func _monta_hud() -> void:
	if _hud and is_instance_valid(_hud):
		return
	_hud = CanvasLayer.new()
	_hud.layer = 4
	add_child(_hud)
	_indicador = INDICADOR.new()
	_hud.add_child(_indicador)
	_marca_voz = AudioStreamPlayer.new()
	_marca_voz.volume_db = -4.0
	_hud.add_child(_marca_voz)
	_rojo = ColorRect.new()
	_rojo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rojo.color = Color(0.7, 0.0, 0.0, 0.0)
	_rojo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_rojo)
	_vida = ProgressBar.new()
	_vida.min_value = 0
	_vida.max_value = 100
	_vida.show_percentage = false
	_vida.custom_minimum_size = Vector2(220, 14)
	_vida.position = Vector2(24, 0)
	_vida.anchor_top = 1.0
	_vida.anchor_bottom = 1.0
	_vida.offset_top = -64
	_vida.offset_bottom = -50
	_vida.offset_left = 24
	_vida.offset_right = 244
	var fondo := StyleBoxFlat.new()
	fondo.bg_color = Color(0, 0, 0, 0.5)
	var lleno := StyleBoxFlat.new()
	lleno.bg_color = Color(0.85, 0.25, 0.2)
	_vida.add_theme_stylebox_override("background", fondo)
	_vida.add_theme_stylebox_override("fill", lleno)
	_hud.add_child(_vida)
	_vida_txt = _etiqueta(Vector2(24, -92), 17)
	_vida_txt.anchor_top = 1.0
	_vida_txt.anchor_bottom = 1.0
	_municion = _etiqueta(Vector2(0, -92), 17)
	_municion.anchor_left = 1.0
	_municion.anchor_right = 1.0
	_municion.anchor_top = 1.0
	_municion.anchor_bottom = 1.0
	_municion.offset_left = -420
	_municion.offset_right = -24
	_municion.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_aviso = _etiqueta(Vector2(0, 120), 18)
	_aviso.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_aviso.offset_left = -400
	_aviso.offset_right = 400
	_aviso.offset_top = 110
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pie = _etiqueta(Vector2.ZERO, 17)
	_pie.set_anchors_preset(Control.PRESET_CENTER)
	_pie.offset_left = -300
	_pie.offset_right = 300
	_pie.offset_top = 40
	_pie.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alarma_txt = _etiqueta(Vector2.ZERO, 20)
	_alarma_txt.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_alarma_txt.offset_left = -300
	_alarma_txt.offset_right = 300
	_alarma_txt.offset_top = 70
	_alarma_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alarma_txt.add_theme_color_override("font_color", Color(1.0, 0.3, 0.2))
	_acierto = _etiqueta(Vector2.ZERO, 26)
	_acierto.set_anchors_preset(Control.PRESET_CENTER)
	_acierto.offset_left = -20
	_acierto.offset_right = 20
	_acierto.offset_top = -18
	_acierto.text = "✕"
	_acierto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_acierto.add_theme_color_override("font_color", Color(1.0, 0.35, 0.25))
	_acierto.modulate.a = 0.0
	_caida = _etiqueta(Vector2.ZERO, 30)
	_caida.set_anchors_preset(Control.PRESET_CENTER)
	_caida.offset_left = -400
	_caida.offset_right = 400
	_caida.offset_top = -60
	_caida.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caida.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
	_caida.visible = false


func _etiqueta(pos: Vector2, tam: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(l)
	return l


func avisa(texto: String) -> void:
	if _aviso == null:
		return
	_aviso.text = texto
	_aviso.modulate.a = 1.0
	_t_aviso = 4.0


func _pinta_vida() -> void:
	if _vida == null:
		return
	_vida.value = salud
	_vida_txt.text = tr("♥ %d") % salud


func _pinta_municion() -> void:
	if _municion == null:
		return
	if arma == null or not is_instance_valid(arma) or arma.arma == "":
		_municion.text = "sin arma"
		return
	var nombre := str(NetworkManager.catalogo_objetos.get(arma.arma, {}).get("nombre", arma.arma))
	var txt := tr("%s   %d / %d   ·   %d") % [nombre, arma.cargador, arma.capacidad, arma.reserva]
	if arma.recargando():
		txt = nombre + tr("   recargando…")
	elif arma.cargador == 0:
		txt += "   [R]"
	_municion.text = txt
	_municion.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if arma.cargador == 0 else Color(0.9, 0.95, 1.0))


# ------------------------------------------------------------
#  Cada fotograma
# ------------------------------------------------------------

## El arma se guarda en el speeder, dentro de la nave o mirando un panel.
func _arma_guardada() -> bool:
	if hangar == null:
		return true
	if bool(hangar.get("_dentro_de_nave")):
		return true
	var garaje = hangar.get("_garaje")
	if garaje and is_instance_valid(garaje) and garaje.has_method("montado") and garaje.montado():
		return true
	return false


func _process(delta: float) -> void:
	if base_id == "":
		return
	if not _asegura_montado():
		return
	if sin_piloto:
		# sin textos ni marcadores (vida, municion, avisos, alarma): solo el rojo al recibir
		for c in _hud.get_children():
			if c != _rojo and (c is CanvasItem or c is CanvasLayer):
				c.visible = false
		_rojo.color.a = move_toward(_rojo.color.a, 0.0, delta * 1.5)
		_acierto.modulate.a = move_toward(_acierto.modulate.a, 0.0, delta * 4.0)
		if _t_aviso > 0.0:
			_t_aviso -= delta
			_aviso.modulate.a = clampf(_t_aviso, 0.0, 1.0)
		_alarma_txt.text = (tr("🚨 ALARMA · ") + nombre_base) if alarma else ""
		if alarma:
			_alarma_txt.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.008)
		return
	var guardada := _arma_guardada()
	arma.visible = not guardada
	arma.set_process(not guardada)
	arma.cambia_armas = not guardada
	# Para que los demas la vean en la mano (c_foot_pose).
	NetworkManager.arma_pie = "" if guardada or arma.arma == "" else arma.modelo()
	if _t_aviso > 0.0:
		_t_aviso -= delta
		_aviso.modulate.a = clampf(_t_aviso, 0.0, 1.0)
	_rojo.color.a = move_toward(_rojo.color.a, 0.0 if not caido else 0.75, delta * (1.5 if not caido else 0.6))
	_acierto.modulate.a = move_toward(_acierto.modulate.a, 0.0, delta * 4.0)
	_alarma_txt.text = (tr("🚨 ALARMA · ") + nombre_base) if alarma else ""
	if alarma:
		_alarma_txt.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.008)
	_pinta_municion()
	if guardada or caido:
		_pie.text = ""
		_clic_antes = false
		return
	# Una mochila del suelo, mirandola de cerca.
	var cam: Camera3D = _piloto.camera
	_bolsa_mirada = guardias.bolsa_apuntada(cam.global_position, -cam.global_transform.basis.z, ALCANCE_BOLSA) if guardias else ""
	# La compuerta del heroe: la entrada al interior.
	var pu: Dictionary = guardias.plano.get("puerta", {}) if guardias else {}
	var yo := holder.to_local(_piloto.global_position)
	_en_compuerta = not pu.is_empty() and Vector2(yo.x - float(pu.get("x", 0)), yo.z - float(pu.get("z", 0))).length() < ALCANCE_COMPUERTA
	if _bolsa_mirada != "":
		_pie.text = tr("👉 [E] Revisar la mochila de ") + guardias.dueno_bolsa(_bolsa_mirada)
	elif _en_compuerta:
		_pie.text = tr("👉 [E] Entrar en ") + nombre_base
	else:
		_pie.text = ""
	# (con gamepad, RT: Gamepad.dispara; vale sin el raton capturado)
	var clic := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Gamepad.dispara()
	var puede: bool = bool(_piloto.get("is_mouse_captured")) or Gamepad.dispara()
	if puede and clic and (arma.es_automatica() or not _clic_antes):
		arma.dispara()
	_clic_antes = clic


func _unhandled_input(ev: InputEvent) -> void:
	if base_id == "" or caido or arma == null or not is_instance_valid(arma) or _arma_guardada():
		return
	if not (ev is InputEventKey and ev.pressed and not ev.echo):
		return
	if ev.keycode == KEY_R:
		arma.recarga()
	elif ev.keycode == KEY_Q:
		_usa_botiquin()
	elif ev.keycode == KEY_E and _bolsa_mirada != "":
		# Se abre al lado de la mochila para elegir que coger (MochilaGlobal).
		var mg := get_tree().get_first_node_in_group("mochila_global")
		if mg:
			mg.abre_bolsa(_bolsa_mirada)
		else:
			NetworkManager.send_estacion_bolsa(_bolsa_mirada)
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_E and _en_compuerta:
		NetworkManager.send_base_entra(base_id)
		get_viewport().set_input_as_handled()


func _suena_marca(id: String, tono: float = 1.0) -> void:
	if _marca_voz:
		_marca_voz.stream = ARMA.sonido(id)
		_marca_voz.pitch_scale = tono
		_marca_voz.play()


func _usa_botiquin() -> void:
	var huecos: Array = NetworkManager.inventario.get("huecos", [])
	for i in huecos.size():
		if huecos[i] != null and str(huecos[i].get("id", "")) == "botiquin":
			NetworkManager.send_inv_usa(i)
			avisa("💉 Botiquín")
			return
	avisa("✋ No llevas botiquines")


# ------------------------------------------------------------
#  Red
# ------------------------------------------------------------

func _al_estado(d: Dictionary) -> void:
	if str(d.get("baseId", "")) != base_id:
		return
	if guardias and is_instance_valid(guardias):
		guardias.pon_guardias(d.get("guardias", []))
	else:
		_pendiente["guardias"] = d.get("guardias", [])
	var al := bool(d.get("alarma", false))
	if al != alarma:
		_al_alarma({"baseId": base_id, "alarma": al})


func _al_cae(d: Dictionary) -> void:
	if str(d.get("baseId", "")) != base_id:
		return
	if guardias:
		guardias.cae(str(d.get("id", "")))
	var por := str(d.get("por", ""))
	if por != "" and por == str(NetworkManager.piloto_nombre):
		_suena_marca("baja")
		if arma and is_instance_valid(arma):
			arma.marca("baja")
	avisa(tr("☠ Guardia abatido") + ((tr(" por ") + por) if por != "" else "") + (" · a la cabeza" if bool(d.get("cabeza", false)) else ""))


## Lo que gritan los guardias ("¡Contacto!", "¡Lo rodeo!"...): sobre su cabeza.
func _al_grito(d: Dictionary) -> void:
	if str(d.get("base", "")) != base_id or guardias == null or not is_instance_valid(guardias):
		return
	for g in d.get("gritos", []):
		if g is Dictionary and str(g.get("id", "")).begins_with("g:"):
			guardias.grita(str(g.get("id", "")).substr(2), str(g.get("texto", "")))


func _al_bolsas(d: Dictionary) -> void:
	if str(d.get("baseId", "")) != base_id:
		return
	if guardias:
		guardias.pon_bolsas(d.get("bolsas", []))
	else:
		_pendiente["bolsas"] = d.get("bolsas", [])


func _al_alarma(d: Dictionary) -> void:
	if str(d.get("baseId", "")) != base_id:
		return
	var si := bool(d.get("alarma", false))
	if si and not alarma:
		avisa("🚨 Te han descubierto: la base entera está en alarma")
	alarma = si
	if guardias:
		guardias.pon_alarma(si)


func _al_estado_mano(d: Dictionary) -> void:
	if base_id == "" or arma == null or not is_instance_valid(arma):
		return
	arma.pon_estado(d)
	var vista = _piloto.get("vista") if _piloto else null
	if vista and vista.get("avatar") != null and vista.avatar.get("equipo") != null:
		vista.avatar.equipo.equipar_arma(str(d.get("ficha", {}).get("modelo", "")) if d.get("ficha") is Dictionary else "")


func _al_disparo(d: Dictionary) -> void:
	if str(d.get("base", "")) != base_id or holder == null or not is_instance_valid(holder):
		return
	var por := str(d.get("por", ""))
	if por == str(NetworkManager.local_player_id):
		# La cruz lo marca, distinto si fue a la cabeza.
		if str(d.get("que", "")) == "persona":
			var cabeza := bool(d.get("cabeza", false))
			if arma and is_instance_valid(arma):
				arma.marca("cabeza" if cabeza else "acierto")
			_suena_marca("acierto", 1.35 if cabeza else 1.0)
		return
	var o: Dictionary = d.get("o", {})
	var f: Dictionary = d.get("fin", {})
	var a := holder.to_global(Vector3(float(o.get("x", 0)), float(o.get("y", 0)), float(o.get("z", 0))))
	var b := holder.to_global(Vector3(float(f.get("x", 0)), float(f.get("y", 0)), float(f.get("z", 0))))
	var desde := a
	if por.begins_with("g:") and guardias:
		var av: Node3D = guardias.avatar_de(por.substr(2))
		if av:
			desde = av.global_position + holder.global_transform.basis.y * 1.35 + (b - a).normalized() * 0.4
		guardias.dispara(por.substr(2))
	elif not por.begins_with("g:"):
		# Otro jugador: el golpe del disparo en su cuerpo, y el rayo desde la
		# boca del arma que empuña (ShipController._arma_pie_remota).
		var cuerpo := _cuerpo_de_jugador(por)
		if cuerpo:
			cuerpo.retroceso()
			var boca = cuerpo.boca_global()
			if boca != null:
				desde = boca
	ARMA.rayo(holder, desde, b, ARMA.COLOR.get(str(d.get("arma", "")), Color.ORANGE), str(d.get("que", "")) != "nada", 1,
		str(d.get("que", "")))
	if str(d.get("id", "")) == str(NetworkManager.local_player_id) and str(d.get("que", "")) == "persona" and _indicador and _piloto:
		_indicador.marca(_piloto.camera, a)
	elif _piloto:
		# Me ha pasado rozando: se oye silbar.
		ARMA.silba(holder, _piloto.camera, a, b)
	suena(holder, str(d.get("arma", "")), a)


## El cuerpo a pie (AvatarPersonaje) de otro jugador, si se le ve; null si no.
func _cuerpo_de_jugador(id: String) -> Node3D:
	for n in get_tree().get_nodes_in_group("avatar_remoto"):
		if n.name == "AvatarAPie_" + id and n.is_visible_in_tree():
			var m := n.get_node_or_null("Malla") as Node3D
			if m and m.has_method("retroceso"):
				return m
	return null


## Un disparo de otro en (global) `donde`: de lejos se oye apagado y con eco.
static func suena(padre: Node3D, id: String, donde: Vector3) -> void:
	var cam := padre.get_viewport().get_camera_3d()
	var dist := cam.global_position.distance_to(donde) if cam else 0.0
	var voz := AudioStreamPlayer3D.new()
	voz.stream = ARMA.disparo(id)
	voz.pitch_scale = ARMA.tono(id)
	voz.unit_size = 14.0 if id == "rifle_precision" else 8.0
	voz.max_distance = 900.0
	voz.attenuation_filter_db = -18.0
	voz.attenuation_filter_cutoff_hz = clampf(9000.0 - dist * 25.0, 900.0, 9000.0)
	padre.add_child(voz)
	voz.global_position = donde
	voz.play()
	voz.finished.connect(voz.queue_free)
	if dist > 60.0:
		# El eco: la misma, mas grave y mas floja, al rato (rebote en las paredes
		# del cañon).
		var eco := AudioStreamPlayer3D.new()
		eco.stream = voz.stream
		eco.pitch_scale = voz.pitch_scale * 0.92
		eco.unit_size = voz.unit_size
		eco.max_distance = 1200.0
		eco.volume_db = -9.0
		eco.attenuation_filter_db = -24.0
		eco.attenuation_filter_cutoff_hz = 1200.0
		padre.add_child(eco)
		eco.global_position = donde
		padre.get_tree().create_timer(0.35 + dist / 900.0).timeout.connect(func():
			if is_instance_valid(eco):
				eco.play()
				eco.finished.connect(eco.queue_free))


func _al_salud(d: Dictionary) -> void:
	if base_id == "":
		return
	var nueva := int(d.get("salud", salud))
	if nueva < salud:
		_rojo.color.a = clampf(0.25 + (salud - nueva) / 100.0, 0.0, 0.6)
		if str(d.get("de", "")) != "":
			avisa("💥 " + str(d.get("de", "")) + tr(" te ha dado"))
	salud = nueva
	_pinta_vida()


func _al_caer(d: Dictionary) -> void:
	if not bool(d.get("fuera", false)) or base_id == "":
		return
	caido = true
	salud = 0
	_pinta_vida()
	_caida.text = tr("HAS CAÍDO") + ((" · " + str(d.get("por", ""))) if str(d.get("por", "")) != "" else "")
	_caida.text += "\nTu mochila se queda en el suelo. Vuelves a la cabina."
	_caida.visible = true
	if _piloto:
		_piloto.set_physics_process(false)
	# Unos segundos para leerlo, y a la nave (el servidor ya lo ha subido).
	get_tree().create_timer(3.5).timeout.connect(func():
		_desmonta()
		base_id = ""
		caido = false
		if hangar and is_instance_valid(hangar) and hangar.has_method("_undock_and_return_to_space"):
			hangar._undock_and_return_to_space())


func _al_limpia(d: Dictionary) -> void:
	if str(d.get("baseId", "")) == base_id:
		avisa(str(d.get("texto", "")))
		_al_alarma({"baseId": base_id, "alarma": false})


func _al_negar(d: Dictionary) -> void:
	if base_id != "":
		avisa("✋ " + str(d.get("razon", "")))
