extends SceneTree

# Panel de mercado con datos de verdad del servidor, sin tener que volar
# hasta una ciudad. Sirve para dos cosas: que el script compile y se pueda
# ver como queda, y comparar la MISMA bodega en dos ciudades distintas.

var _paso := 0
var _panel: PanelContainer
var _ciudades: Array = []
var _idx := 0


func _process(_d: float) -> bool:
	_paso += 1
	if _paso == 1:
		var vp := get_root()
		vp.size = Vector2i(900, 620)
		var fondo := ColorRect.new()
		fondo.color = Color(0.07, 0.09, 0.12)
		fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
		vp.add_child(fondo)

		# Las ciudades salen del propio servidor, no de un volcado. La
		# primera version inyectaba un JSON falso y el s_init de la conexion
		# lo SOBRESCRIBIA un instante despues: el banco enseñaba un panel
		# vacio y parecia un fallo del panel.
		_panel = load("res://scripts/CityMarket.gd").new()
		vp.add_child(_panel)
		return false

	# Esperar a que llegue s_init con las ciudades del sector.
	if _ciudades.is_empty():
		var nm := get_root().get_node_or_null("NetworkManager")
		if nm != null and not nm.planet_cities.is_empty():
			for lista in nm.planet_cities.values():
				_ciudades = lista
				break
			_paso = 20
		elif _paso > 600:
			print("no llegaron las ciudades")
			return true
		return false

	if _paso == 30 or _paso == 90 or _paso == 150 or _paso == 210:
		if _idx >= _ciudades.size():
			return true
		var c: Dictionary = _ciudades[_idx]
		# La MISMA bodega en las cuatro ciudades: lo que cambia es cuanto
		# pagan por ella, que es justo lo que hay que poder comparar.
		_panel.actualiza({
			"isLanded": true,
			"landedCityId": c.get("id", ""),
			"cargoHold": { "Feldespato": 180, "Corindón": 60,
				"Agua Pesada": 0, "Piroxeno": 95 },
			"cargoUsed": 335, "cargoCapacity": 500, "credits": 12480,
			"armor": 62.0, "maxArmor": 100.0, "hull": 88.0, "maxHull": 100.0,
		})
		_idx += 1
		return false

	# Y el caso que fallo en la partida real: posado DENTRO del casco
	# urbano pero fuera de la plataforma. El panel debe explicarlo, no
	# quedarse callado.
	if _paso == 270:
		_panel.actualiza({
			"isLanded": true,
			"landedCityId": "",
			"townCityId": str(_ciudades[1].get("id", "")),
			"cargoHold": { "Feldespato": 180 }, "cargoUsed": 180,
			"cargoCapacity": 500, "credits": 12480,
		})
		return false
	if _paso == 280:
		get_root().get_texture().get_image().save_png("user://shots/mercado_afueras.png")
		print("guardada mercado_afueras.png")
		return true

	if _paso == 40 or _paso == 100 or _paso == 160 or _paso == 220:
		var n: int = _idx - 1
		var img := get_root().get_texture().get_image()
		img.save_png("user://shots/mercado_%d.png" % n)
		print("guardada mercado_%d.png  (%s)" % [n, _ciudades[n].get("name", "")])
		if _idx >= _ciudades.size():
			_paso = 260
	return false
