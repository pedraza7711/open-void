extends SceneTree

# COMO SE VE EL TALLER DE UNA CIUDAD:
#
#     SALIDA=<carpeta> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/taller_foto.gd
#
# Sin --headless: es una foto.
#
# Tres ciudades distintas con la MISMA nave, que es la unica forma de ver
# lo que este cambio pretende: que a donde vas importa. El astillero monta
# motores, la avanzada blinda, y el puerto lo tiene todo pero cobra mas.
#
# Se le pasan las fichas TAL Y COMO LAS MANDA EL SERVIDOR -el catalogo ya
# viene calculado, con nivel, efecto y precio- y no unas inventadas aqui.
# Si esta foto se dibujara con otros nombres de campo, saldria perfecta y
# el panel del juego saldria vacio.

# Se carga en EJECUCION, no con preload. El script de `--script` se
# compila antes de que se instalen los autoload, y CityMarket.gd nombra a
# NetworkManager: con preload el panel no llega ni a compilar y la foto
# sale vacia sin decir por que.
var _PANEL: GDScript = null

# Lo que manda el servidor para un piloto con el laser a 1 y la bodega a 2.
# Copiado de la forma real de `cityModules`, no aproximado.
const NAVE := {
	"cargoHold": {"Feldespato": 8, "Piroxeno": 4},
	"cargoUsed": 300,
	"cargoCapacity": 700,
	"credits": 18215,
	"armor": 62.0, "maxArmor": 100.0,
	"hull": 100.0, "maxHull": 100.0,
}

const PRECIOS := {"Feldespato": 8, "Corindón": 14, "Agua Pesada": 20, "Piroxeno": 60}

var _paso := 0
var _tiros: Array = []


func _mod(id: String, icono: String, label: String, nivel: int, de: int,
		ahora: float, despues, coste, unidad: String) -> Dictionary:
	return {
		"id": id, "icono": icono, "label": label,
		"nivel": nivel, "de": de,
		"ahora": ahora, "despues": despues, "coste": coste,
		"unidad": unidad, "mejorMenos": id == "laser",
	}


func _ciudades() -> Array:
	return [
		{
			"nombre": "Astillero Gamma",
			"ciudad": {
				"name": "Astillero Gamma",
				"roleBlurb": "Construye cascos. Compra mineral raro, amplía bodegas y monta motores.",
				"services": ["reparar", "ampliar_bodega"],
			},
			"modulos": [
				_mod("bodega", "📦", "Bodega ampliada", 2, 3, 700.0, 800.0, 7500, "m³"),
				_mod("motor", "🚀", "Motor de crucero", 0, 3, 17.5, 20.0, 3000, "u/s"),
				_mod("blindaje", "🛡", "Blindaje reforzado", 0, 3, 100.0, 150.0, 2500, "pts"),
			],
		},
		{
			"nombre": "Avanzada Alfa",
			"ciudad": {
				"name": "Avanzada Alfa",
				"roleBlurb": "Aislada y sedienta. Paga el Agua Pesada como nadie y blinda naves.",
				"services": ["reparar"],
			},
			"modulos": [
				_mod("blindaje", "🛡", "Blindaje reforzado", 0, 3, 100.0, 150.0, 2875, "pts"),
				_mod("escudo", "🔵", "Escudo ampliado", 1, 3, 140.0, 180.0, 4600, "pts"),
			],
		},
		{
			"nombre": "Puerto Delta",
			"ciudad": {
				"name": "Puerto Delta",
				"roleBlurb": "Compra de todo a precio razonable y vende de todo con recargo. Nunca es la mejor opción.",
				"services": ["reparar"],
			},
			"modulos": [
				# El laser ya al maximo: asi se ve como queda una fila
				# agotada al lado de las que todavia se pueden comprar.
				_mod("laser", "⛏", "Láser de minería", 3, 3, 2.5, null, null, "s por unidad"),
				_mod("bodega", "📦", "Bodega ampliada", 2, 3, 700.0, 800.0, 9375, "m³"),
				_mod("motor", "🚀", "Motor de crucero", 0, 3, 17.5, 20.0, 3750, "u/s"),
				_mod("blindaje", "🛡", "Blindaje reforzado", 0, 3, 100.0, 150.0, 3125, "pts"),
				_mod("escudo", "🔵", "Escudo ampliado", 1, 3, 140.0, 180.0, 2500, "pts"),
			],
		},
	]


# Una maquina de estados por CUADROS, sin `await`.
#
# Con un `await` dentro, `_process` deja de devolver un bool y pasa a
# devolver una corrutina: el bucle principal lo toma por "ya esta" y el
# programa se va sin escribir una sola imagen ni un solo error. Costo un
# rato averiguarlo, asi que queda escrito.
#
# Tres cuadros por ciudad: pintar, dejar que el tema y las anclas se
# apliquen, y disparar. Con uno solo los botones salen sin estilo.
const CUADROS := 3

var _panel: PanelContainer = null
var _salida := ""


func _process(_d: float) -> bool:
	_paso += 1
	var vp := get_root()

	if _paso == 1:
		vp.size = Vector2i(470, 640)
		_salida = OS.get_environment("SALIDA")
		if _salida == "":
			_salida = "res://"
		DirAccess.make_dir_recursive_absolute(_salida)
		_PANEL = load("res://scripts/CityMarket.gd")
		if _PANEL == null:
			print("no se pudo cargar CityMarket.gd")
			return true
		return false

	var casos := _ciudades()
	var i := int((_paso - 2) / CUADROS)
	var fase := (_paso - 2) % CUADROS
	if i >= casos.size():
		return true

	var caso: Dictionary = casos[i]

	if fase == 0:
		_panel = PanelContainer.new()
		_panel.set_script(_PANEL)
		vp.add_child(_panel)
		_panel.visible = true
		var estado := NAVE.duplicate(true)
		estado["cityPrices"] = PRECIOS
		estado["cityModules"] = caso["modulos"]
		_panel.call("_pinta", caso["ciudad"], estado)
	elif fase == CUADROS - 1:
		var img := vp.get_texture().get_image()
		var ruta: String = _salida + "/taller_" \
			+ str(caso["nombre"]).to_lower().replace(" ", "_") + ".png"
		img.save_png(ruta)
		print("guardada " + ruta)
		_panel.queue_free()
		_panel = null

	return false
