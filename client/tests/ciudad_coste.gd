extends SceneTree

# Lo que cuesta una ciudad:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/ciudad_coste.gd
#
# La pasada de aspecto multiplico por cuatro los edificios y añadio
# trafico que se recoloca en la CPU cada fotograma. Las dos cosas se
# pagan, y conviene saber cuanto ANTES de que aparezca como un tiron
# en el juego, que es donde nadie sabe ya de donde viene.

const Ciudad = preload("res://scripts/PlanetCity.gd")

const R := 7000.0
const LIMITE_MS := 1.0
const BLOQUEO_MS := 8.0
# Semilla y mar de Jita Prime I. Hacen falta porque la ciudad se apoya
# en el relieve: con semilla cero el terreno bajo la ciudad no es el que
# el juego tiene y la medida seria de otro sitio.
const SEED := 3.7
const SEA := 0.30


func _process(_d: float) -> bool:
	# El radio lo manda el SERVIDOR, asi que el cliente tiene que
	# dibujar lo que le llegue. Se prueban los dos tamaños: con manzanas
	# fijas de 120, una ciudad de 300 se quedaba sin un solo edificio
	# -corona edificable de 229 a 201, o sea vacia- y solo se veian las
	# calles. Paso de verdad, contra un servidor sin actualizar.
	var fallos := 0
	for radio_ciudad in [900.0, 300.0]:
		fallos += _una_ciudad(radio_ciudad)

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
	return true


func _una_ciudad(radio_ciudad: float) -> int:
	print("--- ciudad de radio ", radio_ciudad, " ---")
	var datos := [{
		"name": "Banco", "seed": 0.42,
		"nx": 0.0, "ny": 1.0, "nz": 0.0,
		"deckRadius": R + 120.0, "baseRadius": R + 80.0,
		"cityRadius": radio_ciudad, "padRadius": 110.0,
		"platformRadius": 170.0,
	}]

	# Lo que se mide aqui son DOS cosas distintas:
	#  - el bloqueo del hilo principal, que es lo que el jugador nota
	#    como tiron al llegar al planeta;
	#  - y el tiempo total de construccion, que corre en otro hilo.
	var t0 := Time.get_ticks_usec()
	var ciudad: Node3D = Ciudad.new()
	get_root().add_child(ciudad)
	ciudad.setup(R, datos, Vector3(0.302, -0.822, 0.483), SEED, SEA)
	var bloqueo := float(Time.get_ticks_usec() - t0) / 1000.0

	# Esperar a que el hilo termine y suba la malla.
	while ciudad._en_obra.size() > 0:
		OS.delay_msec(5)
		ciudad._recoge_obra()
	var construir := float(Time.get_ticks_usec() - t0) / 1000.0

	var verts := 0
	var tris := 0
	var alto_max := 0.0
	# Cota del PUNTO MAS BAJO de cada celda del terreno, lejos de la
	# losa: en la practica, el fondo del zocalo de los edificios de esa
	# celda. La ciudad se apoya en el relieve, asi que esas cotas tienen
	# que estar repartidas en altura.
	#
	# Se mide por celdas y quedandose con el minimo, y NO con el rango
	# de todos los vertices bajos: eso ultimo se probo y no detectaba
	# nada. Con el terreno forzado a plano seguia dando 56 unidades de
	# rango, porque mezclaba los zocalos (-26) con los tejados de las
	# casas bajas (+30). Media la ALTURA DE LOS EDIFICIOS, no el
	# desnivel del suelo.
	var suelos := {}
	for m in ciudad.find_children("*", "MeshInstance3D", true, false):
		# find_children con MeshInstance3D tambien devuelve los
		# MultiMeshInstance3D, que heredan de el y no tienen `mesh`.
		if m is MultiMeshInstance3D:
			continue
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var a: Array = mi.mesh.surface_get_arrays(0)
		var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for v in vv:
			# Solo lo que esta fuera de la losa y su talud, y solo lo
			# bajo: las torres suben cientos de unidades y taparian la
			# medida del suelo.
			# Fuera de la losa y de su talud (170 + 55) con margen. Con
			# el umbral en 400 la ciudad de 300 no tenia ni un vertice
			# que medir y el banco la declaraba plana: la prueba fallaba
			# por medir donde no hay nada.
			if Vector2(v.x, v.z).length() > 250.0:
				var celda := Vector2i(int(floor(v.x / 60.0)), int(floor(v.z / 60.0)))
				if not suelos.has(celda) or v.y < float(suelos[celda]):
					suelos[celda] = v.y
		verts += vv.size()
		tris += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		alto_max = maxf(alto_max, mi.mesh.get_aabb().end.y)

	print("  bloqueo del hilo principal: %.1f ms" % bloqueo)
	print("  construir una ciudad (en otro hilo): %.1f ms" % construir)
	print("  vertices: %d   triangulos: %d" % [verts, tris])

	# Y el coste POR FOTOGRAMA, que es el que de verdad se nota.
	var t1 := Time.get_ticks_usec()
	for i in range(120):
		ciudad._mueve_trafico()
	var por_fotograma := float(Time.get_ticks_usec() - t1) / 1000.0 / 120.0
	print("  mover el trafico: %.3f ms por fotograma y ciudad" % por_fotograma)

	var fallos := 0

	# Que HAYA ciudad, no solo calles. Las farolas llegan a 11 de alto y
	# los hangares a 15: si lo mas alto de la malla se queda por debajo
	# de 40, lo que se ha construido es un plano con luces.
	# Que la ciudad ACOMPAÑE al relieve.
	#
	# Es lo que separa una ciudad apoyada en el terreno de un disco
	# plano posado encima, y no se ve en ninguna de las otras medidas:
	# una losa de 1800 de lado da exactamente los mismos vertices,
	# triangulos y milisegundos.
	var y_min := 1e9
	var y_max := -1e9
	for celda in suelos:
		var y: float = float(suelos[celda])
		y_min = minf(y_min, y)
		y_max = maxf(y_max, y)
	var desnivel := (y_max - y_min) if y_max > y_min else 0.0
	print("  desnivel de las bases fuera de la losa: %.0f" % desnivel)
	# El umbral tiene que estar por encima de 26, que es lo que mide el
	# zocalo de un edificio: con el terreno forzado a plano el desnivel
	# medido son exactamente esas 26 unidades -las celdas con edificio
	# bajan un zocalo y las que solo tienen calle no-, y con el umbral
	# en 25 el banco daba por bueno justo el fallo que persigue.
	# Comprobado rompiendo _suelo a proposito: 26 frente a 225 y 80.
	if desnivel < 45.0:
		print("  MAL  la ciudad esta plana: no se apoya en el terreno")
		fallos += 1
	else:
		print("  OK   la ciudad acompaña al relieve")

	print("  lo mas alto de la ciudad: %.0f" % alto_max)
	if alto_max < 40.0:
		print("  MAL  no hay edificios, solo calles")
		fallos += 1
	else:
		print("  OK   hay edificios")

	# Lo unico que el jugador nota es el hilo principal. Cuatro ciudades
	# por planeta, asi que el presupuesto por ciudad es corto.
	if bloqueo > BLOQUEO_MS:
		print("  MAL  bloquea %.1f ms el hilo principal" % bloqueo)
		fallos += 1
	else:
		print("  OK   apenas bloquea el hilo principal")

	# Cuatro ciudades por planeta, y solo se mueven las visibles, pero
	# el peor caso realista es tener una delante.
	if por_fotograma > LIMITE_MS:
		print("  MAL  el trafico se pasa de %.1f ms" % LIMITE_MS)
		fallos += 1
	else:
		print("  OK   el trafico cabe de sobra en un fotograma")

	# Una ciudad tiene que seguir siendo una sola malla: partirla en un
	# nodo por edificio son cuatrocientas llamadas de dibujo.
	var mallas: Array = ciudad.find_children("*", "MeshInstance3D", true, false)
	if mallas.size() > 8:
		print("  MAL  ", mallas.size(), " mallas: la ciudad se ha partido")
		fallos += 1
	else:
		print("  OK   la ciudad va en una sola malla mas el trafico")

	ciudad.queue_free()
	print("")
	return fallos
