extends RefCounted

# ============================================================
#  MODELOS DE LAS CAJAS DE CARGA
#
#  Una caja se dibuja con client/assets/cajas/caja_<talla>_<categoria>.glb
#  (tools/blender_cajas_carga.py): origen en el centro de la base, medidas
#  exactas de server/cajas_tallas.json. Si el modelo faltara, una caja lisa
#  de las mismas medidas y del color de su categoria: la caja no puede
#  desaparecer sin dejar rastro.
# ============================================================

const RUTA := "res://assets/cajas/caja_%s_%s.glb"
const COLORES := {
	"normal": Color(0.45, 0.30, 0.15), "fragil": Color(0.55, 0.40, 0.22),
	"refrigerada": Color(0.85, 0.87, 0.9), "peligrosa": Color(0.85, 0.6, 0.05),
	"valiosa": Color(0.12, 0.12, 0.14),
}

# MINERAL REFINADO (server/refineria.js): una caja de acero por mineral,
# caja_M_mineral.glb, con la banda (material cj_banda) teñida de su color y
# el logo (assets/cajas/logos, tools/logos_minerales.py) en las cuatro caras
# y en la tapa, sobre los paneles oscuros del modelo.
const COLOR_REFINADO := {
	"Feldespato": Color(1.0, 0.69, 0.23), "Corindón": Color(0.24, 0.9, 0.75),
	"Agua Pesada": Color(0.35, 0.63, 1.0), "Piroxeno": Color(0.8, 0.41, 1.0),
	"Salmuera": Color(1.0, 0.7, 0.84), "Cristal Abisal": Color(0.26, 0.95, 0.68),
	"Clatrato de Gas": Color(1.0, 0.5, 0.26),
}
const LOGO := "res://assets/cajas/logos/%s.png"
const LADO_LOGO := 0.4

static var _escenas: Dictionary = {}
static var _mat_logo: Dictionary = {}
static var _mat_banda: Dictionary = {}


static func id_mineral(mineral: String) -> String:
	# Sin acentos: el archivo de «Corindón» es corindon.png.
	var id := mineral.to_lower().replace(" ", "_")
	for par in [["á", "a"], ["é", "e"], ["í", "i"], ["ó", "o"], ["ú", "u"], ["ñ", "n"]]:
		id = id.replace(par[0], par[1])
	return id


static func color_mineral(mineral: String) -> Color:
	return COLOR_REFINADO.get(mineral, Color(0.7, 0.7, 0.7))


static func instancia(caja: Dictionary) -> Node3D:
	var talla := str(caja.get("talla", "M"))
	var cat := str(caja.get("categoria", "normal"))
	var ruta := RUTA % [talla, cat]
	if not _escenas.has(ruta):
		_escenas[ruta] = load(ruta) if ResourceLoader.exists(ruta) else null
	var escena: PackedScene = _escenas[ruta]
	var mineral := str(caja.get("mineral", ""))
	if escena != null:
		var n := escena.instantiate() as Node3D
		if n != null:
			if mineral != "":
				_viste_refinado(n, mineral, NetworkManager.medidas_caja(talla))
			return n
	var m: Vector3 = NetworkManager.medidas_caja(talla)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = m
	mi.mesh = box
	mi.position = Vector3(0.0, m.y * 0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLORES.get(cat, Color(0.5, 0.5, 0.5))
	mi.material_override = mat
	var raiz := Node3D.new()
	raiz.add_child(mi)
	if mineral != "":
		mat.albedo_color = Color(0.25, 0.26, 0.28)
		mat.metallic = 0.7
		_viste_refinado(raiz, mineral, m)
	return raiz


# La banda del color del mineral y el logo en las caras y la tapa.
static func _viste_refinado(n: Node3D, mineral: String, m: Vector3) -> void:
	if not _mat_banda.has(mineral):
		var b := StandardMaterial3D.new()
		b.albedo_color = color_mineral(mineral)
		b.metallic = 0.25
		b.roughness = 0.4
		b.emission_enabled = true
		b.emission = color_mineral(mineral)
		b.emission_energy_multiplier = 0.35
		_mat_banda[mineral] = b
	_tine_banda(n, _mat_banda[mineral])
	var mat := _logo(mineral)
	if mat == null:
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(LADO_LOGO, LADO_LOGO)
	var y := m.y * 0.6
	var caras := [
		[Vector3(0.0, y, m.z * 0.5 + 0.004), Vector3(0.0, 0.0, 0.0)],
		[Vector3(0.0, y, -m.z * 0.5 - 0.004), Vector3(0.0, PI, 0.0)],
		[Vector3(m.x * 0.5 + 0.004, y, 0.0), Vector3(0.0, PI / 2.0, 0.0)],
		[Vector3(-m.x * 0.5 - 0.004, y, 0.0), Vector3(0.0, -PI / 2.0, 0.0)],
		[Vector3(0.0, m.y + 0.006, 0.0), Vector3(-PI / 2.0, 0.0, 0.0)],
	]
	for c in caras:
		var mi := MeshInstance3D.new()
		mi.name = "Logo"
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = c[0]
		mi.rotation = c[1]
		n.add_child(mi, true)


static func _tine_banda(n: Node, mat: Material) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var sm := mi.mesh.surface_get_material(i)
				if sm != null and sm.resource_name.begins_with("cj_banda"):
					mi.set_surface_override_material(i, mat)
	for h in n.get_children():
		_tine_banda(h, mat)


static func _logo(mineral: String) -> Material:
	if _mat_logo.has(mineral):
		return _mat_logo[mineral]
	var ruta := LOGO % id_mineral(mineral)
	var mat: StandardMaterial3D = null
	if ResourceLoader.exists(ruta):
		var tex := load(ruta) as Texture2D
		if tex != null:
			mat = StandardMaterial3D.new()
			mat.albedo_texture = tex
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.4
			mat.roughness = 0.6
			# Que se lea en la penumbra de la bodega.
			mat.emission_enabled = true
			mat.emission_texture = tex
			mat.emission_energy_multiplier = 0.45
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_logo[mineral] = mat
	return mat


# Texto corto de una caja para los carteles: "Componentes · 124 kg · 100%".
static func rotulo(caja: Dictionary) -> String:
	var t := Idioma.t("%s · %d kg") % [str(caja.get("nombre", "Caja")), int(caja.get("kg", 0))]
	if str(caja.get("mineral", "")) != "":
		t = Idioma.t("%s · %d u · %d kg") % [str(caja.get("nombre", "Caja")), int(caja.get("unidades", 0)), int(caja.get("kg", 0))]
	var e := int(caja.get("estado", 100))
	if e < 100:
		t += Idioma.t(" · %d%%") % e
	var temp = caja.get("temp", null)
	if temp is Dictionary:
		t += Idioma.t(" · %.1f °C") % float(temp.get("actual", 4.0))
		if bool(temp.get("roto", false)):
			t += " ⚠"
	if bool(caja.get("fuga", false)):
		t += " · ☢ FUGA"
	return t
