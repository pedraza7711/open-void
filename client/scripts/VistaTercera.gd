extends Node

# ============================================================
#  VISTA EN TERCERA PERSONA DEL PILOTO A PIE (tecla P)
#
#  Caminar es en primera persona, asi que el propio personaje no se veia
#  nunca. Con esto la camara sale a la espalda, sobre el hombro, y el
#  cuerpo (AvatarPersonaje.gd) se enciende y se anima con la velocidad
#  REAL del controlador: no hace falta deducirla como con el avatar de
#  otro jugador.
#
#  La comparten los dos controladores a pie: PilotoAPie (hangar de
#  ciudad, a escala del hangar) y PilotFPSController (superficie,
#  estaciones, interiores). Cada uno la monta con su escala y su mascara
#  de colision, y le pasa cada fotograma la altura del ojo y el cabeceo.
#
#  La camara no se duplica: la MISMA se cuelga de un SpringArm3D, que la
#  acerca sola si detras hay una pared. Al volver a primera persona se
#  devuelve a su sitio de antes.
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")

# Distancia de la camara a la cabeza, y cuanto se aparta a la derecha
# para que el personaje no tape el centro. En metros de modelo.
const DISTANCIA := 3.0
const HOMBRO := 0.45
const ALTURA := 0.15

var activa: bool = false
# AvatarPersonaje.gd (sin tipo: se le llama viste() y mueve()).
var avatar = null
var brazo: SpringArm3D = null

var _cuerpo: CharacterBody3D = null
var _camara: Camera3D = null
var _padre_camara: Node = null
var _xf_camara := Transform3D.IDENTITY
var _escala: float = 1.0
var _t_aire: float = 0.0


func monta(cuerpo: CharacterBody3D, camara: Camera3D, escala: float, mascara: int) -> void:
	_cuerpo = cuerpo
	_camara = camara
	_escala = escala
	name = "VistaTercera"
	cuerpo.add_child(self)

	avatar = AVATAR.new()
	avatar.name = "Cuerpo"
	avatar.scale = Vector3.ONE * escala
	avatar.visible = false
	cuerpo.add_child(avatar)
	# Estrenar el atuendo elegido y seguir los cambios del probador.
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		if str(red.look) != "":
			avatar.viste_look(str(red.look))
		elif str(red.atuendo) != "":
			avatar.viste(str(red.atuendo))
		red.atuendo_cambiado.connect(func(nombre): avatar.viste(nombre))
		red.look_cambiado.connect(func(l): avatar.viste_look(l))

	brazo = SpringArm3D.new()
	brazo.name = "BrazoCamara"
	brazo.spring_length = DISTANCIA * escala
	brazo.margin = 0.08 * escala
	var bola := SphereShape3D.new()
	bola.radius = 0.2 * escala
	brazo.shape = bola
	brazo.collision_mask = mascara
	brazo.add_excluded_object(cuerpo.get_rid())
	cuerpo.add_child(brazo)


func alterna() -> void:
	if _camara == null or brazo == null:
		return
	activa = not activa
	var era_actual := _camara.current
	# La mascara puede cambiar despues de montar (al entrar a un interior).
	brazo.collision_mask = _cuerpo.collision_mask
	if activa:
		_padre_camara = _camara.get_parent()
		_xf_camara = _camara.transform
		_camara.reparent(brazo, false)
		_camara.transform = Transform3D.IDENTITY
	else:
		_camara.reparent(_padre_camara, false)
		_camara.transform = _xf_camara
	# Sacar un nodo del arbol le quita la camara activa a la vista.
	if era_actual:
		_camara.make_current()
	avatar.visible = activa


# `ojo`: donde esta la cabeza, en ejes del cuerpo. `cabeceo`: el pitch
# de la mirada, que aqui hace orbitar la camara arriba y abajo.
func orienta(ojo: Vector3, cabeceo: float) -> void:
	if not activa:
		return
	brazo.position = ojo + Vector3(Ajustes.f("cam_tercera_hombro", HOMBRO), ALTURA, 0.0) * _escala
	brazo.rotation = Vector3(cabeceo, 0.0, 0.0)


# `vel` en coordenadas del mundo, tal cual la lleva el CharacterBody3D.
func anima(vel: Vector3, en_suelo: bool, agachado: bool, delta: float,
		nadando: bool = false, cabeceo: float = 0.0) -> void:
	if not activa or avatar == null:
		return
	if nadando:
		avatar.nada(_cuerpo.global_basis.inverse() * vel / _escala, cabeceo, delta)
		return
	# Un escalon que sube la capsula, o una costura del suelo, despegan
	# un fotograma: no es un salto, y la pose de caer se veria parpadear.
	_t_aire = 0.0 if en_suelo else _t_aire + delta
	var local := _cuerpo.global_basis.inverse() * vel / _escala
	# Saltar si se nota al instante: subir rapido no es una costura.
	avatar.mueve(local, _t_aire < 0.12 and local.y < 2.0, agachado, delta)


# DENTRO DE UNA NAVE la fisica camina por una copia del interior cerca del
# origen del mundo y lo que se ve es otra copia, en la posicion real de la
# nave (ver HangarInterior._monta_vista). La camara ya se refleja de una a
# otra; el cuerpo tiene que ir con ella o, en tercera persona, se veria la
# nave vacia. `espejo` lleva de la copia fisica a la que se ve.
func refleja(espejo: Transform3D) -> void:
	if avatar == null:
		return
	if not activa:
		sin_reflejo()
		return
	if not avatar.top_level:
		avatar.top_level = true
	avatar.global_transform = espejo * _cuerpo.global_transform * Transform3D(Basis.from_scale(Vector3.ONE * _escala), Vector3.ZERO)


func sin_reflejo() -> void:
	if avatar == null or not avatar.top_level:
		return
	avatar.top_level = false
	avatar.transform = Transform3D(Basis.from_scale(Vector3.ONE * _escala), Vector3.ZERO)
