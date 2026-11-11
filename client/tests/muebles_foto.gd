extends SceneTree

# COMO SE VEN LOS MUEBLES EN EL TALLER:
#
#     ESTADO=<s_taller.json> SALIDA=<carpeta> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/muebles_foto.gd
#
# Sin --headless: es una foto. ESTADO es un s_taller tal como lo manda el
# servidor (Taller.paraCliente), no uno inventado aqui. Saca dos: el plano de
# muebles de iluminacion con su selector de modelo, y la pestaña de mejoras.

var _panel: Node = null
var _paso := 0
var _salida := ""
var _d = null


func _initialize() -> void:
	_salida = OS.get_environment("SALIDA")
	var txt := FileAccess.get_file_as_string(OS.get_environment("ESTADO"))
	var d = JSON.parse_string(txt)
	_panel = load("res://scripts/TallerPanel.gd").new()
	root.add_child(_panel)
	_d = d


func _process(_delta: float) -> bool:
	_paso += 1
	if _paso == 3:
		_panel.set_process(false)
		_panel.set_process_unhandled_input(false)
		_panel._al_industria(_d)
		_panel.visible_panel = true
		_panel._panel.visible = true
		_panel._plano_sel = "deco_iluminacion"
		_panel._modelo_sel["deco_iluminacion"] = "lampara"
		_panel._dibuja()
	if _paso == 20:
		_foto("muebles_taller.png")
		_panel._tabs.current_tab = _panel._tabs.get_tab_count() - 1
	elif _paso == 40:
		_foto("muebles_mejoras.png")
		quit(0)
	return false


func _foto(nombre: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_salida.path_join(nombre))
	print("FOTO ", nombre)
