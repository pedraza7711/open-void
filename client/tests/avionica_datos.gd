extends SceneTree

# LOS INSTRUMENTOS DICEN LA VERDAD:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/avionica_datos.gd
#
# Una pantalla bonita con un numero mal calculado es peor que no tener
# pantalla: el piloto se la cree. Los tres numeros que hay que calcular
# -cabeceo, alabeo y rumbo- son ademas los tres que pueden salir con el
# signo cambiado sin que nada falle, y en una captura no se distingue un
# horizonte que gira al derecho de uno que gira al reves.
#
# Se prueba en varios puntos de la esfera. En el polo, "arriba del
# mundo" y "arriba del planeta" son lo mismo, asi que un instrumento
# atado al +Y del mundo acertaria alli y fallaria en todas partes.

const ESCENA := "res://scenes/Ship.tscn"

var fallos := 0
var _paso := 0
var _nave: Node3D = null
var _planeta: Node3D = null


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	_planeta = Node3D.new()
	get_root().add_child(_planeta)
	_nave = (load(ESCENA) as PackedScene).instantiate()
	get_root().add_child(_nave)
	_nave.setup("p1", "Prueba", true)
	_nave._planeta_actitud = _planeta


# Coloca la nave con una actitud conocida y devuelve lo que leen los
# instrumentos. `arriba` es la vertical local; `morro` hacia donde
# apunta; `alabeo` cuanto se tuerce sobre su propio eje.
func _lee(arriba: Vector3, morro: Vector3, alabeo_grados: float) -> Dictionary:
	var a := arriba.normalized()
	var m := (morro - a * morro.dot(a))
	if m.length_squared() < 0.000001:
		m = Vector3.FORWARD
	m = m.normalized()
	# Alabear es girar la vertical de la nave alrededor del morro.
	#
	# El signo es el del SERVIDOR -su rotZ-: positivo cuando la vertical
	# de la nave se inclina hacia su DERECHA, que es escorar a la
	# izquierda. Ojo con darlo por hecho al reves: el instrumento se ve
	# igual de bien en una foto y el horizonte gira al contrario.
	var arriba_nave := a.rotated(m, deg_to_rad(alabeo_grados))
	# La X de la nave es su lado IZQUIERDO: sale de arriba.cross(morro).
	_nave.visual_pivot.global_transform = Transform3D(
		Basis(arriba_nave.cross(m).normalized(), arriba_nave, m), Vector3.ZERO)
	_nave.arriba_servidor = a
	return _nave._datos_avionica()


func _process(_d: float) -> bool:
	_paso += 1
	if _paso < 2:
		return false

	# Verticales de prueba. El eje del planeta de mentira es su +Y.
	var casos := [
		["polo", Vector3(0, 1, 0)],
		["ecuador", Vector3(1, 0.02, 0)],
		["media latitud", Vector3(0.42, 0.68, -0.60)],
	]

	for caso in casos:
		var arriba: Vector3 = (caso[1] as Vector3).normalized()
		print("")
		print("--- ", caso[0], " ---")

		# Norte local: el eje del planeta tumbado sobre el plano del suelo.
		var polo := _planeta.global_transform.basis.y.normalized()
		var norte := polo - arriba * polo.dot(arriba)
		if norte.length_squared() < 0.000001:
			print("   (encima del polo: aqui el rumbo no existe)")
			norte = Vector3.ZERO
		else:
			norte = norte.normalized()

		# --- A nivel ---
		var d: Dictionary = _lee(arriba, norte if norte != Vector3.ZERO else Vector3.FORWARD, 0.0)
		comprueba("a nivel, sin cabeceo", absf(float(d["cabeceo"])) < 0.05,
			"%.3f" % float(d["cabeceo"]))
		comprueba("a nivel, sin alabeo", absf(float(d["alabeo"])) < 0.05,
			"%.3f" % float(d["alabeo"]))

		# --- Morro arriba ---
		# Se levanta el morro 20 grados sobre el plano del suelo.
		var base_m: Vector3 = norte if norte != Vector3.ZERO else Vector3.FORWARD
		var morro_arriba := (base_m * cos(deg_to_rad(20.0)) + arriba * sin(deg_to_rad(20.0)))
		var d2: Dictionary = _lee(arriba, morro_arriba, 0.0)
		# Ojo: _lee tumba el morro sobre el plano, asi que hay que medirlo
		# poniendo la base a mano.
		_nave.visual_pivot.global_transform = Transform3D(
			Basis(arriba.cross(morro_arriba).normalized(),
				morro_arriba.cross(arriba.cross(morro_arriba).normalized()).normalized(),
				morro_arriba.normalized()), Vector3.ZERO)
		_nave.arriba_servidor = arriba
		d2 = _nave._datos_avionica()
		comprueba("morro arriba, cabeceo positivo",
			absf(float(d2["cabeceo"]) - 20.0) < 0.5,
			"%.2f grados" % float(d2["cabeceo"]))

		# --- Alabeo a la derecha ---
		var d3: Dictionary = _lee(arriba, base_m, 25.0)
		comprueba("la vertical inclinada a su derecha da alabeo positivo",
			absf(float(d3["alabeo"]) - 25.0) < 0.5,
			"%.2f grados" % float(d3["alabeo"]))
		var d4: Dictionary = _lee(arriba, base_m, -25.0)
		comprueba("y al otro lado, negativo",
			absf(float(d4["alabeo"]) + 25.0) < 0.5,
			"%.2f grados" % float(d4["alabeo"]))

		# --- Rumbo ---
		if norte != Vector3.ZERO:
			var este := norte.cross(arriba).normalized()
			var d5: Dictionary = _lee(arriba, norte, 0.0)
			comprueba("mirando al norte, rumbo 0",
				minf(float(d5["rumbo"]), 360.0 - float(d5["rumbo"])) < 0.5,
				"%.2f" % float(d5["rumbo"]))
			var d6: Dictionary = _lee(arriba, este, 0.0)
			comprueba("mirando al este, rumbo 90",
				absf(float(d6["rumbo"]) - 90.0) < 0.5, "%.2f" % float(d6["rumbo"]))
			var d7: Dictionary = _lee(arriba, -norte, 0.0)
			comprueba("mirando al sur, rumbo 180",
				absf(float(d7["rumbo"]) - 180.0) < 0.5, "%.2f" % float(d7["rumbo"]))
			var d8: Dictionary = _lee(arriba, -este, 0.0)
			comprueba("mirando al oeste, rumbo 270",
				absf(float(d8["rumbo"]) - 270.0) < 0.5, "%.2f" % float(d8["rumbo"]))

	# --- El radar no puede salir en espejo ---
	#
	# Es el fallo que ya se pago una vez con el radar del HUD: con el
	# producto vectorial al reves, un contacto a la derecha se dibuja a la
	# izquierda. No da ningun error, se ve perfecto, y manda al piloto al
	# lado contrario.
	print("")
	print("--- El radar no sale en espejo ---")
	var arriba := Vector3(0.42, 0.68, -0.60).normalized()
	var eje := Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT
	var der0 := eje.cross(arriba).normalized()
	var morro := arriba.cross(der0).normalized()
	var derecha := morro.cross(arriba).normalized()

	_nave.arriba_servidor = arriba
	_nave.global_position = Vector3.ZERO
	_nave.visual_pivot.global_transform = Transform3D(
		Basis(arriba.cross(morro).normalized(), arriba, morro), Vector3.ZERO)

	# Un contacto de mentira colgado del arbol, que es de donde los saca.
	var otra := (load(ESCENA) as PackedScene).instantiate()
	get_root().add_child(otra)
	otra.setup("p2", "Contacto", false)
	_nave.player_id = "p1"

	# Se le pasa la lista a mano: montar un MainManager entero para dos
	# comprobaciones de geometria seria pagar de mas.
	var falso := Node.new()
	falso.name = "Main"
	falso.set_script(preload("res://tests/apoyo_main.gd"))
	get_root().add_child(falso)
	falso.active_ships = {"p2": otra}

	otra.global_position = derecha * 3000.0
	var c: Array = _nave._contactos_radar(arriba, morro)
	comprueba("un contacto a su DERECHA sale a la derecha",
		c.size() == 1 and float(c[0]["x"]) > 0.2,
		"x = %.3f" % (float(c[0]["x"]) if c.size() > 0 else 0.0))

	otra.global_position = morro * 3000.0
	c = _nave._contactos_radar(arriba, morro)
	comprueba("uno DELANTE sale arriba",
		c.size() == 1 and float(c[0]["y"]) > 0.2,
		"y = %.3f" % (float(c[0]["y"]) if c.size() > 0 else 0.0))

	# --- Y los EVENTOS salen en el radar ---
	#
	# Un cinturon esta a decenas de kilometros y el radar llega a nueve:
	# va a salir SIEMPRE fuera de alcance, marcado en el borde. Que
	# aparezca es justo lo que convierte la noticia en algo a lo que se
	# puede ir, asi que hay que comprobar que llega hasta ahi.
	var red := get_root().get_node_or_null("NetworkManager")
	if red != null:
		red.eventos_activos = [{
			"id": "ev_1", "tipo": "descubrimiento", "recurso": "Pyroxeres",
			"hasta": (Time.get_unix_time_from_system() + 3600.0) * 1000.0,
			"x": derecha.x * 40000.0, "y": derecha.y * 40000.0,
			"z": derecha.z * 40000.0,
		}]
	var ce: Array = _nave._contactos_radar(arriba, morro)
	var eventos := ce.filter(func(c): return str(c["tipo"]) == "evento")
	comprueba("el evento sale en el radar", eventos.size() == 1,
		"%d de %d contactos" % [eventos.size(), ce.size()])
	comprueba("y hacia el lado correcto",
		eventos.size() > 0 and float(eventos[0]["x"]) > 1.0,
		"x = %.2f (fuera de alcance, que es lo normal)"
			% (float(eventos[0]["x"]) if eventos.size() > 0 else 0.0))
	if red != null:
		# Uno caducado no puede seguir marcando: mandaria al piloto a un
		# sitio donde ya no hay nada.
		red.eventos_activos = [{
			"id": "ev_2", "tipo": "descubrimiento", "recurso": "Pyroxeres",
			"hasta": (Time.get_unix_time_from_system() - 60.0) * 1000.0,
			"x": 1000.0, "y": 0.0, "z": 0.0,
		}]
		var ce2: Array = _nave._contactos_radar(arriba, morro)
		comprueba("un evento caducado ya no marca",
			ce2.filter(func(c): return str(c["tipo"]) == "evento").is_empty())
		red.eventos_activos = []

	otra.global_position = -derecha * 3000.0 + arriba * 800.0
	c = _nave._contactos_radar(arriba, morro)
	comprueba("uno a su IZQUIERDA y por ARRIBA",
		c.size() == 1 and float(c[0]["x"]) < -0.2 and float(c[0]["alto"]) > 700.0,
		"x = %.3f, alto = %.0f" % [float(c[0]["x"]), float(c[0]["alto"])])

	# --- Y que los campos que las pantallas leen esten todos ---
	print("")
	print("--- El estado llega entero ---")
	var d: Dictionary = _nave._datos_avionica()
	for k in ["velocidad", "altura", "cabeceo", "alabeo", "rumbo", "casco",
			"escudo", "blindaje", "capacitor", "bodega", "usado", "capacidad",
			"creditos", "sitio", "objetivo", "distancia", "posada", "subiendo",
			"posando", "puede_posar", "en_atmosfera", "perdida",
			"contactos", "rango"]:
		if not d.has(k):
			comprueba("falta el campo '%s'" % k, false)
	comprueba("estan los 24 campos que dibujan las pantallas", d.size() >= 24,
		"%d campos" % d.size())

	# --- Las pantallas miran al piloto ---
	#
	# El ojo es el ORIGEN de la geometria de la cabina, asi que "mirar al
	# piloto" es que la normal de cada cristal apunte al origen.
	print("")
	print("--- La avionica rodea al piloto ---")
	var interior = load("res://scripts/CockpitInterior.gd")
	var plana: Basis = interior._salpicadero_base() 		* Basis(Vector3(1.0, 0.0, 0.0), -PI * 0.5) 		* Basis(Vector3(0.0, 0.0, 1.0), PI)
	var anterior := -1.0
	var orden_ok := true
	for p in interior.pantallas():
		var centro: Vector3 = p["centro"]
		var base: Basis = p["base"]
		var al_ojo := (-centro).normalized()
		var ang_girada := rad_to_deg(acos(clampf(base.z.dot(al_ojo), -1.0, 1.0)))
		var ang_plana := rad_to_deg(acos(clampf(plana.z.dot(al_ojo), -1.0, 1.0)))
		var apartada := absf(centro.dot(interior._salpicadero_base().x))

		comprueba("%s: mira mas al piloto que tumbada" % p["modo"],
			ang_girada < ang_plana - 0.5,
			"%.1f grados de desvio, tumbada %.1f" % [ang_girada, ang_plana])
		# Y sin pasarse: una pantalla casi de canto se lee peor que
		# tumbada, que es lo contrario de lo que se busca.
		comprueba("%s: y no se queda de canto" % p["modo"], ang_girada < 62.0,
			"%.1f grados" % ang_girada)
		# El "arriba" de la pantalla no puede ladearse: un horizonte
		# artificial escorado por su propio soporte seria peor que no
		# tenerlo.
		# Ojo con como se mide: comparar el "arriba" de la pantalla con el
		# de la version tumbada a secas da 12 grados en las de los
		# extremos, y no es ladeo, es la propia inclinacion del panel.
		# Lo que no puede haber es giro ALREDEDOR DE LA NORMAL, asi que la
		# referencia hay que tumbarla antes sobre el plano del cristal.
		var ref := plana.y - base.z * plana.y.dot(base.z)
		var ladeo := 0.0
		if ref.length_squared() > 0.000001:
			ladeo = rad_to_deg(acos(clampf(base.y.dot(ref.normalized()), -1.0, 1.0)))
		comprueba("%s: los instrumentos no se ladean" % p["modo"], ladeo < 0.5,
			"%.2f grados de giro sobre la normal" % ladeo)
		# NINGUN CANTO POR DEBAJO DE LA TAPA.
		#
		# Es el fallo que se vio jugando: inclinada sobre su centro, la
		# mitad de cerca del piloto se hunde en el tablero y la tapa la
		# oculta. En una captura de frente al tablero no se nota nada.
		var arriba_tapa: Vector3 = interior._salpicadero_base().y
		var tapa: float = interior._sobre_salpicadero(
			Vector3(0.0, interior.TAPA_TABLERO, 0.0)).dot(arriba_tapa)
		var mas_baja := INF
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var esquina: Vector3 = centro 					+ base.x * (sx * float(p["ancho"]) * 0.5) 					+ base.y * (sy * float(p["alto"]) * 0.5)
				mas_baja = minf(mas_baja, esquina.dot(arriba_tapa))
		comprueba("%s: no se hunde en el tablero" % p["modo"],
			mas_baja >= tapa - 0.001,
			"su canto mas bajo queda a %+.4f de la tapa" % (mas_baja - tapa))

		# Cuanto mas apartada del centro, mas girada.
		if anterior >= 0.0 and apartada > 0.2:
			if ang_plana - ang_girada < anterior - 0.5:
				orden_ok = false
		anterior = ang_plana - ang_girada
	comprueba("las de los extremos giran mas que las del centro", orden_ok)

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
	return true
