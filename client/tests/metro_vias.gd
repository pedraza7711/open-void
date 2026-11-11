extends SceneTree

# EL SUBTE NO DEJA SALIR POR LAS VIAS.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/metro_vias.gd
#
# De pie en el anden de una estacion, bajar a las vias y caminar por el
# tunel hacia la estacion vecina: el "testero" (la pared que cierra la
# boca del tunel) tiene que parar al piloto DENTRO de la estacion. El
# tunel entre estaciones es solo el paseo visual del tren -sin colision
# de verdad-, asi que si alguna vez se cuela mas alla, cae sin nada que
# lo pare hasta el terreno del planeta. Se comprueba tambien la red de
# seguridad (CiudadMetro._red_de_seguridad): si de otro modo acaba fuera
# de una estacion, vuelve de pie al anden mas cercano, salvo yendo
# anclado al tren en un viaje normal.

const HANGAR := preload("res://scripts/HangarCiudad.gd")
const PILOTO := preload("res://scripts/PilotoAPie.gd")

var _hg: Node3D
var _metro: Node3D
var _piloto: CharacterBody3D


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_e.call_deferred()


func _e() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	_hg = Node3D.new()
	_hg.name = "FalsoHangar"
	_hg.set_meta("ciudad_id", "ciudad_prueba")
	# El hangar real vive escalado (HANGAR.ESCALA): las medidas de este
	# archivo son "de modelo" y _a_fisica() las pasa a mundo via
	# _hg.to_global(), que solo escala si _hg de verdad esta escalado.
	_hg.scale = Vector3.ONE * HANGAR.ESCALA
	mundo.add_child(_hg)
	await process_frame

	_metro = load("res://scripts/CiudadMetro.gd").new()
	_hg.add_child(_metro)
	await process_frame
	_metro.monta()
	# Dos fotogramas: uno para que _pendiente se note, otro para que se hornee.
	await process_frame
	await process_frame
	await process_frame

	_piloto = PILOTO.new()
	mundo.add_child(_piloto)
	_piloto.collision_mask = HANGAR.CAPA_HANGAR
	await process_frame

	# La estacion "comercial", x=-257.2, "zona comercial" (sector de mercaderes).
	var x: float = _metro.ESTACIONES["comercial"]["x"]
	var y: float = _metro.Y_ANDEN
	# De pie sobre el foso de las vias (z=0, entre los dos andenes): un rayo
	# desde arriba encuentra el suelo de verdad, en vez de adivinar la cota
	# y aparecer empotrado en la losa.
	var arriba: Vector3 = _hg.global_transform.basis.y.normalized()
	var ss := get_root().world_3d.direct_space_state
	var arriba_ray := _hg.to_global(Vector3(x, y + 3.0, 0.0))
	var abajo_ray := _hg.to_global(Vector3(x, y - 3.0, 0.0))
	var q := PhysicsRayQueryParameters3D.create(arriba_ray, abajo_ray, HANGAR.CAPA_HANGAR)
	var r := ss.intersect_ray(q)
	if r.is_empty():
		print("MAL  no se encontro suelo en el foso de las vias (setup del banco)")
		quit(1)
		return
	var pos: Vector3 = (r["position"] as Vector3) + arriba * 0.15
	var col: StaticBody3D = r["collider"]
	var cs: CollisionShape3D = col.get_child(0)
	var caja: BoxShape3D = cs.shape
	print("suelo del foso encontrado en (modelo) ", _hg.to_local(r["position"]), " collider ", col.name,
		" (padre ", col.get_parent().name, ") centro-modelo ", _hg.to_local(col.global_position),
		" tam-mundo ", caja.size)
	_piloto.aparece(pos, arriba, _hg.to_global(Vector3(x - 20.0, y - 1.0, 0.0)) - pos)
	_piloto.usar_mando = true
	_piloto.mando = Vector2(0.0, 1.0)  # adelante = -x, hacia el tunel

	var x_min := 1e9
	var y_min := 1e9
	var salio_del_mundo := false
	for f in 900:
		await process_frame
		var local: Vector3 = _hg.to_local(_piloto.global_position)
		x_min = minf(x_min, local.x)
		y_min = minf(y_min, local.y)
		if local.y < y - 30.0:
			salio_del_mundo = true
			print("  a los %d fotogramas, y=%.1f (suelo esperado y=%.1f): CAYO POR EL FOSO" % [f, local.y, y])
			break

	print("x minimo alcanzado: %.2f (estacion en %.2f, limite del anden en %.2f)" % [x_min, x, x - 13.0])
	print("y minimo alcanzado: %.2f (suelo de las vias en %.2f)" % [y_min, y - 1.7])
	var fallos := 0
	if salio_del_mundo:
		print("MAL  el testero no para al piloto: se cae del mapa caminando por las vias")
		fallos += 1
	elif x_min < x - 14.0:
		print("MAL  el piloto atraviesa el limite de la estacion (x_min %.2f, limite %.2f)" % [x_min, x - 14.0])
		fallos += 1
	else:
		print("OK   el testero para al piloto dentro de la estacion")

	# --- Red de seguridad: si de alguna otra forma se cuela por debajo de
	# las vias, mas alla de toda estacion, tiene que volver al anden. ---
	_piloto.usar_mando = false
	_piloto.mando = Vector2.ZERO
	_piloto.ancla = null
	_piloto.set_physics_process(false)
	_piloto.global_position = _hg.to_global(Vector3(x - 150.0, y - 40.0, 0.0))
	_piloto.velocity = Vector3.ZERO
	await process_frame
	_metro._piloto = _piloto
	_metro._red_de_seguridad(_hg.to_local(_piloto.global_position))
	await process_frame
	var local2: Vector3 = _hg.to_local(_piloto.global_position)
	var en_anden := absf(local2.x - x) < 13.0 and local2.y > y - 2.0
	print("tras colarse por el tunel en (%.1f, %.1f): reaparece en %s" % [x - 150.0, y - 40.0, local2])
	if en_anden:
		print("OK   la red de seguridad lo devuelve al anden")
	else:
		print("MAL  la red de seguridad no lo rescata")
		fallos += 1

	# --- Pero mientras va anclado al tren, a mitad de tunel, NO lo rescata:
	# eso es un viaje normal, no un escape. ---
	var mitad_tunel: Vector3 = _hg.to_global(Vector3((x + float(_metro.ESTACIONES["hangar"]["x"])) * 0.5, y - 40.0, 0.0))
	_piloto.global_position = mitad_tunel
	_piloto.ancla = _metro._tren
	await process_frame
	_metro._red_de_seguridad(_hg.to_local(_piloto.global_position))
	await process_frame
	var sigue_en_tunel: bool = _hg.to_local(_piloto.global_position).distance_to(_hg.to_local(mitad_tunel)) < 0.1
	if sigue_en_tunel:
		print("OK   anclado al tren, a mitad de tunel, no lo toca")
	else:
		print("MAL  la red de seguridad interrumpe un viaje normal en tren")
		fallos += 1
	_piloto.ancla = null

	quit(1 if fallos > 0 else 0)
