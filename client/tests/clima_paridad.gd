extends SceneTree

# Lo que dice AmbientePlaneta.gd del clima (evento_en, clima_en y
# merma_radar), en JSON, para que server/tests/clima_paridad.js lo compare
# con server/clima.js.
#
#   CASOS=<json>  {"tiempos": [t_unix...], "mermas": [v...],
#                  "planetas": [{"semilla", "radio", "comarcas" | null, "dirs": [[x,y,z]...], "t": [t_unix...]}]}
#
# Escribe una linea "PARIDAD <json>" con {eventos: [[e0,e1,e2] por tiempo],
# mermas: [...], planetas: [[[tormenta, llovizna, ventisca] por dir y t]]}.

const BX = preload("res://scripts/BiomasExtra.gd")
const AMB = preload("res://scripts/AmbientePlaneta.gd")


func _initialize() -> void:
	var casos = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CASOS")))
	var eventos := []
	for t in casos["tiempos"]:
		eventos.append([AMB.evento_en(0, float(t)), AMB.evento_en(1, float(t)), AMB.evento_en(2, float(t))])
	var mermas := []
	for v in casos["mermas"]:
		mermas.append(AMB.merma_radar(float(v)))
	var planetas := []
	for caso in casos["planetas"]:
		var semilla := float(caso["semilla"])
		if caso["comarcas"] != null:
			BX.registra(semilla, float(caso["radio"]), caso["comarcas"])
		var res := []
		for d in caso["dirs"]:
			for t in caso["t"]:
				var c: Dictionary = AMB.clima_en(Vector3(float(d[0]), float(d[1]), float(d[2])), semilla, float(t), true)
				res.append([c["tormenta"], c["llovizna"], c["ventisca"]])
		planetas.append(res)
	print("PARIDAD " + JSON.stringify({"eventos": eventos, "mermas": mermas, "planetas": planetas}))
	quit()
