extends RefCounted

# ============================================================
#  ANIMACIONES INDEPENDIENTES DE UNA NAVE IMPORTADA
#
#  Un AnimationPlayer reproduce UNA animacion a la vez: con el que trae
#  el .glb, bajar la rampa pararia el tren a medio desplegar. La
#  Freelancer MAX (naves/nave_freelancer_max) trae seis -tren, rampa, dos
#  taquillas y dos cajones- y cada una tiene que poder moverse sola.
#
#  `separa()` crea un AnimationPlayer por animacion, todos apuntando al
#  mismo nodo raiz, con una biblioteca que solo tiene la suya. Funciona
#  porque scripts/importar_freelancer.gd ya dejo cada animacion con
#  las pistas de SUS piezas y nada mas: si no, cada una devolveria a su
#  pose de reposo las piezas de las otras.
#
#  `pon()` deja una animacion abierta o cerrada, reproduciendola hacia
#  delante o hacia atras desde donde este (o saltando al final).
# ============================================================


# nombre de la animacion -> AnimationPlayer propio.
static func separa(original: AnimationPlayer) -> Dictionary:
	var salida := {}
	if original == null:
		return salida
	var padre := original.get_parent()
	for nombre in original.get_animation_list():
		var anim := original.get_animation(nombre)
		var lib := AnimationLibrary.new()
		lib.add_animation(nombre, anim)
		var ap := AnimationPlayer.new()
		ap.name = "Anim_" + str(nombre)
		padre.add_child(ap)
		# Mismo nodo raiz que el original, visto desde el mismo padre.
		ap.root_node = original.root_node
		ap.add_animation_library("", lib)
		# Cerrado de salida: la pose del modelo es la de vuelo.
		ap.play(nombre)
		ap.seek(0.0, true)
		ap.pause()
		salida[str(nombre)] = ap
	# El original ya no hace falta y, si se quedara, cualquiera que lo
	# reprodujera pelearia con los nuevos por las mismas piezas.
	original.queue_free()
	return salida


# Abre (true) o cierra (false) la animacion `nombre` del reproductor `ap`.
# `al_momento` salta al final sin reproducir: para montar una nave que
# ya estaba posada, sin verla desplegarse delante de todo el mundo.
static func pon(ap: AnimationPlayer, nombre: String, abierto: bool, al_momento := false) -> void:
	if ap == null or not ap.has_animation(nombre):
		return
	var largo := ap.get_animation(nombre).length
	if al_momento:
		ap.play(nombre)
		ap.seek(largo if abierto else 0.0, true)
		ap.pause()
		return
	# Desde donde este, no desde el principio: cerrar una rampa a medio
	# abrir tiene que salir de ahi, no dar un salto.
	var t := ap.current_animation_position if ap.current_animation == nombre or ap.assigned_animation == nombre else (0.0 if abierto else largo)
	if abierto:
		ap.play(nombre)
	else:
		ap.play_backwards(nombre)
	ap.seek(t, true)


# Si la animacion esta abierta (o abriendose).
static func abierto(ap: AnimationPlayer, nombre: String) -> bool:
	if ap == null or not ap.has_animation(nombre):
		return false
	var largo := ap.get_animation(nombre).length
	if ap.is_playing():
		return ap.get_playing_speed() > 0.0
	return ap.current_animation_position > largo * 0.5
