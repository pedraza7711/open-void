extends Node

# ============================================================
#  RODAJE: EL PROCESO QUE RENDERIZA UNA ANIMATICA
#
#  Fase 4 del modo director. DirectorRender.gd (en la partida del admin)
#  lanza OTRO proceso del juego a paso fijo:
#
#      <juego> --fixed-fps 60 -- --rodaje=<animatica> --rodaje_res=1920x1080
#              --rodaje_fps=60 --servidor=<url>
#
#  Con --fixed-fps el motor avanza exactamente 1/fps por fotograma aunque
#  dibujar cada uno tarde mucho mas (nubes, agua, particulas y todo lo
#  nuestro van a paso fijo): calidad perfecta, sin tirones. Se dibuja a la
#  resolucion pedida aunque la ventana sea menor (escala de contenido
#  "viewport"), y cada fotograma de la animatica se guarda en PNG desde aqui.
#  El grabador de Godot (--write-movie) NO sirve: graba al tamaño con que
#  arranca la ventana (el del proyecto, 1280x720) y no hay forma de
#  cambiarlo. Este nodo, que solo existe en ese proceso:
#
#    1. Entra al servidor como SESION DE RODAJE (c_rodaje) con el token del
#       admin: espectador de su sistema, sin expulsarle ni tener nave.
#    2. Espera a que este el mundo y la nave del admin, carga la animatica y
#       entra en el modo foto con el director. Los actores "yo" de las tomas
#       se copian de la nave del admin (es otro jugador en este proceso), y
#       el resto de naves y pilotos en vivo se esconden: solo sale lo grabado.
#    3. Precalienta: pone la camara al principio de cada plano un rato para
#       que se cargue el terreno y la ciudad de alli. Y durante todo el rodaje
#       el terreno va en modo rodaje (PlanetSurface.rodaje): el parche, la
#       siembra y el pasto se esperan en el mismo fotograma, nada llega tarde.
#    4. Rueda: guarda f00000000.png, f00000001.png... (uno por fotograma de la
#       animatica, en hilos para no esperar al disco). Al acabar, apunta en
#       marcas.json cuantos y las voces, y se cierra.
#
#  El sonido del juego se silencia: la banda sonora (las voces del F5, y la
#  musica si la hay) la monta ffmpeg despues, al segundo exacto.
# ============================================================

const C := preload("res://scripts/AnimaticaCurva.gd")
const PS := preload("res://scripts/PlanetSurface.gd")
const PRECALIENTA_S := 2.0

var nombre := ""
var carpeta := ""
var _main: Node = null
var _nave_admin := ""
var _fase := "conectando"
var _t := 0.0


# El token de la sesion del admin que lanzo el render (DirectorRender lo deja en un archivo,
# que se borra al leerlo); si no esta, el guardado del piloto.
func _token(red: Node) -> String:
	var ruta := carpeta + "/sesion.json"
	if FileAccess.file_exists(ruta):
		var d = JSON.parse_string(FileAccess.get_file_as_string(ruta))
		DirAccess.remove_absolute(ruta)
		if d is Dictionary and str(d.get("token", "")).length() >= 8:
			return str(d["token"])
	return str(red.piloto_token)


# Las imagenes por segundo del video (-- --rodaje_fps=60).
static func fps_pedido() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rodaje_fps="):
			return clampi(int(a.trim_prefix("--rodaje_fps=")), 12, 120)
	return 60


static func nombre_pedido() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rodaje="):
			return a.trim_prefix("--rodaje=")
	return ""


func setup(main: Node, p_nombre: String) -> void:
	_main = main
	nombre = p_nombre
	carpeta = "user://animaticas/render/" + nombre


# La resolucion del video (-- --rodaje_res=1920x1080), o (0, 0). Va como argumento del
# juego: los del motor (--resolution) no siempre se ven desde aqui.
static func resolucion_pedida() -> Vector2i:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rodaje_res=") and a.contains("x"):
			var p := a.trim_prefix("--rodaje_res=").split("x")
			return Vector2i(int(p[0]), int(p[1]))
	return Vector2i.ZERO


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(carpeta)
	# Sin foco: una tecla pulsada sin querer en esta ventana (la P de la foto...) saldria en el video.
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	ModoFoto.sin_mandos = true
	AudioServer.set_bus_mute(0, true)
	PS.rodaje = true
	PS.reloj_rodaje = 0.0
	# La ventana no puede ser mayor que la pantalla (un 4K en una de 1080 se queda en
	# 1080, o menos), y el grabador graba lo que se dibuja. Se dibuja a la resolucion
	# pedida y la ventana solo lo enseña escalado.
	var res := resolucion_pedida()
	if res.x > 0 and res.y > 0:
		var w := get_window()
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		w.content_scale_size = res
		w.size = res
		print("[Rodaje] dibujando a %s (ventana %s)" % [res, w.size])
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		red.rodaje_respuesta.connect(_al_rodaje)
	_estado("conectando")


func _estado(texto: String, extra: Dictionary = {}) -> void:
	var d := {"fase": texto, "t": Time.get_unix_time_from_system()}
	d.merge(extra)
	var f := FileAccess.open(carpeta + "/estado.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
		f.close()


func _falla(motivo: String) -> void:
	push_warning("[Rodaje] " + motivo)
	_estado("error", {"motivo": motivo})
	get_tree().quit(1)


func _al_rodaje(info: Dictionary) -> void:
	if not bool(info.get("ok", false)):
		_falla("El servidor no da la sesión de rodaje: " + str(info.get("motivo", "")) + " (¿sigue abierta la partida del admin?)")
		return
	_nave_admin = str(info.get("naveId", ""))
	var red := get_node_or_null("/root/NetworkManager")
	red.es_admin = true
	_fase = "esperando_mundo"
	_t = 0.0
	_estado("cargando el mundo")


func _process(delta: float) -> void:
	_t += delta
	# El reloj de los fundidos del terreno: el del motor (paso fijo), no el de la pared.
	PS.reloj_rodaje += delta
	var red := get_node_or_null("/root/NetworkManager")
	match _fase:
		"conectando":
			if red and red.is_connected_to_host:
				red.send_json({"type": "c_rodaje", "token": _token(red)})
				_fase = "pidiendo"
				_t = 0.0
			elif _t > 30.0:
				_falla("No se pudo conectar con el servidor")
		"pidiendo":
			if _t > 20.0:
				_falla("El servidor no contesta a la sesión de rodaje")
		"esperando_mundo":
			var listo: bool = _main != null and _main.active_ships.has(_nave_admin) and is_instance_valid(_main.active_ships[_nave_admin])
			if listo and _t > 4.0:
				_empieza()
			elif _t > 60.0:
				_falla("No llega el mundo del admin")
		"precalentando", "rodando":
			_esconde_extras()


func _director() -> Node:
	var foto := _main.get_node_or_null("ModoFoto") if _main else null
	return foto.director if foto else null


func _empieza() -> void:
	var foto: Node = _main.get_node("ModoFoto")
	var dir: Node = foto.director
	if get_viewport().get_camera_3d() == null:
		var cam := Camera3D.new()
		_main.add_child(cam)
		cam.global_position = (_main.active_ships[_nave_admin] as Node3D).global_position + Vector3(0, 50, 0)
		cam.make_current()
	foto._entra()
	if not dir.carga(nombre):
		_falla("No existe la animática " + nombre)
		return
	dir.tomas.alias = {"yo_nave": _nave_admin, "yo_piloto": _nave_admin}
	dir.mostrar_reloj = false
	dir.aplica_escenario()
	dir._panel.visible = false
	foto.interfaz_visible(false)
	_fase = "precalentando"
	_estado("precalentando")
	await _precalienta(dir)
	# La linea de tiempo del director avanza 1/fps exacto por fotograma (el motor, con
	# --fixed-fps, tambien, salvo algun redondeo suelto).
	var fps := fps_pedido()
	dir.paso_fijo = 1.0 / fps
	_fase = "rodando"
	var total := C.duracion_total(dir.animatica)
	var n_total := int(round(total * fps))
	var tareas: Array = []
	dir.reproduce_todo()
	# Cada fotograma dibujado es uno del video: el 0 es el instante 0. Se guarda en un hilo.
	for k in range(n_total):
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var ruta := ProjectSettings.globalize_path("%s/f%08d.png" % [carpeta, k])
		tareas.append(WorkerThreadPool.add_task(func(): img.save_png(ruta)))
		if k % 10 == 0:
			_estado("rodando", {"hecho": float(k) / maxf(n_total, 1)})
	for id in tareas:
		WorkerThreadPool.wait_for_task_completion(id)
	dir.para()
	var voces: Array = []
	var acum := 0.0
	for p in dir.animatica["planos"]:
		var v: Dictionary = p.get("montaje", {}).get("voz", {})
		if str(v.get("archivo", "")) != "" and FileAccess.file_exists(str(v["archivo"])):
			voces.append({"archivo": ProjectSettings.globalize_path(str(v["archivo"])), "t": acum + float(v.get("desde", 0.0))})
		acum += C.duracion(p)
	var marcas := {"fotogramas": n_total, "fps": fps, "duracion": total, "voces": voces,
		"tamano": [get_viewport().get_texture().get_width(), get_viewport().get_texture().get_height()]}
	var f := FileAccess.open(carpeta + "/marcas.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(marcas, " "))
	f.close()
	_estado("hecho", marcas)
	get_tree().quit(0)


# Cada plano, un rato en su primer instante: que se cargue lo de alli.
func _precalienta(dir: Node) -> void:
	var planos: Array = dir.animatica["planos"]
	for i in range(planos.size()):
		dir.pon_escena(dir.inicio_plano(i))
		var p: Dictionary = planos[i]
		var e := C.evalua_plano(p, 0.0)
		var m = dir.marco(p)
		if m != null and not e.is_empty():
			dir._foto.pon_camara((m as Transform3D) * (e["xf"] as Transform3D), float(e["fov"]), e)
		var hasta := Time.get_ticks_msec() + int(PRECALIENTA_S * 1000.0)
		while Time.get_ticks_msec() < hasta:
			await RenderingServer.frame_post_draw
	dir.pon_escena(0.0)


# Solo sale lo grabado: las naves y pilotos en vivo que no son de una toma, fuera.
func _esconde_extras() -> void:
	if _main == null:
		return
	var dir := _director()
	var fuentes := {}
	if dir:
		for t in dir.animatica.get("tomas", []):
			for id in t.get("actores", {}):
				var n = dir.tomas.fuente(str(id))
				if n:
					fuentes[n] = true
	for id in _main.active_ships:
		var n = _main.active_ships[id]
		if not is_instance_valid(n) or not (str(n.get("entity_type")) in ["ship", "npc"]):
			continue
		if not fuentes.has(n) and (n as Node3D).visible:
			(n as Node3D).visible = false
