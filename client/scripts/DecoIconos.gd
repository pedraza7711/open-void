extends RefCounted

# MINIATURAS DE LA DECORACION
#
# Una imagen de 128x128 por pieza, generada una vez con tests/deco_iconos.gd y guardada
# en assets/decoracion/iconos/. Las listas de la tienda y de colocar las usan como icono
# de cada fila: cargarlas cuesta una imagen pequena por pieza, y dibujarlas, nada, que es
# lo que hace falta cuando el catalogo tiene cientos de piezas. Se cargan al pedirlas y se
# guardan, asi que la primera apertura de una lista es la unica que paga.

static var _cache: Dictionary = {}


static func textura(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var ruta := "res://assets/decoracion/iconos/%s.png" % id
	var t: Texture2D = null
	if ResourceLoader.exists(ruta):
		t = load(ruta) as Texture2D
	_cache[id] = t
	return t
