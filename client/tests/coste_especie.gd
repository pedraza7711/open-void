extends SceneTree

# Que cuesta preparar UNA especie estilizada (VegetacionMallas.malla_estilizada):
# leer los arrays de la malla base, recolorear y crear la malla nueva.
#     godot --path client --script tests/coste_especie.gd   (con ventana)

const VegMallas = preload("res://scripts/VegetacionMallas.gd")


func _initialize() -> void:
	_corre.call_deferred()


func _corre() -> void:
	var u := Time.get_ticks_usec()
	var mallas := VegMallas.mallas_estilizadas()
	print("cargar glb: %.1f ms (%d mallas)" % [(Time.get_ticks_usec() - u) / 1000.0, mallas.size()])
	var lista := VegMallas.especies_estilizadas()
	var t_leer := 0.0
	var t_color := 0.0
	var verts := 0
	for e in lista.slice(0, 8):
		var base: ArrayMesh = mallas[e[0]]
		u = Time.get_ticks_usec()
		var arr := []
		for s in range(base.get_surface_count()):
			arr.append(base.surface_get_arrays(s))
		t_leer += (Time.get_ticks_usec() - u) / 1000.0
		for a in arr:
			verts += (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		u = Time.get_ticks_usec()
		VegMallas.malla_estilizada(base, Color(0.1, 0.18, 0.08))
		t_color += (Time.get_ticks_usec() - u) / 1000.0
	print("8 especies, %d vertices: leer %.1f ms, malla_estilizada (con cache) %.1f ms" % [verts, t_leer, t_color])
	quit()
