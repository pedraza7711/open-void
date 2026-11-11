extends SceneTree

# LA LISTA SOLO APUNTA A SITIOS A LOS QUE SE PUEDE IR
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/eventos_lista.gd
#
# La lista de eventos abiertos lleva distancia y flecha, o sea que es un
# INDICADOR DE RUMBO. Lo que no puede hacer es mandar al piloto a un sitio
# donde ya no hay nada: se vio jugando, con "Agua Pesada (veta agotada) ·
# 76 m · ←" apuntando a un cinturon que la flota ya se habia llevado.
#
# Un evento sigue VIVO bastante despues de eso -el precio tarda horas en
# recuperarse- asi que "vivo" y "se puede ir" no son lo mismo, y aqui se
# comprueba que la lista use el segundo.
#
# Se prueba contra el NetworkManager de verdad, no contra una copia de su
# logica: se instancia el guion sin meterlo en el arbol, asi que no se
# conecta a ningun sitio.

const RED = preload("res://scripts/NetworkManager.gd")

var fallos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func evento(id: String, restante: float, minutos: float) -> Dictionary:
	var ahora := Time.get_unix_time_from_system() * 1000.0
	return {
		"id": id, "tipo": "descubrimiento", "recurso": "Agua Pesada",
		"ciudad": "Astillero Gamma", "x": 100.0, "y": 0.0, "z": 0.0,
		"hasta": ahora + minutos * 60000.0,
		"volumen": 270.0, "restante": restante,
		"resto": restante / 270.0,
		"texto": "Veta de prueba.",
	}


func _initialize() -> void:
	var red = RED.new()

	print("--- Lo que entra en la lista ---")
	red.eventos_activos = []
	red._anota_evento(evento("vivo", 168.0, 60.0))
	comprueba("una veta con mineral entra", red.eventos_abiertos().size() == 1)

	# Se mira la lista POR DENTRO, no lo que devuelve eventos_abiertos():
	# hay dos guardas -una al anotar y otra al leer- y con la de fuera basta
	# para que el resultado salga bien. Si el banco solo mira el resultado,
	# quitar la de dentro no lo despierta y la lista se llena de basura que
	# nadie ve hasta que un dia se lee sin filtrar.
	red._anota_evento(evento("agotada", 0.0, 60.0))
	comprueba("una veta agotada NO entra, aunque le quede tiempo",
		red.eventos_activos.size() == 1,
		str(red.eventos_activos.size()) + " anotados")

	red._anota_evento(evento("vencida", 200.0, -5.0))
	comprueba("ni una cuya ventana ya vencio, aunque le quede mineral",
		red.eventos_activos.size() == 1,
		str(red.eventos_activos.size()) + " anotados")

	print("")
	print("--- Y lo que sale de ella ---")
	# El caso de verdad: estaba en la lista y la flota se la llevo. Es lo
	# que llega en el siguiente s_eventos.
	red.eventos_activos = [evento("vivo", 168.0, 60.0)]
	comprueba("estaba", red.eventos_abiertos().size() == 1)
	red.eventos_activos = [evento("vivo", 0.0, 60.0)]
	comprueba("y en cuanto se agota, se va", red.eventos_abiertos().size() == 0,
		str(red.eventos_abiertos().size()) + " en la lista")

	print("")
	print("--- La ultima unidad no es cero ---")
	# Una veta grande con una sola unidad dentro da 0,0% al redondear. Si
	# la lista mirase el porcentaje en vez de las unidades, esa veta
	# desapareceria del radar teniendo todavia mineral.
	var casi := evento("casi", 1.0, 60.0)
	casi["volumen"] = 18000.0
	casi["resto"] = 0.0
	red.eventos_activos = [casi]
	comprueba("con una unidad dentro sigue siendo un destino",
		red.eventos_abiertos().size() == 1,
		"resto redondeado " + str(casi["resto"]))

	print("")
	print("--- Un servidor viejo no rompe nada ---")
	var antiguo := {
		"id": "antiguo", "tipo": "escasez", "recurso": "Pyroxeres",
		"ciudad": "Puerto Delta", "x": 0.0, "y": 0.0, "z": 0.0,
		"hasta": Time.get_unix_time_from_system() * 1000.0 + 600000.0,
	}
	red.eventos_activos = []
	red._anota_evento(antiguo)
	comprueba("sin los campos nuevos se da por entero, como antes",
		red.eventos_abiertos().size() == 1)

	red.free()
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
