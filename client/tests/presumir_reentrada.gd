extends SceneTree

# LA REENTRADA VISTA DESDE LA CABINA (fotos para ensenar, no comprueba nada)
#
#     EN_MANDOS=1 CIUDAD=1 ALTO=9000 SCRIPT=presumir_reentrada VENTANA=1 FOTOS=<dir> \
#         node server/tests/carga_cliente_real.js
#     (o DESIERTO=1 ALTO=9000 para hacerlas de dia)
#
# La nave aparece a ALTO metros; el banco fija el roce de reentrada
# (ShipController.calor_banco, que pisa el que sale de bajar deprisa por la
# capa alta del aire) y lo mantiene, y saca fotos desde la cabina y desde
# fuera, sin HUD (tests/_presumir.gd). CALOR=0.6 lo fija a otro valor. Las
# dos ultimas fotos son la cabina enfriandose y ya fria.

const PRESUMIR := preload("res://tests/_presumir.gd")

var _red: Node
var _main: Node
var _nave: Node3D
var _fotos := ""


# Pone la nave picando hacia el planeta, despues de que ShipController la
# oriente (prioridad alta: va la ultima). Solo para la foto.
class Picado extends Node:
	var nave: Node3D
	var planeta: Node3D
	var grados := 25.0
	func _process(_d: float) -> void:
		if nave == null or planeta == null or not is_instance_valid(nave):
			return
		var r := (nave.global_position - planeta.global_position).normalized()
		var f: Vector3 = nave.global_basis.z
		f = (f - r * f.dot(r))
		if f.length() < 0.1:
			f = r.cross(Vector3.RIGHT)
		f = f.normalized()
		var a := deg_to_rad(grados)
		var z := (f * cos(a) - r * sin(a)).normalized()
		var x := r.cross(z).normalized()
		var y := z.cross(x).normalized()
		nave.global_basis = Basis(x, y, z)


func _initialize() -> void:
	get_root().size = Vector2i(1920, 1080)
	_fotos = OS.get_environment("FOTOS")
	if _fotos == "":
		_fotos = ProjectSettings.globalize_path("user://shots")
	DirAccess.make_dir_recursive_absolute(_fotos)
	create_timer(200.0).timeout.connect(func():
		print("  MAL  el banco no termino en 200 s")
		quit(1))
	_arranca.call_deferred()


func _espera(cond: Callable, seg: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()


# Espera con el plasma encendido a tope.
func _con_plasma(seg: float) -> void:
	await _espera(func():
		var c := OS.get_environment("CALOR")
		_nave.set("calor_banco", float(c) if c != "" else 1.0)
		return false, seg)


func _foto(nombre: String) -> void:
	PRESUMIR.oculta_hud(self)
	await _con_plasma(0.3)
	await RenderingServer.frame_post_draw
	var ruta := _fotos.path_join(nombre + ".png")
	get_root().get_texture().get_image().save_png(ruta)
	print("  foto ", ruta)


func _tecla(k: Key) -> void:
	for pulsada in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = pulsada
		Input.parse_input_event(e)
		await process_frame


func _arranca() -> void:
	_red = get_root().get_node("NetworkManager")
	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(_main)
	await create_timer(0.5).timeout
	if not _red.is_connected_to_host:
		_red.socket.connect_to_url(_red.server_url)
	await _espera(func(): return _red.is_connected_to_host, 20.0)
	_red.send_json({"type": "c_auth", "name": "PilotoCarga", "password": "BancoIFCS123"})
	var hay := await _espera(func():
		var n = _main.active_ships.get(_red.local_player_id)
		return n != null and is_instance_valid(n), 30.0)
	if not hay:
		print("  MAL  la nave no aparece")
		quit(1)
		return
	_nave = _main.active_ships.get(_red.local_player_id)
	var planeta: Node3D = null
	for id in _main.active_ships:
		var p = _main.active_ships[id]
		if is_instance_valid(p) and p != _nave and str(p.get("entity_type")) == "planet" and (planeta == null or
				p.global_position.distance_to(_nave.global_position) < planeta.global_position.distance_to(_nave.global_position)):
			planeta = p
	if planeta != null and OS.get_environment("PICADO") != "0":
		var pic := Picado.new()
		pic.nave = _nave
		pic.planeta = planeta
		pic.grados = float(OS.get_environment("PICADO")) if OS.get_environment("PICADO") != "" else 25.0
		pic.process_priority = 100000
		get_root().add_child(pic)
	# Que cargue el terreno de debajo.
	await _espera(func(): return false, 6.0)
	var pref := OS.get_environment("PREFIJO")
	if pref == "":
		pref = "reentrada"

	# Desde fuera, primero.
	if bool(_nave.get("_en_cabina")):
		await _tecla(KEY_C)
		await _espera(func(): return not bool(_nave.get("_en_cabina")), 5.0)
	await _con_plasma(2.0)
	await _foto(pref + "_fuera_0")
	await _con_plasma(1.5)
	await _foto(pref + "_fuera_1")

	# Y desde la cabina.
	await _tecla(KEY_C)
	await _espera(func(): return bool(_nave.get("_en_cabina")), 5.0)
	await _con_plasma(2.5)
	for i in 3:
		await _foto(pref + "_cabina_%d" % i)
		await _con_plasma(0.9)
	# Ya sin plasma, el mismo sitio: primero con el casco aun caliente y
	# luego frio, para comparar.
	_nave.set("calor_banco", 0.0)
	await _espera(func(): return false, 2.5)
	PRESUMIR.oculta_hud(self)
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(_fotos.path_join(pref + "_cabina_enfriando.png"))
	await _espera(func(): return false, 25.0)
	PRESUMIR.oculta_hud(self)
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(_fotos.path_join(pref + "_cabina_sin.png"))
	print("FIN")
	quit(0)
