extends SceneTree

# Cambiar de clase de nave cambia el CASCO, no solo la escala:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/cambio_clase.gd
#
# El casco se monta en setup(), antes de que llegue el shipModel real del
# servidor. Un piloto de crucero que perdia esa carrera volaba por fuera la
# Freelancer del explorador y por dentro el crucero; comprar nave en plena
# partida tampoco cambiaba nada. Aqui se pasa scout -> crucero -> scout por
# update_server_state, que es el camino del juego, y se mira el arbol.

const ESCENA := "res://scenes/Ship.tscn"
const MODELOS = preload("res://scripts/ModelosNave.gd")

var fallos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre)
	else:
		print("  MAL  ", nombre, "   ", detalle)
		fallos += 1


func base(extra: Dictionary = {}) -> Dictionary:
	var d := {
		"id": "p1", "name": "Piloto", "entityType": "ship", "isNPC": false,
		"x": 0.0, "y": 0.0, "z": 0.0, "speed": 0.0,
		"shield": 100.0, "armor": 100.0, "hull": 100.0,
		"isInAtmosphere": false, "isLanded": false, "altitude": 0,
	}
	for k in extra:
		d[k] = extra[k]
	return d


func nueva_nave(datos: Dictionary) -> Node3D:
	var nave: Node3D = (load(ESCENA) as PackedScene).instantiate()
	get_root().add_child(nave)
	nave.setup(str(datos.get("id", "p1")), str(datos.get("name", "Piloto")), true, datos)
	return nave


# Cascos colgados del pivote, contados por nombre: si el viejo se quedara
# (queue_free, o ni eso) aqui salen dos.
func cuenta(nave: Node3D, nombre: String) -> int:
	var n := 0
	for c in nave.visual_pivot.get_children():
		if str(c.name).begins_with(nombre):
			n += 1
	return n


func es_scout(nave: Node3D, que: String) -> void:
	comprueba(que + ": es la Freelancer", nave.es_freelancer and nave.nomad_root != null
		and is_instance_valid(nave.nomad_root))
	comprueba(que + ": una sola Freelancer en el arbol", cuenta(nave, "FreelancerMesh") == 1,
		str(cuenta(nave, "FreelancerMesh")))
	comprueba(que + ": sin casco generado", nave.generated_hull == null and cuenta(nave, "GeneratedHull") == 0)
	comprueba(que + ": ojo de cabina de la Freelancer", nave.ojo_cabina == nave.OJO_FREELANCER, str(nave.ojo_cabina))
	comprueba(que + ": camara a su distancia", nave.distancia_camara == nave.DISTANCIA_CAMARA_FREELANCER,
		str(nave.distancia_camara))
	comprueba(que + ": cuatro penachos", nave.penachos.size() == 4, str(nave.penachos.size()))
	comprueba(que + ": escudo a su tamaño", nave.shield_bubble.scale.is_equal_approx(Vector3.ONE * nave.ESCUDO_FREELANCER))
	comprueba(que + ": escala 1", nave.visual_pivot.scale.is_equal_approx(Vector3.ONE), str(nave.visual_pivot.scale))
	comprueba(que + ": tren con su reproductor", nave.tren_animador != null
		and nave.tren_animador == nave.animadores.get(nave.ANIM_TREN_FREELANCER))
	comprueba(que + ": cañones escondidos", not nave.cannon_left.visible)


func es_crucero(nave: Node3D, que: String, escudo0: Vector3, luz0: float) -> void:
	comprueba(que + ": ya no es la Freelancer", not nave.es_freelancer and nave.nomad_root == null)
	comprueba(que + ": ni rastro de ella en el arbol", cuenta(nave, "FreelancerMesh") == 0,
		str(cuenta(nave, "FreelancerMesh")))
	comprueba(que + ": un casco generado", nave.generated_hull != null and cuenta(nave, "GeneratedHull") == 1,
		str(cuenta(nave, "GeneratedHull")))
	comprueba(que + ": ojo de cabina por defecto", nave.ojo_cabina == Vector3.INF, str(nave.ojo_cabina))
	comprueba(que + ": camara por defecto", nave.distancia_camara == 0.0, str(nave.distancia_camara))
	comprueba(que + ": sin penachos de la Freelancer", nave.penachos.is_empty(), str(nave.penachos.size()))
	comprueba(que + ": sin tren ni animadores", nave.tren_animador == null and nave.animadores.is_empty())
	comprueba(que + ": escudo de fabrica", nave.shield_bubble.scale.is_equal_approx(escudo0), str(nave.shield_bubble.scale))
	comprueba(que + ": luz de empuje de fabrica", is_equal_approx(nave.thrust_light.omni_range, luz0),
		"%.2f" % nave.thrust_light.omni_range)
	var esc := MODELOS.escala_de("crucero")
	comprueba(que + ": escala del crucero", nave.visual_pivot.scale.is_equal_approx(Vector3.ONE * esc),
		str(nave.visual_pivot.scale) + " quiero " + str(esc))
	comprueba(que + ": sin rampa", nave.punto_rampa() == Vector3.INF)


var _paso := 0
var _nave: Node3D


func _process(_delta: float) -> bool:
	_paso += 1
	if _paso < 3:
		return false

	# Lo que la escena trae de fabrica, en una nave que nunca monto nada.
	var npc := nueva_nave(base({"id": "n1", "name": "Pirata", "isNPC": true}))
	var escudo0: Vector3 = npc.shield_bubble.scale
	var luz0: float = npc.thrust_light.omni_range

	print("--- Arranca como explorador ---")
	_nave = nueva_nave(base())
	es_scout(_nave, "scout")

	print("")
	print("--- Llega el shipModel real: crucero ---")
	_nave.update_server_state(base({"shipModel": "crucero"}))
	comprueba("ship_model es crucero", _nave.ship_model == "crucero")
	es_crucero(_nave, "crucero", escudo0, luz0)

	print("")
	print("--- Vuelve a explorador ---")
	_nave.update_server_state(base({"shipModel": "scout"}))
	es_scout(_nave, "scout otra vez")

	print("")
	print("--- Cambiar posado no hace desplegar el tren delante de todos ---")
	_nave.update_server_state(base({"shipModel": "crucero", "isLanded": true}))
	_nave.update_server_state(base({"shipModel": "scout", "isLanded": true, "isOnFoot": true}))
	comprueba("posado: tren fuera al momento", _nave.tren_fuera)
	var ap: AnimationPlayer = _nave.tren_animador
	comprueba("posado: el clip ya esta al final", ap != null and not ap.is_playing()
		and ap.current_animation_position >= ap.get_animation(_nave.ANIM_TREN_FREELANCER).length - 0.01)
	comprueba("posado y a pie: rampa abierta", _nave.rampa_abierta)

	print("")
	print("--- El mismo shipModel no rehace nada ---")
	var antes: Node3D = _nave.nomad_root
	_nave.update_server_state(base({"shipModel": "scout", "isLanded": true, "isOnFoot": true}))
	comprueba("sigue el mismo casco", _nave.nomad_root == antes)

	print("")
	print("--- Un NPC no cambia de casco por la clase ---")
	var casco_npc: Node3D = npc.generated_hull
	npc.update_server_state(base({"id": "n1", "name": "Pirata", "isNPC": true, "shipModel": "crucero"}))
	comprueba("el NPC conserva su casco", npc.generated_hull == casco_npc and npc.nomad_root == null)

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
	return true
