extends SceneTree

# Cuanto tarda PlanetSurface en construir un parche de verdad (hilo aparte
# + filas repartidas entre nucleos), a ras de suelo y en aproximacion.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/coste_parche_real.gd

func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	_ejecuta.call_deferred()


func _ejecuta() -> void:
	var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
	surf.sea_level = 0.30
	get_root().add_child(surf)
	surf.setup(7000.0, 3.7)
	var d := Vector3(-0.2756, 0.4933, 0.8251).normalized()
	for half in [320.0, 900.0, 3457.0]:
		var t0 := Time.get_ticks_usec()
		surf._lanzar_construccion(d, half)
		while not WorkerThreadPool.is_task_completed(surf._build_task):
			await process_frame
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		surf._recoger_construccion()
		print("semiancho %5.0f m (celda %.1f m): parche en %.0f ms" % [half, half * 2.0 / 255.0, ms])
	print("nucleos: ", OS.get_processor_count())
	quit()
