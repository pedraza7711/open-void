extends SceneTree

# EL SUBTE DE VERDAD, con un piloto que camina, contra la fisica y la base ZURDA de una ciudad:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/metro_juego.gd
#
# Recorre todo el circuito como lo haria un jugador: cruza la puerta del ascensor de la bahia, baja,
# sale al anden, sube al tren, elige la zona comercial, VIAJA (el tren avanza de verdad y el piloto va
# con el), baja a la galeria comercial, entra en dos de sus locales (GaleriaTiendas.gd) y compra con E
# -una pieza de nave y un conjunto de ropa-, vuelve al hangar en el tren y sube de nuevo a la bahia.
# Comprueba que nunca cae al vacio, que las puertas dejan pasar y que el tren llega a su sitio.

# load() y no preload(): con --script el banco se compila ANTES de que existan los autoloads, y la galeria
# (GaleriaTiendas.gd) y la cantina usan Idioma; con preload no compilaban ("Identifier not found: Idioma").
var Hangar
var Metro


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
	Hangar = load("res://scripts/HangarCiudad.gd")
	Metro = load("res://scripts/CiudadMetro.gd")
	Engine.time_scale = 4.0
	_ejecuta.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _p() -> Vector3:
	return _metro.to_local(_piloto.global_position)


func _camina_a(dest: Vector3, max_s: float = 25.0) -> bool:
	# Autopiloto: se orienta hacia el destino (en el espacio del modelo) y camina hasta llegar.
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
	await _frames(6)
	return ok


func _espera_estado(est: String, max_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < max_s:
		if _metro._estado == est:
			return true
		await process_frame
	return _metro._estado == est


# Mira (camara incluida) hacia un punto del mundo.
func _mira_a(g: Vector3) -> void:
	var dw: Vector3 = g - _piloto.camara.global_position
	var plano: Vector3 = dw - _arriba * dw.dot(_arriba)
	var der: Vector3 = _piloto._base_derecha()
	var ade: Vector3 = _arriba.cross(der)
	_piloto._yaw = atan2(plano.dot(der), plano.dot(ade))
	_piloto._pitch = atan2(dw.dot(_arriba), plano.length())
	await _frames(4)


# Entra en un local por su puerta: `t` es el de GaleriaTiendas; se va por el pasillo central.
func _entra(bx: float, t: Dictionary, hasta: float) -> bool:
	var nodo: Node3D = t["nodo"]
	var gal := Vector3(bx, Metro.Y_ANDEN, 0.0)
	var fuera: Vector3 = gal + nodo.position + nodo.basis * Vector3(0.0, 0.0, 3.0)
	var dentro: Vector3 = gal + nodo.position + nodo.basis * Vector3(0.0, 0.0, -hasta)
	var ok := await _camina_a(Vector3(fuera.x, _p().y, fuera.z), 30.0)
	ok = ok and await _camina_a(Vector3(dentro.x, _p().y, dentro.z), 15.0)
	return ok


func _sale(bx: float, t: Dictionary) -> void:
	var nodo: Node3D = t["nodo"]
	var gal := Vector3(bx, Metro.Y_ANDEN, 0.0)
	var fuera: Vector3 = gal + nodo.position + nodo.basis * Vector3(0.0, 0.0, 3.0)
	await _camina_a(Vector3(fuera.x, _p().y, fuera.z), 15.0)
	await _camina_a(Vector3(bx + 9.0, _p().y, 24.0), 30.0)


func _tiendas(bx: float) -> void:
	print("--- Locales de la galeria ---")
	var ti: Node3D = _metro._tiendas
	var lista: Array = ti.tiendas()
	var main := get_root().get_node("Main")
	# Un local de nave (lateral) y un objeto expuesto.
	var t: Dictionary = lista[9]
	var ok := await _entra(bx, t, 1.2)
	var p := _p()
	var gl := p - Vector3(bx, Metro.Y_ANDEN, 0.0)
	comprueba("entra por la puerta en «%s»" % t["nombre"], ok and ti.dentro(t, gl), "%.1f,%.1f" % [gl.x, gl.z])
	comprueba("  sin caerse ni volver al anden", _piloto.is_on_floor() and absf(p.y - Metro.Y_ANDEN) < 0.6 and _metro._estacion_en(p) == "",
		"y=%.2f" % p.y)
	ok = await _espera_carga(ti, t)
	comprueba("  lo de dentro se carga", ok)
	var o := _objetivo_cercano(t, "deco")
	await _mira_a((t["nodo"] as Node3D).to_global(o["pos"]))
	var aviso: String = _metro._texto_aviso(_p())
	comprueba("  apuntando a una pieza, el aviso la ofrece", aviso.begins_with("E — ") and aviso.contains(str(o["nombre"])), aviso)
	_metro.interactua()
	var tienda: Control = main.deco_tienda
	# Sin servidor no hay catalogo en la tienda: solo se puede ver que se abre.
	var sin_red: bool = (get_root().get_node("NetworkManager").deco_lista as Array).is_empty()
	comprueba("  E abre la tienda de decoracion con esa pieza", tienda.visible and (sin_red or tienda._id_elegido() == str(o["id"])),
		tienda._id_elegido())
	comprueba("  solo con lo de ese local", sin_red or (tienda._lista.item_count > 0 and tienda._lista.item_count <= (t["ids"] as Array).size()),
		"%d de %d" % [tienda._lista.item_count, (t["ids"] as Array).size()])
	comprueba("  y el piloto se queda quieto mientras compra", _piloto.usar_mando and _piloto.mando == Vector2.ZERO)
	tienda.cierra()
	await _frames(3)
	comprueba("  al cerrar, vuelve a andar", not _piloto.usar_mando)
	await _sale(bx, t)
	# Un local de ropa (fondo) y un maniqui.
	t = lista[1]
	ok = await _entra(bx, t, 1.0)
	gl = _p() - Vector3(bx, Metro.Y_ANDEN, 0.0)
	comprueba("entra en «%s»" % t["nombre"], ok and ti.dentro(t, gl), "%.1f,%.1f" % [gl.x, gl.z])
	ok = await _espera_carga(ti, t)
	comprueba("  con un maniqui por conjunto", ok and _cuenta(t, "Maniqui_") == (t["maniquies"] as Array).size(),
		"%d de %d" % [_cuenta(t, "Maniqui_"), (t["maniquies"] as Array).size()])
	o = _objetivo_cercano(t, "conjunto")
	await _mira_a((t["nodo"] as Node3D).to_global(o["pos"]))
	aviso = _metro._texto_aviso(_p())
	comprueba("  apuntando a un maniqui, se ofrece probarse su conjunto", aviso.contains(str(o["nombre"])), aviso)
	_metro.interactua()
	var menu = main.find_child("MenuAtuendo", true, false)
	comprueba("  E abre el probador de tienda con ese conjunto", menu.abierto() and menu.tienda
		and menu._look_probado().contains(str(o["id"]) + "_"), menu._look_probado())
	menu.cierra()
	await _frames(3)
	comprueba("  al cerrar, vuelve a andar", not _piloto.usar_mando)
	await _sale(bx, t)


func _espera_carga(ti: Node3D, t: Dictionary) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		if ti.cargada(t):
			return true
		await process_frame
	return false


func _cuenta(t: Dictionary, prefijo: String) -> int:
	var n := 0
	for h in (t["contenido"] as Node3D).get_children():
		if str(h.name).begins_with(prefijo):
			n += 1
	return n


# Lo mas cercano al piloto de un tipo.
func _objetivo_cercano(t: Dictionary, tipo: String) -> Dictionary:
	var mejor := {}
	var md := INF
	for o in t["objetivos"]:
		if o["tipo"] != tipo:
			continue
		var d := (t["nodo"] as Node3D).to_global(o["pos"]).distance_to(_piloto.global_position)
		if d < md:
			md = d
			mejor = o
	return mejor


func _ejecuta() -> void:
	# --- Mundo: una ciudad con su base zurda, como PlanetCity ---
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
	print("determinante de la base de la ciudad: %.2f" % holder.transform.basis.determinant())
	var main := MainFalso.new()
	main.name = "Main"
	get_root().add_child(main)
	# Las dos ventanas que abren los locales de la galeria.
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

	# --- El piloto en la bahia, en el suelo ---
	var Piloto = load("res://scripts/PilotoAPie.gd")
	_piloto = Piloto.new()
	mundo.add_child(_piloto)
	_modo.piloto = _piloto
	var inicio: Vector3 = _hg.to_global(Vector3(9.0, 1.0, 6.7))
	_piloto.aparece(inicio, _arriba, _hg.to_global(Vector3(15.0, 1.0, 6.7)) - inicio)
	_piloto.camara.current = true
	_hg.actualiza(false, 0.05)
	comprueba("el subte se monta cuando alguien camina por la bahia", _hg._metro != null)
	_metro = _hg._metro
	await _frames(40)
	comprueba("el piloto se posa en el suelo de la bahia", _piloto.is_on_floor() and absf(_p().y - 0.95) < 0.3, "y=%.2f" % _p().y)

	print("--- La bahia entera ---")
	# La red de seguridad del subte miraba solo la x, y la de la estacion Hangar cubre la mitad este de
	# la bahia: al pasear por la mitad oeste mandaba al piloto al anden. Se rodea el pozo por el sur.
	await _camina_a(Vector3(8.0, _p().y, 9.3))
	var oeste := await _camina_a(Vector3(-11.0, _p().y, 9.3), 30.0)
	var q := _p()
	comprueba("pasea por la mitad oeste de la bahia sin que lo manden al subte", oeste and q.x < -9.0 and absf(q.y - 0.95) < 0.5,
		"%.1f, %.1f, %.1f" % [q.x, q.y, q.z])
	await _camina_a(Vector3(8.0, _p().y, 9.3), 30.0)

	print("--- Ascensor de la bahia ---")
	var ok := await _camina_a(Vector3(11.0, _p().y, 6.7))
	comprueba("llega a la puerta", ok)
	await _frames(70)
	comprueba("la puerta se abre al acercarse", float(_metro._asc["alto"]["n"]) > 0.95, "n=%.2f" % float(_metro._asc["alto"]["n"]))
	ok = await _camina_a(Vector3(13.6, _p().y, 6.7))
	comprueba("y deja pasar: entra en la alcoba", ok and _metro.zona(_p()) == "alcoba_alto", _metro.zona(_p()))
	_metro.interactua()
	comprueba("E baja al subte", _metro._estado == "descenso")
	ok = await _espera_estado("anden", 12.0)
	comprueba("tras el descenso llega al anden", ok)
	await _frames(30)
	var p := _p()
	comprueba("aparece en la alcoba de abajo, sobre el suelo del anden", _metro.zona(p) == "alcoba_bajo" and absf(p.y - Metro.Y_ANDEN) < 0.6, "%s y=%.2f" % [_metro.zona(p), p.y])
	comprueba("con el tren esperando en la estacion Hangar", _metro._tren_est == "hangar" and absf(_metro._tren.position.x - 10.0) < 0.01)

	print("--- Anden y tren ---")
	ok = await _camina_a(Vector3(14.0, _p().y, 3.5))
	comprueba("sale de la alcoba por la puerta abierta", ok, "z=%.1f" % _p().z)
	await _frames(20)
	comprueba("el suelo del anden lo sostiene", _piloto.is_on_floor() and absf(_p().y - Metro.Y_ANDEN) < 0.6, "y=%.2f" % _p().y)
	ok = await _camina_a(Vector3(15.5, _p().y, 3.5))
	ok = await _camina_a(Vector3(15.5, _p().y, 0.6))
	comprueba("entra al tren por la puerta abierta", ok and _metro.zona(_p()) == "tren", _metro.zona(_p()))
	_metro.interactua()
	comprueba("E abre el menu de destinos", _metro._estado == "menu" and is_instance_valid(_metro._menu))
	_metro._elige("comercial")
	comprueba("elegir destino arranca el viaje", _metro._estado == "viaje" and _piloto.ancla != null)
	comprueba("y el tramo dura mas de 20 segundos", float(_metro._viaje["dur"]) >= 20.0, "%.1f s" % float(_metro._viaje["dur"]))
	comprueba("el subte va rodeado de roca por dentro (no se ve la superficie del planeta)", _metro.get_node_or_null("RocaMaciza") != null)
	var x0: float = _metro._tren.position.x
	var xs: Array = []
	var t1 := Time.get_ticks_msec()
	while _metro._estado == "viaje" and float(Time.get_ticks_msec() - t1) / 1000.0 < 40.0:
		await process_frame
		xs.append(_metro._tren.position.x)
	var xf: float = _metro._tren.position.x
	comprueba("el tren AVANZA de verdad hasta la zona comercial", absf(xf - float(Metro.ESTACIONES["comercial"]["x"])) < 0.1, "de %.1f a %.1f" % [x0, xf])
	var monotono := true
	for i in range(1, xs.size()):
		if float(xs[i]) > float(xs[i - 1]) + 0.05:
			monotono = false
	comprueba("y en una sola direccion", monotono)
	comprueba("llega y suelta al piloto", _metro._estado == "anden" and _piloto.ancla == null, _metro._estado)
	await _frames(60)
	comprueba("el piloto viaja con el tren (esta dentro de el)", _metro.zona(_p()) == "tren", _metro.zona(_p()))

	print("--- Zona comercial ---")
	var bx: float = Metro.ESTACIONES["comercial"]["x"]
	ok = await _camina_a(Vector3(bx + 5.5, _p().y, 0.6))
	ok = await _camina_a(Vector3(bx + 5.5, _p().y, 4.0))
	comprueba("sale del tren al anden de la estacion comercial", ok and _metro.zona(_p()) == "anden", _metro.zona(_p()))
	ok = await _camina_a(Vector3(bx + 9.0, _p().y, 24.0), 30.0)
	comprueba("cruza la abertura y entra en la galeria", ok and _p().z > 15.0, "z=%.1f" % _p().z)
	comprueba("sin caerse (sigue sobre el suelo de la galeria)", _piloto.is_on_floor() and absf(_p().y - Metro.Y_ANDEN) < 0.6, "y=%.2f" % _p().y)
	comprueba("y la galeria cuenta como estacion comercial", _metro._estacion_en(_p()) == "comercial")

	await _tiendas(bx)

	print("--- Vuelta ---")
	ok = await _camina_a(Vector3(bx + 5.5, _p().y, 4.0), 30.0)
	ok = await _camina_a(Vector3(bx + 5.5, _p().y, 0.6))
	comprueba("vuelve al tren", ok and _metro.zona(_p()) == "tren", _metro.zona(_p()))
	_metro.interactua()
	_metro._elige("hangar")
	ok = await _espera_estado("anden", 40.0)
	comprueba("el tren lo lleva de vuelta al Hangar", ok and _metro._tren_est == "hangar" and absf(_metro._tren.position.x - 10.0) < 0.1)
	await _frames(40)
	ok = await _camina_a(Vector3(15.5, _p().y, 3.5))
	ok = await _camina_a(Vector3(14.0, _p().y, 3.5))
	ok = await _camina_a(Vector3(14.0, _p().y, 7.6))
	comprueba("entra en la alcoba de abajo", ok and _metro.zona(_p()) == "alcoba_bajo", _metro.zona(_p()))
	await _frames(40)
	_metro.interactua()
	comprueba("E sube al hangar", _metro._estado == "descenso" and _metro.has_meta("sube"))
	ok = await _espera_estado("libre", 12.0)
	await _frames(30)
	p = _p()
	comprueba("y aparece de nuevo en la alcoba de la bahia", ok and _metro.zona(p) == "alcoba_alto" and absf(p.y - 0.95) < 0.6, "%s y=%.2f" % [_metro.zona(p), p.y])

	print("--- Sin piloto a pie ---")
	_modo.piloto = null
	_hg.actualiza(false, 0.05)
	comprueba("el subte se desmonta cuando nadie camina", _hg._metro == null)

	print("")
	print("TODO CORRECTO" if fallos == 0 else str(fallos) + " COMPROBACIONES FALLIDAS")
	quit(0 if fallos == 0 else 1)
