extends SceneTree

# DECORAR EL INTERIOR DE LA NAVE, EN EL CLIENTE
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/deco_nave.gd
#
# Sin --headless y con FOTO=ruta.png, ademas saca una foto del interior
# decorado desde la camara que ve el jugador.
#
# Entra al crucero por el camino real (HangarInterior -> _monta_interior) y
# comprueba DecoNave.gd sin servidor -las respuestas se simulan emitiendo las
# señales de NetworkManager-:
#   - lo que manda el servidor aparece colgado de la copia QUE SE VE, en su
#     sitio: la posicion real de la nave, no la copia fisica cerca del origen;
#   - apuntar al suelo, a una pared y al techo da un origen valido para una
#     pieza de suelo, de pared y de techo, con el frente hacia la sala;
#   - apuntar al suelo con una pieza de pared (o al reves) no vale;
#   - una pieza puesta se puede señalar con la mirada (no tiene colision).

const TERRENO = preload("res://scripts/PlanetTerrain.gd")

const CENTRO := Vector3(21000.0, -3000.0, 9000.0)
const DIR := Vector3(-0.2756, 0.4933, 0.8251)

var fallos := 0
var _script_nave: GDScript
var _script_planeta: GDScript


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _falsos() -> Array:
	_script_planeta = GDScript.new()
	_script_planeta.source_code = """
extends Node3D
var entity_type: String = "planet"
var planet_radius: float = 7000.0
var terrain_seed: float = 3.7
var sea_level: float = 0.30
"""
	_script_planeta.reload()
	_script_nave = GDScript.new()
	_script_nave.source_code = """
extends Node3D
var ship_model: String = "crucero"
var player_id: String = "yo"
var is_landed: bool = true
var taking_off: bool = false
var guardada: bool = false
var planeta: Node3D = null
func _busca_planeta() -> Node3D:
	return planeta
"""
	_script_nave.reload()
	var p := Node3D.new()
	p.set_script(_script_planeta)
	var n := Node3D.new()
	n.set_script(_script_nave)
	n.planeta = p
	return [p, n]


func _carga_catalogo() -> void:
	var red := get_root().get_node("NetworkManager")
	var f := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../server/catalogo_decoracion.json"), FileAccess.READ)
	var datos = JSON.parse_string(f.get_as_text())
	red.deco_catalogo.clear()
	red.deco_lista = []
	for e in datos["objetos"]:
		red.deco_catalogo[str(e["id"])] = e
		red.deco_lista.append(e)
	red.deco_todo = true


# Pone al piloto en `desde` (local del interior) mirando a `hacia`.
func _mira(hangar: Node, desde: Vector3, hacia: Vector3) -> void:
	var inte: Node3D = hangar._nave_interior
	var arriba: Vector3 = inte.global_transform.basis.y
	var ojo := 1.6
	hangar.fps_pilot.setup_orientation(arriba, inte.to_global(desde - Vector3(0, ojo, 0)), inte.to_global(hacia - Vector3(0, ojo, 0)))
	# setup_orientation mira en horizontal: la inclinacion va en el pivote.
	var d := hacia - desde
	var cabeceo := atan2(d.y, Vector2(d.x, d.z).length())
	hangar.fps_pilot.pitch = cabeceo
	hangar.fps_pilot._update_rotations()
	hangar.fps_pilot.velocity = Vector3.ZERO


func _ejecuta() -> void:
	_carga_catalogo()
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var par := _falsos()
	var planeta: Node3D = par[0]
	var nave: Node3D = par[1]
	mundo.add_child(planeta)
	planeta.global_position = CENTRO
	mundo.add_child(nave)
	await process_frame
	var d := DIR.normalized()
	var suelo := TERRENO.surface_radius(d, 7000.0, 3.7, 0.30)
	var x := Vector3.UP.cross(d).normalized()
	nave.global_transform = Transform3D(Basis(x, d, x.cross(d)), CENTRO + d * (suelo + 1.2))

	var hangar: Node3D = load("res://scripts/HangarInterior.gd").new()
	hangar.setup("Planeta", nave, null, true)
	mundo.add_child(hangar)
	await process_frame
	await process_frame
	var deco: Node = hangar._deco_nave
	comprueba("al entrar se monta la decoracion de la nave", deco != null and is_instance_valid(deco))
	if deco == null:
		_fin()
		return
	comprueba("en la propia nave se puede decorar", bool(deco.editable))
	comprueba("pide lo suyo al servidor con el id de la nave", str(deco.ship_id) == "yo", str(deco.ship_id))

	print("--- Lo que manda el servidor se ve en su sitio ---")
	var red := get_root().get_node("NetworkManager")
	var puestas := [
		{"id": "n1", "tipo": "nv_baul_viaje", "x": 12.2, "y": 0.08, "z": -2.3, "giro": 0.0},
		{"id": "n2", "tipo": "nv_bitacora", "x": 12.2, "y": 0.08 + 0.42, "z": -2.3, "giro": 0.3},
		{"id": "n3", "tipo": "nv_droide_astromecanico", "x": 14.6, "y": 0.08, "z": 2.2, "giro": PI * 0.75},
		{"id": "n4", "tipo": "nv_lampara_colgante", "x": 13.0, "y": 3.0 - 0.804, "z": 0.0, "giro": 0.0},
		{"id": "n5", "tipo": "nv_mapa_estelar", "x": 13.0, "y": 0.08, "z": 0.0, "giro": 0.0},
		{"id": "n6", "tipo": "nv_bonsai", "x": 11.0, "y": 0.08, "z": 2.4, "giro": 0.0},
		{"id": "n7", "tipo": "nv_cajas_apiladas", "x": 15.2, "y": 0.08, "z": -2.4, "giro": 0.4},
		{"id": "n8", "tipo": "nv_poster_carreras", "x": 13.6, "y": 1.2, "z": -2.99, "giro": PI},
	]
	red.deco_nave_lista.emit("yo", puestas)
	red.deco_nave_lista.emit("otra_nave", [{"id": "z1", "tipo": "nv_dados", "x": 5, "y": 0.08, "z": 0, "giro": 0}])
	await process_frame
	var raiz: Node3D = deco._raiz
	comprueba("las 8 piezas colgadas (y nada de otra nave)", deco._objetos.size() == 8, str(deco._objetos.size()))
	var vista: Node3D = hangar._vista
	comprueba("colgadas de la copia que SE VE", vista != null and raiz.get_parent() == vista)
	if vista != null:
		var n1: Node3D = deco._objetos["n1"]["nodo"]
		var esperado := vista.global_transform * Vector3(12.2, 0.08, -2.3)
		comprueba("el baul queda en la nave real, no cerca del origen", n1.global_position.distance_to(esperado) < 0.01 and n1.global_position.length() > 10000.0,
			"a %.0f m del origen" % n1.global_position.length())

	red.deco_nave_cambio.emit("yo", "remove", {"id": "n6"})
	red.deco_nave_cambio.emit("yo", "move", {"id": "n5", "tipo": "nv_mapa_estelar", "x": 13.4, "y": 0.08, "z": 0.3, "giro": 1.0})
	await process_frame
	comprueba("un cambio publico: quitar", not deco._objetos.has("n6"))
	comprueba("un cambio publico: mover", absf(float(deco._objetos["n5"]["datos"]["x"]) - 13.4) < 1e-6)

	print("--- Apuntar ---")
	await physics_frame
	await physics_frame
	# Suelo de la sala comun.
	_mira(hangar, Vector3(11.0, 1.7, 0.8), Vector3(11.8, 0.08, 1.3))
	await physics_frame
	var ap: Dictionary = deco.apunta()
	comprueba("mirando al suelo: da en el suelo", not ap.is_empty() and absf(float((ap["punto"] as Vector3).y) - 0.08) < 0.03 and (ap["normal"] as Vector3).y > 0.9,
		str(ap))
	var pr: Dictionary = deco.propuesta("nv_caja_herramientas", ap)
	var v: Dictionary = deco.valida("nv_caja_herramientas", pr.get("pos", Vector3.ZERO), float(pr.get("giro", 0.0)), "") if pr.get("ok", false) else {}
	comprueba("una caja de herramientas cabe ahi", bool(pr.get("ok", false)) and bool(v.get("ok", false)), str(pr) + " " + str(v))
	pr = deco.propuesta("nv_extintor", ap)
	comprueba("un extintor (de pared) en el suelo: no", not bool(pr.get("ok", false)), str(pr.get("motivo", "")))

	# Pared lateral de la sala (z = +3).
	_mira(hangar, Vector3(11.0, 1.6, 1.0), Vector3(11.0, 1.5, 3.0))
	await physics_frame
	ap = deco.apunta()
	comprueba("mirando a la pared: normal horizontal hacia la sala", not ap.is_empty() and absf((ap["normal"] as Vector3).y) < 0.3 and (ap["normal"] as Vector3).z < -0.7,
		str(ap))
	pr = deco.propuesta("nv_extintor", ap)
	var frente := Basis(Vector3.UP, float(pr.get("giro", 0.0))) * Vector3(0, 0, -1)
	comprueba("el extintor se cuelga de cara a la sala", bool(pr.get("ok", false)) and frente.z < -0.95, "frente=%s" % frente)
	v = deco.valida("nv_extintor", pr.get("pos", Vector3.ZERO), float(pr.get("giro", 0.0)), "") if pr.get("ok", false) else {}
	comprueba("...y cabe", bool(v.get("ok", false)), str(v))

	# Techo.
	_mira(hangar, Vector3(11.0, 1.6, -0.5), Vector3(11.6, 3.0, -0.8))
	await physics_frame
	ap = deco.apunta()
	comprueba("mirando al techo: normal hacia abajo", not ap.is_empty() and (ap["normal"] as Vector3).y < -0.9, str(ap))
	pr = deco.propuesta("nv_carillon", ap)
	v = deco.valida("nv_carillon", pr.get("pos", Vector3.ZERO), float(pr.get("giro", 0.0)), "") if pr.get("ok", false) else {}
	comprueba("un carillon cuelga del techo", bool(pr.get("ok", false)) and bool(v.get("ok", false)), str(pr) + " " + str(v))

	# Apuntar a una pieza puesta (el baul, sin colision): se señala.
	_mira(hangar, Vector3(12.2, 1.7, -0.6), Vector3(12.2, 0.3, -2.3))
	await physics_frame
	ap = deco.apunta()
	comprueba("mirando al baul se señala el baul (o lo que tiene encima)", str(ap.get("id", "")) in ["n1", "n2"], str(ap.get("id", "")))
	deco.estado = "editar"
	deco._panel.visible = false
	# process_frame se emite ANTES de los _process del fotograma: hacen falta dos.
	await process_frame
	await process_frame
	comprueba("en modo editar queda seleccionado", deco.seleccionado_id in ["n1", "n2"], "%s | ahora apunta a %s" % [deco.seleccionado_id, str(deco.apunta())])
	deco.sale()

	print("--- De visita no se decora ---")
	var foto := OS.get_environment("FOTO")
	if foto != "" and DisplayServer.get_name() != "headless":
		# Escaparate: cada pieza se pone APUNTANDO, como lo haria el jugador.
		var escaparate := [
			["nv_droide_astromecanico", Vector3(12.0, 1.7, 0.0), Vector3(14.2, 0.08, 1.9), 2.4],
			["nv_cajas_apiladas", Vector3(12.0, 1.7, 0.0), Vector3(15.3, 0.08, -2.2), 0.3],
			["nv_barril_combustible", Vector3(12.0, 1.7, 0.0), Vector3(15.1, 0.08, -1.4), 0.0],
			["nv_tanque_curacion", Vector3(12.0, 1.7, 0.0), Vector3(15.3, 0.08, 1.2), 0.0],
			["nv_busto_armadura", Vector3(12.0, 1.7, 0.0), Vector3(13.2, 0.08, 2.3), 2.6],
			["nv_holotablero", Vector3(12.0, 1.7, 0.0), Vector3(13.4, 0.08, -0.2), 0.0],
			["nv_planta_bulbo", Vector3(12.0, 1.7, 0.0), Vector3(12.4, 0.08, 1.8), 0.0],
			["nv_baul_viaje", Vector3(13.0, 1.7, 0.0), Vector3(14.4, 0.08, -1.9), 0.2],
			["nv_casco_cazador", Vector3(13.0, 1.7, 0.0), Vector3(14.4, 0.50, -1.9), 0.5],
			["nv_lampara_colgante", Vector3(12.0, 1.6, 0.0), Vector3(13.4, 3.0, 0.0), 0.0],
			["nv_carillon", Vector3(12.0, 1.6, 0.0), Vector3(14.8, 3.0, 1.4), 0.0],
			["nv_bandera_faccion", Vector3(11.2, 1.6, 0.0), Vector3(11.2, 1.3, 3.0), 0.0],
			["nv_extintor", Vector3(15.0, 1.3, 0.0), Vector3(15.6, 1.0, 3.0), 0.0],
		]
		red.deco_nave_lista.emit("yo", [])
		var n := 100
		for e in escaparate:
			_mira(hangar, e[1], e[2])
			await physics_frame
			var ap2: Dictionary = deco.apunta()
			deco.giro = float(e[3])
			var pr2: Dictionary = deco.propuesta(str(e[0]), ap2)
			if bool(pr2.get("ok", false)) and bool(deco.valida(str(e[0]), pr2["pos"], pr2["giro"], "").get("ok", false)):
				n += 1
				var pos: Vector3 = pr2["pos"]
				red.deco_nave_cambio.emit("yo", "place", {"id": "e%d" % n, "tipo": e[0], "x": pos.x, "y": pos.y, "z": pos.z, "giro": pr2["giro"]})
			else:
				print("  (escaparate) no cabe ", e[0], " ", pr2.get("motivo", ""), " ", ap2.get("id", ""))
		_mira(hangar, Vector3(10.5, 1.7, -0.3), Vector3(15.0, 1.1, 0.4))
		for _i in range(30):
			await process_frame
		await RenderingServer.frame_post_draw
		var img := get_root().get_texture().get_image()
		img.save_png(foto)
		print("foto: ", foto)
	hangar._sale_de_nave()
	await process_frame
	comprueba("al salir se va la decoracion", not is_instance_valid(deco))
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)
