extends Node3D
## Lo que se VE y se OYE de un combate: rafagas de laser, impactos,
## explosiones y misiles guiados.
##
## El servidor decide quien pega, cuanto y cuando (server.js, misiles.js);
## esto solo lo cuenta con la mayor contundencia posible. La referencia la
## dio el jugador: la recreativa de Star Wars Battle Pod -laseres gruesos
## que se ven viajar, fogonazos, restos volando, humo de misiles-.
##
## Tres cosas que conviene saber antes de tocarlo:
##  - Cada disparo del servidor (uno por segundo) se dibuja como una RAFAGA
##    de tres proyectiles. El daño es el mismo; lo que cambia es que se
##    lee como fuego de caza y no como un rayo de minero.
##  - El impacto del laser se ve cuando el proyectil LLEGA, no cuando llega
##    el mensaje: el escudo del blanco destella con el golpe.
##  - El misil de verdad lo vuela el servidor. Aqui se sigue su posicion y
##    se le suma el SERPENTEO, un vaiven lateral que se apaga al acercarse
##    al blanco -asi el zigzag no puede hacerle fallar-. El impacto lo
##    decide `s_missile_hit`: al llegar, el misil se clava en la nave tal
##    como se dibuja y revienta ahi.

const EstelaHumo = preload("res://scripts/EstelaHumo.gd")

# Colores por encima de 1: el glow del entorno (Main.tscn, umbral 0,95)
# los hace brillar. Rojo para los tuyos, como en la recreativa; verde para
# el fuego ajeno.
const COL_PROPIO := Color(4.0, 0.45, 0.3)
const COL_AJENO := Color(0.5, 4.0, 0.7)
# Las torretas de la IA de a bordo (server/torretas.js): ambar, para que el
# piloto distinga sus tiros de los de la IA.
const COL_TORRETA := Color(4.0, 2.2, 0.35)
const COL_ESCUDO := Color(0.6, 1.8, 4.0)
const COL_FUEGO := Color(4.0, 1.6, 0.35)

const VEL_LASER := 420.0      # m/s del proyectil dibujado
const RAFAGA := 3             # proyectiles por disparo del servidor
const RAFAGA_DT := 0.075      # s entre proyectiles de la rafaga
const FALLO_SIGUE := 0.6      # s que un proyectil fallado sigue de largo

const SERPENTEO_AMP := 5.5    # m de vaiven lateral del misil
const SERPENTEO_W1 := 6.2     # rad/s del vaiven horizontal
const SERPENTEO_W2 := 4.1     # rad/s del vertical

var main: Node = null         # MainManager: naves activas y piloto local
var hud: Node = null          # CombateHUD: marcas de impacto y avisos

var _proyectiles: Array = []
var _pendientes: Array = []   # proyectiles de rafaga que aun no han salido
var _misiles: Dictionary = {} # id -> estado del misil dibujado
var _restos: Array = []       # trozos que salen volando de una explosion

var _sacude := 0.0            # fuerza de la sacudida de camara, 0..1
var _cam_sacudida: Camera3D = null

# Recursos compartidos: se crean una vez.
var _malla_laser: CylinderMesh
var _malla_nucleo: CylinderMesh
var _malla_bola: SphereMesh
var _malla_anillo: TorusMesh
var _sonidos: Dictionary = {}
# Sonidos de archivo que elige el usuario. Si alguno falta, se usa el
# sintetizado de siempre (_sintetiza).
const SONIDO_LASER := "res://assets/sonido/laser_blaster_corto.mp3"
const SONIDO_MISIL_PROPIO := "res://assets/sonido/tracking_missile.mp3"
const SONIDO_MISIL_ENTRANTE := "res://assets/sonido/scify_misile_incomin.mp3"
# La alarma de misil entrante: una sola a la vez, aunque lancen una salva.
var _alarma_misil: AudioStreamPlayer
const BUS := "Combate"


func _ready() -> void:
	_malla_laser = CylinderMesh.new()
	_malla_laser.top_radius = 0.38
	_malla_laser.bottom_radius = 0.38
	_malla_laser.height = 9.0
	_malla_laser.radial_segments = 8
	_malla_laser.rings = 1
	_malla_nucleo = CylinderMesh.new()
	_malla_nucleo.top_radius = 0.14
	_malla_nucleo.bottom_radius = 0.14
	_malla_nucleo.height = 8.0
	_malla_nucleo.radial_segments = 6
	_malla_nucleo.rings = 1
	_malla_bola = SphereMesh.new()
	_malla_bola.radius = 0.5
	_malla_bola.height = 1.0
	_malla_bola.radial_segments = 16
	_malla_bola.rings = 8
	_malla_anillo = TorusMesh.new()
	_malla_anillo.inner_radius = 0.965
	_malla_anillo.outer_radius = 1.0
	_malla_anillo.rings = 48
	_malla_anillo.ring_segments = 4
	for id in ["laser", "misil", "explosion", "impacto", "escudo"]:
		_sonidos[id] = _sintetiza(id)
	var laser := _archivo(SONIDO_LASER)
	if laser:
		_sonidos["laser"] = laser
	var propio := _archivo(SONIDO_MISIL_PROPIO)
	_sonidos["misil_propio"] = propio if propio else _sonidos["misil"]
	_crea_bus()
	_alarma_misil = AudioStreamPlayer.new()
	_alarma_misil.stream = _archivo(SONIDO_MISIL_ENTRANTE)
	# Baja: el archivo viene muy fuerte de origen y tapaba a la IA.
	_alarma_misil.volume_db = -15.0
	_alarma_misil.bus = BUS
	add_child(_alarma_misil)


## Todo el ruido del combate va a su bus, para que la IA de la nave
## (IANave.gd) lo pueda bajar mientras habla.
func _crea_bus() -> void:
	if AudioServer.get_bus_index(BUS) != -1:
		return
	var idx := AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, BUS)
	AudioServer.set_bus_send(idx, "Master")


## Un sonido de assets/sonido, o null si no esta (o no esta importado).
func _archivo(ruta: String) -> AudioStream:
	if ResourceLoader.exists(ruta):
		return load(ruta) as AudioStream
	return null


# ============================================================
#  LASER
# ============================================================

## Un disparo del servidor, dibujado como rafaga. `danio` 0 es un fallo
## (los NPC fallan a veces, npc_ai.js): los proyectiles pasan de largo.
func rafaga(atacante: Node3D, objetivo: Node3D, danio: float, escudo_restante: float, atacante_id: String) -> void:
	if not is_instance_valid(atacante) or not is_instance_valid(objetivo):
		return
	var propio: bool = main != null and atacante_id == NetworkManager.local_player_id
	var color := COL_PROPIO if propio else COL_AJENO
	var acierto := danio > 0.0
	# Un fallo apunta a un punto al lado de la nave, siempre el mismo para
	# toda la rafaga: se ve como una pasada que roza.
	var fallo := Vector3.ZERO
	if not acierto:
		fallo = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(9.0, 16.0)
	for i in RAFAGA:
		_pendientes.append({
			"sale": i * RAFAGA_DT,
			"atacante": atacante, "objetivo": objetivo,
			"color": color, "acierto": acierto, "fallo": fallo,
			# El numero de daño y la marca, una vez por rafaga: con el
			# primer proyectil que llega.
			"cuenta": i == 0, "danio": danio, "escudo": escudo_restante,
			"propio": propio, "lado": i % 2,
		})


func _sale_proyectil(d: Dictionary) -> void:
	# Sin tipo: si la nave ya no existe, asignarla a una variable tipada
	# revienta ("previously freed instance"); asi se mira con is_instance_valid.
	var atacante = d["atacante"]
	if not is_instance_valid(atacante) or not is_instance_valid(d["objetivo"]):
		return
	var origen := _boca_canon(atacante, d["lado"])
	var nodo := Node3D.new()
	nodo.top_level = true
	add_child(nodo)
	var cuerpo := MeshInstance3D.new()
	cuerpo.mesh = _malla_laser
	cuerpo.material_override = _mat_brillo(Color(d["color"].r, d["color"].g, d["color"].b, 0.55))
	cuerpo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nodo.add_child(cuerpo)
	var nucleo := MeshInstance3D.new()
	nucleo.mesh = _malla_nucleo
	nucleo.material_override = _mat_brillo(Color(4.0, 3.6, 3.2, 1.0))
	nucleo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nodo.add_child(nucleo)
	nodo.global_position = origen
	_fogonazo(origen, d["color"])
	_suena("laser", origen, -4.0 if d["propio"] else -9.0, randf_range(0.93, 1.07))
	d["nodo"] = nodo
	d["pos"] = origen
	d["t"] = 0.0
	d["llegado"] = false
	_proyectiles.append(d)


func _boca_canon(nave: Node3D, lado: int) -> Vector3:
	var canon = nave.get("cannon_left") if lado == 0 else nave.get("cannon_right")
	if canon is Node3D and is_instance_valid(canon):
		return canon.global_position
	return nave.global_position


func _avanza_proyectiles(delta: float) -> void:
	for i in range(_pendientes.size() - 1, -1, -1):
		var p: Dictionary = _pendientes[i]
		p["sale"] -= delta
		if p["sale"] <= 0.0:
			_pendientes.remove_at(i)
			_sale_proyectil(p)

	for i in range(_proyectiles.size() - 1, -1, -1):
		var p: Dictionary = _proyectiles[i]
		var nodo = p["nodo"]
		p["t"] += delta
		var fin := false
		if p["llegado"]:
			# Fallado: sigue recto hasta perderse.
			p["pos"] += p["dir"] * VEL_LASER * delta
			fin = p["t"] > FALLO_SIGUE
		else:
			var obj = p["objetivo"]
			var destino: Vector3 = p.get("destino", p["pos"])
			if is_instance_valid(obj):
				destino = obj.global_position + p["fallo"]
				p["destino"] = destino
			var hacia: Vector3 = destino - p["pos"]
			var dist := hacia.length()
			var paso := VEL_LASER * delta
			p["dir"] = hacia / dist if dist > 0.001 else Vector3.FORWARD
			if dist <= paso or p["t"] > 3.0:
				p["pos"] = destino
				if p["acierto"]:
					_impacto_laser(p)
					fin = true
				else:
					p["llegado"] = true
					p["t"] = 0.0
			else:
				p["pos"] += p["dir"] * paso
		if fin or not is_instance_valid(nodo):
			if is_instance_valid(nodo):
				nodo.queue_free()
			_proyectiles.remove_at(i)
			continue
		# Grosor minimo en pantalla: a trescientos metros un proyectil de
		# verdad es un pixel, y en la recreativa se ven gordos a cualquier
		# distancia. Se engorda solo de ancho, el largo queda.
		var grueso := _escala_lejos(p["pos"], 90.0)
		nodo.global_transform = Transform3D(_base_con_y(p["dir"]).scaled_local(Vector3(grueso, 1.0, grueso)), p["pos"])


func _impacto_laser(p: Dictionary) -> void:
	var obj = p["objetivo"]
	var punto: Vector3 = p["pos"]
	# Un poco antes de la nave, del lado del que vino el disparo: los
	# chispazos quedan en la piel y no dentro del casco.
	var sobre: Vector3 = punto - p["dir"] * 3.0
	_golpe_en(obj, sobre, p["escudo"] > 0.0)
	if p["cuenta"]:
		_cuenta_golpe(obj, p["danio"], p["propio"], false)


## Lo que se ve al pegar un proyectil en `sobre`: el escudo que destella o,
## sin escudo, el metal que salta.
func _golpe_en(obj, sobre: Vector3, con_escudo: bool) -> void:
	if con_escudo:
		if is_instance_valid(obj) and obj.has_method("trigger_shield_hit"):
			obj.trigger_shield_hit()
		_chispas(sobre, COL_ESCUDO, 24, 28.0, 0.4)
		_bola(sobre, Color(0.8, 1.6, 4.0, 0.6), 0.6, 3.2, 0.2)
		_luz(sobre, Color(0.4, 0.7, 1.0), 10.0, 18.0, 0.18)
		_suena("escudo", sobre, -8.0, randf_range(0.9, 1.1))
	else:
		# Sin escudo el golpe es en el metal: chispas naranjas, una
		# llamarada corta y, a veces, un trozo de chapa.
		_chispas(sobre, COL_FUEGO, 36, 38.0, 0.6)
		_bola(sobre, Color(4.0, 1.8, 0.4, 0.9), 0.8, 4.5, 0.3)
		_luz(sobre, Color(1.0, 0.55, 0.2), 14.0, 20.0, 0.22)
		if randf() < 0.35:
			_lanza_restos(sobre, 2, 0.35, 18.0, false)
		_suena("impacto", sobre, -6.0, randf_range(0.9, 1.1))


# ============================================================
#  CAÑONES APUNTADOS (Canones.gd, server/disparos.js)
# ============================================================

var _balas: Dictionary = {}   # clave -> proyectil dibujado


## El proyectil propio, al pulsar: sin esperar al servidor.
func disparo_propio(o: Vector3, d: Vector3, v: float, vida: float, cseq: int) -> void:
	_nueva_bala("c%d" % cseq, o, d, v, vida, COL_PROPIO)
	_fogonazo(o, COL_PROPIO)
	_suena("laser", o, -7.0, randf_range(1.05, 1.2))


## El eco de un disparo (s_disparo). El propio ya esta dibujado; el ajeno
## sale del cañon de su nave TAL COMO SE DIBUJA, con la direccion del
## servidor.
func disparo(d: Dictionary) -> void:
	var atacante_id := str(d.get("attackerId", ""))
	# Los de las torretas de la IA salen del servidor tambien para el propio
	# piloto (no los dibujo el al pulsar nada).
	var torreta := str(d.get("torreta", ""))
	if atacante_id == NetworkManager.local_player_id and torreta == "":
		return
	var dir := Vector3(d.get("dx", 0.0), d.get("dy", 0.0), d.get("dz", 1.0)).normalized()
	var o := _a_mundo(Vector3(d.get("x", 0.0), d.get("y", 0.0), d.get("z", 0.0)))
	var atacante: Node3D = _nave(atacante_id)
	var color := COL_TORRETA if torreta != "" else COL_AJENO
	if is_instance_valid(atacante):
		var tn := TorretasNave.de(atacante) if torreta != "" else null
		o = tn.boca(torreta) if tn != null else _boca_canon(atacante, randi() % 2)
	_nueva_bala("s" + str(d.get("id", "")), o, dir, float(d.get("v", 320.0)), float(d.get("vida", 1.4)), color)
	_fogonazo(o, color)
	if torreta != "":
		# Mas grave y seco que el cañon del morro: es otra arma.
		_suena("laser", o, -9.0 if atacante_id == NetworkManager.local_player_id else -12.0, randf_range(0.62, 0.7))
	else:
		_suena("laser", o, -12.0, randf_range(0.8, 0.95))


func disparo_impacto(d: Dictionary) -> void:
	var propio := str(d.get("attackerId", "")) == NetworkManager.local_player_id
	# Las de las torretas se dibujaron con la clave del servidor.
	var de_torreta := str(d.get("torreta", "")) != ""
	var clave := ("c%d" % int(d.get("cseq", 0))) if (propio and not de_torreta) else ("s" + str(d.get("id", "")))
	var obj: Node3D = _nave(str(d.get("targetId", "")))
	var dir := Vector3.ZERO
	if _balas.has(clave):
		dir = _balas[clave]["dir"]
		_quita_bala(clave)
	if not is_instance_valid(obj):
		return
	if dir == Vector3.ZERO:
		var atacante: Node3D = _nave(str(d.get("attackerId", "")))
		dir = (obj.global_position - atacante.global_position).normalized() if is_instance_valid(atacante) else Vector3.FORWARD
	_golpe_en(obj, obj.global_position - dir * 3.0, float(d.get("targetShield", 0.0)) > 0.0)
	_cuenta_golpe(obj, float(d.get("damage", 0.0)), propio, false)


## El servidor no acepto un disparo propio (s_disparo_rechazado): fuera
## el proyectil que se dibujo al pulsar.
func disparo_rechazado(cseq: int, _motivo: String) -> void:
	var clave := "c%d" % cseq
	if _balas.has(clave):
		_quita_bala(clave)


func _nueva_bala(clave: String, o: Vector3, d: Vector3, v: float, vida: float, color: Color) -> void:
	var nodo := Node3D.new()
	nodo.top_level = true
	add_child(nodo)
	var cuerpo := MeshInstance3D.new()
	cuerpo.mesh = _malla_laser
	cuerpo.material_override = _mat_brillo(Color(color.r, color.g, color.b, 0.55))
	cuerpo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nodo.add_child(cuerpo)
	var nucleo := MeshInstance3D.new()
	nucleo.mesh = _malla_nucleo
	nucleo.material_override = _mat_brillo(Color(4.0, 3.6, 3.2, 1.0))
	nucleo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nodo.add_child(nucleo)
	nodo.global_transform = Transform3D(_base_con_y(d), o)
	if _balas.has(clave):
		_quita_bala(clave)
	_balas[clave] = {"nodo": nodo, "pos": o, "dir": d.normalized(), "v": v, "t": 0.0, "vida": vida}


func _quita_bala(clave: String) -> void:
	var b: Dictionary = _balas[clave]
	if is_instance_valid(b["nodo"]):
		b["nodo"].queue_free()
	_balas.erase(clave)


func _avanza_balas(delta: float) -> void:
	for clave in _balas.keys():
		var b: Dictionary = _balas[clave]
		b["t"] += delta
		if b["t"] >= b["vida"] or not is_instance_valid(b["nodo"]):
			_quita_bala(clave)
			continue
		b["pos"] += b["dir"] * b["v"] * delta
		var grueso := _escala_lejos(b["pos"], 90.0)
		b["nodo"].global_transform = Transform3D(_base_con_y(b["dir"]).scaled_local(Vector3(grueso, 1.0, grueso)), b["pos"])


# ============================================================
#  MISILES
# ============================================================

func misil_lanzado(d: Dictionary) -> void:
	var id := str(d.get("id", ""))
	if id == "" or _misiles.has(id):
		return
	var pos_srv := _a_mundo(Vector3(d.get("x", 0.0), d.get("y", 0.0), d.get("z", 0.0)))
	var vel := Vector3(d.get("vx", 0.0), d.get("vy", 0.0), d.get("vz", 0.0))
	var atacante: Node3D = _nave(str(d.get("attackerId", "")))
	# Sale de la nave TAL COMO SE DIBUJA -que va un pelo por detras del
	# servidor- y en unos fotogramas se funde con la trayectoria de verdad.
	var inicio := atacante.global_position if is_instance_valid(atacante) else pos_srv
	var semilla := int(d.get("semilla", 0))
	var raiz := _cuerpo_misil()
	add_child(raiz)
	raiz.global_position = inicio
	var estela := EstelaHumo.new()
	add_child(estela)
	var propio := str(d.get("attackerId", "")) == NetworkManager.local_player_id
	_misiles[id] = {
		"nodo": raiz, "estela": estela,
		"srv": pos_srv, "vel": vel, "t_srv": _ahora(),
		"base": inicio, "vis": inicio,
		"objetivo_id": str(d.get("targetId", "")),
		"f1": float(semilla % 1000) / 1000.0 * TAU,
		"f2": float((semilla / 1000) % 1000) / 1000.0 * TAU,
		"t": 0.0, "propio": propio,
	}
	_fogonazo(inicio, COL_FUEGO)
	if propio:
		# El nuestro suena pegado al misil: se oye alejarse hacia el blanco.
		_suena_en("misil_propio", raiz, -2.0, randf_range(0.97, 1.03))
	else:
		_suena("misil", inicio, -3.0, randf_range(0.95, 1.05))
		# Y si viene a por nosotros, la alarma de cabina.
		if str(d.get("targetId", "")) == NetworkManager.local_player_id and _alarma_misil.stream 				and not _alarma_misil.playing:
			_alarma_misil.play()


## Las posiciones de verdad, diez veces por segundo (`misiles` de
## s_world_state). Un misil que llega aqui sin haberse anunciado -porque
## el piloto entro al sistema con el misil ya en el aire- se da de alta.
func misiles_estado(lista: Array) -> void:
	var ahora := _ahora()
	for m in lista:
		var id := str(m.get("id", ""))
		if not _misiles.has(id):
			misil_lanzado({"id": id, "x": m.get("x", 0.0), "y": m.get("y", 0.0), "z": m.get("z", 0.0),
				"vx": m.get("vx", 0.0), "vy": m.get("vy", 0.0), "vz": m.get("vz", 0.0),
				"targetId": m.get("targetId", ""), "semilla": hash(id)})
			if _misiles.has(id):
				_misiles[id]["base"] = _misiles[id]["srv"]
			continue
		var e: Dictionary = _misiles[id]
		e["srv"] = _a_mundo(Vector3(m.get("x", 0.0), m.get("y", 0.0), m.get("z", 0.0)))
		e["vel"] = Vector3(m.get("vx", 0.0), m.get("vy", 0.0), m.get("vz", 0.0))
		e["t_srv"] = ahora


func misil_impacto(d: Dictionary) -> void:
	var id := str(d.get("id", ""))
	var obj: Node3D = _nave(str(d.get("targetId", "")))
	var punto := _a_mundo(Vector3(d.get("x", 0.0), d.get("y", 0.0), d.get("z", 0.0)))
	if is_instance_valid(obj):
		# Donde se DIBUJA la nave, no donde la tiene el servidor: si no, la
		# explosion sale a unos metros del casco.
		punto = obj.global_position
	if _misiles.has(id):
		var e: Dictionary = _misiles[id]
		var desde: Vector3 = e["vis"]
		# El ultimo tramo, hasta la piel de la nave.
		if is_instance_valid(e["estela"]):
			e["estela"].agrega(punto, 0.03)
		var dir := (punto - desde).normalized() if desde.distance_to(punto) > 0.1 else Vector3.UP
		punto = punto - dir * 2.0
		_quita_misil(id)
	var escudo := float(d.get("targetShield", 0.0))
	explosion(punto, 0.9 if escudo > 0.0 else 1.1, false)
	if escudo > 0.0 and is_instance_valid(obj) and obj.has_method("trigger_shield_hit"):
		obj.trigger_shield_hit()
	_cuenta_golpe(obj, float(d.get("damage", 0.0)), str(d.get("attackerId", "")) == NetworkManager.local_player_id, true)


func misil_perdido(d: Dictionary) -> void:
	var id := str(d.get("id", ""))
	if not _misiles.has(id):
		return
	var e: Dictionary = _misiles[id]
	# Sin combustible o sin blanco: se autodestruye, pequeño.
	var donde: Vector3 = e["vis"]
	_quita_misil(id)
	explosion(donde, 0.4, false)


## Los misiles que van a por `id`, con su posicion dibujada. Para el aviso
## de misil entrante del HUD.
func misiles_contra(id: String) -> Array:
	var out: Array = []
	for m in _misiles.values():
		if m["objetivo_id"] == id:
			out.append(m["vis"])
	return out


## Al cambiar de sistema: fuera todo lo que estuviera en el aire.
func limpia() -> void:
	for id in _misiles.keys():
		_quita_misil(id)
	for p in _proyectiles:
		if is_instance_valid(p["nodo"]):
			p["nodo"].queue_free()
	_proyectiles.clear()
	_pendientes.clear()
	for clave in _balas.keys():
		_quita_bala(clave)


func _quita_misil(id: String) -> void:
	var e: Dictionary = _misiles[id]
	if is_instance_valid(e["nodo"]):
		e["nodo"].queue_free()
	if is_instance_valid(e["estela"]):
		e["estela"].suelta()
	_misiles.erase(id)


func _avanza_misiles(delta: float) -> void:
	var ahora := _ahora()
	for id in _misiles.keys():
		var e: Dictionary = _misiles[id]
		e["t"] += delta
		# Donde esta AHORA segun el servidor: la ultima posicion mas lo que
		# ha volado desde entonces (como mucho un cuarto de segundo: si se
		# pierde un paquete, mejor quedarse que salir disparado).
		var vuelo: float = clampf(ahora - e["t_srv"], 0.0, 0.25)
		var srv: Vector3 = e["srv"] + e["vel"] * vuelo
		var base: Vector3 = e["base"]
		base = base.lerp(srv, 1.0 - exp(-7.0 * delta))
		var obj: Node3D = _nave(e["objetivo_id"])
		var dist_obj := 1e9
		if is_instance_valid(obj):
			var hasta: Vector3 = obj.global_position - base
			dist_obj = hasta.length()
			# La nave se dibuja interpolada, un poco por detras del servidor:
			# el misil podria adelantarla antes de que llegue el impacto. Se
			# queda pegado a su cola, a tres metros, esperando el aviso.
			if dist_obj < 3.0:
				base = obj.global_position - hasta.normalized() * 3.0
				dist_obj = 3.0
		e["base"] = base

		# El serpenteo: dos senos en los ejes laterales del rumbo, con su
		# fase de la semilla del servidor. Entra suave al salir del tubo y
		# se apaga en los ultimos cien metros.
		var rumbo: Vector3 = e["vel"].normalized() if e["vel"].length() > 1.0 else Vector3.FORWARD
		var ref := Vector3.UP if absf(rumbo.y) < 0.95 else Vector3.RIGHT
		var der := rumbo.cross(ref).normalized()
		var arr := der.cross(rumbo).normalized()
		var t: float = e["t"]
		# Y va con la velocidad: recien salido el misil va despacio, y cinco
		# metros de vaiven a 35 m/s no son un serpenteo, son un rizo.
		var rapidez: float = e["vel"].length()
		var amp := SERPENTEO_AMP * clampf(t / 0.8, 0.0, 1.0) * clampf(dist_obj / 100.0, 0.0, 1.0) 			* clampf(rapidez / 130.0, 0.2, 1.0)
		var vis := base + der * sin(t * SERPENTEO_W1 + e["f1"]) * amp \
			+ arr * sin(t * SERPENTEO_W2 + e["f2"]) * amp * 0.7

		var nodo = e["nodo"]
		if is_instance_valid(nodo):
			var mov: Vector3 = vis - e["vis"]
			var frente := mov.normalized() if mov.length() > 0.01 else rumbo
			nodo.global_transform = Transform3D(_base_con_y(frente), vis)
			# El parpadeo de la tobera.
			var llama = nodo.get_node_or_null("Tobera/Llama")
			if llama:
				llama.scale = Vector3(1.0, randf_range(0.8, 1.35), 1.0)
			# El resplandor de la tobera, que no baja de un tamaño en
			# pantalla: de lejos es lo que se ve del misil.
			var brillo = nodo.get_node_or_null("Brillo")
			if brillo:
				brillo.scale = Vector3.ONE * _escala_lejos(vis, 50.0) * randf_range(0.85, 1.15)
		e["vis"] = vis
		var estela = e["estela"]
		if is_instance_valid(estela) and is_instance_valid(nodo):
			estela.agrega(vis - nodo.global_transform.basis.y * 0.9, delta)


## El misil: cuerpo, aletas, tobera encendida y su luz. El eje +Y es la
## proa (como el cilindro de Godot), y se orienta con `_base_con_y`.
func _cuerpo_misil() -> Node3D:
	var raiz := Node3D.new()
	raiz.top_level = true
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.72, 0.73, 0.76)
	metal.metallic = 0.7
	metal.roughness = 0.35
	var cuerpo := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.14
	cil.bottom_radius = 0.17
	cil.height = 1.7
	cil.radial_segments = 10
	cuerpo.mesh = cil
	cuerpo.material_override = metal
	raiz.add_child(cuerpo)
	var punta := MeshInstance3D.new()
	var cono := CylinderMesh.new()
	cono.top_radius = 0.0
	cono.bottom_radius = 0.14
	cono.height = 0.45
	cono.radial_segments = 10
	punta.mesh = cono
	var rojo := StandardMaterial3D.new()
	rojo.albedo_color = Color(0.8, 0.15, 0.1)
	punta.material_override = rojo
	punta.position = Vector3(0, 1.07, 0)
	raiz.add_child(punta)
	for k in 4:
		var aleta := MeshInstance3D.new()
		var caja := BoxMesh.new()
		caja.size = Vector3(0.03, 0.4, 0.28)
		aleta.mesh = caja
		aleta.material_override = metal
		var ang := k * PI * 0.5
		aleta.position = Vector3(cos(ang) * 0.2, -0.65, sin(ang) * 0.2)
		aleta.rotation = Vector3(0, -ang, 0)
		raiz.add_child(aleta)
	var llama := MeshInstance3D.new()
	llama.name = "Llama"
	llama.mesh = _malla_bola
	llama.material_override = _mat_brillo(Color(4.0, 2.2, 0.8, 0.95))
	# Alargada hacia atras. El parpadeo (_avanza_misiles) le cambia la
	# escala en Y cada fotograma; la forma la pone este nodo de en medio.
	var tobera := Node3D.new()
	tobera.name = "Tobera"
	tobera.transform = Transform3D(Basis().scaled(Vector3(0.32, 0.9, 0.32)), Vector3(0, -1.2, 0))
	raiz.add_child(tobera)
	tobera.add_child(llama)
	var brillo := MeshInstance3D.new()
	brillo.name = "Brillo"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	brillo.mesh = quad
	var mat_b := _mat_brillo(Color(4.0, 2.0, 0.7, 0.8))
	mat_b.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat_b.albedo_texture = _textura_resplandor()
	brillo.material_override = mat_b
	brillo.position = Vector3(0, -1.2, 0)
	raiz.add_child(brillo)
	var luz := OmniLight3D.new()
	luz.light_color = Color(1.0, 0.6, 0.25)
	luz.light_energy = 4.0
	luz.omni_range = 14.0
	luz.position = Vector3(0, -1.4, 0)
	raiz.add_child(luz)
	return raiz


# ============================================================
#  EXPLOSIONES
# ============================================================

## Una explosion en `pos`. `escala` 1 es la de un misil; una nave que
## revienta, 1,6 y con `nave` a true -mas restos y un anillo de choque-.
func explosion(pos: Vector3, escala: float = 1.0, nave: bool = false) -> void:
	# De lejos algo mas grande, sin pasarse: que una explosion a
	# cuatrocientos metros se lea como tal y no como una chispa.
	escala *= clampf(_distancia_camara(pos) / 220.0, 1.0, 2.0)
	# Destello: una bola blanca que se hincha de golpe y una luz que alumbra
	# los cascos de alrededor.
	_bola(pos, Color(5.0, 4.5, 3.5, 1.0), 1.0 * escala, 7.0 * escala, 0.22)
	_luz(pos, Color(1.0, 0.7, 0.35), 40.0 * escala, 70.0 * escala, 0.8)
	# Bolas de fuego que se enfrian de amarillo a rojo oscuro.
	var n := 9 if nave else 5
	for i in n:
		var off := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 2.6 * escala
		var dur := randf_range(0.8, 1.4) * (1.35 if nave else 1.0)
		# Las de una nave no salen todas a la vez: revienta por partes.
		var retraso := randf() * (0.35 if nave else 0.1)
		_bola_fuego(pos + off, randf_range(4.0, 7.5) * escala, dur, retraso)
	# Humo que queda despues.
	for i in (5 if nave else 3):
		var off := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 3.0 * escala
		_humo(pos + off, randf_range(5.0, 9.0) * escala, randf_range(1.6, 2.6))
	_chispas(pos, COL_FUEGO, 70 if nave else 40, 60.0 * escala, 1.1)
	if nave:
		_anillo(pos, 32.0 * escala, 0.55)
		_lanza_restos(pos, 14, 0.9 * escala, 45.0, true)
	else:
		_lanza_restos(pos, 4, 0.4 * escala, 30.0, true)
	_suena("explosion", pos, 4.0 if nave else 0.0, randf_range(0.85, 1.0) if nave else randf_range(1.0, 1.15))
	_sacude_camara(pos, (1.0 if nave else 0.55) * escala)


func _bola(pos: Vector3, color: Color, desde: float, hasta: float, dur: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _malla_bola
	var mat := _mat_brillo(color)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.top_level = true
	add_child(m)
	m.global_position = pos
	m.scale = Vector3.ONE * desde
	var tw := m.create_tween().set_parallel(true)
	tw.tween_property(m, "scale", Vector3.ONE * hasta, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(m.queue_free)


func _bola_fuego(pos: Vector3, tam: float, dur: float, retraso: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _malla_bola
	var mat := _mat_brillo(Color(4.0, 2.4, 0.6, 0.95))
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.top_level = true
	add_child(m)
	m.global_position = pos
	m.scale = Vector3.ONE * 0.01
	var tw := m.create_tween()
	tw.tween_interval(retraso)
	tw.set_parallel(true)
	tw.tween_property(m, "scale", Vector3.ONE * tam, dur).from(Vector3.ONE * tam * 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color", Color(0.9, 0.12, 0.02, 0.0), dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(m.queue_free)


func _humo(pos: Vector3, tam: float, dur: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _malla_bola
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.16, 0.14, 0.13, 0.0)
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.top_level = true
	add_child(m)
	m.global_position = pos
	m.scale = Vector3.ONE * tam * 0.3
	var deriva := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * tam * 0.4
	var tw := m.create_tween().set_parallel(true)
	tw.tween_property(m, "scale", Vector3.ONE * tam, dur).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "global_position", pos + deriva, dur)
	tw.tween_property(mat, "albedo_color:a", 0.55, dur * 0.2).set_delay(0.12)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur * 0.7).set_delay(0.12 + dur * 0.3)
	tw.chain().tween_callback(m.queue_free)


func _anillo(pos: Vector3, radio: float, dur: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _malla_anillo
	var mat := _mat_brillo(Color(1.6, 1.15, 0.8, 0.35))
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.top_level = true
	add_child(m)
	# De cara a la camara: visto de canto un anillo es una raya.
	var cam := get_viewport().get_camera_3d()
	var hacia := (cam.global_position - pos).normalized() if cam else Vector3.UP
	m.global_transform = Transform3D(_base_con_y(hacia), pos)
	m.scale = Vector3.ONE * 0.5
	var tw := m.create_tween().set_parallel(true)
	tw.tween_property(m, "scale", Vector3(radio, 1.0, radio), dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(m.queue_free)


func _luz(pos: Vector3, color: Color, energia: float, alcance: float, dur: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energia
	l.omni_range = alcance
	l.top_level = true
	add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_callback(l.queue_free)


func _fogonazo(pos: Vector3, color: Color) -> void:
	_bola(pos, Color(color.r, color.g, color.b, 1.0), 0.4, 1.6, 0.09)
	_luz(pos, Color(color.r, color.g, color.b).clamp(), 6.0, 10.0, 0.1)


## Chispas: un estallido de particulas finas alineadas con su velocidad.
func _chispas(pos: Vector3, color: Color, cuantas: int, velocidad: float, vida: float) -> void:
	var p := CPUParticles3D.new()
	p.top_level = true
	p.one_shot = true
	p.emitting = false
	p.amount = cuantas
	p.lifetime = vida
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = velocidad * 0.35
	p.initial_velocity_max = velocidad
	p.gravity = Vector3.ZERO
	p.damping_min = velocidad * 0.3
	p.damping_max = velocidad * 0.8
	p.particle_flag_align_y = true
	var malla := BoxMesh.new()
	malla.size = Vector3(0.06, 0.9, 0.06)
	p.mesh = malla
	var mat := _mat_brillo(color)
	mat.vertex_color_use_as_albedo = true
	p.material_override = mat
	var rampa := Gradient.new()
	rampa.set_color(0, Color(1, 1, 1, 1))
	rampa.set_color(1, Color(1, 0.4, 0.1, 0))
	p.color_ramp = rampa
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(vida + 0.2).timeout.connect(p.queue_free)


## Trozos que salen despedidos girando. Los de una explosion van ardiendo
## -la mitad dejan una cola de fuego-.
func _lanza_restos(pos: Vector3, cuantos: int, tam: float, velocidad: float, ardiendo: bool) -> void:
	for i in cuantos:
		var m := MeshInstance3D.new()
		var caja := BoxMesh.new()
		caja.size = Vector3(randf_range(0.3, 1.0), randf_range(0.2, 0.7), randf_range(0.4, 1.4)) * tam * 1.4
		m.mesh = caja
		var mat := StandardMaterial3D.new()
		var caliente := ardiendo and randf() < 0.4
		if caliente:
			mat.albedo_color = Color(0.2, 0.18, 0.16)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.4, 0.1)
			mat.emission_energy_multiplier = 3.0
		else:
			mat.albedo_color = Color(0.35, 0.35, 0.37)
			mat.metallic = 0.8
			mat.roughness = 0.45
		m.material_override = mat
		m.top_level = true
		add_child(m)
		m.global_position = pos
		var dir := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
		var r := {"nodo": m, "v": dir * randf_range(0.4, 1.0) * velocidad,
			"w": Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)),
			"t": 0.0, "vida": randf_range(2.5, 4.5), "mat": mat, "caliente": caliente}
		if ardiendo and i % 2 == 0:
			r["fuego"] = _cola_fuego(m)
		_restos.append(r)


func _cola_fuego(padre: Node3D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 48
	p.lifetime = 0.6
	p.local_coords = false
	p.direction = Vector3.ZERO
	p.spread = 180.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 2.0
	p.gravity = Vector3.ZERO
	var malla := QuadMesh.new()
	malla.size = Vector2(0.9, 0.9)
	p.mesh = malla
	var mat := _mat_brillo(Color(4.0, 1.5, 0.3, 0.9))
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	p.material_override = mat
	var rampa := Gradient.new()
	rampa.set_color(0, Color(1, 1, 1, 1))
	rampa.set_color(1, Color(0.3, 0.1, 0.05, 0))
	p.color_ramp = rampa
	var curva := Curve.new()
	curva.add_point(Vector2(0, 1.0))
	curva.add_point(Vector2(1, 2.2))
	p.scale_amount_curve = curva
	padre.add_child(p)
	return p


func _avanza_restos(delta: float) -> void:
	for i in range(_restos.size() - 1, -1, -1):
		var r: Dictionary = _restos[i]
		var m = r["nodo"]
		r["t"] += delta
		if not is_instance_valid(m) or r["t"] > r["vida"]:
			if is_instance_valid(m):
				m.queue_free()
			_restos.remove_at(i)
			continue
		# En el vacio no frenan; un poco si, para que no se vayan de la
		# escena en linea recta a cien por hora.
		r["v"] *= 1.0 - 0.35 * delta
		m.global_position += r["v"] * delta
		m.rotate_x(r["w"].x * delta)
		m.rotate_y(r["w"].y * delta)
		m.rotate_z(r["w"].z * delta)
		var queda: float = r["vida"] - r["t"]
		if r["caliente"]:
			r["mat"].emission_energy_multiplier = 3.0 * clampf(queda / r["vida"], 0.0, 1.0)
		if r.has("fuego") and r["t"] > 1.2 and is_instance_valid(r["fuego"]):
			r["fuego"].emitting = false
		if queda < 0.5:
			m.scale = Vector3.ONE * maxf(queda / 0.5, 0.01)


# ============================================================
#  SACUDIDA, NUMEROS Y SONIDO
# ============================================================

func _sacude_camara(pos: Vector3, fuerza: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(pos)
	var k := clampf(1.0 - d / 350.0, 0.0, 1.0)
	_sacude = clampf(maxf(_sacude, fuerza * k * k), 0.0, 1.0)


## Sacudida por un golpe recibido, sin explosion de por medio.
func sacude(fuerza: float) -> void:
	_sacude = clampf(maxf(_sacude, fuerza), 0.0, 1.0)


func _aplica_sacudida(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	# La camara cambia (cabina, tercera persona, a pie): la vieja se deja
	# derecha antes de sacudir la nueva.
	if cam != _cam_sacudida:
		if is_instance_valid(_cam_sacudida):
			_cam_sacudida.h_offset = 0.0
			_cam_sacudida.v_offset = 0.0
		_cam_sacudida = cam
	if cam == null:
		return
	if _sacude <= 0.0:
		return
	_sacude = maxf(0.0, _sacude - delta * 1.6)
	var a := _sacude * _sacude * 0.45
	cam.h_offset = randf_range(-a, a)
	cam.v_offset = randf_range(-a, a)
	if _sacude == 0.0:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


## Lo que cuenta un golpe: el numero que sale de la nave si el disparo es
## tuyo, la marca en el HUD, y el golpe en la cabina si la nave eres tu.
func _cuenta_golpe(obj, danio: float, propio: bool, misil: bool) -> void:
	if not is_instance_valid(obj):
		return
	if propio and danio > 0.0:
		_numero(obj.global_position, danio, misil)
		if hud and hud.has_method("marca_impacto"):
			hud.marca_impacto(obj, misil)
	if obj == _nave(NetworkManager.local_player_id):
		sacude(0.55 if misil else 0.22)
		if hud and hud.has_method("golpe_recibido"):
			hud.golpe_recibido(misil)


func _numero(pos: Vector3, danio: float, misil: bool) -> void:
	var l := Label3D.new()
	l.text = ("IMPACTO %d" if misil else "%d") % int(round(danio))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font_size = 44 if misil else 34
	l.outline_size = 10
	l.modulate = Color(1.0, 0.92, 0.25) if not misil else Color(1.0, 0.55, 0.2)
	l.outline_modulate = Color(0.1, 0.05, 0.0, 0.9)
	l.top_level = true
	add_child(l)
	var lado := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 2.0
	l.global_position = pos + Vector3(0, 3.0, 0) + lado
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "global_position", l.global_position + Vector3(0, 6.0, 0), 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.45).set_delay(0.5)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.45).set_delay(0.5)
	tw.chain().tween_callback(l.queue_free)


func _suena(id: String, pos: Vector3, vol_db: float, tono: float) -> void:
	var s := AudioStreamPlayer3D.new()
	s.stream = _sonidos.get(id)
	s.volume_db = vol_db
	s.bus = BUS
	s.pitch_scale = tono
	s.unit_size = 40.0
	s.max_distance = 1500.0
	s.top_level = true
	add_child(s)
	s.global_position = pos
	s.finished.connect(s.queue_free)
	s.play()


## Como _suena, pero el sonido va colgado de un nodo y lo sigue (un misil
## que se aleja). Se calla si el nodo desaparece.
func _suena_en(id: String, nodo: Node3D, vol_db: float, tono: float) -> void:
	var s := AudioStreamPlayer3D.new()
	s.stream = _sonidos.get(id)
	s.volume_db = vol_db
	s.bus = BUS
	s.pitch_scale = tono
	s.unit_size = 40.0
	s.max_distance = 1500.0
	nodo.add_child(s)
	s.finished.connect(s.queue_free)
	s.play()


## Sonidos sintetizados, como los de ArmaMano.gd: sin archivos que cargar.
func _sintetiza(id: String) -> AudioStreamWAV:
	var fs := 22050
	var dur: float = {"laser": 0.22, "misil": 1.1, "explosion": 2.2, "impacto": 0.16, "escudo": 0.25}[id]
	var n := int(fs * dur)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	var semilla := 777
	var fase := 0.0
	var fase2 := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / fs
		semilla = (semilla * 1103515245 + 12345) & 0x7fffffff
		var ruido := float(semilla) / 0x7fffffff * 2.0 - 1.0
		var v := 0.0
		match id:
			"laser":
				# "Piu" de caza: un tono que cae de golpe, con cuerpo.
				fase += TAU * lerpf(2300.0, 260.0, pow(t / dur, 0.45)) / fs
				fase2 += TAU * lerpf(1150.0, 130.0, pow(t / dur, 0.45)) / fs
				v = (sin(fase) * 0.6 + (1.0 if sin(fase2) > 0.0 else -1.0) * 0.25) * exp(-t * 11.0) \
					+ ruido * exp(-t * 60.0) * 0.25
			"misil":
				# Soplido que arranca fuerte y se aleja: ruido filtrado con el
				# filtro abriendose, y un retumbe grave debajo.
				var corte := lerpf(0.05, 0.45, clampf(t / 0.12, 0.0, 1.0)) * exp(-t * 1.2)
				lp += (ruido - lp) * corte
				fase += TAU * lerpf(70.0, 45.0, t / dur) / fs
				var env := clampf(t / 0.03, 0.0, 1.0) * exp(-t * 2.4)
				v = (lp * 2.2 + sin(fase) * 0.35) * env
			"explosion":
				# Golpe de ruido que se oscurece, grave largo y chasquidos.
				var corte2 := lerpf(0.5, 0.02, clampf(t / 1.2, 0.0, 1.0))
				lp += (ruido - lp) * corte2
				fase += TAU * lerpf(65.0, 28.0, t / dur) / fs
				var chasquido := ruido * 0.6 if (semilla % 997) < 6 and t < 1.2 else 0.0
				v = lp * 2.0 * exp(-t * 2.0) + sin(fase) * exp(-t * 1.6) * 0.8 + chasquido * exp(-t * 2.5)
			"impacto":
				fase += TAU * lerpf(420.0, 90.0, t / dur) / fs
				v = ruido * exp(-t * 35.0) * 0.8 + sin(fase) * exp(-t * 20.0) * 0.5
			"escudo":
				# Zumbido electrico que tiembla: el escudo encajando el golpe.
				fase += TAU * (520.0 + sin(t * 90.0) * 80.0) / fs
				v = sin(fase) * exp(-t * 14.0) * 0.5 + ruido * exp(-t * 40.0) * 0.35
		datos.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = fs
	w.data = datos
	return w


# ============================================================
#  AUXILIARES
# ============================================================

func _process(delta: float) -> void:
	_avanza_proyectiles(delta)
	_avanza_balas(delta)
	_avanza_misiles(delta)
	_avanza_restos(delta)
	_aplica_sacudida(delta)


## Material que brilla: sin luz propia, aditivo y con el color por encima
## de 1 para que lo recoja el glow.
func _mat_brillo(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = color
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Una base cuyo eje Y apunta a `y`: los cilindros de Godot van a lo largo
## de Y, asi se orientan proyectiles, misiles y el anillo.
func _base_con_y(y: Vector3) -> Basis:
	var yy := y.normalized()
	if yy.length_squared() < 0.5:
		yy = Vector3.UP
	var ref := Vector3.FORWARD if absf(yy.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(yy).normalized()
	var z := x.cross(yy).normalized()
	return Basis(x, yy, z)


## Cuanto hay que engordar algo en `pos` para que no baje de su tamaño en
## pantalla: 1 hasta `cerca` metros de la camara, y proporcional despues.
func _escala_lejos(pos: Vector3, cerca: float) -> float:
	return maxf(1.0, _distancia_camara(pos) / cerca)


func _distancia_camara(pos: Vector3) -> float:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position.distance_to(pos) if cam else 0.0


var _resplandor: Texture2D = null

## Un punto de luz redondo que se apaga hacia fuera, para los resplandores.
func _textura_resplandor() -> Texture2D:
	if _resplandor == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.25, Color(1, 1, 1, 0.55))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_resplandor = t
	return _resplandor


func _nave(id: String) -> Node3D:
	if main == null or id == "":
		return null
	var n = main.active_ships.get(id)
	return n if is_instance_valid(n) else null


## Coordenadas del servidor a mundo: las mismas que usan las naves, que
## cuelgan de ShipsContainer.
func _a_mundo(p: Vector3) -> Vector3:
	if main != null and main.ships_container:
		return main.ships_container.to_global(p)
	return p


func _ahora() -> float:
	return Time.get_ticks_msec() / 1000.0
