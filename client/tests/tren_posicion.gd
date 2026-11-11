extends SceneTree

# Donde acaba el tren de aterrizaje:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/tren_posicion.gd
#
# `nomad_en_juego.gd` comprueba que la animacion EXISTE y que se
# reproduce con el estado adecuado. Eso no dice nada de adonde va el
# tren: desde la cabina se veian las ruedas del morro delante del
# parabrisas, o sea desplegandose hacia ARRIBA.
#
# Un tren de aterrizaje tiene que quedar por debajo del casco y dentro
# de su planta. Aqui se mide.

const ESCENA := "res://scenes/Ship.tscn"

var fallos := 0


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre)
	else:
		print("  MAL  ", nombre, "   ", detalle)
		fallos += 1


func piezas(raiz: Node, trozo: String) -> Array:
	var fuera: Array = []
	for m in raiz.find_children("*", "MeshInstance3D", true, false):
		if trozo in m.name:
			fuera.append(m)
	return fuera


# Caja envolvente en el espacio de la NAVE, no del mundo.
func caja_local(nave: Node3D, nodos: Array) -> AABB:
	var caja := AABB()
	var primera := true
	var inv := nave.global_transform.affine_inverse()
	for m in nodos:
		var mi := m as MeshInstance3D
		var local := inv * mi.global_transform * mi.get_aabb()
		if primera:
			caja = local
			primera = false
		else:
			caja = caja.merge(local)
	return caja


func _process(_delta: float) -> bool:
	var nave: Node3D = (load(ESCENA) as PackedScene).instantiate()
	get_root().add_child(nave)
	nave.setup("p1", "Piloto", true, {"entityType": "ship", "isNPC": false})

	var ap: AnimationPlayer = nave.tren_animador
	comprueba("hay animador", ap != null)
	if ap == null or nave.nomad_root == null:
		print(fallos, " COMPROBACIONES FALLIDAS")
		quit(1)
		return true

	var clip: Animation = ap.get_animation(nave._anim_tren)
	var ruedas: Array = piezas(nave.nomad_root, "Rueda")
	if ruedas.is_empty():
		ruedas = piezas(nave.nomad_root, "Tren")
	comprueba("se encuentran las piezas del tren", not ruedas.is_empty())

	# Casco sin el tren, para tener contra que comparar.
	var casco: Array = []
	for m in nave.nomad_root.find_children("*", "MeshInstance3D", true, false):
		if not ("Tren" in m.name or "Compuerta" in m.name or "Rueda" in m.name):
			casco.append(m)
	var caja_casco := caja_local(nave, casco)
	print("  casco: y de %.2f a %.2f, z de %.2f a %.2f" % [
		caja_casco.position.y, caja_casco.end.y,
		caja_casco.position.z, caja_casco.end.z])

	for etapa in [["recogido", 0.0], ["extendido", clip.length]]:
		ap.play(nave._anim_tren)
		ap.seek(float(etapa[1]), true)
		ap.advance(0.0)
		var caja := caja_local(nave, ruedas)
		print("  tren %s: y de %.2f a %.2f, z de %.2f a %.2f" % [
			str(etapa[0]), caja.position.y, caja.end.y,
			caja.position.z, caja.end.z])

		if str(etapa[0]) == "extendido":
			# Por debajo del casco: es lo que hace que sea un tren de
			# aterrizaje y no un adorno en el morro.
			comprueba("extendido, el tren queda por debajo del casco",
				caja.position.y < caja_casco.position.y + 0.05,
				"tren %.2f contra casco %.2f" % [caja.position.y, caja_casco.position.y])
			# Y dentro de la planta: si se sale por delante, aparece en
			# mitad del parabrisas.
			comprueba("y dentro de la planta del casco",
				caja.end.z < caja_casco.end.z,
				"tren llega a z=%.2f y el casco a %.2f" % [caja.end.z, caja_casco.end.z])
		else:
			comprueba("recogido, el tren se guarda dentro del casco",
				caja.position.y > caja_casco.position.y - 0.05,
				"tren %.2f contra casco %.2f" % [caja.position.y, caja_casco.position.y])

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
	return true
