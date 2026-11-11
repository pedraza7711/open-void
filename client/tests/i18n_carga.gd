extends SceneTree

# IDIOMA: carga los scripts que usan tr()/Idioma (con los autoloads ya
# montados, que --check-only no tiene) y comprueba que la traduccion casa.
#
#     IDIOMA=en "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/i18n_carga.gd
#
# Sin argumentos carga todos los .gd de scripts/.

var _fallos := 0


func _initialize() -> void:
	await process_frame
	var lista: Array = []
	_junta("res://scripts", lista)
	for ruta in lista:
		var s = load(ruta)
		if s == null or not (s is GDScript) or not (s as GDScript).can_instantiate():
			print("  MAL  no compila  ", ruta)
			_fallos += 1
	print("  %d scripts cargados" % lista.size())
	var idioma = root.get_node_or_null("Idioma")
	if idioma == null:
		print("  MAL  no esta el autoload Idioma")
		_fallos += 1
	elif idioma.actual == "en":
		var a := TranslationServer.translate("Continuar")
		print("  %s  Continuar -> %s" % ["OK " if a == "Resume" else "MAL", a])
		if a != "Resume":
			_fallos += 1
		# Sin pon(): no se toca user://idioma.cfg del jugador.
		idioma.actual = "es"
		idioma._aplica()
		var b := TranslationServer.translate("Continuar")
		print("  %s  vuelta al español -> %s" % ["OK " if b == "Continuar" else "MAL", b])
		if b != "Continuar":
			_fallos += 1
		idioma.actual = "en"
		idioma._aplica()
	print("FALLOS: %d" % _fallos)
	quit(1 if _fallos > 0 else 0)


func _junta(dir: String, lista: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			lista.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_junta(dir + "/" + d, lista)
