extends Node

# ============================================================
#  CARGAR CAJAS A PIE
#
#  Cuelga de HangarInterior mientras el piloto camina, fuera o dentro de
#  su nave. Todo lo decide el servidor (server.js: cogeCaja, sueltaCaja,
#  colocaCajaEnBodega, amarraCaja); aqui se apunta, se enseña y se pide.
#
#   Fuera:   [E] mirando una caja propia a menos de 2,4 m -> levantarla
#            [E] con una caja en brazos -> dejarla en el suelo, delante
#   Dentro:  [E] con una caja en brazos -> colocarla donde marca el fantasma
#            (verde: cabe; rojo: no, y dice por que). [Q] o la rueda la
#            giran un cuarto de vuelta. La altura la pone la gravedad:
#            apuntando a lo alto de otra caja, se apila encima; apuntando
#            a su costado, encima y centrada.
#            [E] mirando una caja de la bodega -> levantarla
#            [R] mantenido 1,2 s mirando una caja -> amarrarla (o soltarla)
#            El fantasma se ajusta solo contra las paredes y las cajas de
#            al lado (a menos de ALINEA m), para estibar sin huecos.
#   Con una caja en brazos, dentro o al pie de la rampa de la nave propia:
#            [Y] mantenido 1 s -> estibarla sola, en el mejor hueco (el
#            servidor lo busca: primero el suelo, desde el fondo hacia la
#            rampa). Mantenido y no de un toque: es llevarla hasta alli, y
#            asi no se manda la caja al fondo de un golpe sin querer.
#   Mientras se lleva o se apunta carga de la bodega, abajo sale cuanto
#   peso lleva la bodega y cuanto aguanta.
#
#  Con una caja en brazos se anda mas despacio y no se corre; con una
#  mediana tampoco se salta (PilotFPSController.factor_carga).
#
#  Las teclas se atienden aqui antes que en el piloto (este nodo se añade
#  despues, y _unhandled_input va de los ultimos a los primeros): si la [E]
#  es para una caja no llega a abrir la escotilla.
# ============================================================

const REGLAS := preload("res://scripts/BodegaReglas.gd")
const MODELOS := preload("res://scripts/CajasModelos.gd")
const BODEGA := preload("res://scripts/Bodega.gd")

const ALCANCE_FUERA := 2.4
const MAX_CAJAS_CASA := 60   # Almacen.CAJAS_MAX del servidor
const ALCANCE_DENTRO := 4.0
const SEGUNDOS_AMARRE := 1.2
const SEGUNDOS_ESTIBA := 1.0
const CAPA_INTERIOR := 8
const PLAZO := 3.0

const MOTIVOS := {
	"lejos": "Demasiado lejos",
	"manos_ocupadas": "Ya llevas una caja",
	"no_es_tuya": "Esa caja no es de tu contrato",
	"demasiado_pesada": "Demasiado pesada: coge la transpaleta con [G]",
	"tiene_encima": "Tiene otra caja encima",
	"amarrada": "Está amarrada: [R] para soltarla",
	"en_vuelo": "La nave está en vuelo",
	"fuera_de_la_bodega": "Ahí no es la bodega",
	"bodega_sin_peso": "La bodega no aguanta más peso",
	"no_cabe_de_alto": "No cabe de alto",
	"mal_apoyada": "Quedaría mal apoyada",
	"sobre_fragil": "No se puede apilar sobre carga frágil",
	"aplastaria": "Aplastaría la caja de abajo",
	"sin_anclaje": "No hay un anclaje cerca",
	"sin_suelo": "Ahí no hay suelo",
	"nada_en_mano": "No llevas nada",
	"lejos_de_la_nave": "Estás lejos de tu nave",
	"no_a_pie": "Tienes que ir a pie",
	"sin_bodega": "Esta nave no tiene bodega",
	"bahia_equivocada": "Esa no es tu bahía de entrega",
	"no_es_aqui": "Esta caja no va a este puesto",
	"requiere_contencion": "La carga peligrosa va en contención",
	"sin_transpaleta": "Aquí no hay transpaleta: la hay en el muelle de cada puesto de carga",
	"bodega_llena": "No queda sitio en la bodega",
	"frigorifico_lleno": "El frigorífico está lleno: fuera se calentaría",
	"lejos_de_la_rampa": "Acércate a la rampa de tu nave para estibar",
	"en_bandeja": "Está en la bandeja de la refinería: levántala con [E]",
	"caliente": "🔥 Está al rojo: espera a que se enfríe",
	"solo_refinado": "En casa solo se guardan cajas de mineral refinado",
	"casa_llena": "El almacén de la casa está lleno de cajas",
	"no_tienes_casa": "No tienes casa",
	"estas_lejos": "Estás lejos de tu casa",
	"no_estas_a_pie": "Tienes que ir a pie",
}
# Hasta donde se ajusta el fantasma a una pared o a la caja de al lado.
const ALINEA := 0.25

var hangar: Node = null
var _llevada: Node3D = null
var _llevada_id := ""
var _camara_llevada: Camera3D = null
var _objetivo := ""            # id de la caja apuntada
var _terminal: Dictionary = {}  # puesto cuya terminal de contratos esta al lado
var _mira_refineria := false    # con las manos vacias, mirando la refineria de a bordo
var _control_refineria := ""    # y si es uno de sus mandos: "palanca" o "purga"
const ALCANCE_TERMINAL := 2.6
# El objetivo AGUANTA un momento despues de que el rayo deje de verlo: un
# solo fotograma sin acierto (medido al reorientar al piloto) cortaba el
# amarre con [R] mantenida, que exige mirar la caja 1,2 s seguidos.
const GRACIA_OBJETIVO := 0.25
var _objetivo_visto := -1.0
var _objetivo_desde := Vector3.ZERO   # donde estaba el piloto al verlo
var _fantasma: Node3D = null
var _fantasma_aspecto := ""
var _propuesta: Dictionary = {}
var _cuarto := 0
var _r_desde := -1.0
var _y_desde := -1.0                  # [Y] mantenida: estibando
var _r_caja := ""                     # la caja que se esta amarrando
var _objetivo_ultimo := ""            # la ultima caja apuntada (para la gracia)
var _aviso := ""
var _aviso_hasta := 0.0
var _esperando := 0.0
var _capa: CanvasLayer
var _label: Label
var _mat_ok: StandardMaterial3D
var _mat_mal: StandardMaterial3D


func setup(p_hangar: Node) -> void:
	hangar = p_hangar


func _ready() -> void:
	name = "CargaAPie"
	_capa = CanvasLayer.new()
	_capa.layer = 11
	add_child(_capa)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_label.offset_top = -150
	_label.offset_bottom = -96
	_label.offset_left = -420
	_label.offset_right = 420
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 6)
	_capa.add_child(_label)
	_mat_ok = _tinte(Color(0.25, 1.0, 0.35, 0.40))
	_mat_mal = _tinte(Color(1.0, 0.25, 0.20, 0.45))
	NetworkManager.caja_result.connect(_al_resultado)
	NetworkManager.transpaleta_cambio.connect(func(d):
		if not bool(d.get("ok", false)):
			_avisa("⚠ " + str(MOTIVOS.get(str(d.get("motivo", "")), d.get("motivo", ""))))
		else:
			_avisa("🛒 Transpaleta: [G] para dejarla" if bool(d.get("on", false)) else "Transpaleta devuelta"))
	NetworkManager.send_cajas_pide()
	# Guardar o sacar con [E] en el almacen de la casa: lo que diga el servidor, en la linea de abajo.
	NetworkManager.casa_cajas.connect(func(d):
		var op := str(d.get("op", ""))
		if op != "guarda" and op != "saca":
			return
		if bool(d.get("ok", false)):
			_avisa("📦 Guardada en el almacén" if op == "guarda" else "📦 Caja en brazos")
		else:
			_avisa("⚠ " + str(MOTIVOS.get(str(d.get("motivo", "")), d.get("motivo", "")))))


func _exit_tree() -> void:
	_quita_llevada()
	if _transpaleta != null and is_instance_valid(_transpaleta):
		_transpaleta.queue_free()
	NetworkManager.con_transpaleta = false
	_quita_fantasma()
	var piloto := _piloto()
	if piloto != null:
		piloto.factor_carga = 1.0
		piloto.sin_correr = false
		piloto.sin_saltar = false


static func _tinte(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _piloto() -> CharacterBody3D:
	if hangar == null or not is_instance_valid(hangar):
		return null
	var p = hangar.get("fps_pilot")
	return p if (p != null and is_instance_valid(p)) else null


func _dentro() -> bool:
	return hangar != null and bool(hangar.get("_dentro_de_nave")) and not bool(hangar.get("_visitando_ajena"))


func _clase() -> String:
	var nave = hangar.get("ship_node") if hangar else null
	return str(nave.get("ship_model")) if nave != null and is_instance_valid(nave) else ""


func _bodega() -> Node:
	var b = hangar.get("_bodega") if hangar else null
	return b if (b != null and is_instance_valid(b)) else null


# ------------------------------------------------------------ cada fotograma

func _process(_delta: float) -> void:
	var piloto := _piloto()
	if piloto == null:
		_label.text = ""
		return
	var en_mano: Dictionary = NetworkManager.caja_en_mano()
	_actualiza_llevada(en_mano)
	_actualiza_transpaleta()
	if NetworkManager.con_transpaleta and _llevada != null and is_instance_valid(_llevada):
		_llevada.position = Vector3(0.0, -1.52, -1.2)
		_llevada.rotation = Vector3.ZERO
	# Peso en brazos
	if en_mano.is_empty():
		piloto.factor_carga = 1.0
		piloto.sin_correr = false
		piloto.sin_saltar = false
	else:
		var kg := float(en_mano.get("kg", 0.0))
		piloto.factor_carga = clampf(1.0 - kg / 260.0, 0.5, 0.9)
		if NetworkManager.con_transpaleta:
			# Sobre la transpaleta el peso no se nota tanto, pero se empuja despacio.
			piloto.factor_carga = clampf(0.75 - kg / 2000.0, 0.45, 0.75)
		piloto.sin_correr = true
		piloto.sin_saltar = str(en_mano.get("talla", "S")) != "S"
	if NetworkManager.con_transpaleta:
		piloto.sin_correr = true
		piloto.sin_saltar = true
		if en_mano.is_empty():
			piloto.factor_carga = 0.8

	var previo := _objetivo
	_objetivo = ""
	_propuesta = {}
	_terminal = {}
	if not _dentro() and en_mano.is_empty():
		for pc in get_tree().get_nodes_in_group("puestos_carga"):
			var t: Dictionary = pc.terminal_cerca(piloto.global_position, ALCANCE_TERMINAL)
			if not t.is_empty():
				_terminal = t
				break
	_mira_refineria = false
	_control_refineria = ""
	if en_mano.is_empty():
		_quita_fantasma()
		_objetivo = _apunta_caja_dentro() if _dentro() else _apunta_caja_fuera()
		if _objetivo == "" and _dentro():
			var hit := _rayo_interior()
			var col = hit.get("collider")
			_mira_refineria = col is Node and (col as Node).has_meta("refineria")
			if _mira_refineria:
				_control_refineria = str((col as Node).get_meta("refineria_control", ""))
		if _objetivo != "":
			_objetivo_visto = _ahora()
			_objetivo_desde = piloto.global_position
			_objetivo_ultimo = _objetivo
		elif previo != "" and _ahora() - _objetivo_visto < GRACIA_OBJETIVO and NetworkManager.cajas.has(previo) 				and piloto.global_position.distance_to(_objetivo_desde) < 0.3:
			# (Solo si no se ha movido: al cruzar una puerta el objetivo de
			# antes ya no esta delante, y la [E] tiene que ser para la puerta.)
			_objetivo = previo
	elif _dentro():
		_propuesta = _calcula_propuesta(en_mano)
	else:
		_quita_fantasma()

	# Amarrar: R mantenida sobre una caja de la bodega
	# Se sigue con la misma caja; perderla de vista un instante (un fotograma
	# sin impacto del rayo) no cancela: solo mirar otra cosa mas de la gracia.
	if _r_desde >= 0.0:
		var sigue := _objetivo == _r_caja or (_objetivo == "" and _ahora() - _objetivo_visto < GRACIA_OBJETIVO)
		if not (Input.is_physical_key_pressed(KEY_R) or Teclas.pulsada(KEY_R)) or not sigue:
			_r_desde = -1.0
		elif _ahora() - _r_desde >= Ajustes.f("cajas_amarre_s", SEGUNDOS_AMARRE):
			_r_desde = -1.0
			var c: Dictionary = NetworkManager.cajas.get(_r_caja, {})
			var amarrada := bool((c.get("ubicacion", {}) as Dictionary).get("amarrada", false))
			NetworkManager.send_caja_amarra(_r_caja, not amarrada)
			_esperando = _ahora()
	# Estibar: Y mantenida con la caja en brazos, sin moverse de donde se
	# pueda (dentro, o al pie de la rampa).
	if _y_desde >= 0.0:
		var sigue_y := not en_mano.is_empty() and (_dentro() or _junto_a_mi_nave())
		if not (Input.is_physical_key_pressed(KEY_Y) or Teclas.pulsada(KEY_Y)) or not sigue_y:
			_y_desde = -1.0
		elif _ahora() - _y_desde >= Ajustes.f("cajas_estiba_s", SEGUNDOS_ESTIBA):
			_y_desde = -1.0
			NetworkManager.send_caja_estiba()
			_esperando = _ahora()
	_label.text = _texto(en_mano)


# Fuera, junto a los palés del almacen de MI casa (PlanetHousing.almacen_zona(), con un margen para
# llegar desde el borde).
const ALCANCE_ALMACEN := 1.6
const VIVIENDA := preload("res://scripts/PlanetHousing.gd")

func _junto_al_almacen() -> bool:
	var piloto := _piloto()
	if piloto == null or _dentro():
		return false
	var mia: Dictionary = NetworkManager.mi_casa()
	if mia.is_empty():
		return false
	for v in get_tree().get_nodes_in_group("viviendas"):
		if not v.has_method("nodo_de_casa"):
			continue
		var nodo: Node3D = v.nodo_de_casa(str(mia.get("id", "")))
		if nodo == null:
			continue
		var p := nodo.to_local(piloto.global_position)
		var z: Array = VIVIENDA.almacen_zona()
		return p.x > z[0] - ALCANCE_ALMACEN and p.x < z[1] + ALCANCE_ALMACEN 			and p.z > z[2] - ALCANCE_ALMACEN and p.z < z[3] + ALCANCE_ALMACEN and absf(p.y) < 4.0
	return false


# Fuera, al pie de la rampa (o de la escotilla) de la nave propia.
func _junto_a_mi_nave() -> bool:
	var cerca = hangar.get("_interior_cerca")
	return cerca != null and is_instance_valid(cerca) and cerca == hangar.get("ship_node")


func _peso_bodega() -> String:
	var tope := NetworkManager.peso_max_bodega(_clase())
	if tope <= 0.0:
		return ""
	return tr("⚖ Bodega %d / %d kg") % [int(round(NetworkManager.kg_en_mi_bodega())), int(tope)]


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


func _texto(en_mano: Dictionary) -> String:
	if _ahora() < _aviso_hasta:
		return _aviso
	if not en_mano.is_empty():
		var t := "📦 " + MODELOS.rotulo(en_mano)
		if _y_desde >= 0.0:
			return t + tr("  —  estibando... %d%%") % int(100.0 * (_ahora() - _y_desde) / Ajustes.f("cajas_estiba_s", SEGUNDOS_ESTIBA))
		if _dentro():
			if _propuesta.is_empty():
				t += "  —  apunta al suelo de la bodega · mantén [Y] para estibarla sola"
			elif bool(_propuesta.get("ok", false)):
				t += "  —  [E] colocar · [Q] girar · mantén [Y] para estibarla sola"
				# Refrigerada fuera del frigorifico: se puede, pero se calienta.
				if str(en_mano.get("categoria", "")) == "refrigerada" and str(_propuesta.get("zona", "")) != "refrigerado" \
						and not bool(NetworkManager.equipo_carga.get("bodegaFria", false)):
					t += "\n⚠ Aquí se calentará: el frigorífico es el rincón azul del fondo"
			else:
				t += "  —  " + str(MOTIVOS.get(str(_propuesta.get("motivo", "")), _propuesta.get("motivo", ""))) \
					+ tr(" · mantén [Y] para estibarla sola")
			var peso := _peso_bodega()
			if peso != "":
				t += "\n" + peso
		elif _junto_al_almacen():
			t += tr("  —  [E] guardar en el almacén de casa (%d / %d)") % [NetworkManager.cajas_casa.size(), Ajustes.i("almacen_cajas", MAX_CAJAS_CASA)]
		elif _junto_a_mi_nave():
			t += "  —  mantén [Y] para estibarla en la bodega · [E] dejar en el suelo"
			var peso2 := _peso_bodega()
			if peso2 != "":
				t += "\n" + peso2
		else:
			t += "  —  [E] dejar en el suelo"
		return t
	if _objetivo == "" and not _terminal.is_empty():
		return tr("💻 [E] Terminal de contratos — ") + str(_terminal.get("nombre", ""))
	if _objetivo == "" and _junto_al_almacen():
		var n := NetworkManager.cajas_casa.size()
		if n == 0:
			return "📦 Almacén de casa vacío — trae cajas de refinado y pulsa [E] aquí"
		return tr("📦 Almacén de casa: %d / %d cajas — [E] coger la de arriba") % [n, Ajustes.i("almacen_cajas", MAX_CAJAS_CASA)]
	if _objetivo == "" and _mira_refineria:
		return _texto_refineria()
	if _objetivo != "":
		var c: Dictionary = NetworkManager.cajas.get(_objetivo, {})
		var t2 := "📦 " + MODELOS.rotulo(c)
		var u: Dictionary = c.get("ubicacion", {})
		if bool(c.get("rescate", false)):
			return t2 + tr("  —  🛟 carga a la deriva: [E] rescatar (se paga al entregarla en su destino)")
		if not bool(c.get("mia", false)):
			return t2 + tr("  —  no es de tu contrato")
		if str(u.get("tipo", "")) == "bodega" and str(u.get("zona", "")) == "salida_refineria":
			var calor := float(NetworkManager.refineria_estado().get("caliente", 0.0))
			if calor > 0.0:
				return t2 + tr("  —  🔥 al rojo · se enfría en %d s") % int(ceil(calor))
			return t2 + tr("  —  ⚙ recién refinada · [E] levantar")
		if str(u.get("tipo", "")) == "bodega":
			var peso3 := _peso_bodega()
			peso3 = ("\n" + peso3) if peso3 != "" else ""
			if bool(u.get("amarrada", false)):
				return t2 + tr("  —  🔒 amarrada · mantén [R] para soltar") + peso3
			var extra := "  —  [E] levantar · mantén [R] para amarrar"
			if _r_desde >= 0.0:
				extra = tr("  —  amarrando... %d%%") % int(100.0 * (_ahora() - _r_desde) / Ajustes.f("cajas_amarre_s", SEGUNDOS_AMARRE))
			return t2 + extra + peso3
		return t2 + tr("  —  [E] levantar")
	return ""


# ------------------------------------------------------------ apuntar

func _apunta_caja_fuera() -> String:
	var piloto := _piloto()
	var cam: Camera3D = piloto.get("camera")
	if cam == null:
		return ""
	var fwd := -cam.global_transform.basis.z
	var mejor := ""
	var mejor_dot := -INF
	for pc in get_tree().get_nodes_in_group("puestos_carga"):
		for e in pc.cajas_cerca(piloto.global_position, ALCANCE_FUERA + 0.6):
			var nodo: Node3D = e["nodo"]
			var centro := nodo.global_position + nodo.global_transform.basis.y * 0.35
			var v := centro - cam.global_position
			if v.length() > ALCANCE_FUERA + 1.2:
				continue
			# La que queda mas en el centro de la vista. (Antes, la de la base
			# mas cerca de los pies: en una pila del muelle era siempre la de
			# abajo, y el servidor la rechazaba por tener otra encima.)
			var d := fwd.dot(v.normalized())
			if d < 0.72:
				continue
			if d > mejor_dot:
				mejor_dot = d
				mejor = str(e["id"])
	return _la_de_arriba(mejor)


# De una pila solo se levanta la de arriba: si `id` tiene otra encima, la
# mas alta de las que tiene encima. En el muelle, por ranura y nivel; en la
# bodega, por planta solapada y altura.
func _la_de_arriba(id: String) -> String:
	var c: Dictionary = NetworkManager.cajas.get(id, {})
	var u: Dictionary = c.get("ubicacion", {})
	if str(u.get("tipo", "")) == "bodega":
		return _la_de_arriba_en_bodega(id, c)
	if str(u.get("tipo", "")) != "muelle":
		return id
	var arriba := id
	var nivel := int(u.get("nivel", 0))
	for o in NetworkManager.cajas.values():
		var uo: Dictionary = o.get("ubicacion", {})
		if str(uo.get("tipo", "")) == "muelle" and str(uo.get("puestoId", "")) == str(u.get("puestoId", "")) 				and int(uo.get("ranura", 0)) == int(u.get("ranura", 0)) and int(uo.get("nivel", 0)) > nivel:
			nivel = int(uo.get("nivel", 0))
			arriba = str(o.get("id", ""))
	return arriba


func _huella(c: Dictionary) -> Rect2:
	var u: Dictionary = c.get("ubicacion", {})
	var m: Vector3 = NetworkManager.medidas_caja(str(c.get("talla", "M")))
	var girada := REGLAS.cuarto_de(float(u.get("giro", 0.0))) % 2 == 1
	var hx := (m.z if girada else m.x) * 0.5
	var hz := (m.x if girada else m.z) * 0.5
	return Rect2(float(u.get("x", 0.0)) - hx, float(u.get("z", 0.0)) - hz, hx * 2.0, hz * 2.0)


func _la_de_arriba_en_bodega(id: String, c: Dictionary) -> String:
	var arriba := id
	var y := float((c.get("ubicacion", {}) as Dictionary).get("y", 0.0))
	var base := _huella(c).grow(-0.02)
	for o in NetworkManager.cajas_en_mi_bodega():
		var yo := float((o.get("ubicacion", {}) as Dictionary).get("y", 0.0))
		if yo > y + 0.01 and base.intersects(_huella(o).grow(-0.02)):
			y = yo
			arriba = str(o.get("id", ""))
	return arriba


func _rayo_interior() -> Dictionary:
	var piloto := _piloto()
	var cam: Camera3D = piloto.get("camera")
	if cam == null:
		return {}
	var desde := cam.global_position
	var hacia := desde - cam.global_transform.basis.z * ALCANCE_DENTRO
	var q := PhysicsRayQueryParameters3D.create(desde, hacia, CAPA_INTERIOR)
	q.exclude = [piloto.get_rid()]
	return piloto.get_world_3d().direct_space_state.intersect_ray(q)


func _apunta_caja_dentro() -> String:
	var hit := _rayo_interior()
	if hit.is_empty():
		return ""
	var id := BODEGA.id_de_cuerpo(hit.get("collider"))
	return _la_de_arriba(id) if id != "" else ""


func _calcula_propuesta(en_mano: Dictionary) -> Dictionary:
	var interior = hangar.get("_nave_interior")
	var bodega := _bodega()
	if interior == null or bodega == null:
		return {}
	var hit := _rayo_interior()
	if hit.is_empty():
		_esconde_fantasma()
		return {}
	var inv: Transform3D = (interior as Node3D).global_transform.affine_inverse()
	var p: Vector3 = inv * (hit["position"] as Vector3)
	var n: Vector3 = (inv.basis * (hit["normal"] as Vector3)).normalized()
	# Apuntando al COSTADO de una caja: se apila encima de ella, centrada.
	# La tapa de una caja por encima de los ojos no se ve, y sin esto no se
	# podia pasar de dos medianas (la bodega de la Freelancer llega a 3,3).
	var sobre_caja := false
	if n.y < 0.6:
		var encima := _caja_de_la_bodega(BODEGA.id_de_cuerpo(hit.get("collider")))
		if not encima.is_empty():
			var u: Dictionary = encima.get("ubicacion", {})
			p = Vector3(float(u.get("x", p.x)), p.y, float(u.get("z", p.z)))
			n = Vector3.UP
			sobre_caja = true
	if n.y < 0.6:
		_esconde_fantasma()
		return {"ok": false, "motivo": "fuera_de_la_bodega"}
	var carga: Dictionary = NetworkManager.carga_de_interior(_clase()).duplicate()
	# El peso que aguanta ESTA nave (con sus mejoras), no el de la clase.
	carga["pesoMax"] = NetworkManager.peso_max_bodega(_clase())
	var giro := _cuarto * PI / 2.0
	if not sobre_caja:
		p = _alinea(p, carga, en_mano)
	var r := REGLAS.valida(carga, NetworkManager.cajas_en_mi_bodega(), en_mano, p.x, p.z, giro,
		func(t): return NetworkManager.medidas_caja(t))
	# Peligrosa: solo en el compartimento de contencion (o con el modulo).
	if bool(r.get("ok", false)) and str(en_mano.get("categoria", "")) == "peligrosa" \
			and str(r.get("zona", "")) != "contencion" and not bool(NetworkManager.equipo_carga.get("bodegaEstanca", false)):
		r["ok"] = false
		r["motivo"] = "requiere_contencion"
	r["x"] = p.x
	r["z"] = p.z
	r["giro"] = giro
	_muestra_fantasma(en_mano, bodega, Vector3(p.x, float(r.get("y", p.y)), p.z), giro, bool(r.get("ok", false)))
	return r


# Ajusta el centro propuesto para que la caja quede pegada a la pared de
# la zona o al costado de otra caja, o alineada con ella, si esta a menos
# de ALINEA en cada eje. Asi se estiba sin dejar rendijas.
func _alinea(p: Vector3, carga: Dictionary, caja: Dictionary) -> Vector3:
	var m: Vector3 = NetworkManager.medidas_caja(str(caja.get("talla", "M")))
	var hx := (m.z if _cuarto % 2 == 1 else m.x) * 0.5
	var hz := (m.x if _cuarto % 2 == 1 else m.z) * 0.5
	var xs: Array = []
	var zs: Array = []
	for z in carga.get("zonas", []):
		var r: Array = z.get("r", [0, 0, 0, 0])
		xs.append_array([float(r[0]) + hx, float(r[1]) - hx])
		zs.append_array([float(r[2]) + hz, float(r[3]) - hz])
	for o in NetworkManager.cajas_en_mi_bodega():
		if str(o.get("id", "")) == str(caja.get("id", "")):
			continue
		var u: Dictionary = o.get("ubicacion", {})
		var mo: Vector3 = NetworkManager.medidas_caja(str(o.get("talla", "M")))
		var girada := REGLAS.cuarto_de(float(u.get("giro", 0.0))) % 2 == 1
		var ox := (mo.z if girada else mo.x) * 0.5
		var oz := (mo.x if girada else mo.z) * 0.5
		var ux := float(u.get("x", 0.0))
		var uz := float(u.get("z", 0.0))
		xs.append_array([ux - ox - hx, ux + ox + hx, ux])
		zs.append_array([uz - oz - hz, uz + oz + hz, uz])
	return Vector3(_mas_cerca(p.x, xs), p.y, _mas_cerca(p.z, zs))


static func _mas_cerca(v: float, candidatos: Array) -> float:
	var mejor := v
	var d := ALINEA
	for c in candidatos:
		if absf(float(c) - v) < d:
			d = absf(float(c) - v)
			mejor = float(c)
	return mejor


func _caja_de_la_bodega(id: String) -> Dictionary:
	if id == "":
		return {}
	for c in NetworkManager.cajas_en_mi_bodega():
		if str(c.get("id", "")) == id:
			return c
	return {}


# ------------------------------------------------------------ fantasma

func _muestra_fantasma(caja: Dictionary, bodega: Node, pos: Vector3, giro: float, ok: bool) -> void:
	var raiz = bodega.get("_raiz_vista")
	if raiz == null:
		return
	var aspecto := str(caja.get("talla", "")) + str(caja.get("categoria", ""))
	if _fantasma == null or not is_instance_valid(_fantasma) or _fantasma_aspecto != aspecto:
		_quita_fantasma()
		_fantasma = MODELOS.instancia(caja)
		_fantasma.name = "FantasmaCaja"
		(raiz as Node).add_child(_fantasma)
		_fantasma_aspecto = aspecto
	_fantasma.visible = true
	_fantasma.transform = Transform3D(Basis(Vector3.UP, giro), pos)
	_overlay(_fantasma, _mat_ok if ok else _mat_mal)


func _overlay(n: Node, m: Material) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).material_overlay = m
		(n as GeometryInstance3D).transparency = 0.35
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for h in n.get_children():
		_overlay(h, m)


func _esconde_fantasma() -> void:
	if _fantasma != null and is_instance_valid(_fantasma):
		_fantasma.visible = false


func _quita_fantasma() -> void:
	if _fantasma != null and is_instance_valid(_fantasma):
		_fantasma.queue_free()
	_fantasma = null
	_fantasma_aspecto = ""


# ------------------------------------------------------------ en brazos

# La caja en brazos cuelga de la camara QUE SE VE: fuera es la del piloto;
# dentro de la propia nave es la camara espejo de la copia visible
# (HangarInterior._camara_real), no la de la copia fisica.
func _actualiza_llevada(en_mano: Dictionary) -> void:
	var id := str(en_mano.get("id", ""))
	if id == "":
		_quita_llevada()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _llevada == null or not is_instance_valid(_llevada) or _llevada_id != id or _camara_llevada != cam:
		_quita_llevada()
		_llevada = MODELOS.instancia(en_mano)
		_llevada.name = "CajaEnBrazos"
		cam.add_child(_llevada)
		_camara_llevada = cam
		_llevada_id = id
		var m: Vector3 = NetworkManager.medidas_caja(str(en_mano.get("talla", "M")))
		# Abajo y delante, como se lleva una caja de verdad: asoma por el
		# borde inferior de la pantalla sin tapar por donde se camina.
		_llevada.position = Vector3(0.0, -0.48 - m.y * 0.5, -0.95 - m.z * 0.5)
		_llevada.rotation = Vector3(0.18, 0.0, 0.0)
		for g in _llevada.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


var _transpaleta: Node3D = null

# La transpaleta se ve delante, abajo: dos horquillas, el chasis y la barra.
# La caja en brazos, con ella, va encima de las horquillas.
func _actualiza_transpaleta() -> void:
	var cam := get_viewport().get_camera_3d()
	var quiero := NetworkManager.con_transpaleta and cam != null
	if not quiero:
		if _transpaleta != null and is_instance_valid(_transpaleta):
			_transpaleta.queue_free()
		_transpaleta = null
		return
	if _transpaleta != null and is_instance_valid(_transpaleta) and _transpaleta.get_parent() == cam:
		return
	if _transpaleta != null and is_instance_valid(_transpaleta):
		_transpaleta.queue_free()
	_transpaleta = Node3D.new()
	_transpaleta.name = "Transpaleta"
	var amarillo := StandardMaterial3D.new()
	amarillo.albedo_color = Color(0.85, 0.6, 0.08)
	amarillo.metallic = 0.3
	var negro := StandardMaterial3D.new()
	negro.albedo_color = Color(0.05, 0.05, 0.05)
	for pieza in [[Vector3(-0.3, 0, -0.6), Vector3(0.16, 0.08, 1.15), amarillo], [Vector3(0.3, 0, -0.6), Vector3(0.16, 0.08, 1.15), amarillo],
			[Vector3(0, 0.05, 0.0), Vector3(0.75, 0.22, 0.25), amarillo], [Vector3(0, 0.45, 0.12), Vector3(0.06, 0.8, 0.06), negro],
			[Vector3(0, 0.85, 0.2), Vector3(0.4, 0.06, 0.06), negro]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pieza[1]
		mi.mesh = bm
		mi.position = pieza[0]
		mi.material_override = pieza[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_transpaleta.add_child(mi)
	cam.add_child(_transpaleta)
	_transpaleta.position = Vector3(0.0, -1.62, -0.55)


func _quita_llevada() -> void:
	if _llevada != null and is_instance_valid(_llevada):
		_llevada.queue_free()
	_llevada = null
	_llevada_id = ""
	_camara_llevada = null


# ------------------------------------------------------------ teclas

func _unhandled_input(ev: InputEvent) -> void:
	if _piloto() == null:
		return
	var en_mano: Dictionary = NetworkManager.caja_en_mano()
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var k: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
		if k == KEY_E:
			if interactua(en_mano):
				get_viewport().set_input_as_handled()
		elif k == KEY_Y and not en_mano.is_empty():
			if _dentro() or _junto_a_mi_nave():
				_y_desde = _ahora()
			else:
				_avisa("⚠ " + MOTIVOS["lejos_de_la_rampa"])
			get_viewport().set_input_as_handled()
		elif k == KEY_G:
			NetworkManager.send_transpaleta(not NetworkManager.con_transpaleta)
			get_viewport().set_input_as_handled()
		elif k == KEY_Q and not en_mano.is_empty() and _dentro():
			_cuarto = (_cuarto + 1) % 4
			get_viewport().set_input_as_handled()
		elif k == KEY_R and en_mano.is_empty() and _dentro():
			var caja := _objetivo
			if caja == "" and _ahora() - _objetivo_visto < GRACIA_OBJETIVO and NetworkManager.cajas.has(_objetivo_ultimo):
				caja = _objetivo_ultimo
			if caja != "":
				_r_caja = caja
				_r_desde = _ahora()
				get_viewport().set_input_as_handled()
	elif ev is InputEventMouseButton and ev.pressed and not en_mano.is_empty() and _dentro():
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP or ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cuarto = (_cuarto + (1 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 3)) % 4
			get_viewport().set_input_as_handled()


# [E]: ¿era para una caja? Si lo era, pide lo que toque y devuelve true.
func interactua(en_mano: Dictionary = {}) -> bool:
	if en_mano.is_empty():
		en_mano = NetworkManager.caja_en_mano()
	var piloto := _piloto()
	if piloto == null:
		return false
	if _ahora() - _esperando < 0.25:
		return true
	# Mirando un boton de la nave o una pantalla, la [E] es para pulsarlo.
	if en_mano.is_empty() and hangar.has_method("apunta_a_control") and hangar.apunta_a_control():
		return false
	# Con la caja en brazos junto a una puerta, la [E] es para cruzarla (se
	# entra o se sale con la caja), salvo que dentro el fantasma ya este en
	# verde: entonces se coloca.
	var junto_a_puerta: bool = hangar.has_method("junto_a_puerta") and hangar.junto_a_puerta()
	if not en_mano.is_empty() and junto_a_puerta and not (_dentro() and bool(_propuesta.get("ok", false))):
		return false
	if not en_mano.is_empty():
		if _dentro():
			if _propuesta.is_empty():
				_avisa("Apunta al suelo de la bodega para dejarla")
			elif not bool(_propuesta.get("ok", false)):
				_avisa(str(MOTIVOS.get(str(_propuesta.get("motivo", "")), "No cabe ahí")))
			else:
				NetworkManager.send_caja_coloca(float(_propuesta["x"]), float(_propuesta["z"]), float(_propuesta["giro"]))
				_esperando = _ahora()
			return true
		# Fuera, junto a los palés de casa: al almacen.
		if _junto_al_almacen():
			NetworkManager.send_caja_a_casa()
			_esperando = _ahora()
			return true
		# Fuera: delante de los pies
		var cam: Camera3D = piloto.get("camera")
		var arriba: Vector3 = piloto.up_direction.normalized()
		var fwd := -cam.global_transform.basis.z if cam else -piloto.global_transform.basis.z
		fwd = (fwd - arriba * fwd.dot(arriba)).normalized()
		NetworkManager.send_caja_suelta(piloto.global_position + fwd * 1.3, 0.0)
		_esperando = _ahora()
		return true
	if _objetivo == "" and not _terminal.is_empty():
		var main := get_node_or_null("/root/Main")
		var panel = main.get("contratos_panel") if main else null
		if panel != null:
			panel.abre(hangar, _terminal)
		return true
	if _objetivo == "" and _junto_al_almacen() and not NetworkManager.cajas_casa.is_empty():
		# La de arriba es la ultima guardada: se apilan en orden (PlanetHousing.almacen_hueco).
		var ultima: Dictionary = NetworkManager.cajas_casa[NetworkManager.cajas_casa.size() - 1]
		NetworkManager.send_caja_de_casa(str(ultima.get("id", "")))
		_esperando = _ahora()
		return true
	if _objetivo == "" and _mira_refineria:
		var maquina = _refineria()
		var st := NetworkManager.refineria_estado()
		if _control_refineria == "purga" or bool(st.get("recalentada", false)):
			NetworkManager.send_refineria_purga()
			if maquina != null:
				maquina.pulsa_purga()
		else:
			NetworkManager.send_refinar()
			if maquina != null:
				maquina.tira_palanca()
		_esperando = _ahora()
		return true
	if _objetivo != "":
		var c: Dictionary = NetworkManager.cajas.get(_objetivo, {})
		if not bool(c.get("mia", false)) and not bool(c.get("rescate", false)):
			_avisa(MOTIVOS["no_es_tuya"])
			return true
		NetworkManager.send_caja_coge(_objetivo)
		_esperando = _ahora()
		return true
	return false


func _al_resultado(info: Dictionary) -> void:
	_esperando = 0.0
	if not bool(info.get("ok", false)):
		var m := str(info.get("motivo", ""))
		var t := "⚠ " + str(MOTIVOS.get(m, m))
		if m == "bahia_equivocada" and int(info.get("bahia", 0)) > 0:
			t += tr(": la tuya es el ALMACÉN %d") % int(info["bahia"])
		_avisa(t)
	else:
		match str(info.get("accion", "")):
			"coloca":
				_avisa("✔ Caja colocada. Mantén [R] mirándola para amarrarla.")
			"amarra":
				var c: Dictionary = info.get("caja", {})
				var amarrada := bool((c.get("ubicacion", {}) as Dictionary).get("amarrada", false))
				_avisa("🔒 Amarrada" if amarrada else "🔓 Correa suelta")
			"suelta":
				var cs: Dictionary = info.get("caja", {})
				var venta = info.get("venta", null)
				if venta is Dictionary:
					_avisa(tr("✔ Vendida en %s: +%d cr") % [str(venta.get("lugar", "")), int(venta.get("total", 0))])
				elif str((cs.get("ubicacion", {}) as Dictionary).get("tipo", "")) == "entregada":
					_avisa("✔ Caja entregada")
				else:
					_avisa("Caja en el suelo")


# Mirando la refineria con las manos vacias: como va y que hace la [E].
func _texto_refineria() -> String:
	var st := NetworkManager.refineria_estado()
	var cola := int(st.get("cola", 0))
	var maquina = _refineria()
	var fase := str(maquina.call("_fase_de", st)) if maquina != null else ""
	if _control_refineria == "purga":
		if bool(st.get("recalentada", false)):
			return "🔴 Purga de la refinería  —  [E] purgar: suelta el vapor y vuelve a arrancar"
		if float(st.get("purgaS", 0.0)) > 0.0:
			return tr("🔴 Purga de la refinería  —  purgando · %d s") % int(ceil(float(st.get("purgaS", 0.0))))
		return "🔴 Purga de la refinería  —  solo hace falta si se recalienta"
	var t := "⚙ Refinería de a bordo"
	if _control_refineria == "palanca":
		t = "⚙ Palanca de arranque"
	if bool(st.get("recalentada", false)):
		t += "  —  🔥 recalentada · [E] purgar (o el botón rojo)"
	elif float(st.get("purgaS", 0.0)) > 0.0:
		t += tr("  —  purgando · %d s") % int(ceil(float(st.get("purgaS", 0.0))))
	elif bool(st.get("esperando", false)):
		var calor := float(st.get("esperaS", 0.0)) / maxf(1.0, float(st.get("recalentarS", 60.0)))
		t += tr("  —  caja en la bandeja: recógela para que salga la siguiente (%d en cola)") % cola
		if calor > 0.5:
			t += " · ⚠ se está recalentando"
	elif cola > 0:
		var nombre: String = maquina.nombre_fase(fase) if maquina != null else "Refinando"
		t += tr("  —  %s · %d en cola · %d s") % [nombre.to_lower(), cola, int(ceil(float(st.get("restante", 0.0))))]
	else:
		t += "  —  [E] tirar de la palanca: refinar el mineral de la bodega (5 u por caja)"
	return t


func _refineria() -> Node:
	if hangar == null or not is_instance_valid(hangar):
		return null
	var bod = hangar.get("_bodega")
	if bod == null or not is_instance_valid(bod):
		return null
	var r = bod.get("refineria")
	return r if r != null and is_instance_valid(r) else null


func _avisa(t: String) -> void:
	_aviso = t
	_aviso_hasta = _ahora() + 2.5
