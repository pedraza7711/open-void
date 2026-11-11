extends SceneTree

# PARIDAD DEL RELIEVE: 4.000 direcciones al azar en ocho semillas -dos de
# cada forma: continentes, cañon, hielo, archipielago-, servidor (node,
# tests/_paridad_puntos.json) contra PlanetTerrain.gd. El peor error se da
# tambien POR FORMA: uno global taparia una forma rota si las otras van bien.
# Los seis puntos fijos de paridad.gd caen casi todos en el mar o fuera de
# las sierras: no ven las crestas. Este si.
#
# Primero se regeneran los puntos del lado del servidor, despues se compara:
#
#     node server/tests/paridad_puntos.js
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" #         --script tests/paridad_relieve.gd
#
# Se comprobo que el banco ve una divergencia: con CRESTA_K 0,085 solo en el
# cliente da 0,80 m y falla; con la misma en los dos, 0,00026 m.

const T = preload("res://scripts/PlanetTerrain.gd")

func _initialize() -> void:
	var todo = JSON.parse_string(FileAccess.get_file_as_string("res://tests/_paridad_puntos.json"))
	var datos: Array = todo["puntos"]
	# El caracter (v4) de cada semilla, campo a campo: tiene que ser IDENTICO.
	var peor_car := 0.0
	for fila in todo["caracteres"]:
		var c: PackedFloat64Array = T.caracter(float(fila[0]))
		for k in range(16):
			peor_car = maxf(peor_car, absf(c[k] - float(fila[k + 1])))
	print("caracteres %d, peor diferencia %.15f" % [todo["caracteres"].size(), peor_car])
	var peor := 0.0
	var suelo := 0.0
	var por_forma := {}
	var por_radio := {}
	var tierra := 0
	var sierra := 0
	for p in datos:
		var n := Vector3(p[0], p[1], p[2])
		var radio: float = float(p[7]) if p.size() > 7 else 7000.0
		var r: float = T.surface_radius(n, radio, float(p[3]), 0.30)
		por_radio[radio] = maxf(float(por_radio.get(radio, 0.0)), absf(r - (float(p[4]) if OS.has_feature("double") else float(p[6]))))
		# Contra el radio del servidor con la MISMA direccion de 32 bits que
		# tiene este Vector3 (ver paridad_puntos.js). El suelo de precision
		# frente al exacto se imprime aparte: no es divergencia de logica.
		# Con el Godot de doble precision el Vector3 es de 64 bits: se compara
		# con el radio exacto, no con el de la direccion redondeada.
		var ref: float = float(p[4]) if OS.has_feature("double") else float(p[6])
		var d := absf(r - ref)
		peor = maxf(peor, d)
		suelo = maxf(suelo, absf(r - float(p[4])))
		var f := T.forma(float(p[3]))
		por_forma[f] = maxf(float(por_forma.get(f, 0.0)), d)
		if float(p[5]) > 0.30:
			tierra += 1
			if float(p[5]) > 0.55:
				sierra += 1
	print("puntos %d, en tierra %d, altos (sierra) %d, peor diferencia %.6f m" % [datos.size(), tierra, sierra, peor])
	print("  (frente al radio exacto, por el redondeo a 32 bits de la direccion: %.6f m)" % suelo)
	for f in por_forma:
		print("  forma %s: peor %.6f m" % [["continentes", "cañon", "hielo", "archipielago", "gas"][int(f)], float(por_forma[f])])
	for rr in por_radio:
		print("  radio %d: peor %.6f m" % [int(rr), float(por_radio[rr])])
	if por_radio.size() < 3:
		print("FALLA: faltan radios en los puntos")
		peor = 1.0
	if por_forma.size() < 5:
		print("FALLA: faltan formas en los puntos")
		peor = 1.0
	if peor_car > 1e-12:
		print("FALLA: el caracter no coincide")
		peor = 1.0
	print("TODO CORRECTO" if peor < 0.0001 else "FALLA")
	quit(0 if peor < 0.0001 else 1)
