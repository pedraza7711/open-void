extends SceneTree

# PARIDAD DE LAS REGLAS DE COLOCACION: CLIENTE CONTRA SERVIDOR
#
#     node server/tests/deco_casos.js
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/deco_paridad.gd
#
# El servidor decide donde queda cada mueble; el cliente tiene una copia
# de esas reglas (DecoGeometria.gd) para pintar el fantasma en verde o en
# rojo mientras el jugador apunta. Si las dos copias divergen, el fantasma
# promete un sitio que el servidor luego rechaza -o al reves-, y eso se
# nota jugando como "no me deja poner donde el fantasma decia que si".
#
# deco_casos.js amuebla varias casas paso a paso -colocar, mover, quitar,
# con posiciones normales y de borde- y guarda lo que el servidor
# CONTESTO. Aqui se repite cada paso con el codigo del cliente y se exige
# la misma respuesta: mismo ok, mismo motivo, y la posicion y el giro
# ajustados iguales.

const Geo := preload("res://scripts/DecoGeometria.gd")

var fallos := 0
var comprobados := 0
var por_motivo := {}


func _initialize() -> void:
	var f := FileAccess.open("res://tests/deco_casos.json", FileAccess.READ)
	if f == null:
		print("  MAL  no hay tests/deco_casos.json: ejecuta antes node server/tests/deco_casos.js")
		quit(1)
		return
	var datos = JSON.parse_string(f.get_as_text())
	var catalogo := {}
	for e in datos["catalogo"]:
		catalogo[str(e["id"])] = e
	var plat := float(datos["plataforma"])

	var n_escena := 0
	for escena in datos["escenas"]:
		var objetos: Array = []
		var paso_n := 0
		for paso in escena["pasos"]:
			paso_n += 1
			var op := str(paso["op"])
			var esperado: Dictionary = paso["esperado"]
			if op == "remove":
				# Con algo encima no se quita: el servidor lo rechaza y el estado no cambia.
				var tiene_encima := false
				for o in objetos:
					if str(o.get("sobre", "")) == str(paso["id"]):
						tiene_encima = true
				if bool(esperado["ok"]) == tiene_encima:
					fallos += 1
					print("  MAL  escena %d paso %d quitar %s: el cliente ve encima=%s y el servidor ok=%s" % [n_escena, paso_n, paso["id"], tiene_encima, esperado["ok"]])
				comprobados += 1
				if bool(esperado["ok"]):
					for i in range(objetos.size()):
						if str(objetos[i]["id"]) == str(paso["id"]):
							objetos.remove_at(i)
							break
				continue
			var excluye := str(paso["id"]) if op == "move" else ""
			var tipo := str(paso["tipo"]) if op == "place" else _tipo_de(objetos, str(paso["id"]))
			var r := Geo.valida(catalogo, objetos, tipo, float(paso["x"]), float(paso["z"]),
				float(paso["giro"]), excluye, plat)
			comprobados += 1
			var igual := bool(r["ok"]) == bool(esperado["ok"])
			var detalle := ""
			if igual and bool(r["ok"]):
				igual = absf(float(r["x"]) - float(esperado["x"])) < 1e-6 \
					and absf(float(r["z"]) - float(esperado["z"])) < 1e-6 \
					and absf(float(r["giro"]) - float(esperado["giro"])) < 1e-6 \
					and absf(float(r["y"]) - float(esperado["y"])) < 1e-6 \
					and str(r["sobre"]) == str(esperado["sobre"])
				if not igual:
					detalle = "cliente (%s, %s, %s, y %s sobre %s) servidor (%s, %s, %s, y %s sobre %s)" % [
						r["x"], r["z"], r["giro"], r["y"], r["sobre"], esperado["x"], esperado["z"], esperado["giro"], esperado["y"], esperado["sobre"]]
			elif igual:
				igual = str(r.get("motivo", "")) == str(esperado.get("motivo", ""))
				if not igual:
					detalle = "motivo cliente %s servidor %s" % [r.get("motivo"), esperado.get("motivo")]
			else:
				detalle = "cliente %s (%s) servidor %s (%s)" % [
					r["ok"], r.get("motivo", ""), esperado["ok"], esperado.get("motivo", "")]
			if not igual:
				fallos += 1
				if fallos <= 12:
					print("  MAL  escena %d paso %d %s %s en (%s, %s) giro %s: %s" % [
						n_escena, paso_n, op, tipo, paso["x"], paso["z"], paso["giro"], detalle])
			var clave := "ok" if bool(esperado["ok"]) else str(esperado.get("motivo", "?"))
			por_motivo[clave] = int(por_motivo.get(clave, 0)) + 1

			if bool(esperado["ok"]):
				if op == "place":
					objetos.append({"id": esperado["id"], "tipo": tipo, "x": esperado["x"],
						"z": esperado["z"], "giro": esperado["giro"], "y": esperado["y"], "sobre": esperado["sobre"]})
				else:
					# Lo que se mueve y lo que arrastra: el servidor dice como queda cada uno.
					var cambios: Array = [esperado]
					cambios.append_array(esperado.get("hijos", []))
					for c in cambios:
						for o in objetos:
							if str(o["id"]) == str(c["id"]):
								o["x"] = c["x"]
								o["z"] = c["z"]
								o["giro"] = c["giro"]
								o["y"] = c["y"]
								o["sobre"] = c["sobre"]
		# El estado final tiene que ser el mismo que el del servidor.
		var finales: Array = escena["finales"]
		if finales.size() != objetos.size():
			fallos += 1
			print("  MAL  escena %d: %d objetos al final, el servidor tiene %d" % [n_escena, objetos.size(), finales.size()])
		n_escena += 1

	print("  casos comprobados: %d  en %d escenas" % [comprobados, n_escena])
	var claves := por_motivo.keys()
	claves.sort()
	for k in claves:
		print("    %-20s %d" % [k, por_motivo[k]])
	print("")
	if fallos == 0 and comprobados > 2000:
		print("  OK   el cliente y el servidor deciden lo mismo en los %d casos" % comprobados)
		print("")
		print("TODO CORRECTO")
		quit(0)
	else:
		print("%d FALLOS" % fallos)
		quit(1)


func _tipo_de(objetos: Array, id: String) -> String:
	for o in objetos:
		if str(o["id"]) == id:
			return str(o["tipo"])
	return ""
