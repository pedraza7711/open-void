extends Node3D

# ============================================================
#  LLUVIA
#
#  Dos capas de particulas ancladas a la CAMARA, no a la nave: en vista
#  de cabina la camara esta dentro del casco y una lluvia colgada de la
#  nave se quedaria fuera del encuadre o metida en el morro.
#
#  Cae hacia el centro del planeta, no hacia el -Y del mundo. Sobre una
#  esfera esas dos direcciones solo coinciden en un punto, asi que con
#  la vertical del mundo la lluvia caeria de lado en cuanto te alejas
#  del polo.
#
#  NO ES DE ESTADO COMPARTIDO. Que llueva o no sale de la semilla de la
#  ciudad, que todos los clientes ya tienen: dos jugadores en la misma
#  ciudad ven lo mismo sin que el servidor mande ni un byte mas. Es la
#  misma regla que el trafico y las luces: lo puramente visual no se
#  replica, se deriva.
# ============================================================

# Gotas de cada capa con la lluvia al maximo.
#
# Lo que decide si esto parece un aguacero o cuatro gotas no es el
# numero, es la DENSIDAD: 900 gotas repartidas en una caja de 68x68 y
# cien de caida son unos 500 m3 por gota, o sea llovizna invisible. La
# caja se aprieta alrededor de la camara y las gotas se reciclan rapido,
# que es lo que las concentra donde se miran.
const GOTAS_CERCA := 1000
const GOTAS_LEJOS := 750

# Cuanto tarda la lluvia en entrar y salir. Un corte seco al cruzar el
# borde de la ciudad se ve como un fallo; asi parece un frente.
const SUAVIZADO := 1.6

var _cerca: GPUParticles3D
var _lejos: GPUParticles3D
var _intensidad: float = 0.0
var _objetivo: float = 0.0
var _arriba: Vector3 = Vector3.UP
var _der: Vector3 = Vector3.RIGHT


func _ready() -> void:
	# La lluvia se coloca sola cada fotograma sobre la camara, asi que no
	# puede heredar la transformada de su padre.
	top_level = true
	# Finas y poco opacas. Con 0.055 de ancho y alfa 0.60 las estrias de
	# delante se leian como palos blancos: la lluvia se ve por la
	# cantidad de rayas, no por lo solida que sea cada una.
	_cerca = _capa(GOTAS_CERCA, Vector2(0.034, 2.4), 34.0, 48.0,
		Vector3(15.0, 5.0, 15.0), 0.95, Color(0.74, 0.83, 0.97, 0.30))
	_lejos = _capa(GOTAS_LEJOS, Vector2(0.028, 1.6), 24.0, 36.0,
		Vector3(46.0, 12.0, 46.0), 1.7, Color(0.60, 0.70, 0.86, 0.16))
	visible = false


func _capa(cantidad: int, tam: Vector2, v_min: float, v_max: float,
		caja: Vector3, vida: float, color: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = cantidad
	# Vidas cortas: una gota que cae cien unidades se pasa la mayor parte
	# de su vida lejos de la camara, donde no aporta nada y sigue
	# ocupando sitio en el presupuesto de particulas.
	p.lifetime = vida
	p.preprocess = 1.2
	# LOCALES al emisor, no al mundo.
	#
	# En espacio de mundo las gotas se quedan donde nacieron, asi que
	# volando se atraviesa el volumen de lluvia y se sale por el otro
	# lado: llueve, para, llueve, para, al ritmo al que la caja de
	# emision adelanta a sus propias gotas.
	#
	# Locales, el campo entero acompaña a la camara y la lluvia es
	# continua. Y no gira con la mirada, porque el emisor NO se orienta
	# con la camara sino con la vertical del planeta, que cambia despacio.
	p.local_coords = true
	# El eje Y de la gota sigue su velocidad y el quad mira a la camara
	# alrededor de ese eje. Es exactamente una estria de lluvia; sin esto
	# son cuadraditos flotando.
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	p.emitting = false
	# Caja de visibilidad EXPLICITA: la de por defecto son unas pocas
	# unidades alrededor del origen del emisor, que aqui esta pegado a la
	# camara, y la lluvia se descartaba entera sin dibujar una sola gota
	# ni dar un solo error.
	p.visibility_aabb = AABB(Vector3(-90.0, -90.0, -90.0),
		Vector3(180.0, 180.0, 180.0))

	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = caja
	mat.direction = Vector3(0.0, -1.0, 0.0)
	mat.spread = 3.0
	mat.initial_velocity_min = v_min
	mat.initial_velocity_max = v_max
	mat.gravity = Vector3(0.0, -24.0, 0.0)
	mat.scale_min = 0.75
	mat.scale_max = 1.35
	p.process_material = mat

	var quad := QuadMesh.new()
	quad.size = tam
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = color
	qm.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Sin escritura de profundidad: miles de estrias translucidas
	# ordenandose entre ellas producen bordes duros donde se cruzan.
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = qm
	p.draw_pass_1 = quad

	add_child(p)
	return p


# intensidad: 0 despejado, 1 aguacero.  arriba: vertical local.
#
# `inmediato` salta el suavizado. Lo usan los bancos de fotos, que hacen
# la captura a los pocos fotogramas: con el suavizado normal -1,6 s- la
# lluvia iba por el 5% cuando se disparaba la foto y salia despejado.
func set_lluvia(intensidad: float, arriba: Vector3, inmediato: bool = false) -> void:
	_objetivo = clampf(intensidad, 0.0, 1.0)
	if inmediato:
		_intensidad = _objetivo
	if arriba.length_squared() > 0.5:
		_arriba = arriba.normalized()


func _process(delta: float) -> void:
	_intensidad = move_toward(_intensidad, _objetivo, delta / SUAVIZADO)

	var llueve := _intensidad > 0.01
	visible = llueve
	_cerca.emitting = llueve
	_lejos.emitting = llueve
	if not llueve:
		return

	var cam := get_viewport().get_camera_3d()
	if cam == null:
		visible = false
		return

	# amount_ratio cambia cuantas gotas se emiten SIN reiniciar el
	# sistema: tocar `amount` vacia el buffer y la lluvia parpadea.
	_cerca.amount_ratio = _intensidad
	_lejos.amount_ratio = _intensidad

	# La caja de emision va por encima de la camara, con su Y en la
	# vertical local. Las extensiones de la caja son locales al emisor,
	# asi que la base tiene que estar orientada, no solo la posicion.
	# Transporte paralelo de la base. Reconstruirla desde un eje fijo del
	# mundo hace que gire sola al moverse por el planeta -y que pegue un
	# salto de 90 grados al cruzar el umbral donde se cambia de eje-, y
	# con las gotas locales al emisor ese giro arrastra la lluvia entera.
	_der = (_der - _arriba * _der.dot(_arriba))
	if _der.length_squared() < 0.0001:
		var eje := Vector3.RIGHT if absf(_arriba.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		_der = eje.cross(_arriba)
	_der = _der.normalized()
	var ade := _arriba.cross(_der)
	global_transform = Transform3D(Basis(_der, _arriba, ade), cam.global_position)

	# La caja de la capa cercana se adelanta un poco en la direccion de
	# la mirada: volando de frente, centrarla en la camara deja media
	# lluvia por detras, donde no se ve.
	var mira := -cam.global_basis.z
	_cerca.position = Vector3(0.0, 13.0, 0.0) + to_local(cam.global_position + mira * 7.0)
	_lejos.position = Vector3(0.0, 30.0, 0.0) + to_local(cam.global_position + mira * 20.0)

	# La direccion de caida NO se toca aqui. `direction` y `gravity` del
	# material van en el espacio del EMISOR, y el emisor ya tiene su Y en
	# la vertical local: basta con que valgan (0,-1,0). Poniendolos ademas
	# a -_arriba -que esta en espacio de mundo- la orientacion se aplicaba
	# DOS veces, y la lluvia caia de lado, en abanico y amontonada en una
	# esquina del encuadre.
