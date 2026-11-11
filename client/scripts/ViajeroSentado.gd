extends Node3D

# ============================================================
#  UN VIAJERO SENTADO EN SU PLAZA (fase 2 de los viajeros)
#
#  El personaje (AvatarPersonaje) en la toma "Sentarse" congelada, como el
#  piloto (PilotoSentado), pero en un asiento de pasaje y vivo a su manera:
#
#    - ASPECTO fijo, sacado de su semilla (`aspecto`, "<contrato>:<n>"):
#      cuerpo, ropa civil segun su tipo (el apurado de oficina, el turista
#      de explorador...) y estatura. El mismo viajero se ve siempre igual,
#      en tu cliente y en el de quien viaje contigo.
#    - INERCIA: el tronco y la cabeza se van al lado contrario de la
#      aceleracion de la nave (las G que manda el IFCS), con un muelle: al
#      frenar se van adelante, al virar se ladean, y un golpe (aterrizaje
#      duro, curvatura) los sacude.
#    - LAS MANOS segun como lo lleve: en los reposabrazos (agarrandose mas
#      cuanto peor), en el regazo, en la cara si lo esta pasando mal, el
#      reloj del apurado, el aplauso al posar bien.
#    - LA CABEZA: el turista mira alrededor, el que se queja mira a la
#      cabina, el que lo pasa mal la agacha.
#
#  MARCO: el origen de este nodo es la articulacion de la cadera en la
#  plaza (DecoNave.plazasDe del servidor), con el frente a -Z como el
#  asiento. `alto` es lo que hay de la cadera al suelo. Lo monta y lo mueve
#  ViajerosCabina.gd, que tambien le pasa las G y los eventos.
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const POSE := preload("res://scripts/PoseSentada.gd")

# El respaldo de los asientos de pasaje va echado unos 15 grados; el actor,
# algo vencido hacia delante.
const RECLINA := 13.0
const ENDEREZA_CABEZA := 6.0
const RESPIRA_GRADOS := 1.4
# Ropa civil por tipo (sin cascos ni armaduras), elegida sentada con
# tests/viajeros_ropa_fotos.gd: los abrigos con faldon caen entre las
# piernas como un bulto. Se cae a la siguiente si no existe en ese cuerpo.
const ROPA := {
	"apurado": ["Agente_Imperial", "Noble", "Jugador_Sabacc", "Heraldo_Real", "Comandante_Republica", "Dama_Aristocrata"],
	"miedoso": ["Tecnico", "Medico_Campana", "Camarero_Cantina", "Sabio_Consular", "Musico_Cantina", "Colono"],
	"turista": ["Explorador", "Explorador_Hielo", "Buscador_Reliquias", "Guardabosques", "Astronomo", "Capitan_Corsario"],
	"tolerante": ["Minero_Asteroides", "Carronero", "Contrabandista", "Ingeniero_Droides", "Bandido_Swoop", "Colono", "Cazador_Bestias"],
}
# Tonos de piel y de pelo (multiplican el color pintado del modelo).
const PIELES := [Color(1, 1, 1), Color(1.0, 0.93, 0.86), Color(0.86, 0.72, 0.6), Color(0.7, 0.55, 0.42),
	Color(0.52, 0.38, 0.28), Color(0.38, 0.27, 0.2), Color(1.0, 0.85, 0.78)]
const PELOS := [Color(1, 1, 1), Color(0.35, 0.3, 0.28), Color(0.15, 0.12, 0.1), Color(1.25, 1.05, 0.7),
	Color(1.15, 0.62, 0.42), Color(1.3, 1.3, 1.3), Color(0.6, 0.45, 0.35)]
# Huecos de ropa que no lleva un pasajero sentado (cascos, mascaras).
const SIN_HUECOS := ["Cabeza", "Cara"]
# El muelle de la inercia: rigidez (1/s) y amortiguacion, y cuanto se ladea
# por cada g (grados) hasta el tope.
const MUELLE_W := 7.0
const MUELLE_Z := 0.45
const GRADOS_POR_G := 16.0
const LADEA_MAX := 22.0
# Hacia atras casi no: esta el respaldo.
const ATRAS_MAX := 3.0
# Cierre de los dedos (grados por falange): suelto y agarrado.
const SUELTO := [14.0, 20.0, 10.0]
const SUELTO_PULGAR := [8.0, 14.0, 8.0]
const AGARRA := [55.0, 70.0, 40.0]
const AGARRA_PULGAR := [14.0, 32.0, 24.0]
const PLANO := [6.0, 8.0, 4.0]
# Donde van las muñecas en cada modo (marco de la plaza, mano derecha; la
# izquierda en espejo): [muñeca, dedos, canto].
const REGAZO := [Vector3(0.15, 0.10, -0.28), Vector3(-0.25, -0.45, -1.0), Vector3(-1.0, 0.1, 0.0)]
const CARA := [Vector3(0.09, 0.50, -0.20), Vector3(-0.35, 0.85, 0.15), Vector3(0.0, 0.2, -1.0)]
const APLAUSO := [Vector3(0.07, 0.30, -0.34), Vector3(-0.05, 0.45, -1.0), Vector3(0.0, 1.0, 0.0)]
# El apurado mira el reloj: la muñeca izquierda cruzada delante del pecho.
const RELOJ_IZQ := [Vector3(-0.02, 0.30, -0.30), Vector3(1.0, 0.15, -0.25), Vector3(0.0, 1.0, 0.0)]
const POLO_CODO := Vector3(0.35, -1.0, 0.35)
const POLO_RODILLA := Vector3(0.12, 0.5, -1.0)
# Los tobillos: delante del asiento y a 8 cm del suelo.
const TOBILLO := Vector3(0.13, 0.08, -0.42)

var avatar: Node3D
var aspecto := ""
var tipo := "tolerante"
var nombre := ""
# Lo que hay de la cadera al suelo (m).
var alto := 0.48
# Donde estan los reposabrazos de su plaza (marco de la plaza), o INF.
var mano_izq := Vector3.INF
var mano_der := Vector3.INF
# 0-100, del servidor.
var confort := 100.0
## La ventanilla a la que se asoma (fase 4): la direccion del lado del casco en el marco de la nave
## (Vector3.LEFT babor, RIGHT estribor), o ZERO. Se inclina hacia alli, mira y, el turista, hace la foto.
var ventana := Vector3.ZERO
const VENTANA_LADEA := 16.0
const VENTANA_ADELANTE := 9.0
const FOTO := [Vector3(0.07, 0.55, -0.36), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0)]
# Las G de la nave en el marco de la plaza (g, sin la gravedad).
var g := Vector3.ZERO
var escala := 1.0
## ANDAR (fase 3 de pasajeros): `modo` "sentado" (la pose de la plaza; el origen es la cadera) o
## "andando" (el avatar con su animacion de andar y los pies en el origen del nodo; lo mueve
## ViajerosCabina con anda()). Sentado, `levanta` lleva de la pose sentada (0) a la de pie (1)
## delante del asiento, con los pies donde los tiene sentado: mezcla hueso a hueso con la toma
## "Idle" y sube la cadera. Asi se sienta y se levanta sin animacion propia.
var modo := "sentado"
var levanta := 0.0
# La cadera de pie (m sobre el suelo, toma Idle) y hacia donde queda, delante de la plaza.
const CADERA_DE_PIE := 0.97
const DE_PIE_Z := -0.42
# (el ritmo de andar: AvatarPersonaje._paso_caminar, segun el pie que apoya)
var _idle := {}

var _mod: SkeletonModifier3D = null
var _esq: Skeleton3D = null
var _rng := RandomNumberGenerator.new()
# El muelle del tronco: angulos (x: de lado, z: adelante) y su velocidad.
var inclina := Vector2.ZERO
var _vel := Vector2.ZERO
# La cabeza: hacia donde quiere mirar (guiñada, cabeceo) y donde mira.
var _mira_quiere := Vector2.ZERO
var mira := Vector2.ZERO
var _mira_t := 0.0
# Gestos con su tiempo restante (s).
var _aplauso := 0.0
var _reloj := 0.0
var _queja := 0.0
var _reloj_t := 0.0
# Donde van las muñecas ahora (marco de la plaza), suavizadas.
var muneca := {1.0: Vector3.INF, -1.0: Vector3.INF}
var _ropa_lista := false
# Para el arbitro (tests/arbitro_pose_sentada.gd): con `medir`, donde han
# quedado los huesos al final de cada pasada, en el marco de la plaza.
# Fuera del modificador el esqueleto devuelve la pose sin modificar.
var medir := false
var medido := {}
const HUESOS_MEDIDOS := ["Hips", "Spine", "Chest", "UpperChest", "Head", "LeftUpperLeg", "RightUpperLeg",
	"LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot", "LeftToes", "RightToes", "LeftHand", "RightHand"]


func monta(p_aspecto: String, p_tipo: String, p_nombre: String) -> void:
	aspecto = p_aspecto
	tipo = p_tipo if ROPA.has(p_tipo) else "tolerante"
	nombre = p_nombre
	name = "Viajero_" + p_aspecto.replace(":", "_")
	_rng.seed = hash(aspecto)
	var cuerpo := "Femenino" if _rng.randf() < 0.5 else "Masculino"
	escala = _rng.randf_range(0.94, 1.04)
	avatar = AVATAR.new()
	avatar.name = "Cuerpo"
	add_child(avatar)
	avatar.fija("Sentarse")
	var lista: Array = ROPA[tipo].duplicate()
	var k := _rng.randi() % lista.size()
	for i in lista.size():
		if avatar.viste(AVATAR.con_cuerpo(str(lista[(k + i) % lista.size()]), cuerpo)):
			break
	_pon_reclinado()
	_reloj_t = _rng.randf_range(8.0, 20.0)
	_mira_t = _rng.randf_range(1.0, 4.0)


# Sentado: el actor echado RECLINA grados con la cadera de la toma en el origen; al levantarse
# (levanta) se endereza.
func _pon_reclinado() -> void:
	var b := Basis(Vector3.RIGHT, deg_to_rad(RECLINA) * (1.0 - levanta)).scaled(Vector3.ONE * escala)
	avatar.transform = Transform3D(b, -(b * POSE.CADERA_TOMA))


## "sentado" o "andando" (ver `modo`). Al andar, el nodo es el punto del suelo entre los pies.
func pon_modo(m: String) -> void:
	if m == modo or avatar == null:
		modo = m
		return
	modo = m
	if m == "andando":
		avatar.transform = Transform3D(Basis().scaled(Vector3.ONE * escala), Vector3.ZERO)
		avatar.fija("")
		if avatar.animador:
			avatar.animador.active = true
			# de pie ya, sin mezclar desde la toma sentada (la cadera subiria en el aire)
			if avatar.animador.has_animation("Idle"):
				avatar.animador.play("Idle", 0.0)
				avatar.animador.seek(0.3, true)
		if _mod:
			_mod.active = false
	else:
		avatar.fija("Sentarse")
		if avatar.animador:
			avatar.animador.active = true   # (congela lo vuelve a dejar quieto en su fotograma)
		_pon_reclinado()
		if _mod:
			_mod.active = true


## Andando: la velocidad en los ejes del nodo (m/s, -z adelante); ZERO, quieto de pie.
func anda(v: Vector3, delta: float) -> void:
	if modo == "andando" and avatar:
		avatar.mueve(v, true, false, delta)
		var r := Vector2(v.x, v.z).length()
		if avatar.animador and r > 0.1 and str(avatar.animador.current_animation) == "Caminar":
			avatar.animador.speed_scale = r / (avatar._paso_caminar() * escala)


## Las rotaciones de cada hueso en la toma "Idle" (la pose de pie con que se mezcla al levantarse).
func _lee_idle() -> void:
	if not _idle.is_empty() or avatar == null or avatar.animador == null or _esq == null:
		return
	var an: Animation = avatar.animador.get_animation("Idle") if avatar.animador.has_animation("Idle") else null
	if an == null:
		return
	for t in an.get_track_count():
		if an.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var b := _esq.find_bone(str(an.track_get_path(t)).get_slice(":", 1))
		if b >= 0:
			_idle[b] = an.rotation_track_interpolate(t, 0.3)


## Un golpe que sacude el tronco (aterrizaje duro, curvatura): `fuerza` en g.
func sacude(fuerza: float) -> void:
	_vel += Vector2(_rng.randf_range(-0.4, 0.4), 1.0) * deg_to_rad(GRADOS_POR_G) * fuerza * 9.0


func aplaude() -> void:
	_aplauso = _rng.randf_range(2.2, 3.2)


func se_queja() -> void:
	_queja = 3.0


## Que hacen las manos ahora: "aplauso", "cara", "reloj", "agarra" o "suelto".
func modo_manos() -> String:
	if _aplauso > 0.0:
		return "aplauso"
	if ventana != Vector3.ZERO and tipo == "turista":
		return "foto"
	if confort < 40.0:
		return "cara" if tipo == "miedoso" or confort < 25.0 else "agarra"
	if _reloj > 0.0:
		return "reloj"
	if confort < 70.0 or g.length() > 0.35:
		return "agarra"
	return "suelto"


func _process(delta: float) -> void:
	if avatar == null:
		return
	delta = minf(delta, 0.1)
	if not _ropa_lista and avatar.equipo != null:
		_ropa_lista = true
		_personaliza()
	var esq: Skeleton3D = avatar.modelo.find_child("Skeleton3D", true, false) as Skeleton3D if avatar.modelo else null
	if esq != _esq:
		_esq = esq
		_mod = null
		if _esq:
			_mod = PoseViajero.new()
			_mod.name = "PoseViajero"
			_mod.viajero = self
			_mod.active = modo != "andando"
			_esq.add_child(_mod)
	if modo == "andando":
		return
	_pon_reclinado()
	POSE.congela(avatar.animador)
	if _esq and _esq.get_bone_count() > 0:
		_esq.set_bone_pose_rotation(0, _esq.get_bone_pose_rotation(0))
	_muelle(delta)
	_gestos(delta)


# Lo que distingue a uno de otro con la misma ropa: sin casco ni mascara,
# su piel, su pelo y, ellos, con barba o sin ella. De su semilla.
func _personaliza() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(aspecto + "/cara")
	var eq = avatar.equipo
	for h in SIN_HUECOS:
		if eq.equipado.has(h):
			eq.desequipar(h)
	if eq.equipado.has("Vello_Facial") and r.randf() < 0.5:
		eq.desequipar("Vello_Facial")
	eq.tono_piel(PIELES[r.randi() % PIELES.size()])
	var pelo: Color = PELOS[r.randi() % PELOS.size()]
	if eq.equipado.has("Pelo"):
		var malla: MeshInstance3D = eq.equipado["Pelo"]["malla"]
		for i in malla.get_surface_override_material_count():
			var mat := malla.get_active_material(i) as StandardMaterial3D
			if mat:
				var copia := mat.duplicate() as StandardMaterial3D
				copia.albedo_color = pelo
				malla.set_surface_override_material(i, copia)


# La inercia: el tronco quiere ir al lado contrario de la aceleracion, con
# un muelle amortiguado (asi un frenazo lo lleva adelante y vuelve).
func _muelle(delta: float) -> void:
	var k := deg_to_rad(GRADOS_POR_G)
	# g.x: hacia la derecha de la plaza; g.z: hacia atras (+Z). Acelerar
	# hacia delante (g.z < 0) lo pega al respaldo; frenar lo echa adelante.
	var quiere := Vector2(-g.x * k, g.z * k)
	if confort < 40.0:
		quiere.y += deg_to_rad(8.0)   # encogido
	var vl := _ventana_local()
	if vl != Vector3.ZERO:
		quiere.x += vl.x * deg_to_rad(VENTANA_LADEA)
		quiere.y += deg_to_rad(VENTANA_ADELANTE)
	quiere.x = clampf(quiere.x, -deg_to_rad(LADEA_MAX), deg_to_rad(LADEA_MAX))
	quiere.y = clampf(quiere.y, -deg_to_rad(ATRAS_MAX), deg_to_rad(LADEA_MAX))
	var acel := (quiere - inclina) * MUELLE_W * MUELLE_W - _vel * 2.0 * MUELLE_Z * MUELLE_W
	_vel += acel * delta
	inclina += _vel * delta
	inclina.y = maxf(inclina.y, -deg_to_rad(ATRAS_MAX))


## La ventanilla en el marco de la plaza (solo de lado), o ZERO.
func _ventana_local() -> Vector3:
	if ventana == Vector3.ZERO:
		return Vector3.ZERO
	var l := transform.basis.inverse() * ventana
	l.y = 0.0
	return l.normalized() if l.length() > 0.01 else Vector3.ZERO


func _gestos(delta: float) -> void:
	_aplauso = maxf(0.0, _aplauso - delta)
	_queja = maxf(0.0, _queja - delta)
	_reloj = maxf(0.0, _reloj - delta)
	if tipo == "apurado":
		_reloj_t -= delta
		if _reloj_t <= 0.0:
			_reloj_t = _rng.randf_range(12.0, 25.0)
			_reloj = 2.5
	_mira_t -= delta
	if _mira_t <= 0.0:
		if tipo == "turista":
			_mira_t = _rng.randf_range(2.5, 5.0)
			_mira_quiere = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.15, 0.2))
		else:
			_mira_t = _rng.randf_range(4.0, 9.0)
			_mira_quiere = Vector2(_rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.1, 0.05))
	var quiere := _mira_quiere
	var vl := _ventana_local()
	if vl != Vector3.ZERO:
		# girar la cabeza hacia +x es girar a la derecha (angulo negativo alrededor de arriba)
		quiere = Vector2(-vl.x * 1.1, 0.05)
	elif _reloj > 0.0:
		quiere = Vector2(0.35, -0.6)
	elif confort < 40.0:
		quiere = Vector2(0.0, -0.55)
	elif _queja > 0.0:
		quiere = Vector2(0.0, 0.15)
	mira = mira.lerp(quiere, 1.0 - exp(-3.0 * delta))


# ------------------------------------------------------------
#  El modificador: despues de la toma, cada fotograma.
# ------------------------------------------------------------
class PoseViajero extends SkeletonModifier3D:
	var viajero
	var _h := {}

	func _hueso(n: String) -> int:
		if not _h.has(n):
			_h[n] = get_skeleton().find_bone(n)
		return _h[n]

	func _process_modification_with_delta(delta: float) -> void:
		var esq := get_skeleton()
		if esq == null or viajero == null:
			return
		# Del marco de la plaza al del esqueleto.
		var a: Transform3D = esq.global_transform.affine_inverse() * viajero.global_transform
		var x := (a.basis * Vector3.RIGHT).normalized()
		var adelante := (a.basis * Vector3.FORWARD).normalized()
		var arriba := (a.basis * Vector3.UP).normalized()
		# Respira.
		var t := Time.get_ticks_msec() / 1000.0 + float(hash(viajero.aspecto) % 1000)
		var resp := Basis(x, deg_to_rad(viajero.RESPIRA_GRADOS * 0.5 * sin(t * TAU / 4.0)))
		for n in ["Chest", "UpperChest"]:
			var h := _hueso(n)
			if h >= 0:
				var gp := esq.get_bone_global_pose(h)
				gp.basis = resp * gp.basis
				esq.set_bone_global_pose(h, gp)
		# La inercia: de lado alrededor del frente, adelante alrededor de la derecha.
		var inc: Vector2 = viajero.inclina
		var q := Quaternion(adelante, -inc.x) * Quaternion(x, -inc.y)
		POSE.reparte_columna(esq, q)
		# Cuello y cabeza: enderezados (respaldo y actor) y sin la inclinacion
		# del tronco; luego la mirada.
		var endereza := Quaternion(Basis(x, deg_to_rad(-(viajero.RECLINA + viajero.ENDEREZA_CABEZA))))
		var mitad := Quaternion.IDENTITY.slerp(endereza * q.inverse(), 0.5)
		var m: Vector2 = viajero.mira
		for par in [["Neck", 0.4], ["Head", 0.6]]:
			var h := _hueso(par[0])
			if h < 0:
				continue
			var gh := esq.get_bone_global_pose(h)
			var giro := Basis(arriba, m.x * par[1])
			var derecha := (giro * x).normalized()
			gh.basis = Basis(derecha, m.y * par[1]) * giro * Basis(mitad) * gh.basis
			esq.set_bone_global_pose(h, gh)
		# Las manos.
		var modo: String = viajero.modo_manos()
		var k := 1.0 - exp(-8.0 * delta)
		for lado in [1.0, -1.0]:
			var pre := "Right" if lado > 0.0 else "Left"
			var esp := Vector3(lado, 1.0, 1.0)
			var obj := _objetivo(modo, lado, esp, t)
			var antes: Vector3 = viajero.muneca[lado]
			var m_c: Vector3 = obj[0] if antes == Vector3.INF else antes.lerp(obj[0], k)
			viajero.muneca[lado] = m_c
			POSE.dos_huesos(esq, _hueso(pre + "UpperArm"), _hueso(pre + "LowerArm"), _hueso(pre + "Hand"),
				a * m_c, a.basis * (viajero.POLO_CODO * esp))
			POSE.agarra(esq, pre, a.basis * (obj[1] as Vector3), a.basis * (obj[2] as Vector3), obj[3], obj[3], obj[4])
			# Los pies en el suelo, delante del asiento.
			var pie := _hueso(pre + "Foot")
			if pie >= 0:
				var tob: Vector3 = viajero.TOBILLO * esp
				tob.y = -viajero.alto + viajero.TOBILLO.y
				var pa: Basis = esq.get_bone_global_pose(pie).basis
				POSE.dos_huesos(esq, _hueso(pre + "UpperLeg"), _hueso(pre + "LowerLeg"), pie,
					a * tob, a.basis * (viajero.POLO_RODILLA * esp))
				var gp := esq.get_bone_global_pose(pie)
				gp.basis = (Basis(x, deg_to_rad(-viajero.RECLINA)) * pa).orthonormalized().scaled(pa.get_scale())
				esq.set_bone_global_pose(pie, gp)
		# Levantandose o sentandose: hacia la pose de pie (Idle), con la cadera encima de los pies.
		var f: float = viajero.levanta
		if f > 0.001:
			viajero._lee_idle()
			for b in range(esq.get_bone_count()):
				if viajero._idle.has(b):
					esq.set_bone_pose_rotation(b, esq.get_bone_pose_rotation(b).slerp(viajero._idle[b], f))
			var hh := _hueso("Hips")
			if hh >= 0:
				# (en poses globales: la cadera cuelga de otro hueso)
				var d := Vector3(0.0, -viajero.alto + viajero.CADERA_DE_PIE * viajero.escala, viajero.DE_PIE_Z)
				var gp := esq.get_bone_global_pose(hh)
				gp.origin = gp.origin.lerp(a * d, f)
				esq.set_bone_global_pose(hh, gp)
		if viajero.medir:
			var inv := a.affine_inverse()
			for n in viajero.HUESOS_MEDIDOS:
				var h := _hueso(n)
				if h >= 0:
					viajero.medido[n] = inv * esq.get_bone_global_pose(h).origin

	# [muñeca, dedos, canto, cierre, cierre del pulgar] en el marco de la plaza.
	func _objetivo(modo: String, lado: float, esp: Vector3, t: float) -> Array:
		var apoyo: Vector3 = viajero.mano_der if lado > 0.0 else viajero.mano_izq
		var hay_apoyo := apoyo != Vector3.INF
		var canto_dentro := Vector3(-lado, 0.15, 0.0)
		match modo:
			"aplauso":
				# Las palmas se juntan y se separan, cuatro veces por segundo.
				var abre := 0.5 + 0.5 * sin(t * TAU * 3.6)
				var p: Vector3 = viajero.APLAUSO[0] * esp
				p.x = lado * (0.035 + 0.075 * abre)
				return [p, viajero.APLAUSO[1] * esp, Vector3(-lado, 0.0, 0.0), viajero.PLANO, viajero.PLANO]
			"cara":
				return [viajero.CARA[0] * esp, viajero.CARA[1] * esp, viajero.CARA[2], viajero.SUELTO, viajero.SUELTO_PULGAR]
			"foto":
				# Las dos manos delante de la cara, giradas hacia la ventanilla, como sujetando la camara.
				var vl: Vector3 = viajero._ventana_local()
				var p: Vector3 = viajero.FOTO[0] * esp + vl * 0.12
				return [p, viajero.FOTO[1], Vector3(-lado, 0.0, 0.0) + vl * 0.3, viajero.AGARRA, viajero.AGARRA_PULGAR]
			"reloj":
				if lado < 0.0:
					return [viajero.RELOJ_IZQ[0], viajero.RELOJ_IZQ[1], viajero.RELOJ_IZQ[2], viajero.SUELTO, viajero.SUELTO_PULGAR]
			"agarra":
				if hay_apoyo:
					return [apoyo + Vector3(0.0, 0.045, 0.02), Vector3(0.0, -0.35, -1.0), canto_dentro,
						viajero.AGARRA, viajero.AGARRA_PULGAR]
		if hay_apoyo and viajero.tipo != "turista":
			return [apoyo + Vector3(0.0, 0.045, 0.04), Vector3(0.0, -0.3, -1.0), canto_dentro, viajero.SUELTO, viajero.SUELTO_PULGAR]
		return [viajero.REGAZO[0] * esp, viajero.REGAZO[1] * esp, viajero.REGAZO[2] * esp, viajero.SUELTO, viajero.SUELTO_PULGAR]
