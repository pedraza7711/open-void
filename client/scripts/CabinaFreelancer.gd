extends RefCounted

# ============================================================
#  CABINA DE LA FREELANCER: PANTALLAS E INTERRUPTORES
#
#  Donde van las pantallas de la avionica y los botones fisicos, y como se
#  construyen. Lo usan la nave que vuela (ShipController, sentado a los
#  mandos) y la copia del interior por la que se camina (HangarInterior):
#  son la MISMA cabina y tienen que estar en el mismo sitio en las dos.
#
#  PANTALLAS: son las del propio modelo (material FL_Pantalla*), medidas
#  del .glb (ver tests/_pantallas_fl.gd): la cara que mira al piloto, su
#  centro, su normal y su eje horizontal. Encima de cada una va un cristal
#  con su lienzo (MFDLienzo.gd).
#
#  INTERRUPTORES: una placa con botones de tapa cuadrada y un piloto de
#  color encima (verde encendido, rojo apagado) y su rotulo. Hay una al
#  costado del asiento, a mano izquierda, y otras en las paredes: junto a la
#  rampa, en el mamparo de la tripulacion y a los dos lados de la puerta
#  de la cabina. Cada boton es lo mismo que su tecla o su boton de
#  pantalla: todos acaban en ShipController.accion_cabina().
# ============================================================

# Pantallas, en coordenadas del .glb. `u` es la derecha de quien mira.
# Cabina de UNA plaza, en el centro: el arco frontal (sistemas, piloto, nav)
# mira al ojo del piloto, las altas (avisos, carga) cuelgan del techo en las
# esquinas de la cupula y la pequeña de contratos va en el pedestal, a la
# derecha de los interruptores.
const PANTALLAS := [
	{"modo": "sistemas", "cara": Vector3(-0.813624, 3.559063, -14.71964), "n": Vector3(0.271653, 0.906308, 0.323744),
		"u": Vector3(0.766045, 0, -0.642787), "ancho": 0.8, "alto": 0.45, "lienzo": Vector2i(1024, 576)},
	{"modo": "piloto", "cara": Vector3(0.0, 3.559063, -15.01577), "n": Vector3(0.0, 0.906308, 0.422619),
		"u": Vector3(1, 0, 0), "ancho": 0.8, "alto": 0.45, "lienzo": Vector2i(1024, 576)},
	{"modo": "nav", "cara": Vector3(0.813624, 3.559063, -14.71964), "n": Vector3(-0.271654, 0.906308, 0.323745),
		"u": Vector3(0.766045, 0, 0.642787), "ancho": 0.8, "alto": 0.45, "lienzo": Vector2i(1024, 576)},
	{"modo": "avisos", "cara": Vector3(-1.015753, 4.300449, -15.06575), "n": Vector3(0.705385, -0.069756, 0.705384),
		"u": Vector3(0.707107, 0, -0.707106), "ancho": 0.7, "alto": 0.4, "lienzo": Vector2i(1024, 585)},
	{"modo": "carga", "cara": Vector3(1.015753, 4.300449, -15.06575), "n": Vector3(-0.705385, -0.069756, 0.705384),
		"u": Vector3(0.707107, 0, 0.707106), "ancho": 0.7, "alto": 0.4, "lienzo": Vector2i(1024, 585)},
	{"modo": "contratos", "cara": Vector3(0.27, 3.25866, -14.545), "n": Vector3(0.0, 0.866025, 0.5),
		"u": Vector3(1, 0, 0), "ancho": 0.4, "alto": 0.3, "lienzo": Vector2i(640, 480)},
]

# El rotulo de cada interruptor, en dos lineas cortas: se lee de un vistazo
# a un metro.
const ROTULOS := {
	"avionica": "AVIÓNICA",
	"motores": "MOTORES",
	"luces_cabina": "LUCES\nCABINA",
	"luces_trip": "LUCES\nTRIPUL.",
	"luces_bodega": "LUCES\nBODEGA",
	"rampa": "RAMPA",
	"puerta_cabina": "PUERTA\nCABINA",
	"faro": "FARO",
	"vision": "VISOR",
	"desempanar": "DESEMP.\nCRISTAL",
}

# A MANO IZQUIERDA DEL ASIENTO, en coordenadas del .glb. Antes iba en el
# pedestal, a 1,15 m del hombro: el piloto (PilotoSentado.gd), que pulsa
# los botones con la mano, no llegaba ni estirandose (un brazo sentado
# alcanza unos 0,75). Ahora es un panel por fuera del reposabrazos
# izquierdo, inclinado hacia el piloto, como la consola lateral de un caza:
# se mira abajo a la izquierda. Va sujeto al asiento y se mueve con el al
# acomodarlo (ShipController lo cuelga del nodo "Asiento").
# `inclina`: grados sobre la horizontal, cara hacia el piloto; la fila de
# arriba es la de fuera.
const CONSOLA := {"centro": Vector3(-0.73, 3.35, -13.93), "inclina": 35.0, "ids": [
	["avionica", "motores", "rampa"], ["luces_cabina", "luces_trip", "puerta_cabina"], ["faro", "vision", "desempanar"]]}

# Placas en las paredes, en coordenadas DEL INTERIOR (x al morro, y arriba,
# z a la derecha mirando al morro). `mira` es la normal de la pared.
const PAREDES := [
	# Junto a la rampa, a estribor, antes de la zona de carga: en la cara del
	# panel de pared de x 2,7 a 4,3 (z 3,84), bajo su cuadro, a la altura de
	# la bandeja de la refineria y antes de la zona de estiba (desde 3,7).
	# Mas atras (x 0,55) la tapaba la refineria (x 0,9 a 2,5).
	{"pos": Vector3(3.3, 1.3, 3.835), "mira": Vector3(0, 0, -1), "ids": ["rampa", "luces_bodega"]},
	# El mamparo entre la bodega y la tripulacion, del lado de la tripulacion.
	{"pos": Vector3(13.84, 1.45, 1.75), "mira": Vector3(1, 0, 0), "ids": ["luces_trip", "luces_bodega"]},
	# La puerta de la cabina, desde el pasillo y desde dentro.
	{"pos": Vector3(26.39, 2.15, 0.98), "mira": Vector3(-1, 0, 0), "ids": ["puerta_cabina", "luces_trip"]},
	{"pos": Vector3(26.61, 2.35, -0.98), "mira": Vector3(1, 0, 0), "ids": ["puerta_cabina", "luces_cabina"]},
]

# Zonas de luz, por la x del interior.
static func zona_de_x(x: float) -> String:
	if x < 13.8:
		return "luces_bodega"
	if x < 26.5:
		return "luces_trip"
	return "luces_cabina"


# ------------------------------------------------------------
#  La luz de las pantallas y los reflejos
#
#  Cada pantalla grande alumbra lo que tiene delante (el tablero, las
#  manos, las palancas) con su color: una luz pequeña sin sombra a un palmo
#  de su cara. Con una sola luz azul para todas, de noche la cabina era un
#  bloque azul sin forma. Van en un nodo para apagarlas juntas con la
#  avionica. La sonda de reflejos (solo interior, sin cielo) da brillo a
#  lo metalico y a los cristales de las pantallas: sin ella el metal de la
#  cabina reflejaba el cielo de fuera.
# ------------------------------------------------------------

const COLOR_PANTALLA := {
	"sistemas": Color(0.45, 0.85, 1.0), "piloto": Color(0.4, 0.7, 1.0), "nav": Color(0.45, 0.85, 1.0),
	"avisos": Color(1.0, 0.7, 0.35), "carga": Color(0.55, 1.0, 0.7), "contratos": Color(1.0, 0.75, 0.4),
}


## Un nodo con una luz por pantalla, para colgar de la raiz del .glb.
static func luces_pantallas() -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "LucesPantallas"
	for p in PANTALLAS:
		var n: Vector3 = (p["n"] as Vector3).normalized()
		var l := OmniLight3D.new()
		l.name = "Luz_" + str(p["modo"])
		l.light_color = COLOR_PANTALLA.get(p["modo"], Color(0.45, 0.8, 1.0))
		var area := float(p["ancho"]) * float(p["alto"])
		# Floja y a medio metro: mas cerca quemaba el marco, la visera y el
		# racimo (que estan a un palmo) y todo salia azul claro.
		l.light_energy = 0.22 * area / 0.36
		l.omni_range = 1.5
		l.omni_attenuation = 1.4
		l.light_specular = 0.08
		l.shadow_enabled = false
		l.position = (p["cara"] as Vector3) + n * 0.5
		raiz.add_child(l)
	return raiz


## La sonda de reflejos de la cabina (coordenadas del .glb).
static func sonda_cabina() -> ReflectionProbe:
	var s := ReflectionProbe.new()
	s.name = "SondaCabina"
	s.position = Vector3(0.0, 4.0, -13.4)
	s.size = Vector3(4.2, 3.6, 8.4)
	s.box_projection = true
	s.interior = true
	# Su propia luz ambiente, baja: la del cielo entraba por la cupula igual
	# en todos los rincones y la cabina salia lavada, sin sombras. El sol y
	# las luces siguen alumbrando como siempre.
	s.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	s.ambient_color = Color(0.30, 0.33, 0.38)
	s.ambient_color_energy = 0.6
	s.update_mode = ReflectionProbe.UPDATE_ONCE
	s.max_distance = 6.0
	s.intensity = 0.8
	return s


# ------------------------------------------------------------
#  La tira de avisos
#
#  Bajo cada pantalla grande hay cuatro lentes rotuladas (las hace el
#  generador: AVISOS en generar_freelancer_max.py, una con su material
#  FL_Aviso_<id>). Cada una se enciende sola con lo que dice: fija si es un
#  estado, latiendo si hay que hacer algo ya. Antes eran cuatro botones de
#  colores iguales en los tres modulos que no decian nada.
# ------------------------------------------------------------

const AVISO_COLOR := {
	"casco": Color(1.0, 0.08, 0.04), "escudo": Color(1.0, 0.55, 0.08), "motor": Color(1.0, 0.55, 0.08),
	"sistemas": Color(1.0, 0.55, 0.08), "perdida": Color(1.0, 0.08, 0.04), "tren": Color(0.15, 1.0, 0.35),
	"posar": Color(0.15, 1.0, 0.35), "crucero": Color(0.3, 0.8, 1.0), "comb": Color(1.0, 0.55, 0.08),
	"bodega": Color(1.0, 0.55, 0.08), "objetivo": Color(0.15, 1.0, 0.35), "salto": Color(0.3, 0.8, 1.0),
}
const AVISO_APAGADO := 0
const AVISO_FIJO := 1
const AVISO_LATE := 2


## Las lentes de los avisos de `escena` (la raiz del .glb): id -> material.
## Cada nave lleva las suyas (material de instancia): la malla es la misma
## para todas las Freelancer y los avisos de una no son los de otra.
static func lentes_avisos(escena: Node) -> Dictionary:
	var lentes := {}
	for mi in escena.find_children("*", "MeshInstance3D", true, false):
		var malla: Mesh = (mi as MeshInstance3D).mesh
		if malla == null:
			continue
		for s in malla.get_surface_count():
			var m := malla.surface_get_material(s)
			if m == null or not str(m.resource_name).begins_with("FL_Aviso_"):
				continue
			var id := str(m.resource_name).substr(9)
			var col: Color = AVISO_COLOR.get(id, Color(1, 0.6, 0.1))
			var nm := StandardMaterial3D.new()
			nm.resource_name = m.resource_name
			nm.albedo_color = col.darkened(0.9)
			nm.roughness = 0.25
			# Siempre con emision (encender y apagar solo cambia la fuerza): si se
			# activara al encender, el primer aviso recompilaria el shader en vuelo.
			nm.emission_enabled = true
			nm.emission = col
			nm.emission_energy_multiplier = 0.0
			(mi as MeshInstance3D).set_surface_override_material(s, nm)
			lentes[id] = nm
	return lentes


## Enciende las lentes: `estado` id -> AVISO_*; `t` en segundos (el latido).
static func pon_avisos(lentes: Dictionary, estado: Dictionary, t: float) -> void:
	var late := fmod(t, 0.8) < 0.45
	for id in lentes:
		var e := int(estado.get(id, AVISO_APAGADO))
		var on := e == AVISO_FIJO or (e == AVISO_LATE and late)
		var m: StandardMaterial3D = lentes[id]
		var col: Color = AVISO_COLOR.get(id, Color(1, 0.6, 0.1))
		# Sin pasarse: con mas fuerza el resplandor se comia el rotulo.
		m.emission_energy_multiplier = 1.1 if on else 0.0
		m.albedo_color = col.darkened(0.3) if on else col.darkened(0.9)


# ------------------------------------------------------------
#  Los relojes del racimo (sobre la pantalla de vuelo)
#
#  Agujas sueltas del .glb (Aguja_<id>, generador: racimo()), con el eje en
#  su origen y el eje local Y del .glb hacia el piloto. En reposo apuntan al
#  minimo; el maximo esta AGUJA_GIRO grados mas alla, en el sentido de las
#  del reloj. Van con su propia bateria: siguen con la avionica apagada.
# ------------------------------------------------------------

const AGUJA_GIRO := 270.0
const SHADER_TUBO := preload("res://shaders/crt_radar.gdshader")


## La pantallita de tubo del racimo (FL_Pantalla_Tubo): su shader de radar,
## propio de esta nave. Devuelve el material (para apagarla) o null.
static func monta_tubo(escena: Node) -> ShaderMaterial:
	for mi in escena.find_children("*", "MeshInstance3D", true, false):
		var malla: Mesh = (mi as MeshInstance3D).mesh
		if malla == null:
			continue
		for s in malla.get_surface_count():
			var m := malla.surface_get_material(s)
			if m != null and m.resource_name == "FL_Pantalla_Tubo":
				var sm := ShaderMaterial.new()
				sm.shader = SHADER_TUBO
				(mi as MeshInstance3D).set_surface_override_material(s, sm)
				return sm
	return null


## id -> [nodo, base en reposo, valor que marca ahora].
static func agujas(escena: Node) -> Dictionary:
	var a := {}
	for n in escena.find_children("Aguja_*", "Node3D", true, false):
		var id := str(n.name).substr(6)
		a[id] = [n, (n as Node3D).basis, 0.0]
	return a


## Mueve las agujas hacia `valores` (id -> 0..1), con algo de inercia.
static func pon_agujas(a: Dictionary, valores: Dictionary, delta: float) -> void:
	for id in a:
		var r: Array = a[id]
		if not is_instance_valid(r[0]):
			continue
		var v := clampf(float(valores.get(id, 0.0)), 0.0, 1.0)
		r[2] = lerpf(float(r[2]), v, 1.0 - exp(-6.0 * delta))
		(r[0] as Node3D).basis = (r[1] as Basis) * Basis(Vector3.UP, -deg_to_rad(AGUJA_GIRO) * float(r[2]))


# Los sitios de las pantallas para Avionica.monta(), en coordenadas del .glb.
static func sitios_pantallas() -> Array:
	var salida: Array = []
	for p in PANTALLAS:
		var n: Vector3 = (p["n"] as Vector3).normalized()
		var u: Vector3 = (p["u"] as Vector3).normalized()
		var v := n.cross(u).normalized()
		salida.append({
			"modo": p["modo"], "mfd": true,
			"centro": (p["cara"] as Vector3) + n * 0.01,
			"base": Basis(u, v, n),
			"ancho": p["ancho"], "alto": p["alto"], "lienzo": p["lienzo"],
		})
	return salida


# ------------------------------------------------------------
#  Construccion de las placas
# ------------------------------------------------------------

const TAPA := 0.075        # lado de la tapa de un boton
const PASO := 0.125        # de un boton al siguiente
const ALTO_FILA := 0.17
const META_BOTON := "boton_cabina"

static var _mats := {}

static func _mat(nombre: String) -> StandardMaterial3D:
	if _mats.has(nombre):
		return _mats[nombre]
	var m := StandardMaterial3D.new()
	match nombre:
		"placa":
			m.albedo_color = Color(0.10, 0.11, 0.12)
			m.metallic = 0.6
			m.roughness = 0.45
		"marco":
			m.albedo_color = Color(0.85, 0.62, 0.12)
			m.roughness = 0.5
		"tapa":
			m.albedo_color = Color(0.20, 0.22, 0.24)
			m.metallic = 0.3
			m.roughness = 0.35
	_mats[nombre] = m
	return m


# Una placa de botones. `filas` es una lista de filas, cada una una lista
# de ids. Local: +z sale de la pared hacia quien mira, x a su derecha, y
# arriba. Cada boton lleva la meta META_BOTON con su id.
static func construye_placa(filas: Array) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "PlacaBotones"
	var columnas := 0
	for f in filas:
		columnas = maxi(columnas, (f as Array).size())
	var ancho := columnas * PASO + 0.03
	var alto := filas.size() * ALTO_FILA + 0.02
	var placa := MeshInstance3D.new()
	var caja := BoxMesh.new()
	caja.size = Vector3(ancho, alto, 0.014)
	placa.mesh = caja
	placa.material_override = _mat("placa")
	placa.position.z = 0.007
	raiz.add_child(placa)
	# Marco amarillo, como el de las puertas del modelo.
	var marco := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(ancho + 0.016, alto + 0.016, 0.006)
	marco.mesh = cm
	marco.material_override = _mat("marco")
	marco.position.z = 0.003
	raiz.add_child(marco)
	for fi in filas.size():
		var fila: Array = filas[fi]
		for ci in fila.size():
			var id: String = fila[ci]
			var x := (ci - (fila.size() - 1) * 0.5) * PASO
			var y := alto * 0.5 - 0.01 - ALTO_FILA * 0.5 - fi * ALTO_FILA + 0.02
			raiz.add_child(_boton(id, Vector3(x, y, 0.014)))
	return raiz


static func _boton(id: String, pos: Vector3) -> Node3D:
	var b := Node3D.new()
	b.name = "Boton_" + id
	b.position = pos
	b.set_meta(META_BOTON, id)
	# El marco de la tecla, oscuro, y la tecla encima, que se ilumina: verde
	# encendido, rojo apagado. De noche es lo unico que se ve del panel.
	var aro := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(TAPA + 0.012, TAPA * 0.62 + 0.012, 0.008)
	aro.mesh = am
	aro.material_override = _mat("tapa")
	aro.position.z = 0.004
	b.add_child(aro)
	var tapa := MeshInstance3D.new()
	tapa.name = "Tapa"
	var bm := BoxMesh.new()
	bm.size = Vector3(TAPA, TAPA * 0.62, 0.016)
	tapa.mesh = bm
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.1, 0.1, 0.1)
	mt.emission_enabled = true
	mt.roughness = 0.3
	tapa.material_override = mt
	tapa.position.z = 0.012
	b.add_child(tapa)
	var rot := Label3D.new()
	rot.name = "Rotulo"
	rot.text = str(ROTULOS.get(id, id))
	rot.font_size = 44
	rot.outline_size = 8
	rot.pixel_size = 0.0005
	rot.line_spacing = -6.0
	rot.modulate = Color(0.95, 0.97, 1.0)
	rot.outline_modulate = Color(0, 0, 0, 0.9)
	rot.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	rot.position = Vector3(0, -TAPA * 0.31 - 0.008, 0.0145)
	rot.double_sided = false
	b.add_child(rot)
	return b


# Pone cada boton como diga el estado: piloto verde o rojo, y la tapa
# hundida un instante tras pulsarla. `estado`: id -> bool (encendido).
static func actualiza(placas: Array, estado: Dictionary, delta: float) -> void:
	for placa in placas:
		if not is_instance_valid(placa):
			continue
		for b in (placa as Node).find_children("Boton_*", "Node3D", false, false):
			var id := str(b.get_meta(META_BOTON, ""))
			var on := bool(estado.get(id, false))
			var tapa := b.get_node_or_null("Tapa") as MeshInstance3D
			if tapa == null:
				continue
			if not b.has_meta("on") or bool(b.get_meta("on")) != on:
				b.set_meta("on", on)
				var mt := tapa.material_override as StandardMaterial3D
				mt.emission = Color(0.22, 1.0, 0.42) if on else Color(1.0, 0.16, 0.08)
				mt.emission_energy_multiplier = 1.6 if on else 0.9
			var t := float(b.get_meta("pulsado", 0.0))
			if t > 0.0:
				t = maxf(0.0, t - delta)
				b.set_meta("pulsado", t)
			tapa.position.z = 0.012 - (0.006 if t > 0.0 else 0.0)


# Marca un boton como pulsado (se hunde un momento).
static func hunde(placas: Array, id: String) -> void:
	for placa in placas:
		if not is_instance_valid(placa):
			continue
		for b in (placa as Node).find_children("Boton_*", "Node3D", false, false):
			if str(b.get_meta(META_BOTON, "")) == id:
				b.set_meta("pulsado", 0.18)


# El boton que corta un rayo (coordenadas de mundo), o vacio. Solo cuenta
# lo que esta a menos de `alcance` y visible. Devuelve {id, dist, nodo}.
static func boton_en_rayo(placas: Array, origen: Vector3, dir: Vector3, alcance: float) -> Dictionary:
	var mejor := {}
	var mas_cerca := alcance
	var medio := Vector3(TAPA * 0.62, TAPA * 0.5, 0.03)
	for placa in placas:
		if not is_instance_valid(placa) or not (placa as Node3D).is_visible_in_tree():
			continue
		for b in (placa as Node).find_children("Boton_*", "Node3D", false, false):
			var t: Transform3D = (b as Node3D).global_transform.affine_inverse()
			var o: Vector3 = t * origen
			var d: Vector3 = t.basis * dir
			var k := _rayo_caja(o, d, medio)
			if k >= 0.0:
				var dist := ((b as Node3D).global_transform.basis * (d * k)).length()
				if dist < mas_cerca:
					mas_cerca = dist
					mejor = {"id": str(b.get_meta(META_BOTON, "")), "dist": dist, "nodo": b}
	return mejor


# Rayo contra una caja centrada en el origen (local); devuelve el
# parametro de entrada o -1.
static func _rayo_caja(o: Vector3, d: Vector3, medio: Vector3) -> float:
	var tmin := -INF
	var tmax := INF
	for i in 3:
		if absf(d[i]) < 0.000001:
			if absf(o[i]) > medio[i]:
				return -1.0
			continue
		var t1 := (-medio[i] - o[i]) / d[i]
		var t2 := (medio[i] - o[i]) / d[i]
		tmin = maxf(tmin, minf(t1, t2))
		tmax = minf(tmax, maxf(t1, t2))
	if tmax < maxf(tmin, 0.0):
		return -1.0
	return maxf(tmin, 0.0)


# La placa de la consola, colgada de la raiz del .glb.
static func placa_consola() -> Node3D:
	var p := construye_placa(CONSOLA["ids"])
	p.name = "ConsolaInterruptores"
	# Mirando al piloto: +z local (la cara) hacia arriba y hacia el asiento,
	# +y local (arriba del rotulo) hacia fuera, +x local hacia el morro.
	var t := deg_to_rad(float(CONSOLA["inclina"]))
	var x := Vector3(0, 0, -1)
	var y := Vector3(-cos(t), sin(t), 0)
	p.transform = Transform3D(Basis(x, y, x.cross(y)), CONSOLA["centro"])
	# El soporte: un brazo del costado del reposabrazos a la placa.
	var brazo := MeshInstance3D.new()
	brazo.name = "Soporte"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.46, 0.05)
	brazo.mesh = bm
	brazo.material_override = _mat("tapa")
	brazo.position = Vector3(0.0, -0.27, -0.12)
	brazo.rotation_degrees = Vector3(-30.0, 0.0, 0.0)
	p.add_child(brazo)
	return p


# ------------------------------------------------------------
#  La palanca de salto
#
#  En el pedestal, a la izquierda del centro y en el borde del lado del
#  piloto (la mitad izquierda de la tapa quedo libre cuando la placa de
#  interruptores se fue al reposabrazos). Reposa inclinada hacia el morro;
#  la mano izquierda la agarra por la empuñadura en T y TIRA HACIA ARRIBA y
#  hacia si: es lo que mete la nave en el salto (MotorSalto.gd). La mano
#  derecha no suelta la palanca de vuelo: el rumbo hay que mantenerlo.
#
#  El nodo "Brazo" gira sobre su X (el pivote, en el origen): de REPOSO_GRADOS
#  (hacia el morro) a ARRIBA_GRADOS (hacia el piloto). La "Luz" del cajetin
#  dice como esta el motor: apagada, ambar latiendo (cargando), verde (listo)
#  o azul (saltando).
# ------------------------------------------------------------

const PALANCA_PIVOTE := Vector3(-0.17, 3.215, -14.395)
const PALANCA_REPOSO := -30.0
const PALANCA_ARRIBA := 22.0
# Del pivote al centro de la empuñadura, y su largo (va de lado, en X).
const PALANCA_LARGO := 0.25
const PALANCA_PUNO := 0.11

static func _mat_palanca(nombre: String) -> StandardMaterial3D:
	var clave := "palanca_" + nombre
	if _mats.has(clave):
		return _mats[clave]
	var m := StandardMaterial3D.new()
	match nombre:
		"metal":
			m.albedo_color = Color(0.62, 0.64, 0.66)
			m.metallic = 0.9
			m.roughness = 0.28
		"goma":
			m.albedo_color = Color(0.05, 0.05, 0.055)
			m.roughness = 0.75
		"amarillo":
			m.albedo_color = Color(0.95, 0.66, 0.08)
			m.roughness = 0.45
		"caja":
			m.albedo_color = Color(0.12, 0.13, 0.14)
			m.metallic = 0.55
			m.roughness = 0.4
	_mats[clave] = m
	return m


static func _pieza(padre: Node3D, malla: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, nombre := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if nombre != "":
		mi.name = nombre
	mi.mesh = malla
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	padre.add_child(mi)
	return mi


## La palanca de salto de `modelo` (la raiz del .glb), montandola si no la
## tiene: la usan el piloto sentado, la nave y el interior por el que se camina.
static func asegura_palanca(modelo: Node3D) -> Node3D:
	if modelo == null:
		return null
	var ya := modelo.get_node_or_null("PalancaSalto") as Node3D
	if ya:
		return ya
	var raiz := Node3D.new()
	raiz.name = "PalancaSalto"
	raiz.position = PALANCA_PIVOTE
	# El cajetin: una caja baja sobre la tapa, con la ranura por la que
	# corre el brazo y dos guias amarillas a los lados.
	var caja := BoxMesh.new()
	caja.size = Vector3(0.12, 0.045, 0.21)
	_pieza(raiz, caja, _mat_palanca("caja"), Vector3(0, -0.0225, -0.02))
	var ranura := BoxMesh.new()
	ranura.size = Vector3(0.026, 0.004, 0.17)
	_pieza(raiz, ranura, _mat_palanca("goma"), Vector3(0, 0.001, -0.02))
	for lado in [-1.0, 1.0]:
		var guia := BoxMesh.new()
		guia.size = Vector3(0.008, 0.05, 0.19)
		_pieza(raiz, guia, _mat_palanca("amarillo"), Vector3(lado * 0.035, 0.012, -0.02))
	# La luz del motor de salto, delante de la ranura.
	var luz := BoxMesh.new()
	luz.size = Vector3(0.05, 0.008, 0.022)
	var ml := StandardMaterial3D.new()
	ml.albedo_color = Color(0.05, 0.05, 0.05)
	ml.emission_enabled = true
	ml.emission = Color(0, 0, 0)
	_pieza(raiz, luz, ml, Vector3(0, 0.002, -0.115), Vector3.ZERO, "Luz")
	# Rotulo en la tapa, del lado del piloto.
	var rot := Label3D.new()
	rot.name = "Rotulo"
	rot.text = "SALTO"
	rot.font_size = 40
	rot.outline_size = 8
	rot.pixel_size = 0.0005
	rot.modulate = Color(0.95, 0.75, 0.2)
	rot.outline_modulate = Color(0, 0, 0, 0.9)
	rot.rotation_degrees = Vector3(-90, 0, 0)
	rot.position = Vector3(0, 0.0015, 0.075)
	raiz.add_child(rot)

	var brazo := Node3D.new()
	brazo.name = "Brazo"
	brazo.rotation_degrees.x = PALANCA_REPOSO
	raiz.add_child(brazo)
	# El fuelle de goma en la base, el vastago y la empuñadura en T.
	var fuelle := CylinderMesh.new()
	fuelle.top_radius = 0.014
	fuelle.bottom_radius = 0.024
	fuelle.height = 0.04
	fuelle.radial_segments = 12
	_pieza(brazo, fuelle, _mat_palanca("goma"), Vector3(0, 0.02, 0))
	var vastago := CylinderMesh.new()
	vastago.top_radius = 0.0095
	vastago.bottom_radius = 0.011
	vastago.height = PALANCA_LARGO
	vastago.radial_segments = 10
	_pieza(brazo, vastago, _mat_palanca("metal"), Vector3(0, PALANCA_LARGO * 0.5, 0))
	var puno := CylinderMesh.new()
	puno.top_radius = 0.017
	puno.bottom_radius = 0.017
	puno.height = PALANCA_PUNO
	puno.radial_segments = 14
	_pieza(brazo, puno, _mat_palanca("goma"), Vector3(0, PALANCA_LARGO, 0), Vector3(0, 0, 90), "Puno")
	for lado in [-1.0, 1.0]:
		var tapon := CylinderMesh.new()
		tapon.top_radius = 0.019
		tapon.bottom_radius = 0.019
		tapon.height = 0.014
		tapon.radial_segments = 14
		_pieza(brazo, tapon, _mat_palanca("amarillo"), Vector3(lado * (PALANCA_PUNO * 0.5 + 0.007), PALANCA_LARGO, 0), Vector3(0, 0, 90))
	modelo.add_child(raiz)
	return raiz


## Pone el brazo de la palanca: 0 en reposo, 1 arriba.
static func pon_palanca(palanca: Node3D, t: float) -> void:
	if palanca == null:
		return
	var b := palanca.get_node_or_null("Brazo") as Node3D
	if b:
		b.rotation_degrees.x = lerpf(PALANCA_REPOSO, PALANCA_ARRIBA, t)


## La luz del cajetin: "" apagada, "carga" ambar latiendo, "listo" verde,
## "salto" azul.
static func luz_palanca(palanca: Node3D, estado: String) -> void:
	if palanca == null:
		return
	var luz := palanca.get_node_or_null("Luz") as MeshInstance3D
	if luz == null:
		return
	var m := luz.material_override as StandardMaterial3D
	var t := Time.get_ticks_msec() / 1000.0
	match estado:
		"carga":
			m.emission = Color(1.0, 0.6, 0.1)
			m.emission_energy_multiplier = 0.6 + 1.6 * (0.5 + 0.5 * sin(t * TAU * 1.6))
		"listo":
			m.emission = Color(0.25, 1.0, 0.4)
			m.emission_energy_multiplier = 2.2
		"salto":
			m.emission = Color(0.45, 0.75, 1.0)
			m.emission_energy_multiplier = 3.0
		_:
			m.emission = Color(0, 0, 0)
			m.emission_energy_multiplier = 0.0


# Las placas de las paredes, colgadas de un nodo en coordenadas del interior.
static func placas_pared() -> Array:
	var out: Array = []
	for d in PAREDES:
		var p := construye_placa([d["ids"]])
		var z: Vector3 = (d["mira"] as Vector3).normalized()
		var x := Vector3.UP.cross(z).normalized()
		p.transform = Transform3D(Basis(x, Vector3.UP, z), d["pos"])
		out.append(p)
	return out


# ------------------------------------------------------------
#  Luces por zonas
# ------------------------------------------------------------

# Las tiras de luz del techo. Son un material para toda la nave: para
# apagar una zona sin apagar las demas, sus triangulos se sacan a una
# malla por zona (bodega, tripulacion, cabina), cada una con su material.
const MATS_LUZ := ["FL_Int_Luz", "FL_Int_Luz_Calida"]

# Malla original -> {"resto": Mesh, "zonas": {zona: [Mesh, material]}}.
static var _separadas := {}


static func zona_de_z_glb(z: float) -> String:
	return zona_de_x(17.3 - z)


# Separa las tiras de luz de `escena` (la raiz del .glb, coordenadas del
# .glb) y devuelve zona -> [MeshInstance3D], con un material propio cada
# una para poder apagarla.
static func separa_luces(escena: Node3D) -> Dictionary:
	var out := {}
	if escena == null:
		return out
	for mi in escena.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m == null or not (m is ArrayMesh):
			continue
		var clave := m.get_instance_id()
		if not _separadas.has(clave):
			var hecho := _separa(m)
			if hecho.is_empty():
				continue
			_separadas[clave] = hecho
		var sep: Dictionary = _separadas[clave]
		(mi as MeshInstance3D).mesh = sep["resto"]
		for zona in sep["zonas"]:
			for par in sep["zonas"][zona]:
				var nueva := MeshInstance3D.new()
				nueva.name = "Luz_" + zona
				nueva.mesh = par[0]
				nueva.material_override = (par[1] as Material).duplicate()
				nueva.set_meta("encendido", par[1])
				nueva.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.add_child(nueva)
				if not out.has(zona):
					out[zona] = []
				out[zona].append(nueva)
	return out


static func _separa(m: ArrayMesh) -> Dictionary:
	var hay := false
	for s in m.get_surface_count():
		var mat := m.surface_get_material(s)
		if mat != null and MATS_LUZ.has(mat.resource_name):
			hay = true
	if not hay:
		return {}
	var resto := ArrayMesh.new()
	var zonas := {}
	for s in m.get_surface_count():
		var mat := m.surface_get_material(s)
		var arr := m.surface_get_arrays(s)
		if mat == null or not MATS_LUZ.has(mat.resource_name):
			resto.add_surface_from_arrays(m.surface_get_primitive_type(s), arr)
			resto.surface_set_material(resto.get_surface_count() - 1, mat)
			continue
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for i in v.size():
				idx[i] = i
		var por_zona := {}
		for t in idx.size() / 3:
			var c: Vector3 = (v[idx[t * 3]] + v[idx[t * 3 + 1]] + v[idx[t * 3 + 2]]) / 3.0
			var z := zona_de_z_glb(c.z)
			if not por_zona.has(z):
				por_zona[z] = PackedInt32Array()
			por_zona[z].append_array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]])
		for z in por_zona:
			var a2 := arr.duplicate()
			a2[Mesh.ARRAY_INDEX] = por_zona[z]
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
			if not zonas.has(z):
				zonas[z] = []
			zonas[z].append([am, mat])
	return {"resto": resto, "zonas": zonas}


# Enciende o apaga las tiras de cada zona segun `estado` (id -> bool).
static func pon_luces(zonas: Dictionary, estado: Dictionary) -> void:
	for zona in zonas:
		var on := bool(estado.get(zona, true))
		for mi in zonas[zona]:
			if not is_instance_valid(mi):
				continue
			if bool(mi.get_meta("on", true)) == on and mi.has_meta("on"):
				continue
			mi.set_meta("on", on)
			var m := mi.material_override as StandardMaterial3D
			var orig := mi.get_meta("encendido") as StandardMaterial3D
			if m == null or orig == null:
				continue
			m.emission_enabled = orig.emission_enabled and on
			m.albedo_color = orig.albedo_color if on else orig.albedo_color * Color(0.18, 0.18, 0.18, 1.0)


# ------------------------------------------------------------
#  Que nada tape las pantallas
# ------------------------------------------------------------

# Delante de las pantallas grandes del modelo pasa una moldura (la tapa de
# la consola, FL_Int_Claro, de doble cara) que desde el asiento cruza el
# cristal por la mitad: se veian las pestañas arriba, una franja negra y
# la mitad de abajo. Se quitan los triangulos que caen justo delante de
# cada pantalla, a menos de FONDO_DESPEJE de su cara.
const FONDO_DESPEJE := 0.16
static var _despejadas := {}
# El marco de cada pantalla (bandas, teclas, rotulos) va pegado a su borde
# y no la tapa; con el margen del despeje se borraba la cara de la banda
# de arriba y las teclas quedaban flotando.
const DEL_MARCO := ["FL_Int_Marco", "FL_Int_Tecla", "FL_Int_Tecla_Luz", "FL_Int_Rotulo"]

static func despeja_pantallas(escena: Node3D) -> void:
	var mi := escena.find_child("Freelancer_Interior", true, false) as MeshInstance3D
	if mi == null or not (mi.mesh is ArrayMesh):
		return
	var clave := mi.mesh.get_instance_id()
	if not _despejadas.has(clave):
		_despejadas[clave] = _despeja(mi.mesh as ArrayMesh)
	mi.mesh = _despejadas[clave]


static func _delante_de_una_pantalla(p: Vector3) -> bool:
	for s in PANTALLAS:
		var n: Vector3 = (s["n"] as Vector3).normalized()
		var u: Vector3 = (s["u"] as Vector3).normalized()
		var v := n.cross(u)
		var d: Vector3 = p - (s["cara"] as Vector3)
		var z := d.dot(n)
		if z > 0.0005 and z < FONDO_DESPEJE and absf(d.dot(u)) < float(s["ancho"]) * 0.5 + 0.01 \
				and absf(d.dot(v)) < float(s["alto"]) * 0.5 + 0.01:
			return true
	return false


static func _despeja(m: ArrayMesh) -> ArrayMesh:
	var nueva := ArrayMesh.new()
	for s in m.get_surface_count():
		var mat := m.surface_get_material(s)
		var arr := m.surface_get_arrays(s)
		var es_pantalla := mat != null and str(mat.resource_name).begins_with("FL_Pantalla")
		if mat != null and arr[Mesh.ARRAY_INDEX] != null and not str(mat.resource_name) in DEL_MARCO:
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var quedan := PackedInt32Array()
			var zona := _caja_despeje()
			for t in idx.size() / 3:
				var a := v[idx[t * 3]]
				var b := v[idx[t * 3 + 1]]
				var c := v[idx[t * 3 + 2]]
				if AABB(a, Vector3.ZERO).expand(b).expand(c).intersects(zona):
					# La cara de la pantalla del modelo, justo debajo del
					# cristal de la avionica: a unos milimetros, lejos del
					# origen (sobre un planeta) la precision del float no
					# los separa y con la vibracion de los motores asomaba
					# a ratos la cara entera, de color liso.
					if es_pantalla and _en_una_cara(a) and _en_una_cara(b) and _en_una_cara(c):
						continue
					if not es_pantalla and _tapa_una_pantalla(a, b, c):
						continue
				quedan.append_array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]])
			arr[Mesh.ARRAY_INDEX] = quedan
		if (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty() if arr[Mesh.ARRAY_INDEX] != null else false:
			continue
		nueva.add_surface_from_arrays(m.surface_get_primitive_type(s), arr)
		# Las cajas de las pantallas del modelo brillaban enteras: con el
		# cristal de la avionica encima, sus cantos eran una raya cian
		# quemada bajo cada pantalla. Se quedan con un brillo tenue.
		if mat != null and str(mat.resource_name).begins_with("FL_Pantalla") and mat is BaseMaterial3D:
			var tenue := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			tenue.emission_energy_multiplier *= 0.12
			tenue.albedo_color = tenue.albedo_color.darkened(0.7)
			mat = tenue
		nueva.surface_set_material(nueva.get_surface_count() - 1, mat)
	return nueva


# La caja que envuelve todos los prismas de despeje: descarta rapido el
# resto de la nave.
static func _caja_despeje() -> AABB:
	var caja := AABB()
	var primero := true
	for s in PANTALLAS:
		var n: Vector3 = (s["n"] as Vector3).normalized()
		var u: Vector3 = (s["u"] as Vector3).normalized()
		var v := n.cross(u)
		for sx in [-0.5, 0.5]:
			for sy in [-0.5, 0.5]:
				for sz in [0.0, FONDO_DESPEJE]:
					var p: Vector3 = (s["cara"] as Vector3) + u * float(s["ancho"]) * sx + v * float(s["alto"]) * sy + n * sz
					if primero:
						caja = AABB(p, Vector3.ZERO)
						primero = false
					else:
						caja = caja.expand(p)
	return caja.grow(0.02)


# ¿El punto esta en el plano de la cara de alguna pantalla, dentro de ella?
static func _en_una_cara(p: Vector3) -> bool:
	for s in PANTALLAS:
		var n: Vector3 = (s["n"] as Vector3).normalized()
		var u: Vector3 = (s["u"] as Vector3).normalized()
		var v := n.cross(u)
		var d: Vector3 = p - (s["cara"] as Vector3)
		if absf(d.dot(n)) < 0.003 and absf(d.dot(u)) <= float(s["ancho"]) * 0.5 + 0.005 \
				and absf(d.dot(v)) <= float(s["alto"]) * 0.5 + 0.005:
			return true
	return false


# ¿Algun trozo del triangulo cae delante de una pantalla? Se muestrea por
# baricentricas: los que tapan son a veces caras grandes cuyo centro queda
# detras del cristal.
static func _tapa_una_pantalla(a: Vector3, b: Vector3, c: Vector3) -> bool:
	const N := 6
	for i in N + 1:
		for j in N + 1 - i:
			var u := float(i) / N
			var w := float(j) / N
			if _delante_de_una_pantalla(a * (1.0 - u - w) + b * u + c * w):
				return true
	return false
