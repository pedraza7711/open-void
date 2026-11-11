@tool
class_name PinturaNave
extends RefCounted

# ============================================================
#  LA PINTURA DE LA FREELANCER EN EL JUEGO
#
#  El .glb trae cada material como un color plano (glTF no guarda los
#  nodos de Blender). Al CARGAR la nave en el juego (ShipController,
#  NaveInterior, TraficoAmbiental: aplica()), los materiales de pintura del
#  interior se cambian
#  por nave_pintura.gdshader con los MISMOS numeros que materiales() de
#  generar_freelancer_max.py: si cambian alli, se cambian aqui.
#  Se conserva el nombre del material (resource_name): el juego busca
#  piezas por el (NaveInterior, CabinaFreelancer).
#  NO al importar: la importacion va sin pantalla y Godot no guarda los
#  parametros de un shader que no ha compilado; salian todos con el valor
#  por defecto (gris 0,2, tambien el amarillo). La malla es la misma para
#  todas las naves, asi que cambiarla una vez vale para todas.
# ============================================================

const SHADER := preload("res://shaders/nave_pintura.gdshader")
const SHADER_DOBLE := preload("res://shaders/nave_pintura_doble.gdshader")

# nombre -> [color, rugosidad, metal, paneles, suciedad, relieve, barniz, extra]
# `extra`: {"juntas": false} para piezas lisas, {"tejido": x} para telas,
# {"linea": x} si la junta no es la de serie (0,012).
const PINTURAS := {
	"FL_Naranja": [Color(0.55, 0.56, 0.575), 0.4, 0.15, 1.6, 0.25, 0.25, 0.25, {}],
	"FL_Blanco": [Color(0.22, 0.23, 0.245), 0.35, 0.6, 1.6, 0.25, 0.25, 0.1, {}],
	"FL_Franja": [Color(0.55, 0.56, 0.575), 0.4, 0.15, 1.6, 0.25, 0.25, 0.25, {}],
	"FL_Gris": [Color(0.27, 0.28, 0.3), 0.5, 0.0, 2.2, 0.25, 0.25, 0.0, {}],
	"FL_Oscuro": [Color(0.045, 0.047, 0.05), 0.55, 0.0, 2.4, 0.15, 0.25, 0.0, {}],
	"FL_Metal": [Color(0.42, 0.42, 0.44), 0.3, 0.9, 3.0, 0.35, 0.15, 0.0, {}],
	"FL_Amarillo": [Color(0.75, 0.48, 0.02), 0.4, 0.0, 4.0, 0.3, 0.25, 0.0, {}],
	"FL_Int_Panel": [Color(0.055, 0.058, 0.062), 0.7, 0.12, 1.4, 0.25, 0.4, 0.0, {}],
	"FL_Int_Claro": [Color(0.13, 0.135, 0.14), 0.75, 0.05, 1.8, 0.25, 0.25, 0.0, {}],
	"FL_Int_Suelo": [Color(0.08, 0.08, 0.085), 0.6, 0.5, 2.5, 0.25, 0.5, 0.0, {}],
	# Lisos en Blender: aqui sin juntas, solo con su textura de uso.
	"FL_Int_Tela": [Color(0.08, 0.1, 0.13), 0.9, 0.0, 1.0, 0.15, 0.0, 0.0, {"juntas": false, "tejido": 1.0}],
	"FL_Int_Cojin": [Color(0.16, 0.17, 0.19), 0.85, 0.0, 1.0, 0.15, 0.0, 0.0, {"juntas": false, "tejido": 0.7}],
	"FL_Int_Naranja": [Color(0.7, 0.25, 0.04), 0.7, 0.0, 1.0, 0.1, 0.0, 0.0, {"juntas": false, "tejido": 1.0}],
	"FL_Int_Marco": [Color(0.028, 0.03, 0.033), 0.85, 0.0, 1.0, 0.2, 0.0, 0.0, {"juntas": false}],
	"FL_Int_Tecla": [Color(0.09, 0.095, 0.1), 0.55, 0.0, 1.0, 0.25, 0.0, 0.0, {"juntas": false}],
	# Taquillas: pintura gris de mueble, lisa (sin juntas), con poco uso.
	"FL_Mueble": [Color(0.2, 0.205, 0.21), 0.6, 0.0, 1.0, 0.12, 0.0, 0.0, {"juntas": false}],
	"FL_Mueble_Osc": [Color(0.1, 0.103, 0.108), 0.65, 0.0, 1.0, 0.12, 0.0, 0.0, {"juntas": false}],
	"FL_Caucho": [Color(0.02, 0.02, 0.02), 0.8, 0.0, 1.0, 0.1, 0.0, 0.0, {"juntas": false}],
}

static var _cache := {}


## El material de pintura para `nombre`, o null si no es de pintura.
## `doble`: a dos caras (piezas montadas sin cuidar el sentido de giro).
static func material(nombre: String, doble := false) -> Material:
	if not PINTURAS.has(nombre):
		return null
	var clave := nombre + ("|2" if doble else "")
	if _cache.has(clave):
		return _cache[clave]
	var p: Array = PINTURAS[nombre]
	var extra: Dictionary = p[7]
	# Sin texturas (de serie, ver SIN_TEXTURAS): material liso del
	# mismo color, sin el shader de paneles, juntas, suciedad ni relieve.
	if SIN_TEXTURAS:
		var lisa := StandardMaterial3D.new()
		lisa.resource_name = nombre
		# albedo_color va en sRGB: el lineal de Blender tal cual salia ~10
		# veces mas oscuro y los marcos negros se fundian con el fondo.
		lisa.albedo_color = (p[0] as Color).linear_to_srgb()
		lisa.roughness = float(p[1])
		lisa.metallic = float(p[2])
		if doble:
			lisa.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cache[clave] = lisa
		return lisa
	var m := ShaderMaterial.new()
	m.shader = SHADER_DOBLE if doble else SHADER
	m.resource_name = nombre
	# Godot pasa un Color a lineal al darselo a un vec3 (aunque no lleve
	# source_color): se le da en sRGB para que llegue el lineal de Blender.
	m.set_shader_parameter("color", (p[0] as Color).linear_to_srgb())
	m.set_shader_parameter("rugosidad", p[1])
	m.set_shader_parameter("metal", p[2])
	m.set_shader_parameter("paneles", p[3])
	m.set_shader_parameter("suciedad", p[4])
	m.set_shader_parameter("relieve", p[5])
	m.set_shader_parameter("barniz", p[6])
	m.set_shader_parameter("linea", float(extra.get("linea", 0.012)))
	m.set_shader_parameter("con_juntas", 0.0 if extra.get("juntas", true) == false else 1.0)
	m.set_shader_parameter("tejido", float(extra.get("tejido", 0.0)))
	_cache[clave] = m
	return m


# Solo el INTERIOR (la cabina y lo de dentro): el casco sigue con su color
# plano de siempre. Con las juntas de Blender, por fuera parecia alicatado.
const FUERA := ["Freelancer_Exterior", "Freelancer_Cristales", "Freelancer_Rampa", "Tren_", "Piston_"]


## Cambia en `escena` cada material de pintura del interior por el suyo.
## Devuelve cuantas superficies cambio.
# Nave SIN texturas de serie desde el 16/10/2026 (pedido del usuario): dentro
# ahorra ~3,7 ms de GPU. CON_TEXTURAS_NAVE=1 devuelve el shader de paneles.
static var SIN_TEXTURAS := OS.get_environment("CON_TEXTURAS_NAVE") != "1"


# Copia del material sin ninguna textura de imagen (solo sus colores).
static func _sin_texturas(m: BaseMaterial3D) -> BaseMaterial3D:
	var c := m.duplicate() as BaseMaterial3D
	for prop in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture",
			"orm_texture", "ao_texture", "emission_texture", "detail_albedo", "detail_normal",
			"heightmap_texture", "clearcoat_texture", "rim_texture", "anisotropy_flowmap"]:
		if prop in c:
			c.set(prop, null)
	c.normal_enabled = false
	c.ao_enabled = false
	c.heightmap_enabled = false
	c.detail_enabled = false
	return c


# ============================================================
#  LIBREAS: LA PINTURA DE CADA NAVE (17/10/2026)
#
#  Una librea cambia el color de cinco "canales" del casco. Va POR
#  INSTANCIA (set_surface_override_material): la malla y sus materiales
#  los comparten todas las naves del cliente y no se tocan. Sin librea
#  (id "") la nave no lleva ningun override: es la de serie, tal cual.
#  El catalogo lo manda el servidor (server/pinturas.js, s_pintura_catalogo);
#  los colores van en lineal, como los de materiales() de Blender.
# ============================================================

## canal -> materiales del .glb que pinta.
const CANALES := {
	"primario": ["FL_Naranja", "FL_Int_Naranja"],
	"secundario": ["FL_Blanco"],
	"terciario": ["FL_Gris"],
	"oscuro": ["FL_Oscuro"],
	# La franja del ala y sus marcas (17/10/2026). Si la librea no la dice,
	# lleva el color del primario (como era antes de separarla).
	"franja": ["FL_Franja"],
}
## Mallas que se pintan de la nave y del speeder (prefijos de nombre).
## Lo demas (cristales, luces, motor, patas del tren, refineria) no.
const MALLAS_NAVE := ["Freelancer_Exterior", "Freelancer_Rampa", "Freelancer_Interior",
		"Tren_Compuerta_", "Piston_Camisa_"]
const MALLAS_SPEEDER := ["Speeder_Cuerpo", "Aleta_", "Patin_"]
## Por dentro solo el acento: las paredes grises y oscuras siguen de serie.
const SOLO_PRIMARIO := ["Freelancer_Interior"]

## Libreas del trafico ambiental (de "compañia"; no se venden).
const TRAFICO := {
	"_trafico_correo": {"primario": [0.02, 0.09, 0.32, 0.4, 0.0, 0.3], "secundario": [0.66, 0.67, 0.66, 0.45, 0.0, 0.2]},
	"_trafico_mineros": {"primario": [0.75, 0.48, 0.02, 0.45, 0.0, 0.1], "secundario": [0.2, 0.21, 0.22, 0.5, 0.0, 0.0]},
	"_trafico_sanitario": {"primario": [0.66, 0.67, 0.66, 0.4, 0.0, 0.3], "secundario": [0.5, 0.03, 0.03, 0.4, 0.0, 0.2]},
}

## id -> {nombre, precio, canales: {canal: [r, g, b, rugosidad, metal, barniz]}}
static var catalogo := {}
static var _cache_libreas := {}


## Los canales de una librea por id ({} = de serie o aun sin catalogo).
static func librea(id: String) -> Dictionary:
	if id == "":
		return {}
	if TRAFICO.has(id):
		return TRAFICO[id]
	var l = catalogo.get(id)
	if l is Dictionary and l.get("canales") is Dictionary:
		return l["canales"]
	return {}


## Si el id ya se puede pintar (de serie, o la librea esta en el catalogo).
static func conocida(id: String) -> bool:
	return id == "" or not librea(id).is_empty()


static func _canal_de(material: String) -> String:
	for c in CANALES:
		if material in CANALES[c]:
			return c
	return ""


## El color de un canal en la librea; la franja, si falta, la del primario.
static func _valor(canales: Dictionary, canal: String):
	var v = canales.get(canal)
	if v == null and canal == "franja":
		v = canales.get("primario")
	return v


static func _pintable(nombre: String, prefijos: Array) -> bool:
	for p in prefijos:
		if nombre.begins_with(p):
			return true
	return false


## El material de `base` con los colores del canal (cacheado: dos naves con
## la misma librea comparten material).
static func _pintado(base: Material, v: Array) -> Material:
	var clave := "%d|%s" % [base.get_instance_id(), str(v)]
	if _cache_libreas.has(clave):
		return _cache_libreas[clave]
	# duplicate(): se conservan las dos caras, el barniz y todo lo demas del
	# material del .glb (uno nuevo dejaba agujeros en las piezas giradas).
	var m := base.duplicate() as Material
	var color := Color(float(v[0]), float(v[1]), float(v[2])).linear_to_srgb()
	var es_tela := base.resource_name == "FL_Int_Naranja"
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		b.albedo_color = color
		if not es_tela and v.size() >= 6:
			b.roughness = float(v[3])
			b.metallic = float(v[4])
			# Siempre con barniz (0 si no lleva): todas las libreas comparten
			# la misma variante de shader y no hay tirones al compilarla.
			b.clearcoat_enabled = true
			b.clearcoat = float(v[5])
	elif m is ShaderMaterial:
		var s := m as ShaderMaterial
		s.set_shader_parameter("color", color)
		if not es_tela and v.size() >= 6:
			s.set_shader_parameter("rugosidad", float(v[3]))
			s.set_shader_parameter("metal", float(v[4]))
			s.set_shader_parameter("barniz", float(v[5]))
	_cache_libreas[clave] = m
	return m


## Pinta una malla con `canales` ({} quita la librea). `solo_primario`:
## por dentro solo cambia el acento. Devuelve cuantas superficies pinto.
static func pinta_malla(mi: MeshInstance3D, canales: Dictionary, solo_primario := false) -> int:
	if mi == null or mi.mesh == null:
		return 0
	var n := 0
	for i in mi.mesh.get_surface_count():
		var base := mi.mesh.surface_get_material(i)
		if base == null:
			continue
		var canal := _canal_de(base.resource_name)
		if canal == "" or (solo_primario and canal != "primario"):
			continue
		var v = _valor(canales, canal)
		if v is Array and v.size() >= 3:
			mi.set_surface_override_material(i, _pintado(base, v))
			n += 1
		else:
			mi.set_surface_override_material(i, null)
	return n


## Pinta la nave (o el speeder, con `mallas` = MALLAS_SPEEDER) montada en
## `raiz`. Se busca por nombre en todo el arbol: el speeder de la bodega
## cuelga de la nave pero sus mallas no coinciden con las de la nave.
static func pinta(raiz: Node, canales: Dictionary, mallas: Array = MALLAS_NAVE) -> int:
	if raiz == null:
		return 0
	var n := 0
	for m in raiz.find_children("*", "MeshInstance3D", true, false):
		var nombre := str(m.name)
		if _pintable(nombre, mallas):
			n += pinta_malla(m as MeshInstance3D, canales, nombre in SOLO_PRIMARIO)
	if mallas == MALLAS_NAVE:
		raiz.set_meta("librea_canales", canales)
		_pinta_matricula(raiz, canales)
	return n


# ============================================================
#  LA MATRICULA DEL COSTADO (17/10/2026)
#
#  Antes era un "003" fundido en la malla, el mismo en todas las naves.
#  Ahora la pone el juego: un TextMesh por costado, hijo del padre de
#  Freelancer_Exterior (coordenadas del .glb), del primer color claro de
#  la librea (_color_matricula; de serie, el blanco). El servidor manda el texto
#  (pinturas.js matricula(), `matricula` en el estado publico).
# ============================================================

## Donde iba el "003" en Blender: (±(GONDOLA_X + 3,23), -1,6, 5,4). En el
## .glb (Y arriba): x = ±12,63, y = 5,4, z = 1,6, mirando hacia fuera.
const MATRICULA_X := 12.63
const MATRICULA_Y := 5.4
const MATRICULA_Z := 1.6
const MATRICULA_ALTO := 0.55
const MATRICULA_GROSOR := 0.015

static var _textos := {}


static func _malla_texto(texto: String) -> TextMesh:
	if _textos.has(texto):
		return _textos[texto]
	var t := TextMesh.new()
	# Una fuente estatica: la de la interfaz (Exo 2) es variable y sus
	# contornos solapados no se pueden extruir ("Convex decomposing failed").
	t.font = UIStyle.FUENTE_PANTALLA
	t.text = texto
	t.font_size = 64
	t.pixel_size = MATRICULA_ALTO / 64.0
	t.depth = MATRICULA_GROSOR
	t.curve_step = 2.0
	_textos[texto] = t
	return t


static func _blanco_de(raiz: Node) -> Material:
	var ext := raiz.find_child("Freelancer_Exterior", true, false) as MeshInstance3D
	if ext == null or ext.mesh == null:
		return null
	for i in ext.mesh.get_surface_count():
		var m := ext.mesh.surface_get_material(i)
		if m != null and m.resource_name == "FL_Blanco":
			return m
	return null


## Pone (o cambia, o quita con "") la matricula de la nave montada en `raiz`.
static func pon_matricula(raiz: Node, texto: String) -> void:
	if raiz == null:
		return
	texto = texto.strip_edges().to_upper().left(10)
	if raiz.has_meta("matricula") and str(raiz.get_meta("matricula")) == texto:
		return
	raiz.set_meta("matricula", texto)
	var ext := raiz.find_child("Freelancer_Exterior", true, false) as Node3D
	if ext == null:
		return
	var padre := ext.get_parent()
	for lado in [1, -1]:
		var nombre := "Matricula_D" if lado > 0 else "Matricula_I"
		var mi := padre.get_node_or_null(nombre) as MeshInstance3D
		if texto == "":
			if mi:
				padre.remove_child(mi)
				mi.queue_free()
			continue
		if mi == null:
			mi = MeshInstance3D.new()
			mi.name = nombre
			# Sin sombra: es un rotulo pegado al casco, no tapa nada.
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# De lejos no se lee: fuera, que son dos draw calls por nave.
			mi.visibility_range_end = 250.0
			padre.add_child(mi)
			# El texto mira a +Z: se gira hacia fuera (+X a la derecha) y
			# se lee de proa a popa por la derecha, de popa a proa por la
			# izquierda, como el de Blender.
			mi.transform = Transform3D(Basis(Vector3.UP, lado * PI / 2.0),
					ext.transform * Vector3(lado * MATRICULA_X, MATRICULA_Y, MATRICULA_Z))
		mi.mesh = _malla_texto(texto)
	_pinta_matricula(raiz, raiz.get_meta("librea_canales", {}))


## Va sobre la banda oscura del costado: el primer color CLARO de la librea
## (secundario, franja, primario); si no hay ninguno, el blanco de serie.
static func _color_matricula(canales: Dictionary):
	for canal in ["secundario", "franja", "primario"]:
		var v = _valor(canales, canal)
		if v is Array and v.size() >= 3 				and 0.2126 * float(v[0]) + 0.7152 * float(v[1]) + 0.0722 * float(v[2]) >= 0.18:
			return v
	return null


static func _pinta_matricula(raiz: Node, canales: Dictionary) -> void:
	var ext := raiz.find_child("Freelancer_Exterior", true, false)
	if ext == null:
		return
	var base := _blanco_de(raiz)
	if base == null:
		return
	var v = _color_matricula(canales)
	var m := _pintado(base, v) if v is Array else base
	for nombre in ["Matricula_D", "Matricula_I"]:
		var mi := ext.get_parent().get_node_or_null(nombre) as MeshInstance3D
		if mi:
			mi.material_override = m


static func aplica(escena: Node) -> int:
	var n := 0
	for mi in escena.find_children("*", "MeshInstance3D", true, false):
		if FUERA.any(func(f): return str(mi.name).begins_with(f)):
			continue
		var malla: Mesh = (mi as MeshInstance3D).mesh
		if malla == null:
			continue
		for s in malla.get_surface_count():
			var viejo := malla.surface_get_material(s)
			if viejo == null:
				continue
			var nuevo := material(viejo.resource_name)
			if nuevo == null and SIN_TEXTURAS and viejo is BaseMaterial3D:
				nuevo = _sin_texturas(viejo as BaseMaterial3D)
			if nuevo != null:
				malla.surface_set_material(s, nuevo)
				n += 1
	return n
