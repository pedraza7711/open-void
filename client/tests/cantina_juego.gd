extends SceneTree

# LA CANTINA DE VERDAD, con un piloto que camina, contra la fisica y la base ZURDA de una ciudad:
#
#     NAVES_SERVIDOR=ws://127.0.0.1:1 "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client --script tests/cantina_juego.gd
#
# Como metro_juego.gd, pero por la cantina: el piloto aparece en la galeria comercial, camina hasta el
# ascensor de la esquina del fondo, baja, sale a la sala (sin caerse al vacio ni que la red de seguridad
# lo mande al anden), va a una maquina de apuestas y abre su panel con E (y lo cierra), pide algo en la
# barra, vuelve al ascensor y sube otra vez a la galeria. Sin servidor: lo que se manda se ve en el aviso.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")


class MainFalso extends Node:
	var deco_tienda: PanelContainer = null


class ModoFalso extends Node:
	var piloto = null

	func a_pie() -> bool:
		return piloto != null


var fallos := 0
var _hg: Node3D
var _metro: Node3D
var _piloto: CharacterBody3D
var _modo: ModoFalso
var _arriba := Vector3.UP


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  %s  %s%s" % ["OK " if c else "MAL", n, ("   " + d) if d != "" else ""])


func _initialize() -> void:
	Engine.time_scale = 4.0
	create_timer(400.0).timeout.connect(func():
		print("  MAL  el banco no termino")
		quit(1))
	_ejecuta.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _p() -> Vector3:
	return _metro.to_local(_piloto.global_position)


func _camina_a(dest: Vector3, max_s: float = 25.0) -> bool:
	var t0 := Time.get_ticks_msec()
	var ok := false
	while float(Time.get_ticks_msec() - t0) / 1000.0 < max_s:
		var p := _p()
		var d := Vector2(dest.x - p.x, dest.z - p.z)
		if d.length() < 0.5:
			ok = true
			break
		var dw: Vector3 = _metro.to_global(dest) - _piloto.global_position
		var plano: Vector3 = dw - _arriba * dw.dot(_arriba)
		var der: Vector3 = _piloto._base_derecha()
		var ade: Vector3 = _arriba.cross(der)
		_piloto._yaw = atan2(plano.dot(der), plano.dot(ade))
		_piloto.usar_mando = true
		_piloto.mando = Vector2(0.0, 1.0)
		await process_frame
	_piloto.mando = Vector2.ZERO
	_piloto.usar_mando = false
	await _frames(6)
	return ok


func _espera_estado(est: String, max_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < max_s:
		if _metro._estado == est:
			return true
		await process_frame
	return _metro._estado == est


func _ejecuta() -> void:
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var dir := Vector3(0.31, 0.88, 0.36).normalized()
	var eje := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var der := eje.cross(dir).normalized()
	var fwd := dir.cross(der)
	var holder := Node3D.new()
	holder.transform = Transform3D(Basis(der, dir, fwd), dir * 7100.0)
	mundo.add_child(holder)
	_arriba = dir
	var main := MainFalso.new()
	main.name = "Main"
	get_root().add_child(main)
	var capa := CanvasLayer.new()
	main.add_child(capa)
	main.deco_tienda = load("res://scripts/DecoTienda.gd").new()
	capa.add_child(main.deco_tienda)
	main.add_child(load("res://scripts/MenuAtuendo.gd").new())
	_modo = ModoFalso.new()
	_modo.name = "ModoAPie"
	main.add_child(_modo)
	_hg = Hangar.new()
	holder.add_child(_hg)
	await _frames(2)
	_hg.monta()
	await _frames(4)
	var Piloto = load("res://scripts/PilotoAPie.gd")
	_piloto = Piloto.new()
	mundo.add_child(_piloto)
	_modo.piloto = _piloto
	var inicio: Vector3 = _hg.to_global(Vector3(9.0, 1.0, 6.7))
	_piloto.aparece(inicio, _arriba, _hg.to_global(Vector3(15.0, 1.0, 6.7)) - inicio)
	_piloto.camara.current = true
	_hg.actualiza(false, 0.05)
	_metro = _hg._metro
	await _frames(40)
	comprueba("el subte esta montado", _metro != null)

	print("--- A la galeria, junto al ascensor de la cantina ---")
	var ca: Vector3 = Metro.CANT_ALTO
	var cb: Vector3 = Metro.CANT_BAJO
	var g := _metro.to_global(Vector3(ca.x + 3.0, Metro.Y_ANDEN + 0.1, ca.z - 7.0))
	_piloto.aparece(g, _arriba, _metro.to_global(Vector3(ca.x, Metro.Y_ANDEN, ca.z)) - g)
	_metro._estado = "anden"
	await _frames(30)
	comprueba("de pie en la galeria", absf(_p().y - Metro.Y_ANDEN) < 0.5, "y=%.2f" % _p().y)
	var ok := await _camina_a(Vector3(ca.x, _p().y, ca.z - 3.6))
	comprueba("llega a la puerta del ascensor", ok and _metro.zona(_p()) == "puerta_cant_alto", _metro.zona(_p()))
	comprueba("  y el aviso lo anuncia", str(_metro._aviso.text).contains("Cantina"), _metro._aviso.text)
	await _frames(60)
	comprueba("la puerta se abre", float(_metro._asc["cant_alto"]["n"]) > 0.95)
	ok = await _camina_a(Vector3(ca.x, _p().y, ca.z - 1.2))
	comprueba("entra en la alcoba", ok and _metro.zona(_p()) == "alcoba_cant_alto", _metro.zona(_p()))
	comprueba("  'E — Bajar a la cantina'", str(_metro._aviso.text).contains("Bajar a la cantina"), _metro._aviso.text)
	_metro.interactua()
	comprueba("empieza a bajar", _metro._estado == "descenso" and _metro.has_meta("cantina"))
	ok = await _espera_estado("anden", 30.0)
	await _frames(30)
	var p := _p()
	comprueba("aparece en la alcoba de la cantina, de pie", ok and _metro.zona(p) == "alcoba_cant_bajo" and absf(p.y - Metro.Y_CANTINA) < 0.6,
		"%s y=%.2f" % [_metro.zona(p), p.y])

	print("--- La sala ---")
	ok = await _camina_a(Vector3(cb.x, _p().y, cb.z - 6.0))
	await _frames(20)
	p = _p()
	comprueba("sale a la sala", ok and _metro.zona(p) == "cantina", "%s %.1f,%.1f,%.1f" % [_metro.zona(p), p.x, p.y, p.z])
	var cant: Node3D = _metro._cantina
	comprueba("la cantina sabe que hay alguien dentro (y enciende la tele)", cant._dentro and cant._tele != null and cant._tele.activa)
	var gx: float = Metro.GX_GALERIA
	ok = await _camina_a(Vector3(gx + cant.X_MAQUINA + 1.3, _p().y, cant.MAQUINAS[2]), 30.0)
	p = _p()
	comprueba("llega a una maquina", ok and absf(p.y - Metro.Y_CANTINA) < 0.5, "%.1f,%.1f,%.1f  aviso: %s" % [p.x, p.y, p.z, _metro._aviso.text])
	comprueba("  'E — Máquina de apuestas'", str(_metro._aviso.text).contains("Máquina"), _metro._aviso.text)
	_metro.interactua()
	await _frames(4)
	comprueba("E abre el panel de apuestas", cant._abierto and cant._panel.visible)
	cant._cierra_panel()
	await _frames(4)
	comprueba("y se cierra", not cant._abierto)
	ok = await _camina_a(Vector3(gx + cant.X_BARRA - 1.5, _p().y, 22.5), 30.0)
	comprueba("llega a la barra", ok, _metro._aviso.text)
	_metro.interactua()
	await _frames(2)
	comprueba("  el camarero sirve algo", str(_metro._msg) != "" and _metro._msg_t > 0.0, str(_metro._msg))
	# La ruleta: se llega por el lado del jugador (-z) y E abre su panel.
	var rm: Node3D = cant.ruleta
	ok = await _camina_a(Vector3(gx + rm.position.x, _p().y, rm.position.z - rm.FONDO * 0.5 - 0.8), 30.0)
	comprueba("llega a la mesa de ruleta", ok and cant.aviso(_p()).contains("ruleta"), cant.aviso(_p()))
	_metro.interactua()
	await _frames(4)
	comprueba("E abre el panel de la ruleta", rm.panel.abierto)
	rm.panel.cierra()
	await _frames(4)
	# Una tragaperras: se llega por delante (+z de la cantina) y E abre su panel.
	var tm: Node3D = cant.tragaperras[2]
	ok = await _camina_a(Vector3(gx + tm.position.x, _p().y, tm.position.z + 1.0), 30.0)
	comprueba("llega a una tragaperras", ok and cant.aviso(_p()).contains("tragaperras"), cant.aviso(_p()))
	_metro.interactua()
	await _frames(4)
	comprueba("E abre el panel de la tragaperras", cant.traga_panel.abierto and cant.traga_panel.maquina == tm)
	cant.traga_panel.cierra()
	await _frames(4)
	# No se cae nunca y la red de seguridad no lo saca.
	await _frames(60)
	comprueba("sigue en la cantina, en el suelo", _metro.zona(_p()) == "cantina" and absf(_p().y - Metro.Y_CANTINA) < 0.5, "y=%.2f" % _p().y)

	print("--- De vuelta arriba ---")
	ok = await _camina_a(Vector3(cb.x, _p().y, cb.z - 4.0), 40.0)
	await _frames(60)
	ok = await _camina_a(Vector3(cb.x, _p().y, cb.z - 1.2))
	comprueba("entra en la alcoba de la cantina", ok and _metro.zona(_p()) == "alcoba_cant_bajo", _metro.zona(_p()))
	_metro.interactua()
	ok = await _espera_estado("anden", 30.0)
	await _frames(30)
	p = _p()
	comprueba("aparece arriba, en la alcoba de la galeria", ok and _metro.zona(p) == "alcoba_cant_alto" and absf(p.y - Metro.Y_ANDEN) < 0.6,
		"%s y=%.2f" % [_metro.zona(p), p.y])
	await _frames(10)
	comprueba("la cantina sabe que se ha ido (y apaga la tele)", not cant._dentro and not cant._tele.activa)
	ok = await _camina_a(Vector3(ca.x + 2.0, _p().y, ca.z - 8.0))
	comprueba("sale a la galeria", ok and absf(_p().y - Metro.Y_ANDEN) < 0.5)
	print("\n" + ("--- todo bien" if fallos == 0 else "--- %d fallo(s)" % fallos))
	quit(1 if fallos else 0)
