extends SceneTree

# DE VISITA EN LA NAVE DE OTRO JUGADOR: el lado CLIENTE de esa mecanica
# (server/tests/interior_pasajero_en_juego.js ya prueba el lado servidor).
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/interior_visita_ajena.gd
#
# Sin servidor de verdad: NetworkManager.send_json no hace nada sin
# conexion (ver NetworkManager.gd:308), asi que se puede probar la
# maquina de estados de HangarInterior.gd -_entra_a_nave/_monta_interior/
# _sale_de_nave/_on_entra_interior_result/_on_sale_interior_forzada-
# inyectando directamente la respuesta que mandaria el servidor, en vez
# de montar un servidor real solo para esto.
#
# HangarInterior.gd usa el autoload NetworkManager por su nombre (sin
# get_node): el compilador solo lo reconoce como identificador global una
# vez que el motor ya registro los autoloads, lo que NO ha pasado todavia
# cuando este script se PRECARGA (el preload se resuelve nada mas
# arrancar). Por eso se carga con `load()` mas tarde, dentro de
# `_ejecuta()`, y no como const de arriba.
const PilotFPS = preload("res://scripts/PilotFPSController.gd")

var fallos := 0
var _hangar: Node3D
var _propia: Node3D
var _ajena: Node3D


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


# Un ShipController de mentira: un Node3D comun no acepta .set()/.get()
# de propiedades que no existen -hace falta un script de verdad con esos
# campos declarados, lo mismo que HangarInterior.gd lee con .get("...").
var _script_falso: GDScript


func nave_falsa(id: String, nombre: String, modelo: String) -> Node3D:
	if _script_falso == null:
		_script_falso = GDScript.new()
		_script_falso.source_code = """
extends Node3D
var ship_model: String = ""
var player_id: String = ""
var ship_name: String = ""
var entity_type: String = "ship"
var is_local_player: bool = false
var is_landed: bool = true
var guardada: bool = false
"""
		_script_falso.reload()
	var n := Node3D.new()
	n.set_script(_script_falso)
	n.name = id
	n.ship_model = modelo
	n.player_id = id
	n.ship_name = nombre
	n.is_local_player = (id == "yo")
	return n


func _initialize() -> void:
	Engine.time_scale = 4.0
	_ejecuta.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _ejecuta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)

	# Una clase SIN interior: desde el 25/9/2026 el scout (Freelancer) si lo tiene.
	_propia = nave_falsa("yo", "Mi Nave", "sin_interior")
	mundo.add_child(_propia)
	_ajena = nave_falsa("host_1", "Anfitrion", "crucero")
	mundo.add_child(_ajena)
	await process_frame
	# Posicion y rotacion bien distintivas -no en el origen, no sin girar-
	# para poder comprobar que el interior aparece de verdad ahi, y no en
	# una burbuja lejana ni en el origen por casualidad.
	_ajena.global_position = Vector3(500.0, 20.0, -300.0)
	_ajena.rotation_degrees = Vector3(0.0, 40.0, 0.0)

	# is_planetary=false (por defecto de setup()) para que _ready() tome la
	# rama de estacion -geometria de hangar suelta, sin depender de un
	# main_manager de mentira-: solo interesa el HUD que monta al final
	# (prompt_label), y el fps_pilot que crea se descarta enseguida por
	# el propio, ya orientado como hace falta para esta prueba.
	_hangar = load("res://scripts/HangarInterior.gd").new()
	_hangar.setup("Prueba", null, null, false)
	mundo.add_child(_hangar)
	if is_instance_valid(_hangar.fps_pilot):
		_hangar.fps_pilot.queue_free()
	_hangar.ship_node = _propia
	_hangar.fps_pilot = PilotFPS.new()
	mundo.add_child(_hangar.fps_pilot)
	_hangar.fps_pilot.setup_orientation(Vector3.UP, Vector3(10, 0, 10), Vector3(20, 0, 10))
	# Bare "NetworkManager" solo lo reconoce el compilador en scripts
	# cargados como recurso (como HangarInterior.gd); el propio script
	# --script todavia no lo tiene registrado como identificador global.
	var red := get_root().get_node("NetworkManager")
	red.entra_interior_result.connect(_hangar._on_entra_interior_result)
	red.sale_interior.connect(_hangar._on_sale_interior_forzada)

	# En el juego real esto lo hace _setup_planetary_disembark() al
	# desembarcar; aqui se llama a mano para tener el dato de la escotilla
	# de _ajena y poder comprobar despues que el interior aparece ahi.
	# INCLINADA a proposito, no Vector3.UP: en un planeta de verdad la
	# vertical del sitio donde aterriza una nave casi nunca coincide con
	# el eje Y del mundo, y ese es justo el caso que dejaba al piloto
	# cayendo del interior como si no tuviera colision -setup_orientation()
	# recibia Vector3.UP fijo mientras el piso real estaba inclinado-.
	var arriba_prueba := Vector3(0.3, 0.9, 0.2).normalized()
	_hangar._agrega_escotilla(_ajena, arriba_prueba)

	print("--- Entrar a la nave propia: sin red, directo ---")
	_hangar._entra_a_nave(_propia)
	comprueba("la propia no crea NaveInterior -su clase no tiene interior-", _hangar._nave_interior == null)

	print("")
	print("--- Entrar a una nave AJENA: pide permiso al servidor primero ---")
	_hangar._entra_a_nave(_ajena)
	comprueba("todavia no monta nada mientras espera la respuesta", not _hangar._dentro_de_nave)
	comprueba("guarda la clase pendiente para cuando llegue la respuesta", _hangar._clase_pendiente == "crucero")

	red.entra_interior_result.emit({
		"ok": true, "clase": "crucero", "pasajeroId": "pasajero_7", "shipId": "host_1",
	})
	comprueba("ahora si esta dentro", _hangar._dentro_de_nave)
	comprueba("marcado como visita a nave ajena", _hangar._visitando_ajena)
	comprueba("guarda el id del pasajero que dio el servidor", _hangar._pasajero_id == "pasajero_7")
	comprueba("monto un NaveInterior de verdad", is_instance_valid(_hangar._nave_interior))
	comprueba("la pose de fuera NO esta pausada -de visita hay que seguir mandandola-", not _hangar.fps_pilot.pose_pausada)
	comprueba("pero en LOCAL al interior, no en global", _hangar.fps_pilot.pose_frame == _hangar._nave_interior)

	print("")
	print("--- A proposito: el interior aparece CERCA DEL ORIGEN, no en la posicion real de la nave ---")
	# Decision tomada despues de una sesion entera peleando esquinas
	# concavas -reforzarlas una por una bajaba la frecuencia pero nunca a
	# cero, porque la malla ENTERA horneada lejos del origen pierde
	# precision, no solo los umbrales-. En el origen, con la MISMA
	# inclinacion real, caminar es siempre perfecto: se planta el interior
	# ahi (ORIGEN_INTERIOR) en vez de en la posicion real de la escotilla.
	# El costo, aceptado: ventanas/ojo de buey ya no muestran el paisaje
	# real de afuera.
	var datos_escotilla: Dictionary = _hangar._escotilla_datos.get(_ajena, {})
	comprueba("hay datos de escotilla guardados para _ajena", not datos_escotilla.is_empty())
	comprueba("el interior nace cerca del origen (ORIGEN_INTERIOR), NO en la escotilla real",
		_hangar._nave_interior.global_position.distance_to(_hangar.ORIGEN_INTERIOR) < 0.01
		and _hangar._nave_interior.global_position.distance_to(datos_escotilla.get("pos", Vector3.ZERO)) > 100.0,
		"interior=%s escotilla=%s" % [_hangar._nave_interior.global_position, datos_escotilla.get("pos")])
	# No exactamente -basis.x de _ajena: se ortogonaliza contra la vertical
	# primero (ver el comentario en _monta_interior()), asi que solo tiene
	# que APUNTAR para el mismo lado en general, no coincidir al pixel.
	comprueba("el eje +x del interior apunta hacia el CENTRO de la nave real (mismo lado que -basis.x)",
		_hangar._nave_interior.global_transform.basis.x.dot(-_ajena.global_transform.basis.x.normalized()) > 0.9)
	comprueba("el piloto recibe la vertical REAL (inclinada), no Vector3.UP fijo -si no, se cae del piso-",
		_hangar.fps_pilot.up_direction.is_equal_approx(arriba_prueba),
		"up_direction=%s esperado=%s" % [_hangar.fps_pilot.up_direction, arriba_prueba])
	# basis.x de _ajena (girada en Y) y arriba_prueba (inclinada, con
	# componente Y) NO son perpendiculares entre si: cruzarlos tal cual
	# -sin ortogonalizar primero- da una base SESGADA, no una rotacion
	# pura, que es justo lo que hacia hornear mal la colision del piso.
	var b: Basis = _hangar._nave_interior.global_transform.basis
	comprueba("la base del interior queda ORTONORMAL (sin sesgo)",
		absf(b.x.dot(b.y)) < 0.001 and absf(b.y.dot(b.z)) < 0.001 and absf(b.x.dot(b.z)) < 0.001
		and absf(b.x.length() - 1.0) < 0.001 and absf(b.y.length() - 1.0) < 0.001 and absf(b.z.length() - 1.0) < 0.001,
		"x.y=%.4f y.z=%.4f x.z=%.4f |x|=%.4f |y|=%.4f |z|=%.4f" % [
			b.x.dot(b.y), b.y.dot(b.z), b.x.dot(b.z), b.x.length(), b.y.length(), b.z.length()])

	print("")
	print("--- Reportado jugando: entra bien, pero no se puede caminar adentro ---")
	# Con la posicion real, el piso del interior queda MUY cerca del
	# terreno real (a proposito, ver el comentario de _monta_interior()):
	# si create_trimesh_collision() del interior y la colision real del
	# planeta se solapan, el personaje quedaba encajado entre las dos y
	# move_and_slide() cancelaba el movimiento en vez de resolverlo
	# -"atascado" aunque no se cayera-. Se prueba con un "terreno real" de
	# mentira -una losa enorme, en la capa 1 de siempre, DELIBERADAMENTE
	# solapada con el piso del interior- para reproducir el sandwich de
	# verdad: si la capa aislada (CAPA_INTERIOR) no funcionara, esto
	# trabaria al personaje igual que en el juego real.
	var terreno_falso := StaticBody3D.new()
	var terreno_col := CollisionShape3D.new()
	var terreno_forma := BoxShape3D.new()
	terreno_forma.size = Vector3(30.0, 2.0, 10.0)
	terreno_col.shape = terreno_forma
	terreno_falso.add_child(terreno_col)
	mundo.add_child(terreno_falso)
	await process_frame
	terreno_falso.global_transform = Transform3D(
		_hangar._nave_interior.global_transform.basis,
		_hangar._nave_interior.to_global(Vector3(10.0, 0.0, 0.0)))

	var antes: Vector3 = _hangar.fps_pilot.global_position
	_hangar.fps_pilot.usar_mando = true
	_hangar.fps_pilot.mando = Vector2(0.0, -1.0)   # adelante
	var arriba_dot_max := 0.0
	for i in range(60):
		await process_frame
		var v: Vector3 = _hangar.fps_pilot.velocity
		var vert := v.dot(arriba_prueba)
		if absf(vert) > arriba_dot_max:
			arriba_dot_max = absf(vert)
		if i < 20 or absf(vert) > 1.0:
			print("    frame %d: vel=%s vert(sobre arriba_prueba)=%.3f on_floor=%s pos=%s" % [
				i, v, vert, _hangar.fps_pilot.is_on_floor(), _hangar.fps_pilot.global_position])
	_hangar.fps_pilot.mando = Vector2.ZERO
	var despues: Vector3 = _hangar.fps_pilot.global_position
	comprueba("el piloto se movio caminando hacia adelante dentro del interior",
		antes.distance_to(despues) > 0.3,
		"antes=%s despues=%s distancia=%.3f" % [antes, despues, antes.distance_to(despues)])
	comprueba("la velocidad NUNCA se dispara en la vertical mientras camina (nada de rebotes)",
		arriba_dot_max < 2.0, "pico maximo=%.3f" % arriba_dot_max)

	print("")
	print("--- El servidor la rechaza (ya guardada/despegada mientras se pedia) ---")
	_hangar._sale_de_nave()  # limpio el estado del caso anterior primero
	_hangar._entra_a_nave(_ajena)
	red.entra_interior_result.emit({"ok": false, "razon": "Solo se puede entrar con la nave aterrizada."})
	comprueba("el rechazo no monta nada", not _hangar._dentro_de_nave and _hangar._nave_interior == null)

	print("")
	print("--- De vuelta, salir por cuenta propia limpia todo ---")
	_hangar._entra_a_nave(_ajena)
	red.entra_interior_result.emit({"ok": true, "clase": "crucero", "pasajeroId": "pasajero_8"})
	comprueba("entro de nuevo", _hangar._dentro_de_nave)
	_hangar._sale_de_nave()
	comprueba("ya no esta dentro", not _hangar._dentro_de_nave)
	comprueba("ya no es una visita", not _hangar._visitando_ajena)
	comprueba("la pose de fuera se reanuda", not _hangar.fps_pilot.pose_pausada and _hangar.fps_pilot.pose_frame == null)
	comprueba("el NaveInterior se libero", not is_instance_valid(_hangar._nave_interior) or _hangar._nave_interior == null)

	print("")
	print("--- El servidor expulsa al pasajero a la fuerza (nave guardada/despega) ---")
	_hangar._entra_a_nave(_ajena)
	red.entra_interior_result.emit({"ok": true, "clase": "crucero", "pasajeroId": "pasajero_9"})
	comprueba("de visita otra vez", _hangar._dentro_de_nave)
	# Un aviso de OTRO pasajero no debe afectarnos.
	red.sale_interior.emit({"pasajeroId": "pasajero_de_otro"})
	comprueba("un aviso ajeno no nos saca", _hangar._dentro_de_nave)
	red.sale_interior.emit({"pasajeroId": "pasajero_9"})
	comprueba("el aviso que es nuestro si nos saca", not _hangar._dentro_de_nave)

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
