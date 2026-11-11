extends Node

# ============================================================
#  DENTRO DE UNA ESTACION ABANDONADA: la sesion a pie
#
#  La monta MainManager al llegar s_estacion y la quita al llegar
#  s_estacion_fuera. Lleva el piloto (PilotFPSController, el mismo del
#  desembarco), el edificio (EstacionAbandonada), el HUD de dentro y la
#  mochila (InventarioPanel).
#
#  Lo que se ve: la camara del piloto solo dibuja la capa de la estacion y
#  lleva su propio entorno (negro, sin cielo): dentro de un casco cerrado
#  no hay estrellas. Las luces direccionales del mundo (el sol) dejan de
#  alumbrar esa capa mientras se esta dentro, y se devuelven al salir.
# ============================================================

const ESTACION := preload("res://scripts/EstacionAbandonada.gd")
const PANEL := preload("res://scripts/InventarioPanel.gd")
const ARMA := preload("res://scripts/ArmaMano.gd")
const INDICADOR := preload("res://scripts/fps/IndicadorDano.gd")
const MUSICA := "res://assets/sonido/ambient_sci-fi_corri_.mp3"
const VOLUMEN_MUSICA := -18.0
# Desde los ojos: con la caja a 1,4 m por debajo, 2,7 son ~2,3 en horizontal,
# dentro de los 2,6 que acepta el servidor (Estaciones.ALCANCE_CAJA).
const ALCANCE_CAJA := 2.7
const ALCANCE_SALIDA := 2.4

var main: Node = null
var datos: Dictionary = {}
var estacion: Node3D = null
var piloto: CharacterBody3D = null
var panel: Control = null
var _hud: CanvasLayer
var _aviso: Label
var _pie: Label
var _t_aviso := 0.0
var _caja_mirada := ""
var _en_salida := false
var _luces_mundo: Array = []     # [luz, mascara de antes]
var arma: Node3D = null
var salud := 100
var caido := false
var _bolsa_mirada := ""
var _vida: ProgressBar
var _vida_txt: Label
var _municion: Label
var _rojo: ColorRect
var _acierto: Label
var _caida: Label
var _clic_antes := false
var _voces: Array = []
var _cerradura_mirada := ""
# Fase 4: en que peligro se esta (lo dice el servidor en s_estacion_estado)
# y lo que le queda al traje sellado.
var zona := ""
var sello := 0
var _zona_txt: Label
var _tinte: ColorRect
var _geiger: AudioStreamPlayer
var _t_geiger := 0.0
var _sacude := 0.0
# La capsula de evacuacion del puente: la otra salida, al final.
var _en_evac := false
var _puente_visto := false
var _ambiente: AudioStreamPlayer
var _musica: AudioStreamPlayer
var _crujido: AudioStreamPlayer
var _t_crujido := 12.0
# Las conexiones a la red de esta sesion, para soltarlas todas al salir.
var _conexiones: Array = []
var _indicador: CanvasLayer
var _marca_voz: AudioStreamPlayer


func setup(p_datos: Dictionary, p_main: Node) -> void:
	datos = p_datos
	main = p_main


func _ready() -> void:
	name = "EstacionSesion"
	var desc: Dictionary = datos.get("desc", {})
	estacion = ESTACION.new()
	add_child(estacion)
	estacion.mi_id = str(NetworkManager.local_player_id)
	estacion.construye(desc, datos.get("abiertas", []))

	piloto = PilotFPSController.new()
	add_child(piloto)
	# Solo la estacion: ni el terreno del planeta que haya "debajo" en el
	# mundo, ni los cascos de las naves.
	piloto.collision_mask = ESTACION.CAPA
	piloto.pose_frame = estacion
	var entrada: Vector3 = estacion.to_global(estacion.punto_entrada())
	piloto.setup_orientation(Vector3.UP, entrada, entrada + Vector3(0.0, 0.0, 5.0))
	piloto.interact_pressed.connect(_interactua)
	estacion.piloto = piloto
	_prepara_camara()
	_aparta_luces_del_mundo()
	_monta_hud(desc)
	_monta_ambiente()

	_indicador = INDICADOR.new()
	add_child(_indicador)
	_marca_voz = AudioStreamPlayer.new()
	_marca_voz.volume_db = -4.0
	add_child(_marca_voz)

	arma = ARMA.new()
	arma.estacion = estacion
	arma.camara = piloto.camera
	piloto.camera.add_child(arma)

	_conexiones = [
		[NetworkManager.estacion_estado, _al_estado], [NetworkManager.estacion_caja, _al_abrir_caja],
		[NetworkManager.estacion_caja_denegada, _al_negar], [NetworkManager.estacion_denegada, _al_negar],
		[NetworkManager.mano_estado, _al_estado_mano], [NetworkManager.mano_disparo, _al_disparo],
		[NetworkManager.pie_salud, _al_salud], [NetworkManager.pie_muerto, _al_caer],
		[NetworkManager.estacion_bolsas, _al_bolsas], [NetworkManager.enemigo_cae, _al_caer_enemigo],
		[NetworkManager.estacion_puerta, _al_abrir_puerta], [NetworkManager.estacion_peligro, _al_peligro],
		[NetworkManager.estacion_aviso, _al_aviso], [NetworkManager.npc_grito, _al_grito],
	]
	for par in _conexiones:
		par[0].connect(par[1])
	estacion.pon_jugadores(datos.get("jugadores", []))
	estacion.pon_bolsas(datos.get("bolsas", []))
	estacion.pon_enemigos(datos.get("enemigos", []))
	estacion.pon_fase4(datos.get("puertasAbiertas", []), datos.get("peligrosFuera", []))
	var pe = datos.get("peligros")
	if pe is Dictionary:
		estacion.peligros.pon_estado(pe)


func _prepara_camara() -> void:
	var cam: Camera3D = piloto.camera
	cam.cull_mask = ESTACION.CAPA_VISUAL
	cam.environment = entorno_de(datos.get("desc", {}))


# El aire de dentro: sin cielo, penumbra y polvo del color del tema.
static func entorno_de(desc: Dictionary) -> Environment:
	var tema: Dictionary = desc.get("tema", {})
	var luz: Array = tema.get("luz", [0.9, 0.95, 1.0])
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# Una penumbra del color del tema: sin ella, lo que no toca ninguna luz
	# es negro puro y las esquinas se comen las cajas.
	env.ambient_light_color = Color(float(luz[0]), float(luz[1]), float(luz[2])) * 0.18
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 0.9
	# Polvo en suspension: un poco de niebla densa acerca las paredes y hace
	# que la luz de cada sala se vea como un volumen.
	env.fog_enabled = true
	env.fog_light_color = Color(float(luz[0]), float(luz[1]), float(luz[2])) * 0.06
	env.fog_density = 0.02 + 0.03 * float(tema.get("decadencia", 0.3))
	env.fog_sky_affect = 0.0
	# Oclusion ambiental: oscurece rincones, juntas y el contacto de los
	# muebles con el suelo. Barata y sin tocar las luces.
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	return env


func _aparta_luces_del_mundo() -> void:
	for l in get_tree().root.find_children("*", "Light3D", true, false):
		if estacion.is_ancestor_of(l):
			continue
		_luces_mundo.append([l, l.light_cull_mask])
		l.light_cull_mask = l.light_cull_mask & ~ESTACION.CAPA_VISUAL


func _exit_tree() -> void:
	# Por si llega otra estacion despues: estas conexiones no pueden seguir
	# apuntando a una sesion que ya no existe.
	for par in _conexiones:
		if par[0].is_connected(par[1]):
			par[0].disconnect(par[1])
	for par in _luces_mundo:
		if is_instance_valid(par[0]):
			par[0].light_cull_mask = par[1]


# El aire de una instalacion abandonada: un zumbido electrico grave que no
# para y, de vez en cuando, el crujido lejano de la estructura.
func _monta_ambiente() -> void:
	_ambiente = AudioStreamPlayer.new()
	_ambiente.stream = _sonido_ambiente("zumbido")
	_ambiente.volume_db = -26.0
	add_child(_ambiente)
	_ambiente.play()
	# La musica de fondo, en bucle y bajita: acompaña, no tapa los pasos ni
	# los disparos.
	if ResourceLoader.exists(MUSICA):
		var m = load(MUSICA)
		if m is AudioStreamMP3:
			m.loop = true
		_musica = AudioStreamPlayer.new()
		_musica.stream = m
		_musica.volume_db = VOLUMEN_MUSICA
		add_child(_musica)
		_musica.play()
	_crujido = AudioStreamPlayer.new()
	_crujido.stream = _sonido_ambiente("crujido")
	_crujido.volume_db = -14.0
	add_child(_crujido)


static func _sonido_ambiente(tipo: String) -> AudioStreamWAV:
	var fs := 22050
	var dur := 4.0 if tipo == "zumbido" else 2.2
	var n := int(fs * dur)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	var semilla := 4242
	var lp := 0.0
	var fase := 0.0
	for i in n:
		var t := float(i) / fs
		semilla = (semilla * 1103515245 + 12345) & 0x7fffffff
		var r := float(semilla) / 0x7fffffff * 2.0 - 1.0
		lp += (r - lp) * 0.02
		var v := 0.0
		if tipo == "zumbido":
			# 60 Hz de la red y su armonico, con aire de ventilacion debajo.
			# Frecuencias enteras en 4 s: el bucle no chasquea.
			v = sin(TAU * 60.0 * t) * 0.35 + sin(TAU * 120.0 * t) * 0.15 + lp * 1.8
		else:
			# Metal que cede: un tono grave que baja, con golpes de ruido.
			fase += TAU * lerpf(95.0, 40.0, t / dur) / fs
			var env := sin(PI * t / dur)
			v = (sin(fase) * 0.5 + lp * 3.0) * env
		datos.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = fs
	w.data = datos
	if tipo == "zumbido":
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	return w


func _monta_hud(desc: Dictionary) -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	var tema: Dictionary = desc.get("tema", {})
	var titulo := Label.new()
	titulo.text = tr("🛰 ESTACIÓN ABANDONADA · NIVEL %d · %s") % [int(desc.get("nivel", 1)),
		str(tema.get("id", "")).to_upper()]
	if str(desc.get("kit", "")) == "base":
		titulo.text = tr("🏜 INTERIOR DE LA BASE · %s") % _nombre_base().to_upper()
	titulo.set_anchors_preset(Control.PRESET_CENTER_TOP)
	titulo.offset_left = -320
	titulo.offset_right = 320
	titulo.offset_top = 16
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_color_override("font_color", Color(0.4, 0.9, 1.0))
	titulo.add_theme_font_size_override("font_size", 16)
	_hud.add_child(titulo)
	# El peligro en que se esta, bajo el titulo, y un velo del color del
	# peligro sobre toda la pantalla.
	_zona_txt = Label.new()
	_zona_txt.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_zona_txt.offset_left = -360
	_zona_txt.offset_right = 360
	_zona_txt.offset_top = 44
	_zona_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zona_txt.add_theme_font_size_override("font_size", 22)
	_zona_txt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_zona_txt.add_theme_constant_override("outline_size", 6)
	_hud.add_child(_zona_txt)
	_tinte = ColorRect.new()
	_tinte.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tinte.color = Color(0, 0, 0, 0)
	_tinte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_tinte)
	_geiger = AudioStreamPlayer.new()
	_geiger.stream = ARMA.sonido("geiger")
	_geiger.volume_db = -6.0
	add_child(_geiger)

	var mira := Label.new()
	mira.name = "Mira"
	mira.text = "•"
	mira.set_anchors_preset(Control.PRESET_CENTER)
	mira.offset_left = -6
	mira.offset_top = -12
	mira.add_theme_font_size_override("font_size", 18)
	mira.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	_hud.add_child(mira)

	_pie = Label.new()
	_pie.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_pie.offset_left = -400
	_pie.offset_right = 400
	_pie.offset_top = -120
	_pie.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pie.add_theme_font_size_override("font_size", 20)
	_hud.add_child(_pie)

	_aviso = Label.new()
	_aviso.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_aviso.offset_left = -400
	_aviso.offset_right = 400
	_aviso.offset_top = -170
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.add_theme_font_size_override("font_size", 17)
	_aviso.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_hud.add_child(_aviso)

	var ayuda := Label.new()
	ayuda.text = "[Clic] Disparar   ·   [R] Recargar   ·   [Q] Botiquín   ·   [TAB] Mochila   ·   [E] Usar / abrir"
	ayuda.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ayuda.offset_left = 16
	ayuda.offset_top = -34
	ayuda.add_theme_font_size_override("font_size", 13)
	ayuda.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.7))
	_hud.add_child(ayuda)

	# Vida (abajo a la izquierda) y municion (abajo a la derecha).
	_vida = ProgressBar.new()
	_vida.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_vida.offset_left = 16
	_vida.offset_top = -80
	_vida.offset_right = 236
	_vida.offset_bottom = -62
	_vida.max_value = 100
	_vida.value = 100
	_vida.show_percentage = false
	var fondo := StyleBoxFlat.new()
	fondo.bg_color = Color(0.1, 0.02, 0.02, 0.7)
	var lleno := StyleBoxFlat.new()
	lleno.bg_color = Color(0.85, 0.2, 0.18)
	_vida.add_theme_stylebox_override("background", fondo)
	_vida.add_theme_stylebox_override("fill", lleno)
	_hud.add_child(_vida)
	_vida_txt = Label.new()
	_vida_txt.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_vida_txt.offset_left = 16
	_vida_txt.offset_top = -108
	_vida_txt.add_theme_font_size_override("font_size", 18)
	_hud.add_child(_vida_txt)
	_municion = Label.new()
	_municion.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_municion.offset_left = -330
	_municion.offset_right = -20
	_municion.offset_top = -100
	_municion.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_municion.add_theme_font_size_override("font_size", 22)
	_hud.add_child(_municion)
	_acierto = Label.new()
	_acierto.text = "✕"
	_acierto.set_anchors_preset(Control.PRESET_CENTER)
	_acierto.offset_left = -9
	_acierto.offset_top = -17
	_acierto.add_theme_font_size_override("font_size", 26)
	_acierto.add_theme_color_override("font_color", Color(1.0, 0.3, 0.2))
	_acierto.modulate.a = 0.0
	_hud.add_child(_acierto)
	# Todo en rojo un instante al recibir un golpe, y oscuro al caer.
	_rojo = ColorRect.new()
	_rojo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rojo.color = Color(0.7, 0.0, 0.0, 0.0)
	_rojo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_rojo)
	_caida = Label.new()
	_caida.set_anchors_preset(Control.PRESET_CENTER)
	_caida.offset_left = -300
	_caida.offset_right = 300
	_caida.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caida.add_theme_font_size_override("font_size", 34)
	_caida.visible = false
	_hud.add_child(_caida)
	_pinta_vida()

	panel = PANEL.new()
	panel.visible = false
	_hud.add_child(panel)


func _es_base() -> bool:
	return str(datos.get("base", "")) != ""


## El nombre de la base cuyo interior es esta sesion (de su exterior).
func _nombre_base() -> String:
	var id := str(datos.get("base", ""))
	for b in get_tree().get_nodes_in_group("bases_desierto"):
		var d: Dictionary = b.datos_de(id)
		if not d.is_empty():
			return str(d.get("nombre", "base enemiga"))
	return "base enemiga"


func avisa(texto: String) -> void:
	_aviso.text = texto
	_aviso.modulate.a = 1.0
	_t_aviso = 4.0


func _process(delta: float) -> void:
	if _t_aviso > 0.0:
		_t_aviso -= delta
		_aviso.modulate.a = clampf(_t_aviso, 0.0, 1.0)
	if not is_instance_valid(piloto):
		return
	var yo: Vector3 = estacion.to_local(piloto.global_position)
	var mira: Vector3 = estacion.global_transform.basis.inverse() * -piloto.camera.global_transform.basis.z
	var ojo: Vector3 = estacion.to_local(piloto.camera.global_position)
	# La compuerta, solo mirando hacia ella: junto a la esclusa tambien hay
	# cajas o la mochila de alguien que cayo al entrar.
	var compuerta: Vector3 = estacion.punto_salida() + Vector3(0.0, 1.5, 0.0)
	_en_salida = Vector2(yo.x - compuerta.x, yo.z - compuerta.z).length() < ALCANCE_SALIDA 		and (compuerta - ojo).normalized().dot(mira) > 0.4
	# La capsula de evacuacion del puente: igual, mirando a su escotilla.
	var evac: Vector3 = estacion.punto_evacuacion()
	_en_evac = false
	if evac != Vector3.INF:
		var escotilla: Vector3 = estacion.pared_evacuacion()
		_en_evac = Vector2(yo.x - evac.x, yo.z - evac.z).length() < ALCANCE_SALIDA 			and (escotilla - ojo).normalized().dot(mira) > 0.4
		if not _puente_visto and estacion.celda_de(yo) == int(datos.get("desc", {}).get("evacuacion", {}).get("celda", -1)):
			_puente_visto = true
			avisa("🟢 Sala final · la salida de emergencia te lleva fuera" if _es_base() else "🟢 Sala de mando · la cápsula de evacuación te devuelve a la nave")
	# Lo que se apunta manda sobre la compuerta: una mochila caida junto a la
	# esclusa se tiene que poder recoger.
	_caja_mirada = estacion.caja_apuntada(ojo, mira, ALCANCE_CAJA)
	_bolsa_mirada = "" if _caja_mirada != "" else estacion.bolsa_apuntada(ojo, mira, ALCANCE_CAJA)
	_cerradura_mirada = "" if _caja_mirada != "" or _bolsa_mirada != "" \
		else estacion.cerradura_apuntada(ojo, mira, ALCANCE_CAJA)
	if _caja_mirada != "" or _bolsa_mirada != "" or _cerradura_mirada != "":
		_en_salida = false
		_en_evac = false
	if _caja_mirada != "":
		_pie.text = "👉 [E] Registrar la caja"
	elif _bolsa_mirada != "":
		var dueno: String = estacion.dueno_bolsa(_bolsa_mirada)
		_pie.text = "👉 [E] Revisar lo que queda en la caja" if dueno == "Caja" else tr("👉 [E] Revisar la mochila de ") + dueno
	elif _cerradura_mirada != "":
		var n: int = estacion.nivel_cerradura(_cerradura_mirada)
		_pie.text = (tr("👉 [E] Abrir con la tarjeta de acceso ") + ESTACION.ROMANOS[n]) if tengo_tarjeta(n) \
			else (tr("🔒 Cerrada · necesitas una tarjeta de acceso ") + ESTACION.ROMANOS[n])
	elif _en_salida:
		_pie.text = "👉 [E] Salir de la base" if _es_base() else "👉 [E] Volver a la nave"
	elif _en_evac:
		_pie.text = "👉 [E] Salida de emergencia · fuera de la base" if _es_base() else "👉 [E] Evacuar en la cápsula · volver a la nave"
	else:
		_pie.text = ""
	_dispara_si_toca()
	_pinta_municion()
	_pinta_zona(delta)
	_t_crujido -= delta
	if _t_crujido <= 0.0:
		_t_crujido = randf_range(15.0, 40.0)
		_crujido.pitch_scale = randf_range(0.7, 1.2)
		_crujido.play()
	_rojo.color.a = move_toward(_rojo.color.a, 0.0 if not caido else 0.75, delta * (1.5 if not caido else 0.6))
	_acierto.modulate.a = move_toward(_acierto.modulate.a, 0.0, delta * 4.0)
	var m := _hud.get_node_or_null("Mira") as Label
	if m:
		m.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5) if _pie.text != "" else Color(1, 1, 1, 0.55))


func _dispara_si_toca() -> void:
	# (con gamepad, RT: Gamepad.dispara; vale sin el raton capturado)
	var clic := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Gamepad.dispara()
	var puede: bool = not caido and not panel.visible and (piloto.is_mouse_captured or Gamepad.dispara())
	# Semiautomaticas: un disparo por clic. El rifle, mientras se mantenga.
	if puede and clic and (arma.es_automatica() or not _clic_antes):
		arma.dispara()
	_clic_antes = clic


## El tic de un acierto, o el de una baja propia.
func _suena_marca(id: String, tono: float = 1.0) -> void:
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


func _unhandled_input(ev: InputEvent) -> void:
	if caido:
		return
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_R:
		arma.recarga()
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_Q:
		_usa_botiquin()
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_TAB:
		alterna_mochila()
		get_viewport().set_input_as_handled()
	elif ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE and panel.visible:
		alterna_mochila()
		get_viewport().set_input_as_handled()


func alterna_mochila() -> void:
	panel.visible = not panel.visible
	arma.cambia_armas = not panel.visible
	if panel.visible:
		NetworkManager.pide_inventario()
		panel.refresca()
	if is_instance_valid(piloto):
		piloto._capture_mouse(not panel.visible)
		piloto.set_physics_process(not panel.visible)


func _interactua() -> void:
	if panel.visible:
		return
	if caido:
		return
	if _caja_mirada != "":
		NetworkManager.send_estacion_caja(_caja_mirada)
	elif _bolsa_mirada != "":
		_revisa_bolsa(_bolsa_mirada)
	elif _cerradura_mirada != "":
		NetworkManager.send_estacion_puerta(_cerradura_mirada)
	elif _en_salida or _en_evac:
		NetworkManager.send_estacion_sale()


## [E] sobre una bolsa: se abre al lado de la mochila para elegir que coger
## y dejar lo que no sirve (MochilaGlobal + BolsaPanel).
func _revisa_bolsa(id: String) -> void:
	var mg := get_tree().get_first_node_in_group("mochila_global")
	if mg == null:
		NetworkManager.send_estacion_bolsa(id)
		return
	if panel.visible:
		alterna_mochila()
	mg.abre_bolsa(id)


func _pinta_vida() -> void:
	_vida.value = salud
	_vida_txt.text = tr("♥ %d") % salud


func _pinta_municion() -> void:
	if arma == null or arma.arma == "":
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


func _al_estado_mano(d: Dictionary) -> void:
	arma.pon_estado(d)
	# En tercera persona el propio personaje lleva la misma arma.
	var vista = piloto.get("vista")
	if vista and vista.get("avatar") != null and vista.avatar.get("equipo") != null:
		vista.avatar.equipo.equipar_arma(str(d.get("ficha", {}).get("modelo", "")) if d.get("ficha") is Dictionary else "")


func _al_disparo(d: Dictionary) -> void:
	var por := str(d.get("por", ""))
	var yo := str(NetworkManager.local_player_id)
	if por == yo:
		# El mio ya se vio al pulsar; del servidor solo interesa si dio (y
		# donde: la cruz lo marca distinto si fue a la cabeza).
		if str(d.get("que", "")) in ["persona", "peligro"]:
			var cabeza := bool(d.get("cabeza", false))
			if arma and is_instance_valid(arma):
				arma.marca("cabeza" if cabeza else "acierto")
			_suena_marca("acierto", 1.35 if cabeza else 1.0)
		return
	var o: Dictionary = d.get("o", {})
	var f: Dictionary = d.get("fin", {})
	var a := estacion.to_global(Vector3(float(o.get("x", 0)), float(o.get("y", 0)), float(o.get("z", 0))))
	var b := estacion.to_global(Vector3(float(f.get("x", 0)), float(f.get("y", 0)), float(f.get("z", 0))))
	# Desde el arma del otro, no desde sus ojos: se ve salir de la mano.
	var av: Node3D = estacion.avatar_de(por)
	var desde := a
	if av:
		desde = av.global_position + Vector3(0, 1.3, 0) + (b - a).normalized() * 0.4
	ARMA.rayo(estacion, desde, b, ARMA.COLOR.get(str(d.get("arma", "")), Color.ORANGE), str(d.get("que", "")) != "nada",
		ESTACION.CAPA_VISUAL, str(d.get("que", "")))
	# Me ha dado: de donde vino. Si me ha pasado rozando, se oye silbar.
	if str(d.get("id", "")) == yo and str(d.get("que", "")) == "persona":
		_indicador.marca(piloto.camera, a)
	else:
		ARMA.silba(estacion, piloto.camera, a, b)
	estacion.dispara_avatar(por)
	_suena(str(d.get("arma", "")), a)


func _suena(id: String, donde: Vector3) -> void:
	var voz := AudioStreamPlayer3D.new()
	voz.stream = ARMA.disparo(id)
	voz.pitch_scale = ARMA.tono(id)
	voz.unit_size = 6.0
	estacion.add_child(voz)
	voz.global_position = donde
	voz.play()
	voz.finished.connect(voz.queue_free)


func _al_salud(d: Dictionary) -> void:
	var nueva := int(d.get("salud", salud))
	if nueva < salud:
		_rojo.color.a = clampf(0.25 + (salud - nueva) / 100.0, 0.0, 0.6)
		if str(d.get("de", "")) != "":
			avisa("💥 " + str(d.get("de", "")) + tr(" te ha dado"))
	salud = nueva
	_pinta_vida()


func _al_caer(d: Dictionary) -> void:
	caido = true
	salud = 0
	_pinta_vida()
	_caida.text = tr("HAS CAÍDO") + ((" · " + str(d.get("por", ""))) if str(d.get("por", "")) != "" else "")
	_caida.text += "\nTu mochila se queda aquí. Vuelves a la cabina."
	_caida.visible = true
	piloto.set_physics_process(false)


func _al_caer_enemigo(d: Dictionary) -> void:
	estacion.enemigo_cae(str(d.get("id", "")))
	var por := str(d.get("por", ""))
	if por != "" and por == str(NetworkManager.piloto_nombre):
		_suena_marca("baja")
		if arma and is_instance_valid(arma):
			arma.marca("baja")
	avisa(tr("☠ Enemigo abatido") + ((tr(" por ") + por) if por != "" else "") + tr(" · ha dejado algo en el suelo"))


## Lo que gritan los enemigos ("¡Contacto!", "¡Recargando!"...): sobre su cabeza.
func _al_grito(d: Dictionary) -> void:
	if d.has("base"):
		return
	for g in d.get("gritos", []):
		if g is Dictionary:
			estacion.grita(str(g.get("id", "")), str(g.get("texto", "")))


func _al_bolsas(d: Dictionary) -> void:
	estacion.pon_bolsas(d.get("bolsas", []))


func _al_negar(d: Dictionary) -> void:
	avisa("✋ " + str(d.get("razon", "")))


func _al_estado(d: Dictionary) -> void:
	estacion.pon_jugadores(d.get("jugadores", []))
	estacion.pon_enemigos(d.get("enemigos", []))
	var pe = d.get("peligros")
	if pe is Dictionary and estacion.peligros:
		estacion.peligros.pon_estado(pe)
	var zs = d.get("zonas", {})
	var z = zs.get(str(NetworkManager.local_player_id)) if zs is Dictionary else null
	zona = str(z.get("zona", "")) if z is Dictionary else ""
	sello = int(z.get("sello", 0)) if z is Dictionary else 0


# Si en la mochila hay una tarjeta de ese nivel o mas (el servidor acepta
# cualquiera que llegue).
func tengo_tarjeta(nivel: int) -> bool:
	for h in NetworkManager.inventario.get("huecos", []):
		if h == null:
			continue
		var id := str(h.get("id", ""))
		if id.begins_with("llave_nivel_") and int(id.right(1)) >= nivel:
			return true
	return false


func _pinta_zona(delta: float) -> void:
	var txt := ""
	var col := Color(0, 0, 0, 0)
	match zona:
		"arco":
			txt = "⚡ ARCO ELÉCTRICO · cruza cuando se apague"
			col = Color(0.3, 0.55, 1.0, 0.08)
		"radiacion":
			txt = "☢ RADIACIÓN · sal de aquí"
			col = Color(0.3, 1.0, 0.2, 0.1)
		"vacio":
			txt = (tr("⚠ SIN PRESIÓN · traje sellado %d s") % sello) if sello > 0 \
				else "⚠ SIN PRESIÓN · sin parche de traje: pierdes aire"
			col = Color(0.4, 0.6, 1.0, 0.12 if sello > 0 else 0.2)
	if txt == "" and sello > 0:
		txt = tr("🩹 Traje sellado %d s") % sello
	_zona_txt.text = txt
	_zona_txt.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3) if zona != "" else Color(0.6, 0.85, 1.0))
	_tinte.color = _tinte.color.lerp(col, 1.0 - exp(-delta * 4.0))
	# El contador Geiger: chasquidos al azar mientras se esta dentro.
	if zona == "radiacion":
		_t_geiger -= delta
		if _t_geiger <= 0.0:
			_t_geiger = randf_range(0.02, 0.18)
			_geiger.pitch_scale = randf_range(0.8, 1.3)
			_geiger.play()
	# Sacudida de la camara (una mina cerca).
	if _sacude > 0.0 and is_instance_valid(piloto):
		_sacude = maxf(0.0, _sacude - delta)
		var a := _sacude * 0.12
		piloto.camera.h_offset = randf_range(-a, a)
		piloto.camera.v_offset = randf_range(-a, a)
		if _sacude == 0.0:
			piloto.camera.h_offset = 0.0
			piloto.camera.v_offset = 0.0


func _al_abrir_puerta(d: Dictionary) -> void:
	estacion.abre_cerradura(str(d.get("id", "")))
	avisa("🔓 " + str(d.get("por", "Alguien")) + tr(" ha abierto una puerta con su tarjeta"))


func _al_peligro(d: Dictionary) -> void:
	var id := str(d.get("id", ""))
	if not estacion.peligros:
		return
	match str(d.get("que", "")):
		"revienta":
			var donde: Vector3 = estacion.peligros.revienta(id)
			if donde != Vector3.INF and is_instance_valid(piloto):
				var dist := donde.distance_to(piloto.global_position)
				if dist < 9.0:
					_sacude = clampf(1.0 - dist / 9.0, 0.2, 1.0) * 0.7
				avisa("💥 ¡Una mina!")
		"rota":
			estacion.peligros.rota(id)
			var por := str(d.get("por", ""))
			avisa(tr("🔧 Torreta destruida") + ((tr(" por ") + por) if por != "" else ""))


func _al_aviso(d: Dictionary) -> void:
	avisa(str(d.get("texto", "")))


func _al_abrir_caja(d: Dictionary) -> void:
	var id := str(d.get("cajaId", ""))
	estacion.marca_abierta(id)
	var partes: PackedStringArray = []
	for b in d.get("botin", []):
		var ficha: Dictionary = NetworkManager.catalogo_objetos.get(str(b.get("id", "")), {})
		partes.append(tr("%d× %s") % [int(b.get("n", 1)), str(ficha.get("nombre", b.get("id", "")))])
	var quien := "Has encontrado" if str(d.get("porId", "")) == str(NetworkManager.local_player_id) \
		else str(d.get("por", "Alguien")) + tr(" ha encontrado")
	avisa(tr("📦 %s: %s") % [quien, ", ".join(partes)])
	# La has abierto tu: lo de dentro se abre al lado de tu mochila para
	# elegir (las tarjetas ya van dentro de la mochila).
	if str(d.get("porId", "")) == str(NetworkManager.local_player_id) and str(d.get("bolsaId", "")) != "":
		_revisa_bolsa(str(d["bolsaId"]))
