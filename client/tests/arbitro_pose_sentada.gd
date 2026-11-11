extends SceneTree

# ARBITRO DE LA POSE SENTADA (ViajeroSentado.gd, fase 2 de los viajeros)
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64_console.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/arbitro_pose_sentada.gd
#
# Sienta viajeros de los dos cuerpos y varias ropas en cada plaza de los
# tres asientos de pasaje y trata de pillarlos mal sentados, en todos los
# modos de las manos y con G fuertes:
#   - la cadera en su plaza y los muslos sobre el cojin (ni hundidos ni
#     flotando);
#   - los tobillos a ras de suelo y las puntas de los pies sin atravesarlo;
#   - las manos donde tocan (reposabrazos, regazo, cara, aplauso);
#   - la columna por delante del respaldo, tambien al frenar y al virar;
#   - la inercia sin pasarse del tope y volviendo a su sitio.
# Con VENTANA y FOTOS=<dir>, una foto de cada asiento.

const VIAJERO := preload("res://scripts/ViajeroSentado.gd")

# Medidas de los asientos (tools/blender_decoracion_pasaje.py), en ejes de
# Godot y de la pieza: lo alto del cojin y el respaldo (su cara delantera
# a la altura y0 esta en z0 y se echa atras `caida` hasta y1).
const ASIENTOS := {
	"ps_banco_pasaje": {"cojin": 0.43, "y0": 0.47, "z0": 0.09, "y1": 1.0, "caida": 0.115},
	"ps_butaca": {"cojin": 0.43, "y0": 0.47, "z0": 0.09, "y1": 1.0, "caida": 0.145},
	"ps_butaca_acolchada": {"cojin": 0.44, "y0": 0.47, "z0": 0.09, "y1": 1.06, "caida": 0.15},
}
const TIPOS := ["apurado", "miedoso", "turista", "tolerante"]

var fallos := 0
var _peores := {}


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_arranca.call_deferred()


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


func _catalogo() -> Dictionary:
	var f := FileAccess.open("res://../server/catalogo_decoracion.json", FileAccess.READ)
	if f == null:
		f = FileAccess.open(ProjectSettings.globalize_path("res://").path_join("../server/catalogo_decoracion.json"), FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	var out := {}
	for o in d["objetos"]:
		if str(o["id"]).begins_with("ps_"):
			out[o["id"]] = o
	return out


# Donde quedo el hueso tras el modificador, en el marco de la pieza.
func _hueso(v: Node3D, n: String) -> Vector3:
	if not v.medido.has(n):
		return Vector3.INF
	return v.position + (v.medido[n] as Vector3)


func _arranca() -> void:
	var cat := _catalogo()
	comprueba("los tres asientos en el catálogo", cat.size() == 3)
	var escena := Node3D.new()
	get_root().add_child(escena)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-50, 30, 0)
	escena.add_child(luz)
	var x := 0.0
	var todos: Array = []   # [viajero, id, plaza, n]
	var semilla := 0
	for id in ["ps_banco_pasaje", "ps_butaca", "ps_butaca_acolchada"]:
		var e: Dictionary = cat[id]
		var pieza := Node3D.new()
		pieza.position = Vector3(x, 0, 0)
		escena.add_child(pieza)
		var ruta := str(e["modelo"])
		if ResourceLoader.exists(ruta):
			pieza.add_child((load(ruta) as PackedScene).instantiate())
		for n in (e["plazas"] as Array).size():
			var p: Array = e["plazas"][n]
			var plaza := Vector3(float(p[0]), float(p[1]), float(p[2]))
			# Dos viajeros por plaza (uno de cada cuerpo, mas o menos): se
			# turnan en la misma silla, uno escondido.
			for k in 4:
				semilla += 1
				var v = VIAJERO.new()
				pieza.add_child(v)
				v.monta("C%d:%d" % [semilla, k], TIPOS[(semilla + k) % 4], "V%d" % semilla)
				v.medir = true
				v.position = plaza
				v.alto = plaza.y
				var manos: Array = e.get("manos", [])
				if n < manos.size():
					var mi: Array = manos[n][0]
					var md: Array = manos[n][1]
					v.mano_izq = Vector3(float(mi[0]), float(mi[1]), float(mi[2])) - plaza
					v.mano_der = Vector3(float(md[0]), float(md[1]), float(md[2])) - plaza
				v.visible = k == 0
				todos.append([v, id, plaza, n])
		x += 1.6
	await _dura(1.5)
	var cuerpos := {}
	for t in todos:
		cuerpos[t[0].avatar.cuerpo] = true
	comprueba("hay viajeros de los dos cuerpos", cuerpos.size() == 2, str(cuerpos.keys()))

	print("--- Sentados, quietos ---")
	await _ronda(todos, "quietos", func(v): v.confort = 100.0; v.g = Vector3.ZERO)
	print("--- Agarrados (confort 55) ---")
	await _ronda(todos, "agarrados", func(v): v.confort = 55.0; v.g = Vector3.ZERO)
	print("--- Mal (confort 20: cara o agarre) ---")
	await _ronda(todos, "mal", func(v): v.confort = 20.0; v.g = Vector3.ZERO)
	print("--- Aplauso ---")
	await _ronda(todos, "aplauso", func(v): v.confort = 95.0; v.g = Vector3.ZERO; v.aplaude())
	print("--- Frenazo de 1,5 g ---")
	await _ronda(todos, "frenazo", func(v): v.confort = 80.0; v.g = Vector3(0, 0, 1.5))
	print("--- Viraje de 1,2 g a cada lado ---")
	await _ronda(todos, "vira_der", func(v): v.confort = 80.0; v.g = Vector3(1.2, 0, 0))
	await _ronda(todos, "vira_izq", func(v): v.confort = 80.0; v.g = Vector3(-1.2, 0, 0))
	print("--- Acelerón (los pega al respaldo) ---")
	await _ronda(todos, "acelera", func(v): v.confort = 80.0; v.g = Vector3(0, 0, -1.5))

	print("--- La inercia vuelve ---")
	for t in todos:
		t[0].g = Vector3.ZERO
		t[0].sacude(1.0)
	await _dura(0.25)
	var maxi := 0.0
	for t in todos:
		maxi = maxf(maxi, rad_to_deg(t[0].inclina.length()))
	comprueba("un golpe los sacude", maxi > 4.0, "%.1f°" % maxi)
	await _dura(2.5)
	maxi = 0.0
	for t in todos:
		maxi = maxf(maxi, rad_to_deg(t[0].inclina.length()))
	comprueba("y vuelven a su sitio", maxi < 1.0, "%.2f°" % maxi)

	print("--- Peores casos ---")
	for k in _peores:
		print("  %s: %s" % [k, _peores[k]])
	var dir := OS.get_environment("FOTOS")
	if dir != "" and DisplayServer.get_name() != "headless":
		for t in todos:
			t[0].confort = 60.0
			t[0].g = Vector3.ZERO
		var cam := Camera3D.new()
		escena.add_child(cam)
		cam.position = Vector3(1.6, 1.25, -2.6)
		cam.look_at(Vector3(1.6, 0.6, 0), Vector3.UP)
		cam.current = true
		await _dura(1.0)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(dir.path_join("pose_sentada_frente.png"))
		cam.position = Vector3(4.6, 1.1, -0.6)
		cam.look_at(Vector3(3.2, 0.6, 0), Vector3.UP)
		await _dura(0.5)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(dir.path_join("pose_sentada_lado.png"))
		print("  (fotos en %s)" % dir)
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)


func _peor(clave: String, valor: float, texto: String, mayor := true) -> void:
	if not _peores.has(clave) or (valor > float(_peores[clave][0]) if mayor else valor < float(_peores[clave][0])):
		_peores[clave] = [valor, texto]


# Pone a todos en una situacion, deja que se asiente y mide. Los ocultos
# tambien cuentan (el modificador corre igual), uno a uno visibles.
func _ronda(todos: Array, que: String, pon: Callable) -> void:
	for t in todos:
		t[0].visible = true
		pon.call(t[0])
	await _dura(1.6 if que != "aplauso" else 0.9)
	var mal := {}
	for t in todos:
		var v = t[0]
		var a: Dictionary = ASIENTOS[t[1]]
		var plaza: Vector3 = t[2]
		var quien := "%s %s/%s %s plaza %d" % [que, v.avatar.cuerpo, v.tipo, t[1], t[3]]
		var cad := _hueso(v, "Hips")
		var d_cad := cad.distance_to(plaza)
		_peor("cadera fuera de su plaza (m)", d_cad, quien)
		if d_cad > 0.05:
			mal["la cadera en su plaza"] = quien + " %.3f m" % d_cad
		for lado in ["Left", "Right"]:
			# El muslo: del hueso de la cadera de la pierna a la rodilla, su
			# mitad sobre el cojin (el hueso va por dentro: 4-20 cm por encima).
			var muslo := (_hueso(v, lado + "UpperLeg") + _hueso(v, lado + "LowerLeg")) * 0.5
			var sobre := muslo.y - float(a["cojin"])
			_peor("muslo sobre el cojín, mínimo (m)", sobre, quien, false)
			if sobre < 0.035 or sobre > 0.22:
				mal["los muslos sobre el cojín"] = quien + " %.3f m" % sobre
			var tob := _hueso(v, lado + "Foot")
			_peor("tobillo, altura (m)", absf(tob.y - 0.08), quien)
			if tob.y < 0.03 or tob.y > 0.16:
				mal["los tobillos a ras de suelo"] = quien + " y %.3f" % tob.y
			var punta := _hueso(v, lado + "Toes")
			if punta != Vector3.INF:
				_peor("punta del pie, altura mínima (m)", punta.y, quien, false)
				if punta.y < -0.01:
					mal["las puntas sin atravesar el suelo"] = quien + " y %.3f" % punta.y
			var mano := _hueso(v, lado + "Hand")
			var quiere: Vector3 = v.muneca[1.0 if lado == "Right" else -1.0]
			if quiere != Vector3.INF:
				var d_mano := mano.distance_to(plaza + quiere)
				_peor("muñeca lejos de su sitio (m)", d_mano, quien)
				if d_mano > 0.06:
					mal["las manos donde tocan"] = quien + " %s %.3f m" % [lado, d_mano]
		# La columna por delante del respaldo (con 6 cm de espalda).
		for n in ["Spine", "Chest", "UpperChest"]:
			var b := _hueso(v, n)
			if b == Vector3.INF:
				continue
			var y := clampf(b.y, float(a["y0"]), float(a["y1"]))
			var cara := float(a["z0"]) + float(a["caida"]) * (y - float(a["y0"])) / (float(a["y1"]) - float(a["y0"]))
			var hueco := cara - b.z
			_peor("columna delante del respaldo, mínimo (m)", hueco, quien, false)
			if hueco < 0.06:
				mal["la columna por delante del respaldo"] = quien + " %s %.3f m" % [n, hueco]
		var lean := rad_to_deg(v.inclina.length())
		_peor("inclinación (°)", lean, quien)
		if lean > v.LADEA_MAX + 3.0:
			mal["la inercia sin pasarse"] = quien + " %.1f°" % lean
		var cabeza := _hueso(v, "Head")
		if cabeza.y < plaza.y + 0.35:
			mal["la cabeza arriba"] = quien + " y %.2f" % cabeza.y
	for k in ["la cadera en su plaza", "los muslos sobre el cojín", "los tobillos a ras de suelo",
			"las puntas sin atravesar el suelo", "las manos donde tocan", "la columna por delante del respaldo",
			"la inercia sin pasarse", "la cabeza arriba"]:
		comprueba("%s: %s" % [que, k], not mal.has(k), str(mal.get(k, "")))
