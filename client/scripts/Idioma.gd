extends Node

# ============================================================
#  IDIOMA DEL JUEGO (autoload "Idioma")
#
#  El juego esta escrito en español y el español es la CLAVE: la
#  traduccion al ingles es un diccionario «texto en español» -> «texto en
#  ingles» (client/i18n/en/*.json, varios archivos por zonas del juego).
#  Asi Godot traduce solo cualquier Label, Button, pestaña, desplegable o
#  dialogo cuyo texto coincida entero con una clave (auto_translate), sin
#  tocar el codigo. Lo que se monta con datos ("%d fps") se envuelve en
#  tr() en el codigo: tr("%d fps") % n.
#
#  Si un texto no esta en el diccionario, sale en español (nunca vacio).
#  Si se cambia un texto en español en el codigo, su traduccion deja de
#  casar: tools/i18n.js lo detecta (pendientes) al volver a pasarlo.
#
#  La eleccion se guarda en user://idioma.cfg y se aplica al arrancar.
#  Al cambiar, Godot repinta lo que esta en pantalla; lo que se monto con
#  datos se rehace la proxima vez que se pinte.
# ============================================================

signal cambiado(codigo: String)

const AJUSTES := "user://idioma.cfg"
const CARPETA := "res://i18n"
## Codigo -> nombre, cada uno en su propio idioma (asi se encuentra siempre).
const IDIOMAS := {"es": "Español", "en": "English"}
const BASE := "es"

var actual := BASE
var _cargadas := {}        # codigo -> Translation

# PLANTILLAS: los textos que monta el servidor con datos dentro («Le tiendes la
# caja a {{0}}.», tools/i18n_servidor.js). Cada una es un patron; el texto que
# llega se reconoce y se rehace en el idioma elegido, traduciendo tambien cada
# dato si es una clave (un mueble, un mineral...).
var _plantillas_por_inicio := {}    # 4 primeras letras -> [[RegEx, traduccion], ...]
var _plantillas_sueltas: Array = []  # las que empiezan por un dato
const _INICIO := 4

# Campos de los mensajes del servidor que son texto para leer: se traducen al
# llegar (NetworkManager.parse_incoming_message). Los de NOMBRE tambien por
# plantilla (los hitos: «Lanzadera KX-12 estrellada»); un nombre de piloto no
# casa con ninguna (las plantillas llevan al menos 6 letras fijas).
const CAMPOS_TEXTO := ["texto", "razon", "reason", "motivo", "descripcion", "efecto", "sintoma",
	"nota", "titulo", "concepto", "blurb", "uso", "aviso", "mensaje", "detalle", "linea", "msg",
	"error", "resumen", "explicacion", "como", "pista", "charla"]
const CAMPOS_NOMBRE := ["nombre", "nombreProducto", "producto", "mercancia", "modelo", "label", "item", "categoriaNombre",
	"tipoNombre", "fabricante", "estiloNombre", "nombreEstilo"]


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(AJUSTES) == OK:
		actual = str(cfg.get_value("idioma", "codigo", BASE))
	# Para los bancos: IDIOMA=en fuerza el idioma sin tocar el archivo.
	var forzado := OS.get_environment("IDIOMA")
	if forzado != "":
		actual = forzado
	if not IDIOMAS.has(actual):
		actual = BASE
	_aplica()


func pon(codigo: String) -> void:
	if not IDIOMAS.has(codigo) or codigo == actual:
		return
	actual = codigo
	var cfg := ConfigFile.new()
	cfg.set_value("idioma", "codigo", codigo)
	cfg.save(AJUSTES)
	_aplica()
	cambiado.emit(codigo)


## Traduce fuera de un nodo (funciones static): Idioma.t("Texto").
static func t(texto: String) -> String:
	return String(TranslationServer.translate(texto))


## Un texto del servidor: por clave exacta y, si no, por plantilla.
func traduce(s: String, prof := 0) -> String:
	if actual == BASE or s == "" or prof > 2:
		return s
	var e := String(TranslationServer.translate(s))
	if e != s:
		return e
	var candidatas: Array = _plantillas_por_inicio.get(s.substr(0, _INICIO), [])
	for lista in [candidatas, _plantillas_sueltas]:
		for p in lista:
			var m: RegExMatch = (p[0] as RegEx).search(s)
			if m == null:
				continue
			var r: String = p[1]
			for k in m.get_group_count():
				r = r.replace("{{%d}}" % k, traduce(m.get_string(k + 1), prof + 1))
			return r
	return s


## Traduce los campos de texto de un mensaje del servidor (y de lo que lleva
## dentro), en el sitio. Solo con un idioma que no sea el español.
func traduce_mensaje(d) -> void:
	if actual == BASE:
		return
	if d is Dictionary:
		for k in d:
			var v = d[k]
			if v is String:
				if CAMPOS_TEXTO.has(k):
					d[k] = traduce(v)
				elif CAMPOS_NOMBRE.has(k):
					d[k] = traduce(v)
			elif v is Dictionary or v is Array:
				traduce_mensaje(v)
	elif d is Array:
		for x in d:
			if x is Dictionary or x is Array:
				traduce_mensaje(x)


func _anade_plantilla(clave: String, valor: String) -> void:
	# Las demasiado genericas («{{0}} de {{1}}», «{{0}} ({{1}})») casarian con
	# cualquier frase y la traducirian a trozos: fuera.
	var letras := 0
	for c in RegEx.create_from_string("\\{\\{\\d+\\}\\}").sub(clave, "", true):
		if c.to_lower() != c.to_upper():
			letras += 1
	if letras < 6:
		return
	# «Hay {{0}} cajas en {{1}}.» -> ^Hay (.+?) cajas en (.+?)\.$
	var trozos := clave.split("{{")
	var patron := "^"
	for i in trozos.size():
		var tz: String = trozos[i]
		if i > 0:
			var cierre := tz.find("}}")
			if cierre < 0:
				return
			patron += "(.+?)"
			tz = tz.substr(cierre + 2)
		patron += _escapa_re(tz)
	patron += "$"
	var re := RegEx.create_from_string("(?s)" + patron)
	if re == null or not re.is_valid():
		push_warning("Idioma: plantilla que no vale: " + clave)
		return
	var inicio := clave.substr(0, clave.find("{{"))
	var lista: Array
	if inicio.length() >= _INICIO:
		var k := inicio.substr(0, _INICIO)
		if not _plantillas_por_inicio.has(k):
			_plantillas_por_inicio[k] = []
		lista = _plantillas_por_inicio[k]
	else:
		lista = _plantillas_sueltas
	# Primero las que tienen mas texto fijo: son las mas concretas.
	lista.append([re, valor, letras])
	lista.sort_custom(func(a, b): return a[2] > b[2])


static func _escapa_re(s: String) -> String:
	var r := ""
	for c in s:
		r += ("\\" + c) if "\\^$.|?*+()[]{}".contains(c) else c
	return r


func _aplica() -> void:
	# Solo se deja cargada la del idioma elegido: con el español no hay
	# ninguna, y asi la de reserva de Godot nunca traduce por su cuenta.
	for codigo in _cargadas:
		TranslationServer.remove_translation(_cargadas[codigo])
	if actual != BASE:
		if not _cargadas.has(actual):
			_cargadas[actual] = _lee(actual)
		TranslationServer.add_translation(_cargadas[actual])
	TranslationServer.set_locale(actual)


func _lee(codigo: String) -> Translation:
	var tr_ := Translation.new()
	tr_.locale = codigo
	var dir := "%s/%s" % [CARPETA, codigo]
	var n := 0
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".json"):
			continue
		var datos = JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + f))
		if not datos is Dictionary:
			push_warning("Idioma: %s/%s no es un diccionario" % [dir, f])
			continue
		for clave in datos:
			var valor := str(datos[clave])
			if valor != "" and str(clave).contains("{{"):
				_anade_plantilla(str(clave), valor)
				n += 1
			elif valor != "":
				tr_.add_message(str(clave), valor)
				# Los .gd guardados con saltos de Windows llevan \r\n dentro de
				# los textos de varias lineas: se casan las dos formas.
				if str(clave).contains("\n"):
					tr_.add_message(str(clave).replace("\r\n", "\n").replace("\n", "\r\n"), valor)
					tr_.add_message(str(clave).replace("\r\n", "\n"), valor)
				n += 1
	print("Idioma: %s, %d textos" % [codigo, n])
	return tr_
