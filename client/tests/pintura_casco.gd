extends SceneTree

# Las LIBREAS de la nave (PinturaNave.gd): cada nave se pinta por su cuenta,
# solo lo que toca, sin estropear el material del .glb, y la que va de serie
# no lleva nada. Tambien el speeder de la bodega, el acento de dentro, la
# vista del interior, el catalogo que llega tarde, la prueba del astillero y
# el cambio de clase ida y vuelta.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/pintura_casco.gd

var fallos := 0

const CAT := {
	"rojo": {"nombre": "Rojo", "precio": 1, "canales": {
		"primario": [0.5, 0.0, 0.0, 0.3, 0.0, 0.6], "secundario": [0.1, 0.1, 0.1, 0.4, 0.0, 0.2],
		"terciario": [0.2, 0.2, 0.2, 0.5, 0.0, 0.0], "oscuro": [0.02, 0.02, 0.02, 0.6, 0.0, 0.0]}},
	"azul": {"nombre": "Azul", "precio": 1, "canales": {
		"primario": [0.0, 0.0, 0.5, 0.3, 0.0, 0.6], "secundario": [0.6, 0.6, 0.6, 0.4, 0.0, 0.2],
		"terciario": [0.2, 0.2, 0.2, 0.5, 0.0, 0.0], "oscuro": [0.02, 0.02, 0.02, 0.6, 0.0, 0.0]}},
	"rayada": {"nombre": "Rayada", "precio": 1, "canales": {
		"primario": [0.0, 0.5, 0.0, 0.3, 0.0, 0.6], "franja": [0.6, 0.6, 0.0, 0.3, 0.0, 0.6]}},
}


func comprueba(n: String, c: bool, d := "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_e.call_deferred()


func _nave(id: String, propia: bool) -> Node3D:
	var n: Node3D = (load("res://scenes/Ship.tscn") as PackedScene).instantiate()
	get_root().add_child(n)
	n.setup(id, "Piloto " + id, propia, {"id": id, "name": id, "entityType": "ship", "isNPC": false,
		"x": 0.0, "y": 0.0, "z": 0.0, "speed": 0.0, "shield": 100.0, "armor": 100.0, "hull": 100.0})
	return n


func _malla(raiz: Node, nombre: String) -> MeshInstance3D:
	return raiz.find_child(nombre, true, false) as MeshInstance3D


# material del .glb -> override de esa superficie (o null)
func _overrides(mi: MeshInstance3D) -> Dictionary:
	var out := {}
	if mi == null or mi.mesh == null:
		return out
	for i in mi.mesh.get_surface_count():
		var base := mi.mesh.surface_get_material(i)
		var o := mi.get_surface_override_material(i)
		if base and o:
			out[base.resource_name] = o
	return out


func _cuantos(raiz: Node) -> int:
	var n := 0
	for m in raiz.find_children("*", "MeshInstance3D", true, false):
		n += _overrides(m as MeshInstance3D).size()
	return n


func _e() -> void:
	var red = get_root().get_node("NetworkManager")
	PinturaNave.catalogo = {}
	var mia := _nave("p1", true)
	var ajena := _nave("p2", false)
	var otra := _nave("p3", false)
	await process_frame
	await process_frame
	comprueba("las tres montan la Freelancer", mia.es_freelancer and ajena.es_freelancer and otra.es_freelancer)
	var cambios := [0]
	ajena.pintura_cambio.connect(func(): cambios[0] += 1)

	# La ajena trae "rojo" antes que el catalogo: se queda de serie, pendiente.
	ajena._pintura_servidor = "rojo"
	ajena._aplica_pintura()
	comprueba("sin catalogo todavia: de serie, sin overrides", _cuantos(ajena.nomad_root) == 0)
	PinturaNave.catalogo = CAT.duplicate(true)
	red.pinturas_catalogo.emit()
	var ext := _malla(ajena.nomad_root, "Freelancer_Exterior")
	var o := _overrides(ext)
	comprueba("al llegar el catalogo se pinta sola", o.has("FL_Naranja") and o.has("FL_Blanco") and o.has("FL_Gris")
		and o.has("FL_Oscuro"), str(o.keys()))
	comprueba("  y avisa (pintura_cambio)", cambios[0] >= 1)
	var luces_motor := []
	for k in o:
		if str(k).begins_with("FL_Luz") or str(k).begins_with("FL_Motor") or k in ["FL_Metal", "FL_Amarillo", "FL_Rejilla"]:
			luces_motor.append(k)
	comprueba("luces, motor, metal, avisos y rejilla siguen de serie", luces_motor.is_empty(), str(luces_motor))
	comprueba("los cristales no se tocan", _cuantos(_malla(ajena.nomad_root, "Freelancer_Cristales")) == 0)
	var base: BaseMaterial3D = null
	for i in ext.mesh.get_surface_count():
		if ext.mesh.surface_get_material(i).resource_name == "FL_Naranja":
			base = ext.mesh.surface_get_material(i) as BaseMaterial3D
	var pint := o["FL_Naranja"] as BaseMaterial3D
	comprueba("el color es el de la librea (lineal -> sRGB)",
		pint.albedo_color.is_equal_approx(Color(0.5, 0.0, 0.0).linear_to_srgb()), str(pint.albedo_color))
	comprueba("  conserva las dos caras del .glb", base != null and pint.cull_mode == base.cull_mode, str(pint.cull_mode))
	comprueba("  y lleva barniz", pint.clearcoat_enabled and is_equal_approx(pint.clearcoat, 0.6))
	comprueba("el material de serie no cambia", base.albedo_color != pint.albedo_color)
	comprueba("rampa, compuertas y camisas tambien", not _overrides(_malla(ajena.nomad_root, "Freelancer_Rampa")).is_empty()
		and not _overrides(_malla(ajena.nomad_root, "Tren_Compuerta_Delantero_D")).is_empty()
		and not _overrides(_malla(ajena.nomad_root, "Piston_Camisa_1")).is_empty())
	comprueba("las patas del tren no", _overrides(_malla(ajena.nomad_root, "Tren_Pata_Delantero")).is_empty())
	var dentro := _overrides(_malla(ajena.nomad_root, "Freelancer_Interior"))
	var solo_acento := dentro.size() >= 1
	for k in dentro:
		if not k in ["FL_Naranja", "FL_Int_Naranja"]:
			solo_acento = false
	comprueba("por dentro, solo el acento naranja", solo_acento, str(dentro.keys()))
	comprueba("el speeder de la bodega lleva la librea",
		_overrides(_malla(ajena.speeder_bodega, "Speeder_Cuerpo")).has("FL_Naranja"))
	comprueba("  su parabrisas no", _cuantos(_malla(ajena.speeder_bodega, "Speeder_Parabrisas")) == 0)

	comprueba("la otra, de serie, no lleva ni un override", _cuantos(otra.nomad_root) == 0, str(_cuantos(otra.nomad_root)))
	var int_otra := _malla(otra.nomad_root, "Freelancer_Interior")
	comprueba("  y su interior (malla compartida) sigue naranja de serie", _overrides(int_otra).is_empty())

	mia._pintura_servidor = "rojo"
	mia._aplica_pintura()
	otra._pintura_servidor = "azul"
	otra._aplica_pintura()
	comprueba("la misma librea comparte material",
		_overrides(_malla(mia.nomad_root, "Freelancer_Exterior"))["FL_Naranja"] == pint)
	comprueba("  y otra librea no", _overrides(_malla(otra.nomad_root, "Freelancer_Exterior"))["FL_Naranja"] != pint)

	# Probar en el astillero: solo en este cliente, y al dejarlo vuelve.
	mia.prueba_pintura("azul")
	var c_prueba := (_overrides(_malla(mia.nomad_root, "Freelancer_Exterior"))["FL_Naranja"] as BaseMaterial3D).albedo_color
	mia.prueba_pintura("")
	var c_vuelta := (_overrides(_malla(mia.nomad_root, "Freelancer_Exterior"))["FL_Naranja"] as BaseMaterial3D).albedo_color
	comprueba("probar otra y dejar de probar", c_prueba.b > 0.5 and c_vuelta.r > 0.5, "%s -> %s" % [c_prueba, c_vuelta])

	# La vista del interior (lo que se ve por la cupula desde dentro).
	var ni = load("res://scripts/NaveInterior.gd").new()
	get_root().add_child(ni)
	var vista: Node3D = ni.crea_vista("scout", PinturaNave.librea("rojo"))
	comprueba("la vista del interior lleva la librea del dueño", vista != null
		and _overrides(_malla(vista.get_node("Malla"), "Freelancer_Exterior")).has("FL_Naranja"))
	var vista_serie: Node3D = ni.crea_vista("scout")
	comprueba("  y sin librea, de serie", vista_serie != null and _cuantos(vista_serie) == 0)

	# Quitar la librea: ni un override.
	ajena._pintura_servidor = ""
	ajena._aplica_pintura()
	comprueba("quitar la librea deja la nave de serie", _cuantos(ajena.nomad_root) == 0, str(_cuantos(ajena.nomad_root)))

	# Otra clase y vuelta: el casco nuevo sale con su librea.
	mia.cambia_clase("crucero")
	await process_frame
	mia.cambia_clase("scout")
	await process_frame
	comprueba("cambiar de clase ida y vuelta conserva la librea", mia.es_freelancer
		and _overrides(_malla(mia.nomad_root, "Freelancer_Exterior")).has("FL_Naranja"))

	# El trafico ambiental: mallas sueltas con el nombre de la plantilla.
	var tr := Node3D.new()
	get_root().add_child(tr)
	var suelta := MeshInstance3D.new()
	suelta.name = "Freelancer_Exterior"
	suelta.mesh = ext.mesh
	tr.add_child(suelta)
	PinturaNave.pinta(tr, PinturaNave.librea(PinturaNave.TRAFICO.keys()[0]))
	comprueba("una nave del trafico con librea de compañia", _overrides(suelta).has("FL_Naranja"))

	# La franja del ala (17/10/2026): sin canal propio, la del primario.
	var o_rojo := _overrides(_malla(mia.nomad_root, "Freelancer_Exterior"))
	comprueba("la franja sin canal lleva el primario", o_rojo.has("FL_Franja")
		and (o_rojo["FL_Franja"] as BaseMaterial3D).albedo_color.is_equal_approx(Color(0.5, 0.0, 0.0).linear_to_srgb()))
	mia._pintura_servidor = "rayada"
	mia._aplica_pintura()
	var o_ray := _overrides(_malla(mia.nomad_root, "Freelancer_Exterior"))
	comprueba("  y con canal, el suyo", o_ray.has("FL_Franja")
		and (o_ray["FL_Franja"] as BaseMaterial3D).albedo_color.is_equal_approx(Color(0.6, 0.6, 0.0).linear_to_srgb())
		and (o_ray["FL_Naranja"] as BaseMaterial3D).albedo_color.g > 0.5)

	# La matricula del costado: la manda el servidor, una por nave.
	mia.matricula = "CL-0042"
	PinturaNave.pon_matricula(mia.nomad_root, mia.matricula)
	otra.matricula = "CL-7777"
	PinturaNave.pon_matricula(otra.nomad_root, otra.matricula)
	var md := _malla(mia.nomad_root, "Matricula_D")
	var mi_ := _malla(mia.nomad_root, "Matricula_I")
	var od := _malla(otra.nomad_root, "Matricula_D")
	comprueba("matricula en los dos costados", md != null and mi_ != null and md.mesh is TextMesh
		and (md.mesh as TextMesh).text == "CL-0042")
	comprueba("  cada nave la suya", od != null and (od.mesh as TextMesh).text == "CL-7777")
	comprueba("  donde iba el 003", md != null and absf(md.position.x - 12.63) < 0.05 and absf(mi_.position.x + 12.63) < 0.05
		and absf(md.position.y - 5.4) < 0.05, str(md.position if md else null))
	comprueba("  sin sombra", md != null and md.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var c_mat := (md.material_override as BaseMaterial3D).albedo_color if md and md.material_override is BaseMaterial3D else Color()
	var c_otra := (od.material_override as BaseMaterial3D).albedo_color if od and od.material_override is BaseMaterial3D else Color()
	# "rayada" no dice secundario: el primer claro es su franja amarilla.
	comprueba("  del color claro de su librea", c_mat.is_equal_approx(Color(0.6, 0.6, 0.0).linear_to_srgb())
		and c_otra.is_equal_approx(Color(0.6, 0.6, 0.6).linear_to_srgb()), "%s / %s" % [c_mat, c_otra])
	# En una librea de secundario oscuro no se leeria: toma la franja clara.
	PinturaNave.catalogo["noche"] = {"nombre": "Noche", "precio": 1, "canales": {
		"primario": [0.02, 0.02, 0.02, 0.3, 0.0, 0.6], "secundario": [0.03, 0.03, 0.03, 0.4, 0.0, 0.2],
		"franja": [0.6, 0.6, 0.6, 0.3, 0.0, 0.6]}}
	otra._pintura_servidor = "noche"
	otra._aplica_pintura()
	var c_noche := (od.material_override as BaseMaterial3D).albedo_color
	comprueba("  con secundario oscuro, el color claro de la franja", c_noche.is_equal_approx(Color(0.6, 0.6, 0.6).linear_to_srgb()), str(c_noche))
	mia.cambia_clase("crucero")
	await process_frame
	mia.cambia_clase("scout")
	await process_frame
	var md2 := _malla(mia.nomad_root, "Matricula_D")
	comprueba("  y vuelve tras cambiar de clase", md2 != null and (md2.mesh as TextMesh).text == "CL-0042")
	PinturaNave.pon_matricula(otra.nomad_root, "")
	comprueba("  sin matricula, ni rotulo", _malla(otra.nomad_root, "Matricula_D") == null)
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)
