extends SceneTree

# DIAGNOSTICO 4: como es el piso del interior, en coordenadas locales.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --headless --script tests/interior_piso_diag.gd
#
# La colision del interior son 3.872 triangulos horneados con
# create_trimesh_collision(). A 29.500 unidades del origen y con el piso
# inclinado, cada vertice pierde los bits de abajo al pasar a coordenadas de
# mundo y el plano deja de ser plano: queda una escalerilla de milimetros por
# la que el piloto se cuela (ver interior_caida_diag.gd).
#
# Una caja (BoxShape3D) no tiene ese problema: su superficie sale de SU
# transformada, no de una lista de vertices, asi que sigue siendo un plano
# exacto por lejos que este. Antes de cambiar nada hay que saber si el piso se
# puede describir con cajas: esto lista a que alturas estan las caras que miran
# hacia arriba y cuanta superficie hay en cada una.

const NaveInterior = preload("res://scripts/NaveInterior.gd")

var _hecho := false


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var interior := NaveInterior.new()
	mundo.add_child(interior)
	interior.carga("crucero", null)
	set_meta("interior", interior)


func _process(_delta: float) -> bool:
	if _hecho:
		return true
	_hecho = true
	var interior: Node3D = get_meta("interior")

	var formas: Array = []
	_busca(interior, formas)

	# Altura -> [area total, xmin, xmax, zmin, zmax] de las caras horizontales.
	var pisos: Dictionary = {}
	var area_total := 0.0
	var area_horizontal := 0.0
	for cs_any in formas:
		var cs: CollisionShape3D = cs_any
		var forma: Shape3D = cs.shape
		if not (forma is ConcavePolygonShape3D):
			continue
		var caras: PackedVector3Array = (forma as ConcavePolygonShape3D).get_faces()
		for i in range(0, caras.size(), 3):
			var a: Vector3 = caras[i]
			var b: Vector3 = caras[i + 1]
			var c: Vector3 = caras[i + 2]
			var cruz: Vector3 = (b - a).cross(c - a)
			var area: float = cruz.length() * 0.5
			area_total += area
			if area < 1e-9:
				continue
			var n: Vector3 = cruz.normalized()
			# Cara que mira hacia arriba, con la misma tolerancia que usa el
			# controlador para decidir que algo es suelo (floor_max_angle 45º).
			if n.y < 0.707:
				continue
			area_horizontal += area
			var cen: Vector3 = (a + b + c) / 3.0
			# Se agrupa por centimetro: si el piso es uno solo, todo cae en
			# la misma clave.
			var clave := roundi(cen.y * 100.0)
			var d: Array = pisos.get(clave, [0.0, 1e9, -1e9, 1e9, -1e9])
			d[0] += area
			d[1] = minf(d[1], minf(a.x, minf(b.x, c.x)))
			d[2] = maxf(d[2], maxf(a.x, maxf(b.x, c.x)))
			d[3] = minf(d[3], minf(a.z, minf(b.z, c.z)))
			d[4] = maxf(d[4], maxf(a.z, maxf(b.z, c.z)))
			pisos[clave] = d

	print("=== CARAS HORIZONTALES DEL INTERIOR (coordenadas locales) ===")
	print("  area total de la malla: %.1f m2   de ellas horizontales hacia arriba: %.1f m2" % [area_total, area_horizontal])
	var claves: Array = pisos.keys()
	claves.sort()
	print("  %8s %10s %16s %16s" % ["altura", "area m2", "x", "z"])
	for k in claves:
		var d: Array = pisos[k]
		if d[0] < 0.5:
			continue   # esquirlas: repisas, bordes de mueble
		print("  %8.2f %10.2f   %6.2f..%6.2f   %6.2f..%6.2f" % [k / 100.0, d[0], d[1], d[2], d[3], d[4]])

	print("")
	print("  (se omiten las alturas con menos de 0,5 m2: son repisas y bordes de muebles)")

	# Que hay justo donde se atasca el caso lejos+inclinado (x ~ 9.6), a la
	# altura de las piernas: si es un escalon de pocos milimetros, el piloto
	# deberia pasarlo y no lo pasa.
	print("")
	print("=== GEOMETRIA ENTRE x=9.2 Y x=10.2, POR DEBAJO DE y=1.0 ===")
	var tramos: Dictionary = {}
	for cs_any in formas:
		var cs: CollisionShape3D = cs_any
		if not (cs.shape is ConcavePolygonShape3D):
			continue
		var caras: PackedVector3Array = (cs.shape as ConcavePolygonShape3D).get_faces()
		for i in range(0, caras.size(), 3):
			var a3: Vector3 = caras[i]
			var b3: Vector3 = caras[i + 1]
			var c3: Vector3 = caras[i + 2]
			var cen: Vector3 = (a3 + b3 + c3) / 3.0
			if cen.x < 9.2 or cen.x > 10.2 or cen.y > 1.0:
				continue
			var cruz: Vector3 = (b3 - a3).cross(c3 - a3)
			if cruz.length_squared() < 1e-12:
				continue
			var n: Vector3 = cruz.normalized()
			var tipo := "horizontal"
			if absf(n.y) < 0.707:
				tipo = "vertical n=(%.2f,%.2f,%.2f)" % [n.x, n.y, n.z]
			var ylo: float = minf(a3.y, minf(b3.y, c3.y))
			var yhi: float = maxf(a3.y, maxf(b3.y, c3.y))
			var clave := "%s  y %.3f..%.3f" % [tipo, snappedf(ylo, 0.01), snappedf(yhi, 0.01)]
			var d: Array = tramos.get(clave, [0, 1e9, -1e9])
			d[0] += 1
			d[1] = minf(d[1], minf(a3.x, minf(b3.x, c3.x)))
			d[2] = maxf(d[2], maxf(a3.x, maxf(b3.x, c3.x)))
			tramos[clave] = d
	var ks: Array = tramos.keys()
	ks.sort()
	for k in ks:
		var d: Array = tramos[k]
		print("  %-46s  x %6.3f..%6.3f  (%d triangulos)" % [k, d[1], d[2], d[0]])
	quit(0)
	return true


func _busca(n: Node, salida: Array) -> void:
	if n is CollisionShape3D:
		salida.append(n)
	for h in n.get_children():
		_busca(h, salida)
