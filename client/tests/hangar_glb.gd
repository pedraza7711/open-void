extends SceneTree

# Que trae el .glb del hangar:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/hangar_glb.gd
#
# Antes de decidir como montarlo hay que saber que es: cuanto mide, cuantos
# triangulos trae, que nodos tiene y si la animacion de la plataforma viene
# dentro o hay que hacerla en codigo.

const RUTA := "res://assets/hangar_estacion.glb"


var _raiz: Node = null
var _paso := 0


func _initialize() -> void:
	if not ResourceLoader.exists(RUTA):
		print("MAL: no existe ", RUTA)
		quit(1)
		return

	var escena: PackedScene = load(RUTA)
	_raiz = escena.instantiate()
	get_root().add_child(_raiz)


# TODO el trabajo va aqui y no en _initialize.
#
# Las medidas usan transformadas GLOBALES, y un nodo recien añadido al
# arbol no las tiene resueltas hasta el primer fotograma: en _initialize
# Godot devuelve la identidad y suelta un error por consola, de modo que
# medio modelo salia con todo a cero. Pasa lo mismo en ambiente_juego.gd.
func _process(_d: float) -> bool:
	_paso += 1
	if _paso < 2:
		return false
	var raiz: Node = _raiz

	print("raiz: %s (%s)" % [raiz.name, raiz.get_class()])
	print("")
	print("--- Jerarquia ---")
	var total := {"nodos": 0, "mallas": 0, "verts": 0, "tris": 0}
	_recorre(raiz, 0, total)

	print("")
	print("--- Totales ---")
	print("  nodos: %d   mallas: %d" % [total["nodos"], total["mallas"]])
	print("  vertices: %d   triangulos: %d" % [total["verts"], total["tris"]])

	var caja := _caja(raiz)
	print("  caja: %.1f x %.1f x %.1f  (centro %.1f, %.1f, %.1f)" % [
		caja.size.x, caja.size.y, caja.size.z,
		caja.get_center().x, caja.get_center().y, caja.get_center().z])

	print("")
	print("--- Piezas que hacen falta para la animacion ---")
	for nombre in ["Plataforma_Elevador", "Plataforma", "Piston_Elevador",
			"CampoFuerza", "Cubierta_Superior", "Suelo_Bahia", "Suelo"]:
		var n := raiz.find_child(nombre, true, false)
		if n == null:
			print("  %-20s NO ESTA" % nombre)
			continue
		var t := "-"
		var caja_s := ""
		if n is Node3D and n.is_inside_tree():
			var p3: Vector3 = (n as Node3D).global_position
			t = "pos global (%.2f, %.2f, %.2f)" % [p3.x, p3.y, p3.z]
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var ab := (n as MeshInstance3D).mesh.get_aabb()
			caja_s = "  malla %.1fx%.1fx%.1f" % [ab.size.x, ab.size.y, ab.size.z]
		print("  %-20s %s  %s%s  (%d hijos)" % [
			nombre, n.get_class(), t, caja_s, n.get_child_count()])
		# Solo los cuatro primeros: la plataforma tiene sesenta piezas y
		# listarlas todas llena la consola sin decir nada nuevo.
		var vistos := 0
		for h in n.get_children():
			vistos += 1
			if vistos > 4:
				print("        ... y %d mas" % (n.get_child_count() - 4))
				break
			var hp := ""
			if h is Node3D:
				hp = " pos local (%.2f, %.2f, %.2f)" % [(h as Node3D).position.x,
					(h as Node3D).position.y, (h as Node3D).position.z]
			print("        hijo: %s (%s)%s" % [h.name, h.get_class(), hp])

	print("")
	print("--- Reparto en vertical (las transformadas van horneadas) ---")
	for nombre in ["Suelo_Bahia", "Plat_Cuerpo", "Piston_Elevador", "CampoFuerza",
			"Cubierta_Superior", "Cubierta_Borde", "Columna_1_1",
			"Oficinas_N_Suelo", "Baranda_Cub"]:
		var n := raiz.find_child(nombre, true, false) as MeshInstance3D
		if n == null or n.mesh == null:
			continue
		# En GLOBAL: la malla lleva su caja en espacio de objeto y la
		# altura de verdad esta en la transformada del nodo.
		var ab := n.global_transform * n.mesh.get_aabb()
		print("  %-18s  y de %+6.2f a %+6.2f   (%.1f x %.1f en planta)" % [
			nombre, ab.position.y, ab.end.y, ab.size.x, ab.size.z])

	print("")
	print("--- Que sobresale por encima de la cubierta superior (y > 8.2) ---")
	# Decide cuanto se entierra el hangar en la pista: lo que quede por
	# encima de ese corte es lo que se vera desde fuera.
	var arriba := {}
	var cima := 0.0
	for n in raiz.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var ab := mi.global_transform * mi.mesh.get_aabb()
		cima = maxf(cima, ab.end.y)
		if ab.end.y <= 8.2:
			continue
		# Se agrupan por prefijo: hay veinte postes iguales.
		var clave := str(mi.name).split("_")[0]
		if not arriba.has(clave):
			arriba[clave] = {"n": 0, "min": 1e9, "max": -1e9}
		arriba[clave]["n"] = int(arriba[clave]["n"]) + 1
		arriba[clave]["min"] = minf(float(arriba[clave]["min"]), ab.position.y)
		arriba[clave]["max"] = maxf(float(arriba[clave]["max"]), ab.end.y)
	for k in arriba:
		print("  %-18s x%-3d  y de %+6.2f a %+6.2f" % [
			k, int(arriba[k]["n"]), float(arriba[k]["min"]), float(arriba[k]["max"])])
	print("  cima del modelo: %.2f" % cima)

	print("")
	print("--- Colision que trae el modelo ---")
	# Importa para saber si se puede CAMINAR por dentro: un suelo y unas
	# paredes con forma es lo unico que necesita un personaje.
	for n in raiz.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		var padre := cs.get_parent()
		var forma := "sin forma"
		var caja_s := ""
		if cs.shape:
			forma = cs.shape.get_class()
			var ab := cs.shape.get_debug_mesh().get_aabb() if cs.shape.has_method("get_debug_mesh") else AABB()
			var g := cs.global_transform * ab
			caja_s = "  %.1f x %.1f x %.1f  en y %+.1f..%+.1f" % [
				g.size.x, g.size.y, g.size.z, g.position.y, g.end.y]
		print("  %-22s %s%s" % [padre.name, forma, caja_s])

	print("")
	print("--- La nave, para comparar ---")
	var nave: PackedScene = load("res://assets/nomad.glb")
	if nave:
		var n2: Node = nave.instantiate()
		get_root().add_child(n2)
		var cn := _caja(n2)
		print("  NOMAD sin escalar: %.1f x %.1f x %.1f" % [cn.size.x, cn.size.y, cn.size.z])
		n2.queue_free()

	print("")
	print("--- Animaciones ---")
	var hubo := false
	for n in raiz.find_children("*", "AnimationPlayer", true, false):
		hubo = true
		var ap := n as AnimationPlayer
		for nombre in ap.get_animation_list():
			var a := ap.get_animation(nombre)
			print("  %s: %.2f s, %d pistas" % [nombre, a.length, a.get_track_count()])
			for i in range(a.get_track_count()):
				print("      %s  (%d claves)" % [
					str(a.track_get_path(i)), a.track_get_key_count(i)])
	if not hubo:
		print("  ninguna: la plataforma habra que animarla en codigo")

	quit(0)
	return true


func _recorre(n: Node, nivel: int, total: Dictionary) -> void:
	total["nodos"] = int(total["nodos"]) + 1
	var extra := ""
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh:
			var v := 0
			var t := 0
			for s in range(mi.mesh.get_surface_count()):
				var arr := mi.mesh.surface_get_arrays(s)
				var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				v += vv.size()
				var idx = arr[Mesh.ARRAY_INDEX]
				t += (idx.size() / 3) if idx != null else (vv.size() / 3)
			total["mallas"] = int(total["mallas"]) + 1
			total["verts"] = int(total["verts"]) + v
			total["tris"] = int(total["tris"]) + t
			var aabb := mi.mesh.get_aabb()
			extra = "  [%d verts, %d tris, %.1fx%.1fx%.1f]" % [
				v, t, aabb.size.x, aabb.size.y, aabb.size.z]
	# Solo tres niveles: por debajo suele ser el desglose de cada pieza y
	# llena la consola sin decir nada.
	if nivel <= 2:
		print("%s%s (%s)%s" % ["    ".repeat(nivel), n.name, n.get_class(), extra])
	for h in n.get_children():
		_recorre(h, nivel + 1, total)


func _caja(raiz: Node) -> AABB:
	var caja := AABB()
	var primero := true
	for n in raiz.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var a := mi.global_transform * mi.mesh.get_aabb()
		if primero:
			caja = a
			primero = false
		else:
			caja = caja.merge(a)
	return caja
