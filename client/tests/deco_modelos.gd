extends SceneTree

# LOS MODELOS DE DECORACION COINCIDEN CON SU CATALOGO
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/deco_modelos.gd
#
# El servidor valida cada colocacion con las medidas de
# server/catalogo_decoracion.json, y el cliente dibuja el GLB. Si el
# modelo importado no mide lo que dice el catalogo -o esta girado, o
# mirando para otro lado-, un mueble "cabe" en el papel y se ve
# atravesando la pared, o al reves.
#
# Por cada pieza se carga el GLB REAL que usa el juego, se calcula su caja
# y se compara: ancho a lo largo de X, fondo a lo largo de Z y alto en Y.
# Las piezas de pared tienen ademas que tener su espalda en z=0 y salir
# hacia -Z, que es hacia donde mira el frente de todo modelo.

var fallos := 0
var avisos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if not cond:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


func _aabb(n: Node, acumulada: Transform3D, caja: Array) -> void:
	var t := acumulada
	if n is Node3D:
		t = acumulada * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var a := (n as MeshInstance3D).mesh.get_aabb()
		for i in range(8):
			var p := t * a.get_endpoint(i)
			if caja.is_empty():
				caja.append(p)
				caja.append(p)
			else:
				caja[0] = Vector3(minf(caja[0].x, p.x), minf(caja[0].y, p.y), minf(caja[0].z, p.z))
				caja[1] = Vector3(maxf(caja[1].x, p.x), maxf(caja[1].y, p.y), maxf(caja[1].z, p.z))
	for h in n.get_children():
		_aabb(h, t, caja)


func _initialize() -> void:
	var ruta := ProjectSettings.globalize_path("res://").path_join("../server/catalogo_decoracion.json")
	var f := FileAccess.open(ruta, FileAccess.READ)
	if f == null:
		print("  MAL  no se pudo leer ", ruta)
		quit(1)
		return
	var datos = JSON.parse_string(f.get_as_text())
	var lista: Array = datos["objetos"]
	print("piezas en el catalogo: ", lista.size())

	var cargadas := 0
	var descentradas: Array = []
	for e in lista:
		var id := str(e["id"])
		var modelo := str(e["modelo"])
		if not ResourceLoader.exists(modelo):
			comprueba(id + ": el modelo existe e esta importado", false, modelo)
			continue
		var escena := load(modelo) as PackedScene
		if escena == null:
			comprueba(id + ": el modelo carga", false, modelo)
			continue
		var raiz := escena.instantiate()
		cargadas += 1
		var caja: Array = []
		_aabb(raiz, Transform3D.IDENTITY, caja)
		if caja.is_empty():
			comprueba(id + ": tiene malla", false)
			raiz.free()
			continue
		var mn: Vector3 = caja[0]
		var mx: Vector3 = caja[1]
		var ancho := mx.x - mn.x
		var fondo := mx.z - mn.z
		var alto := mx.y
		var tol := 0.02
		comprueba(id + ": ancho", absf(ancho - float(e["ancho"])) <= tol,
			"modelo %.3f catalogo %.3f" % [ancho, float(e["ancho"])])
		comprueba(id + ": fondo", absf(fondo - float(e["fondo"])) <= tol,
			"modelo %.3f catalogo %.3f" % [fondo, float(e["fondo"])])
		comprueba(id + ": alto", absf(alto - float(e["alto"])) <= tol,
			"modelo %.3f catalogo %.3f" % [alto, float(e["alto"])])
		comprueba(id + ": elevacion", absf(mn.y - float(e.get("elevacion", 0.0))) <= tol,
			"modelo %.3f catalogo %.3f" % [mn.y, float(e.get("elevacion", 0.0))])
		if str(e["montaje"]) == "pared":
			# Espalda en z=0 y saliendo hacia -Z.
			comprueba(id + ": la espalda esta en el muro (z=0)", absf(mx.z) <= tol,
				"z maximo %.3f" % mx.z)
			comprueba(id + ": sobresale hacia el frente (-Z)", mn.z < -0.01, "z minimo %.3f" % mn.z)
		else:
			var cx := (mn.x + mx.x) / 2.0
			var cz := (mn.z + mx.z) / 2.0
			# El servidor supone la pieza centrada en su origen: se avisa si
			# se aleja mas de un cuarto de su tamaño.
			if absf(cx) > 0.25 * ancho + 0.05 or absf(cz) > 0.25 * fondo + 0.05:
				descentradas.append("%s (%.2f, %.2f)" % [id, cx, cz])
		raiz.free()

	print("  modelos cargados: %d de %d" % [cargadas, lista.size()])
	if descentradas.size() > 0:
		print("  AVISO piezas con la huella descentrada respecto a su origen: ", ", ".join(descentradas))
	print("")
	if fallos == 0 and cargadas == lista.size():
		print("TODO CORRECTO")
		quit(0)
	else:
		print("%d FALLOS" % fallos)
		quit(1)
