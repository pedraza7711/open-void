extends SceneTree

# UN PUEBLO DEL DESIERTO EN EL JUEGO DE VERDAD (Kaisu)
#
#     PUEBLO=dia SCRIPT=pueblo_real VENTANA=1 FOTOS=<dir> node server/tests/carga_cliente_real.js
#     (PUEBLO=<tipo> elige el pueblo de ese tipo; PUEBLO=noche, el que esta de noche;
#      SIN_LOCALES=1 sin cantina ni tienda por dentro; LOCAL_SIN=tele,gente,luces,traga para medir)
#
# El lanzador deja la nave 40 m sobre la pista del pueblo. Aqui se espera a
# que llegue en s_init con su plano y a que PuestosCarga lo monte, se
# comprueba lo que tiene que seguir funcionando (el suelo es el terreno
# allanado, la terminal se encuentra, hay colision) y una camara libre lo
# fotografia: desde el aire, desde una azotea, desde la calle mayor, junto a
# la terminal y desde el muelle. Luego la cantina y la tienda (LocalPueblo.gd):
# las puertas dejan pasar y los muros no, un "piloto" de mentira entra y sale
# de la cantina (el servidor lo da por dentro: c_cantina_entra con la pose a
# pie) y abre la tienda del chatarrero; y fotos dentro.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
# (NIEVE=1 en el lanzador: la base polar de Rens II; el lanzador deja el planeta en PUEBLO_PLANETA)
var ID := (OS.get_environment("PLANETA_ID") if OS.has_environment("PLANETA_ID") else "planet_G0_0_1")  # el planeta lo dice el lanzador (antes, planet_jita_2)

var _red: Node
var _main: Node
var _dir := ""
var _fallos := 0


func _initialize() -> void:
	Engine.max_fps = 60
	create_timer(300.0).timeout.connect(func():
		print("  MAL  el banco no termino en 300 s")
		quit(1))
	_dir = OS.get_environment("FOTOS")
	DirAccess.make_dir_recursive_absolute(_dir)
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


func _comprueba(nombre: String, ok: bool, detalle := "") -> void:
	if not ok:
		_fallos += 1
	print("  %s  %s   %s" % ["OK " if ok else "MAL", nombre, detalle])


func _arranca() -> void:
	if OS.get_environment("PUEBLO_PLANETA") != "":
		ID = OS.get_environment("PUEBLO_PLANETA")
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await _fotogramas(30)
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": OS.get_environment("PILOTO"), "password": "BancoIFCS123"})
	await _espera(func(): return _main.get("local_ship_node") != null, 25.0)
	var hay := await _espera(func():
		var p = _main.active_ships.get(ID)
		return p != null and is_instance_valid(p) and p.is_entity_configured, 25.0)
	if not hay:
		_comprueba("aparece el planeta", false)
		quit(1)
		return
	var planeta: Node3D = _main.active_ships[ID]
	var pid := OS.get_environment("PUEBLO_ID")
	var datos: Dictionary = {}
	for p in _red.get_puestos_for_planet(ID):
		if str(p.get("id", "")) == pid:
			datos = p
	_comprueba("llega el puesto con su plano", datos.get("plano") is Dictionary, pid)
	if datos.is_empty():
		quit(1)
		return
	var plano: Dictionary = datos["plano"]
	print("  pueblo %s (%s): %d piezas, radio %.0f m, %d ranuras, %d bahias" % [datos.get("nombre"), datos.get("tipo"),
		(plano.get("piezas", []) as Array).size(), float(plano.get("radio", 0)), (plano.get("ranuras", []) as Array).size(),
		(plano.get("bahias", []) as Array).size()])
	var puestos: Node = planeta.get("planet_puestos")
	_comprueba("ShipController monta PuestosCarga", puestos != null)
	if puestos == null:
		quit(1)
		return
	var hecho := await _espera(func(): return puestos.nodo_de(pid) != null, 20.0)
	_comprueba("el pueblo se monta", hecho)
	var holder: Node3D = puestos.nodo_de(pid)
	if holder == null:
		quit(1)
		return
	var pb := holder.get_node_or_null("Pueblo")
	_comprueba("lo monta PuebloDesierto (sin losa)", pb != null and holder.get_node_or_null("Cubierta") == null)
	var cuerpo := holder.find_child("Estructura", true, false)
	_comprueba("las piezas tienen colision", cuerpo != null and cuerpo.get_child_count() > 100,
		"%d cajas" % (cuerpo.get_child_count() if cuerpo else 0))
	_comprueba("balizas y luces de bahia", (holder.get_meta("balizas", []) as Array).size() >= 8
		and (holder.get_meta("luces_bahia", {}) as Dictionary).size() == (plano.get("bahias", []) as Array).size())

	# El suelo del piloto en la plaza es el terreno allanado a la cota del pueblo
	var P := planeta.global_position
	var R: float = planeta.planet_radius
	var term: Array = (plano.get("terminal", {}) as Dictionary).get("pos", [0, 0, 0])
	var wt := holder.to_global(Vector3(float(term[0]), float(term[1]), float(term[2])))
	var dl: Vector3 = planeta.global_transform.basis.inverse() * (wt - P).normalized()
	var r_t: float = PatchTerrain.surface_radius(dl, R, planeta.terrain_seed, planeta.sea_level)
	var r_suelo: float = _red.nivela_casas(_red.get_allanados_for_planet(ID), dl, R, r_t)
	var dif := (wt - P).length() - r_suelo
	_comprueba("la terminal esta a ras del suelo allanado", absf(dif) < 0.3, "%.2f m (relieve sin allanar: %.1f m)" % [dif, (wt - P).length() - r_t])
	_comprueba("la cota es la del allanado", absf(r_suelo - float(datos.get("deckRadius", 0))) < 0.05,
		"%.3f / %.3f" % [r_suelo, float(datos.get("deckRadius", 0))])
	var tc: Dictionary = puestos.terminal_cerca(wt, 2.5)
	_comprueba("terminal_cerca la encuentra", str(tc.get("id", "")) == pid)
	_comprueba("puesto_en reconoce la plaza", str(puestos.puesto_en(wt).get("id", "")) == pid)

	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.2
	cam.far = 150000.0
	_main.add_child(cam)
	cam.make_current()
	var up := holder.global_transform.basis.y.normalized()
	var calle: Dictionary = plano.get("calle", {})
	var zs := float(calle.get("zs", 24))
	var ze := float(calle.get("ze", 70))
	var w := float(calle.get("w", 5))
	var en_suelo := func(x: float, z: float, alto: float) -> Vector3:
		return holder.to_global(Vector3(x, puestos._suelo_local(datos, x, z) + alto, z))
	# una azotea alta cerca de la plaza (como la lamina 1)
	var techo := Vector3(-30, 9, 10)
	for p in plano.get("piezas", []):
		if str(p.get("n", "")).begins_with("pb_casa_d") or str(p.get("n", "")).begins_with("pb_torre"):
			techo = Vector3(float(p["x"]), float(p["y"]) + 9.5, float(p["z"]))
			break
	var tomas := [
		["aire", holder.to_global(Vector3(-95, 70, -60)), holder.to_global(Vector3(0, 0, 18)), 55.0],
		["aire_calle", holder.to_global(Vector3(30, 45, ze + 40)), holder.to_global(Vector3(0, 0, 10)), 55.0],
		["azotea", holder.to_global(techo + Vector3(0, 1.7, 0)), holder.to_global(Vector3(0, 2, -15)), 70.0],
		["calle", en_suelo.call(-w * 0.3, ze - 10.0, 1.7), en_suelo.call(0.0, zs - 10.0, 3.0), 70.0],
		["calle_baja", en_suelo.call(w * 0.5, (zs + ze) * 0.5, 1.6), en_suelo.call(-w * 0.2, zs, 2.5), 70.0],
		["terminal", en_suelo.call(float(term[0]) + 6.0, float(term[2]) + 9.0, 1.7), en_suelo.call(float(term[0]), float(term[2]), 1.5), 65.0],
		["pista", en_suelo.call(0.0, 6.0, 1.7), en_suelo.call(0.0, -21.0, 0.0), 75.0],
	]
	if str(plano.get("estilo", "")) == "nieve":
		var cant := Vector3(0, 0, 30)
		var pasa := Vector3(0, 0, 22)
		for p in plano.get("piezas", []):
			if str(p.get("n", "")) == "pn_cantina":
				cant = Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
			elif str(p.get("n", "")) == "pn_pasarela":
				pasa = Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
		var dp := Vector3(pasa.x, 0, pasa.z).normalized()
		tomas = [
			["aire", holder.to_global(Vector3(-60, 75, -95)), holder.to_global(Vector3(0, 0, 12)), 55.0],
			["aire_arco", holder.to_global(Vector3(10, 42, -62)), holder.to_global(Vector3(0, 2, 22)), 55.0],
			["plataforma", en_suelo.call(0.0, -24.0, 9.0), en_suelo.call(0.0, 28.0, 2.0), 70.0],
			["terminal", en_suelo.call(float(term[0]) + 7.0, float(term[2]) - 6.0, 1.7), en_suelo.call(float(term[0]), float(term[2]), 1.5), 65.0],
			["pasarela", en_suelo.call(pasa.x - dp.x * 6.0, pasa.z - dp.z * 6.0, 1.7), en_suelo.call(pasa.x + dp.x * 8.0, pasa.z + dp.z * 8.0, 2.2), 70.0],
			["cantina", en_suelo.call(cant.x * 0.55, cant.z * 0.55, 1.7), en_suelo.call(cant.x, cant.z, 2.5), 70.0],
			["muelle", en_suelo.call(-20.0, 9.0, 2.2), en_suelo.call(-28.0, -3.0, 0.0), 70.0],
		]
	if str(plano.get("estilo", "")) == "templado":
		# (TEMPLADO=bosque|costa|ladera en el lanzador) el corro de casas, la plataforma y lo
		# especial de su manera: el embarcadero en la costa, una casa de piedra en la ladera.
		var cant := Vector3(0, 0, 30)
		var esp := Vector3(0, 0, 60)
		var esp_n := "pt_muelle_fin" if str(plano.get("manera", "")) == "costa" else "pt_piedra"
		for p in plano.get("piezas", []):
			var nn := str(p.get("n", ""))
			if nn == "pt_cantina":
				cant = Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
			elif nn.begins_with(esp_n) or (esp_n == "pt_piedra" and nn.begins_with("pt_cabana") and esp.z == 60):
				esp = Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
		var dc := Vector3(cant.x, 0, cant.z).normalized()
		var de := Vector3(esp.x, 0, esp.z).normalized()
		tomas = [
			["aire", holder.to_global(-dc * 95.0 + Vector3(0, 70, 0)), holder.to_global(dc * 15.0), 55.0],
			["aire_corro", holder.to_global(-dc * 50.0 + Vector3(0, 30, 0)), holder.to_global(dc * 26.0 + Vector3(0, 2, 0)), 55.0],
			["plataforma", en_suelo.call(-dc.x * 22.0, -dc.z * 22.0, 6.0), en_suelo.call(dc.x * 28.0, dc.z * 28.0, 2.0), 70.0],
			["terminal", en_suelo.call(float(term[0]) + 7.0, float(term[2]) - 6.0, 1.7), en_suelo.call(float(term[0]), float(term[2]), 1.5), 65.0],
			["cantina", en_suelo.call(cant.x * 0.55, cant.z * 0.55, 1.7), en_suelo.call(cant.x, cant.z, 2.5), 70.0],
			["muelle", en_suelo.call(-20.0, 9.0, 2.2), en_suelo.call(-28.0, -3.0, 0.0), 70.0],
			["especial", holder.to_global(esp - de * 16.0 + de.cross(Vector3.UP) * 8.0 + Vector3(0, 6.0, 0)), holder.to_global(esp + Vector3(0, 1, 0)), 65.0],
		]
	if str(plano.get("estilo", "")) == "exotico":
		# (EXOTICO=claro|pantano en el lanzador) el corro de modulos, la plataforma, y lo especial:
		# la pasarela hasta el palafito en el pantano, una seta gigante en el claro.
		var cant := Vector3(0, 0, 30)
		var esp := Vector3(0, 0, 60)
		var esp_n := "pe_palafito" if str(plano.get("manera", "")) == "pantano" else "pe_seta_"
		for p in plano.get("piezas", []):
			var nn := str(p.get("n", ""))
			if nn == "pe_cantina":
				cant = Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
			elif nn.begins_with(esp_n) and esp.z == 60:
				esp = Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
		var dc := Vector3(cant.x, 0, cant.z).normalized()
		var de := Vector3(esp.x, 0, esp.z).normalized()
		tomas = [
			["aire", holder.to_global(-dc * 95.0 + Vector3(0, 70, 0)), holder.to_global(dc * 15.0), 55.0],
			["aire_corro", holder.to_global(-dc * 50.0 + Vector3(0, 30, 0)), holder.to_global(dc * 26.0 + Vector3(0, 2, 0)), 55.0],
			["plataforma", en_suelo.call(-dc.x * 22.0, -dc.z * 22.0, 6.0), en_suelo.call(dc.x * 28.0, dc.z * 28.0, 2.0), 70.0],
			["terminal", en_suelo.call(float(term[0]) + 7.0, float(term[2]) - 6.0, 1.7), en_suelo.call(float(term[0]), float(term[2]), 1.5), 65.0],
			["cantina", en_suelo.call(cant.x * 0.55, cant.z * 0.55, 1.7), en_suelo.call(cant.x, cant.z, 2.5), 70.0],
			["muelle", en_suelo.call(-20.0, 9.0, 2.2), en_suelo.call(-28.0, -3.0, 0.0), 70.0],
			["especial", holder.to_global(esp - de * 18.0 + de.cross(Vector3.UP) * 8.0 + Vector3(0, 5.0, 0)), holder.to_global(esp + Vector3(0, 3, 0)), 65.0],
		]
	if str(plano.get("estilo", "")) == "mar":
		# (FLOTANTE=1|mercado|puerto en el lanzador) el asentamiento del mar: la cubierta esta en y = 0 del
		# marco y entre las islas hay agua, asi que las tomas van a esa altura, sin _suelo_local.
		var en_cub := func(x: float, z: float, alto: float) -> Vector3:
			return holder.to_global(Vector3(x, alto, z))
		var cant := Vector3(0, 0, 50)
		var merc := Vector3(50, 0, 0)
		var muel := Vector3(0, 0, -70)
		var esp := Vector3(-50, 0, 30)
		for p in plano.get("piezas", []):
			var nn := str(p.get("n", ""))
			var v := Vector3(float(p["x"]), float(p.get("y", 0.0)), float(p["z"]))
			if nn == "pm_cantina":
				cant = v
			elif nn.begins_with("pm_puesto_") and merc == Vector3(50, 0, 0) and v.length() > 40.0:
				merc = v
			elif nn == "pm_muelle" and muel == Vector3(0, 0, -70):
				muel = v
			elif (nn == "pm_grua_portico" or nn.begins_with("pm_palmera")) and esp == Vector3(-50, 0, 30):
				esp = v
		var dc := Vector3(cant.x, 0, cant.z).normalized()
		var dm := Vector3(merc.x, 0, merc.z).normalized()
		var dmu := Vector3(muel.x, 0, muel.z).normalized()
		var de := Vector3(esp.x, 0, esp.z).normalized()
		tomas = [
			["aire", holder.to_global(-dc * 120.0 + Vector3(0, 85, 0)), holder.to_global(dc * 10.0), 55.0],
			["aire_bajo", holder.to_global(-dm * 75.0 + dm.cross(Vector3.UP) * 30.0 + Vector3(0, 20, 0)), holder.to_global(dm * 30.0), 60.0],
			["plataforma", en_cub.call(-dc.x * 24.0, -dc.z * 24.0, 5.0), en_cub.call(dc.x * 40.0, dc.z * 40.0, 2.0), 70.0],
			["mercado", en_cub.call(merc.x - dm.x * 14.0, merc.z - dm.z * 14.0, 1.7), en_cub.call(merc.x + dm.x * 6.0, merc.z + dm.z * 6.0, 1.6), 70.0],
			["pasarela", en_cub.call(dm.x * 33.0, dm.z * 33.0, 1.7), en_cub.call(dm.x * 60.0, dm.z * 60.0, 2.0), 70.0],
			["muelle", holder.to_global(muel + dmu * 14.0 + dmu.cross(Vector3.UP) * 9.0 + Vector3(0, 3.0, 0)), holder.to_global(muel - dmu * 4.0), 65.0],
			["terminal", en_cub.call(float(term[0]) + 7.0, float(term[2]) - 6.0, 1.7), en_cub.call(float(term[0]), float(term[2]), 1.5), 65.0],
			["cantina", en_cub.call(cant.x - dc.x * 12.0, cant.z - dc.z * 12.0, 1.7), en_cub.call(cant.x, cant.z, 2.5), 70.0],
			["especial", holder.to_global(esp - de * 26.0 + de.cross(Vector3.UP) * 10.0 + Vector3(0, 9.0, 0)), holder.to_global(esp + Vector3(0, 4, 0)), 65.0],
		]
	for c in _main.find_children("*", "Camera3D", true, false):
		if c != cam:
			(c as Camera3D).current = false
			c.process_mode = Node.PROCESS_MODE_DISABLED
	for n in _main.find_children("*", "CharacterBody3D", true, false):
		n.process_mode = Node.PROCESS_MODE_DISABLED
	for c in _main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var t_fps := 0.0
	var n_fps := 0
	for t in tomas:
		cam.fov = float(t[3])
		cam.look_at_from_position(t[1], t[2], up)
		cam.make_current()
		await _fotogramas(10)
		var surf: Node = planeta.planet_surface
		await _espera(func(): return surf._has_patch and surf._build_task == -1, 30.0)
		for k in range(120):
			cam.make_current()
			await process_frame
		t_fps += Engine.get_frames_per_second()
		n_fps += 1
		var nombre := "pueblo_%s.png" % t[0]
		get_root().get_texture().get_image().save_png(_dir.path_join(nombre))
		print("  foto ", nombre, "  (%d fps)  %d llamadas, %d objetos, %.1f ms proceso" % [Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	print("  medida: %.0f fps de media en las tomas" % (t_fps / maxf(n_fps, 1)))
	if OS.get_environment("SIN_LOCALES") == "":
		await _locales(pb, cam, up)
	print("\n%s" % ("Todo bien" if _fallos == 0 else "%d FALLO(S)" % _fallos))
	quit(1 if _fallos else 0)


# ------------------------------------------------------------
#  La cantina y la tienda por dentro
# ------------------------------------------------------------

var _cantina_res: Dictionary = {}
var _chatarrero_res: Dictionary = {}


func _foto(cam: Camera3D, nombre: String, frames: int = 90) -> float:
	for k in range(frames):
		cam.make_current()
		await process_frame
	var fps := Engine.get_frames_per_second()
	get_root().get_texture().get_image().save_png(_dir.path_join(nombre))
	print("  foto ", nombre, "  (%d fps)  %d llamadas, %d objetos, %.1f ms proceso, %.1f ms fisica" % [fps,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	return fps


## Un piloto a pie DE VERDAD (PilotFPSController con mando) entra andando por la puerta, sin saltar,
## da vueltas por la sala y no lo saca nada; los pies, sobre la losa del suelo (no hundidos).
func _camina_dentro(loc: Node3D, puerta: Vector3, sala: AABB, nombre: String) -> void:
	var planeta: Node3D = _main.active_ships[ID]
	var pi := (load("res://scripts/PilotFPSController.gd") as GDScript).new() as CharacterBody3D
	get_root().add_child(pi)
	pi.set_planet_context(planeta)
	pi.usar_mando = true
	pi.set("sin_saltar", true)
	var up := (loc.global_position - planeta.global_position).normalized()
	var dentro := Vector3(puerta.x, 0.0, sala.position.z + 1.6)
	pi.setup_orientation(up, loc.to_global(puerta + Vector3(0, 0.3, -4.0)), loc.to_global(dentro))
	await _fotogramas(20)
	pi.mando = Vector2(0, -1)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000 and not loc.en_sala(loc.to_local(pi.global_position) + Vector3(0, 0.3, 0)):
		await physics_frame
	var l: Vector3 = loc.to_local(pi.global_position)
	_comprueba("a pie, sin saltar, se entra andando en la " + nombre, loc.en_sala(l + Vector3(0, 0.3, 0)),
		"%.1f s, en %s" % [(Time.get_ticks_msec() - t0) / 1000.0, l])
	# Sigue hasta el sitio libre de delante de la puerta y se queda; luego pasea a los lados y vuelve.
	await create_timer(0.35).timeout
	pi.mando = Vector2.ZERO
	await create_timer(1.0).timeout
	var suelo: float = loc.get("_suelo_y")
	l = loc.to_local(pi.global_position)
	_comprueba("los pies sobre la losa de la " + nombre, absf(l.y - suelo) < 0.12, "pies a %.3f, losa a %.3f" % [l.y, suelo])
	var fuera := 0
	for m in [Vector2(1, 0), Vector2(-1, 0), Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1)]:
		pi.mando = m
		var t1 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t1 < 900:
			await physics_frame
			if not loc.en_sala(loc.to_local(pi.global_position) + Vector3(0, 0.3, 0)):
				fuera += 1
	pi.mando = Vector2.ZERO
	await create_timer(0.5).timeout
	_comprueba("paseando por la " + nombre + " no te saca", fuera == 0, "%d cuadros fuera, acaba en %s" % [fuera, loc.to_local(pi.global_position)])
	# Y se sale andando: hasta delante de la puerta (por dentro) y luego afuera
	for meta in [dentro, puerta + Vector3(0, 0, -5.0)]:
		pi.mando = Vector2(0, -1)
		var t2 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t2 < 4000:
			var g: Vector3 = loc.to_global(Vector3(meta.x, loc.to_local(pi.global_position).y, meta.z))
			if pi.global_position.distance_to(g) < 0.4:
				break
			var der: Vector3 = pi.get("_der_ref")
			var dir := (g - pi.global_position).normalized()
			pi.yaw = atan2(dir.dot(der), dir.dot(up.cross(der)))
			await physics_frame
		pi.mando = Vector2.ZERO
		await _fotogramas(5)
	_comprueba("y se sale andando de la " + nombre, not loc.en_sala(loc.to_local(pi.global_position) + Vector3(0, 0.3, 0)), str(loc.to_local(pi.global_position)))
	pi.queue_free()
	await _fotogramas(2)


func _locales(pb: Node, cam: Camera3D, up: Vector3) -> void:
	var cantina: Node3D = null
	var tienda: Node3D = null
	for l in pb.get("locales"):
		if l.tipo == "cantina":
			cantina = l
		elif l.tipo == "tienda":
			tienda = l
	_comprueba("la cantina y la tienda se montan por dentro", cantina != null and tienda != null
		and cantina.get_node_or_null("Muebles") != null and tienda.get_node_or_null("Muebles") != null, str((pb.get("locales") as Array).map(func(l): return "%s:%s" % [l.get("_n"), str(l.get_children().map(func(h): return str(h.name)))])) + " piezas locales en plano: " + str((pb.plano.get("piezas", []) as Array).filter(func(p): return str(p.get("n","")).begins_with("pb_cantina") or str(p.get("n","")).begins_with("pb_tienda")).map(func(p): return [p.get("n"), p.has("dentro")])))
	if cantina == null or tienda == null:
		return
	var nc := str(cantina.get("_n"))
	var nt := str(tienda.get("_n"))
	var kit: Dictionary = (load("res://scripts/PuebloDesierto.gd") as GDScript).kit()
	var anclas: Dictionary = kit.get("anclas", {})
	var puerta_de := func(n: String) -> Vector3:
		var a: Array = ((anclas.get(n, {}) as Dictionary).get("puerta", [[0, 0, -6]]) as Array)[0]
		return Vector3(float(a[0]), 0.1, float(a[2]))
	var pc: Vector3 = puerta_de.call(nc)          # 0,6 m fuera de la puerta
	var pt: Vector3 = puerta_de.call(nt)
	var sc: AABB = cantina.get("_sala")
	var st: AABB = tienda.get("_sala")
	var int_d: Dictionary = {}
	for p in pb.plano.get("piezas", []):
		if str(p.get("n", "")) == nc and p.get("dentro") is Dictionary:
			int_d = p["dentro"]
	print("  cantina %s (%s, %.1f x %.1f m), tienda %s; interior: %d piezas, paleta %s, suelo %s" % [nc, int_d.get("paleta", "?"),
		sc.size.x, sc.size.z, nt, (int_d.get("piezas", []) as Array).size(), int_d.get("paleta", "?"), int_d.get("suelo", "?")])
	_red.cantina.connect(func(d): _cantina_res = d)
	_red.chatarrero.connect(func(d): _chatarrero_res = d)
	await physics_frame
	var espacio := cam.get_world_3d().direct_space_state
	var choca := func(loc: Node3D, a: Vector3, b: Vector3) -> bool:
		var q := PhysicsRayQueryParameters3D.create(loc.to_global(a), loc.to_global(b))
		return not espacio.intersect_ray(q).is_empty()
	var dentro_c := Vector3(pc.x, 0.1, sc.position.z + 1.6)
	var dentro_t := Vector3(pt.x, 0.1, st.position.z + 1.2)
	_comprueba("por la puerta de la cantina se pasa", not choca.call(cantina, pc + Vector3(0, 1.1, -2.5), dentro_c + Vector3(0, 1.1, 0)))
	_comprueba("...y por sus muros no", choca.call(cantina, Vector3(sc.position.x + 0.6, 1.2, pc.z - 2.5), Vector3(sc.position.x + 0.6, 1.2, sc.position.z + 1.0)))
	_comprueba("por la puerta de la tienda se pasa", not choca.call(tienda, pt + Vector3(0, 1.1, -2.5), dentro_t + Vector3(0, 1.1, 0)))
	_comprueba("el suelo de la sala aguanta", choca.call(cantina, Vector3(sc.get_center().x, 1.0, sc.get_center().z), Vector3(sc.get_center().x, -0.6, sc.get_center().z)))

	# Un piloto de mentira: baja a pie fuera de la cantina, entra y sale.
	var falso := Node3D.new()
	falso.name = "PilotoBanco"
	_main.add_child(falso)
	var pon := func(loc: Node3D, l: Vector3) -> void:
		falso.global_position = loc.to_global(l)
		_red.send_json({"type": "c_foot_pose", "x": falso.global_position.x, "y": falso.global_position.y, "z": falso.global_position.z,
			"headingX": 0, "headingY": 0, "headingZ": 1, "upX": up.x, "upY": up.y, "upZ": up.z})
	var fuera := cantina.to_global(pc + Vector3(0, 0, -4))
	_red.send_json({"type": "c_disembark", "x": fuera.x, "y": fuera.y, "z": fuera.z, "headingX": 0, "headingY": 0, "headingZ": 1,
		"upX": up.x, "upY": up.y, "upZ": up.z, "escala": 1.0})
	await create_timer(0.5).timeout
	cantina.piloto_banco = falso
	pon.call(cantina, pc + Vector3(0, 0, -4))
	await create_timer(0.5).timeout
	_comprueba("fuera de la cantina no se esta dentro", not cantina.get("_dentro"))
	pon.call(cantina, pc)
	await create_timer(0.3).timeout
	pon.call(cantina, dentro_c)
	var ok := await _espera(func(): return str(_cantina_res.get("accion", "")) == "entra", 5.0)
	_comprueba("al cruzar la puerta se entra en la cantina", ok and cantina.get("_dentro") and bool(_cantina_res.get("ok", false)),
		"%s %s" % [_cantina_res.get("ciudadId", ""), _cantina_res.get("motivo", "")])
	var tragas: Array = cantina.get("tragaperras")
	_comprueba("tragaperras (2-5) y la tele", tragas.size() >= 2 and tragas.size() <= 5 and cantina.get("_tele") != null, "%d maquinas" % tragas.size())
	if not tragas.is_empty():
		var t0: Node3D = tragas[0]
		var delante: Vector3 = t0.position + t0.transform.basis * Vector3(0, 0, 1.0)
		_comprueba("[E] delante de una tragaperras abre su panel", cantina.interactua(delante) and cantina.traga_panel.abierto)
		cantina.traga_panel.cierra()
	var barra: Array = (cantina.get("_anclas") as Dictionary).get("barra", [])
	_comprueba("[E] en la barra pide algo", not barra.is_empty() and cantina.interactua(Vector3(float(barra[0][0]), 0.1, float(barra[0][2]))))
	await _espera(func(): return (cantina.get("_gente") as Array).size() >= 2, 8.0)
	# Fotos dentro
	cam.fov = 75.0
	var t_fps := 0.0
	var n_fotos := 0
	var c := sc.get_center()
	cam.look_at_from_position(cantina.to_global(Vector3(pc.x, 1.65, sc.position.z + 0.5)), cantina.to_global(Vector3(c.x, 1.3, sc.end.z)), up)
	t_fps += await _foto(cam, "pueblo_cantina_dentro.png", 150)
	cam.look_at_from_position(cantina.to_global(Vector3(sc.end.x - 0.6, 1.8, sc.end.z - 0.6)), cantina.to_global(Vector3(sc.position.x + 1.5, 1.0, sc.position.z + 1.0)), up)
	t_fps += await _foto(cam, "pueblo_cantina_fondo.png")
	cam.look_at_from_position(cantina.to_global(Vector3(sc.position.x + 0.6, 1.8, sc.end.z - 0.6)), cantina.to_global(Vector3(sc.end.x - 1.5, 1.0, sc.position.z + 1.0)), up)
	t_fps += await _foto(cam, "pueblo_cantina_barra.png")
	if not tragas.is_empty():
		var t1: Node3D = tragas[0]
		cam.look_at_from_position(cantina.to_global(t1.position + t1.transform.basis * Vector3(0.6, 1.6, 2.2)), cantina.to_global(t1.position + Vector3(0, 1.3, 0)), up)
		t_fps += await _foto(cam, "pueblo_cantina_tragaperras.png")
	var tele: Array = (cantina.get("_anclas") as Dictionary).get("tele", [])
	if not tele.is_empty():
		var a: Array = tele[0]
		var b := Basis(Vector3.UP, -float(a[5]) * PI * 0.5 if a.size() > 5 else 0.0)
		var tp := Vector3(float(a[0]), float(a[1]), float(a[2]))
		cam.look_at_from_position(cantina.to_global(tp + b * Vector3(0.8, -0.6, -4.5)), cantina.to_global(tp), up)
		t_fps += await _foto(cam, "pueblo_cantina_tele.png")
	cam.look_at_from_position(cantina.to_global(pc + Vector3(1.5, 1.6, -9.0)), cantina.to_global(pc + Vector3(0, 1.4, 2.0)), up)
	t_fps += await _foto(cam, "pueblo_cantina_puerta.png")
	n_fotos = 6
	_cantina_res = {}
	pon.call(cantina, pc + Vector3(0, 0, -4))
	ok = await _espera(func(): return not cantina.get("_dentro"), 3.0)
	_comprueba("al salir por la puerta se sale de la cantina", ok)
	cantina.piloto_banco = null
	await _camina_dentro(cantina, pc, sc, "cantina")

	# La tienda: dentro, el chatarrero atiende.
	tienda.piloto_banco = falso
	pon.call(tienda, pt + Vector3(0, 0, -2))
	await create_timer(0.4).timeout
	pon.call(tienda, dentro_t)
	await create_timer(0.6).timeout
	_comprueba("dentro de la tienda", tienda.en_sala(dentro_t + Vector3(0, 0.3, 0)))
	var ch: Vector3 = tienda.sitio_chatarrero()
	var cliente := ch + Vector3(0, 0.05, -1.8)
	pon.call(tienda, cliente)
	await create_timer(0.6).timeout
	_chatarrero_res = {}
	_comprueba("[E] junto al chatarrero abre su tienda", tienda.interactua(cliente))
	ok = await _espera(func(): return not _chatarrero_res.is_empty(), 4.0)
	_comprueba("el chatarrero atiende (el servidor lo da por dentro)", ok and bool(_chatarrero_res.get("aqui", false)),
		"%d ofertas, te compra %d cosas" % [(_chatarrero_res.get("ofertas", []) as Array).size(), (_chatarrero_res.get("compra", []) as Array).size()])
	await _espera(func(): return (tienda.get("_gente") as Array).size() >= 1, 8.0)
	var ct := st.get_center()
	cam.look_at_from_position(tienda.to_global(Vector3(pt.x, 1.65, st.position.z + 0.4)), tienda.to_global(Vector3(ct.x, 1.2, st.end.z)), up)
	t_fps += await _foto(cam, "pueblo_tienda_panel.png")
	tienda._tienda.cierra()
	t_fps += await _foto(cam, "pueblo_tienda_dentro.png")
	cam.look_at_from_position(tienda.to_global(Vector3(st.end.x - 0.5, 1.8, st.end.z - 0.5)), tienda.to_global(Vector3(st.position.x + 1.0, 1.0, st.position.z + 0.5)), up)
	t_fps += await _foto(cam, "pueblo_tienda_fondo.png")
	cam.look_at_from_position(tienda.to_global(pt + Vector3(-1.0, 1.6, -8.0)), tienda.to_global(Vector3(ct.x, 1.4, st.position.z)), up)
	t_fps += await _foto(cam, "pueblo_tienda_calle.png")
	n_fotos += 4
	tienda.piloto_banco = null
	await _camina_dentro(tienda, pt, st, "tienda")
	print("  medida: %.0f fps de media dentro" % (t_fps / float(n_fotos)))
