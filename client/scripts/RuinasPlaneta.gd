extends Node3D
## UNA RUINA MONTADA (19/10/2026): el silo de extraccion, los restos del carguero o la estacion
## meteorologica de un planeta, tal y como la decide server/ruinas.js de su semilla. El poi trae su
## marco (nx/ny/nz, ex, ez, r0) y el plano: piezas del kit de las ruinas (assets/ruinas/ru_*.glb,
## tools/blender_ruinas_kit.py) con su posicion, giro y escala en el marco local. Las mallas, el
## material y las cajas solidas salen del mismo cargador de kits que los pueblos (PuebloDesierto.gd).
##
## De noche se encienden las balizas de emergencia (parpadean) y las brasas del campamento.
## Las piezas pequeñas solo se dibujan de cerca; las grandes se ven desde el aire.

const PUEBLO := preload("res://scripts/PuebloDesierto.gd")
const LEJOS_GRANDE := 3500.0
const LEJOS_CHICO := 600.0
const CHICAS := ["ru_escombros", "ru_bidones", "ru_cajas", "ru_vigas", "ru_placas", "ru_rocas", "ru_cartel",
	"ru_valla", "ru_baliza", "ru_campamento", "ru_muro"]
# Sin sombra: las planas o hechas de alambre (no se nota y cuesta).
const SIN_SOMBRA := ["ru_placas", "ru_surco", "ru_losa", "ru_valla", "ru_escombros_c", "ru_cartel"]
const PARPADEO := 1.4

var poi_id := ""
var plano: Dictionary = {}
var _luces: Array = []          # [OmniLight3D, parpadea]
var _de_dia := true
var _t := 0.0
var _t_sol := 0.0


## Coloca la ruina en su sitio (el nodo cuelga del marco del planeta, como las ciudades).
func monta(poi: Dictionary) -> void:
	poi_id = str(poi.get("id", ""))
	plano = poi.get("plano", {})
	name = "Ruina_" + poi_id
	var n := Vector3(float(poi.get("nx", 0.0)), float(poi.get("ny", 1.0)), float(poi.get("nz", 0.0))).normalized()
	var ex: Array = poi.get("ex", [1.0, 0.0, 0.0])
	var ez: Array = poi.get("ez", [0.0, 0.0, 1.0])
	transform = Transform3D(Basis(Vector3(float(ex[0]), float(ex[1]), float(ex[2])), n,
		Vector3(float(ez[0]), float(ez[1]), float(ez[2]))), n * float(poi.get("r0", 7000.0)))
	_monta_piezas()
	_monta_colision()
	_monta_luces()


func _es(n: String, lista: Array) -> bool:
	for q in lista:
		if n.begins_with(q):
			return true
	return false


func _monta_piezas() -> void:
	var grupos: Dictionary = {}
	for p in plano.get("piezas", []):
		if p is Dictionary:
			var n := str(p.get("n", ""))
			if not grupos.has(n):
				grupos[n] = []
			grupos[n].append(PUEBLO.transform_pieza(p))
	for n in grupos.keys():
		var m := PUEBLO.malla(n)
		if m == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		var lista: Array = grupos[n]
		mm.instance_count = lista.size()
		for i in range(lista.size()):
			mm.set_instance_transform(i, lista[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = n
		mmi.multimesh = mm
		mmi.visibility_range_end = LEJOS_CHICO if _es(n, CHICAS) else LEJOS_GRANDE
		mmi.visibility_range_end_margin = 60.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if _es(n, SIN_SOMBRA):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi, true)


func _monta_colision() -> void:
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "Estructura"
	for p in plano.get("piezas", []):
		if not (p is Dictionary):
			continue
		for c in PUEBLO.cajas_de(p):
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(maxf(c[1].x, 0.05), maxf(c[1].y, 0.05), maxf(c[1].z, 0.05))
			cs.shape = box
			cs.position = c[0]
			if float(c[2]) != 0.0:
				cs.basis = Basis(Vector3.UP, -float(c[2]))
			cuerpo.add_child(cs)
	add_child(cuerpo)


## Las anclas "luz" del kit (la baliza, las brasas): una OmniLight sin sombra, solo de noche.
func _monta_luces() -> void:
	var anclas: Dictionary = PUEBLO.kit().get("anclas", {})
	for p in plano.get("piezas", []):
		if not (p is Dictionary):
			continue
		var n := str(p.get("n", ""))
		var an: Dictionary = anclas.get(n, {})
		if an.is_empty():
			continue
		var t := PUEBLO.transform_pieza(p)
		for l in an.get("luz", []):
			var luz := OmniLight3D.new()
			luz.position = t * Vector3(float(l[0]), float(l[1]), float(l[2]))
			luz.light_color = Color(float(l[3]), float(l[4]), float(l[5]))
			luz.omni_range = float(l[6])
			luz.omni_attenuation = 1.4
			luz.light_energy = 2.0
			luz.shadow_enabled = false
			luz.distance_fade_enabled = true
			luz.distance_fade_begin = 400.0
			luz.distance_fade_length = 120.0
			luz.visible = false
			add_child(luz)
			_luces.append([luz, n == "ru_baliza"])
		# la punta de un mastil roto no tiene ancla "luz": se le pone una pequeña
		if not an.has("luz"):
			for b in an.get("baliza", []):
				var luz := OmniLight3D.new()
				luz.position = t * Vector3(float(b[0]), float(b[1]), float(b[2]))
				luz.light_color = Color(1.0, 0.12, 0.05)
				luz.omni_range = 7.0
				luz.light_energy = 1.6
				luz.shadow_enabled = false
				luz.distance_fade_enabled = true
				luz.distance_fade_begin = 400.0
				luz.distance_fade_length = 120.0
				luz.visible = false
				add_child(luz)
				_luces.append([luz, true])


func _process(delta: float) -> void:
	if _luces.is_empty():
		set_process(false)
		return
	_t += delta
	_t_sol -= delta
	if _t_sol <= 0.0:
		_t_sol = 2.0
		_mira_el_sol()
	if _de_dia:
		return
	var encendida := fmod(_t, PARPADEO) < PARPADEO * 0.35
	for e in _luces:
		if e[1] and is_instance_valid(e[0]):
			(e[0] as Light3D).visible = encendida


func _mira_el_sol() -> void:
	var sol := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	var de_dia := true
	if sol != null:
		de_dia = global_transform.basis.y.normalized().dot(sol.global_transform.basis.z.normalized()) > 0.08
	_de_dia = de_dia
	for e in _luces:
		if is_instance_valid(e[0]):
			(e[0] as Light3D).visible = not de_dia
