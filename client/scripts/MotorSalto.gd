extends Node

# ============================================================
#  EL MOTOR DE SALTO: EL RITUAL DE LA PALANCA
#
#  Antes, elegir una estrella en el mapa [F4] y pulsar Saltar bastaba: a
#  los seis segundos la nave estaba en otro sistema. Ahora el mapa solo FIJA
#  EL RUMBO y el salto hay que hacerlo a los mandos, como en las peliculas:
#
#    1. [F4], una estrella, "Fijar rumbo": el motor se carga (salto_carga_s).
#       En el cielo aparece la estrella de destino (el faro) y en el cristal
#       su marca, con el cono en el que hay que meter el morro.
#    2. Cargado, queda LISTO y espera. Hay que poner el morro hacia la
#       estrella (menos de salto_alinea_grados) e ir hacia ella a
#       salto_vel_min o mas.
#    3. [K]: el piloto suelta la palanca de empuje, agarra la de salto del
#       pedestal y TIRA HACIA ARRIBA (PilotoSentado.tira_palanca; en cabina
#       la cabeza baja a mirarla). Arriba del todo se pide el salto
#       (c_salto_palanca) y el servidor vuelve a mirar rumbo y velocidad.
#    4. Entrada: las estrellas se estiran en lineas (EfectoHiperespacio),
#       el campo de vision se abre y, en un destello, cambio de sistema.
#    5. Tunel azul mientras el sistema nuevo se monta, y salida: las lineas
#       se encogen a puntos y aparece el cielo nuevo. La palanca baja.
#
#  El servidor manda (server/juego/salto.js): aqui solo se guia, se anima y
#  se pide. La direccion de la estrella la da el servidor (Galaxia.direccion)
#  en coordenadas del mundo.
# ============================================================

const EFECTO := preload("res://scripts/EfectoHiperespacio.gd")
const SONIDOS := preload("res://scripts/SonidosSalto.gd")
const UIStyle := preload("res://scripts/UIStyle.gd")

const TECLA := KEY_K

const MOTIVOS_PALANCA := {
	"desalineado": "Palanca bloqueada: el morro no apunta a la estrella",
	"lenta": "Palanca bloqueada: falta velocidad hacia la estrella",
	"cargando": "El motor de salto aún está cargando",
	"sin_rumbo": "No hay rumbo de salto: elige destino en el mapa [F4]",
	"mandos": "Siéntate a los mandos para saltar",
}

# Lo minimo que dura el tunel tras el cambio de sistema, y la salida.
const TUNEL_MIN := 1.6
const SALIDA := 1.1
# Distancia a la que se pinta el faro de la estrella (m) y su tamaño
# angular (grados): por delante de todo lo del sistema y antes del `far`.
const FARO_DIST := 30000.0
const FARO_GRADOS := 2.2

# "", carga, listo, palanca (la mano va), entrada, tunel, salida.
var fase := ""
var destino := ""
var dir := Vector3.ZERO
var alinea := 8.0
var vel_min := 100.0
var tipo_estrella := "blanca"
var _hasta_ms := 0.0
var _entra_s := 2.2
var _t := 0.0
# Lo que se mide de la nave propia cada fotograma.
var angulo := 180.0
var vel_hacia := 0.0
var _vel := Vector3.ZERO
var _pos_ant := Vector3.INF
var _nave_ant: Node = null
var _aviso := ""
var _aviso_t := 0.0
var _llego := false

var _efecto: Node3D
var _faro: MeshInstance3D
var _faro_mat: ShaderMaterial
var _hud: Label
var _destello: ColorRect
var _destello_a := 0.0
var _destello_ms := 0.0
const DESTELLO_DURA := 0.45
var _sonido: AudioStreamPlayer
var _bucle: AudioStreamPlayer


func _ready() -> void:
	name = "MotorSalto"
	add_to_group("motor_salto")
	_efecto = EFECTO.new()
	add_child(_efecto)
	_monta_faro()
	_monta_hud()
	_sonido = AudioStreamPlayer.new()
	_sonido.volume_db = -6.0
	add_child(_sonido)
	_bucle = AudioStreamPlayer.new()
	_bucle.volume_db = -10.0
	add_child(_bucle)
	NetworkManager.salto.connect(_al_salto)
	NetworkManager.mapa_galaxia.connect(_al_mapa)
	NetworkManager.system_changed.connect(_al_cambio_sistema)


# ------------------------------------------------------------
#  Lo que se lee desde fuera (HudCristal, MapaGalactico, bancos)
# ------------------------------------------------------------

## Hay rumbo de salto fijado (cargando, listo o tirando).
func con_rumbo() -> bool:
	return fase in ["carga", "listo", "palanca"]


## Segundos que le quedan a la carga.
func queda_carga() -> float:
	return maxf(0.0, (_hasta_ms - Time.get_ticks_msec()) / 1000.0)


func alineado() -> bool:
	return angulo <= alinea


func rapido() -> bool:
	return vel_min <= 0.0 or vel_hacia >= vel_min


## Todo listo para tirar de la palanca.
func a_punto() -> bool:
	return fase == "listo" and alineado() and rapido() and _a_los_mandos()


## Lo que se esta haciendo del salto (para no pisar la tecla K a pie).
func quiere_tecla() -> bool:
	return con_rumbo() and _a_los_mandos()


func nombre_destino() -> String:
	var mapa = _main().get("mapa_galactico") if _main() else null
	if mapa and mapa.has_method("_estrella"):
		var e: Dictionary = mapa._estrella(destino)
		if not e.is_empty():
			return mapa.nombre_corto(e)
	return destino


# ------------------------------------------------------------
#  Red
# ------------------------------------------------------------

func _guia(d: Dictionary) -> void:
	if d.get("dir") is Dictionary:
		var v: Dictionary = d["dir"]
		dir = Vector3(float(v.get("x", 0)), float(v.get("y", 0)), float(v.get("z", 0))).normalized()
	alinea = float(d.get("alinea", alinea))
	vel_min = float(d.get("velMin", vel_min))
	if d.has("destino") and d["destino"] != null:
		destino = str(d["destino"])
	var mapa = _main().get("mapa_galactico") if _main() else null
	if mapa and mapa.has_method("_estrella"):
		var e: Dictionary = mapa._estrella(destino)
		if not e.is_empty():
			tipo_estrella = str(e.get("tipo", "blanca"))


func _al_salto(d: Dictionary) -> void:
	var estado := str(d.get("estado", ""))
	match estado:
		"cargando":
			_guia(d)
			fase = "carga"
			_hasta_ms = Time.get_ticks_msec() + float(d.get("segundos", 6.0)) * 1000.0
			_suena(SONIDOS.carga())
			_luz("carga")
		"listo":
			_guia(d)
			if fase in ["", "carga"]:
				fase = "listo"
				_suena(SONIDOS.listo())
		"palanca_no":
			_guia(d)
			if fase == "palanca" or fase == "listo":
				fase = "listo" if str(d.get("motivo", "")) != "cargando" else "carga"
			_baja_palanca()
			var txt: String = MOTIVOS_PALANCA.get(str(d.get("motivo", "")), "La palanca no entra")
			if d.has("angulo") and str(d.get("motivo", "")) == "desalineado":
				txt += tr(" (%d° de %d)") % [roundi(float(d["angulo"])), roundi(alinea)]
			if d.has("vel") and str(d.get("motivo", "")) == "lenta":
				txt += tr(" (%d de %d m/s)") % [roundi(float(d["vel"])), roundi(vel_min)]
			_avisa(txt)
			_suena(SONIDOS.denegado())
		"entrando":
			_guia(d)
			fase = "entrada"
			_t = 0.0
			_entra_s = float(d.get("segundos", 2.2))
			_llego = false
			_efecto.entrada(_entra_s)
			_suena(SONIDOS.entrada(_entra_s))
			_luz("salto")
		"hecho":
			# El s_system_changed llega justo antes: el tunel ya esta puesto.
			if fase == "entrada":
				_al_cambio_sistema("", "")
		"cancelado", "rechazado":
			if fase in ["carga", "listo", "palanca", "entrada"]:
				_baja_palanca()
				_luz("")
				fase = ""
				_efecto.para()
			var mapa = _main().get("mapa_galactico") if _main() else null
			if mapa and estado == "cancelado":
				var txt: String = mapa.MOTIVOS.get(str(d.get("motivo", "")), "Salto cancelado")
				_avisa(txt)


func _al_mapa(d: Dictionary) -> void:
	# Al abrir el mapa con una carga en marcha (tras reconectar, por ejemplo).
	var c = d.get("carga")
	if c is Dictionary and fase == "":
		_guia(c)
		var f := str(c.get("fase", "carga"))
		fase = "listo" if f == "listo" else "carga"
		_hasta_ms = Time.get_ticks_msec() + float(c.get("quedaMs", 0.0))
		_luz("carga" if fase == "carga" else "listo")


func _al_cambio_sistema(_id, _n) -> void:
	if fase == "entrada":
		fase = "tunel"
		_t = 0.0
		_llego = false
		_efecto.tunel()
		_destello_flash(0.8)
		_bucle.stream = SONIDOS.tunel()
		_bucle.play()
	elif fase in ["carga", "listo", "palanca"]:
		# Cambio de sistema por otra via (una puerta): el rumbo ya no vale.
		fase = ""
		_luz("")
		_efecto.para()


# ------------------------------------------------------------
#  La palanca
# ------------------------------------------------------------

func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == TECLA):
		return
	if not con_rumbo() or not _a_los_mandos():
		return
	get_viewport().set_input_as_handled()
	tira()


## Tirar de la palanca de salto (la tecla, o un banco). Si no se dan las
## condiciones no hay gesto: la palanca esta bloqueada y se dice por que.
func tira() -> void:
	if fase == "palanca":
		return
	if fase == "carga":
		_avisa(MOTIVOS_PALANCA["cargando"] + tr(" (%.1f s)") % queda_carga())
		_suena(SONIDOS.denegado())
		return
	if fase != "listo":
		return
	if not _a_los_mandos():
		_avisa(MOTIVOS_PALANCA["mandos"])
		return
	if not alineado():
		_avisa(MOTIVOS_PALANCA["desalineado"] + tr(" (%d° de %d)") % [roundi(angulo), roundi(alinea)])
		_suena(SONIDOS.denegado())
		return
	if not rapido():
		_avisa(MOTIVOS_PALANCA["lenta"] + tr(" (%d de %d m/s)") % [roundi(vel_hacia), roundi(vel_min)])
		_suena(SONIDOS.denegado())
		return
	var nave := _nave()
	fase = "palanca"
	_t = 0.0
	_aviso = ""
	_aviso_t = 0.0
	if nave and nave.has_method("tira_palanca_salto"):
		nave.tira_palanca_salto(_palanca_arriba)
	else:
		_palanca_arriba()


func _palanca_arriba() -> void:
	if fase != "palanca":
		return
	_suena(SONIDOS.clac())
	NetworkManager.send_salto_palanca()


func _baja_palanca() -> void:
	var nave := _nave()
	if nave and nave.has_method("baja_palanca_salto"):
		nave.baja_palanca_salto()


func _luz(estado: String) -> void:
	var nave := _nave()
	if nave and nave.has_method("luz_palanca_salto"):
		nave.luz_palanca_salto(estado)


# ------------------------------------------------------------
#  Cada fotograma
# ------------------------------------------------------------

func _process(delta: float) -> void:
	var nave := _nave()
	_mide(nave, delta)
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso = ""
	match fase:
		"carga":
			if queda_carga() <= 0.0:
				# El servidor dira "listo"; mientras, la luz sigue latiendo.
				pass
			_luz("carga")
		"listo":
			_luz("listo")
		"palanca":
			_t += delta
			# Si el servidor no contesta (se perdio el mensaje), se vuelve a listo.
			if _t > 4.0:
				fase = "listo"
				_baja_palanca()
		"entrada":
			_t += delta
			_luz("salto")
		"tunel":
			_t += delta
			# La palanca de la nave nueva, arriba (se ha recreado al cambiar).
			if nave and nave.has_method("pon_palanca_salto"):
				nave.pon_palanca_salto(1.0)
				nave.luz_palanca_salto("salto")
			if _t >= TUNEL_MIN and _mundo_listo(nave):
				fase = "salida"
				_t = 0.0
				_efecto.salida(SALIDA)
				_destello_flash(0.35)
				_bucle.stop()
				_suena(SONIDOS.salida())
				_baja_palanca()
		"salida":
			_t += delta
			if _t >= SALIDA:
				fase = ""
				_luz("")
				_efecto.para()
	# Entrando, hacia el morro (va alineado con la estrella). En el tunel y al
	# salir, hacia donde mira la camara: la nave nueva tarda unos fotogramas
	# en orientarse y las lineas no saldrian del centro.
	var cam_f := get_viewport().get_camera_3d()
	if fase in ["tunel", "salida"] and cam_f != null:
		_efecto.adelante = -cam_f.global_transform.basis.z
	else:
		_efecto.adelante = _adelante(nave)
	_camara(nave, delta)
	_pinta_faro()
	_pinta_hud()
	# Con el reloj y no con delta: al montarse el sistema nuevo hay
	# fotogramas lentos y el destello se quedaba velando el tunel.
	if _destello.visible:
		var k := (Time.get_ticks_msec() - _destello_ms) / 1000.0 / DESTELLO_DURA
		_destello.color.a = _destello_a * clampf(1.0 - k, 0.0, 1.0) * clampf(1.0 - k, 0.0, 1.0)
		_destello.visible = k < 1.0


func _mide(nave: Node3D, delta: float) -> void:
	if nave == null:
		_pos_ant = Vector3.INF
		angulo = 180.0
		vel_hacia = 0.0
		return
	if nave != _nave_ant:
		_nave_ant = nave
		_pos_ant = Vector3.INF
		_vel = Vector3.ZERO
	var p := nave.global_position
	if _pos_ant != Vector3.INF and delta > 0.0:
		var v := (p - _pos_ant) / delta
		# Un salto (cambio de sistema, teletransporte) no es velocidad.
		if v.length() < 3000.0:
			_vel = _vel.lerp(v, clampf(delta * 6.0, 0.0, 1.0))
	_pos_ant = p
	if dir == Vector3.ZERO:
		angulo = 180.0
		vel_hacia = 0.0
		return
	var f := _adelante(nave)
	angulo = rad_to_deg(acos(clampf(f.dot(dir), -1.0, 1.0)))
	vel_hacia = _vel.dot(dir)


# El morro de la nave (mundo): el pivote visual lleva cabeceo y alabeo.
func _adelante(nave: Node3D) -> Vector3:
	if nave == null:
		return dir if dir != Vector3.ZERO else Vector3.FORWARD
	var piv := nave.get_node_or_null("VisualPivot") as Node3D
	var b: Basis = piv.global_transform.basis if piv else nave.global_transform.basis
	return b.z.normalized()


# La mirada a la palanca y el campo de vision del salto.
func _camara(nave: Node3D, _delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.get("fov_salto") == null:
		return
	var peso := 0.0
	var punto := Vector3.INF
	if nave and nave.get("piloto_sentado") != null and is_instance_valid(nave.piloto_sentado) \
			and cam.get("cockpit_mode") == true:
		peso = nave.piloto_sentado.peso_palanca()
		# Tirando, la mirada sigue a la mano; al volver, a la estrella.
		if nave.piloto_sentado.palanca_t >= 1.0 and fase != "palanca":
			peso *= 0.5
		punto = nave.punto_palanca_salto()
	cam.mirada_salto_peso = peso
	cam.mirada_salto_punto = punto
	cam.fov_salto = _efecto.fov_extra()


func _mundo_listo(nave: Node3D) -> bool:
	if nave == null:
		return false
	var main := _main()
	var cam := get_viewport().get_camera_3d()
	if main and cam and cam.get("target_node") != nave:
		return false
	# La nave nueva lleva unos fotogramas: su posicion ya no salta.
	return _pos_ant != Vector3.INF


# ------------------------------------------------------------
#  El faro: la estrella de destino en el cielo
# ------------------------------------------------------------

func _monta_faro() -> void:
	_faro = MeshInstance3D.new()
	_faro.name = "FaroSalto"
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 2.0
	_faro.mesh = q
	_faro_mat = ShaderMaterial.new()
	_faro_mat.shader = load("res://shaders/faro_salto.gdshader")
	_faro.material_override = _faro_mat
	_faro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_faro.extra_cull_margin = 16384.0
	_faro.visible = false
	add_child(_faro)


func _pinta_faro() -> void:
	var cam := get_viewport().get_camera_3d()
	var ver := con_rumbo() and dir != Vector3.ZERO and cam != null
	_faro.visible = ver
	if not ver:
		return
	var tam := FARO_DIST * tan(deg_to_rad(FARO_GRADOS))
	var pos := cam.global_position + dir * FARO_DIST
	# Mirando a la camara (el quad mira a su +Z).
	var arriba := cam.global_transform.basis.y
	if absf(arriba.dot(dir)) > 0.98:
		arriba = cam.global_transform.basis.x
	var z := -dir
	var x := arriba.cross(z).normalized()
	var y := z.cross(x).normalized()
	_faro.global_transform = Transform3D(Basis(x, y, z) * tam, pos)
	var col: Color = {"amarilla": Color(1.0, 0.92, 0.6), "naranja": Color(1.0, 0.75, 0.45), "roja": Color(1.0, 0.55, 0.45),
		"blanca": Color(0.95, 0.97, 1.0), "azul": Color(0.6, 0.78, 1.0)}.get(tipo_estrella, Color.WHITE)
	_faro_mat.set_shader_parameter("color", col)
	_faro_mat.set_shader_parameter("listo", 1.0 if fase == "listo" or fase == "palanca" else 0.0)
	_faro_mat.set_shader_parameter("alineado", 1.0 if alineado() else 0.0)


# ------------------------------------------------------------
#  La linea de abajo: lo que falta para saltar (tambien sin cabina)
# ------------------------------------------------------------

func _monta_hud() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 61
	add_child(capa)
	_destello = ColorRect.new()
	_destello.set_anchors_preset(Control.PRESET_FULL_RECT)
	_destello.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_destello.color = Color(0.82, 0.9, 1.0, 0.0)
	_destello.visible = false
	capa.add_child(_destello)
	_hud = Label.new()
	_hud.anchor_left = 0.5
	_hud.anchor_right = 0.5
	_hud.anchor_top = 1.0
	_hud.anchor_bottom = 1.0
	_hud.offset_left = -420
	_hud.offset_right = 420
	_hud.offset_top = -168
	_hud.offset_bottom = -104
	_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hud.add_theme_font_size_override("font_size", 19)
	_hud.add_theme_color_override("font_color", UIStyle.COL_CYAN)
	_hud.add_theme_color_override("font_outline_color", UIStyle.COL_OUTLINE)
	_hud.add_theme_constant_override("outline_size", 6)
	_hud.visible = false
	capa.add_child(_hud)


func _pinta_hud() -> void:
	var lineas: Array[String] = []
	var col := UIStyle.COL_CYAN
	var nombre := nombre_destino()
	match fase:
		"carga":
			lineas.append(tr("MOTOR DE SALTO  ·  %s  ·  CARGANDO %.1f s") % [nombre, queda_carga()])
			lineas.append(_requisitos())
		"listo", "palanca":
			if a_punto() or fase == "palanca":
				lineas.append(tr("SALTO A %s  ·  LISTO  ·  [K] TIRA DE LA PALANCA") % nombre)
				col = Color(0.45, 1.0, 0.55)
			else:
				lineas.append(tr("MOTOR DE SALTO LISTO  ·  %s") % nombre)
				lineas.append(_requisitos())
				col = UIStyle.COL_AMBER
		"entrada", "tunel":
			lineas.append(tr("SALTANDO  ·  %s") % nombre)
	if _aviso != "":
		lineas.append(_aviso)
		if fase == "" or fase == "listo":
			col = UIStyle.COL_AMBER
	_hud.visible = not lineas.is_empty()
	_hud.text = "\n".join(lineas)
	_hud.add_theme_color_override("font_color", col)


func _requisitos() -> String:
	if not _a_los_mandos():
		return "Siéntate a los mandos"
	var a := ("MORRO ✓" if alineado() else tr("MORRO A LA ESTRELLA: %d°") % roundi(angulo))
	var v := ("VELOCIDAD ✓" if rapido() else tr("VELOCIDAD %d / %d m/s") % [maxi(0, roundi(vel_hacia)), roundi(vel_min)])
	return a + "  ·  " + v


func _avisa(t: String) -> void:
	_aviso = t
	_aviso_t = 4.0


func _destello_flash(a: float) -> void:
	_destello_a = a
	_destello_ms = Time.get_ticks_msec()
	_destello.color.a = a
	_destello.visible = true


func _suena(s: AudioStream) -> void:
	if s == null:
		return
	_sonido.stream = s
	_sonido.play()


# ------------------------------------------------------------
#  Utilidades
# ------------------------------------------------------------

func _main() -> Node:
	return get_node_or_null("/root/Main")


func _nave() -> Node3D:
	var m := _main()
	if m == null:
		return null
	var n = m.get("local_ship_node")
	return n if n != null and is_instance_valid(n) else null


func _a_los_mandos() -> bool:
	var n := _nave()
	if n == null:
		return false
	if bool(n.get("is_on_foot")) or bool(n.get("is_parked")):
		return false
	var m := _main()
	return m == null or m.get("current_hangar_node") == null
