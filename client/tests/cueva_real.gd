extends SceneTree

# UNA CUEVA CON SU TOLMO, EN EL JUEGO DE VERDAD (CuevasPlaneta.gd, Tolmo.gd, server/juego/cuevas.js)
#
#     CUEVA=1 SCRIPT=cueva_real VENTANA=1 FOTOS=<dir> \
#         AJUSTES='{"tolmo_salud":400,"tolmo_dano_piedra":2,"tolmo_dano_zarpazo":2,"tolmo_dano_puno":2}' \
#         node server/tests/carga_cliente_real.js
#
# La nave llega a 40 m delante de la boca (la más al sol del planeta del inicio). Se posa, se baja y:
#   1. fotos de la boca en la ladera, de lejos y de cerca (el terreno rebajado bajo el túnel);
#   2. el piloto pisa el umbral: fundido, dentro, la luz del sol fuera (LuzSitio.bajo_techo) y el arma
#      en la mano (ArmaSuperficie con la zona "cueva:<id>");
#   3. fotos de los tramos y de la guarida con el tolmo dormido;
#   4. se acerca: el tolmo despierta, brama y tira piedras. Vídeo (FOTOS/video/*.png; VIDEO=0 lo quita);
#   5. se le dispara hasta matarlo; se abre el cofre ([E] es c_cueva_cofre) y sale la bolsa;
#   6. fps en la guarida, y se sale por donde se entró: fuera, el sol otra vez.
# Con AJUSTES el tolmo aguanta poco y pega flojo: lo que se mira aquí es que todo encaja y se ve.

const CUEVAS := preload("res://scripts/CuevasPlaneta.gd")
const TOLMO_GD := preload("res://scripts/Tolmo.gd")
var ID := OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1"
var CUEVA_ID := OS.get_environment("CUEVA_ID")

var _red: Node
var _main: Node
var _dir := ""
var _fallos := 0
var _video := OS.get_environment("VIDEO") != "0"
var _cuadros: Array[Image] = []
var _sonados: Array = []      # [cuadro, nombre, dB, distancia a la cámara, tono]: la pista del vídeo
var _grabando := false
var _t_cuadro := 0.0
var _piedras := 0
var _impactos := 0
var _sucesos: Array = []
var _cofre: Dictionary = {}


func _initialize() -> void:
	TOLMO_GD.registrar = true
	Engine.max_fps = 60
	get_root().size = Vector2i(1280, 720)
	create_timer(340.0).timeout.connect(func():
		print("  MAL  el banco no termino en 340 s")
		_escribe_video()
		quit(1))
	_dir = OS.get_environment("FOTOS")
	if _dir == "":
		_dir = ProjectSettings.globalize_path("res://../_fotos_tolmo/juego")
	DirAccess.make_dir_recursive_absolute(_dir + "/video")
	process_frame.connect(_cuadro)
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _fotogramas(n: int) -> void:
	for i in range(n):
		await process_frame


func _segundos(s: float) -> void:
	await create_timer(s).timeout


func _comprueba(nombre: String, ok: bool, detalle := "") -> void:
	if not ok:
		_fallos += 1
	print("  %s  %s   %s" % ["OK " if ok else "MAL", nombre, detalle])


func _foto(nombre: String) -> void:
	await _fotogramas(3)
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre + ".png"))
	print("  foto " + nombre)


# 15 cuadros por segundo, a la mitad de tamaño, en memoria (escribirlos cuesta y frenaría la escena).
func _cuadro() -> void:
	if not _grabando or not _video:
		TOLMO_GD.registro.clear()
		return
	var cam_s := get_root().get_viewport().get_camera_3d()
	for r in TOLMO_GD.registro:
		var d: float = cam_s.global_position.distance_to(r["p"]) if cam_s else 10.0
		_sonados.append([_cuadros.size(), r["n"], r["db"], d, r["tono"]])
	TOLMO_GD.registro.clear()
	var t := Time.get_ticks_msec() / 1000.0
	if t - _t_cuadro < 1.0 / 15.0:
		return
	_t_cuadro = t
	var img := get_root().get_texture().get_image()
	img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
	_cuadros.append(img)


func _escribe_video() -> void:
	for i in _cuadros.size():
		_cuadros[i].save_png("%s/video/%04d.png" % [_dir, i])
	if not _cuadros.is_empty():
		print("  video: %d cuadros en %s/video" % [_cuadros.size(), _dir])
		var f := FileAccess.open("%s/video/sonidos.json" % _dir, FileAccess.WRITE)
		f.store_string(JSON.stringify(_sonados))
		print("  sonidos del tolmo en el video: %d" % _sonados.size())
	_cuadros.clear()


func _fin() -> void:
	_grabando = false
	_escribe_video()
	print("TODO CORRECTO" if _fallos == 0 else "%d FALLOS" % _fallos)
	quit(0 if _fallos == 0 else 1)


func _v(d: Dictionary) -> Vector3:
	return Vector3(float(d.get("x", 0)), float(d.get("y", 0)), float(d.get("z", 0)))


# La cámara del piloto apuntando a un punto (yaw y cabeceo).
func _apunta(piloto: CharacterBody3D, a: Vector3) -> void:
	piloto.setup_orientation(piloto.up_direction, piloto.global_position, a)
	var cam: Camera3D = piloto.camera
	var d := (a - cam.global_position).normalized()
	var ang := asin(clampf(d.dot(piloto.up_direction), -1.0, 1.0))
	piloto.pitch = ang
	piloto._update_rotations()
	if (-cam.global_transform.basis.z).dot(d) < cos(ang * 0.5) - 0.01:
		piloto.pitch = -ang
		piloto._update_rotations()


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	await _espera(func(): return _main.get("local_ship_node") != null, 25.0)
	await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured, 25.0)
	var planeta: Node3D = _main.active_ships.get(ID)
	var cv: Node = planeta.get("planet_cuevas") if planeta else null
	_comprueba("el planeta tiene sus cuevas", cv != null, "%d" % (cv.lista.size() if cv else 0))
	if cv == null:
		_fin()
		return
	var c: Dictionary = {}
	for x in cv.lista:
		if str(x.get("id")) == CUEVA_ID:
			c = x
	_comprueba("y entre ellas la del banco", not c.is_empty(), CUEVA_ID + " «" + str(c.get("nombre", "")) + "»")
	if c.is_empty():
		_fin()
		return
	_red.cueva_piedra.connect(func(_d): _piedras += 1)
	_red.cueva_impacto.connect(func(_d): _impactos += 1)
	_red.cueva_suceso.connect(func(d): _sucesos.append(str(d.get("que", d.get("tipo", "?")))))
	_red.cueva_cofre.connect(func(d): _cofre = d)
	var t0 := Time.get_ticks_msec()
	var montada := await _espera(func(): return cv._bocas.has(CUEVA_ID), 30.0)
	_comprueba("se monta la boca", montada, "%d ms" % (Time.get_ticks_msec() - t0))
	if not montada:
		_fin()
		return

	# --- Posarse, bajarse y salir por la escotilla ---
	var nave: Node3D = _main.local_ship_node
	_red.send_land()
	await _espera(func(): return bool(nave.get("is_landed")), 40.0)
	await _fotogramas(20)
	_main.dock_in_hangar()
	await _espera(func():
		var h = _main.get("current_hangar_node")
		return h != null and is_instance_valid(h) and is_instance_valid(h.get("fps_pilot")), 15.0)
	var hangar: Node = _main.get("current_hangar_node")
	if hangar and bool(hangar.get("_dentro_de_nave")):
		await _fotogramas(30)
		hangar._sale_por_escotilla()
		await _espera(func(): return not bool(hangar.get("_dentro_de_nave")), 10.0)
	var piloto: CharacterBody3D = hangar.fps_pilot if hangar else null
	_comprueba("el piloto baja a pie", piloto != null)
	if piloto == null:
		_fin()
		return
	await _espera(func(): return hangar.get_node_or_null("ArmaSuperficie") != null, 5.0)
	var sup: Node = hangar.get_node_or_null("ArmaSuperficie")

	# --- 1. La boca en la ladera ---
	var boca: Node3D = cv._bocas[CUEVA_ID]["nodo"]
	var arriba: Vector3 = boca.global_basis.y.normalized()
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 8000.0
	get_root().add_child(cam)
	cam.global_position = boca.to_global(Vector3(14, 16, -48))
	cam.look_at(boca.to_global(Vector3(0, 6, 4)), arriba)
	cam.make_current()
	await _segundos(3.0)
	await _foto("01_boca_lejos")
	cam.global_position = boca.to_global(Vector3(-3, 2.2, -15))
	cam.look_at(boca.to_global(Vector3(0, 2.5, 8)), arriba)
	await _segundos(1.0)
	await _foto("02_boca_cerca")
	cam.global_position = boca.to_global(Vector3(-30, 30, 10))
	cam.look_at(boca.to_global(Vector3(0, 0, 0)), arriba)
	await _segundos(1.0)
	await _foto("02b_boca_ladera")
	cam.global_position = boca.to_global(Vector3(4, 26, -6))
	cam.look_at(boca.to_global(Vector3(0, 0, 6)), arriba)
	await _segundos(0.5)
	await _foto("02c_boca_encima")
	# a ras de suelo, de lado: el pie de las rocas de delante (que no queden en el aire)
	for lado in [-1.0, 1.0]:
		cam.global_position = boca.to_global(Vector3(30.0 * lado, 4, -14))
		cam.look_at(boca.to_global(Vector3(8.0 * lado, 0, 0)), arriba)
		await _segundos(0.4)
		await _foto("02d_pie_%s" % ("izq" if lado < 0 else "der"))
	if OS.get_environment("SOLO_BOCA") == "1":     # solo las fotos de la boca (para retocar su aspecto)
		_fin()
		return
	_comprueba("fuera, el sol (bajo_techo %.2f)" % CUEVAS.bajo_techo, CUEVAS.bajo_techo < 0.05)

	# --- 2. Al umbral ---
	var umb: Vector3 = cv._umbral(c)
	piloto.setup_orientation(arriba, boca.to_global(umb + Vector3(0, -0.6, -1.0)), boca.to_global(umb + Vector3(0, 0, 10)))
	piloto.camera.make_current()
	var dentro := await _espera(func(): return cv._cueva_dentro == CUEVA_ID, 12.0)
	_comprueba("al pisar el umbral, dentro de la cueva", dentro)
	if not dentro:
		_fin()
		return
	await _segundos(1.5)
	var e: Dictionary = cv._interiores[CUEVA_ID]
	var nodo: Node3D = e["nodo"]
	_comprueba("  el piloto en el suelo del túnel", cv.contiene(piloto.global_position),
		"%.2f m sobre el suelo" % nodo.to_local(piloto.global_position).y)
	_comprueba("  la luz del sol se va (bajo_techo %.2f)" % CUEVAS.bajo_techo, CUEVAS.bajo_techo > 0.95)
	var zona := await _espera(func(): return sup != null and str(sup.get("base_id")) == "cueva:" + CUEVA_ID, 8.0)
	_comprueba("  ArmaSuperficie entra en la zona de la cueva", zona, str(sup.get("base_id")) if sup else "sin ArmaSuperficie")
	var arma := await _espera(func(): return sup and sup.activo() and sup.arma != null and is_instance_valid(sup.arma), 8.0)
	_comprueba("  con el arma en la mano", arma)
	await _foto("03_tunel")

	# --- 3. Los tramos y la guarida, con el tolmo dormido ---
	var piezas: Array = c["plano"]["piezas"]
	# cada junta vista de cerca, a la luz de la linterna: 3,5 m antes, mirando a través de ella
	for i in range(1, piezas.size()):
		var pj: Dictionary = piezas[i]
		var frj := Vector3(-sin(float(pj["a"])), 0, -cos(float(pj["a"])))
		piloto.setup_orientation(arriba, nodo.to_global(_v(pj) - frj * 3.5 + Vector3(0, 0.3, 0)), nodo.to_global(_v(pj) + frj * 6.0 + Vector3(0, 1.2, 0)))
		await _segundos(0.6)
		await _foto("03j_%d_%s" % [i, pj["n"]])
		# y en diagonal contra cada pared, a 2 m de la junta (así se ven los escalones entre piezas)
		var laj := Vector3(cos(float(pj["a"])), 0, -sin(float(pj["a"])))
		for sl in [-1.0, 1.0]:
			piloto.setup_orientation(arriba, nodo.to_global(_v(pj) - frj * 2.0 - laj * sl * 0.8 + Vector3(0, 0.3, 0)),
				nodo.to_global(_v(pj) + frj * 1.0 + laj * sl * 2.6 + Vector3(0, 1.4, 0)))
			await _segundos(0.4)
			await _foto("03k_%d_%s" % [i, "izq" if sl < 0 else "der"])
		# y desde 6 m antes y a un lado, como se ve al acercarse (desde una sala se ve el escalón entero)
		piloto.setup_orientation(arriba, nodo.to_global(_v(pj) - frj * 6.0 - laj * 1.6 + Vector3(0, 0.3, 0)),
			nodo.to_global(_v(pj) + frj * 2.0 + Vector3(0, 1.6, 0)))
		await _segundos(0.4)
		await _foto("03m_%d" % i)
	if OS.get_environment("SOLO_JUNTAS") == "1":
		_fin()
		return
	var guarida: Dictionary = {}
	for i in piezas.size():
		var p: Dictionary = piezas[i]
		if str(p["n"]) == "cu_guarida":
			guarida = p
		elif str(p["n"]).begins_with("cu_sala"):
			# el piloto dentro (para que la cueva lo tenga dentro), la cámara a su altura
			# dos pasos dentro de la sala, mirando a lo largo de ella (en la junta misma, con el ojo en el
			# plano, se ve por detrás de la pared)
			var fr := Vector3(-sin(float(p["a"])), 0, -cos(float(p["a"])))
			piloto.setup_orientation(arriba, nodo.to_global(_v(p) + fr * 2.5 + Vector3(0, 0.3, 0)), nodo.to_global(_v(p) + fr * 12.0 + Vector3(0, 1.5, 0)))
			await _segundos(0.8)
			await _foto("04_%d_%s" % [i, p["n"]])
	var g: Dictionary = c["guarida"]
	var tolmo: Node3D = e["tolmo"]
	var t_l: Vector3 = _v(g["tolmo"])
	var ent_g := _v(guarida)
	var hacia := ent_g - t_l
	hacia.y = 0
	var dist_ent := hacia.length()
	hacia = hacia.normalized()
	var lado := hacia.cross(Vector3.UP).normalized()
	piloto.setup_orientation(arriba, nodo.to_global(ent_g + Vector3(0, 0.3, 0)), nodo.to_global(t_l))
	await _segundos(1.5)
	_comprueba("el tolmo duerme en su nido", tolmo.estado == "dormido", "%s, a %.0f m de la entrada de la guarida" % [tolmo.estado, dist_ent])
	# vivo también es sólido (Tolmo._physics_process): un rayo de lado a la altura del pecho del piloto
	await physics_frame
	var sol: AnimatableBody3D = tolmo.get("_solido")
	var t_w: Vector3 = tolmo.global_position + arriba * 1.5
	var lado_w: Vector3 = nodo.global_basis * lado
	var dv := nodo.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(t_w + lado_w * 9.0, t_w - lado_w * 9.0, 16))
	_comprueba("  y es sólido dormido", not dv.is_empty() and dv["collider"] == sol, "%d cápsulas encendidas" % _encendidas(sol))
	cam.reparent(nodo, false)
	cam.position = ent_g - hacia * 3.0 + Vector3(0, 4.5, 0)
	cam.look_at(nodo.to_global(t_l + Vector3(0, 2.0, 0)), arriba)
	cam.make_current()
	await _segundos(1.0)
	await _foto("05_guarida")
	var frente: Vector3 = (tolmo.global_basis * Vector3(0, 0, -1))
	cam.global_position = tolmo.global_position + nodo.global_basis * (hacia * 12.0 + lado * 5.0 + Vector3(0, 6, 0))
	cam.look_at(tolmo.to_global(Vector3(0, 2.5, 0)), arriba)
	await _segundos(0.6)
	await _foto("06_dormido_cerca")
	var cofre_l: Vector3 = _v(g["cofre"])
	cam.position = cofre_l + (_v(g["centro"]) - cofre_l).normalized() * 5.5 + Vector3(0, 4.0, 0)
	cam.look_at(nodo.to_global(cofre_l + Vector3(0, 0.6, 0)), arriba)
	await _segundos(0.6)
	await _foto("07_cofre_cerrado")

	# --- 4. Se acerca: despierta, brama, tira piedras ---
	var puesto := t_l + hacia * 13.0
	cam.position = puesto + hacia * 7.0 + lado * 9.0 + Vector3(0, 6.0, 0)
	cam.look_at(nodo.to_global((puesto + t_l) * 0.5 + Vector3(0, 3.0, 0)), arriba)
	_grabando = true
	piloto.setup_orientation(arriba, nodo.to_global(puesto + Vector3(0, 0.3, 0)), nodo.to_global(t_l))
	var desperto := await _espera(func(): return tolmo.estado != "dormido", 10.0)
	_comprueba("a 13 m, el tolmo despierta", desperto, tolmo.estado)
	var vistos := {}
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 14000:
		vistos[tolmo.estado + "/" + tolmo.anim] = true
		await process_frame
	print("  estados vistos: " + ", ".join(vistos.keys()))
	_comprueba("  y tira piedras", _piedras > 0, "%d piedras, %d impactos" % [_piedras, _impactos])
	_grabando = false
	await _foto("08_despierto")

	# --- 5. A tiros, y el cofre ---
	piloto.camera.make_current()
	_grabando = true
	var salud0: float = tolmo.salud
	var t2 := Time.get_ticks_msec()
	var tiros := 0
	var fuera_cueva := 0
	while tolmo.estado != "muerto" and Time.get_ticks_msec() - t2 < 70000:
		if not cv.contiene(piloto.global_position):
			fuera_cueva += 1
		if not is_instance_valid(sup.arma):
			await process_frame
			continue
		_apunta(piloto, tolmo.pecho_global())
		var am: Node = sup.arma
		if int(am.get("cargador")) <= 0 and not am.recargando():
			am.recarga()
		elif am.dispara():
			tiros += 1
		await process_frame
	_comprueba("a tiros, el tolmo muere", tolmo.estado == "muerto",
		"%d tiros en %.0f s, salud %.2f -> %.2f; sucesos %s" % [tiros, (Time.get_ticks_msec() - t2) / 1000.0, salud0, tolmo.salud, _sucesos])
	_comprueba("  con el cuerpo sólido, el piloto no sale de la cueva", fuera_cueva == 0, "%d fotogramas fuera" % fuera_cueva)
	# la muerte entera (7 s): al dar en el suelo, el polvo
	var golpes := [0]
	tolmo.cae.connect(func(_d): golpes[0] += 1)
	await _segundos(7.5)
	_comprueba("  al caer, da contra el suelo y levanta polvo", golpes[0] == 1, "%d golpes" % golpes[0])
	# el sonido: lo que tiene que haber sonado desde que despertó hasta que muere del todo
	var oidos := {}
	for x in _sonados:
		oidos[str(x[1]).trim_suffix("_1").trim_suffix("_2").trim_suffix("_3").trim_suffix("_4")] = true
	var faltan := []
	for n in ["despierta", "bramido", "golpe_suelo", "esfuerzo", "piedra_rompe", "paso", "muerte", "cae", "bufido"]:
		if not oidos.has(n):
			faltan.append(n)
	_comprueba("  suena todo lo que hace (%d sonidos)" % _sonados.size(), faltan.is_empty(), "faltan: %s; sonaron: %s" % [str(faltan), str(oidos.keys())])
	_grabando = false
	cam.make_current()
	cam.global_position = tolmo.global_position + nodo.global_basis * (hacia * 10.0 + lado * 4.0 + Vector3(0, 5, 0))
	cam.look_at(tolmo.global_position + arriba * 1.5, arriba)
	await _segundos(0.5)
	await _foto("09_muerto")
	# muerto, el cuerpo es sólido (Tolmo._solidifica), pero el cofre queda libre
	var cad: AnimatableBody3D = tolmo.get("_solido")
	var n_cap := _encendidas(cad)
	# un rayo desde arriba a una cápsula encendida (el tronco puede faltar si cayó junto al cofre)
	var blanco: Vector3 = tolmo.global_position
	for cs in cad.get_children():
		if not (cs as CollisionShape3D).disabled:
			blanco = (cs as Node3D).global_position
			break
	var esp := nodo.get_world_3d().direct_space_state
	var qc := PhysicsRayQueryParameters3D.create(blanco + arriba * 12.0, blanco - arriba * 2.0, 16)
	var dc := esp.intersect_ray(qc)
	_comprueba("muerto, el cuerpo es sólido", n_cap >= 6 and not dc.is_empty() and dc["collider"] == cad,
		"%d cápsulas" % n_cap)
	var al_cofre := 1e9
	for cs in (cad.get_children() if cad else []):
		var c3: CollisionShape3D = cs
		if c3.disabled:
			continue
		var cap: CapsuleShape3D = c3.shape
		var y := c3.global_basis.y.normalized() * (cap.height * 0.5 - cap.radius)
		var pc := Geometry3D.get_closest_point_to_segment(nodo.to_global(cofre_l), c3.global_position - y, c3.global_position + y)
		al_cofre = minf(al_cofre, pc.distance_to(nodo.to_global(cofre_l)) - cap.radius)
	_comprueba("  y deja libre el cofre", al_cofre > 2.0, "%.1f m del cofre a la cápsula más cercana" % al_cofre)
	# junto al cofre, por el lado donde no está el cuerpo
	var junto := cofre_l + (_v(g["centro"]) - cofre_l).normalized() * 1.8
	var bola := SphereShape3D.new()
	bola.radius = 0.5
	for i in 16:
		var ang := TAU * i / 16.0
		var cand := cofre_l + Vector3(cos(ang), 0, sin(ang)) * 2.0
		var qs := PhysicsShapeQueryParameters3D.new()
		qs.shape = bola
		qs.collision_mask = 1 | 16
		qs.transform = Transform3D(Basis(), _suelo(nodo, cand) + arriba * 1.2)
		if esp.intersect_shape(qs, 1).is_empty():
			junto = cand
			break
	piloto.setup_orientation(arriba, _suelo(nodo, junto) + arriba * 0.3, nodo.to_global(cofre_l + Vector3(0, 0.5, 0)))
	piloto.camera.make_current()
	await _segundos(1.0)
	await _foto("10_junto_al_cofre")
	_red.abre_cofre_cueva()
	var abre := await _espera(func(): return not _cofre.is_empty(), 6.0)
	_comprueba("el cofre se abre", abre and bool(_cofre.get("ok", false)),
		str(_cofre.get("razon", "")) + " " + str((_cofre.get("botin", []) as Array).map(func(b): return str(b.get("n", "")) + " " + str(b.get("id", "")))))
	await _segundos(1.5)
	_comprueba("  y la tapa gira", (e["bisagra"] as Node3D).rotation.x > deg_to_rad(80))
	cam.make_current()
	# por el lado libre (donde se puso el piloto), alto
	var al_libre := junto - cofre_l
	al_libre.y = 0
	cam.position = cofre_l + al_libre.normalized() * 4.5 + Vector3(0, 4.0, 0)
	cam.look_at(nodo.to_global(cofre_l + Vector3(0, 0.5, 0)), arriba)
	await _segundos(0.5)
	await _foto("11_cofre_abierto")

	# --- 6. fps en la guarida, y fuera ---
	piloto.setup_orientation(arriba, nodo.to_global(ent_g + Vector3(0, 0.3, 0)), nodo.to_global(t_l))
	piloto.camera.make_current()
	await _segundos(1.0)
	var n0 := Engine.get_frames_drawn()
	var t3 := Time.get_ticks_msec()
	await _segundos(4.0)
	var fps := float(Engine.get_frames_drawn() - n0) / ((Time.get_ticks_msec() - t3) / 1000.0)
	print("  medida: %.1f fps en la guarida" % fps)
	_comprueba("fps en la guarida", fps > 30.0, "%.1f" % fps)
	# bajo tierra no llueve (aunque fuera llueva: LluviaCiudad va colgada de la cámara)
	var gotas := 0
	for n in get_root().find_children("*", "Node3D", true, false):
		var sc = n.get_script()
		if sc and str(sc.resource_path).ends_with("LluviaCiudad.gd") and n.visible and float(n.get("_intensidad")) > 0.02:
			gotas += 1
	_comprueba("  dentro no llueve", gotas == 0, "%d lluvias encendidas" % gotas)
	piloto.setup_orientation(arriba, nodo.to_global(Vector3(0, 0.3, -0.3)), nodo.to_global(Vector3(0, 1, 5)))
	var fuera := await _espera(func(): return cv._cueva_dentro == "", 10.0)
	_comprueba("por la entrada, fuera otra vez", fuera)
	await _segundos(1.5)
	_comprueba("  y vuelve el sol (bajo_techo %.2f)" % CUEVAS.bajo_techo, CUEVAS.bajo_techo < 0.05)
	_comprueba("  delante de la boca", boca.to_local(piloto.global_position).z < 0.0,
		"%.1f m" % boca.to_local(piloto.global_position).z)
	await _foto("12_fuera")
	_fin()


## El suelo (mundo) bajo un punto del marco del interior: el estrado del cofre, la hoya...
func _suelo(nodo: Node3D, l: Vector3) -> Vector3:
	var w := nodo.to_global(l)
	var up := nodo.global_basis.y
	var hit := nodo.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(w + up * 4.0, w - up * 4.0))
	return hit["position"] if not hit.is_empty() else w


func _encendidas(cuerpo: Node) -> int:
	var n := 0
	for cs in (cuerpo.get_children() if cuerpo else []):
		if cs is CollisionShape3D and not cs.disabled:
			n += 1
	return n
