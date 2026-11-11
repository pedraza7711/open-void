extends SceneTree

# Cuanto cuesta el PRIMER material de cada shader (compilacion) frente al
# segundo, para saber que conviene precalentar.
#     godot --path client --script tests/coste_shaders.gd   (con ventana)

func _initialize() -> void:
	_corre.call_deferred()


func _corre() -> void:
	var lista := []
	var dir := DirAccess.open("res://shaders")
	for f in dir.get_files():
		if f.ends_with(".gdshader"):
			lista.append("res://shaders/" + f)
	var total := 0.0
	var filas := []
	var guardar := []
	for ruta in lista:
		var u := Time.get_ticks_usec()
		var sh: Shader = load(ruta)
		var t_load := (Time.get_ticks_usec() - u) / 1000.0
		u = Time.get_ticks_usec()
		var m := ShaderMaterial.new()
		m.shader = sh
		var t1 := (Time.get_ticks_usec() - u) / 1000.0
		u = Time.get_ticks_usec()
		var m2 := ShaderMaterial.new()
		m2.shader = sh
		var t2 := (Time.get_ticks_usec() - u) / 1000.0
		guardar.append(m)
		total += t_load + t1
		filas.append([t_load + t1, "%-40s carga %5.1f  1er material %5.1f  2o %4.1f" % [ruta.get_file(), t_load, t1, t2]])
	filas.sort_custom(func(a, b): return a[0] > b[0])
	for f in filas.slice(0, 15):
		print(f[1])
	print("TOTAL %d shaders: %.0f ms" % [lista.size(), total])
	quit()
