extends SceneTree

# Comprueba que el modelo NOMAD entra bien en Godot:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/nomad_glb.gd
#
# Lo que de verdad importa aqui es la ORIENTACION. El glTF se escribe con
# Y arriba, asi que el +Y de Blender -el morro- acaba en -Z si nadie lo
# corrige, y la nave entraria al juego volando de espaldas. Es un fallo
# que se ve raro pero no rompe nada, o sea de los que se quedan.

const RUTA := "res://assets/nomad.glb"

var fallos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre)
	else:
		print("  MAL  ", nombre, "   ", detalle)
		fallos += 1


# La transformada acumulada hasta `tope`, calculada a mano.
#
# NO se usa `global_transform`: dentro de `_init` de un SceneTree el arbol
# todavia no ha arrancado, asi que devuelve la identidad y ademas escupe
# un error por consola. La primera version de este banco cayo justo ahi y
# dio por mala la orientacion del modelo, que era correcta.
func hasta_la_raiz(nodo: Node3D, tope: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = nodo
	while n != null and n != tope:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


func caja_de(nodo: Node) -> AABB:
	var caja := AABB()
	var primera := true
	for m in nodo.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var mundo := hasta_la_raiz(mi, nodo.get_parent()) * mi.get_aabb()
		if primera:
			caja = mundo
			primera = false
		else:
			caja = caja.merge(mundo)
	return caja


func malla_llamada(nodo: Node, trozo: String) -> MeshInstance3D:
	for m in nodo.find_children("*", "MeshInstance3D", true, false):
		if trozo in m.name:
			return m
	return null


func _init() -> void:
	comprueba("el archivo existe", ResourceLoader.exists(RUTA))
	if not ResourceLoader.exists(RUTA):
		print(fallos, " COMPROBACIONES FALLIDAS")
		quit(1)
		return

	var escena: PackedScene = load(RUTA)
	var nave: Node3D = escena.instantiate()
	get_root().add_child(nave)

	var mallas := nave.find_children("*", "MeshInstance3D", true, false)
	print("  piezas de malla: ", mallas.size())
	comprueba("trae mallas", mallas.size() >= 15, str(mallas.size()))

	var caja := caja_de(nave)
	var largo := caja.size.z
	var ancho := caja.size.x
	var alto := caja.size.y
	print("  medidas (x,y,z) = (%.2f, %.2f, %.2f)" % [ancho, alto, largo])
	comprueba("es mas larga que ancha", largo > ancho, "%.2f vs %.2f" % [largo, ancho])
	comprueba("es chata", alto < ancho, "%.2f vs %.2f" % [alto, ancho])

	# El morro: la cabina tiene que quedar en Z POSITIVO, como en Ship.tscn.
	var cristal := malla_llamada(nave, "Cristal")
	comprueba("hay cabina", cristal != null)
	if cristal:
		var z := (hasta_la_raiz(cristal, nave.get_parent()) * cristal.get_aabb()).get_center().z
		comprueba("la cabina mira al morro (+Z)", z > 0.5, "z = %.2f" % z)

	# El tren tiene que llegar entero, con sus nombres.
	for pieza in ["Tren_Morro", "Tren_Izq", "Tren_Der",
			"Compuerta_Izq", "Compuerta_Der"]:
		comprueba("llega " + pieza, malla_llamada(nave, pieza) != null)

	# Y la animacion, que es la razon de exportar en glTF y no en OBJ.
	var reproductores := nave.find_children("*", "AnimationPlayer", true, false)
	comprueba("trae un AnimationPlayer", reproductores.size() > 0)
	if reproductores.size() > 0:
		var ap := reproductores[0] as AnimationPlayer
		var lista := ap.get_animation_list()
		print("  animaciones: ", lista)
		comprueba("trae alguna animacion", lista.size() > 0)
		if lista.size() > 0:
			var anim := ap.get_animation(lista[0])
			comprueba("la animacion dura algo", anim.length > 0.3,
				"%.2f s" % anim.length)
			# Que MUEVA el tren, no solo que exista.
			var pistas_tren := 0
			for i in anim.get_track_count():
				var ruta := str(anim.track_get_path(i))
				if "Tren" in ruta or "Compuerta" in ruta:
					pistas_tren += 1
			comprueba("la animacion mueve tren y compuertas", pistas_tren >= 5,
				str(pistas_tren) + " pistas")

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
