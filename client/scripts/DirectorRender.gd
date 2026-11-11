extends Node

# ============================================================
#  RENDER DE ANIMATICAS A CALIDAD PERFECTA (fase 4 del modo director)
#
#  Desde el panel del director, "Renderizar" guarda la animatica y lanza OTRO
#  proceso del juego a paso fijo (--fixed-fps) que la rueda y guarda cada
#  fotograma en PNG a la resolucion pedida (RodajeRender.gd cuenta lo que hace
#  ese proceso). La partida del admin sigue abierta: el otro proceso entra al
#  servidor como su sesion de rodaje.
#
#  Mientras rueda, aqui se lee su estado (estado.json) para enseñar el
#  progreso. Al acabar, con su marcas.json, ffmpeg monta el MP4 (H.264,
#  calidad alta) con las voces en off en su segundo, y se borran los PNG
#  (pueden ser gigas).
#  Sin ffmpeg en el PATH, se quedan los PNG y se avisa.
# ============================================================

const C := preload("res://scripts/AnimaticaCurva.gd")
const RESOLUCIONES := [["1280 × 720", "1280x720"], ["1920 × 1080", "1920x1080"], ["2560 × 1440", "2560x1440"], ["3840 × 2160 (4K)", "3840x2160"]]
# Lo que no se pasa al proceso de rodaje: lo del editor y lo que se le pone nuevo.
const FUERA := ["--remote-debug", "--editor-pid", "--position", "--resolution", "--write-movie", "--fixed-fps", "--debug-server",
	"--script", "-s"]

var pid := -1
var nombre := ""
var carpeta := ""
var fps := 60
var estado_texto := ""
var mp4 := ""
var conservar_png := false
var _reloj := 0.0
var al_cambiar: Callable = Callable()


func carpeta_de(n: String) -> String:
	return "user://animaticas/render/" + n


func rodando() -> bool:
	return pid > 0 and OS.is_process_running(pid)


# usuario: los argumentos del juego (tras "--") de esta partida. Se pasan tal cual menos
# los del rodaje y el servidor, que van nuevos: en la beta llega ahi --assets=<ruta>, y
# sin el el rodaje arranca sin modelos y no llega ni a empezar.
static func argumentos(base: Array, p_fps: int, res: String, p_nombre: String, servidor: String, usuario: Array = []) -> Array:
	var out: Array = []
	var salta := false
	for a in base:
		if salta:
			salta = false
			continue
		var tiene_valor := false
		var fuera := false
		for f in FUERA:
			if str(a) == f:
				fuera = true
				tiene_valor = true
			elif str(a).begins_with(f + "="):
				fuera = true
		if fuera:
			salta = tiene_valor
			continue
		out.append(str(a))
	out += ["--fixed-fps", str(p_fps), "--", "--rodaje=" + p_nombre, "--rodaje_res=" + res, "--rodaje_fps=" + str(p_fps)]
	if servidor != "":
		out.append("--servidor=" + servidor)
	for a in usuario:
		var s := str(a)
		if not s.begins_with("--rodaje") and not (servidor != "" and s.begins_with("--servidor=")):
			out.append(s)
	return out


# Lanza el render. "" si ha ido bien, o el motivo.
func lanza(p_nombre: String, p_fps: int, res: String) -> String:
	if rodando():
		return "Ya hay un render en marcha"
	nombre = p_nombre
	fps = p_fps
	carpeta = carpeta_de(nombre)
	DirAccess.make_dir_recursive_absolute(carpeta)
	for f in DirAccess.get_files_at(carpeta):
		if f.ends_with(".png") or f.ends_with(".wav") or f == "marcas.json" or f == "estado.json":
			DirAccess.remove_absolute(carpeta + "/" + f)
	var red := get_node_or_null("/root/NetworkManager")
	var servidor := str(red.server_url) if red else ""
	# El token de ESTA sesion, para que el rodaje se presente como ella. En un archivo (que
	# el otro proceso lee y borra) y no en la linea de ordenes, que se ve en la lista de procesos.
	var f := FileAccess.open(carpeta + "/sesion.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"token": str(red.piloto_token) if red else ""}))
	f.close()
	var args := argumentos(OS.get_cmdline_args(), fps, res, nombre, servidor, Array(OS.get_cmdline_user_args()))
	# Bancos: NAVES_RODAJE_EXE rueda con otro ejecutable (la plantilla release de la beta, con
	# su .pck al lado) y NAVES_RODAJE_ARGS le añade argumentos del juego separados por | (--assets=...).
	var exe := OS.get_executable_path()
	if OS.get_environment("NAVES_RODAJE_EXE") != "":
		exe = OS.get_environment("NAVES_RODAJE_EXE")
		args = argumentos([], fps, res, nombre, servidor, Array(OS.get_environment("NAVES_RODAJE_ARGS").split("|", false)))
		# Un .cmd (para guardar lo que escribe el proceso): lo arranca cmd.exe.
		if exe.ends_with(".cmd") or exe.ends_with(".bat"):
			args = ["/c", exe] + args
			exe = OS.get_environment("ComSpec") if OS.get_environment("ComSpec") != "" else "cmd.exe"
	pid = OS.create_process(exe, args)
	if pid <= 0:
		return "No se pudo lanzar el proceso de render"
	mp4 = ""
	estado_texto = "Arrancando el render…"
	set_process(true)
	return ""


func _ready() -> void:
	set_process(false)


func _process(delta: float) -> void:
	_reloj -= delta
	if _reloj > 0.0:
		return
	_reloj = 0.5
	var est := _lee(carpeta + "/estado.json")
	if rodando():
		match str(est.get("fase", "")):
			"rodando":
				estado_texto = "🎞 Rodando: %d %%" % int(float(est.get("hecho", 0.0)) * 100.0)
			"":
				estado_texto = "Arrancando el render…"
			_:
				estado_texto = "🎞 " + str(est.get("fase", "")).capitalize()
		_avisa()
		return
	set_process(false)
	pid = -1
	if str(est.get("fase", "")) == "error":
		estado_texto = "❌ " + str(est.get("motivo", "El render falló"))
		_avisa()
		return
	var marcas := _lee(carpeta + "/marcas.json")
	if marcas.is_empty():
		estado_texto = "❌ El render se cerró sin terminar"
		_avisa()
		return
	estado_texto = "Montando el vídeo…"
	_avisa()
	var r := monta(marcas)
	estado_texto = ("✅ Vídeo listo: " + r) if r.ends_with(".mp4") else ("⚠ " + r)
	if r.ends_with(".mp4"):
		mp4 = r
	_avisa()


func _avisa() -> void:
	if al_cambiar.is_valid():
		al_cambiar.call(estado_texto)


static func _lee(ruta: String) -> Dictionary:
	if not FileAccess.file_exists(ruta):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(ruta))
	return d if d is Dictionary else {}


# Monta el MP4. Devuelve su ruta, o el motivo si no se pudo.
func monta(marcas: Dictionary) -> String:
	var n_frames := int(marcas.get("fotogramas", 0))
	var dir_abs := ProjectSettings.globalize_path(carpeta)
	if n_frames <= 0 or not FileAccess.file_exists("%s/f%08d.png" % [carpeta, n_frames - 1]):
		return "Faltan fotogramas del render"
	var salida := "%s/%s.mp4" % [dir_abs, nombre]
	var args := ["-y", "-loglevel", "error", "-framerate", str(fps), "-start_number", "0", "-i", dir_abs + "/f%08d.png"]
	var voces: Array = marcas.get("voces", [])
	var filtro := ""
	for i in range(voces.size()):
		args += ["-i", str(voces[i]["archivo"])]
		var ms := int(float(voces[i]["t"]) * 1000.0)
		filtro += "[%d:a]adelay=%d|%d[v%d];" % [i + 1, ms, ms, i]
	if not voces.is_empty():
		for i in range(voces.size()):
			filtro += "[v%d]" % i
		filtro += "amix=inputs=%d:normalize=0,apad[a]" % voces.size()
		args += ["-filter_complex", filtro, "-map", "0:v", "-map", "[a]", "-c:a", "aac", "-b:a", "192k"]
	args += ["-frames:v", str(n_frames), "-c:v", "libx264", "-preset", "slow", "-crf", "16", "-pix_fmt", "yuv420p", "-movflags", "+faststart", salida]
	var log := []
	var cod := OS.execute("ffmpeg", args, log, true)
	if cod != 0:
		return "ffmpeg no está o falló (%d): los fotogramas siguen en %s" % [cod, dir_abs]
	if not conservar_png:
		for f in DirAccess.get_files_at(carpeta):
			if f.ends_with(".png") or f.ends_with(".wav"):
				DirAccess.remove_absolute(carpeta + "/" + f)
	return salida
