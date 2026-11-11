extends Node

# ============================================================
#  HUD LIMPIO
#
#  La pantalla, vacia. Lo que antes estaba siempre encima de la vista
#  -piloto, vision general, bodega, condensador, modulos, radar, panel del
#  IFCS, lista de eventos, contratos y una linea de estado con todas las
#  teclas- vive ahora en las pantallas de la cabina (MFDLienzo.gd), y aqui
#  solo aparece lo que hace falta EN ESE MOMENTO, y se va solo:
#
#    - AVISOS: la linea de estado es un aviso que entra, se lee y se
#      desvanece a los pocos segundos. Solo vuelve si CAMBIA lo que dice
#      (no si solo cambian sus numeros: la altura cambia cada tick y no es
#      noticia). Todo lo que pasa por ella queda en el REGISTRO de la
#      pantalla de avisos.
#    - IFCS (vista de fuera): el panel de vuelo aparece al tocar un mando
#      del IFCS, al acelerar fuerte o con la postcombustion, y se va.
#      En cabina no aparece: esta en la pantalla de VUELO.
#    - EVENTOS Y CONTRATOS: se enseñan cuando cambian, un rato.
#    - OBJETIVO: su panel solo mientras hay uno fijado y se vuela desde fuera.
#
#  [Mayús+I] trae de vuelta el HUD completo de antes (y lo vuelve a quitar), por
#  si se vuela desde fuera y se echa de menos algo.
# ============================================================

const DURA_AVISO := 4.5
const DURA_PANEL := 3.5
const DURA_LISTA := 8.0
const FUNDIDO := 0.8

var main: Node = null
var completo := false

var _hud: Control = null
var _paneles: Array = []
var _estado: Label = null
var _clave_estado := ""
var _t_estado := 0.0
var _t_ifcs := 0.0
var _firma_ifcs := ""
var _vel_antes := 0.0
var _t_eventos := 0.0
var _firma_eventos := ""
var _t_contratos := 0.0
var _firma_contratos := ""
var _noticia_antes := ""
var _cursor_antes := false
var _ayuda_dada := false


func setup(p_main: Node) -> void:
	main = p_main


func _ready() -> void:
	name = "HudLimpio"
	process_priority = 90
	_hud = main.get_node_or_null("CanvasLayer/HUD")
	for ruta in ["CanvasLayer/HUD/PilotPanel", "CanvasLayer/HUD/OverviewPanel", "CanvasLayer/HUD/CargoPanel",
			"CanvasLayer/HUD/ModulePanel"]:
		var n := main.get_node_or_null(ruta)
		if n:
			_paneles.append(n)
	_estado = main.get("hud_label")
	# La linea de estado deja de ser un panel con ayuda y pasa a ser un aviso
	# centrado y corto.
	if _estado:
		_estado.autowrap_mode = TextServer.AUTOWRAP_OFF
		_estado.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_estado.modulate.a = 0.0


func _unhandled_input(ev: InputEvent) -> void:
	# [I] a secas es la mochila (MochilaGlobal.gd); el HUD va con Mayús+I.
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_I and ev.shift_pressed:
		if main.get("current_hangar_node") != null or main.get("estacion_sesion") != null:
			return
		completo = not completo
		if _en_cabina():
			# En cabina todo eso ya esta en las pantallas: encima las tapaba.
			avisa_local("HUD completo en la vista de fuera [C] · en cabina va en las pantallas" if completo
				else "HUD limpio")
		else:
			avisa_local("HUD completo · [Mayús+I] para quitarlo" if completo else "HUD limpio · [Mayús+I] para verlo todo")
		get_viewport().set_input_as_handled()


func _en_cabina() -> bool:
	var cam = main.get("camera")
	return cam != null and cam.get("cockpit_mode") == true


func _a_pie() -> bool:
	return main.get("current_hangar_node") != null or (main.get("modo_a_pie") != null and main.modo_a_pie.a_pie()) 		or main.get("estacion_sesion") != null


func avisa_local(t: String) -> void:
	if _estado:
		_estado.text = t


func _process(delta: float) -> void:
	var cabina := _en_cabina()
	var ahora := Time.get_ticks_msec() / 1000.0
	# El HUD completo es para la vista de fuera: en cabina se montaba
	# encima de las pantallas que ya dicen lo mismo.
	var lleno := completo and not cabina

	# --- Paneles de siempre: solo con [Mayús+I] ---
	for p in _paneles:
		if is_instance_valid(p):
			p.visible = lleno
	var radar = main.get("radar")
	if radar:
		radar.visible = lleno
	var obj = main.get("target_lock_panel")
	if obj and obj.visible and cabina:
		obj.visible = false

	# --- La linea de estado, como aviso que se va ---
	if _estado:
		var clave := _sin_numeros(_estado.text)
		if clave != _clave_estado:
			_clave_estado = clave
			if _estado.text.strip_edges() != "":
				_t_estado = ahora
				_anota(_estado.text)
		var edad := ahora - _t_estado
		_estado.modulate.a = 1.0 if lleno else _alfa(edad, Ajustes.f("hud_aviso_s", DURA_AVISO))

	# --- Noticias: al registro ---
	var noticias = main.get("noticias")
	if noticias and noticias.has_method("en_pantalla"):
		var n: String = noticias.en_pantalla()
		if n != "" and n != _noticia_antes:
			_anota(n, Color(0.42, 0.95, 0.52))
		_noticia_antes = n
		_eventos(noticias, ahora, cabina)

	# --- Panel del IFCS (vista de fuera) ---
	var ih = main.get("ifcs_hud")
	var nave = main.get("local_ship_node")
	if ih and nave != null and is_instance_valid(nave):
		var i: Dictionary = nave.ifcs_estado
		var firma := "%s|%s|%s|%s|%s|%s" % [i.get("modo", ""), i.get("desacoplado", ""), i.get("gsafe", ""),
			i.get("crucero", ""), i.get("nivelar", ""), str(i.get("limitador", "")) + str(i.get("asistido", ""))]
		var vel := float(nave.get("current_speed"))
		var fc = main.get("flight_controls")
		var empuja := fc != null and (bool(fc.mandos.get("boost", false)) or absf(vel - _vel_antes) > 25.0 * delta)
		_vel_antes = vel
		if firma != _firma_ifcs or empuja:
			_firma_ifcs = firma
			_t_ifcs = ahora
		ih.set("panel_alfa", 1.0 if lleno else (0.0 if cabina else _alfa(ahora - _t_ifcs, Ajustes.f("hud_panel_s", DURA_PANEL))))

	# --- Contratos: las lineas del seguimiento, un rato al cambiar ---
	var seg = main.get("seguimiento_contratos")
	if seg and seg.has_method("lineas"):
		var firma_c := ""
		for l in seg.lineas():
			firma_c += _sin_numeros(str(l.get("texto", ""))) + "|"
		if firma_c != _firma_contratos:
			_firma_contratos = firma_c
			_t_contratos = ahora
		seg.set("lineas_alfa", 1.0 if lleno else (0.0 if cabina else _alfa(ahora - _t_contratos, Ajustes.f("hud_lista_s", DURA_LISTA))))

	# --- El cursor en cabina: se dice una vez al soltarlo ---
	var fc2 = main.get("flight_controls")
	var cursor: bool = fc2 != null and not bool(fc2.mouse_captured) and cabina and not _a_pie()
	if cursor and not _cursor_antes:
		avisa_local("Cursor libre: señala una pantalla y haz clic · [Tab] volver a volar")
	_cursor_antes = cursor

	if not _ayuda_dada and nave != null and is_instance_valid(nave) and ahora > 3.0:
		_ayuda_dada = true
		avisa_local("[C] cabina · [Tab] cursor para las pantallas · [H] levantarse · [I] mochila")


func _eventos(noticias: Node, ahora: float, cabina: bool) -> void:
	var lista = noticias.get("_lista_panel")
	if lista == null:
		return
	var firma := str(NetworkManager.eventos_abiertos().map(func(e): return str(e.get("id", e.get("titulo", "")))))
	if firma != _firma_eventos:
		_firma_eventos = firma
		_t_eventos = ahora
	var a := 1.0 if completo and not cabina else (0.0 if cabina else _alfa(ahora - _t_eventos, Ajustes.f("hud_lista_s", DURA_LISTA)))
	(lista as CanvasItem).modulate.a = a


# Opaco un rato y luego se desvanece.
static func _alfa(edad: float, dura: float) -> float:
	if edad < dura:
		return 1.0
	return clampf(1.0 - (edad - dura) / FUNDIDO, 0.0, 1.0)


static var _re_numeros: RegEx = null

static func _sin_numeros(t: String) -> String:
	if _re_numeros == null:
		_re_numeros = RegEx.new()
		_re_numeros.compile("[0-9.,:]+")
	return _re_numeros.sub(t, "#", true)


func _anota(t: String, col: Color = Color(0.93, 0.97, 1.0)) -> void:
	if main.has_method("anota"):
		main.anota(t, col)
