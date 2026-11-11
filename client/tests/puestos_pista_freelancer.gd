extends SceneTree

# Vista cenital de cada puesto de carga con la Freelancer en su pista, en
# dos orientaciones (morro hacia fuera, y de costado). Para decidir como
# se posa una nave de 38 m en pistas pensadas para la de antes. Con ventana:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/puestos_pista_freelancer.gd
#
# Salen en user://puestos_pista/<tipo>.png

func _initialize() -> void:
	get_root().size = Vector2i(1100, 1100)
	_e.call_deferred()


func _e() -> void:
	var datos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://").path_join("../server/puestos_modelos.json")))
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-70, 20, 0)
	get_root().add_child(sol)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.25, 0.3, 0.25)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.7)
	var we := WorldEnvironment.new()
	we.environment = env
	get_root().add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 240.0
	get_root().add_child(cam)
	cam.global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2, 0, 0)), Vector3(0, 200, 0))
	var fl := load("res://assets/naves/freelancer_max.glb") as PackedScene
	for tipo in datos["tipos"]:
		var t: Dictionary = datos["tipos"][tipo]
		var raiz := Node3D.new()
		get_root().add_child(raiz)
		var pu := (load(str(t["modelo"])) as PackedScene).instantiate() as Node3D
		raiz.add_child(pu)
		var c: Array = t["pista"]["centro"]
		var centro := Vector3(float(c[0]), 0.0, float(c[2]))
		var fuera := Vector3(centro.x, 0, centro.z).normalized()
		# Anillo de la huella.
		var disco := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = float(t["huella"]) - 0.4
		tor.outer_radius = float(t["huella"])
		disco.mesh = tor
		var rojo := StandardMaterial3D.new()
		rojo.albedo_color = Color(1, 0.1, 0.1)
		rojo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		disco.material_override = rojo
		disco.position.y = 12.0
		raiz.add_child(disco)
		# Morro hacia fuera (verde) y de costado (azul, semitransparente).
		for k in 2:
			var n := fl.instantiate() as Node3D
			# El .glb lleva el morro a -Z.
			var morro := fuera if k == 0 else Vector3(-fuera.z, 0, fuera.x)
			n.global_transform = Transform3D(Basis.looking_at(morro, Vector3.UP), centro + Vector3(0, 0.2 + k * 0.1, 0))
			raiz.add_child(n)
			n.global_transform = Transform3D(Basis.looking_at(morro, Vector3.UP), centro + Vector3(0, 0.2 + k * 10.0, 0))
			if k == 1:
				for m in n.find_children("*", "MeshInstance3D", true, false):
					var tm := StandardMaterial3D.new()
					tm.albedo_color = Color(0.2, 0.5, 1.0, 0.45)
					tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					(m as MeshInstance3D).material_override = tm
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png("user://puestos_pista/%s.png" % tipo)
		print("foto ", tipo)
		raiz.queue_free()
		await process_frame
	quit()
