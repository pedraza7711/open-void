extends Node

# ============================================================
#  BAJARSE DE LA NAVE
#
#  Con la nave estacionada EN EL FONDO DEL HANGAR -no simplemente
#  posada- se puede bajar a caminar por dentro en primera persona. F para
#  bajar, F otra vez, junto a la nave, para volver a subir.
#
#  La condicion es que el ascensor haya terminado de bajar. No es un
#  capricho: si se pudiera bajar con la plataforma a medio camino, el
#  piloto se quedaria de pie sobre una plataforma que sigue moviendose
#  bajo sus pies, y la fisica del personaje no sabe nada de eso.
#
#  ES LOCAL. No hay estado nuevo en el servidor: para el, la nave sigue
#  posada, que es la verdad que importa. Nadie mas ve tu avatar todavia.
#  Cuando toque verse entre jugadores, lo que hay que replicar es la
#  posicion del piloto, no nada de esto.
#
#  Mientras se camina, los mandos de vuelo se APAGAN. Sin eso, el mismo
#  W que da un paso adelante manda acelerar a la nave, que esta a treinta
#  metros y sin nadie dentro.
# ============================================================

const PILOTO := preload("res://scripts/PilotoAPie.gd")
const HANGAR := preload("res://scripts/HangarCiudad.gd")

# A que distancia de la nave se puede volver a subir.
const ALCANCE_SUBIR := 9.0

var piloto: CharacterBody3D = null
var _main: Node = null
var _camara_nave: Camera3D = null
var _fase_prev := ""

# Donde queda el piloto cuando la plataforma se lleva la nave al almacen: junto al terminal de la bahia
# (Consola_06), fuera de la plataforma, mirando a la consola. Coordenadas del modelo del hangar.
const PUNTO_TERMINAL := Vector3(5.7, 0.95, 9.6)
const MIRA_TERMINAL := Vector3(5.7, 0.95, 12.1)

# Fases en las que el hangar esta sacando la nave del almacen: aun no se puede abordar.
const FASES_PEDIDA := ["pedida_baja", "pedida_hunde", "carga", "pedida_sube"]
# Bajando al almacen: ya no se puede abordar (se la llevaria guardada con el piloto dentro).
const FASES_GUARDANDO := ["hunde", "vuelve"]


func _ready() -> void:
	name = "ModoAPie"
	_main = get_parent()
	var red := get_node_or_null("/root/NetworkManager")
	if red != null:
		red.auth_success.connect(func(_n, _t): _resincroniza_a_pie())
		# Y cuando una peticion (decoracion, cajas) vuelve con "no estas a pie" yendo a pie.
		red.a_pie_perdido.connect(_resincroniza_a_pie)


# Cuando la plataforma empieza a hundir la nave en el almacen, el piloto sale a pie; y una nave guardada no
# se puede abordar.
func _process(_delta: float) -> void:
	var nave := _nave_local()
	if nave == null:
		_fase_prev = ""
		return
	var fase: String = str(nave.hangar_fase)
	if (fase == "hunde" and _fase_prev != "hunde") or (nave.guardada and not a_pie() and (_fase_prev == "" or _saca_pendiente)):
		# Si el hangar aun no esta montado se reintenta en los fotogramas
		# siguientes. Pasa al llegar de pasajero en la nave de otro: la propia
		# aparece guardada en este almacen (server/juego/a_bordo.js) en el mismo
		# instante en que la camara llega a la ciudad, antes de que PlanetCity
		# monte el hangar; con un solo intento el piloto se quedaba fuera.
		_saca_pendiente = not _saca_a_pie(nave) and nave.guardada
	elif not nave.guardada or a_pie():
		_saca_pendiente = false
	_fase_prev = fase
	# Red de seguridad: si por lo que sea el piloto cae bajo el suelo de la bahia, vuelve al terminal.
	if a_pie():
		var hg := _hangar(nave)
		if hg != null and hg.montado():
			var q: Vector3 = hg.to_local(piloto.global_position)
			if q.y < -1.5 and q.y > -25.0 and absf(q.x) < 16.0 and absf(q.z) < 16.0:
				var pos: Vector3 = hg.to_global(PUNTO_TERMINAL)
				piloto.aparece(pos, hg.global_transform.basis.y.normalized(), hg.to_global(MIRA_TERMINAL) - pos)


var _saca_pendiente := false

# Devuelve false si aun no se puede (el hangar de esa ciudad no esta montado).
func _saca_a_pie(nave: Node3D) -> bool:
	var hg := _hangar(nave)
	if hg == null or not hg.montado():
		return false
	var arriba: Vector3 = hg.global_transform.basis.y.normalized()
	var pos: Vector3 = hg.to_global(PUNTO_TERMINAL)
	var mira: Vector3 = hg.to_global(MIRA_TERMINAL) - pos
	if a_pie():
		# Ya estaba a pie: solo se aparta si esta sobre la plataforma, que se lo lleva.
		var p: Vector3 = hg.to_local(piloto.global_position)
		if absf(p.x) < 7.0 and absf(p.z) < 7.0:
			piloto.aparece(pos, arriba, mira)
		return true
	# Si estaba DENTRO de la nave (al entrar en la partida se aparece junto al asiento), ese interior se
	# cierra de verdad. Si se quedaba vivo de fondo, la avionica seguia prestada al piloto de dentro
	# (puntero_externo) y, al volver a abordar, ningun boton de la cabina hacia caso al raton.
	var interior = _main.get("current_hangar_node")
	if interior != null and is_instance_valid(interior):
		# Su piloto de dentro suelta el raton al borrarse (PilotFPSController._exit_tree), DESPUES de que
		# aqui se capture: a pie el raton dejaba de mover la vista. Se vuelve a capturar cuando ya no esta.
		interior.tree_exited.connect(func():
			if a_pie():
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED, CONNECT_ONE_SHOT)
		if interior.has_method("_sale_de_nave"):
			interior._sale_de_nave()
		if _main.has_method("undock_from_hangar"):
			_main.undock_from_hangar()
	piloto = PILOTO.new()
	piloto.name = "Piloto"
	_main.add_child(piloto)
	piloto.aparece(pos, arriba, mira)
	var cam_nave = _main.get("camera")
	_camara_nave = cam_nave if cam_nave != null else get_viewport().get_camera_3d()
	piloto.camara.current = true
	var red := get_node_or_null("/root/NetworkManager")
	if red != null:
		red.send_disembark(pos, mira.normalized(), arriba, HANGAR.ESCALA)
	_manda_vuelo(false)
	_avisa("Nave guardada en el hangar. Pídela en el terminal (E)")
	return true


func a_pie() -> bool:
	return is_instance_valid(piloto)


## Donde anda el piloto, para la radio de ambiente: "hangar", "ascensor" o
## "subte" (lo sabe CiudadMetro); vacio si no va a pie.
func lugar_radio() -> String:
	if not a_pie():
		return ""
	var metro := get_tree().get_first_node_in_group("metro_ciudad")
	if metro != null and metro.has_method("lugar_piloto"):
		var l: String = metro.lugar_piloto()
		if l != "":
			return l
	return "hangar"


# Si se vuelve a entrar (reinicio del servidor sin cerrar el juego) estando a
# pie en el hangar, el servidor ya no lo sabe: se le vuelve a decir.
func _resincroniza_a_pie() -> void:
	if not a_pie():
		return
	var red := get_node_or_null("/root/NetworkManager")
	if red != null:
		red.send_disembark(piloto.global_position, -piloto.global_transform.basis.z, piloto.up_direction, HANGAR.ESCALA)


func _unhandled_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey and evento.pressed and not evento.echo):
		return
	if evento.keycode != KEY_F:
		return
	get_viewport().set_input_as_handled()
	if a_pie():
		sube()
	else:
		baja()


# Si la nave esta posada en una ciudad que tiene hangar. Lo pregunta
# MainManager: el desembarco antiguo (H) construye su propio suelo plano
# y deja al piloto sobre el TERRENO, o sea 44 unidades por debajo de la
# cubierta y fuera del hangar. Donde hay hangar de verdad manda este.
func hay_hangar_de_ciudad() -> bool:
	var nave := _nave_local()
	if nave == null or not nave.is_landed or nave.landed_city_id == "":
		return false
	return _hangar(nave) != null


# Vacio si se puede bajar; si no, el motivo, ya escrito para el piloto.
func motivo_no_bajar() -> String:
	var nave := _nave_local()
	if nave == null:
		return "No hay nave"
	if not nave.is_landed or nave.landed_city_id == "":
		return "Hay que estar posado en una ciudad para bajarse"
	var hg := _hangar(nave)
	if hg == null or not hg.montado():
		return "Aqui no hay hangar"
	if nave.guardada or str(nave.hangar_fase) in ["hunde", "vuelve", "pedida_baja", "pedida_hunde", "carga", "pedida_sube"]:
		return "La nave esta guardada: pidela en el terminal"
	# Solo con el ascensor abajo del todo. A medio camino el suelo se
	# mueve bajo los pies y el personaje no lo sabe.
	var recorrido: float = (hg.ELEVADOR_ARRIBA - hg.ELEVADOR_ABAJO) * hg.ESCALA
	if hg.caida() < recorrido - 0.5:
		return "Espera a que la plataforma termine de bajar"
	return ""


# ------------------------------------------------------------
#  Bajar
# ------------------------------------------------------------

func baja() -> bool:
	var motivo := motivo_no_bajar()
	if motivo != "":
		_avisa(motivo)
		return false
	var nave := _nave_local()
	var hg := _hangar(nave)

	var arriba: Vector3 = hg.global_transform.basis.y.normalized()
	# Al lado de la nave, sobre la misma plataforma, y mirandola: asi lo
	# primero que se ve al bajar es la propia nave, que es la referencia
	# para saber donde hay que volver.
	var lado: Vector3 = hg.global_transform.basis.x.normalized()
	var pos: Vector3 = nave.global_position + lado * (4.5 * hg.ESCALA)
	# Una nave con rampa (la Freelancer, 36 de envergadura: a 4,5 de lado
	# se aparecia dentro del casco) se baja por la rampa, mirando a la nave.
	var rampa: Vector3 = nave.punto_rampa() if nave.has_method("punto_rampa") else Vector3.INF
	if rampa != Vector3.INF:
		pos = rampa + arriba * 0.5
		var hacia := nave.global_position - pos
		# aparece() mira hacia -lado: que sea hacia la nave.
		lado = -(hacia - arriba * hacia.dot(arriba)).normalized()

	piloto = PILOTO.new()
	piloto.name = "Piloto"
	_main.add_child(piloto)
	piloto.aparece(pos, arriba, -lado)

	_camara_nave = get_viewport().get_camera_3d()
	piloto.camara.current = true

	# Que otros jugadores en el mismo hangar te vean aparecer. Antes esto
	# no se mandaba: bajarse era invisible para todo el mundo menos para
	# ti mismo.
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		red.send_disembark(pos, -lado, arriba, HANGAR.ESCALA)

	_manda_vuelo(false)
	_avisa("A pie. F para volver a la nave")
	return true


# ------------------------------------------------------------
#  Subir
# ------------------------------------------------------------

func sube() -> void:
	if not a_pie():
		return
	var nave := _nave_local()
	if nave != null and str(nave.hangar_fase) in FASES_PEDIDA:
		_avisa("Espera a que la plataforma termine de subir tu nave")
		return
	if nave != null and str(nave.hangar_fase) in FASES_GUARDANDO:
		_avisa("Tu nave baja al almacén: pídela en el terminal")
		return
	if nave != null and nave.guardada:
		_avisa("Tu nave esta guardada: pidela en el terminal")
		return
	if nave != null and not _cerca_de(nave):
		_avisa("Acercate a la nave para subir")
		return

	piloto.queue_free()
	piloto = null
	var red_sube := get_node_or_null("/root/NetworkManager")
	if red_sube:
		red_sube.send_board()
	if is_instance_valid(_camara_nave):
		_camara_nave.current = true
	# Al subir, sentado a los mandos: la vista de cabina, no la de persecucion.
	var cam = _main.get("camera") if _main else null
	if cam != null and is_instance_valid(cam) and cam.has_method("pon_vista_cabina"):
		cam.current = true
		cam.pon_vista_cabina(true)
	_manda_vuelo(true)
	_avisa("")


## La linea de estado mientras se va a pie por el hangar de la ciudad: si la nave aun sube del almacen,
## o que tecla la aborda. Vacio si no toca (a bordo, o la nave sigue guardada).
func texto_estado() -> String:
	if not a_pie():
		return ""
	var nave := _nave_local()
	if nave == null or not nave.is_landed:
		return ""
	if str(nave.hangar_fase) in FASES_PEDIDA:
		return "⬆️ La plataforma sube tu nave del almacén..."
	if str(nave.hangar_fase) in FASES_GUARDANDO and not nave.guardada:
		return "⬇️ El hangar guarda tu nave en el almacén..."
	if nave.guardada:
		return ""
	if _cerca_de(nave):
		return "🚀 [F] Abordar la nave"
	return "🚀 Tu nave te espera en la plataforma | Acércate y pulsa [F] para abordar"


# Junto a la nave: cerca de su centro o, en las que tienen rampa (Freelancer, 36 de envergadura), de la rampa.
func _cerca_de(nave: Node3D) -> bool:
	var alcance := Ajustes.f("subir_nave_alcance", ALCANCE_SUBIR) * HANGAR.ESCALA
	if piloto.global_position.distance_to(nave.global_position) <= alcance:
		return true
	var rampa: Vector3 = nave.punto_rampa() if nave.has_method("punto_rampa") else Vector3.INF
	return rampa != Vector3.INF and piloto.global_position.distance_to(rampa) <= alcance


# ------------------------------------------------------------

# Los mandos de vuelo y la camara de la nave se apagan a la vez: la
# camara orbital sigue a la nave y, si se quedara encendida, seguiria
# capturando el raton y girando el encuadre mientras se camina.
func _manda_vuelo(encendido: bool) -> void:
	var fc = _main.get("flight_controls") if _main else null
	if fc != null and is_instance_valid(fc) and fc.has_method("set_flight_enabled"):
		fc.set_flight_enabled(encendido)
	var cam = _main.get_node_or_null("CameraOrbit") if _main else null
	if cam != null:
		cam.set_process(encendido)
		cam.set_process_unhandled_input(encendido)
	# A pie el raton se captura siempre: es una vista en primera persona.
	# A bordo se suelta, como al sentarse desde el interior (HangarInterior):
	# con el raton capturado la avionica no señala nada y ningun boton de la
	# cabina responde.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if encendido else Input.MOUSE_MODE_CAPTURED


func _nave_local() -> Node3D:
	if _main == null:
		return null
	var red := get_node_or_null("/root/NetworkManager")
	if red == null:
		return null
	var n = _main.active_ships.get(red.local_player_id)
	return n if (n != null and is_instance_valid(n)) else null


func _hangar(nave: Node3D) -> Node3D:
	var planeta = nave._busca_planeta()
	if planeta == null:
		return null
	var ciudades = planeta.find_child("Ciudades", true, false)
	if ciudades == null or not ciudades.has_method("hangar_de"):
		return null
	return ciudades.hangar_de(nave.landed_city_id)


func _avisa(texto: String) -> void:
	var etiqueta = _main.get("hud_label") if _main else null
	if etiqueta != null and is_instance_valid(etiqueta):
		etiqueta.text = texto
	elif texto != "":
		print("[a pie] ", texto)
