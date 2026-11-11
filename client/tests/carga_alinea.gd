extends SceneTree

# El fantasma de la caja se ajusta solo contra paredes y cajas vecinas
# (CargaAPie._alinea), y la bodega dice cuanto peso lleva y aguanta.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/carga_alinea.gd

var fallos := 0


func comprueba(n: String, c: bool, d := "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	var red = get_root().get_node("NetworkManager")
	red.bodegas = JSON.parse_string(FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://").path_join("../server/bodegas.json")))
	red.bodegas["tallas"] = JSON.parse_string(FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://").path_join("../server/cajas_tallas.json")))["tallas"]
	red.cajas = {
		"A": {"id": "A", "talla": "M", "kg": 100.0, "ubicacion": {"tipo": "bodega", "mia": true, "x": 6.0, "y": 0.08, "z": 2.0, "giro": 0.0}},
	}
	var carga: Dictionary = red.carga_de_interior("scout")
	var c = load("res://scripts/CargaAPie.gd").new()
	var nueva := {"id": "B", "talla": "M", "kg": 50.0}
	# Pegada por delante de A (A ocupa x 5,5-6,5): el centro va a 7,0.
	var p: Vector3 = c._alinea(Vector3(7.13, 0.08, 2.1), carga, nueva)
	comprueba("junto a otra caja: se pega a su costado y se alinea", is_equal_approx(p.x, 7.0) and is_equal_approx(p.z, 2.0), str(p))
	# Contra la pared de la zona (z 3,5): centro a 3,0.
	p = c._alinea(Vector3(10.0, 0.08, 2.84), carga, nueva)
	comprueba("junto a la pared: se pega a ella", is_equal_approx(p.z, 3.0) and is_equal_approx(p.x, 10.0), str(p))
	# Lejos de todo, no se toca.
	p = c._alinea(Vector3(9.3, 0.08, 1.6), carga, nueva)
	comprueba("lejos de todo: donde se apunta", is_equal_approx(p.x, 9.3) and is_equal_approx(p.z, 1.6), str(p))
	# Girada un cuarto (la M es cuadrada en planta: mismo resultado).
	c._cuarto = 1
	p = c._alinea(Vector3(4.9, 0.08, 2.05), carga, nueva)
	comprueba("girada, pegada por detras", is_equal_approx(p.x, 5.0) and is_equal_approx(p.z, 2.0), str(p))

	# De una pila se levanta la de arriba, se apunte a la que se apunte.
	red.cajas["M0"] = {"id": "M0", "talla": "S", "ubicacion": {"tipo": "muelle", "puestoId": "p", "ranura": 2, "nivel": 0}}
	red.cajas["M1"] = {"id": "M1", "talla": "S", "ubicacion": {"tipo": "muelle", "puestoId": "p", "ranura": 2, "nivel": 1}}
	red.cajas["M9"] = {"id": "M9", "talla": "S", "ubicacion": {"tipo": "muelle", "puestoId": "p", "ranura": 3, "nivel": 0}}
	comprueba("muelle: apuntando a la de abajo, la de arriba", c._la_de_arriba("M0") == "M1", c._la_de_arriba("M0"))
	comprueba("  la de arriba es ella misma", c._la_de_arriba("M1") == "M1")
	comprueba("  una sola en su ranura, ella", c._la_de_arriba("M9") == "M9")
	red.cajas["B1"] = {"id": "B1", "talla": "M", "kg": 1.0, "ubicacion": {"tipo": "bodega", "mia": true, "x": 6.0, "y": 0.88, "z": 2.0, "giro": 0.0}}
	red.cajas["B2"] = {"id": "B2", "talla": "S", "kg": 1.0, "ubicacion": {"tipo": "bodega", "mia": true, "x": 6.1, "y": 1.68, "z": 2.1, "giro": 0.0}}
	red.cajas["B3"] = {"id": "B3", "talla": "M", "kg": 1.0, "ubicacion": {"tipo": "bodega", "mia": true, "x": 8.0, "y": 0.88, "z": 2.0, "giro": 0.0}}
	comprueba("bodega: apuntando a la de abajo (A), la mas alta de su pila", c._la_de_arriba("A") == "B2", c._la_de_arriba("A"))
	comprueba("  y no una de al lado", c._la_de_arriba("B3") == "B3", c._la_de_arriba("B3"))
	c.free()
	for k in ["M0", "M1", "M9", "B1", "B2", "B3"]:
		red.cajas.erase(k)

	red.equipo_carga = {"pesoMax": 2500.0}
	comprueba("el peso maximo es el de la nave (con mejoras)", red.peso_max_bodega("scout") == 2500.0)
	red.equipo_carga = {}
	comprueba("o el de la clase si aun no se sabe", red.peso_max_bodega("scout") == 1500.0)
	comprueba("y cuenta lo que lleva", red.kg_en_mi_bodega() == 100.0)
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)
