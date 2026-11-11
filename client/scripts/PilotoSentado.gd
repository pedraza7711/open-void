extends Node3D
# ============================================================
#  EL PILOTO SENTADO A LOS MANDOS
#
#  Hasta ahora, sentado en la cabina solo habia una camara: mirabas abajo
#  y no tenias cuerpo. Esto pone al personaje (AvatarPersonaje, con su
#  ropa) en el asiento de la Freelancer, con las dos manos en las palancas
#  laterales y los pies en el suelo, y las palancas se inclinan con los
#  mandos de verdad.
#
#  DE DONDE SALE LA POSE:
#    - Cuerpo y cadera: la toma "Sentarse" (captura de movimiento de CMU
#      143_18, ver naves/personaje/README), CONGELADA en un fotograma: el
#      bucle es un actor meciendose (la cabeza va 18 cm adelante y atras
#      cada 1,2 s) y en una cabina se veia como un tic. Lo de estar vivo lo
#      pone una respiracion lenta, por procedimiento. CMU no tiene a nadie
#      pilotando ni conduciendo, asi que la captura solo da el tronco.
#    - Brazos y piernas: cinematica inversa de dos huesos (brazo-antebrazo,
#      muslo-pierna) resuelta a mano en un SkeletonModifier3D, DESPUES de
#      la animacion: la muñeca va a la empuñadura y el tobillo al suelo.
#      Analitica y no iterativa: dos huesos tienen solucion cerrada.
#    - Manos: la orientacion de agarre (palma hacia dentro, pulgar arriba,
#      dedos rodeando el puño) y los dedos cerrados, por procedimiento.
#
#  EN PRIMERA PERSONA se esconde la cabeza, porque la camara esta dentro:
#  la malla de la cabeza del cuerpo y las prendas de los huecos de cabeza
#  (casco, cara, pelo, cejas, barba) pasan a SOLO SOMBRA. No vale encoger
#  el hueso Head: barbilla y mandibula van pesadas tambien al cuello, y la
#  piel se queda estirada con la cara pintada justo debajo del ojo. Al mirar abajo se ven el pecho, los brazos y las
#  piernas con la ropa que lleves. Desde fuera, o para los demas, se ve
#  entera.
#
#  MARCO: hijo del nodo del .glb de la Freelancer (FreelancerMesh), en sus
#  coordenadas: morro a -Z, arriba +Y, la derecha del piloto a +X. Es el
#  mismo marco que el del personaje (frente -Z), asi que no hay giros.
#  Medidas de la cabina en generar_freelancer_max.py (asiento, brazos y
#  Palanca_Der / Palanca_Izq, sueltas y con el origen en su pivote).
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const POSE := preload("res://scripts/PoseSentada.gd")

# Donde va la cadera (la articulacion, no el cojin): el cojin acaba en
# y 2,99 y la articulacion queda unos 9 cm por encima, mas 4 de cojin.
const CADERA := Vector3(0.0, 3.12, -13.70)
# La cadera de la toma, medida (tests/_mide_sentado.gd), en ejes del
# personaje y metros de modelo.
const CADERA_TOMA := POSE.CADERA_TOMA
# El respaldo va echado 12 grados; el actor de CMU, sobre un taburete,
# iba algo vencido hacia delante.
const RECLINA := 13.0
# La camara de cabina (ShipController.OJO_FREELANCER: y 3,9 en este marco)
# va 0,9 por encima del cojin; los ojos del actor sentado, a 0,77. Un
# piloto de 1,94 en vez de 1,80 deja la diferencia en 5 cm, que no se ve
# (la cabeza esta escondida) y no obliga a mover la camara de todos.
const ESCALA := 1.08
# El fotograma de "Sentarse" en que se congela (s): el mas cercano a la
# pose media del bucle (CADERA_TOMA se midio ahi).
const POSE_FIJA := POSE.POSE_FIJA
# Respiracion: el pecho sube y baja (grados de giro del pecho) a un ritmo
# de reposo, unas 14 por minuto.
const RESPIRA_GRADOS := 1.2
const RESPIRA_PERIODO := 4.3
const OJO_CAMARA := Vector3(0.0, 3.9, -13.75)
# Con todo lo anterior, los ojos del piloto quedaban 7,9 cm por debajo de
# la camara y 1,7 por delante (medido con la pose final). El asiento, y con
# el el piloto y las palancas, va ALZADO eso: a cero, la camara esta en sus
# ojos. La columna del asiento tapa el hueco de debajo.
const ALZA := Vector3(0.0, 0.079, 0.017)
# Hasta donde pueden adelantarse los tobillos con el asiento: la punta del
# pie no entra en el pedestal (empieza en z -14,34).
const TOBILLO_TOPE_Z := -14.17
# EL REPOSAPIES, sujeto al asiento. Con el asiento subido, los pies en el
# suelo dejaban la pierna estirada y el muslo atravesaba el cojin: ahora
# suben con el asiento y apoyan en el. A la altura de fabrica (ALZA) toca
# el suelo; por debajo queda enterrado y no se ve.
const SUELO_Y := 2.425
const REPOSAPIES := Vector3(0.5, 0.016, 0.26)
const REPOSAPIES_Z := -14.12
# Lo que mide el tubo telescopico bajo el asiento (de la base hacia abajo):
# a tope arriba (ShipController.ASIENTO_TOPES_FREELANCER) sigue dentro de
# la columna.
const TUBO_LARGO := 1.0
# Cuanto puede inclinarse el tronco para seguir a la cabeza (grados).
const INCLINA_MAX := 32.0

# La muñeca respecto a la palanca (ejes de la palanca, la derecha; la
# izquierda en espejo): por fuera y por detras del puño, a media altura.
# El puño acaba a 0,21 del pivote.
const MUNECA := Vector3(0.055, 0.12, 0.07)
# Hacia donde apuntan los dedos (de la muñeca a los nudillos) y el canto
# del indice, con la mano cerrada sobre el puño.
const DEDOS_DIR := Vector3(-0.15, -0.05, -1.0)
const CANTO := Vector3(0.0, 1.0, -0.25)
# Hacia donde se doblan codos y rodillas (ejes de la cabina, lado derecho).
const POLO_CODO := Vector3(0.2, -1.0, 0.6)
const POLO_RODILLA := Vector3(0.12, 0.5, -1.0)
# Los tobillos: delante del asiento sin meter la punta en el pedestal
# (empieza en z -14,34) y a su altura sobre el suelo (y 2,425).
const TOBILLO := Vector3(0.15, 2.52, -14.12)

# El cuello y la cabeza se enderezan lo que se recline el cuerpo (si no,
# mira al techo) y un poco mas: el actor iba con la barbilla alta.
const ENDEREZA_CABEZA := 6.0

# Lo que se inclinan las palancas a fondo (grados).
const PALANCA_MAX := 16.0
const PALANCA_GIRO := 10.0
# Lo rapido que la palanca sigue al mando (la mano tiene masa).
const PALANCA_RITMO := 14.0

# Dedos cerrados sobre el puño: grados por falange (proximal,
# intermedia, distal). El pulgar rodea menos.
const CIERRE := [62.0, 72.0, 40.0]
# Los huecos de ropa que van en la cabeza (personaje/godot/equipamiento.gd).
const HUECOS_CABEZA := ["Cabeza", "Cara", "Pelo", "Cejas", "Vello_Facial"]
const CIERRE_PULGAR := [12.0, 30.0, 25.0]

# PULSAR UN BOTON DE LA PLACA (la del pedestal, a la izquierda): la mano
# izquierda suelta la palanca de empuje, va al boton con un pequeño arco,
# lo pulsa con el indice estirado y vuelve. Tiempos en segundos.
const PULSA_IDA := 0.24
const PULSA_TOQUE := 0.12
const PULSA_VUELTA := 0.30
# De la muñeca a la punta del indice estirado (metros de cabina).
const LARGO_MANO := 0.17
# Lo que sube la mano a mitad de camino, para no arrastrarla por la tapa.
const PULSA_ARCO := 0.07
# Lo que se hunde el dedo al pulsar.
const PULSA_HUNDE := 0.012
# El tronco se ladea hacia el boton mientras la mano va (grados), SOLO lo
# que haga falta: nada hasta ALCANCE del hombro y todo a ALCANCE + 0,25
# (la fila de fuera de la placa queda a unos 0,85). En primera persona la
# camara no se ladea con el: de mas, el hombro entra en la vista.
const PULSA_INCLINA := 16.0
const ALCANCE := 0.62
# El indice estirado (casi), el pulgar recogido bajo la mano.
const CIERRE_SEÑALA := [6.0, 8.0, 4.0]
const CIERRE_PULGAR_SEÑALA := [14.0, 40.0, 35.0]

var avatar: Node3D
var palanca_der: Node3D
var palanca_izq: Node3D
# true: la camara esta en los ojos de este piloto (sin cabeza).
var primera_persona := false
# El de tu propia nave se ve siempre; los ajenos solo de cerca (son una
# veintena de mallas con esqueleto: a 200 m es un punto tras un cristal).
var es_local := false
# Donde esta la camara (en este marco) si va en los ojos del piloto, o INF.
# El tronco se inclina para dejar los hombros debajo: asi siguen al cuerpo
# el ajuste del asiento (flechas), acercarse con la rueda y la inercia de
# la cabeza al virar o acelerar (Cabeceo.gd).
var ojo := Vector3.INF
# Hacia donde mira la camara (unitario, en este marco). Al mirar abajo una
# persona adelanta la cabeza y los ojos le quedan delante del pecho; aqui
# la camara no se mueve, asi que es el tronco el que se echa atras (solo
# en primera persona): si no, debajo del ojo esta el cuello por dentro.
var mirada := Vector3.ZERO
# El ajuste del asiento con las flechas (CameraOrbit._asiento), en este
# marco. Mueve asiento, piloto y palancas con la camara: el ojo siempre
# queda en la cabeza del piloto, se ponga como se ponga.
var ajuste := Vector3.ZERO
# Hacia donde gira la cabeza (guiñada + a la izquierda, cabeceo + arriba;
# radianes, como la mirada de la cabina). Solo la de los pilotos AJENOS: el
# propio no tiene cabeza en primera persona. Llega a saltos (10 por
# segundo) y se sigue con suavidad.
var cabeza := Vector2.ZERO
var _cabeza_suave := Vector2.ZERO
const CABEZA_RITMO := 8.0
# Hasta donde gira el cuello; lo que pase de ahi lo giran los hombros.
const CUELLO_GUINADA := 1.3
const CUELLO_CABECEO := 0.8
var asiento: Node3D
# Donde estan los ojos del piloto (en este marco), con la pose ya puesta.
var ojos := Vector3.INF
# El boton al que va la mano (en este marco) y la normal de su tapa.
var boton := Vector3.ZERO
var boton_normal := Vector3.UP
# Se llama cuando el dedo llega al boton (para hundir la tecla).
var al_tocar := Callable()
var _t_pulsa := -1.0
var _boton_nodo: Node3D = null

# TIRAR DE LA PALANCA DE SALTO (CabinaFreelancer.asegura_palanca, en el
# pedestal): la mano izquierda suelta la de empuje, va a la empuñadura en T
# con la mano abierta, la cierra, TIRA hacia arriba y hacia si, aguanta un
# instante y vuelve. La palanca se queda arriba hasta baja_palanca(). La
# derecha no se mueve: es la que mantiene el morro en la estrella.
const PALANCA_IDA := 0.42
const PALANCA_TIRA := 0.55
const PALANCA_AGUANTA := 0.22
const PALANCA_VUELTA := 0.45
# Lo que tarda en volver a su sitio cuando se suelta (muelle).
const PALANCA_BAJA := 0.5
# La muñeca respecto a la empuñadura (ejes del brazo de la palanca: Y a lo
# largo del brazo, Z hacia el piloto con la palanca derecha, X a lo largo
# del puño): detras y algo por encima, con la mano centrada un poco a la
# izquierda. Los dedos van por encima del puño y lo rodean por delante.
const PALANCA_MUNECA := Vector3(-0.012, 0.035, 0.078)
const PALANCA_DEDOS := Vector3(0.0, -0.3, -1.0)
# El canto del indice de la mano izquierda, palma abajo: hacia la derecha.
const PALANCA_CANTO := Vector3(1.0, 0.0, 0.0)
# La mano abierta a medio camino (grados por falange).
const ABIERTA := [12.0, 10.0, 6.0]
const ABIERTA_PULGAR := [6.0, 8.0, 6.0]
# El tronco se echa adelante si la empuñadura queda lejos del hombro
# (como al pulsar, con algo mas de margen: la palanca esta en el pedestal).
const PALANCA_INCLINA := 30.0
const CABINA_FL := preload("res://scripts/CabinaFreelancer.gd")
var palanca_salto: Node3D = null
# Donde ha quedado la muñeca izquierda (este marco), ya con las manos
# puestas: la pose del esqueleto fuera del modificador es la de la toma.
var muneca_izq := Vector3.INF
# 0 en reposo, 1 arriba.
var palanca_t := 0.0
var _t_palanca := -1.0
var _al_subir := Callable()
var _baja_t := -1.0
var _baja_de := 0.0
var _auto_baja := 0.0


func _lee_boton() -> void:
	if is_instance_valid(_boton_nodo):
		boton = to_local(_boton_nodo.global_position)
		boton_normal = (global_transform.basis.inverse() * _boton_nodo.global_transform.basis.z).normalized()
const ATRAS_MIRANDO_ABAJO := 0.2
const LEJOS := 160.0

var _mod: SkeletonModifier3D = null
var _esq: Skeleton3D = null
var _palanca_base := {}
var _asiento_base := Transform3D.IDENTITY
var _cuerpo_base := Transform3D.IDENTITY
var _colocado := Vector3.INF
var _cara: Node = null
var _cara_de: Node = null
# Inclinacion actual de cada palanca: x cabeceo, y giro, z alabeo (rad).
var _incl_der := Vector3.ZERO
var _incl_izq := Vector3.ZERO
var _quiere_der := Vector3.ZERO
var _quiere_izq := Vector3.ZERO


# `modelo`: el nodo del .glb (FreelancerMesh). Busca alli las palancas.
func monta(modelo: Node3D) -> void:
	name = "PilotoSentado"
	modelo.add_child(self)
	palanca_der = modelo.find_child("Palanca_Der", true, false) as Node3D
	palanca_izq = modelo.find_child("Palanca_Izq", true, false) as Node3D
	for p in [palanca_der, palanca_izq]:
		if p:
			_palanca_base[p] = p.transform
	palanca_salto = CABINA_FL.asegura_palanca(modelo)
	pon_palanca(0.0)
	asiento = modelo.find_child("Asiento", true, false) as Node3D
	if asiento:
		_monta_reposapies()
		# Puede que ya lo haya movido otro piloto (no deberia, pero el meta
		# es la posicion de fabrica y la usa ShipController para la placa).
		_asiento_base = asiento.get_meta("base", asiento.transform)
		asiento.set_meta("base", _asiento_base)
	avatar = AVATAR.new()
	avatar.name = "Cuerpo"
	add_child(avatar)
	avatar.fija("Sentarse")
	var b := Basis(Vector3.RIGHT, deg_to_rad(RECLINA)).scaled(Vector3.ONE * ESCALA)
	_cuerpo_base = Transform3D(b, CADERA - b * CADERA_TOMA)
	_coloca()


var _reposapies: Node3D = null

func _monta_reposapies() -> void:
	var base: Transform3D = asiento.get_meta("base", asiento.transform)
	var raiz := Node3D.new()
	raiz.name = "Reposapies"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.09, 0.095, 0.1)
	mat.metallic = 0.6
	mat.roughness = 0.45
	# La placa (en el suelo con el asiento a su altura de fabrica) y el
	# brazo que la une a la base del asiento.
	var placa := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = REPOSAPIES
	placa.mesh = pm
	placa.material_override = mat
	placa.position = Vector3(0.0, SUELO_Y - ALZA.y + REPOSAPIES.y * 0.5, REPOSAPIES_Z)
	raiz.add_child(placa)
	var brazo := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var alto := (base.origin.y + 0.175) - (placa.position.y + REPOSAPIES.y * 0.5)
	bm.size = Vector3(0.08, alto, 0.06)
	brazo.mesh = bm
	brazo.material_override = mat
	brazo.position = Vector3(0.0, placa.position.y + REPOSAPIES.y * 0.5 + alto * 0.5, -14.06)
	raiz.add_child(brazo)
	# El tubo telescopico: baja del asiento por dentro de la columna (radio
	# 0,09, hasta 0,5 sobre el suelo). Con el asiento alto tapa el hueco que
	# queda encima de ella; abajo se esconde dentro y bajo el suelo.
	var tubo := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.07
	tm.bottom_radius = 0.07
	tm.height = TUBO_LARGO
	tm.radial_segments = 16
	tubo.mesh = tm
	tubo.material_override = mat
	tubo.position = Vector3(0.0, base.origin.y + 0.2 - TUBO_LARGO * 0.5, base.origin.z)
	raiz.add_child(tubo)
	# Colgado del asiento, en su marco de fabrica.
	raiz.transform = base.affine_inverse()
	asiento.add_child(raiz)
	_reposapies = raiz


# Lo que suben los pies sobre el suelo (el reposapies con el asiento alzado).
func alza_pies() -> float:
	return maxf(desplazamiento().y - ALZA.y, 0.0)


# Lo que se desplaza el conjunto asiento-piloto-palancas de su sitio en el
# modelo (en este marco).
func desplazamiento() -> Vector3:
	return ALZA + ajuste


func _coloca() -> void:
	var d := desplazamiento()
	if d == _colocado:
		return
	_colocado = d
	if asiento:
		asiento.transform = _asiento_base.translated(d)
	if _reposapies:
		_reposapies.visible = alza_pies() > 0.004
	avatar.transform = _cuerpo_base.translated(d)


func viste(atuendo: String, look: String = "") -> void:
	if avatar == null:
		return
	if look != "":
		avatar.viste_look(look)
	elif atuendo != "":
		avatar.viste(atuendo)


# Los mandos del IFCS (IFCS.mandos_vacios): la derecha es la palanca de
# vuelo (cabeceo, alabeo y, girandola, guiñada) y la izquierda la de
# empuje (adelante/atras, lateral y, girandola, vertical).
func mandos(m: Dictionary) -> void:
	var r := deg_to_rad(PALANCA_MAX)
	var g := deg_to_rad(PALANCA_GIRO)
	# Signos (FlightControls): cabeceo + es morro arriba (tirar hacia uno),
	# alabeo + baja el ala izquierda (palanca a la izquierda), adelante + es
	# empujar.
	_quiere_der = Vector3(float(m.get("cabeceo", 0.0)) * r, -float(m.get("guinada", 0.0)) * g,
		float(m.get("alabeo", 0.0)) * r)
	_quiere_izq = Vector3(-float(m.get("adelante", 0.0)) * r, float(m.get("vertical", 0.0)) * g,
		-float(m.get("lateral", 0.0)) * r)


func _process(delta: float) -> void:
	if avatar == null:
		return
	var ver := is_visible_in_tree()
	if ver and not es_local:
		var cam := get_viewport().get_camera_3d()
		ver = cam != null and cam.global_position.distance_squared_to(global_position) < LEJOS * LEJOS
	if avatar.visible != ver:
		avatar.visible = ver
		if _mod:
			_mod.active = ver
	if not ver:
		return
	# Al cambiar de ropa el personaje puede cambiar de cuerpo y de esqueleto.
	var esq: Skeleton3D = null
	if avatar.modelo:
		esq = avatar.modelo.find_child("Skeleton3D", true, false) as Skeleton3D
	if esq != _esq:
		_esq = esq
		if _esq:
			_mod = ManosMandos.new()
			_mod.name = "ManosMandos"
			_mod.piloto = self
			_esq.add_child(_mod)
		else:
			_mod = null
	_cabeza()
	_coloca()
	# La toma, quieta (ver la cabecera): se pone el fotograma y se apaga el
	# animador. Al cambiar de ropa puede venir un cuerpo nuevo con su
	# animador en marcha: se vuelve a congelar.
	var an: AnimationPlayer = avatar.animador
	# Se pone la toma A MANO: segun cuando llegue la ropa, el animador
	# puede estar todavia en "Idle" (de pie) o mezclando hacia "Sentarse".
	POSE.congela(an)
	# Sin animador nadie toca el esqueleto, y Godot solo corre los
	# modificadores cuando cambia algo: las manos (palancas) y el tronco
	# (camara) se quedaban congelados en un fotograma cualquiera. Se marca
	# como cambiado cada fotograma tocando la cadera con su propio valor.
	if _esq and _esq.get_bone_count() > 0:
		_esq.set_bone_pose_rotation(0, _esq.get_bone_pose_rotation(0))
	_cabeza_suave = _cabeza_suave.lerp(cabeza, 1.0 - exp(-CABEZA_RITMO * delta))
	var k := 1.0 - exp(-PALANCA_RITMO * delta)
	_incl_der = _incl_der.lerp(_quiere_der, k)
	_incl_izq = _incl_izq.lerp(_quiere_izq, k)
	_inclina(palanca_der, _incl_der)
	_inclina(palanca_izq, _incl_izq)
	_anima_palanca(delta)
	if _t_pulsa >= 0.0:
		_lee_boton()
		var antes := _t_pulsa
		_t_pulsa += delta
		if antes < PULSA_IDA and _t_pulsa >= PULSA_IDA and al_tocar.is_valid():
			al_tocar.call()
		if _t_pulsa > PULSA_IDA + PULSA_TOQUE + PULSA_VUELTA:
			_t_pulsa = -1.0


# El gesto de la palanca de salto, de principio a fin. `al_subir` se llama
# cuando la palanca llega arriba (ahi se pide el salto). Con `auto_baja` > 0
# vuelve sola a su sitio ese rato despues de subir (los pilotos ajenos: no
# se sabe si su salto entro).
func tira_palanca(al_subir: Callable = Callable(), auto_baja: float = 0.0) -> void:
	if _t_palanca >= 0.0:
		return
	# Si estaba pulsando un boton, lo deja: la palanca manda.
	_t_pulsa = -1.0
	_t_palanca = 0.0
	_baja_t = -1.0
	_al_subir = al_subir
	_auto_baja = auto_baja


func tirando_palanca() -> bool:
	return _t_palanca >= 0.0


## La palanca vuelve a su sitio (salto cancelado, rechazado o ya hecho).
func baja_palanca() -> void:
	if palanca_t <= 0.0 and _t_palanca < 0.0:
		return
	# Si la mano aun va hacia ella o tirando, la suelta y vuelve.
	var suelta := PALANCA_IDA + PALANCA_TIRA + PALANCA_AGUANTA
	if _t_palanca >= 0.0 and _t_palanca < suelta:
		var w := peso_palanca()
		_t_palanca = suelta + PALANCA_VUELTA * (1.0 - w)
		_al_subir = Callable()
		_auto_baja = 0.0
	_baja_t = 0.0
	_baja_de = palanca_t


## La palanca arriba o abajo, sin gesto (la nave nueva tras el cambio de sistema).
func pon_palanca(t: float) -> void:
	palanca_t = clampf(t, 0.0, 1.0)
	_baja_t = -1.0
	CABINA_FL.pon_palanca(palanca_salto, palanca_t)


func _anima_palanca(delta: float) -> void:
	if _t_palanca >= 0.0:
		var antes := _t_palanca
		_t_palanca += delta
		var arriba := PALANCA_IDA + PALANCA_TIRA
		if _t_palanca >= PALANCA_IDA and _baja_t < 0.0:
			# Cuesta arrancarla y al final sube de golpe hasta el tope.
			var k := clampf((_t_palanca - PALANCA_IDA) / PALANCA_TIRA, 0.0, 1.0)
			palanca_t = maxf(palanca_t, k * k * (3.0 - 2.0 * k) * 0.35 + pow(k, 2.4) * 0.65)
		if antes < arriba and _t_palanca >= arriba and _baja_t < 0.0:
			palanca_t = 1.0
			if _al_subir.is_valid():
				_al_subir.call()
			_al_subir = Callable()
		if _auto_baja > 0.0 and antes < arriba + _auto_baja and _t_palanca >= arriba + _auto_baja:
			_auto_baja = 0.0
			baja_palanca()
		if _t_palanca > PALANCA_IDA + PALANCA_TIRA + PALANCA_AGUANTA + PALANCA_VUELTA and _auto_baja <= 0.0:
			_t_palanca = -1.0
	if _baja_t >= 0.0:
		_baja_t += delta
		var k := clampf(_baja_t / PALANCA_BAJA, 0.0, 1.0)
		# Muelle: cae y rebota un poco en el tope de abajo.
		palanca_t = maxf(0.0, _baja_de * (1.0 - k) * (1.0 - k) + 0.06 * _baja_de * sin(k * PI * 2.0) * (1.0 - k))
		if k >= 1.0:
			palanca_t = 0.0
			_baja_t = -1.0
	CABINA_FL.pon_palanca(palanca_salto, palanca_t)


# 0 con la mano en la de empuje, 1 en la palanca de salto.
func peso_palanca() -> float:
	if _t_palanca < 0.0:
		return 0.0
	var vuelta := PALANCA_IDA + PALANCA_TIRA + PALANCA_AGUANTA
	if _t_palanca < PALANCA_IDA:
		return smoothstep(0.0, 1.0, _t_palanca / PALANCA_IDA)
	if _t_palanca < vuelta:
		return 1.0
	return 1.0 - smoothstep(0.0, 1.0, (_t_palanca - vuelta) / PALANCA_VUELTA)


# La empuñadura de la palanca de salto en este marco (para la mano): en su
# centro, con los ejes del brazo.
func agarre_palanca() -> Transform3D:
	if palanca_salto == null:
		return Transform3D(Basis.IDENTITY, CABINA_FL.PALANCA_PIVOTE + Vector3(0, CABINA_FL.PALANCA_LARGO, 0))
	var b := palanca_salto.get_node_or_null("Brazo") as Node3D
	var n: Node3D = b if b else palanca_salto
	return global_transform.affine_inverse() * n.global_transform \
		* Transform3D(Basis.IDENTITY, Vector3(0, CABINA_FL.PALANCA_LARGO, 0))


# La mano izquierda va a pulsar un boton (su nodo: la tapa mira a su +Z).
# Se sigue al NODO y no a donde estaba: la placa va en el asiento, y el
# asiento puede moverse mientras la mano va (en los pilotos ajenos el
# asiento nuevo llega en el mismo estado que el boton). Si ya iba o volvia
# de otro, sigue desde donde esta.
func pulsa(nodo: Node3D, tocar: Callable = Callable()) -> void:
	# Con la mano en la palanca de salto no hay gesto: la accion del boton
	# ya se ha hecho (es inmediata); solo se hunde la tecla.
	if _t_palanca >= 0.0:
		if tocar.is_valid():
			tocar.call()
		return
	var w := peso_pulsar()
	_boton_nodo = nodo
	_lee_boton()
	al_tocar = tocar
	_t_pulsa = PULSA_IDA * w if _t_pulsa < PULSA_IDA or _t_pulsa > PULSA_IDA + PULSA_TOQUE else _t_pulsa


func pulsando() -> bool:
	return _t_pulsa >= 0.0


# 0 con la mano en la palanca, 1 con el dedo en el boton.
func peso_pulsar() -> float:
	if _t_pulsa < 0.0:
		return 0.0
	if _t_pulsa < PULSA_IDA:
		return smoothstep(0.0, 1.0, _t_pulsa / PULSA_IDA)
	if _t_pulsa < PULSA_IDA + PULSA_TOQUE:
		return 1.0
	return 1.0 - smoothstep(0.0, 1.0, (_t_pulsa - PULSA_IDA - PULSA_TOQUE) / PULSA_VUELTA)


# Cuanto esta hundido el dedo (0..1), solo durante el toque.
func hundido() -> float:
	if _t_pulsa < PULSA_IDA or _t_pulsa > PULSA_IDA + PULSA_TOQUE:
		return 0.0
	return sin(PI * (_t_pulsa - PULSA_IDA) / PULSA_TOQUE)


# Cada fotograma (son media docena de mallas): la ropa puede cambiar en
# cualquier momento y cada prenda nueva trae su malla.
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


func _inclina(p: Node3D, a: Vector3) -> void:
	if p == null:
		return
	p.transform = _palanca_base[p].translated(desplazamiento()) * Transform3D(Basis.from_euler(Vector3(a.x, a.y, a.z), EULER_ORDER_YXZ),
		Vector3.ZERO)


# Transformada de la palanca en el marco de este nodo (para las manos).
func palanca(derecha: bool) -> Transform3D:
	var p := palanca_der if derecha else palanca_izq
	if p == null:
		var x := 0.38 if derecha else -0.38
		return Transform3D(Basis.IDENTITY, Vector3(x, 3.2, -14.05) + desplazamiento())
	return global_transform.affine_inverse() * p.global_transform


# ------------------------------------------------------------
#  El modificador: corre despues de la animacion, cada fotograma.
# ------------------------------------------------------------
class ManosMandos extends SkeletonModifier3D:
	var piloto
	var _h := {}

	func _hueso(nombre: String) -> int:
		if not _h.has(nombre):
			_h[nombre] = get_skeleton().find_bone(nombre)
		return _h[nombre]

	func _process_modification_with_delta(_delta: float) -> void:
		var esq := get_skeleton()
		if esq == null or piloto == null:
			return
		# Del marco del piloto (cabina) al del esqueleto.
		var a: Transform3D = esq.global_transform.affine_inverse() * piloto.global_transform
		var cab := _hueso("Head")
		var x_cabina: Vector3 = (a.basis * Vector3.RIGHT).normalized()
		_respira(esq, x_cabina)
		var inclina := _inclina_tronco(esq, a)
		_inclina_al_boton(esq, a)
		_inclina_a_la_palanca(esq, a)
		# Cuello y cabeza: enderezados (el respaldo y el actor) y sin la
		# inclinacion del tronco, para que la cabeza siga mirando al frente.
		var endereza := Quaternion(Basis(x_cabina, deg_to_rad(-(piloto.RECLINA + piloto.ENDEREZA_CABEZA))))
		var media := endereza * inclina.inverse()
		var mitad := Quaternion.IDENTITY.slerp(media, 0.5)
		for h in [_hueso("Neck"), cab]:
			if h >= 0:
				var g := esq.get_bone_global_pose(h)
				g.basis = Basis(mitad) * g.basis
				esq.set_bone_global_pose(h, g)
		_gira_cabeza(esq, a, x_cabina)
		# Donde quedan los ojos, ANTES de encoger el cuello (que los lleva a
		# la nuca): la camara de cabina tiene que caer aqui.
		var oi := _hueso("LeftEye")
		var od := _hueso("RightEye")
		if oi >= 0 and od >= 0:
			piloto.ojos = a.affine_inverse() * ((esq.get_bone_global_pose(oi).origin
				+ esq.get_bone_global_pose(od).origin) * 0.5)
		# En primera persona, ademas de esconder las mallas de la cabeza, el
		# cuello se encoge: el cuello de la ropa se cierra sobre si mismo. Si
		# no, al mirar abajo se ve el agujero del cuello por dentro.
		if piloto.primera_persona and _hueso("Neck") >= 0:
			esq.set_bone_pose_scale(_hueso("Neck"), Vector3.ONE * 0.02)

		for lado in [1.0, -1.0]:
			var der: bool = lado > 0.0
			var pre := "Right" if der else "Left"
			var esp := Vector3(lado, 1.0, 1.0)
			var pal: Transform3D = piloto.palanca(der)
			# En el marco de la cabina: muñeca, hacia donde van los dedos y
			# el canto del indice. Agarrando la palanca...
			var m_c: Vector3 = pal * (piloto.MUNECA * esp)
			var dir_c: Vector3 = pal.basis * (piloto.DEDOS_DIR * esp)
			var canto_c: Vector3 = pal.basis * piloto.CANTO
			var dedos: Array = piloto.CIERRE
			var indice: Array = piloto.CIERRE
			var pulgar: Array = piloto.CIERRE_PULGAR
			# ...o, la izquierda, yendo a la palanca de salto...
			var wp: float = 0.0 if der else piloto.peso_palanca()
			if wp > 0.0:
				var ag: Transform3D = piloto.agarre_palanca()
				var m_p: Vector3 = ag * piloto.PALANCA_MUNECA
				var dir_p: Vector3 = (ag.basis * piloto.PALANCA_DEDOS).normalized()
				var canto_p: Vector3 = (ag.basis * piloto.PALANCA_CANTO).normalized()
				# Un arco por encima del muslo y de la tapa del pedestal.
				m_c = m_c.lerp(m_p, wp) + Vector3.UP * 0.09 * sin(PI * wp)
				dir_c = dir_c.normalized().slerp(dir_p, wp)
				canto_c = canto_c.normalized().slerp(canto_p, wp)
				# La mano se abre por el camino y se cierra al llegar.
				var abre := sin(PI * wp) if wp < 1.0 else 0.0
				dedos = _mezcla(piloto.CIERRE, piloto.ABIERTA, abre)
				indice = dedos
				pulgar = _mezcla(piloto.CIERRE_PULGAR, piloto.ABIERTA_PULGAR, abre)
			# ...o, la izquierda, yendo a pulsar un boton.
			var w: float = 0.0 if der else piloto.peso_pulsar()
			var punta := Vector3.INF
			if w > 0.0:
				var n: Vector3 = piloto.boton_normal
				var hombro: Vector3 = a.affine_inverse() * esq.get_bone_global_pose(_hueso(pre + "UpperArm")).origin
				var llano: Vector3 = piloto.boton - hombro
				llano.y = 0.0
				# El dedo baja sobre la tecla, algo inclinado desde el hombro.
				var apunta := (llano.normalized() * 0.55 - n * 0.85).normalized()
				punta = piloto.boton + n * (0.006 - piloto.PULSA_HUNDE * piloto.hundido())
				var m_b: Vector3 = punta - apunta * piloto.LARGO_MANO
				m_c = m_c.lerp(m_b, w) + Vector3.UP * piloto.PULSA_ARCO * sin(PI * w)
				dir_c = dir_c.normalized().slerp(apunta, w)
				canto_c = canto_c.normalized().slerp(apunta.cross(n).normalized(), w)
				indice = _mezcla(piloto.CIERRE, piloto.CIERRE_SEÑALA, w)
				pulgar = _mezcla(piloto.CIERRE_PULGAR, piloto.CIERRE_PULGAR_SEÑALA, w)
			_dos_huesos(esq, _hueso(pre + "UpperArm"), _hueso(pre + "LowerArm"), _hueso(pre + "Hand"),
				a * m_c, a.basis * (piloto.POLO_CODO * esp))
			_agarra(esq, pre, der, a.basis * dir_c, a.basis * canto_c, dedos, indice, pulgar)
			if not der and _hueso("LeftHand") >= 0:
				piloto.muneca_izq = a.affine_inverse() * esq.get_bone_global_pose(_hueso("LeftHand")).origin
			# SEGUNDA PASADA, pulsando: donde ha quedado la yema del indice y
			# cuanto le falta a la tecla. La muñeca se corre ese error y se
			# vuelve a resolver el brazo. Asi no depende de las medidas de la
			# mano (cambian con el cuerpo y con la escala): con un largo fijo la
			# yema se quedaba 6 cm metida en la placa.
			if punta != Vector3.INF:
				var falta: Vector3 = (a * punta - _yema(esq, pre)) * w
				_dos_huesos(esq, _hueso(pre + "UpperArm"), _hueso(pre + "LowerArm"), _hueso(pre + "Hand"),
					a * m_c + falta, a.basis * (piloto.POLO_CODO * esp))
				_agarra(esq, pre, der, a.basis * dir_c, a.basis * canto_c, [], [], [])

			var pie := _hueso(pre + "Foot")
			if pie >= 0:
				# El pie se queda en el suelo (el asiento sube y baja, el suelo
				# no) y sigue al asiento adelante y atras hasta el pedestal.
				var tobillo: Vector3 = piloto.TOBILLO + Vector3(0.0, piloto.alza_pies(), 0.0)
				tobillo.z = maxf(tobillo.z + piloto.desplazamiento().z, piloto.TOBILLO_TOPE_Z)
				# El pie conserva su apoyo de la toma, quitado el respaldo.
				var antes: Basis = esq.get_bone_global_pose(pie).basis
				_dos_huesos(esq, _hueso(pre + "UpperLeg"), _hueso(pre + "LowerLeg"), pie,
					a * (tobillo * esp), a.basis * (piloto.POLO_RODILLA * esp))
				var gp := esq.get_bone_global_pose(pie)
				var plano := Basis(x_cabina, deg_to_rad(-piloto.RECLINA))
				gp.basis = (plano * antes).orthonormalized().scaled(antes.get_scale())
				esq.set_bone_global_pose(pie, gp)

	# El pecho se abre al inspirar: giro hacia atras de pecho y pecho alto,
	# que la cabeza (enderezada despues) no hereda en la mirada.
	func _respira(esq: Skeleton3D, x_cabina: Vector3) -> void:
		var t := Time.get_ticks_msec() / 1000.0
		var fase := sin(t * TAU / piloto.RESPIRA_PERIODO)
		var giro := Basis(x_cabina, deg_to_rad(piloto.RESPIRA_GRADOS * 0.5 * fase))
		for nombre in ["Chest", "UpperChest"]:
			var h := _hueso(nombre)
			if h >= 0:
				var g := esq.get_bone_global_pose(h)
				g.basis = giro * g.basis
				esq.set_bone_global_pose(h, g)

	# La cabeza mira a donde mira su dueño: el cuello (40 %) y la cabeza
	# (60 %); lo que pase del tope del cuello en guiñada lo giran los hombros.
	func _gira_cabeza(esq: Skeleton3D, a: Transform3D, x_cabina: Vector3) -> void:
		var c: Vector2 = piloto._cabeza_suave
		if c.length() < 0.001:
			return
		var arriba := (a.basis * Vector3.UP).normalized()
		var g := clampf(c.x, -piloto.CUELLO_GUINADA, piloto.CUELLO_GUINADA)
		var hombros := (c.x - g) * 0.8
		var p := clampf(c.y, -piloto.CUELLO_CABECEO, piloto.CUELLO_CABECEO)
		if absf(hombros) > 0.0:
			for nombre in ["Chest", "UpperChest"]:
				var hb := _hueso(nombre)
				if hb >= 0:
					var gb := esq.get_bone_global_pose(hb)
					gb.basis = Basis(arriba, hombros * 0.5) * gb.basis
					esq.set_bone_global_pose(hb, gb)
		for par in [["Neck", 0.4], ["Head", 0.6]]:
			var h := _hueso(par[0])
			if h < 0:
				continue
			var gh := esq.get_bone_global_pose(h)
			# Primero la guiñada (alrededor de la vertical de la cabina) y
			# luego el cabeceo alrededor de la derecha ya girada.
			var giro := Basis(arriba, g * par[1])
			var derecha := (giro * x_cabina).normalized()
			gh.basis = Basis(derecha, p * par[1]) * giro * gh.basis
			esq.set_bone_global_pose(h, gh)

	# Al pulsar, el tronco se ladea hacia el boton (la cabeza va con el: mira
	# lo que pulsa). Un tercio en cada hueso de la columna.
	func _inclina_al_boton(esq: Skeleton3D, a: Transform3D) -> void:
		var w: float = piloto.peso_pulsar()
		var cadera := _hueso("Hips")
		if w <= 0.0 or cadera < 0:
			return
		var c := esq.get_bone_global_pose(cadera).origin
		var arriba := (a.basis * Vector3.UP).normalized()
		var hombro := _hueso("LeftUpperArm")
		if hombro >= 0:
			# En metros de cabina (el esqueleto va escalado).
			var lejos: float = (a * piloto.boton).distance_to(esq.get_bone_global_pose(hombro).origin)
			lejos /= a.basis.get_scale().x
			w *= clampf((lejos - piloto.ALCANCE) / 0.25, 0.0, 1.0)
		var hacia: Vector3 = a * piloto.boton - c
		hacia -= arriba * hacia.dot(arriba)
		if hacia.length() < 1e-4:
			return
		var eje := arriba.cross(hacia).normalized()
		var tercio := Quaternion(eje, deg_to_rad(piloto.PULSA_INCLINA) * w / 3.0)
		for nombre in ["Spine", "Chest", "UpperChest"]:
			var h := _hueso(nombre)
			if h >= 0:
				var g := esq.get_bone_global_pose(h)
				g.basis = Basis(tercio) * g.basis
				esq.set_bone_global_pose(h, g)

	# Al ir a la palanca de salto, el tronco se echa hacia ella lo que haga
	# falta para que el hombro llegue (como _inclina_al_boton).
	func _inclina_a_la_palanca(esq: Skeleton3D, a: Transform3D) -> void:
		var w: float = piloto.peso_palanca()
		var cadera := _hueso("Hips")
		var hombro := _hueso("LeftUpperArm")
		if w <= 0.0 or cadera < 0 or hombro < 0:
			return
		var punto: Vector3 = a * (piloto.agarre_palanca() * piloto.PALANCA_MUNECA)
		var c := esq.get_bone_global_pose(cadera).origin
		var arriba := (a.basis * Vector3.UP).normalized()
		var lejos: float = punto.distance_to(esq.get_bone_global_pose(hombro).origin) / a.basis.get_scale().x
		w *= clampf((lejos - piloto.ALCANCE) / 0.25, 0.0, 1.0)
		var hacia: Vector3 = punto - c
		hacia -= arriba * hacia.dot(arriba)
		if w <= 0.0 or hacia.length() < 1e-4:
			return
		var eje := arriba.cross(hacia).normalized()
		var tercio := Quaternion(eje, deg_to_rad(piloto.PALANCA_INCLINA) * w / 3.0)
		for nombre in ["Spine", "Chest", "UpperChest"]:
			var h := _hueso(nombre)
			if h >= 0:
				var g := esq.get_bone_global_pose(h)
				g.basis = Basis(tercio) * g.basis
				esq.set_bone_global_pose(h, g)

	# Inclina columna, pecho y pecho alto (un tercio cada uno) para llevar
	# los ojos hacia donde esta la camara, solo en horizontal: subir o
	# bajar el asiento no estira al piloto. Devuelve el giro total.
	func _inclina_tronco(esq: Skeleton3D, a: Transform3D) -> Quaternion:
		if piloto.ojo == Vector3.INF:
			return Quaternion.IDENTITY
		var cadera := _hueso("Hips")
		var ojo_i := _hueso("LeftEye")
		var ojo_d := _hueso("RightEye")
		if cadera < 0 or ojo_i < 0 or ojo_d < 0:
			return Quaternion.IDENTITY
		var c := esq.get_bone_global_pose(cadera).origin
		var e := (esq.get_bone_global_pose(ojo_i).origin + esq.get_bone_global_pose(ojo_d).origin) * 0.5
		# La camara sin mover la cabeza esta donde la deja el asiento.
		var d: Vector3 = piloto.ojo - (piloto.OJO_CAMARA + piloto.ajuste)
		d.y = 0.0
		# Desde 25 grados hacia abajo hasta la vertical.
		var abajo := clampf((-piloto.mirada.y - 0.42) / 0.58, 0.0, 1.0)
		# Mientras pulsa un boton no: alejaria el hombro de la placa.
		abajo *= (1.0 - piloto.peso_pulsar()) * (1.0 - piloto.peso_palanca())
		d.z += piloto.ATRAS_MIRANDO_ABAJO * abajo * abajo * (3.0 - 2.0 * abajo)
		var quiero := e + a.basis * d
		var q := Quaternion((e - c).normalized(), (quiero - c).normalized())
		var ang := q.get_angle()
		var tope := deg_to_rad(piloto.INCLINA_MAX)
		if ang > tope:
			q = Quaternion.IDENTITY.slerp(q, tope / ang)
		var tercio := Quaternion.IDENTITY.slerp(q, 1.0 / 3.0)
		for nombre in ["Spine", "Chest", "UpperChest"]:
			var h := _hueso(nombre)
			if h >= 0:
				var g := esq.get_bone_global_pose(h)
				g.basis = Basis(tercio) * g.basis
				esq.set_bone_global_pose(h, g)
		return q

	# Ver PoseSentada.gd (lo comun a todo el que va sentado).
	func _dos_huesos(esq: Skeleton3D, a: int, b: int, c: int, t: Vector3, polo: Vector3) -> void:
		POSE.dos_huesos(esq, a, b, c, t, polo)

	static func _mezcla(de: Array, a: Array, w: float) -> Array:
		return POSE.mezcla(de, a, w)

	# La yema del indice (el hueso distal nace en el nudillo: se prolonga).
	func _yema(esq: Skeleton3D, pre: String) -> Vector3:
		var dis := esq.get_bone_global_pose(_hueso(pre + "IndexDistal")).origin
		var med := esq.get_bone_global_pose(_hueso(pre + "IndexIntermediate")).origin
		return dis + (dis - med) * 0.8

	func _agarra(esq: Skeleton3D, pre: String, _der: bool, dir: Vector3, canto: Vector3,
			dedos: Array, cierre_indice: Array, pulgar: Array) -> void:
		POSE.agarra(esq, pre, dir, canto, dedos, cierre_indice, pulgar)
