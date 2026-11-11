extends Node

# ============================================================
#  LA BODEGA DE LA NAVE PROPIA: las cajas que lleva dentro
#
#  Se monta junto con DecoNave cuando el piloto entra en su nave
#  (HangarInterior._monta_interior) y dibuja las cajas que el servidor dice
#  que hay en la bodega (NetworkManager.cajas, tipo "bodega"). Dos copias,
#  como todo el interior:
#   - la FISICA (`interior`, cerca del origen del mundo): una caja de
#     colision por caja, en la capa del interior, para que no se atraviesen
#     y para poder apuntarlas y apilar encima;
#   - la VISIBLE (`vista`, en la posicion real de la nave): el modelo, las
#     correas si esta amarrada y los anclajes del suelo.
#
#  Coordenadas: las del interior (bodegas.json), iguales en las dos copias.
#  Las cajas se mueven del sitio con suavidad cuando el servidor las
#  desplaza (la carga suelta que resbala, fase de fisica de carga).
# ============================================================

const MODELOS := preload("res://scripts/CajasModelos.gd")
const REFINERIA := preload("res://scripts/RefineriaNave.gd")
const ZONA_SALIDA := "salida_refineria"
const CAPA_INTERIOR := 8

var interior: Node3D = null   # copia fisica (NaveInterior)
var vista: Node3D = null      # copia visible
var clase: String = ""

var _raiz_vista: Node3D = null
var _raiz_fisica: Node3D = null
# id -> {"vista": Node3D, "cuerpo": StaticBody3D, "datos": Dictionary, "objetivo": Transform3D}
var _cajas: Dictionary = {}
var _mat_correa: StandardMaterial3D
# La refineria de a bordo, si la clase la tiene (RefineriaNave.gd).
var refineria: Node = null
# Hasta la primera sincronizacion no se anima nada: lo que ya estaba en la
# bandeja al entrar no "sale" otra vez.
var _sincronizada := false


func setup(p_interior: Node3D, p_vista: Node3D, p_clase: String) -> void:
	interior = p_interior
	vista = p_vista if p_vista != null else p_interior
	clase = p_clase


func _ready() -> void:
	name = "Bodega"
	_mat_correa = StandardMaterial3D.new()
	_mat_correa.albedo_color = Color(0.95, 0.72, 0.08)
	_mat_correa.roughness = 0.7
	_raiz_vista = Node3D.new()
	_raiz_vista.name = "CajasBodega"
	vista.add_child(_raiz_vista)
	_raiz_fisica = Node3D.new()
	_raiz_fisica.name = "CajasBodegaFisica"
	interior.add_child(_raiz_fisica)
	_pinta_anclajes()
	_pinta_compartimentos()
	var def_ref = NetworkManager.carga_de_interior(clase).get("refineria", null)
	if def_ref is Dictionary:
		refineria = REFINERIA.new()
		refineria.setup(interior, vista, def_ref)
		add_child(refineria)
	NetworkManager.cajas_cambiaron.connect(_al_cambiar)
	_sincroniza()


func _exit_tree() -> void:
	if refineria != null and is_instance_valid(refineria):
		refineria.queue_free()
	for r in [_raiz_vista, _raiz_fisica]:
		if r != null and is_instance_valid(r):
			r.queue_free()


func _al_cambiar(_c: Dictionary) -> void:
	_sincroniza()


# Los compartimentos de la bodega (zonas de bodegas.json que no son
# "bodega"): el frigorifico y el de contencion. Suelo tintado, un marco de
# postes y travesaños justo por fuera de la zona -a la altura hasta la que
# se apila- y un rotulo hacia el pasillo. Sin colision: es donde se estiba,
# no un obstaculo.
const COMPARTIMENTOS := {
	"refrigerado": {"color": Color(0.35, 0.8, 1.0), "rotulo": "❄ FRIGORÍFICO · 4 °C"},
	"contencion": {"color": Color(1.0, 0.78, 0.1), "rotulo": "☢ CONTENCIÓN"},
}

func _pinta_compartimentos() -> void:
	var carga: Dictionary = NetworkManager.carga_de_interior(clase)
	for z in carga.get("zonas", []):
		var tipo := str(z.get("tipo", ""))
		if not COMPARTIMENTOS.has(tipo):
			continue
		var def: Dictionary = COMPARTIMENTOS[tipo]
		var r: Array = z.get("r", [0, 0, 0, 0])
		var x0 := float(r[0])
		var x1 := float(r[1])
		var z0 := float(r[2])
		var z1 := float(r[3])
		var alto := float(z.get("alto", 3.0))
		var suelo := StandardMaterial3D.new()
		suelo.albedo_color = Color(def["color"], 0.35)
		suelo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		suelo.emission_enabled = true
		suelo.emission = def["color"]
		suelo.emission_energy_multiplier = 0.25
		var placa := MeshInstance3D.new()
		placa.name = "Compartimento_" + tipo
		var bm := BoxMesh.new()
		bm.size = Vector3(x1 - x0, 0.01, z1 - z0)
		placa.mesh = bm
		placa.material_override = suelo
		placa.position = Vector3((x0 + x1) * 0.5, 0.09, (z0 + z1) * 0.5)
		_raiz_vista.add_child(placa)
		var marco := StandardMaterial3D.new()
		marco.albedo_color = def["color"]
		marco.metallic = 0.5
		marco.roughness = 0.35
		marco.emission_enabled = true
		marco.emission = def["color"]
		marco.emission_energy_multiplier = 0.4
		const G := 0.06
		# Postes en las esquinas, por fuera de la zona.
		for px in [x0 - G, x1 + G]:
			for pz in [z0 - G, z1 + G]:
				_barra(Vector3(G, alto, G), Vector3(px, alto * 0.5 + 0.08, pz), marco)
		# Travesaños arriba.
		for pz in [z0 - G, z1 + G]:
			_barra(Vector3(x1 - x0 + 2 * G, G, G), Vector3((x0 + x1) * 0.5, alto + 0.08, pz), marco)
		for px in [x0 - G, x1 + G]:
			_barra(Vector3(G, G, z1 - z0 + 2 * G), Vector3(px, alto + 0.08, (z0 + z1) * 0.5), marco)
		# Rotulo en el travesaño de delante (el del lado de la rampa), de cara
		# a quien entra en la bodega.
		var rotulo := Label3D.new()
		rotulo.text = str(def["rotulo"])
		rotulo.font_size = 48
		rotulo.pixel_size = 0.004
		rotulo.modulate = def["color"]
		rotulo.outline_size = 8
		rotulo.position = Vector3(x0 - G - 0.03, alto - 0.2, (z0 + z1) * 0.5)
		rotulo.rotation.y = -PI / 2.0
		rotulo.double_sided = false
		_raiz_vista.add_child(rotulo)


func _barra(tam: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_raiz_vista.add_child(mi)


# Los puntos de amarre, como argollas amarillas en el suelo: donde hay una se
# puede amarrar lo que quede a menos de 1,6 m.
func _pinta_anclajes() -> void:
	var carga: Dictionary = NetworkManager.carga_de_interior(clase)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.62, 0.1)
	mat.metallic = 0.6
	mat.roughness = 0.4
	var toro := TorusMesh.new()
	toro.inner_radius = 0.05
	toro.outer_radius = 0.085
	toro.rings = 12
	toro.ring_segments = 6
	for a in carga.get("anclajes", []):
		var mi := MeshInstance3D.new()
		mi.mesh = toro
		mi.material_override = mat
		mi.position = Vector3(float(a[0]), 0.09, float(a[1]))
		mi.scale = Vector3(1.0, 0.35, 1.0)
		_raiz_vista.add_child(mi)


func _sincroniza() -> void:
	var vigentes := {}
	for c in NetworkManager.cajas_en_mi_bodega():
		var id := str(c.get("id", ""))
		vigentes[id] = true
		var u: Dictionary = c.get("ubicacion", {})
		var t := Transform3D(Basis(Vector3.UP, float(u.get("giro", 0.0))),
			Vector3(float(u.get("x", 0.0)), float(u.get("y", 0.08)), float(u.get("z", 0.0))))
		var e: Dictionary = _cajas.get(id, {})
		var aspecto := str(c.get("talla", "")) + str(c.get("categoria", "")) + str(bool(u.get("amarrada", false)))
		if e.is_empty() or str(e.get("aspecto", "")) != aspecto:
			var nueva := e.is_empty()
			_quita(id)
			e = _crea(c, t)
			e["aspecto"] = aspecto
			_cajas[id] = e
			# Recien salida de la refineria: se ve salir por la compuerta.
			if nueva and _sincronizada and refineria != null and str(u.get("zona", "")) == ZONA_SALIDA:
				var dura: float = refineria.saca(e["vista"], t)
				e["anim_hasta"] = Time.get_ticks_msec() / 1000.0 + dura
		e["datos"] = c
		e["objetivo"] = t
		(e["cuerpo"] as Node3D).transform = t
	for id in _cajas.keys():
		if not vigentes.has(id):
			_quita(id)
	_sincronizada = true


func _crea(c: Dictionary, t: Transform3D) -> Dictionary:
	var m: Vector3 = NetworkManager.medidas_caja(str(c.get("talla", "M")))
	var id := str(c.get("id", ""))
	var nodo := MODELOS.instancia(c)
	nodo.name = "Caja_" + id
	nodo.set_meta("caja_id", id)
	nodo.transform = t
	_raiz_vista.add_child(nodo)
	var ub: Dictionary = c.get("ubicacion", {})
	# (La de la bandeja de la refineria la sujeta la bandeja: sin correas.)
	if bool(ub.get("amarrada", false)) and str(ub.get("zona", "")) != ZONA_SALIDA:
		# Dos correas cruzadas por encima, que bajan hasta el suelo.
		for k in range(2):
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			if k == 0:
				bm.size = Vector3(m.x + 0.04, 0.02, 0.07)
			else:
				bm.size = Vector3(0.07, 0.02, m.z + 0.04)
			mi.mesh = bm
			mi.material_override = _mat_correa
			mi.position = Vector3(0.0, m.y + 0.01, 0.0)
			nodo.add_child(mi)
			for s in [-1.0, 1.0]:
				var lado := MeshInstance3D.new()
				var bl := BoxMesh.new()
				if k == 0:
					bl.size = Vector3(0.02, m.y, 0.07)
					lado.position = Vector3(s * (m.x * 0.5 + 0.02), m.y * 0.5, 0.0)
				else:
					bl.size = Vector3(0.07, m.y, 0.02)
					lado.position = Vector3(0.0, m.y * 0.5, s * (m.z * 0.5 + 0.02))
				lado.mesh = bl
				lado.material_override = _mat_correa
				nodo.add_child(lado)
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Caja_" + id
	cuerpo.collision_layer = CAPA_INTERIOR
	cuerpo.collision_mask = 0
	cuerpo.set_meta("caja_id", id)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = m
	cs.shape = box
	cs.position = Vector3(0.0, m.y * 0.5, 0.0)
	cuerpo.add_child(cs)
	cuerpo.transform = t
	_raiz_fisica.add_child(cuerpo)
	return {"vista": nodo, "cuerpo": cuerpo, "datos": c, "objetivo": t}


func _quita(id: String) -> void:
	var e: Dictionary = _cajas.get(id, {})
	for k in ["vista", "cuerpo"]:
		var n = e.get(k)
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()
	_cajas.erase(id)


# La carga suelta que resbala: la vista se acerca a su sitio en vez de saltar.
func _process(delta: float) -> void:
	for id in _cajas:
		var e: Dictionary = _cajas[id]
		var v = e.get("vista")
		if v == null or not is_instance_valid(v):
			continue
		if float(e.get("anim_hasta", 0.0)) > Time.get_ticks_msec() / 1000.0:
			continue
		var obj: Transform3D = e["objetivo"]
		var n3 := v as Node3D
		if n3.transform.origin.distance_to(obj.origin) > 0.001:
			n3.transform = n3.transform.interpolate_with(obj, clampf(delta * 10.0, 0.0, 1.0))


# El id de la caja a la que pertenece un cuerpo de colision, o "".
static func id_de_cuerpo(o: Object) -> String:
	if o is Node and (o as Node).has_meta("caja_id"):
		return str((o as Node).get_meta("caja_id"))
	return ""
