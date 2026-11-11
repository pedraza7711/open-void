extends Node3D
## ESTELEROS QUE ACOMPAÑAN A LA NAVE (27/10/2026).
##
## Volando bajo y despacio (por debajo de unos 250 km/h), de día, en casi todos los mundos, de vez en
## cuando aparece una bandada de 2 a 5 esteleros por delante. La nave los alcanza; ellos aletean
## fuerte, se arriman y se ponen a la par para ir en el rebufo de su estela: algo por delante, por
## encima y a un lado de la cabina, a 13-36 m, para que se vean por el parabrisas (de lado, un ave
## se ve pequeña porque sus alas quedan de canto, y además la tapan los montantes). Miran a la nave con un ojo y alguno grazna.
##
## Es un tramo corto: al cabo de 20-40 s, o si la nave acelera, sube mucho, se posa o vira fuerte,
## se despiden abriéndose hacia fuera y se quedan atrás. Si la nave pega un acelerón con ellos al
## lado, al más cercano le pega el rebufo.
##
## Solo visual y local (como BandadasAves.gd): cada piloto ve los suyos.
## SIN_ESTELEROS=1 lo apaga; ESTELERO_YA=1 saca una bandada enseguida (para los bancos).

const ESTELERO := preload("res://scripts/Estelero.gd")

const VEL_MAX := 70.0          # m/s (~250 km/h): por encima no pueden seguirla
const VEL_MIN := 12.0          # más despacio no hay rebufo que aprovechar
const ALT_MIN := 12.0
const ALT_MAX := 700.0
const ESPERA := Vector2(70.0, 160.0)   # s entre una bandada y la siguiente
const PRIMERA := 25.0                  # s de vuelo bajo antes de la primera
const A_LA_PAR := Vector2(20.0, 40.0)  # s que acompañan
const VUELO_MAX := 78.0        # m/s que alcanza un estelero con aletazos
const ACEL_MAX := 18.0         # m/s²
const LLEGA := 260.0           # m por delante a los que aparecen
const RETIRA := 450.0          # m de la cámara a los que se quitan al irse
const GIRO_FUERTE := 35.0      # °/s de viraje de la nave que los espanta
# Muelle hacia el hueco: e'' + G e' + G A e = 0, amortiguado del todo con G = 2 raíz(G A)
const ACERCA := 0.75
const GANANCIA := 3.0
const INERCIA := 0.25         # cuánto se quedan atrás (o se adelantan) cuando la nave acelera
# Las aves no se miden contra la cabina tal cual: con turbulencia la nave da botes, la cámara
# tiembla y el morro cabecea, y unas aves pegadas a ese marco copiaban cada sacudida. Se miden
# contra un ancla que sigue a la cabina con retraso: los botes rápidos se quedan en la nave y las
# aves vuelan suave; la cabina se menea alrededor de ellas, como debe ser. La orientación pasa por
# dos filtros seguidos y la posición de la cabina corrige la velocidad del ancla, no su posición:
# con un solo filtro, cada bote seguía moviendo el ancla un poco en ese fotograma y las aves daban
# tirones de 100 m/s².
const SUAVE_POS := 1.2        # 1/s: lo que el ancla tarda en alcanzar a la cabina
const SUAVE_CORR := 3.0       # 1/s: lo que tarda en cambiar esa corrección
const APRENDE := 0.3          # 1/s²: lo que aprende la diferencia entre velocidad_cabina y el avance
# (con estas tres el bucle va amortiguado al 0,77: s³ + 3s² + 3,9s + 0,9; con 1 / 1,5 / 0,4 iba
# al 0,45 y el ancla se paseaba 10 m por delante y por detrás de la cabina)
const SUAVE_GIRO := 1.5       # 1/s: la orientación (morro y cabeceo de la cámara)
const PREFILTRO := 3.0        # 1/s: el primer filtro (velocidad, morro, cabeceo)
const TIRON := 0.075          # s: un fotograma más largo es un tirón del juego

var nave: Node3D = null
var activo := true
var estado := "nada"            # nada, llegan, a_la_par, se_van
var lado := 1                   # 1: a la derecha de la nave; -1: a la izquierda
var aves: Array = []            # [{nodo, p, v, k, alabeo, graznar, ...}]
var bandadas := 0               # cuántas han salido (para los bancos)
var _espera := PRIMERA
var _t := 0.0
var _dura := 30.0
var _vel_antes := 0.0
var _morro_antes := Vector3.ZERO
var _pos_antes := Vector3.INF
var _giro := 0.0
var _t_rebufo := -99.0
var _vn_antes := Vector3.INF
var _acel_nave := Vector3.ZERO
var _fuera := 0.0              # s seguidos que la nave lleva sin poder acompañarla
var _cabeceo := 0.0
var _ancla := Vector3.INF      # la cabina suavizada
var _ancla_v := Vector3.ZERO   # la velocidad de la nave suavizada
var _ancla_z := Vector3.ZERO   # morro y arriba suavizados (el marco va reflejado, sin cuaternión)
var _ancla_y := Vector3.ZERO
var _ref_antes := Vector3.INF
var _corr := Vector3.ZERO      # velocidad con la que el ancla se acerca a la cabina
var _sesgo := Vector3.ZERO     # lo que la nave avanza de más (o de menos) sobre velocidad_cabina
var _pre_z := Vector3.ZERO     # primeros filtros de morro, arriba y cabeceo
var _pre_y := Vector3.ZERO
var _pre_cab := 0.0
var motivo := ""                # por qué se fueron los últimos (para los bancos)


func configura(n: Node3D) -> void:
	nave = n
	top_level = true
	activo = OS.get_environment("SIN_ESTELEROS") != "1"
	if OS.get_environment("ESTELERO_YA") == "1":
		_espera = 1.0


# ------------------------------------------------------------ lo que dice la nave

func _planeta() -> Node3D:
	return nave._busca_planeta() if nave.has_method("_busca_planeta") else null


func _vel_nave(delta: float) -> Vector3:
	var v := Vector3.ZERO
	if nave.has_method("velocidad_cabina"):
		v = nave.velocidad_cabina()
	if v == Vector3.ZERO and _pos_antes != Vector3.INF and delta > 0.0:
		v = (nave.global_position - _pos_antes) / delta
	_pos_antes = nave.global_position
	return v


## Si la nave vuela como para que la acompañen (o la sigan acompañando).
func condiciones(alt: float, vel: float, en_atmosfera: bool, posada: bool, noche: float, tipo: String) -> bool:
	if not en_atmosfera or posada or noche > 0.6:
		return false
	if tipo == "volcanic" or tipo == "gas_giant" or tipo == "gaseous":
		return false
	return alt >= ALT_MIN and alt <= ALT_MAX and vel >= VEL_MIN and vel <= VEL_MAX


## Sitio de cada ave en el marco de la cabina (x: al lado, y: arriba, z: delante), con un vaivén
## lento propio para que no parezcan clavadas.
static func hueco(k: int, lado_: int, t: float) -> Vector3:
	# por el parabrisas de la Laborer: unos 10-18° a un lado y 12-15° por encima, entre las dos
	# pantallas altas y el montante del centro. Más al lado los tapaban las pantallas y los
	# montantes; a la altura de los ojos iban de canto y a contraluz sobre la consola
	var x := (2.3 + 2.4 * k) * lado_
	var y := 3.0 + 1.5 * k - 0.6 * (k % 2)
	var z := 13.0 + 5.5 * k
	return Vector3(x + 1.2 * sin(t * 0.41 + k * 1.7), y + 0.9 * sin(t * 0.57 + k * 2.3),
		z + 1.5 * sin(t * 0.33 + k * 0.9))


func _marco(planeta: Node3D) -> Basis:
	var arriba := (nave.global_position - planeta.global_position).normalized()
	var morro: Vector3 = nave.morro_mundo() if nave.has_method("morro_mundo") else nave.global_basis.z
	var delante := (morro - arriba * morro.dot(arriba))
	if delante.length_squared() < 0.01:
		delante = arriba.cross(Vector3.RIGHT)
	delante = delante.normalized()
	var derecha := delante.cross(arriba).normalized()
	return Basis(derecha, arriba, delante)


## Sigue a la cabina con retraso: el ancla avanza con la velocidad suavizada de la nave y se
## corrige poco a poco hacia la cabina; el marco gira hacia el de la nave sin sus tirones.
func _suaviza(marco_nave: Basis, vn: Vector3, delta: float) -> Basis:
	var ref := _referencia()
	var cam := get_viewport().get_camera_3d()
	# los huecos van con la inclinación de la cámara de cabina (la de la Laborer mira unos 15°
	# hacia abajo y el hueco caía por encima de la vista), suavizada y sin los giros de cabeza
	var cabeceo := 0.0
	if cam != null and cam.global_position.distance_to(nave.global_position) < 40.0:
		cabeceo = asin(clampf((-cam.global_basis.z).dot(marco_nave.y), -1.0, 1.0))
	if _ancla == Vector3.INF or _ancla.distance_to(ref) > 60.0:
		# al empezar, o si la nave salta (cambio de cámara, teletransporte), se coloca de golpe
		_ancla = ref
		_ancla_v = vn
		_ancla_z = marco_nave.z
		_ancla_y = marco_nave.y
		_corr = Vector3.ZERO
		_sesgo = Vector3.ZERO
		_pre_z = marco_nave.z
		_pre_y = marco_nave.y
		_pre_cab = cabeceo
		_cabeceo = cabeceo
	elif delta > TIRON:
		# un tirón del juego (guardar, cargar terreno): la física de la nave avanza menos de lo que
		# pasó y la corrección saldría desbocada; el ancla va en bloque con la cabina
		_ancla += ref - _ref_antes
	else:
		# La velocidad, de velocidad_cabina(): va suave. La de la cabina en el mundo no sirve: avanza
		# a tirones (de 35 a 75 m/s de un fotograma a otro) y la aceleración que salía de ahí, para
		# adelantar el ancla, la mandaba 20 m por delante. Con un solo filtro, rápido, al meter gas
		# el ancla apenas se queda atrás. Pero velocidad_cabina no es lo que avanza en el mundo (va
		# unos 10 m/s por debajo, con el viento): esa diferencia lenta se aprende en _sesgo.
		var f1 := minf(1.0, delta * PREFILTRO)
		var falta := ref - _ancla
		_sesgo += falta * (APRENDE * delta)
		_ancla_v = _ancla_v.lerp(vn + _sesgo, f1)
		# la cabina no tira de la posición del ancla sino, despacio, de su velocidad (si no, cada
		# bote movía el ancla en ese mismo fotograma)
		_corr = _corr.lerp(falta * SUAVE_POS, minf(1.0, delta * SUAVE_CORR))
		_ancla += (_ancla_v + _corr) * delta
		_pre_z = _pre_z.slerp(marco_nave.z, f1).normalized()
		_pre_y = _pre_y.slerp(marco_nave.y, f1).normalized()
		_pre_cab = lerpf(_pre_cab, cabeceo, f1)
		var f2 := minf(1.0, delta * SUAVE_GIRO)
		_ancla_z = _ancla_z.slerp(_pre_z, f2).normalized()
		_ancla_y = _ancla_y.slerp(_pre_y, f2).normalized()
		_cabeceo = lerpf(_cabeceo, _pre_cab, f2)
	_ref_antes = ref
	var delante := (_ancla_z - _ancla_y * _ancla_z.dot(_ancla_y)).normalized()
	return Basis(delante.cross(_ancla_y).normalized(), _ancla_y, delante)


## De dónde se miden los huecos: la cámara si va en la cabina o cerca, si no la nave.
func _referencia() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_to(nave.global_position) < 40.0:
		return cam.global_position
	return nave.global_position


func _tinte() -> Color:
	var amb = nave.get("ambiente")
	if amb == null or not amb.has_method("pesos"):
		return Color(1, 1, 1)
	var p: Dictionary = nave.pesos_comarca() if nave.has_method("pesos_comarca") else amb.pesos()
	var nieve := float(p.get("nieve", 0.0))
	var arena := float(p.get("desierto", 0.0))
	# en la nieve, más claros; en el desierto, color arena; en lo demás, el pardo de serie
	return Color(1.0 + 0.45 * nieve + 0.12 * arena, 1.0 + 0.45 * nieve + 0.02 * arena, 1.0 + 0.5 * nieve - 0.15 * arena)


# ------------------------------------------------------------ ciclo

func _process(delta: float) -> void:
	if not activo or nave == null or not is_instance_valid(nave) or delta <= 0.0:
		return
	var planeta := _planeta()
	if planeta == null:
		_quita_todas()
		return
	var vn := _vel_nave(delta)
	var vel := vn.length()
	var alt := float(nave.get("altitude")) if nave.get("altitude") != null else 9999.0
	var amb = nave.get("ambiente")
	var noche: float = amb.noche() if amb != null and amb.has_method("noche") else 0.0
	var tipo := str(nave.get("planet_type")) if nave.get("planet_type") != null else ""
	var vale := condiciones(alt, vel, bool(nave.get("is_in_atmosphere")), bool(nave.get("is_landed")), noche, tipo)
	var marco := _suaviza(_marco(planeta), vn, delta)
	vn = _ancla_v
	# el giro se mide sobre el marco suavizado: el morro dibujado tiembla (vibración, turbulencia,
	# retoques de la red) y un fotograma suelto daba "virajes" de 40-60 °/s volando recto
	if _morro_antes != Vector3.ZERO:
		var g := rad_to_deg(_morro_antes.angle_to(marco.z)) / delta
		_giro = lerpf(_giro, g, minf(1.0, delta * 1.5))
	_morro_antes = marco.z
	if _vn_antes != Vector3.INF:
		_acel_nave = _acel_nave.lerp((vn - _vn_antes) / delta, minf(1.0, delta * 4.0))
	_vn_antes = vn
	var aceleron := (vel - _vel_antes) / delta
	_vel_antes = vel
	_t += delta
	# una lectura suelta fuera de rango (la altura llega a veces a 0 un paquete) no los espanta
	_fuera = 0.0 if vale else _fuera + delta
	match estado:
		"nada":
			if vale:
				_espera -= delta
				if _espera <= 0.0:
					_nace(planeta, marco, vn)
			else:
				_espera = maxf(_espera, 8.0)
		"llegan", "a_la_par":
			if estado == "a_la_par" and _t > _dura:
				_despide("fin del tramo")
			elif _fuera > 1.5:
				_despide("alt %.0f vel %.0f" % [alt, vel])
			elif _giro > GIRO_FUERTE:
				_despide("viraje %.0f °/s" % _giro)
			elif estado == "a_la_par" and aceleron > 8.0 and _t - _t_rebufo > 6.0:
				if _rebufo():
					_t_rebufo = _t
	if estado != "nada":
		_vuela(planeta, marco, vn, delta)


func _nace(planeta: Node3D, marco: Basis, vn: Vector3) -> void:
	estado = "llegan"
	_t = 0.0
	_t_rebufo = -99.0
	_dura = randf_range(A_LA_PAR.x, A_LA_PAR.y)
	lado = 1 if randf() < 0.5 else -1
	bandadas += 1
	var cuantas := randi_range(2, 5)
	var ref := _ancla
	var tinte := _tinte()
	for k in cuantas:
		var e: Node3D = ESTELERO.new()
		e.top_level = true
		add_child(e)
		e.pon_plumaje(tinte)
		var off := Vector3((18.0 + 7.0 * k) * lado + randf_range(-4, 4), 10.0 + randf_range(-3, 6),
			LLEGA + 14.0 * k + randf_range(-10, 10))
		var p := ref + marco * off
		# vuelan en el mismo sentido que la nave, más despacio: la nave los alcanza
		var v := vn * 0.55
		aves.append({"nodo": e, "p": p, "v": v, "k": k, "alabeo": 0.0, "graznar": randf_range(6.0, 14.0),
			"pegado": false, "fuera": Vector3.ZERO})
		e.global_position = p


func _despide(por := "") -> void:
	motivo = por
	estado = "se_van"
	_t = 0.0
	for a in aves:
		# cada uno se abre hacia su lado y algo hacia arriba o abajo
		a["fuera"] = Vector3(lado * randf_range(0.6, 1.0), randf_range(-0.25, 0.45), randf_range(-0.2, 0.2))


## Al más cercano que esté libre (no a media toma suelta); si ninguno lo está, se reintenta.
func _rebufo() -> bool:
	var mejor = null
	for a in aves:
		if a["pegado"] and (a["nodo"] as Node3D).call("queda") <= 0.0 				and (mejor == null or int(a["k"]) < int(mejor["k"])):
			mejor = a
	if mejor == null:
		return false
	(mejor["nodo"] as Node).call("anima", "rebufo", 0.15)
	return true


func _vuela(planeta: Node3D, marco: Basis, vn: Vector3, delta: float) -> void:
	# todo contra el ancla (la cabina suavizada) y con la velocidad suavizada: ni la posición ni
	# la orientación de las aves llevan el meneo de la nave
	var ref := _ancla
	var cam := get_viewport().get_camera_3d()
	var arriba := marco.y
	marco = marco.rotated(marco.x, _cabeceo)     # cabeceo < 0: hacia abajo
	var quedan: Array = []
	var pegados := 0
	for a in aves:
		var e: Node3D = a["nodo"]
		var p: Vector3 = a["p"]
		var v: Vector3 = a["v"]
		var k: int = a["k"]
		var acel: Vector3
		var inv := marco.inverse()
		if a["pegado"] and estado != "se_van":
			# A la par se simula en el marco de la cabina: así no se desvían de donde los ve el
			# piloto (en el mundo, el ruido de la velocidad de la nave los iba arrimando hasta
			# 3 m). Solo un poco de inercia cuando la nave acelera o frena, y el muelle al hueco.
			var l: Vector3 = a["l"]
			var u: Vector3 = a["u"]
			var acc_l := (hueco(k, lado, _t) - l) * (ACERCA * GANANCIA) - u * GANANCIA 				- inv * _acel_nave * INERCIA
			acc_l = acc_l.limit_length(ACEL_MAX)
			u += acc_l * delta
			l += u * delta
			a["l"] = l
			a["u"] = u
			p = ref + marco * l
			v = vn + marco * u
			acel = marco * acc_l
		else:
			var quiere: Vector3
			if estado == "se_van":
				# se abren y se quedan atrás: dejan de seguir y planean a su aire
				var fuera: Vector3 = marco * (a["fuera"] as Vector3)
				quiere = vn.normalized() * maxf(vn.length() * 0.45, 14.0) + fuera * 16.0
			else:
				var hacia := ref + marco * hueco(k, lado, _t) - p
				# velocidad de la nave más lo que falta para llegar al hueco; con GANANCIA el
				# muelle queda amortiguado del todo (sin ella se pasaban del hueco y volvían)
				quiere = vn + hacia * ACERCA
				if hacia.length() < 6.0 and (v - vn).length() < 5.0:
					a["pegado"] = true
					a["l"] = inv * (p - ref)
					a["u"] = inv * (v - vn)
			acel = ((quiere - v) * GANANCIA).limit_length(ACEL_MAX * (1.6 if estado == "se_van" else 1.0))
			v = (v + acel * delta).limit_length(VUELO_MAX)
			p += v * delta
		a["p"] = p
		a["v"] = v
		# orientación: hacia donde vuela; alabeo según el giro (aceleración lateral)
		var fwd := v.normalized() if v.length() > 3.0 else marco.z
		var lat := acel - fwd * acel.dot(fwd) - arriba * acel.dot(arriba)
		var lat_dir := arriba.cross(fwd).normalized()       # izquierda del ave
		# positivo: se ladea a la izquierda (sube el ala derecha), hacia donde tira
		var alabeo_meta := clampf(rad_to_deg(atan2(lat.dot(lat_dir), 9.8)), -50.0, 50.0)
		a["alabeo"] = lerpf(float(a["alabeo"]), alabeo_meta, minf(1.0, delta * 2.5))
		var b := Basis.looking_at(fwd, arriba)            # -Z = fwd, como mira el modelo
		b = b * Basis(Vector3(0, 0, 1), deg_to_rad(float(a["alabeo"])))
		e.global_transform = Transform3D(b, p)
		# la animación se elige con el empuje suavizado: cada toque de acelerador de la nave
		# cambiaba de frenar a virar a aletear
		a["empuje"] = lerpf(float(a.get("empuje", 0.0)), acel.dot(fwd), minf(1.0, delta * 1.5))
		_elige_anim(a, e, float(a["empuje"]), float(a["alabeo"]), delta)
		if a["pegado"]:
			pegados += 1
		var lejos := cam != null and p.distance_to(cam.global_position) > RETIRA
		if estado == "se_van" and lejos:
			e.queue_free()
			continue
		quedan.append(a)
	aves = quedan
	if estado == "llegan" and pegados == aves.size() and aves.size() > 0:
		estado = "a_la_par"
		_t = 0.0
	if estado == "se_van" and aves.is_empty():
		estado = "nada"
		_espera = randf_range(ESPERA.x, ESPERA.y)
	if estado == "llegan" and _t > 45.0:
		_despide("no la alcanzan")


func _elige_anim(a: Dictionary, e: Node3D, empuje: float, alabeo: float, delta: float) -> void:
	if e.call("queda") > 0.0:
		return       # dejan acabar la toma suelta (frenar, graznido, rebufo)
	var nombre := "planear"
	if estado == "se_van":
		nombre = "batir" if _t < 2.5 else "planear"
	elif empuje > 6.0:
		nombre = "aletazo"
	elif empuje < -9.0 and a["pegado"]:
		nombre = "frenar"
	elif absf(alabeo) > 22.0:
		nombre = "viraje_izq" if alabeo > 0.0 else "viraje_der"
	elif a["pegado"]:
		# la nave le queda al lado contrario del que vuela
		nombre = "a_la_par_izq" if lado > 0 else "a_la_par_der"
		a["graznar"] = float(a["graznar"]) - delta
		if float(a["graznar"]) <= 0.0:
			a["graznar"] = randf_range(9.0, 18.0)
			nombre = "graznido"
	elif empuje > 1.0:
		nombre = "batir"
	e.call("anima", nombre)


func _quita_todas() -> void:
	for a in aves:
		if is_instance_valid(a["nodo"]):
			(a["nodo"] as Node).queue_free()
	aves.clear()
	estado = "nada"


## Para los bancos: dónde está cada ave y qué hace.
func estado_aves() -> Array:
	var out := []
	for a in aves:
		out.append({"pos": (a["nodo"] as Node3D).global_position, "anim": a["nodo"].anim,
			"pegado": a["pegado"], "k": a["k"]})
	return out
