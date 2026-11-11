extends SceneTree

# La armeria del mercado (ArmeriaCiudad.gd) con datos de ejemplo, y la fila
# de botones del mercado con el boton nuevo. Con ventana, para la captura:
#     godot --path client -s res://tests/armeria_foto.gd -- <salida.png>

var _paso := 0
var _armeria: PanelContainer


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		var vp := get_root()
		vp.size = Vector2i(1280, 720)
		var fondo := ColorRect.new()
		fondo.color = Color(0.07, 0.09, 0.12)
		fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
		vp.add_child(fondo)
		var mercado = load("res://scripts/CityMarket.gd").new()
		vp.add_child(mercado)
		mercado.visible = true
		_armeria = load("res://scripts/ArmeriaCiudad.gd").new()
		vp.add_child(_armeria)
		return false
	if _paso == 5:
		_armeria.visible = true
		var ofertas := [
			{"id": "pistola_ligera", "nombre": "Pistola ligera", "precio": 1000, "arma": {"dano": 18, "cadencia": 0.35, "cargador": 12, "alcance": 40}},
			{"id": "blaster", "nombre": "Blaster", "precio": 2400, "arma": {"dano": 30, "cadencia": 0.6, "cargador": 8, "alcance": 35}},
			{"id": "rifle_pulsos", "nombre": "Rifle de pulsos", "precio": 4500, "arma": {"dano": 12, "cadencia": 0.12, "cargador": 30, "alcance": 55}},
			{"id": "rifle_precision", "nombre": "Rifle de precisión", "precio": 6500, "arma": {"dano": 95, "cadencia": 1.4, "cargador": 5, "alcance": 450}},
			{"id": "cargador_12", "nombre": "Cargador de 12 células", "precio": 60, "arma": null},
			{"id": "cargador_30", "nombre": "Cargador de 30 células", "precio": 140, "arma": null},
			{"id": "caja_60", "nombre": "Caja de 60 células", "precio": 260, "arma": null},
		]
		get_root().get_node("NetworkManager").armeria.emit({"ofertas": ofertas, "credits": 5200,
			"resultado": {"ok": true, "nombre": "Blaster", "coste": 2400}})
		return false
	if _paso == 30:
		var args := OS.get_cmdline_user_args()
		var salida: String = args[0] if args.size() > 0 else "user://armeria.png"
		get_root().get_texture().get_image().save_png(salida)
		print("CAPTURA ", salida)
		return true
	return false
