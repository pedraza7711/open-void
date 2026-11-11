extends SceneTree

# Qué llega a Godot del cavador (blender/cavador_exportar.py):
#     godot --headless --path client --script tests/cavador_inspecciona.gd
# Huesos, mallas, animaciones (duración y pistas) y el root motion: reptar
# avanza 4 m por ciclo (2 m/s), salir y zambullirse avanzan lo que la cabeza
# por el camino de la brecha, y el resto va en el sitio.

const ESPERADO := {"reptar": 4.0, "nadar": 0.0, "nadar_rapido": 0.0, "acechar": 0.0, "alzado": 0.0,
	"golpe": 0.0, "respingo": 0.0}

var _fallos := 0


func _comprueba(txt: String, ok: bool) -> void:
	if not ok:
		_fallos += 1
	print(("OK " if ok else "MAL ") + txt)


func _initialize() -> void:
	var escena: PackedScene = load("res://assets/fauna/cavador/cavador.glb")
	var raiz := escena.instantiate()
	root.add_child(raiz)
	var esq: Skeleton3D = raiz.find_children("*", "Skeleton3D", true, false)[0]
	print("HUESOS ", esq.get_bone_count(), ": ", ", ".join(range(esq.get_bone_count()).map(func(i): return esq.get_bone_name(i))))
	_comprueba("lleva el hueso raiz (root motion)", esq.find_bone("raiz") >= 0)
	var tris := 0
	for mi in raiz.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var t := 0
		for s in m.mesh.get_surface_count():
			t += m.mesh.surface_get_array_index_len(s) / 3
		tris += t
		print("MALLA ", m.name, " tris=", t, " piel=", m.skin != null)
	print("TRIÁNGULOS EN TOTAL ", tris)
	var ap: AnimationPlayer = raiz.find_children("*", "AnimationPlayer", true, false)[0]
	_comprueba("trae las 9 acciones", ap.get_animation_list().size() >= 9)
	var pista := NodePath("%s:raiz" % raiz.get_path_to(esq))
	for n in ap.get_animation_list():
		var a := ap.get_animation(n)
		var t := a.find_track(pista, Animation.TYPE_POSITION_3D)
		var p0 := a.position_track_interpolate(t, 0.0) if t >= 0 else Vector3.ZERO
		var p1 := a.position_track_interpolate(t, a.length) if t >= 0 else Vector3.ZERO
		var avanza := (p1 - p0).length()
		print("ANIM %-13s %.2f s  pistas=%3d  raiz avanza %5.2f m %s" % [n, a.length, a.get_track_count(), avanza, p1 - p0])
		if ESPERADO.has(n):
			_comprueba("%s avanza %.2f m (esperado %.2f)" % [n, avanza, ESPERADO[n]], absf(avanza - float(ESPERADO[n])) < 0.05)
		elif n in ["salir", "zambullirse"]:
			# hacia delante: en glTF el bicho mira a -Z
			_comprueba("%s avanza hacia delante (%.2f m)" % [n, avanza], (p1 - p0).z < -1.0)
	print("FIN cavador_inspecciona: %d fallos" % _fallos)
	quit(0 if _fallos == 0 else 1)
