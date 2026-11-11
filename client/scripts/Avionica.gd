extends Node3D

# ============================================================
#  AVIONICA DE LA CABINA
#
#  Las pantallas del tablero, de verdad: cada una es un SubViewport
#  pequeño que se dibuja cada fotograma y se pega como textura al
#  cristal del instrumento. No son placas de color con una luz detras,
#  que es lo que habia: son instrumentos que leen el estado de la nave.
#
#  A BAJA RESOLUCION Y SIN FILTRAR, a proposito. 256 x 128 magnificados
#  sobre un cristal de medio metro dan pixeles gordos, que es el aspecto
#  de la referencia. Con filtrado bilineal se ven borrosas y parecen un
#  error; con NEAREST parecen un tubo de fosforo.
#
#  SOLO PARA EL JUGADOR LOCAL. Son tres viewports que se redibujan a
#  cada fotograma: montarlos en las naves de los demas, que ni siquiera
#  tienen cabina, seria pagarlos por nada.
# ============================================================

const LIENZO := preload("res://scripts/AvionicaLienzo.gd")
# El de las pantallas de verdad de la Freelancer, en alta definicion.
const MFD := preload("res://scripts/MFDLienzo.gd")
# Las MFD se redibujan a este ritmo, no a cada fotograma: son seis
# lienzos grandes y lo que enseñan no cambia a 144 Hz.
const HZ_MFD := 30.0
const CABINA := preload("res://scripts/CabinaFreelancer.gd")
const PANTALLA_TELE := preload("res://shaders/pantalla_tele.gdshader")

# Placas de interruptores que se pulsan igual que las pantallas (la consola
# de la cabina, sentado). Un boton de placa se señala como "ctl:<id>".
var placas: Array = []

# Tamaño del lienzo. El ancho manda: 256 sobre una pantalla de 0.60 en
# el mundo son pixeles de unos 2,3 mm de nave, bien visibles.
const ANCHO := 256
const ALTO := 128

# Brillo del cristal. Las pantallas son lo unico encendido de la cabina,
# asi que de noche son la unica referencia y no pueden quedarse cortas.
const BRILLO := 1.6

# Se emite al pulsar un boton de cualquier pantalla. Quien lo escucha
# -ShipController- es quien sabe que hacer; esto solo sabe donde se ha
# pulsado.
signal pulsado(id: String)

var _lienzos: Array = []
# Un cristal por pantalla, con lo que hace falta para apuntarle: su
# malla, su lienzo y su tamaño en el mundo.
var _cristales: Array = []
var _encendida: bool = false
var _senalado: String = ""
# El lienzo del boton señalado: los de pagina y listas los resuelve el.
var _senalado_lienzo: Control = null
var _t_mfd := 0.0


# `sitios` es lo que devuelve CockpitInterior.pantallas(): una entrada
# por instrumento, con su sitio en el espacio del OJO DEL PILOTO.
func monta(sitios: Array) -> void:
	for s in sitios:
		var vp := SubViewport.new()
		# Cada pantalla lleva el lienzo que le cuadra. Con uno solo para
		# todas, la cinta de avisos -que es apaisada y baja- estiraba un
		# lienzo de 2:1 sobre un cristal de 1,6:1 y las letras salian
		# achatadas.
		vp.size = s.get("lienzo", Vector2i(ANCHO, ALTO))
		vp.transparent_bg = false
		# Se redibuja siempre: los instrumentos cambian cada fotograma.
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		# Sin filtrar y sin corrección de escala: pixel de lienzo, pixel
		# de pantalla.
		vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		add_child(vp)

		var es_mfd := bool(s.get("mfd", false))
		var lienzo: Control = MFD.new() if es_mfd else LIENZO.new()
		lienzo.modo = str(s.get("modo", "vuelo"))
		if es_mfd:
			# Alta definicion: filtrado y con las lineas suavizadas.
			vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
			vp.msaa_2d = Viewport.MSAA_4X
		lienzo.size = Vector2(vp.size)
		vp.add_child(lienzo)
		_lienzos.append(lienzo)

		var quad := QuadMesh.new()
		quad.size = Vector2(float(s.get("ancho", 0.5)), float(s.get("alto", 0.25)))

		# El cristal, con un toque de tele vieja que no mueve las letras
		# (shaders/pantalla_tele.gdshader). Sin caras ocultas: se ve desde
		# dentro de la cabina y en angulo, y sin eso media pantalla
		# desaparece al asomarse.
		var mat := ShaderMaterial.new()
		mat.shader = PANTALLA_TELE
		mat.set_shader_parameter("imagen_lineal", vp.get_texture())
		mat.set_shader_parameter("imagen_pixel", vp.get_texture())
		mat.set_shader_parameter("pixelada", not es_mfd)
		# Las MFD, menos brillo que el fosforo: con 1,6 el blanco se quemaba
		# y las letras se comian unas a otras.
		mat.set_shader_parameter("brillo", 1.05 if es_mfd else BRILLO)

		var mi := MeshInstance3D.new()
		mi.name = "Pantalla_" + str(s.get("modo", "?"))
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# La camara vive dentro de esta malla: sin margen, el recorte por
		# caja envolvente la hace parpadear al mirar de lado.
		mi.extra_cull_margin = 8.0
		mi.transform = Transform3D(s.get("base", Basis()), s.get("centro", Vector3.ZERO))
		add_child(mi)

		_cristales.append({
			"mi": mi, "lienzo": lienzo,
			"ancho": quad.size.x, "alto": quad.size.y,
			"pixeles": Vector2(vp.size),
		})


# Apaga los lienzos al salir de la cabina.
#
# Ocultar la malla no basta: un SubViewport en UPDATE_ALWAYS se sigue
# rasterizando aunque nadie lo mire, asi que en vista de persecucion se
# estarian pagando tres dibujados por fotograma por unas pantallas que no
# estan en pantalla.
func enciende(encendida: bool) -> void:
	_encendida = encendida
	if not encendida:
		_senalado = ""
		for l in _lienzos:
			l.senalado = ""
	for hijo in get_children():
		var vp := hijo as SubViewport
		if vp != null:
			if encendida:
				vp.render_target_update_mode = SubViewport.UPDATE_ONCE if vp.get_child(0) is MFD \
					else SubViewport.UPDATE_ALWAYS
			else:
				vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


# Le pasa el estado a todos los instrumentos. Cada uno coge lo suyo.
func actualiza(datos: Dictionary) -> void:
	var toca_mfd := false
	var ahora := Time.get_ticks_msec() / 1000.0
	if ahora - _t_mfd >= 1.0 / HZ_MFD:
		_t_mfd = ahora
		toca_mfd = true
	for l in _lienzos:
		l.datos = datos
		if toca_mfd or not (l is MFD):
			l.queue_redraw()
			if l is MFD and _encendida:
				# Las MFD solo se rasterizan cuando cambian (30 veces por
				# segundo), no a cada fotograma: son seis lienzos grandes
				# con antialias.
				(l.get_parent() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


# Una copia de cada cristal bajo `padre`, con el MISMO lienzo: la cabina
# de la copia del interior por la que se camina enseña lo mismo que la de
# la nave que vuela, y se pulsa igual. `padre` tiene que estar en las
# mismas coordenadas que el nodo de esta avionica (la raiz del .glb).
func espejo(padre: Node3D) -> Array:
	var hechos: Array = []
	for c in _cristales.duplicate():
		if c.get("espejo", false):
			continue
		var mi: MeshInstance3D = c["mi"]
		var copia := MeshInstance3D.new()
		copia.name = mi.name + "_Espejo"
		copia.mesh = mi.mesh
		copia.material_override = mi.material_override
		copia.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copia.extra_cull_margin = 8.0
		copia.transform = transform * mi.transform
		padre.add_child(copia)
		var e: Dictionary = c.duplicate()
		e["mi"] = copia
		e["espejo"] = true
		_cristales.append(e)
		hechos.append(copia)
	return hechos


# Quita las copias: la vista del interior se desmonta. Por la marca y no por
# is_instance_valid, que la vista se borra con queue_free y sus copias
# siguen vivas hasta el final del fotograma.
func _limpia_espejos() -> void:
	var vivos: Array = []
	for c in _cristales:
		if not c.get("espejo", false) and is_instance_valid(c["mi"]):
			vivos.append(c)
	_cristales = vivos


# Si hay un puntero de fuera (el piloto a pie apunta con el centro de la
# vista), el raton no manda.
var puntero_externo := false


func _ready() -> void:
	# El rayo del raton se tira DESPUES de mover la camara (CameraOrbit,
	# prioridad 100) y la nave (-100): con la camara del fotograma anterior
	# el puntero se desplazaba de lo que se ve, tanto mas cuanto mas se
	# movia la vista (volando, con el cabeceo o al girar la cabeza).
	process_priority = 200


func _process(_delta: float) -> void:
	if not _encendida or puntero_externo:
		return
	# Con el raton capturado (volando), el puntero no esta en la pantalla:
	# nada señalado.
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _senalado != "":
			_pon_senalado("", null, Vector2(-1, -1))
		return
	senala(get_viewport().get_mouse_position())


# Id del boton señalado, o vacio.
func senalado() -> String:
	return _senalado


# Pulsa el boton señalado, si lo hay. Separada del manejador del raton
# para poder medirla: un banco no tiene raton.
func pulsa() -> void:
	if _senalado == "":
		return
	# Los interruptores de verdad (rampa, luces, avionica, motores...)
	# encienden o apagan segun su propio estado: los pone accion_cabina,
	# via pulsado.emit() mas abajo. Aqui solo el chasquido generico de
	# lo que no es un interruptor (paginas, seleccion de objetivo...).
	var es_interruptor := _senalado.begins_with("ctl:") or _senalado == "motores"
	if not es_interruptor:
		var audio := get_node_or_null("/root/Main/ShipAudio")
		if audio and audio.has_method("clic"):
			audio.clic()
	if _senalado.begins_with("ctl:"):
		CABINA.hunde(placas, _senalado.substr(4))
	# Cambiar de pagina, bajar una lista o el zoom del radar son cosa de
	# la propia pantalla.
	if _senalado_lienzo != null and _senalado_lienzo.has_method("pulsa") and _senalado_lienzo.pulsa(_senalado):
		return
	pulsado.emit(_senalado)


# Que boton hay bajo un punto de la PANTALLA. Publica por lo mismo que
# `pulsa`: un banco no tiene raton, y esto es geometria que hay que poder
# comprobar.
#
# Se hace a mano y no con fisica: son cuatro rectangulos y montarles
# cuerpos de colision -que ademas habria que mantener en su sitio al
# girarlos- para responder a un raton es mucho aparato para una
# interseccion de recta y plano.
func senala(punto: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	senala_rayo(cam.project_ray_origin(punto), cam.project_ray_normal(punto))


# Lo mismo con un rayo cualquiera, en coordenadas de mundo. Devuelve el
# boton señalado. Tambien marca donde cae el rayo en la pantalla (el
# circulito que sigue a la mirada del piloto a pie).
func senala_rayo(origen: Vector3, rayo: Vector3, alcance: float = INF) -> String:
	var elegido := ""
	var lienzo_elegido: Control = null
	var punto_elegido := Vector2(-1, -1)
	var mas_cerca := alcance
	for c in _cristales:
		if not is_instance_valid(c["mi"]):
			continue
		var mi: MeshInstance3D = c["mi"]
		if not mi.is_visible_in_tree():
			continue
		var inv := mi.global_transform.affine_inverse()
		var o: Vector3 = inv * origen
		var d: Vector3 = inv.basis * rayo
		if absf(d.z) < 0.000001:
			continue
		var k: float = -o.z / d.z
		# Detras de la camara no cuenta.
		if k <= 0.0:
			continue
		var dist := (mi.global_transform.basis * (d * k)).length()
		if dist >= mas_cerca:
			continue
		var p: Vector3 = o + d * k
		var an: float = c["ancho"]
		var al: float = c["alto"]
		if absf(p.x) > an * 0.5 or absf(p.y) > al * 0.5:
			continue

		# Del cristal al lienzo. La y se da la vuelta: en el lienzo crece
		# hacia abajo y en la malla hacia arriba.
		var px: Vector2 = c["pixeles"]
		var u := Vector2((p.x / an + 0.5) * px.x, (0.5 - p.y / al) * px.y)
		mas_cerca = dist
		lienzo_elegido = c["lienzo"]
		punto_elegido = u
		elegido = ""
		for b in c["lienzo"].botones:
			if (b["rect"] as Rect2).has_point(u):
				elegido = str(b["id"])
				break
	# Un interruptor de placa por delante de la pantalla gana.
	if not placas.is_empty():
		var b := CABINA.boton_en_rayo(placas, origen, rayo, minf(mas_cerca, 3.0))
		if not b.is_empty():
			elegido = "ctl:" + str(b["id"])
			lienzo_elegido = null
			punto_elegido = Vector2(-1, -1)
	_pon_senalado(elegido, lienzo_elegido, punto_elegido)
	return elegido


func _pon_senalado(id: String, lienzo: Control, punto: Vector2) -> void:
	for l in _lienzos:
		var antes: Vector2 = l.get("puntero") if "puntero" in l else Vector2(-1, -1)
		var ahora := punto if l == lienzo else Vector2(-1, -1)
		if "puntero" in l and antes != ahora:
			l.puntero = ahora
			l.queue_redraw()
	if id == _senalado and lienzo == _senalado_lienzo:
		return
	_senalado = id
	_senalado_lienzo = lienzo
	for l in _lienzos:
		l.senalado = id if l == lienzo else ""
		l.queue_redraw()
		if l is MFD and _encendida:
			(l.get_parent() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	# El cursor cambia a una mano sobre algo que se puede pulsar.
	if not puntero_externo and DisplayServer.get_name() != "headless":
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if id != "" else Input.CURSOR_ARROW)


func _unhandled_input(evento: InputEvent) -> void:
	if not _encendida:
		return
	# La rueda sobre una pantalla baja o sube su lista.
	if evento is InputEventMouseButton and evento.pressed and _senalado_lienzo != null \
			and evento.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] \
			and _senalado_lienzo.has_method("rueda"):
		_senalado_lienzo.rueda(1 if evento.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		get_viewport().set_input_as_handled()
		return
	if _senalado == "":
		return
	if not (evento is InputEventMouseButton):
		return
	if evento.button_index != MOUSE_BUTTON_LEFT or not evento.pressed:
		return
	# Se marca como atendida: sin esto, el mismo clic que pulsa un boton
	# de la cabina fija tambien de objetivo lo que haya detras.
	get_viewport().set_input_as_handled()
	pulsa()


# Donde esta, en el mundo, un punto del lienzo de una pantalla. Lo usan
# los bancos para apuntar a un boton sin tener raton.
func punto_de(modo: String, en_lienzo: Vector2) -> Vector3:
	for c in _cristales:
		if c["lienzo"].modo != modo or not is_instance_valid(c["mi"]):
			continue
		var px: Vector2 = c["pixeles"]
		var local := Vector3(
			(en_lienzo.x / px.x - 0.5) * float(c["ancho"]),
			(0.5 - en_lienzo.y / px.y) * float(c["alto"]),
			0.0)
		return (c["mi"] as MeshInstance3D).global_transform * local
	return Vector3.ZERO


# Los botones que dibuja ahora mismo una pantalla.
func botones_de(modo: String) -> Array:
	for c in _cristales:
		if c["lienzo"].modo == modo:
			return c["lienzo"].botones
	return []
