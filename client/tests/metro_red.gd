extends SceneTree

# EL TREN COMPARTIDO: dos clientes ven el mismo tren, y uno que llega tarde se entera. Con el tren en
# marcha, llamarlo lo deja apuntado (sale en cuanto llega); y quien baja en el ascensor con el tren en
# otra estacion lo ve donde esta de verdad y lo llama solo (11/10/2026: antes se le plantaba el tren en
# el Hangar solo en su pantalla y el subte no le llevaba a ningun sitio).
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/metro_red.gd
#
# Sustituye NetworkManager por una copia que hace de servidor (las mismas reglas que server/metro.js) y
# monta el subte de DOS ciudades-cliente en el mismo mundo: el de un pasajero y el de un observador.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")


class ModoFalso extends Node:
	var piloto = null

	func a_pie() -> bool:
		return piloto != null


# Un "servidor" en el mismo proceso: guarda el tren de la ciudad y avisa a todos los que escuchan.
class RedFalsa extends Node:
	signal metro_tren(info: Dictionary)
	signal metro_estado(info: Dictionary)
	signal metro_result(info: Dictionary)
	var reloj_servidor_ms := 0.0
	# Lo que el piloto a pie y su vista le piden a la red de verdad, para que no se quejen.
	var is_connected_to_host := false
	var look := ""
	var atuendo := ""
	var local_player_id := ""
	signal atuendo_cambiado(a: String)
	signal look_cambiado(l: String)

	# La ultima pose que manda el piloto: con `tren` si va en el subte (PilotoAPie._pose_en_tren).
	var ultima_tren := {}
	var poses_tren := 0

	func send_foot_pose(_p, _m, _a, _n = 0, _c = 0.0, _b = 0.0, _l = false, _i = false, t := {}) -> void:
		ultima_tren = t
		if not t.is_empty():
			poses_tren += 1

	func send_json(_m) -> void:
		pass

	var tren := {"est": "hangar", "viaje": null, "sig": null}
	var peticiones := 0
	const X := {"hangar": 10.0, "comercial": -257.2, "muelles": 277.2}
	const PARADA_MS := 6000.0

	func en_linea() -> bool:
		return true

	func _ahora() -> float:
		return Time.get_unix_time_from_system() * 1000.0

	func _fin(v) -> float:
		return float(v["t0"]) + float(v["dur"]) * 1000.0

	func _avanza() -> void:
		while tren["viaje"] != null and _ahora() >= _fin(tren["viaje"]):
			tren["est"] = tren["viaje"]["a"]
			tren["viaje"] = tren["sig"]
			tren["sig"] = null

	func send_metro_estado() -> void:
		_avanza()
		metro_estado.emit({"ciudadId": "c1", "ahora": _ahora(), "est": tren["est"], "viaje": tren["viaje"],
			"sig": tren["sig"]})

	func send_metro_tren(a: String) -> void:
		peticiones += 1
		_avanza()
		var v = tren["viaje"]
		if v != null:
			if v["a"] == a and tren["sig"] == null:
				metro_result.emit({"ok": false, "motivo": "ya_viene", "ciudadId": "c1"})
				return
			if tren["sig"] != null:
				metro_result.emit({"ok": false, "motivo": "ya_viene" if tren["sig"]["a"] == a else "tren_en_marcha", "ciudadId": "c1"})
				return
			var dur_s := clampf(absf(X[a] - X[v["a"]]) / 12.0, 4.0, 90.0)
			var sig := {"de": v["a"], "a": a, "t0": _fin(v) + PARADA_MS, "dur": dur_s}
			tren["sig"] = sig
			await get_tree().create_timer(0.15).timeout
			metro_result.emit({"ok": true, "motivo": "", "ciudadId": "c1", "encolado": true})
			var ds := sig.duplicate()
			ds["ciudadId"] = "c1"
			ds["ahora"] = _ahora()
			ds["encolado"] = true
			metro_tren.emit(ds)
			return
		if str(tren["est"]) == a:
			metro_result.emit({"ok": false, "motivo": "ya_esta", "ciudadId": "c1"})
			return
		var dur := clampf(absf(X[a] - X[tren["est"]]) / 12.0, 4.0, 90.0)
		var nuevo := {"de": tren["est"], "a": a, "t0": _ahora() + 1400.0, "dur": dur}
		tren["viaje"] = nuevo
		# Llega con un poco de retraso, como por la red.
		await get_tree().create_timer(0.15).timeout
		metro_result.emit({"ok": true, "motivo": "", "ciudadId": "c1"})
		var d := nuevo.duplicate()
		d["ciudadId"] = "c1"
		d["ahora"] = _ahora()
		metro_tren.emit(d)


var fallos := 0
var _piloto: CharacterBody3D
var _modo: ModoFalso
var _red: RedFalsa


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


func _initialize() -> void:
	Engine.time_scale = 4.0
	_ejecuta.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _ciudad(mundo: Node3D, dir: Vector3, id: String) -> Node3D:
	var eje := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var der := eje.cross(dir).normalized()
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(der, dir, dir.cross(der)), dir * 7100.0)
	mundo.add_child(holder)
	var hg: Node3D = Hangar.new()
	hg.set_meta("ciudad_id", id)
	holder.add_child(hg)
	return hg


func _ejecuta() -> void:
	# La red de verdad se aparta y se pone la falsa en su sitio.
	var real := get_root().get_node_or_null("NetworkManager")
	if real != null:
		real.name = "NetworkManager_real"
	_red = RedFalsa.new()
	_red.name = "NetworkManager"
	get_root().add_child(_red)

	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var main := Node.new()
	main.name = "Main"
	get_root().add_child(main)
	_modo = ModoFalso.new()
	_modo.name = "ModoAPie"
	main.add_child(_modo)
	var dir_a := Vector3(0.31, 0.88, 0.36).normalized()
	var hg_a := _ciudad(mundo, dir_a, "c1")
	var hg_b := _ciudad(mundo, Vector3(-0.5, 0.7, 0.2).normalized(), "c1")     # otro cliente, misma ciudad
	await _frames(2)
	hg_a.monta()
	hg_b.monta()
	await _frames(4)

	var Piloto = load("res://scripts/PilotoAPie.gd")
	_piloto = Piloto.new()
	mundo.add_child(_piloto)
	_modo.piloto = _piloto
	# El pasajero: dentro del tren de la estacion Hangar, en la ciudad A.
	var ma: Node3D = Metro.new()
	hg_a.add_child(ma)
	ma.monta()
	var mb: Node3D = Metro.new()
	hg_b.add_child(mb)
	mb.monta()
	await _frames(6)
	var dentro := Vector3(10.0, Metro.Y_ANDEN + 0.9, 0.0)
	_piloto.aparece(hg_a.to_global(dentro), dir_a, hg_a.to_global(Vector3(0, dentro.y, 6)) - hg_a.to_global(dentro))
	# En el mismo fotograma: el piloto es uno para las dos "ciudades" de este banco, y la red de seguridad
	# del subte de la otra (CiudadMetro._red_de_seguridad) lo manda a su anden en cuanto corre.
	comprueba("el pasajero esta dentro del tren", ma.zona(ma.to_local(_piloto.global_position)) == "tren", "%s en %s, tren en x=%.1f" % [ma.zona(ma.to_local(_piloto.global_position)), ma.to_local(_piloto.global_position), ma._tren.position.x])
	await _frames(30)
	comprueba("los dos subtes saben de que ciudad son", ma._ciudad_id == "c1" and mb._ciudad_id == "c1")
	comprueba("los dos trenes empiezan en el Hangar", absf(ma._tren.position.x - 10.0) < 0.01 and absf(mb._tren.position.x - 10.0) < 0.01)

	print("--- El pasajero manda el tren ---")
	ma._elige("comercial")
	comprueba("no sale hasta que el servidor lo confirma", ma._viaje.is_empty())
	await _frames(40)
	comprueba("el servidor lo confirma y avisa a AMBOS", not ma._viaje.is_empty() and not mb._viaje.is_empty())
	comprueba("el pasajero va anclado al tren; el observador no tiene a nadie", ma._estado == "viaje" and _piloto.ancla != null and mb._estado == "libre")
	comprueba("el tren arranca en el mismo instante para los dos", absf(float(ma._viaje["t0"]) - float(mb._viaje["t0"])) < 1.0)

	print("--- Lo que ven los demas del pasajero (12/10/2026: iba a tirones) ---")
	# Su pose viaja en el marco del TREN: el observador la pone en el suyo, y cae dentro de su vagon y quieta
	# respecto a el aunque el tren corra. Con la del mundo iba detras del vagon, a saltos.
	# En este banco el piloto es uno para las dos ciudades y el subte del observador lo lleva a SU anden: su
	# sitio anclado se tomo ya movido. Se le pone donde estaria de verdad, en medio del vagon.
	_piloto.ancla_local = Vector3(0.0, 0.9, 0.0)
	var t_v := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t_v) / 1000.0 < 20.0 and (_red.poses_tren < 3 or absf(ma._tren.position.x - 10.0) < 20.0):
		await process_frame
	var tr: Dictionary = _red.ultima_tren
	comprueba("anclado al tren, el piloto manda su pose en el marco del tren", not tr.is_empty() and str(tr.get("ciudad", "")) == "c1",
		"%d poses, %s" % [_red.poses_tren, str(tr)])
	if not tr.is_empty():
		comprueba("el observador encuentra el marco del tren de esa ciudad", Metro.marco_tren_de(self, "c1") != null)
		var en_b: Vector3 = mb._marco_tren.to_global(tr["pos"])
		comprueba("puesta en el tren del observador, cae DENTRO de su vagon", mb.zona(mb.to_local(en_b)) == "tren",
			mb.zona(mb.to_local(en_b)))
		var rel0: Vector3 = mb._tren.to_local(en_b)
		var max_desvio := 0.0
		var x_ini: float = mb._tren.position.x
		for i in range(40):
			await process_frame
			var trn: Dictionary = _red.ultima_tren
			if trn.is_empty():
				break
			max_desvio = maxf(max_desvio, mb._tren.to_local(mb._marco_tren.to_global(trn["pos"])).distance_to(rel0))
		comprueba("y va quieto respecto al vagon mientras el tren corre", max_desvio < 0.05 and absf(mb._tren.position.x - x_ini) > 1.0,
			"desvio %.3f m de modelo, el tren recorrio %.1f" % [max_desvio, absf(mb._tren.position.x - x_ini)])

	# A medio camino, los dos trenes estan en el mismo sitio.
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < 60.0 and absf(ma._tren.position.x - (-120.0)) > 12.0 and not ma._viaje.is_empty():
		await process_frame
	await _frames(2)
	comprueba("a medio camino, los dos trenes coinciden", absf(ma._tren.position.x - mb._tren.position.x) < 0.5, "%.1f y %.1f" % [ma._tren.position.x, mb._tren.position.x])
	comprueba("y de verdad se han movido", ma._tren.position.x < -20.0, "x=%.1f" % ma._tren.position.x)

	print("--- Con el tren en marcha, llamarlo lo deja apuntado ---")
	mb._llama_tren("muelles")
	await _frames(40)
	comprueba("no lo desvia", mb._viaje["a"] == "comercial" and ma._viaje["a"] == "comercial")
	comprueba("queda apuntado en los dos clientes", mb._viaje_sig.get("a", "") == "muelles" and ma._viaje_sig.get("a", "") == "muelles")
	comprueba("y quien lo llamo se entera", "vendrá" in mb._msg, mb._msg)
	comprueba("en el anden lo dice: viene hacia aqui", mb._viene_a("muelles") and not mb._se_puede_llamar("muelles"))

	print("--- Llega tarde ---")
	var mc: Node3D = Metro.new()
	hg_b.add_child(mc)
	mc.monta()
	await _frames(20)
	comprueba("otro cliente que se monta a mitad de viaje se entera del tren", not mc._viaje.is_empty() and mc._viaje["a"] == "comercial")
	await process_frame
	comprueba("y lo ve donde esta", absf(mc._tren.position.x - ma._tren.position.x) < 0.5, "%.1f y %.1f" % [mc._tren.position.x, ma._tren.position.x])

	print("--- Llegada ---")
	var t1 := Time.get_ticks_msec()
	while ma._estado == "viaje" and float(Time.get_ticks_msec() - t1) / 1000.0 < 60.0:
		await process_frame
	await _frames(4)
	var xb: float = Metro.ESTACIONES["comercial"]["x"]
	comprueba("llega a la zona comercial en los dos clientes", absf(ma._tren.position.x - xb) < 0.1 and absf(mb._tren.position.x - xb) < 0.1 and absf(mc._tren.position.x - xb) < 0.1)
	comprueba("y deja al pasajero en el anden", ma._estado == "anden" and _piloto.ancla == null)
	comprueba("el servidor recibio una sola orden de viaje del pasajero (mas la del observador)", _red.peticiones == 2, str(_red.peticiones))
	comprueba("lo apuntado ya es su siguiente viaje", ma._viaje.get("a", "") == "muelles" and ma._viaje_sig.is_empty())
	comprueba("parado con las puertas abiertas antes de salir", ma._tren_obj > 0.5)

	print("--- Lo apuntado sale solo ---")
	var t2 := Time.get_ticks_msec()
	while not ma._viaje.is_empty() and float(Time.get_ticks_msec() - t2) / 1000.0 < 60.0:
		await process_frame
	await _frames(4)
	var xm: float = Metro.ESTACIONES["muelles"]["x"]
	comprueba("el tren llega a los muelles en los dos clientes", absf(ma._tren.position.x - xm) < 0.1 and absf(mb._tren.position.x - xm) < 0.1,
		"%.1f y %.1f" % [ma._tren.position.x, mb._tren.position.x])
	comprueba("sin llevarse al que se quedo en el anden", ma._estado == "anden" and _piloto.ancla == null)

	print("--- Otro jugador baja en el ascensor con el tren en los muelles ---")
	var pide_antes := _red.peticiones
	mb._llega_abajo()
	await _frames(10)
	comprueba("no se lo inventa en el Hangar: lo ve en los muelles (o ya viniendo)",
		mb._tren_est == "muelles", mb._tren_est)
	comprueba("y lo llama solo", _red.peticiones == pide_antes + 1 and mb._viene_a("hangar"), str(_red.peticiones))
	var t3 := Time.get_ticks_msec()
	while not mb._viaje.is_empty() and float(Time.get_ticks_msec() - t3) / 1000.0 < 60.0:
		await process_frame
	await _frames(4)
	comprueba("el tren llega a su anden, en todos los clientes", mb._tren_est == "hangar" and ma._tren_est == "hangar"
		and absf(mb._tren.position.x - 10.0) < 0.1)
	await _frames(30)
	comprueba("y ahora si puede elegir destino desde dentro", mb._viaje.is_empty() and mb._tren_puertas > 0.5,
		"viaje=%s puertas=%.2f obj=%.2f" % [mb._viaje, mb._tren_puertas, mb._tren_obj])

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
