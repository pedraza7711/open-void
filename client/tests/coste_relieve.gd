extends SceneTree

# COSTE DEL RELIEVE EN GDSCRIPT: microsegundos por punto de PlanetTerrain,
# exacto (lo que se pisa) y con LOD (la malla del parche), por arquetipo del
# caracter (v4) y con el caracter neutro (la v3). La malla del parche son
# 256^2 puntos repartidos en hilos: cada microsegundo cuenta.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client --script tests/coste_relieve.gd

const T = preload("res://scripts/PlanetTerrain.gd")
const N := 20000


func _initialize() -> void:
	var dirs: Array[Vector3] = []
	var s := 1
	for i in range(N):
		s = (s * 48271) % 2147483647
		var z := float(s) / 2147483647.0 * 2.0 - 1.0
		s = (s * 48271) % 2147483647
		var a := float(s) / 2147483647.0 * TAU
		var r := sqrt(1.0 - z * z)
		dirs.append(Vector3(r * cos(a), z, r * sin(a)))
	for sd in [3.7, 11.9, 7.2, 1.1, 1.4]:
		var car: PackedFloat64Array = T.caracter(sd)
		var t0 := Time.get_ticks_usec()
		for n in dirs:
			T.elevation(n, sd)
		var t1 := Time.get_ticks_usec()
		for n in dirs:
			T.elevation_lod(n, sd, 20.0)
		var t2 := Time.get_ticks_usec()
		for n in dirs:
			T._elevacion_continentes(n, sd, 0.0, T.CARACTER_NEUTRO)
		var t3 := Time.get_ticks_usec()
		print("%-5s %-9s exacto %.2f us  lod(20 m) %.2f us  | neutro (v3) %.2f us" % [str(sd),
			T.NOMBRES_ARQUETIPO[int(car[T.CA_ARQ])], float(t1 - t0) / N, float(t2 - t1) / N, float(t3 - t2) / N])
	quit(0)
