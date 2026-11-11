extends SceneTree

# LOS CARTELES DEL SUBTE CAMBIADOS CON EL EDITOR DE MAPA
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path client -s res://tests/subte_editado.gd
#
# El subte da la vuelta a sus textos en su primer fotograma (_hornea: la base de una ciudad es zurda). Si
# lo editado llegaba del servidor ANTES, el volteo pisaba la escala del cartel y volvia a verse de su
# tamaño original al volver a entrar. Aqui se prueba en los dos ordenes.

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Metro = preload("res://scripts/CiudadMetro.gd")

var fallos := 0


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	create_timer(120.0).timeout.connect(func():
		print("  MAL  el banco no termino en 120 s")
		quit(1))
	_arranca.call_deferred()


func _monta(ref: String) -> Node3D:
	var holder := Node3D.new()
	# Zurda, como en una ciudad.
	holder.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
	get_root().add_child(holder)
	var hangar := Hangar.new()
	hangar.set_meta("ciudad_id", ref)
	holder.add_child(hangar)
	hangar.monta()
	var metro := Metro.new()
	hangar.add_child(metro)
	metro.monta()
	return metro


func _cartel(metro: Node3D) -> Label3D:
	for r in metro.get("_rotulos"):
		if is_instance_valid(r) and str(metro.get_path_to(r)).contains("Ambiente"):
			return r
	return null


func _llega(me: Node, ref: String, clave: String) -> void:
	me._al_marco({"marco": {"tipo": "subte", "ref": ref}, "objetos": [],
		"fijas": {clave: {"pos": [0, 0, 0.035], "rot": [0, 0, 0, 1], "escala": [0.5, 0.6, 1]}}})


func _mide(l: Label3D) -> String:
	var b := l.transform.basis
	return "x %.2f  y %.2f  det %.2f" % [b.x.length(), b.y.length(), b.determinant()]


func _bien(l: Label3D) -> bool:
	var b := l.transform.basis
	# Mas pequeño como se edito, y volteado (la base es zurda: si no, se leeria al reves).
	return absf(b.x.length() - 0.5) < 0.01 and absf(b.y.length() - 0.6) < 0.01 and b.determinant() < 0.0


func _arranca() -> void:
	await process_frame
	var me := get_root().get_node("MapaEditado")

	# Lo editado llega antes del primer fotograma del subte.
	var m1 := _monta("prueba_antes")
	var l1 := _cartel(m1)
	comprueba("hay carteles en las columnas de la galeria", l1 != null)
	if l1 == null:
		_fin()
		return
	_llega(me, "prueba_antes", "subte:prueba_antes/" + me.ruta_de(m1, l1))
	for i in 5:
		await process_frame
	comprueba("llegando ANTES del volteo, el cartel conserva su tamaño editado", _bien(l1), _mide(l1))

	# Y despues.
	var m2 := _monta("prueba_despues")
	for i in 5:
		await process_frame
	var l2 := _cartel(m2)
	_llega(me, "prueba_despues", "subte:prueba_despues/" + me.ruta_de(m2, l2))
	await process_frame
	comprueba("llegando DESPUES del volteo, tambien", _bien(l2), _mide(l2))
	_fin()


func _fin() -> void:
	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
