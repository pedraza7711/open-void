extends Node

# ============================================================
#  DECORACION DEL INTERIOR DE LA NAVE
#
#  Dos trabajos en un nodo, que vive mientras se esta dentro de una nave
#  (lo crea y lo borra HangarInterior.gd):
#
#    - ENSEÑAR lo que hay puesto: pide la lista al servidor al entrar y la
#      mantiene al dia con los cambios que llegan, sea la nave propia o la
#      de otro de visita.
#    - DECORAR, solo en la propia: [B] abre el catalogo de piezas de nave;
#      un fantasma sigue a la mirada, verde si cabe y rojo si no; clic lo
#      pone, [Q]/[Z] o la rueda lo giran. Con el catalogo cerrado, apuntar a
#      una pieza la señala: [G] la mueve y [X] la quita.
#
#  DONDE SE APUNTA Y DONDE SE VE. El interior existe dos veces (ver
#  HangarInterior._monta_interior): la copia FISICA cerca del origen del
#  mundo, por la que camina el piloto con su camara, y la copia que SE VE en
#  la posicion real de la nave. Las dos comparten las coordenadas locales
#  del interior, y en esas coordenadas vive todo aqui: se apunta con un rayo
#  contra la colision de la copia fisica, se pasa a local, y las piezas y el
#  fantasma se cuelgan de la copia que se ve.
#
#  NADA SE DECIDE AQUI: el fantasma usa una copia de las reglas de
#  server/deco_nave.js, pero lo que queda puesto es lo que contesta el
#  servidor.
# ============================================================

const Iconos := preload("res://scripts/DecoIconos.gd")
const VistaPrevia := preload("res://scripts/DecoVistaPrevia.gd")

# Mismas cifras que server/deco_nave.js.
const MAX_OBJETOS := 80
const HOLGURA_SALA := 0.2
const TOLERANCIA_SOLAPE := 0.01
const SUELO := 0.08
const TECHO := 3.0
const SALAS := {
	"crucero": [
		[0.0, 3.0, -1.6, 1.6],
		[3.0, 10.0, -1.2, 1.2],
		[3.5, 5.5, 1.2, 2.9],
		[5.6, 7.6, -2.1, -1.2],
		[10.0, 16.0, -3.0, 3.0],
		[16.0, 20.4, -1.8, 1.8],
	],
}

const ALCANCE := 5.0
const PASO_GIRO := PI / 12.0
const PASO_GIRO_FINO := PI / 180.0
const PLAZO_RESPUESTA := 3.0
# Capa de la colision del interior (NaveInterior.CAPA_INTERIOR).
const CAPA_INTERIOR := 8

const MOTIVOS := {
	"ocupado": "Ya hay algo ahí",
	"fuera_de_la_nave": "Queda fuera de la nave",
	"nave_llena": "La nave está llena (%d piezas)" % MAX_OBJETOS,
	"no_tienes_pieza": "No te queda esa pieza: compra más en la galería comercial del subte",
	"no_estas_a_pie": "Tienes que estar a pie",
	"nave_en_marcha": "La nave tiene que estar posada o aparcada",
	"no_es_de_nave": "Esa pieza no es para naves",
	"sin_interior": "Esta nave no tiene interior",
	"no_es_tuya": "Esta nave no es tuya",
	"no_existe": "Esa pieza ya no existe",
	"objeto_desconocido": "Pieza desconocida",
	"posicion_invalida": "Posición no válida",
	"sin_sesion": "Sin sesión",
	"apunta_suelo": "Apunta al suelo o a una superficie",
	"apunta_pared": "Apunta a una pared",
	"apunta_techo": "Apunta al techo",
	"sin_objetivo": "Apunta a algún sitio de la nave",
	"tapa_asiento": "Tapa el sitio de delante de un asiento de pasaje",
	"asiento_en_el_suelo": "Los asientos de pasaje van en el suelo",
	"asiento_sin_paso": "El asiento necesita sitio libre delante para sentarse (gíralo hacia el pasillo)",
	"asiento_sobre_cajas": "Hay cajas en la bodega donde iría el asiento",
	"asiento_ocupado": "Hay un viajero sentado ahí",
}

var interior: Node3D = null      # copia fisica (NaveInterior)
var vista: Node3D = null         # copia que se ve (o null: se ve la fisica)
var fps_pilot: Node3D = null
var ship_id: String = ""
var clase: String = "crucero"
var editable: bool = false

# id -> {"datos": Dictionary, "nodo": Node3D}
var _objetos: Dictionary = {}
var _raiz: Node3D = null
var _escenas: Dictionary = {}

# "" (apagado), "editar", "colocando" o "moviendo".
var estado: String = ""
var tipo_actual: String = ""
var mover_id: String = ""
var giro: float = 0.0
var seleccionado_id: String = ""
var ultima: Dictionary = {}
var esperando: bool = false
var _espera_t: float = 0.0

var _fantasma: Node3D = null
var _mat_ok: StandardMaterial3D = null
var _mat_mal: StandardMaterial3D = null
var _mat_resalte: StandardMaterial3D = null

var _capa: CanvasLayer = null
var _panel: PanelContainer = null
var _categoria: OptionButton = null
var _lista: ItemList = null
var _vista_previa: Control = null
var _detalle: Label = null
var _cuenta: Label = null
var _pista: Label = null
var _aviso: Label = null
var _aviso_t: float = 0.0


func setup(p_interior: Node3D, p_vista: Node3D, p_pilot: Node3D, p_ship_id: String, p_clase: String, p_editable: bool) -> void:
	interior = p_interior
	vista = p_vista
	fps_pilot = p_pilot
	ship_id = p_ship_id
	clase = p_clase
	editable = p_editable


func _ready() -> void:
	name = "DecoNave"
	# ViajerosCabina sienta a los viajeros en este marco mientras se esta dentro.
	add_to_group("deco_nave")
	_raiz = Node3D.new()
	_raiz.name = "DecoracionNave"
	var padre: Node3D = vista if is_instance_valid(vista) else interior
	if is_instance_valid(padre):
		padre.add_child(_raiz)
	_construye_ui()
	var red := _red()
	if red:
		red.deco_nave_lista.connect(_al_recibir_lista)
		red.deco_nave_cambio.connect(_al_cambio)
		red.deco_nave_result.connect(_al_resultado)
		red.deco_inventario_cambio.connect(_rellena_lista)
		red.deco_catalogo_recibido.connect(_rellena_lista)
		if ship_id != "":
			red.send_deco_nave_pide(ship_id)


func _exit_tree() -> void:
	if is_instance_valid(_raiz):
		_raiz.queue_free()
	if is_instance_valid(_fantasma):
		_fantasma.queue_free()
	if estado != "" and _panel != null and _panel.visible:
		_libera_raton(false)


func _red() -> Node:
	return get_node_or_null("/root/NetworkManager")


## El nodo de la copia que se ve, en coordenadas del interior (o null).
func raiz() -> Node3D:
	return _raiz if is_instance_valid(_raiz) else null


func _catalogo() -> Dictionary:
	var red := _red()
	return red.deco_catalogo if red else {}


func activo() -> bool:
	return estado != ""


# ------------------------------------------------------------
#  Lo que hay puesto
# ------------------------------------------------------------

func _al_recibir_lista(p_ship: String, lista: Array) -> void:
	if p_ship != ship_id:
		return
	for id in _objetos.keys():
		_quita_nodo(id)
	for o in lista:
		if o is Dictionary:
			_pon(o)


func _al_cambio(p_ship: String, op: String, obj: Dictionary) -> void:
	if p_ship != ship_id or obj.is_empty():
		return
	var id := str(obj.get("id", ""))
	if op == "remove":
		_quita_nodo(id)
	else:
		_pon(obj)


func _pon(o: Dictionary) -> void:
	var id := str(o.get("id", ""))
	if id == "":
		return
	var tipo := str(o.get("tipo", ""))
	var entrada: Dictionary = _objetos.get(id, {})
	var nodo: Node3D = entrada.get("nodo")
	if nodo == null or not is_instance_valid(nodo) or str(entrada.get("datos", {}).get("tipo", "")) != tipo:
		if nodo != null and is_instance_valid(nodo):
			nodo.queue_free()
		nodo = instancia_modelo(tipo)
		nodo.name = "Deco_" + id
		_raiz.add_child(nodo)
	nodo.transform = _transform_de(o)
	nodo.visible = not (estado == "moviendo" and mover_id == id)
	_objetos[id] = {"datos": o.duplicate(), "nodo": nodo}


func _quita_nodo(id: String) -> void:
	var entrada: Dictionary = _objetos.get(id, {})
	var nodo = entrada.get("nodo")
	if nodo != null and is_instance_valid(nodo):
		(nodo as Node3D).queue_free()
	_objetos.erase(id)
	if seleccionado_id == id:
		seleccionado_id = ""


static func _transform_de(o: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(o.get("giro", 0.0))),
		Vector3(float(o.get("x", 0.0)), float(o.get("y", 0.0)), float(o.get("z", 0.0))))


func instancia_modelo(tipo: String) -> Node3D:
	var e: Dictionary = _catalogo().get(tipo, {})
	var ruta := str(e.get("modelo", ""))
	if ruta != "" and not _escenas.has(ruta):
		_escenas[ruta] = load(ruta) if ResourceLoader.exists(ruta) else null
	var escena: PackedScene = _escenas.get(ruta)
	if escena != null:
		var n := escena.instantiate() as Node3D
		if n != null:
			return n
	# Sin modelo -importacion pendiente-: una caja de sus medidas.
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(float(e.get("ancho", 0.3)), float(e.get("alto", 0.3)), float(e.get("fondo", 0.3)))
	mi.mesh = box
	mi.position = Vector3(0.0, float(e.get("alto", 0.3)) / 2.0, 0.0)
	var raiz := Node3D.new()
	raiz.add_child(mi)
	return raiz


# ------------------------------------------------------------
#  Reglas (copia de server/deco_nave.js)
# ------------------------------------------------------------

# Caja alineada con los ejes que ocupa la pieza con su origen en `pos`.
static func caja(e: Dictionary, pos: Vector3, g: float) -> AABB:
	var ancho := float(e.get("ancho", 0.1))
	var fondo := float(e.get("fondo", 0.1))
	var pared := str(e.get("montaje", "suelo")) == "pared"
	var z0 := -fondo if pared else -fondo / 2.0
	var z1 := 0.0 if pared else fondo / 2.0
	var c := cos(g)
	var s := sin(g)
	var mn := Vector3(INF, pos.y + float(e.get("elevacion", 0.0)), INF)
	var mx := Vector3(-INF, pos.y + float(e.get("alto", 0.1)), -INF)
	for lx in [-ancho / 2.0, ancho / 2.0]:
		for lz in [z0, z1]:
			var wx: float = pos.x + lx * c + lz * s
			var wz: float = pos.z - lx * s + lz * c
			mn.x = minf(mn.x, wx)
			mx.x = maxf(mx.x, wx)
			mn.z = minf(mn.z, wz)
			mx.z = maxf(mx.z, wz)
	return AABB(mn, mx - mn)


# El hueco que necesita delante un asiento de pasaje (las piezas con
# "plazas"; server/deco_nave.js frenteDe): del suelo a 1,8 m.
static func es_asiento(e: Dictionary) -> bool:
	return e.get("plazas") is Array and not (e["plazas"] as Array).is_empty()


static func frente(e: Dictionary, pos: Vector3, g: float) -> AABB:
	var f := Ajustes.f("viajeros_asiento_frente", 0.7)
	var fondo := float(e.get("fondo", 0.1))
	var hueco := {"ancho": e.get("ancho", 0.1), "fondo": f, "alto": 1.8, "elevacion": 0.0, "montaje": "suelo"}
	# El centro del hueco, delante del frente (-z de la pieza).
	var c := Vector3(0.0, 0.0, -fondo / 2.0 - f / 2.0).rotated(Vector3.UP, g)
	return caja(hueco, pos + c, g)


static func _se_solapan(a: AABB, b: AABB) -> bool:
	var t := TOLERANCIA_SOLAPE
	var a1 := a.end
	var b1 := b.end
	return a.position.x < b1.x - t and a1.x > b.position.x + t \
		and a.position.y < b1.y - t and a1.y > b.position.y + t \
		and a.position.z < b1.z - t and a1.z > b.position.z + t


func valida(tipo: String, pos: Vector3, g: float, excluye: String) -> Dictionary:
	var e: Dictionary = _catalogo().get(tipo, {})
	if e.is_empty():
		return {"ok": false, "motivo": "objeto_desconocido"}
	# Las salas salen de server/bodegas.json (NetworkManager.bodegas); la tabla
	# de aqui solo queda de respaldo si el servidor no la mandara.
	var def_clase: Dictionary = NetworkManager.bodegas.get("clases", {}).get(clase, {})
	var salas: Array = def_clase.get("salas", SALAS.get(clase, []))
	var techo := float(def_clase.get("techo", TECHO))
	var h := HOLGURA_SALA
	var en_sala := false
	for s in salas:
		if pos.x >= s[0] - h and pos.x <= s[1] + h and pos.z >= s[2] - h and pos.z <= s[3] + h:
			en_sala = true
			break
	if not en_sala:
		return {"ok": false, "motivo": "fuera_de_la_nave"}
	var r := caja(e, pos, g)
	if r.position.y < SUELO - 0.05 or r.end.y > techo + 0.05:
		return {"ok": false, "motivo": "fuera_de_la_nave"}
	if excluye == "" and _objetos.size() >= Ajustes.i("deco_max_nave", MAX_OBJETOS):
		return {"ok": false, "motivo": "nave_llena"}
	for id in _objetos:
		if id == excluye:
			continue
		var d: Dictionary = _objetos[id]["datos"]
		var eo: Dictionary = _catalogo().get(str(d.get("tipo", "")), {})
		if eo.is_empty():
			continue
		var pd := Vector3(float(d["x"]), float(d["y"]), float(d["z"]))
		var gd := float(d.get("giro", 0.0))
		if _se_solapan(r, caja(eo, pd, gd)):
			return {"ok": false, "motivo": "ocupado"}
		if es_asiento(eo) and _se_solapan(r, frente(eo, pd, gd)):
			return {"ok": false, "motivo": "tapa_asiento"}
		if es_asiento(e) and _se_solapan(frente(e, pos, g), caja(eo, pd, gd)):
			return {"ok": false, "motivo": "asiento_sin_paso"}
	if es_asiento(e):
		if r.position.y > SUELO + 0.02:
			return {"ok": false, "motivo": "asiento_en_el_suelo"}
		var fr := frente(e, pos, g)
		for p in [fr.position, fr.position + Vector3(fr.size.x, 0, 0), fr.position + Vector3(0, 0, fr.size.z), fr.end]:
			var dentro := false
			for s in salas:
				if p.x >= s[0] - 0.01 and p.x <= s[1] + 0.01 and p.z >= s[2] - 0.01 and p.z <= s[3] + 0.01:
					dentro = true
			if not dentro:
				return {"ok": false, "motivo": "asiento_sin_paso"}
	return {"ok": true}


# ------------------------------------------------------------
#  Apuntar
# ------------------------------------------------------------

# Lo que hay en el centro de la mirada, en coordenadas LOCALES del interior:
# {"punto", "normal", "id"} -id no vacio si es una pieza colocada-, o {}.
func apunta(excluye: String = "") -> Dictionary:
	if not is_instance_valid(interior) or not is_instance_valid(fps_pilot):
		return {}
	var cam: Camera3D = fps_pilot.get("camera")
	if cam == null or not is_instance_valid(cam):
		return {}
	var desde := cam.global_position
	var hacia := desde - cam.global_transform.basis.z * ALCANCE
	var inv := interior.global_transform.affine_inverse()
	var o_local := inv * desde
	var d_local := (inv * hacia) - o_local
	var mejor := {}
	var mejor_t := INF

	var espacio := interior.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(desde, hacia, CAPA_INTERIOR)
	var excluir: Array[RID] = []
	if fps_pilot is CollisionObject3D:
		excluir.append((fps_pilot as CollisionObject3D).get_rid())
	var tapa := interior.find_child("TapaEscotilla", true, false)
	if tapa is CollisionObject3D:
		excluir.append((tapa as CollisionObject3D).get_rid())
	q.exclude = excluir
	var hit := espacio.intersect_ray(q)
	if not hit.is_empty():
		var p: Vector3 = inv * (hit["position"] as Vector3)
		mejor_t = (p - o_local).length() / maxf(d_local.length(), 0.0001)
		mejor = {"punto": p, "normal": (inv.basis * (hit["normal"] as Vector3)).normalized(), "id": ""}

	# Las piezas no tienen colision: se prueban sus cajas.
	for id in _objetos:
		if id == excluye:
			continue
		var d: Dictionary = _objetos[id]["datos"]
		var eo: Dictionary = _catalogo().get(str(d.get("tipo", "")), {})
		if eo.is_empty():
			continue
		var b := caja(eo, Vector3(float(d["x"]), float(d["y"]), float(d["z"])), float(d.get("giro", 0.0)))
		var r := _rayo_caja(o_local, d_local, b)
		if not r.is_empty() and float(r["t"]) < mejor_t:
			mejor_t = float(r["t"])
			mejor = {"punto": o_local + d_local * mejor_t, "normal": r["normal"], "id": id}
	return mejor


# Rayo (o + d*t, t en 0..1) contra una caja: {"t", "normal"} de entrada, o {}.
static func _rayo_caja(o: Vector3, d: Vector3, b: AABB) -> Dictionary:
	var t0 := 0.0
	var t1 := 1.0
	var normal := Vector3.ZERO
	for eje in range(3):
		var mn := b.position[eje]
		var mx := b.end[eje]
		if absf(d[eje]) < 1e-8:
			if o[eje] < mn or o[eje] > mx:
				return {}
			continue
		var a := (mn - o[eje]) / d[eje]
		var c := (mx - o[eje]) / d[eje]
		var n := Vector3.ZERO
		n[eje] = -1.0
		if a > c:
			var tmp := a
			a = c
			c = tmp
			n[eje] = 1.0
		if a > t0:
			t0 = a
			normal = n
		t1 = minf(t1, c)
		if t0 > t1:
			return {}
	if normal == Vector3.ZERO:
		return {}   # el origen del rayo esta dentro de la caja
	return {"t": t0, "normal": normal}


# Donde quedaria el origen de la pieza segun a que se apunte:
# {"ok", "pos", "giro", "motivo"}.
func propuesta(tipo: String, ap: Dictionary) -> Dictionary:
	var e: Dictionary = _catalogo().get(tipo, {})
	if ap.is_empty() or e.is_empty():
		return {"ok": false, "motivo": "sin_objetivo"}
	var p: Vector3 = ap["punto"]
	var n: Vector3 = ap["normal"]
	var alto := float(e.get("alto", 0.1))
	match str(e.get("montaje", "suelo")):
		"pared":
			if absf(n.y) > 0.35 or str(ap.get("id", "")) != "":
				return {"ok": false, "motivo": "apunta_pared"}
			var nh := Vector3(n.x, 0.0, n.z).normalized()
			# El frente del modelo es -Z: girarlo hasta que mire a la sala.
			var g := atan2(-nh.x, -nh.z)
			# Centrada en la altura a la que se apunta (hay piezas que bajan del origen).
			var medio := (alto + float(e.get("elevacion", 0.0))) * 0.5
			return {"ok": true, "pos": p + nh * 0.004 - Vector3(0.0, medio, 0.0), "giro": g}
		"techo":
			if n.y > -0.7 or str(ap.get("id", "")) != "":
				return {"ok": false, "motivo": "apunta_techo"}
			return {"ok": true, "pos": p - Vector3(0.0, alto + 0.004, 0.0), "giro": giro}
		_:
			if n.y < 0.7:
				return {"ok": false, "motivo": "apunta_suelo"}
			return {"ok": true, "pos": p + Vector3(0.0, 0.002, 0.0), "giro": giro}


# ------------------------------------------------------------
#  Entrada
# ------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not editable:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var usado := true
		match event.keycode:
			KEY_B:
				alterna()
			KEY_ESCAPE:
				if estado == "":
					usado = false
				else:
					atras()
			KEY_G:
				if estado == "editar":
					agarra()
				else:
					usado = false
			KEY_X:
				if estado == "editar":
					quita_seleccionado()
				else:
					usado = false
			KEY_Q:
				if estado == "colocando" or estado == "moviendo":
					rota(-_paso(event.shift_pressed))
				else:
					usado = false
			KEY_Z:
				if estado == "colocando" or estado == "moviendo":
					rota(_paso(event.shift_pressed))
				else:
					usado = false
			_:
				usado = false
		# [B] y el resto no deben llegar tambien al modo de la casa, que
		# tambien escucha [B] y diria "acercate a tu casa".
		if usado:
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and estado != "":
		var usado := true
		if estado == "colocando" or estado == "moviendo":
			match event.button_index:
				MOUSE_BUTTON_LEFT:
					if _captura():
						confirma()
					else:
						usado = false
				MOUSE_BUTTON_RIGHT:
					atras()
				MOUSE_BUTTON_WHEEL_UP:
					rota(-_paso(event.shift_pressed))
				MOUSE_BUTTON_WHEEL_DOWN:
					rota(_paso(event.shift_pressed))
				_:
					usado = false
		elif estado == "editar" and event.button_index == MOUSE_BUTTON_LEFT and _captura() and seleccionado_id != "":
			agarra()
		else:
			usado = false
		if usado:
			get_viewport().set_input_as_handled()


func _captura() -> bool:
	# Sin ventana (bancos) el raton nunca esta capturado: se da por bueno.
	if DisplayServer.get_name() == "headless":
		return true
	return fps_pilot != null and is_instance_valid(fps_pilot) and bool(fps_pilot.get("is_mouse_captured"))


static func _paso(fino: bool) -> float:
	return PASO_GIRO_FINO if fino else PASO_GIRO


func alterna() -> void:
	if estado == "":
		if _catalogo().is_empty():
			aviso("Todavía no ha llegado el catálogo", false)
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


func atras() -> void:
	match estado:
		"colocando":
			_quita_fantasma()
			estado = "editar"
			tipo_actual = ""
		"moviendo":
			_muestra_original()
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
	_muestra_original()
	_quita_fantasma()
	_marca(seleccionado_id, false)
	_panel.visible = false
	estado = ""
	tipo_actual = ""
	mover_id = ""
	seleccionado_id = ""
	_pista.visible = false


func abre_catalogo() -> void:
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


func _libera_raton(libre: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if fps_pilot != null and is_instance_valid(fps_pilot) and fps_pilot.has_method("_capture_mouse"):
		fps_pilot._capture_mouse(not libre)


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
	mover_id = ""
	# De cara a quien la pone: el frente del modelo (-Z) hacia la camara.
	giro = _giro_hacia_camara()
	_panel.visible = false
	_libera_raton(false)
	_crea_fantasma(tipo)


func _giro_hacia_camara() -> float:
	if not is_instance_valid(fps_pilot) or not is_instance_valid(interior):
		return 0.0
	var cam: Camera3D = fps_pilot.get("camera")
	if cam == null:
		return 0.0
	var mira := interior.global_transform.basis.inverse() * (-cam.global_transform.basis.z)
	# Frente de la pieza = -mira: atan2(-f.x, -f.z) con f = -mira.
	return snappedf(atan2(mira.x, mira.z), PASO_GIRO)


func agarra() -> void:
	if seleccionado_id == "" or not _objetos.has(seleccionado_id):
		return
	var d: Dictionary = _objetos[seleccionado_id]["datos"]
	_marca(seleccionado_id, false)
	estado = "moviendo"
	mover_id = seleccionado_id
	tipo_actual = str(d.get("tipo", ""))
	giro = float(d.get("giro", 0.0))
	var nodo = _objetos[mover_id]["nodo"]
	if nodo != null and is_instance_valid(nodo):
		(nodo as Node3D).visible = false
	_crea_fantasma(tipo_actual)


func quita_seleccionado() -> void:
	if seleccionado_id == "" or esperando:
		return
	var red := _red()
	if red:
		red.send_deco_nave_remove(seleccionado_id)
		_espera()


func rota(paso: float) -> void:
	giro = wrapf(giro + paso, -PI, PI)


func confirma() -> void:
	if esperando or ultima.is_empty() or not bool(ultima.get("ok", false)):
		if not ultima.is_empty():
			aviso(str(MOTIVOS.get(str(ultima.get("motivo", "")), "No se puede poner ahí")), false)
		return
	var red := _red()
	if red == null:
		return
	var pos: Vector3 = ultima["pos"]
	var g: float = ultima["giro"]
	if estado == "colocando":
		red.send_deco_nave_place(tipo_actual, pos, g)
	else:
		red.send_deco_nave_move(mover_id, pos, g)
	_espera()


func _espera() -> void:
	esperando = true
	_espera_t = PLAZO_RESPUESTA


func _al_resultado(info: Dictionary) -> void:
	esperando = false
	if not bool(info.get("ok", false)):
		aviso(str(MOTIVOS.get(str(info.get("motivo", "")), "No se pudo")), false)
		return
	match str(info.get("op", "")):
		"place":
			aviso("Colocado", true)
			# Se sigue colocando la misma pieza si quedan: es lo comodo para
			# llenar una estanteria de botellas.
			var red := _red()
			if red == null or not red.deco_tiene(tipo_actual):
				_quita_fantasma()
				estado = "editar"
				tipo_actual = ""
		"move":
			aviso("Movido", true)
			_quita_fantasma()
			estado = "editar"
			mover_id = ""
			tipo_actual = ""
		"remove":
			aviso("Quitado: vuelve a tu inventario", true)
			seleccionado_id = ""
	# El cambio en si llega por deco_nave_cambio (publico), tambien para mi.
	var obj = info.get("obj")
	if obj is Dictionary and not (obj as Dictionary).is_empty():
		_al_cambio(ship_id, str(info.get("op", "")), obj)


# ------------------------------------------------------------
#  Cada fotograma
# ------------------------------------------------------------

func _process(delta: float) -> void:
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false
	if esperando:
		_espera_t -= delta
		if _espera_t <= 0.0:
			esperando = false
			aviso("El servidor no contesta", false)
	if estado == "":
		return
	match estado:
		"colocando", "moviendo":
			var ap := apunta(mover_id)
			var pr := propuesta(tipo_actual, ap)
			if bool(pr.get("ok", false)):
				var v := valida(tipo_actual, pr["pos"], pr["giro"], mover_id)
				pr["ok"] = v["ok"]
				if not v["ok"]:
					pr["motivo"] = v["motivo"]
			ultima = pr
			if is_instance_valid(_fantasma):
				_fantasma.visible = pr.has("pos")
				if pr.has("pos"):
					_fantasma.transform = Transform3D(Basis(Vector3.UP, float(pr["giro"])), pr["pos"])
				_pinta_fantasma(bool(pr.get("ok", false)))
		"editar":
			var ap := apunta()
			var id := str(ap.get("id", "")) if not _panel.visible else ""
			if id != seleccionado_id:
				_marca(seleccionado_id, false)
				seleccionado_id = id
				_marca(seleccionado_id, true)
	_actualiza_pista()


# ------------------------------------------------------------
#  Fantasma y resalte
# ------------------------------------------------------------

func _crea_fantasma(tipo: String) -> void:
	_quita_fantasma()
	_fantasma = instancia_modelo(tipo)
	_fantasma.name = "FantasmaDecoNave"
	_raiz.add_child(_fantasma)
	_fantasma.visible = false


func _quita_fantasma() -> void:
	if _fantasma != null and is_instance_valid(_fantasma):
		_fantasma.queue_free()
	_fantasma = null
	ultima = {}


func _muestra_original() -> void:
	if mover_id != "" and _objetos.has(mover_id):
		var nodo = _objetos[mover_id]["nodo"]
		if nodo != null and is_instance_valid(nodo):
			(nodo as Node3D).visible = true


func _pinta_fantasma(ok: bool) -> void:
	if _mat_ok == null:
		_mat_ok = _material_tinte(Color(0.25, 1.0, 0.35, 0.40))
		_mat_mal = _material_tinte(Color(1.0, 0.25, 0.20, 0.45))
	_aplica_overlay(_fantasma, _mat_ok if ok else _mat_mal, true)


func _marca(id: String, si: bool) -> void:
	if id == "" or not _objetos.has(id):
		return
	if _mat_resalte == null:
		_mat_resalte = _material_tinte(Color(1.0, 0.85, 0.3, 0.28))
	var nodo = _objetos[id]["nodo"]
	if nodo != null and is_instance_valid(nodo):
		_aplica_overlay(nodo, _mat_resalte if si else null, false)


static func _material_tinte(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _aplica_overlay(n: Node, m: Material, fantasma: bool) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).material_overlay = m
		if fantasma:
			(n as GeometryInstance3D).transparency = 0.35
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for hijo in n.get_children():
		_aplica_overlay(hijo, m, fantasma)


# ------------------------------------------------------------
#  Interfaz
# ------------------------------------------------------------

func _construye_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 12
	add_child(_capa)

	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -376
	_panel.offset_right = -16
	_panel.offset_top = 16
	_panel.offset_bottom = -16
	_capa.add_child(_panel)
	var margen := MarginContainer.new()
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 12)
	_panel.add_child(margen)
	var caja_ui := VBoxContainer.new()
	caja_ui.add_theme_constant_override("separation", 6)
	margen.add_child(caja_ui)

	var titulo := Label.new()
	titulo.text = "🚀 Decorar la nave"
	titulo.add_theme_font_size_override("font_size", 20)
	caja_ui.add_child(titulo)

	_cuenta = Label.new()
	_cuenta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cuenta.add_theme_font_size_override("font_size", 12)
	_cuenta.add_theme_color_override("font_color", Color(0.65, 0.72, 0.82))
	caja_ui.add_child(_cuenta)

	_categoria = OptionButton.new()
	_categoria.item_selected.connect(func(_i): _rellena_lista())
	caja_ui.add_child(_categoria)

	_lista = ItemList.new()
	_lista.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lista.custom_minimum_size = Vector2(0, 240)
	_lista.icon_mode = ItemList.ICON_MODE_LEFT
	_lista.fixed_icon_size = Vector2i(44, 44)
	_lista.item_activated.connect(func(i): inicia_colocacion(str(_lista.get_item_metadata(i))))
	_lista.item_selected.connect(func(i): _muestra_detalle(i))
	caja_ui.add_child(_lista)

	_vista_previa = VistaPrevia.new()
	_vista_previa.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	caja_ui.add_child(_vista_previa)

	_detalle = Label.new()
	_detalle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detalle.add_theme_font_size_override("font_size", 12)
	_detalle.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
	_detalle.custom_minimum_size = Vector2(0, 34)
	caja_ui.add_child(_detalle)

	var fila := HBoxContainer.new()
	caja_ui.add_child(fila)
	var poner := Button.new()
	poner.text = "Colocar"
	poner.pressed.connect(func():
		var sel := _lista.get_selected_items()
		if sel.size() > 0:
			inicia_colocacion(str(_lista.get_item_metadata(sel[0]))))
	fila.add_child(poner)
	var cerrar := Button.new()
	cerrar.text = "Cerrar [B]"
	cerrar.pressed.connect(func(): cierra_catalogo())
	fila.add_child(cerrar)

	var ayuda := Label.new()
	ayuda.text = "Doble clic o «Colocar». Las de pared se cuelgan donde apuntes, las de techo cuelgan del techo y las demás van en el suelo o encima de algo. Con el catálogo cerrado: apunta a una pieza, [G] la mueve y [X] la quita."
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.add_theme_font_size_override("font_size", 11)
	ayuda.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72))
	caja_ui.add_child(ayuda)

	_pista = Label.new()
	_pista.visible = false
	_pista.anchor_left = 0.5
	_pista.anchor_right = 0.5
	_pista.anchor_top = 1.0
	_pista.anchor_bottom = 1.0
	_pista.offset_left = -440
	_pista.offset_right = 440
	_pista.offset_top = -120
	_pista.offset_bottom = -76
	_pista.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pista.add_theme_font_size_override("font_size", 14)
	_pista.add_theme_color_override("font_color", Color(0.95, 0.95, 0.85))
	_pista.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_pista.add_theme_constant_override("outline_size", 6)
	_capa.add_child(_pista)

	_aviso = Label.new()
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


func _nombre_categoria(c: String) -> String:
	return c.trim_prefix("nave_").replace("_", " ").capitalize()


func _rellena_lista() -> void:
	if _lista == null:
		return
	var red := _red()
	var todas: Array = red.deco_lista if red else []
	var lista: Array = []
	for e in todas:
		if str(e.get("ambito", "")) == "nave":
			lista.append(e)
	var actual := ""
	if _categoria.item_count > 0:
		actual = _categoria.get_item_text(_categoria.selected)
	var cats: Array = []
	for e in lista:
		var c := str(e.get("categoria", ""))
		if c != "" and not cats.has(c):
			cats.append(c)
	if _categoria.item_count != cats.size() + 1:
		_categoria.clear()
		_categoria.add_item("Todas")
		for c in cats:
			_categoria.add_item(_nombre_categoria(c))
		if actual != "":
			for i in range(_categoria.item_count):
				if _categoria.get_item_text(i) == actual:
					_categoria.select(i)
	var filtro := ""
	if _categoria.selected > 0:
		filtro = str(cats[_categoria.selected - 1])
	_lista.clear()
	var sin_nada := true
	for e in lista:
		var id := str(e["id"])
		var en_inv := int(red.deco_inventario.get(id, 0)) if red else 0
		if not (red and red.deco_todo) and en_inv < 1:
			continue
		sin_nada = false
		if filtro != "" and str(e.get("categoria", "")) != filtro:
			continue
		var marca := ""
		match str(e.get("montaje", "suelo")):
			"pared":
				marca = "  ▮ pared"
			"techo":
				marca = "  ▲ techo"
		if not (red and red.deco_todo):
			marca += tr("  ×%d") % en_inv
		if red:
			marca += red.texto_fabricadas(id)
		var idx := _lista.add_item(str(e.get("nombre", id)) + marca, Iconos.textura(id))
		_lista.set_item_metadata(idx, id)
	_cuenta.text = tr("Piezas en la nave: %d / %d") % [_objetos.size(), Ajustes.i("deco_max_nave", MAX_OBJETOS)]
	if sin_nada:
		_cuenta.text += "\nNo tienes piezas de nave sin colocar. Cómpralas en los locales «Nave» de la galería comercial del subte de una ciudad."


func _muestra_detalle(i: int) -> void:
	var id := str(_lista.get_item_metadata(i))
	var e: Dictionary = _catalogo().get(id, {})
	if e.is_empty():
		return
	if _vista_previa != null:
		_vista_previa.muestra(str(e.get("modelo", "")))
	_detalle.text = tr("%s — %.2f × %.2f × %.2f m") % [e.get("nombre", id), float(e["ancho"]), float(e["fondo"]), float(e["alto"])]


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
			txt = "DECORANDO LA NAVE  ·  [B] catálogo  ·  [G] mover  ·  [X] quitar  ·  [Esc] salir"
			if seleccionado_id != "" and _objetos.has(seleccionado_id):
				var tipo := str(_objetos[seleccionado_id]["datos"].get("tipo", ""))
				txt = str(_catalogo().get(tipo, {}).get("nombre", tipo)) + tr("  ·  [G] mover  ·  [X] quitar\n") + txt
		"colocando", "moviendo":
			var nombre := str(_catalogo().get(tipo_actual, {}).get("nombre", tipo_actual))
			var verbo := "Colocando" if estado == "colocando" else "Moviendo"
			txt = tr("%s %s  ·  clic: poner  ·  [Q]/[Z] o rueda: girar ([Mayús]: fino)  ·  [Esc]: cancelar") % [verbo, nombre]
			if not ultima.is_empty() and not bool(ultima.get("ok", false)):
				txt += "\n" + str(MOTIVOS.get(str(ultima.get("motivo", "")), "No se puede poner ahí"))
	_pista.text = txt
