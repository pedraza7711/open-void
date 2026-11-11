extends SceneTree

# EL MOVIMIENTO DE CABEZA:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/cabeceo.gd
#
# Un efecto de camara no se puede juzgar en una captura -es movimiento- y
# escucharlo tampoco vale. Lo que si se puede es medirlo: que responda al
# lado correcto, que no se pase de los topes, que vuelva al reposo y que
# no dependa de los fotogramas por segundo.
#
# Esto ultimo es lo que mas se rompe sin avisar: un `lerp(x, obj, k*delta)`
# da resultados distintos a 30 y a 144 fps, asi que el efecto se siente
# de una manera en la maquina del que lo programa y de otra en la del que
# juega, y nadie lo relaciona nunca con el codigo.

const Cabeceo = preload("res://scripts/Cabeceo.gd")

var fallos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


# Corre `segundos` con una entrada fija, a `fps` fotogramas por segundo.
# Las entradas van NORMALIZADAS: 1 es la maniobra mas fuerte del vehiculo.
func corre(c, segundos: float, acel: Vector3, guinada: float,
		fps: float = 60.0, escala: float = 1.0) -> void:
	var dt := 1.0 / fps
	for i in range(int(segundos * fps)):
		c.actualiza(dt, acel, guinada, escala)


func _initialize() -> void:
	print("--- En reposo no se mueve ---")
	var c = Cabeceo.new()
	corre(c, 2.0, Vector3.ZERO, 0.0)
	comprueba("quieto es quieto", c.desplazamiento.length() < 0.0001
		and c.giro.length() < 0.0001,
		"desp %.5f giro %.5f" % [c.desplazamiento.length(), c.giro.length()])

	print("")
	print("--- Acelerar echa la cabeza atras ---")
	c = Cabeceo.new()
	corre(c, 2.0, Vector3(0.0, 0.0, 1.0), 0.0)
	comprueba("acelerando, la cabeza se queda atras", c.desplazamiento.z < -0.01,
		"z = %.4f" % c.desplazamiento.z)
	comprueba("y la barbilla sube", c.giro.x > 0.001,
		"cabeceo = %.4f rad" % c.giro.x)
	# Frenar hace lo contrario. Si no, el efecto seria un desplazamiento
	# fijo y no una reaccion.
	var atras: float = c.desplazamiento.z
	corre(c, 2.0, Vector3(0.0, 0.0, -1.0), 0.0)
	comprueba("frenando, se va hacia delante", c.desplazamiento.z > 0.01,
		"de %.4f a %.4f" % [atras, c.desplazamiento.z])

	print("")
	print("--- Virar la escora hacia fuera y la inclina hacia dentro ---")
	c = Cabeceo.new()
	# Guiñada positiva: giro alrededor de la vertical hacia la izquierda.
	corre(c, 2.0, Vector3.ZERO, 1.0)
	comprueba("se va al exterior de la curva", c.desplazamiento.x > 0.01,
		"x = %.4f" % c.desplazamiento.x)
	comprueba("y se inclina hacia dentro", c.giro.z < -0.001,
		"alabeo = %.4f rad" % c.giro.z)
	# Y al otro lado, al reves.
	var fuera: float = c.desplazamiento.x
	corre(c, 2.0, Vector3.ZERO, -1.0)
	comprueba("virando al otro lado, al reves", c.desplazamiento.x < -0.01,
		"de %.4f a %.4f" % [fuera, c.desplazamiento.x])

	print("")
	print("--- Vuelve al reposo ---")
	corre(c, 4.0, Vector3.ZERO, 0.0)
	comprueba("sin entrada, la cabeza vuelve al centro",
		c.desplazamiento.length() < 0.002 and c.giro.length() < 0.002,
		"desp %.5f giro %.5f" % [c.desplazamiento.length(), c.giro.length()])

	print("")
	print("--- Los topes aguantan una barbaridad ---")
	c = Cabeceo.new()
	# Mil veces mas de lo que da el juego: un choque, un cambio de
	# sistema, un fotograma perdido.
	corre(c, 3.0, Vector3(900.0, -900.0, 900.0), 900.0)
	var peor: float = maxf(maxf(absf(c.desplazamiento.x), absf(c.desplazamiento.y)),
		absf(c.desplazamiento.z))
	comprueba("el ojo no se sale del casco", peor <= Cabeceo.TOPE_DESP * 1.6 + 0.0001,
		"%.4f, tope %.4f" % [peor, Cabeceo.TOPE_DESP * 1.6])
	var peor_g: float = maxf(maxf(absf(c.giro.x), absf(c.giro.y)), absf(c.giro.z))
	comprueba("ni la cabeza se descoyunta", peor_g <= Cabeceo.TOPE_GIRO * 1.6 + 0.0001,
		"%.4f rad, tope %.4f" % [peor_g, Cabeceo.TOPE_GIRO * 1.6])
	comprueba("y no hay infinitos ni nanes",
		is_finite(c.desplazamiento.length()) and is_finite(c.giro.length()))

	print("")
	print("--- El mismo efecto a 30 y a 144 fotogramas ---")
	# Con un muelle de verdad esto sale solo; con un lerp por delta, no.
	var lento = Cabeceo.new()
	var rapido = Cabeceo.new()
	corre(lento, 1.0, Vector3(0.0, 0.0, 0.75), 0.6, 30.0)
	corre(rapido, 1.0, Vector3(0.0, 0.0, 0.75), 0.6, 144.0)
	var dif: float = (lento.desplazamiento - rapido.desplazamiento).length()
	comprueba("mismo desplazamiento", dif < 0.004,
		"a 30 fps %s, a 144 %s, difieren %.5f" % [
			str(lento.desplazamiento.snapped(Vector3.ONE * 0.0001)),
			str(rapido.desplazamiento.snapped(Vector3.ONE * 0.0001)), dif])
	var dif_g: float = (lento.giro - rapido.giro).length()
	comprueba("y misma inclinacion", dif_g < 0.004, "difieren %.5f" % dif_g)

	print("")
	print("--- Se pasa un poco y vuelve, que es lo que hace una cabeza ---")
	c = Cabeceo.new()
	var maximo := 0.0
	var dt := 1.0 / 120.0
	for i in range(120):
		c.actualiza(dt, Vector3(0.0, 0.0, 1.0), 0.0)
		maximo = minf(maximo, c.desplazamiento.z)
	# El reposo del muelle con esa entrada.
	var reposo: float = c.desplazamiento.z
	comprueba("se pasa del reposo antes de asentarse", maximo < reposo - 0.0005,
		"maximo %.4f, reposo %.4f" % [maximo, reposo])

	print("")
	print("--- asienta() deja la cabeza quieta ---")
	c.asienta()
	comprueba("de golpe, sin sacudida",
		c.desplazamiento == Vector3.ZERO and c.giro == Vector3.ZERO)

	print("")
	print("--- La escala del mundo ---")
	# El piloto a pie vive en un hangar escalado 1,8: su cabeza tiene que
	# moverse en la misma proporcion o el efecto se pierde.
	var normal = Cabeceo.new()
	var grande = Cabeceo.new()
	corre(normal, 2.0, Vector3(0.0, 0.0, 1.0), 0.0, 60.0, 1.0)
	corre(grande, 2.0, Vector3(0.0, 0.0, 1.0), 0.0, 60.0, 1.8)
	comprueba("se mueve en proporcion al mundo",
		absf(grande.desplazamiento.z / minf(normal.desplazamiento.z, -0.0001) - 1.8) < 0.05,
		"%.4f frente a %.4f" % [grande.desplazamiento.z, normal.desplazamiento.z])

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
