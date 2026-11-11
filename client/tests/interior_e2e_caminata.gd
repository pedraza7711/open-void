extends SceneTree

# DE PUNTA A PUNTA: caminar por el interior entrando por el camino REAL del
# juego -HangarInterior.setup() -> _ready() -> _setup_desembarco_en_vuelo()
# -> _monta_interior()-, con la nave donde esta de verdad en una partida:
# LEJOS del origen del mundo y con la vertical inclinada.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/interior_e2e_caminata.gd
#
# Los bancos anteriores (interior_caminata_realista.gd y compania) plantan
# NaveInterior a mano en la posicion que se les pida, asi que NO pasan por
# la decision de donde se planta de verdad (ORIGEN_INTERIOR). Este si: la
# nave de mentira esta a ~29.500 unidades e inclinada, y lo que se mide es
# lo que el jugador viviria.
#
# Dos casos, los dos del pedido: nave POSADA en un planeta, y nave
# APARCADA/frenada en el espacio. Criterio estricto: cualquier salto de mas
# de 0.15 m en un fotograma, cualquier rescate de la red de "atascado", o
# cualquier aviso de "se salio del interior" es un fallo.

const PilotFPS = preload("res://scripts/PilotFPSController.gd")

const POS_LEJOS := Vector3(-24404.9, -6789.72, -15253.54)
const ARRIBA_REAL := Vector3(0.762703, 0.001528, 0.646746)

const UMBRALES := [
	{"x": 3.0,  "lado": 0.5},
	{"x": 4.5,  "lado": 0.4},
	{"x": 10.0, "lado": 0.5},
	{"x": 16.0, "lado": -0.5},
]
const RADIO_DIAGONAL := 1.2
const FOTOGRAMAS := 5000

var _casos := [
	{"nombre": "posada en un planeta (lejos, inclinada)", "landed": true, "empuje": 0.0},
	{"nombre": "aparcada/frenada en el espacio (lejos, inclinada)", "landed": false, "empuje": 0.0},
	# Adversarial: pegado a fondo contra una pared TODO el trayecto, a un
	# lado y al otro. No es como se camina, es como se intenta atravesar
	# una pared: tiene que resbalar por ella sin un solo salto y sin salir
	# nunca del casco.
	{"nombre": "ADVERSARIAL: empujando a fondo contra la pared derecha", "landed": true, "empuje": 1.0},
	{"nombre": "ADVERSARIAL: empujando a fondo contra la pared izquierda", "landed": false, "empuje": -1.0},
]
var _script_nave: GDScript
var fallos := 0


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func nave_falsa(landed: bool) -> Node3D:
	if _script_nave == null:
		_script_nave = GDScript.new()
		_script_nave.source_code = """
extends Node3D
var ship_model: String = "crucero"
var is_landed: bool = true
var taking_off: bool = false
var guardada: bool = false
var arriba_servidor: Vector3 = Vector3.ZERO
"""
		_script_nave.reload()
	var n := Node3D.new()
	n.set_script(_script_nave)
	n.name = "NaveDeMentira"
	n.is_landed = landed
	n.arriba_servidor = ARRIBA_REAL.normalized()
	return n


func _base(arriba: Vector3) -> Basis:
	var eje_y := arriba.normalized()
	var bruto := Vector3.RIGHT if absf(eje_y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var eje_x := (bruto - eje_y * bruto.dot(eje_y)).normalized()
	var eje_z := eje_x.cross(eje_y).normalized()
	return Basis(eje_x, eje_y, eje_z)


func _ejecuta() -> void:
	for c in _casos:
		var mundo := Node3D.new()
		get_root().add_child(mundo)
		var nave := nave_falsa(c.landed)
		mundo.add_child(nave)
		await process_frame
		nave.global_transform = Transform3D(_base(ARRIBA_REAL), POS_LEJOS)

		var hangar: Node3D = load("res://scripts/HangarInterior.gd").new()
		hangar.setup("Prueba", nave, null, true)
		mundo.add_child(hangar)
		await process_frame
		await process_frame

		print("")
		print("=== %s ===" % c.nombre)
		if not hangar._dentro_de_nave or not is_instance_valid(hangar._nave_interior):
			print("  MAL  no entro al interior")
			fallos += 1
			mundo.queue_free()
			continue
		var interior: Node3D = hangar._nave_interior
		var piloto: CharacterBody3D = hangar.fps_pilot
		print("  interior plantado en %s (nave real en %s)" % [interior.global_position, nave.global_position])
		# LO QUE SE VE va en la posicion real: la camara activa y la copia
		# visual tienen que estar junto a la nave de verdad, no en el origen
		# (si no, por la ventana se ve el vacio en vez del planeta de al lado).
		var vista: Node3D = hangar._vista
		if not is_instance_valid(vista) or vista.global_position.distance_to(nave.global_position) > 10.0:
			print("  MAL  la copia visual no esta en la posicion real de la nave")
			fallos += 1
		var fallos_camara := 0

		piloto.usar_mando = true
		piloto.mando = Vector2(0.0, -1.0)
		var prev: Vector3 = interior.to_local(piloto.global_position)
		var peor := 0.0
		var incidentes := 0
		var fuera := 0
		var x_min := 1e9
		var x_max := -1e9
		for f in range(FOTOGRAMAS):
			await process_frame
			var local: Vector3 = interior.to_local(piloto.global_position)
			var salto := local.distance_to(prev)
			peor = maxf(peor, salto)
			if salto > 0.15:
				incidentes += 1
				if incidentes <= 5:
					print("    f%d salto %.3f m  %s -> %s" % [f, salto, prev, local])
			prev = local
			# La camara que dibuja: junto a la nave real, y en el MISMO punto
			# del interior que el ojo del piloto en la copia fisica.
			# En el juego la copia corre en frame_pre_draw, despues de todo;
			# aca se reanuda en process_frame, ANTES del _process del hangar,
			# asi que se hace a mano lo que haria el dibujo del fotograma.
			hangar._copia_camara()
			var cam_activa := hangar.get_viewport().get_camera_3d()
			var ojo_local: Vector3 = interior.to_local(piloto.camera.global_position)
			var cam_local: Vector3 = vista.to_local(cam_activa.global_position) if is_instance_valid(cam_activa) else Vector3.INF
			if cam_activa != hangar._camara_real or cam_local.distance_to(ojo_local) > 0.05 					or cam_activa.global_position.distance_to(nave.global_position) > 30.0:
				fallos_camara += 1
				if fallos_camara <= 3:
					print("    f%d camara espejo mal: activa=%s ojo=%s cam=%s" % [f, cam_activa, ojo_local, cam_local])
			x_min = minf(x_min, local.x)
			x_max = maxf(x_max, local.x)
			if local.y < -1.0 or not _dentro_del_casco(local):
				fuera += 1
			var lado := 0.0
			for u in UMBRALES:
				if absf(local.x - u.x) < RADIO_DIAGONAL:
					lado = u.lado
					break
			var direccion := 1.0 if piloto.mando.y < 0.0 else -1.0
			if c.empuje != 0.0:
				lado = c.empuje
			piloto.mando = Vector2(lado * direccion, piloto.mando.y)
			if local.x > 17.5:
				piloto.mando.y = 1.0
			elif local.x < 0.8:
				piloto.mando.y = -1.0

		var ok := incidentes == 0 and fuera == 0 and fallos_camara == 0
		print("  camara espejo fuera de sitio: %d fotogramas" % fallos_camara)
		# Al salir, vuelve a dibujar la camara del piloto y la copia se va.
		hangar._sale_de_nave()
		await process_frame
		if hangar.get_viewport().get_camera_3d() != piloto.camera or is_instance_valid(hangar._camara_real):
			print("  MAL  al salir no se devolvio la camara del piloto")
			fallos += 1
		if not ok:
			fallos += 1
		print("  recorrido x %.2f .. %.2f   peor salto %.3f m   incidentes %d   fuera del casco %d" % [
			x_min, x_max, peor, incidentes, fuera])
		print("  %s" % ("PERFECTO" if ok else "FALLA"))
		# Empujando a fondo contra una pared es legitimo quedar metido en una
		# alcoba (el aseo, las literas) sin llegar a la cabina: ahi solo
		# cuenta que no salte ni se salga, no hasta donde llego.
		if c.empuje == 0.0:
			comprueba_recorrido(x_min, x_max)
		mundo.queue_free()
		await process_frame

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)


# Dentro de alguna sala, zona de carga o del paso interno del crucero
# (server/bodegas.json), con un margen: el crucero tiene la bodega a un
# lado (z -7,5 a -2,4) y se entra en ella por el paso interno, asi que un
# simple |z| < 3,5 contaba como "fuera" meterse en su propia bodega.
var _rects: Array = []

func _dentro_del_casco(p: Vector3) -> bool:
	if _rects.is_empty():
		var ruta := ProjectSettings.globalize_path("res://").path_join("../server/bodegas.json")
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ruta))
		var c: Dictionary = d["clases"]["crucero"]
		_rects = c["salas"].duplicate()
		for z in c["carga"]["zonas"]:
			_rects.append(z["r"])
		if c["carga"].has("pasoInterno"):
			_rects.append(c["carga"]["pasoInterno"])
	const MARGEN := 0.6
	for r in _rects:
		if p.x >= float(r[0]) - MARGEN and p.x <= float(r[1]) + MARGEN 				and p.z >= float(r[2]) - MARGEN and p.z <= float(r[3]) + MARGEN:
			return true
	# La escotilla: un paso por fuera del umbral.
	return p.x >= -1.0 and p.x < 0.5 and absf(p.z) < 2.0


func comprueba_recorrido(x_min: float, x_max: float) -> void:
	# Tiene que haber ido de verdad de la escotilla a la cabina y vuelto: si
	# se quedo trabado en un solo tramo, "cero incidentes" no significaria
	# nada.
	if x_min > 1.5 or x_max < 17.0:
		fallos += 1
		print("  MAL  no recorrio la nave entera (x %.2f .. %.2f)" % [x_min, x_max])
