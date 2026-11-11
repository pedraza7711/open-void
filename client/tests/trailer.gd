extends SceneTree

# EL TRAILER, ESCENA A ESCENA (con el modo director)
#
#     NAVES_ADMINS=PilotoCarga PUEBLO=dia TEMPLADO=costa ESCENA=costa SCRIPT=trailer VENTANA=1 JUGAR=1 node server/tests/carga_cliente_real.js
#
# Monta la animatica de una escena del trailer sin pilotar a mano: la nave es
# una toma CALCULADA (una trayectoria suave con su alabeo en las curvas) y los
# planos de camara se ponen alrededor del sitio donde el banco deja la nave
# (la pista del pueblo, la maravilla...). Despues la renderiza como el boton
# del panel (otro proceso a paso fijo) y deja el MP4 en _trailer/<escena>.mp4.
#
#   ESCENA=costa      llegada a un pueblo templado de costa y aterrizaje
#   PREVIA=1          en vez de renderizar, fotos fijas de unos instantes
#                     (_trailer/previa/<escena>.png): para encuadrar rapido
#   RENDER_RES/FPS    1920x1080 y 60 de serie

const C := preload("res://scripts/AnimaticaCurva.gd")
const PT := preload("res://scripts/PlanetTerrain.gd")
const HZ := 30.0

var SALIDA := ProjectSettings.globalize_path("res://../_trailer")
var ESCENA := OS.get_environment("ESCENA") if OS.get_environment("ESCENA") != "" else "costa"
var FPS := int(OS.get_environment("RENDER_FPS")) if OS.get_environment("RENDER_FPS") != "" else 60
var RES := OS.get_environment("RENDER_RES") if OS.get_environment("RENDER_RES") != "" else "1920x1080"

var _main: Node
var _foto: Node
var _dir: Node
var _P: Node3D             # el planeta (su marco es el de las anclas)
var _pid := ""
var _sup: Node             # su PlanetSurface
var _R := 1.0
var _semilla := 0.0
var _mar := 0.0
var _ref := Vector3.ZERO   # donde dejo el banco la nave, en el marco del planeta
var _u := Vector3.UP       # la vertical alli
var _e1 := Vector3.RIGHT   # dos horizontales
var _e2 := Vector3.BACK
var _suelo_ref := 0.0      # radio del suelo bajo la nave (la pista: ALTO metros por debajo)


func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# Que no coja el foco: una tecla pulsada sin querer en la ventana estropea la escena.
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DirAccess.make_dir_recursive_absolute(SALIDA + "/previa")
	_arranca.call_deferred()


# La camara en `pos` (global) un rato, para que se cargue lo de alli: la del modo foto (una
# Camera3D aparte, borrada luego, dejaba el cielo a medias: una franja de espacio en el horizonte).
func _camara_temporal(pos: Vector3) -> void:
	if not ModoFoto.activo:
		_foto._entra()
	var arriba := (pos - _P.global_position).normalized() if _P else Vector3.UP
	var mira := pos + arriba.cross(Vector3.RIGHT if absf(arriba.x) < 0.9 else Vector3.FORWARD).normalized() * 100.0
	_foto.pon_camara(Transform3D(Basis.IDENTITY, pos).looking_at(mira, arriba), 60.0, {})


func _espera(s: float) -> void:
	await create_timer(s).timeout


func _arranca() -> void:
	var red: Node = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _espera(0.5)
	if not red.is_connected_to_host:
		red.socket.connect_to_url(red.server_url)
	var t0 := Time.get_ticks_msec()
	while not red.is_connected_to_host and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	await _espera(25.0)
	if not bool(red.get("es_admin")) and red.has_method("send_editor"):
		red.send_editor("soy_admin")
		await _espera(2.0)
	print(("OK" if bool(red.get("es_admin")) else "MAL"), " es admin")
	_foto = _main.get_node("ModoFoto")
	_foto.get_script().sin_mandos = true
	_dir = _foto.director
	var nave: Node3D = _main.local_ship_node
	if ESCENA.begins_with("combate_"):
		if not await _prepara_combate():
			quit(1)
			return
		_rueda(_escena_combate())
		return
	if ESCENA == "espacio":
		if not await _prepara_espacio():
			quit(1)
			return
		_rueda(call("_escena_espacio"))
		return
	if ESCENA != "fps_base" and not _elige_planeta():
		quit(1)
		return

	if ESCENA == "cueva" and not await _prepara_cueva():
		quit(1)
		return
	if ESCENA == "manada" and not await _prepara_manada():
		quit(1)
		return
	if ESCENA == "carrera" and not await _prepara_carrera():
		quit(1)
		return
	if ESCENA == "maravilla" and not await _prepara_maravilla():
		quit(1)
		return
	if ESCENA == "fps_pueblo" and not await _prepara_fps_pueblo():
		quit(1)
		return
	if ESCENA == "fps_cavadores" and not await _prepara_fps_cavadores():
		quit(1)
		return
	if ESCENA == "fps_base" and not await _prepara_fps_base():
		quit(1)
		return
	_rueda(_escena_pueblo() if ESCENA.begins_with("pueblo_") else call("_escena_" + ESCENA))


# El planeta cercano a la nave y lo que se usa de el (relieve, marco de la escena).
func _elige_planeta(por_id := "") -> bool:
	var nave: Node3D = _main.local_ship_node
	_P = _foto.planeta_cercano(nave.global_position)
	# Por su id (una luna se mueve: la nave puede quedar lejos de ella al cargar)
	if por_id != "" and _main.active_ships.has(por_id) and is_instance_valid(_main.active_ships[por_id]):
		_P = _main.active_ships[por_id]
	for k in _main.active_ships:
		if _main.active_ships[k] == _P:
			_pid = str(k)
	_sup = _P.find_child("PlanetSurface", true, false) if _P else null
	if _sup == null:
		print("MAL no hay planeta con relieve cerca")
		return false
	_R = float(_sup.planet_radius)
	_semilla = float(_sup.terrain_seed)
	_mar = float(_sup.sea_level)
	_ref = _local(nave.global_position)
	_u = _ref.normalized()
	_e1 = _u.cross(Vector3.UP if absf(_u.y) < 0.9 else Vector3.RIGHT).normalized()
	_e2 = _e1.cross(_u).normalized()
	_suelo_ref = _ref.length() - float(OS.get_environment("ALTO") if OS.get_environment("ALTO") != "" else "40")
	print("  planeta %s (R %.0f), nave a %.0f m del suelo" % [_pid, _R, _ref.length() - _suelo(_u)])
	return true


func _rueda(an: Dictionary) -> void:
	# Sin texto (los rotulos se ponen al montar el trailer): fuera los rotulos y las cartelas en
	# negro. CON_TEXTO=1 los deja.
	if OS.get_environment("CON_TEXTO") != "1":
		var planos: Array = []
		for p in an["planos"]:
			var m: Dictionary = p.get("montaje", {})
			if bool(m.get("cartela", false)):
				continue
			if m.has("rotulos"):
				m["rotulos"] = []
			planos.append(p)
		an["planos"] = planos
	# SIN_SOL=1: sin tocar el sol (para comparar)
	if OS.get_environment("SIN_SOL") == "1":
		an["escenario"].erase("sol")
	print("  escena %s: %.1f s, %d planos" % [ESCENA, C.duracion_total(an), (an["planos"] as Array).size()])
	_dir.animatica = an
	_dir._nombre.text = "trailer_" + ESCENA
	if OS.get_environment("PREVIA") != "":
		await _previa(an)
	else:
		await _renderiza()
	quit(0)


# ------------------------------------------------------------
#  Marcos y suelo
# ------------------------------------------------------------

func _marco_p() -> Transform3D:
	return Transform3D(_P.global_basis.orthonormalized(), _P.global_position)


func _local(g: Vector3) -> Vector3:
	return _marco_p().affine_inverse() * g


# Radio del suelo (o del agua) en la direccion d del marco del planeta.
func _suelo(d: Vector3) -> float:
	var cont: Node3D = _sup.get_parent() as Node3D
	var dg := _marco_p().basis * d.normalized()
	var dc := (cont.global_basis.orthonormalized().inverse() * dg).normalized()
	return PT.surface_radius(dc, _R, _semilla, _mar)


func _es_mar(d: Vector3) -> bool:
	var cont: Node3D = _sup.get_parent() as Node3D
	var dc := (cont.global_basis.orthonormalized().inverse() * (_marco_p().basis * d.normalized())).normalized()
	return PT.elevation(dc, _semilla, _R) < _mar


# Un sitio a (x, z) metros de la nave por la superficie (x por e1, z por e2) y `alto` sobre el suelo.
func _sitio(x: float, z: float, alto: float) -> Vector3:
	var d := (_u * _R + _e1 * x + _e2 * z).normalized()
	return d * (_suelo(d) + alto)


# El mismo, pero `alto` sobre la pista (lo que el pueblo allana), no sobre el relieve.
func _sobre_pista(x: float, z: float, alto: float) -> Vector3:
	var d := (_u * _R + _e1 * x + _e2 * z).normalized()
	return d * (_suelo_ref + alto)


# Lo mismo con el desplazamiento como vector horizontal (en el plano de e1 y e2).
func _h(v: Vector3, alto: float) -> Vector3:
	return _sitio(v.dot(_e1), v.dot(_e2), alto)


func _horiz(ang: float) -> Vector3:
	return _e1 * cos(ang) + _e2 * sin(ang)


# El rumbo (radianes) por el que hay mas mar o tierra baja a `lejos` metros: de alli se llega.
func _rumbo_abierto(lejos: float) -> float:
	var mejor := 0.0
	var bajo := INF
	for i in range(24):
		var a := TAU * i / 24.0
		var h := 0.0
		for f: float in [0.35, 0.7, 1.0]:
			var d := (_u * _R + _horiz(a) * lejos * f).normalized()
			h += _suelo(d) + (0.0 if _es_mar(d) else 40.0)
		if h < bajo:
			bajo = h
			mejor = a
	return mejor


# ------------------------------------------------------------
#  Camara y nave
# ------------------------------------------------------------

func _punto(t: float, pos: Vector3, mira: Vector3, fov: float) -> Dictionary:
	return C.punto_de(Transform3D(Basis.IDENTITY, pos).looking_at(mira, pos.normalized()), t, fov)


func _plano(puntos: Array, montaje: Dictionary = {}, suave := false) -> Dictionary:
	var p := C.plano_nuevo("libre", "planeta:" + _pid, "")
	p["puntos"] = puntos
	p["suave"] = suave
	if not montaje.is_empty():
		p["montaje"].merge(montaje, true)
	return p


# Posicion de una trayectoria [[t, pos], ...] en el instante t (curva cubica por los puntos).
func _en(tray: Array, t: float) -> Vector3:
	var fake := {"puntos": tray.map(func(k): return {"t": k[0], "pos": [k[1].x, k[1].y, k[1].z], "rot": [0, 0, 0, 1]})}
	return (C.evalua(fake, t)["xf"] as Transform3D).origin


# La toma de la nave siguiendo la trayectoria: morro por donde va, alabeo en las
# curvas, y cuando va casi parada (aterrizando) conserva el ultimo rumbo.
func _toma_nave(tray: Array) -> Dictionary:
	var fin := float(tray[tray.size() - 1][0])
	var muestras: Array = []
	var morro := Vector3.ZERO
	var rumbo_prev := Vector3.ZERO
	var alabeo := 0.0
	var n := int(ceil(fin * HZ))
	for i in range(n + 1):
		var t := minf(i / HZ, fin)
		var p := _en(tray, t)
		var up := p.normalized()
		var v := (_en(tray, minf(t + 0.05, fin + 0.05)) - _en(tray, maxf(t - 0.05, 0.0))) / 0.1
		if v.length() > 6.0:
			morro = v.normalized()
		elif morro == Vector3.ZERO:
			morro = (_ref - p).normalized()
		# Sin morro de mas al frenar: el cabeceo se acerca a nivelado cuanto mas despacio va.
		var horiz := (morro - up * morro.dot(up)).normalized()
		var lento := clampf(v.length() / 40.0, 0.0, 1.0)
		var f := horiz.lerp(morro, lento).normalized()
		# Alabeo: lo que gira el rumbo por segundo por la velocidad (como un avion que se inclina).
		var giro := 0.0
		if rumbo_prev != Vector3.ZERO:
			giro = rumbo_prev.cross(horiz).dot(up) * HZ
		rumbo_prev = horiz
		var objetivo := clampf(-atan(v.length() * giro / 9.8) * 0.7, -0.6, 0.6)
		alabeo = lerpf(alabeo, objetivo, 0.15)
		var b := Basis(up.cross(f).normalized(), up, f).orthonormalized()
		b = Basis(f, alabeo) * b
		muestras.append(C.muestra(t, Transform3D(b, p), true, -1, 0.0, Quaternion.IDENTITY))
	return {"nombre": "nave", "ancla": "planeta:" + _pid, "inicio": 0.0,
		"actores": {"yo_nave": {"nombre": "Mi nave", "tipo": "nave", "anims": [], "muestras": muestras}}}


# Una camara que sigue a la nave: en cada punto, `donde(t)` da su sitio y mira a la nave.
func _seguimiento(tray: Array, t0: float, t1: float, paso: float, donde: Callable, fov: float, mira_delante := 0.0) -> Array:
	var pts: Array = []
	var t := t0
	while t <= t1 + 1e-3:
		var p: Vector3 = donde.call(t)
		var objetivo := _en(tray, minf(t + mira_delante, float(tray[tray.size() - 1][0])))
		pts.append(_punto(t - t0, p, objetivo, fov))
		t += paso
	return pts


# El sol a `altura` grados viniendo del rumbo horizontal `h` (del marco del planeta) en la nave.
func _sol(h: Vector3, altura: float) -> Dictionary:
	var norte := Vector3.UP - _u * Vector3.UP.dot(_u)
	if norte.length() < 1e-3:
		norte = _e2
	norte = norte.normalized()
	var este := norte.cross(_u).normalized()
	return {"activo": true, "ancla": "planeta:" + _pid, "ref": [_ref.x, _ref.y, _ref.z], "altura": altura,
		"rumbo": fposmod(rad_to_deg(atan2(h.dot(este), h.dot(norte))), 360.0)}


# ------------------------------------------------------------
#  Escenas
# ------------------------------------------------------------

# Llegada a un pueblo de costa: pasa rasante sobre una camara en la orilla, la
# camara de persecucion la acompaña y un plano abierto la ve posarse.
func _escena_costa() -> Dictionary:
	var a := _rumbo_abierto(2500.0)
	var de := _horiz(a)              # de donde viene (el mar)
	var lado := _u.cross(de).normalized()
	var an := C.nueva("trailer_costa")
	var tray := [
		[0.0, _h(de * 2300 + lado * 120, 110)],
		[4.0, _h(de * 700 + lado * 25, 20)],
		[8.0, _h(de * 280 - lado * 60, 40)],
		[12.0, _sobre_pista((de * 70).dot(_e1), (de * 70).dot(_e2), 28)],
		[15.0, _sobre_pista(0, 0, 9)],
		[17.5, _sobre_pista(0, 0, 3.2)],
		[19.0, _sobre_pista(0, 0, 3.2)],
	]
	an["tomas"] = [_toma_nave(tray)]
	# 1. Sobre el agua, baja: la nave llega por el mar y pasa rasante por encima.
	var cam1 := _h(de * 900 - lado * 25, 11)
	var p1 := _seguimiento(tray, 0.0, 5.0, 0.25, func(_t): return cam1, 30.0)
	# El zum se abre a medida que se acerca.
	for k in range(p1.size()):
		p1[k]["fov"] = lerpf(24.0, 75.0, smoothstep(2.0, 4.2, float(p1[k]["t"])))
	# 2. Persecucion: detras y a un lado, un poco por encima.
	var p2 := _seguimiento(tray, 5.0, 11.0, 0.4, func(t):
		var p := _en(tray, t)
		var v := (_en(tray, t + 0.1) - p).normalized()
		return p - v * 34.0 + p.normalized() * 8.0 + v.cross(p.normalized()).normalized() * 13.0, 62.0, 0.3)
	# 3. Desde un lado del pueblo, a media altura: se posa en la pista.
	var mira3 := _sobre_pista(0, 0, 4)
	# (desde el lado del mar: del otro lado se ve el talud de la explanada como un hoyo)
	var p3 := [_punto(0.0, _sobre_pista((de * 200 + lado * 140).dot(_e1), (de * 200 + lado * 140).dot(_e2), 45), mira3, 48.0),
		_punto(8.0, _sobre_pista((de * 165 + lado * 165).dot(_e1), (de * 165 + lado * 165).dot(_e2), 32), mira3, 42.0)]
	an["planos"] = [
		_plano(p1, {"entra": 1.0}),
		_plano(p2),
		_plano(p3, {"sale": 1.5, "rotulos": [{"texto": "ATERRIZA DONDE QUIERAS", "desde": 3.0, "hasta": 7.0, "pos": "abajo", "tam": 56}]}, true),
	]
	# Tarde, con el sol bajo a la espalda de la camara del mar: la nave llega iluminada.
	an["escenario"]["sol"] = _sol((-de * 0.8 + lado * 0.6).normalized(), 18.0)
	an["escenario"]["nubes"] = 0.2
	return an


# ------------------------------------------------------------
#  La cueva: el tolmo despierta y nos ataca
# ------------------------------------------------------------
#
# La pelea la simula el banco con la IA del servidor (server/tests/_guion_tolmo.js ->
# GUION_TOLMO): lo que el servidor habria mandado va al guion de la animatica, y las camaras
# se ponen por donde iba el piloto y el tolmo, en el marco del interior de la cueva.

var _gt: Dictionary = {}        # la pelea simulada
var _int: Node3D                # el interior de la cueva (montado)


func _prepara_cueva() -> bool:
	var f := FileAccess.open(OS.get_environment("GUION_TOLMO"), FileAccess.READ)
	if f == null:
		print("MAL no hay GUION_TOLMO")
		return false
	_gt = JSON.parse_string(f.get_as_text())
	var id := str(_gt["cueva"])
	var cv: Node = _P.get("planet_cuevas")
	if cv == null:
		print("MAL el planeta no tiene cuevas")
		return false
	# El interior se monta con la camara cerca: una camara en la guarida hasta que esta.
	_camara_temporal((_main.local_ship_node as Node3D).global_position)
	var t0 := Time.get_ticks_msec()
	while not cv._interiores.has(id) and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	if not cv._interiores.has(id):
		print("MAL no se monta el interior de ", id)
		return false
	_int = cv._interiores[id]["nodo"]
	_camara_temporal(_int.to_global(_tolmo_en(0.0)[0] + Vector3(0, 12, 0)))
	await _espera(4.0)
	print("  cueva %s montada; pelea de %.1f s: %s" % [id, float(_gt["duracion"]), JSON.stringify(_gt["marcas"])])
	return true


# Del marco del interior al del planeta (el de las anclas de los planos).
func _de_int(v: Vector3) -> Vector3:
	return _local(_int.to_global(v))


func _fila(lista: Array, t: float) -> Array:
	return lista[clampi(int(round(t * 10.0)), 0, lista.size() - 1)]


# El tolmo en el segundo t de la pelea: [posicion, frente] (marco del interior; frente como el servidor: sin, cos del yaw).
func _tolmo_en(t: float) -> Array:
	var r: Array = _fila(_gt["tolmo"], t)
	return [Vector3(float(r[1]), float(r[2]), float(r[3])), Vector3(sin(float(r[4])), 0, cos(float(r[4])))]


func _piloto_en(t: float) -> Vector3:
	var r: Array = _fila(_gt["piloto"], t)
	return Vector3(float(r[1]), float(r[2]), float(r[3]))


# El suelo del interior bajo un punto (marco del interior), por la colision de la roca (sin el tolmo).
func _suelo_int(v: Vector3) -> Vector3:
	var arriba := _int.global_basis.y.normalized()
	var g := _int.to_global(v)
	var q := PhysicsRayQueryParameters3D.create(g + arriba * 4.0, g - arriba * 12.0, 0xFFFFFFFF & ~(1 << 15))
	var r := _int.get_world_3d().direct_space_state.intersect_ray(q)
	return _int.to_local(r["position"]) if not r.is_empty() else v


# ¿Se ve `b` desde `a` (marco del interior), sin roca en medio? (el tolmo no cuenta)
func _se_ve(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(_int.to_global(a), _int.to_global(b), 0xFFFFFFFF & ~(1 << 15))
	q.hit_back_faces = true
	return _int.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# El primer desplazamiento de `cands` (sumado a `base`) desde el que se ve `mira` en todos los
# instantes `ts` (mira_en(t) da adonde se mira); si ninguno, el que menos veces se tapa.
func _despejado(base_en: Callable, cands: Array, mira_en: Callable, ts: Array) -> Vector3:
	var mejor: Vector3 = cands[0]
	var menos := 1 << 30
	for c in cands:
		var tapado := 0
		for t in ts:
			var desde: Vector3 = base_en.call(t) + (c as Vector3)
			if not _se_ve(desde, mira_en.call(t)) or not _se_ve(mira_en.call(t), desde):
				tapado += 1
		if tapado == 0:
			return c
		if tapado < menos:
			menos = tapado
			mejor = c
	return mejor


# Hacia el centro de la sala desde un punto (horizontal, marco del interior): lejos de la pared.
func _a_la_sala(v: Vector3) -> Vector3:
	var d := Vector3(float(_gt["centro"]["x"]) - v.x, 0.0, float(_gt["centro"]["z"]) - v.z)
	return d.normalized() if d.length() > 0.5 else Vector3.ZERO


# Temblor de camara (determinista): `fuerza` metros, que se apaga en `dura` s desde `desde`.
func _temblor(t: float, desde: float, dura: float, fuerza: float) -> Vector3:
	if t < desde or t > desde + dura:
		return Vector3.ZERO
	var k := fuerza * pow(1.0 - (t - desde) / dura, 2.0)
	return Vector3(sin(t * 61.0) + 0.5 * sin(t * 137.0), sin(t * 53.0 + 1.0) * 0.8, cos(t * 71.0)) * k


# Un plano de la cueva entre los segundos a y b de la pelea: donde(t) -> [pos, mira, fov] en el
# marco del interior; los puntos, cada `paso`.
func _plano_cueva(a: float, b: float, paso: float, donde: Callable, montaje: Dictionary = {}) -> Dictionary:
	var pts: Array = []
	var t := a
	while t <= b + 1e-3:
		var r: Array = donde.call(minf(t, b))
		pts.append(_punto(minf(t, b) - a, _de_int(r[0]), _de_int(r[1]), float(r[2])))
		t += paso
	var p := _plano(pts, montaje)
	p["duracion"] = b - a
	return p


# Los tramos [a, b] de la pelea, uno tras otro: los sucesos del guion a su segundo de la
# animatica; al empezar cada tramo, el tolmo salta a su sitio (es un corte).
func _guion_tramos(tramos: Array, fuente: Array = []) -> Array:
	if fuente.is_empty():
		fuente = _gt.get("guion", [])
	var out: Array = []
	var base := 0.0
	for tr in tramos:
		var a := float(tr[0])
		var b := float(tr[1])
		var primero := true
		for g in fuente:
			var t := float(g["t"])
			if t < a - 1e-3 or t > b + 1e-3:
				continue
			var d: Dictionary = (g["d"] as Dictionary).duplicate(true)
			if primero and str(g["senal"]) == "cueva_estado":
				d["tolmo"]["salta"] = true
				primero = false
			out.append({"t": base + t - a, "senal": str(g["senal"]), "d": d})
		base += b - a
	return out


func _escena_cueva() -> Dictionary:
	var m: Dictionary = _gt["marcas"]
	var desp := float(m["despierta"])
	var puno := float(m["puno"])
	var suelta := float((m["piedras"] as Array)[0])
	var cae := float((m["impactos"] as Array)[0])
	var zarpa := float(m["zarpazo"])
	var fin := float(_gt["duracion"])
	var an := C.nueva("trailer_cueva")
	var ojo := Vector3(0, 1.65, 0)
	# A. Duerme, despierta y brama
	var a0 := maxf(0.0, desp - 2.5)
	var a1 := desp + 2.2
	var a2 := puno + 3.0
	# 1. Por encima del hombro: la sala a oscuras y el bulto dormido; la camara avanza con el piloto.
	var p1 := _plano_cueva(a0, a1, 0.25, func(t):
		var tm: Array = _tolmo_en(t)
		var pp := _suelo_int(_piloto_en(t))
		var hacia: Vector3 = ((tm[0] as Vector3) - pp).normalized()
		var lado := hacia.cross(Vector3.UP).normalized()
		return [pp - hacia * 1.6 + lado * 0.7 + ojo * 1.2, (tm[0] as Vector3) + Vector3(0, 2.5, 0), 50.0], {"entra": 1.2})
	# 2. La cara mientras despierta y se levanta: delante y algo de lado, mirando a la cabeza
	#    (del lado desde el que no tapa nada).
	var f2: Vector3 = _tolmo_en(a1)[1]
	var l2 := f2.cross(Vector3.UP)
	var cara_en := func(t): return (_tolmo_en(t)[0] as Vector3) + (_tolmo_en(t)[1] as Vector3) * 2.0 + Vector3(0, 6.5, 0)
	var off2 := _despejado(func(t): return (_tolmo_en(t)[0] as Vector3), [f2 * 11.0 + l2 * 5.0 + Vector3(0, 1.3, 0),
		f2 * 11.0 - l2 * 5.0 + Vector3(0, 1.3, 0), f2 * 12.0 + l2 * 10.0 + Vector3(0, 5.0, 0),
		f2 * 12.0 - l2 * 10.0 + Vector3(0, 5.0, 0), f2 * 19.0 + l2 * 4.0 + Vector3(0, 4.5, 0),
		f2 * 19.0 - l2 * 4.0 + Vector3(0, 4.5, 0), f2 * 16.0 + Vector3(0, 3.0, 0), f2 * 12.0 + l2 * 6.0 + Vector3(0, 3.0, 0),
		f2 * 12.0 - l2 * 6.0 + Vector3(0, 3.0, 0), f2 * 8.0 + Vector3(0, 1.6, 0)], cara_en, [a1, a1 + 1.2, a1 + 2.4])
	var p2 := _plano_cueva(a1, a1 + 2.4, 0.3, func(t):
		var k: float = (t - a1) / 2.4
		return [(_tolmo_en(t)[0] as Vector3) + off2 - f2 * 1.5 * k, cara_en.call(t), 50.0])
	# 3. El bramido y el puñetazo al suelo: desde el piloto, bajo, mirando arriba; tiembla al golpe.
	var p3 := _plano_cueva(a1 + 2.4, a2, 0.1, func(t):
		var tm: Array = _tolmo_en(t)
		var pp := _suelo_int(_piloto_en(t))
		var hacia: Vector3 = ((tm[0] as Vector3) - pp).normalized()
		var lado := hacia.cross(Vector3.UP).normalized()
		return [pp + lado * 1.2 + Vector3(0, 1.5, 0) + _temblor(t, puno, 1.2, 0.35), (tm[0] as Vector3) + Vector3(0, 6.0, 0), 62.0])
	# B. La piedra: al lado del piloto, la ve salir de la mano y caer al lado.
	var b0 := suelta - 2.0
	var b1 := cae + 1.4
	var piloto_en := func(t): return _suelo_int(_piloto_en(t))
	var pecho_en := func(t): return (_tolmo_en(t)[0] as Vector3) + Vector3(0, 5.0, 0)
	var sala := _a_la_sala(piloto_en.call(b0))
	var l4 := sala.cross(Vector3.UP)
	var off4 := _despejado(piloto_en, [sala * 1.5 + ojo, sala * 1.5 + l4 * 1.5 + ojo, sala * 1.5 - l4 * 1.5 + ojo,
		sala * 3.5 + ojo, l4 * 2.5 + ojo, -l4 * 2.5 + ojo, sala * 5.0 + ojo * 1.6], pecho_en, [b0, (b0 + b1) * 0.5, cae, b1])
	var p4 := _plano_cueva(b0, b1, 0.1, func(t):
		return [piloto_en.call(t) + off4 + _temblor(t, cae, 0.9, 0.5), pecho_en.call(t), 66.0])
	# C. Se le echa encima: a la altura del piloto, quieto; el zarpazo a la cara y a negro.
	var c0 := zarpa - 3.2
	var c1 := zarpa + 0.55
	var p5 := _plano_cueva(c0, c1, 0.1, func(t):
		var tm: Array = _tolmo_en(t)
		var pp := _suelo_int(_piloto_en(t))
		var hacia: Vector3 = ((tm[0] as Vector3) - pp).normalized()
		return [pp + ojo + _temblor(t, zarpa - 0.25, 0.6, 0.25), (tm[0] as Vector3) + Vector3(0, 4.5, 0) - hacia * 0.0, 70.0], {"sale": 0.3})
	# D. A negro, y el rotulo.
	var p6 := _plano([(p5["puntos"] as Array)[-1].duplicate(true)], {"cartela": true,
		"rotulos": [{"texto": "HAY COSAS QUE ES MEJOR NO DESPERTAR", "desde": 0.5, "hasta": 3.3, "pos": "centro", "tam": 60}]})
	p6["puntos"][0]["t"] = 0.0
	p6["puntos"].append(p6["puntos"][0].duplicate(true))
	p6["puntos"][1]["t"] = 3.8
	an["planos"] = [p1, p2, p3, p4, p5, p6]
	an["guion"] = _guion_tramos([[a0, a2], [b0, b1], [c0, c1]])
	an["escenario"]["linterna"] = 1.6
	print("  cueva: tramos A %.1f-%.1f  B %.1f-%.1f  C %.1f-%.1f" % [a0, a2, b0, b1, c0, c1])
	return an


# ------------------------------------------------------------
#  La manada: la nave pasa rasante y los yermones salen en estampida
# ------------------------------------------------------------
#
# Busca una manada de yermones en marcha a menos de 20 km (ManadasPlaneta: horario determinista)
# y pone la escena alrededor de ella: _ref, _u, _e1 (su rumbo) y _e2 pasan a ser los de la
# manada. El escenario fija el reloj (manadas y caravanas igual en la previa y en el render). El
# susto lo da la camara: a ras de suelo y a menos de 32 m de un yermon, huyen al galope.

# CaravanasPlaneta se carga al usarla, no con preload: en --script el preload se compila antes de
# que existan los autoloads y deja rotos a ella y a lo que depende (pueblos, trafico).
var CARAVANAS: GDScript = null
var _t0_reloj := 0.0


func _prepara_manada() -> bool:
	CARAVANAS = load("res://scripts/CaravanasPlaneta.gd")
	var man: Node = _P.find_child("Manadas", true, false)
	if man == null:
		print("MAL el planeta no tiene manadas")
		return false
	var cont: Node3D = man.get_parent()
	var nd: Vector3 = cont.to_local((_main.local_ship_node as Node3D).global_position).normalized()
	var lista: Array = []
	var vistas := {}
	var radio := float(OS.get_environment("MANADA_RADIO")) if OS.get_environment("MANADA_RADIO") != "" else 4000.0
	var paso: float = man.CELDA * 0.5
	var x := -radio
	while x <= radio:
		var y := -radio
		while y <= radio:
			var c: Vector3i = man._celda(man._mueve_dir(nd, x, y))
			if not vistas.has(c):
				vistas[c] = true
				var M: Dictionary = man._manada(c)
				if not M.is_empty():
					man._prepara(M)
					lista.append(M)
			y += paso
		x += paso
	lista.sort_custom(func(a, b): return (a["casa"] as Vector3).dot(nd) > (b["casa"] as Vector3).dot(nd))
	# En marcha durante toda la escena (y un rato antes: que vayan en fila).
	var t: float = CARAVANAS.ahora() + 30.0
	var elegida := {}
	for M in lista:
		var e: Dictionary = man._estado(M, t)
		if bool(e["anda"]) and float(e["dentro"]) > 25.0 and float(e["dur"]) - float(e["dentro"]) > 40.0:
			elegida = M
			break
	if elegida.is_empty():
		print("MAL ninguna manada en marcha cerca (%d manadas)" % lista.size())
		return false
	_t0_reloj = t
	var E: Dictionary = man._estado(elegida, t)
	var aP := func(v: Vector3) -> Vector3: return (_marco_p().basis.inverse() * (cont.global_basis * v)).normalized()
	_u = aP.call(E["d"])
	_e1 = aP.call(E["rumbo"])
	_e1 = (_e1 - _u * _e1.dot(_u)).normalized()
	_e2 = _e1.cross(_u).normalized()
	_ref = _u * _suelo(_u)
	_suelo_ref = _ref.length()
	print("  manada %s (%d yermones) en marcha; %d manadas a menos de 20 km" % [elegida["clave"], (elegida["miembros"] as Array).size(), lista.size()])
	# La camara alli un rato, a 300 m: que se monte el terreno y la manada.
	_camara_temporal(_marco_p() * (_ref + _u * 300.0))
	await _espera(6.0)
	return true


func _escena_manada() -> Dictionary:
	var an := C.nueva("trailer_manada")
	var f := _e1
	var s := _e2
	# La nave llega por detras de la manada, pasa rasante por encima y se aleja subiendo.
	var tray := [
		[0.0, _sitio(-520, 30, 70)],
		[4.6, _sitio(-30, 6, 20)],
		[6.0, _sitio(60, 0, 17)],
		[9.5, _sitio(330, -40, 24)],
		[14.0, _sitio(800, -150, 140)],
	]
	an["tomas"] = [_toma_nave(tray)]
	# 1. A ras de suelo delante de la manada (a 48 m: levantan la cabeza, no huyen); la nave
	#    aparece por detras de ellos y nos pasa por encima.
	var cam1 := _sitio(48, 16, 2.2)
	var p1 := _seguimiento(tray, 0.0, 5.0, 0.25, func(_t): return cam1, 50.0)
	for k in range(p1.size()):
		# empieza mirando a la manada y acaba mirando a la nave
		var tk := float(p1[k]["t"])
		var mira := _sitio(0, 0, 3.0).lerp(_en(tray, tk), smoothstep(1.5, 4.0, tk))
		var nuevo := _punto(tk, cam1, mira, lerpf(42.0, 62.0, smoothstep(2.5, 4.8, tk)))
		p1[k] = nuevo
	# 2. Detras de la nave, a 9 m del suelo, por encima de la manada: se espantan y galopan.
	var p2 := _seguimiento(tray, 5.0, 9.5, 0.25, func(t):
		var p := _en(tray, t)
		var v := (_en(tray, t + 0.1) - p).normalized()
		var detras := p - v * 48.0
		var d := detras.normalized()
		return d * (_suelo(d) + 22.0) + s * 14.0, 58.0, 0.4)
	# 3. Plano abierto de lado: la manada al galope y la nave que se va.
	var cam3 := _sitio(90, 75, 16)
	var p3 := [_punto(0.0, cam3, _sitio(25, 0, 3), 36.0), _punto(4.5, cam3 + s * 10.0, _sitio(60, -10, 4), 40.0)]
	an["planos"] = [
		_plano(p1, {"entra": 1.0}),
		_plano(p2),
		_plano(p3, {"sale": 1.5, "rotulos": [{"texto": "MUNDOS VIVOS", "desde": 1.0, "hasta": 4.0, "pos": "abajo", "tam": 60}]}, true),
	]
	an["escenario"]["sol"] = _sol((-f * 0.5 + s * 0.85).normalized(), 22.0)
	an["escenario"]["nubes"] = 0.3
	an["escenario"]["reloj"] = _t0_reloj
	return an


# ------------------------------------------------------------
#  La carrera: salida desde la parrilla y persecucion a ras de suelo
# ------------------------------------------------------------
#
# La carrera la corre el banco con el codigo del servidor (server/tests/_guion_carrera.js ->
# GUION_CARRERA): los s_carrera_estado van al guion y el cliente pinta a los de la casa con ellos.
# Las camaras van con su distancia recorrida y su lado, por la pista (CircuitoCarreras.en_pista).

var _gc: Dictionary = {}
var _cc: Node = null            # CircuitoCarreras
var _ce: Dictionary = {}        # su entrada del circuito


func _prepara_carrera() -> bool:
	var f := FileAccess.open(OS.get_environment("GUION_CARRERA"), FileAccess.READ)
	if f == null:
		print("MAL no hay GUION_CARRERA")
		return false
	_gc = JSON.parse_string(f.get_as_text())
	var id := str(_gc["circuito"])
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		for n in get_nodes_in_group("circuitos_carreras"):
			var e: Dictionary = n.entrada(id)
			if not e.is_empty() and e.get("nodo") != null:
				_cc = n
				_ce = e
		if _cc:
			break
		await process_frame
	if _cc == null:
		print("MAL no se monta el circuito ", id)
		return false
	await _espera(3.0)
	print("  circuito %s montado; verde a %.1f s" % [id, float(_gc["verde"])])
	return true


# Los corredores en el segundo t de la carrera: [[d, lat, v, pos], ...] por puesto (el 1, primero).
func _corredores_en(t: float) -> Array:
	var filas: Array = _gc["pilotos"]
	var i := 0
	while i < filas.size() - 1 and float(filas[i + 1][0]) <= t:
		i += 1
	var a: Array = filas[i]
	var b: Array = filas[mini(i + 1, filas.size() - 1)]
	var k := 0.0 if float(b[0]) <= float(a[0]) else clampf((t - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	var out: Array = []
	for j in range((a[1] as Array).size()):
		var pa: Array = a[1][j]
		var pb: Array = b[1][j]
		out.append([lerpf(float(pa[1]), float(pb[1]), k), lerpf(float(pa[2]), float(pb[2]), k), float(pa[3]), int(pa[4])])
	out.sort_custom(func(x, y): return int(x[3]) < int(y[3]))
	return out


# Un punto de la pista (marco del planeta): a `s` m recorridos, `lat` m de lado y `alto` m de alto.
func _pista(s: float, lat: float, alto: float) -> Vector3:
	return _local(_cc.en_pista(_ce, s, lat, alto))


func _corredor(t: float, puesto := 1, alto := 1.0) -> Vector3:
	var c: Array = _corredores_en(t)[clampi(puesto - 1, 0, 2)]
	return _pista(float(c[0]), float(c[1]), alto)


func _escena_carrera() -> Dictionary:
	var an := C.nueva("trailer_carrera")
	var verde := float(_gc["verde"])
	var ancho := float((_ce["datos"] as Dictionary).get("plano", {}).get("ancho", 14.0))
	# 1. La parrilla desde delante, a ras de suelo: semaforo en rojo, verde, y salen hacia nosotros.
	var a0 := verde - 3.6
	var a1 := verde + 1.6
	var parrilla: Array = _corredores_en(a0)
	var s_lider := float(parrilla[0][0])
	var lat_med := (float(parrilla[0][1]) + float(parrilla[1][1]) + float(parrilla[2][1])) / 3.0
	# a un lado de la pista, poco por delante: arrancan y nos pasan rozando
	var cam1 := _pista(s_lider + 16.0, lat_med + (ancho * 0.5 if lat_med < 0.0 else -ancho * 0.5), 0.6)
	var p1: Array = []
	var t := a0
	while t <= a1 + 1e-3:
		var mira := _corredor(t, 1, 1.0).lerp(_corredor(t, 3, 1.0), 0.5)
		p1.append(_punto(t - a0, cam1, mira, lerpf(40.0, 70.0, smoothstep(verde, a1, t))))
		t += 0.2
	# 2. Al lado del primero, a su velocidad, a 1,6 m del suelo: la pista pasa a toda velocidad.
	var b1 := a1 + 4.0
	var p2: Array = []
	t = a1
	while t <= b1 + 1e-3:
		var c: Array = _corredores_en(t)[0]
		var desde := _pista(float(c[0]) - 5.0, float(c[1]) + 4.5, 1.6)
		p2.append(_punto(t - a1, desde, _pista(float(c[0]) + 6.0, float(c[1]), 1.1), 72.0))
		t += 0.2
	# 3. Quietos junto a la pista, muy bajos: pasan los tres rozando la camara.
	var c1 := b1 + 4.5
	var pasa := float(_corredores_en(b1 + 2.4)[0][0])
	var cam3 := _pista(pasa, -(ancho * 0.5 + 0.8), 0.7)
	var p3: Array = []
	t = b1
	while t <= c1 + 1e-3:
		p3.append(_punto(t - b1, cam3, _corredor(t, 2, 1.0), 48.0))
		t += 0.15
	# 4. Fija y abierta junto a una curva de mas adelante, en alto: gira siguiendo al primero
	#    (aunque vayan unos metros por delante o por detras de la cuenta, caben).
	var d1 := c1 + 5.0
	var s4 := float(_corredores_en(c1 + 2.5)[0][0])
	var cam4 := _pista(s4, -(ancho * 0.5 + 28.0), 10.0)
	var p4: Array = []
	t = c1
	while t <= d1 + 1e-3:
		p4.append(_punto(t - c1, cam4, _corredor(t, 2, 0.5), 46.0))
		t += 0.25
	an["planos"] = [
		_plano(p1, {"entra": 0.8}),
		_plano(p2),
		_plano(p3),
		_plano(p4, {"sale": 1.4, "rotulos": [{"texto": "CORRE. APUESTA. GANA.", "desde": 1.2, "hasta": 4.4, "pos": "abajo", "tam": 58}]}, true),
	]
	an["guion"] = _guion_tramos([[a0, d1]], _gc["guion"])
	# El sol a la espalda de la recta de salida (la camara de al lado mira hacia delante).
	var rumbo := _marco_p().basis.inverse() * (_cc.rumbo_en(_ce, s_lider) as Vector3)
	an["escenario"]["sol"] = _sol((-rumbo + _u.cross(rumbo) * 0.5).normalized(), 42.0)
	an["escenario"]["nubes"] = 0.25
	print("  carrera: %.1f-%.1f s de la simulacion (verde %.1f)" % [a0, d1, verde])
	return an


# ------------------------------------------------------------
#  La maravilla: la nave cruza por debajo de un arco de roca gigante
# ------------------------------------------------------------
#
# MARAVILLA=arco en el banco (le llega MARAVILLA_ID). El arco va en el marco de la maravilla
# (Basis(ex, n, ez) con su giro, MaravillasPlaneta.gd): las patas, a lo largo de su X; se cruza
# por su Z. _ref, _u, _e1 (el paso) y _e2 pasan a ser los del arco.

var _mv_alto := 150.0
var _mv_base := Vector3.ZERO     # el suelo del centro del arco (marco del planeta)


func _prepara_maravilla() -> bool:
	var mv: Node = _P.find_child("Maravillas", true, false)
	var id := OS.get_environment("MARAVILLA_ID")
	var m: Dictionary = {}
	for x in (mv.lista if mv else []):
		if str(x.get("id", "")) == id:
			m = x
	if m.is_empty():
		print("MAL no llega la maravilla ", id)
		return false
	var cont: Node3D = mv.get_parent()
	var n := Vector3(float(m["nx"]), float(m["ny"]), float(m["nz"])).normalized()
	var ex := Vector3(float(m["ex"][0]), float(m["ex"][1]), float(m["ex"][2]))
	var ez := Vector3(float(m["ez"][0]), float(m["ez"][1]), float(m["ez"][2]))
	var g := float(m.get("giro", 0.0))
	var paso := ex * sin(g) + ez * cos(g)
	var aP := func(v: Vector3) -> Vector3: return (_marco_p().basis.inverse() * (cont.global_basis * v))
	_u = (aP.call(n) as Vector3).normalized()
	_e1 = (aP.call(paso) as Vector3).normalized()
	_e1 = (_e1 - _u * _e1.dot(_u)).normalized()
	_e2 = _e1.cross(_u).normalized()
	_mv_base = _local(cont.to_global(n * (float(m["r0"]) + float(m.get("y", 0.0)))))
	_ref = _mv_base
	_suelo_ref = _ref.length()
	_mv_alto = float(m["alto"])
	print("  maravilla %s (%s, %.0f m de alto)" % [m.get("nombre"), m.get("modelo"), _mv_alto])
	_camara_temporal(_marco_p() * (_mv_base + _u * _mv_alto * 0.5 - _e1 * _mv_alto * 3.0))
	var t0 := Time.get_ticks_msec()
	while not mv.montadas().has(id) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	await _espera(4.0)
	return mv.montadas().has(id)


func _escena_maravilla() -> Dictionary:
	var an := C.nueva("trailer_maravilla")
	var A := _mv_alto
	var f := _e1
	var s := _e2
	var b := _mv_base
	var vano := b + _u * A * 0.38          # por donde se cruza
	var tray := [
		[0.0, _sitio(-1500, 260, 160)],
		[4.0, _sitio(-700, 90, 90)],
		[7.0, vano - f * 60.0],
		[8.0, vano + f * 40.0],
		[11.0, _sitio(650, -120, 90)],
		[15.0, _sitio(1300, -420, 260)],
	]
	an["tomas"] = [_toma_nave(tray)]
	# 1. Plano general de lado: el arco entero, la nave llega a lo lejos.
	var c1 := b - f * A * 2.6 + s * A * 1.5 + _u * A * 0.3
	var p1 := [_punto(0.0, c1, b + _u * A * 0.45 - f * A * 0.6, 42.0), _punto(6.2, c1 + f * A * 0.35, b + _u * A * 0.42 - f * A * 0.2, 42.0)]
	# 2. Al otro lado del arco, mirando a traves de el: la nave lo cruza y nos pasa al lado.
	var c2 := b + f * A * 1.3 + s * A * 0.12 + _u * A * 0.3
	var p2 := _seguimiento(tray, 6.2, 8.8, 0.2, func(_t): return c2, 52.0)
	# 3. Detras de ella al salir: el arco se queda atras.
	var p3 := _seguimiento(tray, 8.8, 11.6, 0.25, func(t):
		var p := _en(tray, t)
		var v := (_en(tray, t + 0.1) - p).normalized()
		return p - v * 36.0 + p.normalized() * 9.0 - v.cross(p.normalized()).normalized() * 10.0, 60.0, 0.3)
	# 4. Muy lejos: el arco al contraluz y la nave que se pierde subiendo.
	var c4 := b + f * A * 9.0 + s * A * 3.0 + _u * A * 0.6
	var p4 := [_punto(0.0, c4, b + _u * A * 0.4, 38.0), _punto(3.4, c4 - s * A * 0.3, b + _u * A * 0.45 + f * A * 2.0, 38.0)]
	an["planos"] = [
		_plano(p1, {"entra": 1.2}, true),
		_plano(p2),
		_plano(p3),
		_plano(p4, {"sale": 1.4, "rotulos": [{"texto": "EXPLORA LO DESCONOCIDO", "desde": 0.6, "hasta": 3.2, "pos": "abajo", "tam": 58}]}, true),
	]
	# Atardecer de lado: luz rasante que marca la roca, y contraluz en el ultimo plano.
	an["escenario"]["sol"] = _sol((-f * 0.75 + s * 0.65).normalized(), 14.0)
	an["escenario"]["nubes"] = 0.25
	return an


# ------------------------------------------------------------
#  La ciudad de noche: llega entre las torres y se posa en el hangar
# ------------------------------------------------------------
#
# CIUDAD=1 en el banco (la nave, 40 m sobre la cubierta del hangar). Noche: el sol, 20 grados
# bajo el horizonte (las luces de la ciudad se encienden solas con LuzSitio).

func _escena_ciudad() -> Dictionary:
	var an := C.nueva("trailer_ciudad")
	var de := _horiz(0.6)
	var lado := _u.cross(de).normalized()
	var P := func(v: Vector3, alto: float) -> Vector3: return _sobre_pista(v.dot(_e1), v.dot(_e2), alto)
	var tray := [
		[0.0, P.call(de * 1900 + lado * 420, 330)],
		[5.0, P.call(de * 760 + lado * 140, 190)],
		[9.0, P.call(de * 190 + lado * 20, 70)],
		[12.0, P.call(Vector3.ZERO, 16)],
		[14.5, P.call(Vector3.ZERO, 3.4)],
		[16.0, P.call(Vector3.ZERO, 3.4)],
	]
	an["tomas"] = [_toma_nave(tray)]
	# 1. Desde lo alto, la ciudad iluminada; la nave cruza de lado bajando hacia ella.
	var c1: Vector3 = P.call(de * 900 - lado * 520, 260)
	var p1: Array = []
	var t := 0.0
	while t <= 5.5 + 1e-3:
		p1.append(_punto(t, c1 + lado * t * 6.0, (_en(tray, t) as Vector3).lerp(P.call(Vector3.ZERO, 0.0), 0.35), 52.0))
		t += 0.25
	# 2. Detras de ella, entre las torres.
	var p2 := _seguimiento(tray, 5.5, 10.0, 0.25, func(t):
		var p := _en(tray, t)
		var v := (_en(tray, t + 0.1) - p).normalized()
		return p - v * 38.0 + p.normalized() * 10.0 + v.cross(p.normalized()).normalized() * 12.0, 60.0, 0.3)
	# 3. Desde la cubierta, bajo: se posa con las luces del tren.
	var c3: Vector3 = P.call(-de * 55 + lado * 60, 5.0)
	var p3 := [_punto(0.0, c3, P.call(Vector3.ZERO, 22.0), 50.0), _punto(6.0, c3 + lado * 6.0, P.call(Vector3.ZERO, 4.0), 44.0)]
	an["planos"] = [
		_plano(p1, {"entra": 1.0}),
		_plano(p2),
		_plano(p3, {"sale": 1.5, "rotulos": [{"texto": "CIUDADES QUE NUNCA DUERMEN", "desde": 2.5, "hasta": 5.6, "pos": "abajo", "tam": 56}]}, true),
	]
	an["escenario"]["sol"] = _sol(-de, -20.0)
	an["escenario"]["nubes"] = 0.15
	return an


# ------------------------------------------------------------
#  El espacio: la nave sale de un campo de asteroides y salta
# ------------------------------------------------------------
#
# SALTO=1 en el banco (parado junto a la estacion del inicio). Se busca el yacimiento de
# asteroides mas cercano: alrededor lleva su nube de rocas de 2,2 km (SpaceEnvironment). Todo en
# el marco del espacio (el del mundo). Al final, el hiperespacio del juego desde el morro (guion).

var _ast := Vector3.ZERO       # el centro del yacimiento


func _prepara_espacio() -> bool:
	var nave: Node3D = _main.local_ship_node
	var mejor := INF
	for k in _main.active_ships:
		var n = _main.active_ships[k]
		if is_instance_valid(n) and str(n.get("entity_type")) == "asteroid":
			var d := (n as Node3D).global_position.distance_to(nave.global_position)
			if d < mejor:
				mejor = d
				_ast = (n as Node3D).global_position
	if mejor == INF:
		print("MAL no hay asteroides en el sistema")
		return false
	print("  yacimiento a %.0f m de la nave" % mejor)
	_camara_temporal(_ast + Vector3(0, 200, 900))
	await _espera(5.0)
	return true


# La toma de la nave por una trayectoria en el espacio: morro por donde va, alabeo en los giros
# (con la vertical del mundo).
func _toma_espacio(tray: Array) -> Dictionary:
	var fin := float(tray[tray.size() - 1][0])
	var muestras: Array = []
	var alabeo := 0.0
	var rumbo_prev := Vector3.ZERO
	for i in range(int(ceil(fin * HZ)) + 1):
		var t := minf(i / HZ, fin)
		var p := _en(tray, t)
		var v := (_en(tray, minf(t + 0.05, fin + 0.05)) - _en(tray, maxf(t - 0.05, 0.0))) / 0.1
		var f := v.normalized() if v.length() > 1.0 else Vector3.FORWARD
		var giro := 0.0
		if rumbo_prev != Vector3.ZERO:
			giro = rumbo_prev.cross(f).dot(Vector3.UP) * HZ
		rumbo_prev = f
		alabeo = lerpf(alabeo, clampf(-giro * 1.6, -0.7, 0.7), 0.12)
		var x := Vector3.UP.cross(f).normalized()
		var b := Basis(x, f.cross(x).normalized(), f).orthonormalized()
		b = Basis(f, alabeo) * b
		muestras.append(C.muestra(t, Transform3D(b, p), true, -1, 0.0, Quaternion.IDENTITY))
	return {"nombre": "nave", "ancla": "espacio", "inicio": 0.0,
		"actores": {"yo_nave": {"nombre": "Mi nave", "tipo": "nave", "anims": [], "muestras": muestras}}}


func _punto_e(t: float, pos: Vector3, mira: Vector3, fov: float) -> Dictionary:
	return C.punto_de(Transform3D(Basis.IDENTITY, pos).looking_at(mira, Vector3.UP), t, fov)


func _plano_e(puntos: Array, montaje: Dictionary = {}, suave := false) -> Dictionary:
	var p := C.plano_nuevo("libre", "espacio", "")
	p["puntos"] = puntos
	p["suave"] = suave
	if not montaje.is_empty():
		p["montaje"].merge(montaje, true)
	return p


func _escena_espacio() -> Dictionary:
	var an := C.nueva("trailer_espacio")
	var A := _ast
	var f := Vector3(1, 0, 0.35).normalized()
	var s := Vector3.UP.cross(f).normalized()
	var U := Vector3.UP
	# Entra en la nube, zigzaguea entre las rocas, sale y se alinea para saltar.
	var tray := [
		[0.0, A - f * 1500.0 + s * 260.0 + U * 120.0],
		[3.5, A - f * 700.0 - s * 60.0 + U * 40.0],
		[6.5, A - f * 120.0 + s * 140.0 - U * 30.0],
		[9.5, A + f * 520.0 - s * 40.0 + U * 20.0],
		[12.5, A + f * 1200.0 + U * 60.0],
		[16.0, A + f * 2000.0 + U * 90.0],
	]
	an["tomas"] = [_toma_espacio(tray)]
	# 1. Quietos en la nube: la nave aparece entre las rocas y nos pasa cerca.
	var c1 := A - f * 560.0 + s * 30.0 + U * 25.0
	var p1: Array = []
	var t := 0.0
	while t <= 5.0 + 1e-3:
		p1.append(_punto_e(t, c1 + f * t * 4.0, _en(tray, t), lerpf(38.0, 64.0, smoothstep(2.0, 4.6, t))))
		t += 0.25
	# 2. Detras, a 40 m: el zigzag entre las rocas.
	var p2: Array = []
	t = 5.0
	while t <= 10.0 + 1e-3:
		var p := _en(tray, t)
		var v := (_en(tray, t + 0.1) - p).normalized()
		p2.append(_punto_e(t - 5.0, p - v * 42.0 + U * 9.0 + v.cross(U).normalized() * 8.0, _en(tray, t + 0.3), 62.0))
		t += 0.25
	# 3. Desde el morro, mirando adelante: la palanca, y el hiperespacio.
	var p3: Array = []
	t = 10.0
	while t <= 16.0 + 1e-3:
		var p := _en(tray, t)
		var v := (_en(tray, t + 0.1) - p).normalized()
		p3.append(_punto_e(t - 10.0, p + v * 32.0 + U * 3.5, p + v * 400.0, 70.0))
		t += 0.25
	an["planos"] = [
		_plano_e(p1, {"entra": 1.0}),
		_plano_e(p2),
		_plano_e(p3, {"sale": 1.2, "rotulos": [{"texto": "UNA GALAXIA SIN FINAL", "desde": 3.6, "hasta": 5.8, "pos": "centro", "tam": 64}]}),
	]
	# El salto: 1,5 s de entrada desde el segundo 12 y el tunel.
	an["guion"] = [{"t": 11.8, "efecto": "hiper_entrada", "dur": 1.6}, {"t": 13.4, "efecto": "hiper_tunel"}]
	return an


# ------------------------------------------------------------
#  Aterrizaje en un pueblo de cada bioma (ESCENA=pueblo_<bioma>)
# ------------------------------------------------------------
#
# El de la costa, para cualquier pueblo: llega por donde el terreno esta mas abierto, pasa
# rasante, la persecucion y se posa en la pista. La luz y las nubes, las del bioma; el rotulo,
# el nombre del pueblo (PUEBLO_NOMBRE, del banco) con su bioma.
#
#   desierto  PUEBLO=dia DESIERTO=1         nieve    PUEBLO=dia NIEVE=1
#   bosque    PUEBLO=dia TEMPLADO=bosque    pantano  PUEBLO=dia EXOTICO=pantano
#   mar       PUEBLO=dia FLOTANTE=1

const BIOMAS := {
	"desierto": {"texto": "DESIERTO", "sol": 24.0, "nubes": 0.05},
	"nieve": {"texto": "TIERRAS HELADAS", "sol": 12.0, "nubes": 0.45},
	"bosque": {"texto": "BOSQUES", "sol": 20.0, "nubes": 0.3},
	"pantano": {"texto": "PANTANOS", "sol": 7.0, "nubes": 0.4},
	"mar": {"texto": "MAR ABIERTO", "sol": 22.0, "nubes": 0.2},
}


func _escena_pueblo() -> Dictionary:
	var bioma := ESCENA.substr(7)
	var b: Dictionary = BIOMAS.get(bioma, {"texto": bioma.to_upper(), "sol": 18.0, "nubes": 0.2})
	var a := _rumbo_abierto(2500.0)
	var de := _horiz(a)              # de donde viene (lo mas abierto y bajo)
	var lado := _u.cross(de).normalized()
	var an := C.nueva("trailer_" + ESCENA)
	var tray := [
		[0.0, _h(de * 2300 + lado * 120, 120)],
		[4.0, _h(de * 700 + lado * 25, 30)],
		[8.0, _h(de * 280 - lado * 60, 40)],
		[12.0, _sobre_pista((de * 70).dot(_e1), (de * 70).dot(_e2), 28)],
		[15.0, _sobre_pista(0, 0, 9)],
		[17.5, _sobre_pista(0, 0, 3.2)],
		[19.0, _sobre_pista(0, 0, 3.2)],
	]
	an["tomas"] = [_toma_nave(tray)]
	# 1. Baja, en el camino de llegada: la nave aparece a lo lejos y pasa por encima.
	var cam1 := _h(de * 900 - lado * 25, 14)
	var p1 := _seguimiento(tray, 0.0, 5.0, 0.25, func(_t): return cam1, 30.0)
	for k in range(p1.size()):
		p1[k]["fov"] = lerpf(24.0, 75.0, smoothstep(2.0, 4.2, float(p1[k]["t"])))
	# 2. Persecucion: detras y a un lado, un poco por encima.
	var p2 := _seguimiento(tray, 5.0, 11.0, 0.4, func(t):
		var p := _en(tray, t)
		var v := (_en(tray, t + 0.1) - p).normalized()
		return p - v * 34.0 + p.normalized() * 8.0 + v.cross(p.normalized()).normalized() * 13.0, 62.0, 0.3)
	# 3. Desde el lado por donde llega, a media altura: el pueblo entero y la nave posandose.
	var mira3 := _sobre_pista(0, 0, 4)
	var p3 := [_punto(0.0, _sobre_pista((de * 200 + lado * 140).dot(_e1), (de * 200 + lado * 140).dot(_e2), 45), mira3, 48.0),
		_punto(8.0, _sobre_pista((de * 165 + lado * 165).dot(_e1), (de * 165 + lado * 165).dot(_e2), 32), mira3, 42.0)]
	var nombre := OS.get_environment("PUEBLO_NOMBRE")
	var rot: Array = [{"texto": str(b["texto"]), "desde": 2.5, "hasta": 7.0, "pos": "abajo", "tam": 56}]
	if nombre != "":
		rot.append({"texto": nombre.to_upper(), "desde": 3.0, "hasta": 7.0, "pos": "abajo_izq", "tam": 30})
	an["planos"] = [
		_plano(p1, {"entra": 1.0}),
		_plano(p2),
		_plano(p3, {"sale": 1.5, "rotulos": rot}, true),
	]
	an["escenario"]["sol"] = _sol((-de * 0.8 + lado * 0.6).normalized(), float(b["sol"]))
	an["escenario"]["nubes"] = float(b["nubes"])
	return an


# ------------------------------------------------------------
#  Primera persona (ESCENA=fps_*): a pie, con el arma en la mano
# ------------------------------------------------------------
#
# La camara va a la altura de los ojos con el balanceo del paso; los brazos y el arma los pone el
# director (escenario "arma", fps/ViewModel.gd) y los disparos, el guion (efecto arma_disparo).

const OJOS := 1.66


# Un punto del planeta (marco del planeta) a ras de la pista del pueblo, en coordenadas (x, z)
# del plano tangente (x por _e1, z por _e2).
func _pt(x: float, z: float, alto := 0.0) -> Vector3:
	return _sobre_pista(x, z, alto)


func _xz(p: Vector3) -> Vector2:
	var d := p.normalized() * _R - _u * _R
	return Vector2(d.dot(_e1), d.dot(_e2))


# ¿Se puede andar en linea recta de a a b (plano tangente) sin chocar con nada a la altura del pecho?
func _paso_libre(a: Vector2, b: Vector2) -> bool:
	var ga := _marco_p() * _pt(a.x, a.y, 1.0)
	var gb := _marco_p() * _pt(b.x, b.y, 1.0)
	var q := PhysicsRayQueryParameters3D.create(ga, gb)
	q.hit_back_faces = true
	var w := _P.get_world_3d().direct_space_state
	if not w.intersect_ray(q).is_empty():
		return false
	# y un palmo mas abajo (vallas, cajas)
	q = PhysicsRayQueryParameters3D.create(_marco_p() * _pt(a.x, a.y, 0.45), _marco_p() * _pt(b.x, b.y, 0.45))
	q.hit_back_faces = true
	return w.intersect_ray(q).is_empty()


# Camino a pie de a a b (A* en una rejilla de `celda` m sobre la pista, con rayos), ya estirado
# (solo los puntos de giro). Si no hay camino, la linea recta.
func _camino(a: Vector2, b: Vector2, celda := 1.5, margen := 40.0) -> Array:
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * margen
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * margen
	var nx := int(ceil((hi.x - lo.x) / celda)) + 1
	var nz := int(ceil((hi.y - lo.y) / celda)) + 1
	var aC := func(p: Vector2) -> Vector2i: return Vector2i(clampi(int(round((p.x - lo.x) / celda)), 0, nx - 1), clampi(int(round((p.y - lo.y) / celda)), 0, nz - 1))
	var aP := func(c: Vector2i) -> Vector2: return lo + Vector2(c.x, c.y) * celda
	var ini: Vector2i = aC.call(a)
	var fin: Vector2i = aC.call(b)
	var g := {ini: 0.0}
	var de := {}
	var abiertos := [ini]
	var cerrado := {}
	var vecinos := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	var n := 0
	while not abiertos.is_empty() and n < 6000:
		n += 1
		var mejor := 0
		var fm := INF
		for i in abiertos.size():
			var c: Vector2i = abiertos[i]
			var f: float = float(g[c]) + (aP.call(c) as Vector2).distance_to(aP.call(fin))
			if f < fm:
				fm = f
				mejor = i
		var c: Vector2i = abiertos[mejor]
		abiertos.remove_at(mejor)
		if c == fin:
			break
		cerrado[c] = true
		for v in vecinos:
			var o: Vector2i = c + v
			if o.x < 0 or o.y < 0 or o.x >= nx or o.y >= nz or cerrado.has(o):
				continue
			if not _paso_libre(aP.call(c), aP.call(o)):
				cerrado[o] = cerrado.get(o, false)
				continue
			var ng: float = float(g[c]) + (aP.call(c) as Vector2).distance_to(aP.call(o))
			if ng < float(g.get(o, INF)):
				g[o] = ng
				de[o] = c
				if not o in abiertos:
					abiertos.append(o)
	if not de.has(fin):
		print("  (sin camino a pie: en linea recta)")
		return [a, b]
	var celdas: Array = [fin]
	while celdas[0] != ini:
		celdas.push_front(de[celdas[0]])
	var pts: Array = [a]
	for c in celdas.slice(1, celdas.size() - 1):
		pts.append(aP.call(c))
	pts.append(b)
	# Estirar: de cada punto, al mas lejano que se vea en linea recta.
	var out: Array = [pts[0]]
	var i := 0
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not _paso_libre(pts[i], pts[j]):
			j -= 1
		out.append(pts[j])
		i = j
	return out


# La camara a pie por los puntos [[x, z, alto_suelo], ...] (plano tangente), a `vel` m/s, desde
# el segundo t0 de la animatica: [[t, pos_ojos, mira], ...] con el balanceo del paso.
func _anda(puntos: Array, vel: float, t0: float, mira_lejos := 4.0) -> Array:
	# Remuestreo a pasos de 10 cm a lo largo del camino.
	var ruta: Array = []
	for k in range(puntos.size() - 1):
		var a: Vector3 = puntos[k]
		var b: Vector3 = puntos[k + 1]
		var l := Vector2(b.x - a.x, b.y - a.y).length()
		var n := maxi(1, int(ceil(l / 0.1)))
		for s in range(n):
			ruta.append(a.lerp(b, float(s) / n))
	ruta.append(puntos[puntos.size() - 1])
	var largo := 0.0
	var acum: Array = [0.0]
	for k in range(1, ruta.size()):
		largo += Vector2(ruta[k].x - ruta[k - 1].x, ruta[k].y - ruta[k - 1].y).length()
		acum.append(largo)
	var en := func(s: float) -> Vector3:
		var k := acum.bsearch(clampf(s, 0.0, largo))
		k = clampi(k, 1, ruta.size() - 1)
		var f := (s - float(acum[k - 1])) / maxf(float(acum[k]) - float(acum[k - 1]), 1e-4)
		return (ruta[k - 1] as Vector3).lerp(ruta[k], clampf(f, 0.0, 1.0))
	var out: Array = []
	var dur := largo / vel
	var t := 0.0
	var paso := 1.0 / 15.0
	var dir_antes := Vector2(1, 0)
	while t <= dur + 1e-3:
		var s := t * vel
		var p: Vector3 = en.call(s)
		var q: Vector3 = en.call(s + mira_lejos)
		# el paso: sube y baja dos veces por zancada (zancada de 1,5 m) y se mece un poco de lado
		var fase := s / 1.5 * TAU
		var bob := absf(sin(fase)) * 0.045
		var dir := Vector2(q.x - p.x, q.y - p.y)
		# al final del camino (q ya no va por delante): el ultimo rumbo
		if dir.length() > 0.6:
			dir_antes = dir.normalized()
		dir = dir_antes
		var lado := Vector2(-dir.y, dir.x) * sin(fase * 0.5) * 0.025
		var ojo := _pt(p.x + lado.x, p.y + lado.y, p.z + OJOS + bob)
		var mira := _pt(p.x + dir.x * mira_lejos, p.y + dir.y * mira_lejos, p.z + OJOS - 0.35)
		out.append([t0 + t, ojo, mira])
		t += paso
	return out


func _planos_de(muestras: Array, fov: float, montaje: Dictionary = {}) -> Dictionary:
	var t0 := float(muestras[0][0])
	var pts: Array = []
	for m in muestras:
		pts.append(_punto(float(m[0]) - t0, m[1], m[2], fov))
	return _plano(pts, montaje)


# --- Paseo por el pueblo del desierto hasta la cantina, y dentro ---

var _cantina: Node3D = null


func _prepara_fps_pueblo() -> bool:
	var nave: Node3D = _main.local_ship_node
	var mejor := INF
	for n in get_nodes_in_group("local_pueblo"):
		if str(n.get("tipo")) != "cantina":
			continue
		var d := (n as Node3D).global_position.distance_to(nave.global_position)
		if d < mejor:
			mejor = d
			_cantina = n
	if _cantina == null:
		print("MAL no hay cantina en el pueblo")
		return false
	print("  cantina a %.0f m de la nave" % mejor)
	_camara_temporal(_cantina.global_position + (_cantina.global_position - _P.global_position).normalized() * 30.0)
	await _espera(5.0)
	return true


# Del marco de la cantina al plano tangente: [x, z, alto sobre la pista].
func _de_cantina(l: Vector3) -> Vector3:
	var p := _local(_cantina.to_global(l))
	var xz := _xz(p)
	return Vector3(xz.x, xz.y, p.length() - _suelo_ref)


func _escena_fps_pueblo() -> Dictionary:
	var an := C.nueva("trailer_fps_pueblo")
	var sala: AABB = _cantina.get("_sala")
	var puertas: Array = _cantina.get("_puertas")
	var xp := (float(puertas[0][0]) + float(puertas[0][1])) * 0.5 if not puertas.is_empty() else sala.get_center().x
	var z0 := sala.position.z
	var suelo := float(_cantina.get("_suelo_y"))
	var fuera := _de_cantina(Vector3(xp, 0.0, z0 - 5.0))
	var umbral := _de_cantina(Vector3(xp, suelo, z0 + 0.6))
	var dentro := _de_cantina(Vector3(xp, suelo, z0 + 3.0))
	# La barra: su punto medio, y quedarse a metro y medio de ella.
	var barra: Array = (_cantina.get("_anclas") as Dictionary).get("barra", [])
	var bl := sala.get_center()
	if barra.size() >= 2:
		bl = (Vector3(float(barra[0][0]), float(barra[0][1]), float(barra[0][2])) + Vector3(float(barra[1][0]), float(barra[1][1]), float(barra[1][2]))) * 0.5
	var hacia_barra := _de_cantina(Vector3(bl.x, suelo, bl.z) + (Vector3(xp, suelo, z0 + 3.0) - Vector3(bl.x, suelo, bl.z)).normalized() * 1.6)
	# Por la calle, paralelo a la fachada de la cantina (a 5 m de ella), y luego hacia la puerta:
	# del lado por el que la calle esta libre (un puesto sin colision no lo ve el rayo: por el
	# centro de la calle se tropezaba con alguno).
	var lado_libre := 1.0
	var mejor := -1.0
	for sg in [1.0, -1.0]:
		var libre := 0.0
		for k in range(1, 9):
			var a := _de_cantina(Vector3(xp + sg * (k - 1) * 3.0, 0.0, z0 - 5.0))
			var b := _de_cantina(Vector3(xp + sg * k * 3.0, 0.0, z0 - 5.0))
			if not _paso_libre(Vector2(a.x, a.y), Vector2(b.x, b.y)):
				break
			libre += 3.0
		if libre > mejor:
			mejor = libre
			lado_libre = sg
	var largo_calle := clampf(mejor, 9.0, 24.0)
	var inicio := _de_cantina(Vector3(xp + lado_libre * largo_calle, 0.0, z0 - 5.5))
	var giro_p := _de_cantina(Vector3(xp + lado_libre * 2.5, 0.0, z0 - 5.0))
	var tramo: Array = [Vector3(inicio.x, inicio.y, 0.0), Vector3(giro_p.x, giro_p.y, 0.0), Vector3(fuera.x, fuera.y, 0.0)]
	print("  por la calle: %.0f m libres" % mejor)
	var paseo := tramo + [umbral, dentro, hacia_barra]
	var m1 := _anda(paseo, 2.4, 0.0)
	var fin := float(m1[m1.size() - 1][0])
	# Ya en la barra: mira despacio a un lado y a otro (la sala, la gente, las tragaperras).
	var ojo: Vector3 = m1[m1.size() - 1][1]
	var arriba := ojo.normalized()
	var bp := _de_cantina(Vector3(bl.x, suelo, bl.z))
	var adelante: Vector3 = _pt(bp.x, bp.y, bp.z + 1.3) - ojo
	adelante -= arriba * adelante.dot(arriba) * 0.7
	if adelante.length() < 0.5:
		adelante = (m1[m1.size() - 1][2] as Vector3) - ojo
	var m2: Array = []
	for k in range(61):
		var t := k / 15.0
		var giro := sin(t / 4.0 * PI) * -1.1
		m2.append([fin + 1.0 / 15.0 + t, ojo, ojo + adelante.rotated(arriba, giro)])
	an["planos"] = [
		_planos_de(m1, 72.0, {"entra": 0.8}),
		_planos_de(m2, 72.0, {"sale": 1.2, "rotulos": [{"texto": "ENTRA EN CUALQUIER SITIO", "desde": 1.2, "hasta": 3.8, "pos": "abajo", "tam": 52}]}),
	]
	# La nave, posada en la pista (detras, al empezar).
	var posada := _pt(0, 0, 3.2)
	an["tomas"] = [_toma_nave([[0.0, posada], [fin + 5.0, posada]])]
	an["escenario"]["sol"] = _sol((_e1 * 0.6 + _e2 * 0.8).normalized(), 30.0)
	an["escenario"]["nubes"] = 0.05
	an["escenario"]["arma"] = "pistola_ligera"
	return an


# --- Cavadores: a pie en las dunas, la arena se mueve y uno sale debajo ---
#
# Un nido al azar de verdad (CavadoresPlaneta: hash por celda, el mismo en el render), y la camara a
# pie cerca: el escenario "presencia" hace que lo sientan como alguien a pie. Se acercan bajo la
# arena, salen y embisten; a los tiros (efecto arma_disparo, con su rayo) se zambullen y huyen.

var _nido := Vector3.ZERO


func _prepara_fps_cavadores() -> bool:
	var cav: Node = null
	for n in get_nodes_in_group("cavadores_planeta"):
		if (n as Node3D).get_parent() and _P.is_ancestor_of(n):
			cav = n
	if cav == null:
		print("MAL el planeta no tiene cavadores")
		return false
	var cont: Node3D = cav.get_parent()
	var nd: Vector3 = cont.to_local((_main.local_ship_node as Node3D).global_position).normalized()
	var mejor := INF
	var paso: float = cav.CELDA * 0.5
	var x := -15000.0
	while x <= 15000.0:
		var y := -15000.0
		while y <= 15000.0:
			var G: Dictionary = cav._grupo(cav._celda(cav._mueve_dir(nd, x, y)))
			if not G.is_empty():
				var d := (G["nido"] as Vector3).angle_to(nd)
				if d < mejor:
					mejor = d
					_nido = G["nido"]
			y += paso
		x += paso
	if mejor == INF:
		print("MAL ningun nido de cavadores cerca")
		return false
	var aP := func(v: Vector3) -> Vector3: return (_marco_p().basis.inverse() * (cont.global_basis * v)).normalized()
	_u = aP.call(_nido)
	_e1 = _u.cross(Vector3.UP if absf(_u.y) < 0.9 else Vector3.RIGHT).normalized()
	_e2 = _e1.cross(_u).normalized()
	_ref = _u * _suelo(_u)
	_suelo_ref = _ref.length()
	print("  nido de cavadores a %.0f m de la nave" % (mejor * _R))
	_camara_temporal(_marco_p() * (_ref + _u * 60.0))
	await _espera(6.0)
	return true


func _escena_fps_cavadores() -> Dictionary:
	var an := C.nueva("trailer_fps_cavadores")
	# A 30 m del nido, andando hacia el 10 m; se para, mira, y aguanta lo que salga.
	var desde := -_e1 * 30.0
	var hasta := -_e1 * 18.0
	var ojo := func(v: Vector3, b: float) -> Vector3: return _sitio(v.dot(_e1), v.dot(_e2), OJOS + b)
	var pts: Array = []
	var t := 0.0
	while t <= 16.0 + 1e-3:
		var k := clampf(t / 6.0, 0.0, 1.0)
		var p: Vector3 = desde.lerp(hasta, k)
		var andando := t < 6.0
		var bob := absf(sin(t * 1.4 * PI)) * 0.04 if andando else sin(t * 2.0) * 0.006
		# mira al nido; a ratos, un poco a los lados (escudriña la arena)
		var mira_v: Vector3 = Vector3.ZERO + _e2 * (sin(t * 0.7) * 6.0 if t > 6.0 and t < 9.5 else 0.0)
		pts.append(_punto(t, ojo.call(p, bob), _sitio(mira_v.dot(_e1), mira_v.dot(_e2), 0.6), 74.0))
		t += 1.0 / 15.0
	an["planos"] = [_plano(pts, {"entra": 0.8, "sale": 1.2, "rotulos": [{"texto": "NO TODO LO QUE SE MUEVE BAJO LA ARENA ES ARENA", "desde": 13.0, "hasta": 15.6, "pos": "abajo", "tam": 44}]})]
	# Tiros: una rafaga cuando ya ha salido alguno (o para que salgan corriendo).
	var g: Array = []
	for i in range(7):
		g.append({"t": 10.6 + i * 0.17, "efecto": "arma_disparo", "dur": 0.2})
	g.append({"t": 12.4, "efecto": "arma_recarga", "dur": 1.6})
	an["guion"] = g
	an["escenario"]["sol"] = _sol((_e1 * 0.5 + _e2 * 0.85).normalized(), 28.0)
	an["escenario"]["nubes"] = 0.05
	an["escenario"]["arma"] = "rifle_pulsos"
	an["escenario"]["presencia"] = true
	return an


# --- Tiroteo en una base del desierto ---
#
# La pelea la simula el banco con la IA de los guardias (server/tests/_guion_base.js -> GUION_BASE,
# BASE=1): lo que manda el servidor va al guion (guardias, sus tiros, bajas, alarma, la vida que
# nos quitan). La camara va por donde iba el piloto, en el marco de la base (el holder de
# BaseDesierto, el mismo de GuardiasBase); en cada rafaga apunta al guardia y dispara.

var _gb: Dictionary = {}
var _hb: Node3D = null      # el holder de la base


func _prepara_fps_base() -> bool:
	# El sistema de la base es de los generados: el cliente puede recargar el sector despues de
	# entrar (se lleva la nave y el planeta que se eligio). Se espera a que haya bases y nave.
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 90000:
		var nv = _main.local_ship_node
		if get_nodes_in_group("bases_desierto").size() > 0 and nv != null and is_instance_valid(nv):
			break
		await process_frame
	await _espera(3.0)
	var pid := OS.get_environment("PLANETA_ID")
	var t2 := Time.get_ticks_msec()
	while not (_main.active_ships.has(pid) and is_instance_valid(_main.active_ships[pid])) and Time.get_ticks_msec() - t2 < 30000:
		await process_frame
	if not _elige_planeta(pid):
		return false
	var f := FileAccess.open(OS.get_environment("GUION_BASE"), FileAccess.READ)
	if f == null:
		print("MAL no hay GUION_BASE")
		return false
	_gb = JSON.parse_string(f.get_as_text())
	var id := str(_gb["base"])
	var dv := OS.get_environment("BASE_DIR").split(",")
	var dirb := Vector3(float(dv[0]), float(dv[1]), float(dv[2])).normalized()
	_camara_temporal(_marco_p() * (dirb * (_suelo(dirb) + 120.0)))
	var t0 := Time.get_ticks_msec()
	while _hb == null and Time.get_ticks_msec() - t0 < 40000:
		for b in get_nodes_in_group("bases_desierto"):
			var n: Node3D = b.nodo_de(id)
			if n:
				_hb = n
		await process_frame
	if _hb == null:
		print("MAL no se monta la base ", id)
		for b in get_nodes_in_group("bases_desierto"):
			print("    bases_desierto en %s: %s" % [b.get_parent().name if b.get_parent() else "-", str((b.get("_bases") as Dictionary).keys())])
			for k in (b.get("_bases") as Dictionary):
				var e: Dictionary = b._bases[k]
				var cam := get_root().get_viewport().get_camera_3d()
				print("      %s a %.0f m de la camara, nodo %s" % [k, cam.global_position.distance_to(b.to_global(b.origen_de(e["datos"]))), str(e["nodo"])])
		return false
	await _espera(4.0)
	_ref = _local(_hb.global_position)
	_u = _ref.normalized()
	_e1 = _u.cross(Vector3.UP if absf(_u.y) < 0.9 else Vector3.RIGHT).normalized()
	_e2 = _e1.cross(_u).normalized()
	print("  base %s montada; tiroteo: %s" % [id, JSON.stringify(_gb["marcas"])])
	return true


func _de_base(v: Vector3) -> Vector3:
	return _local(_hb.to_global(v))


func _fila_base(lista: Array, t: float) -> Array:
	return lista[clampi(int(round(t * 10.0)), 0, lista.size() - 1)]


func _escena_fps_base() -> Dictionary:
	var an := C.nueva("trailer_fps_base")
	var dur := float(_gb["duracion"])
	var piloto: Array = _gb["piloto"]
	var guardias: Dictionary = _gb["guardias"]
	var rafagas: Array = _gb["rafagas"]
	# A quien se mira en cada instante: al blanco de la rafaga (y un poco antes, para llegar a el);
	# si no, al guardia vivo mas cercano; y al principio, al centro de la base.
	var blanco_en := func(t: float) -> Vector3:
		for r in rafagas:
			if t >= float(r["t0"]) - 0.6 and t <= float(r["t1"]) + 0.3:
				var g: Array = _fila_base(guardias[str(r["id"])], t)
				return Vector3(float(g[1]), float(g[2]) + 1.2, float(g[3]))
		var p: Array = _fila_base(piloto, t)
		var pv := Vector3(float(p[1]), float(p[2]), float(p[3]))
		var mejor := Vector3(0, pv.y + 2.0, 0)
		var dm := INF
		if t > 2.0:
			for id in guardias:
				var g: Array = _fila_base(guardias[id], t)
				if int(g[4]) == 0:
					continue
				var gv := Vector3(float(g[1]), float(g[2]) + 1.2, float(g[3]))
				var d := gv.distance_to(pv)
				if d < dm and d < 70.0:
					dm = d
					mejor = gv
		return mejor
	var pts: Array = []
	var mira_s := Vector3.ZERO
	var t := 0.0
	var alto_s := OJOS
	var fov_s := 70.0
	while t <= dur + 1e-3:
		var p: Array = _fila_base(piloto, t)
		var pv := Vector3(float(p[1]), float(p[2]), float(p[3]))
		# agachado al recargar: los ojos bajan
		alto_s = lerpf(alto_s, 1.05 if int(p[4]) == 1 else OJOS, 0.25)
		var andando: bool = t > 0.1 and float(_fila_base(piloto, t - 0.1)[1]) != float(p[1])
		var bob: float = absf(sin(t * 1.3 * TAU)) * 0.045 if andando else 0.0
		var objetivo: Vector3 = blanco_en.call(t)
		mira_s = objetivo if t == 0.0 else mira_s.lerp(objetivo, 0.35)
		# un temblor al disparar (la patada ya la pone el arma) y otro si nos dan
		var ojo := pv + Vector3(0, alto_s + bob, 0)
		# apuntando (con la mira) el campo se cierra
		var apunta := false
		for r in rafagas:
			if t >= float(r["t0"]) - 0.3 and t <= float(r["t1"]) + 0.1:
				apunta = true
		fov_s = lerpf(fov_s, 40.0 if apunta else 70.0, 0.2)
		pts.append(_punto(t, _de_base(ojo), _de_base(mira_s), fov_s))
		t += 1.0 / 15.0
	an["planos"] = [_plano(pts, {"entra": 0.6, "sale": 1.2, "rotulos": [{"texto": "DEFIENDE LO QUE ES TUYO", "desde": dur - 3.4, "hasta": dur - 1.0, "pos": "abajo", "tam": 52}]})]
	var g: Array = (_gb["guion"] as Array).duplicate()
	for r in rafagas:
		g.append({"t": maxf(float(r["t0"]) - 0.45, 0.0), "efecto": "arma_apunta", "dur": 0.2})
		for tt in r["tiros"]:
			g.append({"t": float(tt), "efecto": "arma_disparo", "dur": 0.2})
		g.append({"t": float(r["t1"]) + 0.15, "efecto": "arma_suelta", "dur": 0.2})
		g.append({"t": float(r["t1"]) + 0.3, "efecto": "arma_recarga", "dur": 1.3})
	g.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	an["guion"] = g
	an["escenario"]["sol"] = _sol(_e1.rotated(_u, 2.2), 32.0)
	an["escenario"]["nubes"] = 0.1
	an["escenario"]["guardias"] = true
	an["escenario"]["arma"] = "blaster"
	return an


# ------------------------------------------------------------
#  Vuelos rasantes: sobre el mar (estela y rocio) y sobre las dunas (cortando el viento)
# ------------------------------------------------------------
#
# La copia de la nave lleva los efectos del juego (DirectorNaveFx: EstelaAgua, polvo, vortices),
# que salen de su posicion: cola de rocio y estela a menos de 30 m del agua y mas de 20-140 m/s;
# cono de vapor a mas de 170 m/s y menos de 150 m de alto.

# Una ruta rasante: desde `desde` (plano tangente, x por _e1, z por _e2) por el rumbo `a`
# (radianes), `largo` m a `vel` m/s, a `alto` m sobre el suelo (o el agua), suavizada para que
# no copie cada bache, con una S suave de `curva` m de lado.
func _ruta_rasante(desde: Vector2, a: float, largo: float, vel: float, alto: float, curva := 0.0) -> Array:
	var dir := Vector2(cos(a), sin(a))
	var lado := Vector2(-dir.y, dir.x)
	var paso := 20.0
	var n := int(ceil(largo / paso))
	var suelos: Array = []
	for i in range(n + 1):
		var s := i * paso
		var p := desde + dir * s + lado * sin(s / largo * TAU) * curva
		var d := (_u * _R + _e1 * p.x + _e2 * p.y).normalized()
		suelos.append(_suelo(d))
	# lo que hay delante pesa: se sube antes de llegar al bache (como un piloto de verdad)
	var alt: Array = []
	for i in range(n + 1):
		var m := float(suelos[i])
		for j in range(i, mini(n, i + 4) + 1):
			m = maxf(m, float(suelos[j]) - (j - i) * 4.0)
		alt.append(m)
	for _k in 3:
		var sm: Array = alt.duplicate()
		for i in range(1, n):
			sm[i] = maxf(float(alt[i]), (float(alt[i - 1]) + float(alt[i]) * 2.0 + float(alt[i + 1])) * 0.25)
		alt = sm
	var tray: Array = []
	for i in range(n + 1):
		var s := i * paso
		var p := desde + dir * s + lado * sin(s / largo * TAU) * curva
		var d := (_u * _R + _e1 * p.x + _e2 * p.y).normalized()
		tray.append([s / vel, d * (float(alt[i]) + alto)])
	return tray


# El rumbo desde el punto de la escena por el que hay mar abierto `largo` m hacia los dos lados.
func _rumbo_mar(largo: float) -> float:
	var mejor := 0.0
	var mm := -1
	for k in range(36):
		var a := TAU * k / 36.0
		var bien := 0
		for f in range(-10, 11):
			var p := Vector2(cos(a), sin(a)) * largo * f / 10.0
			if _es_mar((_u * _R + _e1 * p.x + _e2 * p.y).normalized()):
				bien += 1
		if bien > mm:
			mm = bien
			mejor = a
	return mejor


func _escena_mar_rasante() -> Dictionary:
	var an := C.nueva("trailer_mar_rasante")
	var a := _rumbo_mar(1500.0)
	var dir := Vector2(cos(a), sin(a))
	var lado := Vector2(-dir.y, dir.x)
	var V := 190.0
	var tray := _ruta_rasante(-dir * 1400.0, a, 2900.0, V, 5.0, 40.0)
	# la animatica empieza 3 s antes de que pase por el centro de la escena
	var t0s := 1400.0 / V - 3.0
	for k in tray:
		k[0] = float(k[0]) - t0s
	var fin := float(tray[tray.size() - 1][0])
	an["tomas"] = [_toma_nave(tray)]
	var en_xz := func(t: float) -> Vector2: return _xz(_en(tray, t))
	# 1. A ras del agua, a un lado de su paso: llega de frente y nos pasa a 18 m.
	var tp := 3.0                            # cuando pasa por el centro
	var c1 := (_u * _R + _e1 * (lado.x * 18.0) + _e2 * (lado.y * 18.0)).normalized()
	c1 = c1 * (_suelo(c1) + 1.6)
	var p1 := _seguimiento(tray, tp - 3.0, tp + 0.8, 0.1, func(_t): return c1, 50.0)
	# 2. Detras, en el rocio: 30 m por detras y 7 por encima, un poco de lado.
	var p2 := _seguimiento(tray, tp + 0.8, tp + 4.6, 0.1, func(t):
		var p := _en(tray, t)
		var v := (_en(tray, t + 0.1) - p).normalized()
		return p - v * 30.0 + p.normalized() * 7.0 + v.cross(p.normalized()).normalized() * 6.0, 64.0, 0.25)
	# 3. De lado, a su velocidad: la cola de agua entera (travelling a 70 m).
	var p3 := _seguimiento(tray, tp + 4.6, tp + 7.6, 0.1, func(t):
		var p := _en(tray, t - 0.25)
		var v := (_en(tray, t + 0.1) - _en(tray, t)).normalized()
		var l := v.cross(p.normalized()).normalized()
		var q := p + l * 70.0
		var d := q.normalized()
		return d * (_suelo(d) + 9.0), 44.0, 0.0)
	# 4. Desde arriba y detras: la estela en V que queda en el mar, y la nave que se va.
	var t4 := tp + 7.6
	var b0: Vector2 = en_xz.call(t4 - 3.0)
	var cam4 := (_u * _R + _e1 * (b0.x + lado.x * 60.0) + _e2 * (b0.y + lado.y * 60.0)).normalized()
	cam4 = cam4 * (_suelo(cam4) + 120.0)
	var p4 := _seguimiento(tray, t4, minf(t4 + 4.0, fin), 0.2, func(_t): return cam4, 52.0)
	an["planos"] = [_plano(p1, {"entra": 0.6}), _plano(p2), _plano(p3), _plano(p4, {"sale": 1.2})]
	an["escenario"]["sol"] = _sol(Vector3(_e1 * -dir.x + _e2 * -dir.y).normalized().rotated(_u, 0.9), 16.0)
	an["escenario"]["nubes"] = 0.25
	return an


func _escena_viento_rasante() -> Dictionary:
	var an := C.nueva("trailer_viento_rasante")
	# Lejos del pueblo (la ruta, a 9 m del relieve, se metia entre las casas): 2,5 km por lo mas abierto.
	var lejos := _horiz(_rumbo_abierto(2500.0)) * 2500.0
	_u = (_u * _R + lejos).normalized()
	_e1 = (_e1 - _u * _e1.dot(_u)).normalized()
	_e2 = _e1.cross(_u).normalized()
	_ref = _u * _suelo(_u)
	_suelo_ref = _ref.length()
	var a := _rumbo_abierto(1500.0) + PI
	var dir := Vector2(cos(a), sin(a))
	var lado := Vector2(-dir.y, dir.x)
	var V := 185.0
	var tray := _ruta_rasante(-dir * 1500.0, a, 3100.0, V, 9.0, 70.0)
	var t0s := 1500.0 / V - 2.8
	for k in tray:
		k[0] = float(k[0]) - t0s
	var fin := float(tray[tray.size() - 1][0])
	an["tomas"] = [_toma_nave(tray)]
	var tp := 2.8
	# 1. En lo alto de una duna, a ras: se nos echa encima y nos pasa por encima.
	var c1 := (_u * _R + _e1 * (lado.x * 10.0) + _e2 * (lado.y * 10.0)).normalized()
	c1 = c1 * (_suelo(c1) + 1.2)
	var p1 := _seguimiento(tray, tp - 2.8, tp + 0.7, 0.1, func(_t): return c1, 58.0)
	# 2. Pegados a ella, detras y algo por encima: el suelo pasa a toda velocidad.
	var p2 := _seguimiento(tray, tp + 0.7, tp + 5.0, 0.1, func(t):
		var p := _en(tray, t)
		var v := (_en(tray, t + 0.1) - p).normalized()
		var q: Vector3 = p - v * 26.0 + v.cross(p.normalized()).normalized() * 6.0
		var d: Vector3 = q.normalized()
		return d * maxf(p.length() + 4.0, _suelo(d) + 6.0), 70.0, 0.25)
	# 3. De lado y algo por encima, a su velocidad (travelling): alabea en la S y se aleja.
	var p3 := _seguimiento(tray, tp + 5.0, minf(tp + 8.5, fin), 0.1, func(t):
		var p := _en(tray, t)
		var v := (_en(tray, t + 0.1) - p).normalized()
		var q: Vector3 = p + v.cross(p.normalized()).normalized() * 45.0 - v * (float(t) - tp - 5.0) * 12.0
		var d: Vector3 = q.normalized()
		return d * maxf(p.length() + 8.0, _suelo(d) + 10.0), 52.0, 0.0)
	an["planos"] = [_plano(p1, {"entra": 0.5}), _plano(p2), _plano(p3, {"sale": 1.0})]
	an["escenario"]["sol"] = _sol(Vector3(_e1 * dir.x + _e2 * dir.y).normalized().rotated(_u, 2.0), 22.0)
	an["escenario"]["nubes"] = 0.1
	return an


# ------------------------------------------------------------
#  Combate con misiles contra piratas (ESCENA=combate_aire | combate_espacio)
# ------------------------------------------------------------
#
# COMBATE=1 COMBATE_A=4000 en el banco: la nave del banco lejos de los piratas (no la ven y no
# hay combate de verdad); sus naves se COPIAN para la escena (actor con "fuente"). La coreografia
# es la misma en el aire (sobre el planeta, a 250 m del relieve) y en el espacio: perseguimos a
# tres cazas, rafagas de laser, dos misiles que revientan a dos de ellos (el guion lleva su ruta:
# la camara del misil va con el), y el tercero escapa. Multicamara: persecucion, camara del
# misil, el blanco de lado al llegar el misil, y de frente.

var _esp := false               # en el espacio (marco del mundo) o en el aire (del planeta)
var _c0 := Vector3.ZERO         # el centro de la escena (en el espacio)
var _F := Vector3.FORWARD
var _L := Vector3.RIGHT


# Un punto de la escena: `f` m hacia delante, `l` a un lado y `h` hacia arriba (en el aire,
# sobre el relieve mas ALTO_COMBATE).
const ALTO_COMBATE := 230.0
func _pc(f: float, l: float, h: float) -> Vector3:
	if _esp:
		return _c0 + _F * f + _L * l + Vector3.UP * h
	var d := (_u * _R + _e1 * f + _e2 * l).normalized()
	return d * (maxf(_suelo(d), _R) + ALTO_COMBATE + h)


func _arriba_en(p: Vector3) -> Vector3:
	return Vector3.UP if _esp else p.normalized()


func _p_cb(t: float, pos: Vector3, mira: Vector3, fov: float) -> Dictionary:
	return C.punto_de(Transform3D(Basis.IDENTITY, pos).looking_at(mira, _arriba_en(pos)), t, fov)


func _plano_cb(pts: Array, montaje: Dictionary = {}) -> Dictionary:
	var p := C.plano_nuevo("libre", "espacio" if _esp else "planeta:" + _pid, "")
	p["puntos"] = pts
	if not montaje.is_empty():
		p["montaje"].merge(montaje, true)
	return p


# Las trayectorias, como funciones del tiempo: la nuestra y la de cada pirata (fla, lado, alto).
const V_COMBATE := 115.0
func _mia(t: float) -> Vector3:
	return _pc(t * V_COMBATE, sin(t * 0.32) * 70.0, sin(t * 0.45) * 22.0)


func _pirata(i: int, t: float) -> Vector3:
	var f := t * V_COMBATE + 70.0 + i * 28.0
	var l := sin(t * (1.0 + i * 0.27) + i * 2.1) * (18.0 + i * 6.0) + (i - 1) * 22.0 + sin(t * 0.32) * 70.0
	var h := cos(t * (0.8 + i * 0.2) + i) * (10.0 + i * 4.0) + sin(t * 0.45) * 22.0 + (i - 1) * 6.0
	return _pc(f, l, h)


# Muestras de una toma para una trayectoria (fn: t -> pos), con alabeo; invisible desde `muere`.
func _muestras_de(fn: Callable, fin: float, muere := INF) -> Array:
	var out: Array = []
	var alabeo := 0.0
	var antes := Vector3.ZERO
	for i in range(int(ceil(fin * HZ)) + 1):
		var t := minf(i / HZ, fin)
		var p: Vector3 = fn.call(t)
		var v: Vector3 = (fn.call(t + 0.05) - fn.call(t - 0.05)) / 0.1
		var up := _arriba_en(p)
		var f := v.normalized()
		var hz := (f - up * f.dot(up)).normalized()
		var giro := 0.0
		if antes != Vector3.ZERO:
			giro = antes.cross(hz).dot(up) * HZ
		antes = hz
		alabeo = lerpf(alabeo, clampf(-atan(v.length() * giro / 9.8) * 0.8, -1.1, 1.1), 0.15)
		var x := up.cross(f).normalized()
		var b := Basis(x, f.cross(x).normalized(), f).orthonormalized()
		b = Basis(f, alabeo) * b
		out.append(C.muestra(t, Transform3D(b, p), t < muere, -1, 0.0, Quaternion.IDENTITY))
	return out


# La ruta de un misil de `de` (fn) en t0 a `a` (fn) en t1: sale por debajo del morro, se abre,
# serpentea y se clava. [[t desde t0, x, y, z], ...] y la funcion de su posicion (para la camara).
func _ruta_misil(de: Callable, a: Callable, t0: float, t1: float, lado := 1.0) -> Array:
	var p0: Vector3 = de.call(t0)
	var v0: Vector3 = (de.call(t0 + 0.05) - de.call(t0 - 0.05)).normalized()
	var up := _arriba_en(p0)
	# sale por debajo del casco (del centro, la camara del misil empezaba dentro de la nave)
	p0 = p0 - up * 4.0 + v0 * 3.0
	var p3: Vector3 = a.call(t1)
	var v3: Vector3 = (a.call(t1 + 0.05) - a.call(t1 - 0.05)).normalized()
	var lat := v0.cross(up).normalized()
	var p1 := p0 + v0 * 45.0 - up * 5.0 + lat * 18.0 * lado
	var p2 := p3 - v3 * 40.0 + up * 12.0 - lat * 20.0 * lado
	var ruta: Array = []
	var n := int(ceil((t1 - t0) * 30.0))
	for i in range(n + 1):
		var s := float(i) / n
		var q := p0.bezier_interpolate(p1, p2, p3, s)
		# serpenteo: se apaga al llegar
		var amp := 4.5 * sin(s * PI) * (1.0 - s)
		q += lat * sin(s * 30.0) * amp + up * cos(s * 22.0) * amp * 0.6
		ruta.append([s * (t1 - t0), q.x, q.y, q.z])
	return ruta


func _en_ruta(ruta: Array, tl: float) -> Vector3:
	var k := 0
	while k < ruta.size() - 2 and float(ruta[k + 1][0]) <= tl:
		k += 1
	var a: Array = ruta[k]
	var b: Array = ruta[mini(k + 1, ruta.size() - 1)]
	var f := clampf((tl - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-4), 0.0, 1.0)
	return Vector3(float(a[1]), float(a[2]), float(a[3])).lerp(Vector3(float(b[1]), float(b[2]), float(b[3])), f)


func _prepara_combate() -> bool:
	_esp = ESCENA == "combate_espacio"
	var nave: Node3D = _main.local_ship_node
	var pir := OS.get_environment("PIRATA_ID")
	var pir2 := OS.get_environment("PIRATA2_ID")
	if not _main.active_ships.has(pir) and not _main.active_ships.has(pir2):
		print("MAL no estan los piratas (", pir, ", ", pir2, ")")
		return false
	if _esp:
		# A 2 km de la nave del banco, por el lado contrario a los piratas.
		var p: Node3D = _main.active_ships.get(pir, _main.active_ships.get(pir2))
		var lejos := (nave.global_position - p.global_position).normalized()
		_c0 = nave.global_position + lejos * 2000.0
		_F = Vector3(lejos.x, 0, lejos.z).normalized().rotated(Vector3.UP, 1.2)
		_L = Vector3.UP.cross(_F).normalized()
		_camara_temporal(_c0)
	else:
		if not _elige_planeta():
			return false
		# En el planeta del sistema, de dia (hacia el sol), lejos de la nave del banco.
		var star := get_root().get_node_or_null("Main/StarLight") as DirectionalLight3D
		var sol := star.global_transform.basis.z.normalized() if star else Vector3.UP
		var d := (_marco_p().basis.inverse() * sol).normalized()
		d = (d + _marco_p().basis.inverse() * Vector3(0.3, 0.2, 0.1)).normalized()
		_u = d
		_e1 = _u.cross(Vector3.UP if absf(_u.y) < 0.9 else Vector3.RIGHT).normalized()
		_e2 = _e1.cross(_u).normalized()
		_ref = _u * _suelo(_u)
		_camara_temporal(_marco_p() * (_ref + _u * 400.0))
	await _espera(6.0)
	print("  combate en el %s" % ("espacio" if _esp else "aire, planeta " + _pid))
	return true


func _escena_combate() -> Dictionary:
	var an := C.nueva("trailer_" + ESCENA)
	var ancla := "espacio" if _esp else "planeta:" + _pid
	var DUR := 15.5
	var pir := OS.get_environment("PIRATA2_ID") if OS.get_environment("PIRATA2_ID") != "" else OS.get_environment("PIRATA_ID")
	# Los dos misiles: al 0 (sale a 3,8 s, da a 6,4) y al 1 (sale a 8,6, da a 11,4); el 2 escapa.
	var m0 := [3.8, 6.4]
	var m1 := [8.6, 11.4]
	var fn_mia := func(t: float) -> Vector3: return _mia(t)
	var fn_p := [func(t: float) -> Vector3: return _pirata(0, t), func(t: float) -> Vector3: return _pirata(1, t),
		func(t: float) -> Vector3: return _pirata(2, t)]
	var actores := {"yo_nave": {"nombre": "Mi nave", "tipo": "nave", "anims": [], "muestras": _muestras_de(fn_mia, DUR)}}
	for i in 3:
		var muere: float = m0[1] if i == 0 else (m1[1] if i == 1 else INF)
		actores["pirata_%d" % i] = {"nombre": "Pirata %d" % i, "tipo": "nave", "anims": [], "fuente": pir,
			"muestras": _muestras_de(fn_p[i], DUR, muere)}
	an["tomas"] = [{"nombre": "combate", "ancla": ancla, "inicio": 0.0, "actores": actores}]
	var r0 := _ruta_misil(fn_mia, fn_p[0], m0[0], m0[1], 1.0)
	var r1 := _ruta_misil(fn_mia, fn_p[1], m1[0], m1[1], -1.0)
	var g: Array = []
	g.append({"t": m0[0], "efecto": "misil", "dur": 1.0, "d": {"ancla": ancla, "ruta": r0, "escala": 1.3, "nave": true}})
	g.append({"t": m1[0], "efecto": "misil", "dur": 1.0, "d": {"ancla": ancla, "ruta": r1, "escala": 1.3, "nave": true}})
	# Rafagas de laser: de los dos cañones del morro hacia donde va a estar el pirata.
	var rafagas := [[0.6, 2], [1.5, 2], [2.6, 0], [7.2, 1], [12.4, 2], [13.3, 2]]
	for rf in rafagas:
		for k in 4:
			var tt: float = float(rf[0]) + k * 0.09
			var o := _mia(tt)
			var v := (_mia(tt + 0.05) - _mia(tt - 0.05)).normalized()
			var up := _arriba_en(o)
			var lado := v.cross(up).normalized() * (2.2 if k % 2 == 0 else -2.2)
			var blanco: Vector3 = fn_p[int(rf[1])].call(tt + 0.35)
			var dir := (blanco - (o + v * 7.0 + lado)).normalized()
			# no todos dan: algo de dispersion
			dir = (dir + Vector3(sin(tt * 37.0), cos(tt * 29.0), sin(tt * 17.0)) * 0.012).normalized()
			g.append({"t": tt, "efecto": "laser", "dur": 1.0, "d": {"ancla": ancla, "o": [o.x + v.x * 7.0 + lado.x, o.y + v.y * 7.0 + lado.y, o.z + v.z * 7.0 + lado.z],
				"dir": [dir.x, dir.y, dir.z], "v": 420.0, "vida": 1.1, "propio": true}})
	# Los piratas contestan (verde), al 2 que escapa.
	for tt in [5.0, 5.12, 9.9, 10.02, 13.8, 13.92]:
		var o: Vector3 = fn_p[2].call(tt)
		var dir := (_mia(tt + 0.3) - o).normalized()
		dir = (dir + Vector3(0.03, 0.02, -0.02)).normalized()
		g.append({"t": tt, "efecto": "laser", "dur": 1.0, "d": {"ancla": ancla, "o": [o.x, o.y, o.z], "dir": [dir.x, dir.y, dir.z],
			"v": 420.0, "vida": 1.1, "propio": false}})
	g.sort_custom(func(a, b): return float(a["t"]) < float(b["t"]))
	an["guion"] = g

	# --- Camaras ---
	var planos: Array = []
	var cam_fn := func(a: float, b: float, donde: Callable, mira: Callable, fov: float) -> Dictionary:
		var pts: Array = []
		var t := a
		while t <= b + 1e-3:
			pts.append(_p_cb(t - a, donde.call(t), mira.call(t), fov))
			t += 1.0 / 30.0
		return _plano_cb(pts)
	var persecucion := func(t: float) -> Vector3:
		var p := _mia(t)
		var v := (_mia(t + 0.1) - p).normalized()
		var up := _arriba_en(p)
		return p - v * 38.0 + up * 11.0 + v.cross(up).normalized() * 7.0
	var delante := func(t: float) -> Vector3:
		var b0: Vector3 = fn_p[0].call(t)
		return _mia(t).lerp(b0, 0.5) + _arriba_en(b0) * 4.0
	# 1. Persecucion: nuestra nave y los tres por delante, primeras rafagas (0 - 3,6)
	planos.append(cam_fn.call(0.0, 3.6, persecucion, delante, 62.0))
	# 2. La camara del misil: detras de el, del tubo al blanco (3,8 - 6,3)
	planos.append(cam_fn.call(3.6, 6.25, func(t: float) -> Vector3:
		if t < m0[0]:
			return persecucion.call(t)
		var tl: float = t - m0[0]
		var p := _en_ruta(r0, tl)
		var q := _en_ruta(r0, maxf(tl - 0.12, 0.0))
		var v := (p - q).normalized() if p.distance_to(q) > 0.1 else (_mia(t + 0.1) - _mia(t)).normalized()
		# al salir, lejos y de lado (fuera de la nave); luego se pega a el, un poco de lado y por encima
		var k := smoothstep(0.0, 0.9, tl)
		var up := _arriba_en(p)
		return p - v * lerpf(30.0, 12.0, k) + up * lerpf(9.0, 3.2, k) + v.cross(up).normalized() * lerpf(14.0, 3.5, k), func(t: float) -> Vector3:
		return fn_p[0].call(minf(t, m0[1])), 58.0))
	# 3. El blanco de lado, quieto en el aire: llega el misil y revienta (6,25 - 8,4)
	var junto0: Vector3 = fn_p[0].call(m0[1])
	var v_b0: Vector3 = (fn_p[0].call(m0[1] + 0.05) - fn_p[0].call(m0[1] - 0.05)).normalized()
	var cam3 := junto0 + v_b0 * 40.0 + v_b0.cross(_arriba_en(junto0)).normalized() * 45.0 + _arriba_en(junto0) * 8.0
	planos.append(cam_fn.call(6.25, 8.4, func(_t: float) -> Vector3: return cam3, func(t: float) -> Vector3:
		return junto0.lerp(fn_p[1].call(t), smoothstep(6.9, 8.4, t)), 46.0))
	# 4. De frente: nuestra nave viene hacia la camara y suelta el segundo misil (8,4 - 10,2)
	planos.append(cam_fn.call(8.4, 10.2, func(t: float) -> Vector3:
		var p := _mia(t + 1.3)
		var up := _arriba_en(p)
		return p + up * 6.0 + (_mia(t + 1.4) - p).normalized().cross(up).normalized() * 14.0, func(t: float) -> Vector3:
		return _mia(t), 52.0))
	# 5. Otra vez el misil, ahora de lado y algo por delante: se ve serpentear hasta el pirata (10,2 - 11,9)
	planos.append(cam_fn.call(10.2, 11.9, func(t: float) -> Vector3:
		var tl: float = t - m1[0]
		var p := _en_ruta(r1, minf(tl, float(r1[r1.size() - 1][0])))
		var q := _en_ruta(r1, maxf(tl - 0.1, 0.0))
		var v := (p - q).normalized() if p.distance_to(q) > 0.1 else _F
		return p + v * 25.0 + v.cross(_arriba_en(p)).normalized() * 22.0 + _arriba_en(p) * 5.0, func(t: float) -> Vector3:
		var tl: float = t - m1[0]
		return _en_ruta(r1, minf(tl, float(r1[r1.size() - 1][0]))), 60.0))
	# 6. Abierto: la explosion se queda atras, el tercero escapa y le seguimos disparando (11,9 - 15,5)
	planos.append(cam_fn.call(11.9, DUR, func(t: float) -> Vector3:
		var p := _mia(t)
		var v := (_mia(t + 0.1) - p).normalized()
		var up := _arriba_en(p)
		return p - v * (45.0 + (t - 11.9) * 6.0) + up * (14.0 + (t - 11.9) * 2.0) - v.cross(up).normalized() * 18.0, func(t: float) -> Vector3:
		return _mia(t).lerp(fn_p[2].call(t), 0.6), 60.0))
	planos[0]["montaje"]["entra"] = 0.5
	planos[planos.size() - 1]["montaje"]["sale"] = 1.0
	an["planos"] = planos
	if not _esp:
		an["escenario"]["sol"] = _sol(_e1.rotated(_u, 2.4), 28.0)
		an["escenario"]["nubes"] = 0.3
	return an


# ------------------------------------------------------------
#  Previa y render
# ------------------------------------------------------------

func _previa(an: Dictionary) -> void:
	_foto._entra()
	await _espera(1.0)
	_dir.aplica_escenario()
	_foto.interfaz_visible(false)
	_dir._panel.visible = false
	var total := C.duracion_total(an)
	var n := 8
	var fotos: Array = []
	for i in range(n):
		var T := total * (i + 0.5) / n
		var en := C.plano_en(an, T)
		_dir.pon_escena(T)
		_dir._coloca(an["planos"][int(en["i"])], float(en["t"]))
		_foto.toma_mando_desde_camara()
		_dir.montaje.pinta(an["planos"][int(en["i"])], float(en["t"]))
		# Mientras se espera, el guion se repite en ese instante (el estado de una carrera caduca).
		var hasta := Time.get_ticks_msec() + (3000 if i > 0 else 6000)
		while Time.get_ticks_msec() < hasta:
			await _espera(0.5)
			_dir._guion_salta(T)
		await RenderingServer.frame_post_draw
		var ruta := "%s/previa/%s_%02d.png" % [SALIDA, ESCENA, i]
		get_root().get_texture().get_image().save_png(ruta)
		fotos.append(ruta)
		print("  previa %.1f s (plano %d)" % [T, int(en["i"]) + 1])
		if ESCENA == "fps_base":
			var asup := get_root().find_child("ArmaSuperficie", true, false)
			if asup:
				var gb = asup.get("guardias")
				var cam4 := get_root().get_viewport().get_camera_3d()
				var ng := 0
				var cerca := INF
				if gb and is_instance_valid(gb):
					for id in (gb.get("_guardias") as Dictionary):
						var gd: Dictionary = gb._guardias[id]
						var nd = gd.get("nodo")
						if nd and is_instance_valid(nd):
							ng += 1
							cerca = minf(cerca, cam4.global_position.distance_to((nd as Node3D).global_position))
				print("    ArmaSuperficie base_id=%s guardias=%s n=%d mas cerca %.0f m" % [asup.get("base_id"), str(gb), ng, cerca])
			else:
				print("    sin ArmaSuperficie")
		if _cc != null:
			var est: Dictionary = _cc.estado_de(_ce)
			var cam3 := get_root().get_viewport().get_camera_3d()
			var lider := _cc.en_pista(_ce, float(_corredores_en(T + float(_gc["verde"]) - 3.6)[0][0]), 0.0, 1.0) as Vector3
			print("    estado %s, %d pilotos en el estado, %d montados; camara a %.0f m del primero" % [est.get("estado", "-"),
				(est.get("pilotos", []) as Array).size(), (_ce["pilotos"] as Dictionary).size(), cam3.global_position.distance_to(lider)])
			for id in _ce["pilotos"]:
				var sp = _ce["pilotos"][id]["sp"]
				if is_instance_valid(sp):
					print("      %s en %s, visible %s, a %.0f m de la camara" % [id, _local((sp as Node3D).global_position), (sp as Node3D).is_visible_in_tree(), cam3.global_position.distance_to((sp as Node3D).global_position)])
	var args := ["-y", "-loglevel", "error"]
	for f in fotos:
		args += ["-i", f]
	args += ["-filter_complex", "".join(range(n).map(func(k): return "[%d]scale=640:-2[s%d];" % [k, k])) +
		"".join(range(n).map(func(k): return "[s%d]" % k)) + "xstack=inputs=%d:layout=0_0|w0_0|0_h0|w0_h0|0_h0+h0|w0_h0+h0|0_h0+h0+h0|w0_h0+h0+h0" % n,
		SALIDA + "/previa/" + ESCENA + ".png"]
	OS.execute("ffmpeg", args, [], true)
	print("OK previa en ", SALIDA + "/previa/" + ESCENA + ".png")


func _renderiza() -> void:
	_dir._render_fps = FPS
	_dir._render_res = RES
	var t0 := Time.get_ticks_msec()
	_dir.renderiza()
	await _espera(1.0)
	print(("OK" if _dir.render.rodando() else "MAL"), " render lanzado")
	while (_dir.render.rodando() or _dir.render.is_processing()) and Time.get_ticks_msec() - t0 < 3600000:
		await _espera(2.0)
	print("  estado: ", _dir.render.estado_texto, "  (%.0f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var mp4: String = _dir.render.mp4
	if mp4 == "" or not FileAccess.file_exists(mp4):
		print("MAL no hay video")
		return
	var destino := SALIDA + "/" + ESCENA + ".mp4"
	DirAccess.copy_absolute(mp4, destino)
	OS.execute("ffmpeg", ["-y", "-loglevel", "error", "-i", destino, "-vf", "fps=1/2,scale=480:-2,tile=4x3", "-frames:v", "1",
		SALIDA + "/" + ESCENA + "_hoja.png"], [], true)
	print("OK video en ", destino)
