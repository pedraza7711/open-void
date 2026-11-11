extends SceneTree

# LOS SISTEMAS DE A BORDO DENTRO DE LA FREELANCER (fase 3 del punto 21).
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/sistemas_interior.gd
#
# Por el camino real (HangarInterior -> _monta_interior), con la nave lejos
# del origen y la vertical inclinada, como interior_freelancer.gd:
#   - las piezas y los cables (freelancer_sistemas.glb) estan en la copia
#     que se ve, y el cuadro cae donde dice el plano;
#   - la copia fisica tiene una caja por pieza;
#   - con el cuadro roto, junto a su registro se ofrece repararlo con [E];
#   - el escaner [F8] resalta la pieza y la linea rotas y pone sus etiquetas;
#   - una reparacion en marcha se deja si el piloto se aleja.

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)
const PLANO := "E:/naves mmo/naves/sistemas/plano.json"

var _script_nave: GDScript
var _script_main: GDScript
var fallos := 0


func comprueba(nombre: String, cond: bool, detalle := "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		print("  MAL  ", nombre, "   ", detalle)
		fallos += 1


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func nave_falsa() -> Node3D:
	_script_nave = GDScript.new()
	_script_nave.source_code = """
extends Node3D
var ship_model: String = "scout"
var is_landed: bool = true
var taking_off: bool = false
var guardada: bool = false
var arriba_servidor: Vector3 = Vector3.ZERO
"""
	_script_nave.reload()
	var n := Node3D.new()
	n.set_script(_script_nave)
	n.name = "NaveDeMentira"
	n.arriba_servidor = ARRIBA_REAL.normalized()
	return n


func main_falso() -> Node:
	_script_main = GDScript.new()
	_script_main.source_code = """
extends Node
var sistemas_plano: Dictionary = {}
var sistemas_estado: Dictionary = {}
"""
	_script_main.reload()
	var n := Node.new()
	n.set_script(_script_main)
	return n


func _base(arriba: Vector3) -> Basis:
	var eje_y := arriba.normalized()
	var bruto := Vector3.RIGHT if absf(eje_y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var eje_x := (bruto - eje_y * bruto.dot(eje_y)).normalized()
	var eje_z := eje_x.cross(eje_y).normalized()
	return Basis(eje_x, eje_y, eje_z)


# Espera hasta que se cumpla (o se acabe el plazo, en segundos de reloj).
func _hasta(cond: Callable, s: float) -> bool:
	var fin := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < fin:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _espera(n: int) -> void:
	for i in n:
		await process_frame


func _ejecuta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var nave := nave_falsa()
	mundo.add_child(nave)
	await process_frame
	nave.global_transform = Transform3D(_base(ARRIBA_REAL), POS_LEJOS)

	var hangar: Node3D = load("res://scripts/HangarInterior.gd").new()
	hangar.setup("Prueba", nave, null, true)
	mundo.add_child(hangar)
	await _espera(2)
	if not hangar._dentro_de_nave:
		hangar._entra_a_nave(nave)
		await process_frame
	comprueba("entra al interior", hangar._dentro_de_nave and is_instance_valid(hangar._nave_interior))
	if not hangar._dentro_de_nave:
		_fin()
		return
	var interior: Node3D = hangar._nave_interior
	var vista: Node3D = hangar._vista
	var piloto: CharacterBody3D = hangar.fps_pilot
	var sis: Node = hangar._sistemas

	print("--- Las piezas en la nave ---")
	var nodo := vista.find_child("Sistemas", true, false) as Node3D
	comprueba("la vista lleva los sistemas", nodo != null)
	var cuadro := vista.find_child("Pieza_cuadro", true, false) as MeshInstance3D
	var n_piezas := vista.find_children("Pieza_*", "MeshInstance3D", true, false).size()
	var n_lineas := vista.find_children("Linea_*", "MeshInstance3D", true, false).size()
	comprueba("con sus piezas y sus cables", n_piezas >= 20 and n_lineas >= 100, "%d piezas, %d lineas" % [n_piezas, n_lineas])
	# El cuadro: [2,975, 0,525, 2,5] del generador -> interior (y + 17,3, z - 1,37, x).
	if cuadro:
		var c: Vector3 = (vista.global_transform.affine_inverse() * cuadro.global_transform) * cuadro.get_aabb().get_center()
		var esperado := Vector3(0.525 + 17.3, 2.5 - 1.37, 2.975)
		comprueba("el cuadro cae donde dice el plano", c.distance_to(esperado) < 0.35, "%s frente a %s" % [c, esperado])
	comprueba("sin colision horneada en la vista ni en la fisica",
		interior.find_child("Sistemas", true, false).find_children("*", "StaticBody3D", true, false).is_empty())
	comprueba("la copia fisica tiene una caja por pieza", interior.find_children("Caja_Pieza_*", "StaticBody3D", false, false).size() == n_piezas)

	print("--- Reparar el cuadro ---")
	var main := main_falso()
	mundo.add_child(main)
	sis.main = main
	var f := FileAccess.open(PLANO, FileAccess.READ)
	main.sistemas_plano = JSON.parse_string(f.get_as_text())
	var linea_rota := "cuadro.barras~convertidor.ent"
	main.sistemas_estado = {"piezas": {"cuadro": {"op": 0, "rend": 0, "salud": 0.3}}, "lineas": {linea_rota: "cortada"}}
	sis._refresca()
	var frigo := vista.find_child("Pieza_frigorifico", true, false) as MeshInstance3D
	comprueba("sin la camara frigorifica comprada, su compresor no esta", frigo != null and not frigo.visible)
	var caja_frigo := interior.get_node_or_null("Caja_Pieza_frigorifico") as StaticBody3D
	comprueba("  ni se choca con el", caja_frigo != null and caja_frigo.collision_layer == 0)
	main.sistemas_estado["modulos"] = ["frio"]
	sis._refresca()
	comprueba("comprada, aparece", frigo.visible and caja_frigo.collision_layer != 0)
	main.sistemas_estado.erase("modulos")
	sis._refresca()
	comprueba("lejos del registro no se ofrece nada", sis.linea() == "", sis.linea())
	comprueba("pero se avisa de las averias", sis.resumen().contains("2 averías"), sis.resumen())
	# De pie en el registro del cuadro: [2, 0,525, 2,4] -> interior, a ras de suelo.
	var punto := Vector3(0.525 + 17.3, 0.1, 2.0)
	piloto.velocity = Vector3.ZERO
	piloto.global_position = interior.to_global(punto)
	await _hasta(func(): return sis.linea().contains("Reparar"), 3.0)
	comprueba("junto al registro se ofrece repararlo", sis.linea().contains("Reparar Cuadro principal"), sis.linea())
	comprueba("y el aviso de la pantalla lo dice", hangar.prompt_label.text.contains("Reparar"), hangar.prompt_label.text)

	print("--- El escaner ---")
	sis.escaner = true
	sis._pinta_marcas()
	comprueba("resalta la pieza rota", cuadro != null and cuadro.material_overlay != null)
	var idx := -1
	var lineas: Array = main.sistemas_plano["lineas"]
	for i in lineas.size():
		if lineas[i]["id"] == linea_rota:
			idx = i
	var ml := vista.find_child("Linea_%d" % idx, true, false) as MeshInstance3D
	comprueba("y el cable cortado", ml != null and ml.material_overlay != null, "Linea_%d" % idx)
	comprueba("con una etiqueta por averia", sis._marcas.get_child_count() == 2)
	# Con ventana y FOTOS=<dir>: lo que ve el piloto ante el cuadro con el escaner.
	var dir := OS.get_environment("FOTOS")
	if dir != "" and DisplayServer.get_name() != "headless":
		var ojo := interior.to_global(punto + Vector3(-1.6, 1.62, -0.9))
		piloto.setup_orientation(interior.global_transform.basis.y, interior.to_global(punto + Vector3(-1.6, 0.1, -0.9)),
			interior.to_global(Vector3(0.525 + 17.3, 1.3, 2.975)))
		await _espera(30)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(dir.path_join("sistemas_escaner_cuadro.png"))
		print("  FOTO ", dir.path_join("sistemas_escaner_cuadro.png"), " ", ojo)
		sis.escaner = false
		sis._pinta_marcas()
		await _espera(3)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(dir.path_join("sistemas_cuadro_en_el_juego.png"))
		sis.escaner = true
		sis._pinta_marcas()
		piloto.global_position = interior.to_global(punto)
		await _espera(5)
	var sano := vista.find_child("Pieza_hidraulica", true, false) as MeshInstance3D
	comprueba("tambien deja ver las piezas que funcionan", sano != null and sano.material_overlay == sis._mat_ok)

	print("--- Apuntar con el escaner ---")
	# En la bodega, mirando a la pared de estribor (registro E-4, la hidraulica):
	# la pieza esta tras el panel, y el escaner la encuentra igual.
	var bodega := Vector3(-9.6 + 17.3, 0.6, 0.6)
	piloto.velocity = Vector3.ZERO
	piloto.setup_orientation(interior.global_transform.basis.y, interior.to_global(bodega),
		interior.to_global(Vector3(-9.6 + 17.3, 2.4 - 1.37, 3.2)))
	await _hasta(func(): return str(sis._mirada.get("id", "")) == "hidraulica", 3.0)
	comprueba("la pieza mirada a traves del panel", str(sis._mirada.get("id", "")) == "hidraulica", str(sis._mirada.get("id", "")))
	comprueba("  se ilumina", sano.material_overlay == sis._mat_mira)
	comprueba("  y el aviso ofrece su ficha", sis.linea().contains("[E] ficha"), sis.linea())
	comprueba("[E] da la ficha", sis.interactua() and sis.linea().contains("Astilleros") or sis.linea().contains("·"), sis.linea())
	if dir != "" and DisplayServer.get_name() != "headless":
		await _espera(30)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(dir.path_join("sistemas_escaner_bodega.png"))
		print("  FOTO ", dir.path_join("sistemas_escaner_bodega.png"))
	sis._aviso_hasta = 0.0
	piloto.global_position = interior.to_global(punto)
	await _hasta(func(): return str(sis._objetivo.get("id", "")) == "cuadro", 3.0)

	sis.escaner = false
	sis._pinta_marcas()
	comprueba("apagado, no queda nada resaltado", cuadro.material_overlay == null and ml.material_overlay == null and sano.material_overlay == null)

	print("--- Una reparacion en marcha ---")
	comprueba("[E] la pide al servidor", sis.interactua())
	root.get_node("NetworkManager").sistema_reparando.emit({"ok": true, "trabajo": {"nombre": "Cuadro principal", "herramienta": "soldador"}, "segundos": 12})
	await _espera(3)
	comprueba("y se ve en marcha", sis.linea().contains("Reparando Cuadro principal"), sis.linea())
	piloto.global_position = interior.to_global(punto + Vector3(-3.5, 0, -1.5))
	await _hasta(func(): return sis._reparando.is_empty(), 3.0)
	comprueba("si se aleja, se deja", sis._reparando.is_empty() and sis.linea().contains("interrumpida"), sis.linea())
	main.sistemas_estado = {"piezas": {}, "lineas": {}}
	root.get_node("NetworkManager").sistema_reparado.emit({"trabajo": {"nombre": "Cuadro principal"}})
	comprueba("reparada, el aviso lo dice", sis.linea().contains("reparado"), sis.linea())
	comprueba("y ya no quedan averias", sis.resumen() == "")

	print("--- De visita en la nave de un compañero ---")
	sis.contexto_interior(interior, vista, "scout", "player_77")
	comprueba("sin su estado todavia, nada que reparar", sis._rotos().is_empty())
	root.get_node("NetworkManager").sistemas.emit({"nave": "player_77", "estado": {"piezas": {"cuadro": {"op": 1, "rend": 0.4, "salud": 0.5}}, "lineas": {}}})
	piloto.global_position = interior.to_global(punto)
	await _hasta(func(): return sis.linea().contains("Reparar"), 3.0)
	comprueba("con su estado, se ofrece reparar SU cuadro", sis.linea().contains("Reparar Cuadro principal · 50 %"), sis.linea())
	comprueba("y no se mezcla con el de la nave propia", main.sistemas_estado["piezas"].is_empty())
	root.get_node("NetworkManager").sistemas.emit({"nave": "otra", "estado": {"piezas": {}, "lineas": {}}})
	comprueba("el estado de otra nave no le afecta", not sis._rotos().is_empty())

	hangar._sale_de_nave()
	await process_frame
	comprueba("al salir se apaga", not sis._activo)
	_fin()


func _fin() -> void:
	print("\n%s" % ("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos))
	quit(1 if fallos else 0)
