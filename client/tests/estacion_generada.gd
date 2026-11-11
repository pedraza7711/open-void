extends SceneTree

# EL EDIFICIO DE UNA ESTACION ABANDONADA, SIN SERVIDOR
#
#     godot --path client --script tests/estacion_generada.gd          (fotos, con ventana)
#     godot --headless --path client --script tests/estacion_generada.gd
#
# Monta EstacionAbandonada con planos fijos sacados de server/estaciones.js
# (tests/_estaciones_banco.json, regenerable con el node -e de la cabecera de
# ese archivo) y comprueba lo que no depende de la red: que hay suelo bajo
# cada celda, que no hay paredes en medio de los pasos entre celdas, que las
# cajas quedan sobre el suelo, y cuanto cuesta dibujarla. Con FOTOS=<dir>,
# fotos de cada sala desde su puerta.
#
# Para regenerar los planos:
#   node -e "const E=require('./server/estaciones.js');const o={};for(const[s,n]of[[777,2],[4242,3],[99,1],[1,3]])o[s]=E.genera(s,n);require('fs').writeFileSync('client/tests/_estaciones_banco.json',JSON.stringify(o))"

const ESTACION := preload("res://scripts/EstacionAbandonada.gd")

var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	get_root().size = Vector2i(1600, 900)
	_arranca.call_deferred()


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


func _foto(nombre: String) -> void:
	var dir := OS.get_environment("FOTOS")
	if dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(dir.path_join(nombre + ".png"))


func _rayo(espacio: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, ESTACION.CAPA)
	return espacio.intersect_ray(q)


func _arranca() -> void:
	var f := FileAccess.open("res://tests/_estaciones_banco.json", FileAccess.READ)
	var planos: Dictionary = JSON.parse_string(f.get_as_text())
	var solo := OS.get_environment("SEMILLA")
	for semilla in planos:
		if solo != "" and semilla != solo:
			continue
		await _prueba(str(semilla), planos[semilla])
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _prueba(semilla: String, desc: Dictionary) -> void:
	print("--- semilla %s: nivel %d, %s, %d celdas ---" % [semilla, int(desc["nivel"]),
		str(desc["tema"]["id"]), desc["celdas"].size()])
	var est := ESTACION.new()
	get_root().add_child(est)
	est.construye(desc, [])
	var cam := Camera3D.new()
	cam.fov = 85.0
	cam.near = 0.05
	cam.cull_mask = ESTACION.CAPA_VISUAL
	# Un "piloto" de mentira: la estacion decide que dibujar segun donde
	# esta. La camara va aparte, para ponerla donde haga falta la foto.
	var falso_piloto := Node3D.new()
	get_root().add_child(falso_piloto)
	get_root().add_child(cam)
	# El mismo entorno que pone la sesion de verdad.
	cam.environment = load("res://scripts/EstacionSesion.gd").entorno_de(desc)
	cam.make_current()
	await _dura(0.3)

	var espacio := est.get_world_3d().direct_space_state
	# Suelo bajo el centro de cada celda y en la boca de cada paso.
	var sin_suelo: Array = []
	var tapados: Array = []
	for c in desc["celdas"]:
		var centro: Vector3 = est.to_global(est.centro_celda(c))
		if _rayo(espacio, centro + Vector3(0, 1, 0), centro + Vector3(0, -1, 0)).is_empty():
			sin_suelo.append(int(c["i"]))
		for lado in 4:
			if int(c["puertas"][lado]) == 0:
				continue
			var dir := Vector3(ESTACION.DX[lado], 0, ESTACION.DZ[lado])
			# A la altura de la cadera, cruzando el umbral de un lado al otro:
			# si choca con algo que no es una puerta, el paso esta tapado. Solo
			# el umbral: el mobiliario del centro de una sala se rodea.
			var a := centro + dir * (est.celda * 0.5 - 1.2) + Vector3(0, 1.0, 0)
			var b := centro + dir * (est.celda * 0.5 + 1.2) + Vector3(0, 1.0, 0)
			var r := _rayo(espacio, a, b)
			if not r.is_empty() and not str(r["collider"].get_parent().name).begins_with("est_puerta"):
				var ruta := str(r["collider"].get_parent().name)
				tapados.append("%d/%d(%s)" % [int(c["i"]), lado, ruta])
	comprueba("hay suelo en todas las celdas", sin_suelo.is_empty(), str(sin_suelo))
	comprueba("ningun paso entre celdas esta tapado", tapados.is_empty(), str(tapados.slice(0, 6)))

	# Las cajas: apoyadas y con su colision.
	var flotan := 0
	for id in est._cajas:
		var c = est._cajas[id]
		var p: Vector3 = c["nodo"].global_position
		var r := _rayo(espacio, p + Vector3(0, 3.0, 0), p + Vector3(0, -0.5, 0))
		if r.is_empty() or absf(r["position"].y - (p.y + float(c["alto"]))) > 0.15:
			flotan += 1
	comprueba("las cajas tienen colision y estan en el suelo", flotan == 0, "%d mal de %d" % [flotan, est._cajas.size()])

	# Fotos y coste, desde la esclusa y desde la puerta de algunas salas.
	var e: Vector3 = est.punto_entrada()
	cam.global_position = est.to_global(e + Vector3(0, 1.7, 0))
	cam.look_at(est.to_global(e + Vector3(0, 1.4, 6)))
	est.piloto = falso_piloto
	falso_piloto.global_position = est.to_global(e)
	est._actualiza_visibles(true)
	await _dura(0.5)
	await _foto("gen_%s_00_esclusa" % semilla)
	var hechas := {}
	for c in desc["celdas"]:
		var mod := str(c["mod"])
		if hechas.has(mod) or mod == "esclusa":
			continue
		hechas[mod] = true
		var centro: Vector3 = est.centro_celda(c)
		var lado := 0
		for s in 4:
			if int(c["puertas"][s]) != 0:
				lado = s
				break
		var desde := centro + Vector3(ESTACION.DX[lado], 0, ESTACION.DZ[lado]) * 3.3
		falso_piloto.global_position = est.to_global(desde)
		est._actualiza_visibles(true)
		cam.global_position = est.to_global(desde + Vector3(0, 1.7, 0))
		cam.look_at(est.to_global(centro + Vector3(0, 0.8, 0)))
		await _dura(0.35)
		await _foto("gen_%s_%s" % [semilla, mod])
	var t0 := Time.get_ticks_msec()
	var f0 := Engine.get_process_frames()
	await _dura(1.5)
	var fps := float(Engine.get_process_frames() - f0) / ((Time.get_ticks_msec() - t0) / 1000.0)
	print("  (%.0f fps, %d celdas dibujadas, %d luces)" % [fps, est.celdas_visibles(), est.luces_encendidas()])
	falso_piloto.queue_free()
	cam.queue_free()
	est.queue_free()
	await _dura(0.2)

