extends Node

# ============================================================
#  CHAT ENTRE PILOTOS
#
#  El servidor (server/chat.js) decide quien recibe que y guarda el
#  historial; aqui solo se escribe y se pinta.
#
#  [Intro] abre el campo; Intro con el campo vacio o [Esc] lo cierran. Con
#  el campo cerrado los mensajes se siguen viendo un rato y luego se
#  desvanecen: se lee de reojo mientras se vuela, sin que tape nada.
#
#  CANALES. Un solo registro con todo, cada canal con su color. Lo que se
#  escribe va al canal elegido (boton de la izquierda, o [Tab] en el campo):
#    local     el sistema entero
#    cerca     los de alrededor (5 km); sale tambien como bocadillo sobre
#              la nave o el piloto que habla
#    comercio  toda la galaxia, uno cada 30 s
#    privado   /p Nombre texto, y /r texto para responder al ultimo
#    grupo     tu escuadron, este donde este (/g texto); solo en el ciclo
#              de [Tab] si estas en uno
#    ayuda     toda la galaxia, para preguntar (/a texto). Los pilotos nuevos
#              llevan 🌱 y los que ya han ayudado a alguno, 🧭; el novato
#              agradece con /gracias Nombre (server/novato.js). Al piloto
#              nuevo se le abre el chat en este canal.
#
#  Pulsar un nombre en el registro prepara un privado a ese piloto.
#  Comandos: /p /r /l /cerca /com /g /ignorar /designorar /reportar /ayuda,
#  y los del escuadron y amigos (server/grupos.js, Escuadron.gd): /invitar
#  /aceptar /rechazar /salir /expulsar /lider /formar /ficha /amigo
#  /desamigo /amigos.
#
#  Al entrar llega el historial: lo dicho en el sistema y en comercio, y los
#  privados, con aviso de los que llegaron mientras no estabas.
# ============================================================

const CANALES := ["local", "cerca", "comercio", "ayuda", "grupo"]
const NOMBRES := {"local": "Local", "cerca": "Cerca", "comercio": "Comercio", "privado": "Privado", "grupo": "Escuadrón", "ayuda": "Ayuda"}
const COLORES := {
	"local": Color(0.86, 0.92, 0.95),
	"cerca": Color(0.6, 1.0, 0.65),
	"comercio": Color(1.0, 0.82, 0.4),
	"privado": Color(1.0, 0.6, 0.85),
	"grupo": Color(0.45, 0.78, 1.0),
	"ayuda": Color(0.55, 1.0, 0.85),
	"sistema": Color(0.62, 0.68, 0.72),
}
const MAX_MENSAJES := 200
const LARGO_MAX := 300
# Con el campo cerrado, cuanto se ve el registro tras el ultimo mensaje.
const VISIBLE_S := 12.0
const FUNDIDO_S := 2.0
const BOCADILLO_S := 7.0

## Los pone MainManager: para los avisos grandes y para los bocadillos.
var noticias = null
var main = null

var canal: String = "local"
var abierto: bool = false
var ultimo_privado: String = ""     # a quien responde /r
var ignorados: Array = []
var en_grupo := false                # si no, [Tab] se salta el canal del escuadron

var _mensajes: Array = []           # {canal, de, texto, t, para?, sistema?}
var _vistos: Dictionary = {}        # para no repetir lo que llega dos veces
var _ultimo_t: float = -100.0
var _avisado_buzon := false
var _canal_novato_puesto := false

var _capa: CanvasLayer
var _panel: PanelContainer
var _estilo: StyleBoxFlat
var _registro: RichTextLabel
var _fila: HBoxContainer
var _boton_canal: Button
var _campo: LineEdit


func _ready() -> void:
	_monta()
	NetworkManager.chat.connect(_al_recibir)
	NetworkManager.chat_historial.connect(_al_historial)
	NetworkManager.chat_error.connect(func(motivo): _linea_sistema(motivo))
	NetworkManager.chat_ignorados.connect(func(lista): ignorados = lista)
	NetworkManager.social_aviso.connect(_linea_sistema)
	NetworkManager.grupo.connect(func(g):
		en_grupo = g is Dictionary
		if not en_grupo and canal == "grupo":
			canal = "local"
			_pinta_canal())
	NetworkManager.expulsado.connect(func(motivo):
		_linea_sistema("⛔ " + motivo)
		if noticias:
			noticias.anuncia("⛔ " + motivo))
	# El piloto nuevo empieza en el canal Ayuda, con una linea que lo explica (una vez).
	NetworkManager.novato.connect(func(d):
		var e = d.get("estado")
		if _canal_novato_puesto or not (e is Dictionary) or not bool(e.get("novato", false)):
			return
		_canal_novato_puesto = true
		canal = "ayuda"
		_pinta_canal()
		_linea_sistema("🌱 Eres piloto nuevo. El canal Ayuda llega a toda la galaxia: pregunta lo que quieras ([Intro] y escribe). "
			+ tr("Si alguien te ayuda, /gracias Nombre.")))
	# Otro sistema, otra conversacion local: se pide su historial.
	NetworkManager.system_changed.connect(func(_id, nombre):
		_linea_sistema(tr("— Entras en ") + str(nombre) + " —")
		NetworkManager.send_json({"type": "c_chat_historial", "canal": "local"}))


# ---------------------------------------------------------------- interfaz

func _monta() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 6
	add_child(_capa)
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 12
	_panel.offset_right = 492
	_panel.offset_top = -330
	_panel.offset_bottom = -64
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_estilo = StyleBoxFlat.new()
	_estilo.bg_color = Color(0.02, 0.04, 0.06, 0.0)
	_estilo.border_color = Color(0.4, 0.7, 0.9, 0.0)
	_estilo.set_border_width_all(1)
	_estilo.set_corner_radius_all(6)
	_estilo.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", _estilo)
	_panel.theme = UIStyle.build_theme()
	_capa.add_child(_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(col)

	_registro = RichTextLabel.new()
	_registro.bbcode_enabled = true
	_registro.scroll_following = true
	_registro.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_registro.add_theme_font_size_override("normal_font_size", 14)
	_registro.add_theme_font_size_override("bold_font_size", 14)
	_registro.add_theme_constant_override("outline_size", 4)
	_registro.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_registro.meta_clicked.connect(_al_pulsar_nombre)
	# Cerrado no captura el raton: no puede robarle clics a la cabina.
	_registro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_registro)

	_fila = HBoxContainer.new()
	UIStyle.modal(_fila)
	_fila.add_theme_constant_override("separation", 6)
	col.add_child(_fila)
	_boton_canal = Button.new()
	_boton_canal.custom_minimum_size = Vector2(96, 0)
	_boton_canal.focus_mode = Control.FOCUS_NONE
	_boton_canal.pressed.connect(func(): _siguiente_canal())
	_fila.add_child(_boton_canal)
	_campo = LineEdit.new()
	_campo.max_length = Ajustes.i("chat_largo_max", LARGO_MAX) + 40
	_campo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_campo.placeholder_text = "Escribe…   [Tab] canal · /ayuda"
	_campo.text_submitted.connect(_al_enviar)
	# Que Intro mande y siga escribiendo (en 4.4+ por defecto deja de editar).
	_campo.set("keep_editing_on_text_submit", true)
	_campo.gui_input.connect(_al_teclear)
	_fila.add_child(_campo)
	_pinta_canal()
	_cierra()


func _process(_delta: float) -> void:
	# Cerrado, el registro se desvanece al rato del ultimo mensaje.
	var a := 1.0
	if not abierto:
		var pasado := Time.get_ticks_msec() / 1000.0 - _ultimo_t
		a = clampf(1.0 - (pasado - Ajustes.f("chat_visible_s", VISIBLE_S)) / FUNDIDO_S, 0.0, 1.0)
	_registro.modulate.a = a


func _unhandled_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey and evento.pressed and not evento.echo):
		return
	if evento.keycode == KEY_ENTER or evento.keycode == KEY_KP_ENTER:
		var foco := get_viewport().gui_get_focus_owner()
		if foco is LineEdit or foco is TextEdit:
			return
		# Abierto pero sin foco (un clic en otra parte): Intro lo recupera.
		if abierto:
			_campo.grab_focus()
		else:
			abre()
		get_viewport().set_input_as_handled()


func abre(prefijo: String = "") -> void:
	abierto = true
	_fila.visible = true
	# Casi opaco al escribir: translucido se leia mal sobre las pantallas.
	_estilo.bg_color.a = 0.92
	_estilo.border_color.a = 0.5
	_registro.mouse_filter = Control.MOUSE_FILTER_STOP
	_campo.text = prefijo
	_campo.grab_focus()
	_campo.caret_column = prefijo.length()


func _cierra() -> void:
	abierto = false
	_fila.visible = false
	_estilo.bg_color.a = 0.0
	_estilo.border_color.a = 0.0
	_registro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_campo.release_focus()
	# Que no desaparezca de golpe lo que se estaba leyendo.
	_ultimo_t = maxf(_ultimo_t, Time.get_ticks_msec() / 1000.0 - Ajustes.f("chat_visible_s", VISIBLE_S) + 3.0)


func _al_teclear(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed):
		return
	if e.keycode == KEY_ESCAPE:
		_campo.accept_event()
		_cierra()
	elif e.keycode == KEY_TAB:
		_campo.accept_event()
		_siguiente_canal()


func _siguiente_canal() -> void:
	canal = CANALES[(CANALES.find(canal) + 1) % CANALES.size()]
	if canal == "grupo" and not en_grupo:
		canal = CANALES[0]
	_pinta_canal()


func _pinta_canal() -> void:
	_boton_canal.text = NOMBRES[canal]
	_boton_canal.add_theme_color_override("font_color", COLORES[canal])


func _al_pulsar_nombre(meta) -> void:
	var nombre := str(meta)
	if nombre != "" and nombre != NetworkManager.piloto_nombre:
		abre(tr("/p ") + nombre + " ")


# ---------------------------------------------------------------- enviar

func _al_enviar(texto: String) -> void:
	var t := texto.strip_edges()
	if t == "":
		_cierra()
		return
	_campo.text = ""
	if t.begins_with("/"):
		_comando(t)
	else:
		_manda(canal, t)
	# Intro manda y deja el campo abierto: se suele contestar seguido.


func _manda(c: String, texto: String, para: String = "") -> void:
	var d := {"type": "c_chat", "canal": c, "texto": texto}
	if para != "":
		d["para"] = para
	NetworkManager.send_json(d)


func _comando(t: String) -> void:
	var partes := t.split(" ", false, 2)
	var cmd := partes[0].to_lower()
	var resto := t.substr(partes[0].length()).strip_edges()
	match cmd:
		"/p", "/w", "/privado":
			var trozos := resto.split(" ", false, 1)
			if trozos.size() < 2:
				_linea_sistema("Uso: /p Nombre mensaje")
				return
			_manda("privado", trozos[1], trozos[0])
		"/r":
			if ultimo_privado == "":
				_linea_sistema("Nadie te ha escrito todavía.")
			elif resto == "":
				abre(tr("/p ") + ultimo_privado + " ")
			else:
				_manda("privado", resto, ultimo_privado)
		"/l", "/local", "/cerca", "/c", "/com", "/comercio", "/g", "/grupo", "/e", "/a", "/preguntar":
			var c: String = {"/l": "local", "/local": "local", "/cerca": "cerca", "/c": "cerca",
				"/com": "comercio", "/comercio": "comercio", "/g": "grupo", "/grupo": "grupo", "/e": "grupo",
				"/a": "ayuda", "/preguntar": "ayuda"}[cmd]
			if resto == "":
				canal = c
				_pinta_canal()
			else:
				_manda(c, resto)
		"/ignorar", "/designorar":
			if resto == "":
				_linea_sistema(tr("Ignorados: ") + (", ".join(ignorados) if not ignorados.is_empty() else "nadie"))
				return
			NetworkManager.send_json({"type": "c_chat_ignorar", "nombre": resto, "si": cmd == "/ignorar"})
			_linea_sistema(("Ya no verás a " if cmd == "/ignorar" else "Vuelves a ver a ") + resto + ".")
		"/reportar":
			if resto == "":
				_linea_sistema("Uso: /reportar Nombre")
				return
			NetworkManager.send_json({"type": "c_chat_reportar", "nombre": resto, "canal": canal})
		"/invitar", "/expulsar", "/lider", "/ficha", "/amigo", "/desamigo":
			if resto == "":
				_linea_sistema(tr("Uso: ") + cmd + tr(" Nombre"))
				return
			var tipo: String = {"/invitar": "c_grupo_invitar", "/expulsar": "c_grupo_expulsar",
				"/lider": "c_grupo_lider", "/ficha": "c_ficha", "/amigo": "c_amigo", "/desamigo": "c_amigo"}[cmd]
			var d := {"type": tipo, "nombre": resto}
			if cmd == "/amigo" or cmd == "/desamigo":
				d["si"] = cmd == "/amigo"
			NetworkManager.send_json(d)
		"/aceptar", "/rechazar":
			NetworkManager.send_json({"type": "c_grupo_responder", "si": cmd == "/aceptar"})
		"/salir":
			NetworkManager.send_json({"type": "c_grupo_salir"})
		"/formar":
			# Sin argumento alterna (el lider) o vuelve a la V (un miembro).
			var d := {"type": "c_grupo_formacion"}
			if resto in ["si", "sí", "on"]:
				d["si"] = true
			elif resto in ["no", "off"]:
				d["si"] = false
			NetworkManager.send_json(d)
		"/amigos":
			NetworkManager.send_json({"type": "c_amigos"})
			if main and main.get("escuadron"):
				main.escuadron.abre_panel()
		"/comerciar", "/darcaja", "/permiso", "/quitapermiso", "/cargaen":
			# Comercio entre pilotos (server/comercio.js, Intercambio.gd).
			if resto == "":
				_linea_sistema(tr("Uso: ") + cmd + tr(" Nombre"))
				return
			var tipo: String = {"/comerciar": "c_trade_propone", "/darcaja": "c_caja_da", "/permiso": "c_bodega_permiso",
				"/quitapermiso": "c_bodega_permiso", "/cargaen": "c_caja_a_bodega_ajena"}[cmd]
			var d := {"type": tipo, "nombre": resto}
			if cmd == "/permiso" or cmd == "/quitapermiso":
				d["si"] = cmd == "/permiso"
			NetworkManager.send_json(d)
		"/cancelar":
			NetworkManager.send_json({"type": "c_trade_cancela"})
		"/gracias":
			# Un piloto nuevo agradece la ayuda de un veterano (server/novato.js).
			if resto == "":
				_linea_sistema("Uso: /gracias Nombre (si eres nuevo, para agradecer a quien te ha ayudado)")
				return
			NetworkManager.send_json({"type": "c_novato_gracias", "nombre": resto})
		"/contenedores", "/escoltas":
			# Fase 4 (Misiones.gd): el panel [F7] en su pestaña.
			if main and main.get("misiones"):
				main.misiones.abre_panel(0 if cmd == "/contenedores" else 1)
		"/soltar":
			if resto == "":
				_linea_sistema("Uso: /soltar K123 (el id del contenedor ajeno que llevas; míralo en [F7])")
				return
			NetworkManager.send_json({"type": "c_drop_container", "id": resto.to_upper()})
		"/clave":
			var kc := resto.split(" ", false, 1)
			if kc.size() < 2:
				_linea_sistema("Uso: /clave K123 1234-AB (abre un contenedor que llevas o que tienes delante)")
				return
			NetworkManager.send_json({"type": "c_container_clave", "id": kc[0].to_upper(), "clave": kc[1]})
		_:
			_linea_sistema("Ayuda: /a texto pregunta a toda la galaxia (🌱 piloto nuevo · 🧭 ha ayudado a nuevos) · /gracias Nombre: si eres nuevo, agradece a quien te ayudó.")
			_linea_sistema("[Tab] cambia de canal (local, cerca, comercio, ayuda, escuadrón). /p Nombre texto: privado · "
				+ tr("/r texto: responder · /l /cerca /com /g texto: a ese canal sin cambiar · ")
				+ tr("/ignorar Nombre · /designorar Nombre · /reportar Nombre. Pulsa un nombre para escribirle."))
			_linea_sistema("Escuadrón: /invitar Nombre · /aceptar · /rechazar · /salir · /expulsar Nombre · "
				+ tr("/lider Nombre · /formar. Pilotos: /ficha Nombre · /amigo Nombre · /desamigo Nombre · /amigos [F6]."))
			_linea_sistema("Comercio: /comerciar Nombre (intercambio a menos de 50 m o en la misma ciudad) · /cancelar · "
				+ tr("/darcaja Nombre (la caja en brazos, a pie y al lado) · /permiso Nombre · /quitapermiso Nombre · ")
				+ tr("/cargaen Nombre (la caja en brazos, a su bodega, con su permiso)."))
			_linea_sistema("Misiones [F7]: /contenedores (tu carga perdida: GPS y clave) · /soltar K123 · /clave K123 1234-AB · "
				+ tr("/escoltas (pedir o aceptar escolta). Contratos de escuadrón y convoyes: en la terminal de un puesto."))


# ---------------------------------------------------------------- recibir

func _al_recibir(m: Dictionary) -> void:
	if _anota(m):
		_repinta()
	var c := str(m.get("canal", ""))
	var de := str(m.get("de", ""))
	if c == "privado" and de != NetworkManager.piloto_nombre:
		ultimo_privado = de
		if not abierto and noticias:
			noticias.anuncia("✉ " + de + ": " + str(m.get("texto", "")))
	elif c == "privado" and bool(m.get("enBuzon", false)):
		_linea_sistema(str(m.get("para", "")) + tr(" no está conectado: lo verá al entrar."))
	if c == "cerca" or c == "local":
		_bocadillo(str(m.get("deId", "")), str(m.get("texto", "")))


func _al_historial(info: Dictionary) -> void:
	var nuevos := 0
	for m in info.get("mensajes", []):
		if m is Dictionary:
			var copia: Dictionary = m.duplicate()
			copia["canal"] = str(info.get("canal", copia.get("canal", "")))
			if _anota(copia):
				nuevos += 1
	if nuevos > 0:
		_repinta()
	# Los privados que llegaron con el piloto fuera: un aviso, una vez.
	if str(info.get("canal", "")) == "privado" and int(info.get("nuevos", 0)) > 0 and not _avisado_buzon:
		_avisado_buzon = true
		var de: Array = info.get("de", [])
		var texto := tr("✉ Tienes %d mensaje%s de %s") % [int(info["nuevos"]),
			"" if int(info["nuevos"]) == 1 else "s", ", ".join(de)]
		_linea_sistema(texto + tr(". /r para responder."))
		if noticias:
			noticias.anuncia(texto)
		if not de.is_empty():
			ultimo_privado = str(de[-1])


## Mete un mensaje en el registro. False si ya estaba.
func _anota(m: Dictionary) -> bool:
	var clave := tr("%s|%s|%s|%s") % [m.get("canal", ""), m.get("de", ""), m.get("t", ""), m.get("texto", "")]
	if _vistos.has(clave):
		return false
	_vistos[clave] = true
	_mensajes.append(m)
	# Por hora del servidor: el historial llega despues que lo que ya estaba en vivo.
	_mensajes.sort_custom(func(a, b): return float(a.get("t", 0)) < float(b.get("t", 0)))
	while _mensajes.size() > MAX_MENSAJES:
		var fuera: Dictionary = _mensajes.pop_front()
		_vistos.erase("%s|%s|%s|%s" % [fuera.get("canal", ""), fuera.get("de", ""), fuera.get("t", ""), fuera.get("texto", "")])
	_ultimo_t = Time.get_ticks_msec() / 1000.0
	return true


func _linea_sistema(texto: String) -> void:
	if texto == "":
		return
	_anota({"canal": "sistema", "de": "", "texto": texto,
		"t": Time.get_unix_time_from_system() * 1000.0 + NetworkManager.reloj_servidor_ms})
	_repinta()


func _repinta() -> void:
	var b := PackedStringArray()
	for m in _mensajes:
		b.append(_formato(m))
	_registro.text = "\n".join(b)


func _formato(m: Dictionary) -> String:
	var c := str(m.get("canal", "local"))
	var color: Color = COLORES.get(c, COLORES["local"])
	# La hora del jugador, no la UTC: el desfase viene en minutos.
	var zona := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var hora := Time.get_datetime_dict_from_unix_time(int(float(m.get("t", 0)) / 1000.0) + zona)
	var reloj := tr("%02d:%02d") % [hora.hour, hora.minute]
	var texto := _escapa(str(m.get("texto", "")))
	if c == "sistema":
		return tr("[color=#%s][i]%s  %s[/i][/color]") % [color.to_html(false), reloj, texto]
	var de := str(m.get("de", ""))
	var quien := tr("[url=%s][b]%s[/b][/url]") % [_escapa(de), _escapa(de)]
	# 🌱 piloto nuevo, 🧭 ha ayudado a alguno (server/novato.js).
	if bool(m.get("novato", false)):
		quien = "🌱" + quien
	elif bool(m.get("guia", false)):
		quien = "🧭" + quien
	if c == "privado" and de == NetworkManager.piloto_nombre:
		var para := str(m.get("para", ""))
		quien = tr("a [url=%s][b]%s[/b][/url]") % [_escapa(para), _escapa(para)]
	return tr("[color=#%s]%s [%s] %s: %s[/color]") % [color.to_html(false), reloj, NOMBRES.get(c, c), quien, texto]


func _escapa(t: String) -> String:
	return t.replace("[", "[lb]")


# ---------------------------------------------------------------- bocadillos

## Lo dicho por alguien cercano, flotando sobre su nave o sobre el piloto si
## va a pie. Un bocadillo por piloto: el nuevo sustituye al anterior.
func _bocadillo(id: String, texto: String) -> void:
	if main == null or id == "" or id == NetworkManager.local_player_id:
		return
	var nave = main.active_ships.get(id)
	if nave == null or not is_instance_valid(nave):
		return
	var sobre: Node3D = nave
	# Por encima del nombre de la nave, que ya esta donde no lo tapa el casco.
	var rotulo = nave.get("name_label")
	var alto: float = (rotulo.position.y + 2.5) if rotulo else 6.0
	if nave.get("avatar_a_pie") and nave.avatar_a_pie.visible:
		sobre = nave.avatar_a_pie
		alto = 2.4
	# Fuera YA, no al final del fotograma: si el viejo sigue ahi, el nuevo no
	# puede llamarse igual, Godot le pone otro nombre y el siguiente mensaje ya
	# no lo encuentra (se quedaban dos frases encimadas).
	for lado in [nave, nave.get("avatar_a_pie")]:
		var viejo = lado.get_node_or_null("BocadilloChat") if lado else null
		if viejo:
			lado.remove_child(viejo)
			viejo.queue_free()
	var l := Label3D.new()
	l.name = "BocadilloChat"
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0012
	l.font_size = 26
	l.outline_size = 8
	l.width = 420
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 0.92)
	l.text = texto if texto.length() <= 120 else texto.substr(0, 117) + "…"
	l.position = Vector3(0, alto, 0)
	sobre.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(Ajustes.f("chat_bocadillo_s", BOCADILLO_S))
	tw.tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(l.queue_free)
