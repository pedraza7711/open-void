extends SceneTree

# GALIBO DEL SUBTE: ninguna pieza de la linea (tuneles, estaciones, salas) puede meter geometria en el
# volumen que barre el tren al pasar; si no, el tren atraviesa puentes, barandas o barras.
# Se mira cada arista de cada triangulo contra la caja del galibo (en el espacio de la pieza: anden a
# y=0, vias a lo largo de x, centradas en z=0).
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" --script tests/metro_galibo.gd

const PIEZAS := ["metro_tunel", "metro_estacion", "metro_estacion_b", "metro_sala_acuifero",
	"metro_sala_reactor", "metro_sala_cristales", "metro_sala_ciudad"]
# El tren: 3,4 de ancho y 3,85 de alto sobre el anden (metro_tren). Se deja holgura; por abajo se empieza
# encima de los carriles (-0,76), que el tren pisa.
const Y0 := -0.7
const Y1 := 4.1
const Z := 1.9


func _initialize() -> void:
	var fallos := 0
	for nombre in PIEZAS:
		var raiz := (load("res://assets/metro/%s.glb" % nombre) as PackedScene).instantiate() as Node3D
		var n := _revisa(raiz, Transform3D.IDENTITY, nombre)
		print("%-22s %s" % [nombre, "ok" if n == 0 else "%d aristas dentro del galibo" % n])
		fallos += n
		raiz.free()
	print("GALIBO ", "OK" if fallos == 0 else "FALLA")
	quit(0 if fallos == 0 else 1)


func _revisa(nodo: Node, xf: Transform3D, nombre: String) -> int:
	var n := 0
	var x := xf
	if nodo is Node3D:
		x = xf * (nodo as Node3D).transform
	if nodo is MeshInstance3D:
		var malla := (nodo as MeshInstance3D).mesh
		var largo := _largo(nombre)
		var caja := AABB(Vector3(-largo, Y0, -Z), Vector3(largo * 2.0, Y1 - Y0, Z * 2.0))
		var vistos := 0
		for s in malla.get_surface_count():
			var tri := malla.surface_get_arrays(s)
			var v: PackedVector3Array = tri[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = tri[Mesh.ARRAY_INDEX]
			for t in range(0, idx.size(), 3):
				for k in 3:
					var a := x * v[idx[t + k]]
					var b := x * v[idx[t + (k + 1) % 3]]
					if caja.has_point(a) or caja.intersects_segment(a, b):
						n += 1
						if vistos < 4:
							print("   ", nombre, ": ", a.snapped(Vector3.ONE * 0.01), " -> ", b.snapped(Vector3.ONE * 0.01))
							vistos += 1
	for h in nodo.get_children():
		n += _revisa(h, x, nombre)
	return n


func _largo(nombre: String) -> float:
	if nombre == "metro_tunel":
		return 5.0
	if nombre.begins_with("metro_estacion"):
		return 13.6
	return 15.0
