extends Control
## Lanzador de la beta. Es lo unico que se reparte a los testers:
##
##   1. Lee http://<servidor>/actualizaciones/manifest.json
##      (lo escribe tools/publicar_beta.ps1 y lo sirve server/actualizaciones/).
##   2. Se baja a user://juego/ los .pck que no tenga o que hayan cambiado,
##      comprobando el sha256 de cada uno.
##   3. Copia su propio exe como OpenVoidJuego.exe junto a OpenVoidJuego.pck (el de
##      codigo), lo arranca y se cierra: el juego corre con su propio
##      project.godot y sus autoloads, como un exe exportado normal.
##
## El servidor se lee de lanzador.cfg, al lado del exe. Sin red, si ya hay
## una version bajada, arranca con esa.

const SERVIDOR_POR_DEFECTO := "127.0.0.1:8080"
const PRINCIPAL := "codigo.pck"
const ASSETS := "assets.pck"
const EXE_JUEGO := "OpenVoidJuego.exe"
## Nombres del juego antes de llamarse Open Void (31/10/2026): se borran al
## arrancar para no dejar 80 MB de exe viejo en la carpeta.
const EXE_VIEJOS := ["NavesJuego.exe", "NavesJuego.pck"]
const TROZO_HASH := 4 * 1024 * 1024
## Segundos sin recibir ni un byte antes de dar la conexion por muerta. No es
## un limite a la descarga entera: un .pck de cientos de megas desde una
## conexion de casa tarda minutos.
const ESPERA_MANIFEST := 10.0
const ESPERA_DESCARGA := 30.0
## Intentos seguidos SIN avanzar antes de rendirse; mientras cada intento
## baje algo, se sigue reanudando desde donde se quedo.
const INTENTOS_EN_BALDE := 5

signal _fin_peticion(res: Dictionary)

var servidor: String = SERVIDOR_POR_DEFECTO
## https/wss en vez de http/ws: el servidor va detras de Cloudflare
## (lanzador.cfg con servidor="https://juego.tudominio.com").
var seguro := false
var dir_juego: String = ""
var local: Dictionary = {}          # lo instalado: {version, archivos: {nombre: sha256}}

var http: HTTPRequest
var etiqueta: Label
var detalle: Label
var barra: ProgressBar
var boton: Button
var descargando: String = ""
var _bajado := 0                    # bytes que hay ya en el .part
var _total := 0                     # tamano del archivo entero (del manifest)
var _esperando := false
var _espera := ESPERA_MANIFEST
var _ult_bytes := -1
var _ult_cambio := 0


func _ready() -> void:
	_monta_ui()
	dir_juego = OS.get_user_data_dir().path_join("juego")
	DirAccess.make_dir_recursive_absolute(dir_juego)
	_lee_config()
	_lee_local()
	http = HTTPRequest.new()
	http.use_threads = true
	# OJO: el timeout de HTTPRequest cuenta la peticion ENTERA, no el tiempo
	# sin datos. Con 10 s cortaba toda descarga que tardase mas (casi al final,
	# en conexiones lentas). El corte por inactividad lo hace _process.
	http.timeout = 0.0
	http.request_completed.connect(_al_completar)
	add_child(http)
	_actualiza()


func _process(_delta: float) -> void:
	if _esperando:
		var b := http.get_downloaded_bytes()
		if b != _ult_bytes:
			_ult_bytes = b
			_ult_cambio = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - _ult_cambio > _espera * 1000.0:
			http.cancel_request()
			_termina({"resultado": HTTPRequest.RESULT_TIMEOUT, "codigo": 0, "cuerpo": PackedByteArray()})
	if descargando == "":
		return
	if _total > 0:
		barra.value = 100.0 * _bajado / _total
		detalle.text = "%s  %s / %s" % [descargando, _mb(_bajado), _mb(_total)]
	else:
		detalle.text = "%s  %s" % [descargando, _mb(_bajado)]


# ------------------------------------------------------------------
#  Flujo
# ------------------------------------------------------------------

func _actualiza() -> void:
	boton.visible = false
	barra.value = 0
	_estado("Buscando actualizaciones…", servidor)
	var r := await _pide(_url("/actualizaciones/manifest.json"))
	if r.error != "":
		_sin_servidor(r.error)
		return
	var manifest = JSON.parse_string(r.cuerpo)
	if typeof(manifest) != TYPE_DICTIONARY or not manifest.has("archivos"):
		_sin_servidor("respuesta rara del servidor")
		return

	var motor := _version_motor()
	if str(manifest.get("motor", motor)) != motor:
		_error("Esta versión del juego necesita un lanzador nuevo (Godot %s, tienes %s).\nPide el OpenVoid.exe actualizado." % [manifest.get("motor"), motor])
		return

	var archivos: Array = manifest["archivos"]
	var pendientes: Array = []
	for a in archivos:
		var nombre := str(a.get("nombre", ""))
		if nombre == "" or nombre.contains("/") or nombre.contains("\\"):
			continue
		var ruta := dir_juego.path_join(nombre)
		if local.get("archivos", {}).get(nombre, "") == a.get("sha256") and FileAccess.file_exists(ruta):
			continue
		pendientes.append(a)

	var i := 0
	for a in pendientes:
		i += 1
		var nombre := str(a["nombre"])
		var ruta := dir_juego.path_join(nombre)
		var parte := ruta + ".part"
		_estado("Descargando actualización %d de %d (versión %s)" % [i, pendientes.size(), str(int(manifest.get("version", 0)))], nombre)
		# Si un .part de otra version se quedo a medias, no sirve.
		if local.get("parciales", {}).get(nombre, "") != a.get("sha256"):
			DirAccess.remove_absolute(parte)
			if not local.has("parciales"):
				local["parciales"] = {}
			local["parciales"][nombre] = a.get("sha256")
			_guarda_local()
		var fallo := await _baja(_url(str(a["url"])), parte, nombre, int(a.get("bytes", 0)))
		if fallo != "":
			_error("No se pudo bajar %s: %s\nLo descargado se conserva: al reintentar sigue desde ahí." % [nombre, fallo])
			return
		_estado("Comprobando %s…" % nombre, "")
		var sha := await _sha256(parte)
		if sha != str(a.get("sha256", "")):
			DirAccess.remove_absolute(parte)
			_error("%s llegó dañado. Vuelve a intentarlo." % nombre)
			return
		local.get("parciales", {}).erase(nombre)
		DirAccess.remove_absolute(ruta)
		var err := DirAccess.rename_absolute(parte, ruta)
		if err != OK:
			_error("No se pudo guardar %s (error %d). ¿Está el juego abierto?" % [nombre, err])
			return
		if not local.has("archivos"):
			local["archivos"] = {}
		local["archivos"][nombre] = sha
		_guarda_local()

	# Lo que ya no esta en el manifest sobra.
	var vigentes: Array = archivos.map(func(a): return str(a.get("nombre", "")))
	for nombre in local.get("archivos", {}).keys():
		if not vigentes.has(nombre):
			DirAccess.remove_absolute(dir_juego.path_join(nombre))
			local["archivos"].erase(nombre)
	local["version"] = int(manifest.get("version", 0))
	_guarda_local()

	var notas := str(manifest.get("notas", ""))
	_estado("Versión %s lista" % str(local["version"]), notas)
	barra.value = 100
	await get_tree().create_timer(0.6 if notas == "" else 2.5).timeout
	_arranca()


func _sin_servidor(motivo: String) -> void:
	if _hay_instalado():
		_estado("Sin conexión con el servidor de actualizaciones", "Arrancando la versión %s que ya tienes (%s)" % [str(int(local.get("version", 0))), motivo])
		await get_tree().create_timer(2.5).timeout
		_arranca()
	else:
		_error("No se pudo contactar con %s\n%s" % [servidor, motivo])


## Las plantillas release de Godot no aceptan `--main-pack` (abortan sin
## abrir ventana). Se usa lo que si hacen siempre: un exe carga el .pck que
## tiene al lado con su mismo nombre. El exe del lanzador va sin pck
## embebido, asi que una copia suya junto a `OpenVoidJuego.pck` es el juego.
func _arranca() -> void:
	var exe := dir_juego.path_join(EXE_JUEGO)
	var pck := dir_juego.path_join(EXE_JUEGO.get_basename() + ".pck")
	var propio := OS.get_executable_path()
	for viejo in EXE_VIEJOS:
		if FileAccess.file_exists(dir_juego.path_join(viejo)):
			DirAccess.remove_absolute(dir_juego.path_join(viejo))
	if not FileAccess.file_exists(exe) or _bytes(exe) != _bytes(propio) \
			or FileAccess.get_modified_time(exe) < FileAccess.get_modified_time(propio):
		_estado("Preparando el juego…", "")
		await get_tree().process_frame
		var err := DirAccess.copy_absolute(propio, exe)
		if err != OK and not FileAccess.file_exists(exe):
			_error("No se pudo preparar el juego (error %d)." % err)
			return
	var err := DirAccess.copy_absolute(dir_juego.path_join(PRINCIPAL), pck)
	if err != OK:
		_error("No se pudo preparar el juego (error %d). ¿Está ya abierto?" % err)
		return
	var args := PackedStringArray(["--", "--servidor=" + ("wss://" if seguro else "ws://") + servidor])
	if FileAccess.file_exists(dir_juego.path_join(ASSETS)):
		args.append("--assets=" + dir_juego.path_join(ASSETS))
	var pid := OS.create_process(exe, args)
	if pid <= 0:
		_error("No se pudo arrancar el juego.")
		return
	get_tree().quit()


static func _bytes(ruta: String) -> int:
	var f := FileAccess.open(ruta, FileAccess.READ)
	return f.get_length() if f else -1


# ------------------------------------------------------------------
#  Red y disco
# ------------------------------------------------------------------

## GET a `url`, en memoria (solo para el manifest). Corta si pasan `espera`
## segundos sin llegar ningun byte. Devuelve {error, cuerpo}; error vacio si
## todo fue bien.
func _pide(url: String, espera: float = ESPERA_MANIFEST) -> Dictionary:
	var err := http.request(url)
	if err != OK:
		return {"error": "error %d al pedir %s" % [err, url], "cuerpo": ""}
	_espera = espera
	_ult_bytes = -1
	_ult_cambio = Time.get_ticks_msec()
	_esperando = true
	var res: Dictionary = await _fin_peticion
	var resultado: int = res.resultado
	var codigo: int = res.codigo
	if resultado == HTTPRequest.RESULT_TIMEOUT:
		return {"error": "el servidor no contesta", "cuerpo": ""}
	if resultado != HTTPRequest.RESULT_SUCCESS:
		return {"error": "sin respuesta (%d)" % resultado, "cuerpo": ""}
	if codigo != 200:
		return {"error": "el servidor respondió %d" % codigo, "cuerpo": ""}
	var cuerpo: PackedByteArray = res.cuerpo
	return {"error": "", "cuerpo": cuerpo.get_string_from_utf8()}


func _al_completar(resultado: int, codigo: int, _cabeceras: PackedStringArray, cuerpo: PackedByteArray) -> void:
	_termina({"resultado": resultado, "codigo": codigo, "cuerpo": cuerpo})


func _termina(res: Dictionary) -> void:
	if not _esperando:
		return
	_esperando = false
	_fin_peticion.emit(res)


## Baja `url` a `parte` reanudando: cada intento pide con Range solo lo que
## falta y lo escribe directamente al final del .part, asi que un corte no
## pierde lo ya bajado (HTTPRequest borra el archivo si la conexion se cae;
## por eso aqui va HTTPClient a mano). Reintenta solo mientras avance.
## Devuelve "" si el .part esta completo, o el motivo del fallo.
func _baja(url: String, parte: String, nombre: String, total: int) -> String:
	var en_balde := 0
	var ultimo := ""
	_total = total
	while en_balde < INTENTOS_EN_BALDE:
		var tiene := _bytes(parte) if FileAccess.file_exists(parte) else 0
		if total > 0 and tiene > total:
			DirAccess.remove_absolute(parte)   # mas grande de lo que toca: empezar de cero
			tiene = 0
		if total > 0 and tiene == total:
			return ""
		descargando = nombre
		_bajado = tiene
		var r := await _baja_trozo(url, parte, tiene)
		descargando = ""
		var ahora := _bytes(parte) if FileAccess.file_exists(parte) else 0
		if r == "" and (total <= 0 or ahora == total):
			return ""
		ultimo = r if r != "" else "llegó incompleto"
		en_balde = 0 if ahora > tiene else en_balde + 1
		_estado("Se cortó la descarga de %s (%s). Reanudando…" % [nombre, ultimo], "%s / %s" % [_mb(ahora), _mb(total)])
		await get_tree().create_timer(2.0).timeout
	return ultimo


## Un intento: GET con `Range: bytes=desde-` y lo que llegue, al .part.
## Devuelve "" si el servidor mando el cuerpo entero, o el motivo del corte.
func _baja_trozo(url: String, parte: String, desde: int) -> String:
	var u := _parte_url(url)
	var c := HTTPClient.new()
	c.read_chunk_size = 1024 * 1024
	if c.connect_to_host(u.host, u.puerto, TLSOptions.client() if u.tls else null) != OK:
		return "no se pudo conectar"
	var limite := Time.get_ticks_msec() + int(ESPERA_DESCARGA * 1000)
	while c.get_status() in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
		c.poll()
		if Time.get_ticks_msec() > limite:
			return "el servidor no contesta"
		await get_tree().process_frame
	if c.get_status() != HTTPClient.STATUS_CONNECTED:
		return "no se pudo conectar (%d)" % c.get_status()
	var cabeceras := PackedStringArray()
	if desde > 0:
		cabeceras.append("Range: bytes=%d-" % desde)
	if c.request(HTTPClient.METHOD_GET, u.ruta, cabeceras) != OK:
		return "no se pudo pedir el archivo"
	while c.get_status() == HTTPClient.STATUS_REQUESTING:
		c.poll()
		if Time.get_ticks_msec() > limite:
			return "el servidor no contesta"
		await get_tree().process_frame
	if not c.has_response():
		return "conexión cortada (%d)" % c.get_status()
	var codigo := c.get_response_code()
	var f: FileAccess
	if codigo == 206 and desde > 0:
		f = FileAccess.open(parte, FileAccess.READ_WRITE)
		if f:
			f.seek(desde)
	elif codigo == 200:
		f = FileAccess.open(parte, FileAccess.WRITE)   # el servidor no reanuda: desde cero
		_bajado = 0
	elif codigo == 416:
		DirAccess.remove_absolute(parte)   # el .part no cuadra con el archivo del servidor
		return "hay que empezar de cero"
	else:
		return "el servidor respondió %d" % codigo
	if f == null:
		return "no se pudo escribir %s" % parte.get_file()
	var ultimo_dato := Time.get_ticks_msec()
	var fallo := ""
	while c.get_status() == HTTPClient.STATUS_BODY:
		# Varios trozos por frame: a 60 fps y un trozo por frame no pasaria de
		# 60 MB/s, y sin tope de tiempo la ventana se quedaria congelada.
		var fin_frame := Time.get_ticks_msec() + 25
		var llego := false
		while c.get_status() == HTTPClient.STATUS_BODY and Time.get_ticks_msec() < fin_frame:
			c.poll()
			var trozo := c.read_response_body_chunk()
			if trozo.is_empty():
				break
			f.store_buffer(trozo)
			_bajado += trozo.size()
			llego = true
		if llego:
			ultimo_dato = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - ultimo_dato > ESPERA_DESCARGA * 1000.0:
			fallo = "el servidor dejó de enviar datos"
			break
		await get_tree().process_frame
	f.close()
	if fallo == "" and c.get_status() != HTTPClient.STATUS_CONNECTED and c.get_status() != HTTPClient.STATUS_DISCONNECTED:
		fallo = "conexión cortada (%d)" % c.get_status()
	c.close()
	return fallo


## "http://host:puerto/ruta" -> {host, puerto, ruta}
static func _parte_url(url: String) -> Dictionary:
	var tls := url.begins_with("https://")
	var resto := url.trim_prefix("https://").trim_prefix("http://")
	var barra_i := resto.find("/")
	var hostpuerto := resto if barra_i < 0 else resto.substr(0, barra_i)
	var ruta := "/" if barra_i < 0 else resto.substr(barra_i)
	var puerto := 443 if tls else 80
	var dos := hostpuerto.rfind(":")
	if dos >= 0:
		puerto = int(hostpuerto.substr(dos + 1))
		hostpuerto = hostpuerto.substr(0, dos)
	return {"host": hostpuerto, "puerto": puerto, "ruta": ruta, "tls": tls}


func _url(ruta: String) -> String:
	if ruta.begins_with("http://") or ruta.begins_with("https://"):
		return ruta
	return ("https://" if seguro else "http://") + servidor + ruta


## sha256 de un archivo grande, a trozos y cediendo frames para no congelar la ventana.
func _sha256(ruta: String) -> String:
	var f := FileAccess.open(ruta, FileAccess.READ)
	if f == null:
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var total := f.get_length()
	while f.get_position() < total:
		ctx.update(f.get_buffer(TROZO_HASH))
		barra.value = 100.0 * f.get_position() / max(total, 1)
		await get_tree().process_frame
	f.close()   # si no, Windows no deja renombrar el .part
	return ctx.finish().hex_encode()


func _lee_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(OS.get_executable_path().get_base_dir().path_join("lanzador.cfg")) == OK \
			or cfg.load("res://lanzador.cfg") == OK:
		servidor = str(cfg.get_value("lanzador", "servidor", SERVIDOR_POR_DEFECTO))
	seguro = servidor.begins_with("https://") or servidor.begins_with("wss://")
	servidor = servidor.trim_prefix("wss://").trim_prefix("https://").trim_prefix("ws://").trim_prefix("http://").trim_suffix("/")


func _lee_local() -> void:
	var f := FileAccess.open(dir_juego.path_join("version.json"), FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			local = d


func _guarda_local() -> void:
	var f := FileAccess.open(dir_juego.path_join("version.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(local, "\t"))


func _hay_instalado() -> bool:
	return local.get("archivos", {}).has(PRINCIPAL) and FileAccess.file_exists(dir_juego.path_join(PRINCIPAL))


func _version_motor() -> String:
	var v := Engine.get_version_info()
	# Desde el 13/10/2026 el juego va en un Godot compilado en DOBLE
	# precision (posiciones exactas lejos del centro: sin ella la cabina
	# temblaba). Un lanzador de precision simple no debe arrancarlo.
	var precision := "-double" if OS.has_feature("double") else ""
	return "%d.%d.%d%s" % [v.major, v.minor, v.patch, precision]


static func _mb(bytes: int) -> String:
	return "%.1f MB" % (bytes / 1048576.0)


# ------------------------------------------------------------------
#  Ventana
# ------------------------------------------------------------------

func _monta_ui() -> void:
	var fondo := ColorRect.new()
	fondo.color = Color(0.03, 0.05, 0.09)
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fondo)

	var caja := VBoxContainer.new()
	caja.set_anchors_preset(Control.PRESET_FULL_RECT)
	caja.offset_left = 40
	caja.offset_right = -40
	caja.offset_top = 40
	caja.offset_bottom = -40
	caja.add_theme_constant_override("separation", 14)
	add_child(caja)

	var titulo := Label.new()
	titulo.text = "OPEN VOID · BETA"
	titulo.add_theme_font_size_override("font_size", 30)
	titulo.add_theme_color_override("font_color", Color(0.45, 0.85, 1.0))
	caja.add_child(titulo)

	var hueco := Control.new()
	hueco.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caja.add_child(hueco)

	etiqueta = Label.new()
	etiqueta.add_theme_font_size_override("font_size", 16)
	etiqueta.autowrap_mode = TextServer.AUTOWRAP_WORD
	caja.add_child(etiqueta)

	barra = ProgressBar.new()
	barra.custom_minimum_size = Vector2(0, 18)
	barra.show_percentage = false
	caja.add_child(barra)

	detalle = Label.new()
	detalle.add_theme_font_size_override("font_size", 12)
	detalle.add_theme_color_override("font_color", Color(0.6, 0.7, 0.8))
	detalle.autowrap_mode = TextServer.AUTOWRAP_WORD
	caja.add_child(detalle)

	boton = Button.new()
	boton.text = "Reintentar"
	boton.visible = false
	boton.size_flags_horizontal = Control.SIZE_SHRINK_END
	boton.pressed.connect(_actualiza)
	caja.add_child(boton)


func _estado(texto: String, sub: String) -> void:
	print("[Lanzador] ", texto, " | ", sub)
	etiqueta.text = texto
	etiqueta.remove_theme_color_override("font_color")
	detalle.text = sub


func _error(texto: String) -> void:
	printerr("[Lanzador] ", texto)
	etiqueta.text = texto
	etiqueta.add_theme_color_override("font_color", Color(1.0, 0.5, 0.45))
	detalle.text = ""
	boton.visible = true
