extends Node3D
# ============================================================
#  EL JINETE DEL SPEEDER
#
#  El personaje (AvatarPersonaje) montado a horcajadas en el speeder, con
#  las manos en los puños del manillar y los pies en los estribos.
#
#  No reinventa la pose: usa el mismo modificador de cinematica inversa del
#  piloto sentado (PilotoSentado.ManosMandos), que lee del "piloto" solo
#  medidas y un par de funciones, sin tipo. Este nodo le da las del speeder:
#  donde estan los puños (palanca()), los tobillos en los estribos, y los
#  polos de codos y rodillas hacia fuera, que en una moto se abren.
#
#  MARCO: hijo del .glb del speeder, en sus coordenadas: morro a -Z,
#  arriba +Y, derecha +X; el origen en el suelo bajo el asiento. Medidas
#  en naves/speeder/generar_speeder.py (Blender: y adelante = -z aqui).
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const PILOTO_SENTADO := preload("res://scripts/PilotoSentado.gd")

# La articulacion de la cadera: el cojin acaba en y ~1,02 (Blender z) a
# 0,4 por detras del origen; la articulacion, 13 cm por encima.
const CADERA := Vector3(0.0, 1.15, 0.38)
# Echado hacia delante, agarrado al manillar (negativo = hacia el morro).
const RECLINA := -16.0
const ESCALA := 1.0

# --- Lo que lee PilotoSentado.ManosMandos (mismos nombres) ---
const ENDEREZA_CABEZA := 2.0
# Muñeca, dedos y canto del indice en el marco del puño (ver palanca()).
const MUNECA := Vector3(0.05, 0.11, 0.06)
const DEDOS_DIR := Vector3(-0.35, -0.05, -1.0)
const CANTO := Vector3(0.0, 1.0, -0.2)
const POLO_CODO := Vector3(0.7, -1.0, 0.4)
const POLO_RODILLA := Vector3(0.7, 0.35, -1.0)
# Tobillo derecho sobre el estribo (el izquierdo, en espejo).
const TOBILLO := Vector3(0.43, 0.52, -0.22)
const TOBILLO_TOPE_Z := -10.0
const CIERRE := [62.0, 72.0, 40.0]
const CIERRE_PULGAR := [12.0, 30.0, 25.0]
const CIERRE_SEÑALA := [6.0, 8.0, 4.0]
const CIERRE_PULGAR_SEÑALA := [14.0, 40.0, 35.0]
const RESPIRA_GRADOS := 1.6
const RESPIRA_PERIODO := 3.6
const CUELLO_GUINADA := 1.3
const CUELLO_CABECEO := 0.8
const PULSA_HUNDE := 0.012
const LARGO_MANO := 0.17
const PULSA_ARCO := 0.07
const PULSA_INCLINA := 16.0
const ALCANCE := 0.62
const ATRAS_MIRANDO_ABAJO := 0.2
const INCLINA_MAX := 32.0
const OJO_CAMARA := Vector3.ZERO
const HUECOS_CABEZA := ["Cabeza", "Cara", "Pelo", "Cejas", "Vello_Facial"]

# Puños del manillar (centro del puño, marco del speeder) y cuanto gira el
# manillar con la direccion (rad por unidad de giro).
const PUNO := Vector3(0.39, 1.35, -0.265)
const MANILLAR_GIRO := 0.22
const MANILLAR_EJE := Vector3(0.0, 1.30, -0.42)

var avatar: Node3D = null
var primera_persona := false
var ojos := Vector3.INF
var ojo := Vector3.INF
var mirada := Vector3.ZERO
var ajuste := Vector3.ZERO
var boton := Vector3.ZERO
var boton_normal := Vector3.UP
var _cabeza_suave := Vector2.ZERO
## Giro del manillar (-1..1, + a la izquierda) que sigue la direccion.
var giro := 0.0

var _mod: SkeletonModifier3D = null
var _esq: Skeleton3D = null
var _cara: Node = null
var _cara_de: Node = null


func monta(modelo: Node3D) -> void:
	name = "Jinete"
	modelo.add_child(self)
	avatar = AVATAR.new()
	avatar.name = "Cuerpo"
	add_child(avatar)
	avatar.fija("Sentarse")
	var b := Basis(Vector3.RIGHT, deg_to_rad(RECLINA)).scaled(Vector3.ONE * ESCALA)
	avatar.transform = Transform3D(b, CADERA - b * PILOTO_SENTADO.CADERA_TOMA)
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		if str(red.look) != "":
			avatar.viste_look(str(red.look))
		elif str(red.atuendo) != "":
			avatar.viste(str(red.atuendo))


# La ropa de otro jugador (la propia la pone monta(), del probador).
func viste(atuendo: String, look: String = "") -> void:
	if avatar == null:
		return
	if look != "":
		if avatar.look != look:
			avatar.viste_look(look)
	elif atuendo != "" and avatar.atuendo != atuendo:
		avatar.viste(atuendo)


# --- Funciones que pide el modificador ---
func peso_pulsar() -> float:
	return 0.0


# En el speeder no hay palanca de salto. (El modificador apunta tambien
# donde quedo la muñeca izquierda; aqui no se usa.)
var muneca_izq := Vector3.INF


func peso_palanca() -> float:
	return 0.0


func hundido() -> float:
	return 0.0


func alza_pies() -> float:
	return 0.0


func desplazamiento() -> Vector3:
	return Vector3.ZERO


# El puño como si fuera la palanca de la cabina: su +Y (el palo) va a lo
# largo del puño HACIA DENTRO, asi la muñeca (MUNECA.y) cae sobre el puño y
# el canto del indice mira al centro, como se agarra un manillar. El
# manillar gira entero con la direccion alrededor de su columna.
func palanca(derecha: bool) -> Transform3D:
	var s := 1.0 if derecha else -1.0
	var y := Vector3(-s, 0.0, 0.0)
	var z := Vector3(0.0, 0.0, 1.0)
	var x := y.cross(z)
	var exterior := Vector3(PUNO.x * s + s * 0.08, PUNO.y, PUNO.z)
	var gira := Transform3D(Basis(Vector3.UP, giro * MANILLAR_GIRO), Vector3.ZERO)
	var eje := Transform3D(Basis.IDENTITY, MANILLAR_EJE)
	return eje * gira * eje.affine_inverse() * Transform3D(Basis(x, y, z), exterior)


func _process(delta: float) -> void:
	if avatar == null:
		return
	_cabeza_suave = _cabeza_suave.lerp(Vector2.ZERO, 1.0 - exp(-6.0 * delta))
	var esq: Skeleton3D = null
	if avatar.modelo:
		esq = avatar.modelo.find_child("Skeleton3D", true, false) as Skeleton3D
	if esq != _esq:
		_esq = esq
		if _esq:
			_mod = PILOTO_SENTADO.ManosMandos.new()
			_mod.name = "ManosManillar"
			_mod.piloto = self
			_esq.add_child(_mod)
	_cabeza()


# En primera persona la cabeza solo da sombra (la camara esta dentro).
func _cabeza() -> void:
	var modo := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if primera_persona \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var mallas: Array = []
	if avatar.modelo:
		if _cara_de != avatar.modelo:
			_cara_de = avatar.modelo
			_cara = avatar.modelo.find_child("Cuerpo_%s_Cabeza" % avatar.cuerpo, true, false)
		if _cara:
			mallas.append(_cara)
	if avatar.equipo:
		for hueco in HUECOS_CABEZA:
			if avatar.equipo.equipado.has(hueco):
				mallas.append(avatar.equipo.equipado[hueco]["malla"])
	for m in mallas:
		if is_instance_valid(m) and m is GeometryInstance3D and m.cast_shadow != modo:
			m.cast_shadow = modo
