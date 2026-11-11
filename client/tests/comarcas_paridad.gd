extends SceneTree

# Lo que dice BiomasExtra.gd de unas direcciones, en JSON, para que
# server/tests/comarcas_paridad.js lo compare con server/comarcas.js.
#
#   CASOS=<json>  [{"semilla": s, "radio": r, "comarcas": {...} | null, "dirs": [[x,y,z], ...]}]
#   (comarcas null: el reparto de siempre, sin registro)
#
# Escribe una linea "PARIDAD <json>" con [[pesos de cada dir], ...] por caso.

const BX = preload("res://scripts/BiomasExtra.gd")


func _initialize() -> void:
	var casos = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CASOS")))
	var out := []
	for caso in casos:
		var semilla := float(caso["semilla"])
		if caso["comarcas"] != null:
			BX.registra(semilla, float(caso["radio"]), caso["comarcas"])
		var res := []
		for d in caso["dirs"]:
			var w: PackedFloat32Array = BX.pesos(Vector3(float(d[0]), float(d[1]), float(d[2])), semilla)
			var fila := []
			for x in w:
				fila.append(x)
			res.append(fila)
		out.append(res)
	print("PARIDAD " + JSON.stringify(out))
	quit()
