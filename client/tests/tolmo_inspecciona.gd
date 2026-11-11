extends SceneTree

# Qué llega a Godot del tolmo (blender/tolmo_exportar.py):
#     godot --headless --path client --script tests/tolmo_inspecciona.gd
# Huesos, mallas, la forma correctora, las 12 animaciones (duración y pistas), el root motion de
# las marchas (lo que la raíz avanza por ciclo tiene que dar su velocidad) y los datos del json.

const ACCIONES := ["andar", "carga", "girar_izq", "girar_der", "reposo", "dormido", "despertar",
	"bramido", "lanzar", "zarpazo", "golpe", "muerte"]

var _fallos := 0


func _comprueba(txt: String, ok: bool) -> void:
	if not ok:
		_fallos += 1
	print(("OK " if ok else "MAL ") + txt)


func _initialize() -> void:
	var escena: PackedScene = load("res://assets/fauna/tolmo/tolmo.glb")
	_comprueba("se carga el glb", escena != null)
	if escena == null:
		quit(1)
		return
	var raiz := escena.instantiate()
	root.add_child(raiz)
	var esq: Skeleton3D = raiz.find_children("*", "Skeleton3D", true, false)[0]
	print("HUESOS ", esq.get_bone_count(), ": ", ", ".join(range(esq.get_bone_count()).map(func(i): return esq.get_bone_name(i))))
	_comprueba("lleva el hueso raiz (root motion)", esq.find_bone("raiz") >= 0)
	_comprueba("no lleva los controles de la IK", esq.find_bone("ctrl_mano.L") < 0)
	var tris := 0
	var formas := 0
	for mi in raiz.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var t := 0
		for s in m.mesh.get_surface_count():
			t += m.mesh.surface_get_array_index_len(s) / 3
		tris += t
		var bs: int = m.mesh.get_blend_shape_count() if m.mesh is ArrayMesh else 0
		formas += bs
		print("MALLA ", m.name, " tris=", t, " piel=", m.skin != null, " formas=", bs)
	print("TRIÁNGULOS EN TOTAL ", tris)
	_comprueba("trae la forma correctora del pecho", formas >= 1)
	var ap: AnimationPlayer = raiz.find_children("*", "AnimationPlayer", true, false)[0]
	var lista := ap.get_animation_list()
	for n in ACCIONES:
		_comprueba("trae la acción %s" % n, lista.has(n))
	var datos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/fauna/tolmo/tolmo_datos.json"))
	_comprueba("se lee tolmo_datos.json", datos != null and datos.has("acciones"))
	var pista := NodePath("%s:raiz" % raiz.get_path_to(esq))
	for n in lista:
		var a := ap.get_animation(n)
		var t := a.find_track(pista, Animation.TYPE_POSITION_3D)
		var p0 := a.position_track_interpolate(t, 0.0) if t >= 0 else Vector3.ZERO
		var p1 := a.position_track_interpolate(t, a.length) if t >= 0 else Vector3.ZERO
		var avanza := (p1 - p0).length()
		var d: Dictionary = datos["acciones"].get(n, {})
		print("ANIM %-10s %.2f s  pistas=%3d  raiz avanza %5.2f m %s" % [n, a.length, a.get_track_count(), avanza, p1 - p0])
		var v := float(d.get("velocidad", 0.0))
		if v > 0.0:
			var esperado := v * a.length
			_comprueba("%s avanza %.2f m por ciclo (esperado %.2f = %.1f m/s)" % [n, avanza, esperado, v],
				absf(avanza - esperado) < 0.1)
			_comprueba("%s avanza hacia delante (en glTF, -Z)" % n, (p1 - p0).z < -1.0)
		var fot := int(d.get("fotogramas", -1))
		_comprueba("%s dura lo que dice el json (%d fot.)" % [n, fot], absf(a.length - fot / 30.0) < 0.05)
	_comprueba("lanzar dice en qué fotograma suelta la piedra", datos["acciones"]["lanzar"].has("suelta"))
	_comprueba("lanzar trae la curva de la correctora",
		(datos["acciones"]["lanzar"].get("corr_lanzar", []) as Array).size() == int(datos["acciones"]["lanzar"]["fotogramas"]) + 1)
	print("FIN tolmo_inspecciona: %d fallos" % _fallos)
	quit(0 if _fallos == 0 else 1)
