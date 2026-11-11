extends SceneTree

# DECORACION EN EL CLIENTE, SIN SERVIDOR
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/deco_cliente.gd
#
# Monta una casa REAL -PlanetHousing con la geometria de verdad y los GLB
# de verdad- en un planeta de mentira que esta lejos del origen del mundo,
# le da el catalogo y una lista de muebles como los mandaria el servidor, y
# comprueba:
#
#   1. Que los muebles se dibujan donde y como dicen los datos.
#   2. Que llegar un aviso de colocar, mover o quitar los actualiza en
#      vivo, sin duplicar ni dejar restos, aunque el aviso llegue dos veces.
#   3. Que el modo de decoracion apunta bien -suelo, techo y paredes-, pinta
#      el fantasma verde o rojo segun las reglas, lo pega al muro, y elige
#      con la mirada el mueble que se ve.
#   4. Que agarrar un mueble lo esconde y cancelar lo devuelve, y que salir
#      del modo no deja nada colgado.
#
# El envio de las peticiones y su efecto en un servidor de verdad se
# prueba en tests/deco_cliente_red.gd.

const Vivienda := preload("res://scripts/PlanetHousing.gd")
const DecoModo := preload("res://scripts/DecoModo.gd")
const Geo := preload("res://scripts/DecoGeometria.gd")

const PID := "planet_test_deco"
const R := 7000.0
const DECK := R + 42.0

var fallos := 0
var _red: Node
var _planeta: Node3D
var _viv: Node3D
var _cam: Camera3D
var _pilot: Node3D
var _modo: Node
var _catalogo: Array = []


class PlanetaFalso extends Node3D:
	var player_id: String = ""
	var planet_housing = null
	var planet_radius: float = 7000.0
	var terrain_seed: float = 0.0
	var sea_level: float = 0.0


class PilotoFalso extends Node3D:
	var is_mouse_captured: bool = true

	func _capture_mouse(v: bool) -> void:
		is_mouse_captured = v


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _casa_json(mio: bool, objetos: Array) -> Dictionary:
	return {"id": "casa_t", "ownerName": "Yo", "mio": mio, "planetId": PID,
		"nx": 0.0, "ny": 1.0, "nz": 0.0, "platformRadius": 26.0, "deckRadius": DECK,
		"baseRadius": DECK - 11.0, "seed": 1.0, "nivel": 1, "objetos": objetos}


func _manda(msg: Dictionary) -> void:
	_red.parse_incoming_message(JSON.stringify(msg))


func _cambio(op: String, obj: Dictionary, planeta: String = PID) -> void:
	_manda({"type": "s_deco_cambio", "planetId": planeta, "casaId": "casa_t", "op": op, "obj": obj})


# Mira desde un punto de la casa (coordenadas locales) hacia otro.
func _mira(desde: Vector3, hacia: Vector3) -> void:
	var h: Node3D = _viv.nodo_de_casa("casa_t")
	_cam.look_at_from_position(h.to_global(desde), h.to_global(hacia), Vector3.UP)


func _muebles() -> Dictionary:
	return _viv.muebles_de("casa_t")


func _initialize() -> void:
	_red = get_root().get_node_or_null("NetworkManager")
	if _red == null:
		print("  MAL  no hay NetworkManager")
		quit(1)
		return
	_arranca.call_deferred()


func _arranca() -> void:
	await process_frame

	# --- El catalogo real ---
	var f := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../server/catalogo_decoracion.json"), FileAccess.READ)
	_catalogo = JSON.parse_string(f.get_as_text())["objetos"]
	_manda({"type": "s_deco_catalog", "objetos": _catalogo})
	_manda({"type": "s_deco_inventory", "inventario": {}, "todo": true})
	print("=== El catalogo ===")
	comprueba("llegan las 150 piezas", _red.deco_lista.size() >= 150, str(_red.deco_lista.size()))
	comprueba("se indexan por id", _red.deco_catalogo.has("sofa") and _red.deco_catalogo["sofa"]["montaje"] == "suelo")

	# --- Un planeta LEJOS del origen: el error que ya se pago una vez ---
	_planeta = PlanetaFalso.new()
	_planeta.player_id = PID
	_planeta.position = Vector3(51234.0, -20345.0, 31000.0)
	get_root().add_child(_planeta)
	_viv = Vivienda.new()
	_viv.name = "Viviendas"
	_planeta.add_child(_viv)
	_planeta.planet_housing = _viv

	_manda({"type": "s_housing_list", "planetCities": {PID: {"cities": [], "houses": [_casa_json(true, [
		{"id": "d1", "tipo": "sofa", "x": -2.0, "z": -1.0, "giro": 0.5},
		{"id": "d2", "tipo": "tapiz_desierto", "x": 0.0, "z": -3.325, "giro": PI},
	])]}}})
	_viv.planet_id = PID
	_viv.setup(R, _red.get_houses_for_planet(PID))

	_cam = Camera3D.new()
	get_root().add_child(_cam)
	_cam.make_current()
	# La camara a unos metros de la casa, en el mundo real.
	var dir_casa := Vector3(0, 1, 0)
	_cam.global_position = _planeta.global_position + dir_casa * (DECK + 6.0)
	await process_frame
	_viv._process(0.6)
	await process_frame

	print("")
	print("=== La casa dibuja sus muebles ===")
	var h: Node3D = _viv.nodo_de_casa("casa_t")
	comprueba("la casa se construyo estando el planeta lejos del origen", h != null)
	if h == null:
		quit(1)
		return
	comprueba("hay un contenedor de muebles", h.has_node("Muebles"))
	comprueba("dos muebles dibujados", _muebles().size() == 2, str(_muebles().size()))
	var sofa: Node3D = _muebles().get("d1")
	comprueba("el sofa esta donde dice el dato",
		sofa != null and sofa.position.distance_to(Vector3(-2, 0, -1)) < 1e-4, str(sofa.position if sofa else ""))
	comprueba("con su giro", sofa != null and absf(sofa.rotation.y - 0.5) < 1e-4, str(sofa.rotation.y if sofa else ""))
	comprueba("es el modelo real, no la caja de emergencia", _viv._escena_de("sofa") != null)
	comprueba("y tiene sus superficies", sofa != null and _cuenta_mallas(sofa) >= 3, str(_cuenta_mallas(sofa) if sofa else 0))
	comprueba("se apagan solos desde lejos", sofa != null and _rango_limitado(sofa))
	# El frente del modelo mira a -Z local: con giro 0 hacia el fondo.
	var tapiz: Node3D = _muebles().get("d2")
	comprueba("el tapiz esta en el muro", tapiz != null and absf(tapiz.position.z + 3.325) < 1e-4)

	print("")
	print("=== Los avisos del servidor actualizan la casa en vivo ===")
	_cambio("place", {"id": "d9", "tipo": "mesa", "x": 1.5, "z": 1.0, "giro": 0.0})
	comprueba("colocar una mesa la dibuja", _muebles().size() == 3 and _muebles().has("d9"))
	comprueba("y la guarda en los datos de la casa", (_red.casa_por_id("casa_t")["objetos"] as Array).size() == 3)
	_cambio("place", {"id": "d9", "tipo": "mesa", "x": 1.5, "z": 1.0, "giro": 0.0})
	comprueba("el mismo aviso otra vez no la duplica", _muebles().size() == 3 and (_red.casa_por_id("casa_t")["objetos"] as Array).size() == 3)
	await process_frame
	comprueba("y no deja un nodo de mas en la casa", h.get_node("Muebles").get_child_count() == 3,
		str(h.get_node("Muebles").get_child_count()))
	_cambio("move", {"id": "d9", "tipo": "mesa", "x": -1.0, "z": 2.0, "giro": 1.0})
	await process_frame
	comprueba("mover la mesa la recoloca", (_muebles()["d9"] as Node3D).position.distance_to(Vector3(-1, 0, 2)) < 1e-4)
	comprueba("con su giro nuevo", absf((_muebles()["d9"] as Node3D).rotation.y - 1.0) < 1e-4)
	comprueba("sin duplicar", h.get_node("Muebles").get_child_count() == 3)
	_cambio("remove", {"id": "d9", "tipo": "mesa", "x": -1.0, "z": 2.0, "giro": 1.0})
	await process_frame
	comprueba("quitarla la borra", not _muebles().has("d9") and h.get_node("Muebles").get_child_count() == 2)
	comprueba("y la saca de los datos", (_red.casa_por_id("casa_t")["objetos"] as Array).size() == 2)
	_cambio("remove", {"id": "d9", "tipo": "mesa", "x": 0.0, "z": 0.0, "giro": 0.0})
	comprueba("quitarla otra vez no rompe nada", h.get_node("Muebles").get_child_count() == 2)
	_cambio("place", {"id": "dx", "tipo": "sofa", "x": 0.0, "z": 0.0, "giro": 0.0}, "otro_planeta")
	comprueba("el aviso de OTRO planeta no toca esta casa", _muebles().size() == 2)

	print("")
	print("=== Datos que se sustituyen (s_housing_list tras autenticar) ===")
	_manda({"type": "s_housing_list", "planetCities": {PID: {"cities": [], "houses": [_casa_json(true, [
		{"id": "d1", "tipo": "sofa", "x": -2.0, "z": -1.0, "giro": 0.5},
		{"id": "d2", "tipo": "tapiz_desierto", "x": 0.0, "z": -3.325, "giro": PI},
		{"id": "d3", "tipo": "lampara", "x": 3.0, "z": 1.0, "giro": 0.0},
	])]}}})
	_cambio("place", {"id": "d4", "tipo": "planta", "x": 3.5, "z": -2.0, "giro": 0.0})
	await process_frame
	comprueba("un aviso posterior a la lista nueva sigue llegando a la casa", _muebles().has("d4"))

	# --- El modo de decoracion ---
	print("")
	print("=== El modo de decoracion ===")
	_pilot = PilotoFalso.new()
	get_root().add_child(_pilot)
	_pilot.global_position = h.global_position + h.global_transform.basis.y * 1.0
	_modo = DecoModo.new()
	get_root().add_child(_modo)
	_modo.setup(_pilot, _planeta, null)
	_modo.camara_forzada = _cam
	await process_frame

	comprueba("por_que_no() vacio con casa propia, cerca y con catalogo", _modo.por_que_no() == "", _modo.por_que_no())
	_pilot.global_position = h.global_position + h.global_transform.basis.y * 200.0
	comprueba("lejos de la casa no se puede", _modo.por_que_no() == "Acércate a tu casa", _modo.por_que_no())
	_modo.alterna()
	comprueba("y [B] no entra en el modo", _modo.estado == "")
	_pilot.global_position = h.global_position + h.global_transform.basis.y * 1.0
	_manda({"type": "s_housing_list", "planetCities": {PID: {"cities": [], "houses": [_casa_json(false, [])]}}})
	comprueba("con una casa ajena tampoco", _modo.por_que_no().begins_with("No tienes vivienda"), _modo.por_que_no())
	_manda({"type": "s_housing_list", "planetCities": {PID: {"cities": [], "houses": [_casa_json(true, [
		{"id": "d1", "tipo": "sofa", "x": -2.0, "z": -1.0, "giro": 0.5},
		{"id": "d2", "tipo": "tapiz_desierto", "x": 0.0, "z": -3.325, "giro": PI},
	])]}}})
	_viv._process(0.6)   # relee los datos frescos
	await process_frame
	h = _viv.nodo_de_casa("casa_t")
	comprueba("la casa sigue dibujada tras sustituir los datos", h != null and _muebles().size() == 2, str(_muebles().size()))

	_modo.alterna()
	comprueba("[B] cerca de la casa entra en el modo", _modo.estado == "editar")

	# Apuntar al suelo.
	_modo.inicia_colocacion("mesa")
	comprueba("elegir una pieza pasa a colocarla", _modo.estado == "colocando" and _modo.tipo_actual == "mesa")
	_mira(Vector3(0, 1.7, 2.5), Vector3(2, 0, 0))
	_modo._process(0.016)
	comprueba("apuntar al suelo da el punto exacto",
		bool(_modo.ultimo_apuntado.get("hit")) and absf(float(_modo.ultimo_apuntado["x"]) - 2.0) < 1e-3
		and absf(float(_modo.ultimo_apuntado["z"]) - 0.0) < 1e-3, str(_modo.ultimo_apuntado))
	comprueba("y el servidor lo aceptaria", bool(_modo.ultima.get("ok")), str(_modo.ultima))
	comprueba("hay un fantasma visible", _modo._fantasma != null and _modo._fantasma.visible)
	comprueba("verde", _modo._fantasma != null and _modo._fantasma.get_child_count() > 0 and _material_de(_modo._fantasma) == _modo._mat_ok)

	# Sobre el sofa.
	_mira(Vector3(0, 1.7, 2.5), Vector3(-2, 0, -1))
	_modo._process(0.016)
	comprueba("apuntar encima del sofa se marca como ocupado",
		not bool(_modo.ultima.get("ok")) and str(_modo.ultima.get("motivo")) == "ocupado", str(_modo.ultima))
	comprueba("y el fantasma se pone rojo", _material_de(_modo._fantasma) == _modo._mat_mal)
	comprueba("dice con que se choca", str(_modo.ultima.get("con")) == "d1", str(_modo.ultima.get("con")))

	# Fuera de la casa con una pieza de interior.
	_mira(Vector3(0, 1.7, 0), Vector3(0, -0.2, 5.5) if false else Vector3(0.5, 0, 6.0))
	_modo._process(0.016)
	comprueba("una pieza de interior apuntada al jardin se rechaza",
		not bool(_modo.ultima.get("ok")) and str(_modo.ultima.get("motivo")) in ["solo_interior", "puerta"], str(_modo.ultima.get("motivo")))

	# Mirar al cielo.
	_mira(Vector3(0, 1.7, 0), Vector3(0, 5, 0))
	_modo._process(0.016)
	comprueba("mirar hacia arriba con una pieza de suelo no apunta a nada", not bool(_modo.ultimo_apuntado.get("hit")))
	comprueba("y esconde el fantasma", not _modo._fantasma.visible)

	# Rotar.
	_modo.giro = 0.0
	_modo.rota(Geo.MAX_OBJETOS * 0.0 + DecoModo.PASO_GIRO)
	comprueba("[Z] gira un paso", absf(_modo.giro - DecoModo.PASO_GIRO) < 1e-3, str(_modo.giro))
	_mira(Vector3(0, 1.7, 2.5), Vector3(2, 0, 0.5))
	_modo._process(0.016)
	comprueba("el giro se traslada al mueble", absf(float(_modo.ultima["giro"]) - Geo.normaliza_giro(DecoModo.PASO_GIRO)) < 1e-3)
	comprueba("y al fantasma", absf(_modo._fantasma.rotation.y - float(_modo.ultima["giro"])) < 1e-3)
	_modo.rota(-2.0 * DecoModo.PASO_GIRO)
	comprueba("[Q] gira al otro lado", _modo.giro < 0.0)

	# Pared.
	_modo.atras()
	comprueba("[Esc] cancela la colocacion y vuelve a editar", _modo.estado == "editar" and _modo._fantasma == null)
	_modo.inicia_colocacion("cuadro_paisaje")
	_mira(Vector3(-2.0, 1.6, 1.0), Vector3(-2.5, 1.5, -3.3))
	_modo._process(0.016)
	comprueba("apuntar a la pared del fondo da un punto sobre el muro",
		bool(_modo.ultimo_apuntado.get("hit")) and absf(float(_modo.ultimo_apuntado["z"]) + 3.325) < 0.02, str(_modo.ultimo_apuntado))
	comprueba("el servidor lo aceptaria pegado al muro", bool(_modo.ultima.get("ok")) and absf(float(_modo.ultima["z"]) + 3.325) < 1e-3, str(_modo.ultima))
	comprueba("mirando hacia dentro", absf(absf(float(_modo.ultima["giro"])) - PI) < 1e-3, str(_modo.ultima.get("giro")))
	var giro_pared := float(_modo.ultima["giro"])
	_modo.rota(DecoModo.PASO_GIRO)
	_modo._process(0.016)
	comprueba("girar no afecta a una pieza de pared", absf(float(_modo.ultima["giro"]) - giro_pared) < 1e-3)
	_mira(Vector3(0.0, 1.6, 0.0), Vector3(-4.3, 1.5, 0.5))
	_modo._process(0.016)
	comprueba("y la pared izquierda tambien",
		bool(_modo.ultima.get("ok")) and float(_modo.ultima["x"]) < -4.2 and absf(float(_modo.ultima["giro"]) - Geo.giro_hacia(1.0, 0.0)) < 1e-3, str(_modo.ultima))
	_mira(Vector3(0.0, 1.6, 0.0), Vector3(0.0, 1.5, 5.0))
	_modo._process(0.016)
	comprueba("apuntar a la puerta pone la pieza a un lado, no encima",
		bool(_modo.ultima.get("ok")) and absf(float(_modo.ultima["x"])) >= 1.05, str(_modo.ultima))
	_mira(Vector3(0.0, 1.6, 0.0), Vector3(0.0, 0.1, 0.3))
	_modo._process(0.016)
	comprueba("y mirando al suelo no hay pared que apuntar", not bool(_modo.ultimo_apuntado.get("hit")))

	# Techo.
	_modo.inicia_colocacion("arana")
	_mira(Vector3(0, 1.6, 2.0), Vector3(1.0, 3.0, 0.5))
	_modo._process(0.016)
	comprueba("apuntar al techo da un punto del techo",
		bool(_modo.ultimo_apuntado.get("hit")) and absf(float(_modo.ultimo_apuntado["x"]) - 1.0) < 1e-3, str(_modo.ultimo_apuntado))
	comprueba("y una lampara de araña se acepta", bool(_modo.ultima.get("ok")), str(_modo.ultima))
	_mira(Vector3(0, 1.6, 2.0), Vector3(1.0, 0.0, 0.5))
	_modo._process(0.016)
	comprueba("mirando al suelo no hay techo que apuntar", not bool(_modo.ultimo_apuntado.get("hit")))

	# Elegir con la mirada.
	_modo.atras()
	_mira(Vector3(0, 1.7, 2.5), Vector3(-2.0, 0.4, -1.0))
	_modo._process(0.016)
	comprueba("apuntar al sofa lo selecciona", _modo.seleccionado_id == "d1", _modo.seleccionado_id)
	comprueba("y lo resalta", _modo._resalte != null and _modo._resalte.visible)
	_mira(Vector3(0, 1.7, 2.5), Vector3(2.5, 0.0, 0.0))
	_modo._process(0.016)
	comprueba("apuntar al suelo vacio no selecciona nada", _modo.seleccionado_id == "")
	comprueba("y quita el resalte", not _modo._resalte.visible)
	_mira(Vector3(0, 1.7, 2.5), Vector3(0.0, 1.5, -3.325))
	_modo._process(0.016)
	comprueba("un tapiz colgado se selecciona por su cara", _modo.seleccionado_id == "d2", _modo.seleccionado_id)
	_mira(Vector3(0, 1.7, 2.5), Vector3(-2.0, 0.4, -1.0))
	_modo._process(0.016)

	# Agarrar.
	_modo.agarra()
	comprueba("[G] agarra el sofa", _modo.estado == "moviendo" and _modo.mover_id == "d1" and _modo.tipo_actual == "sofa")
	comprueba("con su giro", absf(_modo.giro - 0.5) < 1e-3, str(_modo.giro))
	comprueba("y lo esconde mientras se mueve", not (_muebles()["d1"] as Node3D).visible)
	_mira(Vector3(0, 1.7, 2.5), Vector3(-1.0, 0.0, 1.0))
	_modo._process(0.016)
	comprueba("moverlo no choca consigo mismo", bool(_modo.ultima.get("ok")), str(_modo.ultima))
	_mira(Vector3(0, 1.7, 2.5), Vector3(-2.2, 0.0, -1.2))
	_modo._process(0.016)
	comprueba("ni al desplazarlo un poco donde ya estaba", bool(_modo.ultima.get("ok")), str(_modo.ultima))
	_modo.atras()
	comprueba("[Esc] cancela y lo devuelve visible", _modo.estado == "editar" and (_muebles()["d1"] as Node3D).visible)
	comprueba("sin fantasma", _modo._fantasma == null)

	# Salir.
	_modo.inicia_colocacion("mesa")
	_mira(Vector3(0, 1.7, 2.5), Vector3(2, 0, 0))
	_modo._process(0.016)
	var fantasma: Node3D = _modo._fantasma
	_modo.sale()
	comprueba("salir apaga el modo", _modo.estado == "")
	comprueba("y no deja fantasma en la casa", not is_instance_valid(fantasma) or fantasma.is_queued_for_deletion())
	comprueba("ni el resalte visible", not _modo._resalte.visible)
	_modo.inicia_colocacion("mesa")
	_modo.estado = "colocando"
	var f2: Node3D = _modo._fantasma
	_modo.free()
	await process_frame
	await process_frame
	comprueba("liberar el modo -al reembarcar- limpia el fantasma", not is_instance_valid(f2))
	comprueba("los muebles siguen todos visibles",
		_muebles().values().all(func(m): return (m as Node3D).visible))

	print("")
	print("=== Confirmar sin conexion ===")
	_modo = DecoModo.new()
	get_root().add_child(_modo)
	_modo.setup(_pilot, _planeta, null)
	_modo.camara_forzada = _cam
	await process_frame
	_modo.alterna()
	_modo.inicia_colocacion("mesa")
	_mira(Vector3(0, 1.7, 2.5), Vector3(2, 0, 0))
	_modo._process(0.016)
	var envio: bool = _modo.confirma()
	comprueba("sin conexion al servidor no se queda esperando para siempre", not envio and not _modo.esperando)
	_modo.free()

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _cuenta_mallas(n: Node) -> int:
	var c := 0
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		c += (n as MeshInstance3D).mesh.get_surface_count()
	for h in n.get_children():
		c += _cuenta_mallas(h)
	return c


func _rango_limitado(n: Node) -> bool:
	if n is GeometryInstance3D:
		return (n as GeometryInstance3D).visibility_range_end > 0.0
	for h in n.get_children():
		if _rango_limitado(h):
			return true
	return false


func _material_de(n: Node) -> Material:
	if n is GeometryInstance3D and (n as GeometryInstance3D).material_overlay != null:
		return (n as GeometryInstance3D).material_overlay
	for h in n.get_children():
		var m := _material_de(h)
		if m != null:
			return m
	return null
