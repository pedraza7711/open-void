extends SceneTree

# LA TABLA DE MODELOS
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/modelos_nave.gd
#
# El servidor manda una cadena -"minero_ligero"- y el cliente la traduce a
# malla y colores. Lo que se prueba aqui es lo que rompe esa traduccion:
#
#   - que un modelo DESCONOCIDO no deje una nave sin dibujar. Pasara: el
#     dia que el servidor añada un oficio y este cliente vaya una version
#     por detras. La nave tiene que salir como cualquier otra, no faltar.
#   - que pedir una malla que no existe devuelva vacio y no una ruta rota.
#     Hoy NINGUNA fila tiene malla, asi que este es el camino que se
#     recorre siempre y el que tiene que estar bien.
#   - y que ShipController siga leyendo el `modelo` del servidor, que es el
#     cable entero: sin esa linea la tabla es correcta y no la usa nadie.

const MODELOS = preload("res://scripts/ModelosNave.gd")

var fallos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _initialize() -> void:
	print("--- Las filas que hay ---")
	# TODAS las filas, no una lista escrita a mano: una fila nueva sin color
	# o sin escala se dibuja mal y nadie se entera hasta verlo en el juego.
	for clave in MODELOS.MODELOS.keys():
		var f: Dictionary = MODELOS.de(clave)
		comprueba("%s esta en la tabla" % clave, not f.is_empty())
		comprueba("  y trae color de casco", f.has("casco") and f["casco"] is Color)
		comprueba("  y contraluz, que es lo que se ve de lejos",
			f.has("contraluz") and f["contraluz"] is Color)
		comprueba("  y una escala razonable",
			MODELOS.escala_de(clave) > 0.3 and MODELOS.escala_de(clave) < 3.0,
			"%.2f" % MODELOS.escala_de(clave))

	# Un minero y un carguero no pueden parecer lo mismo: el color es hoy
	# la unica forma de distinguirlos, porque malla no hay.
	comprueba("un minero y un carguero no se ven igual",
		MODELOS.de("minero_ligero")["contraluz"]
			!= MODELOS.de("carguero_pesado")["contraluz"])
	# Y ninguno puede parecerse al rojo de los piratas, que significa "esto
	# te dispara".
	var pirata := Color(0.85, 0.40, 0.30)
	for clave in ["minero_ligero", "carguero_pesado"]:
		var c: Color = MODELOS.de(clave)["contraluz"]
		var d: float = absf(c.r - pirata.r) + absf(c.g - pirata.g) + absf(c.b - pirata.b)
		comprueba("%s no se confunde con un pirata" % clave, d > 0.45,
			"distancia de color %.2f" % d)

	print("")
	print("--- Lo que no esta ---")
	comprueba("un modelo desconocido no revienta: devuelve vacio",
		MODELOS.de("remolcador_del_futuro").is_empty())
	comprueba("y sin modelo tampoco", MODELOS.de("").is_empty())
	comprueba("su escala es la normal, asi la nave se dibuja igual",
		MODELOS.escala_de("remolcador_del_futuro") == 1.0)
	comprueba("y no pide ninguna malla",
		MODELOS.malla_de("remolcador_del_futuro") == "")

	print("")
	print("--- Pedir mallas ---")
	var sin_malla := true
	for clave in MODELOS.MODELOS.keys():
		if MODELOS.malla_de(str(clave)) != "":
			sin_malla = false
	comprueba("hoy ninguna fila tiene malla y se usa el casco generado",
		sin_malla)

	# Los dos bandos armados tienen que distinguirse entre ellos, que es de
	# lo que depende saber si lo que se acerca va a disparar.
	comprueba("un guardia no se ve como un pirata",
		MODELOS.de("guardia")["contraluz"] != MODELOS.de("pirata")["contraluz"])
	comprueba("una lista de rutas que no existen no devuelve una ruta rota",
		MODELOS.primera_existente(["res://no_existe.glb", "res://tampoco.glb"]) == "")
	# Y el mecanismo de verdad: con un archivo que SI esta, lo encuentra.
	# Es lo que pasara el dia que se añada el .glb del minero.
	var real := "res://scripts/ModelosNave.gd"
	comprueba("pero con una que si existe, la encuentra",
		MODELOS.primera_existente(["res://no_existe.glb", real]) == real)

	print("")
	print("--- El cable con la nave ---")
	var guion := load("res://scripts/ShipController.gd")
	var texto := FileAccess.get_file_as_string("res://scripts/ShipController.gd")
	comprueba("ShipController carga", guion != null)
	comprueba("y lee el modelo que manda el servidor",
		texto.contains("datos.get(\"modelo\""))
	comprueba("y pregunta a la tabla por su color",
		texto.contains("MODELOS.de(modelo_nave)"))
	comprueba("y le pide la malla, para el dia que la haya",
		texto.contains("MODELOS.malla_de(modelo_nave)"))

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
