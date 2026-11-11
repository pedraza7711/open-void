extends SceneTree

# PARIDAD DE LAS REGLAS DE LA OBRA: CLIENTE CONTRA SERVIDOR
#
#     node server/tests/obra_casos.js
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/obra_paridad.gd
#
# Como deco_paridad.gd, pero para la casa hecha a mano: obra_casos.js va
# construyendo parcelas al azar y guarda lo que contesto el servidor; aqui
# se repite cada paso con ObraGeometria.gd y se exige el mismo ok y el
# mismo motivo.

const Obra := preload("res://scripts/ObraGeometria.gd")
const DecoGeo := preload("res://scripts/DecoGeometria.gd")

var fallos := 0
var comprobados := 0


# Como vivienda_obra.muebleQueCae: el primer mueble que dejaria de valer con estas piezas.
func _mueble_que_cae(casa: Dictionary, piezas: Array, cat: Dictionary, deco_cat: Dictionary, pisos: int) -> String:
	for o in casa["objetos"]:
		var p := int(o.get("p", 0))
		if not (p > 0 or str(casa["estilo"]) == "obra"):
			continue
		var obra := {"estilo": casa["estilo"], "piezas": piezas, "cat": cat, "p": p, "pisos": pisos, "rejilla": float(casa.get("rejilla", 0.0))}
		var v := DecoGeo.valida(deco_cat, casa["objetos"], str(o["tipo"]), float(o["x"]), float(o["z"]), float(o["giro"]), str(o["id"]), 20.0, obra)
		if not bool(v["ok"]) or absf(float(v["y"]) - float(o.get("y", 0.0))) > 1e-3:
			return str(o["id"])
	return ""


func _initialize() -> void:
	var f := FileAccess.open("res://tests/obra_casos.json", FileAccess.READ)
	if f == null:
		print("  MAL  no hay tests/obra_casos.json: ejecuta antes node server/tests/obra_casos.js")
		quit(1)
		return
	var datos = JSON.parse_string(f.get_as_text())
	var cat := {}
	for e in datos["catalogo"]["piezas"]:
		cat[str(e["id"])] = e
	var acabados: Array = []
	for a in datos["catalogo"]["acabados"]:
		acabados.append(str(a["id"]))
	var deco_cat := {}
	for e in datos["deco"]:
		deco_cat[str(e["id"])] = e
	var voladizo := int(datos["voladizo"])
	var pisos := int(datos["pisos"])

	var n_escena := 0
	for escena in datos["escenas"]:
		var casa := {"platformRadius": 20.0, "estilo": str(escena["estilo"]), "objetos": escena["objetos"], "piezas": [],
			"rejilla": float(escena.get("rejilla", 0.0))}
		var paso_n := 0
		for paso in escena["pasos"]:
			paso_n += 1
			comprobados += 1
			var esperado: Dictionary = paso["esperado"]
			if str(paso["op"]) == "mueble":
				var obra := {"estilo": casa["estilo"], "piezas": casa["piezas"], "cat": cat, "p": int(paso.get("p", 0)), "pisos": pisos,
					"rejilla": float(casa["rejilla"])}
				var v := DecoGeo.valida(deco_cat, casa["objetos"], str(paso["tipo"]), float(paso["x"]), float(paso["z"]),
					float(paso["giro"]), "", 20.0, obra)
				var igual := bool(v["ok"]) == bool(esperado["ok"]) and str(v.get("motivo", "")) == str(esperado["motivo"])
				if igual and bool(v["ok"]):
					for k in ["x", "z", "giro", "y"]:
						if absf(float(v[k]) - float(esperado[k])) > 1e-3:
							igual = false
				if not igual:
					fallos += 1
					if fallos <= 25:
						print("  MAL  escena %d paso %d mueble %s (%s, %s): cliente %s/%s, servidor %s/%s" % [n_escena, paso_n, paso["tipo"],
							paso["x"], paso["z"], v["ok"], v.get("motivo", ""), esperado["ok"], esperado["motivo"]])
				elif bool(v["ok"]):
					casa["objetos"].append({"id": "m%d" % paso_n, "tipo": str(paso["tipo"]), "x": float(v["x"]), "z": float(v["z"]),
						"giro": float(v["giro"]), "y": float(v["y"]), "sobre": str(v.get("sobre", "")), "p": int(paso.get("p", 0))})
				continue
			if str(paso["op"]) == "quitar":
				var resto: Array = []
				for p in casa["piezas"]:
					if str(p["id"]) != str(paso["id"]):
						resto.append(p)
				var ok: bool = Obra.sueltas(cat, resto, voladizo).is_empty() and _mueble_que_cae(casa, resto, cat, deco_cat, pisos) == ""
				if ok != bool(esperado["ok"]):
					fallos += 1
					print("  MAL  escena %d paso %d quitar %s: cliente %s, servidor %s" % [n_escena, paso_n, paso["id"], ok, esperado["ok"]])
				if bool(esperado["ok"]):
					casa["piezas"] = resto
				continue
			var c := Obra.candidata(cat, acabados, paso["d"], pisos)
			var r: Dictionary = c if not bool(c["ok"]) else Obra.valida(cat, deco_cat, casa, c["pieza"], voladizo)
			var motivo := str(r.get("motivo", ""))
			if bool(r["ok"]) != bool(esperado["ok"]) or motivo != str(esperado["motivo"]):
				fallos += 1
				if fallos <= 25:
					print("  MAL  escena %d paso %d %s: cliente %s/%s, servidor %s/%s" % [n_escena, paso_n,
						JSON.stringify(paso["d"]), r["ok"], motivo, esperado["ok"], esperado["motivo"]])
			elif bool(c["ok"]) and bool(esperado["ok"]):
				# La pieza normalizada tiene que ser la misma (ranura, giro).
				var pc: Dictionary = c["pieza"]
				var ps: Dictionary = esperado["pieza"]
				for k in ["r", "p", "giro", "i", "j", "x", "z"]:
					if ps.has(k) and absf(float(pc.get(k, -999)) - float(ps[k])) > 1e-6 and str(pc.get(k)) != str(ps[k]):
						fallos += 1
						print("  MAL  escena %d paso %d: %s cliente %s servidor %s" % [n_escena, paso_n, k, pc.get(k), ps[k]])
			if bool(esperado["ok"]):
				casa["piezas"].append(esperado["pieza"])
		n_escena += 1
	print("")
	print("%d pasos comprobados" % comprobados)
	print("TODO BIEN" if fallos == 0 else "%d FALLOS" % fallos)
	quit(1 if fallos else 0)
