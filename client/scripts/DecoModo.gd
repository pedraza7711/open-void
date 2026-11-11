extends Node

# ============================================================
#  MODO DE DECORACION
#
#  Se entra con [B] caminando cerca de la PROPIA vivienda. Hay tres
#  estados:
#
#    "editar"    apuntar a un mueble lo resalta: [G] lo agarra para moverlo,
#                [X] lo quita, [B] abre el catalogo, [Esc] sale.
#    "colocando" un fantasma sigue a la mirada, verde si el servidor lo
#                aceptaria y rojo si no. Clic izquierdo lo pone; [Q] y [Z]
#                -o la rueda- lo giran; clic derecho o [Esc] cancela.
#    "moviendo"  igual que colocando, pero con un mueble que ya existia.
#
#  NADA SE DECIDE AQUI. El fantasma se pinta con DecoGeometria, que es una
#  copia de las reglas del servidor, pero lo que queda puesto es lo que
#  contesta el servidor: este modo pide, y el mueble aparece -o no- cuando
#  llega la respuesta.
#
#  APUNTAR SIN FISICA. No hay colisionadores en el suelo ni en el techo, y
#  ademas la cubierta de una casa es analitica: apuntar es intersectar el
#  rayo de la camara con planos en las coordenadas de la casa -la
#  cubierta, el techo y las cuatro paredes-. Es exacto y no depende de
#  nada del motor.
# ============================================================

const Geo := preload("res://scripts/DecoGeometria.gd")
const Iconos := preload("res://scripts/DecoIconos.gd")
const VistaPrevia := preload("res://scripts/DecoVistaPrevia.gd")
const Vivienda := preload("res://scripts/PlanetHousing.gd")

const ALCANCE_APUNTAR := 16.0
const ALCANCE_APUNTAR_FUERA := 40.0
const ALCANCE_EDICION := 60.0
# Alto de un piso de la obra (ObraGeometria.ALTO).
const ALTO_PISO := 3.0
const PASO_GIRO := PI / 12.0
# Con [Mayus]: un grado, para colocar con precision.
const PASO_GIRO_FINO := PI / 180.0
# Cuanto se espera la respuesta del servidor antes de dar la peticion por
# perdida: sin plazo, un mensaje que no llega dejaria el modo bloqueado.
const PLAZO_RESPUESTA := 3.0

const BORDE := 16.0
const ANCHO_PANEL := 360.0

const MOTIVOS := {
	"solo_interior": "Esto solo puede ir dentro de la casa",
	"solo_exterior": "Esto solo puede ir fuera de la casa",
	"ocupado": "Ya hay algo ahí",
	"puerta": "Taparía la puerta",
	"almacen": "Ahí está el almacén de cajas",
	"fuera_del_interior": "Tiene que colgar dentro de la casa",
	"fuera_de_sitio": "Queda fuera de tu parcela",
	"fuera_de_parcela": "Demasiado lejos de tu parcela",
	"casa_llena": "La casa está llena",
	"no_estas_a_pie": "Tienes que estar a pie",
	"estas_lejos": "Estás demasiado lejos de tu casa",
	"no_tienes_casa": "No tienes vivienda",
	"no_es_tuya": "Esta casa no es tuya",
	"no_cabe": "No cabe en ese muro",
	"objeto_desconocido": "Pieza desconocida",
	"no_existe": "Esa pieza ya no existe",
	"posicion_invalida": "Posición no válida",
	"sin_sesion": "Sin sesión",
	"no_es_un_planeta": "No estás en un planeta",
	"no_cabe_encima": "No cabe entera encima de eso",
	"demasiado_alto": "Llegaría al techo",
	"tiene_encima": "Quita primero lo que hay encima",
	"no_tienes_pieza": "No te queda esa pieza: compra más en una ciudad",
	"obra": "Ahí hay una pared o una pieza de la obra",
	"sin_paredes": "En la casa hecha a mano todavía no se cuelga nada en las paredes",
}

var fps_pilot: Node3D = null
var planet_node: Node3D = null
var main_manager: Node = null
# Para los bancos: una camara que no sea la del viewport.
var camara_forzada: Camera3D = null

# "" (apagado), "editar", "colocando" o "moviendo".
var estado: String = ""
var tipo_actual: String = ""
var mover_id: String = ""
var giro: float = 0.0

var ultima: Dictionary = {}        # ultimo resultado de valida
var ultimo_apuntado: Dictionary = {}   # {hit, x, z}
var seleccionado_id: String = ""
var esperando: bool = false
var _espera_t: float = 0.0

var _capa: CanvasLayer = null
var _panel: PanelContainer = null
var _categoria: OptionButton = null
var _busca: LineEdit = null
var _lista: ItemList = null
var _detalle: Label = null
var _vista: Control = null
var _cuenta: Label = null
var _pista: Label = null
var _aviso: Label = null
var _aviso_t: float = 0.0
var _fantasma: Node3D = null
var _resalte: MeshInstance3D = null
var _mat_ok: StandardMaterial3D = null
var _mat_mal: StandardMaterial3D = null
var _mat_resalte: StandardMaterial3D = null


func setup(p_pilot: Node3D, p_planet: Node3D, p_main: Node) -> void:
	fps_pilot = p_pilot
	planet_node = p_planet
	main_manager = p_main


func _ready() -> void:
	name = "DecoModo"
	_construye_ui()
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		red.deco_result.connect(_al_resultado)
		red.deco_catalogo_recibido.connect(_rellena_lista)
		red.deco_inventario_cambio.connect(_rellena_lista)


# ------------------------------------------------------------
#  Acceso a los datos de la casa
# ------------------------------------------------------------

func _red() -> Node:
	return get_node_or_null("/root/NetworkManager")


func _planet_id() -> String:
	if planet_node != null and is_instance_valid(planet_node) and "player_id" in planet_node:
		return str(planet_node.get("player_id"))
	return ""


func casa() -> Dictionary:
	var red := _red()
	if red == null:
		return {}
	return red.mi_casa_en(_planet_id())


func _viviendas() -> Node:
	if planet_node != null and is_instance_valid(planet_node) and "planet_housing" in planet_node:
		var v = planet_node.get("planet_housing")
		return v if (v != null and is_instance_valid(v)) else null
	return null


func holder() -> Node3D:
	var v := _viviendas()
	var c := casa()
	if v == null or c.is_empty():
		return null
	return v.nodo_de_casa(str(c["id"]))


func _catalogo() -> Dictionary:
	var red := _red()
	return red.deco_catalogo if red else {}


func _plat_r() -> float:
	var c := casa()
	return float(c.get("platformRadius", 26.0))


# "" si se puede decorar ahora, o el motivo en cristiano.
func por_que_no() -> String:
	if fps_pilot == null or not is_instance_valid(fps_pilot):
		return "Tienes que estar a pie"
	var c := casa()
	if c.is_empty():
		return "No tienes vivienda. Reclama una parcela con [V]"
	var h := holder()
	if h == null:
		return "Acércate a tu casa"
	if fps_pilot.global_position.distance_to(h.global_position) > ALCANCE_EDICION:
		return "Acércate a tu casa"
	if _catalogo().is_empty():
		return "Todavía no ha llegado el catálogo"
	return ""


# ------------------------------------------------------------
#  Entrada
# ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_B:
				alterna()
			KEY_ESCAPE:
				if estado != "":
					atras()
					get_viewport().set_input_as_handled()
			KEY_G:
				if estado == "editar":
					agarra()
			KEY_X:
				if estado == "editar":
					quita_seleccionado()
			KEY_Q:
				if estado == "colocando" or estado == "moviendo":
					rota(-_paso(event.shift_pressed))
			KEY_Z:
				if estado == "colocando" or estado == "moviendo":
					rota(_paso(event.shift_pressed))
	elif event is InputEventMouseButton and event.pressed:
		if estado == "colocando" or estado == "moviendo":
			if event.button_index == MOUSE_BUTTON_LEFT and _captura():
				confirma()
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				atras()
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
				rota(-_paso(event.shift_pressed))
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				rota(_paso(event.shift_pressed))
		elif estado == "editar" and event.button_index == MOUSE_BUTTON_LEFT and _captura():
			agarra()


func _captura() -> bool:
	return fps_pilot != null and is_instance_valid(fps_pilot) and bool(fps_pilot.get("is_mouse_captured"))


# [B]: entra en el modo y abre el catalogo; con el modo ya activo, alterna
# el catalogo.
func alterna() -> void:
	if estado == "":
		var motivo := por_que_no()
		if motivo != "":
			aviso(motivo, false)
			return
		estado = "editar"
		abre_catalogo()
		return
	if estado == "editar":
		if _panel.visible:
			cierra_catalogo()
		else:
			abre_catalogo()
	else:
		abre_catalogo()


# [Esc] o clic derecho: un paso atras.
func atras() -> void:
	match estado:
		"colocando":
			_quita_fantasma()
			estado = "editar"
			tipo_actual = ""
		"moviendo":
			_restaura_original()
			_quita_fantasma()
			estado = "editar"
			mover_id = ""
			tipo_actual = ""
		"editar":
			if _panel.visible:
				cierra_catalogo()
			else:
				sale()


func sale() -> void:
	_restaura_original()
	_quita_fantasma()
	_quita_resalte()
	if _panel != null:
		_panel.visible = false
	estado = ""
	tipo_actual = ""
	mover_id = ""
	seleccionado_id = ""
	_pista.visible = false


func abre_catalogo() -> void:
	if _panel == null:
		return
	if estado == "colocando" or estado == "moviendo":
		atras()
		if estado == "":
			estado = "editar"
	_rellena_lista()
	_panel.visible = true
	_libera_raton(true)


func cierra_catalogo() -> void:
	_panel.visible = false
	_libera_raton(false)


# El raton se suelta para elegir en el catalogo y se recaptura al cerrarlo.
func _libera_raton(libre: bool) -> void:
	# Un banco headless no tiene ventana: capturar el raton ahi cuelga Godot
	# sin decir nada, asi que no se toca.
	if DisplayServer.get_name() == "headless":
		return
	if fps_pilot != null and is_instance_valid(fps_pilot) and fps_pilot.has_method("_capture_mouse"):
		fps_pilot._capture_mouse(not libre)


# ------------------------------------------------------------
#  Colocar y mover
# ------------------------------------------------------------

func inicia_colocacion(tipo: String) -> void:
	if not _catalogo().has(tipo):
		return
	var red := _red()
	if red != null and not red.deco_tiene(tipo):
		aviso(str(MOTIVOS["no_tienes_pieza"]), false)
		return
	_quita_fantasma()
	estado = "colocando"
	tipo_actual = tipo
	# Las piezas de suelo nacen de cara a la puerta -su frente es -Z, y la puerta
	# esta hacia +Z-: lo que se pone es lo que se ve al entrar.
	giro = PI if str(_catalogo().get(tipo, {}).get("montaje", "suelo")) == "suelo" else 0.0
	mover_id = ""
	_panel.visible = false
	_libera_raton(false)
	_crea_fantasma(tipo)


func agarra() -> void:
	if seleccionado_id == "":
		return
	var c := casa()
	for o in c.get("objetos", []):
		if str(o["id"]) == seleccionado_id:
			mover_id = seleccionado_id
			tipo_actual = str(o["tipo"])
			giro = float(o["giro"])
			estado = "moviendo"
			_quita_resalte()
			var v := _viviendas()
			if v != null:
				var nodos: Dictionary = v.muebles_de(str(c["id"]))
				var ocultar: Array = [mover_id]
				ocultar.append_array(Geo.descendientes(c.get("objetos", []), mover_id).keys())
				for oid in ocultar:
					var m = nodos.get(oid)
					if m != null and is_instance_valid(m):
						(m as Node3D).visible = false
			_crea_fantasma(tipo_actual)
			return


func rota(delta: float) -> void:
	giro = Geo.normaliza_giro(giro + delta)


# Confirma: manda la peticion. La pieza aparece -o no- cuando contesta el
# servidor.
func confirma() -> bool:
	if esperando or ultima.is_empty() or not bool(ultima.get("ok", false)):
		if not ultima.is_empty() and not bool(ultima.get("ok", false)):
			aviso(str(MOTIVOS.get(str(ultima.get("motivo", "")), "No se puede poner ahí")), false)
		return false
	var red := _red()
	if red == null or not bool(red.get("is_connected_to_host")):
		aviso("Sin conexión con el servidor", false)
		return false
	esperando = true
	_espera_t = PLAZO_RESPUESTA
	if estado == "moviendo":
		red.send_deco_move(mover_id, float(ultima["x"]), float(ultima["z"]), float(ultima["giro"]), int(ultima.get("p", 0)))
	else:
		red.send_deco_place(tipo_actual, float(ultima["x"]), float(ultima["z"]), float(ultima["giro"]), int(ultima.get("p", 0)))
	return true


func quita_seleccionado() -> void:
	if seleccionado_id == "" or esperando:
		return
	var red := _red()
	if red == null or not bool(red.get("is_connected_to_host")):
		aviso("Sin conexión con el servidor", false)
		return
	esperando = true
	_espera_t = PLAZO_RESPUESTA
	red.send_deco_remove(seleccionado_id)


func _al_resultado(info: Dictionary) -> void:
	esperando = false
	_espera_t = 0.0
	var op := str(info.get("op", ""))
	if bool(info.get("ok", false)):
		if op == "place":
			aviso("Colocado", true)
			# Si era la ultima unidad, se termina de colocar: el servidor ya no dejaria otra.
			var red_i := _red()
			if red_i != null and not red_i.deco_tiene(tipo_actual):
				_quita_fantasma()
				estado = "editar"
				tipo_actual = ""
				aviso("Colocado. Era tu última unidad de esa pieza.", true)
		elif op == "move":
			aviso("Movido", true)
			_quita_fantasma()
			estado = "editar"
			mover_id = ""
			tipo_actual = ""
		else:
			aviso("Quitado", true)
			seleccionado_id = ""
	else:
		aviso(str(MOTIVOS.get(str(info.get("motivo", "")), "No se ha podido")), false)
		if estado == "moviendo" and str(info.get("motivo", "")) == "no_existe":
			atras()


# ------------------------------------------------------------
#  Apuntar: el rayo de la camara contra los planos de la casa
# ------------------------------------------------------------

func _camara() -> Camera3D:
	if camara_forzada != null and is_instance_valid(camara_forzada):
		return camara_forzada
	return get_viewport().get_camera_3d()


# Convierte un rayo del mundo a las coordenadas de la casa.
func rayo_local(h: Node3D, origen: Vector3, dir: Vector3) -> Array:
	var inv := h.global_transform.affine_inverse()
	return [inv * origen, (inv.basis * dir).normalized()]


# Donde cae el rayo (en coordenadas de la casa) para una pieza de ese
# montaje. Devuelve {hit, x, z} o {hit: false}. Es una funcion pura sobre
# el rayo ya en coordenadas locales, para poder probarla sin escena.
static func intersecta(o: Vector3, d: Vector3, montaje: String, alcance: float) -> Dictionary:
	if montaje == "pared":
		var mejor_t := INF
		var mejor := {}
		var ix := Geo.interior_ix() + Geo.MARGEN
		var iz := Geo.interior_iz() + Geo.MARGEN
		# Planos de las cuatro paredes: x = +-ix y z = +-iz.
		for w in [[0, -1.0, iz], [0, 1.0, iz], [1, -1.0, ix], [1, 1.0, ix]]:
			var eje: int = int(w[0])
			var signo: float = float(w[1])
			var pos: float = signo * float(w[2])
			var oc: float = o.x if eje == 1 else o.z
			var dc: float = d.x if eje == 1 else d.z
			if absf(dc) < 1e-6:
				continue
			var t := (pos - oc) / dc
			if t <= 0.0 or t > alcance:
				continue
			var p := o + d * t
			if p.y < 0.0 or p.y > Vivienda.ALTO_PARED:
				continue
			var lim: float = (iz if eje == 1 else ix)
			var otro: float = p.z if eje == 1 else p.x
			if absf(otro) > lim:
				continue
			if t < mejor_t:
				mejor_t = t
				mejor = {"hit": true, "x": p.x, "z": p.z, "t": t, "y": 0.0}
		return mejor if not mejor.is_empty() else {"hit": false}
	var plano_y := Vivienda.ALTO_PARED if montaje == "techo" else 0.0
	if absf(d.y) < 1e-4:
		return {"hit": false}
	var t2 := (plano_y - o.y) / d.y
	if t2 <= 0.0 or t2 > alcance:
		return {"hit": false}
	var p2 := o + d * t2
	return {"hit": true, "x": p2.x, "z": p2.z, "t": t2, "y": plano_y}


func _process(delta: float) -> void:
	if esperando:
		_espera_t -= delta
		if _espera_t <= 0.0:
			esperando = false
			aviso("El servidor no ha contestado", false)
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false
	if estado == "":
		return
	# Con el modo activo y sin catalogo abierto, el raton tiene que estar
	# capturado para poder apuntar; [Esc] lo suelta y lo volvemos a coger.
	# Salvo con el panel de vivienda [V] abierto: entonces el raton es suyo.
	var vivienda = main_manager.get("housing_panel") if main_manager != null and is_instance_valid(main_manager) else null
	var con_vivienda: bool = vivienda != null and is_instance_valid(vivienda) and vivienda.visible
	if not _panel.visible and not con_vivienda and fps_pilot != null and is_instance_valid(fps_pilot) \
			and not bool(fps_pilot.get("is_mouse_captured")) and DisplayServer.get_name() != "headless":
		fps_pilot._capture_mouse(true)
	var motivo := por_que_no()
	if motivo != "" and motivo != "Todavía no ha llegado el catálogo":
		# Te alejaste de la casa o dejo de existir: se sale del modo.
		aviso(motivo, false)
		sale()
		return
	if estado == "colocando" or estado == "moviendo":
		_actualiza_fantasma()
	elif estado == "editar":
		_actualiza_seleccion()
	_actualiza_pista()


# PISOS: se amuebla el piso en el que se esta de pie (la obra levantada a mano puede tener
# varios). Es el nivel de la casa que queda bajo los pies del piloto.
func piso_actual() -> int:
	var h := holder()
	if h == null or fps_pilot == null or not is_instance_valid(fps_pilot):
		return 0
	var l := h.to_local(fps_pilot.global_position)
	return clampi(int(floor((l.y + 0.6) / ALTO_PISO)), 0, 8)


func _apunta(montaje: String, ambito: String) -> Dictionary:
	var h := holder()
	var cam := _camara()
	if h == null or cam == null:
		return {"hit": false}
	var origen := cam.global_position
	var dir := -cam.global_transform.basis.z
	var r := rayo_local(h, origen, dir)
	var alcance := ALCANCE_APUNTAR_FUERA if ambito != "interior" else ALCANCE_APUNTAR
	# Los planos de intersecta() son los de la planta baja: el rayo se baja al piso 0 y el
	# punto se vuelve a subir.
	var sube := piso_actual() * ALTO_PISO
	var ap := intersecta((r[0] as Vector3) - Vector3(0, sube, 0), r[1], montaje, alcance)
	if bool(ap.get("hit", false)):
		ap["y"] = float(ap.get("y", 0.0)) + sube
	return ap


# Donde apunta el jugador para colocar UNA pieza. Las de suelo que se apoyan
# tambien pueden caer sobre la cara superior de otra pieza: gana lo que el rayo
# toque primero.
func _apunta_pieza(e: Dictionary) -> Dictionary:
	var montaje := str(e.get("montaje", "suelo"))
	var ap := _apunta(montaje, str(e.get("ambito", "interior")))
	if montaje != "suelo" or not bool(e.get("apoyable", false)):
		return ap
	var h := holder()
	var cam := _camara()
	if h == null or cam == null:
		return ap
	var r := rayo_local(h, cam.global_position, -cam.global_transform.basis.z)
	var cat := _catalogo()
	var objetos: Array = casa().get("objetos", [])
	var propios: Dictionary = Geo.descendientes(objetos, mover_id) if mover_id != "" else {}
	var mejor_t: float = float(ap.get("t", INF)) if bool(ap["hit"]) else INF
	var mejor: Dictionary = ap
	for o in objetos:
		var oid := str(o["id"])
		if oid == mover_id or propios.has(oid):
			continue
		var eo: Dictionary = cat.get(str(o["tipo"]), {})
		if eo.is_empty() or not (float(eo.get("superficie", 0.0)) > 0.0) or str(eo.get("montaje", "suelo")) != "suelo" \
				or Geo.piso_de(o) != piso_actual():
			continue
		var cima := Geo.base_de(o) + float(eo["superficie"])
		var d: Vector3 = r[1]
		var org: Vector3 = r[0]
		if absf(d.y) < 1e-4:
			continue
		var t := (cima - org.y) / d.y
		if t <= 0.0 or t > ALCANCE_APUNTAR or t >= mejor_t:
			continue
		var p := org + d * t
		var rect := Geo.huella(eo, float(o["x"]), float(o["z"]), float(o["giro"]))
		if not Geo.contiene(rect, p.x, p.z):
			continue
		mejor_t = t
		mejor = {"hit": true, "x": p.x, "z": p.z, "t": t, "y": cima, "soporte": oid}
	return mejor


func _actualiza_fantasma() -> void:
	if _fantasma == null or not is_instance_valid(_fantasma):
		return
	var e: Dictionary = _catalogo().get(tipo_actual, {})
	if e.is_empty():
		return
	var ap := _apunta_pieza(e)
	ultimo_apuntado = ap
	if not bool(ap["hit"]):
		_fantasma.visible = false
		ultima = {}
		return
	_fantasma.visible = true
	var c := casa()
	var red_o := _red()
	var obra := {"estilo": str(c.get("estilo", "basica")), "piezas": c.get("piezas", []),
		"cat": red_o.obra_catalogo if red_o != null and "obra_catalogo" in red_o else {},
		"p": piso_actual(), "pisos": int(Ajustes.f("obra_pisos", 4.0)), "rejilla": float(c.get("rejilla", 0.0))}
	var v := Geo.valida(_catalogo(), c.get("objetos", []), tipo_actual, float(ap["x"]), float(ap["z"]),
		giro, mover_id, _plat_r(), obra)
	ultima = v
	var px := float(v["x"]) if bool(v["ok"]) else float(ap["x"])
	var pz := float(v["z"]) if bool(v["ok"]) else float(ap["z"])
	var pg := float(v["giro"]) if bool(v["ok"]) else giro
	if not bool(v["ok"]) and str(e.get("montaje", "suelo")) == "pared":
		var aj := Geo.ajusta_a_pared(e, float(ap["x"]), float(ap["z"]))
		if bool(aj["ok"]):
			px = float(aj["x"])
			pz = float(aj["z"])
			pg = float(aj["giro"])
	var py := float(v.get("y", 0.0)) if bool(v["ok"]) else float(ap.get("y", 0.0))
	_fantasma.transform = Transform3D(Basis(Vector3.UP, pg), Vector3(px, py, pz))
	_pinta_fantasma(bool(v["ok"]))


func _actualiza_seleccion() -> void:
	seleccionado_id = ""
	if _panel.visible:
		_quita_resalte()
		return
	var h := holder()
	var cam := _camara()
	if h == null or cam == null:
		_quita_resalte()
		return
	var r := rayo_local(h, cam.global_position, -cam.global_transform.basis.z)
	var mejor := INF
	var cat := _catalogo()
	var elegido: Dictionary = {}
	for o in casa().get("objetos", []):
		var e = cat.get(str(o["tipo"]))
		if e == null:
			continue
		var t := rayo_contra_objeto(r[0], r[1], e, float(o["x"]), float(o["z"]), float(o["giro"]), Geo.base_de(o))
		if t >= 0.0 and t < mejor and t <= ALCANCE_APUNTAR_FUERA:
			mejor = t
			elegido = o
	if elegido.is_empty():
		_quita_resalte()
		return
	seleccionado_id = str(elegido["id"])
	_pon_resalte(elegido)


# Distancia a la que el rayo -en coordenadas de la casa- entra en la caja
# de un mueble, o -1. Es la prueba de losas contra la caja alineada con el
# mueble.
static func rayo_contra_objeto(o: Vector3, d: Vector3, e: Dictionary, x: float, z: float, g: float, y: float = 0.0) -> float:
	# Al sistema del mueble: se deshace su traslacion y su giro.
	var rel := o - Vector3(x, y, z)
	var b := Basis(Vector3.UP, -g)
	var lo: Vector3 = b * rel
	var ld: Vector3 = b * d
	var ancho := float(e["ancho"])
	var fondo := float(e["fondo"])
	var mn := Vector3(-ancho / 2.0, float(e.get("elevacion", 0.0)), -fondo / 2.0)
	var mx := Vector3(ancho / 2.0, float(e["alto"]), fondo / 2.0)
	if str(e.get("montaje", "suelo")) == "pared":
		mn.z = -fondo
		mx.z = 0.0
	var t0 := 0.0
	var t1 := INF
	for i in range(3):
		var oi: float = lo[i]
		var di: float = ld[i]
		if absf(di) < 1e-9:
			if oi < mn[i] or oi > mx[i]:
				return -1.0
			continue
		var a := (mn[i] - oi) / di
		var c := (mx[i] - oi) / di
		if a > c:
			var tmp := a
			a = c
			c = tmp
		t0 = maxf(t0, a)
		t1 = minf(t1, c)
		if t0 > t1:
			return -1.0
	return t0 if t0 > 0.0 else t1


# ------------------------------------------------------------
#  Fantasma y resalte
# ------------------------------------------------------------

func _crea_fantasma(tipo: String) -> void:
	_quita_fantasma()
	var v := _viviendas()
	var h := holder()
	if v == null or h == null:
		return
	_fantasma = v.instancia_modelo(tipo)
	_fantasma.name = "FantasmaDeco"
	h.add_child(_fantasma)
	_fantasma.visible = false


func _quita_fantasma() -> void:
	if _fantasma != null and is_instance_valid(_fantasma):
		_fantasma.queue_free()
	_fantasma = null
	ultima = {}


func _restaura_original() -> void:
	if mover_id == "":
		return
	var v := _viviendas()
	var c := casa()
	if v != null and not c.is_empty():
		var nodos: Dictionary = v.muebles_de(str(c["id"]))
		var mostrar: Array = [mover_id]
		mostrar.append_array(Geo.descendientes(c.get("objetos", []), mover_id).keys())
		for oid in mostrar:
			var m = nodos.get(oid)
			if m != null and is_instance_valid(m):
				(m as Node3D).visible = true


func _pinta_fantasma(ok: bool) -> void:
	if _mat_ok == null:
		_mat_ok = _material_fantasma(Color(0.25, 1.0, 0.35, 0.40))
		_mat_mal = _material_fantasma(Color(1.0, 0.25, 0.20, 0.45))
	_aplica_material(_fantasma, _mat_ok if ok else _mat_mal)


func _material_fantasma(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _aplica_material(n: Node, m: Material) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).material_overlay = m
		(n as GeometryInstance3D).transparency = 0.35
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for hijo in n.get_children():
		_aplica_material(hijo, m)


func _pon_resalte(o: Dictionary) -> void:
	var h := holder()
	var e: Dictionary = _catalogo().get(str(o["tipo"]), {})
	if h == null or e.is_empty():
		return
	if _resalte == null or not is_instance_valid(_resalte):
		_resalte = MeshInstance3D.new()
		_resalte.name = "ResalteDeco"
		_resalte.mesh = BoxMesh.new()
		if _mat_resalte == null:
			_mat_resalte = _material_fantasma(Color(1.0, 0.85, 0.2, 0.28))
		_resalte.material_override = _mat_resalte
		_resalte.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _resalte.get_parent() != h:
		if _resalte.get_parent() != null:
			_resalte.get_parent().remove_child(_resalte)
		h.add_child(_resalte)
	var ancho := float(e["ancho"])
	var fondo := float(e["fondo"])
	var alto := float(e["alto"])
	var elev := float(e.get("elevacion", 0.0))
	(_resalte.mesh as BoxMesh).size = Vector3(ancho + 0.06, alto - elev + 0.06, fondo + 0.06)
	var centro_local := Vector3(0.0, (alto + elev) / 2.0, 0.0)
	if str(e.get("montaje", "suelo")) == "pared":
		centro_local.z = -fondo / 2.0
	var g := float(o["giro"])
	_resalte.transform = Transform3D(Basis(Vector3.UP, g),
		Vector3(float(o["x"]), Geo.base_de(o), float(o["z"])) + Basis(Vector3.UP, g) * centro_local)
	_resalte.visible = true


func _quita_resalte() -> void:
	if _resalte != null and is_instance_valid(_resalte):
		_resalte.visible = false


# ------------------------------------------------------------
#  Interfaz
# ------------------------------------------------------------

func _construye_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.name = "CapaDeco"
	_capa.layer = 25
	add_child(_capa)

	_panel = PanelContainer.new()
	_panel.name = "PanelDeco"
	_panel.visible = false
	_panel.anchor_left = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = BORDE
	_panel.offset_right = BORDE + ANCHO_PANEL
	_panel.offset_top = BORDE
	_panel.offset_bottom = -BORDE
	_capa.add_child(_panel)

	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 12)
	_panel.add_child(margen)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 6)
	margen.add_child(caja)

	var titulo := Label.new()
	titulo.text = "🛋 Decoración"
	titulo.add_theme_font_size_override("font_size", 20)
	caja.add_child(titulo)

	_cuenta = Label.new()
	_cuenta.add_theme_font_size_override("font_size", 12)
	_cuenta.add_theme_color_override("font_color", Color(0.65, 0.72, 0.82))
	caja.add_child(_cuenta)

	_categoria = OptionButton.new()
	_categoria.item_selected.connect(func(_i): _rellena_lista())
	caja.add_child(_categoria)

	_busca = LineEdit.new()
	_busca.placeholder_text = "Buscar…"
	_busca.clear_button_enabled = true
	_busca.text_changed.connect(func(_t): _rellena_lista())
	caja.add_child(_busca)

	_lista = ItemList.new()
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista.custom_minimum_size = Vector2(0, 260)
	_lista.item_activated.connect(func(i): _elige(i))
	_lista.item_selected.connect(func(i): _muestra_detalle(i))
	# Cada fila lleva su miniatura; la pieza elegida se ve girando en la vista previa.
	_lista.icon_mode = ItemList.ICON_MODE_LEFT
	_lista.fixed_icon_size = Vector2i(44, 44)
	caja.add_child(_lista)

	_vista = VistaPrevia.new()
	_vista.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	caja.add_child(_vista)

	_detalle = Label.new()
	_detalle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detalle.add_theme_font_size_override("font_size", 12)
	_detalle.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
	_detalle.custom_minimum_size = Vector2(0, 42)
	caja.add_child(_detalle)

	var fila := HBoxContainer.new()
	caja.add_child(fila)
	var poner := Button.new()
	poner.text = "Colocar"
	poner.pressed.connect(func():
		var sel := _lista.get_selected_items()
		if sel.size() > 0:
			_elige(sel[0]))
	fila.add_child(poner)
	var cerrar := Button.new()
	cerrar.text = "Cerrar [B]"
	cerrar.pressed.connect(func(): cierra_catalogo())
	fila.add_child(cerrar)

	var ayuda := Label.new()
	ayuda.text = "Doble clic o «Colocar» para poner. Con el catálogo cerrado: apunta a un mueble y usa [G] para moverlo o [X] para quitarlo."
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.add_theme_font_size_override("font_size", 11)
	ayuda.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72))
	caja.add_child(ayuda)

	_pista = Label.new()
	_pista.name = "PistaDeco"
	_pista.visible = false
	_pista.anchor_left = 0.5
	_pista.anchor_right = 0.5
	_pista.anchor_top = 1.0
	_pista.anchor_bottom = 1.0
	_pista.offset_left = -420
	_pista.offset_right = 420
	_pista.offset_top = -110
	_pista.offset_bottom = -70
	_pista.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pista.add_theme_font_size_override("font_size", 14)
	_pista.add_theme_color_override("font_color", Color(0.95, 0.95, 0.85))
	_pista.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_pista.add_theme_constant_override("outline_size", 6)
	_capa.add_child(_pista)

	_aviso = Label.new()
	_aviso.name = "AvisoDeco"
	_aviso.visible = false
	_aviso.anchor_left = 0.5
	_aviso.anchor_right = 0.5
	_aviso.anchor_top = 0.62
	_aviso.anchor_bottom = 0.62
	_aviso.offset_left = -300
	_aviso.offset_right = 300
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.add_theme_font_size_override("font_size", 17)
	_aviso.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_aviso.add_theme_constant_override("outline_size", 6)
	_capa.add_child(_aviso)


func _rellena_lista() -> void:
	if _lista == null:
		return
	var red := _red()
	var lista: Array = red.deco_lista if red else []
	# Categorias, conservando la elegida.
	var actual := ""
	if _categoria.item_count > 0:
		actual = _categoria.get_item_text(_categoria.selected)
	var cats: Array = []
	for e in lista:
		var c := str(e.get("categoria", ""))
		# Las piezas de nave se ponen en la nave (DecoNave.gd), no aqui.
		if str(e.get("ambito", "")) == "nave":
			continue
		if c != "" and not cats.has(c):
			cats.append(c)
	cats.sort()
	if _categoria.item_count != cats.size() + 1:
		_categoria.clear()
		_categoria.add_item("Todas")
		for c in cats:
			_categoria.add_item(str(c).capitalize())
		if actual != "":
			for i in range(_categoria.item_count):
				if _categoria.get_item_text(i) == actual:
					_categoria.select(i)
	var filtro_cat := ""
	if _categoria.selected > 0:
		filtro_cat = str(cats[_categoria.selected - 1])
	var texto := _busca.text.strip_edges().to_lower()
	_lista.clear()
	var sin_nada := true
	for e in lista:
		if str(e.get("ambito", "")) == "nave":
			continue
		var en_inv := int(red.deco_inventario.get(str(e["id"]), 0)) if red else 0
		if not (red and red.deco_todo) and en_inv < 1:
			continue
		sin_nada = false
		if filtro_cat != "" and str(e.get("categoria", "")) != filtro_cat:
			continue
		var nombre := str(e.get("nombre", e.get("id", "")))
		if texto != "" and not nombre.to_lower().contains(texto):
			continue
		var marca := ""
		match str(e.get("montaje", "suelo")):
			"pared":
				marca = "  ▮ pared"
			"techo":
				marca = "  ▲ techo"
		if str(e.get("ambito", "interior")) == "exterior":
			marca += "  ⛰ fuera"
		if not (red and red.deco_todo):
			marca += tr("  ×%d") % en_inv
		if red:
			marca += red.texto_fabricadas(str(e["id"]))
		var idx := _lista.add_item(nombre + marca, Iconos.textura(str(e["id"])))
		_lista.set_item_metadata(idx, str(e["id"]))
	var c := casa()
	_cuenta.text = tr("Piezas colocadas: %d / %d") % [(c.get("objetos", []) as Array).size(), Geo.MAX_OBJETOS]
	if sin_nada:
		_cuenta.text += "\nNo tienes piezas sin colocar. Se compran en la galería comercial del subte de las ciudades."


func _muestra_detalle(i: int) -> void:
	var id := str(_lista.get_item_metadata(i))
	var e: Dictionary = _catalogo().get(id, {})
	if e.is_empty():
		return
	if _vista != null:
		_vista.muestra(str(e.get("modelo", "")))
	_detalle.text = tr("%s — %.1f × %.1f × %.1f m. %s") % [
		e.get("nombre", id), float(e["ancho"]), float(e["fondo"]), float(e["alto"]),
		{"interior": "Solo dentro.", "exterior": "Solo fuera.", "ambos": "Dentro o fuera."}.get(str(e.get("ambito", "interior")), "")]


func _elige(i: int) -> void:
	inicia_colocacion(str(_lista.get_item_metadata(i)))


func aviso(texto: String, bien: bool) -> void:
	if _aviso == null:
		return
	_aviso.text = texto
	_aviso.add_theme_color_override("font_color", Color(0.55, 0.95, 0.6) if bien else Color(1.0, 0.6, 0.55))
	_aviso.visible = true
	_aviso_t = 2.5


func _actualiza_pista() -> void:
	_pista.visible = not _panel.visible
	var txt := ""
	match estado:
		"editar":
			txt = "MODO DECORACIÓN  ·  [B] catálogo  ·  [G] mover  ·  [X] quitar  ·  [Esc] salir"
			if seleccionado_id != "":
				var tipo := ""
				for o in casa().get("objetos", []):
					if str(o["id"]) == seleccionado_id:
						tipo = str(o["tipo"])
				txt = str(_catalogo().get(tipo, {}).get("nombre", tipo)) + tr("  ·  [G] mover  ·  [X] quitar\n") + txt
		"colocando", "moviendo":
			var nombre := str(_catalogo().get(tipo_actual, {}).get("nombre", tipo_actual))
			var verbo := "Colocando" if estado == "colocando" else "Moviendo"
			txt = tr("%s %s  ·  clic: poner  ·  [Q]/[Z] o rueda: girar ([Mayús]: fino)  ·  [Esc]: cancelar") % [verbo, nombre]
			if not ultima.is_empty() and not bool(ultima.get("ok", false)):
				txt += "\n" + str(MOTIVOS.get(str(ultima.get("motivo", "")), "No se puede poner ahí"))
	_pista.text = txt


# Al terminar el desembarco -el modo se libera con el- no debe quedar nada
# colgado de la casa: ni el fantasma, ni el resalte, ni un mueble oculto.
func _exit_tree() -> void:
	_restaura_original()
	if _fantasma != null and is_instance_valid(_fantasma):
		_fantasma.queue_free()
	if _resalte != null and is_instance_valid(_resalte):
		_resalte.queue_free()


# Cuanto gira un toque: un grado con [Mayus], y un paso normal si no.
static func _paso(fino: bool) -> float:
	return PASO_GIRO_FINO if fino else PASO_GIRO
