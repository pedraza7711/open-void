extends SceneTree

# Cuanto cuesta en el hilo principal volcar N instancias a un MultiMesh
# (TRANSFORM_3D + color + custom): llamadas sueltas contra buffer empaquetado.
#     godot --path client --script tests/coste_volcado.gd   (con ventana)

const N := 13000


func _initialize() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = BoxMesh.new()
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	get_root().add_child(inst)
	var xfs := []
	var cols := []
	var nac := []
	var muere := []
	for i in range(N):
		xfs.append(Transform3D(Basis.from_euler(Vector3(i, i * 0.3, 0.1)).scaled(Vector3(2, 3, 2)), Vector3(i, 2 * i, 3)))
		cols.append(Color(randf(), randf(), randf()))
		nac.append(float(i))
		muere.append(0.0)
	_mide.call_deferred(mm, xfs, cols, nac, muere)


func _mide(mm: MultiMesh, xfs: Array, cols: Array, nac: Array, muere: Array) -> void:
	for vuelta in range(3):
		var u := Time.get_ticks_usec()
		mm.instance_count = 0
		mm.instance_count = N
		for i in range(N):
			mm.set_instance_transform(i, xfs[i])
			mm.set_instance_color(i, cols[i])
			mm.set_instance_custom_data(i, Color(float(nac[i]), float(muere[i]), 0.0, 0.0))
		var a := float(Time.get_ticks_usec() - u) / 1000.0
		u = Time.get_ticks_usec()
		var buf := PackedFloat32Array()
		buf.resize(N * 20)
		var o := 0
		for i in range(N):
			var xf: Transform3D = xfs[i]
			var bs := xf.basis
			var c: Color = cols[i]
			buf[o] = bs.x.x
			buf[o + 1] = bs.y.x
			buf[o + 2] = bs.z.x
			buf[o + 3] = xf.origin.x
			buf[o + 4] = bs.x.y
			buf[o + 5] = bs.y.y
			buf[o + 6] = bs.z.y
			buf[o + 7] = xf.origin.y
			buf[o + 8] = bs.x.z
			buf[o + 9] = bs.y.z
			buf[o + 10] = bs.z.z
			buf[o + 11] = xf.origin.z
			buf[o + 12] = c.r
			buf[o + 13] = c.g
			buf[o + 14] = c.b
			buf[o + 15] = c.a
			buf[o + 16] = nac[i]
			buf[o + 17] = muere[i]
			o += 20
		var b0 := float(Time.get_ticks_usec() - u) / 1000.0
		u = Time.get_ticks_usec()
		mm.instance_count = N
		mm.buffer = buf
		var b1 := float(Time.get_ticks_usec() - u) / 1000.0
		u = Time.get_ticks_usec()
		var leido := mm.buffer
		var r := float(Time.get_ticks_usec() - u) / 1000.0
		# Comprobacion: el buffer escrito da la misma transformada.
		var ok := mm.get_instance_transform(7).is_equal_approx(xfs[7]) and mm.get_instance_color(7).is_equal_approx(cols[7])
		print("vuelta %d: sueltas %.1f ms | empaquetar %.1f + asignar %.1f ms | leer buffer %.1f ms (%d) | formato %s" % [vuelta, a, b0, b1, r, leido.size(), "OK" if ok else "MAL"])
		await process_frame
	quit()
