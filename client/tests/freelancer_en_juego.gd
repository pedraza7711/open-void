extends SceneTree

# La Freelancer MAX, ya montada en la nave DEL JUEGO:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/freelancer_en_juego.gd
#
# Sustituye a nomad_en_juego.gd (25/9/2026): el explorador ya no vuela el
# NOMAD. Comprueba que Ship.tscn monte la Freelancer girada y a la altura
# justa, que cada animacion tenga su propio reproductor, que el tren y la
# rampa obedezcan al estado del servidor, y que un NPC o un asteroide
# -misma escena- no acaben con una nave dentro.

const ESCENA := "res://scenes/Ship.tscn"

var fallos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre)
	else:
		print("  MAL  ", nombre, "   ", detalle)
		fallos += 1


func nueva_nave(datos: Dictionary) -> Node3D:
	var nave: Node3D = (load(ESCENA) as PackedScene).instantiate()
	get_root().add_child(nave)
	nave.setup(str(datos.get("id", "p1")), str(datos.get("name", "Piloto")),
		true, datos)
	return nave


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


# Punto mas bajo de las patas del tren, en coordenadas de la nave.
func _pie_del_tren(nave: Node3D) -> float:
	var y := INF
	for m in nave.nomad_root.find_children("Tren_Pata*", "MeshInstance3D", true, false):
		var b: AABB = m.global_transform * m.get_aabb()
		y = minf(y, nave.to_local(b.position).y)
	return y


var _nave: Node3D
var _paso := 0
var _t := 0.0


func _process(delta: float) -> bool:
	_t += delta
	match _paso:
		0:
			print("--- Nave del jugador ---")
			_nave = nueva_nave(base())
			comprueba("monta la Freelancer", _nave.es_freelancer and _nave.nomad_root != null)
			if _nave.nomad_root == null:
				_fin()
				return true
			comprueba("no queda ademas el casco generado", _nave.generated_hull == null)
			comprueba("sin las cajas de colision del .glb (taparian la rampa)",
				_nave.nomad_root.find_children("*", "StaticBody3D", true, false).all(
					func(c): return str(c.name).begins_with("Colision_")),
				str(_nave.nomad_root.find_children("*", "StaticBody3D", true, false).map(func(c): return c.name)))
			var morro: Vector3 = _nave.nomad_root.get_node("Freelancer_Exterior").global_transform * Vector3(0, 3, -19)
			comprueba("el morro mira a +Z, como vuela el juego", _nave.to_local(morro).z > 15.0,
				str(_nave.to_local(morro)))
			comprueba("cuatro penachos", _nave.penachos.size() == 4)

			print("")
			print("--- Un reproductor por animacion ---")
			for n in ["Tren_Desplegar", "Rampa_Abrir", "Taquilla_Capitan_Abrir", "Taquilla_Copiloto_Abrir",
					"Cajon_Capitan_Abrir", "Cajon_Copiloto_Abrir"]:
				comprueba("tiene " + n, _nave.animadores.has(n))
			comprueba("el tren usa el suyo", _nave.tren_animador == _nave.animadores.get("Tren_Desplegar"))

			print("")
			print("--- El tren obedece al estado ---")
			comprueba("en el vacio vuela recogido", not _nave.tren_fuera)
			var recogido := _pie_del_tren(_nave)
			_nave.update_server_state(base({"isInAtmosphere": true, "altitude": 3000}))
			comprueba("alto en la atmosfera sigue recogido", not _nave.tren_fuera)
			_nave.update_server_state(base({"isInAtmosphere": true, "altitude": 200}))
			comprueba("cerca del suelo lo saca", _nave.tren_fuera)
			comprueba("recogido, el tren no asoma bajo la nave", recogido > -2.0, "%.2f" % recogido)
			_paso = 1
			_t = 0.0
		1:
			if _t > 2.4:
				var fuera := _pie_del_tren(_nave)
				# Posada, el origen de la nave queda a LANDING_CLEARANCE (3) del suelo.
				comprueba("desplegado, el tren apoya 3 u bajo el origen", absf(fuera + 3.0) < 0.15,
					"%.2f" % fuera)
				print("")
				print("--- La rampa ---")
				_nave.update_server_state(base({"isLanded": true}))
				comprueba("posada y a los mandos, cerrada", not _nave.rampa_abierta)
				_nave.update_server_state(base({"isLanded": true, "isOnFoot": true}))
				comprueba("posada y a pie, se abre", _nave.rampa_abierta)
				_paso = 2
				_t = 0.0
		2:
			if _t > 3.2:
				var rampa: Node3D = _nave.nomad_root.get_node("Freelancer_Rampa")
				var b: AABB = rampa.global_transform * rampa.get_aabb()
				comprueba("abierta, la rampa llega al suelo", absf(_nave.to_local(b.position).y + 3.0) < 0.2,
					"%.2f" % _nave.to_local(b.position).y)
				_nave.update_server_state(base({"isLanded": true, "isOnFoot": false}))
				comprueba("al volver a los mandos, se cierra", not _nave.rampa_abierta)

				print("")
				print("--- Lo que NO debe llevar casco ---")
				var npc := nueva_nave(base({"id": "n1", "name": "Pirata", "isNPC": true}))
				comprueba("un NPC no vuela la Freelancer", npc.nomad_root == null)
				comprueba("el NPC conserva su casco generado", npc.generated_hull != null)
				var roca := nueva_nave(base({"id": "a1", "entityType": "asteroid"}))
				comprueba("un asteroide no la monta", roca.nomad_root == null)
				_fin()
	return false


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
