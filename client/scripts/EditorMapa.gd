extends CanvasLayer

# ============================================================
#  EL EDITOR DE MAPA (solo admins)
#
#  F10 lo abre y lo cierra, si el servidor dijo que este piloto es admin (server/admins.js) y no se
#  esta dentro de una estacion abandonada. Con el abierto:
#
#    Camara libre   boton derecho + raton para mirar, WASD para moverse, Q/E bajar/subir,
#                   Mayus mas rapido. Soltar el boton derecho devuelve el raton.
#    Elegir         clic en un objeto: los colocados con el editor y las piezas fijas del juego.
#                   Mayus o Ctrl + clic añade o quita de la seleccion; arrastrar en vacio elige con un
#                   recuadro (lo que quede entero dentro). Con varios, el manipulador mueve, gira y
#                   escala el grupo entero alrededor de su centro, y se deshace de una vez.
#    Manipular      W mover, E girar, R escalar/estirar (con el boton derecho suelto); arrastrar
#                   las asas. Ctrl ajusta a la rejilla (0,25 m) y a 15 grados. G ejes locales/marco.
#    Colocar        elegir algo del catalogo (izquierda) y clic donde ponerlo; con Mayus se siguen
#                   poniendo. Esc cancela.
#    Borrar         Supr (una pieza fija se oculta). Ctrl+D duplica (tambien las piezas del juego: la
#                   copia es un objeto del editor, fuente 'copia'). F enfoca.
#    Deshacer       Ctrl+Z / Ctrl+Y. Los puntos de guardado, en la barra de abajo.
#    Taller         "Taller de diseños" abre un banco flotante: se añaden formas (pestaña Formas), se
#                   mueven, estiran y pintan igual, y se guardan con nombre en "Mis diseños", desde
#                   donde se colocan como cualquier otro objeto.
#
#  Lo que se ve lo dibuja MapaEditado.gd, para todos. Esto solo manda ordenes al servidor
#  (NetworkManager.send_editor_op) y aplica en local, mientras se arrastra, lo que va a pedir.
# ============================================================

const GIZMO := preload("res://scripts/EditorGizmo.gd")
const ICONOS := preload("res://scripts/DecoIconos.gd")
const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const UI := preload("res://scripts/UIStyle.gd")
const MapaEditadoRutas := preload("res://scripts/MapaEditado.gd")

const REJILLA := 0.25                # metros de persona
const PASO_GIRO := deg_to_rad(15.0)
const VEL_CAMARA := 6.0              # metros de persona por segundo
const SENSIBILIDAD := 0.004

var activo := false
var _cam: Camera3D
var _cam_antes: Camera3D
var _mirando := false
var _gizmo: Node3D
var _locales := true
var _sel := {}                       # {tipo: obj|fija, marco, id, clave, nodo}: la principal
var _extra: Array = []               # el resto de la seleccion, con la misma forma que _sel
var _recuadro := {}                  # eligiendo con un recuadro: {desde, suma}
var _recuadro_ui: Panel
var _marcas: MeshInstance3D          # las cajas de lo elegido, cuando hay varios
var _espera_dup := 0                 # pedido de un duplicado: lo que llegue de el se elige
var _dup_ids: Array = []
var _dup_primero := false
var _arrastre := {}
var _colocar := {}                   # {base: Dictionary, fantasma: Node3D}
var _espera_id := 0                  # pedido de un crea: al llegar, se elige lo creado
var _elige_al_crear := ""
var _pendiente := {}                 # cambios del inspector esperando a mandarse
var _t_pendiente := 0.0

# Interfaz
var _raiz: Control
var _estado: Label
var _catalogo: TabContainer
var _categorias: GridContainer
var _grupo_categorias := ButtonGroup.new()
var _listas := {}
var _busca: LineEdit
var _inspector: VBoxContainer
var _titulo_sel: Label
var _detalle: VBoxContainer          # lo del inspector que solo vale con un objeto elegido
var _campos := {}
var _piezas: OptionButton
var _color: ColorPickerButton
var _sliders := {}
var _props_caja: VBoxContainer
var _puntos_ventana: Window
var _puntos_lista: ItemList
var _puntos_nombre: LineEdit
var _confirma: ConfirmationDialog
var _pila_lbl: Label
var _pinta_inspector_en_curso := false
# El taller de diseños: un banco flotante delante de la camara donde se arma un objeto con formas.
var _taller: Node3D = null
var _taller_id := ""                 # el diseño que se esta editando ("" = uno nuevo)
var _taller_panel: PanelContainer
var _taller_nombre: LineEdit
var _espera_diseno := 0


func _ready() -> void:
	name = "EditorMapa"
	layer = 30
	_monta_interfaz()
	_raiz.visible = false
	var red := _red()
	if red != null:
		red.editor_result.connect(_al_resultado)
		red.editor_puntos.connect(_al_puntos)
		red.deco_catalogo_recibido.connect(_rellena_deco)
		red.editor_disenos_cambio.connect(_rellena_disenos)
		red.editor_admin.connect(_al_saber_admin)
	var me := _me()
	if me != null:
		me.objeto_cambiado.connect(_al_objeto_cambiado)


func _red() -> Node:
	return get_node_or_null("/root/NetworkManager")


func _me() -> Node:
	return get_node_or_null("/root/MapaEditado")


func _main() -> Node:
	return get_node_or_null("/root/Main")


# ------------------------------------------------------------
#  Abrir y cerrar
# ------------------------------------------------------------

func puede_abrir() -> bool:
	var red := _red()
	if red == null or not bool(red.get("es_admin")):
		return false
	var main := _main()
	# En las estaciones abandonadas no se edita.
	if main != null and main.get("estacion_sesion") != null:
		return false
	return true


var _quiere_abrir := false


func alterna() -> void:
	if activo:
		cierra()
	elif puede_abrir():
		abre()
	else:
		# Quiza lo acaban de hacer admin (la app del mando edita admins.json en caliente): se pregunta.
		var red := _red()
		var main := _main()
		if red != null and bool(red.get("is_connected_to_host")) and (main == null or main.get("estacion_sesion") == null):
			_quiere_abrir = true
			red.send_editor("soy_admin")
		_aviso_hud("🛠 El editor de mapa es solo para admins, y no dentro de una estación abandonada")


func _al_saber_admin(admin: bool) -> void:
	if not _quiere_abrir:
		return
	_quiere_abrir = false
	if admin and puede_abrir():
		abre()


func _aviso_hud(t: String) -> void:
	var main := _main()
	if main != null and main.get("hud_label") != null:
		main.hud_label.text = t


func abre() -> void:
	if activo:
		return
	activo = true
	_cam_antes = get_viewport().get_camera_3d()
	set_meta("raton_antes", int(Input.mouse_mode))
	_cam = Camera3D.new()
	_cam.name = "CamaraEditor"
	_cam.far = 60000.0
	_cam.near = 0.05
	get_tree().root.add_child(_cam)
	if _cam_antes != null:
		_cam.global_transform = _cam_antes.global_transform
		_cam.fov = _cam_antes.fov
	_endereza()
	_cam.current = true
	_gizmo = GIZMO.new()
	_gizmo.name = "GizmoEditor"
	get_tree().root.add_child(_gizmo)
	_gizmo.visible = false
	_marcas = MeshInstance3D.new()
	_marcas.name = "MarcasEditor"
	_marcas.mesh = ImmediateMesh.new()
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(1.0, 0.7, 0.2)
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.no_depth_test = true
	mm.render_priority = 90
	_marcas.material_override = mm
	_marcas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().root.add_child(_marcas)
	_congela_juego(true)
	_raiz.visible = true
	if _me() != null:
		_me().muestra_ayudas(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_rellena_deco()
	_rellena_disenos()
	_red().send_editor("puntos")
	_dice("Editor abierto. Botón derecho + WASD para moverte; clic para elegir (Mayús+clic o recuadro: varios).")


func cierra() -> void:
	if not activo:
		return
	_manda_pendiente()
	_cancela_colocar()
	_deselecciona()
	_cierra_taller()
	activo = false
	if is_instance_valid(_cam):
		_cam.queue_free()
	if is_instance_valid(_cam_antes):
		_cam_antes.current = true
	if is_instance_valid(_gizmo):
		_gizmo.queue_free()
	if is_instance_valid(_marcas):
		_marcas.queue_free()
	_termina_recuadro()
	_congela_juego(false)
	_mirando = false
	_arrastre = {}
	var foco := get_viewport().gui_get_focus_owner()
	if foco != null:
		foco.release_focus()
	_raiz.visible = false
	if _me() != null:
		_me().muestra_ayudas(false)
	# El raton vuelve a como estaba antes de abrir el editor (capturado en vuelo o a pie).
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = int(get_meta("raton_antes", Input.MOUSE_MODE_VISIBLE)) as Input.MouseMode


# Mientras se edita, ni la nave ni el piloto hacen caso de las teclas.
func _congela_juego(si: bool) -> void:
	var main := _main()
	if main == null:
		return
	var fc = main.get("flight_controls")
	if fc != null and is_instance_valid(fc):
		if si:
			set_meta("fc_antes", fc.is_enabled)
			fc.is_enabled = false
		else:
			fc.is_enabled = bool(get_meta("fc_antes", true))
	var modo = main.get("modo_a_pie")
	if modo != null and is_instance_valid(modo) and modo.has_method("a_pie") and modo.a_pie():
		var p = modo.piloto
		if p != null and is_instance_valid(p):
			p.usar_mando = si
			p.mando = Vector2.ZERO
	if not si and DisplayServer.get_name() != "headless":
		# Quien tenia el raton lo recupera la proxima vez que lo pida; a pie se captura.
		if modo != null and is_instance_valid(modo) and modo.has_method("a_pie") and modo.a_pie():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------
#  Entrada
# ------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F10:
		alterna()
		get_viewport().set_input_as_handled()
		return
	if not activo or not (event is InputEventKey):
		return
	# Escribiendo en un campo, las teclas son del campo.
	var foco := get_viewport().gui_get_focus_owner()
	if foco is LineEdit or foco is TextEdit:
		return
	var k := event as InputEventKey
	if k.pressed and not k.echo and not _mirando:
		match k.keycode:
			KEY_W:
				_pon_modo("mover")
			KEY_E:
				_pon_modo("girar")
			KEY_R:
				_pon_modo("escalar")
			KEY_G:
				_locales = not _locales
				_dice("Ejes " + ("del objeto" if _locales else "del marco"))
			KEY_DELETE:
				_borra()
			KEY_F:
				_enfoca()
			KEY_ESCAPE:
				if not _colocar.is_empty():
					_cancela_colocar()
				else:
					_deselecciona()
				get_viewport().set_input_as_handled()
			KEY_Z:
				if k.ctrl_pressed:
					_red().send_editor("rehacer" if k.shift_pressed else "deshacer")
			KEY_Y:
				if k.ctrl_pressed:
					_red().send_editor("rehacer")
			KEY_D:
				if k.ctrl_pressed:
					_duplica()
	# Todas las teclas son del editor mientras esta abierto.
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not activo:
		return
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_RIGHT:
			_mirando = b.pressed
			if DisplayServer.get_name() != "headless":
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if b.pressed else Input.MOUSE_MODE_VISIBLE
		elif b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_clic(b.position, b.shift_pressed, b.ctrl_pressed)
			else:
				_suelta(b.position)
		elif b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and _mirando:
			set_meta("vel", clampf(float(get_meta("vel", 1.0)) * (1.25 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8), 0.05, 200.0))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if _mirando:
			_mira(m.relative)
		elif not _recuadro.is_empty():
			_mueve_recuadro(m.position)
		elif not _arrastre.is_empty():
			_arrastra(m.position, m.ctrl_pressed)
		else:
			_pasa(m.position)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not activo or not is_instance_valid(_cam):
		return
	# Camara libre, siempre derecha respecto al "arriba" del sitio (en una ciudad es la normal del
	# planeta, no la y del mundo).
	var b := _cam.global_transform.basis
	if _mirando:
		var v := Vector3.ZERO
		if Teclas.pulsada(KEY_W): v -= b.z
		if Teclas.pulsada(KEY_S): v += b.z
		if Teclas.pulsada(KEY_A): v -= b.x
		if Teclas.pulsada(KEY_D): v += b.x
		if Teclas.pulsada(KEY_E): v += b.y
		if Teclas.pulsada(KEY_Q): v -= b.y
		var rapido := 5.0 if Teclas.pulsada(KEY_SHIFT) else 1.0
		_cam.global_position += v.normalized() * VEL_CAMARA * _unidad_aqui() * rapido * float(get_meta("vel", 1.0)) * delta
		if v != Vector3.ZERO:
			_endereza()                 # volando sobre un planeta, el "arriba" cambia
	# El manipulador, sobre lo elegido.
	# Con varios, en el centro del grupo y con los ejes del principal.
	if not _sel.is_empty() and is_instance_valid(_sel["nodo"]):
		_gizmo.visible = true
		var n: Node3D = _sel["nodo"]
		var ejes := n.global_transform if _locales else Transform3D(_marco_de_sel().global_transform.basis, n.global_position)
		_gizmo.coloca(Transform3D(ejes.basis, _centro_eleccion()), _cam)
	elif is_instance_valid(_gizmo):
		_gizmo.visible = false
	_pinta_marcas()
	# Un recuadro soltado encima de un panel no llega a _unhandled_input: se cierra aqui.
	if not _recuadro.is_empty() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_suelta(get_viewport().get_mouse_position())
	# El fantasma de lo que se va a colocar sigue al raton.
	if not _colocar.is_empty():
		# Con el raton sobre un panel, el fantasma se queda frente a la camara (centro de la pantalla).
		var pos_f := get_viewport().get_mouse_position()
		if get_viewport().gui_get_hovered_control() != null:
			pos_f = get_viewport().get_visible_rect().size * 0.5
		var h := _impacto(pos_f)
		var f: Node3D = _colocar["fantasma"]
		if not h.is_empty():
			f.visible = true
			var o := _objeto_para(h)
			var m: Node3D = h["marco"]["nodo"]
			f.global_transform = m.global_transform * _me().transformada(o)
		else:
			f.visible = false
	# Lo del inspector se manda cuando se deja de tocar.
	if not _pendiente.is_empty():
		_t_pendiente -= delta
		if _t_pendiente <= 0.0:
			_manda_pendiente()


# El "arriba" donde esta la camara: el del marco que la contiene (planeta, ciudad, hangar...) o la y
# del mundo en el espacio.
func _arriba() -> Vector3:
	if _me() != null:
		var m: Dictionary = _me().marco_en(_cam.global_position)
		if not m.is_empty() and str(m["tipo"]) != "sistema":
			var nodo := m["nodo"] as Node3D
			if str(m["tipo"]) == "planeta":
				# El nodo del planeta gira sobre su eje: su y es el polo, no la vertical del sitio.
				var radial := _cam.global_position - nodo.global_position
				if radial.length() > 0.001:
					return radial.normalized()
			return nodo.global_transform.basis.y.normalized()
	return Vector3.UP


# Quita el alabeo: la camara mira a donde miraba, con su horizonte recto.
func _endereza() -> void:
	var up := _arriba()
	var atras := _cam.global_transform.basis.z.normalized()
	if absf(atras.dot(up)) > 0.995:
		atras = (atras + _cam.global_transform.basis.y * 0.1).normalized()
	var der := up.cross(atras).normalized()
	_cam.global_transform = Transform3D(Basis(der, atras.cross(der), atras), _cam.global_position)


# Girar con el raton: la guiñada alrededor del "arriba", el cabeceo alrededor del eje derecho.
func _mira(rel: Vector2) -> void:
	var up := _arriba()
	var b := _cam.global_transform.basis
	b = Basis(up, -rel.x * SENSIBILIDAD) * b
	var nueva := Basis(b.x.normalized(), -rel.y * SENSIBILIDAD) * b
	# Sin pasar de la vertical.
	if absf((-nueva.z).normalized().dot(up)) < 0.985:
		b = nueva
	_cam.global_transform = Transform3D(b.orthonormalized(), _cam.global_position)
	_endereza()


func _unidad_aqui() -> float:
	if _me() == null:
		return 3.2
	var m: Dictionary = _me().marco_en(_cam.global_position)
	return float(m.get("unidad", 3.2)) if not m.is_empty() else 3.2


# ------------------------------------------------------------
#  Rayos
# ------------------------------------------------------------

func _rayo(pos: Vector2) -> Array:
	return [_cam.project_ray_origin(pos), _cam.project_ray_normal(pos)]


# Donde da el raton: {punto, normal, marco} o {} si no cae en ningun marco.
func _impacto(pos: Vector2) -> Dictionary:
	var r := _rayo(pos)
	var o: Vector3 = r[0]
	var d: Vector3 = r[1]
	var q := PhysicsRayQueryParameters3D.create(o, o + d * 50000.0)
	q.collide_with_areas = false
	var hit := get_viewport().world_3d.direct_space_state.intersect_ray(q)
	var p: Vector3
	var n := Vector3.ZERO
	if hit.is_empty():
		# Sin nada delante: el suelo del sitio (el plano y=0 de su marco) si lo hay a mano y, si no,
		# a unos pasos de la camara.
		p = o + d * 4.0 * _unidad_aqui()
		var mc: Dictionary = _me().marco_en(o) if _me() != null else {}
		if not mc.is_empty() and str(mc["tipo"]) in ["ciudad", "hangar", "subte"]:
			var xf: Transform3D = (mc["nodo"] as Node3D).global_transform
			var inv := xf.affine_inverse()
			var lo: Vector3 = inv * o
			var ld: Vector3 = inv.basis * d
			if lo.y > 0.0 and ld.y < -1e-4:
				var t := -lo.y / ld.y
				var cand: Vector3 = xf * (lo + ld * t)
				if o.distance_to(cand) < 150.0 * _unidad_aqui():
					p = cand
					n = xf.basis.y.normalized()
	else:
		p = hit["position"]
		n = hit["normal"]
	var m: Dictionary = _me().marco_en(p) if _me() != null else {}
	if m.is_empty():
		return {}
	return {"punto": p, "normal": n, "marco": m}


# Lo que hay bajo el raton: el objeto del editor o la pieza fija mas cercana. Se mira contra los
# TRIANGULOS de cada malla (su caja solo filtra): una barandilla que rodea la plataforma tiene una caja
# enorme y hueca, y con cajas se elegia ella en vez de lo que habia dentro.
func _elige_en(pos: Vector2) -> Dictionary:
	var r := _rayo(pos)
	var o: Vector3 = r[0]
	var d: Vector3 = r[1]
	var mejor := {}
	var mejor_t := INF
	var me := _me()
	if me == null:
		return {}
	var todos: Dictionary = me.marcos()
	for clave in todos:
		var m: Dictionary = todos[clave]
		var mn: Node3D = m["nodo"]
		if not is_instance_valid(mn) or not mn.is_inside_tree() or not mn.is_visible_in_tree():
			continue
		# Objetos del editor. Ganan a una pieza del juego que este casi a la misma distancia (lo que se
		# coloca suele estar apoyado en algo): 30 cm de persona, en unidades del mundo.
		var margen := 0.3 * float(m.get("unidad", 1.0)) * mn.global_transform.basis.x.length()
		for id in m["objetos"]:
			var n: Node3D = m["objetos"][id]
			if not is_instance_valid(n):
				continue
			var t := _rayo_nodo(o, d, n)
			if t < INF:
				t = maxf(t - margen, 0.0)
			if t < mejor_t:
				mejor_t = t
				mejor = {"tipo": "obj", "marco": clave, "id": id, "nodo": n}
		# Del juego solo se editan las piezas de ciudades, hangares y subte: el planeta (terreno, nubes,
		# agua) y lo que hay en el espacio (naves, estaciones del servidor) no.
		if not (str(m["tipo"]) in ["ciudad", "hangar", "subte"]):
			continue
		# Lo que es de un marco anidado (el hangar dentro de la ciudad, el subte dentro del hangar) se
		# elige desde ese marco, no desde este.
		var dentro: Array = []
		for k2 in todos:
			var n2 = todos[k2]["nodo"]
			if k2 != clave and is_instance_valid(n2) and mn.is_ancestor_of(n2):
				dentro.append(n2)
		# Edificios y mobiliario de las ciudades: instancias de un MultiMesh.
		for v in mn.find_children("*", "MultiMeshInstance3D", true, false):
			var mmi := v as MultiMeshInstance3D
			if mmi.multimesh == null or mmi.multimesh.mesh == null or not mmi.is_visible_in_tree() or _es_del_editor(mmi, m):
				continue
			if dentro.any(func(x): return x.is_ancestor_of(mmi)):
				continue
			var ruta := str(mn.get_path_to(mmi))
			if ruta.contains("@") or not (ruta.begins_with("Edificios_") or ruta.begins_with("Mobiliario_")):
				continue
			for i in mmi.multimesh.instance_count:
				var xf := mmi.global_transform * mmi.multimesh.get_instance_transform(i)
				var t := _rayo_malla(o, d, xf, mmi.multimesh.mesh, mejor_t)
				if t < mejor_t:
					mejor_t = t
					mejor = {"tipo": "fija", "marco": clave, "clave": "%s/%s#%d" % [clave, ruta, i], "mmi": mmi, "instancia": i}
		# Piezas fijas: las mallas del marco que no son del editor.
		for v in mn.find_children("*", "MeshInstance3D", true, false):
			var mi := v as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree() or _es_del_editor(mi, m):
				continue
			if dentro.any(func(x): return x == mi or x.is_ancestor_of(mi)):
				continue
			# El suelo entero de una ciudad y sus siluetas de lejos son una sola malla: no son piezas.
			if str(mi.name) in ["Geometria", "Siluetas"]:
				continue
			var t := _rayo_malla(o, d, mi.global_transform, mi.mesh, mejor_t)
			if t < mejor_t:
				var pieza := _pieza_de(mi, mn)
				# La estructura (estaciones, galeria, tuneles) tapa igual, pero no se elige: moverla
				# dejaria su colision atras.
				if pieza == null:
					continue
				if pieza.has_meta(MapaEditadoRutas.ESTRUCTURA):
					mejor_t = t
					mejor = {}
					continue
				var ruta := MapaEditadoRutas.ruta_de(mn, pieza)
				if ruta == "":
					continue
				mejor_t = t
				mejor = {"tipo": "fija", "marco": clave, "clave": clave + "/" + ruta, "nodo": pieza}
		# Los textos del juego (rotulos, el numero de bahia pintado en el suelo...): no son mallas; su
		# caja basta, porque son planos.
		for v in mn.find_children("*", "Label3D", true, false):
			var l := v as Label3D
			if not l.is_visible_in_tree() or l.text == "" or _es_del_editor(l, m):
				continue
			if dentro.any(func(x): return x.is_ancestor_of(l)):
				continue
			var caja := l.get_aabb()
			# Un texto plano no tiene grosor: se le da un poco para que el rayo lo encuentre.
			caja = caja.grow(0.02)
			var t := _rayo_caja_xf(o, d, l.global_transform, caja, false)
			if t < mejor_t:
				var ruta := MapaEditadoRutas.ruta_de(mn, l)
				if ruta == "":
					continue
				mejor_t = t
				mejor = {"tipo": "fija", "marco": clave, "clave": clave + "/" + ruta, "nodo": l}
	return mejor


var _triangulos := {}                # Mesh -> TriangleMesh, para elegir con precision


# Distancia por el rayo hasta los triangulos de una malla (con su transformada en el mundo), o INF.
# `hasta`: si su caja ya queda mas lejos que lo mejor encontrado, ni se miran los triangulos.
func _rayo_malla(o: Vector3, d: Vector3, xf: Transform3D, mesh: Mesh, hasta: float = INF) -> float:
	var t_caja := _rayo_caja_xf(o, d, xf, mesh.get_aabb())
	if t_caja >= hasta or t_caja == INF:
		return INF
	var clave := mesh.get_instance_id()
	if not _triangulos.has(clave):
		_triangulos[clave] = mesh.generate_triangle_mesh()
	var tm: TriangleMesh = _triangulos[clave]
	if tm == null:
		return t_caja
	var inv := xf.affine_inverse()
	var hit: Dictionary = tm.intersect_ray(inv * o, inv.basis * d)
	if hit.is_empty():
		return INF
	return o.distance_to(xf * (hit["position"] as Vector3))


# Lo mismo para un objeto del editor: la malla mas cercana de las suyas; si no tiene (un cartel, una
# luz sin su bola), su caja.
func _rayo_nodo(o: Vector3, d: Vector3, n: Node3D) -> float:
	var t := INF
	var hay_malla := false
	var lista: Array = [n] if n is MeshInstance3D else []
	lista.append_array(n.find_children("*", "MeshInstance3D", true, false))
	for v in lista:
		var mi := v as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		hay_malla = true
		t = minf(t, _rayo_malla(o, d, mi.global_transform, mi.mesh, t))
	if not hay_malla:
		t = _rayo_caja(o, d, n, _me().caja_de(n))
	return t


func _es_del_editor(n: Node, m: Dictionary) -> bool:
	return (m["raiz"] as Node).is_ancestor_of(n) or (m["fisica"] as Node).is_ancestor_of(n) \
		or (_gizmo != null and _gizmo.is_ancestor_of(n))


# La pieza a la que pertenece una malla: la raiz del modelo instanciado que la contiene, o si el
# modelo es el propio marco (el hangar), el hijo directo del marco.
func _pieza_de(mi: Node, marco_nodo: Node3D) -> Node3D:
	# Un personaje (AvatarPersonaje: mecanicos, paseantes, vendedores) se elige entero, no una prenda.
	var a: Node = mi
	while a != null and a != marco_nodo:
		if a.has_method("viste_look"):
			return a as Node3D
		a = a.get_parent()
	var dueno := mi.owner
	if dueno != null and dueno != marco_nodo and marco_nodo.is_ancestor_of(dueno):
		return dueno as Node3D
	var n: Node = mi
	while n != null and n.get_parent() != marco_nodo:
		n = n.get_parent()
	return n as Node3D


# Distancia por el rayo hasta la caja de un nodo (en sus coordenadas), o INF.
static func _rayo_caja(o: Vector3, d: Vector3, n: Node3D, caja: AABB) -> float:
	return _rayo_caja_xf(o, d, n.global_transform, caja)


# `desde_dentro` false: si la camara esta dentro de la caja no cuenta (una sala, la galeria entera, las
# nubes de un planeta: rodean al que mira y taparian todo lo demas).
static func _rayo_caja_xf(o: Vector3, d: Vector3, xf: Transform3D, caja: AABB, desde_dentro: bool = true) -> float:
	if caja.size == Vector3.ZERO or absf(xf.basis.determinant()) < 1e-12:
		return INF
	var inv := xf.affine_inverse()
	var lo := inv * o
	var ld := inv.basis * d
	var t0 := 0.0
	var t1 := INF
	for i in 3:
		if absf(ld[i]) < 1e-9:
			if lo[i] < caja.position[i] or lo[i] > caja.end[i]:
				return INF
			continue
		var a := (caja.position[i] - lo[i]) / ld[i]
		var b := (caja.end[i] - lo[i]) / ld[i]
		if a > b:
			var tmp := a
			a = b
			b = tmp
		t0 = maxf(t0, a)
		t1 = minf(t1, b)
		if t0 > t1:
			return INF
	if t0 <= 0.0 and not desde_dentro:
		return INF
	var p := xf * (lo + ld * t0)
	return o.distance_to(p)


# ------------------------------------------------------------
#  Clic, arrastre y seleccion
# ------------------------------------------------------------

func _clic(pos: Vector2, mayus: bool, ctrl: bool = false) -> void:
	if not _colocar.is_empty():
		_coloca_aqui(pos)
		if not mayus:
			_cancela_colocar()
		return
	var suma := mayus or ctrl
	var r := _rayo(pos)
	var asa: String = _gizmo.asa_bajo(r[0], r[1]) if _gizmo.visible and not _sel.is_empty() and not suma else ""
	if asa != "":
		_empieza_arrastre(asa, pos)
		return
	var e := _elige_taller(pos) if _taller != null else _elige_en(pos)
	if e.is_empty():
		# En vacio: se empieza un recuadro (sin Mayus/Ctrl, lo de antes se suelta).
		if not suma:
			_deselecciona()
		_recuadro = {"desde": pos, "suma": suma}
	elif suma:
		_alterna_eleccion(e)
	else:
		_selecciona(e)


func _pasa(pos: Vector2) -> void:
	if _gizmo != null and _gizmo.visible:
		var r := _rayo(pos)
		_gizmo.resalta(_gizmo.asa_bajo(r[0], r[1]))


func _marco_de_sel() -> Node3D:
	# Para un objeto, su marco; para una pieza fija, su padre (su transformada es relativa a el).
	if _sel.is_empty():
		return null
	if _sel["tipo"] == "fija":
		return (_sel["nodo"] as Node3D).get_parent() as Node3D
	if _sel["tipo"] == "forma":
		return _taller
	return _me().marco(_sel["marco"])["raiz"]


# Todo lo elegido: la principal (la del inspector) y las demas.
func _elegidos() -> Array:
	if _sel.is_empty():
		return []
	var r: Array = [_sel]
	r.append_array(_extra)
	return r


# Lo que identifica una eleccion, para no elegir dos veces lo mismo.
func _clave_de(e: Dictionary) -> String:
	match str(e["tipo"]):
		"obj":
			return "obj:" + str(e["id"])
		"fija":
			return "fija:" + str(e["clave"])
	return "forma:%d" % (e["nodo"] as Node).get_instance_id()


# Antes de elegir algo: una pieza fija apunta como era, y una instancia de MultiMesh (no es un nodo)
# recibe un nodo apoderado que se mueve en su lugar.
func _prepara_eleccion(e: Dictionary) -> Dictionary:
	if e["tipo"] == "fija":
		_me().guarda_original(e["mmi"] if e.has("instancia") else e["nodo"], int(e.get("instancia", -1)))
	if e.has("instancia") and not is_instance_valid(e.get("nodo")):
		var mmi: MultiMeshInstance3D = e["mmi"]
		var ap := Node3D.new()
		ap.name = "_ApoderadoEditor"
		mmi.add_child(ap)
		ap.transform = mmi.multimesh.get_instance_transform(int(e["instancia"]))
		e["nodo"] = ap
	return e


func _suelta_eleccion(e: Dictionary) -> void:
	if e.has("instancia") and is_instance_valid(e.get("nodo")):
		(e["nodo"] as Node).queue_free()


func _selecciona(e: Dictionary) -> void:
	_manda_pendiente()
	for x in _elegidos():
		_suelta_eleccion(x)
	_extra = []
	_sel = _prepara_eleccion(e)
	_pinta_inspector()
	match str(e["tipo"]):
		"obj":
			_dice("Objeto " + str(e.get("id", "")))
		"fija":
			_dice("Pieza del juego: " + str(e["clave"]).get_slice("/", 1))
		_:
			_dice("Forma del taller")


# Mayus/Ctrl + clic: lo añade a la seleccion o, si ya estaba, lo quita.
func _alterna_eleccion(e: Dictionary) -> void:
	if _sel.is_empty():
		_selecciona(e)
		return
	_manda_pendiente()
	var k := _clave_de(e)
	if _clave_de(_sel) == k:
		_suelta_eleccion(_sel)
		_sel = {} if _extra.is_empty() else _extra.pop_front()
	else:
		var quitado := false
		for i in _extra.size():
			if _clave_de(_extra[i]) == k:
				_suelta_eleccion(_extra[i])
				_extra.remove_at(i)
				quitado = true
				break
		if not quitado:
			_extra.append(_prepara_eleccion(e))
	_arrastre = {}
	_pinta_inspector()
	_dice_eleccion()


# Añade sin quitar (el recuadro, las copias de un duplicado).
func _anade_eleccion(e: Dictionary) -> void:
	if _sel.is_empty():
		_sel = _prepara_eleccion(e)
		return
	var k := _clave_de(e)
	for x in _elegidos():
		if _clave_de(x) == k:
			return
	_extra.append(_prepara_eleccion(e))


func _dice_eleccion() -> void:
	var n := _elegidos().size()
	if n > 1:
		_dice("%d elegidos · Mayús/Ctrl+clic añade o quita · el manipulador mueve, gira o escala el grupo" % n)
	elif n == 1:
		_dice("1 elegido")
	else:
		_dice("Nada elegido")


func _deselecciona() -> void:
	_manda_pendiente()
	for x in _elegidos():
		_suelta_eleccion(x)
	_sel = {}
	_extra = []
	if is_instance_valid(_gizmo):
		_gizmo.visible = false
	_arrastre = {}
	_pinta_inspector()


# Lo que se mueve en local de una instancia de MultiMesh se copia a esa instancia.
func _sincroniza_instancia() -> void:
	for e in _elegidos():
		if e.has("instancia") and is_instance_valid(e.get("mmi")) and is_instance_valid(e.get("nodo")):
			(e["mmi"] as MultiMeshInstance3D).multimesh.set_instance_transform(int(e["instancia"]), (e["nodo"] as Node3D).transform)
			MapaEditadoRutas._arrastra_azotea(e["mmi"], int(e["instancia"]), (e["nodo"] as Node3D).transform)


# El centro del grupo elegido (con uno solo, su posicion).
func _centro_eleccion() -> Vector3:
	var suma := Vector3.ZERO
	var n := 0
	for e in _elegidos():
		if is_instance_valid(e.get("nodo")):
			suma += (e["nodo"] as Node3D).global_position
			n += 1
	return suma / float(n) if n > 0 else Vector3.ZERO


# La caja de algo elegido, en sus coordenadas: [transformada en el mundo, caja] ([] si no tiene).
func _caja_eleccion(e: Dictionary) -> Array:
	var n = e.get("nodo")
	if e.has("instancia"):
		var mmi: MultiMeshInstance3D = e["mmi"]
		if not is_instance_valid(mmi):
			return []
		var xf: Transform3D = (n as Node3D).global_transform if is_instance_valid(n) \
			else mmi.global_transform * mmi.multimesh.get_instance_transform(int(e["instancia"]))
		return [xf, mmi.multimesh.mesh.get_aabb()]
	if not is_instance_valid(n):
		return []
	var caja: AABB = _me().caja_de(n)
	if caja.size == Vector3.ZERO and n is VisualInstance3D:
		caja = (n as VisualInstance3D).get_aabb()
	if caja.size == Vector3.ZERO:
		return []
	return [(n as Node3D).global_transform, caja]


# Con varios elegidos, una caja de alambre en cada uno.
func _pinta_marcas() -> void:
	if not is_instance_valid(_marcas):
		return
	var im := _marcas.mesh as ImmediateMesh
	im.clear_surfaces()
	if _extra.is_empty():
		return
	var lineas := PackedVector3Array()
	for e in _elegidos():
		var c := _caja_eleccion(e)
		if c.is_empty():
			continue
		var xf: Transform3D = c[0]
		var b: AABB = c[1]
		var p: Array = []
		for i in 8:
			p.append(xf * b.get_endpoint(i))
		for par in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
			lineas.append(p[par[0]])
			lineas.append(p[par[1]])
	if lineas.is_empty():
		return
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for v in lineas:
		im.surface_add_vertex(v)
	im.surface_end()


# ------------------------------------------------------------
#  Recuadro de seleccion
# ------------------------------------------------------------

func _mueve_recuadro(pos: Vector2) -> void:
	var rect := Rect2(_recuadro["desde"], Vector2.ZERO).expand(pos)
	_recuadro_ui.visible = rect.size.x > 4.0 or rect.size.y > 4.0
	_recuadro_ui.position = rect.position
	_recuadro_ui.size = rect.size


func _termina_recuadro() -> void:
	_recuadro = {}
	if _recuadro_ui != null:
		_recuadro_ui.visible = false


# Si la caja de algo cae ENTERA dentro del rectangulo de la pantalla (y delante de la camara). Entera,
# no tocandolo: si no, el suelo o una pared que asoma por el recuadro se elegirian siempre.
func _dentro_de(rect: Rect2, xf: Transform3D, caja: AABB) -> bool:
	if caja.size == Vector3.ZERO:
		return false
	for i in 8:
		var w := xf * caja.get_endpoint(i)
		if _cam.is_position_behind(w) or not rect.has_point(_cam.unproject_position(w)):
			return false
	return true


func _elige_recuadro(rect: Rect2) -> void:
	_manda_pendiente()
	for e in _en_recuadro(rect):
		_anade_eleccion(e)
	_pinta_inspector()
	if _elegidos().is_empty():
		_dice("Nada cabe entero dentro del recuadro")
	else:
		_dice_eleccion()


# Todo lo elegible que queda entero dentro del rectangulo: los objetos del editor y las piezas fijas
# (las mismas que se pueden elegir con un clic).
func _en_recuadro(rect: Rect2) -> Array:
	var r: Array = []
	if _taller != null:
		for c in _taller.get_children():
			if c.has_meta("prim") and not c.is_queued_for_deletion() \
					and _dentro_de(rect, (c as Node3D).global_transform, (c as MeshInstance3D).get_aabb()):
				r.append({"tipo": "forma", "marco": "", "nodo": c})
		return r
	var me := _me()
	if me == null:
		return r
	var todos: Dictionary = me.marcos()
	for clave in todos:
		var m: Dictionary = todos[clave]
		var mn: Node3D = m["nodo"]
		if not is_instance_valid(mn) or not mn.is_inside_tree() or not mn.is_visible_in_tree():
			continue
		for id in m["objetos"]:
			var n: Node3D = m["objetos"][id]
			if not is_instance_valid(n) or not n.is_visible_in_tree():
				continue
			var c := _caja_eleccion({"tipo": "obj", "nodo": n})
			if not c.is_empty() and _dentro_de(rect, c[0], c[1]):
				r.append({"tipo": "obj", "marco": clave, "id": id, "nodo": n})
		if not (str(m["tipo"]) in ["ciudad", "hangar", "subte"]):
			continue
		var dentro: Array = []
		for k2 in todos:
			var n2 = todos[k2]["nodo"]
			if k2 != clave and is_instance_valid(n2) and mn.is_ancestor_of(n2):
				dentro.append(n2)
		for v in mn.find_children("*", "MultiMeshInstance3D", true, false):
			var mmi := v as MultiMeshInstance3D
			if mmi.multimesh == null or mmi.multimesh.mesh == null or not mmi.is_visible_in_tree() or _es_del_editor(mmi, m):
				continue
			if dentro.any(func(x): return x.is_ancestor_of(mmi)):
				continue
			var ruta := str(mn.get_path_to(mmi))
			if ruta.contains("@") or not (ruta.begins_with("Edificios_") or ruta.begins_with("Mobiliario_")):
				continue
			var caja := mmi.multimesh.mesh.get_aabb()
			for i in mmi.multimesh.instance_count:
				var xf := mmi.global_transform * mmi.multimesh.get_instance_transform(i)
				if absf(xf.basis.determinant()) < 1e-12:
					continue                # oculta (escala cero)
				if _dentro_de(rect, xf, caja):
					r.append({"tipo": "fija", "marco": clave, "clave": "%s/%s#%d" % [clave, ruta, i], "mmi": mmi, "instancia": i})
		var vistas := {}
		var candidatas: Array = mn.find_children("*", "MeshInstance3D", true, false)
		candidatas.append_array(mn.find_children("*", "Label3D", true, false))
		for v in candidatas:
			var vi := v as VisualInstance3D
			if not vi.is_visible_in_tree() or _es_del_editor(vi, m):
				continue
			if vi is MeshInstance3D and ((vi as MeshInstance3D).mesh == null or str(vi.name) in ["Geometria", "Siluetas"]):
				continue
			if vi is Label3D and (vi as Label3D).text == "":
				continue
			if dentro.any(func(x): return x == vi or x.is_ancestor_of(vi)):
				continue
			var pieza: Node3D = vi if vi is Label3D else _pieza_de(vi, mn)
			if pieza == null or vistas.has(pieza.get_instance_id()):
				continue
			vistas[pieza.get_instance_id()] = true
			var ruta := MapaEditadoRutas.ruta_de(mn, pieza)
			if ruta == "":
				continue
			var c := _caja_eleccion({"tipo": "fija", "nodo": pieza})
			if not c.is_empty() and _dentro_de(rect, c[0], c[1]):
				r.append({"tipo": "fija", "marco": clave, "clave": clave + "/" + ruta, "nodo": pieza})
	return r


func _empieza_arrastre(asa: String, pos: Vector2) -> void:
	var n: Node3D = _sel["nodo"]
	var r := _rayo(pos)
	var i := int(asa.substr(1)) if asa != "eu" else -1
	var c: Vector3 = _gizmo.global_position
	var a: Vector3 = _gizmo.eje(i) if i >= 0 else Vector3.ZERO
	var d := {"asa": asa, "eje": i, "local0": n.transform, "mundo0": n.global_transform, "raton0": pos, "c": c, "a": a}
	if not _extra.is_empty():
		var grupo: Array = []
		for e in _elegidos():
			if is_instance_valid(e.get("nodo")):
				grupo.append({"nodo": e["nodo"], "mundo0": (e["nodo"] as Node3D).global_transform})
		d["grupo"] = grupo
	match asa[0]:
		"m", "e":
			d["s0"] = _gizmo.param_en_eje(r[0], r[1], c, a) if i >= 0 else 0.0
		"r":
			d["v0"] = _en_plano(r[0], r[1], c, a) - c
	_arrastre = d


func _en_plano(o: Vector3, d: Vector3, c: Vector3, n: Vector3) -> Vector3:
	var den := d.dot(n)
	if absf(den) < 1e-6:
		return c
	return o + d * ((c - o).dot(n) / den)


func _arrastra(pos: Vector2, ajusta: bool) -> void:
	if _arrastre.has("grupo"):
		_arrastra_grupo(pos, ajusta)
		return
	var d := _arrastre
	var n: Node3D = _sel["nodo"]
	var padre: Node3D = _marco_de_sel()
	var r := _rayo(pos)
	var M := padre.global_transform
	var L: Transform3D = d["local0"]
	var u := _unidad_sel()
	match str(d["asa"])[0]:
		"m":
			var s: float = _gizmo.param_en_eje(r[0], r[1], d["c"], d["a"]) - float(d["s0"])
			if ajusta:
				s = snappedf(s, REJILLA * u)
			var mundo: Vector3 = (d["mundo0"] as Transform3D).origin + (d["a"] as Vector3) * s
			n.transform = Transform3D(L.basis, M.affine_inverse() * mundo)
		"r":
			var v: Vector3 = _en_plano(r[0], r[1], d["c"], d["a"]) - (d["c"] as Vector3)
			var v0: Vector3 = d["v0"]
			if v.length() < 1e-5 or v0.length() < 1e-5:
				return
			var ang := v0.signed_angle_to(v, d["a"])
			if ajusta:
				ang = snappedf(ang, PASO_GIRO)
			# El giro es en el mundo; en el marco (que puede ser especular y escalado) es su conjugado.
			var R := M.basis.inverse() * Basis(d["a"], ang) * M.basis
			n.transform = Transform3D(R.orthonormalized() * L.basis, L.origin)
		"e":
			var dc := MapaEditadoRutas.descompone(L.basis)
			var e0: Vector3 = dc["e"]
			var e := e0
			if int(d["eje"]) >= 0:
				var s: float = _gizmo.param_en_eje(r[0], r[1], d["c"], d["a"])
				var s0: float = d["s0"]
				var f := s / s0 if absf(s0) > 1e-5 else 1.0
				# El eje del manipulador es el local del objeto si se estira en ejes locales; si no,
				# se estira el eje del objeto que mas se le parece.
				var k := int(d["eje"])
				if not _locales:
					var mejor := 0.0
					for j in 3:
						var aj: Vector3 = (n.global_transform.basis[j]).normalized()
						if absf(aj.dot(d["a"])) > mejor:
							mejor = absf(aj.dot(d["a"]))
							k = j
				e[k] = e0[k] * maxf(f, 0.01)
				if ajusta:
					e[k] = maxf(snappedf(e[k], 0.25 * u), 0.05 * u)
			else:
				var f := exp(((d["raton0"] as Vector2).y - pos.y) / 150.0)
				e = e0 * f
			e = e.clamp(Vector3.ONE * 0.05, Vector3.ONE * 50.0)
			n.transform = MapaEditadoRutas.compone(dc["q"], e, L.origin, bool(dc["espejo"]))
	_sincroniza_instancia()


# Varios a la vez: una transformacion en el mundo alrededor del centro del grupo (el del manipulador),
# aplicada a la transformada que cada uno tenia al empezar a arrastrar.
func _arrastra_grupo(pos: Vector2, ajusta: bool) -> void:
	var d := _arrastre
	var r := _rayo(pos)
	var c: Vector3 = d["c"]
	var a: Vector3 = d["a"]
	var B := Basis()
	var t := Vector3.ZERO
	var escala := false
	match str(d["asa"])[0]:
		"m":
			var s: float = _gizmo.param_en_eje(r[0], r[1], c, a) - float(d["s0"])
			if ajusta:
				s = snappedf(s, REJILLA * _unidad_sel())
			t = a * s
		"r":
			var v: Vector3 = _en_plano(r[0], r[1], c, a) - c
			var v0: Vector3 = d["v0"]
			if v.length() < 1e-5 or v0.length() < 1e-5:
				return
			var ang := v0.signed_angle_to(v, a)
			if ajusta:
				ang = snappedf(ang, PASO_GIRO)
			B = Basis(a, ang)
		"e":
			escala = true
			var f := 1.0
			if int(d["eje"]) >= 0:
				var s: float = _gizmo.param_en_eje(r[0], r[1], c, a)
				var s0: float = d["s0"]
				f = maxf(s / s0 if absf(s0) > 1e-5 else 1.0, 0.01)
				if ajusta:
					f = maxf(snappedf(f, 0.05), 0.05)
				# Estirar a lo largo del eje: I + (f-1)·a·aᵀ.
				var k := f - 1.0
				B = Basis(Vector3(1, 0, 0) + a * (a.x * k), Vector3(0, 1, 0) + a * (a.y * k), Vector3(0, 0, 1) + a * (a.z * k))
			else:
				f = exp(((d["raton0"] as Vector2).y - pos.y) / 150.0)
				B = Basis.from_scale(Vector3.ONE * f)
	var D := Transform3D(B, c - B * c + t)
	for g in d["grupo"]:
		var n = g["nodo"]
		if not is_instance_valid(n):
			continue
		var padre := (n as Node3D).get_parent() as Node3D
		var local: Transform3D = padre.global_transform.affine_inverse() * (D * (g["mundo0"] as Transform3D))
		if escala:
			# Sin cizalla (un objeto girado estirado en otro eje) y dentro de lo que admite el servidor.
			var dc := MapaEditadoRutas.descompone(local.basis)
			local = MapaEditadoRutas.compone(dc["q"], (dc["e"] as Vector3).clamp(Vector3.ONE * 0.05, Vector3.ONE * 50.0),
				local.origin, bool(dc["espejo"]))
		(n as Node3D).transform = local
	_sincroniza_instancia()


func _suelta(pos: Vector2 = Vector2.ZERO) -> void:
	if not _recuadro.is_empty():
		var rect := Rect2(_recuadro["desde"], Vector2.ZERO).expand(pos)
		_termina_recuadro()
		if rect.size.x > 6.0 and rect.size.y > 6.0:
			_elige_recuadro(rect)
		return
	if _arrastre.is_empty():
		return
	var grupo := _arrastre.has("grupo")
	_arrastre = {}
	if grupo:
		_manda_grupo()
	else:
		_manda_transformada()


func _unidad_sel() -> float:
	if _sel.is_empty() or _me() == null or _sel["tipo"] == "forma":
		return 1.0
	return float(_me().marco(_sel["marco"]).get("unidad", 1.0))


# ------------------------------------------------------------
#  Ordenes al servidor
# ------------------------------------------------------------

static func _xf_a_dict(xf: Transform3D) -> Dictionary:
	var dc := MapaEditadoRutas.descompone(xf.basis)
	var e: Vector3 = dc["e"]
	var q: Quaternion = dc["q"]
	return {"pos": [xf.origin.x, xf.origin.y, xf.origin.z], "rot": [q.x, q.y, q.z, q.w], "escala": [e.x, e.y, e.z]}


func _manda_transformada() -> void:
	if _sel.is_empty() or not is_instance_valid(_sel["nodo"]) or _sel["tipo"] == "forma":
		return
	var t := _xf_a_dict((_sel["nodo"] as Node3D).transform)
	if _sel["tipo"] == "obj":
		_red().send_editor_op({"op": "edita", "id": _sel["id"], "cambios": t})
	else:
		_manda_fija(t)


# Una pieza fija: lo que ya tuviera cambiado, mas lo nuevo.
func _manda_fija(cambios: Dictionary) -> void:
	_red().send_editor_op(_op_fija(_sel, cambios))


func _op_fija(e: Dictionary, cambios: Dictionary) -> Dictionary:
	var m: Dictionary = _me().marco(e["marco"])
	var v: Dictionary = (m.get("fijas", {}) as Dictionary).get(e["clave"], {}).duplicate(true)
	for k in cambios:
		v[k] = cambios[k]
	return {"op": "fija", "clave": e["clave"], "valor": v}


const MAX_LOTE := 200                # como en server/editor_mapa.js


# Varias ordenes: una sola si es una, y si no en lotes (cada lote es UN paso de deshacer).
func _manda_ops(ops: Array) -> int:
	if ops.is_empty():
		return 0
	if ops.size() == 1:
		return _red().send_editor_op(ops[0])
	var primero := 0
	for i in range(0, ops.size(), MAX_LOTE):
		var p: int = _red().send_editor_op({"op": "lote", "ops": ops.slice(i, i + MAX_LOTE)})
		if primero == 0:
			primero = p
	return primero


# Al soltar el manipulador con varios elegidos: la transformada de todos, junta.
func _manda_grupo() -> void:
	var ops: Array = []
	for e in _elegidos():
		if e["tipo"] == "forma" or not is_instance_valid(e.get("nodo")):
			continue
		var t := _xf_a_dict((e["nodo"] as Node3D).transform)
		if e["tipo"] == "obj":
			ops.append({"op": "edita", "id": e["id"], "cambios": t})
		else:
			ops.append(_op_fija(e, t))
	_manda_ops(ops)


func _borra() -> void:
	var els := _elegidos()
	if els.is_empty():
		return
	_manda_pendiente()
	var ops: Array = []
	for e in els:
		match str(e["tipo"]):
			"forma":
				if is_instance_valid(e.get("nodo")):
					(e["nodo"] as Node).queue_free()
			"obj":
				ops.append({"op": "borra", "id": e["id"]})
			"fija":
				ops.append(_op_fija(e, {"oculto": true}))
	_deselecciona()
	_manda_ops(ops)


# Duplica todo lo elegido. Lo colocado con el editor se copia tal cual; una pieza fija del juego se
# copia como un objeto nuevo del editor (fuente 'copia', que la clona), donde esta ahora y con sus
# colores. Las copias quedan elegidas.
func _duplica() -> void:
	var els := _elegidos()
	if els.is_empty():
		return
	_manda_pendiente()
	if _sel["tipo"] == "forma":
		var nuevas: Array = []
		for e in els:
			var n = e.get("nodo")
			if not is_instance_valid(n):
				continue
			nuevas.append({"tipo": "forma", "marco": "", "nodo": _forma_taller(str(n.get_meta("prim")),
				(n as Node3D).transform.translated_local(Vector3(0.3, 0.0, 0.0)), n.get_meta("estilo"))})
		if nuevas.is_empty():
			return
		_selecciona(nuevas[0])
		for x in nuevas.slice(1):
			_extra.append(x)
		_pinta_inspector()
		_dice_eleccion()
		return
	var ops: Array = []
	for e in els:
		var o := _copia_de(e)
		if not o.is_empty():
			ops.append({"op": "crea", "obj": o})
	if ops.is_empty():
		return
	if ops.size() > MAX_LOTE:
		ops = ops.slice(0, MAX_LOTE)
		_dice("Se duplican los primeros %d" % MAX_LOTE, false)
	_dup_ids = []
	_espera_dup = _red().send_editor_op({"op": "lote", "ops": ops})


# El objeto a crear para duplicar algo elegido (un poco desplazado, para que se vea), o {}.
func _copia_de(e: Dictionary) -> Dictionary:
	var m: Dictionary = _me().marco(e["marco"])
	if m.is_empty():
		return {}
	var u := float(m.get("unidad", 1.0))
	if e["tipo"] == "obj":
		var datos = (m["datos"] as Dictionary).get(e["id"])
		if not (datos is Dictionary):
			return {}
		var o: Dictionary = datos.duplicate(true)
		o.erase("id")
		o["pos"] = [float(o["pos"][0]) + u, float(o["pos"][1]), float(o["pos"][2])]
		return o
	if e["tipo"] != "fija" or not is_instance_valid(e.get("nodo")):
		return {}
	var xf: Transform3D = _me().xf_de_fija(e["marco"], e["nodo"])
	var dc := MapaEditadoRutas.descompone(xf.basis)
	xf = MapaEditadoRutas.compone(dc["q"], (dc["e"] as Vector3).clamp(Vector3.ONE * 0.05, Vector3.ONE * 50.0),
		xf.origin + Vector3(u, 0.0, 0.0))
	var o := _xf_a_dict(xf)
	o["fuente"] = {"tipo": "copia", "ref": str(e["clave"])}
	o["marco"] = {"tipo": m["tipo"], "ref": m["ref"]}
	var colores = ((m.get("fijas", {}) as Dictionary).get(e["clave"], {}) as Dictionary).get("colores")
	if colores is Dictionary and not e.has("instancia"):
		o["colores"] = colores
	return o


func _enfoca() -> void:
	if _sel.is_empty() or not is_instance_valid(_sel["nodo"]):
		return
	var n: Node3D = _sel["nodo"]
	var caja: AABB = _me().caja_de(n)
	var centro: Vector3 = n.global_transform * caja.get_center()
	var radio := maxf((n.global_transform.basis * caja.size).length() * 0.5, 0.5)
	_cam.global_position = centro + _cam.global_transform.basis.z * radio * 2.5


func _al_resultado(d: Dictionary) -> void:
	if not activo:
		return
	if str(d.get("motivo", "")) == "no_eres_admin":
		# Le han quitado el rol con el editor abierto.
		cierra()
		_aviso_hud("🛠 Ya no eres admin del editor de mapa")
		return
	if not bool(d.get("ok", false)):
		_dice("✗ " + _motivo(str(d.get("motivo", ""))), false)
		# Lo que se movio en local vuelve a donde diga el servidor.
		var me := _me()
		if me != null:
			me._pide_todos()
		return
	if int(d.get("pedido", 0)) == _espera_id and str(d.get("op", "")) == "crea":
		_elige_al_crear = str(d.get("id", ""))
	if int(d.get("pedido", 0)) == _espera_dup:
		_dup_ids = (d.get("ids", []) as Array).duplicate()
		_dup_primero = true
		_dice("✓ Duplicado" if _dup_ids.size() <= 1 else "✓ Duplicados %d" % _dup_ids.size())
	if int(d.get("pedido", 0)) == _espera_diseno and str(d.get("op", "")) == "diseno_guarda":
		_taller_id = str(d.get("id", ""))
		muestra_categoria("Mis diseños")
		_dice("✓ Diseño guardado: está en «Mis diseños» (sal del taller para colocarlo)")


func _al_objeto_cambiado(clave_marco: String, id: String) -> void:
	if not activo:
		return
	var me := _me()
	var n = me.marco(clave_marco)["objetos"].get(id)
	if id == _elige_al_crear:
		_elige_al_crear = ""
		_selecciona({"tipo": "obj", "marco": clave_marco, "id": id, "nodo": n})
	elif _dup_ids.has(id):
		# Las copias de un duplicado: la primera sustituye a la seleccion, las demas se le suman.
		_dup_ids.erase(id)
		var e := {"tipo": "obj", "marco": clave_marco, "id": id, "nodo": n}
		if _dup_primero:
			_dup_primero = false
			_selecciona(e)
		else:
			_anade_eleccion(e)
			_pinta_inspector()
		_dice_eleccion()
	elif not _sel.is_empty() and _sel["tipo"] == "obj" and _sel["id"] == id:
		# Lo elegido se rehizo (llego del servidor): se sigue eligiendo, con su nodo nuevo.
		_sel["nodo"] = n
		_sel["marco"] = clave_marco
		if _arrastre.is_empty():
			_pinta_inspector()
	else:
		for x in _extra:
			if x["tipo"] == "obj" and x["id"] == id:
				x["nodo"] = n
				x["marco"] = clave_marco


func _motivo(m: String) -> String:
	match m:
		"no_eres_admin": return "No eres admin."
		"objeto_invalido": return "Ese objeto no vale (escala entre 0,05 y 50)."
		"modificado_por_otro": return "Otro admin lo cambió después: no se puede deshacer."
		"nada_que_deshacer": return "Nada que deshacer."
		"nada_que_rehacer": return "Nada que rehacer."
		"diseno_en_uso": return "Ese diseño está colocado en el mapa."
		"lote_invalido": return "Demasiados a la vez."
		"no_existe": return "Uno ya no existe (¿lo borró otro admin?)."
	return m


# ------------------------------------------------------------
#  Colocar
# ------------------------------------------------------------

# Empieza a colocar algo: `base` es {fuente, props?, colores?, escala_persona?}.
func empieza_colocar(base: Dictionary) -> void:
	_cancela_colocar()
	var f: Node3D = _me().construye(base, 1.0)
	if f == null:
		return
	f.name = "Fantasma"
	for g in f.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).transparency = 0.45
	get_tree().root.add_child(f)
	_colocar = {"base": base, "fantasma": f}
	_dice("Clic donde colocarlo (Mayús para seguir poniendo, Esc para cancelar)")


func _cancela_colocar() -> void:
	if not _colocar.is_empty() and is_instance_valid(_colocar["fantasma"]):
		_colocar["fantasma"].queue_free()
	_colocar = {}


# El objeto a crear en un impacto: en su marco, a su escala de persona y mirando a la camara.
func _objeto_para(h: Dictionary) -> Dictionary:
	var m: Dictionary = h["marco"]
	var mn: Node3D = m["nodo"]
	var u := float(m.get("unidad", 1.0))
	var base: Dictionary = _colocar["base"]
	var local: Vector3 = mn.global_transform.affine_inverse() * (h["punto"] as Vector3)
	var hacia: Vector3 = mn.global_transform.affine_inverse() * _cam.global_position - local
	# La vertical del sitio en el marco: la y local, salvo en un planeta, donde es la radial.
	var arriba := Vector3.UP
	if str(m["tipo"]) == "planeta" and local.length() > 0.001:
		arriba = local.normalized()
	var giro := atan2(-hacia.x, -hacia.z) + PI         # el frente de un modelo es su -z
	var tipo := str(base["fuente"]["tipo"])
	if tipo == "forma" or tipo == "diseno":
		giro = 0.0
	if tipo == "luz" or tipo == "texto":
		local += arriba * 1.5 * u
	if tipo == "forma":
		local += arriba * 0.5 * u
	var q := Quaternion(Vector3.UP, giro)
	if arriba != Vector3.UP:
		q = Quaternion(Vector3.UP, arriba) * q
	var e := float(base.get("escala_persona", 1.0))      # escala 1 por defecto, sea cual sea el marco
	var o := {"fuente": base["fuente"], "marco": {"tipo": m["tipo"], "ref": m["ref"]},
		"pos": [local.x, local.y, local.z], "rot": [q.x, q.y, q.z, q.w], "escala": [e, e, e]}
	if base.has("props"):
		var p: Dictionary = (base["props"] as Dictionary).duplicate(true)
		if p.has("alcance"):
			p["alcance"] = float(p["alcance"]) * u
		if tipo == "texto":
			o["escala"] = [1.0, 1.0, 1.0]
			p["tamano"] = float(p.get("tamano", 1.0)) * u
		if tipo == "luz":
			o["escala"] = [1.0, 1.0, 1.0]
		o["props"] = p
	if base.has("colores"):
		o["colores"] = base["colores"]
	return o


func _coloca_aqui(pos: Vector2) -> void:
	var h := _impacto(pos)
	if h.is_empty():
		_dice("✗ Ahí no se puede editar", false)
		return
	_espera_id = _red().send_editor_op({"op": "crea", "obj": _objeto_para(h)})


# ------------------------------------------------------------
#  Inspector
# ------------------------------------------------------------

func _pinta_inspector() -> void:
	_pinta_inspector_en_curso = true
	var hay := not _sel.is_empty() and is_instance_valid(_sel.get("nodo"))
	_inspector.visible = hay
	if not hay:
		_pinta_inspector_en_curso = false
		return
	var n: Node3D = _sel["nodo"]
	var datos := _datos_sel()
	_titulo_sel.text = _nombre_sel()
	# Con varios, solo lo que vale para el grupo: duplicar y borrar (moverlo es con el manipulador).
	var varios := not _extra.is_empty()
	_detalle.visible = not varios
	if varios:
		_titulo_sel.text = "%d elegidos\n(principal: %s)" % [_elegidos().size(), _nombre_sel()]
		(_campos["restaura"] as Button).visible = false
		(_campos["duplica"] as Button).visible = true
		for h in _props_caja.get_children():
			h.queue_free()
		_pinta_inspector_en_curso = false
		return
	var xf := n.transform
	var dc := MapaEditadoRutas.descompone(xf.basis)
	var eul := Basis(dc["q"] as Quaternion).get_euler()
	var e: Vector3 = dc["e"]
	for i in 3:
		(_campos["pos%d" % i] as SpinBox).set_value_no_signal(xf.origin[i])
		(_campos["rot%d" % i] as SpinBox).set_value_no_signal(rad_to_deg(eul[i]))
		(_campos["esc%d" % i] as SpinBox).set_value_no_signal(e[i])
	var es_obj: bool = _sel["tipo"] == "obj"
	var es_fija: bool = _sel["tipo"] == "fija"
	(_campos["solido"] as CheckBox).visible = es_obj
	(_campos["solido"] as CheckBox).set_pressed_no_signal(bool(datos.get("solido", true)))
	(_campos["oculto"] as CheckBox).visible = es_fija
	(_campos["oculto"] as CheckBox).set_pressed_no_signal(bool(datos.get("oculto", false)))
	(_campos["restaura"] as Button).visible = es_fija
	(_campos["duplica"] as Button).visible = true
	# Piezas coloreables.
	_piezas.clear()
	_piezas.add_item("Todas las piezas")
	_piezas.set_item_metadata(0, "*")
	var ps: Dictionary = _me().piezas(n)
	var claves := ps.keys()
	claves.sort()
	for k in claves:
		_piezas.add_item(str(k).get_file().replace("#", "  #"))
		_piezas.set_item_metadata(_piezas.item_count - 1, k)
	_piezas.select(0)
	var con_color := not _sel.has("instancia")
	for c in [_piezas, _color]:
		(c as Control).visible = con_color
	_piezas.visible = con_color and _sel["tipo"] != "forma"
	for k in _sliders:
		(_sliders[k] as Control).get_parent().visible = con_color
	_pinta_color()
	_pinta_props(datos)
	_pinta_inspector_en_curso = false


func _datos_sel() -> Dictionary:
	if _sel.is_empty():
		return {}
	if _sel["tipo"] == "forma":
		return {"colores": {"forma": (_sel["nodo"] as Node).get_meta("estilo", {})}}
	var m: Dictionary = _me().marco(_sel["marco"])
	if _sel["tipo"] == "obj":
		return (m.get("datos", {}) as Dictionary).get(_sel["id"], {})
	return (m.get("fijas", {}) as Dictionary).get(_sel["clave"], {})


func _nombre_sel() -> String:
	if _sel["tipo"] == "forma":
		return "◆ Forma: " + str((_sel["nodo"] as Node).get_meta("prim", ""))
	if _sel["tipo"] == "fija":
		return "🔒 " + str(_sel["clave"]).get_slice("/", 1).get_file()
	var f: Dictionary = _datos_sel().get("fuente", {})
	var ref := str(f.get("ref", ""))
	var red := _red()
	if str(f.get("tipo", "")) == "deco" and red.deco_catalogo.has(ref):
		return str(red.deco_catalogo[ref].get("nombre", ref))
	if str(f.get("tipo", "")) == "diseno" and red.editor_disenos.has(ref):
		return "✎ " + str(red.editor_disenos[ref].get("nombre", ref))
	return str(f.get("tipo", "")).capitalize() + (" " + ref.get_file() if ref != "" else "")


func _pieza_elegida() -> String:
	var i := _piezas.selected
	return str(_piezas.get_item_metadata(i)) if i >= 0 else "*"


func _pinta_color() -> void:
	var colores: Dictionary = _datos_sel().get("colores", {})
	var k := _pieza_elegida()
	var c: Dictionary = colores.get(k, {}) if k != "*" else (colores.values()[0] if not colores.is_empty() else {})
	var col: Array = c.get("color", [1, 1, 1])
	_color.color = Color(float(col[0]), float(col[1]), float(col[2]))
	(_sliders["emite"] as HSlider).set_value_no_signal(float(c.get("emite", 0.0)))
	(_sliders["metal"] as HSlider).set_value_no_signal(float(c.get("metal", 0.0)))
	(_sliders["rugosidad"] as HSlider).set_value_no_signal(float(c.get("rugosidad", 0.7)))
	(_sliders["alfa"] as HSlider).set_value_no_signal(float(c.get("alfa", 1.0)))


# Un cambio de color de la pieza elegida (o de todas).
func _cambia_color() -> void:
	if _pinta_inspector_en_curso or _sel.is_empty():
		return
	var datos := _datos_sel()
	var colores: Dictionary = (datos.get("colores", {}) as Dictionary).duplicate(true)
	var nuevo := {"color": [_color.color.r, _color.color.g, _color.color.b],
		"emite": (_sliders["emite"] as HSlider).value, "metal": (_sliders["metal"] as HSlider).value,
		"rugosidad": (_sliders["rugosidad"] as HSlider).value, "alfa": (_sliders["alfa"] as HSlider).value}
	if _sel["tipo"] == "forma":
		_pinta_forma(_sel["nodo"], nuevo)
		return
	var k := _pieza_elegida()
	var todas: Array = [k] if k != "*" else _me().piezas(_sel["nodo"]).keys()
	for p in todas.slice(0, 64):
		colores[p] = nuevo
	# En local ya, para verlo mientras se elige.
	_me().quita_colores(_sel["nodo"])
	_me().aplica_colores(_sel["nodo"], colores)
	_encola({"colores": colores})


func _quita_color() -> void:
	if _sel.is_empty():
		return
	if _sel["tipo"] == "forma":
		_pinta_forma(_sel["nodo"], {"color": [0.7, 0.7, 0.72]})
		_pinta_color()
		return
	var colores: Dictionary = (_datos_sel().get("colores", {}) as Dictionary).duplicate(true)
	var k := _pieza_elegida()
	if k == "*":
		colores = {}
	else:
		colores.erase(k)
	_me().quita_colores(_sel["nodo"])
	_me().aplica_colores(_sel["nodo"], colores)
	_encola({"colores": colores})


func _cambia_transformada() -> void:
	if _pinta_inspector_en_curso or _sel.is_empty():
		return
	var p := Vector3()
	var r := Vector3()
	var e := Vector3()
	for i in 3:
		p[i] = (_campos["pos%d" % i] as SpinBox).value
		r[i] = deg_to_rad((_campos["rot%d" % i] as SpinBox).value)
		e[i] = (_campos["esc%d" % i] as SpinBox).value
	var espejo := (_sel["nodo"] as Node3D).transform.basis.determinant() < 0.0
	var xf := MapaEditadoRutas.compone(Quaternion.from_euler(r), e, p, espejo)
	(_sel["nodo"] as Node3D).transform = xf
	_sincroniza_instancia()
	if _sel["tipo"] == "forma":
		return
	_encola(_xf_a_dict(xf))


func _encola(cambios: Dictionary) -> void:
	for k in cambios:
		_pendiente[k] = cambios[k]
	_t_pendiente = 0.45


func _manda_pendiente() -> void:
	if _pendiente.is_empty() or _sel.is_empty():
		_pendiente = {}
		return
	var c := _pendiente
	_pendiente = {}
	if _sel["tipo"] == "obj":
		_red().send_editor_op({"op": "edita", "id": _sel["id"], "cambios": c})
	else:
		_manda_fija(c)


func _pinta_props(datos: Dictionary) -> void:
	for h in _props_caja.get_children():
		h.queue_free()
	if _sel["tipo"] != "obj":
		return
	var tipo := str(datos.get("fuente", {}).get("tipo", ""))
	var p: Dictionary = (datos.get("props", {}) as Dictionary).duplicate(true)
	var cambia := func(k: String, v) -> void:
		if _pinta_inspector_en_curso:
			return
		p[k] = v
		_encola({"props": p.duplicate(true)})
	match tipo:
		"luz":
			var c: Array = p.get("color", [1, 1, 1])
			var cp := ColorPickerButton.new()
			cp.color = Color(float(c[0]), float(c[1]), float(c[2]))
			cp.custom_minimum_size = Vector2(0, 26)
			cp.color_changed.connect(func(col: Color): cambia.call("color", [col.r, col.g, col.b]))
			_fila(_props_caja, "Color de la luz", cp)
			_fila(_props_caja, "Energía", _deslizador(0.0, 20.0, float(p.get("energia", 2.0)), func(v): cambia.call("energia", v)))
			_fila(_props_caja, "Alcance", _numero(0.1, 200.0, float(p.get("alcance", 8.0)), func(v): cambia.call("alcance", v)))
			var foco := CheckBox.new()
			foco.text = "Foco (cono)"
			foco.button_pressed = bool(p.get("foco", false))
			foco.toggled.connect(func(v): cambia.call("foco", v))
			_props_caja.add_child(foco)
		"texto":
			var t := LineEdit.new()
			t.text = str(p.get("texto", ""))
			t.text_submitted.connect(func(v): cambia.call("texto", v))
			t.focus_exited.connect(func(): cambia.call("texto", t.text))
			_fila(_props_caja, "Texto", t)
			_fila(_props_caja, "Tamaño", _numero(0.05, 20.0, float(p.get("tamano", 1.0)), func(v): cambia.call("tamano", v)))
			var c: Array = p.get("color", [1, 1, 1])
			var cp := ColorPickerButton.new()
			cp.color = Color(float(c[0]), float(c[1]), float(c[2]))
			cp.custom_minimum_size = Vector2(0, 26)
			cp.color_changed.connect(func(col: Color): cambia.call("color", [col.r, col.g, col.b]))
			_fila(_props_caja, "Color", cp)
		"personaje":
			var ob := OptionButton.new()
			var lista := AVATAR.atuendos("Masculino")
			for a in lista:
				ob.add_item(str(a))
			for a in AVATAR.atuendos("Femenino"):
				ob.add_item("Femenino_" + str(a))
			for i in ob.item_count:
				if ob.get_item_text(i) == str(p.get("atuendo", "")):
					ob.select(i)
			ob.item_selected.connect(func(i): cambia.call("atuendo", ob.get_item_text(i)))
			_fila(_props_caja, "Atuendo", ob)
			var an := OptionButton.new()
			for a in ["Idle", "Idle_Armado", "Saludar", "Interactuar", "Caminar", "Agachado_Idle"]:
				an.add_item(a)
				if a == str(p.get("anim", "Idle")):
					an.select(an.item_count - 1)
			an.item_selected.connect(func(i): cambia.call("anim", an.get_item_text(i)))
			_fila(_props_caja, "Animación", an)


# ------------------------------------------------------------
#  Catalogo
# ------------------------------------------------------------

func _rellena_deco() -> void:
	var lista: ItemList = _listas.get("deco")
	if lista == null:
		return
	lista.clear()
	var filtro := _busca.text.strip_edges().to_lower() if _busca != null else ""
	var red := _red()
	for e in red.deco_lista:
		var nombre := str(e.get("nombre", e.get("id", "")))
		if filtro != "" and not nombre.to_lower().contains(filtro) and not str(e.get("categoria", "")).contains(filtro):
			continue
		var i := lista.add_item(nombre, ICONOS.textura(str(e["id"])))
		lista.set_item_metadata(i, {"fuente": {"tipo": "deco", "ref": str(e["id"])}})


# Los modelos del juego, por carpetas: edificios, estaciones, naves y piezas del subte y el hangar.
const CARPETAS := {
	"Edificios": ["res://assets/ciudad", "res://assets/casas", "res://assets/puestos"],
	"Estaciones": ["res://assets/estacion"],
	"Naves": ["res://assets/naves"],
	"Subte y hangar": ["res://assets/metro"],
}
const RAIZ_ESTACION := ["station", "base", "outpost", "city", "colony", "lab", "hub", "fortress", "estacion", "spire", "defense"]
const RAIZ_NAVE := ["ship", "destroyer", "carrier", "nomad", "buggy", "ambulance"]


static func glbs(carpeta: String) -> Array:
	var r: Array = []
	var dir := DirAccess.open(carpeta)
	if dir == null:
		return r
	for f in dir.get_files():
		f = f.trim_suffix(".remap").trim_suffix(".import")
		if f.ends_with(".glb") and not r.has(f):
			r.append(f)
	r.sort()
	return r


func _rellena_modelos() -> void:
	var listas := {}
	for titulo in CARPETAS:
		listas[titulo] = _lista_catalogo(titulo)
		for carpeta in CARPETAS[titulo]:
			for f in glbs(carpeta):
				var i: int = listas[titulo].add_item(str(f).trim_suffix(".glb").replace("_", " "))
				listas[titulo].set_item_metadata(i, {"fuente": {"tipo": "nave" if titulo == "Naves" else "modelo",
					"ref": carpeta.path_join(f)}})
	for f in glbs("res://assets"):
		var n := str(f).to_lower()
		if n.contains("character") or n.begins_with("piloto") or n == "test.glb":
			continue
		var titulo := ""
		if n == "hangar_estacion.glb":
			titulo = "Subte y hangar"
		elif RAIZ_NAVE.any(func(k): return n.contains(k)):
			titulo = "Naves"
		elif RAIZ_ESTACION.any(func(k): return n.contains(k)):
			titulo = "Estaciones"
		if titulo == "":
			continue
		var i: int = listas[titulo].add_item(str(f).trim_suffix(".glb").replace("_", " "))
		listas[titulo].set_item_metadata(i, {"fuente": {"tipo": "nave" if titulo == "Naves" else "modelo",
			"ref": "res://assets/" + str(f)}})


func _elige_catalogo(lista: ItemList, i: int) -> void:
	var base = lista.get_item_metadata(i)
	if not (base is Dictionary):
		return
	lista.deselect_all()
	if _taller != null:
		var tipo := str(base["fuente"]["tipo"])
		if tipo == "forma":
			var c := _forma_taller(str(base["fuente"]["ref"]), Transform3D(Basis(), Vector3(0.0, 0.5, 0.0)),
				{"color": [0.7, 0.7, 0.72]})
			_selecciona({"tipo": "forma", "marco": "", "nodo": c})
		elif tipo == "diseno":
			_carga_en_taller(str(base["fuente"]["ref"]))
		else:
			_dice("En el taller solo se usan formas y diseños. Sal del taller para colocar objetos.", false)
		return
	empieza_colocar(base)


func _rellena_disenos() -> void:
	var l: ItemList = _listas.get("disenos")
	if l == null:
		return
	l.clear()
	var red := _red()
	var ids: Array = red.editor_disenos.keys()
	ids.sort_custom(func(a, b): return str(red.editor_disenos[a].get("nombre", "")) < str(red.editor_disenos[b].get("nombre", "")))
	for id in ids:
		var d: Dictionary = red.editor_disenos[id]
		var i := l.add_item("%s   (%d formas)" % [d.get("nombre", id), (d.get("formas", []) as Array).size()])
		l.set_item_metadata(i, {"fuente": {"tipo": "diseno", "ref": str(id)}})


# ------------------------------------------------------------
#  Taller de diseños
# ------------------------------------------------------------

func _abre_taller() -> void:
	if _taller != null:
		return
	_manda_pendiente()
	_cancela_colocar()
	_deselecciona()
	var u := _unidad_aqui()
	var up := _arriba()
	var fwd := -_cam.global_transform.basis.z
	fwd = (fwd - up * fwd.dot(up))
	if fwd.length() < 0.01:
		fwd = -_cam.global_transform.basis.y
	fwd = fwd.normalized()
	var der := fwd.cross(up).normalized()
	var b := Basis(der, up, der.cross(up))
	_taller = Node3D.new()
	_taller.name = "TallerDisenos"
	get_tree().root.add_child(_taller)
	_taller.global_transform = Transform3D(b.scaled(Vector3.ONE * u), _cam.global_position + fwd * 4.0 * u - up * 1.2 * u)
	# La rejilla del banco y una luz propia.
	var rej := MeshInstance3D.new()
	rej.name = "Rejilla"
	var pm := PlaneMesh.new()
	pm.size = Vector2(6.0, 6.0)
	pm.subdivide_width = 11
	pm.subdivide_depth = 11
	rej.mesh = pm
	var mr := StandardMaterial3D.new()
	mr.albedo_color = Color(0.2, 0.7, 1.0, 0.25)
	mr.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mr.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mr.cull_mode = BaseMaterial3D.CULL_DISABLED
	rej.material_override = mr
	_taller.add_child(rej)
	var alambre := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for k in range(-6, 7):
		var x := k * 0.5
		im.surface_add_vertex(Vector3(x, 0.002, -3.0))
		im.surface_add_vertex(Vector3(x, 0.002, 3.0))
		im.surface_add_vertex(Vector3(-3.0, 0.002, x))
		im.surface_add_vertex(Vector3(3.0, 0.002, x))
	im.surface_end()
	alambre.mesh = im
	var ma := StandardMaterial3D.new()
	ma.albedo_color = Color(0.5, 0.85, 1.0)
	ma.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	alambre.material_override = ma
	_taller.add_child(alambre)
	var luz := OmniLight3D.new()
	luz.position = Vector3(1.5, 4.0, 3.0)
	luz.omni_range = 14.0 * u
	luz.light_energy = 1.8
	_taller.add_child(luz)
	_taller_id = ""
	_taller_nombre.text = ""
	_taller_panel.visible = true
	muestra_categoria("Formas")
	_dice("Taller abierto: elige formas en la pestaña «Formas»; se añaden al banco.")


func _cierra_taller() -> void:
	if _taller == null:
		return
	if not _sel.is_empty() and _sel["tipo"] == "forma":
		_deselecciona()
	_taller.queue_free()
	_taller = null
	_taller_panel.visible = false


func _vacia_taller() -> void:
	if _taller == null:
		return
	if not _sel.is_empty() and _sel["tipo"] == "forma":
		_deselecciona()
	for c in _taller.get_children():
		if c.has_meta("prim"):
			c.queue_free()
	_taller_id = ""
	_taller_nombre.text = ""


func _forma_taller(prim: String, xf: Transform3D, estilo: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Forma"
	mi.mesh = _me().malla_de(prim)
	mi.transform = xf
	mi.set_meta("prim", prim)
	_taller.add_child(mi)
	_pinta_forma(mi, estilo)
	return mi


func _pinta_forma(mi: MeshInstance3D, estilo: Dictionary) -> void:
	mi.set_meta("estilo", estilo.duplicate(true))
	mi.set_surface_override_material(0, _me().material_de(estilo, null))


func _carga_en_taller(id: String) -> void:
	var d = _red().editor_disenos.get(id)
	if not (d is Dictionary):
		return
	_vacia_taller()
	for f in d.get("formas", []):
		if f is Dictionary:
			_forma_taller(str(f.get("prim", "caja")), _me().transformada(f),
				{"color": f.get("color", [0.7, 0.7, 0.72]), "emite": f.get("emite", 0.0), "metal": f.get("metal", 0.0), "alfa": f.get("alfa", 1.0)})
	_taller_id = id
	_taller_nombre.text = str(d.get("nombre", ""))
	_dice("Editando «%s»: al guardar se actualiza (y todo lo colocado con él)." % d.get("nombre", ""))


func formas_del_taller() -> Array:
	var r: Array = []
	if _taller == null:
		return r
	for c in _taller.get_children():
		if not c.has_meta("prim") or c.is_queued_for_deletion():
			continue
		var f := _xf_a_dict((c as Node3D).transform)
		f["prim"] = str(c.get_meta("prim"))
		var e: Dictionary = c.get_meta("estilo", {})
		for k in ["color", "emite", "metal", "alfa"]:
			if e.has(k):
				f[k] = e[k]
		r.append(f)
	return r


func _guarda_diseno() -> void:
	var formas := formas_del_taller()
	if formas.is_empty():
		_dice("✗ El diseño está vacío: añade formas desde la pestaña «Formas».", false)
		return
	var nombre := _taller_nombre.text.strip_edges()
	if nombre == "":
		nombre = "Diseño"
	_espera_diseno = _red().send_editor_op({"op": "diseno_guarda", "id": _taller_id, "diseno": {"nombre": nombre, "formas": formas}})


# Lo que hay bajo el raton en el taller: una de sus formas.
func _elige_taller(pos: Vector2) -> Dictionary:
	var r := _rayo(pos)
	var mejor := {}
	var mejor_t := INF
	for c in _taller.get_children():
		if not c.has_meta("prim") or c.is_queued_for_deletion():
			continue
		var t := _rayo_caja(r[0], r[1], c, (c as MeshInstance3D).get_aabb())
		if t < mejor_t:
			mejor_t = t
			mejor = {"tipo": "forma", "marco": "", "nodo": c}
	return mejor


# ------------------------------------------------------------
#  Puntos de guardado
# ------------------------------------------------------------

func _al_puntos(d: Dictionary) -> void:
	var pila: Dictionary = d.get("pila", {})
	if _pila_lbl != null:
		_pila_lbl.text = "↶ %d   ↷ %d" % [(pila.get("hechas", []) as Array).size(), (pila.get("deshechas", []) as Array).size()]
	if _puntos_lista == null:
		return
	_puntos_lista.clear()
	for p in d.get("puntos", []):
		var fecha := Time.get_datetime_string_from_unix_time(int(float(p.get("fecha", 0)) / 1000.0), true)
		var i := _puntos_lista.add_item("%s   ·   %s   ·   %s   (%d objetos)" % [p.get("nombre", ""), fecha, p.get("autor", ""), int(p.get("objetos", 0))])
		_puntos_lista.set_item_metadata(i, str(p.get("id", "")))


func _restaura_elegido() -> void:
	var sel := _puntos_lista.get_selected_items()
	if sel.is_empty():
		return
	var id := str(_puntos_lista.get_item_metadata(sel[0]))
	_confirma.dialog_text = "¿Restaurar el mapa entero a este punto?\n\n%s\n\nAntes se guarda un punto con como está ahora, y se puede deshacer." % _puntos_lista.get_item_text(sel[0])
	for c in _confirma.confirmed.get_connections():
		_confirma.confirmed.disconnect(c["callable"])
	_confirma.confirmed.connect(func(): _red().send_editor("punto_restaura", {"id": id}), CONNECT_ONE_SHOT)
	_confirma.popup_centered()


# ------------------------------------------------------------
#  Interfaz
# ------------------------------------------------------------

func _pon_modo(m: String) -> void:
	if _gizmo != null:
		_gizmo.pon_modo(m)
	_dice({"mover": "Mover", "girar": "Girar", "escalar": "Escalar / estirar"}[m])


func _dice(t: String, bien: bool = true) -> void:
	if _estado != null:
		_estado.text = t
		_estado.add_theme_color_override("font_color", Color(0.8, 0.92, 1.0) if bien else Color(1.0, 0.55, 0.5))


func _monta_interfaz() -> void:
	_raiz = Control.new()
	_raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.theme = UI.build_theme()
	add_child(_raiz)

	# --- Catalogo (izquierda) ---
	var izq := PanelContainer.new()
	izq.anchor_bottom = 1.0
	izq.offset_left = 8
	izq.offset_top = 8
	izq.offset_right = 300
	izq.offset_bottom = -64
	_raiz.add_child(izq)
	var vi := VBoxContainer.new()
	izq.add_child(vi)
	var t := Label.new()
	t.text = "🛠 EDITOR DE MAPA"
	t.add_theme_font_size_override("font_size", 18)
	vi.add_child(t)
	_busca = LineEdit.new()
	_busca.placeholder_text = "Buscar…"
	_busca.clear_button_enabled = true
	_busca.text_changed.connect(func(_x): _rellena_deco())
	vi.add_child(_busca)
	# Las categorias, todas a la vista en una cuadricula de botones: con las pestañas de un
	# TabContainer en un panel tan estrecho solo se veian dos y las demas quedaban tras unas flechas.
	_categorias = GridContainer.new()
	_categorias.columns = 3
	vi.add_child(_categorias)
	_catalogo = TabContainer.new()
	_catalogo.tabs_visible = false
	_catalogo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vi.add_child(_catalogo)
	_listas["deco"] = _lista_catalogo("Decoración")
	var formas := _lista_catalogo("Formas")
	for f in [["caja", "Cubo"], ["cilindro", "Cilindro"], ["esfera", "Esfera"], ["cono", "Cono"], ["rampa", "Rampa"],
			["toro", "Aro"], ["capsula", "Cápsula"], ["plano", "Placa"]]:
		var i := formas.add_item(f[1])
		formas.set_item_metadata(i, {"fuente": {"tipo": "forma", "ref": f[0]}})
	var otros := _lista_catalogo("Luz y texto")
	for o in [["Luz", {"fuente": {"tipo": "luz", "ref": ""}, "props": {"energia": 2.0, "alcance": 8.0, "color": [1, 0.95, 0.85]}}],
			["Foco", {"fuente": {"tipo": "luz", "ref": ""}, "props": {"energia": 4.0, "alcance": 12.0, "foco": true, "angulo": 35.0, "color": [1, 1, 1]}}],
			["Cartel de texto", {"fuente": {"tipo": "texto", "ref": ""}, "props": {"texto": "Texto", "tamano": 1.0, "color": [1, 1, 1]}}]]:
		var i := otros.add_item(o[0])
		otros.set_item_metadata(i, o[1])
	_rellena_modelos()
	_listas["disenos"] = _lista_catalogo("Mis diseños")
	var gente := _lista_catalogo("Personajes")
	for a in AVATAR.atuendos("Masculino"):
		var i := gente.add_item(str(a).replace("_", " "))
		gente.set_item_metadata(i, {"fuente": {"tipo": "personaje", "ref": ""}, "props": {"atuendo": str(a), "anim": "Idle"}})
	for a in AVATAR.atuendos("Femenino"):
		var i := gente.add_item(str(a).replace("_", " ") + " (F)")
		gente.set_item_metadata(i, {"fuente": {"tipo": "personaje", "ref": ""}, "props": {"atuendo": "Femenino_" + str(a), "anim": "Idle"}})
	var ayuda := Label.new()
	ayuda.text = "Clic en la lista y luego en el mundo.\nMayús: poner varios. Esc: cancelar.\nElegir varios: Mayús/Ctrl+clic o recuadro."
	ayuda.add_theme_font_size_override("font_size", 11)
	ayuda.add_theme_color_override("font_color", Color(0.6, 0.68, 0.78))
	vi.add_child(ayuda)

	# --- Inspector (derecha) ---
	var der := PanelContainer.new()
	der.anchor_left = 1.0
	der.anchor_right = 1.0
	der.anchor_bottom = 1.0
	der.offset_left = -330
	der.offset_right = -8
	der.offset_top = 8
	der.offset_bottom = -64
	_raiz.add_child(der)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	der.add_child(sc)
	_inspector = VBoxContainer.new()
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_inspector)
	_titulo_sel = Label.new()
	_titulo_sel.add_theme_font_size_override("font_size", 16)
	_titulo_sel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector.add_child(_titulo_sel)
	_detalle = VBoxContainer.new()
	_inspector.add_child(_detalle)
	for fila in [["pos", "Posición", -1e6, 1e6, 0.01], ["rot", "Giro (°)", -360.0, 360.0, 0.5], ["esc", "Escala", 0.05, 50.0, 0.01]]:
		var l := Label.new()
		l.text = fila[1]
		_detalle.add_child(l)
		var h := HBoxContainer.new()
		_detalle.add_child(h)
		for i in 3:
			var s := SpinBox.new()
			s.min_value = fila[2]
			s.max_value = fila[3]
			s.step = fila[4]
			s.allow_greater = true
			s.allow_lesser = true
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			s.prefix = ["X", "Y", "Z"][i]
			s.value_changed.connect(func(_v): _cambia_transformada())
			h.add_child(s)
			_campos["%s%d" % [fila[0], i]] = s
	var solido := CheckBox.new()
	solido.text = "Sólido (no se atraviesa)"
	solido.toggled.connect(func(v):
		if not _pinta_inspector_en_curso:
			_encola({"solido": v}))
	_detalle.add_child(solido)
	_campos["solido"] = solido
	var oculto := CheckBox.new()
	oculto.text = "Oculto"
	oculto.toggled.connect(func(v):
		if not _pinta_inspector_en_curso:
			_encola({"oculto": v}))
	_detalle.add_child(oculto)
	_campos["oculto"] = oculto
	_detalle.add_child(HSeparator.new())
	var lc := Label.new()
	lc.text = "Color"
	_detalle.add_child(lc)
	_piezas = OptionButton.new()
	_piezas.fit_to_longest_item = false
	_piezas.item_selected.connect(func(_i): _pinta_color())
	_detalle.add_child(_piezas)
	_color = ColorPickerButton.new()
	_color.custom_minimum_size = Vector2(0, 28)
	_color.color_changed.connect(func(_c): _cambia_color())
	_detalle.add_child(_color)
	for s in [["emite", "Brillo", 0.0, 10.0], ["metal", "Metal", 0.0, 1.0], ["rugosidad", "Rugosidad", 0.0, 1.0], ["alfa", "Opacidad", 0.0, 1.0]]:
		var d := _deslizador(s[2], s[3], 0.0, func(_v): _cambia_color())
		_fila(_detalle, s[1], d)
		_sliders[s[0]] = d
	var quita := Button.new()
	quita.text = "Quitar color"
	quita.pressed.connect(_quita_color)
	_detalle.add_child(quita)
	_detalle.add_child(HSeparator.new())
	_props_caja = VBoxContainer.new()
	_detalle.add_child(_props_caja)
	var botones := HBoxContainer.new()
	_inspector.add_child(botones)
	var dup := Button.new()
	dup.text = "Duplicar"
	dup.pressed.connect(_duplica)
	botones.add_child(dup)
	_campos["duplica"] = dup
	var res := Button.new()
	res.text = "Restaurar original"
	res.pressed.connect(func():
		_red().send_editor_op({"op": "restaura_fija", "clave": _sel["clave"]})
		_deselecciona())
	botones.add_child(res)
	_campos["restaura"] = res
	var borra := Button.new()
	borra.text = "Borrar"
	borra.pressed.connect(_borra)
	botones.add_child(borra)
	_inspector.visible = false

	# --- Barra de abajo ---
	var abajo := PanelContainer.new()
	abajo.anchor_top = 1.0
	abajo.anchor_bottom = 1.0
	abajo.anchor_right = 1.0
	abajo.offset_left = 8
	abajo.offset_right = -8
	abajo.offset_top = -56
	abajo.offset_bottom = -8
	_raiz.add_child(abajo)
	var hb := HBoxContainer.new()
	abajo.add_child(hb)
	for b in [["Mover [W]", "mover"], ["Girar [E]", "girar"], ["Escalar [R]", "escalar"]]:
		var bt := Button.new()
		bt.text = b[0]
		var modo: String = b[1]
		bt.pressed.connect(func(): _pon_modo(modo))
		hb.add_child(bt)
	var ejes := Button.new()
	ejes.text = "Ejes [G]"
	ejes.pressed.connect(func():
		_locales = not _locales
		_dice("Ejes " + ("del objeto" if _locales else "del marco")))
	hb.add_child(ejes)
	hb.add_child(VSeparator.new())
	var des := Button.new()
	des.text = "↶ Deshacer"
	des.pressed.connect(func(): _red().send_editor("deshacer"))
	hb.add_child(des)
	var reh := Button.new()
	reh.text = "↷ Rehacer"
	reh.pressed.connect(func(): _red().send_editor("rehacer"))
	hb.add_child(reh)
	_pila_lbl = Label.new()
	hb.add_child(_pila_lbl)
	var pts := Button.new()
	pts.text = "💾 Puntos de guardado"
	pts.pressed.connect(func():
		_red().send_editor("puntos")
		_puntos_ventana.popup_centered(Vector2i(640, 420)))
	hb.add_child(pts)
	var tal := Button.new()
	tal.text = "✎ Taller de diseños"
	tal.pressed.connect(_abre_taller)
	hb.add_child(tal)
	hb.add_child(VSeparator.new())
	_estado = Label.new()
	_estado.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_estado.clip_text = true
	hb.add_child(_estado)
	var cerrar := Button.new()
	cerrar.text = "Cerrar [F10]"
	cerrar.pressed.connect(cierra)
	hb.add_child(cerrar)

	# --- Recuadro de seleccion ---
	_recuadro_ui = Panel.new()
	_recuadro_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recuadro_ui.visible = false
	var sr := StyleBoxFlat.new()
	sr.bg_color = Color(0.3, 0.65, 1.0, 0.12)
	sr.border_color = Color(0.45, 0.8, 1.0, 0.9)
	sr.set_border_width_all(1)
	_recuadro_ui.add_theme_stylebox_override("panel", sr)
	_raiz.add_child(_recuadro_ui)

	# --- Panel del taller (arriba, en el centro) ---
	_taller_panel = PanelContainer.new()
	_taller_panel.anchor_left = 0.5
	_taller_panel.anchor_right = 0.5
	_taller_panel.offset_left = -330
	_taller_panel.offset_right = 330
	_taller_panel.offset_top = 8
	_taller_panel.offset_bottom = 52
	_taller_panel.visible = false
	_raiz.add_child(_taller_panel)
	var th := HBoxContainer.new()
	_taller_panel.add_child(th)
	var tl := Label.new()
	tl.text = "✎ Taller"
	th.add_child(tl)
	_taller_nombre = LineEdit.new()
	_taller_nombre.placeholder_text = "Nombre del diseño"
	_taller_nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(_taller_nombre)
	for b in [["Guardar", _guarda_diseno], ["Nuevo", _vacia_taller], ["Salir", _cierra_taller]]:
		var bt := Button.new()
		bt.text = b[0]
		bt.pressed.connect(b[1])
		th.add_child(bt)
	var bd := Button.new()
	bd.text = "Borrar diseño"
	bd.pressed.connect(func():
		if _taller_id != "":
			_red().send_editor_op({"op": "diseno_borra", "id": _taller_id})
			_vacia_taller())
	th.add_child(bd)

	# --- Ventana de puntos de guardado ---
	_puntos_ventana = Window.new()
	_puntos_ventana.title = "Puntos de guardado del mapa"
	_puntos_ventana.visible = false
	_puntos_ventana.close_requested.connect(func(): _puntos_ventana.hide())
	_raiz.add_child(_puntos_ventana)
	var pm := MarginContainer.new()
	pm.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right", "top", "bottom"]:
		pm.add_theme_constant_override("margin_" + lado, 10)
	_puntos_ventana.add_child(pm)
	var pv := VBoxContainer.new()
	pm.add_child(pv)
	var ph := HBoxContainer.new()
	pv.add_child(ph)
	_puntos_nombre = LineEdit.new()
	_puntos_nombre.placeholder_text = "Nombre del punto (p. ej. «antes de la feria»)"
	_puntos_nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(_puntos_nombre)
	var crea := Button.new()
	crea.text = "Guardar punto"
	crea.pressed.connect(func():
		_red().send_editor("punto_crea", {"nombre": _puntos_nombre.text})
		_puntos_nombre.text = "")
	ph.add_child(crea)
	_puntos_lista = ItemList.new()
	_puntos_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(_puntos_lista)
	var rest := Button.new()
	rest.text = "Restaurar el elegido…"
	rest.pressed.connect(_restaura_elegido)
	pv.add_child(rest)
	_confirma = ConfirmationDialog.new()
	_confirma.title = "Restaurar"
	_raiz.add_child(_confirma)


func _lista_catalogo(titulo: String) -> ItemList:
	var l := ItemList.new()
	l.name = titulo
	l.fixed_icon_size = Vector2i(36, 36)
	l.item_selected.connect(func(i): _elige_catalogo(l, i))
	_catalogo.add_child(l)
	var b := Button.new()
	b.text = titulo
	b.toggle_mode = true
	b.button_group = _grupo_categorias
	b.clip_text = true
	b.tooltip_text = titulo
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(func(): muestra_categoria(titulo))
	b.set_pressed_no_signal(_catalogo.get_child_count() == 1)
	_categorias.add_child(b)
	return l


# Pone a la vista una categoria del catalogo (y marca su boton).
func muestra_categoria(titulo: String) -> void:
	var l := _catalogo.get_node_or_null(titulo)
	if l == null:
		return
	_catalogo.current_tab = _catalogo.get_tab_idx_from_control(l)
	for b in _categorias.get_children():
		(b as Button).set_pressed_no_signal((b as Button).text == titulo)


func _fila(padre: Control, etiqueta: String, control: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = etiqueta
	l.custom_minimum_size = Vector2(90, 0)
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	padre.add_child(h)


func _deslizador(a: float, b: float, v: float, al_cambiar: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = (b - a) / 100.0
	s.value = v
	s.custom_minimum_size = Vector2(120, 20)
	s.value_changed.connect(func(x): al_cambiar.call(x))
	return s


func _numero(a: float, b: float, v: float, al_cambiar: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = a
	s.max_value = b
	s.step = 0.1
	s.value = v
	s.value_changed.connect(func(x): al_cambiar.call(x))
	return s
