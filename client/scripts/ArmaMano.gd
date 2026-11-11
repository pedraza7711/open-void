extends Node3D

# ============================================================
#  EL ARMA DE LA MANO, EN PRIMERA PERSONA
#
#  Cuelga de la camara del piloto dentro de una estacion (EstacionSesion).
#  Lo que se VE es el FPS de fps/ViewModel.gd: los brazos del personaje, con
#  su ropa, sujetando el arma, con sus animaciones (sacar, disparo, recarga,
#  correr) y apuntar con el boton derecho. Aqui queda la logica: cadencia,
#  cargador, el rayo predicho, el sonido y la red. Si el FPS no pudiera
#  montarse, se cae a la malla rigida de antes (Masculino_Arma_*).
#
#  Sirve en dos sitios: dentro de una estacion (EstacionSesion, en la capa de
#  la estacion) y a pie junto a una base del desierto (ArmaSuperficie, en la
#  capa visual normal): `capa_visual`, `mascara_rayo` y `mascara_pared` lo
#  dicen, y `estacion` es el nodo en cuyo marco se le habla al servidor (la
#  estacion, o el holder de la base).
#
#  EL RIFLE DE PRECISION apuntado del todo oculta el FPS y pone la mira a
#  pantalla completa (fps/Mirilla.gd), con su balanceo de respiracion, que
#  desvia la vista DE VERDAD (y con ella el disparo); Shift la contiene unos
#  segundos, y la rueda pasa de x4 a x8. Sin mira, 1/2/3/4 y la rueda cambian
#  de arma entre las que se llevan (el servidor equipa: c_inv_equipa).
#
#  Quien decide si el disparo sale y a quien da es el servidor (server.js,
#  manoDispara). Aqui se PREDICE: si el arma deberia poder disparar, se ve y
#  se oye ya, y se manda el disparo; el servidor corrige el cargador con
#  s_mano_estado. Esperar la vuelta del servidor para ver el fogonazo se
#  nota en cada clic.
# ============================================================

const ESTACION := preload("res://scripts/EstacionAbandonada.gd")
const MODELO := "res://personaje/exportados/Personaje_Masculino.glb"
# Donde se lleva el arma respecto a la camara, y donde acaba el cañon en
# la malla de cada modelo (su punta en -Z).
const EN_MANO := Vector3(0.2, -0.2, -0.38)
const BOCA := {"Pistola": Vector3(0.0, 0.03, -0.25), "Rifle": Vector3(0.0, 0.03, -0.66)}
const COLOR := {"pistola_ligera": Color(1.0, 0.55, 0.2), "blaster": Color(0.3, 0.8, 1.0), "rifle_pulsos": Color(0.7, 0.4, 1.0),
	"rifle_precision": Color(1.0, 0.85, 0.55), "torreta": Color(1.0, 0.2, 0.15)}
const MIRILLA := preload("res://scripts/fps/Mirilla.gd")
# Las armas en el orden de las teclas 1, 2, 3, 4 (las que se lleven).
const ORDEN := ["pistola_ligera", "blaster", "rifle_pulsos", "rifle_precision"]
# Respiracion con la mira: amplitud (rad) del balanceo, cuanto se aguanta el
# aliento y cuanto tiembla luego.
const RESPIRA := 0.0042
const ALIENTO_S := 4.5
const CANSADO_S := 3.0

const VIEWMODEL := preload("res://scripts/fps/ViewModel.gd")
const BALISTICA := preload("res://scripts/fps/Balistica.gd")
const RETICULA := preload("res://scripts/fps/Reticula.gd")
# Retroceso de la vista (rad) por tiro: [arriba, a un lado]. La vista sube de
# verdad (el disparo sale hacia donde mira) y vuelve sola casi toda
# (VUELVE): el resto lo corrige el jugador con el raton, como en los juegos
# de tiros de primera. Apuntando y agachado, menos.
const PATADA := {"pistola_ligera": [0.011, 0.004], "blaster": [0.02, 0.006], "rifle_pulsos": [0.0055, 0.0035],
	"rifle_precision": [0.034, 0.008]}
const VUELVE := 0.72
# Lo que va el cliente por detras de los enemigos que pinta (suavizado y
# llegada de su posicion, a 10 Hz): con medio ping, lo que se rebobina el
# servidor para mirar el disparo (Armas.rebobina).
const RETRASO_PINTADO_MS := 140.0

static var _mallas: Dictionary = {}
static var _silbido: AudioStream = null
var vm: Node3D = null       # el FPS (brazos y arma)
var piloto: Node = null     # PilotFPSController del que cuelga la camara
# El sonido de los disparos (de todas las armas, de los enemigos y de las
# torretas): una grabacion, con un tono por arma para distinguirlas.
const DISPARO := "res://assets/sonido/disparo_blaster.mp3"
const TONO := {"pistola_ligera": 1.12, "blaster": 0.95, "rifle_pulsos": 1.3, "rifle_precision": 0.62, "torreta": 0.78}

var estacion: Node3D = null
var camara: Camera3D = null
var arma := ""
var ficha: Dictionary = {}
var cargador := 0
var capacidad := 0
var reserva := 0
var _recarga_hasta := 0.0
var _ultimo := -10.0
var _malla: MeshInstance3D = null
var _retroceso := 0.0
var _voz: AudioStreamPlayer
var _sonidos: Dictionary = {}
# Donde se dibuja y contra que choca (ver la cabecera).
var capa_visual: int = ESTACION.CAPA_VISUAL
var mascara_rayo: int = ESTACION.CAPA | ESTACION.CAPA_BLANCO
var mascara_pared: int = ESTACION.CAPA
# Si deja cambiar de arma con 1/2/3/rueda (con la mochila abierta, no).
var cambia_armas := true
# Para los bancos: apuntar sin raton.
var fuerza_apuntar := false
# El FPS en su propio mundo, en el origen (fps/ViewModel.gd, `aparte`): en la
# superficie de un planeta, lejos del origen, si no tiembla.
var vm_aparte := false
var _mirilla: CanvasLayer = null
var _t_respira := 0.0
var _sway_antes := Vector2.ZERO
var _aliento := Ajustes.f("mira_aliento_s", ALIENTO_S)
var _cansado := 0.0
var _sin_correr_mio := false
# La semilla de los tiros (la sal la da el servidor) y la rafaga, como las
# lleva el servidor (Armas.tiroPiloto).
var _sal := 0
var _n := 0
var _calor := 0.0
var _calor_t := 0
# La patada de la vista que aun tiene que volver (rad, x a un lado, y arriba).
var _patada_vuelve := Vector2.ZERO
var reticula: CanvasLayer = null


func _ready() -> void:
	position = EN_MANO
	if camara:
		piloto = camara.get_parent()
		while piloto != null and not (piloto is CharacterBody3D):
			piloto = piloto.get_parent()
		vm = VIEWMODEL.new()
		vm.dueno = self
		vm.monta(camara, capa_visual, piloto, mascara_pared, vm_aparte)
	_voz = AudioStreamPlayer.new()
	_voz.volume_db = -6.0
	# La grabacion dura 1,2 s: el rifle dispara cada 0,12, y cada tiro no puede
	# cortar la cola del anterior.
	_voz.max_polyphony = 8
	add_child(_voz)
	for id in COLOR:
		_sonidos[id] = disparo(id)
	reticula = RETICULA.new()
	add_child(reticula)


func ahora() -> float:
	return Time.get_ticks_msec() / 1000.0


func recargando() -> bool:
	return ahora() < _recarga_hasta


func pon_estado(d: Dictionary) -> void:
	var nueva := str(d.get("arma", ""))
	ficha = d.get("ficha", {}) if d.get("ficha") is Dictionary else {}
	cargador = int(d.get("cargador", 0))
	capacidad = int(d.get("capacidad", 0))
	reserva = int(d.get("reserva", 0))
	var r := float(d.get("recargando", 0.0))
	if r > 0.0:
		_recarga_hasta = ahora() + r
	# La semilla de los tiros: la sal de esta visita y por donde va la cuenta.
	if d.has("sal"):
		_sal = int(d.get("sal", 0))
	if int(d.get("n", 0)) > _n:
		_n = int(d.get("n", 0))
	if nueva != arma:
		arma = nueva
		_monta_malla()


func modelo() -> String:
	return str(ficha.get("modelo", "Pistola"))


func _monta_malla() -> void:
	if _malla:
		_malla.queue_free()
		_malla = null
	if vm:
		vm.muestra_arma(arma)
		return
	if arma == "":
		return
	var nombre := "Masculino_Arma_" + modelo()
	if not _mallas.has(nombre):
		var n := (load(MODELO) as PackedScene).instantiate()
		var mi := n.find_child(nombre, true, false) as MeshInstance3D
		_mallas[nombre] = mi.mesh if mi else null
		n.free()
	if _mallas[nombre] == null:
		return
	_malla = MeshInstance3D.new()
	_malla.mesh = _mallas[nombre]
	_malla.layers = capa_visual
	_malla.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_malla)


func es_automatica() -> bool:
	return float(ficha.get("cadencia", 1.0)) < 0.2


# Intenta disparar. Devuelve si salio el disparo (predicho).
func dispara() -> bool:
	if arma == "" or cargador <= 0 or recargando():
		return false
	if ahora() - _ultimo < float(ficha.get("cadencia", 0.5)):
		return false
	_ultimo = ahora()
	cargador -= 1
	var o_g := camara.global_position
	var d_g := -camara.global_transform.basis.z
	# El cono de este tiro y su desviacion, con la semilla: lo mismo que
	# calculara el servidor (Armas.tiroPiloto), asi el rayo va donde ira.
	var e := estado_tiro()
	var ahora_ms := Time.get_ticks_msec()
	var calor := BALISTICA.calor_antes(ficha, _calor, _calor_t, ahora_ms)
	var ang := BALISTICA.dispersion(ficha, e["apunta"], e["mueve"], e["salto"], e["agacha"], calor)
	_calor = calor + float(ficha.get("calorTiro", 0.2))
	_calor_t = ahora_ms
	_n += 1
	var b := estacion.global_transform.basis
	var d_loc := (b.inverse() * d_g).normalized()
	var d_tiro := d_loc
	if _sal != 0:
		d_tiro = BALISTICA.desvia(d_loc, ang, BALISTICA.semilla(_sal, _n))
	var r := _mira_dir(o_g, (b * d_tiro).normalized())
	var fin: Vector3 = r["fin"]
	var av := _avatar_tercera()
	if av and av.has_method("retroceso"):
		av.retroceso()
	rayo(estacion, boca_global(), fin, COLOR.get(arma, Color.ORANGE), bool(r["choca"]), capa_visual)
	if vm:
		vm.dispara()
	else:
		fogonazo()
	_voz.stream = _sonidos.get(arma)
	_voz.pitch_scale = tono(arma)
	_voz.play()
	_retroceso = 1.0
	if reticula:
		reticula.dispara()
	NetworkManager.send_mano_dispara(estacion.to_local(o_g), d_loc, bool(e["apunta"]), {
		"n": _n, "lag": RETRASO_PINTADO_MS + NetworkManager.latencia_ms * 0.5,
		"mueve": snappedf(float(e["mueve"]), 0.01), "salto": bool(e["salto"])})
	_patea(bool(e["apunta"]), bool(e["agacha"]), calor)
	return true


## Como dispara ahora: con la mira, lo deprisa que va (0..1), si esta en el
## aire y si esta agachado. Lo mismo le dice al servidor.
func estado_tiro() -> Dictionary:
	var apunta: bool = vm != null and vm.apuntando and vm.ads() > 0.6
	var mueve := 0.0
	var salto := false
	var agacha := false
	if piloto and is_instance_valid(piloto):
		var cb := piloto as CharacterBody3D
		var arriba := cb.up_direction.normalized()
		var vy := cb.velocity.dot(arriba)
		var horiz := (cb.velocity - arriba * vy).length()
		mueve = clampf((horiz - 0.3) / 6.3, 0.0, 1.0)
		var suelo = piloto.get("_en_suelo")
		salto = not (bool(suelo) if suelo != null else cb.is_on_floor())
		agacha = bool(piloto.get("is_crouching"))
	return {"apunta": apunta, "mueve": mueve, "salto": salto, "agacha": agacha}


## El cono (rad) que tendria el siguiente tiro: para la cruz.
func cono_ahora() -> float:
	if arma == "" or ficha.is_empty():
		return 0.0
	var e := estado_tiro()
	var calor := BALISTICA.calor_antes(ficha, _calor, _calor_t, Time.get_ticks_msec())
	return BALISTICA.dispersion(ficha, e["apunta"], e["mueve"], e["salto"], e["agacha"], calor)


## La patada de la vista: sube (y un poco a un lado) de golpe; casi toda
## vuelve sola en _process. Con la rafaga caliente, sube algo mas.
func _patea(apunta: bool, agacha: bool, calor: float) -> void:
	if piloto == null or not is_instance_valid(piloto) or not ("pitch" in piloto):
		return
	var p: Array = PATADA.get(arma, [0.01, 0.004])
	var k := (0.6 if apunta else 1.0) * (0.75 if agacha else 1.0) * (1.0 + clampf(calor, 0.0, 1.5) * 0.35)
	var arriba := float(p[0]) * k * randf_range(0.85, 1.15)
	var lado := float(p[1]) * k * randf_range(-1.0, 1.0)
	piloto.pitch = clampf(piloto.pitch + arriba, deg_to_rad(-88.0), deg_to_rad(88.0))
	piloto.yaw -= lado
	piloto._update_rotations()
	_patada_vuelve += Vector2(-lado, arriba) * VUELVE


## Lo que el servidor dice de un tiro propio: acierto, a la cabeza o baja.
func marca(que: String) -> void:
	if reticula:
		reticula.marca(que)


# Lo que hay bajo la cruz: lo primero que cruza el rayo de la camara hasta el
# alcance del arma, como lo vera el servidor (tambien las minas y torretas,
# CAPA_BLANCO). {"fin": punto global, "choca": si dio en algo}.
func _mira() -> Dictionary:
	return _mira_dir(camara.global_position, -camara.global_transform.basis.z)


## Lo primero que cruza un rayo de `o_g` hacia `d_g` (global) hasta el alcance.
func _mira_dir(o_g: Vector3, d_g: Vector3) -> Dictionary:
	var alcance := float(ficha.get("alcance", 40.0))
	var q := PhysicsRayQueryParameters3D.create(o_g, o_g + d_g * alcance, mascara_rayo)
	if piloto is CollisionObject3D:
		q.exclude = [(piloto as CollisionObject3D).get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return {"fin": r["position"] if not r.is_empty() else o_g + d_g * alcance, "choca": not r.is_empty()}


func recarga() -> void:
	if arma == "" or recargando() or cargador >= capacidad or reserva <= 0:
		return
	NetworkManager.send_mano_recarga()
	_recarga_hasta = ahora() + float(ficha.get("recarga", 1.5))
	if vm:
		vm.recarga(float(ficha.get("recarga", 1.5)))


func boca_global() -> Vector3:
	var av := _avatar_tercera()
	if av:
		# En tercera persona los brazos del FPS no se ven: el rayo sale de la
		# boca del arma que empuña el propio cuerpo (AvatarPersonaje.gd)...
		var boca = av.boca_global() if av.has_method("boca_global") else null
		if boca is Vector3:
			return boca
		# ...o, si aun no la lleva, de la altura del pecho, un poco a la
		# derecha y hacia donde se apunta.
		var b := av.global_basis
		var dir := -camara.global_transform.basis.z
		return av.global_position + b.y.normalized() * 1.3 * b.y.length() + b.x.normalized() * 0.2 * b.x.length() + dir * 0.45
	if vm and vm.arma != "":
		return vm.boca_global()
	if _malla:
		return _malla.global_transform * BOCA.get(modelo(), Vector3(0, 0, -0.3))
	return global_position


## El cuerpo del piloto si esta en tercera persona (VistaTercera.gd, tecla P);
## si no, null.
func _avatar_tercera() -> Node3D:
	if piloto == null or not is_instance_valid(piloto):
		return null
	var vista = piloto.get("vista")
	if vista == null or not bool(vista.get("activa")):
		return null
	return vista.get("avatar") as Node3D


func fogonazo() -> void:
	var luz := OmniLight3D.new()
	luz.light_color = COLOR.get(arma, Color.ORANGE)
	luz.light_energy = 3.0
	luz.omni_range = 4.0
	luz.layers = capa_visual
	luz.light_cull_mask = capa_visual
	estacion.add_child(luz)
	luz.global_position = boca_global()
	var t := luz.create_tween()
	t.tween_property(luz, "light_energy", 0.0, 0.08)
	t.tween_callback(luz.queue_free)


# El rayo de un disparo, de `a` a `b` en global, que se apaga enseguida.
# Estatico: lo usa tambien la sesion para los disparos de los demas.
# `que`: en que acabo (lo dice el servidor: "persona", "pared", "suelo",
# "peligro"; "" = se predice): el impacto se ve distinto en cada cosa.
static func rayo(padre: Node3D, a: Vector3, b: Vector3, col: Color, chispa: bool, capa: int = ESTACION.CAPA_VISUAL,
		que: String = "") -> void:
	var largo := a.distance_to(b)
	if largo < 0.05:
		return
	# todo tiro pasa por aquí (propio, de otros, de guardias): los cavadores de dunas huyen
	if padre.is_inside_tree():
		padre.get_tree().call_group("cavadores_planeta", "tiro", a, b)
	var m := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.022
	cil.bottom_radius = 0.022
	cil.height = largo
	cil.radial_segments = 6
	cil.rings = 1
	m.mesh = cil
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 6.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.material_override = mat
	m.layers = capa
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(m)
	# El cilindro es vertical (Y): se tumba en la direccion del disparo.
	var dir := (b - a) / largo
	var eje_x := dir.cross(Vector3.UP) if absf(dir.y) < 0.95 else dir.cross(Vector3.RIGHT)
	m.global_transform = Transform3D(Basis(eje_x.normalized(), dir, eje_x.cross(dir).normalized()), (a + b) * 0.5)
	var t := m.create_tween()
	t.tween_property(mat, "albedo_color:a", 0.0, 0.16)
	t.tween_callback(m.queue_free)
	if chispa:
		var luz := OmniLight3D.new()
		luz.light_color = col
		luz.light_energy = 2.0
		luz.omni_range = 1.6
		luz.layers = capa
		luz.light_cull_mask = capa
		padre.add_child(luz)
		luz.global_position = b - dir * 0.1
		var t2 := luz.create_tween()
		t2.tween_property(luz, "light_energy", 0.0, 0.15)
		t2.tween_callback(luz.queue_free)
		impacto(padre, b - dir * 0.05, -dir, que, capa)


## Un tiro de otro de `a` a `b` (global) que pasa a menos de 1,6 m de la
## cabeza de quien mira por `camara` sin darle: se oye silbar desde donde pasa.
static func silba(padre: Node3D, camara: Camera3D, a: Vector3, b: Vector3) -> void:
	if camara == null:
		return
	var c := camara.global_position
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.01:
		return
	var k := clampf((c - a).dot(ab) / l2, 0.0, 1.0)
	var cerca := a + ab * k
	if cerca.distance_to(c) > 1.6 or k <= 0.0 or k >= 1.0:
		return
	var voz := AudioStreamPlayer3D.new()
	if _silbido == null:
		_silbido = sonido("silbido")
	voz.stream = _silbido
	voz.pitch_scale = randf_range(0.9, 1.15)
	voz.unit_size = 3.0
	voz.volume_db = -2.0
	padre.add_child(voz)
	voz.global_position = cerca
	voz.play()
	voz.finished.connect(voz.queue_free)


## Lo que salta donde da un disparo: chispas en el metal, polvo en el suelo
## y el hormigon, y un borboton oscuro en una persona.
static func impacto(padre: Node3D, donde: Vector3, normal: Vector3, que: String, capa: int) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.5
	p.local_coords = false
	p.direction = Vector3(0, 0, 1)
	var malla := SphereMesh.new()
	malla.radial_segments = 4
	malla.rings = 2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	malla.material = mat
	p.mesh = malla
	match que:
		"persona":
			p.amount = 14
			p.spread = 50.0
			p.initial_velocity_min = 1.0
			p.initial_velocity_max = 3.0
			p.gravity = Vector3(0, -6, 0)
			p.scale_amount_min = 0.03
			p.scale_amount_max = 0.07
			p.color = Color(0.45, 0.03, 0.02, 0.9)
		"suelo":
			p.amount = 18
			p.spread = 35.0
			p.lifetime = 1.1
			p.initial_velocity_min = 0.8
			p.initial_velocity_max = 2.4
			p.gravity = Vector3(0, -1.5, 0)
			p.damping_min = 1.5
			p.damping_max = 3.0
			p.scale_amount_min = 0.08
			p.scale_amount_max = 0.22
			p.color = Color(0.72, 0.6, 0.45, 0.55)
		_:
			# Pared, caja, torreta: chispas que rebotan.
			p.amount = 12
			p.spread = 60.0
			p.lifetime = 0.35
			p.initial_velocity_min = 3.0
			p.initial_velocity_max = 7.0
			p.gravity = Vector3(0, -9, 0)
			p.scale_amount_min = 0.012
			p.scale_amount_max = 0.025
			p.color = Color(1.0, 0.75, 0.35, 1.0)
			mat.emission_enabled = true
	p.layers = capa
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(p)
	var arriba := Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT
	p.global_transform = Transform3D(Basis.looking_at(-normal, arriba), donde)
	p.emitting = true
	p.finished.connect(p.queue_free)


func _process(delta: float) -> void:
	_recupera_patada(delta)
	_pinta_cruz()
	# En tercera persona, que el cuerpo lleve la misma arma (si se cambia de
	# cuerpo, el equipo se rehace sin ella).
	var av := _avatar_tercera()
	if av and av.get("equipo") != null and is_instance_valid(av.equipo):
		var quiere := modelo() if arma != "" else ""
		if str(av.equipo.arma_actual) != quiere:
			av.equipo.equipar_arma(quiere)
		# Y que la empuñe apuntando a lo que hay bajo la cruz (sigue el cabeceo).
		if arma != "" and camara:
			av.set("mira", _mira()["fin"])
	if vm:
		# El FPS: apuntar con el boton derecho, y como se mueve el piloto.
		var capturado := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		vm.apuntando = (fuerza_apuntar or (capturado and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
			or Gamepad.apunta()) and not recargando()
		if piloto:
			# En el marco del piloto: en un planeta la vertical no es la Y del
			# mundo, y is_on_floor() no se entera del relieve (no hay colision
			# debajo): lo dice _en_suelo.
			var cb := piloto as CharacterBody3D
			var arriba := cb.up_direction.normalized()
			var vy := cb.velocity.dot(arriba)
			var horiz := (cb.velocity - arriba * vy).length()
			var suelo = piloto.get("_en_suelo")
			vm.movimiento(Vector3(horiz, vy, 0.0), bool(suelo) if suelo != null else cb.is_on_floor(),
				bool(piloto.get("esprintando")))
		_mira_precision(delta)
		return
	# Retroceso: un golpe hacia atras y arriba que vuelve solo. Recarga: el
	# arma baja y gira mientras dura.
	_retroceso = move_toward(_retroceso, 0.0, delta * 9.0)
	var baja := 0.0
	if recargando():
		var total := float(ficha.get("recarga", 1.5))
		var f := 1.0 - (_recarga_hasta - ahora()) / maxf(total, 0.01)
		baja = sin(clampf(f, 0.0, 1.0) * PI)
	if _malla:
		_malla.visible = _avatar_tercera() == null
	position = EN_MANO + Vector3(0.0, -0.18 * baja, 0.06 * _retroceso)
	rotation = Vector3(0.12 * _retroceso - 0.5 * baja, 0.0, 0.6 * baja)


## La vista vuelve sola de la patada (un muelle rapido, como un arma real
## que se recoloca en el hombro).
func _recupera_patada(delta: float) -> void:
	if _patada_vuelve.length_squared() < 1e-10 or piloto == null or not is_instance_valid(piloto) or not ("pitch" in piloto):
		return
	var paso := _patada_vuelve * clampf(delta * 11.0, 0.0, 1.0)
	_patada_vuelve -= paso
	piloto.pitch = clampf(piloto.pitch - paso.y, deg_to_rad(-88.0), deg_to_rad(88.0))
	piloto.yaw += paso.x
	piloto._update_rotations()


## La cruz: abierta lo que da el cono de verdad; escondida con la mira del
## arma en el ojo, con la del rifle de precision, sin arma o en tercera persona.
func _pinta_cruz() -> void:
	if reticula == null:
		return
	var ver: bool = visible and arma != "" and _mirilla == null and _avatar_tercera() == null \
		and not (vm != null and vm.ads() > 0.6) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	reticula.visible_cruz = ver
	if not ver or camara == null:
		return
	# Del angulo a pixeles: la mitad de la altura de la pantalla es tan(fov/2).
	var alto := get_viewport().get_visible_rect().size.y
	reticula.radio_px = clampf(tan(cono_ahora()) / tan(deg_to_rad(camara.fov) * 0.5) * alto * 0.5, 2.0, 140.0)


# ------------------------------------------------------------
#  La mira del rifle de precision y la respiracion
# ------------------------------------------------------------

func con_mira() -> bool:
	return _mirilla != null


func _mira_precision(delta: float) -> void:
	var quiere: bool = arma == "rifle_precision" and vm.apuntando and vm.ads() > 0.92
	if quiere and _mirilla == null:
		_mirilla = MIRILLA.new()
		add_child(_mirilla)
		_sway_antes = Vector2.ZERO
		_t_respira = randf() * 10.0
		# Con la mira no se corre: Shift es contener el aliento.
		if piloto and "sin_correr" in piloto and not piloto.sin_correr:
			piloto.sin_correr = true
			_sin_correr_mio = true
	elif not quiere and _mirilla != null:
		_quita_mira()
	# En tercera persona el arma la lleva el cuerpo: los brazos del FPS, que
	# cuelgan de la camara, se verian flotando delante de ella.
	vm.visible = arma != "" and _mirilla == null and _avatar_tercera() == null
	# El aliento se recupera tambien fuera de la mira.
	var aguanta: bool = _mirilla != null and Teclas.pulsada(KEY_SHIFT) and _cansado <= 0.0 and _aliento > 0.0
	if aguanta:
		_aliento = maxf(0.0, _aliento - delta)
		if _aliento <= 0.0:
			_cansado = Ajustes.f("mira_cansado_s", CANSADO_S)
	else:
		_cansado = maxf(0.0, _cansado - delta)
		_aliento = minf(Ajustes.f("mira_aliento_s", ALIENTO_S), _aliento + delta * 0.8)
	if _mirilla == null:
		return
	_mirilla.aumento = 4.0 * vm.zoom_mult
	_mirilla.aliento = _aliento / Ajustes.f("mira_aliento_s", ALIENTO_S)
	_mirilla.aguantando = aguanta
	_mirilla.cansado = _cansado > 0.0
	# Respiracion: una figura de ocho lenta; contenida casi no se mueve, y
	# agotada tiembla el doble; andando, mas. Se le SUMA a la vista del piloto
	# lo que cambio desde el fotograma anterior: el jugador la corrige con el
	# raton, como con un rifle de verdad, y el disparo sale hacia donde mira.
	_t_respira += delta
	var amp := Ajustes.f("mira_respiracion", RESPIRA)
	if aguanta:
		amp *= 0.12
	elif _cansado > 0.0:
		amp *= 2.2
	if piloto and (piloto as CharacterBody3D).velocity.length() > 0.5:
		amp *= 2.0
	var s := Vector2(sin(_t_respira * 0.9) * amp, sin(_t_respira * 1.8 + 0.7) * amp * 0.6)
	var paso := s - _sway_antes
	_sway_antes = s
	if piloto and "yaw" in piloto:
		piloto.yaw += paso.x
		piloto.pitch = clampf(piloto.pitch + paso.y, deg_to_rad(-88.0), deg_to_rad(88.0))
		piloto._update_rotations()


func _quita_mira() -> void:
	if _mirilla:
		_mirilla.queue_free()
		_mirilla = null
	if vm:
		vm.zoom_mult = 1.0
	if _sin_correr_mio and is_instance_valid(piloto):
		piloto.sin_correr = false
	_sin_correr_mio = false


func _exit_tree() -> void:
	if _mirilla:
		_quita_mira()


# El FPS cuelga de la camara, no de aqui: se va con el arma. (No en
# _exit_tree: la vista en tercera persona saca la camara del arbol y la vuelve
# a poner.)
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and vm and is_instance_valid(vm):
		vm.libera()


func _unhandled_input(ev: InputEvent) -> void:
	if not cambia_armas or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if _mirilla != null:
			# Con la mira, la rueda es el aumento: x4 o x8.
			vm.zoom_mult = 2.0 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		else:
			cambia_arma(1 if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		get_viewport().set_input_as_handled()
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode >= KEY_1 and ev.keycode <= KEY_4:
		var lista := armas_llevadas()
		var k := int(ev.keycode - KEY_1)
		if k < lista.size():
			equipa(str(lista[k]))
			get_viewport().set_input_as_handled()


## Las armas que lleva (la de la mano y las de la mochila), en ORDEN.
func armas_llevadas() -> Array:
	var hay := {}
	if arma != "":
		hay[arma] = true
	for h in NetworkManager.inventario.get("huecos", []):
		if h is Dictionary and str(NetworkManager.catalogo_objetos.get(str(h.get("id", "")), {}).get("tipo", "")) == "arma":
			hay[str(h.get("id", ""))] = true
	var out := []
	for id in ORDEN:
		if hay.has(id):
			out.append(id)
	for id in hay:
		if not out.has(id):
			out.append(id)
	return out


func cambia_arma(paso: int) -> void:
	var lista := armas_llevadas()
	if lista.size() < 2:
		return
	var i := lista.find(arma)
	equipa(str(lista[(i + paso + lista.size()) % lista.size()]))


## Pide al servidor que ponga en la mano el arma `id` de la mochila.
func equipa(id: String) -> void:
	if id == arma or recargando():
		return
	var huecos: Array = NetworkManager.inventario.get("huecos", [])
	for i in huecos.size():
		if huecos[i] is Dictionary and str(huecos[i].get("id", "")) == id:
			NetworkManager.send_inv_equipa(i)
			return


# ------------------------------------------------------------
#  Sonido: sintetizado, como los interruptores de ShipAudio
# ------------------------------------------------------------

# El sonido de un disparo del arma `id` (la grabacion; si faltase, el sintetizado).
static func disparo(id: String) -> AudioStream:
	if ResourceLoader.exists(DISPARO):
		return load(DISPARO)
	return sonido(id)


# El tono de un disparo: el del arma, con un poco de variacion para que una
# rafaga no suene a la misma muestra repetida.
static func tono(id: String) -> float:
	return float(TONO.get(id, 1.0)) * randf_range(0.96, 1.04)


static func sonido(id: String) -> AudioStreamWAV:
	var fs := 22050
	# Tambien los de los peligros de la estacion (PeligrosEstacion.gd).
	var dur: float = {"pistola_ligera": 0.22, "blaster": 0.3, "rifle_pulsos": 0.1, "torreta": 0.14,
		"arco": 1.3, "mina_pita": 0.06, "explosion": 1.4, "geiger": 0.012, "acierto": 0.07, "baja": 0.35,
		"silbido": 0.32}.get(id, 0.2)
	var n := int(fs * dur)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	var semilla := 12345
	var fase := 0.0
	for i in n:
		var t := float(i) / fs
		semilla = (semilla * 1103515245 + 12345) & 0x7fffffff
		var ruido := float(semilla) / 0x7fffffff * 2.0 - 1.0
		var v := 0.0
		match id:
			"blaster":
				# "Piu": un tono que cae deprisa, con algo de ruido.
				fase += TAU * lerpf(1400.0, 180.0, pow(t / dur, 0.5)) / fs
				v = sin(fase) * exp(-t * 9.0) * 0.8 + ruido * exp(-t * 40.0) * 0.3
			"rifle_pulsos":
				fase += TAU * 900.0 / fs
				v = (1.0 if sin(fase) > 0.0 else -1.0) * exp(-t * 45.0) * 0.4 + ruido * exp(-t * 60.0) * 0.5
			"torreta":
				# Zumbido electrico corto, mas aspero que el de las armas de mano.
				fase += TAU * lerpf(700.0, 300.0, t / dur) / fs
				v = (1.0 if sin(fase) > 0.0 else -1.0) * exp(-t * 25.0) * 0.35 + ruido * exp(-t * 50.0) * 0.4
			"arco":
				# Crepitar: rafagas de ruido a golpes irregulares y un zumbido
				# de 100 Hz debajo. Se repite en bucle mientras chasquea.
				fase += TAU * 100.0 / fs
				var golpe := 1.0 if sin(t * 173.0) * sin(t * 61.0) > 0.35 else 0.15
				v = ruido * golpe * 0.55 + sin(fase) * 0.25
			"mina_pita":
				fase += TAU * 2100.0 / fs
				v = sin(fase) * 0.5
			"explosion":
				# Un golpe de ruido que se apaga, con el grave debajo.
				fase += TAU * lerpf(90.0, 35.0, t / dur) / fs
				v = ruido * exp(-t * 4.0) * 0.8 + sin(fase) * exp(-t * 3.0) * 0.7
			"geiger":
				v = ruido * 0.9
			"acierto":
				# El "tic" de un acierto: seco y agudo.
				fase += TAU * 2600.0 / fs
				v = sin(fase) * exp(-t * 60.0) * 0.6 + ruido * exp(-t * 120.0) * 0.2
			"baja":
				# Una baja: dos tonos que bajan, mas graves.
				fase += TAU * (900.0 if t < 0.09 else 600.0) / fs
				v = sin(fase) * exp(-(t if t < 0.09 else t - 0.09) * 18.0) * 0.5
			"silbido":
				# Un tiro que pasa rozando: un zumbido que sube y cae de golpe
				# (efecto Doppler) con aire alrededor.
				var f := t / dur
				fase += TAU * lerpf(1900.0, 700.0, f * f) / fs
				var env := sin(clampf(f, 0.0, 1.0) * PI) * exp(-maxf(0.0, f - 0.5) * 6.0)
				v = (sin(fase) * 0.35 + ruido * 0.45) * env
			_:
				# Chasquido seco y un golpe grave debajo.
				fase += TAU * lerpf(220.0, 70.0, t / dur) / fs
				v = ruido * exp(-t * 30.0) * 0.7 + sin(fase) * exp(-t * 18.0) * 0.6
		var s := int(clampf(v, -1.0, 1.0) * 32000.0)
		datos.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = fs
	w.data = datos
	return w
