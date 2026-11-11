extends SceneTree

# Mide, en cada modelo del catalogo, la altura de su cara superior plana mas alta
# que tenga un area apreciable: es donde se podria apoyar otra cosa.
#
#   godot --headless --path client --script tests/deco_superficies.gd
#
# Imprime "id superficie ratio_de_area alto" para los de suelo; sirve para rellenar
# server/catalogo_apilado.json a mano, revisando cada uno.

func _initialize() -> void:
	var f := FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../server/catalogo_decoracion.json"), FileAccess.READ)
	var cat: Array = JSON.parse_string(f.get_as_text())["objetos"]
	for e in cat:
		if str(e["montaje"]) != "suelo":
			continue
		var ps = load(str(e["modelo"]))
		if ps == null:
			continue
		var raiz: Node = (ps as PackedScene).instantiate()
		get_root().add_child(raiz)
		var niveles := {}
		_recorre(raiz, Transform3D.IDENTITY, niveles)
		raiz.queue_free()
		var huella := float(e["ancho"]) * float(e["fondo"])
		var claves: Array = niveles.keys()
		claves.sort()
		claves.reverse()
		var mejor := -1.0
		var ratio := 0.0
		for k in claves:
			var r: float = float(niveles[k]) / huella
			if r >= 0.30:
				mejor = float(k) / 1000.0
				ratio = r
				break
		print("%s\t%.3f\t%.2f\t%.3f" % [e["id"], mejor, ratio, float(e["alto"])])
	quit(0)


func _recorre(n: Node, xf: Transform3D, niveles: Dictionary) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var m: Mesh = (n as MeshInstance3D).mesh
		for s in range(m.get_surface_count()):
			var a := m.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var n_tri := (idx.size() if idx.size() > 0 else v.size()) / 3
			for i in range(n_tri):
				var i0 := idx[i * 3] if idx.size() > 0 else i * 3
				var i1 := idx[i * 3 + 1] if idx.size() > 0 else i * 3 + 1
				var i2 := idx[i * 3 + 2] if idx.size() > 0 else i * 3 + 2
				var p0 := t * v[i0]
				var p1 := t * v[i1]
				var p2 := t * v[i2]
				var nrm := (p1 - p0).cross(p2 - p0)
				var area := nrm.length() * 0.5
				if area < 1e-6:
					continue
				nrm = nrm.normalized()
				if absf(nrm.y) < 0.97:
					continue
				var y := (p0.y + p1.y + p2.y) / 3.0
				var k := int(round(y * 100.0)) * 10
				niveles[k] = float(niveles.get(k, 0.0)) + area
	for c in n.get_children():
		_recorre(c, t, niveles)
