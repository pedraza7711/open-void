extends SceneTree

# La mitad del cliente de server/tests/caravanas_paridad.js: lee la red y los instantes de
# PARIDAD_JSON, hace la cuenta de CaravanasPlaneta.gd y escribe "PARIDAD <json>".

const CAR := preload("res://scripts/CaravanasPlaneta.gd")


func _initialize() -> void:
	var f := FileAccess.open(OS.get_environment("PARIDAD_JSON"), FileAccess.READ)
	var j: Dictionary = JSON.parse_string(f.get_as_text())
	var red: Dictionary = j["red"]
	var R := float(j["R"])
	var rutas: Array = []
	for k in (red["rutas"] as Array).size():
		rutas.append(CAR.prepara(red, k, str(j["planeta"]), R))
	var out: Array = []
	for t in j["tiempos"]:
		var lista: Array = []
		for k in rutas.size():
			var P: Dictionary = rutas[k]
			for x in CAR.activas(P, float(t)):
				var c: Dictionary = x["salida"]
				var e: Dictionary = x["estado"]
				var pts: Array = P["pts"]
				var a: Vector3 = pts[int(e["i"])]
				var b: Vector3 = pts[mini(int(e["i"]) + 1, pts.size() - 1)]
				var d := a.lerp(b, float(e["a"])).normalized()
				lista.append({"ruta": k, "j": int(c["j"]), "tipo": c["tipo"], "sentido": int(c["sentido"]), "rem": int(c["remolques"]),
					"fase": e["fase"], "recorrido": e["recorrido"], "d": [d.x, d.y, d.z]})
		out.append(lista)
	print("PARIDAD " + JSON.stringify(out))
	quit(0)
