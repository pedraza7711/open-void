extends Node

# ============================================================
#  COLOCAR LA CASA DESDE ARRIBA (vista cenital)
#
#  Se entra desde el panel de vivienda ([V] → "Elegir el sitio desde
#  arriba"). Una camara mira el suelo en vertical alrededor del piloto y un
#  fantasma de la casa sigue al raton:
#
#    raton        mueve el fantasma sobre el terreno
#    rueda, Q/E   gira la casa (15°; con Mayus, 1°)
#    Ctrl+rueda, +/-   acerca o aleja la camara
#    WASD/flechas desplazan la camara (sin salir del alcance)
#    clic izq / Intro  fija el sitio y vuelve al panel
#    clic der / Esc    sale sin cambiar nada
#
#  Se ven la ZONA PLANA (lo que se allana, a la cota de la casa), el TALUD
#  (donde el allanado se funde con el relieve) y la puerta, y el ALCANCE
#  desde el piloto. Verde si el servidor lo aceptaria, rojo si no, con el
#  motivo.
#
#  NADA SE DECIDE AQUI: el color y la cota los dice el servidor contestando
#  a c_housing_preview con el punto elegido (NetworkManager.sitio_casa), con
#  la MISMA validacion que al reclamar. Este modo solo elige el punto y el
#  giro y se los deja al panel, que es quien reclama o muda.
# ============================================================

const VIVIENDA := preload("res://scripts/PlanetHousing.gd")
const TERRENO := preload("res://scripts/PlanetTerrain.gd")

# Distancia maxima del piloto al sitio, en metros (ajuste casa_alcance_colocar;
# el servidor rechaza mas lejos con 'demasiado_lejos').
const ALCANCE := 150.0
const ALTURA_INICIAL := 70.0
const ALTURA_MIN := 25.0
const ALTURA_MAX := 220.0
const FOV := 55.0
const PASO_GIRO := PI / 12.0
const PASO_GIRO_FINO := PI / 180.0
# Como mucho una consulta al servidor cada esto, y solo si algo cambio.
const INTERVALO_CONSULTA := 0.15

const COL_OK := Color(0.30, 0.95, 0.45)
const COL_MAL := Color(1.0, 0.32, 0.25)
const COL_ESPERA := Color(0.85, 0.85, 0.85)
const COL_ALCANCE := Color(1.0, 0.82, 0.25)

var fps_pilot: Node3D = null
var planet_node: Node3D = null
var main_manager: Node = null

var activo := false
var estilo := "basica"
var giro := 0.0
var altura := ALTURA_INICIAL

var _cam: Camera3D = null
var _cam_antes: Camera3D = null
var _centro := Vector3.UP          # punto de mira de la camara (direccion, coordenadas del planeta)
var _adelante := Vector3.FORWARD   # lo que queda arriba en la pantalla (tangente)
var _objetivo := Vector3.ZERO      # direccion elegida bajo el raton (ZERO = ninguna)
var _sitio_antes: Dictionary = {}
var _raton := Vector2.ZERO
var _sucio := true
var _reloj := 0.0
var _enviado: Dictionary = {}      # lo ultimo consultado: {dir, giro}
var _respuesta: Dictionary = {}    # la respuesta del servidor a eso, o {}

var _fantasma: Node3D = null
var _fantasma_estilo := ""
var _mat_fantasma: StandardMaterial3D = null
var _anillos: MeshInstance3D = null
var _mat_lineas: StandardMaterial3D = null
var _capa: CanvasLayer = null
# Para los bancos: una posicion de pantalla en vez del raton (null = el raton).
var raton_forzado = null
var _ayuda: Label = null
var _estado: Label = null


func setup(p_pilot: Node3D, p_planet: Node3D, p_main: Node) -> void:
	fps_pilot = p_pilot
	planet_node = p_planet
	main_manager = p_main


func _ready() -> void:
	name = "ColocarCasa"
	add_to_group("colocar_casa")
	set_process(false)
	_red().housing_preview.connect(_al_preview)


func _exit_tree() -> void:
	if activo:
		_termina(false, false)


# El autoload por su ruta: nombrarlo rompe la compilacion en los bancos con --script.
func _red() -> Node:
	return get_node("/root/NetworkManager")


# --- Planeta ---

func _radio() -> float:
	return float(planet_node.get("planet_radius")) if planet_node and "planet_radius" in planet_node else 7000.0

func _centro_planeta() -> Vector3:
	return planet_node.global_position

func _pid() -> String:
	return str(planet_node.get("player_id")) if planet_node and "player_id" in planet_node else ""

# El suelo en `dir`, con las casas allanadas: lo mismo que pisa el piloto.
func _suelo(dir: Vector3) -> float:
	var R := _radio()
	var semilla := float(planet_node.get("terrain_seed")) if "terrain_seed" in planet_node else 0.0
	var mar := float(planet_node.get("sea_level")) if "sea_level" in planet_node else 0.0
	var r := TERRENO.surface_radius(dir, R, semilla, mar)
	return _red().nivela_casas(_red().get_allanados_for_planet(_pid()), dir, R, r)

func _dir_piloto() -> Vector3:
	return (fps_pilot.global_position - _centro_planeta()).normalized()

# Metros sobre la superficie entre dos direcciones.
func _metros(a: Vector3, b: Vector3) -> float:
	return acos(clampf(a.dot(b), -1.0, 1.0)) * _radio()


# --- Entrar y salir ---

# Lo abre el panel de vivienda con el estilo elegido.
func abre(p_estilo: String) -> void:
	if activo or fps_pilot == null or planet_node == null or not is_instance_valid(fps_pilot):
		return
	estilo = p_estilo
	_sitio_antes = _red().sitio_casa.duplicate()
	# Si ya habia un sitio elegido, se empieza alli y con su giro.
	if not _sitio_antes.is_empty():
		_centro = Vector3(float(_sitio_antes["nx"]), float(_sitio_antes["ny"]), float(_sitio_antes["nz"])).normalized()
		giro = float(_sitio_antes.get("giro", 0.0))
	else:
		_centro = _dir_piloto()
		# Con casa, se empieza con el giro que ya tiene (para mudarla igual de orientada).
		var mia: Dictionary = _red().mi_casa()
		if not mia.is_empty():
			giro = float(mia.get("giro", 0.0))
	# Arriba en pantalla, hacia donde mira el piloto.
	var mira := -fps_pilot.global_transform.basis.z
	_adelante = (mira - _centro * mira.dot(_centro))
	if _adelante.length_squared() < 0.0001:
		_adelante = _centro.cross(Vector3.RIGHT)
	_adelante = _adelante.normalized()
	altura = ALTURA_INICIAL
	activo = true
	_objetivo = _centro
	_sucio = true
	_respuesta = {}
	_enviado = {}
	if fps_pilot.get("quieto") != null:
		fps_pilot.quieto = true
	_cam_antes = get_viewport().get_camera_3d()
	_cam = Camera3D.new()
	_cam.name = "CamaraCenital"
	_cam.fov = FOV
	_cam.near = 0.5
	_cam.far = 30000.0
	add_child(_cam)
	_coloca_camara()
	_cam.make_current()
	_construye_ui()
	_construye_marcas()
	_libera_raton()
	set_process(true)


# `fijar`: deja el sitio elegido para el panel. Si no, se queda el de antes.
func _termina(fijar: bool, volver_al_panel := true) -> void:
	activo = false
	set_process(false)
	if fijar and _objetivo != Vector3.ZERO:
		_red().sitio_casa = {"nx": _objetivo.x, "ny": _objetivo.y, "nz": _objetivo.z, "giro": giro}
	else:
		_red().sitio_casa = _sitio_antes
	var sup = _superficie()
	if sup != null:
		sup.foco_forzado = null
	if is_instance_valid(_cam_antes):
		_cam_antes.make_current()
	if _cam:
		_cam.queue_free()
		_cam = null
	for n in [_fantasma, _anillos, _capa]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_fantasma = null
	_anillos = null
	_capa = null
	_fantasma_estilo = ""
	if fps_pilot != null and is_instance_valid(fps_pilot) and fps_pilot.get("quieto") != null:
		fps_pilot.quieto = false
	# Vuelta al panel, que reclama o muda con el sitio elegido.
	if volver_al_panel and main_manager and main_manager.get("housing_panel") and is_instance_valid(main_manager.housing_panel):
		var panel = main_manager.housing_panel
		if panel.has_method("vuelve_de_cenital"):
			panel.vuelve_de_cenital()


func _superficie() -> Node:
	if planet_node == null:
		return null
	var s = planet_node.get("planet_surface")
	return s if (s != null and is_instance_valid(s)) else null


func _libera_raton() -> void:
	if fps_pilot != null and fps_pilot.has_method("_capture_mouse"):
		fps_pilot._capture_mouse(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# --- Camara ---

func _coloca_camara() -> void:
	var C := _centro_planeta()
	var suelo := _suelo(_centro)
	var abajo := C + _centro * suelo
	var ojo := C + _centro * (suelo + altura)
	_cam.global_transform = Transform3D(Basis(), ojo).looking_at(abajo, _adelante)
	# El parche del terreno se arma a ras de suelo bajo la camara, no a su altura.
	var sup = _superficie()
	if sup != null:
		sup.foco_forzado = C + _centro * (suelo + 2.0)


# El punto del suelo bajo el raton: el rayo de la camara marchado contra el suelo.
func _rayo_suelo(pos: Vector2) -> Vector3:
	var o := _cam.project_ray_origin(pos)
	var d := _cam.project_ray_normal(pos)
	var C := _centro_planeta()
	var dentro := func(t: float) -> float:
		var p := o + d * t - C
		return p.length() - _suelo(p.normalized())
	var paso := 2.0
	var t := 0.0
	var antes: float = dentro.call(0.0)
	if antes <= 0.0:
		return Vector3.ZERO
	var tope := altura * 6.0 + 200.0
	while t < tope:
		var t2 := t + paso
		var v: float = dentro.call(t2)
		if v <= 0.0:
			var a := t
			var b := t2
			for _i in range(10):
				var m := (a + b) * 0.5
				if dentro.call(m) > 0.0:
					a = m
				else:
					b = m
			return (o + d * ((a + b) * 0.5) - C).normalized()
		t = t2
		paso = minf(paso * 1.15, 8.0)
	return Vector3.ZERO


# --- Bucle ---

func _process(delta: float) -> void:
	if not activo:
		return
	if fps_pilot == null or not is_instance_valid(fps_pilot) or planet_node == null or not is_instance_valid(planet_node):
		_termina(false)
		return
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		_libera_raton()
	_mueve_camara(delta)
	_coloca_camara()
	var pos_raton: Vector2 = raton_forzado if raton_forzado is Vector2 else get_viewport().get_mouse_position()
	var nuevo := _rayo_suelo(pos_raton)
	if nuevo != Vector3.ZERO and (_objetivo == Vector3.ZERO or _metros(nuevo, _objetivo) > 0.05):
		_objetivo = nuevo
		_sucio = true
	_reloj -= delta
	if _sucio and _reloj <= 0.0 and _objetivo != Vector3.ZERO:
		_consulta()
	_pinta()


func _mueve_camara(delta: float) -> void:
	var v := Vector2.ZERO
	if Teclas.pulsada(KEY_W) or Teclas.pulsada(KEY_UP):
		v.y += 1.0
	if Teclas.pulsada(KEY_S) or Teclas.pulsada(KEY_DOWN):
		v.y -= 1.0
	if Teclas.pulsada(KEY_D) or Teclas.pulsada(KEY_RIGHT):
		v.x += 1.0
	if Teclas.pulsada(KEY_A) or Teclas.pulsada(KEY_LEFT):
		v.x -= 1.0
	if v == Vector2.ZERO:
		return
	var derecha := _adelante.cross(_centro).normalized()
	var paso := (derecha * v.x + _adelante * v.y).normalized() * altura * 0.8 * delta
	var nuevo := (_centro * _radio() + paso).normalized()
	# Sin salir del alcance: la camara no tiene por que ir mas alla del ultimo sitio valido.
	if _metros(nuevo, _dir_piloto()) > Ajustes.f("casa_alcance_colocar", ALCANCE):
		return
	_centro = nuevo
	_adelante = (_adelante - _centro * _adelante.dot(_centro)).normalized()
	_sucio = true


func _consulta() -> void:
	_reloj = INTERVALO_CONSULTA
	_sucio = false
	_respuesta = {}
	if _metros(_objetivo, _dir_piloto()) > Ajustes.f("casa_alcance_colocar", ALCANCE):
		_respuesta = {"ok": false, "motivo": "demasiado_lejos", "propia": true}
		_enviado = {}
		return
	_enviado = {"dir": _objetivo, "giro": giro}
	_red().sitio_casa = {"nx": _objetivo.x, "ny": _objetivo.y, "nz": _objetivo.z, "giro": giro}
	_red().send_housing_preview(estilo)


func _al_preview(info: Dictionary) -> void:
	if not activo or _enviado.is_empty() or not bool(info.get("elegido", false)):
		return
	var d := Vector3(float(info.get("nx", 0.0)), float(info.get("ny", 0.0)), float(info.get("nz", 0.0)))
	# Solo la respuesta a lo ultimo que se pregunto: las viejas llegan tarde.
	if _metros(d, _enviado["dir"]) > 0.05 or absf(angle_difference(float(info.get("giro", 0.0)), float(_enviado["giro"]))) > 0.01:
		return
	_respuesta = info


func _input(event: InputEvent) -> void:
	if not activo:
		return
	var consumido := true
	if event is InputEventMouseButton and event.pressed:
		var fino := Teclas.pulsada(KEY_SHIFT)
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_confirma()
			MOUSE_BUTTON_RIGHT:
				_termina(false)
			MOUSE_BUTTON_WHEEL_UP:
				if event.ctrl_pressed:
					_zoom(0.85)
				else:
					_gira(PASO_GIRO_FINO if fino else PASO_GIRO)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.ctrl_pressed:
					_zoom(1.0 / 0.85)
				else:
					_gira(-(PASO_GIRO_FINO if fino else PASO_GIRO))
	elif event is InputEventKey and event.pressed:
		var fino: bool = event.shift_pressed
		match event.keycode:
			KEY_ESCAPE:
				_termina(false)
			KEY_ENTER, KEY_KP_ENTER:
				_confirma()
			KEY_Q:
				_gira(PASO_GIRO_FINO if fino else PASO_GIRO)
			KEY_E:
				_gira(-(PASO_GIRO_FINO if fino else PASO_GIRO))
			KEY_R:
				giro = 0.0
				_sucio = true
			KEY_PLUS, KEY_KP_ADD, KEY_EQUAL:
				_zoom(0.85)
			KEY_MINUS, KEY_KP_SUBTRACT:
				_zoom(1.0 / 0.85)
	elif event is InputEventMouseMotion:
		consumido = false
	if consumido:
		get_viewport().set_input_as_handled()


func _gira(a: float) -> void:
	giro = fposmod(giro + a, TAU)
	_sucio = true


func _zoom(f: float) -> void:
	altura = clampf(altura * f, ALTURA_MIN, ALTURA_MAX)


# Fija el sitio si el servidor dijo que vale; si no, avisa y se queda.
func _confirma() -> void:
	if _objetivo == Vector3.ZERO:
		return
	if _respuesta.is_empty() or _sucio:
		_aviso("Espera a que se compruebe el sitio…")
		return
	if not bool(_respuesta.get("ok", false)):
		_aviso(tr("Ese sitio no vale: ") + _motivo(str(_respuesta.get("motivo", ""))))
		return
	_termina(true)


func _motivo(m: String) -> String:
	if m == "demasiado_lejos":
		return "Demasiado lejos de ti: acércate o elige un sitio más cerca."
	var panel = main_manager.get("housing_panel") if main_manager else null
	if panel != null and panel.has_method("_motivo_legible"):
		return panel._motivo_legible(m)
	return m


var _aviso_t := 0.0
var _aviso_txt := ""

func _aviso(t: String) -> void:
	_aviso_txt = t
	_aviso_t = 2.5


# --- Lo que se ve ---

func _construye_ui() -> void:
	_capa = CanvasLayer.new()
	_capa.layer = 6
	add_child(_capa)
	var arriba := PanelContainer.new()
	arriba.anchor_left = 0.5
	arriba.anchor_right = 0.5
	arriba.offset_left = -330.0
	arriba.offset_right = 330.0
	arriba.offset_top = 14.0
	_capa.add_child(arriba)
	var caja := VBoxContainer.new()
	arriba.add_child(caja)
	var titulo := Label.new()
	titulo.text = "🏠 Elige el sitio de tu casa"
	titulo.add_theme_font_size_override("font_size", 20)
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caja.add_child(titulo)
	_ayuda = Label.new()
	_ayuda.text = "Ratón: mover · Rueda o Q/E: girar (Mayús: fino) · Ctrl+rueda o +/-: altura · WASD: desplazar\nClic izquierdo o Intro: fijar el sitio · Clic derecho o Esc: salir"
	_ayuda.add_theme_font_size_override("font_size", 13)
	_ayuda.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92))
	_ayuda.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caja.add_child(_ayuda)
	_estado = Label.new()
	_estado.add_theme_font_size_override("font_size", 17)
	_estado.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estado.custom_minimum_size = Vector2(640, 0)
	caja.add_child(_estado)


func _construye_marcas() -> void:
	_mat_lineas = StandardMaterial3D.new()
	_mat_lineas.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_lineas.vertex_color_use_as_albedo = true
	_mat_lineas.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_lineas.no_depth_test = true
	_mat_lineas.cull_mode = BaseMaterial3D.CULL_DISABLED
	_anillos = MeshInstance3D.new()
	_anillos.name = "MarcasCenital"
	_anillos.mesh = ImmediateMesh.new()
	_anillos.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_anillos.top_level = true
	add_child(_anillos)
	_mat_fantasma = StandardMaterial3D.new()
	_mat_fantasma.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_fantasma.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_fantasma.albedo_color = Color(COL_ESPERA, 0.5)


# El fantasma: la cascara del estilo (o una caja con las medidas de la basica) y
# una flecha en el suelo hacia la puerta.
func _crea_fantasma() -> void:
	if _fantasma != null and is_instance_valid(_fantasma):
		_fantasma.queue_free()
	_fantasma = Node3D.new()
	_fantasma.name = "FantasmaCasa"
	_fantasma.top_level = true
	add_child(_fantasma)
	_fantasma_estilo = estilo
	var ruta := "res://assets/casas/%s.glb" % estilo
	if estilo != "basica" and ResourceLoader.exists(ruta):
		var escena := load(ruta) as PackedScene
		if escena != null:
			_fantasma.add_child(escena.instantiate())
	# La parcela vacia (obra) no tiene casa que enseñar: bastan los anillos de la zona plana.
	if _fantasma.get_child_count() == 0 and estilo != "obra":
		var caja := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var alto := VIVIENDA.ALTO_PARED + VIVIENDA.TECHO_GROSOR
		bm.size = Vector3(VIVIENDA.ANCHO, alto, VIVIENDA.FONDO)
		caja.mesh = bm
		caja.position = Vector3(0.0, alto * 0.5, 0.0)
		_fantasma.add_child(caja)
	_aplica_material(_fantasma)


func _aplica_material(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).material_override = _mat_fantasma
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if n is CollisionObject3D:
		(n as CollisionObject3D).collision_layer = 0
		(n as CollisionObject3D).collision_mask = 0
	for h in n.get_children():
		_aplica_material(h)


func _pinta() -> void:
	if _aviso_t > 0.0:
		_aviso_t -= get_process_delta_time()
	var R := _radio()
	var C := _centro_planeta()
	var col := COL_ESPERA
	var texto := "Comprobando el sitio…"
	var cota := 0.0
	if not _respuesta.is_empty():
		if bool(_respuesta.get("ok", false)):
			col = COL_OK
			var tiene: bool = not _red().mi_casa().is_empty()
			texto = (tr("✔ Aquí se puede mudar tu casa (%s créditos)") % int(_respuesta.get("mudanza", 0)) if tiene
				else tr("✔ Aquí se puede construir (%s créditos · tienes %s)") % [int(_respuesta.get("coste", 0)), int(_respuesta.get("credits", 0))])
			cota = float(_respuesta.get("deckRadius", 0.0))
		else:
			col = COL_MAL
			texto = "✖ " + _motivo(str(_respuesta.get("motivo", "")))
	if _aviso_t > 0.0:
		texto = _aviso_txt
	texto += tr("   ·   Giro %d°") % int(round(rad_to_deg(giro)))
	_estado.text = texto
	_estado.add_theme_color_override("font_color", col.lightened(0.25))

	var im := _anillos.mesh as ImmediateMesh
	im.clear_surfaces()
	if _objetivo == Vector3.ZERO:
		if _fantasma:
			_fantasma.visible = false
		return
	if cota <= 0.0:
		cota = _suelo(_objetivo)
	if _fantasma == null or not is_instance_valid(_fantasma) or _fantasma_estilo != estilo:
		_crea_fantasma()
	_fantasma.visible = true
	_fantasma.global_transform = Transform3D(Basis(), C) * VIVIENDA.marco_casa(_objetivo, cota + 0.05, giro)
	_mat_fantasma.albedo_color = Color(col, 0.55)

	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat_lineas)
	var r0 := VIVIENDA_ZONA
	var r1 := VIVIENDA_ZONA + VIVIENDA_TALUD
	if not _respuesta.is_empty():
		r0 = float(_respuesta.get("platformRadius", r0))
		r1 = r0 + float(_respuesta.get("talud", VIVIENDA_TALUD))
	_anillo(im, _objetivo, r0, Color(col, 0.95), 0.35, cota)
	_anillo(im, _objetivo, r1, Color(col, 0.55), 0.25, -1.0)
	# La puerta: una flecha en el suelo, en el eje +Z de la casa.
	var marco := Transform3D(Basis(), C) * VIVIENDA.marco_casa(_objetivo, cota + 0.15, giro)
	var z0 := VIVIENDA.FONDO * 0.5 + 1.0
	var z1 := VIVIENDA.FONDO * 0.5 + 7.0
	_cinta(im, [marco * Vector3(0, 0, z0), marco * Vector3(0, 0, z1 - 1.5)], marco.basis.y, 0.5, Color(col, 0.95))
	_tri(im, marco * Vector3(-1.4, 0, z1 - 1.8), marco * Vector3(1.4, 0, z1 - 1.8), marco * Vector3(0, 0, z1), Color(col, 0.95))
	# El alcance desde el piloto.
	_anillo(im, _dir_piloto(), Ajustes.f("casa_alcance_colocar", ALCANCE), Color(COL_ALCANCE, 0.5), maxf(0.4, altura * 0.006), -1.0)
	im.surface_end()

# Radios por defecto (los de server/viviendas.js) hasta que llega la respuesta.
const VIVIENDA_ZONA := 20.0
const VIVIENDA_TALUD := 12.0


# Un anillo de `metros` de radio alrededor de `dir`, como cinta de `ancho` m. Con
# `cota` > 0 va plano a esa cota (la zona allanada); si no, sobre el suelo.
func _anillo(im: ImmediateMesh, dir: Vector3, metros: float, col: Color, ancho: float, cota: float) -> void:
	var R := _radio()
	var C := _centro_planeta()
	var eje := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var t := eje.cross(dir).normalized()
	var b := dir.cross(t)
	var puntos: Array = []
	var lados := 72
	for k in range(lados + 1):
		var a := TAU * float(k) / float(lados)
		var d := (dir + (t * cos(a) + b * sin(a)) * (metros / R)).normalized()
		var r := cota if cota > 0.0 else _suelo(d)
		puntos.append(C + d * (r + 0.3))
	_cinta(im, puntos, dir, ancho, col)


# Una tira de triangulos a lo largo de `puntos`, de `ancho` m, tumbada en el
# plano perpendicular a `arriba`.
func _cinta(im: ImmediateMesh, puntos: Array, arriba: Vector3, ancho: float, col: Color) -> void:
	for i in range(puntos.size() - 1):
		var p: Vector3 = puntos[i]
		var q: Vector3 = puntos[i + 1]
		var lado := (q - p).cross(arriba).normalized() * ancho * 0.5
		_tri(im, p - lado, p + lado, q + lado, col)
		_tri(im, p - lado, q + lado, q - lado, col)


func _tri(im: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	for v in [a, b, c]:
		im.surface_set_color(col)
		im.surface_add_vertex(v)
