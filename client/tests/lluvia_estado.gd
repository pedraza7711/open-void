extends SceneTree

# Cuando llueve y cuando no:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/lluvia_estado.gd
#
# La lluvia no se transmite: se DERIVA del estado que la nave ya tiene y
# de la semilla de cada ciudad. Eso es lo que hace que dos jugadores en
# la misma ciudad vean lo mismo sin un mensaje nuevo, y tambien lo que
# hace que se pueda romper en silencio, porque no hay nada que falle: la
# lluvia simplemente dejaria de caer, o caeria en el vacio.

const ESCENA := "res://scenes/Ship.tscn"

var fallos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre)
	else:
		print("  MAL  ", nombre, "   ", detalle)
		fallos += 1


func _process(_delta: float) -> bool:
	var nave: Node3D = (load(ESCENA) as PackedScene).instantiate()
	get_root().add_child(nave)
	nave.setup("p1", "Piloto", true, {"entityType": "ship", "isNPC": false})

	print("--- Se crea con la nave del jugador ---")
	comprueba("hay lluvia montada", nave.lluvia != null)
	if nave.lluvia == null:
		print(fallos, " COMPROBACIONES FALLIDAS")
		quit(1)
		return true

	print("")
	print("--- No llueve en el vacio ---")
	nave.is_in_atmosphere = false
	nave.altitude = 0
	nave.actualiza_lluvia()
	comprueba("fuera de la atmosfera esta despejado", nave.lluvia._objetivo == 0.0,
		str(nave.lluvia._objetivo))

	# Sin NetworkManager con ciudades no hay sobre que llover: aunque se
	# este dentro de la atmosfera y a ras de suelo, tiene que dar cero.
	nave.is_in_atmosphere = true
	nave.altitude = 0
	nave.actualiza_lluvia()
	comprueba("sin ciudad debajo tampoco llueve", nave.lluvia._objetivo == 0.0,
		str(nave.lluvia._objetivo))

	print("")
	print("--- Sobre una ciudad lluviosa SI llueve ---")
	# El caso positivo, que es el que faltaba. La primera version de este
	# banco solo probaba que sin ciudades no llovia... y pasaba porque no
	# llovia NUNCA: se pedian las ciudades con el id del jugador a una
	# funcion que espera el id de un planeta.
	var red: Node = get_root().get_node_or_null("NetworkManager")
	comprueba("hay NetworkManager", red != null)
	if red:
		# Una ciudad lluviosa de verdad: la semilla es la que reparte el
		# servidor para Astillero Gamma de Jita Prime I.
		red.planet_cities = {"planeta_banco": {"cities": [{
			"id": "ciudad_banco", "name": "Astillero Banco", "seed": 89.781,
			"nx": 1.0, "ny": 0.0, "nz": 0.0,
			"cityRadius": 900.0, "deckRadius": 7120.0,
		}]}}
		nave.arriba_servidor = Vector3(1, 0, 0)
		nave.town_city_id = "ciudad_banco"
		nave.is_in_atmosphere = true
		nave.altitude = 120
		nave.actualiza_lluvia()
		comprueba("en el centro de la ciudad llueve a mares",
			nave.lluvia._objetivo > 0.9, str(nave.lluvia._objetivo))

		# Alto sobre la misma ciudad, casi nada.
		nave.altitude = 860
		nave.actualiza_lluvia()
		comprueba("alto sobre ella apenas llovizna",
			nave.lluvia._objetivo < 0.15, str(nave.lluvia._objetivo))

		# Y fuera del casco urbano el servidor no manda ciudad.
		nave.altitude = 120
		nave.town_city_id = ""
		nave.actualiza_lluvia()
		comprueba("fuera de la ciudad escampa", nave.lluvia._objetivo == 0.0,
			str(nave.lluvia._objetivo))

	print("")
	print("--- Dentro del hangar NO llueve ---")
	# La lluvia va colgada de la CAMARA y no sabe nada de tejados. El
	# hangar esta enterrado 34 unidades bajo la pista, asi que estando
	# dentro -la nave bajada por el ascensor, o el piloto a pie- llovia
	# dentro de un edificio cerrado. Y ninguna de las comprobaciones de
	# arriba lo veia: para todas ellas la nave esta posada en el centro de
	# una ciudad lluviosa, que es exactamente lo que esta.
	#
	# Se mide con la camara a proposito, no con la nave: mirando el pozo
	# desde fuera mientras la nave baja se sigue estando a la intemperie.
	if red:
		var planeta := Node3D.new()
		get_root().add_child(planeta)
		nave._planeta_actitud = planeta
		var cam := Camera3D.new()
		get_root().add_child(cam)
		cam.current = true

		nave.town_city_id = "ciudad_banco"
		nave.landed_city_id = "ciudad_banco"
		nave.arriba_servidor = Vector3(1, 0, 0)
		nave.is_in_atmosphere = true
		nave.altitude = 0

		# Posada en la pista, a la intemperie: la cubierta esta en 7120 y
		# la nave se posa tres unidades por encima.
		cam.global_position = Vector3(7123.0, 0.0, 0.0)
		nave.actualiza_lluvia()
		comprueba("en la pista sigue lloviendo", nave.lluvia._objetivo > 0.9,
			str(nave.lluvia._objetivo))

		# Y bajada al fondo de la bahia, treinta y tres mas abajo.
		cam.global_position = Vector3(7120.0 - 33.0, 0.0, 0.0)
		nave.actualiza_lluvia()
		comprueba("en el fondo del hangar escampa", nave.lluvia._objetivo == 0.0,
			str(nave.lluvia._objetivo))

		# Justo en el brocal, a medio camino del fundido: ni una cosa ni
		# la otra. Sin fundido, cruzar el borde corta la lluvia de golpe y
		# se lee como un fallo.
		cam.global_position = Vector3(7120.0 - 3.0, 0.0, 0.0)
		nave.actualiza_lluvia()
		comprueba("y en el brocal se funde, no se corta",
			nave.lluvia._objetivo > 0.2 and nave.lluvia._objetivo < 0.8,
			str(nave.lluvia._objetivo))

		cam.queue_free()
		nave._planeta_actitud = null
		nave.landed_city_id = ""
		nave.town_city_id = ""

	print("")
	print("--- Que ciudades son lluviosas ---")
	# La misma ciudad tiene que dar SIEMPRE lo mismo: si dependiera del
	# azar local, dos jugadores en la misma calle verian tiempos
	# distintos y no habria forma de notarlo mirando una sola pantalla.
	var c := {"seed": 26.39}
	var primera: bool = nave._ciudad_lluviosa(c)
	var estable := true
	for i in range(50):
		if nave._ciudad_lluviosa(c) != primera:
			estable = false
	comprueba("una ciudad da siempre el mismo tiempo", estable)

	# Y no pueden salir todas iguales, que seria como no tener regla.
	var lluviosas := 0
	for i in range(200):
		if nave._ciudad_lluviosa({"seed": 3.7 * 7.13 + float(i) * 31.7}):
			lluviosas += 1
	print("    de 200 ciudades, ", lluviosas, " con lluvia")
	comprueba("hay ciudades de las dos clases", lluviosas > 40 and lluviosas < 190,
		str(lluviosas))

	print("")
	print("--- La vertical de la lluvia ---")
	# Cae hacia el centro del planeta. Si se quedara con el -Y del mundo,
	# en cualquier sitio que no fuese el polo caeria de lado.
	nave.arriba_servidor = Vector3(0.6, 0.5, -0.62).normalized()
	nave.actualiza_lluvia()
	comprueba("la lluvia usa la vertical de la nave",
		nave.lluvia._arriba.distance_to(nave.arriba_servidor) < 0.001,
		str(nave.lluvia._arriba))

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
	return true
