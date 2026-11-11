extends Node3D

# ============================================================
#  EL PERSONAJE A PIE (modelo animado con ropa intercambiable)
#
#  Sustituye al astronauta estatico de antes. Es el personaje de
#  naves/personaje (ver su README): esqueleto humanoide, 33 animaciones
#  y 73 atuendos por cuerpo que se cargan bajo demanda. Los dos cuerpos,
#  masculino y femenino; los recursos se copiaron a res://personaje/.
#
#  NOMBRE DE UN ATUENDO (el que se guarda y viaja por la red): "Piloto"
#  es el atuendo en el cuerpo masculino y "Femenino_Piloto" en el
#  femenino. Asi los nombres de antes siguen valiendo y el servidor no
#  tiene que saber nada de cuerpos (solo admite letras y "_").
#
#  Lo usan tres sitios, siempre igual:
#  - ShipController: el avatar que ven los DEMAS cuando alguien camina.
#    No hay velocidad de red, asi que se deduce de las posiciones
#    interpoladas (mueve_estimado).
#  - PilotoAPie / PilotFPSController: el propio cuerpo en tercera
#    persona (P). Ahi la velocidad y el suelo son de verdad (mueve).
#  - MenuAtuendo: la vista previa del probador.
#
#  CONVENCION: el frente de este nodo es -Z, como el del piloto a pie.
#  El GLB mira a +Z, asi que el modelo va girado media vuelta dentro.
#  Las velocidades que recibe van en ejes LOCALES de este nodo y en
#  metros "de modelo" (quien lo escale divide por su escala).
# ============================================================

const MODELO := "res://personaje/exportados/Personaje_%s.glb"
const CUERPOS := ["Masculino", "Femenino"]
const PREFIJO_FEMENINO := "Femenino_"
const CARPETA_ITEMS := "res://personaje/godot/items"
const CARPETA_CONJUNTOS := "res://personaje/godot/conjuntos"
const EQUIPAMIENTO := preload("res://personaje/godot/equipamiento.gd")

# Pelo, cejas y barba no son de ningun atuendo: se quedan al cambiarlo.
const BASICOS := {
	"Masculino": ["Ropa_Interior", "Cejas", "Pelo_Peinado_Atras", "Perilla"],
	"Femenino": ["Ropa_Interior", "Cejas", "Pelo_Coleta"],
}
# Es un juego de pilotos: de fabrica, el mono de piloto.
const ATUENDO_DEFECTO := "Piloto"

# glTF no guarda si una animacion es en bucle (ver el README del personaje).
const EN_BUCLE := ["Idle", "Idle_Armado", "Caminar", "Correr", "Sprint", "Caminar_Atras",
	"Lateral_Izq", "Lateral_Der", "Salto_Aire", "Salto_Caida", "Agachado_Idle",
	"Agachado_Caminar", "Apuntar_Pistola", "Apuntar_Rifle", "Bloquear", "Sentarse", "Esperar",
	"Flotar", "Nadar"]

# Velocidad (m/s de modelo) a la que cada ciclo apoya bien los pies. Se
# reproduce mas rapido o mas lento en proporcion, dentro de un margen,
# para que no patine. Los umbrales separan un ciclo del siguiente.
# Caminar (03/11/2026, medido sobre la toma: la velocidad que deja quieto de media el pie mas bajo): la captura es asimetrica; con el pie izquierdo apoyado
# avanza 0,60 m/s y con el derecho 1,05 (era 1,6 para todo y quien andaba despacio patinaba). El
# ritmo se ajusta al pie que apoya en cada momento (_paso_caminar). Correr y Sprint no se midieron
# bien (la fase de vuelo) y se quedan como estaban.
const PASO_CAMINAR := 0.77
const PASO_CAMINAR_IZQ := 0.60
const PASO_CAMINAR_DER := 1.05
const PASO_CORRER := 4.3
const PASO_SPRINT := 7.0
const PASO_ATRAS := 1.5
const PASO_AGACHADO := 1.2
const HASTA_CAMINAR := 2.7
const HASTA_CORRER := 5.6
const QUIETO := 0.35

# EN EL AGUA (ver nada()): Flotar quieto y Nadar (braza) avanzando. La
# braza esta horneada tumbada y apoyada en el suelo de la toma: se sube
# ALZA_BRAZA para que la espalda quede a flor de agua, porque los pies del
# controlador van ALTURA_FLOTE (1,5 m) bajo la lamina.
const ALZA_BRAZA := 1.15
const PASO_NADO := 2.2
const RITMO_AGUA := 6.0

const MEZCLA := 0.18
# Lo rapido que el cuerpo se gira hacia donde camina.
const GIRO := 9.0

# CON UN ARMA DE FUEGO EN LA MANO (pistola o rifle) el tronco, los brazos y
# la cabeza la empuñan apuntando: es la pose de Apuntar_<Arma> del glb, que
# un modificador del esqueleto (PoseArma, abajo) pone ENCIMA de la
# locomocion, asi que las piernas siguen andando o corriendo. Despues tuerce
# la columna (Spine, Chest, UpperChest) lo justo para que el cañon apunte de
# verdad a `mira` (lo que hay bajo la cruz de la camara: sigue el cabeceo) o,
# si nadie la da (otros jugadores, guardias), al frente de este nodo. Al
# disparar (retroceso()) se suma el golpe de Disparar_<Arma>.
const ARMAS_FUEGO := ["Pistola", "Rifle"]
# Donde acaba el cañon en la malla de cada arma (su punta en -Z).
const BOCA := {"Pistola": Vector3(0.0, 0.03, -0.25), "Rifle": Vector3(0.0, 0.03, -0.66)}
const PASO_LATERAL := 1.4
# Armado se mira siempre al frente: andando en diagonal las piernas se giran
# hasta GIRO_ARMADO hacia donde se va y la columna lo deshace.
const GIRO_ARMADO := 0.96   # 55°
# Lo mas que se tuerce la columna para apuntar (rad), y lo rapido que entra
# y sale la pose al sacar o guardar el arma.
const TORSION_MAX := 1.66   # 95°
const RITMO_ARMA := 6.0

var modelo: Node3D
var equipo: Node
var cuerpo: String = ""
var animador: AnimationPlayer
var atuendo: String = ""
# Lo que lleva puesto prenda a prenda ("<Cuerpo>|id,id,...", ver
# server/ropa.js), si se vistio asi; "" si lleva un conjunto entero.
var look: String = ""

var _pendiente: String = ""
var _pendiente_look: String = ""
var _accion: String = ""
var _en_aire: bool = false
var _giro: float = 0.0
# Para mueve_estimado: si se le supone en el aire, si ya ha empezado a
# bajar, y cuanto lleva subiendo, cayendo o sin moverse en vertical.
var _aire_est: bool = false
var _bajando: bool = false
var _t_sube: float = 0.0
var _t_cae: float = 0.0
var _t_plano: float = 0.0
# La vista previa puede fijar una animacion y olvidarse del movimiento.
var _fija: String = ""
# Si la fija de un solo uso vuelve a empezar al acabar (el probador) o se
# queda en su ultimo fotograma (un muerto: "Morir" no se repite).
var _fija_repite := true
var _en_agua: bool = false
# Donde apunta, en global (null = al frente). Lo pone ArmaMano en tercera persona.
var mira = null
var _pose_arma: SkeletonModifier3D = null
var _t_retroceso: float = 99.0


func _ready() -> void:
	if _pendiente_look != "":
		var l := _pendiente_look
		_pendiente_look = ""
		_monta(l.get_slice("|", 0))
		if viste_look(l):
			return
	var inicial := _pendiente if _pendiente != "" else ATUENDO_DEFECTO
	_pendiente = ""
	_monta(cuerpo_de(inicial))
	viste(inicial)


# El cuerpo y la ropa se quedan cargados: load() solo reutiliza un recurso
# mientras alguien lo tenga, y al volver a los mandos el piloto a pie se
# borra; cada [H] volvia a leer del disco el modelo y las prendas (~50 ms con
# la imagen congelada al levantarse).
static var _cargados := {}

static func _recurso(ruta: String) -> Resource:
	if not _cargados.has(ruta):
		_cargados[ruta] = load(ruta)
	return _cargados[ruta]


# Carga el cuerpo (quitando el que hubiera) con su ropa basica.
func _monta(nuevo: String) -> void:
	if is_instance_valid(modelo):
		remove_child(modelo)
		modelo.queue_free()
	if is_instance_valid(equipo):
		remove_child(equipo)
		equipo.queue_free()
	modelo = null
	equipo = null
	animador = null
	atuendo = ""
	cuerpo = nuevo
	var escena := _recurso(MODELO % nuevo) as PackedScene
	if escena == null:
		push_warning("[AvatarPersonaje] no se pudo cargar " + MODELO % nuevo)
		return
	modelo = escena.instantiate()
	modelo.name = "Modelo"
	modelo.rotation.y = PI + _giro
	add_child(modelo)

	equipo = EQUIPAMIENTO.new()
	equipo.name = "Equipamiento"
	equipo.modelo = modelo
	equipo.cuerpo = nuevo
	var inicial: Array = []
	for pieza in BASICOS[nuevo]:
		var item = _recurso("%s/%s_%s.tres" % [CARPETA_ITEMS, nuevo, pieza])
		if item:
			inicial.append(item)
	equipo.equipo_inicial = inicial
	add_child(equipo)

	animador = modelo.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animador:
		for nombre in animador.get_animation_list():
			var anim := animador.get_animation(nombre)
			anim.loop_mode = Animation.LOOP_LINEAR if nombre in EN_BUCLE else Animation.LOOP_NONE
		animador.animation_finished.connect(_al_terminar)
		animador.play(_fija if _fija != "" and animador.has_animation(_fija) else "Idle")
	var esqs := modelo.find_children("*", "Skeleton3D", true, false)
	if not esqs.is_empty() and animador:
		var esq := esqs[0] as Skeleton3D
		_pose_arma = PoseArma.new()
		_pose_arma.name = "PoseArma"
		_pose_arma.av = self
		esq.add_child(_pose_arma)


# El cuerpo de un nombre de atuendo, y el atuendo sin el cuerpo.
static func cuerpo_de(nombre: String) -> String:
	return "Femenino" if nombre.begins_with(PREFIJO_FEMENINO) else "Masculino"


static func sin_cuerpo(nombre: String) -> String:
	return nombre.trim_prefix(PREFIJO_FEMENINO)


static func con_cuerpo(nombre: String, de_cuerpo: String) -> String:
	return (PREFIJO_FEMENINO + nombre) if de_cuerpo == "Femenino" else nombre


# Nombres de los atuendos de un cuerpo, sin el prefijo ("Piloto",
# "Noble"...), ordenados.
static func atuendos(de_cuerpo: String = "Masculino") -> PackedStringArray:
	var lista := PackedStringArray()
	var dir := DirAccess.open(CARPETA_CONJUNTOS)
	if dir == null:
		return lista
	for archivo in dir.get_files():
		archivo = archivo.trim_suffix(".remap")
		if archivo.begins_with(de_cuerpo + "_") and archivo.ends_with(".tres"):
			lista.append(archivo.trim_prefix(de_cuerpo + "_").trim_suffix(".tres"))
	lista.sort()
	return lista


# Viste un atuendo por su nombre completo (con el cuerpo, ver arriba).
# Devuelve false si no existe (un nombre raro de la red, por ejemplo), y
# entonces no cambia nada. Si es del otro cuerpo, cambia de cuerpo.
func viste(nombre: String) -> bool:
	if nombre == "":
		return false
	if equipo == null:
		_pendiente = nombre
		return true
	if nombre == atuendo:
		return true
	var de_cuerpo := cuerpo_de(nombre)
	var ruta := "%s/%s_%s.tres" % [CARPETA_CONJUNTOS, de_cuerpo, sin_cuerpo(nombre)]
	if not ResourceLoader.exists(ruta):
		return false
	var conjunto = _recurso(ruta)
	if conjunto == null:
		return false
	if de_cuerpo != cuerpo:
		_monta(de_cuerpo)
		if equipo == null:
			return false
	equipo.equipar_conjunto(conjunto)
	atuendo = nombre
	look = ""
	return true


# Viste prenda a prenda: "<Cuerpo>|id,id,..." con las ids logicas de las
# prendas ("Piloto_Casco", "Comando_Pesado_Pechera"), que pueden ser de
# conjuntos distintos. Quita toda la ropa que no sea la basica y pone la que
# dice. Devuelve false si el look no se entiende (y entonces no cambia nada).
func viste_look(nuevo: String) -> bool:
	var partes := nuevo.split("|")
	if partes.size() != 2 or not (partes[0] in ["Masculino", "Femenino"]):
		return false
	if equipo == null:
		_pendiente_look = nuevo
		return true
	if nuevo == look:
		return true
	if partes[0] != cuerpo:
		_monta(partes[0])
		if equipo == null:
			return false
	for slot in equipo.equipado.keys():
		if not (slot in equipo.SLOTS_BASICOS):
			equipo.desequipar(slot)
	for id in partes[1].split(",", false):
		var ruta := "%s/%s_%s.tres" % [CARPETA_ITEMS, cuerpo, id]
		if ResourceLoader.exists(ruta):
			equipo.equipar(_recurso(ruta))
	look = nuevo
	atuendo = ""
	return true


# Lo que lleva puesto como look, sea como sea que se vistio (un conjunto
# entero tambien se puede leer prenda a prenda).
func look_actual() -> String:
	if look != "" or equipo == null:
		return look
	var ids: PackedStringArray = []
	for slot in equipo.equipado:
		if slot in equipo.SLOTS_BASICOS:
			continue
		var it = equipo.equipado[slot].get("item")
		if it != null:
			ids.append(str(it.id))
	return cuerpo + "|" + ",".join(ids)


var _esq_pasos: Skeleton3D = null
var _pies := [-1, -1]

## El paso de "Caminar" con el pie que apoya ahora (el mas bajo): ver PASO_CAMINAR_IZQ/DER.
func _paso_caminar() -> float:
	if _esq_pasos == null or not is_instance_valid(_esq_pasos):
		_esq_pasos = modelo.find_child("Skeleton3D", true, false) as Skeleton3D if modelo else null
		if _esq_pasos:
			_pies = [_esq_pasos.find_bone("LeftFoot"), _esq_pasos.find_bone("RightFoot")]
	if _esq_pasos == null or _pies[0] < 0 or _pies[1] < 0:
		return PASO_CAMINAR
	var izq := _esq_pasos.get_bone_global_pose(_pies[0]).origin.y
	var der := _esq_pasos.get_bone_global_pose(_pies[1]).origin.y
	return PASO_CAMINAR_IZQ if izq < der else PASO_CAMINAR_DER


# Animacion segun el movimiento. `v` en ejes locales de este nodo y en
# m/s de modelo: x derecha, y arriba, -z adelante.
func mueve(v: Vector3, en_suelo: bool, agachado: bool = false, delta: float = 0.016) -> void:
	if animador == null or _fija != "":
		return
	if _en_agua:
		_en_agua = false
		if modelo:
			modelo.position.y = 0.0
			modelo.rotation.x = 0.0
	var horiz := Vector2(v.x, -v.z)   # x derecha, y adelante
	var rapidez := horiz.length()
	var giro_quiero := 0.0

	if not en_suelo:
		_en_aire = true
		if _accion == "" or _accion == "Salto_Aterrizaje":
			_accion = ""
			_pon("Salto_Aire" if v.y > 0.0 else "Salto_Caida")
	elif _en_aire:
		_en_aire = false
		if rapidez < QUIETO:
			accion("Salto_Aterrizaje")

	var arma := arma_de_fuego()
	if en_suelo and _accion == "":
		animador.speed_scale = 1.0
		if rapidez < QUIETO:
			# Quieto y armado, las piernas abiertas de la pose de apuntar.
			_pon("Agachado_Idle" if agachado else ("Apuntar_" + arma if arma != "" else "Idle"))
		elif arma != "":
			# Armado se mira al frente (ver GIRO_ARMADO): adelante, atras o de
			# lado, con las piernas algo giradas hacia donde se va.
			var ang := atan2(horiz.x, horiz.y)
			var nombre := ""
			var paso := 1.0
			var tope := 1.6
			if absf(ang) <= deg_to_rad(60.0) or agachado:
				giro_quiero = clampf(-ang, -GIRO_ARMADO, GIRO_ARMADO)
				if agachado:
					nombre = "Agachado_Caminar"
					paso = PASO_AGACHADO
				elif rapidez < HASTA_CAMINAR:
					nombre = "Caminar"
					paso = _paso_caminar()
				elif rapidez < HASTA_CORRER:
					nombre = "Correr"
					paso = PASO_CORRER
				else:
					nombre = "Sprint"
					paso = PASO_SPRINT
			elif absf(ang) >= deg_to_rad(120.0):
				nombre = "Caminar_Atras"
				paso = PASO_ATRAS
				tope = 2.2
				giro_quiero = clampf(-(ang - PI * signf(ang)), -GIRO_ARMADO, GIRO_ARMADO)
			else:
				nombre = "Lateral_Der" if ang > 0.0 else "Lateral_Izq"
				paso = PASO_LATERAL
				tope = 2.2
				giro_quiero = -(ang - signf(ang) * PI * 0.5)
			_pon(nombre)
			animador.speed_scale = clampf(rapidez / paso, 0.6, 2.2 if nombre == "Caminar" else tope)
		else:
			# El cuerpo se gira hacia donde va, como en cualquier juego en
			# tercera persona: un paso lateral a 4 m/s no existe en la
			# captura, pero correr girado si. Hacia atras, de espaldas no:
			# se camina de reversa mirando al frente.
			var ang := atan2(horiz.x, horiz.y)   # 0 adelante, + derecha
			var nombre := ""
			var paso := 1.0
			if absf(ang) > deg_to_rad(110.0) and not agachado:
				nombre = "Caminar_Atras"
				paso = PASO_ATRAS
				giro_quiero = -(ang - PI * signf(ang))
			else:
				giro_quiero = -ang
				if agachado:
					nombre = "Agachado_Caminar"
					paso = PASO_AGACHADO
				elif rapidez < HASTA_CAMINAR:
					nombre = "Caminar"
					paso = _paso_caminar()
				elif rapidez < HASTA_CORRER:
					nombre = "Correr"
					paso = PASO_CORRER
				else:
					nombre = "Sprint"
					paso = PASO_SPRINT
			_pon(nombre)
			animador.speed_scale = clampf(rapidez / paso, 0.6, 2.2 if nombre == "Caminar" else 1.6)
	elif not en_suelo:
		animador.speed_scale = 1.0

	_giro = lerp_angle(_giro, giro_quiero, 1.0 - exp(-GIRO * delta))
	if modelo:
		modelo.rotation.y = PI + _giro


# En el agua. `v` en ejes del cuerpo, como en mueve(); `cabeceo` (rad, +
# arriba) inclina el cuerpo al nadar buceando, hacia donde se mira (a flote
# se pasa 0).
func nada(v: Vector3, cabeceo: float = 0.0, delta: float = 0.016) -> void:
	if animador == null or _fija != "" or modelo == null:
		return
	_en_agua = true
	_en_aire = false
	_accion = ""
	var horiz := Vector2(v.x, -v.z)
	var rapidez := horiz.length()
	var giro_quiero := _giro
	var alza := 0.0
	var inclina := 0.0
	if rapidez < QUIETO:
		_pon("Flotar")
		animador.speed_scale = 1.0
	else:
		_pon("Nadar")
		animador.speed_scale = clampf(rapidez / PASO_NADO, 0.7, 1.5)
		giro_quiero = -atan2(horiz.x, horiz.y)
		alza = ALZA_BRAZA
		inclina = -cabeceo
	var k := 1.0 - exp(-RITMO_AGUA * delta)
	_giro = lerp_angle(_giro, giro_quiero, 1.0 - exp(-GIRO * 0.5 * delta))
	modelo.rotation.y = PI + _giro
	modelo.position.y = lerpf(modelo.position.y, alza, k)
	modelo.rotation.x = lerp_angle(modelo.rotation.x, inclina, k)


# Lo mismo sin saber si pisa suelo: el avatar de otro jugador solo tiene
# posiciones. No basta con mirar la vertical de cada momento: en lo alto
# del salto vale casi cero y pareceria que ha aterrizado. Asi que es un
# ciclo: despega (sube o cae un rato), en el aire, y aterriza cuando,
# habiendo empezado a bajar, deja de bajar. Un escalon que la capsula
# sube de golpe despega pero luego no baja: se da por aterrizado cuando
# lleva un momento sin moverse en vertical.
func mueve_estimado(v: Vector3, delta: float) -> void:
	if not _aire_est:
		_t_sube = _t_sube + delta if v.y > 1.6 else 0.0
		_t_cae = _t_cae + delta if v.y < -2.5 else 0.0
		if _t_sube > 0.06 or _t_cae > 0.15:
			_aire_est = true
			_bajando = v.y < 0.0
			_t_plano = 0.0
	else:
		if v.y < -1.0:
			_bajando = true
		_t_plano = _t_plano + delta if absf(v.y) < 0.5 else 0.0
		if (_bajando and v.y > -0.5) or _t_plano > 0.2:
			_aire_est = false
			_t_sube = 0.0
			_t_cae = 0.0
	mueve(v, not _aire_est, false, delta)


# Una animacion de un solo uso (Saludar, Interactuar...). Tapa la
# locomocion hasta que termina. Disparar con el arma en la mano es solo el
# golpe del tronco (retroceso()): las piernas siguen a lo suyo.
func accion(nombre: String) -> void:
	if nombre.begins_with("Disparar_") and arma_de_fuego() != "":
		retroceso()
		return
	if animador and animador.has_animation(nombre):
		_accion = nombre
		animador.speed_scale = 1.0
		animador.play(nombre, MEZCLA)


# Para el probador: deja una animacion puesta sin depender del
# movimiento. "" devuelve el control a mueve(). Con `repite` falso, una de
# un solo uso se queda en su ultimo fotograma al acabar ("Morir").
func fija(nombre: String, repite := true) -> void:
	_fija = nombre
	_fija_repite = repite
	_accion = ""
	if animador and nombre != "" and animador.has_animation(nombre):
		animador.speed_scale = 1.0
		animador.play(nombre, MEZCLA)


func _pon(nombre: String) -> void:
	if animador.current_animation != nombre and animador.has_animation(nombre):
		animador.play(nombre, MEZCLA)


func _al_terminar(nombre: String) -> void:
	if nombre == _accion:
		_accion = ""
	# En el probador las de un solo uso se repiten, para poder verlas.
	if _fija != "" and nombre == _fija and _fija_repite:
		animador.play(nombre, MEZCLA)


# ------------------------------------------------------------
#  El arma en la mano (ver ARMAS_FUEGO arriba)
# ------------------------------------------------------------

# "Pistola" o "Rifle" si lleva una en la mano; "" si no (o la espada).
func arma_de_fuego() -> String:
	if equipo == null or not is_instance_valid(equipo):
		return ""
	var a := str(equipo.arma_actual)
	return a if a in ARMAS_FUEGO else ""


# Si el tronco debe empuñarla ahora: no nadando ni en una pose fija (morir).
func empuna() -> bool:
	return arma_de_fuego() != "" and not _en_agua and _fija == ""


# El golpe de un disparo.
func retroceso() -> void:
	_t_retroceso = 0.0


# La malla del arma que lleva en la mano, o null.
func nodo_arma() -> Node3D:
	var a := arma_de_fuego()
	if a == "" or modelo == null:
		return null
	return modelo.find_child("%s_Arma_%s" % [cuerpo, a], true, false) as Node3D


# La boca del cañon del arma de la mano, en global; null si no lleva.
func boca_global():
	var n := nodo_arma()
	if n == null:
		return null
	return n.global_transform * BOCA[arma_de_fuego()]


# ------------------------------------------------------------
#  El modificador: corre despues de la animacion, cada fotograma.
# ------------------------------------------------------------
class PoseArma extends SkeletonModifier3D:
	var av
	var peso := 0.0
	var _arma := ""
	var _h := {}
	var _tronco := {}       # hueso -> true: Spine y lo que cuelga de el (sin la capa)
	var _pistas := {}       # animacion -> [[hueso, pista], ...] del tronco

	func _hueso(nombre: String) -> int:
		if not _h.has(nombre):
			_h[nombre] = get_skeleton().find_bone(nombre)
		return _h[nombre]

	func _es_tronco(esq: Skeleton3D, b: int) -> bool:
		if _tronco.is_empty():
			var spine := _hueso("Spine")
			for i in esq.get_bone_count():
				var p := i
				while p >= 0 and not esq.get_bone_name(p).begins_with("Capa"):
					if p == spine:
						_tronco[i] = true
						break
					p = esq.get_bone_parent(p)
		return _tronco.has(b)

	func _pistas_de(esq: Skeleton3D, nombre: String) -> Array:
		if not _pistas.has(nombre):
			var lista := []
			var anim: Animation = av.animador.get_animation(nombre) if av.animador.has_animation(nombre) else null
			if anim:
				for t in anim.get_track_count():
					if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
						continue
					var b := esq.find_bone(anim.track_get_path(t).get_concatenated_subnames())
					if b >= 0 and _es_tronco(esq, b):
						lista.append([b, t])
			_pistas[nombre] = lista
		return _pistas[nombre]

	func _process_modification_with_delta(delta: float) -> void:
		var esq := get_skeleton()
		if esq == null or av == null or av.animador == null:
			return
		av._t_retroceso += delta
		var arma: String = av.arma_de_fuego()
		if arma != "":
			_arma = arma
		peso = move_toward(peso, 1.0 if av.empuna() else 0.0, delta * RITMO_ARMA)
		if peso <= 0.001 or _arma == "" or not av.is_visible_in_tree():
			return
		var w := peso * peso * (3.0 - 2.0 * peso)

		# 1. El tronco en la pose de apuntar (con su respiracion).
		var nombre := "Apuntar_" + _arma
		if not av.animador.has_animation(nombre):
			return
		var anim: Animation = av.animador.get_animation(nombre)
		var t := fmod(Time.get_ticks_msec() / 1000.0, anim.length)
		for par in _pistas_de(esq, nombre):
			var q: Quaternion = anim.rotation_track_interpolate(par[1], t)
			esq.set_bone_pose_rotation(par[0], esq.get_bone_pose_rotation(par[0]).slerp(q, w))

		# 2. La columna, para que el cañon mire a la mira. Dos pasadas: al
		# girar el tronco la boca se mueve, y la segunda afina.
		var nodo: Node3D = av.nodo_arma()
		var socket := _hueso("Socket_ManoDer")
		if nodo and socket >= 0:
			var a_esq := esq.global_transform.affine_inverse()
			var w_arma := nodo.transform
			var frente: Vector3 = (a_esq.basis * -av.global_basis.z).normalized()
			var punto = null
			if av.mira is Vector3:
				punto = a_esq * (av.mira as Vector3)
			var columna := [_hueso("Spine"), _hueso("Chest"), _hueso("UpperChest")]
			for pasada in 2:
				var g := esq.get_bone_global_pose(socket) * w_arma
				var boca: Vector3 = g * BOCA.get(_arma, Vector3.ZERO)
				var dir := (g.basis * Vector3.FORWARD).normalized()
				var quiero: Vector3 = frente
				if punto != null and (punto - boca).length() > 0.5:
					quiero = (punto - boca).normalized()
				var giro := Quaternion(dir, quiero)
				var ang := giro.get_angle()
				if ang > TORSION_MAX:
					giro = Quaternion.IDENTITY.slerp(giro, TORSION_MAX / ang)
				if pasada == 0:
					giro = Quaternion.IDENTITY.slerp(giro, w)
				elif w < 0.999:
					break
				var parte := Quaternion.IDENTITY.slerp(giro, 1.0 / columna.size())
				for h in columna:
					if h < 0:
						continue
					var gp := esq.get_bone_global_pose(h)
					gp.basis = Basis(parte) * gp.basis
					esq.set_bone_global_pose(h, gp)

		# 3. El retroceso: lo que Disparar_<Arma> se aparta de su primer
		# fotograma (la misma pose de apuntar), sumado encima.
		var nombre_tiro := "Disparar_" + _arma
		if av._t_retroceso < 1.0 and av.animador.has_animation(nombre_tiro):
			var tiro: Animation = av.animador.get_animation(nombre_tiro)
			if av._t_retroceso < tiro.length:
				for par in _pistas_de(esq, nombre_tiro):
					var q0: Quaternion = tiro.rotation_track_interpolate(par[1], 0.0)
					var qt: Quaternion = tiro.rotation_track_interpolate(par[1], av._t_retroceso)
					var d := q0.inverse() * qt
					if d.get_angle() > 0.001:
						esq.set_bone_pose_rotation(par[0], esq.get_bone_pose_rotation(par[0]) * Quaternion.IDENTITY.slerp(d, w))
