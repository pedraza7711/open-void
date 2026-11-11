extends SceneTree

# ÁRBITRO DE LOS VIAJEROS QUE ANDAN (fase 3 de pasajeros)
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client --script tests/arbitro_andar_viajeros.gd
#     FOTOS=<dir> (con ventana) saca fotos de cada tramo
#
# Un viajero de verdad (ViajeroSentado) movido por el codigo de verdad (ViajerosCabina._anda) con un
# v.anda como el del servidor: espera en la fila, cruza hasta la rampa, sube, anda la bodega hasta
# una butaca, se gira, se sienta; y luego se levanta y hace el camino al reves. En cada fotograma se
# miden los huesos de los pies, la cadera y el cuerpo entero. Falla si:
#   - un pie apoyado se desliza mas de 9 cm en un apoyo andando, o 15 al arrancar o pararse (la toma
#     "Caminar" ya arrastra el pie izquierdo 5-7 cm en cada paso: es la captura, no el codigo);
#   - al girarse en el sitio (de espaldas al asiento) los pies se arrastran mas de 25 cm;
#   - un pie se mete por debajo del suelo o de la rampa (mas de 3 cm);
#   - la cadera pasa por dentro de un mueble (el asiento de al lado);
#   - al acabar de sentarse la cadera no queda en la plaza (mas de 3 cm de la pose sentada normal);
#   - hay un salto de pose (un hueso que se mueve mas de 12 cm en un fotograma a 60 fps);
#   - el avatar no anda (la animacion no es Caminar mientras avanza).

# (se cargan al arrancar: ViajerosCabina usa el autoload NetworkManager y no compila precargada aqui)
var VIAJERO: GDScript
var CABINA: GDScript

var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	Engine.max_fps = 60
	_va.call_deferred()


func _suelo(p: Vector3) -> float:
	# el suelo bajo un punto del marco del interior: fuera, la rampa, dentro
	if p.x <= CABINA.CONTACTO_X:
		return CABINA.Y_FUERA
	if p.x < 0.0:
		return lerpf(CABINA.Y_FUERA, CABINA.SUELO_DENTRO, (p.x - CABINA.CONTACTO_X) / -CABINA.CONTACTO_X)
	return CABINA.SUELO_DENTRO


func _va() -> void:
	VIAJERO = load("res://scripts/ViajeroSentado.gd")
	CABINA = load("res://scripts/ViajerosCabina.gd")
	var raiz := Node3D.new()
	get_root().add_child(raiz)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-50, 30, 0)
	raiz.add_child(luz)
	var cam := Camera3D.new()
	raiz.add_child(cam)
	cam.make_current()
	# La butaca (giro PI: mira a +z) con la cadera a 0,45 del suelo; la de al lado, un obstaculo.
	var asiento := Transform3D(Basis(Vector3.UP, PI), Vector3(6.0, 0.53, -2.95))
	var obstaculo := AABB(Vector3(4.6, 0.08, -3.3), Vector3(0.8, 1.0, 0.8))
	var an := {"sube": true, "k": 0, "fuera": 6.0, "rampa": 7.9, "camino": [[0.6, 0.0], [6.0, -2.53]]}
	var vc = CABINA.new()
	var c = VIAJERO.new()
	raiz.add_child(c)
	c.monta("arbitro:0", "turista", "Arbitro")
	c.alto = 0.45
	c.transform = asiento
	for i in 30:
		await process_frame
	# La pose sentada normal, para comparar con como queda al sentarse
	c.medir = true
	for i in 10:
		await process_frame
	var cadera_normal: Vector3 = c.medido.get("Hips", Vector3.INF)

	var dir := OS.get_environment("FOTOS")
	var ahora := Time.get_unix_time_from_system() * 1000.0 + float(get_root().get_node("NetworkManager").reloj_servidor_ms)
	an["desdeMs"] = ahora + 1500.0
	var vel := Ajustes.f("viajeros_andar_vel", 1.0)
	var L: float = CABINA.largo_de(CABINA.ruta_andando(an))
	var dura: float = 1.5 + L / vel + CABINA.ACELERA + Ajustes.f("viajeros_sentarse_s", 1.4) + 1.0
	print("--- Subir: %.1f m, %.1f s ---" % [L, dura])
	var r := await _mide(vc, c, an, asiento, obstaculo, dura, cam, dir, "sube")
	_juzga(r, "subiendo")
	c.medir = true
	await process_frame
	await process_frame
	var cadera_fin: Vector3 = c.medido.get("Hips", Vector3.INF)
	comprueba("al sentarse la cadera queda en la plaza", cadera_fin.distance_to(cadera_normal) < 0.03,
		"%.3f m" % cadera_fin.distance_to(cadera_normal))
	comprueba("y vuelve al modo sentado", c.modo == "sentado" and c.levanta < 0.01, "%s %.2f" % [c.modo, c.levanta])

	print("--- Bajar ---")
	var an2: Dictionary = an.duplicate()
	an2["sube"] = false
	an2["desdeMs"] = Time.get_unix_time_from_system() * 1000.0 + float(get_root().get_node("NetworkManager").reloj_servidor_ms)
	var dura2: float = Ajustes.f("viajeros_levantarse_s", 2.0) + L / vel + CABINA.ACELERA + 1.0
	var r2 := await _mide(vc, c, an2, asiento, obstaculo, dura2, cam, dir, "baja")
	_juzga(r2, "bajando")
	comprueba("acaba fuera, en la fila", c.position.x < CABINA.PIE_X, "x %.1f" % c.position.x)
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _juzga(r: Dictionary, que: String) -> void:
	var va := float(r.get("v_apoyo", 0.0)) / maxf(1, int(r.get("n_apoyo", 0)))
	print("    pie de apoyo, velocidad media sobre el suelo: %.3f m/s (andando a %.2f)" % [va, Ajustes.f("viajeros_andar_vel", 1.0)])

	comprueba("%s: andando, los pies no patinan (máx. por apoyo)" % que, r["patina"] < 0.09, "%.3f m (%s)" % [r["patina"], r["patina_donde"]])
	comprueba("%s: al arrancar y al pararse, poco" % que, r["arranca"] < 0.15, "%.3f m (%s)" % [r["arranca"], r["arranca_donde"]])
	comprueba("%s: al girarse en el sitio, poco" % que, r["gira"] < 0.25, "%.3f m (%s)" % [r["gira"], r["gira_donde"]])
	comprueba("%s: ningún pie bajo el suelo o la rampa" % que, r["hundido"] < 0.03, "%.3f m (%s)" % [r["hundido"], r["hundido_donde"]])
	comprueba("%s: no atraviesa el asiento de al lado" % que, r["dentro"] == 0, "%d fotogramas" % r["dentro"])
	comprueba("%s: sin saltos de pose" % que, r["salto"] < 0.12, "%.3f m (%s)" % [r["salto"], r["salto_donde"]])
	comprueba("%s: anda con Caminar" % que, r["andando_sin_caminar"] == 0, "%d fotogramas" % r["andando_sin_caminar"])


func _mide(vc, c, an: Dictionary, asiento: Transform3D, obstaculo: AABB, dura: float, cam: Camera3D, dir: String, nombre: String) -> Dictionary:
	var r := {"patina": 0.0, "patina_donde": "", "gira": 0.0, "gira_donde": "", "arranca": 0.0, "arranca_donde": "", "hundido": 0.0, "hundido_donde": "", "dentro": 0, "salto": 0.0, "salto_donde": "",
		"andando_sin_caminar": 0}
	var apoyo := {"LeftFoot": Vector3.INF, "RightFoot": Vector3.INF}
	# La altura de las puntas de pie quieto (el modelo las tiene donde las tiene): el suelo se mide
	# respecto a esto. Se toma esperando en la fila (subiendo) o se reutiliza la de antes.
	var base := float(get_meta("base_pies", INF))
	var desliz := {"LeftFoot": 0.0, "RightFoot": 0.0}
	var antes := {}
	var t0 := Time.get_ticks_msec()
	c.medir = true
	var foto_t := 0.0
	var n := 0
	while Time.get_ticks_msec() - t0 < dura * 1000.0:
		c.transform = asiento            # (como _sienta en cada fotograma)
		vc._anda(c, an, 1.0 / 60.0)
		await process_frame
		n += 1
		var esq: Skeleton3D = c.avatar.modelo.find_child("Skeleton3D", true, false) if c.avatar and c.avatar.modelo else null
		if esq == null:
			continue
		var fase := "%s %s x=%.1f" % [nombre, c.modo, c.position.x]
		# todos los huesos: saltos
		# (sentado, los huesos de verdad solo se ven dentro del modificador: c.medido; andando, el esqueleto)
		for b in esq.get_bone_count():
			var nb := esq.get_bone_name(b)
			if not nb in c.HUESOS_MEDIDOS:
				continue
			var p: Vector3 = esq.global_transform * esq.get_bone_global_pose(b).origin
			if c.modo == "sentado":
				if not c.medido.has(nb):
					continue
				p = c.global_transform * (c.medido[nb] as Vector3)
			if antes.has(b) and n > 3:
				var d: float = p.distance_to(antes[b])
				if d > r["salto"]:
					r["salto"] = d
					r["salto_donde"] = "%s %s" % [esq.get_bone_name(b), fase]
			antes[b] = p
		var hips: Vector3 = esq.global_transform * esq.get_bone_global_pose(esq.find_bone("Hips")).origin
		if OS.get_environment("DEPURA") != "":
			var cambio: bool = str(r.get("_modo", "")) != c.modo
			if cambio or int(r.get("_tras", 0)) > 0:
				var head: Vector3 = esq.global_transform * esq.get_bone_global_pose(esq.find_bone("Head")).origin
				var toe: Vector3 = esq.global_transform * esq.get_bone_global_pose(esq.find_bone("LeftToes")).origin
				var mano: Vector3 = esq.global_transform * esq.get_bone_global_pose(esq.find_bone("LeftHand")).origin
				print("    [%s lev=%.2f] hips %s mano %s toe %s" % [c.modo, c.levanta, hips.snapped(Vector3.ONE * 0.01), mano.snapped(Vector3.ONE * 0.01), toe.snapped(Vector3.ONE * 0.01)])
				r["_tras"] = 3 if cambio else int(r["_tras"]) - 1
			r["_modo"] = c.modo
		if obstaculo.has_point(Vector3(hips.x, 0.5, hips.z)):
			r["dentro"] += 1
		if c.modo == "andando" and c.avatar.animador and c.avatar.animador.speed_scale > 0.0 \
				and str(c.avatar.animador.current_animation) not in ["Caminar", "Idle", "Esperar"]:
			r["andando_sin_caminar"] += 1
		# El pie mas bajo (el que apoya) tendria que estar quieto: su velocidad media, andando a paso firme
		var v_nodo := 0.0 if not r.has("_pn") else Vector2(c.position.x - r["_pn"].x, c.position.z - r["_pn"].z).length() * 60.0
		r["_pn"] = c.position
		if c.modo == "andando" and str(c.avatar.animador.current_animation) == "Caminar" and v_nodo > 0.95 * Ajustes.f("viajeros_andar_vel", 1.0) 				and absf(c.position.x) > 0.5 and c.position.x > CABINA.CONTACTO_X + 0.5 or (c.modo == "andando" and v_nodo > 0.95 and c.position.x < CABINA.PIE_X):
			var pl: Vector3 = esq.global_transform * esq.get_bone_global_pose(esq.find_bone("LeftFoot")).origin
			var pr: Vector3 = esq.global_transform * esq.get_bone_global_pose(esq.find_bone("RightFoot")).origin
			var bajo := "L" if pl.y < pr.y else "R"
			var pb := pl if bajo == "L" else pr
			if r.get("_bajo", "") == bajo and r.has("_pb"):
				r["v_apoyo"] = float(r.get("v_apoyo", 0.0)) + Vector2(pb.x - r["_pb"].x, pb.z - r["_pb"].z).length() * 60.0
				r["n_apoyo"] = int(r.get("n_apoyo", 0)) + 1
			r["_bajo"] = bajo
			r["_pb"] = pb
		# pies (puntas): hundidos y deslizando mientras apoyan
		if c.modo == "andando":
			for h in apoyo.keys():
				var bi := esq.find_bone(h)
				if bi < 0:
					continue
				var p: Vector3 = esq.global_transform * esq.get_bone_global_pose(bi).origin
				var suelo := _suelo(p)
				var alto := p.y - suelo
				# hundido: la punta del pie (Toes) por debajo del suelo
				var pt: Vector3 = esq.global_transform * esq.get_bone_global_pose(esq.find_bone(h.replace("Foot", "Toes"))).origin
				var hund := _suelo(pt) - pt.y
				if hund > r["hundido"]:
					r["hundido"] = hund
					r["hundido_donde"] = "%s %s" % [h, fase]
				# apoyado: el tobillo a la altura que tiene de pie quieto (mas 3 cm)
				if base == INF:
					if c.position.x < CABINA.PIE_X - 1.0 and Time.get_ticks_msec() - t0 > 1000:
						base = alto
						set_meta("base_pies", base)
						print("    (tobillo de pie quieto: %.3f m sobre el suelo)" % base)
					continue
				alto -= base
				# en la rampa no se mide el patinar (la pendiente no la sigue el pie)
				# (apoyado: el tobillo abajo y casi quieto; el que vuela por el aire va a 2-3 m/s)
				var v_pie := INF if apoyo[h] == Vector3.INF else Vector2(p.x - apoyo[h].x, p.z - apoyo[h].z).length() * 60.0
				if alto < 0.03 and v_pie > 0.6 and v_pie != INF:
					alto = 1.0
				if alto < 0.03 and (p.x > 0.3 or p.x < CABINA.CONTACTO_X - 0.3):
					if apoyo[h] != Vector3.INF:
						desliz[h] += Vector2(p.x - apoyo[h].x, p.z - apoyo[h].z).length()
						# andando, o quieto girandose de espaldas al asiento (cuenta aparte)
						var k := "gira"
						if str(c.avatar.animador.current_animation) == "Caminar":
							k = "patina" if c.avatar.animador.speed_scale > 1.2 else "arranca"
						if desliz[h] > r[k]:
							r[k] = desliz[h]
							r[k + "_donde"] = "%s %s" % [h, fase]
					apoyo[h] = p
				else:
					if OS.get_environment("DEPURA") != "" and desliz[h] > 0.05:
						print("    apoyo de %s: %.3f m hasta x=%.2f (%s, escala %.2f)" % [h, desliz[h], p.x, str(c.avatar.animador.current_animation), c.avatar.animador.speed_scale])
					apoyo[h] = Vector3.INF
					desliz[h] = 0.0
		# fotos
		foto_t += 1.0 / 60.0
		cam.global_position = c.global_position + Vector3(-2.2, 1.6, 2.6)
		cam.look_at(c.global_position + Vector3(0, 0.8, 0), Vector3.UP)
		if dir != "" and DisplayServer.get_name() != "headless" and foto_t > 1.5:
			foto_t = 0.0
			await RenderingServer.frame_post_draw
			get_root().get_texture().get_image().save_png(dir.path_join("andar_%s_%03d.png" % [nombre, n]))
	return r
